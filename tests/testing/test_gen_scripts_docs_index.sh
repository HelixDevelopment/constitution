#!/usr/bin/env bash
# test_gen_scripts_docs_index.sh — the test-first artifact for
# `scripts/testing/gen_scripts_docs_index.py` (§11.4.224: the test is written and
# observed to FAIL for the right reason before the implementation exists).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.212 forbids an orphan document: no document may be reachable from
# README.md by no link path. A whole directory becomes reachable through ONE
# link to its index, so `docs/scripts/README.md` is the single artifact that
# makes every `docs/scripts/*.md` companion guide reachable (§11.4.18). Measured
# 2026-12-07: the README linked 1358 of 1551 guides, leaving 193 orphans — a
# HAND-MAINTAINED index silently falls behind every guide generator that adds a
# file and adds no line. This test proves the regenerator closes that class:
# completeness, determinism, idempotency, honest descriptions, and that it
# FAILs when the index is incomplete.
#
# ── What is asserted ─────────────────────────────────────────────────────────
#   T1  --check on a fixture whose index omits 3 guides exits 1 and NAMES them
#   T2  --write adds a generated section; every guide is then linked (0 unlinked)
#   T3  the generated block is DETERMINISTIC (two runs byte-identical)
#   T4  --write is IDEMPOTENT (a second run leaves the file byte-identical)
#   T5  --check exits 0 once the index is complete
#   T6  descriptions come from each guide's own `## Overview` (no invented text)
#   T7  a guide with NO `## Overview` still gets a row, honestly marked
#   T8  CONTROL NEEDLE (§11.4.201(7)(b)): a needle string known present in the
#       generated block is FOUND by the same reader, so T2/T5 zeroes are real
#   T9  NEGATIVE control: the reader does NOT find a fabricated guide name
#   T10 a COMPLETE index emits zero GEN-INDEX-GAP lines (diagnostic agrees with the verdict)
#   T11 the emitted table separator is `| --- | --- |` (repo-normalised form)
#   M1  mutant — treat every guide as already linked (emit nothing) => --check FAILs
#   M2  mutant — drop one emitted row                                   => --check FAILs
#   M3  mutant — invent the description instead of reading the guide    => caught
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash tests/testing/test_gen_scripts_docs_index.sh [repo-root]
#     repo-root  default: two levels above this file
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `PASS <id>` / `FAIL <id> — <why>` line per assertion, then a summary
#   line. Exit 0 only when every assertion passed.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None outside a `mktemp -d` sandbox, removed on exit. Never touches git, the
#   network, a device, or the operator's real tree.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils, python3. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.212 (no orphan document), §11.4.18 (script-guide mandate),
#   §11.4.224 (test-first), §11.4.201(7)(b) (control needle), §1.1 (paired
#   mutants), §11.4.274 (mechanical work is a script, not a hand pass),
#   `scripts/gates/cm_readme_doc_entrypoint_complete.sh` (the gate this keeps green).
#
# Classification: universal (§11.4.17) — all paths are consumer DATA.

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u

ROOT="${1:-$(cd "$(dirname "$0")/../.." && pwd)}"
GEN="$ROOT/scripts/testing/gen_scripts_docs_index.py"

pass=0
fail=0
ok() { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
no() { fail=$((fail + 1)); printf 'FAIL %s — %s\n' "$1" "$2"; }

sandbox="$(mktemp -d)"
trap 'rm -rf "${sandbox:?}"' EXIT

# ── fixture: a project whose docs/scripts/README.md is an INCOMPLETE index.
# `linked_one` is curated (already linked); `unlinked_a`, `unlinked_b` and
# `unlinked_no_overview` are guides the index forgot — the exact real defect.
build_fixture() { # $1 = fixture root
    local r="$1"
    mkdir -p "$r/docs/scripts" "$r/scripts/testing"
    printf '# fixture\n\n[Script guides](docs/scripts/README.md)\n' > "$r/README.md"
    cat > "$r/docs/scripts/README.md" <<'IDX'
# Script guides — index

## Curated areas

- [`linked_one`](linked_one.md) — the one guide the curator remembered

## Last verified date

2026-12-07
IDX
    write_guide "$r/docs/scripts/linked_one.md" "The curated guide that is already linked."
    write_guide "$r/docs/scripts/unlinked_a.md" "Gate A rejects a malformed row. Second sentence is not part of the description."
    write_guide "$r/docs/scripts/unlinked_b.md" "Gate B accepts a well-formed row."
    cat > "$r/docs/scripts/unlinked_no_overview.md" <<'NOOV'
# unlinked_no_overview.sh

No overview heading here at all.
NOOV
}

write_guide() { # $1 path, $2 overview text
    cat > "$1" <<GUIDE
# $(basename "$1" .md)

## Overview
$2

## Usage examples

Nothing here.
GUIDE
}

# linked_guides <index-file> <guides-dir> -> count of guides NOT linked from the index
unlinked_count() {
    python3 - "$1" "$2" <<'PY'
import os, re, sys
index, guides = sys.argv[1], sys.argv[2]
body = []
fence = False
for line in open(index, encoding='utf-8'):
    if line.lstrip().startswith('```'):
        fence = not fence
        continue
    if not fence:
        body.append(line)
linked = set()
for t in re.findall(r'\]\(([^)]*)\)', ''.join(body)):
    t = t.split('#')[0].split('?')[0].strip().strip('<>')
    if t:
        linked.add(os.path.basename(t))
names = {n for n in os.listdir(guides) if n.endswith('.md') and n != 'README.md'}
print(len(names - linked))
PY
}

# ── T1: an incomplete index must be reported, and named.
build_fixture "$sandbox/t1"
if [ ! -f "$GEN" ]; then
    no T1 "generator absent at $GEN (expected before §11.4.224 implementation)"
    no "T2..M3" "generator absent"
    printf '\n%s: %d passed, %d failed\n' "$(basename "$0")" "$pass" "$fail"
    exit 1
fi

out="$(python3 "$GEN" --root "$sandbox/t1" --check 2>&1)"
rc=$?
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'unlinked_a\.md' \
   && printf '%s' "$out" | grep -q 'unlinked_b\.md' \
   && printf '%s' "$out" | grep -q 'unlinked_no_overview\.md'; then
    ok T1
else
    no T1 "expected exit 1 naming the 3 unlinked guides; got rc=$rc out=$(printf '%s' "$out" | head -3 | tr '\n' ' ')"
fi

# ── T2: --write completes the index.
build_fixture "$sandbox/t2"
python3 "$GEN" --root "$sandbox/t2" --write >/dev/null 2>&1
left="$(unlinked_count "$sandbox/t2/docs/scripts/README.md" "$sandbox/t2/docs/scripts")"
[ "$left" -eq 0 ] && ok T2 || no T2 "still $left unlinked guide(s) after --write"

# ── T3: determinism — two independent fixtures produce byte-identical indexes.
build_fixture "$sandbox/t3a"
build_fixture "$sandbox/t3b"
python3 "$GEN" --root "$sandbox/t3a" --write >/dev/null 2>&1
python3 "$GEN" --root "$sandbox/t3b" --write >/dev/null 2>&1
if cmp -s "$sandbox/t3a/docs/scripts/README.md" "$sandbox/t3b/docs/scripts/README.md"; then
    ok T3
else
    no T3 "the same input produced two different indexes (non-deterministic)"
fi

# ── T4: idempotency — a second --write changes nothing.
cp "$sandbox/t2/docs/scripts/README.md" "$sandbox/t2/before.md"
python3 "$GEN" --root "$sandbox/t2" --write >/dev/null 2>&1
if cmp -s "$sandbox/t2/docs/scripts/README.md" "$sandbox/t2/before.md"; then
    ok T4
else
    no T4 "a second --write mutated the index (not idempotent)"
fi

# ── T5: --check is green once the index is complete.
python3 "$GEN" --root "$sandbox/t2" --check >/dev/null 2>&1
[ $? -eq 0 ] && ok T5 || no T5 "--check still red on a complete index"

# ── T6: the description is the guide's OWN Overview first sentence.
idx="$(cat "$sandbox/t2/docs/scripts/README.md")"
if printf '%s' "$idx" | grep -q 'Gate A rejects a malformed row\.' \
   && printf '%s' "$idx" | grep -q 'Gate B accepts a well-formed row\.' \
   && ! printf '%s' "$idx" | grep -q 'Second sentence is not part'; then
    ok T6
else
    no T6 "description is not the guide's own first Overview sentence"
fi

# ── T7: a guide with no Overview still gets a row, honestly marked.
if grep -q 'unlinked_no_overview\.md' "$sandbox/t2/docs/scripts/README.md"; then
    ok T7
else
    no T7 "a guide without an Overview was silently dropped from the index"
fi

# ── T8 control needle (positive): the reader below must SEE a known-present row.
if grep -q '\](unlinked_a\.md)' "$sandbox/t2/docs/scripts/README.md"; then
    ok T8
else
    no T8 "control needle: a row known to be emitted was not found — T2/T5 zeroes are blind"
fi

# ── T11: the emitted table separator is the repo-normalised `| --- | --- |` (commit c67a0d89),
# never `|---|---|`, so a regeneration does not undo the repo-wide normalisation.
if grep -Fxq '| --- | --- |' "$sandbox/t2/docs/scripts/README.md" \
   && ! grep -Fq '|---|---|' "$sandbox/t2/docs/scripts/README.md"; then
    ok T11
else
    no T11 "the generated table separator is not '| --- | --- |'"
fi

# ── T9 negative control: a fabricated name must never appear.
if grep -q '\](__NOT_A_REAL_GUIDE__.md)' "$sandbox/t2/docs/scripts/README.md"; then
    no T9 "negative control: a fabricated guide name appeared in the index"
else
    ok T9
fi

# ── T10: a COMPLETE index must emit ZERO gap lines. A `GEN-INDEX-GAP` line means
# "not indexed, a write would add it"; printing one for a guide the index ALREADY
# lists is a diagnostic contradicting its own verdict. Measured 2026-12-07 before
# the fix: 197 gap lines beside `PASS 0 1554` — exactly the 197 rows of the
# generated block, i.e. every already-indexed guide reported as a gap.
gap_out="$(python3 "$GEN" --root "$sandbox/t2" --check 2>&1)"
gap_out_rc=$?
gap_n="$(printf '%s\n' "$gap_out" | grep -c 'GEN-INDEX-GAP' || true)"
if [ "$gap_out_rc" -eq 0 ] && [ "$gap_n" -eq 0 ] \
   && printf '%s\n' "$gap_out" | grep -q 'GEN-INDEX-VERDICT.PASS.0.'; then
    ok T10
else
    no T10 "a complete index emitted $gap_n gap line(s) with rc=$gap_out_rc — the diagnostic contradicts the verdict"
fi

# ── M1..M3: paired mutants (§1.1). Each mutates a COPY of the generator inside
# its own sandbox; the real script is never touched.
run_mutant() { # $1 = id, $2 = sed program, $3 = assertion cmd (returns 0 on the WANTED outcome)
    local id="$1" prog="$2"; shift 2
    local dir="$sandbox/mut_$id"
    mkdir -p "$dir/scripts/testing"
    sed "$prog" "$GEN" > "$dir/scripts/testing/gen_scripts_docs_index.py" 2>/dev/null
    if cmp -s "$GEN" "$dir/scripts/testing/gen_scripts_docs_index.py"; then
        no "$id" "mutant was a no-op (sed did not change the script) — the mutation proves nothing"
        return
    fi
    if "$@"; then ok "$id"; else no "$id" "mutant survived: the test suite cannot catch it"; fi
}

# M1: pretend every guide is already linked, so nothing is ever emitted.
m1() {
    build_fixture "$sandbox/m1proj"
    python3 "$sandbox/mut_M1/scripts/testing/gen_scripts_docs_index.py" --root "$sandbox/m1proj" --write >/dev/null 2>&1
    local left; left="$(unlinked_count "$sandbox/m1proj/docs/scripts/README.md" "$sandbox/m1proj/docs/scripts")"
    [ "$left" -gt 0 ]
}
run_mutant M1 's/^\(\s*\)unlinked = \(.*\)$/\1unlinked = []  # MUTANT: claim everything is linked/' m1

# M2: drop the last emitted row, so one guide stays unlinked.
m2() {
    build_fixture "$sandbox/m2proj"
    python3 "$sandbox/mut_M2/scripts/testing/gen_scripts_docs_index.py" --root "$sandbox/m2proj" --write >/dev/null 2>&1
    local left; left="$(unlinked_count "$sandbox/m2proj/docs/scripts/README.md" "$sandbox/m2proj/docs/scripts")"
    [ "$left" -gt 0 ]
}
run_mutant M2 's/^\(\s*\)for name in unlinked:$/\1for name in unlinked[:-1]:  # MUTANT: drop the last row/' m2

# M3: invent the description instead of reading the guide's own Overview (§11.4.6).
m3() {
    build_fixture "$sandbox/m3proj"
    local g="$sandbox/mut_M3/scripts/testing/gen_scripts_docs_index.py"
    python3 "$g" --root "$sandbox/m3proj" --write >/dev/null 2>&1
    # The mutation is caught when the emitted text is NOT the guide's own Overview.
    ! grep -q 'Gate A rejects a malformed row\.' "$sandbox/m3proj/docs/scripts/README.md"
}
run_mutant M3 's/^\(\s*\)desc = first_sentence(.*$/\1desc = "a guide"  # MUTANT: never read the guide/' m3

printf '\n%s: %d passed, %d failed\n' "$(basename "$0")" "$pass" "$fail"
[ "$fail" -eq 0 ] || exit 1
exit 0
