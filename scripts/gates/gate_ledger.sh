#!/usr/bin/env bash
# gate_ledger.sh — §11.4.227(A) named-gate LEDGER + monotone-decrease ratchet.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.227(A) requires every `CM-*`-class token NAMED in the governance
# corpus to be, at every build, either IMPLEMENTED (the token appears
# STRUCTURALLY inside a real executable gate site — never a prose carrier,
# §11.4.201(7)(a)) or covered by a REGISTERED DEFERRAL row pointing at a
# tracked follow-up item. Tokens satisfying NEITHER are "UNIMPLEMENTED" —
# legal silent debt is CLOSED: the unimplemented COUNT is a checked-in,
# MONOTONE-DECREASING ratchet (day-one baseline = the count measured at
# landing, so the ledger is GREEN on arrival and can only shrink from there —
# the §11.4.135-ratchet pattern applied to gate custody instead of test
# coverage). A gate NAME that vanishes from the corpus without an explicit
# removal citation FAILs (closes the delete-the-name-to-lower-the-count
# gaming channel; a genuine repeal, e.g. the §11.4.166 precedent, stays legal
# via the citation).
#
# Per §11.4.227(A): "an anchor's done state is its SEAM landing, not its
# TEXT landing" — this tool measures the SEAM (does an executable gate site
# exist / is the debt registered), never the prose.
#
# ── Structure-not-substring (§11.4.201(7)(a)) ───────────────────────────────
# An "implementation" is the gate's literal CM- token found INSIDE an
# executable `*.sh` file under the implementation tree (every real gate site
# in this corpus assigns its own name to a `GATE=` variable or an echoed
# string — a load-bearing, structural occurrence, not a passing mention).
# A `*.md` file (or any non-`.sh` file) that merely MENTIONS the token is a
# CARRIER and MUST NOT count as an implementation. A `*_mutation_test.sh`
# sibling that references the SAME token as the gate it tests is likewise
# excluded from counting as the implementation site (it is the gate's own
# §1.1 mutation harness, not the gate) — only a NON-mutation-test `.sh` hit
# counts as IMPLEMENTED.
#
# ── Tracked-ness: an UNTRACKED file is not an implementation site ────────
# A `.sh` file that exists only in the working tree — never `git add`ed — is
# NOT an implementation site, because a fresh clone of the repository does not
# contain it. Counting one moves the §11.4.227(A) monotone-decrease ratchet on
# local-only state that nobody else can reproduce: a PHANTOM ADVANCE, and
# exactly the bluff shape the ratchet exists to prevent (§11.4/§11.4.1 at the
# measurement layer, §11.4.201(6) — a working-tree grep and a repository are
# not the same instrument).
#
# Forensic FACT (measured 2026-08-23 on this corpus, the defect that motivated
# this clause): two never-committed files under `scripts/gates/` minted one
# `IMPLEMENTED` row, and the ledger reported `unimplemented=418 baseline=419`
# — a ratchet ADVANCE — while a fresh clone measured 419. The scan was a bare
# filesystem `grep` with ZERO git-awareness (`git ` occurred 0 times in this
# file; control needle: `UNIMPLEMENTED`=16, `grep`=18, negative control 0).
#
# So every candidate hit is additionally filtered by TRACKED-NESS, resolved
# from the repository that OWNS the scanned path (`rev-parse --show-toplevel`
# on `<impl-dir>`, never a hardcoded project path — §11.4.177/§11.4.28 keep
# this engine project-agnostic and consumer-inherited BY REFERENCE).
#
#   * TRACKED  = present in that repository's INDEX (`git ls-files` /
#                `--error-unmatch` semantics). A tracked file that is merely
#                MODIFIED still counts — excluding it would be a
#                §11.4.201(1) false-positive refusal, a FAIL-bluff of the same
#                severity as the phantom advance. Only genuinely untracked
#                files are dropped.
#   * A `git status --porcelain | grep '^??'` parse is NEVER used: status
#     COLLAPSES an untracked directory into a single entry (measured on this
#     corpus: 10 status entries vs 34 real files), so it under-reports.
#   * NESTED repositories are honoured: a hit the outer `ls-files` does not
#     list is re-resolved against its OWN owning repository before being
#     declared untracked, so a gate living inside a nested submodule is not
#     falsely dropped.
#
# HONEST BOUNDARY (§11.4.6): "tracked" here means INDEX-tracked, not
# HEAD-committed. A staged-but-uncommitted file counts, and is likewise absent
# from a fresh clone until pushed; staging is the deliberate act this engine
# treats as the tracking boundary, matching the conventional meaning of
# "tracked". A consumer whose gate sites are GENERATED at build time and
# deliberately gitignored would see them stop counting under this rule; that
# case is a §11.4.66 operator decision (commit the generated wrappers, or
# register their deferral), never a silent re-loosening of this filter.
# Measured on this corpus at landing: 313 tracked + 4 untracked = 317 `.sh`
# on disk, ZERO ignored — the generated propagation wrappers ARE committed, so
# this filter changes no legitimate classification here.
#
# ── The `--` footgun this tool avoids (§11.4.201(7)(c) — the path is part of
#     the instrument) ─────────────────────────────────────────────────────
# `grep -rlE --include='*.sh' -- "$g" "$IMPL"` MUST keep every OPTION
# (`--include=...`) BEFORE the `--` end-of-options marker. Reordering so `--`
# precedes `--include` silently turns `--include` into a FILENAME argument
# and the include-filter stops matching real gate sites — the exact class of
# confident-wrong-answer-without-crashing this project's own §11.4.201(7)(c)
# anchor describes (first caught inside this tool's SOL-05 proof-of-concept
# ancestor's own RED->GREEN loop).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   gate_ledger.sh generate <impl-dir> <deferrals-tsv> <corpus-file> [<corpus-file> ...]
#       -> emits a ledger TSV on stdout: `<gate>\t<STATUS>\t<evidence>`
#          STATUS in {IMPLEMENTED, DEFERRED, UNIMPLEMENTED}.
#
#   gate_ledger.sh check <ledger-file> <baseline-file> <prev-names-file> [<removals-tsv>]
#       -> ratchet + vanished-name checks; prints a summary line; exit 0/1/2.
#
#   gate_ledger.sh selfcheck <scratch-impl-dir>
#       -> control-needle + golden-good/golden-bad/deferred self-test of this
#          tool itself (§11.4.201(7)(b) — a null result is not evidence until
#          the instrument is proven to see).
#
#   gate_ledger.sh nongate-entries
#       -> prints the REGISTERED NON-GATE entries (one path-suffix per
#          line) that are excluded from the §11.4.227(A) gate-count
#          denominator, so every enumerator (this tool's own generate
#          scan, the FR-019 wiring sweep, any future counter) consumes
#          ONE registry instead of re-deriving the list. Exit 0.
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   <impl-dir>       tree scanned recursively for `*.sh` gate sites (this
#                    project's canonical scan root is `constitution/scripts`
#                    — gate implementations are NOT confined to
#                    `scripts/gates/`; several live under `scripts/hooks/`,
#                    `scripts/multitrack/`, `scripts/doc_integrity/wire/`,
#                    `scripts/helix_code/`, and `scripts/`, so a scan
#                    confined to `scripts/gates/` alone would UNDER-COUNT
#                    implementations and inflate the unimplemented figure —
#                    a false-FAIL of the exact §11.4.201(1) class this
#                    project forbids).
#   <deferrals-tsv>  `<gate>\t<tracked-item-id>[\t<note>]` rows, one per
#                    registered deferral. May be empty (header-only or
#                    zero-byte) — an empty registry is a HONEST statement
#                    that no deferral has yet been registered, not a defect.
#   <corpus-file>    one or more governance files to extract `CM-*` tokens
#                    from. This project's canonical corpus is
#                    `constitution/Constitution.md` — the anchor's own
#                    source-of-truth location per every existing
#                    `cm_covenant_*_propagation.sh` gate's documented
#                    convention; the four mirror files (CLAUDE/AGENTS/QWEN/
#                    GEMINI.md) restate the SAME anchors and are the concern
#                    of the SEPARATE anchor-block-integrity gates
#                    (§11.4.227(B)), not this ledger.
#
# ── Non-gate entries: the §11.4.227(A) gate-count DENOMINATOR ───────────────
# Not every `*.sh` file living in a gate directory IS a gate. Three classes
# routinely sit beside real gates and MUST NOT participate in the count:
#   * LIBRARIES sourced by real gates (they carry the shared engine, not a
#     verdict — a gate token appearing inside one is the library's own
#     template/placeholder text, never that gate's implementation site);
#   * GENERATORS that emit gate files (the generator is build tooling, not a
#     gate — it names tokens in the wrappers it writes);
#   * pointer/carrier helpers that hold a LITERAL placeholder spelling of a
#     token family (e.g. a `...-NNN-...` form) purely as documentation.
#
# Counting any of these as an implementation site is precisely the
# §11.4.201(7)(a) CARRIER miscount this tool exists to prevent: the file
# MENTIONS the token, it does not IMPLEMENT it. The exclusion filter already
# skipped non-`.sh` files and `*_mutation_test.sh` siblings; this registry
# closes the remaining hole for non-gate `.sh` entries.
#
# The registry is DATA (§11.4.35 / §11.4.28 — a consuming project supplies
# its own): the built-in default below is overridable by pointing
# `GATE_LEDGER_NONGATE_FILE` at a newline-delimited file of path-suffixes.
# An override path that cannot be read is a REFUSAL, never a silently empty
# registry (§11.4.252 fail-closed, §11.4.6 no-guessing) — a blind-empty
# registry would silently restore the carrier miscount.
#
# Entries are matched as PATH SUFFIXES so the registry is stable no matter
# which ancestor directory the caller passes as `<impl-dir>` (§11.4.111
# resolve-by-stable-name, not by a caller-relative accident).
#
# REGISTERED != RETIRED. These files are NOT deleted, NOT retired and NOT
# deprecated by this registry (§11.4.124 investigate-before-remove): they
# remain fully live, sourced and executed exactly as before. They stop being
# COUNTED, and nothing else.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   generate: TSV ledger on stdout.
#   check:    per-violation lines + `LEDGER: unimplemented=N baseline=B fails=F`
#             summary; exit 1 if fails>0.
#   selfcheck: SELFCHECK-FAIL lines + exit 2/1 on any self-test failure;
#              `SELFCHECK: PASS ...` + exit 0 when the instrument is proven
#              sound.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only). `selfcheck` creates + removes its own `mktemp -d`
#   scratch tree; it never touches the caller-supplied `<impl-dir>`.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, POSIX grep + sed + awk + cut + sort. Parses clean under `bash -n`
#   (§11.4.67).
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.227(A) (this ledger's mandate), §11.4.201(7)(a)/(b)/(c) (structure-
#   not-substring, control needle, the-path-is-part-of-the-instrument),
#   §11.4.135 (the monotone-decrease-ratchet pattern this reuses),
#   §11.4.6 (no-guessing — an unresolvable file is BLIND, exit 2, never a
#   guessed zero), §11.4.66/§11.4.122 (brownfield-adoption + exclusion
#   decisions stay operator-owned DATA, never invented by this tool), §1.1
#   (paired mutation — name a new gate with no implementation and no
#   deferral -> `check` FAILs; register its deferral -> `check` PASSes).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   generate: 0 on a non-empty ledger; 2 on BLIND (unreadable input / zero
#             tokens extracted from a non-empty corpus — the corpus needs a
#             control needle before an empty extraction is trusted).
#   check:    0 — ratchet holds, no vanished-name violation.
#             1 — ratchet exceeded and/or a vanished name lacks a citation.
#             2 — BLIND (an input file could not be read).
#   selfcheck: 0 — PASS; 1 — a golden fixture misclassified; 2 — the
#              control needle itself failed (the instrument is BLIND).
#
# Classification: universal (§11.4.17) — no project-specific literal; the
# consuming project supplies its own impl-dir / deferrals-tsv / corpus paths
# and baseline snapshot as DATA per §11.4.35.

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u

SELF="$0"
TOOL="gate_ledger.sh"

usage() {
    sed -n '1,77p' "$SELF" | sed 's/^# \{0,1\}//'
}

# ── Non-gate registry (§11.4.227(A) denominator; see the header section) ────
# One path-SUFFIX per line. Default = this corpus's four measured non-gate
# entries; override with GATE_LEDGER_NONGATE_FILE (consumer DATA, §11.4.35).
NONGATE_DEFAULT="gates/lib/covenant_propagation_engine.sh
gates/lib/covenant_propagation_mutation_engine.sh
gates/lib/pointer_carrier.sh
gates/covenant_propagation_wrappers_generate.sh"

# nongate_entries: prints the registered non-gate path-suffixes, one per line.
# Fail-CLOSED on an unreadable override (§11.4.252) — never a blind-empty
# registry, which would silently restore the carrier miscount.
nongate_entries() {
    if [ -n "${GATE_LEDGER_NONGATE_FILE:-}" ]; then
        if [ ! -r "$GATE_LEDGER_NONGATE_FILE" ]; then
            echo "BLIND: GATE_LEDGER_NONGATE_FILE=${GATE_LEDGER_NONGATE_FILE} is unreadable — refusing rather than counting with an empty non-gate registry (§11.4.252/§11.4.6)" >&2
            exit 2
        fi
        LC_ALL=C grep -v '^[[:space:]]*#' -- "$GATE_LEDGER_NONGATE_FILE" | sed '/^[[:space:]]*$/d'
        return 0
    fi
    printf '%s\n' "$NONGATE_DEFAULT"
}

# is_nongate <path>: exit 0 when <path> is a REGISTERED non-gate entry, i.e.
# it equals a registered suffix or ends with `/`+suffix. Suffix matching keeps
# the registry stable across whichever ancestor dir is passed as <impl-dir>
# (§11.4.111). Boundary-anchored on `/` so `xpointer_carrier.sh` can never
# be mistaken for `pointer_carrier.sh`.
NONGATE_CACHE=""
NONGATE_CACHED=0
is_nongate() {
    if [ "$NONGATE_CACHED" -eq 0 ]; then
        NONGATE_CACHE="$(nongate_entries)" || exit 2
        NONGATE_CACHED=1
    fi
    _ing_path="$1"
    while IFS= read -r _ing_e; do
        [ -n "$_ing_e" ] || continue
        if [ "$_ing_path" = "$_ing_e" ]; then return 0; fi
        case "$_ing_path" in
            */"$_ing_e") return 0 ;;
        esac
    done <<EOF
$NONGATE_CACHE
EOF
    return 1
}

# ── Tracked-ness filter (git-awareness; see the header section) ───────────
# Populated by `generate` via resolve_tracked_set() before any hit is
# classified. Empty/unset outside `generate`, which never calls is_tracked().
IMPL_NOSLASH=""
IMPL_TOP=""
IMPL_PREFIX=""
TRACKED_SET=""
TRACKED_NL="
"

# resolve_tracked_set <impl-dir>: resolve the repository OWNING <impl-dir> and
# snapshot its index entries for that subtree, as repo-relative paths.
#
# Fail-CLOSED (§11.4.252 / §11.4.6 / §11.4.201): git missing, the path not
# inside a repository, or an unresolvable index query is a REFUSAL (BLIND,
# exit 2) — never a silent fallback. The two silent fallbacks are BOTH
# forbidden and the refusal is chosen over either:
#   * counting EVERY file would restore the phantom-advance defect verbatim;
#   * counting NOTHING would flip every gate to UNIMPLEMENTED at once — a mass
#     ratchet FAIL on a healthy corpus, the more dangerous direction because it
#     buries a real signal under hundreds of false ones (§11.4.201(1)).
# A refusal states the unresolvable condition and produces no number at all,
# which is the only honest third answer.
resolve_tracked_set() {
    _rts_impl="$1"

    if ! command -v git >/dev/null 2>&1; then
        echo "BLIND: git is not available on PATH — tracked-ness of the gate sites under ${_rts_impl} cannot be resolved, and this tool refuses to count either every file (restores the phantom-advance defect) or none (mass false ratchet advance), §11.4.252/§11.4.6" >&2
        exit 2
    fi

    IMPL_NOSLASH="${_rts_impl%/}"
    [ -n "$IMPL_NOSLASH" ] || IMPL_NOSLASH="/"

    IMPL_TOP="$(git -C "$_rts_impl" rev-parse --show-toplevel 2>/dev/null)" || IMPL_TOP=""
    if [ -z "$IMPL_TOP" ]; then
        echo "BLIND: impl-dir ${_rts_impl} is not inside a git repository — tracked-ness is unresolvable there, so this tool refuses rather than counting untracked working-tree files as implementations (§11.4.227(A) phantom advance) or counting none (§11.4.201(1) mass false refusal). Scan a real checkout, or \`git init\` the tree under test." >&2
        exit 2
    fi

    IMPL_PREFIX="$(git -C "$_rts_impl" rev-parse --show-prefix 2>/dev/null)" || IMPL_PREFIX=""

    # -z: git prints every name as its raw bytes (the default quoting, "caf\303\251.sh", applies only without -z, and no
    # grep hit would equal it: review gm_s3 F2). The -c core.quotePath=false that stays changes no output with -z
    # (reviewer mutant Me, gm_s4: equivalent); it is belt and braces.
    # NUL separators are turned into newlines; a name that itself holds a newline cannot be told from two names, so such a
    # tracked set is unresolvable and refused (BLIND), never guessed.
    _rts_z="$(mktemp)" || { echo "BLIND: mktemp failed" >&2; exit 2; }
    if ! git -C "$_rts_impl" -c core.quotePath=false ls-files -z --full-name -- . >"$_rts_z" 2>/dev/null; then
        rm -f -- "${_rts_z:?}"
        echo "BLIND: \`git ls-files\` failed for ${_rts_impl} (repository ${IMPL_TOP}) — the tracked set is unresolvable and this tool refuses to guess it, §11.4.6" >&2
        exit 2
    fi
    _rts_nul="$(tr -cd '\0' < "$_rts_z" | wc -c)"
    _rts_nln="$(tr '\0' '\n' < "$_rts_z" | wc -l)"
    if [ "$_rts_nul" != "$_rts_nln" ]; then
        rm -f -- "${_rts_z:?}"
        echo "BLIND: a tracked path under ${_rts_impl} holds a newline: the tracked set cannot be listed unambiguously — refusing rather than guessing (§11.4.6)" >&2
        exit 2
    fi
    _rts_list="$(tr '\0' '\n' < "$_rts_z")"
    rm -f -- "${_rts_z:?}"

    # Control needle (§11.4.201(7)(b)) — a NULL is not evidence until the
    # instrument is proven able to see through the SAME path.
    #
    # An empty tracked set alongside `.sh` files on disk has two REAL causes,
    # and neither is a defect: a genuinely fresh repository (nothing staged
    # anywhere), or a subtree whose every `.sh` file is genuinely new. Both are
    # determinate answers — every gate there is honestly UNIMPLEMENTED, because
    # a fresh clone would contain none of those files. REFUSING on either would
    # be a §11.4.201(1) FALSE-POSITIVE refusal, which is a FAIL-bluff of the
    # same severity as the phantom advance this filter prevents.
    #
    # So the needle LICENSES the zero rather than second-guessing it: the same
    # `ls-files`, on the same repository, is asked whether it can see ANY entry
    # at all. A successful probe — whether it returns entries (instrument
    # demonstrably sees) or none (repository demonstrably empty) — makes the
    # subtree zero real evidence. Only a probe that FAILS leaves the zero
    # unresolvable, and that is refused (never silently trusted, §11.4.6).
    if [ -z "$_rts_list" ] && [ -n "$(find "$_rts_impl" -name '*.sh' -type f -print -quit 2>/dev/null)" ]; then
        if ! _rts_needle="$(git -C "$IMPL_TOP" ls-files 2>/dev/null)"; then
            echo "BLIND: repository-wide \`git ls-files\` probe failed for ${IMPL_TOP} — the empty tracked set under ${_rts_impl} cannot be licensed as a real absence; refusing rather than guessing (§11.4.6/§11.4.201(7)(b))" >&2
            exit 2
        fi
        if [ -n "$_rts_needle" ]; then
            echo "NOTE: zero tracked files under ${_rts_impl}; control needle licenses it — the repository ${IMPL_TOP} index IS readable and non-empty, so every gate site in that subtree is genuinely untracked (§11.4.201(7)(b))" >&2
        else
            echo "NOTE: zero tracked files under ${_rts_impl}; control needle licenses it — the repository ${IMPL_TOP} index is readable and genuinely EMPTY (nothing staged anywhere), §11.4.201(7)(b)" >&2
        fi
    fi

    TRACKED_SET="${TRACKED_NL}${_rts_list}${TRACKED_NL}"
    return 0
}

# is_tracked <hit-path>: exit 0 when the grep hit is a TRACKED file.
# <hit-path> is the path exactly as grep printed it, i.e. the `<impl-dir>`
# argument followed by the file's subpath, so the repo-relative name is pure
# string surgery — no per-hit `realpath`, no per-hit subprocess on the fast
# path. Quoted expansions keep glob metacharacters in filenames literal.
is_tracked() {
    _it_p="$1"
    _it_sub="${_it_p#"$IMPL_NOSLASH"}"
    _it_sub="${_it_sub#/}"
    _it_rel="${IMPL_PREFIX}${_it_sub}"
    # A hit path that itself holds a newline is never "tracked": the tracked set is a newline-joined list (and refuses, in
    # resolve_tracked_set, any tracked path with a newline), so a substring test would match two CONSECUTIVE tracked names
    # joined by that newline (review gm_s5 N3-R, measured: a phantom IMPLEMENTED). Refusing the hit closes the class; no
    # genuine tracked path can contain a newline here.
    case "$_it_rel" in
        *"$TRACKED_NL"*) return 1 ;;
    esac
    case "$TRACKED_SET" in
        *"${TRACKED_NL}${_it_rel}${TRACKED_NL}"*) return 0 ;;
    esac

    # MISS — before declaring the file untracked, honour NESTED repositories:
    # the outer `ls-files` deliberately does not list files inside a submodule,
    # so a gate living in one would otherwise be falsely dropped
    # (§11.4.201(1)). Re-resolve against the file's OWN owning repository.
    # Only reached for genuine misses, so the cost stays off the fast path.
    _it_dir="${_it_p%/*}"
    [ "$_it_dir" != "$_it_p" ] || _it_dir="."
    _it_base="${_it_p##*/}"
    _it_own="$( (cd "$_it_dir" 2>/dev/null && git rev-parse --show-toplevel 2>/dev/null) || true )"
    if [ -n "$_it_own" ] && [ "$_it_own" != "$IMPL_TOP" ]; then
        if (cd "$_it_dir" 2>/dev/null && git ls-files --error-unmatch -- "./${_it_base}" >/dev/null 2>&1); then
            return 0
        fi
    fi
    return 1
}

MODE="${1:-}"
# The ONE name-boundary definition (gate_name_boundary.sh). A fake constitution tree that holds only this script
# gets the identical inline fallback (tests/gates/test_owed_accounted_lib.sh pins the two equal).
_gnb="$(dirname "${BASH_SOURCE[0]}")/../lib/gate_name_boundary.sh"
if [ -r "$_gnb" ]; then
    # shellcheck source=../lib/gate_name_boundary.sh
    . "$_gnb"
else
    GATE_NAME_BOUND_CLASS='A-Za-z0-9_-'
    GATE_NAME_ESCAPE_PRE='\\[nrt]'
    gate_name_ere() { printf '(^|[^%s]|%s)%s([^%s]|$)' "$GATE_NAME_BOUND_CLASS" "$GATE_NAME_ESCAPE_PRE" "$1" "$GATE_NAME_BOUND_CLASS"; }
fi
unset _gnb

if [ -z "$MODE" ]; then
    usage >&2
    exit 2
fi
shift

# extract_names: reads corpus bytes on stdin, prints one CM-* token per line,
# de-duplicated, sorted. Trailing punctuation (a token immediately followed
# by `.`/`,`/`:`/`;`/`)` in prose, e.g. "... per CM-EXAMPLE-GATE.") is
# stripped so the SAME gate is not double-counted under two spellings.
extract_names() {
    # Three corpus NOTATION forms manufacture phantom gate names if read literally. Each was measured,
    # not assumed, and each produced a name NOBODY WROTE -- which the ledger then counted as an
    # unimplemented gate. Reporting those is a §11.4.201(1) false-positive refusal: it sends a fixer
    # chasing gates that do not exist, and it hides the real debt behind noise.
    #
    #   1. LINE WRAP    "...-114-50-" / "PROPAGATION"              -> truncates to CM-COVENANT-114-50
    #   2. SLASH GROUP  "CM-COVENANT-114-214/215-PROPAGATION"       -> truncates to CM-COVENANT-114-214
    #   3. DASH RANGE   "CM-COVENANT-114-239 through ...-254"       -> loses 239..254 entirely
    #
    # MEASURED for form 2 (the dominant one): the archive carries
    #   "Propagation gates CM-COVENANT-114-214/215-PROPAGATION"
    # and scripts/gates/cm_covenant_114_214_propagation.sh EXISTS. The gate was built; only the
    # extractor could not see it. Six such forms exist across the corpus + archives.
    #
    # A previous session diagnosed forms 2 and 3 EXACTLY and recorded the diagnosis as a COMMENT in
    # gate_ledger_deferrals.tsv instead of changing this function, so the phantoms survived and every
    # later run re-counted them. That is why the same debt kept reappearing -- §11.4.197 violated at
    # the instrument layer. This is the code change it should have been.
    # The continuation line's leading indentation is dropped before it is appended: a name wrapped
    # inside an indented list item ("`CM-AF-RELIABILITY-CHECK-" / "  WIRED`") otherwise joins as
    # "CHECK-  WIRED", the token stops at the spaces, and a phantom stem is counted UNIMPLEMENTED
    # (found 2026-12-09; regression test tests/gates/test_gate_ledger_wrapped_name.sh).
    # The join (review round 5, F1): a line that ENDS in a name (a name that starts at a boundary, see
    # gate_name_boundary.sh: `PRE-CM-X-` ends in no name) is held; the next line (indentation dropped) is appended to
    # it only when it starts with [A-Z0-9] and not with `CM-` (a new name starts there, never a continuation), else
    # the held line is printed as it is. A held line that is joined may end in a dash again (a chain of wraps).
    LC_ALL=C GATE_NAME_BOUND_CLASS="$GATE_NAME_BOUND_CLASS" GATE_NAME_ESCAPE_PRE="$GATE_NAME_ESCAPE_PRE" awk '
        function ends_name(x) { return x ~ ("(^|[^" ENVIRON["GATE_NAME_BOUND_CLASS"] "]|" ENVIRON["GATE_NAME_ESCAPE_PRE"] ")CM-[A-Z0-9][A-Z0-9-]*-$") }
        {
            cur = $0
            if (held != "") {
                c = $0; sub(/^[ \t]+/, "", c)
                if (c ~ /^[A-Z0-9]/ && c !~ /^CM-/) cur = held c
                else print held
                held = ""
            }
            if (ends_name(cur)) held = cur; else print cur
        }
        END { if (held != "") print held }' |
    LC_ALL=C GATE_NAME_BOUND_CLASS="$GATE_NAME_BOUND_CLASS" GATE_NAME_ESCAPE_PRE="$GATE_NAME_ESCAPE_PRE" python3 -c '
import os, re, sys

# Capture the COMMON STEM explicitly: prefix up to the last dash, the first variant, any further
# /variants, then the shared tail. A lazy prefix regex silently ate "-114-" for three-segment
# groups (CM-COVENANT-114-163/164/165 expanded 164 and 165 WITHOUT the 114), which two-segment
# groups hid because there the first variant happened to be the last dash token.
# A name starts where the text before it is no [A-Za-z0-9_-]: `\b` alone admitted a name glued behind a dash
# ("PRE-CM-X" yielded CM-X; review round 4 of vehicle/gates-main, fixture R11). The same start rule as
# scripts/lib/owed_accounted.sh owed_token_in and the gate-site grep below: ALL THREE (and the wrap join) take their
# boundary class from scripts/lib/gate_name_boundary.sh (review round 5, F2).
# The class comes from the ONE definition (gate_name_boundary.sh) through the environment; a name is also not
# followed by a class character (review round 5, F2: `CM-FOOx` and `CM-FOO_v2` are no CM-FOO).
_B = os.environ["GATE_NAME_BOUND_CLASS"]
_P = r"(?:(?<![" + _B + r"])|(?<=" + os.environ["GATE_NAME_ESCAPE_PRE"] + r"))"
EXPAND = re.compile(_P + r"(CM-[A-Z0-9][A-Z0-9-]*-)([A-Z0-9]+)((?:/[A-Z0-9]+)+)(-[A-Z0-9][A-Z0-9-]*)?(?![" + _B + r"])")
TOKEN = re.compile(_P + r"CM-[A-Z0-9][A-Z0-9-]*(?![" + _B + r"])")
found = set()

for line in sys.stdin:
    def _expand(m):
        stem, first, rest, tail = m.group(1), m.group(2), m.group(3), m.group(4) or ""
        variants = [first] + rest.lstrip("/").split("/")
        # ONLY a NUMERIC variant group expands. "...-114-214/215-PROPAGATION" means the same gate
        # at 214 and 215. But "...-114-166-PROPAGATION/CM-SEMGREP-WIRED" is TWO DIFFERENT gates
        # written on one line; expanding that manufactured a name nobody wrote.
        if not all(v.isdigit() for v in variants):
            return m.group(0)  # unchanged, so the plain scan below still sees each real name
        for v in variants:
            found.add(f"{stem}{v}{tail}")
        return " "

    line = EXPAND.sub(_expand, line)
    for t in TOKEN.findall(line):
        found.add(t)

# A bare digit-ending token such as "CM-COVENANT-114-239" is usually an ANCHOR REFERENCE, not a
# gate -- the real gate is CM-COVENANT-114-239-PROPAGATION -- and range notation in the archives
# ("239 through 254") writes those numbers bare. Such a stem is ALWAYS a dash-prefix of its real
# -PROPAGATION name in the corpus, so the prefix rule below already drops it. An earlier rule also
# dropped EVERY digit-ending token unconditionally; that hid real debt: a brand-new gate whose name
# ends in digits, with no implementation and no deferral, was silently ignored (the paired mutation T2 of the ratchet
# caught it, 2026-12-09; tests/gates/test_gate_ledger_wrapped_name.sh P4). The
# digit rule is therefore gone: a digit-ending name that is not a prefix of another name is counted
# like any other name. If an archive ever writes a bare stem with no full name anywhere, the
# ratchet reports it loudly as UNIMPLEMENTED -- a visible false positive, never a hidden gap.
#
# A name that is a strict DASH-PREFIX of another extracted name is itself an abbreviation, not a
# gate: "CM-AF-UI-DRIVEN" is how prose refers to CM-AF-UI-DRIVEN-VIDEO-COVERAGE. Counting the
# prefix separately reports the same mandate twice, once as a phantom.
#
# The prefix rule is a HEURISTIC about prose with a real exception in the corpus: CM-CLOSURE is an
# implemented gate that is also a dash-prefix of CM-CLOSURE-VOCAB-TYPE-AWARE. A token the rule
# would drop is therefore printed with a leading "~" (a CANDIDATE), and generate decides it on STRONG
# evidence (canonical gate file or deferral row), else UNIMPLEMENTED -- a declared or registered name is
# never a phantom (found 2026-12-09; tests/gates/test_gate_ledger_wrapped_name.sh P1-P4, R1-R4).
# Trailing punctuation is stripped BEFORE the prefix test, so "CM-X-" and "CM-X" are one token.
#
# Review r2 (2026-12-15, F5): a CANDIDATE with no gate file and no deferral used to be DROPPED. That hid
# real debt: a genuinely new gate CM-ZQ written next to an existing CM-ZQ-LONG disappeared from the
# ledger (fixture R4). Measured on the real corpus (Constitution.md + its archive, 2026-12-15): 6
# candidates, CM-CLOSURE (implemented) and five anchor stems CM-COVENANT-114-<N> each written next to
# its CM-COVENANT-114-<N>-PROPAGATION. So the only silent drop left is that STRUCTURAL notation: a
# digit-ending stem whose "<stem>-PROPAGATION" is itself named is an anchor reference. Every other
# candidate is printed with "~" and generate reports it UNIMPLEMENTED unless a canonical gate file or a
# deferral row backs it -- a visible false positive, never a hidden gap.
_sorted = sorted({re.sub(r"[-.,:;)]+$", "", t) for t in found} - {""})
_names = set(_sorted)
_prefix_of = {a for a in _sorted if any(b != a and b.startswith(a + "-") for b in _sorted)}
for t in _sorted:
    if t in _prefix_of:
        if re.search(r"-[0-9]+$", t) and (t + "-PROPAGATION") in _names:
            continue   # anchor reference CM-...-<N> next to its CM-...-<N>-PROPAGATION gate
        print("~" + t)
        continue
    print(t)
' |
    LC_ALL=C sed -E 's/[-.,:;)]+$//' | LC_ALL=C sort -u
}

case "$MODE" in
generate)
    IMPL="${1:?generate: <impl-dir> required}"; shift
    DEF="${1:?generate: <deferrals-tsv> required}"; shift
    if [ "$#" -lt 1 ]; then
        echo "${TOOL}: generate requires >=1 <corpus-file>" >&2
        exit 2
    fi
    for f in "$@"; do
        [ -r "$f" ] || { echo "BLIND: cannot read corpus file $f" >&2; exit 2; }
    done
    [ -d "$IMPL" ] || { echo "BLIND: impl-dir $IMPL absent" >&2; exit 2; }
    [ -r "$DEF" ] || { echo "BLIND: deferrals-tsv $DEF absent" >&2; exit 2; }

    # Alias registry lives beside the deferrals registry and is OPTIONAL: absent means no mandate is
    # implemented under a second name, which is a legitimate state, not an error.
    ALIASES="$(dirname -- "$DEF")/gate_ledger_aliases.tsv"

    # Resolve the OWNING repository's tracked set once, before any hit is
    # classified (see the tracked-ness header section). Refuses on BLIND.
    resolve_tracked_set "$IMPL"

    names="$(cat -- "$@" | extract_names)"
    if [ -z "$names" ]; then
        echo "BLIND-OR-EMPTY: zero CM- tokens extracted from corpus [$*] — needle the corpus (or the extractor) before trusting this as a real absence, §11.4.201(7)(b)" >&2
        exit 2
    fi

    # generate streams its ledger to stdout, so it is buffered here to let the alias fold below
    # rewrite rows once the IMPLEMENTED set is known.
    _genf="$(mktemp)"

    while IFS= read -r g; do
        [ -n "$g" ] || continue
        # A "~" CANDIDATE (see extract_names) is IMPLEMENTED or DEFERRED only on strong evidence below,
        # otherwise UNIMPLEMENTED (never dropped).
        case "$g" in
        "~"*)
            # A CANDIDATE needs STRONGER evidence than a token mention, because the heuristic that
            # flagged it fires exactly on stems that carrier scripts quote in comments (gate_ledger.sh
            # itself names them). It is kept only when a tracked gate file carries the canonical file
            # name cm_<name, lowercase, dash -> underscore>.sh, or a deferral row registers it.
            g="${g#\~}"
            _cfile="cm_$(printf '%s' "${g#CM-}" | tr 'A-Z-' 'a-z_').sh"
            _chit=""
            while IFS= read -r _h; do
                [ -n "$_h" ] || continue
                is_nongate "$_h" && continue
                is_tracked "$_h" || continue
                _chit="$_h"; break
            done <<EOF2
$(find "$IMPL" -type f -name "$_cfile" 2>/dev/null | LC_ALL=C sort)
EOF2
            if [ -n "$_chit" ]; then
                printf '%s\tIMPLEMENTED\t%s\n' "$g" "$_chit"
            elif [ -s "$DEF" ] && cut -f1 "$DEF" | LC_ALL=C grep -qx -- "$g"; then
                tracked="$(awk -F'\t' -v g="$g" '$1==g{print $2; exit}' "$DEF")"
                printf '%s\tDEFERRED\t%s\n' "$g" "${tracked:-UNKNOWN-TRACKED-ITEM}"
            else
                # Neither declared nor registered: real debt until proven otherwise (review r2 F5,
                # fixture R4). A carrier's token mention is still NOT an implementation (P3, R3).
                printf '%s\tUNIMPLEMENTED\t-\n' "$g"
            fi
            continue
            ;;
        esac
        # STRUCTURE match: options precede `--` (§11.4.201(7)(c)); real gate
        # sites are recursively discovered anywhere under IMPL (not confined
        # to a single subdirectory, per the ── Inputs ── note above).
        #
        # BOUNDARY-ANCHORED, never a bare substring (§11.4.201(7)(a) applied
        # to THIS tool's own instrument, not only to the corpus): a bare
        # `grep -E -- "$g"` would let a SHORTER gate name false-match as a
        # SUBSTRING of a longer one that shares its prefix. Forensic FACT
        # (found LIVE while generating this tool's own first real-corpus
        # ledger): the corpus occasionally cites several sibling propagation
        # gates compactly as one slash-joined literal (a single anchor-number
        # of the form NNN, joined to its siblings MMM/PPP/... by `/`, all
        # sharing one `-PROPAGATION` suffix at the end of the group). The
        # token extractor legitimately stops at the `/` (outside the
        # `[A-Z0-9-]` class), so it emits a spurious bare `CM-COVENANT-114-
        # <NNN>` token for the FIRST member of the group — missing its own
        # `-PROPAGATION` suffix. Without boundary anchoring that spurious
        # bare token would then substring-match INSIDE the real gate site's
        # `GATE="CM-COVENANT-114-<NNN>-PROPAGATION"` assignment line and be
        # misclassified IMPLEMENTED. The boundary comes from scripts/lib/gate_name_boundary.sh
        # (gate_name_ere): a name must not touch [A-Za-z0-9_-] on either side (a printf escape
        # such as \t before it is also a boundary), so the spurious bare `CM-COVENANT-114-<NNN>`
        # can never match inside its own strictly-longer, correctly-suffixed
        # `CM-COVENANT-114-<NNN>-PROPAGATION` sibling.
        # §11.4.227(A) denominator: drop REGISTERED NON-GATE entries
        # (libraries / generators / pointer-carriers). They MENTION the token,
        # they do not IMPLEMENT it — counting one is the §11.4.201(7)(a)
        # carrier miscount. Registered != retired: the files stay live.
        # The hit list is NUL-separated (grep -Z): a path with a newline in its name (an UNTRACKED directory is enough)
        # would split into two "hits" under a newline read and the second half, a tracked file that never names the
        # token, would be credited (review gm_s4 N3, measured: a phantom IMPLEMENTED).
        gate_hits=""
        while IFS= read -r -d '' _h; do
            [ -n "$_h" ] || continue
            case "$_h" in *_mutation_test.sh) continue ;; esac
            is_nongate "$_h" && continue
            # Tracked-ness (git-awareness): an untracked working-tree file is
            # not an implementation site — a fresh clone does not have it, so
            # counting it is a §11.4.227(A) PHANTOM RATCHET ADVANCE. A tracked
            # but MODIFIED file still counts (§11.4.201(1)).
            is_tracked "$_h" || continue
            gate_hits="${gate_hits}${_h}
"
        done < <(LC_ALL=C grep -rlZE --include='*.sh' -- "$(gate_name_ere "$g")" "$IMPL" 2>/dev/null)
        hit="$(printf '%s\n' "$gate_hits" | head -1)"
        if [ -n "$hit" ]; then
            printf '%s\tIMPLEMENTED\t%s\n' "$g" "$hit"
            continue
        fi
        if [ -s "$DEF" ] && cut -f1 "$DEF" | LC_ALL=C grep -qx -- "$g"; then
            tracked="$(awk -F'\t' -v g="$g" '$1==g{print $2; exit}' "$DEF")"
            printf '%s\tDEFERRED\t%s\n' "$g" "${tracked:-UNKNOWN-TRACKED-ITEM}"
            continue
        fi
        printf '%s\tUNIMPLEMENTED\t-\n' "$g"
    done <<< "$names" > "$_genf"

    # ── alias folding (§11.4.227(A)) ───────────────────────────────────────
    # A mandate may be NAMED in the corpus under one gate name and IMPLEMENTED under another.
    # gate_ledger_aliases.tsv records those pairs. Without this pass four mandates whose gates
    # demonstrably exist stayed UNIMPLEMENTED and kept the ratchet red — because the mapping had
    # been written as a COMMENT in the deferrals registry, which the parser (correctly) ignores.
    # A DEFERRAL row means "owed"; an ALIAS row means "done under another name". Folding aliases
    # into deferrals would claim debt that does not exist, so they are a separate registry.
    if [ -s "$ALIASES" ]; then
        # The canonical name is often NOT in the corpus NAMED set at all -- the corpus uses the
        # alias spelling, so the ledger never lists the canonical one and folding via the ledger's
        # IMPLEMENTED set silently credits nothing. The direct evidence is whether a real gate file
        # DECLARES the canonical name, so check the implementation tree itself.
        _implf="$(mktemp)"
        while IFS= read -r _row; do
            case "$_row" in ''|'#'*) continue ;; esac
            _alias="$(printf '%s' "$_row" | cut -f1)"
            _canon="$(printf '%s' "$_row" | cut -f2)"
            [ -n "$_alias" ] && [ -n "$_canon" ] || continue
            # the same filters as the primary pass (review gm_s3 F2): a mutation test, a registered non-gate file and an
            # untracked file are not an implementation of the canonical name, so an alias is not credited by them either
            _hit=""
            while IFS= read -r -d '' _h; do
                [ -n "$_h" ] || continue
                case "$_h" in *_mutation_test.sh) continue ;; esac
                is_nongate "$_h" && continue
                is_tracked "$_h" || continue
                _hit="$_h"; break
            done < <(LC_ALL=C grep -rlZE "$(gate_name_ere "$_canon")" "$IMPL" --include='*.sh' 2>/dev/null)
            [ -n "$_hit" ] && printf '%s\t%s\n' "$_alias" "$_canon" >> "$_implf"
        done < "$ALIASES"
        if [ -s "$_implf" ]; then
            awk -F'\t' -v OFS='\t' -v implf="$_implf" '
                BEGIN { while ((getline l < implf) > 0) { split(l, a, "\t"); alias[a[1]]=a[2] } }
                {
                    if ($2 == "UNIMPLEMENTED" && ($1 in alias)) {
                        print $1, "IMPLEMENTED", "alias->" alias[$1]
                    } else {
                        print
                    }
                }
            ' "$_genf" > "$_genf.a" && mv "$_genf.a" "$_genf"
        fi
        rm -f "$_implf"
    fi
    cat "$_genf"
    rm -f "$_genf"
    ;;

check)
    LEDGER="${1:?check: <ledger-file> required}"
    BASE="${2:?check: <baseline-file> required}"
    PREV="${3:?check: <prev-names-file> required}"
    REM="${4:-}"
    for f in "$LEDGER" "$BASE" "$PREV"; do
        [ -r "$f" ] || { echo "BLIND: cannot read $f" >&2; exit 2; }
    done

    # CONTROL NEEDLE (§11.4.201(7)(b), review gm_s5 CHK-EMPTY): a ledger with no row at all is an instrument that saw
    # nothing, not a clean corpus. Without this, an empty ledger against an empty prev-names file exited 0 (PASS).
    if ! LC_ALL=C grep -q '[^[:space:]]' -- "$LEDGER"; then
        echo "BLIND: ledger $LEDGER holds no row at all — an empty ledger is an instrument that saw nothing, never a clean corpus (§11.4.201(7)(b)/§11.4.6)" >&2
        exit 2
    fi

    fails=0

    count="$(awk -F'\t' '$2=="UNIMPLEMENTED"{n++} END{print n+0}' "$LEDGER")"
    baseline_raw="$(cat -- "$BASE")"
    baseline="$(printf '%s' "$baseline_raw" | tr -d '[:space:]')"
    if ! printf '%s' "$baseline" | LC_ALL=C grep -qE '^[0-9]+$'; then
        echo "LEDGER-FAIL: baseline file $BASE does not contain a bare non-negative integer (got: '${baseline_raw}')"
        fails=$((fails + 1))
        baseline=0
    fi

    if [ "$count" -gt "$baseline" ]; then
        echo "LEDGER-FAIL: ratchet violated — unimplemented=${count} exceeds checked-in baseline=${baseline} (a CM-* gate was named with neither an implementation nor a registered deferral; land the gate, register its deferral against a tracked item, or this is a §11.4.227(A) violation)"
        fails=$((fails + 1))
    fi

    while IFS= read -r g; do
        [ -n "$g" ] || continue
        if ! cut -f1 "$LEDGER" | LC_ALL=C grep -qx -- "$g"; then
            cited=0
            if [ -n "$REM" ] && [ -r "$REM" ]; then
                if cut -f1 "$REM" | LC_ALL=C grep -qx -- "$g"; then
                    cited=1
                fi
            fi
            if [ "$cited" -eq 0 ]; then
                echo "LEDGER-FAIL: gate ${g} vanished from the corpus with no removal citation in ${REM:-<none supplied>} (silent deletion would game the monotone-decrease ratchet — cite the removal, e.g. a §11.4.166-class repeal, or restore the gate)"
                fails=$((fails + 1))
            fi
        fi
    done < "$PREV"

    echo "LEDGER: unimplemented=${count} baseline=${baseline} fails=${fails}"
    [ "$fails" -eq 0 ] || exit 1
    exit 0
    ;;

nongate-entries)
    # Read-only registry accessor: the ONE place any enumerator (this tool's
    # own generate scan, the FR-019 wiring sweep, any future counter) reads
    # the §11.4.227(A) non-gate exclusion set from, instead of re-deriving it.
    nongate_entries
    exit 0
    ;;

selfcheck)
    _IMPL_UNUSED="${1:-}"  # accepted for CLI symmetry with `generate`; intentionally unused in selfcheck
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT

    # Scratch impl trees are real (throwaway) REPOSITORIES: `generate` resolves
    # tracked-ness from the repo owning <impl-dir> (see the tracked-ness header
    # section), so a bare mktemp dir would be an honest BLIND refusal, not a
    # usable fixture. `git add` (index) is the tracking boundary — no commit is
    # needed, and none is made.
    _sc_repo() {   # _sc_repo <dir> [--no-add]
        _scr_d="$1"; shift 2>/dev/null || true
        git -C "$_scr_d" init -q >/dev/null 2>&1 || {
            echo "SELFCHECK-FAIL: could not \`git init\` scratch repo $_scr_d — the tracked-ness fixtures cannot be built" >&2
            exit 2
        }
        if [ "${1:-}" != "--no-add" ]; then
            git -C "$_scr_d" add -A >/dev/null 2>&1 || {
                echo "SELFCHECK-FAIL: could not stage scratch repo $_scr_d" >&2
                exit 2
            }
        fi
    }

    # ── control needle (§11.4.201(7)(b)) ────────────────────────────────────
    # A synthetic corpus with exactly one known-present gate token MUST be
    # extracted before any zero-extraction result elsewhere is trusted as a
    # true absence rather than a blind instrument.
    needle_corpus="$tmp/needle_corpus.md"
    printf 'Prose citing gate `CM-NEEDLE-CONTROL-TEST` inside a sentence, never a block-start.\n' > "$needle_corpus"
    needle_names="$(extract_names < "$needle_corpus")"
    if ! printf '%s\n' "$needle_names" | LC_ALL=C grep -qx 'CM-NEEDLE-CONTROL-TEST'; then
        echo "SELFCHECK-FAIL: control needle CM-NEEDLE-CONTROL-TEST was NOT extracted — the token extractor itself is BLIND" >&2
        exit 2
    fi

    # ── golden-good: a real .sh implementation classifies IMPLEMENTED ───────
    good_impl="$tmp/impl_good"; mkdir -p "$good_impl"
    cat > "$good_impl/cm_selftest_good.sh" <<'SH'
#!/usr/bin/env bash
GATE="CM-SELFTEST-GOOD"
echo "$GATE: PASS"
exit 0
SH
    chmod +x "$good_impl/cm_selftest_good.sh"
    _sc_repo "$good_impl"
    good_def="$tmp/deferrals_empty_good.tsv"; : > "$good_def"
    good_corpus="$tmp/good_corpus.md"
    printf 'Gate `CM-SELFTEST-GOOD` protects the good path.\n' > "$good_corpus"
    good_out="$("$SELF" generate "$good_impl" "$good_def" "$good_corpus")"
    if ! printf '%s\n' "$good_out" | LC_ALL=C grep -qE '^CM-SELFTEST-GOOD[[:space:]]+IMPLEMENTED'; then
        echo "SELFCHECK-FAIL: golden-good gate CM-SELFTEST-GOOD (real .sh site present) was NOT classified IMPLEMENTED" >&2
        printf '%s\n' "$good_out" >&2
        exit 1
    fi

    # ── golden-bad: a prose-only CARRIER (a .md mentioning the token, no
    #    real .sh site) MUST classify UNIMPLEMENTED, never IMPLEMENTED —
    #    proves structure-not-substring (§11.4.201(7)(a)) actually holds.
    bad_impl="$tmp/impl_bad"; mkdir -p "$bad_impl"
    printf 'CM-SELFTEST-BAD is mentioned here, in a doc, never in an executable script.\n' > "$bad_impl/prose_carrier.md"
    _sc_repo "$bad_impl"
    bad_def="$tmp/deferrals_empty_bad.tsv"; : > "$bad_def"
    bad_corpus="$tmp/bad_corpus.md"
    printf 'Gate `CM-SELFTEST-BAD` protects the bad path.\n' > "$bad_corpus"
    bad_out="$("$SELF" generate "$bad_impl" "$bad_def" "$bad_corpus")"
    if ! printf '%s\n' "$bad_out" | LC_ALL=C grep -qE '^CM-SELFTEST-BAD[[:space:]]+UNIMPLEMENTED'; then
        echo "SELFCHECK-FAIL: golden-bad gate CM-SELFTEST-BAD (prose-only carrier, zero real .sh sites) was NOT classified UNIMPLEMENTED — a carrier is being counted as an implementation (§11.4.201(7)(a) violated)" >&2
        printf '%s\n' "$bad_out" >&2
        exit 1
    fi

    # ── negative control: a mutation-test-only reference (no real impl)
    #    MUST ALSO classify UNIMPLEMENTED — the mutation harness is not the
    #    gate.
    mut_impl="$tmp/impl_mutonly"; mkdir -p "$mut_impl"
    cat > "$mut_impl/cm_selftest_mutonly_mutation_test.sh" <<'SH'
#!/usr/bin/env bash
GATE="CM-SELFTEST-MUTONLY"
echo "mutation test for $GATE"
SH
    chmod +x "$mut_impl/cm_selftest_mutonly_mutation_test.sh"
    _sc_repo "$mut_impl"
    mut_def="$tmp/deferrals_empty_mut.tsv"; : > "$mut_def"
    mut_corpus="$tmp/mut_corpus.md"
    printf 'Gate `CM-SELFTEST-MUTONLY` protects the mutation-only path.\n' > "$mut_corpus"
    mut_out="$("$SELF" generate "$mut_impl" "$mut_def" "$mut_corpus")"
    if ! printf '%s\n' "$mut_out" | LC_ALL=C grep -qE '^CM-SELFTEST-MUTONLY[[:space:]]+UNIMPLEMENTED'; then
        echo "SELFCHECK-FAIL: a gate present ONLY inside its own *_mutation_test.sh (no real implementation) was NOT classified UNIMPLEMENTED" >&2
        printf '%s\n' "$mut_out" >&2
        exit 1
    fi

    # ── deferred classification: a registered deferral (no impl) -> DEFERRED
    defr_impl="$tmp/impl_defr"; mkdir -p "$defr_impl"
    _sc_repo "$defr_impl"
    defr_def="$tmp/deferrals_one.tsv"
    printf 'CM-SELFTEST-DEFERRED\tTRACKED-ITEM-EXAMPLE-123\n' > "$defr_def"
    defr_corpus="$tmp/defr_corpus.md"
    printf 'Gate `CM-SELFTEST-DEFERRED` protects the deferred path.\n' > "$defr_corpus"
    defr_out="$("$SELF" generate "$defr_impl" "$defr_def" "$defr_corpus")"
    if ! printf '%s\n' "$defr_out" | LC_ALL=C grep -qE '^CM-SELFTEST-DEFERRED[[:space:]]+DEFERRED'; then
        echo "SELFCHECK-FAIL: a gate with a registered deferral (no implementation) was NOT classified DEFERRED" >&2
        printf '%s\n' "$defr_out" >&2
        exit 1
    fi

    # ── non-gate registry: golden-BAD (exclusion is LOAD-BEARING) ──────────
    #    A token whose ONLY `.sh` occurrence is inside a REGISTERED non-gate
    #    entry (a sourced library / a generator / a pointer-carrier) MUST
    #    classify UNIMPLEMENTED — the file MENTIONS the token, it does not
    #    IMPLEMENT it (§11.4.201(7)(a) / §11.4.227(A) denominator).
    ng_impl="$tmp/impl_nongate"; mkdir -p "$ng_impl/gates/lib"
    cat > "$ng_impl/gates/lib/pointer_carrier.sh" <<'SH'
#!/usr/bin/env bash
# library sourced by real gates; names the token only as placeholder text
PLACEHOLDER="CM-SELFTEST-NONGATE-ONLY"
SH
    chmod +x "$ng_impl/gates/lib/pointer_carrier.sh"
    _sc_repo "$ng_impl"
    ng_def="$tmp/deferrals_empty_ng.tsv"; : > "$ng_def"
    ng_corpus="$tmp/ng_corpus.md"
    printf 'Gate `CM-SELFTEST-NONGATE-ONLY` is named in the corpus.\n' > "$ng_corpus"
    ng_out="$("$SELF" generate "$ng_impl" "$ng_def" "$ng_corpus")"
    if ! printf '%s\n' "$ng_out" | LC_ALL=C grep -qE '^CM-SELFTEST-NONGATE-ONLY[[:space:]]+UNIMPLEMENTED'; then
        echo "SELFCHECK-FAIL: a gate token present ONLY inside a REGISTERED non-gate entry (gates/lib/pointer_carrier.sh) was NOT classified UNIMPLEMENTED — a library/generator carrier is inflating the implemented count (§11.4.227(A) denominator wrong)" >&2
        printf '%s\n' "$ng_out" >&2
        exit 1
    fi

    # ── non-gate registry: golden-TRUE (must NOT over-fire) ────────────────
    #    A token implemented by a REAL gate MUST stay IMPLEMENTED even when a
    #    registered non-gate entry ALSO mentions it. A false-positive refusal
    #    here is a FAIL-bluff of the same severity as a false pass
    #    (§11.4.201(1)).
    ng2_impl="$tmp/impl_nongate_neg"; mkdir -p "$ng2_impl/gates/lib"
    cat > "$ng2_impl/gates/lib/pointer_carrier.sh" <<'SH'
#!/usr/bin/env bash
PLACEHOLDER="CM-SELFTEST-NONGATE-BOTH"
SH
    cat > "$ng2_impl/gates/cm_selftest_nongate_both.sh" <<'SH'
#!/usr/bin/env bash
GATE="CM-SELFTEST-NONGATE-BOTH"
echo "$GATE: PASS"
exit 0
SH
    chmod +x "$ng2_impl/gates/lib/pointer_carrier.sh" "$ng2_impl/gates/cm_selftest_nongate_both.sh"
    _sc_repo "$ng2_impl"
    ng2_def="$tmp/deferrals_empty_ng2.tsv"; : > "$ng2_def"
    ng2_corpus="$tmp/ng2_corpus.md"
    printf 'Gate `CM-SELFTEST-NONGATE-BOTH` is named in the corpus.\n' > "$ng2_corpus"
    ng2_out="$("$SELF" generate "$ng2_impl" "$ng2_def" "$ng2_corpus")"
    if ! printf '%s\n' "$ng2_out" | LC_ALL=C grep -qE '^CM-SELFTEST-NONGATE-BOTH[[:space:]]+IMPLEMENTED'; then
        echo "SELFCHECK-FAIL: a gate token WITH a real gate site was classified non-IMPLEMENTED because a registered non-gate entry also mentions it — the exclusion is over-firing (§11.4.201(1) false-positive refusal)" >&2
        printf '%s\n' "$ng2_out" >&2
        exit 1
    fi
    if ! printf '%s\n' "$ng2_out" | LC_ALL=C grep -qE 'cm_selftest_nongate_both\.sh$'; then
        echo "SELFCHECK-FAIL: the IMPLEMENTED evidence path for CM-SELFTEST-NONGATE-BOTH is not the real gate site — the non-gate entry is still being cited as evidence" >&2
        printf '%s\n' "$ng2_out" >&2
        exit 1
    fi

    # ── tracked-ness: golden-BAD (an UNTRACKED gate site MUST NOT count) ───
    #    A `.sh` gate site present in the working tree but never `git add`ed is
    #    NOT an implementation: a fresh clone does not contain it, so counting
    #    it moves the §11.4.227(A) ratchet on unreproducible local-only state
    #    (the PHANTOM ADVANCE this filter exists to prevent).
    ut_impl="$tmp/impl_untracked"; mkdir -p "$ut_impl"
    cat > "$ut_impl/cm_selftest_untracked.sh" <<'SH'
#!/usr/bin/env bash
GATE="CM-SELFTEST-UNTRACKED"
echo "$GATE: PASS"
exit 0
SH
    chmod +x "$ut_impl/cm_selftest_untracked.sh"
    _sc_repo "$ut_impl" --no-add          # repo exists; the gate file is NOT staged
    ut_def="$tmp/deferrals_empty_ut.tsv"; : > "$ut_def"
    ut_corpus="$tmp/ut_corpus.md"
    printf 'Gate `CM-SELFTEST-UNTRACKED` is named in the corpus.\n' > "$ut_corpus"
    ut_out="$("$SELF" generate "$ut_impl" "$ut_def" "$ut_corpus")"
    if ! printf '%s\n' "$ut_out" | LC_ALL=C grep -qE '^CM-SELFTEST-UNTRACKED[[:space:]]+UNIMPLEMENTED'; then
        echo "SELFCHECK-FAIL: an UNTRACKED .sh gate site was counted as IMPLEMENTED — a fresh clone does not contain it, so the §11.4.227(A) ratchet would advance on unreproducible local-only state (phantom advance)" >&2
        printf '%s\n' "$ut_out" >&2
        exit 1
    fi

    # ── tracked-ness: golden-TRUE (a TRACKED gate site MUST still count) ───
    #    The converse of the fixture above, on a byte-identical gate file: the
    #    ONLY difference is `git add`. Without this the filter would be proven
    #    only to EXCLUDE, never to still INCLUDE (§11.4.201(1)).
    tr_impl="$tmp/impl_tracked"; mkdir -p "$tr_impl"
    cat > "$tr_impl/cm_selftest_untracked.sh" <<'SH'
#!/usr/bin/env bash
GATE="CM-SELFTEST-UNTRACKED"
echo "$GATE: PASS"
exit 0
SH
    chmod +x "$tr_impl/cm_selftest_untracked.sh"
    _sc_repo "$tr_impl"                   # SAME file, staged
    tr_out="$("$SELF" generate "$tr_impl" "$ut_def" "$ut_corpus")"
    if ! printf '%s\n' "$tr_out" | LC_ALL=C grep -qE '^CM-SELFTEST-UNTRACKED[[:space:]]+IMPLEMENTED'; then
        echo "SELFCHECK-FAIL: a TRACKED .sh gate site (byte-identical to the untracked fixture, differing only by \`git add\`) was NOT classified IMPLEMENTED — the tracked-ness filter is over-firing (§11.4.201(1) false-positive refusal)" >&2
        printf '%s\n' "$tr_out" >&2
        exit 1
    fi

    # ── tracked-ness: golden-TRUE (a tracked-but-MODIFIED site still counts) ─
    #    Only genuinely UNTRACKED files are dropped. A tracked file with local
    #    edits is still in the index and still ships from a clone; excluding it
    #    would be a FAIL-bluff of the same severity as the phantom advance.
    md_impl="$tmp/impl_modified"; mkdir -p "$md_impl"
    cat > "$md_impl/cm_selftest_modified.sh" <<'SH'
#!/usr/bin/env bash
GATE="CM-SELFTEST-MODIFIED"
echo "$GATE: PASS"
exit 0
SH
    chmod +x "$md_impl/cm_selftest_modified.sh"
    _sc_repo "$md_impl"
    printf '# locally modified after staging — still tracked\n' >> "$md_impl/cm_selftest_modified.sh"
    md_def="$tmp/deferrals_empty_md.tsv"; : > "$md_def"
    md_corpus="$tmp/md_corpus.md"
    printf 'Gate `CM-SELFTEST-MODIFIED` is named in the corpus.\n' > "$md_corpus"
    md_out="$("$SELF" generate "$md_impl" "$md_def" "$md_corpus")"
    if ! printf '%s\n' "$md_out" | LC_ALL=C grep -qE '^CM-SELFTEST-MODIFIED[[:space:]]+IMPLEMENTED'; then
        echo "SELFCHECK-FAIL: a TRACKED-but-MODIFIED .sh gate site was NOT classified IMPLEMENTED — only genuinely untracked files may be dropped (§11.4.201(1))" >&2
        printf '%s\n' "$md_out" >&2
        exit 1
    fi

    # ── tracked-ness: BLIND (a NON-REPOSITORY scan root MUST refuse) ───────
    #    Tracked-ness is unresolvable outside a repository. The tool refuses
    #    (exit 2) rather than silently counting everything (restores the
    #    phantom-advance defect) or counting nothing (a mass false ratchet
    #    advance — the more dangerous direction).
    nr_impl="$tmp/impl_nonrepo"; mkdir -p "$nr_impl"
    cat > "$nr_impl/cm_selftest_nonrepo.sh" <<'SH'
#!/usr/bin/env bash
GATE="CM-SELFTEST-NONREPO"
SH
    chmod +x "$nr_impl/cm_selftest_nonrepo.sh"   # deliberately NOT a repository
    nr_def="$tmp/deferrals_empty_nr.tsv"; : > "$nr_def"
    nr_corpus="$tmp/nr_corpus.md"
    printf 'Gate `CM-SELFTEST-NONREPO` is named in the corpus.\n' > "$nr_corpus"
    if nr_out="$("$SELF" generate "$nr_impl" "$nr_def" "$nr_corpus" 2>/dev/null)"; then
        echo "SELFCHECK-FAIL: generate on a NON-REPOSITORY scan root exited 0 instead of refusing — tracked-ness is unresolvable there and a silent fallback restores the phantom-advance defect (§11.4.252 fail-closed)" >&2
        printf '%s\n' "$nr_out" >&2
        exit 1
    fi

    # ── check-mode golden-true/golden-false ─────────────────────────────────
    # golden-TRUE: ratchet holds (count == baseline), no vanished name -> PASS
    ck_ledger="$tmp/ck_ledger.tsv"
    printf 'CM-A\tUNIMPLEMENTED\t-\nCM-B\tIMPLEMENTED\t/x\n' > "$ck_ledger"
    ck_base="$tmp/ck_baseline.txt"; printf '1\n' > "$ck_base"
    ck_prev="$tmp/ck_prev.txt"; printf 'CM-A\nCM-B\n' > "$ck_prev"
    if ! "$SELF" check "$ck_ledger" "$ck_base" "$ck_prev" >/dev/null 2>&1; then
        echo "SELFCHECK-FAIL: golden-TRUE check fixture (count==baseline, no vanished name) did NOT pass — false-positive refusal (§11.4.201(1))" >&2
        exit 1
    fi

    # golden-FALSE (ratchet exceeded): baseline=0, one UNIMPLEMENTED -> FAIL
    ck_base2="$tmp/ck_baseline2.txt"; printf '0\n' > "$ck_base2"
    if "$SELF" check "$ck_ledger" "$ck_base2" "$ck_prev" >/dev/null 2>&1; then
        echo "SELFCHECK-FAIL: golden-FALSE check fixture (ratchet exceeded) PASSED — the ratchet is not load-bearing" >&2
        exit 1
    fi

    # golden-FALSE (vanished name, no citation): prev names CM-A, CM-B, CM-C
    # but the ledger + no removals file only has CM-A/CM-B -> FAIL
    ck_prev2="$tmp/ck_prev2.txt"; printf 'CM-A\nCM-B\nCM-C\n' > "$ck_prev2"
    if "$SELF" check "$ck_ledger" "$ck_base" "$ck_prev2" >/dev/null 2>&1; then
        echo "SELFCHECK-FAIL: golden-FALSE check fixture (vanished name CM-C, no removal citation) PASSED" >&2
        exit 1
    fi

    # golden-TRUE (vanished name WITH citation) -> PASS
    ck_removals="$tmp/ck_removals.tsv"; printf 'CM-C\trepealed-example\n' > "$ck_removals"
    if ! "$SELF" check "$ck_ledger" "$ck_base" "$ck_prev2" "$ck_removals" >/dev/null 2>&1; then
        echo "SELFCHECK-FAIL: golden-TRUE check fixture (vanished name WITH a removal citation) did NOT pass" >&2
        exit 1
    fi

    echo "SELFCHECK: PASS — control needle sees; golden-good IMPLEMENTED; golden-bad prose-carrier UNIMPLEMENTED; mutation-test-only reference UNIMPLEMENTED; registered non-gate entry does NOT mint IMPLEMENTED, and does NOT suppress a real gate site; registered-deferral DEFERRED; untracked gate site NOT counted while the byte-identical TRACKED one IS, and a tracked-but-modified site still counts; a non-repository scan root REFUSES rather than mis-counting; check-mode ratchet + vanished-name golden-TRUE/golden-FALSE pairs all correct"
    exit 0
    ;;

*)
    usage >&2
    exit 2
    ;;
esac
