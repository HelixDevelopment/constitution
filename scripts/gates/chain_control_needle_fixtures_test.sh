#!/bin/bash
# chain_control_needle_fixtures_test.sh — permanent behavioural suite for the carrier stripper and the
# seam-scope extraction of scripts/gates/lib/chain_control_needle.sh (T324, §11.4.201(6)(7), §11.4.276(C)).
#
# What it proves: the library classifies 43 shell fixtures (40 reviewer fixtures s01-s21/t01-t19 and
# u1-u3) and 13 Go fixtures exactly as a RUNTIME oracle (bash sourcing the seam and calling it) does,
# except two DOCUMENTED boundaries (s07, s16, recorded in MANIFEST.tsv as DOCUMENTED-BOUNDARY), and that
# the count-pass and selection-pass statuses, the API shape and the environment-independence rules hold.
# Fixture files carry the extension .fx so that no repository gate treats them as scripts; Go
# fixtures are copied to a mktemp dir under their *.go name before use (the language is decided by the
# extension).
#
# Usage:  bash scripts/gates/chain_control_needle_fixtures_test.sh [--lib <library path>]
#   exit 0 all rows ok | 1 at least one row BAD
# Side effects: writes ONLY inside a mktemp -d it removes on exit.
# Dependencies: bash, grep, awk, mktemp.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
LIB=$HERE/lib/chain_control_needle.sh
if [ "${1:-}" = "--lib" ]; then LIB=${2:?--lib needs a path}; shift 2; fi
FXD=$HERE/fixtures/needle_a5
# shellcheck disable=SC1090
. "$LIB"
TMPD=$(mktemp -d "${TMPDIR:-/tmp}/cn_fx.XXXXXX") || exit 2
trap 'rm -rf "${TMPD:?}"' EXIT; trap 'exit 130' INT; trap 'exit 143' TERM
bad=0; okn=0
row() { # row <id> <expected> <got> <note>
    if [ "$2" = "$3" ]; then okn=$((okn + 1)); printf 'ok   %s (%s)\n' "$1" "$3"
    else bad=$((bad + 1)); printf 'BAD  %s expected=%s got=%s %s\n' "$1" "$2" "$3" "$4"; fi
}
verdict_of() { # CN_RESULT -> gate-style verdict
    case $CN_RESULT in PRESENT) echo PASS ;; ABSENT) echo FAIL ;; *) echo BLIND ;; esac
}
CNR_NEEDLE='cbg_validate_(waiver)(\(|[[:space:]]|$)'
CNR_QUERY='control_needle_(ABSENT|BLIND)'
MOR_QUERY='mechanism_NEVER_OBSERVED_REFUSING'

# --- shell fixtures: both gates' queries, scoped to the seam ----------------------------------------
while IFS='	' read -r n exp tag _oracle _note; do
    [ -n "$n" ] || continue
    f=$FXD/sh/$n.fx
    cn_certified_absence_noncarrier_scoped cbg_validate_waiver -E "$CNR_NEEDLE" "$CNR_QUERY" "$f"
    row "SH-CNR-$n[$tag]" "$exp" "$(verdict_of)" "$CN_DETAIL"
done < "$FXD/sh/MANIFEST.tsv"
# MOR query: the fixtures carry the MOR token in the same shape as the CNR one; the verdict must be identical.
while IFS='	' read -r n exp tag _oracle _note; do
    [ -n "$n" ] || continue
    f=$FXD/sh/$n.fx
    cn_certified_absence_noncarrier_scoped cbg_validate_waiver -E "$CNR_NEEDLE" "$MOR_QUERY" "$f"
    row "SH-MOR-$n[$tag]" "$exp" "$(verdict_of)" "$CN_DETAIL"
done < "$FXD/sh/MANIFEST.tsv"

# --- Go fixtures: UNION-A6 flags, needle and query, directory selection via -R/--include ----------------
A6_FLAGS='-R -E --include=*.go --exclude=*_test.go --exclude=union_rule.go'
while IFS='	' read -r n want _note; do
    [ -n "$n" ] || continue
    mkdir -p "$TMPD/go/$n"; cp "$FXD/go/$n.go.fx" "$TMPD/go/$n/x.go"
    cn_certified_absence_noncarrier "$A6_FLAGS" 'chain\.(Verify|Decode)\(' 'chain\.(RequiresEntry|RequiredEntries|VerifyComplete|IsStateChanging)\(' "$TMPD/go/$n"
    row "GO-$n" "$want" "$CN_RESULT" "$CN_DETAIL"
done < "$FXD/go/MANIFEST.tsv"

# --- R3-3: an invalid regex is BLIND on both certifiers, never a certified absence ------------------------
printf 'Anchor (x)\n' > "$TMPD/inv.fx"
cn_certified_absence_noncarrier -E '(Anchor)' '(Anchor' "$TMPD/inv.fx"
row INVALID-REGEX-noncarrier INSTRUMENT_BLIND "$CN_RESULT" "$CN_DETAIL"
cn_certified_absence -E '(Anchor)' '(Anchor' "$TMPD/inv.fx"
row INVALID-REGEX-plain INSTRUMENT_BLIND "$CN_RESULT" "$CN_DETAIL"
cn_count_noncarrier -E '(Anchor' "$TMPD/inv.fx"
row INVALID-REGEX-count-rc 2 "$CN_RC" 'the count-pass status is propagated'

# --- C01: a partially unreadable target set is BLIND (selection pass status honoured) ----------------------
printf 'Anchor\n' > "$TMPD/ok1.fx"
cn_certified_absence_noncarrier -E 'Anchor' 'Missing' "$TMPD/ok1.fx" "$TMPD/does_not_exist.fx"
row C01-partial-unreadable INSTRUMENT_BLIND "$CN_RESULT" "$CN_DETAIL"

# --- C02: selection flags (-R/--include/--exclude) never reach the count pass -------------------------------
mkdir -p "$TMPD/c02/src" "$TMPD/c02/cwd"
printf 'Anchor\n' > "$TMPD/c02/src/a.go"
printf 'DECOY_QUERY_TOKEN\n' > "$TMPD/c02/cwd/decoy.go"
( cd "$TMPD/c02/cwd" && cn_certified_absence_noncarrier "$A6_FLAGS" 'Anchor' 'DECOY_QUERY_TOKEN' "$TMPD/c02/src"; printf '%s' "$CN_RESULT" > "$TMPD/c02.out" )
row C02-flags-not-in-count ABSENT "$(cat "$TMPD/c02.out")" 'a count pass that received -R would search the cwd and find the decoy'

# --- C03/CN_RC contract: 1 for zero, 0 for a hit ------------------------------------------------------------
cn_count_noncarrier -E 'NoSuchToken' "$TMPD/ok1.fx"
row CNT-zero-rc 1 "$CN_RC" 'a zero count is rc 1'
cn_count_noncarrier -E 'Anchor' "$TMPD/ok1.fx"
row CNT-hit-rc 0 "$CN_RC" 'a hit is rc 0'

# --- R3-4: the stripper is not steered by the environment ------------------------------------------------------
cp "$FXD/sh/t05_same_name_redefinition_rev.fx" "$TMPD/env.fx"
CN_LANG=go CN_SCOPE_FUNC=zzz cn_certified_absence_noncarrier_scoped cbg_validate_waiver -E "$CNR_NEEDLE" "$CNR_QUERY" "$TMPD/env.fx"
row ENV-CN_LANG-CN_SCOPE_FUNC-ignored PRESENT "$CN_RESULT" "$CN_DETAIL"
CN_LANG=sh cn_certified_absence_noncarrier -E 'Anchor' 'RealTok' "$TMPD/c02/src/a.go"
row ENV-CN_LANG-ignored-for-go ABSENT "$CN_RESULT" 'a .go file is stripped as Go whatever CN_LANG says'

# --- scope argument validation ---------------------------------------------------------------------------------
for sc in 'a b' '1x' 'a;b' 'a-b'; do
    cn_certified_absence_noncarrier_scoped "$sc" -E 'x' 'y' "$TMPD/ok1.fx"
    row "SCOPE-invalid-name[$sc]" INSTRUMENT_BLIND "$CN_RESULT" "$CN_DETAIL"
done
cn_certified_absence_noncarrier_scoped seam -E 'Anchor' 'y' "$TMPD/ok1.fx" "$TMPD/ok1.fx"
row SCOPE-two-targets INSTRUMENT_BLIND "$CN_RESULT" "$CN_DETAIL"
cn_certified_absence_noncarrier_scoped seam -E 'Anchor' 'y' "$TMPD/c02/src/a.go"
row SCOPE-go-target INSTRUMENT_BLIND "$CN_RESULT" "$CN_DETAIL"
cn_certified_absence_noncarrier_scoped seam -E 'Anchor' 'y' "$TMPD/c02/src"
row SCOPE-directory-target INSTRUMENT_BLIND "$CN_RESULT" "$CN_DETAIL"

# --- the stripper's FAIL-CLOSED marker, observed DIRECTLY (R3-1/R3-2: an unmodelled construct is BLIND, never guessed) -------
US=$(printf '\037')
marker_of() { # marker_of <scope> <file> -> MARKER | CLEAN  (is the last stripped line the BLIND marker?)
    _mo=$(_cn_strip_file "$2" "$1" | tail -n 1)
    case $_mo in CN-STRIP-BLIND"$US"*) echo MARKER ;; *) echo CLEAN ;; esac
}
mk() { printf '%b' "$2" > "$TMPD/mk_$1.fx"; }
mk dq_open   'seam() {\n  echo "unterminated\n}\n'
mk hd_open   'seam() {\n  cat <<EOF\n  never closed\n}\n'
mk hd_eof    'cat <<EOF'
mk paren     'seam() {\n  echo a )\n}\n'
mk nested    'if x; then\n  seam() { :; }\nfi\n'
mk unclosed  'seam() {\n  echo a\n'
mk absent    'other() { :; }\n'
mk clean     'seam() {\n  echo a\n}\n'
mk case_open 'case x in\n  a) :;;\n'
row STRIP-marker-unterminated-dq-unscoped MARKER "$(marker_of '' "$TMPD/mk_dq_open.fx")" 'an unterminated double quote, no seam involved (the end-of-file frame check)'
row STRIP-marker-unterminated-heredoc-unscoped MARKER "$(marker_of '' "$TMPD/mk_hd_open.fx")" 'an unterminated here-document, no seam involved (the end-of-file heredoc check)'
row STRIP-marker-heredoc-operator-at-eof MARKER "$(marker_of '' "$TMPD/mk_hd_eof.fx")" 'a here-document operator on the last line with no newline (pending at end of file)'
row STRIP-marker-unterminated-dq MARKER "$(marker_of seam "$TMPD/mk_dq_open.fx")" 'an unterminated double quote'
row STRIP-marker-unterminated-heredoc MARKER "$(marker_of seam "$TMPD/mk_hd_open.fx")" 'an unterminated here-document'
row STRIP-marker-unbalanced-paren MARKER "$(marker_of seam "$TMPD/mk_paren.fx")" 'a stray closing parenthesis'
row STRIP-marker-nested-seam-definition MARKER "$(marker_of seam "$TMPD/mk_nested.fx")" 'a seam defined inside a compound command is undecidable'
row STRIP-marker-seam-unclosed MARKER "$(marker_of seam "$TMPD/mk_unclosed.fx")" 'a seam body never closed'
row STRIP-marker-seam-absent MARKER "$(marker_of seam "$TMPD/mk_absent.fx")" 'a requested seam that is not defined'
row STRIP-marker-case-unclosed MARKER "$(marker_of '' "$TMPD/mk_case_open.fx")" 'a case statement never closed'
row STRIP-marker-clean-input CLEAN "$(marker_of seam "$TMPD/mk_clean.fx")" 'a well-formed seam carries no marker (false-positive guard)'
row STRIP-marker-clean-unscoped CLEAN "$(marker_of '' "$TMPD/mk_clean.fx")" 'a well-formed file carries no marker'

# --- the reasons the guards give (the verdict alone could hide WHICH rule fired) -------------------------------------------
cn_count_noncarrier_scoped 'a b' -E x "$TMPD/ok1.fx"
row SCOPE-guard-name-reason 'invalid scope name' "$CN_DETAIL_EXTRA" 'scope validation fires for a non-identifier'
cn_count_noncarrier_scoped seam -E x "$TMPD/ok1.fx" "$TMPD/ok1.fx"
row SCOPE-guard-targets-reason 'a scoped count needs exactly one regular-file target' "$CN_DETAIL_EXTRA" 'two targets refused'
cn_count_noncarrier_scoped seam -E x "$TMPD/c02/src/a.go"
row SCOPE-guard-go-reason 'a seam scope is shell-only' "$CN_DETAIL_EXTRA" 'a Go target refused'
printf 'seam() {\n  echo RealTok\n}\n' > "$TMPD/lang.fx"
CN_LANG=go cn_count_noncarrier_scoped seam -E 'RealTok' "$TMPD/lang.fx"
row ENV-CN_LANG-ignored-for-sh 1 "$CN_COUNT" 'CN_LANG=go must not change how a non-.go file is stripped'
printf '# RealTok\n' > "$TMPD/lang2.fx"
CN_LANG=go cn_count_noncarrier -E 'RealTok' "$TMPD/lang2.fx"
row ENV-CN_LANG-comment-stays-carrier 0 "$CN_COUNT" 'a shell comment stays a carrier whatever CN_LANG says'

# --- R4-4: the needle is load-bearing in the lexical pre-filter (it differs ONLY on the unparsable g07)
_nx=$FXD/oracle/g07_header_fnkw_redirect.fx
cn_certified_absence_noncarrier_scoped cbg_validate_waiver -E "$CNR_NEEDLE" "$CNR_QUERY" "$_nx"
row NEEDLE-g07-real-needle INSTRUMENT_BLIND "$CN_RESULT" 'function NAME>/dev/null {: the real needle does not see the header'
cn_certified_absence_noncarrier_scoped cbg_validate_waiver -E '(waiver|cbg_init)' "$CNR_QUERY" "$_nx"
row NEEDLE-g07-weak-needle PRESENT "$CN_RESULT" 'a weaker needle sees it: so the needle is not a no-op'

# --- R4-7: a target whose NAME holds glob characters is one literal file, never a pattern; and the awk status is read
mkdir -p "$TMPD/glob"
printf 'nothing here\n' > "$TMPD/glob/g*b.fx"
printf 'GlobTok\n' > "$TMPD/glob/gXb.fx"
cn_count_noncarrier -E 'GlobTok' "$TMPD/glob/g*b.fx"
row GLOB-literal-star-target-not-expanded 0 "$CN_COUNT" 'g*b.fx must be counted as itself, not expanded to gXb.fx'
case $- in *f*) row GLOB-noglob-option-restored 1 0 'the caller had set -f; the library must leave it set' ;; *) row GLOB-noglob-option-restored 0 0 '' ;; esac
case $- in *f*) row GLOB-option-not-leaked-to-caller 0 1 'set -f leaked out of the library into the caller' ;; *) row GLOB-option-not-leaked-to-caller 0 0 '' ;; esac
printf 'seam() {\n  echo x\n' > "$TMPD/awkfail.fx"
cn_count_noncarrier_scoped seam -E 'x' "$TMPD/awkfail.fx"
row AWK-unclosed-seam-is-rc2 2 "$CN_RC" 'a stripper that cannot classify the file is never a count'
mkdir -p "$TMPD/failawk"; printf '#!/bin/sh\nexit 2\n' > "$TMPD/failawk/awk"; chmod +x "$TMPD/failawk/awk"
printf 'GlobTok\n' > "$TMPD/awk_ok.fx"
_cn_save_path=$PATH; PATH="$TMPD/failawk:$PATH"
cn_count_noncarrier -E 'GlobTok' "$TMPD/awk_ok.fx"; _awk_rc=$CN_RC; _awk_n=$CN_COUNT
PATH=$_cn_save_path
row AWK-nonzero-status-is-rc2 2 "$_awk_rc" 'a failing carrier stripper is never read as a clean count'
row AWK-nonzero-status-count-zero 0 "$_awk_n" 'and contributes no count'

# --- R4: lexical snapshot over the 209-fixture oracle corpus (162 reviewer fixtures of round 4 + the 47 of
# rounds 2-3). The lexical pre-filter is a cheap filter that can only turn a result toward BLIND/FAIL; its
# per-fixture verdict is pinned here so a change to the tokenizer is visible. The RUNTIME verdict on the same
# corpus is pinned by chain_control_needle_oracle_test.sh.
while IFS='	' read -r rel want; do
    [ -n "$rel" ] || continue
    cn_certified_absence_noncarrier_scoped cbg_validate_waiver -E "$CNR_NEEDLE" "$CNR_QUERY" "$FXD/$rel"
    row "LEX-$rel" "$want" "$CN_RESULT" "$CN_DETAIL"
done < "$FXD/oracle/LEXICAL.tsv"

printf 'FIXTURES-SUMMARY ok=%s bad=%s\n' "$okn" "$bad"
[ "$bad" -eq 0 ]
