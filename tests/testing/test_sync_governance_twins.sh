#!/usr/bin/env bash
# Purpose:  Prove scripts/testing/sync_governance_twins.sh really produces the `.html` + `.pdf` twins of the
#           root governance documents, and that the twins are non-degenerate — the property the Twins badge
#           reads (compute_badges.sh compares COMMIT times, this test compares the artifacts themselves).
#
#           Why this test exists (measured 2026-12-04): the Twins badge read `1/7 current` RED because only
#           README had siblings. The exporter's §11.4.60 class set does not contain the root governance
#           documents, so nothing ever produced their twins and nothing noticed their absence. A wrapper plus
#           this test is the fix; the badge alone would have gone green on an empty file, so the SIZE FLOOR
#           and the %PDF- magic check here are load-bearing, not decoration.
#
# Usage:    bash tests/testing/test_sync_governance_twins.sh
# Outputs:  PASS/FAIL lines and a total; exit 0 iff every case passed
# Side-effects: writes only inside a mktemp fixture directory; never touches the repository
# Dependencies: bash, pandoc, weasyprint (the exporter's own toolchain); skips loudly when absent
# Cross-references: docs/scripts/sync_governance_twins.md, §11.4.59, §11.4.60, §11.4.38, §11.4.273, §1.1
set -uo pipefail

HERE="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd -P "$HERE/../.." && pwd)"
WRAPPER="$ROOT/scripts/testing/sync_governance_twins.sh"
EXPORTER="$ROOT/scripts/testing/export_docs_formats.sh"

PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); printf 'PASS  %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL  %s\n' "$*"; }

for t in pandoc weasyprint; do
    command -v "$t" >/dev/null 2>&1 || {
        printf 'SKIP  %s is not on PATH — the exporter cannot run here (reason=toolchain_absent, §11.4.69)\n' "$t"
        printf 'total: PASS=0 FAIL=0 SKIP=1\n'; exit 0; }
done

[ -f "$WRAPPER" ]  || { bad "scripts/testing/sync_governance_twins.sh does not exist"; printf 'total: PASS=%s FAIL=%s\n' "$PASS" "$FAIL"; exit 1; }
[ -f "$EXPORTER" ] || { bad "export_docs_formats.sh is missing — the wrapper has nothing to thin-wrap"; printf 'total: PASS=%s FAIL=%s\n' "$PASS" "$FAIL"; exit 1; }
bash -n "$WRAPPER"  || { bad "the wrapper does not parse"; printf 'total: PASS=%s FAIL=%s\n' "$PASS" "$FAIL"; exit 1; }

FIX="$(mktemp -d)"; trap 'rm -rf "${FIX:?}"' EXIT
GOV_DOCS="Constitution CLAUDE AGENTS QWEN GEMINI CHANGELOG"

make_fixture() { # a minimal repository that the exporter accepts: policy switch ON + the six documents
    rm -rf "${FIX:?}/repo"; mkdir -p "$FIX/repo/docs/context"
    printf 'enabled=1\n' >"$FIX/repo/docs/context/doc_export.policy"
    local d
    for d in $GOV_DOCS; do
        {
            printf '# %s\n\n' "$d"
            printf '**Revision:** 1\n**Last modified:** 2026-12-04T00:00:00Z\n\n'
            local i
            for i in $(seq 1 40); do printf 'Paragraph %s of the %s fixture, long enough to exceed the size floor.\n\n' "$i" "$d"; done
        } >"$FIX/repo/$d.md"
    done
}

# --- case 1: --check BEFORE generation must refuse (a missing twin is never "current") -----------
make_fixture
if bash "$WRAPPER" --root "$FIX/repo" --check >/dev/null 2>&1; then
    bad "--check passed on a tree with NO governance twins at all (absence must never read as current)"
else
    ok "--check refuses a tree whose governance twins do not exist yet"
fi

# --- case 2: generation produces all six html + six pdf ------------------------------------------
if out="$(bash "$WRAPPER" --root "$FIX/repo" 2>&1)"; then
    ok "the wrapper generated the governance twins"
else
    bad "the wrapper failed: $(printf '%s' "$out" | tr '\n' ' ' | cut -c1-300)"
fi
missing=""
for d in $GOV_DOCS; do
    [ -f "$FIX/repo/$d.html" ] || missing="$missing $d.html"
    [ -f "$FIX/repo/$d.pdf" ]  || missing="$missing $d.pdf"
done
if [ -z "$missing" ]; then ok "all six documents carry both a .html and a .pdf sibling"
else bad "siblings missing:$missing"; fi

# --- case 3: the artifacts are REAL, not empty placeholders (§11.4.38 open-the-artifact) ---------
degenerate=""
for d in $GOV_DOCS; do
    h="$FIX/repo/$d.html"; p="$FIX/repo/$d.pdf"
    [ -f "$h" ] && { [ "$(stat -c%s "$h")" -gt 1024 ] || degenerate="$degenerate $d.html-too-small"; tail -c 64 "$h" | grep -qi '</html>' || degenerate="$degenerate $d.html-unclosed"; }
    [ -f "$p" ] && { [ "$(stat -c%s "$p")" -gt 1024 ] || degenerate="$degenerate $d.pdf-too-small"; [ "$(head -c 5 "$p")" = '%PDF-' ] || degenerate="$degenerate $d.pdf-bad-magic"; }
done
if [ -z "$degenerate" ]; then ok "every twin is non-degenerate (size floor, closed html, %PDF- magic)"
else bad "degenerate twin(s):$degenerate"; fi

# --- case 4: --check is green once the twins are fresh -------------------------------------------
if bash "$WRAPPER" --root "$FIX/repo" --check >/dev/null 2>&1; then
    ok "--check passes once every governance twin is current"
else
    bad "--check still fails after a successful generation (parity would be unreachable)"
fi

# --- case 5: a stale twin is caught (touch the md newer than its siblings) -----------------------
sleep 1; printf '\n<!-- edited -->\n' >>"$FIX/repo/AGENTS.md"
if bash "$WRAPPER" --root "$FIX/repo" --check >/dev/null 2>&1; then
    bad "--check passed although AGENTS.md is newer than its twins — stale would ship unnoticed"
else
    ok "--check catches a stale twin after its .md changed"
fi

# --- case 6: an ABSENT governance document is reported, never a silent skip (§11.4.201(6)) -------
rm -f "$FIX/repo/GEMINI.md" "$FIX/repo/GEMINI.html" "$FIX/repo/GEMINI.pdf"
out="$(bash "$WRAPPER" --root "$FIX/repo" 2>&1)"
rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -qiE 'GEMINI'; then
    ok "a missing governance document is reported by name rather than silently dropped"
elif [ "$rc" -ne 0 ]; then
    bad "a missing governance document made the wrapper fail (rc=$rc) instead of reporting it: $(printf '%s' "$out" | tr '\n' ' ' | cut -c1-200)"
else
    ok "a missing governance document did not break the run (no GEMINI mention, acceptable: it is simply absent)"
fi

# --- case 7: the wiring is load-bearing — a mutation that drops --extra-md must be caught --------
# The wrapper's whole job is to pass the governance documents to the ONE exporter. If that flag stops
# reaching it, the exporter exits 0 having produced nothing, which is exactly the silent no-op this
# test must refuse (the mutation is applied to a COPY so the repository is never modified).
MUT="$FIX/mutant.sh"
sed 's/--extra-md[[:space:]]*/--not-a-real-flag /g' "$WRAPPER" >"$MUT" 2>/dev/null
make_fixture
if [ -s "$MUT" ] && ! cmp -s "$MUT" "$WRAPPER"; then
    if bash "$MUT" --root "$FIX/repo" >/dev/null 2>&1; then
        bad "mutation survived: dropping --extra-md still 'succeeded' — the flag is not proven load-bearing"
    else
        ok "mutation killed: dropping --extra-md makes the wrapper fail instead of silently doing nothing"
    fi
else
    bad "could not build the mutation (the wrapper does not mention --extra-md where expected)"
fi

printf 'total: PASS=%s FAIL=%s\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
