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


# --- 5. partial writes never reach README (D1) ------------------------------------------------------
stale() { sed -i 's/| CONTINUATION | [^|]* | [0-9]* |/| CONTINUATION | x | 1 |/' "$R/README.md"; }
same() { cmp -s "$1" "$2" && echo same || echo changed; }
# 5a. real repro: file-size limit with SIGXFSZ ignored, through the bump.
stale; cp "$R/README.md" "$W/README.ref"
( trap '' XFSZ; ulimit -f 20; bash "$R/scripts/testing/doc_revision_bump.sh" --force "$R/docs/CONTINUATION.md" >"$W/xfsz.out" 2>&1; echo $? >"$W/xfsz.rc" )
check "ulimit -f: bump exits 1" "$(cat "$W/xfsz.rc")" "1"
check "ulimit -f: README byte-identical" "$(same "$R/README.md" "$W/README.ref")" "same"
check "ulimit -f: no success claimed" "$(grep -c 'README doc-link rows refreshed' "$W/xfsz.out")" "0"
# 5b. awk stubs: one fails outright, one truncates and exits 0.
mkdir -p "$W/stub"; REALAWK="$(command -v awk)"
printf '#!/bin/sh\ncase "$*" in *sec=*) %s "$@" | head -n 20; exit 1;; esac\nexec %s "$@"\n' "$REALAWK" "$REALAWK" >"$W/stub/awk"
chmod +x "$W/stub/awk"
stale; cp "$R/README.md" "$W/README.ref"
out="$(PATH="$W/stub:$PATH" bash "$GEN" 2>&1)"; rc=$?
check "failing awk: generator exits 1" "$rc" "1"
check "failing awk: README unchanged" "$(same "$R/README.md" "$W/README.ref")" "same"
# complete output but a failing status: the status alone must stop the write
printf '#!/bin/sh\ncase "$*" in *sec=*) %s "$@"; exit 1;; esac\nexec %s "$@"\n' "$REALAWK" "$REALAWK" >"$W/stub/awk"
out="$(PATH="$W/stub:$PATH" bash "$GEN" 2>&1)"; rc=$?
check "awk fails after complete output: generator exits 1" "$rc" "1"
check "awk fails after complete output: README unchanged" "$(same "$R/README.md" "$W/README.ref")" "same"
# truncated tail (both markers kept) with status 0: only the completeness check can stop it
printf '#!/bin/sh\ncase "$*" in *sec=*) %s "$@" | head -n -5; exit 0;; esac\nexec %s "$@"\n' "$REALAWK" "$REALAWK" >"$W/stub/awk"
out="$(PATH="$W/stub:$PATH" bash "$GEN" 2>&1)"; rc=$?
check "truncating awk (rc 0): generator exits 1 (completeness check)" "$rc" "1"
check "truncating awk: README unchanged" "$(same "$R/README.md" "$W/README.ref")" "same"
check "truncating awk: no success line" "$(printf '%s' "$out" | grep -c 'wrote ')" "0"
rm -f "$W/stub/awk"
# 5c. mv fails -> README unchanged, exit 1.
printf '#!/bin/sh\nexit 1\n' >"$W/stub/mv"; chmod +x "$W/stub/mv"
out="$(PATH="$W/stub:$PATH" bash "$GEN" 2>&1)"; rc=$?
check "failing mv: exit 1" "$rc" "1"
check "failing mv: README unchanged" "$(same "$R/README.md" "$W/README.ref")" "same"
check "failing mv: no temp file left" "$(ls -A "$R" | grep -c '^\.README\.new\.')" "0"
rm -f "$W/stub/mv"
# 5d. directory not writable -> temp file cannot be made -> exit 1.
chmod 555 "$R"; out="$(bash "$GEN" 2>&1)"; rc=$?; chmod 755 "$R"
check "read-only directory: exit 1" "$rc" "1"
check "read-only directory: README unchanged" "$(same "$R/README.md" "$W/README.ref")" "same"

# --- 6. symlinked README (D3) -----------------------------------------------------------------------
mv "$R/README.md" "$W/real-README.md"; ln -s "$W/real-README.md" "$R/README.md"
bash "$GEN" --quiet >/dev/null 2>&1; rc=$?
check "symlinked README: exit 0" "$rc" "0"
check "symlinked README: still a symlink" "$([ -L "$R/README.md" ] && echo link || echo file)" "link"
stale_t() { sed -i 's/| CONTINUATION | [^|]* | [0-9]* |/| CONTINUATION | x | 1 |/' "$W/real-README.md"; }
stale_t; bash "$GEN" --quiet >/dev/null 2>&1
check "symlinked README: still a symlink after a real rewrite" "$([ -L "$R/README.md" ] && echo link || echo file)" "link"
bash "$GEN" --check --quiet >/dev/null 2>&1; check "symlinked README: target refreshed (fresh per --check)" "$?" "0"
rm -f "$R/README.md"; mv "$W/real-README.md" "$R/README.md"

# --- 7. lock / option messages (D4) -----------------------------------------------------------------
out="$(README_LOCK_WAIT=abc bash "$GEN" 2>&1)"; rc=$?
check "non-numeric README_LOCK_WAIT: exit 2" "$rc" "2"
check "non-numeric README_LOCK_WAIT: not reported as a timeout" "$(printf '%s' "$out" | grep -c 'timed out')" "0"
printf '#!/bin/sh\nexit 0\n' >/dev/null
mkdir -p "$W/noflock"; for t in bash awk sed cat cmp chmod mv mktemp rm wc tr dirname readlink grep find sort head date; do p="$(command -v $t)"; [ -n "$p" ] && ln -sf "$p" "$W/noflock/$t"; done
out="$(PATH="$W/noflock" "$(command -v bash)" "$GEN" 2>&1)"; rc=$?
check "flock missing: exit 2" "$rc" "2"
check "flock missing: says so, not 'timed out'" "$(printf '%s' "$out" | grep -c 'flock not found')" "1"

# --- 8. behaviours that kill generator mutants (D2) ------------------------------------------------
# 8a. lock taken late (just before the write) would lose an edit made while we waited.
stale
( exec 8<"$R"; flock 8; sleep 3; printf 'HOLDER-LINE\n' >>"$R/README.md" ) & holder=$!
sleep 1
README_LOCK_WAIT=20 bash "$GEN" --quiet >/dev/null 2>&1; rc=$?
wait "$holder"
check "edit made under the lock before we got it is preserved (lock covers the read)" "$(grep -c '^HOLDER-LINE$' "$R/README.md")" "1"
bash "$GEN" --check --quiet >/dev/null 2>&1; check "…and the row was still refreshed (fresh per --check)" "$?" "0"
# 8b. atomic rename (new inode) and mode preserved.
stale; chmod 640 "$R/README.md"; ino1="$(stat -c %i "$R/README.md")"
bash "$GEN" --quiet >/dev/null 2>&1
check "README replaced by rename (new inode)" "$([ "$(stat -c %i "$R/README.md")" != "$ino1" ] && echo new || echo same)" "new"
check "README mode preserved (640)" "$(stat -c %a "$R/README.md")" "640"
chmod 644 "$R/README.md"
# 8c. bump: generator rc=3 is reported, not an error.
printf '#!/usr/bin/env bash\nexit 3\n' >"$R/scripts/testing/update_readme_doc_links.sh"
bash "$R/scripts/testing/doc_revision_bump.sh" --force "$R/docs/CONTINUATION.md" >"$W/rc3.out" 2>&1; rc=$?
check "bump with generator rc=3: exit 0" "$rc" "0"
check "bump with generator rc=3: says a document lacks a header" "$(grep -c 'lacks a §11.4.44 header' "$W/rc3.out")" "1"
cp "$ROOT/scripts/testing/update_readme_doc_links.sh" "$R/scripts/testing/update_readme_doc_links.sh"


# --- 9. round-4: valid READMEs are accepted; every command status counts ---------------------------
R2="$W/r2"; mkdir -p "$R2/scripts/testing" "$R2/docs"; cp "$R/scripts/testing/update_readme_doc_links.sh" "$R2/scripts/testing/"
cp "$R"/docs/*.md "$R2/docs/"; G2="$R2/scripts/testing/update_readme_doc_links.sh"
# 9a. no marker block, no trailing newline -> appended, exit 0, a real block appears.
printf '# Readme\n\nNo block here and no final newline' >"$R2/README.md"
bash "$G2" --quiet >/dev/null 2>&1; rc=$?
check "no block + no trailing newline: exit 0" "$rc" "0"
check "no block + no trailing newline: block appended" "$(grep -cxF '<!-- doc-link-section:begin -->' "$R2/README.md")" "1"
check "no block + no trailing newline: original text kept" "$(grep -c 'No block here and no final newline' "$R2/README.md")" "1"
# 9b. no block, trailing newline (regression guard for the other half of the EXPECT rule).
printf '# Readme\n\nNo block here\n' >"$R2/README.md"
bash "$G2" --quiet >/dev/null 2>&1; check "no block + trailing newline: exit 0" "$?" "0"
# 9c. both markers mentioned inline in prose, no real block -> append branch, exit 0.
printf '# Readme\n\nThe generator uses `<!-- doc-link-section:begin -->` and `<!-- doc-link-section:end -->` markers.\n' >"$R2/README.md"
bash "$G2" --quiet >/dev/null 2>&1; rc=$?
check "inline marker mentions only: exit 0" "$rc" "0"
check "inline marker mentions only: one real block appended" "$(grep -cxF '<!-- doc-link-section:begin -->' "$R2/README.md")" "1"
check "inline marker mentions only: prose kept" "$(grep -c 'The generator uses' "$R2/README.md")" "1"
bash "$G2" --check --quiet >/dev/null 2>&1; check "…and a second run is a no-op" "$?" "0"
# 9d. killed `cat` of the row list (status of a non-last command) -> exit 1, README identical.
stale; cp "$R/README.md" "$W/README.ref"
# (cat prints every row and then dies: the section is complete, so only the command's own status can stop the run)
printf '#!/bin/sh\ncase "$*" in *rows.txt*) /bin/cat "$@"; kill -9 $$;; esac\nexec /bin/cat "$@"\n' >"$W/stub/cat"; chmod +x "$W/stub/cat"
out="$(PATH="$W/stub:$PATH" bash "$GEN" 2>&1)"; rc=$?
check "killed cat of the rows: generator exits 1" "$rc" "1"
check "killed cat of the rows: README identical" "$(same "$R/README.md" "$W/README.ref")" "same"
check "killed cat of the rows: no success line" "$(printf '%s' "$out" | grep -c 'wrote ')" "0"
rm -f "$W/stub/cat"
# 9e. marker-count check: right line count, but the end marker mangled (small fixture so nothing else can explain the refusal).
printf '# R\n\n<!-- doc-link-section:begin -->\nold\n<!-- doc-link-section:end -->\n\ntail\n' >"$R2/README.md"; cp "$R2/README.md" "$W/README2.ref"
printf '#!/bin/sh\ncase "$*" in *sec=*) %s "$@" | sed "s/doc-link-section:end/doc-link-section:XXX/"; exit 0;; esac\nexec %s "$@"\n' "$REALAWK" "$REALAWK" >"$W/stub/awk"; chmod +x "$W/stub/awk"
out="$(PATH="$W/stub:$PATH" bash "$G2" 2>&1)"; rc=$?
check "mangled end marker with correct line count: exit 1" "$rc" "1"
check "mangled end marker: message says incomplete" "$(printf '%s' "$out" | grep -c 'incomplete')" "1"
check "mangled end marker: README identical" "$(same "$R2/README.md" "$W/README2.ref")" "same"
rm -f "$W/stub/awk"
# 9f. byte-equality of the copy: the copy written to the temp file differs from the rendered file.
printf '#!/bin/sh\ncase "$*" in *README.new*) /bin/cat "$@" | head -n -3; exit 0;; esac\nexec /bin/cat "$@"\n' >"$W/stub/cat"; chmod +x "$W/stub/cat"
PATH="$W/stub:$PATH" bash "$GEN" >/dev/null 2>&1; rc=$?
check "short copy (cat status 0): exit 1" "$rc" "1"
check "short copy: README identical" "$(same "$R/README.md" "$W/README.ref")" "same"
# 9g. append status honoured: cat of README prints everything but dies with status 137 (no-block README).
printf '# Readme\n\nplain\n' >"$R2/README.md"; cp "$R2/README.md" "$W/README2.ref"
printf '#!/bin/sh\ncase "$*" in *README.md*) /bin/cat "$@"; kill -9 $$;; esac\nexec /bin/cat "$@"\n' >"$W/stub/cat"; chmod +x "$W/stub/cat"
PATH="$W/stub:$PATH" bash "$G2" >/dev/null 2>&1; rc=$?
check "append: failing cat status stops the run (exit 1)" "$rc" "1"
check "append: README identical" "$(same "$R2/README.md" "$W/README2.ref")" "same"
rm -f "$W/stub/cat"

printf '\ntotal: PASS=%d FAIL=%d\n' "$pass" "$fail"
if [ "$fail" -eq 0 ]; then printf 'RESULT: PASS\n'; exit 0; else printf 'RESULT: FAIL\n'; exit 1; fi
