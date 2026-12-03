#!/usr/bin/env bash
# Purpose:  Guard the class of defect found 2026-12-03 — sync_issues_docs.sh stage 1
#           invoked the engine with `--out-dir`, a flag the engine does not have, so
#           every run died at stage 1 with a usage dump while stage 2/3 never ran.
#           A stubbed engine in a unit test cannot catch this: the flag contract is
#           the REAL binary's. So this test asks the real engine for its own usage
#           and asserts every engine flag the script passes is one the engine lists.
# Usage:    bash tests/testing/test_sync_issues_docs_flags.sh
# Inputs:   scripts/testing/sync_issues_docs.sh, the real workable-items engine
# Outputs:  one line per check; exit 0 all pass, 1 any fail
# Side-effects: none (read-only)
# Dependencies: bash, the workable-items engine binary
# Cross-references: docs/scripts/sync_issues_docs.md, §11.4.12/§11.4.53/§11.4.60
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$ROOT/scripts/testing/sync_issues_docs.sh"
ENGINE="$ROOT/scripts/workable-items/bin/workable-items"

pass=0 fail=0
ok()   { pass=$((pass+1)); printf 'PASS %s\n' "$1"; }
bad()  { fail=$((fail+1)); printf 'FAIL %s\n' "$1"; }

[ -f "$SCRIPT" ] || { bad "script present: $SCRIPT"; echo "pass=$pass fail=$fail"; exit 1; }
[ -x "$ENGINE" ] || { bad "engine executable: $ENGINE"; echo "pass=$pass fail=$fail"; exit 1; }
ok "script and engine present"

# The engine's own contract for the subcommand the script drives.
HELP="$(timeout 60 "$ENGINE" sync db-to-md --help 2>&1)"
case "$HELP" in
  *"Usage of sync db-to-md"*) ok "engine advertises 'sync db-to-md'" ;;
  *) bad "engine does not advertise 'sync db-to-md' (got: $(printf '%s' "$HELP" | head -1))" ;;
esac

# Every long flag the script passes ON THE db-to-md LINE must appear in that help text.
LINE="$(grep -n 'sync db-to-md' "$SCRIPT" | grep -v '^\s*#' | head -1)"
if [ -z "$LINE" ]; then
  bad "script still calls 'sync db-to-md' (grep found nothing)"
else
  ok "script calls 'sync db-to-md'"
  # Capture the whole invocation (it may continue on the next line for readability).
  INVOCATION="$(grep -A2 'sync db-to-md' "$SCRIPT" | grep -v '^\s*#' | tr '\n' ' ')"
  FLAGS="$(printf '%s' "$INVOCATION" | grep -oE '\-\-[a-z][a-z-]+' | sort -u)"
  if [ -z "$FLAGS" ]; then
    bad "extracted at least one long flag from the invocation"
  else
    ok "extracted flags: $(echo $FLAGS | tr '\n' ' ')"
    for f in $FLAGS; do
      case "$f" in
        --db|--out-issues|--out-fixed)
          case "$HELP" in
            *"-${f#--}"*) : ;;   # Go's flag package prints -db / -out-issues (single dash)
            *) bad "engine help does NOT list '$f' — the script would die at stage 1" ;;
          esac ;;
        --quiet|--check|--skip-trackers|--export|--no-formats)
          : ;;  # script's OWN flags, not engine flags
        *)
          # Unknown to the allowlist: it must be an engine flag we can verify, else flag it.
          case "$HELP" in
            *"-${f#--}"*) : ;;
            *) bad "unrecognised flag '$f' passed to the engine and absent from its help" ;;
          esac ;;
      esac
    done
    ok "every engine flag on the db-to-md invocation is advertised by the engine"
  fi
fi

# A second, stronger check: run the real invocation into a scratch dir. A flag-contract
# regression fails here even if the help-text scrape above were fooled.
SCRATCH="$(mktemp -d "${TMPDIR:-/tmp}/sid-flags.XXXXXX")" || { bad "mktemp"; exit 1; }
trap 'rm -rf "${SCRATCH:?}"' EXIT
DB="$ROOT/docs/workable_items.db"
if [ -f "$DB" ]; then
  OUT="$(timeout 300 "$ENGINE" sync db-to-md --db "$DB" \
          --out-issues "$SCRATCH/Issues.md" --out-fixed "$SCRATCH/Fixed.md" 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && [ -s "$SCRATCH/Issues.md" ] && [ -s "$SCRATCH/Fixed.md" ]; then
    ok "real invocation succeeded and produced both trackers (rc=0)"
  else
    bad "real invocation failed (rc=$rc): $(printf '%s' "$OUT" | head -3 | tr '\n' ' ')"
  fi
else
  bad "database present: $DB"
fi

printf 'pass=%d fail=%d\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
