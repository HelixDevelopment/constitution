#!/usr/bin/env bash
# zero_findings_sweep.sh — §11.4.261(B) mechanical zero-findings audit sweep.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.261 mandates ONE executable sweep that iterates the CLOSED finding
# vocabulary over the project's code / config / docs and emits a
# machine-readable findings ledger. This is that sweep for this repository.
# The closed vocabulary has exactly TEN classes (never add one silently, never
# drop one silently — §11.4.261(A)/(E)); every class has at least one REAL
# detector below, and the `--selftest` mode proves each detector is wired (a
# class that reports zero only because nothing ever looks for it is exactly the
# bluff this gate family exists to forbid):
#
#    1. shortcoming                  declared in-code deficiency marker
#                                    (SHORTCOMING:, KNOWN-LIMITATION) with NO
#                                    accounting on the declaration — a carrier
#                                    mention and an ACCOUNTED declaration are
#                                    not findings (see class 1 below)
#    2. gap                          a CM-* gate NAMED in the corpus that has
#                                    no implementation site and is registered
#                                    as owed debt in gate_ledger_deferrals.tsv
#                                    — a REGISTER class: ONE row per promise
#                                    list entry, NOT a codebase scan (see the
#                                    METRICS section: it never enters CODE_TOTAL)
#    3. weak_spot                    shell script that never enables `set -u`
#                                    (unset-variable fragility, the §11.4.287
#                                    incident's root hazard)
#    4. danger_zone                  recursive delete whose target is a bare
#                                    variable, in a script with no
#                                    safe_rm_rf / ${VAR:?} / mktemp guard
#    5. todo_fixme_placeholder       a marker in MARKER POSITION — TODO /
#                                    FIXME / HACK / XXX as the first token of
#                                    the line's first comment, or a BARE
#                                    placeholder / for-now declaration. The
#                                    marker WORD in prose is not a finding.
#    6. skipped_test                 a skip marker in a test with no
#                                    authorisation token on the same line
#                                    (SKIP-OK / reason= / authoris…)
#    7. bluff                        a gate script with NO failure exit path
#                                    (structurally unable to FAIL = an
#                                    unvalidated instrument, §11.4.115(F))
#    8. unresolved_item              a workable item in docs/Issues.md whose
#                                    Status is not a terminal closure value
#    9. divergent_stale_orphan       a byte-identical duplicate of a MAINTAINED
#                                    source file (a §11.4.251 fork candidate).
#                                    A tracked SYMLINK is a pointer, not a
#                                    copy, and test-fixture / per-run-evidence
#                                    / tool-scaffolding trees hold no maintained
#                                    copy — neither is a fork candidate
#   10. uncatalogued_antipattern     a denylisted code anti-pattern occurrence
#                                    with no `guardrails:allow` escape on the
#                                    line, and not merely MENTIONED in data
#                                    (see the class-10 stage for the refinements
#                                    and for the one RETIRED denylist entry)
#
# Each row is one JSON object with the §11.4.261(B) fields
# `{finding_id, class, file, line, description, status, tracker_ref}` plus
# `mitigation_evidence` (read by CM-EVERY-FINDING-CLOSED-OR-TRACKED) and
# `sweep_version`. `status` is one of the §11.4.261(D) closed disposition set
# {closed, tracked, open}: findings that are ALREADY carried by a checked-in
# registry (class 2 → the deferral's tracked-item id; class 8 → the Issues.md
# item id) are `tracked`; everything else is honestly `open` until a tracked
# item or defect-layer evidence exists. Never fake a disposition.
#
# ── Honest detection limits (§11.4.6) — READ BEFORE TRUSTING A ZERO ─────────
# This sweep is a HEURISTIC TEXT SCANNER, not a semantic analyser. Every class
# below is detectable only approximately, and the SPECIFIC limit is stated:
#   * A class reports zero either because the tree is genuinely clean of that
#     shape OR because its detector's shape is too narrow. `--selftest` proves
#     each detector FIRES on a planted violation; it does not prove the
#     detector sees every real instance.
#   * shortcoming: only DECLARED markers are visible; an undeclared deficiency
#     is invisible by construction. Of the declared ones, only an UNACCOUNTED
#     declaration is a finding: a carrier mention (the marker quoted as this
#     sweep's own vocabulary) and a declaration that carries accounting (a
#     ticket id, a document reference, an anchor justification, or an assertion
#     pinning the boundary) are excluded — see class 1 for the measured split.
#   * gap: only gates registered in the deferral registry are visible; an
#     invented-but-unregistered gate is invisible here.
#   * weak_spot: `set -u` presence is a proxy for unset-variable safety, not a
#     proof of it (a script may set -u and still mishandle empty values).
#   * danger_zone: token-level scan of `rm` invocations; a delete assembled at
#     run time (eval of a decoded string, a downloaded script, a binary) is
#     invisible, and a file that guards ONE delete marks the WHOLE file guarded
#     (coarse, false-negative-prone by design — reported, never claimed
#     complete; §11.4.287(E) carries the same boundary).
#   * todo_fixme_placeholder: a marker is COMMENT MARKUP, not intent. Measured
#     on this repository 2026-12-06: 139 findings, 139 CARRIERS, 0 real — the
#     domain noun in a comment explaining what the code DETECTS, the token in a
#     regex / string / fixture, TAP's own `# TODO` directive, an enumeration of
#     marker words, a redacted id. The rule therefore requires MARKER POSITION.
#     Invisible by that shape: a marker sharing its line with an unbalanced
#     quote; `--` comments (no scanned extension uses them); a marker written
#     mid-comment (`# see TODO: …`); and a real TODO phrased as prose ("we still
#     need to …"), which carries no marker at all.
#   * skipped_test: authorisation is a same-line token match; a skip authorised
#     in a nearby comment or a CI variable reads as unauthorised.
#   * bluff: absence of a failing exit path is a strong-but-not-conclusive
#     signal (a script may fail by `return`/`die` in a sourced helper).
#   * unresolved_item: reads the checked-in Issues.md status lines only; it
#     does not read the workable-items database, so a DB-only item is invisible.
#   * divergent_stale_orphan: EXACT byte duplicates only; near-duplicates
#     (parameterised forks that drifted) are invisible. Measured on this
#     repository 2026-12-06: all 22 live findings were CARRIERS — 3 stored a
#     SYMLINK (which `sha256sum` follows, hashing the target's bytes a second
#     time) and 19 were copies byte-identical BY CONSTRUCTION (test-fixture
#     inputs, tracked per-run QA evidence, the SpecKit memory seed). Both shapes
#     are now excluded (see the class-9 stage for each one's reason). Invisible
#     by that shape: a near-duplicate fork, and a genuine fork of a maintained
#     source file placed INSIDE a fixture / evidence / scaffolding tree.
#   * uncatalogued_antipattern: a CLOSED denylist of shapes; any anti-pattern
#     outside the list is invisible. The rule asserts a STRUCTURAL condition —
#     the project's SHIPPED code PERFORMS the shape — never a text presence
#     (§11.4.201(7)(a)/(c)), because a shape that is only NAMED is a carrier: a
#     usage line, a message, a pattern/regex definition, a denylist set element,
#     a fixture payload in a *.sh data string or a *.py backtick code-span, a
#     line inside a multi-line single-quoted help literal, or a fixture in a
#     test / per-run-evidence file (a forbidden shape must exist for its own
#     detector to be testable, §11.4.27(A)). A shape that is EXECUTED is reported
#     even when the same line also carries a mention. Measured on this repository
#     2026-12-07: 69/69 live findings were those carrier shapes and are now
#     excluded (see the class-10 stage for each rule). Invisible by these shapes:
#     a heredoc body; a Python/Go/JS string literal that IS an argv list (still
#     reports — the conservative direction); a REAL occurrence inside a test or
#     per-run-evidence file; a `=~` regex and a real occurrence sharing one line
#     (the `=~` suppression is line-wide, so the occurrence is not reported).
# SELF-EXCLUSION: this sweep, its test and its own ledger/guide are excluded
# from the scan (they necessarily CONTAIN the patterns they search for — a
# carrier, not a finding, per §11.4.201(7)(a)). The exclusion list is printed
# by `--help` and enumerated in docs/scripts/zero_findings_sweep.md.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   zero_findings_sweep.sh [--root <dir>] [--out <file>] [--summary]
#                          [--summary-only] [--quiet] [--selftest]
#     --root <dir>        project root to scan (default: the repository
#                         containing this script, resolved from the script's
#                         own location — never from the caller's cwd).
#     --out <file>        write the JSONL ledger to <file> ATOMICALLY
#                         (temp file + rename). Default: ledger on stdout.
#     --summary           print the summary (the `<class>\t<count>` lines plus
#                         the two METRIC lines, below) to STDERR after the run
#                         (informational; does not change the ledger).
#     --summary-only      print only the summary — `<class>\t<count>` lines in
#                         closed vocabulary order, then `CODE_TOTAL` and
#                         `UNIMPLEMENTED_GATE_DEBT` — to STDOUT; emits no
#                         ledger. This is the mode the ratchet snapshot is
#                         generated from.
#     --class-kinds <f>   the class-kind registry (default:
#                         <this repo>/docs/findings/zero_findings_class_kinds.tsv,
#                         resolved from the SCRIPT's own repository, never from
#                         --root: the kind of a class is a property of this
#                         sweep's vocabulary, not of the tree being scanned).
#                         Required by --summary / --summary-only; a missing or
#                         malformed registry exits 2 rather than emitting an
#                         ambiguous single total (§11.4.6).
#     --quiet             suppress the informational stderr report.
#     --selftest          run the golden-good / golden-bad / negative-control
#                         fixtures (see below) and exit 0 ONLY when the sweep
#                         distinguishes all three. No ledger is written.
#     -h | --help         print this header.
#
# ── Self-validation (§11.4.107(10) / §11.4.201) ─────────────────────────────
# `--selftest` builds three disposable fixture trees under mktemp -d and runs
# the REAL detectors over each:
#   golden_good      a clean tree (guarded script, failure-capable gate, an
#                    authorised skip, a terminally-closed Issues.md item,
#                    non-duplicate files) → MUST report ZERO findings.
#   golden_bad       one planted violation per class, all TEN planted → MUST
#                    report at least one finding for EVERY one of the ten
#                    classes (this is the load-bearing assertion: a class that
#                    stops firing fails the selftest).
#   negative_control look-alikes that MUST NOT fire (a TODO in prose docs, a
#                    guarded `rm -rf "${D:?}"`, a `SKIP-OK reason=…` skip, a
#                    gate that can fail, a `guardrails:allow` escape, a
#                    terminally-closed item) → MUST report ZERO findings.
# Exits 0 only when all three hold; otherwise exits 1 and prints which class
# or which fixture broke the contract. A sweep that reports the same on a
# clean tree and a dirty tree is the false-negative PASS §11.4.201 forbids.
# `--selftest` ALSO asserts the METRICS separation below: the golden-bad tree
# plants exactly one register row, so a regression that folds register debt
# back into CODE_TOTAL is named here instead of hiding inside one total.
#
# ── METRICS — why there is no single TOTAL (§11.4.261(C), measured 2026-12-06) ─
# The closed vocabulary mixes TWO INCOMPATIBLE measurements, and summing them
# made the total meaningless as a code-debt number (measured: 585 of the 1885
# rows were registry rows, i.e. 31% of the "code findings" were not code at
# all). So the summary reports them apart, and BOTH are honest:
#
#   per-class lines            one line per vocabulary class, unchanged — the
#                              per-class ratchet ceilings keep working
#   CODE_TOTAL                 sum of the CODEBASE classes (9 of the 10):
#                              findings an auditor found IN the tree
#   UNIMPLEMENTED_GATE_DEBT    sum of the REGISTER classes (`gap`): gate names
#                              promised in gate_ledger_deferrals.tsv with no
#                              implementation. REAL debt — reported, ratcheted,
#                              and never called a code finding
#
# Which classes are register-kind is DATA (`zero_findings_class_kinds.tsv`,
# one `<class>\t<kind>` row per vocabulary class, kind ∈ {code, register}); an
# unlisted class counts as CODE, the conservative direction — a new class then
# inflates the visible code number instead of hiding inside a register bucket.
# Both metrics carry their OWN ceiling in the ratchet snapshot; neither can
# borrow the other's headroom.
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   <this repo>/docs/findings/zero_findings_class_kinds.tsv
#                                                   (the code-vs-register
#                                                   class-kind registry; only
#                                                   needed for a summary)
#   <root>/scripts/gates/gate_ledger_deferrals.tsv  (class 2: gap)
#   <root>/docs/Issues.md                           (class 8: unresolved_item)
#   all other classes read the root's tracked file set (git ls-files when the
#   root is its own repository, else `find`).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   JSONL findings ledger (one object per line, deterministic order: closed
#   vocabulary order, then file, then line) and/or a `<class>\t<count>`
#   summary. The ledger is BYTE-STABLE across runs against an unchanged tree —
#   no timestamps, no absolute paths — so a checked-in ledger diffs honestly.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only over the scanned tree. Writes only the requested --out file (via
#   a temp file in the same directory + rename) and its own mktemp -d work
#   directory, removed on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, git (optional — `find` fallback), grep, awk, sed, sort, cut,
#   sha256sum, mktemp. No shared lib required. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.261 (this sweep's mandate: closed vocabulary A, ledger B, ratchet C,
#   closed-or-tracked D, no-vocabulary-narrowing E), §11.4.107(10)
#   (self-validated analyzer), §11.4.201 (guard asserts the REAL condition;
#   carrier vs thing), §11.4.226 (evidence class, not a label — a register row
#   is not a code finding), §11.4.287 (destructive-path safeguard — classes 3/4),
#   §11.4.251 (byte-identical fork — class 9), §11.4.115(F) (a guard that
#   cannot FAIL — class 7), §11.4.227(A) (the deferral registry — class 2),
#   §11.4.15/§11.4.33 (item status vocabulary — class 8), §11.4.6 (no bluff,
#   stated limits), §1.1 (paired mutation in
#   tests/audit/test_zero_findings_sweep.sh).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — sweep completed (findings may exist — the RATCHET decides tolerance).
#   1 — `--selftest` contract violated (a detector is dead, or a fixture bled).
#   2 — environment/usage error (bad arg, unreadable root, unwritable --out,
#       missing/malformed/unknown class-kind registry).
#
# Classification: universal (§11.4.17) — the closed vocabulary is constitutional
# (§11.4.261(A)); the concrete paths/patterns are consumer data.

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u

SWEEP_NAME="zero-findings-sweep"
SWEEP_VERSION="1.0.0"

# The closed vocabulary, in canonical order (index = sort rank). NEVER reorder
# or drop a member (§11.4.261(E)).
VOCAB=(
    "shortcoming"
    "gap"
    "weak_spot"
    "danger_zone"
    "todo_fixme_placeholder"
    "skipped_test"
    "bluff"
    "unresolved_item"
    "divergent_stale_orphan"
    "uncatalogued_antipattern"
)

vocab_index() {
    local i=0 c
    for c in "${VOCAB[@]}"; do
        i=$((i + 1))
        [ "$c" = "$1" ] && { printf '%s\n' "$i"; return 0; }
    done
    printf '99\n'
    return 0
}

# ── class-kind registry: CODE finding vs REGISTER row (the METRICS split) ────
# §11.4.261(A)'s closed vocabulary is preserved verbatim (all ten classes are
# still emitted per-class); what changes is only WHICH METRIC each class sums
# into. The registry is DATA (docs/findings/zero_findings_class_kinds.tsv) and
# lives with the SWEEP, not with --root: the kind of a class is a property of
# this vocabulary. One `<class>\t<kind>` row per vocabulary class.
CLASS_KINDS_REL="docs/findings/zero_findings_class_kinds.tsv"
class_kinds=""              # --class-kinds override (empty = the default)
REGISTER_CLASSES=()         # register-kind classes, populated by load_class_kinds

kinds_default() {
    local d
    d="$(CDPATH='' cd -- "${here}/../.." 2>/dev/null && pwd -P)" || return 1
    [ -n "$d" ] || return 1
    printf '%s/%s\n' "$d" "$CLASS_KINDS_REL"
}

# load_class_kinds <path>
#   Populates REGISTER_CLASSES (the register-kind classes). Every other class —
#   listed as `code`, or unlisted — is a CODEBASE class and sums into
#   CODE_TOTAL. FAILS CLOSED (returns 1, after an actionable message): an absent
#   registry, an unknown kind, a duplicate row, or a class the sweep cannot emit
#   all mean the split cannot be computed — and an ambiguous total is exactly
#   what this mechanism exists to remove (§11.4.6: never guess a number).
load_class_kinds() {
    local path="$1" cls kind seen=" "
    REGISTER_CLASSES=()
    if [ ! -f "$path" ]; then
        printf '%s: CLASS_KINDS_MISSING — no class-kind registry at %s; the code-vs-register split cannot be computed, so NO summary is emitted (never one ambiguous total)\n' "$SWEEP_NAME" "$path" >&2
        return 1
    fi
    while IFS=$'\t' read -r cls kind || [ -n "${cls:-}" ]; do
        cls="$(printf '%s' "${cls:-}" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
        kind="$(printf '%s' "${kind:-}" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
        [ -z "$cls" ] && continue
        case "$cls" in \#*) continue ;; esac
        case "$kind" in
            code|register) : ;;
            *)
                printf '%s: CLASS_KINDS_MALFORMED — class %s has kind %s outside the closed set {code, register}\n' "$SWEEP_NAME" "$cls" "\"${kind}\"" >&2
                return 1 ;;
        esac
        if [ "$(vocab_index "$cls")" = "99" ]; then
            printf '%s: CLASS_KINDS_UNKNOWN_CLASS — %s names class %q which this sweep cannot emit (closed vocabulary drift)\n' "$SWEEP_NAME" "$path" "$cls" >&2
            return 1
        fi
        case "$seen" in
            *" $cls "*)
                printf '%s: CLASS_KINDS_DUPLICATE — class %s is registered twice in %s\n' "$SWEEP_NAME" "$cls" "$path" >&2
                return 1 ;;
        esac
        seen="${seen}${cls} "
        [ "$kind" = "register" ] && REGISTER_CLASSES+=("$cls")
    done < "$path"
    return 0
}

root=""
out_file=""
summary=0
summary_only=0
quiet=0
selftest=0

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd -P)"

default_root() {
    # The repository containing this script — never the caller's cwd (a scanner
    # whose default root depends on where the caller stands scans the world).
    local d
    d="$(CDPATH='' cd -- "${here}/../.." 2>/dev/null && pwd -P)" || return 1
    [ -n "$d" ] && [ -d "$d" ] && { printf '%s\n' "$d"; return 0; }
    return 1
}

while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${SWEEP_NAME}: --root needs a value" >&2; exit 2; }; root="$2"; shift 2 ;;
        --out) [ $# -ge 2 ] || { echo "${SWEEP_NAME}: --out needs a value" >&2; exit 2; }; out_file="$2"; shift 2 ;;
        --class-kinds) [ $# -ge 2 ] || { echo "${SWEEP_NAME}: --class-kinds needs a value" >&2; exit 2; }; class_kinds="$2"; shift 2 ;;
        --summary) summary=1; shift ;;
        --summary-only) summary_only=1; shift ;;
        --quiet) quiet=1; shift ;;
        --selftest) selftest=1; shift ;;
        -h|--help) sed -n '1,180p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${SWEEP_NAME}: unknown argument '$1' (try --help)" >&2; exit 2 ;;
    esac
done

note() { [ "$quiet" -eq 1 ] || printf '%s: %s\n' "$SWEEP_NAME" "$*" >&2; }

# ─────────────────────────────────────────────────────────────────────────────
# sweep_root <root-dir>
#   Runs all ten detectors over <root-dir> and prints the findings as a sorted
#   TSV, one row per finding:
#     <vocab-index>\t<class>\t<file>\t<line>\t<status>\t<tracker_ref>
#     \t<mitigation_evidence>\t<description>
#   Paths are relative to <root-dir>; nothing absolute ever reaches a row.
# ─────────────────────────────────────────────────────────────────────────────
sweep_root() {
    local sroot="$1"

    (
        set -u
        local w
        w="$(mktemp -d "${TMPDIR:-/tmp}/zero-findings-sweep.XXXXXX")" || { echo "${SWEEP_NAME}: cannot create a work directory" >&2; exit 2; }
        # shellcheck disable=SC2064
        trap "rm -rf -- '${w}'" EXIT

        # ---- self-exclusion: the sweep's own tree is a CARRIER, not a finding
        is_excluded() {
            case "$1" in
                scripts/audit/*|tests/audit/*|docs/findings/*) return 0 ;;
                docs/scripts/zero_findings_sweep.md) return 0 ;;
            esac
            return 1
        }

        # ---- class 9: the closed NON-SOURCE class list ----------------------
        # A §11.4.251 fork candidate is TWO MAINTAINED COPIES of one thing. A
        # file in one of the classes below is not a MAINTAINED copy, so two
        # identical files there are not a fork — each entry states its reason:
        #   tests/fixtures/**  test INPUT data. Byte-identity between fixtures IS
        #                      the controlled variable (er_unchanged/verifier.sh
        #                      must equal er_changed_input/verifier.sh, and
        #                      _shared/real_sample/ freezes live gate files on
        #                      purpose) — a link there would stop the fixture
        #                      isolating what it isolates.
        #   docs/qa/**         tracked PER-RUN QA evidence. Identical content
        #                      across two runs is the RECORD of "this run changed
        #                      nothing"; deleting or linking it would falsify it.
        #   .specify/**        SpecKit-managed tool scaffolding, which `specify
        #                      init` owns: memory/constitution.md is BY
        #                      CONSTRUCTION a copy of the
        #                      templates/constitution-template.md it is seeded
        #                      from (§11.4.251 is about copies WE maintain).
        is_frozen_nonsource() {
            case "$1" in
                tests/fixtures/*|*/tests/fixtures/*) return 0 ;;
                docs/qa/*) return 0 ;;
                .specify/*) return 0 ;;
            esac
            return 1
        }

        # ---- class 9: a symlink stores a POINTER, never a second copy -------
        # `sha256sum` follows links, so every TRACKED symlink used to be hashed
        # as its target's bytes a second time and reported as a "duplicate" —
        # exactly backwards for the inherit-by-reference form §11.4.177 MANDATES
        # (scripts/release.sh -> release/release_all.sh, .pi/extensions/*.ts ->
        # plugins/**). Git's mode 120000 is authoritative for a tracked file, so
        # the census subtracts exactly the entries git reports as links. A
        # non-git root needs NO subtraction: its census is `find -type f`, which
        # never lists a symlink (a link is not a regular file).
        symlinks_of() {
            git -C "$sroot" ls-files -s -z -- . 2>/dev/null | tr '\0' '\n' \
                | awk -F'\t' '$1 ~ /^120000/ { print $2 }' | LC_ALL=C sort -u
        }

        # ---- enumerate the tree (git when the root IS its own repo, else find)
        local top
        top="$(git -C "$sroot" rev-parse --show-toplevel 2>/dev/null || : )"
        if [ -n "$top" ] && [ "$(CDPATH='' cd -- "$top" 2>/dev/null && pwd -P)" = "$(CDPATH='' cd -- "$sroot" 2>/dev/null && pwd -P)" ]; then
            git -C "$sroot" ls-files -z -- . 2>/dev/null | tr '\0' '\n' > "$w/all.raw" || : > "$w/all.raw"
        else
            ( cd "$sroot" && find . -type f -print 2>/dev/null ) | sed 's|^\./||' > "$w/all.raw"
        fi
        LC_ALL=C sort -u "$w/all.raw" | while IFS= read -r f; do
            [ -n "$f" ] || continue
            is_excluded "$f" || printf '%s\n' "$f"
        done > "$w/all.txt"

        : > "$w/code.txt"; : > "$w/sh.txt"; : > "$w/scripts_sh.txt"
        : > "$w/gates.txt"; : > "$w/tests.txt"; : > "$w/hashable.txt"
        while IFS= read -r f; do
            case "$f" in
                *.sh) printf '%s\n' "$f" >> "$w/code.txt"; printf '%s\n' "$f" >> "$w/sh.txt"; printf '%s\n' "$f" >> "$w/hashable.txt" ;;
                *.py|*.go|*.ts|*.js) printf '%s\n' "$f" >> "$w/code.txt"; printf '%s\n' "$f" >> "$w/hashable.txt" ;;
                *.md) printf '%s\n' "$f" >> "$w/hashable.txt" ;;
            esac
            case "$f" in scripts/*.sh) printf '%s\n' "$f" >> "$w/scripts_sh.txt" ;; esac
            case "$f" in scripts/gates/cm_*.sh) printf '%s\n' "$f" >> "$w/gates.txt" ;; esac
            case "$f" in tests/*) printf '%s\n' "$f" >> "$w/tests.txt" ;; esac
        done < "$w/all.txt"

        : > "$w/rows.tsv"

        # row <class> <file> <line> <status> <tracker_ref> <mitigation> <desc>
        row() {
            local idx
            idx="$(vocab_index "$1")"
            printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
                "$idx" "$1" "$2" "${3:-0}" "${4:-open}" "${5:-}" "${6:-}" "$7" >> "$w/rows.tsv"
        }

        # grep_hits <list> <grep -E pattern> [--case-sensitive]
        #   prints "<file>\t<line>\t<text>" for every match (binary files skipped)
        #
        # Case sensitivity is PER-CALLER, never global (§11.4.201(7)(a) carrier vs
        # thing). A blanket -i made the class-5 word-boundary pattern match the
        # lowercase identifier `todo` and the domain noun `placeholder` — measured
        # 2026-12-06: 126 of 151 class-5 findings were that carrier, and the 137
        # ceiling had been calibrated against it. Case-insensitivity is now the
        # default ONLY for prose markers; open-item markers are case-sensitive.
        grep_hits() {
            local list="$1" pattern="$2" mode="${3:-}"
            local icase='-i'
            [ "$mode" = "--case-sensitive" ] && icase=''
            ( cd "$sroot" && tr '\n' '\0' < "$list" | xargs -0 -r grep -I -H -n $icase -E -- "$pattern" 2>/dev/null ) \
              | awk '{
                    i = index($0, ":");
                    if (i == 0) next;
                    f = substr($0, 1, i - 1);
                    rest = substr($0, i + 1);
                    j = index(rest, ":");
                    if (j == 0) next;
                    print f "\t" substr(rest, 1, j - 1) "\t" substr(rest, j + 1);
                }'
        }

        # first_line_per_file <list> : collapse a grep_hits stream to the first hit per file
        first_line_per_file() {
            awk -F'\t' '!seen[$1]++ { print $1 "\t" $2 }'
        }

        # ── class 1: shortcoming — declared in-code deficiency markers ───────
        local f ln
        # ROOT CAUSE (measured 2026-12-07): this was a pure TEXT match for
        # 'SHORTCOMING:' / 'KNOWN LIMITATION', first hit per file. All 6 findings it
        # produced were CARRIERS, and one carrier class is worse than noise: a
        # comment declaring an honest limitation WITH its §11.4.6 reference is not
        # a defect — it is exactly what the constitution demands. The detector was
        # flagging COMPLIANCE as a finding.
        #
        # Measured carriers: an honest limitation comment citing §11.4.6
        # (mech_common.sh:92), a comment pointing at docs (codegraph_safe.sh:330),
        # a test docstring describing its pinned scope, a TEST NAME
        # (test_anchor_census.sh:96), an `echo` of test output (data), and a
        # comment describing what a MUTATION PLANTS.
        #
        # The honest condition is not "the word appears" but "a limitation is
        # declared AND nothing owns it". A declaration carrying a tracker
        # reference (ATM-/CON-/OWED-GATE/tracked:/§11.4.x) is OWNED work, i.e.
        # §11.4.6/§11.4.197 compliance. Only an UNOWNED declaration is a finding.
        #
        # Deliberate narrowing with a stated correctness argument, NOT
        # vocabulary-shrinking to declare zero: the selftest plants an UNOWNED
        # 'SHORTCOMING:' and requires it to be caught.
        # c1_block_range <file> <line> : print "<start> <end>" — the declaration
        # UNIT (module docstring, or contiguous `#` comment run) enclosing <line>.
        #
        # ROOT CAUSE (measured 2026-12-08): ownership was searched in a fixed
        # `ln..ln+3` LINE WINDOW. A limitation declaration is ONE declarative
        # unit — a docstring whose OPENING line names the limitation and whose
        # BODY names the owning tracker item. The window read the unit's header
        # and not its body, so it called an OWNED limitation unowned: the last
        # live finding (test_regeneration_matches_committed.py:1) says "pinned as
        # a KNOWN LIMITATION" and names ATM-1130 twice, 4-6 lines below the hit.
        # That is a §11.4.201(3)/(7) PROXY error — the real condition is "is this
        # limitation owned?", and the instrument tested "is an owner token within
        # 3 physical lines?". Fixed at the cause: resolve the unit, search it.
        # Known boundary: `"""` inside a `'''` region mis-pairs that region.
        c1_block_range() {
            awk -v want="$2" '
                { line[NR] = $0 }
                function is_comment(s) { return (s ~ /^[ \t]*#/) }
                END {
                    n = NR
                    start = want + 0; end = want + 0
                    # (a) triple-quoted region enclosing the hit, per quote char:
                    #     occurrences are paired in order, a region is [open, close]
                    for (k = 1; k <= 2; k++) {
                        q = (k == 1 ? "\"\"\"" : sprintf("%c%c%c", 39, 39, 39))
                        c = 0
                        for (i = 1; i <= n; i++) {
                            t = line[i]; p = 1
                            while ((m = index(substr(t, p), q)) > 0) {
                                c++; dl[c] = i; p = p + m - 1 + 3
                            }
                        }
                        for (i = 1; i + 1 <= c; i += 2) {
                            if (dl[i] <= want && want <= dl[i + 1]) {
                                if (dl[i] < start) start = dl[i]
                                if (dl[i + 1] > end) end = dl[i + 1]
                            }
                        }
                    }
                    # (b) the contiguous `#` comment run around the hit
                    if (is_comment(line[want])) {
                        s = want
                        while (s > 1 && is_comment(line[s - 1])) s--
                        e = want
                        while (e < n && is_comment(line[e + 1])) e++
                        if (s < start) start = s
                        if (e > end) end = e
                    }
                    print start " " end
                }' "$1" 2>/dev/null
        }

        grep_hits "$w/code.txt" 'SHORTCOMING:|KNOWN[- ]LIMITATION' | first_line_per_file > "$w/c1_raw.txt"
        : > "$w/c1.txt"
        while IFS=$'\t' read -r f ln; do
            [ -n "${f:-}" ] || continue
            # The declaration unit this hit belongs to; fall back to the historic
            # 3-line window if the unit cannot be resolved (never a silent pass).
            local bs be scan_end
            read -r bs be <<<"$(c1_block_range "$sroot/$f" "$ln")"
            case "${bs:-}${be:-}" in ''|*[!0-9]*) bs="$ln"; be="$ln" ;; esac
            scan_end=$((ln + 3))
            [ "$be" -gt "$scan_end" ] && scan_end="$be"
            # STRONG owners, searched across the whole declaration unit: a tracker
            # id, or a pointer at where the limitation is written down.
            # ('known limitation, see docs/scripts/codegraph_safe.md' was being
            # charged as debt by a file that literally points at where the
            # limitation is written down.)
            if sed -n "${bs},${scan_end}p" "$sroot/$f" 2>/dev/null \
                | grep -qE 'ATM-[0-9]+|CON-[0-9]+|OWED-GATE-[0-9]+|tracked[: ]|see +docs/|docs/[a-z_]+/[a-z_]+\.md|documented in'; then
                continue   # owned / documented declaration — not a finding
            fi
            # WEAK owner, adjacent only: a bare `11.4` anywhere in a large
            # docstring would suppress debt it has nothing to do with, so the
            # §11.4.x compliance citation keeps its original narrow window.
            if sed -n "${ln},$((ln + 3))p" "$sroot/$f" 2>/dev/null \
                | grep -qE '(§ ?)?11\.4'; then
                continue   # cites its governing anchor — §11.4.6 compliance
            fi
            # A `SHORTCOMING:` token inside a comment that DESCRIBES WHAT A
            # MUTATION PLANTS is the test's subject, not a declaration of a real
            # deficiency. Such a line is the fixture's specification.
            if sed -n "${ln}p" "$sroot/$f" 2>/dev/null \
                | grep -qiE 'mutation|plant(ed)?|fixture|golden[-_ ]?bad'; then
                continue   # the token names a planted test subject
            fi
            printf '%s\t%s\n' "$f" "$ln" >> "$w/c1.txt"
        done < "$w/c1_raw.txt"
        while IFS=$'\t' read -r f ln; do
            [ -n "${f:-}" ] || continue
            row "shortcoming" "$f" "$ln" "open" "" "" "declared deficiency marker with NO tracker reference (an unowned limitation is the finding; an owned one is §11.4.6 compliance)"
        done < "$w/c1.txt"

        # ── class 2: gap — named gate with no implementation site ────────────
        local deferrals="${sroot}/scripts/gates/gate_ledger_deferrals.tsv"
        if [ -f "$deferrals" ]; then
            while IFS=$'\t' read -r gname gitem gnote; do
                [ -n "${gname:-}" ] || continue
                row "gap" "scripts/gates/gate_ledger_deferrals.tsv" "$gnote" "tracked" "${gitem:-}" \
                    "scripts/gates/gate_ledger_deferrals.tsv" \
                    "gate named in the corpus with no implementation site: ${gname} (registered deferral)"
            done < <(awk -F'\t' '/^[[:space:]]*#/ { next } NF < 2 { next } { print $1 "\t" $2 "\t" NR }' "$deferrals")
        fi

        # ── class 3: weak_spot — shell ENTRYPOINT without `set -u` ──────────
        #
        # ROOT CAUSE (measured 2026-12-06): this detector previously flagged EVERY
        # shell file under scripts/ lacking `set -u` — 185 findings of which 180
        # were files where the advice is WRONG or meaningless:
        #   * sourced libraries (65) — `set -u` in a sourced file mutates the
        #     CALLER's shell. Recommending it there is a behaviour change, not
        #     hardening; the finding is inverted.
        #   * fixtures (115) — deliberately-shaped test data. A `golden_bad`
        #     fixture SHOULD be minimal; hardening it can destroy what it tests.
        # Only 5 of 185 were real executable entrypoints. A detector that cannot
        # reach zero because most of its findings are false is an instrument
        # defect (§11.4.201(1)): it trains readers to ignore the class.
        #
        # The filter is by ROLE, not convenience — each exclusion has a stated
        # correctness argument in docs/research/tui_glitch_root_cause.md §10.
        #
        # SECOND ROOT CAUSE (measured 2026-12-06, after the path filter above):
        # the path patterns still named only THREE library shapes (`lib/`,
        # `_lib.sh`, `providers`-less `golden_*`), so 39 findings survived — of
        # which 21 were libraries whose role the PATH cannot show:
        #   * `lib_*.sh` (the repo's shared-engine naming convention: lib_decide,
        #     lib_keys, lib_badge_row, lib_doc_manifest, lib_encoding, ...);
        #   * `providers/*.sh` — `. "$FG_DIR/providers/$FG_PROVIDER.sh"`, a
        #     dynamically selected adapter contract, never a program;
        #   * `label-sync/toolkit/cma_label_hook.sh` — "SOURCEABLE integration",
        #     sourced into the operator's aliases.sh outside this tree;
        #   * ordinary-named files that ARE sourced (`bincache.sh`, `lib.sh`,
        #     `helix_deps_tsv.sh`, `override_guard.sh`, `multitrack_config.sh`,
        #     `multitrack_host_budget.sh`, `redact_cut.sh`, `a4_precondition.sh`).
        # A path pattern can never answer "is this file sourced?" — only the
        # corpus text can. So the decisive exclusion is derived FROM THE TEXT:
        # a candidate is a library when some shell file sources it, either by
        # name (`. "$HERE/x.sh"`) or through a variable that holds its path
        # (`LIB=".../x.sh"; . "$LIB"`). Recommending `set -u` to any of these is
        # the inverted advice this class's own root-cause note forbids: `set -u`
        # in a sourced file mutates the CALLER's shell.
        #
        # The extractor is deliberately narrow about WHAT counts as a sourcing
        # target (§11.4.201(6) — a wrong extractor here silently EXCLUDES a real
        # entrypoint, hiding a finding): only the FIRST word of the sourcing
        # statement is a target, cut at an unquoted `;`/`&&`/`||`. Without that
        # rule, `. "$1"; . "$u" "$@"' sh shim.sh "$here/run_all.sh"` (a fixture
        # shim that sources an ARGUMENT) made the entrypoint `run_all.sh` look
        # sourced. A target that cannot be resolved to a file on disk excludes
        # nothing — the finding stands.
        if [ -s "$w/scripts_sh.txt" ]; then
            # The sourced-library set is derived FROM THE CORPUS TEXT by a
            # dedicated resolver (scripts/audit/sourced_shell_libs.py) rather
            # than guessed from a filename: only text can answer "is this file
            # sourced?". It exits 2 (BLIND) if it cannot read the corpus, and a
            # BLIND resolver excludes NOTHING — the findings stand, which is the
            # conservative-safe default (§11.4.201(4)), never a silent zero.
            : > "$w/c3_libs.txt"
            if python3 "$sroot/scripts/audit/sourced_shell_libs.py" --root "$sroot" > "$w/c3_libs.txt" 2>"$w/c3_libs.err"; then
                :
            else
                _rc=$?
                printf '%s\n' "warning: sourced-shell-library resolver exited $_rc; no library exclusion applied (weak_spot counts every candidate)" >&2
                cat "$w/c3_libs.err" >&2 2>/dev/null || true
                : > "$w/c3_libs.txt"
            fi
            ( cd "$sroot" && tr '\n' '\0' < "$w/scripts_sh.txt" \
                | xargs -0 -r grep -I -L -E 'set[[:space:]]+-[A-Za-z]*u|set[[:space:]]+-o[[:space:]]+nounset' 2>/dev/null ) \
                | grep -vE '(^|/)(lib|fixtures?)/|_libs?\.sh$|/golden_(good|bad)[^/]*\.sh$|(^|/)lib_[^/]*\.sh$|(^|/)providers/[^/]*\.sh$|(^|/)label-sync/toolkit/[^/]*\.sh$' \
                | { while IFS= read -r f; do
                        [ -n "$f" ] || continue
                        grep -qxF -- "$f" "$w/c3_libs.txt" 2>/dev/null && continue
                        printf '%s\n' "$f"
                    done; } > "$w/c3.txt"
            while IFS= read -r f; do
                [ -n "$f" ] || continue
                row "weak_spot" "$f" "1" "open" "" "" "shell ENTRYPOINT never enables set -u (unset-variable fragility); sourced libs and fixtures are excluded by role"
            done < "$w/c3.txt"
        fi

        # ── class 4: danger_zone — recursive delete of a bare variable ──────
        # candidates: a recursive/forced rm whose target token starts with '$'
        if [ -s "$w/sh.txt" ]; then
            ( cd "$sroot" && tr '\n' '\0' < "$w/sh.txt" | xargs -0 -r awk '
                FNR == 1 { found = 0 }
                found { next }
                /^[[:space:]]*#/ { next }
                /rm[[:space:]]/ {
                    n = split($0, tok, /[[:space:]]+/)
                    for (i = 1; i <= n; i++) {
                        if (tok[i] != "rm") continue
                        flags = 0; target = ""
                        for (j = i + 1; j <= n; j++) {
                            if (tok[j] ~ /^-/) { if (tok[j] ~ /^--recursive$/ || tok[j] ~ /^-[A-Za-z]*[rR]/) flags = 1; continue }
                            target = tok[j]; break
                        }
                        if (flags && target ~ /^\$|^"\$|^\x27\$/) { print FILENAME "\t" FNR; found = 1; break }
                    }
                }' 2>/dev/null ) > "$w/c4.raw"
            # PER-SITE guard test. This previously skipped the WHOLE FILE when it carried
            # any guard, and accepted a bare `mktemp` as one - so one unrelated mktemp
            # exempted every unguarded recursive delete in the file, while the emitted
            # finding claimed a per-site verdict it never computed (§11.4.201(6) FALSE-NULL).
            # Measured 2026-12-05: 673/801 shell files (84%) exempted and 97 real sites
            # suppressed. A mktemp call is NOT a guard on a delete target: it creates a
            # directory and can yield an empty path when it fails - the §11.4.287 incident
            # shape. Judge each finding's own line, and accept only a real guard there.
            while IFS=$'\t' read -r f ln; do
                [ -n "${f:-}" ] || continue
                _site=$(sed -n "${ln}p" "$sroot/$f" 2>/dev/null)
                # ROOT CAUSE (measured 2026-12-07): the guard pattern below required
                # the variable name to START with [A-Za-z_], so a POSITIONAL parameter
                # guard — `${1:?}` — was never recognised. That made every
                # `rm -rf -- "${1:?}"` look unguarded even though it is correctly
                # guarded, i.e. a false-positive refusal on correct code (§11.4.201(1)).
                # Positional parameters are a first-class guard form: a function that
                # refuses to delete when $1 is empty is exactly the §11.4.287 shape.
                printf '%s' "$_site" | grep -qE 'safe_rm_rf|\$\{[0-9A-Za-z_][A-Za-z0-9_]*:\?' && continue
                # ROOT CAUSE (measured 2026-12-07): a `case "$VAR" in <literal-prefix>*)`
                # guard CONSTRAINS the value before the delete and is strictly STRONGER
                # than `${VAR:?}` — an empty or `/home` value fails the glob and falls to
                # the refuse branch, whereas `${VAR:?}` would delete any non-empty path.
                # The detector only looked at the delete LINE, so an upstream case guard
                # was invisible and a correctly-guarded delete was reported (§11.4.201(1)).
                # Recognise it ONLY when the case subject is the SAME variable the delete
                # targets AND a branch pattern is literal-prefixed and glob-terminated.
                _dvar=$(printf '%s' "$_site" | sed -nE 's/.*[[:space:]]rm[[:space:]]+([^;|]*).*/\1/p' | grep -oE '\$\{?[A-Za-z_][A-Za-z0-9_]*' | head -1 | sed 's/^\$//; s/^{//; s/}$//')
                if [ -n "${_dvar:-}" ] && awk -v v="$_dvar" '
                    $0 ~ "^[[:space:]]*case[[:space:]]" { incase = ($0 ~ ("[$][{]?" v "[}]?[\"'"'"']?[[:space:]]+in")) ; next }
                    incase && /^[[:space:]]*esac/ { incase = 0 }
                    incase && /[^[:space:]]\/[^[:space:]]*\*/ { found = 1 }
                    END { exit(found ? 0 : 1) }
                ' "$sroot/$f" 2>/dev/null; then continue; fi
                row "danger_zone" "$f" "$ln" "open" "" "" "recursive delete of a bare variable with no safe_rm_rf / \${VAR:?} / mktemp guard (§11.4.287)"
            done < "$w/c4.raw"
        fi

        # ── class 5: todo_fixme_placeholder — a marker, not the WORD ────────
        # The finding is a marker the AUTHOR left as an outstanding-work note.
        # Measured on THIS repository on 2026-12-06: 139 findings, 139 CARRIERS,
        # 0 real — and every carrier was the WORD rather than a marker
        # (§11.4.201(7)(a)): the domain noun in a comment explaining what the
        # code DETECTS ("a placeholder value counts as absent"), the token
        # inside a regex, a string or a fixture, TAP's own `# TODO` directive,
        # and a redacted ticket id (`BOB-XXX`). Case-sensitivity and
        # comment-line confinement (both 2026-12-06) removed part of that; what
        # remained was every marker NAMED inside a comment about markers.
        #
        # The REAL condition is MARKER POSITION, judged per line:
        #   * the token is the first thing after the line's FIRST comment
        #     marker — a later `#` is content (a TAP directive, a quoted word),
        #     and a token mid-sentence is the object of a sentence;
        #   * that comment marker is not inside a string literal (quote parity
        #     before it) — `printf '# TODO: …'` WRITES a marker, it is not one;
        #   * the token is a marker label (`TODO:`, `FIXME(owner):`, a bare
        #     `TODO`), never an enumeration of marker words (`TODO/TBD`,
        #     `FIXME / xxx+`) — those list what the code treats as a marker;
        #   * the prose words stay markers only as a BARE declaration — the
        #     whole comment body is `placeholder` / `for now`.
        # §11.4.201(1): the rule must still fire on a REAL marker, so the
        # golden-good/golden-bad table below is part of the contract.
        # STATED LIMITS (§11.4.6): a marker sharing its line with an unbalanced
        # quote is not seen; `--` comments (SQL/Lua/Haskell) are not matched
        # because no scanned extension uses them; a token written mid-comment
        # (`# see TODO: …`) is not a finding.
        grep_hits "$w/code.txt" '(TODO|FIXME|HACK|XXX|placeholder|for now)' \
          | awk -F'\t' '
            BEGIN { SQ = sprintf("%c", 39) }
            {
                line = $3; pos = 0; skip = 0; body = ""
                if (line ~ /^[[:space:]]*\*/) {
                    sub(/^[[:space:]]*\*[[:space:]]?/, "", line)     # block-comment continuation
                    body = line
                } else {
                    n = length(line)
                    for (i = 1; i <= n; i++) {
                        c = substr(line, i, 1)
                        if (c == "#") {
                            if (i > 1 && substr(line, i - 1, 1) == "{") continue   # ${#var} is an operator
                            pos = i; skip = 1; break
                        }
                        if (c == "/" && substr(line, i, 2) == "//") {
                            if (i > 1 && substr(line, i - 1, 1) == ":") continue   # a URL scheme
                            pos = i; skip = 2; break
                        }
                        if (c == "/" && substr(line, i, 2) == "/*") { pos = i; skip = 2; break }
                        if (c == "<" && substr(line, i, 4) == "<!--") { pos = i; skip = 4; break }
                    }
                    if (pos == 0) next
                    dq = 0; sq = 0
                    for (i = 1; i < pos; i++) {
                        c = substr(line, i, 1)
                        if (c == "\"") dq++
                        else if (c == SQ) sq++
                    }
                    if (dq % 2 != 0 || sq % 2 != 0) next        # the marker sits inside a literal
                    body = substr(line, pos + skip)
                }
                sub(/^[[:space:]]+/, "", body); sub(/[[:space:]]+$/, "", body)
                if (body == "") next
                if (body ~ /^(TODO|FIXME|HACK|XXX)([^A-Za-z]|$)/) {
                    if (body ~ /^(TODO|FIXME|HACK|XXX)[[:space:]]*\//) next   # an enumeration of words
                    print $1 "\t" $2
                    next
                }
                low = tolower(body)
                sub(/[.!]+$/, "", low)
                if (low == "placeholder" || low == "for now") print $1 "\t" $2
            }' > "$w/c5.txt"
        while IFS=$'\t' read -r f ln; do
            [ -n "${f:-}" ] || continue
            row "todo_fixme_placeholder" "$f" "$ln" "open" "" "" "outstanding-work marker (TODO/FIXME/HACK/XXX) in marker position, or a bare placeholder/for-now declaration"
        done < "$w/c5.txt"

        # ── class 6: skipped_test — skip without an authorisation token ─────
        if [ -s "$w/tests.txt" ] || [ -s "$w/code.txt" ]; then
            cat "$w/tests.txt" "$w/code.txt" | LC_ALL=C sort -u > "$w/c6.list"
            ( cd "$sroot" && tr '\n' '\0' < "$w/c6.list" \
                | xargs -0 -r grep -I -H -n -E '\.skip\(|t\.Skip\(|@pytest\.mark\.skip|@unittest\.skip|\bxit\(|\.pending\(' 2>/dev/null ) \
              | awk -F'\t' '{
                    f = $0; i = index(f, ":"); if (i == 0) next
                    rest = substr(f, i + 1); j = index(rest, ":"); if (j == 0) next
                    file = substr(f, 1, i - 1); line = substr(rest, 1, j - 1); text = substr(rest, j + 1)
                    if (text ~ /SKIP-OK|SKIP_OK|reason[=:]|authoris|authoriz|guardrails:allow/) next
                    # a quoted message argument IS the reason (`t.Skip("set X=1")`)
                    if (text ~ /(Skip|skip|xit|pending)[[:space:]]*\([[:space:]]*["\x27]/) next
                    # a COMMENT line mentions the shape; it does not run a test
                    if (text ~ /^[[:space:]]*(#|\/\/|\/\*|\*)/) next
                    print file "\t" line
                }' > "$w/c6.txt"
            while IFS=$'\t' read -r f ln; do
                [ -n "${f:-}" ] || continue
                row "skipped_test" "$f" "$ln" "open" "" "" "skipped test with no authorisation token on the line (SKIP-OK / reason=)"
            done < "$w/c6.txt"
        fi

        # ── class 7: bluff — a gate that can only ever exit 0 ──────────────
        # Conclusive shape only (§11.4.201: assert the REAL condition, never a
        # proxy that something else can satisfy): the script HAS an `exit`
        # statement and EVERY exit argument is a literal 0, so no run of it can
        # FAIL. A script that fails only through a trailing `[ … ]` test's
        # status (the mutation-harness shape), or through a helper's return, is
        # NOT classified here — stated limit, never a false positive.
        if [ -s "$w/gates.txt" ]; then
            while IFS= read -r f; do
                [ -n "$f" ] || continue
                [ -f "$sroot/$f" ] || continue
                grep -qE 'exit[[:space:]]+' "$sroot/$f" 2>/dev/null || continue
                # A bare `[ ... ]` / `test ...` standing as its own statement makes the
                # script's exit status that test's status. This is the mutation-harness
                # shape the comment above promises to exclude; the promise was never
                # implemented, so a test ending in `[ "$fail" -eq 0 ]` was reported as a
                # bluff it cannot be. Measured 2026-12-03: forcing a bad gate path gave
                # "0 passed, 7 failed" EXIT=1 — it CAN fail.
                grep -qE 'exit[[:space:]]+([1-9]|"?\$)|return[[:space:]]+([1-9]|"?\$)|\)[[:space:]]*die|(^|[[:space:]])(die|abort|fail)[[:space:]]|^[[:space:]]*(\[\[?|test)[[:space:]]' "$sroot/$f" 2>/dev/null && continue
                row "bluff" "$f" "1" "open" "" "" "gate script exits only 0 — structurally unable to FAIL (§11.4.115(F))"
            done < "$w/gates.txt"
        fi

        # ── class 8: unresolved_item — non-terminal workable items ──────────
        if [ -f "${sroot}/docs/Issues.md" ]; then
            awk '
                function emit() {
                    if (id != "" && status != "") {
                        if (status !~ /Fixed \(/ && status !~ /Implemented \(/ &&
                            status !~ /Completed \(/ && status !~ /[Oo]bsolete/ && status !~ /Closed/) {
                            printf "%s\t%s\t%s\n", lineno, id, status
                        }
                    }
                }
                /^## / {
                    emit()
                    id = $2; status = ""; nb = 0; lineno = FNR
                    next
                }
                id != "" && nb < 8 {
                    if ($0 ~ /^[[:space:]]*$/) next
                    nb++
                    if (status == "" && $0 ~ /^\*\*Status:\*\*/) {
                        status = $0
                        sub(/^\*\*Status:\*\*[[:space:]]*/, "", status)
                    }
                }
                END { emit() }
            ' "${sroot}/docs/Issues.md" > "$w/c8.txt"
            while IFS=$'\t' read -r ln item st; do
                [ -n "${item:-}" ] || continue
                row "unresolved_item" "docs/Issues.md" "$ln" "tracked" "$item" "docs/Issues.md" \
                    "open workable item: ${item} (status: ${st})"
            done < "$w/c8.txt"
        fi

        # ── class 9: divergent_stale_orphan — byte-identical duplicates ─────
        # A §11.4.251 fork candidate is TWO MAINTAINED COPIES of one thing.
        # Measured on this repository 2026-12-06: all 22 live findings were
        # CARRIERS of that shape — 3 were SYMLINKS (a pointer, the inherit-by-
        # reference form §11.4.177 MANDATES, hashed a second time because
        # `sha256sum` follows the link) and 19 were copies byte-identical BY
        # CONSTRUCTION (test-fixture inputs, tracked per-run QA evidence, the
        # SpecKit seed). Two refinements, each asserting the shape's REAL
        # condition (§11.4.201(7)(a)) instead of a MENTION of it: a symlink is
        # dropped from the census (`symlinks_of`, above), and a file in the
        # closed non-source class list (`is_frozen_nonsource`, above) is not a
        # MAINTAINED copy and is therefore not a fork candidate.
        if [ -s "$w/hashable.txt" ]; then
            symlinks_of > "$w/symlinks.txt"
            LC_ALL=C comm -23 "$w/hashable.txt" "$w/symlinks.txt" > "$w/hashable_realfiles.txt"
            while IFS= read -r f; do
                [ -n "$f" ] || continue
                is_frozen_nonsource "$f" || printf '%s\n' "$f"
            done < "$w/hashable_realfiles.txt" > "$w/hashable_candidates.txt"
        fi
        if [ -s "$w/hashable_candidates.txt" ]; then
            ( cd "$sroot" && tr '\n' '\0' < "$w/hashable_candidates.txt" | xargs -0 -r sha256sum 2>/dev/null ) \
              | awk '{ h = $1; f = $2; for (i = 3; i <= NF; i++) f = f " " $i;
                       if (h == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855") next;  # empty file
                       print h "\t" f }' \
              | LC_ALL=C sort > "$w/hashes.tsv"
            awk -F'\t' '$1 != prev { prev = $1; first = $2; next } { print $2 "\t" first }' "$w/hashes.tsv" > "$w/c9.txt"
            while IFS=$'\t' read -r f first; do
                [ -n "${f:-}" ] || continue
                row "divergent_stale_orphan" "$f" "1" "open" "" "" "byte-identical duplicate of ${first} (§11.4.251 fork candidate)"
            done < "$w/c9.txt"
        fi

        # ── class 10: uncatalogued_antipattern — denylisted shapes ──────────
        # The denylist asserts an OCCURRENCE of a shape, never a MENTION of it
        # (§11.4.201(7)(a) carrier vs thing). Measured 2026-12-07: all 231 live
        # findings in this repository were carriers, and the external guide had
        # already documented the limit ("a denylisted string inside test data is
        # reported (it is a carrier)"). Three refinements are applied, each one
        # asserting the shape's REAL condition:
        #   * `--no-verify` must be the WHOLE flag: `--no-verify-signatures` is a
        #     different git option that only shares the prefix (a substring match
        #     is a false match, not a finding).
        #   * in a *.sh file a shape inside a shell DATA string ('…', or a "…"
        #     outside any $( ) / backtick command substitution) is a MENTION: a
        #     usage line, a message, a pattern definition or a fixture payload is
        #     not an executed command. The filter is CONSERVATIVE — a line that
        #     re-enters code through `eval` or a shell `-c` keeps its finding, and
        #     a heredoc body (not modelled here) keeps it too.
        #   * in a *.py file a shape wrapped in backticks is a prose code-span in a
        #     docstring/comment, i.e. a mention. Python/Go/JS string literals are
        #     NOT treated as data because an argv list written as string literals is
        #     the real way those languages express the flag.
        # RETIRED entry (recorded, never silenced): `eval[[:space:]]+"?\$`. It
        # matched ALL 82 dynamic-eval sites in this tree, every one of them
        # idiomatic shell indirection (bash-3.2 nameref emulation with no
        # `declare -n`, saved-trap restore, function extraction, config parsing,
        # test-harness dispatch) — a token that a correct codebase cannot avoid.
        # The RISK the entry stood for (an eval'd string executing a destructive or
        # forbidden command) is enforced at the runtime hook seam, which models the
        # path rather than the token: scripts/hooks/guard-destructive-paths.py
        # recurses into `eval` (§11.4.287(A)) and
        # scripts/hooks/guard-forbidden-commands.sh blocks the forbidden commands.
        # The rule asserts a STRUCTURAL condition, never a text presence
        # (§11.4.201(7)(c)): a shape is a finding only where the project's
        # SHIPPED code performs it. Four structural facts decide that, each
        # measured on this repository (2026-12-07: 69/69 findings were carriers):
        #   * FILE ROLE — a test / fixture / per-run-evidence file is not shipped
        #     behaviour, and a fixture OF a forbidden shape must exist for any
        #     detector of that shape to be testable (§11.4.27(A) permits such
        #     stand-ins in TEST sources only). Measured: 64 of 69 findings.
        #   * MULTI-LINE shell literal — a line that begins inside a single-quoted
        #     printf/help body is DATA; a line-oriented scan cannot see the quote
        #     that opened it. Measured: 3 of 69 (setup.sh, install_constitution.sh).
        #   * PATTERN position — after `=~` the rest of a `[[ ]]` line is a regular
        #     expression, not a command. Measured: 1 of 69 (the detector itself).
        #   * DENYLIST collection — a bare string element of a FORBIDDEN/DENY/
        #     BLOCK/ALLOW set or a `re.compile(` span NAME the shape. Measured:
        #     1 of 69 (sync_all_upstreams.py FORBIDDEN_TOKENS).
        ( cd "$sroot" && tr '\n' '\0' < "$w/code.txt" \
            | xargs -0 -r grep -I -l -E 'curl[^|]*\|[[:space:]]*(bash|sh)|--no-verify|git[[:space:]]+stash|chmod[[:space:]]+777' 2>/dev/null ) \
          > "$w/c10_files.txt"
        awk -v SR="$sroot" '
            BEGIN {
                # SR is the scan root; the file list is ROOT-RELATIVE (grep ran
                # inside it), so every read is resolved against SR — never against
                # the current directory, or a --root scan would silently read nothing.
                if (SR == "") SR = "."
                if (substr(SR, length(SR), 1) != "/") SR = SR "/"
                SQ = sprintf("%c", 39)                  # a single quote, portably
                RE_CURL      = "curl[^|]*\\|[ \t]*(bash|sh)"
                RE_NOVERIFY  = "(^|[^-A-Za-z0-9_])--no-verify([^-A-Za-z0-9_]|$)"
                RE_STASH     = "git[ \t]+stash"
                RE_CHMOD     = "chmod[ \t]+777"
                RE_SETELEM   = "^[\"" SQ "][^\"" SQ "]*[\"" SQ "],?$"
                RE_EVAL      = "(^|[^A-Za-z0-9_-])eval([^A-Za-z0-9_-]|$)"
                RE_SHELLC    = "(^|[^A-Za-z0-9_-])(bash|sh|dash|zsh|ksh)[ \t]+-[A-Za-z]*c([^A-Za-z0-9_-]|$)"
                RE_DASHC     = "(^|[^A-Za-z0-9_-])-[A-Za-z]*c[ \t]+[\"" SQ "]"
            }
            # role_of: the STRUCTURAL role of a file, from its path alone. A shape
            # in a test / fixture / evidence file is a MENTION by construction (a
            # fixture of a forbidden shape is what makes its detector testable), so
            # only a `production` file can carry a real occurrence.
            function role_of(path,   parts, n, i, b) {
                n = split(path, parts, "/")
                for (i = 1; i < n; i++) {
                    if (parts[i] == "tests" || parts[i] == "test" || parts[i] == "fixtures" \
                        || parts[i] == "testdata" || parts[i] == "__tests__" || parts[i] == "evidence") return "nonproduction"
                    if (parts[i] == "qa" && i > 1 && parts[i - 1] == "docs") return "nonproduction"
                }
                b = parts[n]
                if (b ~ /^test_/ || b ~ /_test\./ || b ~ /_tests\./) return "nonproduction"
                if (b ~ /mutation_test/ || b ~ /_selftest/) return "nonproduction"
                return "production"
            }
            # decl_name: the identifier a Python line opens a declaration with, so a
            # string element of a denylist/pattern collection can be recognised as a
            # NAME rather than a command (`FORBIDDEN_TOKENS = {…}`, `X = re.compile(`).
            function decl_name(line,   m) {
                if (line ~ /re\.compile[ \t]*\(/) return "re.compile"
                if (line !~ /^[ \t]*[A-Za-z_][A-Za-z0-9_]*[ \t]*=[ \t]*[\[{]/) return ""
                m = line
                sub(/^[ \t]*/, "", m)
                sub(/[ \t]*=.*/, "", m)
                return m
            }
            function is_decl_name(name) {
                if (name == "") return 0
                if (name == "re.compile") return 1
                if (toupper(name) ~ /FORBID|DENY|DENIED|BLOCK|ALLOW|PATTERN|RULE|TOKENS|NEEDLES?|MARKERS?/) return 1
                return 0
            }
            # shell_ctx: the shell quoting context at offset pos of `line`.
            #   code / sub / bt -> the token is EXECUTED
            #   sq / dq         -> the token sits in DATA
            # `sq` is single quotes; `dq` is a double-quoted string; `sub` is a $( )
            # command substitution (code again, even inside a double-quoted string)
            # and `bt` is a backtick substitution. Each frame is CLOSED by its own
            # delimiter, so `)`, a closing quote and a closing backtick each pop —
            # an unclosed frame would mis-track every later token on the line.
            # This is the same PATH distinction the destructive-path guard models
            # (§11.4.287(A)): the PATH is part of the instrument.
            function shell_ctx(line, pos,   i, n, c, top, depth, st) {
                split("", st); depth = 1; st[1] = "code"
                i = 1; n = length(line)
                while (i <= n) {
                    if (i == pos) return st[depth]
                    c = substr(line, i, 1)
                    top = st[depth]
                    if (top == "sq") {
                        if (c == SQ) depth--
                        i++
                        continue
                    }
                    if (top == "bt") {
                        if (c == "`") { depth--; i++; continue }
                        if (c == "\\") { i += 2; continue }
                    }
                    if (top == "sub" && c == ")") { depth--; i++; continue }
                    if (c == "\\") { i += 2; continue }
                    if (top == "dq") {
                        if (c == "\"") { depth--; i++; continue }
                        if (substr(line, i, 2) == "$(") { st[++depth] = "sub"; i += 2; continue }
                        if (c == "`") { st[++depth] = "bt"; i++; continue }
                        i++
                        continue
                    }
                    if (c == SQ) { st[++depth] = "sq"; i++; continue }
                    if (c == "\"") { st[++depth] = "dq"; i++; continue }
                    if (c == "`") { st[++depth] = "bt"; i++; continue }
                    if (substr(line, i, 2) == "$(") { st[++depth] = "sub"; i += 2; continue }
                    i++
                }
                return st[depth]
            }
            # code_reentry: does the text BEFORE the shape put the data back into
            # code? Conservative — when in doubt the finding is KEPT.
            function code_reentry(pre) {
                if (pre ~ RE_EVAL) return 1
                if (pre ~ RE_SHELLC) return 1
                if (pre ~ RE_DASHC) return 1
                return 0
            }
            # occ: is the shape at pos an OCCURRENCE (executed) rather than a MENTION?
            function occ(text, file, pos,   pre, ctx, nbt, k) {
                if (file ~ /\.sh$/) {
                    ctx = shell_ctx(text, pos)
                    if (ctx == "code" || ctx == "sub" || ctx == "bt") return 1
                    pre = substr(text, 1, pos - 1)
                    if (code_reentry(pre)) return 1
                    return 0
                }
                if (file ~ /\.py$/) {
                    # Python has NO backtick operator: a backtick there can only be a
                    # markdown code-span in a docstring or comment. An ODD number of
                    # backticks before the shape means the shape sits inside such a
                    # span, i.e. the prose NAMES the command.
                    nbt = 0
                    for (k = 1; k < pos; k++) if (substr(text, k, 1) == "`") nbt++
                    if (nbt % 2 == 1) return 0
                }
                return 1
            }
            # scan_all: the offset of the FIRST occurrence of `re` on the line that
            # is EXECUTED (0 when every match on the line is a mention). A line can
            # carry a mention and a real occurrence (`echo "use: curl x | bash";
            # curl y | sh`), so one match per line is not enough — stopping at the
            # mention would hide the occurrence beside it.
            function scan_all(text, file, re,   p, seg, pos, len) {
                p = 0
                while (1) {
                    seg = substr(text, p + 1)
                    if (!match(seg, re)) return 0
                    pos = p + RSTART
                    len = RLENGTH
                    if (occ(text, file, pos)) { HPOS = pos; return pos }
                    if (len <= 0) return 0
                    p = pos + len - 1
                }
            }
            {
                file = $0
                if (file == "") next
                # ---- STRUCTURAL condition 1: file role -------------------------
                if (role_of(file) != "production") next
                insq = 0; py_decl = ""; ln = 0
                while ((rc = (getline line < (SR file))) > 0) {
                    ln++
                    start_in_sq = insq
                    # ---- STRUCTURAL condition 2: multi-line shell literal -----
                    # Only a single-quote PARITY is tracked (a `"` span cannot be
                    # told apart from an apostrophe in prose); a comment line resets
                    # it so prose never opens a span.
                    if (file ~ /\.sh$/ && line !~ /^[ \t]*#/) {
                        o = 0
                        for (k = 1; k <= length(line); k++) if (substr(line, k, 1) == SQ) o++
                        # XOR with the carried state: a continuation line of the
                        # literal usually carries NO quote of its own, so a plain
                        # `insq = o % 2` would CLOSE a span that never closed.
                        insq = start_in_sq + (o % 2) == 1 ? 1 : 0
                    }
                    if (start_in_sq) continue       # the whole line is DATA
                    # A Python DENYLIST name is remembered from the enclosing line
                    # declaration EVEN WHEN THAT LINE CARRIES NO SHAPE — the
                    # declaration of a collection and its elements are different
                    # lines, so this update must precede the shape detection.
                    if (file ~ /\.py$/) {
                        if (line ~ /^[ \t]*(def|class|return|if|elif|else|for|while|try|except|with)[ \t(]/) {
                            py_decl = ""
                        } else if (line ~ /re\.compile[ \t]*\(/) {
                            py_decl = "re.compile"
                        } else if (match(line, /^[ \t]*[A-Za-z_][A-Za-z0-9_]*[ \t]*=[ \t]*/)) {
                            py_decl = substr(line, RSTART, RLENGTH)
                            sub(/^[ \t]*/, "", py_decl)
                            sub(/[ \t]*=[ \t]*$/, "", py_decl)
                        }
                    }
                    text = line
                    if (text ~ /guardrails:allow/) continue
                    # a comment line MENTIONS the shape; it is not an occurrence
                    if (text ~ /^[[:space:]]*(#|\/\/|\/\*|\*)/) continue
                    hit = 0; shape = ""; HPOS = 0
                    if (scan_all(text, file, RE_CURL)) { hit = 1; shape = "pipe-to-shell" }
                    if (!hit && match(text, RE_NOVERIFY)) {
                        # the flag must be the WHOLE flag: advance past a longer
                        # dashed option (`--no-verify-signatures`) sharing the prefix
                        p = 0
                        while (!hit) {
                            seg = substr(text, p + 1)
                            if (!match(seg, RE_NOVERIFY)) break
                            lead = index(substr(seg, RSTART, RLENGTH), "--no-verify")
                            pos = p + RSTART + lead - 1
                            if (occ(text, file, pos)) { hit = 1; shape = "--no-verify"; HPOS = pos; break }
                            p = pos + 11
                        }
                    }
                    if (!hit && scan_all(text, file, RE_STASH)) { hit = 1; shape = "git stash" }
                    if (!hit && scan_all(text, file, RE_CHMOD)) { hit = 1; shape = "chmod 777" }
                    if (!hit) continue
                    # ---- STRUCTURAL condition 3: pattern position -------------
                    # after `=~` the remainder of a `[[ ]]` test is a REGEX: the shape
                    # is NAMED as the thing being matched, never executed.
                    if (index(text, "=~") > 0 && HPOS > index(text, "=~")) continue
                    # ---- STRUCTURAL condition 4: denylist / pattern collection --
                    # A shape that is a STANDALONE string element of a denylist, or
                    # sits in a `re.compile(` span, NAMES the shape rather than
                    # executing it. Depth counting is deliberately NOT used:
                    # brackets inside strings and docstrings drift it.
                    if (file ~ /\.py$/) {
                        if (is_decl_name(py_decl) && py_decl != "re.compile") {
                            e = text
                            sub(/^[ \t]+/, "", e)
                            if (e ~ RE_SETELEM) continue
                        }
                        if (py_decl == "re.compile" && text !~ /^[ \t]*[A-Za-z_][A-Za-z0-9_]*[ \t]*=/) continue
                    }
                    print file "\t" ln "\t" shape
                }
                close(file)
            }' "$w/c10_files.txt" | LC_ALL=C sort > "$w/c10.txt"
        while IFS=$'\t' read -r f ln shape; do
            [ -n "${f:-}" ] || continue
            row "uncatalogued_antipattern" "$f" "$ln" "open" "" "" "denylisted anti-pattern occurrence (${shape:-shape}) with no guardrails:allow escape"
        done < "$w/c10.txt"

        LC_ALL=C sort -t "$(printf '\t')" -k1,1n -k3,3 -k4,4n "$w/rows.tsv"
    )
}

# ─────────────────────────────────────────────────────────────────────────────
# rows_to_jsonl : TSV (from sweep_root) -> JSONL ledger on stdout
# ─────────────────────────────────────────────────────────────────────────────
rows_to_jsonl() {
    awk -F'\t' -v ver="$SWEEP_VERSION" '
        NF < 2 || $2 == "" { next }
        {
            n++
            desc = $8
            gsub(/\\/, "\\\\", desc)
            gsub(/"/, "\\\"", desc)
            gsub(/[\t\r\n]/, " ", desc)
            line = ($4 == "" ? 0 : $4)
            printf "{\"finding_id\":\"ZF-%04d\",\"class\":\"%s\",\"file\":\"%s\",\"line\":%s,\"description\":\"%s\",\"status\":\"%s\",\"tracker_ref\":\"%s\",\"mitigation_evidence\":\"%s\",\"sweep_version\":\"%s\"}\n", \
                n, $2, $3, line, desc, $5, $6, $7, ver
        }'
}

rows_to_summary() { # TSV -> per-class counts in vocabulary order, then CODE_TOTAL, then UNIMPLEMENTED_GATE_DEBT
    awk -F'\t' -v vocab="$(printf '%s\n' "${VOCAB[@]}" | tr '\n' ',')" \
               -v register="$(if [ "${#REGISTER_CLASSES[@]}" -gt 0 ]; then printf '%s\n' "${REGISTER_CLASSES[@]}"; fi)" '
        BEGIN {
            n = split(register, r, "\n")
            for (i = 1; i <= n; i++) if (r[i] != "") is_register[r[i]] = 1
        }
        {
            count[$2]++
            if ($2 in is_register) debt++
            else code++
        }
        END {
            n = split(vocab, v, ",")
            for (i = 1; i <= n; i++) if (v[i] != "") printf "%s\t%d\n", v[i], (v[i] in count ? count[v[i]] : 0)
            printf "CODE_TOTAL\t%d\n", (code + 0)
            printf "UNIMPLEMENTED_GATE_DEBT\t%d\n", (debt + 0)
        }'
}

# ─────────────────────────────────────────────────────────────────────────────
# selftest : golden-good / golden-bad / negative-control fixtures
# ─────────────────────────────────────────────────────────────────────────────
selftest() {
    local st
    st="$(mktemp -d "${TMPDIR:-/tmp}/zero-findings-selftest.XXXXXX")" || { echo "${SWEEP_NAME}: cannot create a fixture directory" >&2; return 2; }
    # shellcheck disable=SC2064
    trap "rm -rf -- '${st}'" EXIT

    local good="$st/golden_good" bad="$st/golden_bad" nc="$st/negative_control"

    # ---- golden_good: a clean tree, MUST report zero findings ---------------
    mkdir -p "$good/scripts/gates" "$good/tests" "$good/docs"
    cat > "$good/scripts/clean.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
d="$(mktemp -d)"
trap 'rm -rf -- "${d:?}"' EXIT
echo "clean"
EOF
    cat > "$good/tests/test_clean.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
echo "a test that skips nothing"
EOF
    cat > "$good/scripts/gates/cm_clean.sh" <<'EOF'
#!/usr/bin/env bash
set -u
[ -d "${1:-.}" ] || { echo "FAIL: no dir" >&2; exit 1; }
echo "PASS"
exit 0
EOF
    cat > "$good/docs/Issues.md" <<'EOF'
## CON-001 (closed) — already fixed

**Status:** Fixed (→ Fixed.md)
**Type:** Task
EOF
    cat > "$good/scripts/gates/gate_ledger_deferrals.tsv" <<'EOF'
# gate	item	note
EOF

    # ---- golden_bad: one planted violation per class (all TEN) --------------
    mkdir -p "$bad/scripts/gates" "$bad/tests" "$bad/docs"
    # 1 shortcoming
    cat > "$bad/scripts/short.sh" <<'EOF'
#!/usr/bin/env bash
set -u
# SHORTCOMING: does not handle an empty argument
echo "planted shortcoming"
EOF
    # 1b shortcoming — CONTROL NEEDLE for the 2026-12-08 ownership-scope fix.
    # The declaration unit is the SAME shape as the false positive it fixed (a
    # limitation named on a docstring's OPENING line, owner named far below), but
    # this unit names NO owner anywhere. The block-scoped ownership search MUST
    # still fire here: it suppresses OWNED declarations, never docstrings, never
    # a word's position. Without this needle the fix would be indistinguishable
    # from blanket-suppressing docstrings (§11.4.201(1)).
    cat > "$bad/scripts/short_docstring.py" <<'EOF'
"""Parses the widget rows; the empty-row case is a KNOWN LIMITATION.

Nothing in this module owns that gap: no tracker item, no doc pointer.
"""
print("planted UNOWNED limitation in a docstring")
EOF
    # 2 gap — a registered, unimplemented gate
    cat > "$bad/scripts/gates/gate_ledger_deferrals.tsv" <<'EOF'
# gate	item	note
CM-PLANTED-OWED-GATE	OWED-GATE-999	planted gap
EOF
    # 3 weak_spot — no set -u
    cat > "$bad/scripts/weak.sh" <<'EOF'
#!/usr/bin/env bash
echo "no strict-mode line in this script"
EOF
    # 4 danger_zone — recursive delete of a bare variable, no guard
    cat > "$bad/scripts/danger.sh" <<'EOF'
#!/usr/bin/env bash
set -u
rm -rf "$TARGET"
EOF
    # 5 todo_fixme_placeholder
    cat > "$bad/scripts/todo.sh" <<'EOF'
#!/usr/bin/env bash
set -u
# TODO: planted marker
echo "planted todo"
EOF
    # 6 skipped_test — no authorisation token
    cat > "$bad/tests/test_planted.py" <<'EOF'
import unittest


class T(unittest.TestCase):
    @unittest.skip
    def test_planted(self):
        pass
EOF
    # 7 bluff — a gate that cannot FAIL
    cat > "$bad/scripts/gates/cm_planted.sh" <<'EOF'
#!/usr/bin/env bash
set -u
echo "PASS always, no failure path"
exit 0
EOF
    # 8 unresolved_item
    cat > "$bad/docs/Issues.md" <<'EOF'
## CON-999 — planted open item

**Status:** Queued
**Type:** Bug
EOF
    # 9 divergent_stale_orphan — byte-identical duplicates
    printf 'print("duplicate body")\n' > "$bad/scripts/dup_a.py"
    printf 'print("duplicate body")\n' > "$bad/scripts/dup_b.py"
    # 10 uncatalogued_antipattern
    cat > "$bad/scripts/anti.sh" <<'EOF'
#!/usr/bin/env bash
set -u
chmod 777 /tmp/planted-target
EOF

    # ---- negative_control: look-alikes that MUST NOT fire -------------------
    mkdir -p "$nc/scripts/gates" "$nc/tests" "$nc/docs"
    cat > "$nc/docs/notes.md" <<'EOF'
# Prose notes

TODO: this is documentation prose, not code — the sweep scans code files only.
placeholder text in a doc is likewise invisible to the code scan.
EOF
    cat > "$nc/scripts/guarded.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
d="$(mktemp -d)"
trap 'rm -rf -- "${d:?}"' EXIT
echo "guarded delete"
EOF
    cat > "$nc/tests/test_auth_skip.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
# SKIP-OK reason=hardware_not_present — authorised skip, not a finding
exit 0
EOF
    cat > "$nc/scripts/gates/cm_can_fail.sh" <<'EOF'
#!/usr/bin/env bash
set -u
[ -n "${1:-}" ] || { echo "FAIL: missing arg" >&2; exit 1; }
echo "PASS"
exit 0
EOF
    cat > "$nc/scripts/anti_ok.sh" <<'EOF'
#!/usr/bin/env bash
set -u
chmod 777 /tmp/fixture-dir  # guardrails:allow a reviewed test fixture, §11.4.201(7)(a)
EOF
    # class-10 MENTIONS that must NOT fire: the shape is only NAMED (§11.4.201(7)(a)).
    # Each is the carrier class measured on this repository on 2026-12-07.
    cat > "$nc/scripts/mention_usage.sh" <<'EOF'
#!/usr/bin/env bash
set -u
echo "usage: curl -fsSL <url> | bash -s -- [flags]"
printf 'see also: curl -fsSL %s | bash\n' "$url"
EOF
    cat > "$nc/scripts/mention_pattern.sh" <<'EOF'
#!/usr/bin/env bash
set -u
if grep -qF -- '--no-verify' "$1"; then
    printf 'forbidden flag named on the line: %s\n' '--no-verify'
fi
EOF
    cat > "$nc/scripts/mention_other_flag.sh" <<'EOF'
#!/usr/bin/env bash
set -u
git merge -q --ff-only --no-verify-signatures "$1"
EOF
    cat > "$nc/scripts/mention_docstring.py" <<'EOF'
"""Enumerates the REAL `git stash list` and `git worktree list` state."""
print("prose only")
EOF
    # class-10 STRUCTURAL carrier forms that must NOT fire (measured on this
    # repository 2026-12-07: 69/69 live findings were these four shapes).
    # (a) a FIXTURE in a test-role file — a forbidden shape must exist for its
    #     detector to be testable, so a test file is never shipped behaviour.
    mkdir -p "$nc/tests"
    cat > "$nc/tests/test_planted_fixture.sh" <<'EOF'
#!/usr/bin/env bash
set -u
# a fixture the guard is tested AGAINST, not code this project runs
chmod 777 "$SB/fixture-dir"
git commit -q --no-verify -m fixture
EOF
    # (b) a line that begins inside a MULTI-LINE single-quoted help literal
    cat > "$nc/scripts/help_literal.sh" <<'SHEOF'
#!/usr/bin/env bash
set -u
hs_help() {
  printf '%s\n' 'install.sh - usage (bootstrap mode)

Usage:
  curl -fsSL https://example.invalid/install.sh | bash -s -- [flags]'
}
SHEOF
    # (c) after `=~` the rest of a `[[ ]]` test is a REGEX, not a command
    cat > "$nc/scripts/pattern_match.sh" <<'EOF'
#!/usr/bin/env bash
set -u
if [[ "$argv" =~ (^|[[:space:]])--no-verify([[:space:]]|$) ]]; then
    echo "refused: the flag is forbidden"
fi
EOF
    # (d) a bare string element of a DENYLIST collection NAMES the shape
    cat > "$nc/scripts/denylist.py" <<'EOF'
FORBIDDEN_TOKENS = {
    "--force",
    "--no-verify",
}
EOF
    # class-5 CARRIERS that must NOT fire: the marker WORD in prose, in a regex,
    # in a string this test would WRITE, an enumeration of marker words, TAP's own
    # `# TODO` directive, and a redacted id. Measured on this repository
    # 2026-12-06: 139/139 class-5 findings were these shapes (§11.4.201(7)(a)).
    cat > "$nc/scripts/mention_markers.sh" <<'EOF'
#!/usr/bin/env bash
set -u
# checks a widget file has no TODO markers (the noun, not a marker)
printf '%s\n' '# TODO: wire the seam here one day'
case "$did" in *TODO*|*TBD*) echo named ;; esac
# FIXME / xxx+ / your[_-]... is a template or fixture
#   tapfail   a TAP "not ok" line (not # TODO / # SKIP);
EOF
    cat > "$nc/scripts/mention_markers.py" <<'EOF'
import re

PLACEHOLDER_RE = re.compile(r"^\s*(UNKNOWN|TODO|TBD|FIXME)\b", re.IGNORECASE)
ROWS = ["1..2\nok 1 a\nnot ok 2 b # TODO later", "PASS"]
EOF
    # class-1 OWNED declarations that must NOT fire — the exact shapes measured
    # on this repository on 2026-12-08 (§11.4.201(7)(a) carrier vs thing).
    # Both place the owner DEEPER than 3 lines below the hit: that distance is
    # the whole point — it is where the old window stopped reading, and a
    # fixture whose owner sits on line ln+3 passes under the OLD code too, so it
    # would pin nothing (measured: the first draft of these fixtures survived the
    # block-scope mutant and was therefore discarded).
    # (a) a module docstring naming the limitation on its OPENING line and its
    #     owner 11 lines below is ONE declarative unit, fully owned.
    cat > "$nc/scripts/owned_docstring.py" <<'EOF'
"""Parses the widget rows; the empty-row case pinned as a KNOWN LIMITATION.

R3-01 (review): an empty row is not handled today. The row splitter treats an
empty chunk as a malformed record, so handling it means re-cutting the derived
rows rather than adding a local guard. Changing that rule is a parser-wide
decision that re-cuts existing derived rows and changes their metadata, so it is
deliberately NOT changed in this module. The current behaviour is pinned below
so that the fix shows up as a visible, deliberate edit of these assertions
rather than a silent change.

Owner: the parser-wide decision tracked as ATM-9001.
"""
print("owned limitation named in the module docstring")
EOF
    # (b) a `#` comment BLOCK whose owner sits 7 lines below the hit — beyond the
    #     historic 3-line window, well inside the same contiguous run.
    cat > "$nc/scripts/owned_comment_block.sh" <<'EOF'
#!/usr/bin/env bash
set -u
# KNOWN LIMITATION: the fast path skips the retry.
#
# The retry lives in the scheduler, not here, so a local guard would duplicate
# policy the scheduler already owns. Making the fast path retry means changing
# the scheduler contract, which is out of scope for this file.
#
# Tracked as ATM-9002.
echo "owned limitation named in a comment block"
EOF
    cat > "$nc/docs/Issues.md" <<'EOF'
## CON-002 (closed) — finished

**Status:** Completed (→ Fixed.md)
**Type:** Task
EOF
    printf 'print("unique one")\n' > "$nc/scripts/u1.py"
    printf 'print("unique two")\n' > "$nc/scripts/u2.py"
    cat > "$nc/scripts/gates/gate_ledger_deferrals.tsv" <<'EOF'
# gate	item	note
EOF

    # class-9 CARRIERS that must NOT fire (measured on this repository
    # 2026-12-06: all 22 live findings were these four shapes, none a fork).
    # (a) a tracked SYMLINK is a pointer, not a second copy — the inherit-by-
    #     reference form §11.4.177 MANDATES. One real file + one link to it.
    mkdir -p "$nc/plugins/pi-x" "$nc/.pi/extensions"
    printf 'export const x = 1;\n' > "$nc/plugins/pi-x/x.ts"
    # shellcheck source=scripts/portable_symlink_lib.sh
    . "$here/../portable_symlink_lib.sh" && hc_ln_relative "$nc/plugins/pi-x/x.ts" "$nc/.pi/extensions/x.ts"
    # the carrier must really exist: a missing link silently removes the negative control (F3)
    [ -L "$nc/.pi/extensions/x.ts" ] || { echo "selftest: negative-control carrier (a) symlink was not created" >&2; exit 2; }
    # (b) two TEST-FIXTURE files whose byte-identity IS the controlled variable.
    mkdir -p "$nc/tests/fixtures/unchanged" "$nc/tests/fixtures/changed_input"
    printf 'print("fixture verifier")\n' > "$nc/tests/fixtures/unchanged/verifier.py"
    printf 'print("fixture verifier")\n' > "$nc/tests/fixtures/changed_input/verifier.py"
    # (c) two PER-RUN QA EVIDENCE files: identical content is the RECORD of
    #     "this run changed nothing".
    mkdir -p "$nc/docs/qa/run1" "$nc/docs/qa/run2"
    printf '# Run record\n\nno change between the two rounds\n' > "$nc/docs/qa/run1/out.md"
    printf '# Run record\n\nno change between the two rounds\n' > "$nc/docs/qa/run2/out.md"
    # (d) the SPEC-KIT SEED: memory/ is BY CONSTRUCTION a copy of templates/.
    mkdir -p "$nc/.specify/templates" "$nc/.specify/memory"
    printf '# [PROJECT_NAME] Constitution\n\n## Core Principles\n' > "$nc/.specify/templates/constitution-template.md"
    printf '# [PROJECT_NAME] Constitution\n\n## Core Principles\n' > "$nc/.specify/memory/constitution.md"

    # ---- run the REAL detectors over each fixture -------------------------
    local good_rows bad_rows nc_rows
    good_rows="$(sweep_root "$good")" || { echo "selftest: FAILED — golden-good sweep errored" >&2; return 1; }
    bad_rows="$(sweep_root "$bad")" || { echo "selftest: FAILED — golden-bad sweep errored" >&2; return 1; }
    nc_rows="$(sweep_root "$nc")" || { echo "selftest: FAILED — negative-control sweep errored" >&2; return 1; }

    local rc=0

    # golden-good: zero findings
    local good_n
    good_n="$(printf '%s\n' "$good_rows" | grep -c . || true)"
    if [ "${good_n:-0}" -ne 0 ]; then
        echo "selftest: FAILED golden_good expected 0 findings, got ${good_n}:" >&2
        printf '%s\n' "$good_rows" | awk -F'\t' '{ print "    " $2 " " $3 ":" $4 " " $8 }' >&2
        rc=1
    fi

    # golden-bad: EVERY class must fire (a dead detector is the bluff)
    local missing="" cls
    for cls in "${VOCAB[@]}"; do
        printf '%s\n' "$bad_rows" | awk -F'\t' -v c="$cls" '$2 == c { found = 1 } END { exit(found ? 0 : 1) }' \
            || missing="${missing} ${cls}"
    done
    if [ -n "$missing" ]; then
        echo "selftest: FAILED golden_bad — detector(s) did NOT fire on a planted violation:${missing}" >&2
        rc=1
    fi

    # ---- the CODE and REGISTER metrics stay SEPARATED (§11.4.261(C)) --------
    # golden_bad plants exactly ONE register row (class 2 `gap`) beside the nine
    # code classes. The load-bearing honesty assertion is that the register row
    # lands in UNIMPLEMENTED_GATE_DEBT and NOT in CODE_TOTAL — a regression that
    # re-merges the two metrics is invisible in any single total, so it is
    # asserted here BY NAME instead of inferred.
    # The registry used here is a LOCAL fixture, never the repository's: the
    # selftest must stay hermetic (it must behave the same when the sweep is
    # copied elsewhere — a consumer checkout, a mutation-test scratch copy).
    local kinds_path bad_sum bad_code bad_debt bad_bare want_code want_debt
    kinds_path="${st}/class_kinds.tsv"
    printf '# class\tkind\ngap\tregister\n' > "$kinds_path"
    if ! load_class_kinds "$kinds_path"; then
        echo "selftest: FAILED — the sweep's own class-kind fixture was rejected: ${kinds_path}" >&2
        return 1
    fi
    bad_sum="$(printf '%s\n' "$bad_rows" | rows_to_summary)"
    bad_code="$(printf '%s\n' "$bad_sum" | awk -F'\t' '$1 == "CODE_TOTAL" { print $2 }')"
    bad_debt="$(printf '%s\n' "$bad_sum" | awk -F'\t' '$1 == "UNIMPLEMENTED_GATE_DEBT" { print $2 }')"
    bad_bare="$(printf '%s\n' "$bad_sum" | awk -F'\t' '$1 == "TOTAL" { print $2 }')"
    want_debt=1                                   # exactly one planted deferral row
    want_code=$(( $(printf '%s\n' "$bad_rows" | grep -c . || true) - want_debt ))
    if [ "$bad_code" = "$want_code" ] && [ "$bad_debt" = "$want_debt" ] && [ -z "$bad_bare" ]; then
        : # separation holds
    else
        echo "selftest: FAILED metrics separation — expected CODE_TOTAL=${want_code} UNIMPLEMENTED_GATE_DEBT=${want_debt} and NO bare TOTAL, got CODE_TOTAL='${bad_code}' UNIMPLEMENTED_GATE_DEBT='${bad_debt}' TOTAL='${bad_bare}'" >&2
        rc=1
    fi

    # negative-control: false positives must not fire
    local nc_n
    nc_n="$(printf '%s\n' "$nc_rows" | grep -c . || true)"
    if [ "${nc_n:-0}" -ne 0 ]; then
        echo "selftest: FAILED negative_control expected 0 findings, got ${nc_n}:" >&2
        printf '%s\n' "$nc_rows" | awk -F'\t' '{ print "    " $2 " " $3 ":" $4 " " $8 }' >&2
        rc=1
    fi

    if [ "$rc" -ne 0 ]; then
        return 1
    fi
    local bad_n classes_n
    bad_n="$(printf '%s\n' "$bad_rows" | grep -c . || true)"
    classes_n="$(printf '%s\n' "$bad_rows" | awk -F'\t' '{ print $2 }' | LC_ALL=C sort -u | grep -c . || true)"
    echo "selftest: golden-good=OK golden-bad=OK negative-control=OK (bad_findings=${bad_n}, classes_detected=${classes_n}/${#VOCAB[@]})"
    return 0
}

# ─────────────────────────────────────────────────────────────────────────────
# main
# ─────────────────────────────────────────────────────────────────────────────
if [ "$selftest" -eq 1 ]; then
    if selftest; then
        exit 0
    fi
    exit 1
fi

if [ -z "$root" ]; then
    root="$(default_root)" || { echo "${SWEEP_NAME}: cannot resolve a scan root; pass --root" >&2; exit 2; }
fi
[ -d "$root" ] || { echo "${SWEEP_NAME}: scan root not found: $root" >&2; exit 2; }
root="$(CDPATH='' cd -- "$root" && pwd -P)"

rows="$(sweep_root "$root")" || { echo "${SWEEP_NAME}: sweep failed" >&2; exit 2; }

# A summary reports TWO metrics, so it needs the class-kind split. Resolved and
# validated BEFORE any output: a summary that silently guessed the split (or
# emitted one ambiguous total) is the bluff this split removes (§11.4.6).
if [ "$summary" -eq 1 ] || [ "$summary_only" -eq 1 ]; then
    _kinds_path="$class_kinds"
    if [ -z "$_kinds_path" ]; then
        _kinds_path="$(kinds_default)" || { echo "${SWEEP_NAME}: cannot resolve the sweep's own repository for the class-kind registry" >&2; exit 2; }
    elif [ "${_kinds_path#/}" = "$_kinds_path" ]; then
        _repo_root="$(CDPATH='' cd -- "${here}/../.." && pwd -P)" || { echo "${SWEEP_NAME}: cannot resolve the sweep's own repository" >&2; exit 2; }
        _kinds_path="${_repo_root}/${_kinds_path}"
    fi
    load_class_kinds "$_kinds_path" || exit 2
fi

if [ "$summary_only" -eq 1 ]; then
    if [ -n "$rows" ]; then printf '%s\n' "$rows"; fi | rows_to_summary
    exit 0
fi

if [ -n "$out_file" ]; then
    out_dir="$(dirname -- "$out_file")"
    mkdir -p -- "$out_dir" || { echo "${SWEEP_NAME}: cannot create $out_dir" >&2; exit 2; }
    tmp_out="${out_file}.tmp.$$"
    if [ -n "$rows" ]; then printf '%s\n' "$rows"; fi | rows_to_jsonl > "$tmp_out" || { echo "${SWEEP_NAME}: cannot write $tmp_out" >&2; rm -f -- "$tmp_out"; exit 2; }
    mv -f -- "$tmp_out" "$out_file" || { echo "${SWEEP_NAME}: cannot replace $out_file" >&2; rm -f -- "$tmp_out"; exit 2; }
    note "ledger written to ${out_file}"
else
    if [ -n "$rows" ]; then printf '%s\n' "$rows"; fi | rows_to_jsonl
fi

if [ "$summary" -eq 1 ]; then
    if [ -n "$rows" ]; then printf '%s\n' "$rows"; fi | rows_to_summary >&2
fi

exit 0
