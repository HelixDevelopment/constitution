#!/usr/bin/env bash
# Purpose:  Behavioural test for scripts/testing/sync_readme_export.sh — the README export regenerator §11.4.59
#           names (and which did not exist until 2026-12-04). The wrapper delegates to
#           scripts/testing/export_docs_formats.sh, so this suite stubs THAT dependency with a fixture the test
#           controls: what is under test is the wrapper's own logic (arg handling, readiness gating, and —
#           the point of the whole file — its refusal to trust the exporter's exit code).
#
# Usage:    bash tests/testing/test_sync_readme_export.sh
#           WRAPPER_UNDER_TEST=<path> bash tests/testing/test_sync_readme_export.sh   # mutate-and-prove
# Inputs:   scripts/testing/sync_readme_export.sh (or $WRAPPER_UNDER_TEST)
# Outputs:  one PASS/FAIL line per assertion + a total; exit 0 iff every assertion passed
# Side-effects: fixtures under a mktemp -d removed by a trap; the real README/exports are never touched
# Dependencies: bash, sed, touch, stat, mktemp. NO network, NO pandoc, NO weasyprint (the exporter is stubbed).
# Cross-references: docs/scripts/sync_readme_export.md, §11.4.59, §11.4.60, §11.4.18, §1.1
set -uo pipefail

REPO="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WRAPPER="${WRAPPER_UNDER_TEST:-$REPO/scripts/testing/sync_readme_export.sh}"
[ -f "$WRAPPER" ] || { printf 'FATAL: %s missing\n' "$WRAPPER"; exit 1; }

W="$(mktemp -d "${TMPDIR:-/tmp}/sync-readme-export-test.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected [$3], got [$2])"; fi; }
has()   { case "$2" in *"$3"*) ok "$1" ;; *) bad "$1 (output lacks [$3]: $(printf '%s' "$2" | head -c 300))" ;; esac; }
nhas()  { case "$2" in *"$3"*) bad "$1 (output wrongly contains [$3])" ;; *) ok "$1" ;; esac; }

# --- fixture -----------------------------------------------------------------
# A fake project root: a README.md, plus a STUB export_docs_formats.sh whose behaviour the case selects:
#   ok     -> writes README.html + README.pdf (both clearly non-degenerate)
#   fail   -> exits 1 having produced nothing
#   silent -> exits 0 having produced nothing      <- the "silently green" trap
# Every call is appended to $STUB_LOG so invocation counts are assertable.
mkfix() {
    local d="$1"
    mkdir -p "$d/scripts/testing"
    cat >"$d/scripts/testing/export_docs_formats.sh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${STUB_LOG:?stub exporter: STUB_LOG unset}"
root=""; prev=""
for a in "$@"; do [ "$prev" = "--root" ] && root="$a"; prev="$a"; done
case "${STUB_MODE:-ok}" in
    fail)   exit 1 ;;
    silent) exit 0 ;;
esac
[ -n "$root" ] || exit 2
fill() { # fill FILE WIDTH LINES TSV-ish filler
    local f="$1" w="$2" n="$3" i=0
    : >"$f"
    while [ "$i" -lt "$n" ]; do
        printf '<html><body>README export fixture line %04d -- filler content padding\n' "$i" >>"$f"
        i=$((i+1))
    done
}
fill "$root/README.html" 0 60
fill "$root/README.pdf" 0 60
printf '%%PDF-1.4\n' | cat - "$root/README.pdf" >"$root/README.pdf.t" && mv "$root/README.pdf.t" "$root/README.pdf"
exit 0
STUB
    chmod +x "$d/scripts/testing/export_docs_formats.sh"
    printf '# Fixture README\n\nBody text for the export fixture.\n' >"$d/README.md"
    touch -d '2020-01-01T00:00:00Z' "$d/README.md"
}
run() { OUT="$(STUB_LOG="$1/log/calls" STUB_MODE="${STUB_MODE:-ok}" bash "$WRAPPER" "${@:2}" 2>&1)"; RC=$?; }
fresh() { local d="$1" m="${2:-ok}"; mkfix "$d"; mkdir -p "$d/log"; : >"$d/log/calls"; STUB_MODE="$m"; }

# --- 1. --check: a missing README.html is named, exit 1 ----------------------
F1="$W/f1"; fresh "$F1"
touch -d '2026-01-01T00:00:00Z' "$F1/README.pdf"       # pdf present, html absent
run "$F1" --root "$F1" --check
check "1a --check with no README.html exits 1" "$RC" "1"
has   "1b the message names the missing README.html" "$OUT" "README.html is missing"

# --- 2. --check: an OLDER sibling is stale, exit 1 ---------------------------
F2="$W/f2"; fresh "$F2"
touch -d '2024-01-01T00:00:00Z' "$F2/README.md"
touch -d '2020-01-01T00:00:00Z' "$F2/README.html"      # older than README.md
touch -d '2026-01-01T00:00:00Z' "$F2/README.pdf"
run "$F2" --root "$F2" --check
check "2a --check with a stale README.html exits 1" "$RC" "1"
has   "2b the message names staleness, not a missing file" "$OUT" "README.html is older than README.md"
nhas  "2c a stale file is not misreported as missing" "$OUT" "README.html is missing"

# --- 3. --check: both siblings newer than README.md, exit 0 ------------------
F3="$W/f3"; fresh "$F3"
touch -d '2024-01-01T00:00:00Z' "$F3/README.html"
touch -d '2024-01-01T00:00:00Z' "$F3/README.pdf"
run "$F3" --root "$F3" --check
check "3a --check with current siblings exits 0" "$RC" "0"
has   "3b it reports that the exports are current" "$OUT" "current"

# --- 4. default mode: exporter called once, exports produced and current -----
F4="$W/f4"; fresh "$F4"
run "$F4" --root "$F4"
check "4a default mode exits 0" "$RC" "0"
check "4b the exporter is invoked exactly once" "$(wc -l <"$F4/log/calls" | tr -d ' ')" "1"
case "$(cat "$F4/log/calls")" in *"--root $F4"*) ok "4c the exporter is given the project root" ;;
    *) bad "4c the exporter was not handed the root ($(cat "$F4/log/calls"))" ;; esac
for ext in html pdf; do
    if [ -f "$F4/README.$ext" ]; then ok "4d README.$ext exists after the run"
    else bad "4d README.$ext was not produced"; fi
    if [ "$(stat -c%s "$F4/README.$ext")" -gt 1000 ]; then ok "4e README.$ext is non-degenerate ($(stat -c%s "$F4/README.$ext") bytes)"
    else bad "4e README.$ext is degenerate ($(stat -c%s "$F4/README.$ext") bytes)"; fi
    if [ "$F4/README.$ext" -nt "$F4/README.md" ]; then ok "4f README.$ext is newer than README.md"
    else bad "4f README.$ext is not newer than README.md"; fi
done
run "$F4" --root "$F4" --check
check "4g the run leaves the project in --check-clean state" "$RC" "0"

# --- 5. exporter fails: the wrapper must fail and say so ---------------------
F5="$W/f5"; fresh "$F5" fail
run "$F5" --root "$F5"
[ "$RC" -ne 0 ] && ok "5a a failing exporter makes the wrapper exit non-zero (got $RC)" \
                || bad "5a the wrapper exited 0 after the exporter failed"
has  "5b the failure is reported as an exporter failure" "$OUT" "export_docs_formats.sh failed"
nhas "5c a failing exporter is never reported as success" "$OUT" "README exports regenerated"

# --- 6. exporter exits 0 but produces NOTHING: the wrapper must FAIL ---------
F6="$W/f6"; fresh "$F6" silent
run "$F6" --root "$F6"
[ "$RC" -ne 0 ] && ok "6a exit-0 exporter that produced nothing still fails the wrapper (got $RC)" \
                || bad "6a the wrapper trusted the exporter's exit code (silently green)"
has  "6b the missing artefact is named" "$OUT" "README.html was not produced"
nhas "6c nothing is reported as regenerated" "$OUT" "README exports regenerated"

# --- 6d. degenerate output (under 1000 bytes) is refused --------------------
F6D="$W/f6d"; fresh "$F6D"
cat >"$F6D/scripts/testing/export_docs_formats.sh" <<'STUB'
#!/usr/bin/env bash
root=""; prev=""
for a in "$@"; do [ "$prev" = "--root" ] && root="$a"; prev="$a"; done
printf 'tiny\n' >"$root/README.html"; printf 'tiny\n' >"$root/README.pdf"; exit 0
STUB
run "$F6D" --root "$F6D"
[ -f "$F6D/README.html" ] || bad "6f fixture sanity: the degenerate stub ran"
[ "$RC" -ne 0 ] && ok "6d degenerate exports fail the wrapper (got $RC)" || bad "6d a 5-byte export was accepted"
has  "6e the degenerate size is reported" "$OUT" "degenerate"

# --- 7. usage errors --------------------------------------------------------
F7="$W/f7"; fresh "$F7"
OUT="$(bash "$WRAPPER" --root "$W/nowhere" 2>&1)"; RC=$?
check "7a a missing README.md exits 2" "$RC" "2"
has  "7b the missing README.md is named" "$OUT" "README.md not found"
bash "$WRAPPER" --root "$F7" --nonsense >/dev/null 2>&1; RC=$?
check "7c an unknown flag exits 2" "$RC" "2"
OUT="$(bash "$WRAPPER" --help 2>&1)"; RC=$?
check "7d --help exits 0" "$RC" "0"
has  "7e --help prints usage" "$OUT" "sync_readme_export.sh"
has  "7f --help documents --check" "$OUT" "--check"

# --- 8. --check writes nothing ---------------------------------------------
F8="$W/f8"; fresh "$F8"
touch -d '2024-01-01T00:00:00Z' "$F8/README.html"
touch -d '2024-01-01T00:00:00Z' "$F8/README.pdf"
snap() { ( cd "$1" && find . -type f -printf '%p %T@ %s\n' | sort ); }
before="$(snap "$F8")"
run "$F8" --root "$F8" --check
run "$F8" --root "$F8" --check          # twice: a write on either pass is caught
after="$(snap "$F8")"
check "8a --check leaves the tree byte- and mtime-identical" "$after" "$before"
check "8b --check never invokes the exporter" "$(wc -l <"$F8/log/calls" | tr -d ' ')" "0"

# --- 9. the suite is load-bearing: mutate a COPY of the wrapper -------------
# Two mutations, each targeting one load-bearing decision the cases above police:
#   M1  --check always succeeds (drops the readiness gate)          -> cases 1/2 must notice
#   M2  the post-export verification loop is deleted               -> case 6 must notice
if [ -z "${WRAPPER_NO_MUTATION:-}" ]; then
    MUT="$W/mutants"; mkdir -p "$MUT"
    cp "$WRAPPER" "$MUT/m1.sh"
    # remove the readiness gate's "bad=1" bookkeeping and exit 1 so --check always says fine
    sed -i 's/^        bad=1$/        :/; s/^    exit 1$/    :/' "$MUT/m1.sh"
    sed -i 's/^    \[ "\$bad" -eq 0 \].*$/    say "README exports current (mutant)"; exit 0/' "$MUT/m1.sh"
    cp "$WRAPPER" "$MUT/m2.sh"
    # delete the verify-after-export block (from its comment to the final say/exit)
    sed -i '/^# Verify the wrapper actually achieved its contract/d; /^md="\$ROOT\/README.md"$/d; /^for ext in html pdf; do$/,$d' "$MUT/m2.sh"
    printf 'say "README exports regenerated (mutant)"\nexit 0\n' >>"$MUT/m2.sh"

    for m in m1 m2; do
        chmod +x "$MUT/$m.sh"
        mout="$(WRAPPER_UNDER_TEST="$MUT/$m.sh" WRAPPER_NO_MUTATION=1 bash "${BASH_SOURCE[0]}" 2>&1)"; mrc=$?
        msum="$(printf '%s\n' "$mout" | grep -c '^FAIL ')"
        if [ "$mrc" -ne 0 ] && [ "$msum" -gt 0 ]; then
            ok "9 $m mutation is CAUGHT (${msum} assertion(s) fail, exit $mrc)"
        else
            bad "9 $m mutation survived — the suite does not constrain the wrapper (exit $mrc, ${msum} FAILs)"
        fi
        printf '     %s: %s\n' "$m" "$(printf '%s\n' "$mout" | grep '^FAIL ' | head -3 | tr '\n' ';')"
    done
fi

printf '\ntotal: PASS=%d FAIL=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] && { printf 'RESULT: PASS\n'; exit 0; } || { printf 'RESULT: FAIL\n'; exit 1; }
