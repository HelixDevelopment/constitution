#!/usr/bin/env bash
# Purpose:  Concurrency + write-failure test for scripts/testing/update_readme_doc_links.sh and the
#           README refresh inside doc_revision_bump.sh (CON-PENDING-V74-README-ROW-BUMP). Root cause it
#           guards: the generator wrote README with an unlocked `cat "$NEW" >"$README"`, so two parallel
#           runs truncated or doubled the table while exiting 0.
# Usage:    bash tests/testing/test_update_readme_doc_links_concurrency.sh
# Inputs:   scripts/testing/update_readme_doc_links.sh, scripts/testing/doc_revision_bump.sh, README.md
# Outputs:  PASS/FAIL lines + total; exit 0 iff all pass
# Side-effects: writes only inside a mktemp -d fixture removed by the trap
# Dependencies: bash, flock, awk, cmp, mktemp, cp
# Cross-references: docs/scripts/update_readme_doc_links.md, §11.4.57, §11.4.212, §11.4.224
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
W="$(mktemp -d "${TMPDIR:-/tmp}/readme-conc-test.XXXXXX")" || exit 1
trap 'chmod -R u+w "${W:?}" 2>/dev/null; rm -rf "${W:?}"' EXIT
pass=0 fail=0
ok()  { pass=$((pass+1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail+1)); printf 'FAIL %s\n' "$1"; }
check() { if [ "${2:-}" = "${3:-}" ]; then ok "$1"; else bad "$1 (expected [${3:-}], got [${2:-}])"; fi; }

R="$W/r"; mkdir -p "$R/scripts/testing" "$R/docs"
for f in update_readme_doc_links.sh doc_revision_bump.sh pi_frontmatter.py; do cp "$ROOT/scripts/testing/$f" "$R/scripts/testing/$f"; done
# Copy of the REAL README so the table is realistic; the markers must be present in it.
cp "$ROOT/README.md" "$R/README.md"
for d in CONTINUATION Issues Fixed Issues_Summary Fixed_Summary; do
    printf '# %s\n\n| Field | Value |\n| --- | --- |\n| Revision | 5 |\n| Last modified | 2026-12-03T19:00:00Z |\n\nBody.\n' "$d" >"$R/docs/$d.md"
done
GEN="$R/scripts/testing/update_readme_doc_links.sh"
bash "$GEN" --quiet >/dev/null 2>&1
cp "$R/README.md" "$W/README.expected"
B="$(grep -c 'doc-link-section:begin' "$R/README.md")"; check "fixture README has exactly one begin marker" "$B" "1"
LINES="$(wc -l <"$R/README.md")"

# --- 1. parallel generators, README made stale first so every run really writes ---------------------
bad_runs=0 bad_rc=0
for round in 1 2 3; do
    sed -i 's/| CONTINUATION | [^|]* | [0-9]* |/| CONTINUATION | x | 1 |/' "$R/README.md"
    pids=()
    for i in 1 2 3 4 5 6 7 8; do ( bash "$GEN" --quiet >/dev/null 2>&1; echo $? >"$W/rc.$round.$i" ) & pids+=($!); done
    wait "${pids[@]}"
    cmp -s "$R/README.md" "$W/README.expected" || bad_runs=$((bad_runs+1))
    for i in 1 2 3 4 5 6 7 8; do [ "$(cat "$W/rc.$round.$i")" = "0" ] || bad_rc=$((bad_rc+1)); done
done
check "8 parallel generators x3 rounds: README always byte-equal to the serial result" "$bad_runs" "0"
check "all parallel generator exits are 0" "$bad_rc" "0"
check "no temp file left next to README" "$(ls -A "$R" | grep -c '^\.README\.new\.')" "0"

# --- 2. parallel bumps of different docs ---------------------------------------------------------
sed -i 's/| CONTINUATION | [^|]* | [0-9]* |/| CONTINUATION | x | 1 |/' "$R/README.md"
pids=()
for d in CONTINUATION Issues Fixed Issues_Summary Fixed_Summary; do
    ( bash "$R/scripts/testing/doc_revision_bump.sh" --force "$R/docs/$d.md" >/dev/null 2>&1; echo $? >"$W/brc.$d" ) & pids+=($!)
done
wait "${pids[@]}"
badb=0; for d in CONTINUATION Issues Fixed Issues_Summary Fixed_Summary; do [ "$(cat "$W/brc.$d")" = "0" ] || badb=$((badb+1)); done
check "5 parallel bumps: all exit 0" "$badb" "0"
check "after parallel bumps README has one begin marker" "$(grep -c 'doc-link-section:begin' "$R/README.md")" "1"
check "after parallel bumps README line count unchanged (not doubled/truncated)" "$(wc -l <"$R/README.md")" "$LINES"
bash "$GEN" --check --quiet >/dev/null 2>&1; check "after parallel bumps README equals a fresh generation" "$?" "0"

# --- 3. write failure is loud ---------------------------------------------------------------------
sed -i 's/| CONTINUATION | [^|]* | [0-9]* |/| CONTINUATION | x | 1 |/' "$R/README.md"
cp "$R/README.md" "$W/README.ro"; chmod 444 "$R/README.md"
out="$(bash "$GEN" 2>&1)"; rc=$?
check "read-only README: generator exits non-zero" "$([ "$rc" -ne 0 ] && echo nonzero || echo zero)" "nonzero"
check "read-only README: no success line printed" "$(printf '%s' "$out" | grep -c 'wrote ')" "0"
check "read-only README left unchanged" "$(cmp -s "$R/README.md" "$W/README.ro" && echo same || echo changed)" "same"
bash "$R/scripts/testing/doc_revision_bump.sh" --force "$R/docs/CONTINUATION.md" >"$W/bump.out" 2>&1; brc=$?
check "bump with unwritable README exits non-zero" "$([ "$brc" -ne 0 ] && echo nonzero || echo zero)" "nonzero"
check "bump does not claim the README refreshed" "$(grep -c 'README doc-link rows refreshed' "$W/bump.out")" "0"
chmod 644 "$R/README.md"

# --- 4. lock timeout is loud ---------------------------------------------------------------------
( exec 8<"$R"; flock 8; sleep 6 ) & holder=$!
sleep 1
out="$(README_LOCK_WAIT=1 bash "$GEN" 2>&1)"; rc=$?
check "held lock: generator exits 2 after the bounded wait" "$rc" "2"
check "held lock: message names the timeout" "$(printf '%s' "$out" | grep -c 'timed out waiting')" "1"
wait "$holder" 2>/dev/null

printf '\ntotal: PASS=%d FAIL=%d\n' "$pass" "$fail"
if [ "$fail" -eq 0 ]; then printf 'RESULT: PASS\n'; exit 0; else printf 'RESULT: FAIL\n'; exit 1; fi
