#!/usr/bin/env bash
# scripts/custody/guards/con235_excl_lock_symlink_live.sh
#
# Purpose : LIVE regression guard for CON-235 — `--accept-excluded-change`
#           REPLACED a symlinked excluded-set lock (and wrote beside it) instead
#           of refusing, so an acceptance of the excluded set could be recorded
#           in a place git history never shows. The defect is a property of the
#           real engine's DECISION on a real filesystem object, not of a comment:
#           this guard imports the DEPLOYED engine as a python3 module and calls
#           `excl_accept` against a real git repository fixture whose lock is a
#           real symlink, then reads what the engine did to that symlink.
#
#           Two-sided by construction (§11.4.201(1)). L1 asserts the refusal;
#           C1 is the CONTROL NEEDLE: the very same call, on the very same
#           fixture, with a REGULAR lock file, MUST be accepted and MUST append
#           its `# accepted` line. A guard that only asserted "raises" would
#           pass on an engine whose `excl_accept` refuses everything, so the
#           positive control is what makes the RED leg mean something.
#
# Usage   : con235_excl_lock_symlink_live.sh [--artifact <run_full_suite.py>]
#           --artifact  the engine under test (default: this repository's
#                       scripts/full_suite/run_full_suite.py). The custody pair
#                       points this at the file the live target has installed.
#
# Inputs  : the engine; python3; git; mktemp.
# Outputs : one PASS/FAIL line per assertion plus a final VERDICT: line, each
#           carrying its own case id (§11.4.50 verdict signatures). Nothing about
#           the run's temporary paths is printed, so three iterations are
#           byte-identical.
# Exit    : 0 every live observation passed | 1 an observation failed | 2 the
#           artifact or a dependency is unusable — a PASS would be a bluff.
# Side-effects: one mktemp station under $TMPDIR, removed through `safe_rm_rf`
#           (§11.4.287). The git fixture lives only inside that station.
# Deps    : bash, python3, git, mktemp, the repo's scripts/lib/safe_rm.sh.
# Cross-refs: CON-235 (the defect), the fix commit 480f335c and its pre-fix
#           revision 480f335c^, `excl_accept` of scripts/full_suite/run_full_suite.py,
#           scripts/custody/probes/live_artifact_probe.sh and live_items.tsv,
#           docs/scripts/con235_excl_lock_symlink_live.md (the §11.4.18 guide);
#           §11.4.115(F), §11.4.50, §11.4.201, §11.4.226, §11.4.289(D),
#           §11.4.292, §11.4.287.
# Classification: universal (§11.4.17) — the subject and the fixture are
#           arguments/defaults of this file, not project literals elsewhere.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO_DEFAULT="${CUSTODY_GUARD_REPO:-$(cd "$HERE/../../.." && pwd)}"
ARTIFACT="${REPO_DEFAULT}/scripts/full_suite/run_full_suite.py"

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
for bin in python3 git; do
    command -v "$bin" >/dev/null 2>&1 || { echo "VERDICT: FAIL $bin is missing"; exit 2; }
done

SAFE_RM="${REPO_DEFAULT}/scripts/lib/safe_rm.sh"
[ -f "$SAFE_RM" ] || { echo "VERDICT: FAIL the sanctioned delete helper is absent: $SAFE_RM"; exit 2; }
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con235-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# ── E0 control needle: this really is the engine, with the function under test ─
if grep -q '^def excl_accept(' "$ARTIFACT" && grep -q '^class Fatal' "$ARTIFACT"; then
    ok "E0: control needle -- the artifact declares class Fatal and def excl_accept, so it is the engine under test"
else
    bad "E0: the artifact declares no 'def excl_accept'/'class Fatal' -- refusing rather than grading a file that is not the subject"
fi

# ── the fixture: a real git repository with a committed operator roster ────────
# `excl_accept` reads the roster through read_roster(), which requires the file to
# be TRACKED and equal to HEAD, so the fixture is a real repository, not a
# directory pretend (the engine's own precondition, not this guard's).
FIXTURE="${STATION}/repo"
mkdir -p "${FIXTURE}/config" || { echo "VERDICT: FAIL could not build the fixture"; exit 2; }
printf '# operators\nop1\tOperator One\n' >"${FIXTURE}/config/full_suite_operators.roster" || {
    echo "VERDICT: FAIL could not write the roster"; exit 2; }
GIT_ENV=(env GIT_AUTHOR_NAME=fixture GIT_AUTHOR_EMAIL=fixture@example.invalid
             GIT_COMMITTER_NAME=fixture GIT_COMMITTER_EMAIL=fixture@example.invalid
             GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null)
"${GIT_ENV[@]}" git init -q "$FIXTURE" >/dev/null 2>&1 &&
"${GIT_ENV[@]}" git -C "$FIXTURE" add -A >/dev/null 2>&1 &&
"${GIT_ENV[@]}" git -C "$FIXTURE" commit -qm roster >/dev/null 2>&1 || {
    echo "VERDICT: FAIL could not commit the fixture roster"; exit 2; }

# ── the observation program: three scenarios, one stable line each ─────────────
# `symlink`   the lock is a symlink to a regular file (relative link)
# `dangling`  the lock is a symlink to a name that does not exist
# `regular`   the CONTROL: the lock is a regular file
OBS="${STATION}/observe.py"
cat >"$OBS" <<'PY' || { echo "VERDICT: FAIL could not write the observation program"; exit 2; }
import importlib.util
import os
import sys

artifact, fixture, scenario = sys.argv[1], sys.argv[2], sys.argv[3]

spec = importlib.util.spec_from_file_location("custody_subject_engine", artifact)
module = importlib.util.module_from_spec(spec)
try:
    spec.loader.exec_module(module)
except Exception as exc:                     # noqa: BLE001 - reported, not swallowed
    print("outcome=import-failed detail=%s" % type(exc).__name__)
    sys.exit(0)

config = os.path.join(fixture, "config")
lock = os.path.join(config, "full_suite_excluded.lock")
target = os.path.join(fixture, "lock_target.tab")
roster = os.path.join(config, "full_suite_operators.roster")
if os.path.lexists(lock):
    os.remove(lock)
if scenario in ("symlink", "dangling"):
    with open(target, "w") as handle:
        handle.write("original target bytes\n")
    if scenario == "dangling":
        os.remove(target)
    os.symlink(os.path.basename(target), lock)
else:
    with open(lock, "w") as handle:
        handle.write("# reviewable excluded set\n")
target_before = None
if scenario == "symlink":
    with open(target, "rb") as handle:
        target_before = handle.read()

rows = [("scripts/a.sh", "sh", "excluded", 0, 0, 0, "note one")]
# ONE call per scenario: the code and the message are read off the SAME outcome,
# so a refusal cannot be produced by one attempt and explained by another.
raised = "none"
message = ""
try:
    module.excl_accept(fixture, lock, rows, "op1", roster)
except module.Fatal as exc:
    raised = str(getattr(exc, "code", "?"))
    message = str(exc)
except Exception as exc:                     # noqa: BLE001 - a subclass change must be visible
    raised = "other:%s" % type(exc).__name__
    message = str(exc)

fields = [
    "scenario=%s" % scenario,
    "raised=%s" % raised,
    "still_symlink=%d" % (1 if os.path.islink(lock) else 0),
    "mentions_symlink=%d" % (1 if "symlink" in message else 0),
]
if scenario == "symlink":
    if os.path.isfile(target):
        with open(target, "rb") as handle:
            fields.append("target_unchanged=%d" % (1 if handle.read() == target_before else 0))
    else:
        fields.append("target_unchanged=0")
if scenario == "regular":
    text = ""
    if os.path.isfile(lock):
        with open(lock, encoding="utf-8", errors="replace") as handle:
            text = handle.read()
    fields.append("accepted_line=%d" % (1 if "# accepted " in text else 0))
print("outcome=ok " + " ".join(fields))
PY

run_scenario() { # $1 scenario -> prints the observation line
    python3 -I "$OBS" "$ARTIFACT" "$FIXTURE" "$1" 2>&1
}
field() { # $1 line, $2 key -> value
    printf '%s\n' "$1" | tr ' ' '\n' | sed -n "s/^$2=//p" | tail -1
}

# ── C1: control needle -- a REGULAR lock is accepted and the acceptance lands ──
line="$(run_scenario regular)"
if [ "$(field "$line" outcome)" = ok ] &&
   [ "$(field "$line" raised)" = none ] &&
   [ "$(field "$line" accepted_line)" = 1 ]; then
    ok "C1: control needle -- on a regular lock file the same call is ACCEPTED and appends its '# accepted' line, so the RED leg below grades the symlink branch and not a broken harness"
else
    bad "C1: control needle -- a regular lock file was not accepted (${line}) -- without it the refusal below proves nothing"
fi

# ── L1: the defect -- a symlinked lock must be REFUSED, and left untouched ────
line="$(run_scenario symlink)"
if [ "$(field "$line" raised)" = 3 ] &&
   [ "$(field "$line" still_symlink)" = 1 ] &&
   [ "$(field "$line" target_unchanged)" = 1 ] &&
   [ "$(field "$line" mentions_symlink)" = 1 ]; then
    ok "L1: a symlinked excluded-set lock is REFUSED (exit code 3) naming the symlink, the link survives and its target bytes are unchanged"
else
    bad "L1: a symlinked excluded-set lock was not refused as CON-235 requires (${line}) -- the acceptance replaced the link instead of failing closed"
fi

# ── L2: a DANGLING symlink is refused too (CON-235: 'dangling or not') ────────
line="$(run_scenario dangling)"
if [ "$(field "$line" raised)" = 3 ] && [ "$(field "$line" still_symlink)" = 1 ]; then
    ok "L2: a DANGLING symlinked lock is refused (exit code 3) and the link is left in place"
else
    bad "L2: a dangling symlinked lock was not refused as CON-235 requires (${line})"
fi

echo "ARTIFACT_SHA256: $(python3 -I -c 'import hashlib,sys;print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$ARTIFACT")"
if [ "$fail" -eq 0 ]; then echo "VERDICT: PASS"; exit 0; fi
echo "VERDICT: FAIL ($fail of $((pass + fail)) observations failed)"; exit 1
