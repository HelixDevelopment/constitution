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
        if case "${_cpe_nl}${carriers}${_cpe_nl}" in
               *"${_cpe_nl}${root}/${_needle}${_cpe_nl}"*) true ;;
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
            local _cpe_first _cpe_ptr _cpe_t _cpe_tcount _cpe_ts _cpe_tn _cpe_te _cpe_tt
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
                        h="$(printf '%s' "${_cpe_tt}${block_text#"$_cpe_first"}" | _cpe_sha256)"
                        [ -n "$quiet" ] || echo "↪ COMPACT-INDEX ${rel} -> ${_cpe_ptr}: compared via the pointed-to full block"
                    fi
                fi
            fi
            hashes+=("$h")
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
    if [ "$fail" -gt 0 ] || [ "$lockstep_fail" -gt 0 ]; then
        echo "❌ ${GATE}: FAIL — anchor-block integrity violated for §${ANCHOR}"
        return 1
    fi
    echo "✅ ${GATE}: PASS — every owned carrier carries exactly one byte-identical §${ANCHOR} block"
    return 0
}
