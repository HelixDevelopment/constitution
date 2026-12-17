#!/usr/bin/env bash
# scripts/custody/guards/con272_readme_fixed_cell_revisions_live.sh
#
# Purpose : LIVE regression guard for CON-272 — the README metadata table's
#           `Fixed` history cell recorded this document's revisions only up to
#           R14, so R15 to R23 existed as revisions but were invisible to a
#           reader of the metadata table (review F4 of the README-link pass).
#           The defect is a property of the DEPLOYED README BYTES: the cell the
#           reader sees is the cell the guard parses, so this guard reads the
#           artifact it is handed and nothing else.
#
#           Discrimination (why this is not decoration, §1.1): the pre-fix
#           artifact (`git:ff5f6e16^:README.md`) ends that cell at `(R14,
#           2026-10-30 — release v72.2)` — measured, not assumed — so R15..R23
#           are absent and the highest named revision is 14. On the current
#           README the same parse finds R15..R23 (highest 23 or above). The
#           parser, the assertions and the control needle are identical on both
#           sides; only the artifact bytes differ, which is exactly the axis the
#           defect lives on.
#
#           Layer (§11.4.226(1)): this is a process-doc Task whose acceptance
#           criterion IS the wording of one table cell, so the evidence floor is
#           `source` and a source-class oracle is the class-matched layer. This
#           guard claims NOTHING about runtime behaviour: it proves the deployed
#           README still discloses which revisions changed it, and that is all.
#
# Usage   : con272_readme_fixed_cell_revisions_live.sh [--artifact <README>]
#           --artifact  the README.md under test. Default: this repository's
#                       README.md. The custody pair points this at the file the
#                       source sandbox materialised (pre-fix blob for RED, the
#                       working tree for the control/GREEN).
#
# Inputs  : the artifact file; python3 (3.9+).
# Outputs : one PASS/FAIL line per assertion plus a final VERDICT: line. Every
#           verdict-bearing line carries its own case id and nothing else that
#           varies between runs, so the harness's verdict signature is
#           byte-identical across iterations (§11.4.50).
# Exit    : 0 every observation passed | 1 an observation failed | 2 the
#           artifact is absent or unreadable, or python3 is missing (a PASS in
#           that state would be a bluff).
# Side-effects: none — the artifact is read, never written, and no temporary
#           directory is created (§11.4.287: nothing to delete).
# Deps    : bash, python3 (3.9+).
# Cross-refs: CON-272 (the item; review F4 of the README-link pass), the subject
#           README.md, its pre-fix revision ff5f6e16^, the metadata-table
#           contract §11.4.44 / §11.4.61(A) (revision header + rotation),
#           docs/scripts/con272_readme_fixed_cell_revisions_live.md (the §11.4.18
#           guide); §11.4.115(F) (machine-written verdicts), §11.4.50
#           (determinism), §11.4.201(7)(b) (control needled), §11.4.226(1)
#           (evidence class at the defect's layer), §11.4.273 (a zero needs a
#           control).
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value and it is a parameter.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO_DEFAULT="$(cd "$HERE/../../.." && pwd)"
ARTIFACT="${REPO_DEFAULT}/README.md"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,60p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing"; exit 2; }

# The whole observation is one python3 read of the artifact. RC 2 = the artifact
# could not be interpreted at all (a refusal, never a PASS); RC 0/1 = the
# verdict, printed line per assertion.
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

lines = text.splitlines()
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


# ── N1 control needle: the metadata table is visible to this parser ──────────
# Three cells that exist in BOTH artifacts prove the parser is reading the
# metadata table at all, so a later "absent" is a measurement, not a blind
# instrument (§11.4.273). Without this, an empty parse would read as a FAIL for
# the wrong reason.
cell_names = set()
for line in lines:
    if line.startswith("|"):
        first = line.split("|")[1].strip() if line.count("|") >= 2 else ""
        cell_names.add(first)
missing_cells = [c for c in ("Document", "Status summary", "Fixed") if c not in cell_names]
if missing_cells:
    bad("N1-metadata-table-visible", "the metadata-table cells %s were not found; the parser is blind, so this run proves nothing" % ",".join(missing_cells))
else:
    ok("N1-metadata-table-visible")

# ── the `Fixed` HISTORY cell (not the doc-link table's `Fixed` row) ─────────
# The history cell is the one that opens with `initial creation (R1`; the
# doc-link table's row names last-modified/revision/link columns instead. Keying
# on that opening makes the parse indifferent to where either table sits.
history = [ln for ln in lines
           if ln.startswith("|")
           and ln.split("|")[1].strip() == "Fixed"
           and "initial creation (R1" in ln]
if len(history) != 1:
    bad("L0-fixed-history-cell", "expected exactly 1 `Fixed` history cell (opens with 'initial creation (R1'), found %d" % len(history))
    print("VERDICT: FAIL")
    raise SystemExit(1)
cell = history[0]
ok("L0-fixed-history-cell")

revisions = sorted({int(m.group(1)) for m in re.finditer(r"\(R(\d+)\b", cell)})
if not revisions:
    bad("L1-cell-names-revisions", "the cell names no `(Rnn` revision token at all")
else:
    ok("L1-cell-names-revisions")

# ── L2: the control-side revision the defect report anchors on ──────────────
# R14 was already recorded BEFORE the fix, so this assertion must pass on both
# artifacts. It is the accept-direction needle: it proves a revision TOKEN is
# recognised, so L3's failure means "these revisions are missing", not "the
# token shape is unrecognised".
if 14 in revisions:
    ok("L2-r14-recorded")
else:
    bad("L2-r14-recorded", "R14 is not recorded in the Fixed cell (the token shape is not being recognised)")

# ── L3 (discriminating): every revision R15..R23 is recorded ────────────────
# This is the item's acceptance criterion: the cell must account for the
# revisions that landed while it was stale.
required = list(range(15, 24))
absent = [n for n in required if n not in revisions]
if absent:
    bad("L3-r15-to-r23-recorded",
        "the Fixed cell does not record %s (highest recorded: R%d)"
        % (",".join("R%d" % n for n in absent), max(revisions)))
else:
    ok("L3-r15-to-r23-recorded")

# ── L4 (discriminating): the cell's highest revision reaches R23 ────────────
# Stated separately from L3 because "R23 appears somewhere in the cell" and "the
# cell's coverage reaches R23" are different facts, and the defect was reported
# as the latter ("lists revisions only up to R14").
if max(revisions) >= 23:
    ok("L4-coverage-reaches-r23")
else:
    bad("L4-coverage-reaches-r23", "the highest revision recorded is R%d (want >= R23)" % max(revisions))

print("VERDICT: %s" % ("PASS" if fail_n == 0 else "FAIL"))
raise SystemExit(0 if fail_n == 0 else 1)
PY
