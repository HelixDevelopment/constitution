#!/usr/bin/env bash
# scripts/custody/guards/con111_faq_item10_states_shipped_live.sh
#
# Purpose : LIVE regression guard for CON-111 — the extensions FAQ's item 10
#           answered "Planned (design plan), not landed: UNCONFIRMED" about the
#           `/constitution` slash command while `scripts/constitution_cmd/`
#           already shipped the dispatcher and its generated commands. The
#           item's acceptance criterion is the ANSWER ITSELF: item 10 must state
#           what is shipped and point at the dispatcher and its tests. This guard
#           reads the artifact it is handed and reads the answer out of it.
#
#           Discrimination (why this is not decoration, §1.1): the pre-fix
#           artifact (`git:ff5f6e16^:docs/faq/extensions_faq.md`) answers item 10
#           with "Planned (design plan), not landed: UNCONFIRMED." and names
#           neither the dispatcher nor the tests — measured, not assumed — so
#           L2/L3/L4 fail on it. The current file answers "Yes, shipped.", names
#           `scripts/constitution_cmd/constitution_cmd.sh` and `tests/constitution_cmd/`,
#           so the same assertions pass. The parser and the needles are identical
#           on both sides.
#
#           Layer (§11.4.226(1)): a process-doc Task whose acceptance criterion is
#           one FAQ answer, so the floor is `source` and a source-class oracle is
#           the class-matched layer. This guard claims nothing about runtime
#           behaviour: it proves the deployed FAQ still tells a reader that the
#           command ships, and where to look. It deliberately does NOT require the
#           doc to claim more than item 10's own honest residue ("the per-agent
#           plugin/installer wiring stays UNCONFIRMED" remains legal, §11.4.6).
#
# Usage   : con111_faq_item10_states_shipped_live.sh [--artifact <FAQ>]
#           --artifact  the FAQ markdown under test. Default:
#                       this repository's docs/faq/extensions_faq.md. The custody
#                       pair points this at the file the source sandbox
#                       materialised (pre-fix blob for RED, working tree for the
#                       control/GREEN).
#
# Inputs  : the artifact file; python3 (3.9+).
# Outputs : one PASS/FAIL line per assertion plus a final VERDICT: line; every
#           verdict-bearing line carries only its case id, so the harness's
#           verdict signature is byte-identical across iterations (§11.4.50).
# Exit    : 0 every observation passed | 1 an observation failed | 2 the
#           artifact is unusable (a PASS there would be a bluff).
# Side-effects: none — read-only, no temporary directory (§11.4.287).
# Deps    : bash, python3 (3.9+).
# Cross-refs: CON-111 (the item; ownership wave 2 follow-up, review round 4), the
#           subject docs/faq/extensions_faq.md, its pre-fix revision ff5f6e16^,
#           the artifacts the answer must name:
#           scripts/constitution_cmd/constitution_cmd.sh and tests/constitution_cmd/;
#           docs/scripts/con111_faq_item10_states_shipped_live.md (the §11.4.18
#           guide); §11.4.115(F), §11.4.50, §11.4.201(7)(b), §11.4.226(1),
#           §11.4.273, §11.4.6 (an honest UNCONFIRMED residue stays legal).
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value and it is a parameter; the two pointers the
#           answer must carry are the item's declared acceptance, passed as
#           arguments with defaults.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO_DEFAULT="$(cd "$HERE/../../.." && pwd)"
ARTIFACT="${REPO_DEFAULT}/docs/faq/extensions_faq.md"
DISPATCHER="scripts/constitution_cmd/constitution_cmd.sh"
TESTS_DIR="tests/constitution_cmd"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        --dispatcher)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --dispatcher needs a value"; exit 2; }; DISPATCHER="$1" ;;
        --dispatcher=*) DISPATCHER="${1#--dispatcher=}" ;;
        --tests)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --tests needs a value"; exit 2; }; TESTS_DIR="$1" ;;
        --tests=*) TESTS_DIR="${1#--tests=}" ;;
        -h|--help)    sed -n '2,60p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing"; exit 2; }

python3 -I - "$ARTIFACT" "$DISPATCHER" "$TESTS_DIR" <<'PY'
import re
import sys

path, dispatcher, tests_dir = sys.argv[1], sys.argv[2], sys.argv[3]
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


# ── the FAQ's item sections ────────────────────────────────────────────────
# The file states each question as a bold numbered marker at the start of a
# line, `**10. …**`, and the answer follows on the same line and the following
# lines until the next marker. Splitting on the marker (not on blank lines)
# keeps a multi-paragraph answer whole.
marker = re.compile(r"^\*\*(\d+[a-z]?)\.", re.M)
starts = [(m.start(), m.group(1)) for m in marker.finditer(text)]
sections = {}
for idx, (pos, num) in enumerate(starts):
    end = starts[idx + 1][0] if idx + 1 < len(starts) else len(text)
    sections.setdefault(num, text[pos:end])

# ── N1 control needle: the section splitter works on BOTH artifacts ────────
# Item 12b exists in both versions and its answer carries the words "review
# round 3". Seeing them proves the splitter reached the right section, so a
# later "item 10 does not say X" is a measurement rather than a blind parse.
if "12b" not in sections:
    bad("N1-splitter-sees-item-12b", "the FAQ item markers were not found (no item 12b); the parser is blind, so this run proves nothing")
elif "review round 3" not in sections["12b"]:
    bad("N1-splitter-sees-item-12b", "item 12b was found but its body does not carry the known text 'review round 3'; the splitter is not reading bodies")
else:
    ok("N1-splitter-sees-item-12b")

# ── L1: item 10 exists ─────────────────────────────────────────────────────
item = sections.get("10", "")
if not item:
    bad("L1-item-10-present", "the FAQ has no item 10")
    print("VERDICT: FAIL")
    raise SystemExit(1)
ok("L1-item-10-present")

# ── L2 (discriminating): the answer no longer calls the command unlanded ───
# Both phrasings the defect report quotes are refused. The answer may still say
# something else is UNCONFIRMED (the installer wiring); only the claim that the
# COMMAND is not landed is the defect.
low = item.lower()
offences = [phrase for phrase in ("not landed", "planned (design plan)") if phrase in low]
if offences:
    bad("L2-no-unlanded-claim", "the item 10 answer still states %s" % " and ".join(repr(o) for o in offences))
else:
    ok("L2-no-unlanded-claim")

# ── L3 (discriminating): the answer points at the dispatcher that ships ────
if dispatcher and dispatcher in item:
    ok("L3-names-the-dispatcher")
else:
    bad("L3-names-the-dispatcher", "the item 10 answer does not name the dispatcher %s" % dispatcher)

# ── L4 (discriminating): the answer points at the tests that cover it ──────
if tests_dir and tests_dir in item:
    ok("L4-names-the-tests")
else:
    bad("L4-names-the-tests", "the item 10 answer does not name the tests %s" % tests_dir)

print("VERDICT: %s" % ("PASS" if fail_n == 0 else "FAIL"))
raise SystemExit(0 if fail_n == 0 else 1)
PY
