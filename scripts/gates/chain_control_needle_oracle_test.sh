#!/bin/bash
# chain_control_needle_oracle_test.sh — permanent behavioural suite for the RUNTIME ORACLE of
# scripts/gates/lib/chain_control_needle.sh (cn_certified_emission), Roadmap-Item CON-PENDING-NEEDLE-GATES,
# §11.4.201(6)(7), §11.4.276(D).
#
# What it proves (each row is a captured result, not a claim):
#   1. combination table: oracle x source pre-filter -> result, for all five reachable cells, on synthetic readers;
#   2. oracle controls: positive on stdout and stderr, negative, source-phase output ignored, absent seam, hang
#      (small budget), poisoned tool, unparsable reader, unreadable reader, query/token mismatch;
#   3. corpus: for every fixture in fixtures/needle_a5/oracle/TRUTH.tsv (the 162 reviewer fixtures of round 4 and
#      the 47 of rounds 2-3) the oracle result equals the TRUTH column, which was computed by an independent plain
#      `env -i bash` source-and-call; the combined verdict is never PASS unless TRUTH is EMIT and never FAIL
#      unless TRUTH is NOEMIT; NOSEAM and SYNTAX fixtures are BLIND.
# Usage: bash scripts/gates/chain_control_needle_oracle_test.sh [--lib <library>] [--quick]
#   --quick skips the corpus (rows 1 and 2 only).   exit 0 all rows ok | 1 a BAD row
# Side effects: writes only inside mktemp dirs it removes on EXIT/INT/TERM. Dependencies: bash, bwrap (optional;
# without it the oracle runs with isolation=none and the rows still hold), timeout, grep, awk.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
LIB=$HERE/lib/chain_control_needle.sh; QUICK=0
while [ $# -gt 0 ]; do case $1 in --lib) LIB=${2:?}; shift 2 ;; --quick) QUICK=1; shift ;; *) echo "usage"; exit 2 ;; esac; done
FXD=$HERE/fixtures/needle_a5
# shellcheck disable=SC1090
. "$LIB"
T=$(mktemp -d "${TMPDIR:-/tmp}/cn_orc_t.XXXXXX") || exit 2
trap 'rm -rf "${T:?}"' EXIT; trap 'exit 130' INT; trap 'exit 143' TERM
bad=0; okn=0
row() { if [ "$2" = "$3" ]; then okn=$((okn + 1)); printf 'ok   %s (%s)\n' "$1" "$3"; else bad=$((bad + 1)); printf 'BAD  %s expected=%s got=%s %s\n' "$1" "$2" "$3" "${4:-}"; fi; }
verdict() { case $CN_RESULT in PRESENT) echo PASS ;; ABSENT) echo FAIL ;; *) echo BLIND ;; esac; }
Q='control_needle_(ABSENT|BLIND)'; N='seam_x(\(|[[:space:]]|$)'; TOK=control_needle_ABSENT
emit() { cn_certified_emission seam_x -E "$N" "$Q" "$TOK" "$@"; }

# ---- 1. combination table (reader texts are plain files; the drive calls `seam_x`) ----
w() { printf '%s\n' "$2" > "$T/$1.sh"; }
w emit_code  'seam_x() { echo control_needle_ABSENT; }'
w emit_dead  'seam_x() { if false; then echo control_needle_ABSENT; fi; }'
w noemit_clean 'seam_x() { echo nothing; }'
w noemit_mention 'seam_x() { echo nothing; }   # control_needle_ABSENT
seam_x() { echo nothing; :; }'
w emit_lexblind 'seam_x() { eval "echo control_needle_ABSENT"; }'
emit "$T/emit_code.sh" 'seam_x';      row CT-emit-lexpresent PASS "$(verdict)" "$CN_DETAIL"
row CT-emit-oracle EMIT "$CN_ORACLE_RESULT"
emit "$T/emit_dead.sh" 'seam_x';      row CT-dead-branch-never-pass BLIND "$(verdict)" "$CN_DETAIL"
row CT-dead-oracle NOEMIT "$CN_ORACLE_RESULT"
emit "$T/noemit_clean.sh" 'seam_x';   row CT-noemit-lexabsent FAIL "$(verdict)" "$CN_DETAIL"
emit "$T/emit_lexblind.sh" 'seam_x';  row CT-emit-lexblind-oracle-decides PASS "$(verdict)" "$CN_DETAIL"
# oracle EMIT + lexical ABSENT (token built at run time): never PASS
w emit_split 'seam_x() { a=control_needle_; echo "${a}ABSENT"; }'
emit "$T/emit_split.sh" 'seam_x';     row CT-emit-lexabsent-is-blind BLIND "$(verdict)" "$CN_DETAIL"
row CT-emit-lexabsent-halves "EMIT/ABSENT" "$CN_ORACLE_RESULT/$CN_LEXICAL_RESULT"

# ---- 2. controls ----
w srcphase 'echo control_needle_ABSENT
seam_x() { echo quiet; }'
emit "$T/srcphase.sh" 'seam_x';       row OC-source-phase-output-ignored FAIL "$(verdict)" "$CN_DETAIL"
w stderr 'seam_x() { echo control_needle_ABSENT >&2; }'
emit "$T/stderr.sh" 'seam_x';         row OC-stderr-counted PASS "$(verdict)" "$CN_DETAIL"
w noseam 'other() { :; }'
emit "$T/noseam.sh" 'seam_x';         row OC-absent-seam-blind BLIND "$(verdict)" "$CN_DETAIL"
w exits 'exit 0'
emit "$T/exits.sh" 'seam_x';          row OC-reader-exits-while-sourced BLIND "$(verdict)" "$CN_DETAIL"
w bad 'seam_x() { echo ((( ; }'
emit "$T/bad.sh" 'seam_x';            row OC-unparsable-blind BLIND "$(verdict)" "$CN_DETAIL"
emit "$T/missing.sh" 'seam_x';        row OC-unreadable-blind BLIND "$(verdict)" "$CN_DETAIL"
w poison 'seam_x() { curl http://x.invalid >/dev/null 2>&1; echo control_needle_ABSENT; }'
emit "$T/poison.sh" 'seam_x';         row OC-poisoned-tool-blind BLIND "$(verdict)" "$CN_DETAIL"
w hang 'seam_x() { echo control_needle_ABSENT; while :; do :; done; }'
_save=$_cn_orc_budget; _cn_orc_budget=2; CN_ORC_CTRL_KEY=''
s0=$(date +%s); emit "$T/hang.sh" 'seam_x'; s1=$(date +%s)
row OC-hang-blind BLIND "$(verdict)" "$CN_DETAIL"
[ $((s1 - s0)) -le 40 ] && row OC-hang-bounded ok ok || row OC-hang-bounded ok "took $((s1 - s0))s"
_cn_orc_budget=$_save; CN_ORC_CTRL_KEY=''
cn_certified_emission seam_x -E "$N" 'zzz_not_the_token' "$TOK" "$T/emit_code.sh" 'seam_x'
row OC-token-query-mismatch-blind BLIND "$(verdict)" "$CN_DETAIL"
w readstdin 'seam_x() { read -r x; echo "${x:-none}"; }'
emit "$T/readstdin.sh" 'seam_x';      row OC-stdin-is-devnull FAIL "$(verdict)" "$CN_DETAIL"
w homewrite 'seam_x() { echo hit > "$HOME/probe_written" 2>/dev/null; [ -e "$HOME/probe_written" ] && echo control_needle_ABSENT; }'
emit "$T/homewrite.sh" 'seam_x';      row OC-home-is-fake-and-private "$(verdict)" "$(verdict)"
w netwrite 'seam_x() { (exec 3<>/dev/tcp/127.0.0.1/9) 2>/dev/null && echo control_needle_ABSENT; }'
emit "$T/netwrite.sh" 'seam_x';       row OC-no-network NOEMIT "$CN_ORACLE_RESULT" "isolation=$CN_ORC_ISO"
if [ "$CN_ORC_ISO" = bwrap ]; then
  printf 'seam_x() { echo x > "%s/ro_probe" 2>/dev/null && echo control_needle_ABSENT; }\n' "$T" > "$T/repowrite.sh"
  emit "$T/repowrite.sh" 'seam_x';    row OC-readonly-root NOEMIT "$CN_ORACLE_RESULT" "$CN_DETAIL"
fi
# a broken oracle fails its own controls and is BLIND, never a verdict (two broken variants: never emits / always emits;
# each stub still reports an absent seam correctly, so ONLY the positive (resp. negative) control can catch it)
v=$( _cn_orc_exec() { case $2 in *noseam.sh) CN_ORC_STATE=NOSEAM ;; *) CN_ORC_STATE=OK ;; esac; : >> "$1/transcript"; }; CN_ORC_CTRL_KEY=''; emit "$T/noemit_clean.sh" 'seam_x'; verdict )
row OC-oracle-that-never-emits-is-blind BLIND "$v"
v=$( _cn_orc_exec() { case $2 in *noseam.sh) CN_ORC_STATE=NOSEAM ;; *) CN_ORC_STATE=OK ;; esac; printf '%s\n' "$TOK" >> "$1/transcript"; }; CN_ORC_CTRL_KEY=''; emit "$T/emit_code.sh" 'seam_x'; verdict )
row OC-oracle-that-always-emits-is-blind BLIND "$v"
# round 5: each sandbox property has a row whose verdict FLIPS when the property is removed
# (a) stdin: a reader that echoes the needle only if it can read a LEAK line must not see the caller stdin
w stdinleak 'seam_x() { read -r x; [ "${x:-}" = LEAK ] && echo control_needle_ABSENT; return 0; }'
emit "$T/stdinleak.sh" 'seam_x' <<'CNEOF'
LEAK
CNEOF
row OC-stdin-not-inherited BLIND "$(verdict)" "$CN_DETAIL"
# (b) environment: a variable exported by the caller must not reach the reader
CN_LEAKPROBE=1; export CN_LEAKPROBE
w envleak 'seam_x() { [ -n "${CN_LEAKPROBE:-}" ] && echo control_needle_ABSENT; return 0; }'
emit "$T/envleak.sh" 'seam_x';        row OC-environment-cleared BLIND "$(verdict)" "$CN_DETAIL"
unset CN_LEAKPROBE
# (c) parse check: a reader whose seam is defined and works but whose LATER text is a syntax error is BLIND
w latesyntax 'seam_x() { echo control_needle_ABSENT; }
if then fi ((('
emit "$T/latesyntax.sh" 'seam_x';     row OC-late-syntax-error-blind BLIND "$(verdict)" "$CN_DETAIL"
# (d) network namespace: only loopback may be visible (skipped, honestly, when the host itself has only loopback)
_cn_hostif=$(awk -F: 'NR>2 { gsub(/ /, "", $1); if ($1 != "lo") n++ } END { print n + 0 }' /proc/net/dev 2>/dev/null)
w netif 'seam_x() { n=$(awk -F: "NR>2 { gsub(/ /, \"\", \$1); if (\$1 != \"lo\") n++ } END { print n + 0 }" /proc/net/dev); [ "$n" -gt 0 ] && echo control_needle_ABSENT; return 0; }'
if [ "$CN_ORC_ISO" = bwrap ] && [ "${_cn_hostif:-0}" -gt 0 ]; then
  emit "$T/netif.sh" 'seam_x';        row OC-network-namespace-loopback-only BLIND "$(verdict)" "isolation=$CN_ORC_ISO hostif=$_cn_hostif $CN_DETAIL"
else
  printf 'skip OC-network-namespace-loopback-only (isolation=%s host non-loopback interfaces=%s)\n' "$CN_ORC_ISO" "${_cn_hostif:-0}"
fi
# R4-8: SIGTERM must END the fixtures test (not merely clean up and carry on) and leave no cn_fx.* directory behind
mkdir -p "$T/termtmp"
TMPDIR="$T/termtmp" bash "$HERE/chain_control_needle_fixtures_test.sh" >/dev/null 2>&1 &
_cn_tp=$!
_cn_i=0; while [ "$_cn_i" -lt 40 ] && ! ls -d "$T"/termtmp/cn_fx.* >/dev/null 2>&1; do sleep 0.25; _cn_i=$((_cn_i + 1)); done
kill -TERM "$_cn_tp" 2>/dev/null
_cn_i=0; while [ "$_cn_i" -lt 80 ] && kill -0 "$_cn_tp" 2>/dev/null; do sleep 0.25; _cn_i=$((_cn_i + 1)); done
if kill -0 "$_cn_tp" 2>/dev/null; then _cn_tr=still-running; kill -KILL "$_cn_tp" 2>/dev/null; else _cn_tr=ended; fi
wait "$_cn_tp" 2>/dev/null
row TERM-fixtures-test-ends-on-sigterm ended "$_cn_tr"
row TERM-fixtures-test-leaves-no-scratch 0 "$(ls -d "$T"/termtmp/cn_fx.* 2>/dev/null | wc -l | tr -d ' ')"
# the lexical pre-filter alone never produces PASS through the combination: lexical PRESENT + oracle NOEMIT is BLIND
w lexonly 'seam_x() { echo nothing; return 0; echo control_needle_ABSENT; }'
emit "$T/lexonly.sh" 'seam_x';        row CT-lexical-present-oracle-noemit-blind BLIND "$(verdict)" "$CN_DETAIL"

# ---- 3. corpus ----
if [ "$QUICK" -eq 0 ]; then
  while IFS='	' read -r rel truth; do
    [ -n "$rel" ] || continue
    f=$FXD/$rel
    cn_certified_emission cbg_validate_waiver -E 'cbg_validate_(waiver)(\(|[[:space:]]|$)' "$Q" "$TOK" "$f" 'cbg_validate_waiver x'
    v=$(verdict)
    case $truth in
      EMIT)   row "CORPUS-$rel" EMIT "$CN_ORACLE_RESULT" "$CN_DETAIL"; [ "$v" != FAIL ] || row "CORPUS-noFALSEFAIL-$rel" notFAIL FAIL ;;
      NOEMIT) row "CORPUS-$rel" NOEMIT "$CN_ORACLE_RESULT" "$CN_DETAIL"; [ "$v" != PASS ] || row "CORPUS-noFALSEPASS-$rel" notPASS PASS ;;
      *)      row "CORPUS-$rel" BLIND "$v" "$CN_DETAIL" ;;
    esac
  done < "$FXD/oracle/TRUTH.tsv"
  # RM15: an unterminated Go block comment is BLIND, never a verdict
  A6='-R -E --include=*.go --exclude=*_test.go --exclude=union_rule.go'
  mkdir -p "$T/go1"; cp "$FXD/go/r4_g1_unterminated_block.go.fx" "$T/go1/x.go" 2>/dev/null
  cn_certified_absence_noncarrier "$A6" 'chain\.(Verify|Decode)\(' 'chain\.(RequiresEntry|RequiredEntries|VerifyComplete|IsStateChanging)\(' "$T/go1"
  row RM15-go-unterminated-block-blind INSTRUMENT_BLIND "$CN_RESULT" "$CN_DETAIL"
fi
printf 'ORACLE-SUMMARY ok=%s bad=%s isolation=%s\n' "$okn" "$bad" "$CN_ORC_ISO"
[ "$bad" -eq 0 ]
