#!/usr/bin/env bash
# test_id_allocator_mutation.sh -- paired mutation proof (§1.1) for scripts/workable-items/id_allocator.py.
#
# Documentation (§11.4.18): docs/guides/id_allocator_guide.md, section "Tests".
# For each mutant: copy the tool into a mktemp sandbox, apply ONE textual mutation, check the
# mutation really changed the file, run the named tests against the mutant (ID_ALLOCATOR=...),
# and require at least one FAIL. The unmutated tool must pass the same tests first.
# Exit 0: baseline green and every mutant killed. Exit 1: a mutant survived or the baseline failed.
# Exit 2: the sandbox or a mutation could not be applied.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tool="$here/../id_allocator.py"
tests="$here/test_id_allocator.py"
# shellcheck source=../../lib/safe_rm.sh
. "$here/../../lib/safe_rm.sh"

sandbox="$(mktemp -d)"
[ -n "${sandbox:-}" ] && [ -d "$sandbox" ] || { echo "BLIND: mktemp -d failed" >&2; exit 2; }
trap 'safe_rm_rf "${sandbox:?}"' EXIT

run_tests() { # $1 tool, rest: -k patterns
  local t="$1"; shift
  local ks=() k
  for k in "$@"; do ks+=(-k "$k"); done
  ID_ALLOCATOR="$t" python3 "$tests" "${ks[@]}" >"$sandbox/last.log" 2>&1
}

# name | python find | python replace | tests (comma separated)
mutants=(
  "M1-no-db-on-other-refs|blobs.setdefault(out.stdout.decode().strip(), sha)|pass|test_next_skips_every_mention_and_db_on_other_refs,test_audit_reports_collision"
  "M2-no-mention-skip|while self.used(n) is not None:|while False:|test_next_skips_every_mention_and_db_on_other_refs"
  "M3-overwrite-on-race|\"create {ref}|\"update {ref}|test_create_only_refuses_existing_ref_from_race,test_race_loser_after_scan_never_overwrites"
  "M4-unreadable-db-silent|raise Blind(f\"database copy {label} cannot be read: {e}\") from e|return|test_unreadable_db_copy_is_blind"
  "M5-audit-blind|if len(groups) > 1:|if len(groups) > 2:|test_audit_reports_collision"
  "M6-no-commit-scan|for m in rx.finditer(body):|for m in []:|test_next_skips_every_mention_and_db_on_other_refs"
  "M7-no-prefix-boundary|rb\"(?<![A-Za-z0-9_])\" + |b\"\" + |test_check_used_and_free"
  "M8-title-key-off|or title_key(title) == title_key(t0)|or title == t0|test_audit_status_note_is_same_item"
)

all_tests="$(printf '%s\n' "${mutants[@]}" | cut -d'|' -f4 | tr ',' '\n' | sort -u)"
# shellcheck disable=SC2086
if ! run_tests "$tool" $all_tests; then
  echo "FAIL baseline: unmutated tool fails the selected tests"; cat "$sandbox/last.log"; exit 1
fi
echo "baseline: green on $(echo "$all_tests" | wc -l) tests"

killed=0 survived=0
for m in "${mutants[@]}"; do
  IFS='|' read -r name find repl tlist <<<"$m"
  mut="$sandbox/$name.py"
  if ! FIND="$find" REPL="$repl" python3 -c '
import os, sys
s = open(sys.argv[1]).read()
f, r = os.environ["FIND"], os.environ["REPL"]
if s.count(f) != 1:
    sys.exit(f"mutation site found {s.count(f)} times")
open(sys.argv[2], "w").write(s.replace(f, r))
' "$tool" "$mut"; then
    echo "BLIND: $name could not be applied"; exit 2
  fi
  # shellcheck disable=SC2046
  if run_tests "$mut" $(echo "$tlist" | tr ',' ' '); then
    echo "SURVIVED $name"; survived=$((survived + 1))
  else
    echo "KILLED   $name"; killed=$((killed + 1))
  fi
done
echo "mutants: killed=$killed survived=$survived"
[ "$survived" -eq 0 ]
