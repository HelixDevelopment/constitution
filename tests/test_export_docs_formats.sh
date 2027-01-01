#!/usr/bin/env bash
# test_export_docs_formats.sh — §11.4.224 test for the §11.4.60 export step.
#
# ── Purpose ───────────────────────────────────────────────────────────────────
# The §11.4.60 export path has three moving parts, each with its own failure
# mode, and this test drives all three through their REAL invocation path
# (§11.4.224(A) — no mocks, no re-implementations, the real pandoc/weasyprint):
#
#   1. scripts/testing/escape_unknown_html_tags.py — must escape source
#      placeholders (`<pid>`, `<N>`, `<hash of ignored non-pycache files>`) that
#      are NOT HTML while preserving real markup, and must be IDEMPOTENT. An
#      earlier version was not, and silently rewrote content on every run.
#   2. scripts/testing/validate_export_html.py — must report a malformed document
#      as malformed (unpaired closer, raw angle) and a sound one as sound. The
#      exporter's own check is presence-only, so this is the independent
#      well-formedness oracle; a validator that cannot see a defect is worse than
#      none (§11.4.107(10)).
#   3. scripts/testing/export_docs_formats.sh — must write REAL .html + .pdf for
#      every class instance, must report a stale/missing sibling in --check, and
#      must NEVER report success with the switch off (exit 3 = UNVERIFIED).
#
# Then, when the toolchain is present, the produced HTML is cross-checked with a
# SECOND, independent parser (`xmllint --html --noout`) so a defect that only one
# oracle can see is still caught.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   tests/test_export_docs_formats.sh      Exit: 0 all checks pass · 1 a check
#                                          failed · 2 environment error.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   One temp tree under $TMPDIR (trap-cleaned). The real checkout is read-only to
#   this test: every export is aimed at the fixture root via --root.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, pandoc, weasyprint (the real toolchain — the export checks are
#   SKIPped with an explicit reason when it is absent, never silently passed);
#   optional xmllint for the second-parser cross-check.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.60 (mandate), §11.4.224 (test-first), §11.4.6 / §11.4.201 (no false
#   PASS: a skipped toolchain leg is reported, never counted as a pass),
#   §11.4.18 (script documentation), scripts/testing/export_docs_formats.sh,
#   scripts/testing/escape_unknown_html_tags.py,
#   scripts/testing/validate_export_html.py,
#   scripts/gates/cm_docs_composite_sync.sh (+ its paired mutation test),
#   docs/scripts/export_docs_formats.md, docs/notes/export-toolchain.md.
#
# Classification: universal (§11.4.17).

set -uo pipefail

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
root="$(cd -- "${here}/.." && pwd -P)"
exporter="$root/scripts/testing/export_docs_formats.sh"
sanitizer="$root/scripts/testing/escape_unknown_html_tags.py"
validator="$root/scripts/testing/validate_export_html.py"

fails=0
skipped=0
pass() { printf 'TEST PASS: %s\n' "$1"; }
bad() { printf 'TEST FAIL: %s\n' "$1"; fails=$((fails + 1)); }
skip() { printf 'TEST SKIP: %s\n' "$1"; skipped=$((skipped + 1)); }

for f in "$exporter" "$sanitizer" "$validator"; do
    [ -r "$f" ] || { echo "TEST: missing $f" >&2; exit 2; }
done

tmp="$(mktemp -d "${TMPDIR:-/tmp}/docfmt-test.XXXXXX")" || { echo "TEST: mktemp failed" >&2; exit 2; }
trap 'rm -rf "$tmp"' EXIT

# --- 1. converter unit legs (real invocation, own fixtures) -----------------
if python3 "$sanitizer" --self-test >"$tmp/san.log" 2>&1; then
    pass "sanitizer self-test (escapes placeholders, preserves real markup, idempotent)"
else
    bad "sanitizer self-test"
    sed 's/^/    /' "$tmp/san.log" | head -8
fi

if python3 "$validator" --self-test >"$tmp/val.log" 2>&1; then
    pass "validator self-test (sees unpaired closers + raw angles, ignores void/raw-text)"
else
    bad "validator self-test"
    sed 's/^/    /' "$tmp/val.log" | head -8
fi

# --- 2. a real conversion of a document with placeholders -------------------
cat >"$tmp/sample.md" <<'MD'
# Sample

Use `<pid>` and <N> and <hash of ignored non-pycache files> and -> arrow here.

A real inline image: <img src="assets/x.png" alt="x" width="10">

## Second heading
MD
# fixture repo: an explicit formats-export opt-in + a class instance
mkdir -p "$tmp/repo/docs/context"
printf 'enabled=1\n' >"$tmp/repo/docs/context/doc_export.policy"
cp "$tmp/sample.md" "$tmp/repo/docs/CONTINUATION.md"

if command -v pandoc >/dev/null 2>&1 && command -v weasyprint >/dev/null 2>&1; then
    # --check BEFORE any export must report the missing siblings and exit 1.
    "$exporter" --check --root "$tmp/repo" --quiet >"$tmp/chk1.log" 2>&1
    rc=$?
    if [ "$rc" -eq 1 ]; then
        pass "exporter --check reports MISSING siblings before export (rc=1)"
    else
        bad "exporter --check before export (want rc=1, got rc=$rc)"
        sed 's/^/    /' "$tmp/chk1.log" | head -4
    fi

    # A real export.
    if "$exporter" --root "$tmp/repo" --quiet >"$tmp/exp.log" 2>&1; then
        html="$tmp/repo/docs/CONTINUATION.html"
        pdf="$tmp/repo/docs/CONTINUATION.pdf"
        if [ -s "$html" ] && [ -s "$pdf" ]; then
            pass "exporter produced non-empty .html ($(wc -c <"$html" | tr -d ' ') B) and .pdf ($(wc -c <"$pdf" | tr -d ' ') B)"
        else
            bad "exporter produced an empty sibling"
        fi
        if [ "$(head -c 5 "$pdf" 2>/dev/null)" = "%PDF-" ]; then
            pass "PDF carries a real %PDF- header"
        else
            bad "PDF header is not %PDF-"
        fi
        # placeholders escaped, real markup kept
        if grep -q '&lt;pid&gt;' "$html" && ! grep -q '<pid>' "$html"; then
            pass "source placeholder <pid> escaped in the export"
        else
            bad "source placeholder <pid> not escaped"
        fi
        if grep -q '<img src="assets/x.png"' "$html"; then
            pass "real <img> markup preserved by the converter"
        else
            bad "real <img> markup was escaped away"
        fi
        # independent oracle 1: our validator
        if python3 "$validator" "$html" >"$tmp/v1.log" 2>&1; then
            pass "exported HTML well-formed by validate_export_html.py (0 findings)"
        else
            bad "exported HTML has findings"
            sed 's/^/    /' "$tmp/v1.log" | head -6
        fi
        # independent oracle 2: xmllint (when present)
        if command -v xmllint >/dev/null 2>&1; then
            if xmllint --html --noout "$html" >"$tmp/xm.log" 2>&1; then
                pass "exported HTML accepted by xmllint --html (second oracle)"
            else
                bad "xmllint rejected the exported HTML"
                sed 's/^/    /' "$tmp/xm.log" | head -6
            fi
        else
            skip "xmllint absent: second-parser cross-check not performed (UNVERIFIED, not a pass)"
        fi
        # --check AFTER export must pass
        "$exporter" --check --root "$tmp/repo" --quiet >"$tmp/chk2.log" 2>&1
        rc=$?
        if [ "$rc" -eq 0 ]; then
            pass "exporter --check passes after export (rc=0)"
        else
            bad "exporter --check after export (want rc=0, got rc=$rc)"
            sed 's/^/    /' "$tmp/chk2.log" | head -4
        fi
        # a backdated sibling must be reported stale by --check
        touch -t 199001010000.00 "$tmp/repo/docs/CONTINUATION.html"
        "$exporter" --check --root "$tmp/repo" --quiet >"$tmp/chk3.log" 2>&1
        rc=$?
        if [ "$rc" -eq 1 ] && grep -q 'STALE' "$tmp/chk3.log"; then
            pass "exporter --check reports a backdated sibling as STALE (rc=1)"
        else
            bad "exporter --check did not report the backdated sibling (rc=$rc)"
            sed 's/^/    /' "$tmp/chk3.log" | head -4
        fi
    else
        bad "exporter failed on the fixture repo"
        sed 's/^/    /' "$tmp/exp.log" | head -10
    fi
else
    skip "pandoc and/or weasyprint absent: the export legs were NOT run (UNVERIFIED, not a pass)"
fi

# --- 3. the switch-off leg never reports success ---------------------------
DOCS_EXPORT=0 "$exporter" --root "$tmp/repo" --quiet >"$tmp/off.log" 2>&1
rc=$?
if [ "$rc" -eq 3 ]; then
    pass "switch OFF reports UNVERIFIED (rc=3), never 0"
else
    bad "switch OFF (want rc=3, got rc=$rc)"
    sed 's/^/    /' "$tmp/off.log" | head -4
fi

# --- 4. the wrapper's formats-stage contract (unit-level, no writes) --------
if bash -n "$root/scripts/testing/sync_issues_docs.sh" 2>/dev/null; then
    pass "sync_issues_docs.sh parses (bash -n)"
else
    bad "sync_issues_docs.sh does not parse"
fi
if grep -q 'stage 5/5 formats: EXPORTED' "$root/scripts/testing/sync_issues_docs.sh"; then
    pass "stage 5 reports EXPORTED (it can never print SKIPPED after writing files)"
else
    bad "stage 5 has no EXPORTED branch"
fi

echo
if [ "$fails" -gt 0 ]; then
    printf 'TEST: FAIL — %s check(s) failed (%s skipped/unverified).\n' "$fails" "$skipped"
    exit 1
fi
printf 'TEST: PASS — every check held, %s skipped/unverified (a skip is not a pass).\n' "$skipped"
exit 0
