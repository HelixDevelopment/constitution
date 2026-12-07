#!/usr/bin/env bash
# cm_production_readiness_gauge.sh — CM-PRODUCTION-READINESS-GAUGE gate (§11.4.259).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.259 mandates a top-of-README badge row whose colours come from a CLOSED
# vocabulary (GREEN ok / AMBER attention / RED not ok / GRAY N/A) and whose
# PRODUCTION-READINESS GAUGE is the composite of the rest of that row:
#
#   "PRODUCTION-READINESS GAUGE (composite; GREEN only when every clause and
#    every §11.4.185 blocker clear; BINDING on release)"
#
# This gate makes exactly that sentence mechanical and nothing more:
#   (a) the badge row exists immediately below the H1 (the first non-blank line
#       after the title that carries at least one badge);
#   (b) the readiness badge is present exactly ONCE, its colour is inside the
#       closed vocabulary, and its WORD agrees with its COLOUR
#       (ready↔green, attention↔amber, blocked↔red) — a green badge labelled
#       "blocked", or a "ready" badge painted amber, is a self-contradiction;
#   (c) the readiness colour EQUALS the composite of the row's other
#       participant badges (GRAY is inert; any RED makes it RED; otherwise any
#       AMBER makes it AMBER; otherwise GREEN). A GREEN readiness gauge while a
#       sibling badge is RED or AMBER is the §11.4.259 violation — "GREEN only
#       when every clause is clear" — and is a §11.4 PASS-bluff at the
#       readiness layer.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_production_readiness_gauge.sh [--root DIR]
#
# ── Inputs (the four names are TEST SEAMS — §11.4.201(6)-(8)) ────────────────
#   A read of any of the four can steer the verdict (it selects the file read and
#   how a gauge colour maps to a word), so each is honoured ONLY under
#   HELIX_TEST_MODE=1 via scripts/lib/gate_env_override.sh; with the switch off
#   the defaults below are used and an ambient value is ignored with a note.
#   CM_README_PATH            repo-relative README (default: README.md)
#   CM_READINESS_BADGE_LABEL  the badge label that carries the gauge
#                             (default: Readiness — matched case-insensitively)
#   CM_BADGE_CLOSED_COLORS    closed colour vocabulary, space-separated
#                             (default: "green amber red gray")
#   CM_READINESS_WORDS        the badge WORD per gauge colour, space-separated
#                             as colour=word pairs
#                             (default: "green=ready amber=attention red=blocked")
#
# A badge whose colour token is OUTSIDE the closed vocabulary (a hexadecimal
# brand colour on a static "Ask <service>" badge, for example) is a
# NON-PARTICIPANT: it is reported per badge and never moves the gauge. That
# keeps the check usable out of the box on any project without a second
# configuration file, and it is honest — a colour that is not a status is not a
# status. A readiness badge carrying such a colour is still a FAIL (c): the
# gauge itself MUST speak the closed vocabulary.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : `VERDICT: PASS|FAIL|BLIND` + one line per badge + findings
#   exit   : 0 PASS · 1 FAIL · 2 BLIND (README unreadable / no H1 / empty row)
#            · 64 usage
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None. Read-only.
#
# ── Honest boundary (§11.4.6) ────────────────────────────────────────────────
#   Proves the gauge AGREES with the row it summarises, and that both stay inside
#   the closed vocabulary. It does NOT prove each badge's own claim is true:
#   derivation and freshness are CM-BADGE-MACHINE-DERIVED-SOURCE's and the
#   badge computer's job (§11.4.259(C)), and the release binding is
#   CM-RELEASE-GATE-PER-PRODUCT's (§11.4.298). A row in which every badge is
#   fabricated would be internally consistent and PASS here.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, awk, coreutils
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.259 (mandate) · §11.4.57 / §11.4.212 (README doc contracts) ·
#   §11.4.260 (production readiness) · §11.4.298 (release gate) · §11.4.201(1)
#   (a gate that rejected every row would be a FAIL-bluff: the control-needle
#   cases below) · §1.1 (paired test: cm_production_readiness_gauge_mutation_test.sh)
#   guide: docs/scripts/cm_production_readiness_gauge.md
# Classification: universal (§11.4.17).
set -uo pipefail

GATE="CM-PRODUCTION-READINESS-GAUGE"
ROOT="."
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        -h|--help) sed -n '1,70p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done

blind() { echo "VERDICT: BLIND"; echo "${GATE}: BLIND -- $1"; exit 2; }
[ -d "$ROOT" ] || blind "root not found: $ROOT"

# verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1. Each of the four
# selects WHAT the gauge is read from and how its colour maps to a word, so an ambient value could turn a red gauge into a
# 'ready' PASS; with the switch off the defaults below are used and the ambient value is ignored with a stderr note.
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set README_REL CM_README_PATH README.md value
cm_gate_env_set LABEL CM_READINESS_BADGE_LABEL Readiness value
cm_gate_env_set COLORS CM_BADGE_CLOSED_COLORS 'green amber red gray' value
cm_gate_env_set WORDS CM_READINESS_WORDS 'green=ready amber=attention red=blocked' value
[ -n "$README_REL" ] || blind "CM_README_PATH is empty"
[ -n "$LABEL" ] || blind "CM_READINESS_BADGE_LABEL is empty"
[ -n "$COLORS" ] || blind "CM_BADGE_CLOSED_COLORS is empty"
[ -n "$WORDS" ] || blind "CM_READINESS_WORDS is empty"

readme="$ROOT/$README_REL"
[ -r "$readme" ] || blind "README not readable: $README_REL"

[ -n "$(head -1 "$readme" | sed -n 's/^#\{1,6\} //p')" ] || blind "no H1 title in $README_REL"

# The row: first non-blank line AFTER the H1 that carries at least one badge.
row=$(awk 'BEGIN{h=0}
           /^#{1,6} / { if (!h) { h=1; next } }
           h && NF && /!\[/ { print; exit }' "$readme")
[ -n "$row" ] || blind "no badge row found after the H1 in $README_REL"

# badge_text <url> -> the shields.io text segment (Version-v73.8-green), or ""
badge_text() {
    printf '%s' "$1" | sed -e 's/[?#].*$//' -e 's#/*$##' |
        awk -F/ '{ for (i=1;i<=NF;i++) if ($i=="badge" && i<NF) { print $(i+1); exit } }'
}

findings=0
bad() { echo "${GATE}: FAIL -- $*"; findings=$((findings+1)); }

tmp=$(mktemp) || blind "mktemp failed"
trap 'rm -f "$tmp"' EXIT
printf '%s\n' "$row" | tr ')' '\n' | grep -o '!\[[^]]*\]([^)]*' >"$tmp" || true
[ -s "$tmp" ] || blind "badge row present but no badge could be parsed in $README_REL"

readiness_count=0
readiness_color=""
readiness_word=""
gauge="green"
inert=0
while IFS= read -r b; do
    [ -n "$b" ] || continue
    label=$(printf '%s' "$b" | sed -n 's/^!\[\([^]]*\)\].*/\1/p')
    url=$(printf '%s' "$b" | sed -n 's/^!\[[^]]*\](\(.*\)/\1/p')
    text=$(badge_text "$url")
    [ -n "$text" ] || continue
    color=${text##*-}
    is_closed=0
    for c in $COLORS; do [ "$color" = "$c" ] && is_closed=1; done

    if [ "${label,,}" = "${LABEL,,}" ]; then
        readiness_count=$((readiness_count+1))
        readiness_color="$color"
        rest=${text%-*}
        case "$rest" in
            *-*) readiness_word="${rest##*-}" ;;
            *)   readiness_word="" ;;
        esac
        echo "${GATE}: badge '$label' -> colour='$color' word='${readiness_word:-<none>}' (the gauge)"
        continue
    fi

    if [ "$is_closed" -eq 1 ]; then
        echo "${GATE}: badge '$label' -> colour='$color' (participant)"
        case "$color" in
            red) gauge=red ;;
            amber) [ "$gauge" = red ] || gauge=amber ;;
            green|gray) : ;;
        esac
        [ "$color" = gray ] && inert=$((inert+1))
    else
        echo "${GATE}: badge '$label' -> colour='$color' (NON-PARTICIPANT: outside the closed vocabulary; never moves the gauge)"
    fi
done <"$tmp"

# (b1) exactly one readiness badge.
if [ "$readiness_count" -eq 0 ]; then
    bad "no badge labelled '$LABEL' in the top-of-README row ($README_REL) — the row carries no production-readiness gauge"
elif [ "$readiness_count" -gt 1 ]; then
    bad "$readiness_count badges labelled '$LABEL' — the gauge must be stated exactly once"
fi

if [ "$readiness_count" -eq 1 ]; then
    # (b2) the gauge speaks the closed vocabulary.
    in_closed=0
    for c in $COLORS; do [ "$readiness_color" = "$c" ] && in_closed=1; done
    [ "$in_closed" -eq 1 ] || bad "the '$LABEL' badge colour '$readiness_color' is outside the closed vocabulary ($COLORS)"

    # (b3) word agrees with colour.
    want_word=""
    for pair in $WORDS; do
        [ "${pair%%=*}" = "$readiness_color" ] && want_word="${pair#*=}"
    done
    if [ -z "$want_word" ]; then
        bad "no word mapping for readiness colour '$readiness_color' — CM_READINESS_WORDS covers: $WORDS"
    elif [ "$readiness_word" != "$want_word" ]; then
        bad "the '$LABEL' badge reads '${readiness_word:-<none>}' but its colour '$readiness_color' means '$want_word' (a self-contradicting gauge)"
    fi

    # (c) the gauge equals the composite of the row it summarises.
    if [ "$readiness_color" != "$gauge" ]; then
        bad "the '$LABEL' badge is '$readiness_color' but the row it summarises composes to '$gauge' — §11.4.259: the gauge is GREEN only when every clause is clear"
    fi
fi

echo "-----"
if [ "$findings" -eq 0 ]; then
    echo "VERDICT: PASS"
    echo "${GATE}: PASS — the $LABEL gauge ('${readiness_word:-?}'/'${readiness_color:-?}') agrees with the composite '$gauge' of the badges in the top-of-README row ($README_REL; $inert gray/inert)"
    exit 0
fi
echo "VERDICT: FAIL"
echo "${GATE}: FAIL — $findings finding(s) (§11.4.259)"
exit 1
