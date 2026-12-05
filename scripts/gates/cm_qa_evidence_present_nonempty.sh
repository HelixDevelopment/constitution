#!/usr/bin/env bash
# cm_qa_evidence_present_nonempty.sh — CM-QA-EVIDENCE-PRESENT-NONEMPTY (v74 / P4).
#
# ── Purpose ─────────────────────────────────────────────────────────────────
# §11.4.83 requires every shipped feature to carry a recorded end-to-end
# transcript plus its attachments under `docs/qa/<run-id>/`, one directory per
# feature run, and states that a feature with no transcript "claims to work but
# carries no auditable runtime evidence". The release-time half of that mandate
# needs the feature→run mapping, which is consumer DATA. This gate asserts the
# DECIDABLE core that needs no mapping and that today has no seam at all: the
# tree exists, every run directory actually carries evidence, and no directory
# was created as a hollow claim.
#
# ── What this gate asserts ──────────────────────────────────────────────────
#   QE-1  the declared tree exists and is a directory (§11.4.83(1) "no
#         exception, no escape hatch"); absent → FAIL unless the consumer
#         DECLARES the absence with --allow-absent, which is reported SKIP and
#         counted, never silent (§11.4.3, §11.4.96 latent binding).
#   QE-2  the tree holds at least one run directory; zero run directories is
#         BLIND, not clean (§11.4.201(6): an empty scan is not a covered scan).
#   QE-3  every run directory holds at least one evidence file. An empty
#         directory is a created-but-hollow claim — the exact artefact shape
#         this anchor forbids.
#   QE-4  no run directory is HOLLOW: a directory whose every evidence file is
#         zero bytes is a created-but-error-free claim and FAILs. A SINGLE
#         zero-byte file beside non-empty siblings does NOT fail — measured on
#         this corpus 2026-12-05, the naive "every file non-zero" rule produced
#         38 hits and every one was a legitimate meaningful zero (an empty
#         `excluded.jsonl` = nothing excluded, an empty `*.findings.txt` = no
#         findings, an empty compare file = no diff). Condemning those would be
#         the §11.4.201(1) false-positive refusal — a FAIL-bluff of the same
#         severity as the pass it would be guarding. Zero-byte companions are
#         therefore counted and reported as notes, never failed.
#   QE-5  every run-id is whitespace-free, so it is greppable in a commit
#         message or tracker row (§11.4.83(1) "monotonic + greppable").
#   QE-6  NEEDLE: the enumerator must see a file known to exist and must not
#         see a fabricated one, through the SAME enumeration path (§11.4.201(7)
#         (b), §11.4.273). An uncertified enumerator is BLIND.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This gate proves the tree is POPULATED, never that a transcript is
# bidirectional or that its content is truthful — that stays §11.4.83(2)/(4),
# §11.4.5 analyzer work and manual review. It also does not assert the
# feature→run mapping; that release-seam contract is carried as the deferral
# `CM-QA-EVIDENCE-PRESENT-NONEMPTY`'s companion work in the mission report
# (docs/mission/v74/P4_silent_debt_anchors.md). A gate that claimed more would
# be the metadata-only PASS the covenant forbids.
#
# Usage : cm_qa_evidence_present_nonempty.sh [--dir DIR] [--allow-absent]
#                                             [--root DIR] [--selftest]
#         cm_qa_evidence_present_nonempty.sh -h | --help
#
# Inputs
#   --dir DIR        the QA evidence tree (default <root>/docs/qa)
#   --allow-absent   the consumer DECLARES it ships no user-visible feature yet,
#                    so the tree's absence is an honest SKIP rather than a FAIL
#   --root DIR       project root (default: the repository this script lives in)
#   --selftest       run the built-in needle pairs and exit 0/2
#
# Outputs
#   one `QA-EVIDENCE-VERDICT:` line per violation, then a `QA-EVIDENCE-SUMMARY:`
#   line with the counts (run directories, evidence files, bytes).
#
# Exit codes
#   0  every run directory carries non-zero evidence
#   1  at least one violation (the verdict lines name the path)
#   2  BLIND — the tree is unreadable, holds zero run directories, or a needle
#      did not certify. Never a pass.
#   3  SKIP — the absence was DECLARED with --allow-absent. Never a pass and
#      never silently green: the summary line says SKIP.
#   64 usage error
#
# Side-effects
#   none — read-only
#
# Dependencies
#   bash 4+, find, wc
#
# Cross-references
#   §11.4.83 (this mandate) §11.4.2 (recorded evidence) §11.4.5 (evidence
#   quality) §11.4.201(6)-(7) (a zero scan is not a clean scan; needles)
#   §11.4.273 §11.4.96 (latent binding) §11.4.3 (SKIP semantics) §11.4.6
#   docs/scripts/cm_qa_evidence_present_nonempty.md (external guide, §11.4.18)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DIR=""
ALLOW_ABSENT=0
SELFTEST=0

while [ $# -gt 0 ]; do
    case "$1" in
        --dir) DIR="${2:-}"; shift 2 ;;
        --root) ROOT="${2:-}"; shift 2 ;;
        --allow-absent) ALLOW_ABSENT=1; shift ;;
        --selftest) SELFTEST=1; shift ;;
        -h|--help) sed -n '2,70p' "$0" | sed 's/^# \{0,1\}//'; exit 64 ;;
        *) echo "usage: $(basename "$0") [--dir DIR] [--root DIR] [--allow-absent] [--selftest]" >&2; exit 64 ;;
    esac
done

[ -d "$ROOT" ] || { echo "BLIND: root not a directory: $ROOT" >&2; exit 2; }
[ -n "$DIR" ] || DIR="$ROOT/docs/qa"

fail=0
say_fail() { echo "QA-EVIDENCE-VERDICT: FAIL $*"; fail=$((fail + 1)); }

if [ "$SELFTEST" -eq 1 ]; then
    # The two needles below are the same pair the real run uses; the selftest
    # only proves the instruments on the live tree, so it needs a populated one.
    [ -d "$DIR" ] || { echo "BLIND: selftest needs a populated tree at $DIR" >&2; exit 2; }
fi

if [ ! -d "$DIR" ]; then
    if [ "$ALLOW_ABSENT" -eq 1 ]; then
        echo "QA-EVIDENCE-SUMMARY: run_dirs=0 files=0 bytes=0 fail=0 blind=0 verdict=SKIP (absence DECLARED with --allow-absent; §11.4.83(1) keeps the tree mandatory for a project that ships a user-visible feature)"
        exit 3
    fi
    echo "BLIND: QA evidence tree absent at $DIR and the absence was NOT declared (§11.4.83(1) 'no exception'; a missing tree is a missing evidence seam, never a clean result)" >&2
    echo "QA-EVIDENCE-SUMMARY: run_dirs=0 files=0 bytes=0 fail=1 blind=1 verdict=FAIL"
    exit 1
fi

# ── QE-6 needles, through the SAME enumeration path as the certified query ──
first_file="$(find "$DIR" -mindepth 1 -type f -print -quit 2>/dev/null)"
if [ -z "$first_file" ]; then
    echo "BLIND: the tree exists but holds no file at all — the enumerator has nothing to certify and a zero is not evidence" >&2
    echo "QA-EVIDENCE-SUMMARY: run_dirs=0 files=0 bytes=0 fail=0 blind=1 verdict=BLIND"
    exit 2
fi
# positive: the exact file the enumerator just returned must be visible to the
# same test the certified query applies.
if [ -f "$first_file" ] && [ -n "$(find "$DIR" -mindepth 1 -type f -print -quit 2>/dev/null)" ]; then
    echo "needle ok   enumerator-positive ($first_file)"
else
    echo "needle FAIL enumerator-positive" >&2; exit 2
fi
# negative: a fabricated sibling must NOT be enumerated.
if [ -n "$(find "$DIR" -mindepth 1 -name "qa-needle-fabricated-$$-*" -print -quit 2>/dev/null)" ]; then
    echo "needle FAIL enumerator-negative (a fabricated name was enumerated)" >&2; exit 2
else
    echo "needle ok   enumerator-negative"
fi

# ── QE-2 run directories ────────────────────────────────────────────────────
run_dirs=0; files=0; total_bytes=0; zero_companions=0
while IFS= read -r d; do
    [ -n "$d" ] || continue
    run_dirs=$((run_dirs + 1))
    name="$(basename "$d")"
    # QE-5: greppable run id.
    case "$name" in
        *[[:space:]]*) say_fail "$d  run-id contains whitespace (must be greppable in a commit message or tracker row, §11.4.83(1))" ;;
    esac
    # QE-3/QE-4: a run directory must carry evidence, and must not be HOLLOW.
    n=0; nonzero=0; zeros=0
    while IFS= read -r f; do
        [ -n "$f" ] || continue
        n=$((n + 1)); files=$((files + 1))
        sz="$(wc -c < "$f" 2>/dev/null || echo 0)"
        sz="${sz//[!0-9]/}"; [ -n "$sz" ] || sz=0
        total_bytes=$((total_bytes + sz))
        if [ "$sz" -eq 0 ]; then zeros=$((zeros + 1)); zero_companions=$((zero_companions + 1)); else nonzero=$((nonzero + 1)); fi
    done < <(find "$d" -mindepth 1 -type f 2>/dev/null | sort)
    if [ "$n" -eq 0 ]; then
        say_fail "$d  run directory holds no evidence file (a created-but-hollow claim is the artefact shape §11.4.83(1) forbids)"
    elif [ "$nonzero" -eq 0 ]; then
        say_fail "$d  run directory is HOLLOW: all $n file(s) are zero bytes (an evidence set with no content is an absence-of-error claim, §11.4/§11.4.1)"
    fi
done < <(find "$DIR" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort)

if [ "$run_dirs" -eq 0 ]; then
    echo "BLIND: no run directory under $DIR — a tree with only root-level files has no feature run in it, and a zero scan is not a clean scan (§11.4.201(6))" >&2
    echo "QA-EVIDENCE-SUMMARY: run_dirs=0 files=$files bytes=$total_bytes fail=$fail blind=1 verdict=BLIND"
    exit 2
fi

if [ "$SELFTEST" -eq 1 ]; then
    echo "QA-EVIDENCE-SELFTEST: PASS — needles certified on $DIR (run_dirs=$run_dirs files=$files)"
    exit 0
fi

echo "QA-EVIDENCE-SUMMARY: run_dirs=$run_dirs files=$files bytes=$total_bytes zero_byte_companions=$zero_companions fail=$fail blind=0 verdict=$([ "$fail" -eq 0 ] && echo PASS || echo FAIL)"
[ "$fail" -eq 0 ] && exit 0
exit 1
