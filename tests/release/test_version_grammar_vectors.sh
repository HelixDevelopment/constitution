#!/usr/bin/env bash
# Purpose:  ONE grammar, two implementations (review r3, findings F1 and F2): the release tag gate
#           scripts/gates/cm_release_tag_carry.sh and the version tool scripts/release/version_grammar.py
#           must agree on the §11.4.235(E.5) positional-digit carry grammar. This test
#             V1  runs every row of the shared table tests/release/version_grammar_vectors.tsv through BOTH
#                 implementations and compares each with its own column;
#             V2  checks the table's own invariants (tool=accept => gate=PASS, gate=FAIL => tool=refuse);
#             V3  runs a GENERATED corpus (every REL / REL-pre-N / REL-dev-GROUP shape built from the
#                 position values 0 1 9 10 00 01 99 100, one to three positions) through both and requires the
#                 same two invariants on every id, plus equivalence (gate PASS <=> tool accept) on the shapes
#                 the tool knows, excluding only the two tool-only rules "the pre number starts at 1" and "no
#                 position has a leading zero" (a single-position release before -pre-/-dev-, `074-pre-1`).
#           The gate is run once over a tag file and its per-tag `FAIL <tag>:` lines are read back; a control
#           needle (a known-FAIL and a known-PASS tag in the same file) proves the reading can see both.
# Usage:    bash tests/release/test_version_grammar_vectors.sh
#           Hermetic: bwrap --dev-bind / / --unshare-net env -i PATH="$PATH" TMPDIR="$TMPDIR" bash <this>
#           GATE_OVERRIDE / VG_OVERRIDE point the test at a mutated copy (the §1.1 mutant runners use them).
# Inputs:   tests/release/version_grammar_vectors.tsv, the gate, the tool
# Outputs:  PASS/FAIL lines + a total; exit 0 iff all passed
# Side-effects: a mktemp -d removed by a ${VAR:?}-guarded trap; HOME is never read or assigned
# Dependencies: bash, python3, awk
# Cross-references: §11.4.151, §11.4.235(E.5), §11.4.273 (control needles), §1.1, §11.4.276(C) (class-exhaustive)
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GATE="${GATE_OVERRIDE:-$REPO/scripts/gates/cm_release_tag_carry.sh}"
VG="${VG_OVERRIDE:-$REPO/scripts/release/version_grammar.py}"
TABLE="$REPO/tests/release/version_grammar_vectors.tsv"
for f in "$GATE" "$VG" "$TABLE"; do [ -f "$f" ] || { printf 'FATAL: missing %s\n' "$f"; exit 1; }; done
W="$(mktemp -d "${TMPDIR:-/tmp}/vg-vectors.XXXXXX")" || exit 1
case "$W" in "${TMPDIR:-/tmp}"/vg-vectors.*) ;; *) printf 'FATAL: unexpected scratch %s\n' "$W"; exit 1 ;; esac
trap 'rm -rf "${W:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }

# gate_verdicts FILE_OF_IDS -> "<id>\tPASS|FAIL" per id (the gate run once, its per-tag FAIL lines read back)
gate_verdicts() {
    local ids="$1" tags="$W/tags.$$" out
    { printf 'p-v074\n'; printf 'p-v73.8\n'; sed 's/^/p-v/' "$ids"; } >"$tags"   # control needles first
    out="$(bash "$GATE" --prefix p --tags-file "$tags" 2>&1)"
    printf '%s\n' "$out" >"$W/gate.out"
    python3 -I - "$ids" "$W/gate.out" <<'PY'
import sys
ids = [l.rstrip("\n") for l in open(sys.argv[1]) if l.strip()]
failed = set()
for line in open(sys.argv[2]):
    if line.startswith("FAIL p-v"):
        failed.add(line[len("FAIL p-v"):].split(": ", 1)[0])
if "074" not in failed or "73.8" in failed:
    print("NEEDLE-BROKEN"); sys.exit(0)        # the reader cannot see a FAIL, or sees one that is not there
for i in ids:
    print("%s\t%s" % (i, "FAIL" if i in failed else "PASS"))
PY
}
# tool_verdicts FILE_OF_IDS -> "<id>\taccept|refuse"
tool_verdicts() {
    python3 -I - "$VG" "$1" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("vg_under_test", sys.argv[1]); vg = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vg)
for i in (l.rstrip("\n") for l in open(sys.argv[2]) if l.strip()):
    try:
        vg.parse(i); print("%s\taccept" % i)
    except vg.Refused:
        print("%s\trefuse" % i)
PY
}

# ---- V1/V2: the shared table -------------------------------------------------------------------------------
grep -v -e '^#' -e '^[[:space:]]*$' "$TABLE" >"$W/rows"
cut -f1 "$W/rows" >"$W/ids"
n_rows="$(grep -c . "$W/rows")"
[ "$n_rows" -ge 30 ] && ok "V0 the table has $n_rows rows (at least 30)" || bad "V0 the table has only $n_rows rows"
gate_verdicts "$W/ids" >"$W/gv"; tool_verdicts "$W/ids" >"$W/tv"
if grep -qx NEEDLE-BROKEN "$W/gv"; then bad "V1n the gate reader's control needle failed (cannot tell FAIL from PASS)"
else ok "V1n control needle: the gate reader sees p-v074 FAIL and p-v73.8 PASS"; fi
while IFS=$'\t' read -r id want_g want_t why; do
    got_g="$(awk -F'\t' -v i="$id" '($1 "") == (i ""){print $2}' "$W/gv")"
    got_t="$(awk -F'\t' -v i="$id" '($1 "") == (i ""){print $2}' "$W/tv")"
    [ "$got_g" = "$want_g" ] && ok "V1g gate p-v$id = $want_g" || bad "V1g gate p-v$id: want $want_g, got [$got_g] ($why)"
    [ "$got_t" = "$want_t" ] && ok "V1t tool $id = $want_t" || bad "V1t tool $id: want $want_t, got [$got_t] ($why)"
    if [ "$want_t" = accept ] && [ "$want_g" != PASS ]; then bad "V2 table row $id: tool accepts what the gate FAILs"; fi
done <"$W/rows"
ok "V2 table invariants read (any violation is listed above as FAIL V2)"

# ---- V3: the generated corpus --------------------------------------------------------------------------------
python3 -I - >"$W/corpus" <<'PY'
import itertools
VALS = ["0", "1", "9", "10", "00", "01", "99", "100"]
groups = []
for n in (1, 2, 3):
    for t in itertools.product(VALS, repeat=n):
        groups.append(".".join(t))
rels = [g for g in groups if g.count(".") <= 1] + ["1.0.0", "9.9.9", "1.10.0", "1.0.10", "01.0.0"]
out = set()
for r in rels:
    out.add(r)
    for n in ("1", "2", "9", "10", "01", "00", "0", "99", "100"):
        out.add("%s-pre-%s" % (r, n))
for r in ("74", "1.0.0", "73.10", "074"):
    for g in groups:
        out.add("%s-dev-%s" % (r, g))
print("\n".join(sorted(out)))
PY
n_c="$(grep -c . "$W/corpus")"
gate_verdicts "$W/corpus" >"$W/cgv"; tool_verdicts "$W/corpus" >"$W/ctv"
if grep -qx NEEDLE-BROKEN "$W/cgv"; then bad "V3n the gate reader's control needle failed on the corpus run"; fi
viol="$(python3 -I - "$W/cgv" "$W/ctv" <<'PY'
import re, sys
g = dict(l.rstrip("\n").split("\t") for l in open(sys.argv[1]) if "\t" in l)
t = dict(l.rstrip("\n").split("\t") for l in open(sys.argv[2]) if "\t" in l)
bad = []
for i in sorted(t):
    if t[i] == "accept" and g.get(i) != "PASS":
        bad.append("tool accepts %s, gate %s" % (i, g.get(i)))
    if g.get(i) == "FAIL" and t[i] != "refuse":
        bad.append("gate FAILs %s, tool %s" % (i, t[i]))
    # equivalence on the tool's own shapes, except its two tool-only rules: the pre number starts at 1, and NO
    # position carries a leading zero (one spelling per id). Canon (E.5) binds a leading zero only in a dotted
    # group (i) and in the owned group (iii), so a single-position release before -pre-/-dev- (`074-pre-1`) PASSes
    # the gate; the tool refuses it because `074` and `74` would be two spellings of one release
    tool_only = re.search(r"-pre-0$", i) or re.match(r"0[0-9]+-(pre|dev)-", i)
    if g.get(i) == "PASS" and t[i] == "refuse" and not tool_only:
        bad.append("gate PASSes %s but the tool refuses it (the two grammars differ)" % i)
print("%d %d" % (len(t), len(bad)))
for b in bad[:5]:
    print(b)
PY
)"
read -r n_seen n_bad <<<"$(printf '%s\n' "$viol" | head -1)"
[ "${n_seen:-0}" = "$n_c" ] && ok "V3a both implementations judged all $n_c generated ids" || bad "V3a corpus size mismatch ($n_seen of $n_c)"
if [ "${n_bad:-1}" = 0 ]; then ok "V3b gate and tool agree on all $n_c generated ids (no accept/FAIL split, no PASS/refuse split)"
else bad "V3b gate and tool disagree on $n_bad generated ids: $(printf '%s\n' "$viol" | sed -n '2,6p' | tr '\n' '|')"; fi
n_cfail="$(grep -c $'\tFAIL$' "$W/cgv")"; n_cpass="$(grep -c $'\tPASS$' "$W/cgv")"
[ "$n_cfail" -gt 50 ] && [ "$n_cpass" -gt 50 ] && ok "V3c the corpus exercises both verdicts ($n_cpass PASS, $n_cfail FAIL)" \
    || bad "V3c the corpus is one-sided ($n_cpass PASS, $n_cfail FAIL)"

printf '\ntotal: PASS=%d FAIL=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] && { printf 'RESULT: PASS\n'; exit 0; } || { printf 'RESULT: FAIL\n'; exit 1; }
