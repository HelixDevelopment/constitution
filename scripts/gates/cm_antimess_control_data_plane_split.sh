#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_antimess_control_data_plane_split.sh — CM-ANTIMESS-CONTROL-DATA-PLANE-SPLIT (§11.4.233(F)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.233(F): "The control plane DETECTS + RECONCILES state and NEVER performs the
# data-plane work (the actual build/commit/merge/long-op — §11.4.232 + the build/flash/
# commit wrappers); the two never merge". That sentence is the whole reason the anti-mess
# control plane can be trusted to report on the repository: a detector that also COMMITS is
# a participant, and a participant's report on its own mess is the §11.4.240 producer=
# verifier collapse one layer up. Nothing in this tree checked it — a detector could call
# `commit_all.sh` from a line nobody read and every gate would stay green.
#
# ── The condition (D43), asserted on the ROW'S OWN DETECTOR ─────────────────
# For every declared invariant in `config/antimess_invariants.tsv`, the detector script is
# read and each NON-COMMENT line is examined for a data-plane INVOCATION in command
# position:
#
#   git (commit|push|add|merge|reset|checkout)   the repository-write verbs
#   commit_all.sh / commit_docs.sh                the sanctioned wrappers (§11.4.22)
#   push_all_upstreams.sh                         the sanctioned push path
#   build.sh / flash / deploy wrappers            the build+deploy plane
#
# A hit is a FAIL that NAMES the detector, the line number and the line, because a refusal
# without its resolved evidence is itself a §11.4.201(5) violation.
#
# ── Honest boundary (§11.4.6) — what this instrument CANNOT see ─────────────
#   * it is a TEXT instrument: a verb assembled at run time (`"$GIT" commit`, an `eval` of
#     a decoded string, a helper that itself commits) is NOT seen. This is a declared
#     NOT-CHECKED gap, not a claimed complete check.
#   * it reads COMMENT lines out of scope on purpose: a detector that explains the split in
#     prose (`# this plane never runs git commit`) must not be failed for documenting the
#     very rule it obeys. Only executable text is judged.
#   * it judges the DETECTORS the catalogue declares. A seam nobody catalogued is invisible
#     here by construction — that is CM-ANTIMESS-INVARIANT-CATALOGUE's job to surface.
#
# ── What it reports BLIND (exit 2) on ───────────────────────────────────────
#   catalogue absent / zero rows / a declared detector unreadable / python3 absent /
#   --repo invalid / the control needle fails (a planted invocation was NOT seen)
#
# ── Usage / Inputs / Outputs / Exit codes ───────────────────────────────────
#   bash scripts/gates/cm_antimess_control_data_plane_split.sh [--repo DIR] [--config FILE] [--quiet]
#   exit 0 PASS · 1 FAIL (a detector invokes data-plane work) · 2 BLIND
#   stdout: the measured tree, one `ROW: <id> control-plane-only` line per clean row, the
#   needle result, a human verdict and a machine line beginning PASS / FAIL / BLIND.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   READ-ONLY on the measured tree; the needle writes one throwaway detector copy plus one
#   throwaway catalogue under `$(mktemp -d)` and removes them on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   config/antimess_invariants.tsv                        — the shared catalogue
#   scripts/gates/cm_antimess_invariant_catalogue.sh      — §11.4.233(A)
#   scripts/gates/cm_antimess_loop_is_a_guard.sh          — §11.4.233(E)
#   §11.4.233(F) · §11.4.232 · §11.4.240 · §11.4.201(5) · §11.4.251 · §1.1
set -uo pipefail

GATE="CM-ANTIMESS-CONTROL-DATA-PLANE-SPLIT"

verdict_pass() { echo "✅ $GATE: PASS — $*"; echo "PASS $GATE — $*"; exit 0; }
verdict_fail() { echo "❌ $GATE: FAIL — $*"; echo "FAIL $GATE — $*"; exit 1; }
verdict_blind() { echo "⚠ $GATE: BLIND [$1] — $2"; echo "BLIND $GATE [$1] — $2"; exit 2; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate_repo="$(cd "$here/../.." && pwd)"
repo="$gate_repo"; config=""; quiet=0
while [ $# -gt 0 ]; do
    case "$1" in
        --repo)   repo="${2:-}"; shift 2 ;;
        --config) config="${2:-}"; shift 2 ;;
        --quiet)  quiet=1; shift ;;
        -h|--help)
            awk 'NR>1 && /^#/ { sub(/^# ?/, ""); print; seen=1; next }
                 NR>1 && /^$/ { if (seen) exit; next }
                 NR>1 { exit }' "${BASH_SOURCE[0]}"
            exit 0 ;;
        *) verdict_blind USAGE "unknown argument '$1'; nothing was measured." ;;
    esac
done
[ -n "$repo" ] && [ -d "$repo" ] || verdict_blind USAGE "the tree to measure '$repo' is not a directory; nothing was measured."
repo="$(cd "$repo" && pwd)"
[ -n "$config" ] || config="$repo/config/antimess_invariants.tsv"
[ -f "$config" ] && [ -r "$config" ] || verdict_blind USAGE "the invariant catalogue '$config' is absent or unreadable; nothing was measured."
command -v python3 >/dev/null 2>&1 || verdict_blind USAGE "python3 is required; nothing was measured."

echo "$GATE: measuring repo=$repo"
echo "$GATE: catalogue=$config"

impl="$(mktemp "${TMPDIR:-/tmp}/amacdps_impl.XXXXXX")" || verdict_blind USAGE "mktemp failed; nothing was measured."
needle_dir=""
cleanup() { [ -n "${impl:-}" ] && rm -f -- "$impl"; [ -n "${needle_dir:-}" ] && [ -d "$needle_dir" ] && rm -rf -- "${needle_dir:?}"; }
trap cleanup EXIT

cat >"$impl" <<'PY'
import os, re, sys

# A data-plane INVOCATION in command position. Command position is what keeps a detector
# that merely MENTIONS the wrapper (an echo, a message string) from being failed, while a
# real invocation is caught. Comments are stripped before this is applied.
CMD_POS = r'(?:^|[;&|(`]|\$\(|\bthen\b|\bdo\b|\belse\b|\{)\s*'
DATA_PLANE = [
    (re.compile(CMD_POS + r'git\s+(commit|push|add|merge|reset|checkout)\b'), 'git repository-write verb'),
    (re.compile(CMD_POS + r'[^\s;&|()`]*commit_all\.sh\b'), 'the commit-all wrapper'),
    (re.compile(CMD_POS + r'[^\s;&|()`]*commit_docs\.sh\b'), 'the docs-only commit wrapper'),
    (re.compile(CMD_POS + r'[^\s;&|()`]*push_all_upstreams\.sh\b'), 'the push path'),
    (re.compile(CMD_POS + r'[^\s;&|()`]*build\.sh\b'), 'a build wrapper'),
    (re.compile(CMD_POS + r'[^\s;&|()`]*(flash|deploy)[a-z_]*\.sh\b'), 'a flash/deploy wrapper'),
]

def rows(path):
    out = []
    with open(path, encoding='utf-8', errors='replace') as fh:
        for n, line in enumerate(fh, 1):
            line = line.rstrip("\n")
            if not line.strip() or line.lstrip().startswith('#'):
                continue
            out.append((n, line.split("\t")))
    return out

def scan(path):
    """Return [(lineno, why, line)] for every data-plane invocation in executable text."""
    hits = []
    with open(path, encoding='utf-8', errors='replace') as fh:
        for n, line in enumerate(fh, 1):
            s = line.rstrip("\n")
            stripped = s.lstrip()
            if not stripped or stripped.startswith('#'):
                continue
            for rx, why in DATA_PLANE:
                if rx.search(s):
                    hits.append((n, why, s.strip()[:160]))
                    break
    return hits

def validate(repo, path):
    rs = rows(path)
    if not rs:
        return "BLIND", 0, [(0, "catalogue", "declares ZERO rows, so the split was not measured")]
    bad, okrows = [], 0
    for n, f in rs:
        if len(f) < 7:
            bad.append((n, "row", f"carries {len(f)} fields, so no detector is named")); continue
        inv_id, detector = f[0].strip(), f[3].strip()
        dp = os.path.join(repo, detector)
        if not detector or not os.path.isfile(dp) or not os.access(dp, os.R_OK):
            bad.append((n, "detector", f"{inv_id} names '{detector}', which is absent or unreadable — the split cannot be judged")); continue
        hits = scan(dp)
        if hits:
            for ln, why, text in hits:
                bad.append((n, "detector", f"{inv_id} ({detector}:{ln}) invokes {why}: {text}"))
        else:
            okrows += 1
    if bad:
        return "FAIL", okrows, bad
    return "PASS", okrows, []

def cmd_measure(repo, path):
    st, okrows, diags = validate(repo, path)
    if st == "FAIL":
        for n, field, reason in diags:
            print(f"FAIL: line {n} {field}: {reason}")
        print("FAIL control-plane-does-data-plane-work"); return 1
    if st == "BLIND":
        print(f"BLIND: {diags[0][2]}"); return 2
    for n, f in rows(path):
        print(f"ROW: {f[0]} control-plane-only")
    print(f"PASS rows={okrows}"); return 0

def cmd_needle(tmp, repo):
    """Same scanner, over a detector that DOES commit. It MUST be seen."""
    os.makedirs(tmp, exist_ok=True)
    clean = os.path.join(tmp, "clean_detector.sh")
    dirty = os.path.join(tmp, "dirty_detector.sh")
    mentioned = os.path.join(tmp, "mentions_detector.sh")
    body = ("#!/usr/bin/env bash\n"
            "# this detector never runs git commit — the comment is documentation\n"
            "echo 'control plane only'\n"
            "exit 0\n")
    open(clean, "w").write(body)
    open(dirty, "w").write(body + "git commit -m 'a detector that became a participant'\n")
    # the golden-FALSE-with-carrier case: the verb appears inside a MESSAGE, not in command
    # position. Failing this row would be the §11.4.201(1) false-positive refusal.
    open(mentioned, "w").write("#!/usr/bin/env bash\n"
                               "echo 'refusing: run git commit yourself, never here'\n"
                               "exit 0\n")
    ok = True
    if scan(clean):
        print("NEEDLE clean-detector expected no hit, got one"); ok = False
    h = scan(dirty)
    if not h or 'git repository-write verb' not in h[0][1]:
        print(f"NEEDLE dirty-detector expected a git-verb hit, got {h}"); ok = False
    if scan(mentioned):
        print("NEEDLE carrier line (verb inside a message) was failed — that is the "
              "false-positive refusal §11.4.201(1) forbids"); ok = False
    print("NEEDLE PASS sees-invocation-and-spares-the-carrier" if ok else "NEEDLE FAIL scanner-wrong")
    return 0 if ok else 1

if __name__ == "__main__":
    if sys.argv[1] == "measure":
        sys.exit(cmd_measure(sys.argv[2], sys.argv[3]))
    if sys.argv[1] == "needle":
        sys.exit(cmd_needle(sys.argv[2], sys.argv[3]))
    sys.exit(2)
PY

out="$(python3 "$impl" measure "$repo" "$config")"; rc=$?
if [ "$quiet" -eq 1 ]; then printf '%s\n' "$out" | grep -v '^ROW[: ]' || true; else printf '%s\n' "$out"; fi
case "$rc" in
    0) ;;
    1) verdict_fail "a declared control-plane detector performs data-plane work; the control plane and the data plane have merged (§11.4.233(F))." ;;
    *) verdict_blind UNVERIFIED "the split could not be measured (see the line above); nothing is claimed." ;;
esac

needle_dir="$(mktemp -d "${TMPDIR:-/tmp}/amacdps_needle.XXXXXX")" || verdict_blind USAGE "mktemp failed, so the control needle cannot run."
n_out="$(python3 "$impl" needle "$needle_dir" "$repo")"; n_rc=$?
printf '%s\n' "$n_out"
[ "$n_rc" -eq 0 ] || verdict_blind BLIND "the scanner missed a planted data-plane invocation, or failed a carrier line, so its verdict on the real detectors is not evidence."

rows="$(printf '%s\n' "$out" | grep -c '^ROW[: ]' || true)"
verdict_pass "all ${rows} declared detectors are control-plane only, the needle saw a planted invocation AND spared a carrier line, and the scan's own blind spot (a verb assembled at run time) is declared rather than claimed closed."
