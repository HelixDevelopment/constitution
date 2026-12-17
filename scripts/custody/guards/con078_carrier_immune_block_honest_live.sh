#!/usr/bin/env bash
# scripts/custody/guards/con078_carrier_immune_block_honest_live.sh
#
# Purpose : LIVE regression guard for CON-078 — the CARRIER_IMMUNE block in
#           scripts/multitrack/test_multitrack_sessions_pid_status.sh OVERCLAIMED:
#           it listed `claude ... --output-format stream-json` among the "build
#           word" carriers and implied both patterns were load-bearing, while the
#           WORKER half was measured to be an EQUIVALENT MUTANT on the path this
#           test drives (deleting only the worker pattern left every leg GREEN).
#           The item's acceptance criterion is the accuracy of that comment, so
#           this guard reads the block out of the deployed artifact and grades
#           exactly the claims the item names.
#
#           Discrimination (why this is not decoration, §1.1): the pre-fix artifact
#           (`git:ff5f6e16^:scripts/multitrack/test_multitrack_sessions_pid_status.sh`)
#           carries the overclaim and none of the honesty clauses — measured, not
#           assumed — so L2/L3/L4 fail on it while L1 (the block is present and
#           mentions `pgrep -f`) passes on both, which is the accept-direction
#           needle that this parser found the real block. The current file states
#           that the worker half is an equivalent mutant on this path, that the
#           build half IS load-bearing, and names the `carrier-mut` leg that proves
#           the block earns its place, so the same assertions pass.
#
#           Layer (§11.4.226(1)): a process-doc Task (review R2-8, nit) whose whole
#           acceptance criterion is the wording of one comment block, so the floor
#           is `source` and a source-class oracle is the class-matched layer. This
#           guard claims NOTHING about the test's runtime behaviour — CON-096's and
#           CON-078's neighbouring items own that; this one keeps the comment from
#           drifting back into an overclaim, which is the defect that was closed.
#
# Usage   : con078_carrier_immune_block_honest_live.sh [--artifact <test script>]
#           --artifact  the test script under test. Default: this repository's
#                       scripts/multitrack/test_multitrack_sessions_pid_status.sh.
#                       The custody pair points this at the file the source sandbox
#                       materialised (pre-fix blob for RED, working tree for the
#                       control/GREEN).
#
# Inputs  : the artifact file; python3 (3.9+).
# Outputs : one PASS/FAIL line per assertion plus a final VERDICT: line; every
#           verdict-bearing line carries only its case id, so the harness's verdict
#           signature is byte-identical across iterations (§11.4.50).
# Exit    : 0 every observation passed | 1 an observation failed | 2 the artifact
#           is unusable or holds no CARRIER_IMMUNE block to grade (grading nothing
#           and reporting PASS would be a bluff).
# Side-effects: none — read-only, no temporary directory (§11.4.287).
# Deps    : bash, python3 (3.9+).
# Cross-refs: CON-078 (the item; review R2-8), the subject
#           scripts/multitrack/test_multitrack_sessions_pid_status.sh, its pre-fix
#           revision ff5f6e16^, the mutation leg the block must keep naming
#           (scripts/multitrack/test_multitrack_redpin_mutations.sh, `carrier-mut`),
#           docs/scripts/con078_carrier_immune_block_honest_live.md (the §11.4.18
#           guide); §11.4.115(F), §11.4.50, §11.4.201(7)(b), §11.4.226(1),
#           §11.4.273, §11.4.6 (an equivalent mutant must not be sold as a guard).
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value and it is a parameter.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO_DEFAULT="$(cd "$HERE/../../.." && pwd)"
ARTIFACT="${REPO_DEFAULT}/scripts/multitrack/test_multitrack_sessions_pid_status.sh"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,64p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing"; exit 2; }

python3 -I - "$ARTIFACT" <<'PY'
import re
import sys

path = sys.argv[1]
try:
    with open(path, encoding="utf-8", errors="strict") as handle:
        text = handle.read()
except OSError as exc:
    print("VERDICT: FAIL cannot read the artifact: %s" % exc)
    raise SystemExit(2)
except UnicodeDecodeError as exc:
    print("VERDICT: FAIL the artifact is not decodable text: %s" % exc)
    raise SystemExit(2)

pass_n = 0
fail_n = 0


def ok(case):
    global pass_n
    pass_n += 1
    print("PASS %s" % case)


def bad(case, why):
    global fail_n
    fail_n += 1
    print("FAIL %s | %s" % (case, why))


# ── extract the ONE CARRIER_IMMUNE block ───────────────────────────────────
# The block is delimited by its own markers, which the mutation leg
# (`carrier-mut`) also keys on; extracting by them means this guard grades the
# same bytes that leg deletes.
blocks = re.findall(
    r"^# >>CARRIER_IMMUNE[^\n]*\n(.*?)^# <<CARRIER_IMMUNE[^\n]*$",
    text, flags=re.S | re.M)
if len(blocks) != 1:
    print("FAIL N1-single-carrier-immune-block | expected exactly 1 CARRIER_IMMUNE block, found %d; there is nothing to grade" % len(blocks))
    print("VERDICT: FAIL")
    raise SystemExit(2)

block = blocks[0]
# The block is a shell COMMENT: every line opens with `#`. Strip the comment
# marker (and the one space after it) BEFORE flattening, so a clause that wraps
# across two comment lines is read as the one sentence it is written as; without
# this, `The build half IS` / `load-bearing` would be split by a `#` character
# and the guard would report a present fact as absent — the §11.4.201(7)(c)
# instrument-path failure mode.
flat = " ".join(re.sub(r"(?m)^\s*#\s?", "", block).split())

# ── N1: the block's own substance is visible to this parser ────────────────
# `pgrep -f` is what the whole block is about and appears in BOTH artifacts.
if "pgrep -f" in flat:
    ok("N1-block-substance-visible")
else:
    print("FAIL N1-block-substance-visible | the block does not mention `pgrep -f`; the parser is reading the wrong text, so this run proves nothing")
    print("VERDICT: FAIL")
    raise SystemExit(2)

# ── L2 (discriminating): the overclaim is gone ────────────────────────────
# The block used to present `claude ... --output-format stream-json` as one of the
# build-word carriers. Only the measured carrier word belongs there, so the
# stream-json shape must no longer be claimed as a builder.
if "output-format stream-json" in flat:
    bad("L2-overclaim-removed", "the block still presents `claude ... --output-format stream-json` as a build-word carrier (review R2-8)")
else:
    ok("L2-overclaim-removed")

# ── L3 (discriminating): the worker half is labelled an equivalent mutant ──
if re.search(r"worker half is an equivalent mutant", flat, re.I):
    ok("L3-worker-half-equivalent-mutant")
else:
    bad("L3-worker-half-equivalent-mutant", "the block does not state that the WORKER half is an equivalent mutant on this path")

# ── L4 (discriminating): the load-bearing half is named as load-bearing ────
if re.search(r"build half IS load-bearing", flat, re.I):
    ok("L4-build-half-load-bearing-stated")
else:
    bad("L4-build-half-load-bearing-stated", "the block does not state that the BUILD half is load-bearing")

# ── L5 (discriminating): the block names what proves it earns its place ────
# With one half an equivalent mutant, the block's justification has to rest on the
# leg that actually fails when the block is deleted; naming it keeps that link
# visible to the next reader (§11.4.6: a mutation nobody can find is a claim).
if "carrier-mut" in flat:
    ok("L5-justifying-mutation-leg-named")
else:
    bad("L5-justifying-mutation-leg-named", "the block does not name the `carrier-mut` leg that proves the block earns its place")

print("VERDICT: %s" % ("PASS" if fail_n == 0 else "FAIL"))
raise SystemExit(0 if fail_n == 0 else 1)
PY
