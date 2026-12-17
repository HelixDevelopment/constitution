#!/usr/bin/env bash
# scripts/custody/guards/con015_census_jq_indirection_live.sh
#
# Purpose : LIVE regression guard for CON-015 (env census F-EC1) — the gate env
#           census disarmed a quoted region whenever the word `jq` appeared
#           anywhere in the file, so a jq program reached by INDIRECTION
#           (`"${JQ_BIN:-jq}"`, `cmd=jq; "$cmd"`, an absolute path, a wrapper
#           function, an array element, a function's stdout, a pipeline that
#           continues on the next line, a variable passed to an unknown command,
#           a variable never expanded, a generated program file) went UNREPORTED:
#           a whole-environment jq read (`env |` inside that program) left the
#           census silently quiet. The defect is the real census module's DECISION
#           on a real file, so this guard runs the DEPLOYED census as a real
#           python3 process over real fixture files and reads its own verdict row.
#
#           Two-sided by construction (§11.4.201(1)): N0 is the control needle
#           (plain `jq -n 'env | keys'` MUST fire, in both polarities, proving the
#           instrument sees jq code at all) and Q1/Q5/Q6 are the golden-FALSE
#           carriers (a python -c program, a `bash -c` program and a generated
#           script that is not jq code MUST stay quiet, so an "arm everything"
#           engine cannot pass this guard either).
#
# Usage   : con015_census_jq_indirection_live.sh [--artifact <gate_env_census.py>]
#           --artifact  the census module under test (default: this repository's
#                       scripts/gates/lib/gate_env_census.py). The custody pair
#                       points this at the file the live target has installed.
#
# Inputs  : the census module; python3; mktemp.
# Outputs : one PASS/FAIL line per assertion plus a final VERDICT: line, each
#           carrying its own case id (§11.4.50 verdict signatures). No temporary
#           path is printed, so three iterations are byte-identical.
# Exit    : 0 every live observation passed | 1 an observation failed | 2 the
#           artifact or a dependency is unusable — a PASS would be a bluff.
# Side-effects: one mktemp station under $TMPDIR, removed through `safe_rm_rf`
#           (§11.4.287). The census writes nothing; it only reads the fixtures.
# Deps    : bash, python3, mktemp, the repo's scripts/lib/safe_rm.sh.
# Cross-refs: CON-015 (the defect), the fix commit e37aa4bd and its pre-fix
#           revision e37aa4bd^, `census()` of scripts/gates/lib/gate_env_census.py,
#           tests/gates/test_gate_env_census_jq_regions.sh (the source of every
#           fixture shape below), scripts/custody/probes/live_artifact_probe.sh
#           and live_items.tsv, docs/scripts/con015_census_jq_indirection_live.md
#           (the §11.4.18 guide); §11.4.115(F), §11.4.50, §11.4.201, §11.4.226,
#           §11.4.273, §11.4.289(D), §11.4.292, §11.4.287.
# Classification: universal (§11.4.17) — the subject and the fixtures are
#           arguments/defaults of this file, not project literals elsewhere.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO_DEFAULT="${CUSTODY_GUARD_REPO:-$(cd "$HERE/../../.." && pwd)}"
ARTIFACT="${REPO_DEFAULT}/scripts/gates/lib/gate_env_census.py"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,45p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing"; exit 2; }

SAFE_RM="${REPO_DEFAULT}/scripts/lib/safe_rm.sh"
[ -f "$SAFE_RM" ] || { echo "VERDICT: FAIL the sanctioned delete helper is absent: $SAFE_RM"; exit 2; }
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
STATION="$(mktemp -d "${TMPDIR:-/tmp}/con015-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# ── E0 control needle: this really is the census module ───────────────────────
if grep -q '^def census(' "$ARTIFACT" && grep -q 'jq-env' "$ARTIFACT"; then
    pass=$((pass + 1))
    printf 'PASS %s\n' "E0: control needle -- the artifact declares def census() and the jq-env row, so it is the census under test"
else
    fail=$((fail + 1))
    printf 'FAIL %s | %s\n' "E0: the artifact declares no 'def census('/'jq-env'" "refusing rather than grading a file that is not the subject"
fi

# ── the observation: run the DEPLOYED census once per fixture ─────────────────
# The census reports a whole-environment jq read as a `jq-env<TAB>indirect<TAB>line`
# row; `--root` is the sandbox the fixture lives in. This is the module's own CLI
# (tests/gates/test_gate_env_census_jq_regions.sh drives it exactly this way).
FIXTURES="${STATION}/fixtures"
mkdir -p "$FIXTURES" || { echo "VERDICT: FAIL could not build the fixture root"; exit 2; }

observe() { # $1 case id, $2 expect(fire|quiet), $3 description; body on stdin
    local id="$1" want="$2" desc="$3" f="${FIXTURES}/${1}.sh" out rc got
    cat >"$f" || { fail=$((fail + 1)); printf 'FAIL %s | could not write the fixture\n' "$id"; return; }
    out="$(python3 -I "$ARTIFACT" --root "$FIXTURES" "$f" 2>&1)"; rc=$?
    if [ "$rc" -ne 0 ]; then
        fail=$((fail + 1))
        printf 'FAIL %s %s | census exited %s: %s\n' "$id" "$desc" "$rc" "$(printf '%s' "$out" | tail -n 1)"
        return
    fi
    if printf '%s\n' "$out" | grep -qP '\tjq-env\tindirect\t'; then got=fire; else got=quiet; fi
    if [ "$got" = "$want" ]; then
        pass=$((pass + 1)); printf 'PASS %s %s (want=%s got=%s)\n' "$id" "$desc" "$want" "$got"
    else
        fail=$((fail + 1)); printf 'FAIL %s %s | want=%s got=%s\n' "$id" "$desc" "$want" "$got"
    fi
}

# ── N0: the control needle -- a plain jq program MUST fire ────────────────────
observe N0 fire "control needle: a plain jq program is reported" <<'EOF'
jq -n 'env | keys'
EOF

# ── L1: the eleven CON-015 indirection shapes MUST all fire ───────────────────
observe A1 fire "jq through a \${JQ_BIN:-jq} default" <<'EOF'
"${JQ_BIN:-jq}" -n 'env | keys'
EOF
observe A1b fire "jq reached through a command variable" <<'EOF'
cmd=jq
"$cmd" -n 'env | keys'
EOF
observe A1c fire "jq reached by an absolute path" <<'EOF'
/usr/bin/jq -n 'env | keys'
EOF
observe A1d fire "jq through a wrapper function name" <<'EOF'
run_jq() { jq "$@"; }
run_jq -n 'env | keys'
EOF
observe A2 fire "jq program held in an array" <<'EOF'
args=(-n 'env | keys')
jq "${args[@]}"
EOF
observe A3 fire "program returned by a function" <<'EOF'
prog() { echo 'env | keys'; }
jq -n "$(prog)"
EOF
observe A4 fire "pipeline continued with a trailing bar" <<'EOF'
echo 'env | keys' |
  xargs -I{} jq -n {}
EOF
observe A5 fire "region in a variable passed to an unknown command" <<'EOF'
P='env | keys'
run_tool "$P"
jq -e . "$0" >/dev/null
EOF
observe A5b fire "region in a variable that is never expanded" <<'EOF'
P='env | keys'
jq -n --version
EOF
observe A6 fire "generated program file later read by jq" <<'EOF'
cat >"$d/p.q" <<'X'
env | keys
X
jq -n -f "$d/p.q"
EOF

# ── L2: the golden-FALSE carriers MUST stay quiet (no "arm everything" pass) ──
observe Q1 quiet "python -c program stays quiet" <<'EOF'
python3 -c 'import re; re.match("(env|x)", "env | y")'
jq -e . "$0" >/dev/null
EOF
observe Q5 quiet "bash -c program stays quiet" <<'EOF'
bash -c 'env | sort' >/dev/null
jq -e . "$0" >/dev/null
EOF
observe Q6 quiet "generated non-jq script stays quiet" <<'EOF'
cat >"$d/fake_tool" <<'X'
env | sed -n 's/^GIT_//p'
X
jq -e . "$0" >/dev/null
EOF

echo "ARTIFACT_SHA256: $(python3 -I -c 'import hashlib,sys;print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$ARTIFACT")"
if [ "$fail" -eq 0 ]; then echo "VERDICT: PASS"; exit 0; fi
echo "VERDICT: FAIL ($fail of $((pass + fail)) observations failed)"; exit 1
