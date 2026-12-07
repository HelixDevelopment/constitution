#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_owned_submodule_layout.sh — CM-OWNED-SUBMODULE-LAYOUT gate (§11.4.28(C)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.28(C) fixes WHERE a dependency may live: "every dependency consumed by an owned
# submodule lives at `<root>/<name>/` or `<root>/submodules/<name>/` of the parent project.
# Nested own-org submodule chains FORBIDDEN — add the dependency at the parent root".
# The rule exists because a nested chain is a second copy of a dependency, reached through a
# path only the nesting parent knows: it drifts from the root copy, it is invisible to the
# §11.4.31 manifest walk, and a fresh clone can end up with two different versions of the
# same repository. #11.4.29's lowercase snake_case naming rides on the same recorded path.
#
# `cm_hub_engine_no_ownorg_nesting.sh` answers a DIFFERENT question (does a checked-out hub
# engine's `.gitmodules` declare an owned repository, by URL-owner match). This gate asserts
# the layout property of THIS repository's own recorded tree: every `path` in `.gitmodules`
# is at the sanctioned depth, names snake_case, appears once, and no recorded path is a
# prefix of another (the nesting signature). Two different conditions on overlapping data —
# neither restates the other (§11.4.251).
#
# ── What it FAILs on (exit 1) ───────────────────────────────────────────────
#   C1  a path that is neither `<name>` nor `submodules/<name>` (a deeper path IS a nest)
#   C2  the same path recorded twice
#   C3  a `[submodule]` block missing its `path` or its `url`
#
# The NAME axis is deliberately NOT here. §11.4.29's lowercase-snake_case rule for directory
# and submodule names is already owned by the sweep's `CONST-052-case` audit, and a second
# instrument judging the same property is the second-source-of-truth decay §11.4.251 forbids
# — the two would eventually disagree about a name and neither would be trustworthy. Measured
# 2026-12-07 while implementing this gate: this tree carries kebab-case (\`repo-qa\`,
# \`skill-doctor\`) and uppercase (\`MVT\`) submodule paths, i.e. §11.4.29 debt that the
# CONST-052 audit is the seam for. This gate asserts LAYOUT only.

#   C4  a recorded path that is a PREFIX of another recorded path (the nesting signature,
#       caught even if C1 were relaxed)
#
# ── What it reports BLIND (exit 2) on ───────────────────────────────────────
#   `.gitmodules` absent or unreadable   nothing was measured (never "no submodules" —
#                                        an absent manifest and a compliant flat tree are
#                                        indistinguishable, §11.4.201(6))
#   zero `[submodule]` blocks            the same false-null, one step later
#   python3 absent, --repo invalid       the instrument cannot run
#   the control needle fails             the parser cannot see a planted nest
#
# ── Usage / Inputs / Outputs / Exit codes ───────────────────────────────────
#   bash scripts/gates/cm_owned_submodule_layout.sh [--repo DIR] [--gitmodules FILE] [--quiet]
#   exit 0 PASS · 1 FAIL · 2 BLIND
#   stdout: the measured manifest, one `ROW: <path> depth=<n> ok` line per submodule, the
#   needle result, a human verdict and a machine line beginning PASS / FAIL / BLIND.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   READ-ONLY on the measured tree; the needle writes throwaway `.gitmodules` fixtures under
#   `$(mktemp -d)` and removes them on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   scripts/gates/cm_hub_engine_no_ownorg_nesting.sh — the URL-owner question (different)
#   scripts/deps_manifest/verify_helix_deps_manifests.sh — §11.4.31 manifest presence
#   CONST-052-case (the sweep's directory-name audit) — owns §11.4.29 naming, NOT this gate
#   §11.4.28(C) · §11.4.31 · §11.4.201(6) · §11.4.249 · §11.4.251 · §1.1
set -uo pipefail

GATE="CM-OWNED-SUBMODULE-LAYOUT"

verdict_pass() { echo "✅ $GATE: PASS — $*"; echo "PASS $GATE — $*"; exit 0; }
verdict_fail() { echo "❌ $GATE: FAIL — $*"; echo "FAIL $GATE — $*"; exit 1; }
verdict_blind() { echo "⚠ $GATE: BLIND [$1] — $2"; echo "BLIND $GATE [$1] — $2"; exit 2; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate_repo="$(cd "$here/../.." && pwd)"
repo="$gate_repo"; manifest=""; quiet=0
while [ $# -gt 0 ]; do
    case "$1" in
        --repo)        repo="${2:-}"; shift 2 ;;
        --gitmodules)  manifest="${2:-}"; shift 2 ;;
        --quiet)       quiet=1; shift ;;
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
[ -n "$manifest" ] || manifest="$repo/.gitmodules"
[ -f "$manifest" ] && [ -r "$manifest" ] || verdict_blind USAGE "the recorded manifest '$manifest' is absent or unreadable; an absent manifest and a compliant flat tree MUST NOT look identical (§11.4.201(6)), so this gate refuses rather than reporting a clean layout."
command -v python3 >/dev/null 2>&1 || verdict_blind USAGE "python3 is required; nothing was measured."

echo "$GATE: measuring repo=$repo"
echo "$GATE: manifest=$manifest"

impl="$(mktemp "${TMPDIR:-/tmp}/cosl_impl.XXXXXX")" || verdict_blind USAGE "mktemp failed; nothing was measured."
needle_dir=""
cleanup() { [ -n "${impl:-}" ] && rm -f -- "$impl"; [ -n "${needle_dir:-}" ] && [ -d "$needle_dir" ] && rm -rf -- "${needle_dir:?}"; }
trap cleanup EXIT

cat >"$impl" <<'PY'
import os, re, sys

def parse(path):
    """Return ([(path, url)], problems). Each problem is (lineno, field, reason)."""
    blocks, problems = [], []
    cur, start = None, 0
    with open(path, encoding='utf-8', errors='replace') as fh:
        for n, line in enumerate(fh, 1):
            s = line.strip()
            if not s or s.startswith('#') or s.startswith(';'):
                continue
            m = re.match(r'^\[\s*submodule\s+"([^"]*)"\s*\]$', s)
            if m:
                if cur is not None:
                    blocks.append((start, cur))
                cur, start = {'name': m.group(1)}, n
                continue
            if cur is not None:
                m2 = re.match(r'^(path|url)\s*=\s*(.*)$', s)
                if m2:
                    cur[m2.group(1)] = m2.group(2).strip()
    if cur is not None:
        blocks.append((start, cur))
    out = []
    for lineno, b in blocks:
        if 'path' not in b or not b['path']:
            problems.append((lineno, 'path', f"[submodule \"{b.get('name','')}\"] declares no path"))
        if 'url' not in b or not b['url']:
            problems.append((lineno, 'url', f"[submodule \"{b.get('name','')}\"] declares no url"))
        if b.get('path'):
            out.append((lineno, b['path']))
    return out, problems

def validate(path):
    subs, problems = parse(path)
    if not subs and not problems:
        return "BLIND", 0, [(0, 'manifest', 'declares ZERO [submodule] blocks — that is not a measured layout')]
    bad = list(problems)
    seen = {}
    for lineno, p in subs:
        comps = p.split('/')
        if len(comps) == 1:
            pass                                    # <root>/<name>  — sanctioned
        elif len(comps) == 2 and comps[0] == 'submodules':
            pass                                    # <root>/submodules/<name> — sanctioned
        else:
            bad.append((lineno, 'path', f"'{p}' is {len(comps)} levels deep; §11.4.28(C) sanctions "
                                        f"only '<name>' or 'submodules/<name>' — a deeper path IS a nest"))
        if p in seen:
            bad.append((lineno, 'path', f"'{p}' is already recorded on line {seen[p]}"))
        else:
            seen[p] = lineno
    ordered = sorted(seen)
    for i, a in enumerate(ordered):
        for b in ordered[i + 1:]:
            if b.startswith(a + '/'):
                bad.append((seen[b], 'path', f"'{b}' nests inside recorded submodule '{a}' — the "
                                             f"nesting signature §11.4.28(C) forbids"))
    if bad:
        return "FAIL", len(subs), bad
    return "PASS", len(subs), []

def cmd_measure(path):
    st, n, diags = validate(path)
    if st == "FAIL":
        for lineno, field, reason in diags:
            print(f"FAIL: line {lineno} {field}: {reason}")
        print("FAIL layout-violation"); return 1
    if st == "BLIND":
        print(f"BLIND: {diags[0][2]}"); return 2
    subs, _ = parse(path)
    for lineno, p in subs:
        print(f"ROW: {p} depth={len(p.split('/'))} ok")
    print(f"PASS submodules={n}"); return 0

def cmd_needle(tmp):
    os.makedirs(tmp, exist_ok=True)
    flat = os.path.join(tmp, "flat.gitmodules")
    nested = os.path.join(tmp, "nested.gitmodules")
    dup = os.path.join(tmp, "dup.gitmodules")
    open(flat, "w").write('[submodule "a"]\n\tpath = submodules/a\n\turl = git@x:o/a.git\n'
                          '[submodule "b"]\n\tpath = b\n\turl = git@x:o/b.git\n')
    open(nested, "w").write('[submodule "a"]\n\tpath = submodules/a\n\turl = git@x:o/a.git\n'
                            '[submodule "b"]\n\tpath = submodules/a/submodules/b\n\turl = git@x:o/b.git\n')
    open(dup, "w").write('[submodule "a"]\n\tpath = submodules/a\n\turl = git@x:o/a.git\n'
                         '[submodule "a2"]\n\tpath = submodules/a\n\turl = git@x:o/a.git\n')
    ok = True
    st, _, _ = validate(flat)
    if st != "PASS":
        print(f"NEEDLE flat-fixture expected PASS got {st}"); ok = False
    st, _, d = validate(nested)
    if st != "FAIL" or not any("levels deep" in r or "nesting signature" in r for _, _, r in d):
        print(f"NEEDLE nested-fixture expected FAIL naming the nest, got {st}"); ok = False
    st, _, d = validate(dup)
    if st != "FAIL" or not any("already recorded" in r for _, _, r in d):
        print(f"NEEDLE duplicate-fixture expected FAIL naming the reuse, got {st}"); ok = False
    print("NEEDLE PASS sees-nest-and-spares-flat" if ok else "NEEDLE FAIL parser-or-validator-wrong")
    return 0 if ok else 1

if __name__ == "__main__":
    if sys.argv[1] == "measure":
        sys.exit(cmd_measure(sys.argv[2]))
    if sys.argv[1] == "needle":
        sys.exit(cmd_needle(sys.argv[2]))
    sys.exit(2)
PY

out="$(python3 "$impl" measure "$manifest")"; rc=$?
if [ "$quiet" -eq 1 ]; then printf '%s\n' "$out" | grep -v '^ROW[: ]' || true; else printf '%s\n' "$out"; fi
case "$rc" in
    0) ;;
    1) verdict_fail "the recorded submodule layout violates §11.4.28(C) or §11.4.29; every offending path is named above." ;;
    *) verdict_blind UNVERIFIED "the layout could not be measured (see the line above); nothing is claimed." ;;
esac

needle_dir="$(mktemp -d "${TMPDIR:-/tmp}/cosl_needle.XXXXXX")" || verdict_blind USAGE "mktemp failed, so the control needle cannot run."
n_out="$(python3 "$impl" needle "$needle_dir")"; n_rc=$?
printf '%s\n' "$n_out"
[ "$n_rc" -eq 0 ] || verdict_blind BLIND "the parser/validator could not tell a nested manifest from a flat one, so its verdict on the real manifest is not evidence."

rows="$(printf '%s\n' "$out" | grep -c '^ROW[: ]' || true)"
verdict_pass "all ${rows} recorded submodules sit at a sanctioned depth, no path is recorded twice and no path nests inside another; the needle proved the parser sees a nest and spares a flat tree."
