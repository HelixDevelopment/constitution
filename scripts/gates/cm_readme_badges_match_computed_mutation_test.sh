#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_readme_badges_match_computed_mutation_test.sh — §1.1 paired mutation for
# CM-README-BADGES-MATCH-COMPUTED
#
# Purpose
#     Prove scripts/gates/cm_readme_badges_match_computed.sh is load-bearing:
#     each of the three conditions it claims must be observably DESTROYED by a
#     mutation, and each must fail for the RIGHT reason (§11.4.115(F)) — a
#     mutant that breaks for an unrelated cause proves nothing. A condition no
#     mutation can destroy is decoration (§1.1), not a gate.
#
# Mutants (each on its own fixture, built from one known-good tree)
#     M1  a HAND-EDITED BADGE COLOUR  green -> red on one badge   -> FAIL, C2 only
#                                                                    (the bluff shape:
#                                                                    a colour typed by hand)
#     M2  a HAND-TYPED BADGE VALUE     anchors-1 -> anchors-999   -> FAIL, C2 only
#                                                                    (a value that outran
#                                                                    its generator)
#     M3  STALE progressive/catalog.json source_sha256            -> FAIL, C1 names the catalog
#     M4  STALE constitution_index.yaml source_sha256             -> FAIL, C1 names the index
#     M5  badge computer REMOVED                                  -> BLIND (exit 2), never a pass
#     M6  Constitution.md REMOVED (the digests' only source)      -> BLIND (exit 2), never a pass
#     M7  golden-FALSE: an UNMUTATED fixture                       -> PASS (a gate that refuses
#                                                                    everything is a deadlock, not a
#                                                                    fix — §11.4.201(1))
#     M8  discrimination (§11.4.201(7)(a)): M3/M4 must NOT be reported as C2-only and M1/M2 must
#         NOT be reported as C1 — a gate that fires the same verdict for every cause names nothing
#
# Usage
#     bash scripts/gates/cm_readme_badges_match_computed_mutation_test.sh
#
# Exit codes
#     0  every mutant detected for its intended reason (the gate is load-bearing)
#     1  at least one mutant survived, failed for the wrong reason, or the golden-FALSE fired
#
# Side effects
#     creates and removes its own mktemp -d fixture tree; never touches the real tree
#
# Cross-references
#     scripts/gates/cm_readme_badges_match_computed.sh §1.1 §11.4.115(F)
#     §11.4.201(1) §11.4.201(6) §11.4.201(7)(a) §11.4.259
#     docs/scripts/cm_readme_badges_match_computed_mutation_test.md
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GATE="$REPO/scripts/gates/cm_readme_badges_match_computed.sh"
[ -f "$GATE" ] || { echo "FATAL: gate not found: $GATE" >&2; exit 1; }

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp:?}"' EXIT

pass=0
fail=0
ok()   { pass=$((pass + 1)); echo "  PASS $*"; }
bad()  { fail=$((fail + 1)); echo "  FAIL $*"; }

# make_fixture <dir> — one internally consistent tree the real badge computer
# accepts. The badge row is produced BY the computer (never typed here), so the
# golden-FALSE does not assert a hand-written expectation.
make_fixture() {
    local d="$1" sha row
    mkdir -p "$d/scripts/gates" "$d/scripts/badges" "$d/progressive"
    printf '# Constitution\n\n### 1.1 A rule\n' >"$d/Constitution.md"
    sha="$(sha256sum "$d/Constitution.md" | cut -d' ' -f1)"
    printf '## helixconstitution-v1 — 2026-01-01 — fixture\n' >"$d/CHANGELOG.md"
    printf "generated_from:\n  source_sha256: '%s'\ngroups:\n- name: g1\nanchors:\n- id: '1.1'\n" "$sha" >"$d/constitution_index.yaml"
    printf '{"source_sha256": "%s", "anchor_count": 1}\n' "$sha" >"$d/progressive/catalog.json"
    printf '[submodule "x"]\n\tpath = x\n' >"$d/.gitmodules"
    : >"$d/scripts/gates/cm_a.sh"
    : >"$d/scripts/gates/cm_a_mutation_test.sh"
    # the computer and its mandatory sibling reader must live at the SAME relative
    # path inside the fixture: compute_badges.sh reads $HERE/../formats_export_lib.sh
    cp "$REPO/scripts/badges/compute_badges.sh" "$d/scripts/badges/compute_badges.sh"
    cp "$REPO/scripts/formats_export_lib.sh" "$d/scripts/formats_export_lib.sh"
    local x
    for x in Constitution CHANGELOG; do : >"$d/$x.html"; : >"$d/$x.pdf"; : >"$d/$x.docx"; done
    git -C "$d" init -q 2>/dev/null
    git -C "$d" update-index --add --cacheinfo 160000,1111111111111111111111111111111111111111,x 2>/dev/null
    # the README row is the COMPUTED row — the gate's own precondition, produced by the tool
    row="$(bash "$d/scripts/badges/compute_badges.sh" --root "$d" --print)"
    printf '# Fixture\n\n%s\n\nbody\n' "$row" >"$d/README.md"
}

# run_gate <dir> -> sets OUT and RC
run_gate() {
    OUT="$(bash "$GATE" --root "$1" 2>&1)"
    RC=$?
}

echo "CM-README-BADGES-MATCH-COMPUTED mutation test"

# ── M7 golden-FALSE runs first: on a consistent fixture the gate must PASS ──
echo "M7 golden-FALSE: consistent fixture"
make_fixture "$tmp/good"
run_gate "$tmp/good"
if [ "$RC" -eq 0 ]; then ok "M7 consistent fixture PASSes (rc=0)"; else bad "M7 golden-FALSE fired (rc=$RC): $(printf '%s' "$OUT" | head -3)"; fi

# ── M1 hand-edited colour ───────────────────────────────────────────────────
echo "M1 hand-edited badge colour (green -> red)"
cp -a "$tmp/good" "$tmp/m1"
python3 - "$tmp/m1/README.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
m = s.replace('anchors-1-green', 'anchors-1-red', 1)
assert m != s, "M1 mutation did not apply (badge shapes changed?)"
open(p, 'w').write(m)
PY
run_gate "$tmp/m1"
if [ "$RC" -eq 1 ] && printf '%s' "$OUT" | grep -q 'C2'; then
    if printf '%s' "$OUT" | grep -q 'C1'; then bad "M1 failed but C1 also fired (wrong reason)"; else ok "M1 hand-edited colour -> FAIL on C2 only"; fi
else bad "M1 survived or failed for the wrong reason (rc=$RC): $(printf '%s' "$OUT" | head -3)"; fi

# ── M2 hand-typed value ─────────────────────────────────────────────────────
echo "M2 hand-typed badge value (anchors-1 -> anchors-999)"
cp -a "$tmp/good" "$tmp/m2"
python3 - "$tmp/m2/README.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
m = s.replace('anchors-1-', 'anchors-999-', 1)
assert m != s, "M2 mutation did not apply"
open(p, 'w').write(m)
PY
run_gate "$tmp/m2"
if [ "$RC" -eq 1 ] && printf '%s' "$OUT" | grep -q 'C2'; then
    if printf '%s' "$OUT" | grep -q 'C1'; then bad "M2 failed but C1 also fired (wrong reason)"; else ok "M2 hand-typed value -> FAIL on C2 only"; fi
else bad "M2 survived or failed for the wrong reason (rc=$RC): $(printf '%s' "$OUT" | head -3)"; fi

# ── M3 stale catalog digest ─────────────────────────────────────────────────
echo "M3 stale progressive/catalog.json source_sha256"
cp -a "$tmp/good" "$tmp/m3"
python3 - "$tmp/m3/progressive/catalog.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["source_sha256"] = "0" * 64
json.dump(d, open(p, "w"))
PY
run_gate "$tmp/m3"
if [ "$RC" -eq 1 ] && printf '%s' "$OUT" | grep -q 'C1' && printf '%s' "$OUT" | grep -qi 'catalog'; then
    ok "M3 stale catalog digest -> FAIL naming C1 + catalog"
else bad "M3 survived or failed for the wrong reason (rc=$RC): $(printf '%s' "$OUT" | head -4)"; fi

# ── M4 stale index digest ───────────────────────────────────────────────────
echo "M4 stale constitution_index.yaml source_sha256"
cp -a "$tmp/good" "$tmp/m4"
python3 - "$tmp/m4/constitution_index.yaml" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
i = s.index("source_sha256: '")
j = s.index("'", i + len("source_sha256: '"))
m = s[:i] + "source_sha256: '" + "0" * 64 + s[j:]
assert m != s, "M4 mutation did not apply"
open(p, 'w').write(m)
PY
run_gate "$tmp/m4"
if [ "$RC" -eq 1 ] && printf '%s' "$OUT" | grep -q 'C1' && printf '%s' "$OUT" | grep -qi 'constitution_index'; then
    ok "M4 stale index digest -> FAIL naming C1 + constitution_index"
else bad "M4 survived or failed for the wrong reason (rc=$RC): $(printf '%s' "$OUT" | head -4)"; fi

# ── M5 badge computer removed -> BLIND ──────────────────────────────────────
echo "M5 badge computer removed"
cp -a "$tmp/good" "$tmp/m5"
rm -f "$tmp/m5/scripts/badges/compute_badges.sh"
run_gate "$tmp/m5"
if [ "$RC" -eq 2 ] && printf '%s' "$OUT" | grep -q 'BLIND'; then ok "M5 no computer -> BLIND (exit 2), never a PASS"
else bad "M5 did not go BLIND (rc=$RC): $(printf '%s' "$OUT" | head -3)"; fi

# ── M6 the digest's only source removed -> BLIND ────────────────────────────
echo "M6 Constitution.md removed (the digest's only source)"
cp -a "$tmp/good" "$tmp/m6"
rm -f "$tmp/m6/Constitution.md"
run_gate "$tmp/m6"
if [ "$RC" -eq 2 ] && printf '%s' "$OUT" | grep -q 'BLIND'; then ok "M6 missing source -> BLIND (exit 2), never a PASS"
else bad "M6 did not go BLIND (rc=$RC): $(printf '%s' "$OUT" | head -3)"; fi

echo
if [ "$fail" -eq 0 ]; then
    echo "RESULT: PASS — $pass/$((pass + fail)) mutants detected for their intended reason; the gate is load-bearing"
    exit 0
fi
echo "RESULT: FAIL — $fail of $((pass + fail)) mutants survived or failed for the wrong reason"
exit 1
