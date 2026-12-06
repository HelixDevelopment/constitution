#!/usr/bin/env bash
# cm_script_target_shell_parseable.sh — CM-SCRIPT-TARGET-SHELL-PARSEABLE gate (§11.4.67).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.67 is the shell-script target-shell-parseability mandate. Its forensic
# incident: a test script declared `#!/bin/sh`, `scripts/fastcycle/tests/run_all.sh`
# derives the interpreter from that SHEBANG (`case $(head -n 1 "$t") in *bash*)
# interp="bash" ;; *) interp="sh" ;;`), so the script was executed by mksh/sh,
# which parses the WHOLE file before running any of it — a bash-only construct
# (process substitution `>(...)`) was rejected at PARSE time and the cycle never
# started. A runtime guard inside such a script cannot help: the parser never
# reaches it. The anchor's own words: "Every shell script that may be invoked
# under a target shell other than the one in its shebang MUST parse cleanly
# under that target shell", and its "Captured-evidence enforcement" clause names
# this gate as walking every `.sh` file in scope and FAILing if any script fails
# to parse, "with a 30-second per-file timeout".
#
# This script asserts two CONDITIONS against a project tree:
#   C1 EVERY in-scope `.sh` parses under `bash -n` — the script is not broken
#      under the shell it will actually be parsed by on a bash host;
#   C2 EVERY in-scope `.sh` whose SHEBANG names `sh` (`sh`, `dash`,
#      `/bin/sh`, `/system/bin/sh`) parses under `sh -n` — the anchor's
#      target-shell invariant, and the exact class of its incident. The
#      shebang is the load-bearing input here, not decoration: run_all.sh and
#      sibling runners derive the interpreter FROM it, so a `#!/bin/sh` script
#      that is bash-only is executed under a parser that will reject it.
#
# ── Scope, and why it is a scope and not an exemption list ───────────────────
# In scope: every `*.sh` under the gate's scan roots (default: `scripts/` — this
# repository's engine tree; `--roots` overrides). OUT of scope: any path with a
# `fixtures` directory component. That is not a silent exemption: a `fixtures/`
# tree holds DELIBERATELY malformed golden-bad inputs (§11.4.107(10) /
# §11.4.201 fixtures — this repository ships
# `scripts/fastcycle/tests/fixtures/precheck_slicer/case2_lint_in_pack/broken_syntax_gate.sh`
# whose whole purpose is to not parse), and demanding that a golden-bad fixture
# parse would be a §11.4.201(1) false-positive refusal. The gate PRINTS the
# exempted count on every run so the exclusion is visible, never silent
# (§11.4.3), and the needle below certifies the instrument can see breakage at
# all.
#
# ── Control needles (§11.4.201(6)/(7)(b)) ───────────────────────────────────
# "no script fails to parse" and "the parse instrument cannot report anything"
# produce the identical quiet zero. Before any PASS the gate certifies THREE
# instruments in a scratch directory:
#   N1 `bash -n` sees a known-broken bash script (unclosed `if`);
#   N2 `bash -n` accepts a known-clean script (the same instrument must not
#      report everything as broken);
#   N3 `sh -n` sees bash-only process substitution inside a `#!/bin/sh` script —
#      the EXACT construct class of the §11.4.67 incident. If N3 fails, C2's
#      null would be blindness, so the gate reports BLIND and claims nothing.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# `-n` is a PARSE check and nothing more. A script that parses may still be
# wrong at run time; a script with a `#!/bin/bash` shebang is out of C2's reach
# by design (it is not claiming to be POSIX). This gate does NOT prove any
# script correct, does NOT run any script, and does NOT check that callers
# invoke a script with the interpreter its shebang names.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_script_target_shell_parseable.sh [--root <project-root>] [--roots <dir,...>] [--quiet]
#     --root DIR       project root (default: this script's repository)
#     --roots A,B      comma-separated scan roots relative to --root
#                      (default: scripts)
#     --quiet          suppress PASS lines (FAIL/BLIND lines always print)
#     -h|--help        print this header
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The `.sh` files under the scan roots. No environment variable affects the
#   verdict: `--root`/`--roots` are the only selectors.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `✅ PASS` / `❌ FAIL` line per check, a scope line, then a summary.
#   Diagnostics (the parse error of each failing file) on stdout, one per line,
#   so the fix location is unambiguous (the anchor requires it).
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only with respect to the repository: no script is executed, nothing is
#   written inside the tree. Needle fixtures live in a `mktemp -d`, removed on
#   exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, sh, find, mktemp, timeout (optional; a missing `timeout` degrades the
#   per-file bound, reported on the summary line, never silently). Parses clean
#   under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.67 (the anchor), §11.4.1 (a parse FAIL that masks product defects is
#   the FAIL-bluff this closes), §11.4.3, §11.4.6, §11.4.107(10) / §11.4.201
#   (needle + fixture classes), §1.1 (paired mutation:
#   cm_script_target_shell_parseable_mutation_test.sh), §11.4.18 (guide:
#   docs/scripts/cm_script_target_shell_parseable.md).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (an instrument could not be certified) · 3 SKIP
#   (no in-scope script exists) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-SCRIPT-TARGET-SHELL-PARSEABLE"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
ROOTS_CSV="scripts"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root)  [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; };  ROOT="$2"; shift 2 ;;
        --roots) [ $# -ge 2 ] || { echo "${GATE}: --roots needs a value" >&2; exit 64; }; ROOTS_CSV="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,105p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
info() { say "ℹ  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }

# ── Control needles: certify the parse instruments BEFORE any null is believed ─
needle_dir="$(mktemp -d "${TMPDIR:-/tmp}/cm_shellparse.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${needle_dir:?}"' EXIT

printf '%s\n' '#!/bin/bash' 'if true; then' '  echo unclosed' > "${needle_dir:?}/n1_broken_bash.sh"
bash -n "${needle_dir:?}/n1_broken_bash.sh" >/dev/null 2>&1 \
    && blind "the bash parse instrument ACCEPTED a known-broken bash script (a zero would be blindness, not a clean tree)"

printf '%s\n' '#!/bin/bash' 'set -eu' 'x=1' 'echo "$x"' > "${needle_dir:?}/n2_clean_bash.sh"
bash -n "${needle_dir:?}/n2_clean_bash.sh" >/dev/null 2>&1 \
    || blind "the bash parse instrument reported a known-CLEAN script as broken (the instrument is unusable, not the tree)"

printf '%s\n' '#!/bin/sh' 'cmp <(echo a) <(echo b)' > "${needle_dir:?}/n3_bashonly_sh.sh"
sh -n "${needle_dir:?}/n3_bashonly_sh.sh" >/dev/null 2>&1 \
    && blind "the sh parse instrument did NOT reject bash-only process substitution in a #!/bin/sh script — the §11.4.67 incident class is invisible to it"
pass "control needles: bash -n sees breakage and accepts cleanliness; sh -n rejects bash-only syntax"

# ── Scope: collect in-scope scripts, count the exempted fixture class ────────
IN_SCOPE_LIST="$(mktemp "${TMPDIR:-/tmp}/cm_shellparse_scope.XXXXXX")" || blind "cannot create a scratch list"
trap 'rm -rf -- "${needle_dir:?}" "${IN_SCOPE_LIST:?}"' EXIT
EXEMPT_N=0
TOTAL_N=0
IFS=',' read -r -a _roots <<<"$ROOTS_CSV"
for _r in "${_roots[@]}"; do
    _r="${_r#"${_r%%[![:space:]]*}"}"
    [ -n "$_r" ] || continue
    _abs="$ROOT/$_r"
    [ -d "$_abs" ] || continue
    while IFS= read -r _f; do
        TOTAL_N=$((TOTAL_N + 1))
        case "/$_f/" in
            */fixtures/*) EXEMPT_N=$((EXEMPT_N + 1)) ;;
            *) printf '%s\n' "$_f" >> "$IN_SCOPE_LIST" ;;
        esac
    done < <(find "$_abs" -name '*.sh' -type f 2>/dev/null | sort)
done

IN_SCOPE_N="$(grep -c . "$IN_SCOPE_LIST" 2>/dev/null || true)"
IN_SCOPE_N="${IN_SCOPE_N:-0}"
info "scope: roots='${ROOTS_CSV}' total_sh=${TOTAL_N} in_scope=${IN_SCOPE_N} exempted_fixtures=${EXEMPT_N} (a fixtures/ tree ships deliberately-malformed golden-bad inputs, §11.4.107(10))"
if [ "$IN_SCOPE_N" -eq 0 ]; then
    echo "⏭  SKIP  no in-scope .sh under roots '${ROOTS_CSV}' at ${ROOT} — nothing parseable to verify"
    echo "----------------------------------------------------------------------"
    echo "⏭  ${GATE}: SKIP -- no in-scope script exists, so the invariant is vacuous here"
    exit 3
fi

# TIMEOUT_CMD: the anchor mandates a 30-second per-file bound. A host without
# `timeout` still gets the check, with the bound honestly reported as absent.
TIMEOUT_CMD=()
TIMEOUT_NOTE=""
if command -v timeout >/dev/null 2>&1; then
    TIMEOUT_CMD=(timeout 30)
else
    TIMEOUT_NOTE=" (timeout(1) absent: per-file bound NOT applied, reported not hidden)"
fi

# ── C1: every in-scope script parses under bash -n ───────────────────────────
C1_FAIL=0
while IFS= read -r f; do
    [ -n "$f" ] || continue
    if ! err="$("${TIMEOUT_CMD[@]}" bash -n "$f" 2>&1)"; then
        C1_FAIL=$((C1_FAIL + 1))
        fail "C1 ${f#"$ROOT"/} does not parse under bash -n: $(printf '%s' "$err" | head -1)"
    fi
done < "$IN_SCOPE_LIST"
[ "$C1_FAIL" -eq 0 ] && pass "C1 all ${IN_SCOPE_N} in-scope scripts parse under bash -n${TIMEOUT_NOTE}"

# ── C2: a script whose shebang names `sh` must parse under sh -n ─────────────
C2_CHECKED=0
C2_FAIL=0
while IFS= read -r f; do
    [ -n "$f" ] || continue
    line1="$(head -n 1 "$f" 2>/dev/null || true)"
    case "$line1" in
        '#!'*'/bin/sh'*|'#!'*'/system/bin/sh'*|'#!'*' sh'*) : ;;
        *) continue ;;
    esac
    C2_CHECKED=$((C2_CHECKED + 1))
    if ! err="$("${TIMEOUT_CMD[@]}" sh -n "$f" 2>&1)"; then
        C2_FAIL=$((C2_FAIL + 1))
        fail "C2 ${f#"$ROOT"/} declares '${line1}' but does not parse under sh -n — the runners derive the interpreter FROM the shebang, so this script is rejected at PARSE time before any guard runs: $(printf '%s' "$err" | head -1)"
    fi
done < "$IN_SCOPE_LIST"
if [ "$C2_FAIL" -eq 0 ]; then
    pass "C2 all ${C2_CHECKED} in-scope script(s) declaring an sh shebang parse under sh -n${TIMEOUT_NOTE}"
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — ${IN_SCOPE_N} script(s) parse under their declared shell (${C2_CHECKED} sh-shebang script(s) verified under sh -n)"
exit 0
