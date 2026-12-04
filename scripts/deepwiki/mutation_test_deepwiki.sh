#!/usr/bin/env bash
# Purpose:  The PAIRED MUTATION TEST the Constitution requires for every load-bearing assertion (§1.1): it
#           proves the DeepWiki badge engine's own test suite can actually FAIL. A suite nobody has ever watched
#           fail is decoration, not a gate.
#
#           How it works. For each mutation below:
#             1. the targeted case is run against a PRISTINE copy of scripts/deepwiki/deepwiki.py and MUST pass;
#             2. the mutation is applied to a fresh copy, requiring its anchor to occur EXACTLY once (so a
#                refactor that moves the anchor fails loudly here instead of silently mutating nothing);
#             3. the same case is run against the MUTATED copy and MUST fail.
#           A mutation that leaves the case passing means the assertion is not actually load-bearing; a mutation
#           whose anchor no longer resolves means this file has drifted from the implementation. Both are FAILED
#           here, never a skip.
#
#           The mutations encode the engine's four load-bearing properties, in the order they matter:
#             * a NULL is never a negative — unknown prose, a blind control needle, a missing structuredContent;
#             * a badge is never written from unverified data — "Repository not found" must never read as indexed;
#             * the emitted badge is legal — the image must be an actual image endpoint;
#             * the writer is idempotent and never mangles a README — no-op on correct, duplicates collapsed,
#               CRLF preserved, an explicit opt-out honoured.
#
# Usage:    mutation_test_deepwiki.sh [--verbose]
#           exit 0 every mutation killed its case · 1 at least one mutation SURVIVED (or an anchor drifted)
#           · 64 usage/prerequisite error
#
# Inputs:   scripts/deepwiki/deepwiki.py, scripts/deepwiki/test_deepwiki.py
# Outputs:  one line per mutation (`PASS killed ... · FAIL survived ...`), then a totals line:
#               mutation_test_deepwiki: PASS <k>/<n> mutations killed
#           or  mutation_test_deepwiki: FAIL <k>/<n> mutations killed (<s> survived)
# Side-effects: a private temporary directory per run, removed on exit; no network; the repository itself is
#           never modified (every mutation is applied to a COPY)
# Dependencies: bash, python3 >= 3.10
# Cross-references: docs/scripts/mutation_test_deepwiki.md, docs/scripts/test_deepwiki.md,
#           docs/guides/deepwiki_badge.md, scripts/deepwiki/deepwiki.py, §1.1, §11.4.18, §11.4.115,
#           §11.4.201, §11.4.224
# Classification: universal (§11.4.17) — no project literal.
set -uo pipefail

HERE="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PYTHON="${PYTHON:-python3}"
# No bytecode cache: a mutation run must not leave __pycache__ inside a consumer checkout (§11.4.30).
export PYTHONDONTWRITEBYTECODE=1

if ! command -v "$PYTHON" >/dev/null 2>&1; then
    printf 'mutation_test_deepwiki: %s not found on PATH; needs Python 3.10+\n' "$PYTHON" >&2
    exit 64
fi

# The mutation table and the driver live in the heredoc below so the anchors are byte-exact and cannot be
# re-quoted by the shell. `$HERE` is passed as an argument because the heredoc is quoted ('PY') and would not
# expand anything.
exec "$PYTHON" - "$HERE" "$@" <<'PY'
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.abspath(sys.argv[1])
VERBOSE = "--verbose" in sys.argv[2:]
LIBRARY = os.path.join(HERE, "deepwiki.py")
SUITE = os.path.join(HERE, "test_deepwiki.py")

for required in (LIBRARY, SUITE):
    if not os.path.isfile(required):
        print(f"mutation_test_deepwiki: missing {required}", file=sys.stderr)
        sys.exit(64)

CANNOT_DETERMINE_TAIL = """    return Probe(
        "CANNOT_DETERMINE",
        EXIT_CANNOT_DETERMINE,
        "unrecognised response shape (a wording change on the far side must never read as a negative)",
        verbatim=text[:300],
        http_status=200,
    )"""

NOT_INDEXED_BLOCK = """        return Probe(
            "NOT_INDEXED",
            EXIT_NOT_INDEXED,
            "DeepWiki reports 'Repository not found' for this identifier",
            "not-indexed",
            text[:400],
            200,
        )"""

# (identifier, cases that must flip, anchor, replacement, why the property matters)
MUTATIONS = [
    (
        "M01-unknown-prose-read-as-not-indexed",
        ["detect_unknown_prose_is_cannot_determine_not_notindexed"],
        CANNOT_DETERMINE_TAIL,
        CANNOT_DETERMINE_TAIL.replace('"CANNOT_DETERMINE",\n        EXIT_CANNOT_DETERMINE,',
                                      '"NOT_INDEXED",\n        EXIT_NOT_INDEXED,'),
        "a null must never become a negative verdict (the only discriminator is prose, so unknown prose must "
        "withhold the badge)",
    ),
    (
        "M02-structure-requirement-dropped",
        ["detect_positive_without_structured_content_is_cannot_determine"],
        '    if is_error is False and has_structured and text.startswith("Available pages for "):',
        '    if is_error is False and text.startswith("Available pages for "):  # MUTANT',
        "the INDEXED anchor is structural; isError alone is not enough",
    ),
    (
        "M03-not-indexed-read-as-indexed",
        ["detect_notindexed_exit1", "writer_never_badges_when_not_indexed"],
        NOT_INDEXED_BLOCK,
        NOT_INDEXED_BLOCK.replace('"NOT_INDEXED",\n            EXIT_NOT_INDEXED,',
                                  '"INDEXED",\n            EXIT_INDEXED,').replace('"not-indexed",', '"index-present",'),
        "a badge must never be written from an unverified positive",
    ),
    (
        "M04-control-needle-ignored",
        ["detect_control_needle_blind_blocks_a_negative"],
        '            if control_outcome.state != "INDEXED":',
        "            if False:  # MUTANT",
        "a negative needs a visible positive control before it means 'absent' (§11.4.273)",
    ),
    (
        "M05-accept-header-single-type",
        ["detect_sends_both_accept_types"],
        '"Accept": "application/json, text/event-stream",',
        '"Accept": "application/json",',
        "the endpoint answers 406 unless BOTH accept types are sent (measured)",
    ),
    (
        "M06-identifier-regex-loosened",
        ["detect_three_segment_id_rejected_locally"],
        'REPO_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]*/[A-Za-z0-9][A-Za-z0-9._-]*$")',
        'REPO_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._/-]*$")',
        "a/b/c is accepted by the server and answered NOT-INDEXED, so local validation is the only guard",
    ),
    (
        "M07-badge-image-is-not-an-image-endpoint",
        ["badge_passes_declared_image_host_rule"],
        'BADGE_IMAGE = "https://img.shields.io/badge/Ask-DeepWiki-6E4AFF"',
        'BADGE_IMAGE = "https://deepwiki.com/badge.svg"',
        "the historical defect: deepwiki.com/badge.svg is HTTP 429 text/html, not an image",
    ),
    (
        "M08-noop-guard-removed",
        ["writer_noop_when_already_correct"],
        '        if new_text == text:\n            return text, "noop", "the README already carries the correct badge"',
        '        if False:  # MUTANT\n            return text, "noop", "the README already carries the correct badge"',
        "an already-correct badge must be a byte-identical no-op, not a rewrite",
    ),
    (
        "M09-duplicate-collapse-disabled",
        ["writer_collapses_duplicate_badges"],
        "            keep = first_match if index == first_index else None",
        "            keep = first_match if index == first_index else line_matches[0]  # MUTANT",
        "exactly ONE DeepWiki badge may survive, or the README accumulates duplicates",
    ),
    (
        "M10-crlf-normalised-away",
        ["writer_crlf_preserved"],
        '    return out.replace("\\n", "\\r\\n") if crlf else out',
        "    return out  # MUTANT",
        "line endings are not ours to normalise; rewriting them is an unrelated diff",
    ),
    (
        "M11-offline-opt-out-ignored",
        ["writer_offline_makes_no_call_and_skips"],
        "    if opts.offline:",
        "    if False:  # MUTANT",
        "an explicit opt-out must not touch the network at all",
    ),
]


def run_case(lib_dir, case_name):
    """Exit code of one case against the library in `lib_dir` (0 pass, non-zero fail/error)."""
    return subprocess.run(
        [sys.executable, SUITE, "--lib-dir", lib_dir, "--only", f"^{case_name}$"],
        capture_output=True,
        text=True,
    )


def write_library(target, text):
    with open(target, "w", encoding="utf-8") as handle:
        handle.write(text)


pristine = open(LIBRARY, encoding="utf-8").read()
workdir = tempfile.mkdtemp(prefix="deepwiki-mutation-")
survived = []
errors = []
try:
    for identifier, cases, anchor, replacement, why in MUTATIONS:
        occurrences = pristine.count(anchor)
        if occurrences != 1:
            message = f"anchor occurs {occurrences} times (expected exactly 1) — this file has drifted"
            print(f"  ERROR {identifier:<44} {message}")
            errors.append(identifier)
            continue
        lib_dir = os.path.join(workdir, identifier)
        os.makedirs(lib_dir)
        target = os.path.join(lib_dir, "deepwiki.py")

        write_library(target, pristine)
        baseline_ok = all(run_case(lib_dir, name).returncode == 0 for name in cases)
        if not baseline_ok:
            print(f"  ERROR {identifier:<44} the case already fails on the PRISTINE library")
            errors.append(identifier)
            continue

        write_library(target, pristine.replace(anchor, replacement, 1))
        flipped = [name for name in cases if run_case(lib_dir, name).returncode != 0]
        mutated_ok = len(flipped) == len(cases)
        if mutated_ok:
            print(f"  PASS  killed   {identifier:<44} {', '.join(cases)} now FAIL (as required)")
            if VERBOSE:
                print(f"        why: {why}")
        else:
            missing = [name for name in cases if name not in flipped]
            print(f"  FAIL  survived {identifier:<44} still PASSING: {', '.join(missing)}")
            print(f"        why: {why}")
            survived.append(identifier)
finally:
    shutil.rmtree(workdir, ignore_errors=True)

total = len(MUTATIONS)
killed = total - len(survived) - len(errors)
if survived or errors:
    print(f"mutation_test_deepwiki: FAIL {killed}/{total} mutations killed "
          f"({len(survived)} survived, {len(errors)} anchor errors)")
    sys.exit(1)
print(f"mutation_test_deepwiki: PASS {killed}/{total} mutations killed")
sys.exit(0)
PY
