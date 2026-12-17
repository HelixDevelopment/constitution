#!/usr/bin/env bash
# scripts/custody/guards/con120_select_sample_unparseable_tristate_live.sh
#
# Purpose : LIVE regression guard for CON-120 — `select_sample.py` lost the
#           `retroactive_state` TRI-STATE ("retroactive" | "normal" |
#           "unparseable"). The pre-fix classifier folded a corrupt timestamp
#           into "normal" (`except Exception: return False`), so an item whose
#           Opened/closure `created_at` cannot be parsed was silently KEPT as a
#           usable duration sample instead of being excluded WITH a stated
#           reason (§11.4.201(6): a null read as data).
#
#           The defect is a property of a REAL interpreter's DECISION on a real
#           input, not of the source text: both revisions import cleanly and
#           both exit 0, so nothing about the exit code can see it. The honest
#           observation is to run the DEPLOYED module as a python3 process and
#           read the exclusion map its own `classify_exclusions` produces for a
#           history carrying an unparseable timestamp (§11.4.292).
#
#           Two-sided on purpose (§11.4.273): L2 proves the same artifact DOES
#           classify a genuinely retroactive registration (so L1's silence is
#           not a classifier that never flags anything), and L3 proves a normal
#           item stays usable (so L1's finding is caused by the tri-state, not
#           by a classifier that excludes everything).
#
# Usage   : con120_select_sample_unparseable_tristate_live.sh [--artifact <path>]
#           --artifact   the select_sample.py under test. Default: this
#                        repository's scripts/fastcycle/cycle/select_sample.py.
#                        The CON-120 custody pair points this at the artifact the
#                        live deployment target has installed, so the guard runs
#                        the DEPLOYED bytes.
#
# Inputs  : the artifact file; python3. The histories are built by this guard --
#           they are real inputs to the real classifier, not stand-ins for it.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id.
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (artifact absent, python3 missing, or the
#           module cannot be loaded at all), where a PASS would be a bluff.
# Side-effects: none; the artifact is imported read-only, nothing is written.
# Deps    : bash, python3 (3.9+).
# Cross-refs: CON-120 (the defect; §11.4.292 reproduction, landed at 1113e352 —
#           the commit whose PARENT is the pre-fix artifact the RED run
#           deploys); scripts/fastcycle/cycle/select_sample.py
#           (`retroactive_state`, `UNPARSEABLE_REASON`, `classify_exclusions`);
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and
#           its per-item DATA row); §11.4.115(F), §11.4.50, §11.4.201(6),
#           §11.4.226(1)/(2), §11.4.273, §11.4.289(D), §11.4.292.
# Classification: universal (§11.4.17) — the artifact path is the only project
#           literal, and it is a parameter.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Resolved by the ONE shared resolver (§11.4.251), never by a copied
# line: $CUSTODY_GUARD_REPO wins, then `git rev-parse --show-toplevel`
# of this guard, then the guard's own relative fallback (a live-target
# deployment root is not a git work tree). See guard_paths.sh.
# Out of the box for EVERY consumer project: an override names the tree, so
# the resolver is loaded from THERE when this guard is invoked from a copy
# outside the repository; otherwise from beside the guard (§11.4.35).
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/fastcycle/cycle/select_sample.py}"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,50p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing; the classifier is a python program"; exit 2; }

# The live observation: import the DEPLOYED artifact by path and read the
# exclusion map its own classify_exclusions returns for three real histories.
OUT="$(python3 -I - "$ARTIFACT" <<'PY' 2>&1
import importlib.util
import json
import sys

path = sys.argv[1]
spec = importlib.util.spec_from_file_location("deployed_select_sample", path)
if spec is None or spec.loader is None:
    print("LOAD-FAIL cannot build an import spec for the artifact")
    raise SystemExit(2)
mod = importlib.util.module_from_spec(spec)
try:
    spec.loader.exec_module(mod)
except Exception as exc:  # a module that cannot load cannot be observed
    print("LOAD-FAIL %s: %s" % (type(exc).__name__, exc))
    raise SystemExit(2)


def history(opened_at, closed_at):
    """A real item_history shape: an Opened db_write and one terminal closure."""
    return [
        {"event_type": "Opened", "created_at": opened_at, "on_date": "2026-01-01"},
        {"event_type": "Fixed", "created_at": closed_at, "on_date": "2026-01-02"},
    ]


cases = {
    # L1 the defect: the timestamps cannot be parsed, so the gap -- and with it
    # the item's usability as a duration sample -- is not computable.
    "unparseable": history("not-a-timestamp", "2026-01-02T00:00:00"),
    # L2 positive control: a genuine retroactive registration (Opened ->
    # closure 5 s later) must still be flagged.
    "retroactive": history("2026-01-01T00:00:00", "2026-01-01T00:00:05"),
    # L3 negative control: a normal one-hour duration must stay usable.
    "normal": history("2026-01-01T00:00:00", "2026-01-01T01:00:00"),
}

histories = {"X-" + name: hist for name, hist in cases.items()}
candidates = set(histories)
try:
    exclusions = mod.classify_exclusions(histories, candidates, 10)
except Exception as exc:
    # The pre-fix artifact raises here only if the whole classifier is gone;
    # report it as the defect it is rather than as an environment error.
    print("CLASSIFY-FAIL %s: %s" % (type(exc).__name__, exc))
    raise SystemExit(0)

print("RESULT " + json.dumps({k: exclusions.get(k) for k in sorted(candidates)}))
PY
)"; RC=$?

if [ "$RC" -eq 2 ]; then
    echo "VERDICT: FAIL the artifact could not be loaded as a python module (rc 2): $(printf '%s' "$OUT" | head -2 | tr '\n' ' ')"
    exit 2
fi

pass=0; fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

line="$(printf '%s\n' "$OUT" | grep -m1 '^RESULT ' || true)"
if [ -z "$line" ]; then
    bad "L0: the deployed classifier produced no exclusion map" "$(printf '%s' "$OUT" | head -2 | tr '\n' ' ')"
    echo ""
    echo "VERDICT: FAIL (the control needle is blind: no decision was observed)"
    exit 1
fi

field() { printf '%s' "$line" | sed 's/^RESULT //' | python3 -I -c '
import json,sys
d=json.load(sys.stdin)
v=d.get(sys.argv[1])
print("" if v is None else v)
' "X-$1"; }

UNP="$(field unparseable)"
if printf '%s' "$UNP" | grep -qi 'unparseable'; then
    ok "L1: the DEPLOYED classifier excludes the unparseable-timestamp item WITH the stated reason (${UNP}), so a corrupt timestamp is never silently kept as a usable duration sample"
else
    bad "L1: the unparseable-timestamp item got exclusion reason '${UNP:-<none>}' -- the pre-fix classifier folded 'unparseable' into 'normal', so a corrupt-timestamp item stayed in the duration statistics without a reason (the CON-120 defect)"
fi

RET="$(field retroactive)"
if printf '%s' "$RET" | grep -qi 'retroactive'; then
    ok "L2: positive control -- a genuine retroactive registration (5 s gap) is still flagged (${RET}), so L1's finding is not a classifier that never flags anything"
else
    bad "L2: a 5 s Opened->closure gap was not flagged as retroactive (got '${RET:-<none>}') -- this artifact cannot classify at all, so L1 proves nothing"
fi

NRM="$(field normal)"
if [ -z "$NRM" ]; then
    ok "L3: negative control -- a normal one-hour duration stays usable (no exclusion reason), so L1's finding is caused by the tri-state, not by a classifier that excludes every item"
else
    bad "L3: a normal one-hour duration was excluded ('${NRM}') -- the classifier excludes too much, so L1's exclusion cannot be attributed to the tri-state"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; python3 $(python3 -I -c 'import sys;print("%d.%d"%sys.version_info[:2])'), artifact $(sha256sum "$ARTIFACT" | cut -d' ' -f1))"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
