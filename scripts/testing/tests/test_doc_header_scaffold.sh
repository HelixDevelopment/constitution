#!/usr/bin/env bash
# test_doc_header_scaffold.sh -- behavioural test for
# scripts/testing/doc_header_scaffold.py and its no-H1 exemption fence.
#
# Purpose
# -------
# §11.4.224 (test-first), §1.1 (paired mutation), §11.4.6 (no bluff), §11.4.201(1)
# (a guard must not refuse a clean state). Proves, against the REAL script and a
# throwaway fixture tree, that:
#
#   T1  a document with an H1 and no header is MISSING, and --apply creates the
#       §11.4.44 block directly under the H1 (byte-exact), idempotently;
#   T2  a document with NO H1 that is NOT exempted is still REFUSED (the fence
#       holds: the exemption mechanism is not a blanket escape);
#   T3  an EXEMPTED document with no H1 is reported EXEMPT-noh1, is never written,
#       does not count as debt, and the run exits 0;
#   T4  an exemption row does NOT substitute for a header: a row on a document
#       that HAS an H1 but lacks its header stays debt and the row is STALE;
#   T5  a row naming an absent document is STALE and counts as debt;
#   T6  a row whose document later becomes compliant is STALE (the list cannot
#       rot: an exemption may not outlive its justification);
#   T7  every malformed exemption row is a CONFIGURATION ERROR, exit 2, never a
#       silent "everything exempt": blank justification, too-short/placeholder
#       justification, reason outside the closed set, absolute path, glob,
#       trailing-slash prefix, duplicate path, wrong field count;
#   T8  an unreadable exemption file (a directory at that path) fails CLOSED,
#       exit 2; an ABSENT file means zero exemptions (the reusable default);
#   T9  the canon's own scope is unchanged: README.md is never in scope;
#   T10 the flag contract is unchanged: --check with --apply is a usage error,
#       a malformed --timestamp is a usage error.
#
# Usage
#   scripts/testing/tests/test_doc_header_scaffold.sh
#
# Inputs    scripts/testing/doc_header_scaffold.py (the real script, unmodified).
# Outputs   "PASS <name>" / "FAIL <name> -- <reason>" lines, then a summary and
#           an exit code.
# Side-effects  creates and removes ONE guarded temp tree under ${TMPDIR:-/tmp};
#           never writes to the repository, never runs git, never touches docs/.
# Dependencies  bash, python3 >= 3.11 (stdlib only, as the tool itself).
# Cross-references  Constitution.md §11.4.44, §11.4.201(1), §11.4.224, §1.1,
#           §11.4.6, §11.4.227; docs/scripts/doc_header_scaffold.md.
#
# Exit codes  0 every test passed   1 at least one failed   2 harness problem
#
# Last modified: 2026-12-04

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
ROOT_DIR="$(cd -- "${SCRIPT_DIR}/../../.." && pwd -P)"
TOOL="${ROOT_DIR}/scripts/testing/doc_header_scaffold.py"

if [ ! -f "$TOOL" ]; then
  printf 'HARNESS: %s not found\n' "$TOOL" >&2
  exit 2
fi
command -v python3 >/dev/null 2>&1 || { printf 'HARNESS: python3 not found\n' >&2; exit 2; }

T="$(mktemp -d "${TMPDIR:-/tmp}/test_doc_header_scaffold.XXXXXX")" || exit 2
cleanup() { [ -n "${T:-}" ] && [ -d "$T" ] && rm -rf -- "${T:?}"; }
trap cleanup EXIT INT TERM

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s -- %s\n' "$1" "${2:-}"; }
ck() { # ck <name> <want> <got>
  if [ "$3" = "$2" ]; then ok "$1"; else bad "$1" "want=$2 got=$3"; fi
}

RC=0
OUT=""
run() { # run <args...> -- sets OUT and RC
  OUT="$(python3 -I "$TOOL" "$@" 2>&1)"
  RC=$?
}
has() { printf '%s\n' "$OUT" | grep -qF -- "$1"; }

# A fixture root: <dir>/docs/<rel>, plus <dir>/ex.tsv (the exemption file).
newroot() { # newroot <name> -> echoes the fixture root
  local r="$T/$1"
  mkdir -p "$r/docs"
  printf '' >"$r/ex.tsv"
  printf '%s' "$r"
}

NO_H1='| a | b |
|---|---|
| 1 | 2 |
'
WITH_H1='# A title

body text
'

# ───────────────────────── T1: create under the H1, idempotently ─────────────────────────
r="$(newroot T1)"
printf '%s' "$WITH_H1" >"$r/docs/a.md"
run --check --root "$r" --exemptions "$r/ex.tsv"
ck "T1a --check on an H1-bearing header-less doc exits 1 (debt)" 1 "$RC"
has "missing=1" && ok "T1b missing=1" || bad "T1b missing=1" "$OUT"
run --apply --root "$r" --exemptions "$r/ex.tsv" --timestamp 2026-01-02T03:04:05Z
ck "T1c --apply exits 0" 0 "$RC"
ck "T1d the block is created byte-exact under the H1" \
  "$(printf '# A title\n\n**Revision:** 1\n**Last modified:** 2026-01-02T03:04:05Z\n\nbody text')" \
  "$(cat "$r/docs/a.md")"
run --check --root "$r" --exemptions "$r/ex.tsv"
ck "T1e the tree is now compliant (exit 0)" 0 "$RC"
has "compliant=1" && ok "T1f compliant=1" || bad "T1f compliant=1" "$OUT"
before="$(cksum <"$r/docs/a.md")"
run --apply --root "$r" --exemptions "$r/ex.tsv" --timestamp 2026-01-02T03:04:05Z
ck "T1g a second --apply is a no-op (idempotent, byte-identical)" "$before" "$(cksum <"$r/docs/a.md")"

# ───────────────────── T2: the fence -- a NON-exempted no-H1 doc stays refused ─────────────────────
r="$(newroot T2)"
printf '%s' "$NO_H1" >"$r/docs/table.md"
run --check --root "$r" --exemptions "$r/ex.tsv"
ck "T2a an unexempted no-H1 doc still FAILs (exit 1)" 1 "$RC"
has "refused-noh1=1" && ok "T2b refused-noh1=1" || bad "T2b refused-noh1=1" "$OUT"
has "exempt-noh1=0" && ok "T2c exempt-noh1=0" || bad "T2c exempt-noh1=0" "$OUT"
has "REFUSE-noh1" && ok "T2d the refusal is named per document" || bad "T2d refusal line" "$OUT"

# ───────────────────────── T3: an exempted no-H1 doc is reported, not debt ─────────────────────────
r="$(newroot T3)"
printf '%s' "$NO_H1" >"$r/docs/captured.md"
printf 'docs/captured.md\tgenerated-fragment\tprinted verbatim by an in-tree generator whose output carries no H1\n' >"$r/ex.tsv"
before="$(cksum <"$r/docs/captured.md")"
run --check --root "$r" --exemptions "$r/ex.tsv"
ck "T3a an exempted no-H1 doc exits 0" 0 "$RC"
has "exempt-noh1=1" && ok "T3b exempt-noh1=1" || bad "T3b exempt-noh1=1" "$OUT"
has "refused-noh1=0" && ok "T3c refused-noh1=0" || bad "T3c refused-noh1=0" "$OUT"
has "stale-exempt=0" && ok "T3d stale-exempt=0" || bad "T3d stale-exempt=0" "$OUT"
has "EXEMPT-noh1" && ok "T3e the exemption is reported, never silent" || bad "T3e exemption line" "$OUT"
run --apply --root "$r" --exemptions "$r/ex.tsv" --timestamp 2026-01-02T03:04:05Z
ck "T3f --apply never writes an exempted document" "$before" "$(cksum <"$r/docs/captured.md")"

# ───────────────── T4: a row does not substitute for a header (H1 present, header absent) ─────────────────
r="$(newroot T4)"
printf '%s' "$WITH_H1" >"$r/docs/a.md"
printf 'docs/a.md\tgenerated-fragment\tthis row is a lie: the document has an H1 and is fixable\n' >"$r/ex.tsv"
run --check --root "$r" --exemptions "$r/ex.tsv"
ck "T4a a row on a fixable doc does not satisfy it (exit 1)" 1 "$RC"
has "missing=1" && ok "T4b the missing header is still counted" || bad "T4b missing=1" "$OUT"
has "stale-exempt=1" && ok "T4c the row is STALE and counted as debt" || bad "T4c stale-exempt=1" "$OUT"

# ───────────────────────────── T5: a row naming an absent document ─────────────────────────────
r="$(newroot T5)"
printf 'docs/ghost.md\tcaptured-evidence-fragment\ta row that names a document that does not exist\n' >"$r/ex.tsv"
run --check --root "$r" --exemptions "$r/ex.tsv"
ck "T5a a row for an absent document is debt (exit 1)" 1 "$RC"
has "stale-exempt=1" && ok "T5b stale-exempt=1" || bad "T5b stale-exempt=1" "$OUT"
has "STALE-EXEMPT" && ok "T5c the stale row is named" || bad "T5c STALE-EXEMPT line" "$OUT"
has "docs/ghost.md" && ok "T5d the stale row names its path" || bad "T5d stale path named" "$OUT"

# ───────────────── T6: an exempted document that later becomes compliant is STALE ─────────────────
r="$(newroot T6)"
printf '# A\n\n**Revision:** 3\n**Last modified:** 2026-01-02T03:04:05Z\n\nbody\n' >"$r/docs/now_ok.md"
printf 'docs/now_ok.md\tcaptured-evidence-fragment\ta row kept after the document was repaired\n' >"$r/ex.tsv"
run --check --root "$r" --exemptions "$r/ex.tsv"
ck "T6a a row outliving its justification is debt (exit 1)" 1 "$RC"
has "stale-exempt=1" && ok "T6b stale-exempt=1" || bad "T6b stale-exempt=1" "$OUT"

# ───────────────────── T7: every malformed row is a CONFIGURATION ERROR (exit 2) ─────────────────────
cfg() { # cfg <name> <tsv-body> -- one row (or arbitrary text) in the exemption file
  local name="$1" body="$2" rr
  rr="$(newroot "$name")"
  printf '%s' "$NO_H1" >"$rr/docs/table.md"
  printf '%s' "$body" >"$rr/ex.tsv"
  run --check --root "$rr" --exemptions "$rr/ex.tsv"
  if [ "$RC" = 2 ]; then ok "T7 $name: exit 2 (config error)"; else bad "T7 $name: exit 2" "rc=$RC out=$OUT"; fi
  has "refused-noh1=0" && bad "T7 $name: no document may be exempted on a config error" "$OUT" \
    || ok "T7 $name: nothing was exempted"
}
cfg cfg_blank_justification "$(printf 'docs/table.md\tgenerated-fragment\t\n')"
cfg cfg_short_justification "$(printf 'docs/table.md\tgenerated-fragment\ttbd\n')"
cfg cfg_unknown_reason     "$(printf 'docs/table.md\tbecause-i-said-so\ta justification long enough to pass the length floor\n')"
cfg cfg_absolute_path      "$(printf '/etc/passwd\tgenerated-fragment\ta justification long enough to pass the length floor\n')"
cfg cfg_glob               "$(printf 'docs/*.md\tgenerated-fragment\ta justification long enough to pass the length floor\n')"
cfg cfg_prefix             "$(printf 'docs/\tgenerated-fragment\ta justification long enough to pass the length floor\n')"
cfg cfg_two_fields         "$(printf 'docs/table.md\tgenerated-fragment\n')"
cfg cfg_four_fields        "$(printf 'docs/table.md\tgenerated-fragment\ta justification long enough to pass here\textra\n')"

# duplicate path (two valid rows for one document)
r="$(newroot cfg_duplicate)"
printf '%s' "$NO_H1" >"$r/docs/table.md"
{
  printf 'docs/table.md\tgenerated-fragment\ta justification long enough to pass the length floor\n'
  printf 'docs/table.md\tcaptured-evidence-fragment\ta second row for the same document, long enough too\n'
} >"$r/ex.tsv"
run --check --root "$r" --exemptions "$r/ex.tsv"
ck "T7 cfg_duplicate: exit 2 (one row per document)" 2 "$RC"

# ───────────────────── T8: fail closed on an unreadable file, absent = zero exemptions ─────────────────────
r="$(newroot T8)"
printf '%s' "$NO_H1" >"$r/docs/table.md"
mkdir -p "$r/ex.tsv.tmp" && rmdir "$r/ex.tsv.tmp"
rm -f "$r/ex.tsv"
mkdir -p "$r/ex.tsv"   # a DIRECTORY where the file should be: present but unreadable
run --check --root "$r" --exemptions "$r/ex.tsv"
ck "T8a a present-but-unreadable exemption file fails closed (exit 2)" 2 "$RC"
run --check --root "$r" --exemptions "$r/does_not_exist.tsv"
ck "T8b an ABSENT exemption file means zero exemptions (exit 1, refusal stands)" 1 "$RC"
has "refused-noh1=1" && ok "T8c the refusal stands with no file" || bad "T8c refused-noh1=1" "$OUT"

# ───────────────────────────── T9: the canon's scope is unchanged ─────────────────────────────
r="$(newroot T9)"
printf 'no header and no H1 either\n' >"$r/docs/README.md"
mkdir -p "$r/docs/sub"
printf 'no header and no H1 either\n' >"$r/docs/sub/README.md"
printf 'no header and no H1 either\n' >"$r/docs/.hidden.md"
printf 'no header and no H1 either\n' >"$r/docs/scratch.tmp"
run --check --root "$r" --exemptions "$r/ex.tsv"
ck "T9a README/tmp/dotfile documents are out of scope (exit 0)" 0 "$RC"
has "total=0" && ok "T9b total=0 (none enumerated)" || bad "T9b total=0" "$OUT"

# ───────────────────────────── T10: the flag contract is unchanged ─────────────────────────────
r="$(newroot T10)"
run --check --apply --root "$r"
ck "T10a --check with --apply is a usage error" 2 "$RC"
run --check --root "$r" --timestamp '2026-01-02 03:04:05'
ck "T10b a malformed --timestamp is a usage error" 2 "$RC"
run --check --root "$T/no_such_root"
ck "T10c a --root that is not a directory is a usage error" 2 "$RC"

# ───────────────────── T11: the SHIPPED exemption list against the REAL tree ─────────────────────
# The fence has a runner: this is the only check that proves the list shipped in the repository
# still covers real refusals and holds no stale row. A row that has outlived its justification is
# exactly what makes this fail, which is the point.
SHIPPED="${ROOT_DIR}/scripts/testing/doc_header_scaffold_exemptions.tsv"
if [ -f "$SHIPPED" ]; then
  run --check --root "$ROOT_DIR" --exemptions "$SHIPPED"
  ck "T11a the real tree is PASS (exit 0) with the shipped list" 0 "$RC"
  has "refused-noh1=0" && ok "T11b no unresolved refusal remains in the real tree" || bad "T11b refused-noh1=0" "$OUT"
  has "stale-exempt=0" && ok "T11c no stale exemption row in the shipped list" || bad "T11c stale-exempt=0" "$OUT"
else
  bad "T11a the shipped exemption list exists" "missing $SHIPPED"
fi

# ───────────────────────────────────── summary ─────────────────────────────────────
printf '\nSUMMARY total: PASS=%d FAIL=%d\n' "$PASS" "$FAIL"
if [ "$FAIL" -ne 0 ]; then
  printf 'VERDICT: FAIL\n'
  exit 1
fi
printf 'VERDICT: PASS\n'
exit 0
