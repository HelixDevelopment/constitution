#!/usr/bin/env bash
# covenant_propagation_engine.sh — SHARED §11.4.227(B) anchor-block-integrity
# ENGINE for the CM-COVENANT-114-<N>-PROPAGATION gate family.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Every CM-COVENANT-114-<N>-PROPAGATION gate performs the IDENTICAL check and
# differs ONLY in two role values: the gate NAME and the anchor NUMBER.
# Maintaining one 400-line script per gate would be exactly the near-identical
# fork §11.4.251 forbids ("copies drift as one is patched and the other is
# not, until the drift is a defect surface no one owns"). Per §11.4.251 the
# code lives ONCE here; the role values live in the DATA PACK
# `scripts/gates/covenant_propagation_anchors.tsv`; each
# `cm_covenant_114_<N>_propagation.sh` is a THIN wrapper carrying only its own
# gate name (the §11.4.227(A) ledger's structural
# `grep --include='*.sh'` instrument requires a real executable gate site that
# names the gate) and delegating here.
#
# The logic below is a faithful port of the proven
# `cm_covenant_114_230_propagation.sh` template — same block-start regex, same
# control needle + citation negative-control, same exactly-once semantics,
# same full-block sha256 lockstep, same §11.4.35 pointer-inheritance skip, same
# exit codes. It is NOT a re-derivation.
#
# ── The check (§11.4.227(B)) ─────────────────────────────────────────────────
# §11.4.NNN requires the anchor BLOCK (the anchor's own governance paragraph,
# not merely the bare literal `11.4.NNN` — §11.4.227(B)) to be present EXACTLY
# ONCE in every owned governance context-carrier file (CLAUDE.md / AGENTS.md /
# QWEN.md / GEMINI.md) across the consumer fleet, per §11.4.157 five-carrier
# lockstep + §11.4.35 inheritance, AND to be BYTE-IDENTICAL across every
# carrier that has it (no F7-class divergent-duplicate drift).
#
# Per §11.4.227(B) this engine counts BLOCK-STARTS, never a bare-literal grep:
#   * a "block-start" is a LINE-ANCHORED heading pattern (the line itself
#     begins with the anchor marker) — a mid-sentence/mid-body CITATION of the
#     anchor (e.g. "... per §11.4.NNN(A) ...") is a CARRIER and MUST NOT count
#     (§11.4.201(7)(a): match structure, not substring);
#   * 0 block-starts in a discovered carrier = MISSING -> FAIL;
#   * >1 block-starts in one carrier = DUPLICATION (the F7 class) -> FAIL;
#   * exactly 1 block-start per carrier is required, AND every carrier's FULL
#     block (heading line through the line before the next block-start of ANY
#     anchor, or EOF — NOT merely the heading line) MUST be byte-identical
#     (sha256-equal) to every other carrier's — a divergent-but-present
#     duplicate is a FAIL the old bare-literal-presence gates could not see.
#   * §11.4.35 POINTER-INHERITANCE carriers (files carrying a REAL, non-fenced,
#     line-anchored `## INHERITED FROM ...` heading) are engine-rules-only
#     mirrors that legitimately carry ZERO per-anchor blocks — a zero-count on
#     such a carrier is an honest POINTER-INHERITANCE-SKIP, NEVER a
#     MISSING/FAIL (a false-positive refusal is itself a §11.4.201(1)
#     FAIL-bluff). The pointer predicate is FENCE-AWARE and is inherited BY
#     REFERENCE from `lib/pointer_carrier.sh` (§11.4.28/§11.4.177). A pointer
#     carrier that DOES restate the block is NOT skipped — it still
#     participates in exactly-once + lockstep.
#
# Recognised block-start conventions (line-anchored, ^ = start of line):
#   ^**§11.4.<N>              (bold-paragraph form — current convention)
#   ^### §11.4.<N>            (H3-heading form — Constitution.md's own style)
#   ^- §11.4.<N>               (bullet compact-summary form — older anchors)
# In all three forms the anchor number is boundary-checked ([^0-9] or EOL) so a
# numeric prefix-match (e.g. "270" vs "27") can never be mistaken.
#
# Control needle (§11.4.201(7)(b)): before trusting a zero-match "MISSING"
# verdict on any carrier, the extractor is self-tested against a synthetic line
# KNOWN to contain a genuine block-start for this exact anchor+regex class; if
# the needle itself fails to match, the instrument is BLIND and the run aborts
# (exit 2) rather than reporting a false absence. A paired negative control (a
# mid-body citation) MUST NOT match, proving structure-vs-substring
# discrimination.
#
# Two further steps run after the lockstep check, each driven by its own data
# pack and doing nothing for an anchor with no row there:
#   * pinned-literal clause assertions (covenant_clause_assertions.tsv, function
#     _cpe_clause_assertions): required or forbidden phrases in the canonical
#     block and the compact carrier block; proves phrases, never equal meaning;
#   * reviewed-digest lock (covenant_reviewed_digests.tsv, function
#     _cpe_reviewed_digests, added 2026-12-08): the sha256 of every locked body
#     (canonical block, compact block, named amendment-note lines) must equal
#     the recorded digest, in the canon repository only; a changed body FAILs
#     until a new digest is recorded after a new independent review; a row
#     labelled independent-review: must name a tracked review file holding a
#     GO line for that digest, or the gate is BLIND;
#   * compact-excerpt check (covenant_compact_excerpt_anchors.tsv, function
#     _cpe_compact_excerpts, rebuilt 2026-12-08): every compact carrier block
#     must equal, byte for byte, the line rebuilt from the selected whole
#     sentences of the canonical block (lib/compact_excerpts.awk).
# Each step FAILs the gate (exit 1) on a violation and makes it BLIND (exit 2)
# on an unreadable or malformed data pack.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   . "<gates-dir>/lib/covenant_propagation_engine.sh"
#   covenant_propagation_main <GATE-NAME> [--root <consumer-root>] [--quiet]
#
# The engine resolves <GATE-NAME> -> anchor number via the data pack
# `covenant_propagation_anchors.tsv` sitting beside `lib/`. An unknown gate
# name is a hard error (exit 2) — the engine NEVER guesses an anchor number
# from the gate's spelling (§11.4.6 no-guessing: a mis-derived anchor would
# silently check the wrong rule).
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   CONSUMER_ROOT  env override for the fleet root (arg --root takes precedence).
#   COVENANT_PROPAGATION_ANCHORS  optional override of the data-pack path; GUARDED (honoured only under
#                                 HELIX_TEST_MODE=1 with a temp-root path: scripts/lib/gate_env_override.sh).
#   Carriers are discovered by name (CLAUDE.md / AGENTS.md / QWEN.md /
#   GEMINI.md) under the root, EXCLUDING vendored / third-party trees
#   (node_modules, .git, out, build, dist, prebuilts, external, vendor,
#   target). Project-agnostic per §11.4.28 — no consuming project's paths are
#   hardcoded.
#
#   A consuming project MAY declare additional excluded trees in a CHECKED-IN,
#   per-entry-justified TSV (default `<root>/config/covenant_propagation_exclusions.tsv`,
#   override with COVENANT_PROPAGATION_EXCLUSIONS). This follows the
#   §11.4.224(E) exclusion fence + the §11.4.135 checked-in-exemption-map
#   pattern: each row is `<path-glob>\t<class>\t<justification>`, the class
#   MUST come from the closed set {vendored-third-party | generated-code |
#   non-shipping-fixtures | filename-collision}, a justification is REQUIRED,
#   and every applied
#   exclusion is PRINTED at run time — honest enumerated gaps, never a silent
#   narrowing. A malformed row FAILS CLOSED (return 2), because a silently
#   ignored exclusion file would let the gate quietly audit the wrong set.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   Per-carrier PASS/FAIL/SKIP lines on stdout + a final summary; nonzero
#   return on any MISSING / DUPLICATED / DIVERGENT owned carrier.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only; no network, no commit, no device mutation).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, POSIX find + grep + awk + sed + sha256sum (or shasum -a 256 fallback),
#   lib/pointer_carrier.sh. Parses clean under bash -n.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.227(A) (named-gate ledger — why the thin wrappers exist), §11.4.227(B)
#   (anchor-block integrity), §11.4.201(1)/(7)(a)/(7)(b) (false-positive refusal
#   is a FAIL-bluff / structure-not-substring / control needle), §11.4.157
#   (lockstep), §11.4.35 (inheritance), §11.4.251 (no byte-identical forks —
#   this file IS that anchor's own remedy applied to the gate family),
#   §11.4.28/§11.4.177 (inherited by reference, never copied), §1.1 (paired
#   mutation, see covenant_propagation_mutation_engine.sh).
#
# ── Exit codes (returned to the wrapper) ─────────────────────────────────────
#   0 — every discovered owned carrier carries exactly ONE block for the
#       anchor, and every such block is byte-identical across all carriers.
#   1 — at least one discovered owned carrier is MISSING the block, carries it
#       MORE THAN ONCE, or carries a block that DIVERGES from its peers.
#   2 — environment error (unknown gate name, data pack / root not found, no
#       carriers discovered, or the control-needle self-test failed — the
#       instrument is blind).
#
# Classification: universal (§11.4.17) — no project-specific data.

# Resolve this lib's own directory once, so both the sibling
# pointer_carrier.sh and the parent data pack are found regardless of caller cwd.
_cpe_lib_dir="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): the data-pack path (a stub pack binding a gate to a
# trivially present anchor would PASS) is honoured only under HELIX_TEST_MODE=1 with a path under the temp root.
# shellcheck source=/dev/null
if [ -r "${_cpe_lib_dir}/../../lib/gate_env_override.sh" ]; then . "${_cpe_lib_dir}/../../lib/gate_env_override.sh"
else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi

# F5: default consumer root. The repository root this lib lives in; when that
# repository is a vendored "constitution" submodule of a git consumer, the
# consumer. Never cwd-relative (a bare ".." resolved against the caller cwd and
# produced false FAILs when a gate ran standalone).
covenant_propagation_default_root() {
    local repo
    repo="$(cd "${1:-${_cpe_lib_dir}/../../..}" 2>/dev/null && pwd)" || return 2
    if [ "$(basename "$repo")" = "constitution" ] && [ -e "$(dirname "$repo")/.git" ]; then
        dirname "$repo"
    else
        printf '%s\n' "$repo"
    fi
}

# shellcheck source=pointer_carrier.sh
if [ -r "${_cpe_lib_dir}/pointer_carrier.sh" ]; then
    . "${_cpe_lib_dir}/pointer_carrier.sh"
else
    echo "covenant_propagation_engine.sh: shared pointer-carrier lib not found at ${_cpe_lib_dir}/pointer_carrier.sh" >&2
    return 2 2>/dev/null || exit 2
fi

# covenant_propagation_anchor_for <gate-name> — prints the anchor number bound
# to <gate-name> in the data pack, or nothing (nonzero) when unbound.
covenant_propagation_anchor_for() {
    local gate="$1" pack
    cm_gate_env_set pack COVENANT_PROPAGATION_ANCHORS "${_cpe_lib_dir}/../covenant_propagation_anchors.tsv" path 2>/dev/null
    [ -r "$pack" ] || return 2
    awk -F'\t' -v g="$gate" '
        /^#/ { next }
        NF >= 2 && $1 == g { print $2; found = 1; exit }
        END { exit !found }
    ' "$pack"
}

# _cpe_git: git with the caller's repository-locating variables cleared in a subshell (CON-653 round 3), so a sourcing caller's
# ambient GIT_DIR cannot change which repository answers "is this review file tracked" (an ambient GIT_DIR overrides `git -C`).
_cpe_git() {
  (
    for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: subshell-scoped (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
    exec git "$@"
  )
}

_cpe_sha256() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 | awk '{print $1}'
    else
        echo "covenant_propagation_engine.sh: neither sha256sum nor shasum available" >&2
        return 2
    fi
}

# _cpe_has_literal <text> <literal> — fixed-string containment, no pipeline (a `grep -q` behind a pipe under
# `pipefail` produced false refusals in this engine before; see the CORRECTED note in covenant_propagation_main).
_cpe_has_literal() { case "$1" in *"$2"*) return 0 ;; *) return 1 ;; esac; }

# _cpe_clause_assertions — compact-vs-canonical clause check, added 2026-12-07 after the independent review of
# §11.4.305 found the compact carrier text contradicting the canonical Constitution.md text in clauses (A) and (D)
# while every propagation gate stayed green: the lockstep check compares carriers with EACH OTHER, never with the
# canon. Semantic equivalence of two different texts is not decidable (§11.4.227(C)); the decidable projection is a
# set of pinned literals in the data pack `covenant_clause_assertions.tsv` (format in its header): a phrase that MUST
# appear (require) or MUST NOT appear (forbid) in the canonical block, in every compact carrier block, or both.
# Called from covenant_propagation_main; reads GATE, ANCHOR, BLOCK_RE, GENERIC_BLOCK_RE and the block_cmp /
# hash_owners arrays from the caller (bash dynamic scope).
# Returns 0 every pinned literal present/absent as required, or no row for this anchor (prints nothing in that case) ·
# 1 a literal violated ·
# 2 BLIND (unreadable or malformed data pack, canonical file absent, canonical block absent or duplicated, or the
# control needle failed). A malformed row of ANY anchor makes every gate using this engine BLIND: rows are validated
# before they are filtered by anchor (fail-closed by design). Tests: ../covenant_clause_assertions_mutation_test.sh
# (cases C0-C10, the reviewer mutations RM1-RM8 and one case per data-pack row with its row-deleted twin).
_cpe_clause_assertions() {
    local cpack="${_cpe_lib_dir}/../covenant_clause_assertions.tsv"
    [ -e "$cpack" ] || return 0
    if [ ! -r "$cpack" ]; then
        echo "${GATE}: BLIND — clause-assertion data pack not readable: $cpack" >&2
        return 2
    fi
    local tab=$'\t' line ln=0 tabs f1 f2 f3 f4 f5 rest
    local -a r_clause=() r_scope=() r_kind=() r_lit=()
    while IFS= read -r line || [ -n "$line" ]; do
        ln=$((ln + 1))
        case "$line" in ''|'#'*) continue ;; esac
        tabs="${line//[!$tab]/}"
        if [ "${#tabs}" -ne 4 ]; then
            echo "${GATE}: BLIND — ${cpack}:${ln}: expected exactly five tab-separated fields, found $(( ${#tabs} + 1 ))" >&2
            return 2
        fi
        f1="${line%%"$tab"*}"; rest="${line#*"$tab"}"
        f2="${rest%%"$tab"*}"; rest="${rest#*"$tab"}"
        f3="${rest%%"$tab"*}"; rest="${rest#*"$tab"}"
        f4="${rest%%"$tab"*}"; f5="${rest#*"$tab"}"
        if ! [[ "$f1" =~ ^11\.4\.[0-9]+$ ]] || [ -z "$f2" ] || [ -z "$f5" ]; then
            echo "${GATE}: BLIND — ${cpack}:${ln}: malformed row (anchor '${f1}', clause '${f2}', empty literal?)" >&2
            return 2
        fi
        case "$f3" in canonical|compact|both) ;; *)
            echo "${GATE}: BLIND — ${cpack}:${ln}: scope '${f3}' is outside the closed set {canonical|compact|both}" >&2
            return 2 ;; esac
        case "$f4" in require|forbid) ;; *)
            echo "${GATE}: BLIND — ${cpack}:${ln}: kind '${f4}' is outside the closed set {require|forbid}" >&2
            return 2 ;; esac
        [ "$f1" = "$ANCHOR" ] || continue
        r_clause+=("$f2"); r_scope+=("$f3"); r_kind+=("$f4"); r_lit+=("$f5")
    done < "$cpack"
    [ "${#r_lit[@]}" -gt 0 ] || return 0

    # Scope: the step compares the carriers under --root with the canon that governs THAT root, i.e. the
    # Constitution.md beside this engine (<repo>/scripts/gates/lib/../../..). It applies when the root IS that
    # repository (the canon must then exist: absent = BLIND), or when the root vendors it as constitution/
    # (a consumer; same file). Any other root (a synthetic fixture tree, a foreign checkout) is not governed by
    # this canon copy: the step says so and adds no verdict, so the gate's other checks decide (no false refusal
    # on a tree this canon never governed, §11.4.201(1)).
    local engine_repo canon ccount cstart cnext cend ctext
    engine_repo="$(cd "${_cpe_lib_dir}/../../.." 2>/dev/null && pwd -P)" || engine_repo=""
    canon="${engine_repo}/Constitution.md"
    local root_p; root_p="$(cd "$root" 2>/dev/null && pwd -P)" || root_p=""
    if [ -z "$engine_repo" ] || [ -z "$root_p" ]; then
        echo "${GATE}: BLIND — clause assertions could not resolve the engine repository or the root" >&2
        return 2
    fi
    if [ "$root_p" != "$engine_repo" ]; then
        local vend=""
        if [ -d "$root_p/constitution" ]; then vend="$(cd "$root_p/constitution" 2>/dev/null && pwd -P)" || vend=""; fi
        if [ "$vend" != "$engine_repo" ]; then
            echo "⏭ CLAUSE-ASSERTIONS-NOT-APPLICABLE §${ANCHOR} — ${root} is neither the canon repository (${engine_repo}) nor a consumer vendoring it as constitution/; no clause verdict"
            return 0
        fi
    fi
    if [ ! -r "$canon" ]; then
        echo "${GATE}: BLIND — canonical file not readable for the clause assertions: ${canon}" >&2
        return 2
    fi
    ccount="$(grep -cE "$BLOCK_RE" "$canon" || true)"
    if [ "${ccount:-0}" -ne 1 ]; then
        echo "${GATE}: BLIND — canonical ${ANCHOR} block-starts in Constitution.md: ${ccount:-0} (exactly one needed to compare the compact text against it)" >&2
        return 2
    fi
    cstart="$(grep -nE "$BLOCK_RE" "$canon" | head -1 | cut -d: -f1)"
    cnext="$(awk -v s="$cstart" 'NR>s && /'"${GENERIC_BLOCK_RE}"'/{print NR; exit}' "$canon")"
    if [ -n "$cnext" ]; then cend=$((cnext - 1)); else cend="$(wc -l < "$canon")"; fi
    ctext="$(sed -n "${cstart},${cend}p" "$canon")"

    # Control needle (§11.4.201(7)(b)): the containment instrument must see the anchor token in every text it is
    # about to judge, and must NOT see a fabricated literal; otherwise a "required literal missing" verdict could
    # come from a blind instrument.
    local t i owner viol=0 nchecked=0 clauses=""
    if ! _cpe_has_literal "$ctext" "§${ANCHOR}" || _cpe_has_literal "$ctext" "§${ANCHOR}-clause-needle-absent-$$"; then
        echo "${GATE}: BLIND — clause-assertion control needle failed on the canonical block" >&2
        return 2
    fi
    for t in ${block_cmp[@]+"${block_cmp[@]}"}; do
        if ! _cpe_has_literal "$t" "§${ANCHOR}"; then
            echo "${GATE}: BLIND — clause-assertion control needle failed on a compact carrier block" >&2
            return 2
        fi
    done

    for i in "${!r_lit[@]}"; do
        case "$clauses" in *"(${r_clause[$i]})"*) ;; *) clauses="${clauses}(${r_clause[$i]})" ;; esac
        if [ "${r_scope[$i]}" != compact ]; then
            nchecked=$((nchecked + 1))
            if [ "${r_kind[$i]}" = require ] && ! _cpe_has_literal "$ctext" "${r_lit[$i]}"; then
                viol=$((viol + 1)); echo "❌ CLAUSE-DIVERGENT (${r_clause[$i]}) canonical Constitution.md — required literal missing: «${r_lit[$i]}»"
            elif [ "${r_kind[$i]}" = forbid ] && _cpe_has_literal "$ctext" "${r_lit[$i]}"; then
                viol=$((viol + 1)); echo "❌ CLAUSE-DIVERGENT (${r_clause[$i]}) canonical Constitution.md — forbidden literal present: «${r_lit[$i]}»"
            fi
        fi
        if [ "${r_scope[$i]}" != canonical ]; then
            local j=0
            for t in ${block_cmp[@]+"${block_cmp[@]}"}; do
                owner="${hash_owners[$j]}"; j=$((j + 1)); nchecked=$((nchecked + 1))
                if [ "${r_kind[$i]}" = require ] && ! _cpe_has_literal "$t" "${r_lit[$i]}"; then
                    viol=$((viol + 1)); echo "❌ CLAUSE-DIVERGENT (${r_clause[$i]}) compact ${owner} — required literal missing: «${r_lit[$i]}»"
                elif [ "${r_kind[$i]}" = forbid ] && _cpe_has_literal "$t" "${r_lit[$i]}"; then
                    viol=$((viol + 1)); echo "❌ CLAUSE-DIVERGENT (${r_clause[$i]}) compact ${owner} — forbidden literal present: «${r_lit[$i]}»"
                fi
            done
        fi
    done
    if [ "$viol" -gt 0 ]; then
        echo "❌ ${GATE}: ${viol} pinned-literal violation(s) for §${ANCHOR} (pinned literals: ${cpack##*/})"
        return 1
    fi
    echo "✅ CLAUSE-LITERALS-PRESENT §${ANCHOR} — ${#r_lit[@]} pinned literal(s), ${nchecked} check(s), canonical + ${#block_cmp[@]} compact block(s), clauses ${clauses} (pinned phrases only, not equal meaning)"
    return 0
}

# _cpe_compact_excerpts — compact-excerpt check, added 2026-12-08 (structural re-scope of §11.4.305 after its round-5
# review) and rebuilt the same day (second structural round, review findings F6 and F7). Measured root cause of five
# rounds of compact-vs-canonical drift (re-analysis dossier, experiment E1): the compact carrier block was an
# independent paraphrase, so every fix edited two texts by hand and their meaning drifted. The first version of this
# step checked that each excerpt occurs in the canonical block; the round-1 review of the re-scope showed it accepted a
# reordered, dropped, duplicated, cut or out-of-context excerpt, a pointer line, and could be switched off by deleting
# the data-pack row together with the canonical words that named the pack (mutants M1-M10). This version makes the
# compact block a FUNCTION of the canonical block and of the selection rows, and compares byte for byte:
#   * lib/compact_excerpts.awk splits the canonical block into sentences by one fixed rule (stated in the §11.4.305
#     gate paragraph) and rebuilds the expected line
#         **§<anchor> — <canonical heading title>.** <run> […] <run> … <run>
#     where each run is `count` consecutive whole sentences of one canonical paragraph, in canonical order, chosen by
#     the selection rows; runs adjacent in one paragraph must be merged, so «[…]» always marks an omission or a
#     paragraph break; a run with unbalanced «**», backticks or parentheses is refused;
#   * every carrier block must be exactly that line (blank lines may follow it).
# Data pack covenant_compact_excerpt_anchors.tsv, tab-separated, exactly four fields per row:
#     <anchor> <place 1,2,3…> <sentence count> <lead: the first words of the run's first sentence>
# Static floor: an anchor in _CPE_EXCERPT_FLOOR must have selection rows; the floor lives here, in the engine, so an
# edit to the canonical text cannot switch the check off (M10). Scope: the canon repository only (the --root IS the
# repository this engine lives in); elsewhere a NOT-APPLICABLE line and no verdict.
# Returns 0 every carrier block equals the rebuilt line, or the anchor has no rows and is not in the floor (prints
# nothing then) · 1 a carrier block differs, the selection is invalid, or the floor is broken · 2 BLIND (unreadable or
# malformed pack, canonical block absent or duplicated, or the control needles failed).
# Honest boundary (§11.4.6): the check proves the compact block is exactly the selected whole sentences in canonical
# order. Whether the selection represents the anchor fairly stays review territory (§11.4.227(C)); the canonical block
# stays the authority. Tests: ../covenant_compact_excerpts_mutation_test.sh.
_CPE_EXCERPT_FLOOR=" 11.4.305 "
_cpe_compact_excerpts() {
    local xpack="${_cpe_lib_dir}/../covenant_compact_excerpt_anchors.tsv" xawk="${_cpe_lib_dir}/compact_excerpts.awk"
    local engine_repo root_p
    engine_repo="$(cd "${_cpe_lib_dir}/../../.." 2>/dev/null && pwd -P)" || engine_repo=""
    root_p="$(cd "$root" 2>/dev/null && pwd -P)" || root_p=""
    if [ -z "$engine_repo" ] || [ -z "$root_p" ]; then
        echo "${GATE}: BLIND — compact excerpts could not resolve the engine repository or the root" >&2
        return 2
    fi
    local in_floor=0
    case "$_CPE_EXCERPT_FLOOR" in *" ${ANCHOR} "*) in_floor=1 ;; esac
    local nrows=0 sel="" tab=$'\t' line ln=0 tabs f1 f2 f3 f4 rest
    if [ -e "$xpack" ]; then
        if [ ! -r "$xpack" ]; then echo "${GATE}: BLIND — compact-excerpt data pack not readable: $xpack" >&2; return 2; fi
        while IFS= read -r line || [ -n "$line" ]; do
            ln=$((ln + 1))
            case "$line" in ''|'#'*) continue ;; esac
            tabs="${line//[!$tab]/}"
            f1="${line%%"$tab"*}"; rest="${line#*"$tab"}"
            f2="${rest%%"$tab"*}"; rest="${rest#*"$tab"}"
            f3="${rest%%"$tab"*}"; f4="${rest#*"$tab"}"
            if [ "${#tabs}" -ne 3 ] || ! [[ "$f1" =~ ^11\.4\.[0-9]+$ ]] || ! [[ "$f2" =~ ^[1-9][0-9]*$ ]] \
               || ! [[ "$f3" =~ ^[1-9][0-9]*$ ]] || [ -z "$f4" ]; then
                echo "${GATE}: BLIND — ${xpack}:${ln}: malformed row (expected <anchor> TAB <place> TAB <count> TAB <lead>)" >&2
                return 2
            fi
            if [ "$f1" = "$ANCHOR" ]; then nrows=$((nrows + 1)); sel+="${f2}${tab}${f3}${tab}${f4}"$'\n'; fi
        done < "$xpack"
    elif [ "$in_floor" -eq 1 ]; then
        echo "${GATE}: BLIND — compact-excerpt data pack absent: $xpack (§${ANCHOR} is in the engine's excerpt floor)" >&2
        return 2
    fi
    if [ "$root_p" != "$engine_repo" ]; then
        [ "$nrows" -gt 0 ] || [ "$in_floor" -eq 1 ] && echo "⏭ COMPACT-EXCERPTS-NOT-APPLICABLE §${ANCHOR} — ${root} is not the canon repository (${engine_repo}); the excerpt check governs the canon's own carriers"
        return 0
    fi
    if [ "$nrows" -eq 0 ]; then
        if [ "$in_floor" -eq 1 ]; then
            echo "❌ COMPACT-EXCERPT-ROWS-MISSING §${ANCHOR} — the anchor is in the engine's excerpt floor, but covenant_compact_excerpt_anchors.tsv has no selection row for it"
            return 1
        fi
        return 0
    fi
    if [ ! -r "$xawk" ]; then echo "${GATE}: BLIND — compact-excerpt program not readable: $xawk" >&2; return 2; fi
    local canon="${engine_repo}/Constitution.md" ccount cstart cnext cend ctext
    [ -r "$canon" ] || { echo "${GATE}: BLIND — canonical file not readable for the excerpt check: ${canon}" >&2; return 2; }
    ccount="$(grep -cE "$BLOCK_RE" "$canon" || true)"
    if [ "${ccount:-0}" -ne 1 ]; then
        echo "${GATE}: BLIND — canonical ${ANCHOR} block-starts in Constitution.md: ${ccount:-0} (exactly one needed for the excerpt check)" >&2
        return 2
    fi
    cstart="$(grep -nE "$BLOCK_RE" "$canon" | head -1 | cut -d: -f1)"
    cnext="$(awk -v s="$cstart" 'NR>s && /'"${GENERIC_BLOCK_RE}"'/{print NR; exit}' "$canon")"
    if [ -n "$cnext" ]; then cend=$((cnext - 1)); else cend="$(wc -l < "$canon")"; fi
    ctext="$(sed -n "${cstart},${cend}p" "$canon")"
    # Rebuild the expected line. An invalid selection is a FAIL (the selection is reviewed data), not BLIND.
    local expected vline
    expected="$(LC_ALL=C awk -v mode=print -v anchor="$ANCHOR" -f "$xawk" <(printf '%s\n' "$ctext") <(printf '%s' "$sel") 2>/dev/null)"
    case "$expected" in
        "**§${ANCHOR} — "*".** "?*) ;;
        *"RESULT FAIL"*)
            while IFS= read -r vline; do
                case "$vline" in "VIOL "*) echo "❌ COMPACT-SELECTION-INVALID §${ANCHOR} — ${vline#VIOL }" ;; esac
            done <<< "$expected"
            echo "❌ ${GATE}: the compact-excerpt selection for §${ANCHOR} is invalid; fix covenant_compact_excerpt_anchors.tsv"
            return 1 ;;
        *) echo "${GATE}: BLIND — the compact-excerpt program produced no line for §${ANCHOR}" >&2; return 2 ;;
    esac
    # Control needles (§11.4.201(7)(b), §11.4.273): the comparison must accept the rebuilt line itself and must refuse a
    # line that differs from it in one byte; otherwise a verdict could come from a blind instrument.
    local pos neg
    pos="$(LC_ALL=C awk -v mode=check -v anchor="$ANCHOR" -f "$xawk" <(printf '%s\n' "$ctext") <(printf '%s' "$sel") <(printf '%s\n' "$expected") 2>/dev/null | tail -1)"
    neg="$(LC_ALL=C awk -v mode=check -v anchor="$ANCHOR" -f "$xawk" <(printf '%s\n' "$ctext") <(printf '%s' "$sel") <(printf '%s\n' "${expected}x") 2>/dev/null | tail -1)"
    if [ "$pos" != "RESULT OK ${nrows}" ] || [ "${neg%% *}" != "RESULT" ] || [ "${neg#RESULT }" = "OK ${nrows}" ]; then
        echo "${GATE}: BLIND — compact-excerpt control needles failed (accept «${pos}», refuse «${neg}»)" >&2
        return 2
    fi
    local raw j=0 owner first after out res viol=0
    for raw in ${block_raw[@]+"${block_raw[@]}"}; do
        owner="${hash_owners[$j]}"; j=$((j + 1))
        IFS= read -r first <<< "$raw" || true
        after="${raw#"$first"}"
        if [ -n "${after//[[:space:]]/}" ]; then
            viol=$((viol + 1)); echo "❌ COMPACT-NOT-SELECTION §${ANCHOR} ${owner} — the block has text after its first line; only the excerpt line is allowed"
            continue
        fi
        out="$(LC_ALL=C awk -v mode=check -v anchor="$ANCHOR" -f "$xawk" <(printf '%s\n' "$ctext") <(printf '%s' "$sel") <(printf '%s\n' "$first") 2>/dev/null)"
        res="$(printf '%s\n' "$out" | tail -1)"
        case "$res" in
            "RESULT OK "*) ;;
            "RESULT FAIL "*)
                viol=$((viol + 1))
                while IFS= read -r vline; do
                    case "$vline" in "VIOL "*) echo "❌ COMPACT-NOT-SELECTION §${ANCHOR} ${owner} — ${vline#VIOL }" ;; esac
                done <<< "$out" ;;
            *) echo "${GATE}: BLIND — the compact-excerpt program gave no verdict for ${owner}" >&2; return 2 ;;
        esac
    done
    if [ "$viol" -gt 0 ]; then
        echo "❌ ${GATE}: ${viol} carrier block(s) differ from the compact line rebuilt from the selection for §${ANCHOR}"
        return 1
    fi
    echo "✅ COMPACT-EXCERPTS-MATCH-SELECTION §${ANCHOR} — ${#block_raw[@]} carrier block(s) equal the line rebuilt from ${nrows} selected run(s) of whole canonical sentences (selection fairness is review territory, §11.4.227(C))"
    return 0
}

# _cpe_reviewed_digests — reviewed-digest lock, added 2026-12-08 (round 5 of the independent review of §11.4.305).
# Rounds 2, 3 and 4 of that review each found compact or canonical text, and the §11.4.288 amendment note, changed in
# MEANING while every gate stayed green: lockstep compares carriers with each other, and the pinned literals of
# covenant_clause_assertions.tsv guard only the sentences that carry a pinned phrase (round 4: ten reviewer mutations
# NM1-NM10 survived). Adding more pins was the fix of two rounds and missed the class each time (§11.4.250), so this
# step replaces "guard some phrases" with "guard the whole body": the data pack covenant_reviewed_digests.tsv records
# the sha256 of every LOCKED BODY of an anchor, and any change to a locked body FAILs the anchor's propagation gate
# until a new digest is recorded after a new independent review (§11.4.142, §11.4.209). The pinned literals stay as a
# second layer that names WHICH clause changed.
# Locked bodies (field 2 of the pack, closed set):
#   canonical-block  the anchor's block in Constitution.md (block-start through the line before the next block-start)
#   compact-block    the anchor's block in every carrier the main check compared (CLAUDE.md, AGENTS.md, ...)
#   note             one line, in Constitution.md AND in every carrier that holds the anchor's block, whose text
#                    starts with the literal of field 3 (used for amendment notes that live in another anchor's block)
# Format (tab-separated, exactly five fields): <anchor> <body> <locator: '-' for the two block kinds, the line's
# leading literal for note> <sha256: 64 lower-case hex> <review>. The review field starts with its recorder role:
#   producer: <free text>                                   a lock recorded by the producer of the text, never a review;
#   independent-review: <review-file> <sha256>[ <free text>] the review file is a repository-relative path of a TRACKED
#       file whose sha256 is the second word and which holds the whole line
#       REVIEWED-DIGEST <anchor> <body> <digest> GO
#       for this row (second structural round 2026-12-08, review finding F5 / mutants M9b, M9c: a bare label was
#       accepted, so a producer could defeat CPE_REQUIRE_INDEPENDENT_DIGESTS=1 by typing it). A missing, untracked or
#       changed review file, or one without the GO line, makes the gate BLIND: the label alone proves nothing. The file
#       binds the label to a file a reviewer wrote, not to a verified identity (§11.4.240(F): instance tier at best).
# Static floor: an anchor in _CPE_DIGEST_FLOOR keeps at least one canonical-block row and one compact-block row in the
# canon repository, whatever its canonical text says (mutant M10 of the same review switched a text-dependent floor
# off by editing the text it guarded); an anchor whose canonical block names the pack is held to the same floor.
# Scope: only the canon repository itself (the --root IS the repository this engine lives in). A consumer vendoring
# the canon, or any other tree, gets a NOT-APPLICABLE line and no verdict from this step: its carriers are its own,
# and the clause assertions still compare them with the canon.
# Returns 0 every locked body matches, or no row for this anchor (prints nothing then) · 1 a locked body differs, is
# missing or is duplicated · 2 BLIND (pack absent in the canon repository, unreadable or malformed pack, a malformed
# row of ANY anchor, a duplicated row, the canonical block absent or duplicated, or the hash self-test failed).
# Honest boundary (§11.4.6): the lock proves a locked body is byte-for-byte the text that was recorded; whether that
# text is RIGHT is the review's job, and the review field says what kind of record it is. Tests:
# ../covenant_reviewed_digests_mutation_test.sh.
_CPE_DIGEST_FLOOR=" 11.4.305 "
_cpe_reviewed_digests() {
    local dpack="${_cpe_lib_dir}/../covenant_reviewed_digests.tsv"
    local engine_repo root_p
    engine_repo="$(cd "${_cpe_lib_dir}/../../.." 2>/dev/null && pwd -P)" || engine_repo=""
    root_p="$(cd "$root" 2>/dev/null && pwd -P)" || root_p=""
    if [ -z "$engine_repo" ] || [ -z "$root_p" ]; then
        echo "${GATE}: BLIND — reviewed digests could not resolve the engine repository or the root" >&2
        return 2
    fi
    if [ ! -e "$dpack" ]; then
        # Absent pack: fail closed in the canon repository (a deleted lock must never read as "no lock"); elsewhere
        # (a test sandbox holding only the engine, a consumer root) there is nothing this step governs.
        if [ "$root_p" = "$engine_repo" ] && [ -f "$engine_repo/Constitution.md" ]; then
            echo "${GATE}: BLIND — reviewed-digest data pack missing in the canon repository: $dpack" >&2
            return 2
        fi
        return 0
    fi
    if [ ! -r "$dpack" ]; then
        echo "${GATE}: BLIND — reviewed-digest data pack not readable: $dpack" >&2
        return 2
    fi
    local tab=$'\t' line ln=0 tabs f1 f2 f3 f4 f5 rest seen=$'\n' irp irs
    local -a d_body=() d_loc=() d_sha=() d_rev=() d_irp=() d_irs=()
    while IFS= read -r line || [ -n "$line" ]; do
        ln=$((ln + 1))
        case "$line" in ''|'#'*) continue ;; esac
        tabs="${line//[!$tab]/}"
        if [ "${#tabs}" -ne 4 ]; then
            echo "${GATE}: BLIND — ${dpack}:${ln}: expected exactly five tab-separated fields, found $(( ${#tabs} + 1 ))" >&2
            return 2
        fi
        f1="${line%%"$tab"*}"; rest="${line#*"$tab"}"
        f2="${rest%%"$tab"*}"; rest="${rest#*"$tab"}"
        f3="${rest%%"$tab"*}"; rest="${rest#*"$tab"}"
        f4="${rest%%"$tab"*}"; f5="${rest#*"$tab"}"
        if ! [[ "$f1" =~ ^11\.4\.[0-9]+$ ]] || ! [[ "$f4" =~ ^[0-9a-f]{64}$ ]] || [ -z "$f5" ]; then
            echo "${GATE}: BLIND — ${dpack}:${ln}: malformed row (anchor '${f1}', sha256 not 64 lower-case hex, or empty review field)" >&2
            return 2
        fi
        irp="-"; irs="-"
        case "$f5" in
            "producer: "?*) ;;
            "independent-review: "*)
                if [[ "${f5#independent-review: }" =~ ^([^[:space:]]+)\ ([0-9a-f]{64})($|\ ) ]]; then
                    irp="${BASH_REMATCH[1]}"; irs="${BASH_REMATCH[2]}"
                else
                    echo "${GATE}: BLIND — ${dpack}:${ln}: an independent-review: field must name <review-file> <sha256> (a bare label proves nothing)" >&2
                    return 2
                fi ;;
            *)
                echo "${GATE}: BLIND — ${dpack}:${ln}: the review field must start with a recorder role from the closed set {producer: | independent-review: } followed by text" >&2
                return 2 ;;
        esac
        case "$f2" in
            canonical-block|compact-block)
                if [ "$f3" != "-" ]; then echo "${GATE}: BLIND — ${dpack}:${ln}: locator of a ${f2} row must be '-'" >&2; return 2; fi ;;
            note)
                if [ -z "$f3" ] || [ "$f3" = "-" ]; then echo "${GATE}: BLIND — ${dpack}:${ln}: a note row needs the note's leading literal" >&2; return 2; fi ;;
            *)
                echo "${GATE}: BLIND — ${dpack}:${ln}: body '${f2}' is outside the closed set {canonical-block|compact-block|note}" >&2
                return 2 ;;
        esac
        case "$seen" in *$'\n'"${f1}${tab}${f2}${tab}${f3}"$'\n'*)
            echo "${GATE}: BLIND — ${dpack}:${ln}: duplicated row for ${f1} ${f2} (two digests for one body)" >&2
            return 2 ;; esac
        seen="${seen}${f1}${tab}${f2}${tab}${f3}"$'\n'
        [ "$f1" = "$ANCHOR" ] || continue
        d_body+=("$f2"); d_loc+=("$f3"); d_sha+=("$f4"); d_rev+=("$f5"); d_irp+=("$irp"); d_irs+=("$irs")
    done < "$dpack"
    # Row floor (structural re-scope 2026-12-08, round-5 finding R5-6 / mutant TM1; second structural round, mutant
    # M10): in the canon repository, an anchor in the static floor _CPE_DIGEST_FLOOR, or whose canonical block names
    # this data pack, must keep at least one canonical-block row and one compact-block row; deleting every row of the
    # anchor is a FAIL, never "no lock". The static floor does not depend on the text it guards.
    local _fl_c=0 _fl_k=0 _fl_b _fl_canon="${engine_repo}/Constitution.md" _fl_text="" _fl_why=""
    if [ "$root_p" = "$engine_repo" ]; then
        case "$_CPE_DIGEST_FLOOR" in *" ${ANCHOR} "*) _fl_why="§${ANCHOR} is in the engine's static digest floor" ;; esac
        if [ -z "$_fl_why" ] && [ -r "$_fl_canon" ]; then
            _fl_text="$(_CPE_RE="$BLOCK_RE" _CPE_GRE="$GENERIC_BLOCK_RE" awk 'on && $0 ~ ENVIRON["_CPE_GRE"] {exit} $0 ~ ENVIRON["_CPE_RE"] {on=1} on {print}' "$_fl_canon")"
            _cpe_has_literal "$_fl_text" "covenant_reviewed_digests.tsv" && _fl_why="the canonical block names ${dpack##*/}"
        fi
        if [ -n "$_fl_why" ]; then
            for _fl_b in ${d_body[@]+"${d_body[@]}"}; do
                case "$_fl_b" in canonical-block) _fl_c=$((_fl_c + 1)) ;; compact-block) _fl_k=$((_fl_k + 1)) ;; esac
            done
            if [ "$_fl_c" -lt 1 ] || [ "$_fl_k" -lt 1 ]; then
                echo "❌ REVIEWED-DIGESTS-ROWS-MISSING §${ANCHOR} — ${_fl_why}, but the pack holds ${_fl_c} canonical-block and ${_fl_k} compact-block row(s) for it (at least one of each needed)"
                return 1
            fi
        fi
    fi
    [ "${#d_body[@]}" -gt 0 ] || return 0
    if [ "$root_p" != "$engine_repo" ]; then
        echo "⏭ REVIEWED-DIGESTS-NOT-APPLICABLE §${ANCHOR} — ${root} is not the canon repository (${engine_repo}); the lock governs the canon's own text"
        return 0
    fi
    # Control needle (§11.4.201(7)(b)): the hasher must reproduce a known digest before any mismatch is believed.
    if [ "$(printf '%s' abc | _cpe_sha256)" != "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" ]; then
        echo "${GATE}: BLIND — reviewed-digest hash self-test failed" >&2
        return 2
    fi
    local canon="${engine_repo}/Constitution.md" i j t h cnt n_files=0 viol=0 dstart dnext dend dtext loc file rel
    local -a nfiles=("Constitution.md") ; for rel in ${hash_owners[@]+"${hash_owners[@]}"}; do nfiles+=("$rel"); done
    for i in "${!d_body[@]}"; do
        case "${d_body[$i]}" in
            canonical-block)
                cnt="$(grep -cE "$BLOCK_RE" "$canon" 2>/dev/null || true)"
                if [ "${cnt:-0}" -ne 1 ]; then
                    echo "${GATE}: BLIND — canonical ${ANCHOR} block-starts in Constitution.md: ${cnt:-0} (exactly one needed for the digest)" >&2
                    return 2
                fi
                dstart="$(grep -nE "$BLOCK_RE" "$canon" | head -1 | cut -d: -f1)"
                dnext="$(awk -v s="$dstart" 'NR>s && /'"${GENERIC_BLOCK_RE}"'/{print NR; exit}' "$canon")"
                if [ -n "$dnext" ]; then dend=$((dnext - 1)); else dend="$(wc -l < "$canon")"; fi
                dtext="$(sed -n "${dstart},${dend}p" "$canon")"
                h="$(printf '%s' "$dtext" | _cpe_sha256)"; n_files=$((n_files + 1))
                if [ "$h" != "${d_sha[$i]}" ]; then
                    viol=$((viol + 1)); echo "❌ REVIEWED-DIGEST-MISMATCH §${ANCHOR} canonical-block Constitution.md — recorded ${d_sha[$i]}, computed ${h}"
                fi ;;
            compact-block)
                if [ "${#block_cmp[@]}" -eq 0 ]; then
                    viol=$((viol + 1)); echo "❌ REVIEWED-DIGEST-MISMATCH §${ANCHOR} compact-block — no carrier holds the locked block"
                fi
                j=0
                for t in ${block_cmp[@]+"${block_cmp[@]}"}; do
                    h="$(printf '%s' "$t" | _cpe_sha256)"; n_files=$((n_files + 1))
                    if [ "$h" != "${d_sha[$i]}" ]; then
                        viol=$((viol + 1)); echo "❌ REVIEWED-DIGEST-MISMATCH §${ANCHOR} compact-block ${hash_owners[$j]} — recorded ${d_sha[$i]}, computed ${h}"
                    fi
                    j=$((j + 1))
                done ;;
            note)
                loc="${d_loc[$i]}"
                for rel in "${nfiles[@]}"; do
                    file="${root_p}/${rel}"; n_files=$((n_files + 1))
                    cnt="$(_CPE_LOC="$loc" awk 'index($0, ENVIRON["_CPE_LOC"]) == 1 { n++ } END { print n + 0 }' "$file" 2>/dev/null)"
                    if [ "${cnt:-0}" -ne 1 ]; then
                        viol=$((viol + 1)); echo "❌ REVIEWED-DIGEST-MISMATCH §${ANCHOR} note ${rel} — ${cnt:-0} line(s) start with «${loc}» (exactly one locked line needed)"
                        continue
                    fi
                    dtext="$(_CPE_LOC="$loc" awk 'index($0, ENVIRON["_CPE_LOC"]) == 1 { print; exit }' "$file")"
                    h="$(printf '%s' "$dtext" | _cpe_sha256)"
                    if [ "$h" != "${d_sha[$i]}" ]; then
                        viol=$((viol + 1)); echo "❌ REVIEWED-DIGEST-MISMATCH §${ANCHOR} note ${rel} «${loc}» — recorded ${d_sha[$i]}, computed ${h}"
                    fi
                done ;;
        esac
    done
    if [ "$viol" -gt 0 ]; then
        echo "❌ ${GATE}: ${viol} locked-body change(s) for §${ANCHOR}; record a new digest in ${dpack##*/} only after a new independent review (§11.4.142, §11.4.209)"
        return 1
    fi
    # Review artifacts (finding F5): every independent-review row must point at a tracked review file, unchanged since
    # it was recorded, that holds the GO line for this row's digest. Anything less is BLIND: the label is not evidence.
    local nind=0 rp rf rh gl
    for i in "${!d_rev[@]}"; do
        case "${d_rev[$i]}" in "independent-review: "*) ;; *) continue ;; esac
        rp="${d_irp[$i]}"; rf="${engine_repo}/${rp}"
        case "/${rp}/" in *"/../"*|*"/./"*|"//"*)
            echo "${GATE}: BLIND — §${ANCHOR} ${d_body[$i]}: review file «${rp}» must be a plain repository-relative path" >&2; return 2 ;; esac
        if [ ! -f "$rf" ] || [ ! -r "$rf" ]; then
            echo "${GATE}: BLIND — §${ANCHOR} ${d_body[$i]}: the row is labelled independent-review: but its review file «${rp}» does not exist" >&2; return 2
        fi
        if ! _cpe_git -C "$engine_repo" ls-files --error-unmatch -- "$rp" >/dev/null 2>&1; then
            echo "${GATE}: BLIND — §${ANCHOR} ${d_body[$i]}: review file «${rp}» is not tracked in the canon repository (or the tracked-file check is unavailable)" >&2; return 2
        fi
        rh="$(_cpe_sha256 < "$rf")"
        if [ "$rh" != "${d_irs[$i]}" ]; then
            echo "${GATE}: BLIND — §${ANCHOR} ${d_body[$i]}: review file «${rp}» has sha256 ${rh}, the row records ${d_irs[$i]}" >&2; return 2
        fi
        gl="REVIEWED-DIGEST ${ANCHOR} ${d_body[$i]} ${d_sha[$i]} GO"
        if ! grep -Fxq -- "$gl" "$rf"; then
            echo "${GATE}: BLIND — §${ANCHOR} ${d_body[$i]}: review file «${rp}» holds no line «${gl}»" >&2; return 2
        fi
        nind=$((nind + 1))
    done
    # Recorder role (dossier DS-5, §11.4.240): a digest recorded by the producer of the text is a lock, not a review.
    # The success line says which; CPE_REQUIRE_INDEPENDENT_DIGESTS=1 (set by the release step VALIDATE through
    # scripts/release/lib/require_independent_digests.sh; it can only refuse more, never less) refuses any
    # producer-recorded row.
    local nprod=0
    for i in "${!d_rev[@]}"; do case "${d_rev[$i]}" in "producer: "*) nprod=$((nprod + 1)) ;; esac; done
    if [ "$nprod" -gt 0 ]; then
        if [ "${CPE_REQUIRE_INDEPENDENT_DIGESTS:-0}" = 1 ]; then
            echo "❌ REVIEWED-DIGESTS-NOT-INDEPENDENT §${ANCHOR} — ${nprod} of ${#d_body[@]} digest(s) recorded by the producer, not by an independent review (§11.4.240); refused because CPE_REQUIRE_INDEPENDENT_DIGESTS=1"
            return 1
        fi
        echo "✅ REVIEWED-DIGESTS-MATCH-PRODUCER-RECORDED §${ANCHOR} — ${#d_body[@]} locked bod(ies), ${n_files} file check(s); ${nprod} digest(s) recorded by the producer, NOT yet by an independent review; record: ${d_rev[0]}"
        return 0
    fi
    echo "✅ REVIEWED-DIGESTS-MATCH §${ANCHOR} — ${#d_body[@]} locked bod(ies), ${n_files} file check(s); ${nind} digest(s) bound to a tracked review file holding a GO line (instance-tier separation at best, §11.4.240(F)); record: ${d_rev[0]}"
    return 0
}

covenant_propagation_main() {
    local GATE="${1:?covenant_propagation_main: <gate-name> required}"; shift
    local ANCHOR root quiet
    local pack
    cm_gate_env_set pack COVENANT_PROPAGATION_ANCHORS "${_cpe_lib_dir}/../covenant_propagation_anchors.tsv" path

    if [ ! -r "$pack" ]; then
        echo "${GATE}: anchor data pack not found/readable: $pack" >&2
        return 2
    fi
    ANCHOR="$(covenant_propagation_anchor_for "$GATE" || true)"
    if [ -z "${ANCHOR:-}" ]; then
        echo "${GATE}: gate name is not bound to an anchor in the data pack ($pack) — refusing to guess an anchor number from the gate's spelling (§11.4.6)" >&2
        return 2
    fi

    root="${CONSUMER_ROOT:-$(covenant_propagation_default_root)}"
    quiet=""
    while [ $# -gt 0 ]; do
        case "$1" in
            --root)  root="$2"; shift 2 ;;
            --quiet) quiet="1"; shift ;;
            -h|--help) sed -n '1,60p' "$0" | sed 's/^# \{0,1\}//'; return 0 ;;
            *) echo "${GATE}: unknown arg '$1'" >&2; return 2 ;;
        esac
    done

    [ -d "$root" ] || { echo "${GATE}: consumer root not found: $root" >&2; return 2; }
    root="$(cd "$root" && pwd)"

    # Anchor number, ERE-escaped (dots literalised); trailing boundary of
    # [^0-9] or end-of-line prevents a numeric prefix-match.
    local ANCHOR_RE BLOCK_RE
    ANCHOR_RE="$(printf '%s' "$ANCHOR" | sed 's/\./\\./g')"
    BLOCK_RE="^(\\*\\*|### |- )§${ANCHOR_RE}([^0-9]|\$)"

    # ── Control needle (§11.4.201(7)(b)) ─────────────────────────────────────
    local needle_line needle_hit citation_line citation_hit
    needle_line="**§${ANCHOR} — control-needle synthetic block-start.**"
    needle_hit="$(printf '%s\n' "$needle_line" | grep -cE "$BLOCK_RE" || true)"
    if [ "${needle_hit:-0}" -lt 1 ]; then
        echo "${GATE}: BLIND — control needle failed to match the block-start regex for ${ANCHOR}; refusing to trust any zero-match result" >&2
        return 2
    fi
    # Negative-control companion: a MID-BODY citation MUST NOT match.
    citation_line="This composes with §${ANCHOR}(A) as a mid-sentence citation, never a block-start."
    citation_hit="$(printf '%s\n' "$citation_line" | grep -cE "$BLOCK_RE" || true)"
    if [ "${citation_hit:-0}" -ge 1 ]; then
        echo "${GATE}: BLIND — the block-start regex for ${ANCHOR} false-matched a mid-body citation (carrier-vs-block-start discrimination broken)" >&2
        return 2
    fi

    # ── Consumer-owned carrier exclusions (§11.4.35 DATA / §11.4.224(E) fence) ──
    # The engine hardcodes NO project path (§11.4.28 / §11.4.177). A consuming
    # project declares its vendored / generated / fixture trees here. Malformed
    # rows FAIL CLOSED; applied rows are PRINTED (§11.4.135 honest gaps).
    local excl_file="${COVENANT_PROPAGATION_EXCLUSIONS:-${root}/config/covenant_propagation_exclusions.tsv}"
    local -a excl_prune=() excl_report=()
    if [ -r "$excl_file" ]; then
        local _eglob _eclass _ejust _eline=0
        while IFS=$'\t' read -r _eglob _eclass _ejust || [ -n "${_eglob:-}" ]; do
            _eline=$((_eline + 1))
            case "${_eglob:-}" in ''|'#'*) continue ;; esac
            case "${_eclass:-}" in
                vendored-third-party|generated-code|non-shipping-fixtures|filename-collision) ;;
                *)  echo "${GATE}: BLIND — ${excl_file}:${_eline}: class '${_eclass:-<empty>}' is outside the closed set {vendored-third-party|generated-code|non-shipping-fixtures|filename-collision} (§11.4.224(E) + the filename-collision extension)" >&2
                    return 2 ;;
            esac
            if [ -z "${_ejust:-}" ]; then
                echo "${GATE}: BLIND — ${excl_file}:${_eline}: exclusion '${_eglob}' carries no justification (§11.4.224(E) requires one)" >&2
                return 2
            fi
            excl_prune+=( -o -path "$_eglob" )
            excl_report+=( "${_eglob}  [${_eclass}]" )
        done < "$excl_file"
    fi

    # ── Optional pre-computed carrier list (batch-run optimization) ─────────
    # Carrier discovery is ANCHOR-INDEPENDENT: every anchor audits the exact
    # same file set. A batch runner may therefore walk the tree ONCE and hand
    # the result to every gate via COVENANT_PROPAGATION_CARRIERS, avoiding N-1
    # redundant traversals (measured: 6.2 s per traversal over 1.13M dirs).
    #
    # This is an OPTIMIZATION, never a correctness escape. It FAILS CLOSED:
    # an unreadable list, an empty list, or a list naming any path that no
    # longer exists returns 2 (BLIND) rather than auditing a stale set — a
    # silently-wrong carrier set would be exactly the §11.4.201 false-null
    # this engine exists to prevent.
    local carriers=""
    if [ -n "${COVENANT_PROPAGATION_CARRIERS:-}" ]; then
        if [ ! -r "$COVENANT_PROPAGATION_CARRIERS" ]; then
            echo "${GATE}: BLIND — COVENANT_PROPAGATION_CARRIERS set but unreadable: ${COVENANT_PROPAGATION_CARRIERS}" >&2
            return 2
        fi
        carriers="$(cat "$COVENANT_PROPAGATION_CARRIERS")"
        local _cf _cmiss=0
        while IFS= read -r _cf; do
            [ -n "$_cf" ] || continue
            [ -f "$_cf" ] || _cmiss=$((_cmiss + 1))
        done <<< "$carriers"
        local _croot _cout=0
        _croot="$(cd "$root" 2>/dev/null && pwd -P)"
        while IFS= read -r _cf; do
            [ -n "$_cf" ] || continue
            case "$(readlink -f -- "$_cf" 2>/dev/null)" in "$_croot"/*) ;; *) _cout=$((_cout + 1)) ;; esac
        done <<< "$carriers"
        if [ -z "$_croot" ] || [ "$_cout" -gt 0 ]; then
            echo "${GATE}: BLIND — pre-computed carrier list names ${_cout} path(s) outside the audited root ${root}; refusing a list built for another tree" >&2
            return 2
        fi
        if [ "$_cmiss" -gt 0 ]; then
            echo "${GATE}: BLIND — pre-computed carrier list is STALE (${_cmiss} listed path(s) no longer exist); refusing to audit a stale set" >&2
            return 2
        fi
    fi

    # Discover owned governance carriers, excluding non-authored trees.
    # `examples`/`example`/`samples`/`testdata`/`fixtures` are pruned because a tool's SAMPLE
    # governance file is not a carrier: live testing a fresh consumer found four
    # `.specify/extensions/superspec/examples/static-landing-page/CLAUDE.md` files (a third-party
    # extension's template) reported as MISSING anchors. Demanding constitution anchors from a
    # vendor's example is a §11.4.201(1) false-positive refusal — it made setup.sh unable to ever
    # report success for ANY consumer.
    if [ -z "$carriers" ]; then
    # The find exit status is read EXPLICITLY. It used to sit inside `$(find … | sort)`: under the
    # wrappers' `set -euo pipefail` a traversal error (an unreadable directory, a vanished mount)
    # failed the assignment and killed the gate with rc 1 and NO message (review round 5 M4: a
    # no-argument run from a directory whose parent held an unreadable subtree exited 1 silently);
    # without `set -e` the same error would have audited a partial set. Either way the carrier set
    # is incomplete, so the honest verdict is BLIND (rc 2) with the reason (§11.4.201(7)(b)).
    #
    # `*/.claude` is pruned deliberately. Agent worktrees live under .claude/worktrees/
    # as FULL repo copies, and a carrier scan that walks into one finds a stale copy of
    # the governance files that lacks every recently-added anchor. Measured 2026-12-05: a
    # single leftover .claude/worktrees/con690-tests-lint/ turned both the 302 and 304
    # propagation gates RED with four phantom MISSING carriers, while the real carriers
    # were correct. That is a false-positive refusal (§11.4.201(1)) whose cause is a
    # build-side directory, not a governance defect. Worktrees are not governance carriers.
    local _cpe_found="" _cpe_frc=0
    _cpe_found="$(find "$root" \
        \( -path '*/node_modules' -o -path '*/.git' -o -path '*/out' \
           -o -path '*/build' -o -path '*/dist' -o -path '*/prebuilts' \
           -o -path '*/external' -o -path '*/vendor' -o -path '*/target' \
           -o -path '*/examples' -o -path '*/example' -o -path '*/samples' \
           -o -path '*/testdata' -o -path '*/fixtures' -o -path '*/.claude' \
           ${excl_prune[@]+"${excl_prune[@]}"} \) -prune \
        -o \( -type f \( -name 'CLAUDE.md' -o -name 'AGENTS.md' \
           -o -name 'QWEN.md' -o -name 'GEMINI.md' \) -print \) 2>/dev/null)" || _cpe_frc=$?
    if [ "$_cpe_frc" -ne 0 ]; then
        echo "${GATE}: BLIND — carrier discovery under $root did not complete (find exit ${_cpe_frc}: an unreadable directory, a vanished mount or a permission failure somewhere below the root); refusing to audit a partial carrier set (§11.4.201(7)(b)). Pass --root <consumer-root> (the default root is \$CONSUMER_ROOT or the repository root)." >&2
        return 2
    fi
    carriers="$(printf '%s\n' "$_cpe_found" | sort)"
    fi

    # carrier_body (WP5a, plan section 2.6): a discovered carrier whose directory declares carrier
    # forms (config/carrier_forms.tsv, or a carriers/full directory without one) is audited at the
    # file that holds its FULL text, wherever that directory is (the audited root, or a hub nested
    # in a consumer root). A carrier declared `full` is its own full text and is left as it is
    # (messages and digests unchanged). Fail closed (§11.4.201): if the declaration exists and
    # carrier_body.sh is missing, or carrier_body returns an error, the audit is BLIND with the
    # reason; the thin or root file is never kept (a thin file with one block-start per anchor
    # would pass an audit of text it does not contain).
    local _cpe_n _cpe_d _cpe_b _cpe_mapped="" _cpe_cbl="${_cpe_lib_dir:-$(dirname "${BASH_SOURCE[0]}")}/carrier_body.sh" _cpe_cb_sourced=0 _cpe_cberr
    while IFS= read -r _cpe_n; do
        [ -n "$_cpe_n" ] || continue
        case "${_cpe_n##*/}" in
            CLAUDE.md|AGENTS.md|GEMINI.md|QWEN.md)
                _cpe_d="${_cpe_n%/*}"
                if [ -e "$_cpe_d/config/carrier_forms.tsv" ] || [ -d "$_cpe_d/carriers/full" ]; then
                    if [ "$_cpe_cb_sourced" = 0 ]; then
                        if [ ! -r "$_cpe_cbl" ]; then
                            echo "${GATE}: BLIND — ${_cpe_d} declares carrier forms but ${_cpe_cbl} is missing: a carrier cannot be read at its full text (§11.4.201); refusing to audit the thin or root file" >&2
                            return 2
                        fi
                        . "$_cpe_cbl"; _cpe_cb_sourced=1
                    fi
                    if ! _cpe_b="$(carrier_body "$_cpe_d" "${_cpe_n##*/}" 2>&1)"; then
                        _cpe_cberr="$_cpe_b"
                        echo "${GATE}: BLIND — carrier_body failed for ${_cpe_n}: ${_cpe_cberr}; refusing to audit the thin or root file (§11.4.201)" >&2
                        return 2
                    fi
                    [ -f "$_cpe_b" ] || { echo "${GATE}: BLIND — carrier_body named a missing file for ${_cpe_n}: ${_cpe_b}" >&2; return 2; }
                    _cpe_n="$_cpe_b"
                fi ;;
        esac
        _cpe_mapped="${_cpe_mapped}${_cpe_n}"$'\n'
    done <<< "$carriers"
    carriers="$(printf '%s' "$_cpe_mapped" | sed '/^$/d')"

    # Honest gap enumeration — never a silent narrowing (§11.4.135 / §11.4.6).
    if [ "${#excl_report[@]}" -gt 0 ] && [ "${QUIET:-0}" != "1" ]; then
        echo "${GATE}: consumer exclusions applied (${#excl_report[@]}) from ${excl_file}:"
        local _r
        for _r in "${excl_report[@]}"; do echo "    ⊘ EXCLUDED  ${_r}"; done
    fi

    if [ -z "${carriers//[$' \t\r\n']/}" ]; then
        echo "${GATE}: no governance carriers (CLAUDE/AGENTS/QWEN/GEMINI.md) found under $root" >&2
        return 2
    fi

    # ── CONTROL NEEDLE on carrier discovery (§11.4.201(7)(b)) ───────────────
    # Discovery runs `find ... 2>/dev/null`, so a partial traversal, a mount
    # that vanished, a permission failure, or an over-broad exclusion returns a
    # QUIET SHORT LIST that is indistinguishable from a genuinely small fleet.
    # Every carrier in a short list still "exists", so an existence check
    # cannot catch it — the gate would audit 5 files, find them all PRESENT,
    # and PASS. That is the §11.4.201(6) FALSE-NULL this engine exists to
    # forbid, occurring inside the engine itself.
    #
    # The needle: any governance file sitting DIRECTLY at $root is known to
    # exist on disk, so it MUST appear in the discovered set. If it does not,
    # the instrument is blind and we say so rather than reporting an absence.
    #
    # CORRECTED 2026-08-25 (Stream AS diagnosis / Stream AV fix). An earlier
    # note here asserted that this needle's intermittent firing was "a TRUE
    # POSITIVE, not flakiness" caused by a concurrent write-temp-then-rename on
    # a carrier, and instructed the reader to "re-run once the tree is
    # quiescent". That explanation was WRONG for the observed failures, and the
    # note was itself the §11.4.248 decay vector: it licensed dismissing a real
    # red as "probably flaky, re-run", which is exactly how this defect survived
    # three separate sightings (anchors 240, 266, then 262+263).
    #
    # MEASURED REFUTATION (§11.4.6 — facts, not a re-run):
    #   * ZERO governance carriers were written on the sweep day the needle
    #     fired, so no reader can have observed a partial write;
    #   * the failure reproduces against a completely STATIC carrier list;
    #   * `PIPESTATUS` captured at the moment of firing is
    #     `[printf=141 grep=0]` — grep FOUND the string every single time.
    #
    # PROVEN MECHANISM: the check used to be
    #     printf '%s\n' "$carriers" | grep -qF "${root}/${_needle}"
    # `grep -q` exits on its FIRST match and closes the read end of the pipe.
    # The root governance files sort to the head of the list, so `printf` is
    # still writing the remaining payload when that happens, its next write()
    # takes SIGPIPE (141), and `pipefail` (in force from the wrapper) promotes
    # 141 to the PIPELINE status even though grep succeeded. A PRESENT carrier
    # was therefore counted MISSING and the engine returned 2 (BLIND) — a
    # §11.4.201(1) FALSE-POSITIVE refusal (FAIL-bluff) manufactured entirely by
    # the instrument. Rate scales with payload: ~0.08 %/check at the current
    # ~10 KB fleet list, and 100 % deterministic at >=200 KB.
    #
    # The fix below removes the PIPELINE, not the check: a pure-bash `case`
    # (no fork, no pipe, so no SIGPIPE is possible) that additionally
    # STRENGTHENS the comparison from substring to WHOLE-LINE. Do NOT "fix"
    # a future firing of this needle by weakening it, and do NOT reintroduce
    # a `... | grep -q ...` pipeline here — `pipefail` is load-bearing
    # elsewhere in this engine and must not be relaxed to compensate.
    # Guard: the reference consumer's regression_guard/
    #        guard_find_av01_needle_sigpipe_pipefail_red.sh (>=200 KB fixture).
    local _needle _needle_found=0 _needle_total=0 _needle_missing=""
    # Literal newline sentinel: lets the whole-line match below be written
    # without $'...' (keeps this file parseable by a POSIX sh, §11.4.67).
    local _cpe_nl='
'
    for _needle in CLAUDE.md AGENTS.md QWEN.md GEMINI.md; do
        [ -f "${root}/${_needle}" ] || continue
        _needle_total=$((_needle_total + 1))
        # NO PIPELINE (see the CORRECTED note above): pure-bash whole-line
        # membership test. Quoted expansions inside a `case` pattern are
        # LITERAL, so glob metacharacters in a path cannot be interpreted.
        # WP5a: a thin root carrier is audited at its declared full-text path, so that path
        # (from carrier_body) counts as the discovery of the root file.
        local _cpe_alt="${root}/${_needle}"
        if declare -F carrier_body >/dev/null 2>&1; then
            _cpe_alt="$(carrier_body "$root" "$_needle" 2>/dev/null)" || _cpe_alt="${root}/__CARRIER_BODY_ERROR__/${_needle}"
        fi
        if case "${_cpe_nl}${carriers}${_cpe_nl}" in
               *"${_cpe_nl}${root}/${_needle}${_cpe_nl}"*) true ;;
               *"${_cpe_nl}${_cpe_alt}${_cpe_nl}"*) true ;;
               *) false ;;
           esac; then
            _needle_found=$((_needle_found + 1))
        else
            _needle_missing="${_needle_missing} ${_needle}"
        fi
    done
    if [ "$_needle_total" -gt 0 ] && [ "$_needle_found" -lt "$_needle_total" ]; then
        echo "${GATE}: BLIND — carrier-discovery control needle FAILED: $(( _needle_total - _needle_found )) of ${_needle_total} root governance files present on disk were NOT returned by discovery (missing:${_needle_missing}; found ${_needle_found}). The carrier set is incomplete; refusing to report an absence from a blind instrument (§11.4.201(7)(b))." >&2
        return 2
    fi

    # Generic (any-anchor-number) block-start regex — used ONLY to find the END
    # boundary of THIS anchor's block.
    # r4 2026-10-14: a block ALSO ends at the next H2 section heading (`^## `) -- a project-specific
    # section appended after an anchor block in a consumer mirror is NOT part of the anchor (measured: root
    # AGENTS/GEMINI/QWEN 11.4.267 block swallowed a 75-line `## MANDATORY ISSUES_01 ...` section the
    # constitution mirrors do not carry -> false DIVERGENT, §11.4.201(1)).
    local GENERIC_BLOCK_RE='^(\*\*|### |- )§11\.4\.[0-9]|^## '

    local pass=0 fail=0 skip=0 f rel count start_line next_line end_line block_text h
    local -a hashes=()
    local -a hash_owners=()
    local -a block_cmp=()   # the text each carrier block is compared by (clause assertions read it)
    local -a block_raw=()   # the carrier's own block text, before any compact-index substitution (excerpt check reads it)

    while IFS= read -r f; do
        [ -n "$f" ] || continue
        rel="${f#"$root"/}"
        count="$(grep -cE "$BLOCK_RE" "$f" || true)"
        count="${count:-0}"
        if [ "$count" -eq 0 ]; then
            if is_pointer_carrier "$f" 2>/dev/null; then
                skip=$((skip + 1))
                echo "⏭ POINTER-INHERITANCE-SKIP ${rel}  — §11.4.35 pointer consumer (engine-rules-only mirror; zero ${ANCHOR} blocks expected, not a violation)"
            else
                fail=$((fail + 1))
                echo "❌ MISSING     ${rel}  — zero ${ANCHOR} block-starts (bare-literal citations elsewhere do not count, §11.4.201(7)(a))"
            fi
        elif [ "$count" -gt 1 ]; then
            fail=$((fail + 1))
            echo "❌ DUPLICATED  ${rel}  — ${count} ${ANCHOR} block-starts (F7-class duplication, §11.4.227(B))"
        else
            start_line="$(grep -nE "$BLOCK_RE" "$f" | head -1 | cut -d: -f1)"
            next_line="$(awk -v s="$start_line" 'NR>s && /'"${GENERIC_BLOCK_RE}"'/{print NR; exit}' "$f")"
            if [ -n "$next_line" ]; then
                end_line=$((next_line - 1))
            else
                end_line="$(wc -l < "$f")"
            fi
            block_text="$(sed -n "${start_line},${end_line}p" "$f")"
            h="$(printf '%s' "$block_text" | _cpe_sha256)"
            # r4 2026-10-14 COMPACT-INDEX EQUIVALENCE (§11.4.141 compaction vs §11.4.227(B) lockstep). A carrier whose
            # block is a one-line compact index entry `- §11.4.N ... [full → <path>]` STANDS IN for the full block IFF
            # <path> (repo-relative, no `..`) exists, holds exactly ONE block for this anchor, and that block's
            # normalised hash (trailing blank lines / `---` separators stripped) is what is compared. A missing,
            # absent-block, duplicated-block or divergent target keeps the compact hash => DIVERGENT (fail closed).
            # The target may NOT be a carrier itself (basename CLAUDE.md / AGENTS.md / QWEN.md / GEMINI.md): pointing
            # at a sibling carrier would compare that carrier's block with itself (a lockstep tautology).
            # HONEST BOUNDARY (§11.4.6), round-2 review F11 of the 2026-10-14 pre-build remedy batch:
            #  (a) the compact line's OWN text (title, summary, refs) is replaced, not compared -- a compact summary
            #      that drifts from its full block is not detected by this gate;
            #  (b) trailing `---` / blank lines are stripped from the TARGET block only (the full index document
            #      separates blocks with `---`; carriers do not), so a carrier whose full block itself ends in a
            #      `---` line does not hash equal to a compact entry for the same text;
            #  (c) a target reached through a symlink, or a non-carrier copy of a carrier, is not detected as a
            #      carrier by the basename rule.
            # Tests: fixtures 9-18 of lib/covenant_propagation_mutation_engine.sh, and the engine mutants of
            # covenant_propagation_engine_compact_mutation_test.sh.
            local _cpe_first _cpe_ptr _cpe_t _cpe_tcount _cpe_ts _cpe_tn _cpe_te _cpe_tt _cpe_cmp
            _cpe_cmp="$block_text"
            IFS= read -r _cpe_first <<< "$block_text" || true
            if [[ "$_cpe_first" =~ ^-\ §11\.4\.[0-9.]+.*\[full\ →\ ([^]#]+) ]]; then
                _cpe_ptr="${BASH_REMATCH[1]}"
                case "$_cpe_ptr" in /*|*..*) _cpe_ptr="" ;; esac
                case "${_cpe_ptr##*/}" in CLAUDE.md|AGENTS.md|QWEN.md|GEMINI.md) _cpe_ptr="" ;; esac
                _cpe_t="${root}/${_cpe_ptr}"
                if [ -n "$_cpe_ptr" ] && [ -f "$_cpe_t" ]; then
                    _cpe_tcount="$(grep -cE "$BLOCK_RE" "$_cpe_t" || true)"
                    if [ "${_cpe_tcount:-0}" -eq 1 ]; then
                        _cpe_ts="$(grep -nE "$BLOCK_RE" "$_cpe_t" | head -1 | cut -d: -f1)"
                        _cpe_tn="$(awk -v s="$_cpe_ts" 'NR>s && /'"${GENERIC_BLOCK_RE}"'/{print NR; exit}' "$_cpe_t")"
                        if [ -n "$_cpe_tn" ]; then _cpe_te=$((_cpe_tn - 1)); else _cpe_te="$(wc -l < "$_cpe_t")"; fi
                        _cpe_tt="$(sed -n "${_cpe_ts},${_cpe_te}p" "$_cpe_t")"
                        while :; do
                            case "$_cpe_tt" in
                                *"${_cpe_nl}---") _cpe_tt="${_cpe_tt%"${_cpe_nl}---"}" ;;
                                *"${_cpe_nl}")    _cpe_tt="${_cpe_tt%"${_cpe_nl}"}" ;;
                                *) break ;;
                            esac
                        done
                        # The compact line is replaced by the verified full target; any mirror-resident TRAILER
                        # (paragraphs after the compact line, up to the next anchor/H2) is compared EXACTLY as-is.
                        _cpe_cmp="${_cpe_tt}${block_text#"$_cpe_first"}"
                        h="$(printf '%s' "${_cpe_tt}${block_text#"$_cpe_first"}" | _cpe_sha256)"
                        [ -n "$quiet" ] || echo "↪ COMPACT-INDEX ${rel} -> ${_cpe_ptr}: compared via the pointed-to full block"
                    fi
                fi
            fi
            hashes+=("$h")
            block_cmp+=("$_cpe_cmp")
            block_raw+=("$block_text")
            hash_owners+=("$rel")
            pass=$((pass + 1))
            [ -n "$quiet" ] || echo "✅ PRESENT     ${rel}  — exactly one ${ANCHOR} block (lines ${start_line}-${end_line})"
        fi
    done <<< "$carriers"

    local lockstep_fail=0 first_hash first_owner idx
    if [ "${#hashes[@]}" -gt 1 ]; then
        first_hash="${hashes[0]}"
        first_owner="${hash_owners[0]}"
        idx=0
        for h in "${hashes[@]}"; do
            if [ "$h" != "$first_hash" ]; then
                lockstep_fail=$((lockstep_fail + 1))
                echo "❌ DIVERGENT   ${hash_owners[$idx]}  — ${ANCHOR} block differs from ${first_owner} (§11.4.157 lockstep violation)"
            fi
            idx=$((idx + 1))
        done
    fi

    echo "----------------------------------------------------------------------"
    echo "${GATE}: ${pass} single-block-PRESENT, ${skip} POINTER-INHERITANCE-SKIP, ${fail} MISSING/DUPLICATED, ${lockstep_fail} DIVERGENT (anchor ${ANCHOR}) under ${root}"
    # Compact-vs-canonical clause assertions (data pack covenant_clause_assertions.tsv). An anchor with no row there
    # is unaffected: the step prints nothing and returns 0. See _cpe_clause_assertions above.
    local _cpe_clause_rc=0; _cpe_clause_assertions || _cpe_clause_rc=$?
    # Reviewed-digest lock (data pack covenant_reviewed_digests.tsv); see _cpe_reviewed_digests above.
    local _cpe_digest_rc=0; _cpe_reviewed_digests || _cpe_digest_rc=$?
    # Compact-excerpt check (data pack covenant_compact_excerpt_anchors.tsv); see _cpe_compact_excerpts above.
    local _cpe_excerpt_rc=0; _cpe_compact_excerpts || _cpe_excerpt_rc=$?
    if [ "$fail" -gt 0 ] || [ "$lockstep_fail" -gt 0 ] || [ "$_cpe_clause_rc" -eq 1 ] || [ "$_cpe_digest_rc" -eq 1 ] || [ "$_cpe_excerpt_rc" -eq 1 ]; then
        if [ "$fail" -gt 0 ] || [ "$lockstep_fail" -gt 0 ]; then
            echo "❌ ${GATE}: FAIL — anchor-block integrity violated for §${ANCHOR}"
        elif [ "$_cpe_clause_rc" -eq 1 ]; then
            echo "❌ ${GATE}: FAIL — compact-vs-canonical clause assertions violated for §${ANCHOR} (the blocks themselves are intact)"
        elif [ "$_cpe_excerpt_rc" -eq 1 ]; then
            echo "❌ ${GATE}: FAIL — the compact block of §${ANCHOR} is not the line rebuilt from its selection of whole canonical sentences, or the selection is invalid"
        else
            echo "❌ ${GATE}: FAIL — reviewed-digest lock violated for §${ANCHOR} (a locked body changed after its recorded digest, a block row is missing, or CPE_REQUIRE_INDEPENDENT_DIGESTS=1 found a producer-recorded digest; the line above names which)"
        fi
        return 1
    fi
    if [ "$_cpe_clause_rc" -ne 0 ]; then
        echo "${GATE}: BLIND — the compact-vs-canonical clause assertions could not be evaluated (exit ${_cpe_clause_rc}); refusing to report PASS on an unchecked text (§11.4.201(7)(b))" >&2
        return 2
    fi
    if [ "$_cpe_excerpt_rc" -ne 0 ]; then
        echo "${GATE}: BLIND — the compact-excerpt check could not be evaluated (exit ${_cpe_excerpt_rc}); refusing to report PASS on an unchecked text (§11.4.201(7)(b))" >&2
        return 2
    fi
    if [ "$_cpe_digest_rc" -ne 0 ]; then
        echo "${GATE}: BLIND — the reviewed-digest lock could not be evaluated (exit ${_cpe_digest_rc}); refusing to report PASS on an unchecked text (§11.4.201(7)(b))" >&2
        return 2
    fi
    echo "✅ ${GATE}: PASS — every owned carrier carries exactly one byte-identical §${ANCHOR} block"
    return 0
}
