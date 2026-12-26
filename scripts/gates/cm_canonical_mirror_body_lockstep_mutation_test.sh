#!/usr/bin/env bash
# cm_canonical_mirror_body_lockstep_mutation_test.sh — paired §1.1 mutation test for
# CM-CANONICAL-MIRROR-BODY-LOCKSTEP (§11.4.230).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §1.1 forbids a gate that cannot fail; §11.4.115(F) forbids trusting a guard never
# observed failing on the genuinely-broken artifact; §11.4.194(6)(d) forbids relying on
# the author's own mutation set alone. This suite mutates ONE CONDITION at a time (D43:
# never an artefact, never merely deleting a literal the gate greps for) and asserts the
# verdict flips. The two conditions §11.4.230 itself names as golden-BAD fixtures are M1
# and M2 — both of them pass every OTHER gate in this tree today, which is why this suite
# exists.
#
#   G0   golden-FALSE: the REAL repository                       -> PASS (0)
#   M1   canonical-only body edit (fixture i)                    -> FAIL (1), naming 11.4.230
#   M2   the same edit in EVERY full-block mirror, canonical
#        untouched (fixture ii)                                  -> FAIL (1)
#   M3   a mirror carries the block TWICE                        -> FAIL (1)
#   M4   a mirror loses the block                                -> FAIL (1)
#   M5   a row declares compact-pointer while the mirror carries
#        a full block                                            -> FAIL (1)
#   M6   gate mutation: the body-equality comparison is removed  -> the MUTANT returns 0 on
#                                                                  M2's tree
#   M6b  …while the REAL gate still FAILs that same tree          -> 1 (discriminating: the
#                                                                  suite can tell them apart)
#   M7   the declared scope is empty                             -> BLIND (2), never PASS
#   M8   a declared mirror is absent from the tree               -> BLIND (2), never PASS
#   M9   the config row is malformed (two fields)                -> BLIND (2)
#   M10  the comparison is made blind (always MATCH)              -> BLIND (2), caught by the
#                                                                  control needle
#   M11  --repo names a directory that does not exist            -> BLIND (2), never PASS
#   M12  --help                                                  -> exit 0
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/gates/cm_canonical_mirror_body_lockstep_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The repository this file lives in (G0 READS it and never writes it), the gate under
#   test, and `config/canonical_mirror_lockstep.tsv`.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `ok`/`NOT ok` line per assertion, a summary, exit 0 when every assertion passed
#   and exit 1 otherwise.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Builds throwaway SHADOW trees (copies of the three governance files plus the config)
#   under `$(mktemp -d)` and removes them on exit. The measured repository is never
#   written: every mutation lands in a copy, so a failing run cannot damage the corpus
#   (§11.4.287(C)(3) — every delete target is a child of a root this suite created).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp, cp, sed.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   scripts/gates/cm_canonical_mirror_body_lockstep.sh — the gate under test
#   config/canonical_mirror_lockstep.tsv               — the declared scope it reads
#   §1.1 · §11.4.115(F) · §11.4.194(6)(d) · §11.4.230 (E) · §11.4.201(6)
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate="$here/cm_canonical_mirror_body_lockstep.sh"
repo="$(cd "$here/../.." && pwd)"
. "$repo/scripts/gates/lib/carrier_body.sh"
pass=0; fail=0
ok()  { echo "ok      — $*"; pass=$((pass + 1)); }
bad() { echo "NOT ok  — $*"; fail=$((fail + 1)); }

tmp="$(mktemp -d "${TMPDIR:-/tmp}/cmmbl_mut.XXXXXX")" || { echo "mktemp failed" >&2; exit 1; }
cleanup() { [ -d "${tmp:-}" ] && rm -rf -- "${tmp:?}"; }
trap cleanup EXIT

# shadow tree: the three governance files + the config, nothing else
shadow() {
    local d="$1"
    mkdir -p "$d/config"
    cp "$repo/Constitution.md" "$d/" || return 1
    cp -L "$(carrier_body "$repo" CLAUDE.md)" "$d/CLAUDE.md" || return 1
    cp -L "$(carrier_body "$repo" AGENTS.md)" "$d/AGENTS.md" || return 1
    cp "$repo/config/canonical_mirror_lockstep.tsv" "$d/config/" || return 1
}
run_gate() { bash "$1" --repo "$2" --quiet >/dev/null 2>&1; echo $?; }

# ── G0: the real repository is in lockstep (the gate is not a blanket refuser) ──
rc="$(run_gate "$gate" "$repo")"
[ "$rc" -eq 0 ] && ok "G0 golden-FALSE: the real repository PASSes (rc=0)" \
                || bad "G0 the real repository did not PASS (rc=$rc)"

# ── M1: canonical-only body edit — §11.4.230's own golden-BAD fixture (i) ─────
s1="$tmp/s1"; shadow "$s1"
python3 - "$s1/Constitution.md" <<'PY'
import sys
p = sys.argv[1]; t = open(p, encoding='utf-8').read()
t = t.replace("The explicit efficiency target is a **4–5× reduction",
              "The explicit efficiency target is a **5–6× reduction", 1)
open(p, "w", encoding='utf-8').write(t)
PY
rc="$(run_gate "$gate" "$s1")"
[ "$rc" -eq 1 ] && ok "M1 canonical-only edit FAILs (rc=1)" || bad "M1 canonical-only edit gave rc=$rc, want 1"
# captured FIRST, then grepped: `| grep -q` closes the pipe early and under `pipefail` the
# gate's SIGPIPE makes the pipeline non-zero even when the needle WAS found.
m1_out="$(bash "$gate" --repo "$s1" --quiet 2>/dev/null)"
printf '%s\n' "$m1_out" | grep -q 'FAIL: 11\.4\.230' \
    && ok "M1b the FAIL line NAMES the anchor (a verdict with no diagnosis is not a finding)" \
    || bad "M1b the FAIL output did not name anchor 11.4.230"

# ── M2: the same edit in EVERY full-block mirror, canonical untouched — fixture (ii) ──
s2="$tmp/s2"; shadow "$s2"
python3 - "$s2" <<'PY'
import sys, os
d = sys.argv[1]
for name in ("CLAUDE.md", "AGENTS.md"):
    p = os.path.join(d, name); t = open(p, encoding='utf-8').read()
    t = t.replace("The explicit efficiency target is a **4–5× reduction",
                  "The explicit efficiency target is a **5–6× reduction", 1)
    open(p, "w", encoding='utf-8').write(t)
PY
rc="$(run_gate "$gate" "$s2")"
[ "$rc" -eq 1 ] && ok "M2 mirrors-edited-consistently FAILs (rc=1) — golden-BAD fixture (ii) is caught" \
                || bad "M2 mirrors-edited-consistently gave rc=$rc, want 1"

# ── M3: a mirror carries the block twice (duplication, not drift) ─────────────
s3="$tmp/s3"; shadow "$s3"
printf '\n**§11.4.230 — duplicate fixture block-start**\nA second copy that must never exist.\n' >>"$s3/CLAUDE.md"
rc="$(run_gate "$gate" "$s3")"
[ "$rc" -eq 1 ] && ok "M3 a duplicated block-start in a mirror FAILs (rc=1)" || bad "M3 duplication gave rc=$rc, want 1"

# ── M4: a mirror loses the block entirely ────────────────────────────────────
s4="$tmp/s4"; shadow "$s4"
# The mutation removes the `**§` START FORM rather than rewording the title: rewording leaves the
# block present (the extractor keys on the start form, not the title), and a mutation that does
# not actually change the CONDITION proves nothing (D43).
python3 - "$s4/AGENTS.md" <<'PY'
import sys
p = sys.argv[1]; t = open(p, encoding='utf-8').read()
t = t.replace("**§11.4.230 — Parallelized-pipeline methodology",
              "**section 11.4.230 (start form removed) — Parallelized-pipeline methodology", 1)
open(p, "w", encoding='utf-8').write(t)
PY
rc="$(run_gate "$gate" "$s4")"
[ "$rc" -eq 1 ] && ok "M4 a mirror that lost its block-start FAILs (rc=1)" || bad "M4 missing-block gave rc=$rc, want 1"
# M4b: the block is PRESENT but its body was replaced — drift, not absence.
s4b="$tmp/s4b"; shadow "$s4b"
python3 - "$s4b/AGENTS.md" <<'PY'
import sys, re
p = sys.argv[1]; lines = open(p, encoding='utf-8').read().splitlines()
start = next(i for i, l in enumerate(lines) if l.startswith("**§11.4.230"))
nxt = next((i for i in range(start + 1, len(lines)) if re.match(r'^(?:###[ \t]+§|\*\*§)', lines[i])), len(lines))
lines[start + 1:nxt] = ["One sentence that is not the canonical body.", ""]
open(p, "w", encoding='utf-8').write("\n".join(lines))
PY
rc="$(run_gate "$gate" "$s4b")"
[ "$rc" -eq 1 ] && ok "M4b a present-but-replaced mirror body FAILs (rc=1)" || bad "M4b replaced body gave rc=$rc, want 1"

# ── M5: declared compact-pointer while the mirror carries a full block ───────
s5="$tmp/s5"; shadow "$s5"
printf '11.4.230\tCLAUDE.md\tcompact-pointer\n11.4.230\tAGENTS.md\tcompact-pointer\n' >"$s5/config/canonical_mirror_lockstep.tsv"
rc="$(run_gate "$gate" "$s5")"
[ "$rc" -eq 1 ] && ok "M5 a pointer declared compact that carries a full block FAILs (rc=1)" \
                || bad "M5 mis-declared form gave rc=$rc, want 1"

# ── M6 / M6b: gate mutation — remove the equality comparison ─────────────────
mkdir -p "$tmp/gates"
sed 's|return ("MATCH" if a == b else "MISMATCH"), digest(a), digest(b)|return ("MATCH"), digest(a), digest(b)|' \
    "$gate" >"$tmp/gates/mutant.sh"
if grep -q 'return ("MATCH"), digest(a), digest(b)' "$tmp/gates/mutant.sh"; then
    # A single-site mutant cannot produce a silent green: the control needle sees that the
    # comparison no longer distinguishes drift, so the mutant reports BLIND (2). That is the
    # needle doing its job (§11.4.201(6)-(7)) — a blind comparison cannot ride in behind a PASS.
    rc="$(run_gate "$tmp/gates/mutant.sh" "$s2")"
    [ "$rc" -eq 2 ] && ok "M6 a comparison-deleted MUTANT is caught by the needle → BLIND (rc=2), never PASS" \
                    || bad "M6 the single-site mutant gave rc=$rc, want 2 (the needle is not load-bearing)"
    # M6c: remove BOTH the comparison and the needle and the mutant goes GREEN on M2's tree.
    # That proves the equality comparison itself — not the needle, not the config parse — is the
    # line that catches golden-BAD fixture (ii).
    python3 - "$gate" "$tmp/gates/twosite.sh" <<'PY2'
import sys
src, dst = sys.argv[1], sys.argv[2]
t = open(src, encoding='utf-8').read()
t = t.replace('return ("MATCH" if a == b else "MISMATCH"), digest(a), digest(b)',
              'return ("MATCH"), digest(a), digest(b)', 1)
t = t.replace('[ "$n_rc" -eq 0 ] || verdict_blind BLIND',
              ': "needle disabled by the mutation suite"', 1)
open(dst, "w", encoding='utf-8').write(t)
PY2
    rc="$(run_gate "$tmp/gates/twosite.sh" "$s2")"
    [ "$rc" -eq 0 ] && ok "M6c with BOTH the comparison and the needle removed the mutant returns 0 on M2's tree, so the equality check is the load-bearing line" \
                    || bad "M6c the two-site mutant gave rc=$rc on M2's tree, want 0"
    rc="$(run_gate "$gate" "$s2")"
    [ "$rc" -eq 1 ] && ok "M6b the REAL gate FAILs that same tree (the suite discriminates)" \
                    || bad "M6b the real gate gave rc=$rc on M2's tree"
else
    bad "M6 the mutation site was not found in the gate (the gate changed shape); the mutation proves nothing"
fi

# ── M7: empty declared scope is not a clean corpus ──────────────────────────
s7="$tmp/s7"; shadow "$s7"
printf '# only comments\n' >"$s7/config/canonical_mirror_lockstep.tsv"
rc="$(run_gate "$gate" "$s7")"
[ "$rc" -eq 2 ] && ok "M7 an empty scope reports BLIND (rc=2), never PASS" || bad "M7 empty scope gave rc=$rc, want 2"

# ── M8: a declared mirror is absent ─────────────────────────────────────────
s8="$tmp/s8"; shadow "$s8"; rm -f "$s8/AGENTS.md"
rc="$(run_gate "$gate" "$s8")"
[ "$rc" -eq 2 ] && ok "M8 an absent declared mirror reports BLIND (rc=2), never PASS" || bad "M8 absent mirror gave rc=$rc, want 2"

# ── M9: malformed config row ────────────────────────────────────────────────
s9="$tmp/s9"; shadow "$s9"
printf '11.4.230\tCLAUDE.md\n' >"$s9/config/canonical_mirror_lockstep.tsv"
rc="$(run_gate "$gate" "$s9")"
[ "$rc" -eq 2 ] && ok "M9 a malformed config row reports BLIND (rc=2)" || bad "M9 malformed config gave rc=$rc, want 2"

# ── M10: a blind comparison must be caught by the control needle ────────────
sed 's|return ("MATCH" if a == b else "MISMATCH"), digest(a), digest(b)|return ("MATCH"), digest(a), digest(b)|' \
    "$gate" >"$tmp/gates/blind.sh"
rc="$(run_gate "$tmp/gates/blind.sh" "$repo")"
[ "$rc" -eq 2 ] && ok "M10 an always-MATCH comparison is caught by the needle → BLIND (rc=2)" \
                || bad "M10 the blind comparison gave rc=$rc, want 2 (the needle is not load-bearing)"

# ── M11/M12: argument handling ──────────────────────────────────────────────
rc="$(run_gate "$gate" "$tmp/does-not-exist")"
[ "$rc" -eq 2 ] && ok "M11 a non-existent --repo reports BLIND (rc=2), never PASS" || bad "M11 bad --repo gave rc=$rc, want 2"
bash "$gate" --help >/dev/null 2>&1 && ok "M12 --help exits 0" || bad "M12 --help did not exit 0"

echo
echo "SUMMARY passed=$pass failed=$fail"
[ "$fail" -eq 0 ] && { echo "MUTATION-TEST: PASS"; exit 0; }
echo "MUTATION-TEST: FAIL"
exit 1
