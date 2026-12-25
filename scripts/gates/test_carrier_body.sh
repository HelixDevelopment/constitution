#!/usr/bin/env bash
# scripts/gates/test_carrier_body.sh
#
# Purpose : test-first suite for scripts/gates/lib/carrier_body.sh (context-efficiency WP5a).
#           Builds scratch roots and requires carrier_body to name the file that holds a
#           carrier's FULL text, and to FAIL (never guess) on a missing row, a missing target,
#           an unknown form, and a declared form that disagrees with the file.
# Usage   : bash scripts/gates/test_carrier_body.sh
# Inputs  : the repository this file lives in (read-only); scratch roots under mktemp.
# Outputs : one "ok"/"FAIL" line per case and a summary; exit 0 only when all pass.
# Exit    : 0 all pass | 1 a case failed | 2 environment (lib missing counts as 1: RED).
# Side-effects: a mktemp dir, removed on exit.
# Deps    : bash, cmp, mktemp.
# Cross-refs: docs/superpowers/plans/2026-12-24-context-efficiency.md (WP5a, section 2.6),
#             §11.4.35, §11.4.157, §11.4.201, §11.4.224.
# Classification: universal (§11.4.17).
set -uo pipefail
SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="$SELF/lib/carrier_body.sh"
W="$(mktemp -d "${TMPDIR:-/tmp}/cbody.XXXXXX")" || exit 2
trap 'rm -rf "${W:?}"' EXIT
pass=0; fail=0
ok() { pass=$((pass+1)); echo "ok   $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }

[ -f "$LIB" ] || { echo "FAIL lib missing: $LIB"; echo "RESULT: 0 passed, 1 failed"; exit 1; }

mk() { # mk <dir> : a root with four full carriers and a valid config
  local d="$1" n
  mkdir -p "$d/config" "$d/carriers/full"
  : > "$d/config/carrier_forms.tsv"
  for n in CLAUDE AGENTS GEMINI QWEN; do
    printf 'full text of %s\n' "$n" > "$d/$n.md"
    ln -s "../../$n.md" "$d/carriers/full/$n.full.md"
    printf '%s.md\tfull\tcarriers/full/%s.full.md\n' "$n" "$n" >> "$d/config/carrier_forms.tsv"
  done
}
run() { bash "$LIB" "$@" 2>"$W/err"; }

# C1 all full: returns the root file (same bytes as the declared full text)
mk "$W/a"; out="$(run "$W/a" CLAUDE.md)"; rc=$?
[ $rc -eq 0 ] && [ "$out" = "$W/a/CLAUDE.md" ] && ok "C1 full form returns the carrier file" || bad "C1 rc=$rc out=$out"

# C2 core form: returns the declared full-text path
mk "$W/b"; cp "$W/b/CLAUDE.md" "$W/b/carriers/full/real.md"; rm "$W/b/carriers/full/CLAUDE.full.md"
mv "$W/b/carriers/full/real.md" "$W/b/carriers/full/CLAUDE.full.md"; printf 'thin\n' > "$W/b/CLAUDE.md"
sed -i 's/^CLAUDE.md\tfull/CLAUDE.md\tcore/' "$W/b/config/carrier_forms.tsv"
out="$(run "$W/b" CLAUDE.md)"; rc=$?
[ $rc -eq 0 ] && [ "$out" = "$W/b/carriers/full/CLAUDE.full.md" ] && ok "C2 core form returns the full text, not the thin file" || bad "C2 rc=$rc out=$out"

# C3 missing row
mk "$W/c"; sed -i '/^QWEN.md/d' "$W/c/config/carrier_forms.tsv"
run "$W/c" QWEN.md >/dev/null; rc=$?
[ $rc -eq 2 ] && grep -q 'no row' "$W/err" && ok "C3 missing row fails (rc 2)" || bad "C3 rc=$rc"

# C4 missing target
mk "$W/d"; rm "$W/d/carriers/full/GEMINI.full.md"
run "$W/d" GEMINI.md >/dev/null; rc=$?
[ $rc -eq 2 ] && grep -q 'target' "$W/err" && ok "C4 missing target fails (rc 2)" || bad "C4 rc=$rc"

# C5 dangling link (target absent through a link)
mk "$W/e"; rm "$W/e/AGENTS.md"
run "$W/e" AGENTS.md >/dev/null; rc=$?
[ $rc -eq 2 ] && ok "C5 dangling link fails (rc 2)" || bad "C5 rc=$rc"

# C6 form disagrees: declared core but the root file equals the full text
mk "$W/f"; sed -i 's/^CLAUDE.md\tfull/CLAUDE.md\tcore/' "$W/f/config/carrier_forms.tsv"
run "$W/f" CLAUDE.md >/dev/null; rc=$?
[ $rc -eq 2 ] && grep -q 'disagree' "$W/err" && ok "C6 core row with a full file fails" || bad "C6 rc=$rc"

# C7 form disagrees: declared full but the root file differs from the full text
mk "$W/g"; printf 'other\n' > "$W/g/CLAUDE.md"; rm "$W/g/carriers/full/CLAUDE.full.md"; printf 'full text of CLAUDE\n' > "$W/g/carriers/full/CLAUDE.full.md"
run "$W/g" CLAUDE.md >/dev/null; rc=$?
[ $rc -eq 2 ] && grep -q 'disagree' "$W/err" && ok "C7 full row with a different file fails" || bad "C7 rc=$rc"

# C8 unknown form
mk "$W/h"; sed -i 's/^QWEN.md\tfull/QWEN.md\tthin/' "$W/h/config/carrier_forms.tsv"
run "$W/h" QWEN.md >/dev/null; rc=$?
[ $rc -eq 2 ] && grep -q 'form' "$W/err" && ok "C8 unknown form fails" || bad "C8 rc=$rc"

# C9 no declaration: pass-through to the root file (consumer without WP5a)
mkdir -p "$W/i"; printf 'x\n' > "$W/i/CLAUDE.md"
out="$(run "$W/i" CLAUDE.md)"; rc=$?
[ $rc -eq 0 ] && [ "$out" = "$W/i/CLAUDE.md" ] && ok "C9 no config: root file" || bad "C9 rc=$rc out=$out"

# C10 a non-carrier name is passed through even with a config
mk "$W/j"; printf 'c\n' > "$W/j/Constitution.md"
out="$(run "$W/j" Constitution.md)"; rc=$?
[ $rc -eq 0 ] && [ "$out" = "$W/j/Constitution.md" ] && ok "C10 non-carrier passes through" || bad "C10 rc=$rc"

# C11 duplicate row is an error
mk "$W/k"; printf 'CLAUDE.md\tfull\tcarriers/full/CLAUDE.full.md\n' >> "$W/k/config/carrier_forms.tsv"
run "$W/k" CLAUDE.md >/dev/null; rc=$?
[ $rc -eq 2 ] && grep -q 'duplicate' "$W/err" && ok "C11 duplicate row fails" || bad "C11 rc=$rc"

# C12 a declared full-text path that leaves the root is refused
mk "$W/l"; sed -i 's#carriers/full/QWEN.full.md#../../etc/passwd#' "$W/l/config/carrier_forms.tsv"
run "$W/l" QWEN.md >/dev/null; rc=$?
[ $rc -eq 2 ] && ok "C12 path outside the root refused" || bad "C12 rc=$rc"

# C13 sourced function form works too
( . "$LIB"; carrier_body "$W/a" AGENTS.md ) >"$W/o" 2>/dev/null; [ "$(cat "$W/o")" = "$W/a/AGENTS.md" ] && ok "C13 sourced function" || bad "C13"

# C14 (F3) a row pointing at ANOTHER carrier's full text is refused
mk "$W/m"; sed -i 's#^CLAUDE.md\tfull\tcarriers/full/CLAUDE.full.md#CLAUDE.md\tfull\tcarriers/full/AGENTS.full.md#' "$W/m/config/carrier_forms.tsv"
run "$W/m" CLAUDE.md >/dev/null; rc=$?
[ $rc -eq 2 ] && grep -q 'own full text' "$W/err" && ok "C14 a row naming another carrier's full text is refused" || bad "C14 rc=$rc"

# C15 (F5) an absolute symlink target outside the root is refused (core form)
mk "$W/n"; mkdir -p "$W/outside"; printf 'elsewhere\n' > "$W/outside/x.md"
rm "$W/n/carriers/full/CLAUDE.full.md"; ln -s "$W/outside/x.md" "$W/n/carriers/full/CLAUDE.full.md"
sed -i 's/^CLAUDE.md\tfull/CLAUDE.md\tcore/' "$W/n/config/carrier_forms.tsv"; printf 'thin\n' > "$W/n/CLAUDE.md"
run "$W/n" CLAUDE.md >/dev/null; rc=$?
[ $rc -eq 2 ] && grep -q 'leaves the root' "$W/err" && ok "C15 absolute symlink out of the root refused" || bad "C15 rc=$rc"
# C16 (F5) a relative symlink escape is refused too
mk "$W/rel"; rm "$W/rel/carriers/full/CLAUDE.full.md"; ln -s "../../../outside/x.md" "$W/rel/carriers/full/CLAUDE.full.md"
sed -i 's/^CLAUDE.md\tfull/CLAUDE.md\tcore/' "$W/rel/config/carrier_forms.tsv"; printf 'thin\n' > "$W/rel/CLAUDE.md"
run "$W/rel" CLAUDE.md >/dev/null; rc=$?
[ $rc -eq 2 ] && grep -q 'leaves the root' "$W/err" && ok "C16 relative symlink escape refused" || bad "C16 rc=$rc"

# C17 --check: every carrier resolves (0) / one does not (2) / no declaration (0, nothing adopted)
run --check "$W/a" >/dev/null; rc=$?; [ $rc -eq 0 ] && ok "C17a --check on a good tree" || bad "C17a rc=$rc"
run --check "$W/d" >/dev/null; rc=$?; [ $rc -eq 2 ] && ok "C17b --check names a broken carrier (rc 2)" || bad "C17b rc=$rc"
run --check "$W/i" >/dev/null; rc=$?; [ $rc -eq 0 ] && ok "C17c --check with no declaration passes through" || bad "C17c rc=$rc"
( . "$LIB"; carrier_forms_check "$W/d" ) >/dev/null 2>&1; rc=$?; [ $rc -eq 2 ] && ok "C17d carrier_forms_check function (rc 2)" || bad "C17d rc=$rc"

# C18 (RM5) a deleted declaration with carriers/full left in place is an error, not an unadopted tree
mk "$W/p"; rm "$W/p/config/carrier_forms.tsv"
run "$W/p" CLAUDE.md >/dev/null; rc=$?
[ $rc -eq 2 ] && grep -q 'carriers/full exists' "$W/err" && ok "C18 carriers/full without a declaration refused" || bad "C18 rc=$rc"
run --check "$W/p" >/dev/null; rc=$?; [ $rc -eq 2 ] && ok "C18b --check refuses it too" || bad "C18b rc=$rc"

echo "RESULT: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
