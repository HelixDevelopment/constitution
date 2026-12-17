#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_anchor_seam_coverage.sh — CM-ANCHOR-SEAM-COVERAGE gate (v74 / P4).
#
# ── Purpose ─────────────────────────────────────────────────────────────────
# §11.4.227(A) binds every `CM-*` TOKEN that is NAMED in the corpus to be
# implemented or registered as a deferral. An anchor that names NO gate token at
# all is INVISIBLE to that ledger: the corpus then carries a RULE with no seam
# and nothing counts it (the v74 P2 audit found 19 such anchors). This gate
# closes that class at the anchor layer: every anchor in the declared map MUST
# resolve to a seam that really exists, and a mapping that credits a seam which
# does not exist is refused exactly as an unmapped anchor would be.
#
# ── What this gate asserts (closed set, one line each) ──────────────────────
#   ASC-A1  STRUCTURAL: every row's anchor is present as EXACTLY ONE block-start
#           heading in the canonical file (§11.4.227(B)(i)); 0 = absent,
#           >1 = duplicated, both FAIL.
#   ASC-A2  STRUCTURAL: every row's verdict is in the closed set {a,b,c} and no
#           anchor appears twice in the map.
#   ASC-A3  RUNTIME (class a): the cited seam RESOLVES — an implemented,
#           TRACKED, non-mutation `.sh` gate site carrying the token, OR a token
#           already present in the deferral registry, OR a tracked path.
#   ASC-A4  RUNTIME (class b): the token's own gate file exists at the
#           conventional name, is tracked, contains the token literally, AND is
#           paired with its §1.1 mutation test (§11.4.224(A), §1.1).
#   ASC-A5  RUNTIME (class c): the cited OWED-GATE id is present BOTH in the
#           deferral registry's id column AND in the owed-implementations
#           document, i.e. the deferral is real and documented, not typed.
#   ASC-A6  NEEDLE: the instruments are control-needled (§11.4.201(7)(b),
#           §11.4.273) — a known-tracked path must resolve, a fabricated path
#           must not, a known-implemented token must be found, a fabricated
#           token must not. An uncertified instrument is BLIND, never clean.
#
# ── Why "already covered under a different name" is a first-class verdict ───
# The alternative — minting a second gate for a rule that is already enforced —
# is the duplicate the §11.4.227 family forbids, and minting a gate NAME for a
# rule nobody wrote a seam for is the silent debt §11.4.227(A) closes. Class (a)
# records the mapping that was always missing; class (b) records an
# implementation landed with this instrument; class (c) records a deferral that
# is registered AND documented. There is no fourth class and no silent row.
#
# ── Absence discipline (§11.4.201(6), §11.4.273) ───────────────────────────
# A zero scan, an unreadable input, or an un-certified instrument is reported
# BLIND with exit 2 — never a clean pass. "The map is empty" and "every seam
# resolved" must not print the same thing.
#
# Usage : cm_anchor_seam_coverage.sh [--map FILE] [--canon FILE] [--registry FILE]
#                                    [--owed-doc FILE] [--impl-dir DIR]
#                                    [--needle-token TOKEN] [--selftest]
#         cm_anchor_seam_coverage.sh -h | --help
#
# Inputs
#   --map FILE       the anchor→seam map (default <root>/scripts/gates/anchor_seam_coverage.tsv)
#   --canon FILE     the canonical governance file (default <root>/Constitution.md)
#   --registry FILE  the §11.4.227(A) deferral registry (default <root>/scripts/gates/gate_ledger_deferrals.tsv)
#   --owed-doc FILE  the tracked-item registry (default <root>/docs/owed_gate_implementations.md)
#   --impl-dir DIR   the gate-implementation tree (default <root>/scripts)
#   --gates-dir DIR  where class-b rows' gate file + its §1.1 mutation test are
#                    looked for (default <root>/scripts/gates, with <root>/tests/
#                    gates as the fallback pairing location). A directory OUTSIDE
#                    the repository is a TEST SEAM: index-tracked-ness is then
#                    reported WAIVED in the summary line, so a fixture run can
#                    never be mistaken for a real-tree verdict.
#   --needle-token   a token KNOWN to be implemented in --impl-dir; the positive
#                    needle for the token instrument (default: CM-CONTROL-NEEDLE-REQUIRED)
#   --selftest       run the built-in golden-good/golden-bad needle pairs and exit
#
# Outputs
#   one `ANCHOR-SEAM-VERDICT:` line per row (anchor, verdict, PASS|FAIL|BLIND,
#   seam, reason), then one `ANCHOR-SEAM-SUMMARY:` line.
#
# Exit codes
#   0  every row resolved and every needle certified
#   1  at least one row FAILed (the verdict lines name it)
#   2  BLIND — an input is unreadable, the map parsed to zero rows, or a needle
#      did not certify. Never a pass (§11.4.201(6)).
#   64 usage error
#
# Side-effects
#   none — read-only w.r.t. the repository (git ls-files is a read)
#
# Dependencies
#   bash 4+, grep, sed, awk, git
#
# Cross-references
#   §11.4.227(A) (named-gate ledger + ratchet — this is its ANCHOR-layer sibling)
#   §11.4.227(B) (block-start counting) §11.4.201 (guards assert the real
#   condition) §11.4.273 (control needles) §11.4.224(A) (§1.1 pairing)
#   §11.4.197 (completion) §11.4.35 (consumer DATA via flags)
#   scripts/gates/anchor_seam_coverage.tsv (the data this gate validates)
#   docs/mission/v74/P4_silent_debt_anchors.md (the derivation report)
#   docs/scripts/cm_anchor_seam_coverage.md (external guide, §11.4.18)
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../.." && pwd)"

MAP="$ROOT/scripts/gates/anchor_seam_coverage.tsv"
CANON="$ROOT/Constitution.md"
REGISTRY="$ROOT/scripts/gates/gate_ledger_deferrals.tsv"
OWED="$ROOT/docs/owed_gate_implementations.md"
IMPL="$ROOT/scripts"
GATES_DIR="$ROOT/scripts/gates"
NEEDLE_TOKEN="CM-CONTROL-NEEDLE-REQUIRED"
SELFTEST=0

while [ $# -gt 0 ]; do
    case "$1" in
        --map) MAP="${2:-}"; shift 2 ;;
        --canon) CANON="${2:-}"; shift 2 ;;
        --registry) REGISTRY="${2:-}"; shift 2 ;;
        --owed-doc) OWED="${2:-}"; shift 2 ;;
        --impl-dir) IMPL="${2:-}"; shift 2 ;;
        --gates-dir) GATES_DIR="${2:-}"; shift 2 ;;
        --needle-token) NEEDLE_TOKEN="${2:-}"; shift 2 ;;
        --selftest) SELFTEST=1; shift ;;
        -h|--help) sed -n '2,80p' "$0" | sed 's/^# \{0,1\}//'; exit 64 ;;
        *) echo "usage: $(basename "$0") [--map F] [--canon F] [--registry F] [--owed-doc F] [--impl-dir D] [--needle-token T] [--selftest]" >&2; exit 64 ;;
    esac
done

blind() { echo "BLIND: $*" >&2; echo "ANCHOR-SEAM-SUMMARY: rows=0 fail=0 blind=1 verdict=BLIND"; exit 2; }

[ -r "$MAP" ]      || blind "map not readable: $MAP"
[ -r "$CANON" ]    || blind "canonical file not readable: $CANON"
[ -r "$REGISTRY" ] || blind "deferral registry not readable: $REGISTRY"
[ -r "$OWED" ]     || blind "owed-implementations doc not readable: $OWED"
[ -d "$IMPL" ]     || blind "implementation tree not a directory: $IMPL"
[ -d "$GATES_DIR" ] || blind "gates dir not a directory: $GATES_DIR"

# Index-tracked-ness is the rule in the real tree; a gates dir supplied from
# OUTSIDE the repository is a fixture and says so out loud (§11.4.201(6)), so a
# fixture run can never be mistaken for a real-tree verdict.
GATES_REL="${GATES_DIR#"$ROOT"/}"
if [ "$GATES_REL" = "$GATES_DIR" ]; then TRACKING="waived-fixture"; else TRACKING="enforced"; fi
pairing_waived=0
gates_tracked() {  # gates_tracked <file-name> — gate OR its §1.1 sibling
    if [ "$TRACKING" = "waived-fixture" ]; then
        pairing_waived=1
        [ -f "$GATES_DIR/$1" ]
        return $?
    fi
    tracked "scripts/gates/$1" || tracked "tests/gates/$1"
}

# ── instruments ─────────────────────────────────────────────────────────────
tracked() {  # tracked <repo-relative-path> → 0 when the path is in the index
    git -C "${ROOT:?}" ls-files --error-unmatch -- "$1" >/dev/null 2>&1
}

impl_site() {  # impl_site <CM-TOKEN> → prints the tracked non-mutation gate site
    # Structure-not-substring (§11.4.201(7)(a)): a TEST file that happens to name
    # a token is a CARRIER (it asserts on the gate), never the gate; and so is
    # THIS gate's own file, which names tokens in prose to explain them. Both
    # were measured on this corpus 2026-12-05: CM-CODEGRAPH-SINGLE-WRITER
    # resolved first to scripts/codegraph/tests/test_mcp_serve_readonly_argv.sh
    # and then to this very file's explanatory comment — a carrier miscount of
    # exactly the class the §11.4.227(A) ledger exists to prevent, caught by the
    # needles rather than by inspection.
    local tok="$1" f
    while IFS= read -r f; do
        [ -n "$f" ] || continue
        case "$f" in
            "$SELF_DIR/$(basename "${BASH_SOURCE[0]}")") continue ;;
            *_mutation_test.sh) continue ;;
            */tests/*|*/test/*) continue ;;
            */test_*|*/*_test.sh) continue ;;
        esac
        grep -qF -- "$tok" "$f" 2>/dev/null || continue
        if tracked "${f#"$ROOT"/}"; then printf '%s\n' "${f#"$ROOT"/}"; return 0; fi
    done < <(grep -rlF --include='*.sh' -- "$tok" "$IMPL" 2>/dev/null | sort)
    return 1
}

registered_deferral() {  # registered_deferral <gate-name> → prints the OWED id
    awk -F'\t' -v g="$1" '!/^#/ && $1==g {print $2; found=1; exit}' "$REGISTRY"
}

owed_documented() {  # owed_documented <OWED-GATE-NNN>
    grep -qE -- "$1" "$OWED"
}

snake_of() { printf '%s' "$1" | tr 'A-Z' 'a-z' | sed 's/^cm-/cm_/; s/-/_/g'; }

# ── needles (§11.4.201(7)(b), §11.4.273) ────────────────────────────────────
# Each needle exercises the SAME instrument, on the SAME path, with the SAME
# flags as the certified query — a bare-literal needle would certify only the
# layers a bare literal crosses.
needle() {
    local name="$1" want="$2" got="$3"
    if [ "$want" = "$got" ]; then
        echo "needle ok   $name (want=$want got=$got)"
        return 0
    fi
    echo "needle FAIL $name (want=$want got=$got)" >&2
    return 1
}

needle_fail=0
# 1-2: the tracked-path instrument
canon_rel="${CANON#"$ROOT"/}"
tracked "$canon_rel" && tracked_known=yes || tracked_known=no
needle "tracked-positive" yes "$tracked_known" || needle_fail=1
tracked "no-such-path-anchor-seam-needle-$$" && tracked_fab=yes || tracked_fab=no
needle "tracked-negative" no "$tracked_fab" || needle_fail=1
# 3-4: the token-implementation instrument
if impl_site "$NEEDLE_TOKEN" >/dev/null; then tok_known=yes; else tok_known=no; fi
needle "token-positive($NEEDLE_TOKEN)" yes "$tok_known" || needle_fail=1
if impl_site "CM-NEEDLE-FABRICATED-DO-NOT-USE-$$" >/dev/null; then tok_fab=yes; else tok_fab=no; fi
needle "token-negative" no "$tok_fab" || needle_fail=1
# 5: the deferral instrument — a token that this repo DOES register
if [ -n "$(registered_deferral CM-COVERAGE-FLOOR)" ]; then def_known=yes; else def_known=no; fi
needle "deferral-positive" yes "$def_known" || needle_fail=1

if [ "$needle_fail" -ne 0 ]; then
    echo "ANCHOR-SEAM-SUMMARY: rows=0 fail=0 blind=1 verdict=BLIND"
    echo "BLIND: a control needle did not certify — the instrument cannot see, so its zero is not evidence (§11.4.201(7)(b), §11.4.273)" >&2
    exit 2
fi

if [ "$SELFTEST" -eq 1 ]; then
    echo "ANCHOR-SEAM-SELFTEST: PASS — all five needles certified through their real instruments"
    exit 0
fi

# ── row evaluation ──────────────────────────────────────────────────────────
rows=0; a_ct=0; b_ct=0; c_ct=0; fail=0; blindrows=0
declare -A seen=()

while IFS=$'\t' read -r anchor verdict seam note; do
    case "$anchor" in ''|'#'*) continue ;; esac
    rows=$((rows + 1))

    # ASC-A1: exactly one block-start heading in the canonical file.
    if ! printf '%s' "$anchor" | grep -qE '^11\.[0-9]+\.[0-9]+$'; then
        echo "ANCHOR-SEAM-VERDICT: $anchor $verdict FAIL $seam malformed anchor id (expected 11.4.N)"
        fail=$((fail + 1)); continue
    fi
    blocks="$(grep -cE "^### §${anchor//./\\.} —" "$CANON" 2>/dev/null)"
    blocks="${blocks:-0}"
    if [ "$blocks" -ne 1 ]; then
        echo "ANCHOR-SEAM-VERDICT: $anchor $verdict FAIL $seam block-start count=$blocks in $(basename "$CANON") (exactly 1 required, §11.4.227(B)(i))"
        fail=$((fail + 1)); continue
    fi

    # ASC-A2: closed verdict set, one row per anchor.
    case "$verdict" in
        a|b|c) : ;;
        *) echo "ANCHOR-SEAM-VERDICT: $anchor $verdict FAIL $seam verdict outside the closed set {a,b,c}"
           fail=$((fail + 1)); continue ;;
    esac
    if [ -n "${seen[$anchor]:-}" ]; then
        echo "ANCHOR-SEAM-VERDICT: $anchor $verdict FAIL $seam duplicate row (already mapped as ${seen[$anchor]})"
        fail=$((fail + 1)); continue
    fi
    seen[$anchor]="$verdict"

    [ -n "${seam:-}" ] || { echo "ANCHOR-SEAM-VERDICT: $anchor $verdict FAIL (empty) no seam cited"; fail=$((fail + 1)); continue; }
    [ -n "${note:-}" ] || { echo "ANCHOR-SEAM-VERDICT: $anchor $verdict FAIL $seam no evidence note (a verdict without a reason is a label, §11.4.226(2))"; fail=$((fail + 1)); continue; }

    case "$verdict" in
        a)
            a_ct=$((a_ct + 1))
            case "$seam" in
                CM-*)
                    if site="$(impl_site "$seam")"; then
                        echo "ANCHOR-SEAM-VERDICT: $anchor a PASS $seam implemented at $site"
                    elif oid="$(registered_deferral "$seam")" && [ -n "$oid" ]; then
                        echo "ANCHOR-SEAM-VERDICT: $anchor a PASS $seam registered deferral $oid"
                    else
                        echo "ANCHOR-SEAM-VERDICT: $anchor a FAIL $seam cited token is neither implemented in $IMPL nor registered in the deferral registry"
                        fail=$((fail + 1))
                    fi
                    ;;
                */*)
                    if tracked "$seam"; then
                        echo "ANCHOR-SEAM-VERDICT: $anchor a PASS $seam tracked enforcement path"
                    else
                        echo "ANCHOR-SEAM-VERDICT: $anchor a FAIL $seam cited path is not a tracked file"
                        fail=$((fail + 1))
                    fi
                    ;;
                *)
                    echo "ANCHOR-SEAM-VERDICT: $anchor a FAIL $seam class a requires an implemented CM- token, a registered CM- token, or a tracked path"
                    fail=$((fail + 1))
                    ;;
            esac
            ;;
        b)
            b_ct=$((b_ct + 1))
            case "$seam" in
                CM-*) : ;;
                *) echo "ANCHOR-SEAM-VERDICT: $anchor b FAIL $seam class b requires a CM- gate token"
                   fail=$((fail + 1)); continue ;;
            esac
            gate_name="$(snake_of "$seam").sh"
            mut_name="$(snake_of "$seam")_mutation_test.sh"
            if ! gates_tracked "$gate_name"; then
                echo "ANCHOR-SEAM-VERDICT: $anchor b FAIL $seam gate file $gate_name is absent or untracked (an untracked file is not an implementation site)"
                fail=$((fail + 1)); continue
            fi
            if ! grep -qF -- "$seam" "$GATES_DIR/$gate_name" 2>/dev/null; then
                echo "ANCHOR-SEAM-VERDICT: $anchor b FAIL $seam $gate_name does not carry the token (a carrier is not an implementation)"
                fail=$((fail + 1)); continue
            fi
            if ! gates_tracked "$mut_name"; then
                echo "ANCHOR-SEAM-VERDICT: $anchor b FAIL $seam no §1.1 mutation test found as $mut_name beside the gate (or in tests/gates)"
                fail=$((fail + 1)); continue
            fi
            echo "ANCHOR-SEAM-VERDICT: $anchor b PASS $seam implemented at $gate_name (+ $mut_name)"
            ;;
        c)
            c_ct=$((c_ct + 1))
            case "$seam" in
                OWED-GATE-[0-9][0-9][0-9]) : ;;
                *) echo "ANCHOR-SEAM-VERDICT: $anchor c FAIL $seam class c requires an OWED-GATE-NNN id"
                   fail=$((fail + 1)); continue ;;
            esac
            in_reg="$(awk -F'\t' -v id="$seam" '!/^#/ && $2==id {print "yes"; exit}' "$REGISTRY")"
            if [ "$in_reg" != yes ]; then
                echo "ANCHOR-SEAM-VERDICT: $anchor c FAIL $seam id absent from the deferral registry (an undocumented deferral is silent debt)"
                fail=$((fail + 1)); continue
            fi
            if ! owed_documented "$seam"; then
                echo "ANCHOR-SEAM-VERDICT: $anchor c FAIL $seam id absent from $(basename "$OWED") (the deferral has no documented contract)"
                fail=$((fail + 1)); continue
            fi
            echo "ANCHOR-SEAM-VERDICT: $anchor c PASS $seam registered and documented deferral"
            ;;
    esac
done < "$MAP"

if [ "$rows" -eq 0 ]; then
    blind "the map parsed to zero rows — an empty map is not a covered corpus"
fi

echo "ANCHOR-SEAM-SUMMARY: rows=$rows a=$a_ct b=$b_ct c=$c_ct fail=$fail blind=$blindrows tracking=$TRACKING pairing_waived=$pairing_waived verdict=$([ "$fail" -eq 0 ] && echo PASS || echo FAIL)"
[ "$fail" -eq 0 ] && exit 0
exit 1
