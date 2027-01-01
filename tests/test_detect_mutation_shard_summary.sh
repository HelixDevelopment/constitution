#!/usr/bin/env bash
# tests/test_detect_mutation_shard_summary.sh -- the mutation shards of plugins/pi-constitution (detect_mutation_shard_N.sh)
# end with a final line the full-suite judge (scripts/full_suite/run_full_suite.py judge_exit0) recognises, so a SUCCESSFUL
# shard is no longer classified ERROR unparsed_fail_signal (V74 retest, CON-PENDING-V74-SHARD-SUMMARY).
#
# Oracle strategy: SPECIFIED (judge contract: exit 0 + a recognised summary with failed 0 => PASS; rc != 0 => FAIL; a
# summary reporting failures => FAIL) + DERIVED (the SUMMARY line is produced by evaluating the REAL template lines of the
# mjs under test with known counts, then judged by the REAL judge). Negative controls: the pre-fix log shape (fail-words, no
# summary) must still read ERROR unparsed_fail_signal, so the fixture proves the defect; a failing shard must never PASS.
# DMS_MJS selects the mjs under test (paired mutations: tests/test_detect_mutation_shard_summary_mutations.sh).
# A shard is NOT run end to end here (150-600 s each): this test reads the template lines of the mjs, so it proves the summary
# text and its placement, not a live shard run. EVIDENCE CLASS gate-logic (section 11.4.289).
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
MJS=${DMS_MJS:-$HERE/plugins/pi-constitution/detect_mutation.test.mjs}
# A SUMMARY print is only a print when the line STARTS (after indentation) with console.log(`SUMMARY: -- a commented-out line,
# a trailing comment, a string literal or an `if (...) console.log(...)` one-liner never counts (CON-PENDING-V74-SHARD-SUMMARY-N1).
PAT='^ *console\.log\(`SUMMARY:'
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "ok   $1"; }
ko(){ fail=$((fail+1)); echo "FAIL $1"; }
chk(){ if [ "$2" = "$3" ]; then ok "$1"; else ko "$1 (want '$3' got '$2')"; fi; }
# lines of the mjs that print the SUMMARY line, evaluated for given total/survivors
emit(){ TOTAL="$1" SURV="$2" MJS="$MJS" node -e '
const fs=require("fs");const out=[];const lines=fs.readFileSync(process.env.MJS,"utf8").split("\n").filter(l=>/^ *console\.log\(`SUMMARY:/.test(l));
const total=+process.env.TOTAL,survivors=+process.env.SURV;
for(const l of lines){const m=/console\.log\((`SUMMARY:[^`]*`)\)/.exec(l);if(m)out.push(eval(m[1]))}
process.stdout.write(out.join("\n")+(out.length?"\n":""))'; }
judge(){ # $1 rc, stdin text -> "VERDICT|reason"
  RUNNER="$HERE/scripts/full_suite/run_full_suite.py" RC="$1" python3 -I -c '
import sys,os,importlib.util
sp=importlib.util.spec_from_file_location("rfs",os.environ["RUNNER"]);m=importlib.util.module_from_spec(sp);sys.modules["rfs"]=m;sp.loader.exec_module(m)
v=m.judge(int(os.environ["RC"]),False,sys.stdin.read(),"bash");print(v[0]+"|"+v[1])'; }
BODY='KILLED   S-GIT_SHALLOW_FILE dropped from the scrub list :: exit=1 failed=[j12/git-env-scrub:,j12b/scrub-effective:]
KILLED   R5-LAZY-ZERO GIT_NO_LAZY_FETCH pinned to 0 :: exit=1 detect 47 passed, 1 skipped, 3 failed failed=[k3/git-env:,k16/no-lazy-fetch-head:]
'
# T1 the defect: pre-fix log shape (no summary line) reads ERROR unparsed_fail_signal
chk "T1 pre-fix shape (fail-words, N/N line only) is the reproduced defect" \
  "$(printf '%s\n17/17 mutations killed (shard 2/8; the scrub section runs in shard 1)\n' "$BODY" | judge 0)" "ERROR|unparsed_fail_signal"
# T2 the emitted success line exists and the judge passes the shard
S=$(emit 17 0)
chk "T2a emitted summary is exactly one line for the shard branch + scrub branch (2 template lines)" "$(printf '%s\n' "$S" | grep -c .)" "2"
chk "T2b emitted summary text, shard line" "$(printf '%s\n' "$S" | sed -n 1p)" "SUMMARY: passed 17 failed 0"
chk "T2b2 emitted summary text, unsharded/shard-1 line" "$(printf '%s\n' "$S" | sed -n 2p)" "SUMMARY: passed 17 failed 0"
chk "T2c success shard log + real emitted summary => PASS" \
  "$(printf '%s\n17/17 mutations killed\n%s\n' "$BODY" "$(printf '%s\n' "$S" | head -1)" | judge 0)" "PASS|"
# T3 a failing shard never passes
FA=$(emit 17 1)
F=$(printf '%s\n' "$FA" | sed -n 1p)
chk "T3a survivor summary text, shard line" "$F" "SUMMARY: passed 16 failed 1"
chk "T3a2 survivor summary text, unsharded/shard-1 line" "$(printf '%s\n' "$FA" | sed -n 2p)" "SUMMARY: passed 16 failed 1"
chk "T3b survivor shard (exit 1) => FAIL" "$(printf '%s\n16/17 mutations killed\n%s\n' "$BODY" "$F" | judge 1)" "FAIL|rc_1"
chk "T3c survivor summary even with exit 0 => FAIL" "$(printf '%s\n%s\n' "$BODY" "$F" | judge 0)" "FAIL|summary_reports_failures"
# T4 zero mutants executed must not read as success
Z=$(emit 0 0 | head -1)
chk "T4 zero-total summary => not PASS" "$(printf '%s\n%s\n' "$BODY" "$Z" | judge 0 | cut -d'|' -f1)" "ERROR"
# T4b placement: each SUMMARY line comes after the mutant loop and directly before its exit
LOOP=$(grep -n 'for (const \[mi, \[name, edits\]\] of MUTATIONS.entries())' "$MJS" | head -1 | cut -d: -f1)
chk "T4b1 exactly two SUMMARY lines" "$(grep -cE "$PAT" "$MJS")" "2"
for n in $(grep -nE "$PAT" "$MJS" | cut -d: -f1); do
  chk "T4b2 SUMMARY line $n is after the mutant loop" "$([ -n "$LOOP" ] && [ "$n" -gt "$LOOP" ] && echo after || echo before)" "after"
  chk "T4b3 SUMMARY line $n is directly followed by the survivor exit" "$(sed -n "$((n+1))p" "$MJS" | sed 's/^ *//')" "process.exit(survivors === 0 ? 0 : 1)"
  # T4b2b reachable: the previous code line (comments and blanks skipped) neither opens a block nor is a conditional, so the print
  # is not inside an `if (false) {` / dead branch
  PREV=$(sed -n "1,$((n-1))p" "$MJS" | sed 's/^ *//' | grep -vE '^(//|$)' | tail -1)
  chk "T4b2b SUMMARY line $n is not the first statement of a block or conditional" \
    "$(printf '%s' "$PREV" | grep -qE '(\{|=>|&&|\|\||\?|:)$|^(if|else|while|for)\b' && echo guarded || echo straight)" "straight"
done
SHL=$(grep -n 'mutations killed (shard' "$MJS" | head -1 | cut -d: -f1)
FIRSTS=$(grep -nE "$PAT" "$MJS" | head -1 | cut -d: -f1)
chk "T4b4 shard SUMMARY is after the shard N/N killed line" "$([ -n "$SHL" ] && [ "$FIRSTS" -gt "$SHL" ] && echo after || echo before)" "after"
# T5 unchanged behaviour: no summary and no fail-words => PASS exit-code-only; fail-words, no summary => ERROR
chk "T5a quiet log, exit 0 unchanged" "$(printf 'all good\nrun complete\n' | judge 0)" "PASS|"
chk "T5b fail-words without summary unchanged" "$(printf 'test failed here\n' | judge 0)" "ERROR|unparsed_fail_signal"
# T6 the real captured V74 shard logs, when present on this host (read-only): pre-fix ERROR, with the emitted line PASS
L=/home/milosvasic/.cache/full_suite_runner/const-v74-r5-41de729fff75-bc3f5299bbd4/logs/000019.log
if [ -r "$L" ]; then
  chk "T6a captured V74 shard log (pre-fix) reproduces the defect" "$(judge 0 <"$L")" "ERROR|unparsed_fail_signal"
  chk "T6b same log + emitted summary => PASS" "$( { cat "$L"; printf '%s\n' "$S" | head -1; } | judge 0)" "PASS|"
else echo "skip T6 (captured V74 log not present on this host)"; fi
echo "passed $pass failed $fail"
[ "$fail" -eq 0 ]
