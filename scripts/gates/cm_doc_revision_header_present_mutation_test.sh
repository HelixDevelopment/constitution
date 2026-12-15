#!/usr/bin/env bash
# cm_doc_revision_header_present_mutation_test.sh — paired §1.1 mutation test for
# CM-DOC-REVISION-HEADER-PRESENT (§11.4.44).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §1.1 forbids a gate that cannot fail, and §11.4.115(F) forbids trusting a guard
# never observed failing on the genuinely-broken artifact. This suite mutates ONE
# condition at a time and asserts the gate's verdict flips accordingly, in BOTH
# directions plus the one everyone forgets — the BLIND one:
#
#   G0    golden-FALSE: the real repository                     -> PASS (0)
#   M1    a header-less document is planted                     -> FAIL (1), and the
#                                                                  FAIL: line NAMES
#                                                                  the offending doc
#   M2    a header is added to it                               -> PASS (0)
#   M3    the corpus enumerates ZERO documents                  -> BLIND (2), never PASS
#   M3b   …and the ENGINE ALONE says PASS on that same tree      -> rc 0, which is the
#                                                                  FALSE-NULL this gate
#                                                                  exists to convert
#   M4    the gate's total==0 guard is deleted (gate mutation)  -> the mutant returns
#                                                                  PASS (0) on that
#                                                                  corpus, so M3 is
#                                                                  load-bearing
#   M5    the gate's own engine is ABSENT                       -> BLIND (2), never PASS
#   M6    the gate's FAIL branch is deleted (gate mutation)     -> the mutant returns 0
#                                                                  on M1's corpus
#   M6b   …while the real gate still FAILs it                   -> 1 (discriminating:
#                                                                  the suite can TELL
#                                                                  them apart)
#   M7    a consumer tree is measured with the gate repo's OWN
#         exemption list instead of its own                     -> FAIL (1), never PASS
#                                                                  (the wrong list errs
#                                                                  to refusal, measured)
#   M8    the exemption list is malformed                       -> BLIND (2)
#   M9    an explicitly named exemption list does not exist     -> BLIND (2), never a
#                                                                  silent zero-exemption
#                                                                  run
#   M10   the engine produces NO output                         -> BLIND (2)
#   M11   the engine ALWAYS says PASS (a blind instrument)      -> BLIND (2), caught by
#                                                                  the control needle
#   M11b  the needle assertion is deleted (gate mutation)       -> the same always-PASS
#                                                                  engine yields PASS
#                                                                  (0), so the needle
#                                                                  is what catches it
#   M12   the engine CONTRADICTS itself (exit 0, VERDICT FAIL)  -> BLIND (2)
#   M13   --root names a directory that does not exist          -> BLIND (2), never PASS
#   M14   --help                                                -> exit 0
#   M15   the gate runs over a tree carrying real debt           -> the tree's bytes are
#                                                                  UNCHANGED: the gate
#                                                                  reports the debt and
#                                                                  never repairs it (a
#                                                                  gate that fixed the
#                                                                  document would erase
#                                                                  the very evidence it
#                                                                  exists to report)
#
# M3/M3b/M4 are the §11.4.201(6) FALSE-NULL pair, and they are the reason this gate
# is not a one-line "run the tool and forward its exit code": MEASURED 2026-12-06, on a
# tree with no `docs/` at all and an empty exemption list, `doc_header_scaffold.py
# --check` prints `SUMMARY total=0 …` and `VERDICT: PASS (every IN-scope document
# carries a canonical revision header)` and exits **0**. A broken walk and a compliant
# corpus return the identical green there; only the gate's zero-enumeration guard tells
# them apart, which is what M3b/M4 pin.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/gates/cm_doc_revision_header_present_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The repository this file lives in (G0 READS the real corpus; it never writes it),
#   the gate under test, and its engine `scripts/testing/doc_header_scaffold.py`.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `ok`/`NOT ok` line per assertion, a summary, and:
#     exit 0  every assertion passed
#     exit 1  at least one assertion failed
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Builds throwaway fixtures, shadow gate repos and stub engines under `mktemp -d`
#   and removes them on exit. It never writes into the measured repository, so it
#   cannot change a document's header (the gate is read-only by contract and this
#   suite keeps its own fixtures similarly disposable, §11.4.287(C)(3): every delete
#   target is a child of a root this suite created).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp, sed, awk, the gate under test and its engine.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   scripts/gates/cm_doc_revision_header_present.sh — the gate under test
#   scripts/testing/doc_header_scaffold.py           — the engine the gate delegates to
#   scripts/gates/cm_doc_reachability_mutation_test.sh — the same shadow-gate-repo shape
#   §1.1 paired mutation · §11.4.201(6) false-null · §11.4.273 control needle ·
#   §11.4.115(F) a guard must be observed failing · §11.4.44 the mandate
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$here/../.." && pwd)"
gate="$repo/scripts/gates/cm_doc_revision_header_present.sh"
engine="$repo/scripts/testing/doc_header_scaffold.py"
pf_rule="$repo/scripts/testing/pi_frontmatter.py"

pass=0 fail=0
ok()    { echo "ok     - $1"; pass=$((pass + 1)); }
notok() { echo "NOT ok - $1"; fail=$((fail + 1)); }

[ -f "$gate" ]   || { echo "NOT ok - gate missing: $gate";   echo "RESULT: FAIL 0 passed, 1 failed"; exit 1; }
[ -f "$engine" ] || { echo "NOT ok - engine missing: $engine"; echo "RESULT: FAIL 0 passed, 1 failed"; exit 1; }

work="$(mktemp -d "${TMPDIR:-/tmp}/cmdrhp.XXXXXX")" || { echo "NOT ok - mktemp failed"; exit 1; }
cleanup() { [ -n "${work:-}" ] && [ -d "$work" ] && rm -rf -- "${work:?}"; }
trap cleanup EXIT

# ── fixture helpers ──────────────────────────────────────────────────────────
# A fixture is deliberately CONSUMER-SHAPED: it ships no scripts/testing/ (so it cannot
# supply its own engine) and it carries its OWN exemption list, which is what a real
# governed project does. The list is comment-only, i.e. a project declaring "zero
# exemptions" — a shape the engine supports and the gate must not refuse.
mkfix() {
    local d="$1"
    mkdir -p "$d/docs"
    printf '# Fixture document\n\n**Revision:** 1\n**Last modified:** 2026-12-04T00:00:00Z\n' \
        > "$d/docs/good.md"
    printf '# fixture exemption list — intentionally empty (this project exempts nothing)\n' \
        > "$d/exemptions.tsv"
}

# A compliant header block, reusable for M2.
good_header() {
    local f="$1"
    printf '# Fixture document\n\n**Revision:** 2\n**Last modified:** 2026-12-06T00:00:00Z\n' > "$f"
}

run_gate()      { bash "$gate" --root "$1" --exemptions "$1/exemptions.tsv" --quiet >/dev/null 2>&1; echo $?; }
run_gate_out()  { bash "$gate" --root "$1" --exemptions "$1/exemptions.tsv" --quiet 2>&1; }
# Deliberately NO --exemptions: the gate falls back to the list beside its OWN engine.
run_gate_noex() { bash "$gate" --root "$1" --quiet >/dev/null 2>&1; echo $?; }

# A mutant gate must live in a SHADOW GATE-REPO of its own, because the gate resolves
# its engine relative to ITSELF (that is the fix the sibling gate's M6 pinned). Dropping
# a mutant anywhere else makes it fail for the wrong reason — which is how a mutation
# test lies.
#   mode=with-engine     <shadow>/scripts/{gates/<gate>,testing/doc_header_scaffold.py}
#   mode=without-engine  <shadow>/scripts/gates/<gate> only
#   mode=<path>          <shadow>/scripts/gates/<gate> + that file AS the engine
# With an engine, the engine's shared frontmatter rule (testing/pi_frontmatter.py, loaded
# from beside the engine) is copied too; without it the engine exits 2 for the wrong reason.
mk_shadow() {
    local d="$1" src="$2" mode="$3"
    mkdir -p "$d/scripts/gates"
    cp "$src" "$d/scripts/gates/cm_doc_revision_header_present.sh"
    case "$mode" in
        without-engine) : ;;
        with-engine)    mkdir -p "$d/scripts/testing"
                        cp "$engine" "$d/scripts/testing/doc_header_scaffold.py"
                        cp "$pf_rule" "$d/scripts/testing/pi_frontmatter.py" ;;
        *)              mkdir -p "$d/scripts/testing"
                        cp "$mode" "$d/scripts/testing/doc_header_scaffold.py"
                        cp "$pf_rule" "$d/scripts/testing/pi_frontmatter.py" ;;
    esac
    echo "$d/scripts/gates/cm_doc_revision_header_present.sh"
}

# ── G0: golden-FALSE — the real corpus must PASS (this gate is not always-fail) ──
rc=$(bash "$gate" --quiet >/dev/null 2>&1; echo $?)
if [ "$rc" = 0 ]; then
    ok "G0 golden-FALSE: the real repository PASSes (rc=0), so the gate is not an always-fail instrument"
else
    notok "G0 golden-FALSE: real repository returned rc=$rc, expected 0"
fi

# ── M1: a header-less document is planted -> FAIL, and the doc is NAMED ─────
f1="$work/f1"; mkfix "$f1"
printf '# Undeclared document\n\nThis document carries no revision header.\n' > "$f1/docs/undeclared.md"
rc=$(run_gate "$f1")
if [ "$rc" = 1 ]; then
    ok "M1 header-less document -> FAIL (rc=1)"
else
    notok "M1 header-less document -> rc=$rc, expected 1 (the gate did not catch a missing header)"
fi
out1="$(run_gate_out "$f1")"
if printf '%s\n' "$out1" | grep -qE '^FAIL: +docs/undeclared\.md '; then
    ok "M1b the FAIL names the offending path (§11.4.32(3)): docs/undeclared.md"
else
    notok "M1b the FAIL did not name docs/undeclared.md (which path is owed work?)"
fi

# ── M2: give it a header -> PASS ────────────────────────────────────────────
good_header "$f1/docs/undeclared.md"
rc=$(run_gate "$f1")
if [ "$rc" = 0 ]; then
    ok "M2 header added -> PASS (rc=0)"
else
    notok "M2 header added -> rc=$rc, expected 0 (gate stuck FAIL)"
fi

# ── M3 / M3b: ZERO documents is BLIND... while the engine alone says PASS ───
f3="$work/f3"; mkdir -p "$f3"
printf '# Zero documents under docs/\n' > "$f3/exemptions.tsv"   # comment-only list
rc_engine=$(python3 "$engine" --check --quiet --root "$f3" --exemptions "$f3/exemptions.tsv" \
            >/dev/null 2>&1; echo $?)
rc=$(run_gate "$f3")
if [ "$rc_engine" = 0 ] && [ "$rc" = 2 ]; then
    ok "M3/M3b zero-document corpus: the ENGINE alone says PASS (rc=0 — the false-null) while the GATE says BLIND (rc=2), so the guard is what distinguishes them"
else
    notok "M3/M3b zero-document corpus: engine rc=$rc_engine (expected 0, the false-null this gate exists for), gate rc=$rc (expected 2)"
fi

# ── M4: delete the gate's zero-enumeration guard -> the mutant PASSes it ────
mut4="$work/mut4.sh"; cp "$gate" "$mut4"
sed -i 's/^if \[ "\$total" -eq 0 \]; then$/if false; then/' "$mut4"
if grep -q '^if false; then$' "$mut4" && ! grep -q '^if \[ "\$total" -eq 0 \]; then$' "$mut4"; then
    mut4_gate="$(mk_shadow "$work/mut4" "$mut4" with-engine)"
    rc=$(bash "$mut4_gate" --root "$f3" --exemptions "$f3/exemptions.tsv" --quiet >/dev/null 2>&1; echo $?)
    if [ "$rc" = 0 ]; then
        ok "M4 gate mutation (zero-enumeration guard removed) -> returns PASS (0) on the zero-document corpus, so M3's assertion is what catches a blind walk"
    else
        notok "M4 gate mutation did not take effect (rc=$rc, expected 0) — the zero-enumeration guard may be unreachable by other means"
    fi
else
    notok "M4 could not construct the zero-enumeration mutation (the 'if [ \"\$total\" -eq 0 ]' line changed — update this test with the gate)"
fi

# ── M5: the gate's OWN engine is absent -> BLIND, never PASS ────────────────
mut5_gate="$(mk_shadow "$work/mut5" "$gate" without-engine)"
rc=$(bash "$mut5_gate" --root "$f1" --exemptions "$f1/exemptions.tsv" --quiet >/dev/null 2>&1; echo $?)
out5="$(bash "$mut5_gate" --root "$f1" --exemptions "$f1/exemptions.tsv" --quiet 2>&1)"
if [ "$rc" = 2 ] && printf '%s' "$out5" | grep -qi 'engine\|instrument\|scanner'; then
    ok "M5 absent engine -> BLIND (rc=2) naming the missing instrument, NOT a silent PASS"
else
    notok "M5 absent engine -> rc=$rc (expected 2) and/or the message did not name the missing instrument"
fi

# ── M6 / M6b: delete the gate's FAIL branch -> the mutant misses M1's corpus ─
mut6="$work/mut6.sh"; cp "$gate" "$mut6"
sed -i 's/^if \[ "\$engine_rc" -eq 1 \]; then$/if false; then/' "$mut6"
if grep -q '^if false; then$' "$mut6" && ! grep -q '^if \[ "\$engine_rc" -eq 1 \]; then$' "$mut6"; then
    mut6_gate="$(mk_shadow "$work/mut6" "$mut6" with-engine)"
    printf '# Another undeclared document\n\nno header\n' > "$f1/docs/undeclared2.md"
    rc_mut=$(bash "$mut6_gate" --root "$f1" --exemptions "$f1/exemptions.tsv" --quiet >/dev/null 2>&1; echo $?)
    rc_real=$(run_gate "$f1")
    if [ "$rc_mut" = 0 ] && [ "$rc_real" = 1 ]; then
        ok "M6/M6b FAIL branch removed -> the mutant PASSes (0) a corpus the real gate FAILs (1): THIS suite's M1 assertion is what catches a real missing header"
    else
        notok "M6/M6b discrimination failed: mutant rc=$rc_mut (expected 0), real gate rc=$rc_real (expected 1)"
    fi
    rm -f "$f1/docs/undeclared2.md"
else
    notok "M6 could not construct the FAIL-branch mutation (the 'if [ \"\$engine_rc\" -eq 1 ]' line changed — update this test with the gate)"
fi

# ── M7: measuring a consumer tree with the gate repo's OWN exemption list ───
# MEASURED 2026-12-06: the constitution's 32 no-H1 rows cover no document in a consumer
# tree, so every one of them reports STALE-EXEMPT. The wrong list therefore errs to
# REFUSAL, never to a false green — the property worth pinning, because the opposite
# (silently exempting a consumer's real gaps) would be a PASS-bluff channel.
f7="$work/f7"; mkfix "$f7"
rc=$(run_gate_noex "$f7")
if [ "$rc" = 1 ]; then
    ok "M7 consumer tree without its own exemption list -> FAIL (1), never a silent PASS on inherited exemptions"
else
    notok "M7 consumer tree without its own exemption list -> rc=$rc, expected 1 (inherited exemptions must not read as compliance)"
fi

# ── M8: a malformed exemption list -> BLIND (the engine's own fail-closed path) ─
f8="$work/f8"; mkfix "$f8"
printf 'docs/good.md\tINVENTED-REASON\ttoo short to be a justification\n' > "$f8/exemptions.tsv"
rc=$(bash "$gate" --root "$f8" --exemptions "$f8/exemptions.tsv" --quiet >/dev/null 2>&1; echo $?)
if [ "$rc" = 2 ]; then
    ok "M8 malformed exemption list -> BLIND (rc=2), never PASS"
else
    notok "M8 malformed exemption list -> rc=$rc, expected 2"
fi

# ── M9: an EXPLICITLY named exemption list that does not exist -> BLIND ─────
# An absent list silently means "zero exempted" to the engine, which would make the
# caller believe their exemptions applied while none did. The gate refuses instead.
rc=$(bash "$gate" --root "$f7" --exemptions "$f7/typo-does-not-exist.tsv" --quiet >/dev/null 2>&1; echo $?)
if [ "$rc" = 2 ]; then
    ok "M9 explicitly named exemption list absent -> BLIND (rc=2), never a silent zero-exemption run"
else
    notok "M9 explicitly named exemption list absent -> rc=$rc, expected 2"
fi

# ── M10: the engine produces NO output -> BLIND ─────────────────────────────
stub10="$work/stub_silent.py"
printf '#!/usr/bin/env python3\nimport sys\nsys.exit(0)\n' > "$stub10"
mut10_gate="$(mk_shadow "$work/mut10" "$gate" "$stub10")"
rc=$(bash "$mut10_gate" --root "$f1" --exemptions "$f1/exemptions.tsv" --quiet >/dev/null 2>&1; echo $?)
if [ "$rc" = 2 ]; then
    ok "M10 engine exits 0 with no output -> BLIND (rc=2), not a pass on unparseable evidence"
else
    notok "M10 silent engine -> rc=$rc, expected 2"
fi

# ── M11 / M11b: an ALWAYS-PASS engine -> BLIND via the control needle ───────
# The blind instrument that says "no debt" on every tree it is pointed at is the exact
# false-null §11.4.201(6)/§11.4.273 forbid. The needle runs the SAME engine at a
# synthetic header-less document: an engine that cannot report THAT as debt cannot be
# believed when it reports a real corpus as clean.
stub11="$work/stub_always_pass.py"
cat > "$stub11" <<'PY'
#!/usr/bin/env python3
import sys
print("SUMMARY total=5 compliant=5 (ok=5 annotated=0 date-only=0) missing=0 offset=0 "
      "refused-noh1=0 exempt-noh1=0 stale-exempt=0 unreadable=0 generated-exempt=0 "
      "created=0 normalised=0")
print("VERDICT: PASS (every IN-scope document carries a canonical revision header)")
sys.exit(0)
PY
mut11_gate="$(mk_shadow "$work/mut11" "$gate" "$stub11")"
rc=$(bash "$mut11_gate" --root "$f1" --exemptions "$f1/exemptions.tsv" --quiet >/dev/null 2>&1; echo $?)
out11="$(bash "$mut11_gate" --root "$f1" --exemptions "$f1/exemptions.tsv" --quiet 2>&1)"
if [ "$rc" = 2 ] && printf '%s' "$out11" | grep -qi 'needle'; then
    ok "M11 always-PASS engine -> BLIND (rc=2) via the control needle, so a blind green is never forwarded as a PASS"
else
    notok "M11 always-PASS engine -> rc=$rc (expected 2) and/or the needle was not named as the reason"
fi

mut11b="$work/mut11b.sh"; cp "$gate" "$mut11b"
sed -i 's/^if \[ "\$needle_rc" -ne 1 \] || \[ "\$needle_named" -eq 0 \]; then$/if false; then/' "$mut11b"
if grep -q '^if false; then$' "$mut11b" && ! grep -q '^if \[ "\$needle_rc" -ne 1 \]' "$mut11b"; then
    mut11b_gate="$(mk_shadow "$work/mut11b" "$mut11b" "$stub11")"
    rc=$(bash "$mut11b_gate" --root "$f1" --exemptions "$f1/exemptions.tsv" --quiet >/dev/null 2>&1; echo $?)
    if [ "$rc" = 0 ]; then
        ok "M11b needle assertion removed -> the same always-PASS engine yields PASS (0), so the needle is load-bearing, not decoration"
    else
        notok "M11b needle-removal mutation did not take effect (rc=$rc, expected 0)"
    fi
else
    notok "M11b could not construct the needle mutation (the needle condition line changed — update this test with the gate)"
fi

# ── M12: the engine contradicts itself (exit 0, VERDICT: FAIL) -> BLIND ─────
stub12="$work/stub_contradiction.py"
cat > "$stub12" <<'PY'
#!/usr/bin/env python3
import sys
print("SUMMARY total=1 compliant=0 (ok=0 annotated=0 date-only=0) missing=1 offset=0 "
      "refused-noh1=0 exempt-noh1=0 stale-exempt=0 unreadable=0 generated-exempt=0 "
      "created=0 normalised=0")
print("VERDICT: FAIL (§11.4.44 debt remains: 1 document(s))")
sys.exit(0)
PY
mut12_gate="$(mk_shadow "$work/mut12" "$gate" "$stub12")"
rc=$(bash "$mut12_gate" --root "$f1" --exemptions "$f1/exemptions.tsv" --quiet >/dev/null 2>&1; echo $?)
if [ "$rc" = 2 ]; then
    ok "M12 self-contradicting engine (exit 0 + VERDICT: FAIL) -> BLIND (rc=2), never a pass on an incoherent instrument"
else
    notok "M12 self-contradicting engine -> rc=$rc, expected 2"
fi

# ── M13: --root names a directory that does not exist -> BLIND, never PASS ──
rc=$(bash "$gate" --root "$work/no-such-tree" --quiet >/dev/null 2>&1; echo $?)
if [ "$rc" = 2 ]; then
    ok "M13 --root naming a nonexistent directory -> BLIND (rc=2), never a pass on an unmeasurable tree"
else
    notok "M13 nonexistent --root -> rc=$rc, expected 2"
fi

# ── M14: --help is a working, non-failing affordance ────────────────────────
rc=$(bash "$gate" --help >/dev/null 2>&1; echo $?)
helptext="$(bash "$gate" --help 2>&1)"
if [ "$rc" = 0 ] && printf '%s' "$helptext" | grep -q 'Exit codes'; then
    ok "M14 --help exits 0 and prints the exit-code table (a truncated help would be a lie about the contract)"
else
    notok "M14 --help rc=$rc and/or the exit-code table was not printed"
fi

# ── M15: the gate REPORTS debt and never REPAIRS the measured tree ──────────
# A gate that rewrote the header would make its own FAIL disappear, converting the
# evidence of debt into a silent repair by the instrument that is supposed to report it
# — and it would also edit a document no author reviewed. The measured tree's bytes MUST
# be identical before and after.
f15="$work/f15"; mkfix "$f15"
printf '# Another undeclared document\n\nno header\n' > "$f15/docs/undeclared.md"
tree_digest() { ( cd "$1" && find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1 ); }
before15="$(tree_digest "$f15")"
rc=$(run_gate "$f15")
after15="$(tree_digest "$f15")"
if [ "$rc" = 1 ] && [ -n "$before15" ] && [ "$before15" = "$after15" ]; then
    ok "M15 the gate reports the debt (rc=1) and leaves the measured tree byte-identical — it never repairs a document"
else
    notok "M15 gate rc=$rc (expected 1) and/or the measured tree changed (before=$before15 after=$after15)"
fi

echo
echo "RESULT: $([ "$fail" -eq 0 ] && echo PASS || echo FAIL) $pass passed, $fail failed"
[ "$fail" -eq 0 ]
