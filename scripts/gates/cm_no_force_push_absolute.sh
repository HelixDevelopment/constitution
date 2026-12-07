#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_no_force_push_absolute.sh — CM-NO-FORCE-PUSH-ABSOLUTE (§11.4.113).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.113 is absolute: "Never force-push", and §11.4.41 and §11.4.288 restate that a
# force-push "requires explicit per-session human authorization AND a green §9.1.5 post-op
# gate". §2.1 makes the sanctioned push path a fast-forward to every upstream. Two failure
# shapes are therefore possible and this gate closes both:
#
#   1. the intercept DISAPPEARS — the PreToolUse guard loses its force-push pattern, or is
#      replaced by one that only covers `--force` and not `-f` / `--force-with-lease` /
#      `--mirror`, and nobody notices because nothing asserts the coverage;
#   2. a routine-path script BAKES IN a force-push — a wrapper that "retries a rejected
#      push", a mirror sync, a release lander. Everything looks green because the guard is
#      only consulted for interactive tool calls, never for what the project's own tooling
#      runs.
#
# ── The condition (D43), asserted on the CLAIM ──────────────────────────────
#   C1  the intercept exists: scripts/hooks/guard-forbidden-commands.sh is present and
#       EXECUTABLE, and its pattern set covers all four spellings
#       (`push --force`, `push -f`, `--force-with-lease`, `--mirror`)
#   C2  the intercept does not silently allow: the guard names the operator-authorization
#       requirement for the force-push class (§11.4.113's "explicit per-session human
#       authorization"), so its escalation path is recorded rather than absent
#   C3  no ROUTINE-PATH script executes a force-push: a tracked `.sh` / `.py` / `.bash`
#       file outside the excluded corpora has zero CODE lines running
#       `git push` with `--force`, `-f`, `--force-with-lease` or `--mirror`, or pushing
#       `+refs`
#
# Excluded corpora, stated so the scope cannot drift silently: `submodules/` (third-party
# code we do not own and must not police), `scripts/gates/` with its fixtures, `tests/`
# (fixture corpora such as tests/prompts/allowlist_bypass_forms.py, which ENUMERATE the
# forbidden forms the intercept must refuse), and `test_*` / `*_test.*` /
# `*_mutation_test.*` files — those EXIST to reproduce and detect the forbidden text, so a
# matching line in them is a CARRIER, not an offence (§11.4.201(7)(a)). COMMENT lines are
# ignored for the same reason; only executable code counts. The gate states this boundary
# out loud instead of inferring intent.
#
# Honest boundary (§11.4.6): a text scan proves no routine-path SOURCE line spells a
# force-push. It cannot prove a script never force-pushes through a variable
# (`git push $FLAGS`), an alias, or a downloaded binary. That residual is what the
# interactive guard and §11.4.41's audit artefact cover, not this gate.
#
# ── What it reports BLIND (exit 2) on ───────────────────────────────────────
#   guard absent/unreadable · no tracked source files could be enumerated · python3
#   absent · the control needle fails (a PLANTED routine-path force-push the comparator
#   did not flag means the zero below is unproven)
#
# ── Usage / Inputs / Outputs / Exit codes ───────────────────────────────────
#   bash scripts/gates/cm_no_force_push_absolute.sh [--repo DIR] [--guard FILE] [--quiet]
#   exit 0 PASS · 1 FAIL (a named routine-path line or a missing intercept) · 2 BLIND
#   stdout: the guard path, the four spellings' coverage, the scanned-file count, the
#   needle result, a human verdict and a machine line beginning PASS / FAIL / BLIND.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   READ-ONLY on the measured tree; `git ls-files` is read-only. The needle writes ONE
#   throwaway file under `$(mktemp -d)` and removes only that directory's contents.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, git, python3, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   scripts/hooks/guard-forbidden-commands.sh  — the interactive intercept
#   scripts/gates/cm_installer_no_push_no_force.sh — the installer-side sibling
#   scripts/sync/push_all_upstreams.sh         — the sanctioned fast-forward path
#   §11.4.113 · §11.4.41 · §11.4.288 · §2.1 · §11.4.201(7)(a) · §1.1
set -uo pipefail

GATE="CM-NO-FORCE-PUSH-ABSOLUTE"

verdict_pass() { echo "✅ $GATE: PASS — $*"; echo "PASS $GATE — $*"; exit 0; }
verdict_fail() { echo "❌ $GATE: FAIL — $*"; echo "FAIL $GATE — $*"; exit 1; }
verdict_blind() { echo "⚠ $GATE: BLIND [$1] — $2"; echo "BLIND $GATE [$1] — $2"; exit 2; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate_repo="$(cd "$here/../.." && pwd)"
repo="$gate_repo"; guard=""; quiet=0
while [ $# -gt 0 ]; do
    case "$1" in
        --repo)  repo="${2:-}"; shift 2 ;;
        --guard) guard="${2:-}"; shift 2 ;;
        --quiet) quiet=1; shift ;;
        -h|--help|--print-example-config)
            awk 'NR>1 && /^#/ { sub(/^# ?/, ""); print; seen=1; next }
                 NR>1 && /^$/ { if (seen) exit; next }
                 NR>1 { exit }' "${BASH_SOURCE[0]}"
            exit 0 ;;
        *) verdict_blind USAGE "unknown argument '$1'; nothing was measured." ;;
    esac
done
[ -n "$repo" ] && [ -d "$repo" ] || verdict_blind USAGE "the tree to measure '$repo' is not a directory; nothing was measured."
repo="$(cd "$repo" && pwd)"
[ -n "$guard" ] || guard="$repo/scripts/hooks/guard-forbidden-commands.sh"
[ -f "$guard" ] && [ -r "$guard" ] || verdict_blind USAGE "the intercept guard '$guard' is absent or unreadable; nothing was measured."
[ -x "$guard" ] || verdict_fail "the intercept guard '$guard' is not executable, so nothing invokes it (§11.4.113 intercept absent)"
command -v python3 >/dev/null 2>&1 || verdict_blind USAGE "python3 is required; nothing was measured."

work="$(mktemp -d "${TMPDIR:-/tmp}/nfp.XXXXXX")" || verdict_blind USAGE "mktemp failed; nothing was measured."
cleanup() {
    [ -n "${work:-}" ] && [ -d "$work" ] || return 0
    rm -f -- "$work/impl.py" "$work/needle/scripts/util/push.sh" 2>/dev/null
    rmdir -- "$work/needle/scripts/util" "$work/needle/scripts" "$work/needle" 2>/dev/null
    rmdir -- "$work" 2>/dev/null
}
trap cleanup EXIT
mkdir -p "$work/needle/scripts/util" || verdict_blind USAGE "could not build the needle tree; nothing was measured."

cat >"$work/impl.py" <<'PY'
import os, re, subprocess, sys, json

# TWO rule sets, because the gate asks two DIFFERENT questions of two different texts.
#   CODE_RULES  — shapes a COMMAND would spell, matched against routine-path source lines.
#   GUARD_RULES — shapes the INTERCEPT's own patterns are spelled with, matched against the
#                 guard source. The guard narrows to git-push clauses FIRST and then tests a
#                 bare `\+[^[:space:]]` refspec class, so requiring it to spell `push +refs`
#                 would assert a shape it never used and report a real block as a hole
#                 (§11.4.201(6): a measuring error, not a finding).
CODE_RULES = [
    ("push --force",       re.compile(r'\bpush\b[^|;&]*--force(?!-with-lease)\b')),
    ("push -f",            re.compile(r'\bpush\b[^|;&]*\s-f\b')),
    ("--force-with-lease", re.compile(r'\bpush\b[^|;&]*--force-with-lease\b')),
    ("--mirror",           re.compile(r'\bpush\b[^|;&]*--mirror\b')),
    ("push +refspec",      re.compile(r'\bpush\b[^|;&]*\s\+[^\s]')),
]
GUARD_RULES = [
    ("push --force",       re.compile(r'--force\b(?!-with-lease)')),
    ("push -f",            re.compile(r'\(\^\|\[\[\:space\:\]\]\)-f\(')),
    ("--force-with-lease", re.compile(r'--force-with-lease')),
    ("--mirror",           re.compile(r'--mirror')),
    ("push +refspec",      re.compile(r'\\\+\[\^\[\:space\:\]\]')),
]
CODE_RE = re.compile(r'\bgit\s+push\b')
EXCLUDED_PREFIXES = ("submodules/", "scripts/gates/", "third_party/", "tests/")
EXCLUDED_NAME = re.compile(r'(^|/)(test_[^/]*|[^/]*_test\.[a-z]+|[^/]*_mutation_test\.[a-z]+)$')

def is_excluded(path):
    if any(path.startswith(p) for p in EXCLUDED_PREFIXES):
        return True
    return bool(EXCLUDED_NAME.search(path))

def scan_code_lines(root, files):
    """→ list of (path, lineno, text) CODE lines that run a force-push."""
    hits = []
    for rel in files:
        if is_excluded(rel):
            continue
        if not rel.endswith(('.sh', '.bash', '.py')):
            continue
        full = os.path.join(root, rel)
        try:
            lines = open(full, encoding='utf-8', errors='replace').read().splitlines()
        except OSError:
            continue
        for n, line in enumerate(lines, 1):
            s = line.strip()
            if not s or s.startswith('#'):
                continue
            if not CODE_RE.search(s):
                continue
            for _, rx in CODE_RULES:
                if rx.search(s):
                    hits.append((rel, n, s[:120]))
                    break
    return hits

def guard_covers(path):
    text = open(path, encoding='utf-8', errors='replace').read()
    missing = [name for name, rx in GUARD_RULES if not rx.search(text)]
    authorisation = bool(re.search(r'operator (approval|authoriz)|explicit[^.\n]*operator', text, re.I))
    return missing, authorisation

if __name__ == "__main__":
    root, guard = sys.argv[1], sys.argv[2]
    mode = sys.argv[3] if len(sys.argv) > 3 else "repo"
    if mode == "scan":
        files = sys.argv[4].split("\0") if len(sys.argv) > 4 else []
    else:
        out = subprocess.run(["git", "-C", root, "ls-files"], capture_output=True, text=True)
        files = [f for f in out.stdout.split("\n") if f]
        if not files:
            print(json.dumps({"blind": "git ls-files enumerated ZERO tracked files; nothing was scanned"}))
            sys.exit(0)
    missing, authorisation = guard_covers(guard)
    hits = scan_code_lines(root, files)
    print(json.dumps({"files": sum(1 for f in files if not is_excluded(f) and f.endswith(('.sh', '.bash', '.py'))),
                      "missing_spellings": missing, "authorisation_named": authorisation,
                      "hits": [{"path": p, "line": n, "text": t} for p, n, t in hits]}))
PY

# ── control needle: a PLANTED routine-path force-push MUST be flagged ───────
printf '%s\n' '#!/usr/bin/env bash' 'git push --force-with-lease origin main' >"$work/needle/scripts/util/push.sh"
needle_out="$(python3 "$work/impl.py" "$work/needle" "$guard" scan "scripts/util/push.sh")" \
    || verdict_blind USAGE "the needle run failed to execute; nothing was measured."
if ! printf '%s' "$needle_out" | grep -q '"path": "scripts/util/push.sh"'; then
    verdict_blind NEEDLE "the comparator did NOT flag a planted routine-path 'git push --force-with-lease' line, so its zero below would be a §11.4.201(6) FALSE-NULL."
fi
if printf '%s' "$needle_out" | grep -q '"missing_spellings": \[\]' && ! printf '%s' "$needle_out" | grep -q '"authorisation_named": true'; then
    verdict_blind NEEDLE "the guard-coverage needle could not read the authorisation requirement; the coverage result is unproven."
fi

real_out="$(python3 "$work/impl.py" "$repo" "$guard")" || verdict_blind USAGE "the real scan failed to execute; nothing was measured."
if printf '%s' "$real_out" | grep -q '"blind"'; then
    verdict_blind USAGE "the scan enumerated no files; nothing was measured."
fi

[ "$quiet" -eq 1 ] || {
    echo "$GATE: repo=$repo"
    echo "$GATE: intercept=$guard"
    echo "$GATE: needle planted 'git push --force-with-lease' in a routine-path script and the comparator flagged it"
}

missing="$(printf '%s' "$real_out" | python3 -c 'import json,sys; print(",".join(json.load(sys.stdin)["missing_spellings"]))')"
auth="$(printf '%s' "$real_out" | python3 -c 'import json,sys; print(json.load(sys.stdin)["authorisation_named"])')"
nfiles="$(printf '%s' "$real_out" | python3 -c 'import json,sys; print(json.load(sys.stdin)["files"])')"
nhits="$(printf '%s' "$real_out" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)["hits"]))')"

[ -z "$missing" ] || verdict_fail "the intercept does not cover these force-push spellings: $missing (§11.4.113 intercept has a hole)"
[ "$auth" = "True" ] || verdict_fail "the intercept never names the operator-authorization requirement for the force-push class (§11.4.113: force-push needs explicit per-session authorization, and an intercept that does not say so reads as unconditional)"
[ "$nhits" -eq 0 ] || {
    printf '%s' "$real_out" | python3 -c '
import json,sys
for h in json.load(sys.stdin)["hits"]:
    print("FAIL: %s:%d runs a force-push — %s" % (h["path"], h["line"], h["text"]))'
    verdict_fail "$nhits routine-path code line(s) execute a force-push (§11.4.113 says never; the sanctioned path is cm_upstream_parity/push_all_upstreams fast-forward); needle PASS"
}

verdict_pass "intercept covers all 4 force-push spellings + names the authorization requirement; $nfiles routine-path source file(s) scanned, 0 force-push code lines; needle PASS"
