#!/usr/bin/env bash
# tests/test_detect_mutation_shard_summary_mutations.sh -- paired section 1.1 mutations of
# tests/test_detect_mutation_shard_summary.sh: each mutant of the mjs must make that test FAIL; the unmutated mjs must pass.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SRC="$HERE/plugins/pi-constitution/detect_mutation.test.mjs"
T=$(mktemp -d "${TMPDIR:-/tmp}/dms_mut.XXXXXX") || exit 2
: "${T:?}"
. "$HERE/scripts/lib/safe_rm.sh" || exit 2
trap 'TMPDIR="$(dirname "$T")" safe_rm_rf "${T:?}" >/dev/null 2>&1' EXIT
fail=0
run(){ DMS_MJS="$1" bash "$HERE/tests/test_detect_mutation_shard_summary.sh" >/dev/null 2>&1; }
run "$SRC" && echo "ok   control (unmutated) passes" || { echo "FAIL control"; fail=1; }
mut(){ # name, python replace expr
  local f="$T/$1.mjs"
  python3 -I - "$SRC" "$f" "$2" "$3" <<'PY' || { echo "FAIL $1 did not apply"; fail=1; return; }
import sys
s=open(sys.argv[1]).read(); a,b=sys.argv[3],sys.argv[4]
assert a in s, "pattern missing"
open(sys.argv[2],"w").write(s.replace(a,b))
PY
  if run "$f"; then echo "FAIL $1 SURVIVED"; fail=1; else echo "ok   $1 killed"; fi
}
mut hardcode-failed-zero 'passed ${total - survivors} failed ${survivors}`)' 'passed ${total - survivors} failed 0`)'
mut drop-passed-count 'SUMMARY: passed ${total - survivors} failed' 'SUMMARY: passed ${total} failed'
mut unrecognised-form 'SUMMARY: passed' 'DONE: all'
mut unsharded-line-failed-zero '${total - survivors} failed ${survivors}`) // judge-recognised' '${total - survivors} failed 0`) // judge-recognised'
mut shard-summary-before-loop 'for (const [mi, [name, edits]] of MUTATIONS.entries()) {' 'console.log(`SUMMARY: passed ${total - survivors} failed ${survivors}`)
for (const [mi, [name, edits]] of MUTATIONS.entries()) {'
mut shard-exit-before-summary '  console.log(`SUMMARY: passed ${total - survivors} failed ${survivors}`)
  process.exit(survivors === 0 ? 0 : 1)' '  process.exit(survivors === 0 ? 0 : 1)
  console.log(`SUMMARY: passed ${total - survivors} failed ${survivors}`)'
# R1-R3 (CON-PENDING-V74-SHARD-SUMMARY-N1): mutants the old unanchored match could not see
mut R1-commented-out-print '  console.log(`SUMMARY: passed ${total - survivors} failed ${survivors}`)
  process.exit' '  // console.log(`SUMMARY: passed ${total - survivors} failed ${survivors}`)
  process.exit'
mut R2-print-in-dead-branch '  console.log(`SUMMARY: passed ${total - survivors} failed ${survivors}`)
  process.exit(survivors === 0 ? 0 : 1)
}' '  if (false) {
  console.log(`SUMMARY: passed ${total - survivors} failed ${survivors}`)
  }
  process.exit(survivors === 0 ? 0 : 1)
}'
mut R2b-print-in-dead-oneliner '  console.log(`SUMMARY: passed ${total - survivors} failed ${survivors}`)
  process.exit' '  if (false) console.log(`SUMMARY: passed ${total - survivors} failed ${survivors}`)
  process.exit'
mut R3-unsharded-path-print-removed 'console.log(`SUMMARY: passed ${total - survivors} failed ${survivors}`) // judge-recognised final line, see the shard branch above' '// judge-recognised final line removed'
mut both-exits-zero 'process.exit(survivors === 0 ? 0 : 1)' 'process.exit(0)'
exit $fail
