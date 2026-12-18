#!/usr/bin/env bash
# scripts/custody/guards/con428_secscan_readme_red_note_live.sh
#
# Purpose : LIVE regression guard for CON-428 — the CON-423 evidence README said
#           the RED run "passed 4/16" while the GREEN suite has 17 cases, and left
#           a reader unable to tell which case set each run executed. The item's
#           acceptance criterion is that the note NAMES the case count of each run
#           and says that case 17 was added after the RED, so a reader can see the
#           4-versus-17 counts are not a like-for-like comparison. This guard reads
#           the deployed README and grades that note.
#
#           Discrimination (why this is not decoration, §1.1): the pre-fix artifact
#           (`git:ff5f6e16^:docs/qa/secscan_deadlock_2026_11_16/README.md`) states
#           "4/16 pass" and "17/17" and never says which case set either run used —
#           measured, not assumed — so L1/L2/L3/L4 all fail on it. The current file
#           names "**as it stood when the RED ran, 16 cases**", "**17 of 17
#           cases**", "Case 17 was **added after the RED run**" and "The RED's
#           verdict rests on case 1, the case that proves the deadlock", so the
#           same assertions pass. The parser and needles are identical on both
#           sides.
#
#           Layer (§11.4.226(1)): a process-doc Task whose acceptance criterion is
#           the wording of one evidence note, so the floor is `source` and a
#           source-class oracle is the class-matched layer. This guard claims
#           nothing about the deadlock fix itself — that defect's own guard is a
#           different item (CON-423); this one guards the CLARITY of the note that
#           reports it, which is exactly what CON-428 closed.
#
# Usage   : con428_secscan_readme_red_note_live.sh [--artifact <README>]
#           --artifact  the evidence README under test. Default: this repository's
#                       docs/qa/secscan_deadlock_2026_11_16/README.md. The custody
#                       pair points this at the file the source sandbox
#                       materialised (pre-fix blob for RED, working tree for the
#                       control/GREEN).
#
# Inputs  : the artifact file; python3 (3.9+).
# Outputs : one PASS/FAIL line per assertion plus a final VERDICT: line; every
#           verdict-bearing line carries only its case id, so the harness's verdict
#           signature is byte-identical across iterations (§11.4.50).
# Exit    : 0 every observation passed | 1 an observation failed | 2 the artifact
#           is unusable (a PASS there would be a bluff).
# Side-effects: none — read-only, no temporary directory (§11.4.287).
# Deps    : bash, python3 (3.9+).
# Cross-refs: CON-428 (the item; review F4 of the CON-423 secscan evidence), the
#           subject docs/qa/secscan_deadlock_2026_11_16/README.md, its pre-fix
#           revision ff5f6e16^, the §11.4.292(E) RED/GREEN pair discipline the note
#           documents, docs/scripts/con428_secscan_readme_red_note_live.md (the
#           §11.4.18 guide); §11.4.115(F), §11.4.50, §11.4.201(7)(b),
#           §11.4.226(1), §11.4.273.
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value and it is a parameter.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO_DEFAULT="$(cd "$HERE/../../.." && pwd)"
ARTIFACT="${REPO_DEFAULT}/docs/qa/secscan_deadlock_2026_11_16/README.md"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,62p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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

flat = " ".join(text.split())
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


# ── N1 control needle: the note's own table is visible to this parser ──────
# `red_deadlock_test_on_prefix.txt` is named in BOTH artifacts. Finding it proves
# the read reached the per-file table, so a later "absent" is a measurement and
# not a blind instrument (§11.4.273).
if "red_deadlock_test_on_prefix.txt" not in text:
    bad("N1-note-body-visible", "the file list does not name red_deadlock_test_on_prefix.txt; the parser is blind, so this run proves nothing")
else:
    ok("N1-note-body-visible")

# ── L1a (accept-direction needle): the note speaks in CASE COUNTS ──────────
# "16 cases" is present in BOTH artifacts (the pre-fix note already says the
# first GREEN run had 16 cases), so this assertion is NOT discriminating: it is
# the needle that proves the guard recognises the count vocabulary at all, and
# therefore that a later failure means "this fact is missing", never "this
# phrasing is unrecognised" (§11.4.201(7)(b)).
if re.search(r"\b16\s+cases\b", flat):
    ok("L1a-count-vocabulary-recognised")
else:
    bad("L1a-count-vocabulary-recognised", "the note never says '16 cases' anywhere; the count vocabulary is not being recognised")

# ── L1b (discriminating): the RED'S OWN case set is named ──────────────────
# This is the half the defect left unstated: a reader could not tell WHICH case
# set the RED executed. '16 cases' alone is not enough — the pre-fix note's only
# 16-case statement is about the first GREEN run, so the assertion is tied to the
# RED ("as it stood when the RED ran, 16 cases") and, separately, to the RED row
# of the RED/GREEN pair table (`| RED | **16** |`).
red_prose = re.search(r"when the RED ran,?\s*16\s+cases", flat, re.I)
red_table = re.search(r"\|\s*RED\s*\|\s*\*\*16\*\*", flat)
if red_prose or red_table:
    ok("L1b-red-case-count-named")
else:
    bad("L1b-red-case-count-named", "the note never ties a case count to the RED run itself (want 'when the RED ran, 16 cases' or a RED row naming **16**)")

# ── L2 (discriminating): the GREEN's CASE SET is named ────────────────────
# "17/17" (the pre-fix phrasing) is a pass ratio, not a case count; the remedy
# states "17 of 17 cases".
if re.search(r"\b17\s+of\s+17\s+cases\b", flat):
    ok("L2-green-case-count-named")
else:
    bad("L2-green-case-count-named", "the note never names the GREEN run's case count (want '17 of 17 cases')")

# ── L3 (discriminating): the asymmetry between the two runs is explained ──
if re.search(r"added after the RED", flat, re.I):
    ok("L3-case-17-added-after-red")
else:
    bad("L3-case-17-added-after-red", "the note does not say that case 17 was added after the RED run")

# ── L4 (discriminating): the note says which case carries the RED verdict ─
# The item's acceptance names case 1 as the case that proves the deadlock; a note
# that leaves that implicit is the defect.
if re.search(r"case 1\b", flat) and re.search(r"proves the deadlock|rests on case 1", flat):
    ok("L4-case-1-carries-the-verdict")
else:
    bad("L4-case-1-carries-the-verdict", "the note does not state that case 1 is the case that proves the deadlock")

print("VERDICT: %s" % ("PASS" if fail_n == 0 else "FAIL"))
raise SystemExit(0 if fail_n == 0 else 1)
PY
