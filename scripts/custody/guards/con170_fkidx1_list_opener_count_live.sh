#!/usr/bin/env bash
# scripts/custody/guards/con170_fkidx1_list_opener_count_live.sh
#
# Purpose : LIVE regression guard for CON-170 — `fkidx1.parse_lists` counted only
#           full `static BULK_*_NAMES = [ ... ];` MATCHES and never counted the
#           OPENERS. With `re.DOTALL` and a lazy body, a COMMENTED-OUT opener
#           that has no closer merges with the real declaration into ONE match,
#           so the "occurs exactly once" anchor check stayed silent while TWO
#           declarations existed and the edit landed inside the merged span.
#
#           The defect is a property of a REAL interpreter's DECISION on a real
#           `db/index.js` input: both revisions load cleanly, so no exit code
#           sees it. The honest observation is to run the DEPLOYED patch module
#           as a python3 process and read whether its own `parse_lists` REFUSES
#           an input carrying a commented opener (§11.4.292).
#
#           Two-sided on purpose (§11.4.273): L2 proves the same artifact still
#           ACCEPTS a clean `db/index.js` (so L1's refusal is a real anchor
#           check and not a function that refuses everything), and L3 proves the
#           refusal reason L1 relies on is distinguishable from the
#           "declaration missing" refusal.
#
# Usage   : con170_fkidx1_list_opener_count_live.sh [--artifact <path>]
#           --artifact   the fkidx1.py under test. Default: this repository's
#                        scripts/codegraph/runner_patches/fkidx1.py. The
#                        CON-170 custody pair points this at the artifact the
#                        live deployment target has installed, so the guard runs
#                        the DEPLOYED bytes (its sibling package must travel with
#                        it: `scripts/codegraph` is the row's mirror).
#
# Inputs  : the artifact file; python3. The `db/index.js` texts are built by this
#           guard -- they are real inputs to the real parser.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line.
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (artifact absent, python3 missing, the
#           module or its sibling package cannot be loaded), where a PASS would
#           be a bluff.
# Side-effects: none; the module is imported read-only, nothing is written.
# Deps    : bash, python3 (3.9+).
# Cross-refs: CON-170 (the defect; landed at ff5f6e16 — the commit whose PARENT
#           is the pre-fix artifact the RED run deploys);
#           scripts/codegraph/runner_patches/fkidx1.py (`parse_lists`,
#           `Refuse`); scripts/codegraph/runner_patches/common.py;
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and its
#           per-item DATA row); §11.4.115(F), §11.4.50, §11.4.201(6),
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
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/codegraph/runner_patches/fkidx1.py}"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,48p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing; the parser is a python program"; exit 2; }

# The deployed module imports its sibling `common` package-relative, so the
# package root is derived from the artifact's own location, never assumed.
OUT="$(python3 -I - "$ARTIFACT" <<'PY' 2>&1
import importlib
import json
import os
import sys

artifact = os.path.abspath(sys.argv[1])
patches_dir = os.path.dirname(artifact)          # .../codegraph/runner_patches
codegraph_dir = os.path.dirname(patches_dir)     # .../codegraph
scripts_dir = os.path.dirname(codegraph_dir)     # .../scripts
pkg_root = os.path.dirname(scripts_dir)          # the deployment root
if not os.path.isfile(os.path.join(patches_dir, "__init__.py")):
    print("LOAD-FAIL no runner_patches package beside the artifact: %s" % patches_dir)
    raise SystemExit(2)
sys.path.insert(0, scripts_dir)
pkg = os.path.basename(codegraph_dir)
try:
    mod = importlib.import_module("%s.runner_patches.fkidx1" % pkg)
except Exception as exc:
    print("LOAD-FAIL %s: %s" % (type(exc).__name__, exc))
    raise SystemExit(2)

LISTS = (
    "static BULK_PARSE_INDEX_NAMES = ['idx_a'];\n"
    "static BULK_REF_INDEX_NAMES = ['idx_b'];\n"
    "static BULK_EDGE_INDEX_NAMES = ['idx_c'];\n"
)
# A real upstream shape that carries a commented-out copy of one declaration
# ABOVE the real one: no closer on the commented line, so a DOTALL lazy match
# swallows both into one span.
COMMENTED = "// static BULK_PARSE_INDEX_NAMES = [\n" + LISTS
# A real upstream shape whose declaration genuinely disappeared.
MISSING = (
    "static BULK_REF_INDEX_NAMES = ['idx_b'];\n"
    "static BULK_EDGE_INDEX_NAMES = ['idx_c'];\n"
)


def decide(text):
    """Run the DEPLOYED parser on one real input; return (kind, detail)."""
    try:
        got = mod.parse_lists(text)
    except Exception as exc:
        return type(exc).__name__, str(exc)
    return "ACCEPTED", json.dumps(sorted(got))


print("RESULT " + json.dumps({
    "commented": list(decide(COMMENTED)),
    "clean": list(decide(LISTS)),
    "missing": list(decide(MISSING)),
}))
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
    bad "L0: the deployed parser produced no decision" "$(printf '%s' "$OUT" | head -2 | tr '\n' ' ')"
    echo ""
    echo "VERDICT: FAIL (the control needle is blind: no decision was observed)"
    exit 1
fi

field() { printf '%s' "$line" | sed 's/^RESULT //' | python3 -I -c '
import json,sys
kind, detail = json.load(sys.stdin)[sys.argv[1]]
print(kind + "\t" + detail)
' "$1"; }

IFS=$'\t' read -r C_KIND C_DETAIL <<<"$(field commented)"
IFS=$'\t' read -r K_KIND K_DETAIL <<<"$(field clean)"
IFS=$'\t' read -r M_KIND M_DETAIL <<<"$(field missing)"

if printf '%s' "$C_DETAIL" | grep -q 'do not occur exactly once'; then
    ok "L1: the DEPLOYED parser REFUSES a db/index.js carrying a commented opener above the real declaration (${C_KIND}: ${C_DETAIL:0:120}), so the edit can never land inside a merged span"
else
    bad "L1: a commented opener above the real declaration was not refused as a doubly-declared anchor (${C_KIND}: ${C_DETAIL:0:160}) -- counting full matches alone lets the commented copy merge with the real list, so the patch edits the merged span (the CON-170 defect)"
fi

if [ "$K_KIND" = "ACCEPTED" ]; then
    ok "L2: positive control -- a clean db/index.js with all three declarations is still ACCEPTED (${K_DETAIL:0:80}), so L1's refusal is an anchor check and not a parser that refuses everything"
else
    bad "L2: a clean db/index.js was refused (${K_KIND}: ${K_DETAIL:0:160}) -- this artifact cannot accept valid input, so L1's refusal proves nothing"
fi

if printf '%s' "$M_DETAIL" | grep -q 'not found/empty'; then
    ok "L3: the missing-declaration refusal is a DISTINCT reason from L1's anchor-count refusal, so L1's finding cannot be produced by the shape check alone"
else
    bad "L3: a db/index.js missing a declaration was not refused with the missing-declaration reason (${M_KIND}: ${M_DETAIL:0:160}) -- the refusal reasons are not distinguishable, so L1 cannot be attributed to the opener count"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; python3 $(python3 -I -c 'import sys;print("%d.%d"%sys.version_info[:2])'), artifact $(sha256sum "$ARTIFACT" | cut -d' ' -f1))"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
