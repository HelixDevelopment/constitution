#!/usr/bin/env bash
# tests/audit/test_zero_findings_sweep.sh — behavioural test for the §11.4.261(B)
# mechanical zero-findings audit sweep (`scripts/audit/zero_findings_sweep.sh`)
# and for its two consumer gates (sweep-machinery + monotone ratchet).
#
# ── What this proves (and why each case exists) ──────────────────────────────
#   T1  the sweep parses clean (`bash -n`) — a syntax-broken sweep is a
#       vacuous sweep.
#   T2  `--selftest` exits 0 AND reports all three §11.4.107(10) fixture
#       classes OK (golden-good / golden-bad / negative-control).
#   T3–T12  LIVE-FIRE, one disposable fixture tree per class: the sweep MUST
#       report the expected class AND ONLY that class. This is the load-bearing
#       anti-bluff assertion: a class whose detector was silently disconnected
#       reports nothing, and a detector that has become a blunt instrument
#       reports neighbours too. Both fail here.
#   T13 an EMPTY tree reports zero findings (no phantom findings).
#   T14 LEDGER RECORD SHAPE on a mixed fixture: every emitted row is valid JSON
#       carrying {finding_id, class, file, line, description, status,
#       tracker_ref, mitigation_evidence, sweep_version}; `class` is in the
#       closed 10-member vocabulary; `status` is in the closed disposition set
#       {closed, tracked, open}; `line` is a number; `file` is relative (no
#       absolute path leaks into a committed ledger).
#   T15 DETERMINISM: two runs over an unchanged tree are byte-identical
#       (§11.4.50) — a ledger that churns cannot be a ratchet baseline.
#   T16 READ-ONLY: the scanned tree's content hash is unchanged after a run
#       (the sweep may never mutate what it audits).
#   T17 PAIRED MUTATION (§1.1): break the `weak_spot` detector in a scratch
#       copy so it can never match; `--selftest` MUST then exit non-zero and
#       name `weak_spot`. Restoring the copy MUST return it to exit 0. FAILS
#       CLOSED if the mutation cannot be applied (an unmutable fixture proves
#       nothing).
#   T18 GATE INTEGRATION: the pair actually agrees — a ledger written with
#       `--out` plus a ratchet snapshot generated from `--summary-only` makes
#       CM-ZERO-FINDINGS-MONOTONE-RATCHET PASS, and planting ONE extra finding
#       of a ratcheted class (without re-ratcheting) makes it FAIL. A ratchet
#       that cannot detect growth is decoration.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash tests/audit/test_zero_findings_sweep.sh
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One PASS/FAIL line per case plus a final `# test_zero_findings_sweep:
#   pass=N fail=M` summary line (the project's test convention).
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Writes only inside a mktemp -d scratch tree, removed on exit. Never touches
#   the repository working tree.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, grep, sed, awk, sha256sum, mktemp, python3 (JSON shape check).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.261 (A closed vocabulary / B ledger / C ratchet / D dispositions /
#   E no-vocabulary-narrowing), §11.4.107(10) (self-validated analyzer),
#   §11.4.201 (assert the REAL condition; false-negative PASS forbidden),
#   §11.4.50 (determinism), §1.1 (paired mutation), §11.4.224 (test-first
#   floor for tooling), §11.4.18 (script documentation).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every case passed.  1 — at least one case failed.
#
# Classification: universal (§11.4.17).

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
src="$(CDPATH='' cd -- "$here/../.." && pwd -P)"
sweep="$src/scripts/audit/zero_findings_sweep.sh"
sweep_gate="$src/scripts/gates/cm_zero_findings_audit_sweep.sh"
ratchet_gate="$src/scripts/gates/cm_zero_findings_monotone_ratchet.sh"

D="$(mktemp -d "${TMPDIR:-/tmp}/zf-sweep-test.XXXXXX")"
# shellcheck disable=SC2064
trap "rm -rf -- '${D}'" EXIT

pass=0
fail=0
ok() { pass=$((pass + 1)); echo "PASS $1"; }
bad() { fail=$((fail + 1)); echo "FAIL $1"; }

[ -f "$sweep" ] || { echo "FAIL sweep script missing: $sweep"; exit 1; }

classes_of() { # $1 = fixture root -> newline-separated distinct classes
    bash "$sweep" --root "$1" 2>/dev/null \
        | sed -n 's/.*"class":"\([^"]*\)".*/\1/p' | LC_ALL=C sort -u
}
count_of() { # $1 = fixture root
    bash "$sweep" --root "$1" 2>/dev/null | grep -c . || true
}

# ── T1 parse clean ───────────────────────────────────────────────────────────
if bash -n "$sweep" 2>/dev/null; then ok "T1 sweep parses clean (bash -n)"; else bad "T1 sweep does not parse"; fi

# ── T2 --selftest ────────────────────────────────────────────────────────────
st_out="$(bash "$sweep" --selftest 2>&1)"; st_rc=$?
if [ "$st_rc" -eq 0 ] \
   && printf '%s\n' "$st_out" | grep -q 'golden-good=OK' \
   && printf '%s\n' "$st_out" | grep -q 'golden-bad=OK' \
   && printf '%s\n' "$st_out" | grep -q 'negative-control=OK'; then
    ok "T2 --selftest exits 0 and reports golden-good / golden-bad / negative-control OK ($(printf '%s' "$st_out" | tail -1))"
else
    bad "T2 --selftest failed or did not report all three fixture classes (rc=$st_rc): $st_out"
fi

# ── T3–T12 per-class live-fire (expected class fires, and ONLY it) ───────────
# mkcase <name> <class-expected> <builder-function>
one_class() { # $1 label, $2 expected class, $3 root
    local label="$1" want="$2" root="$3" got
    got="$(classes_of "$root")"
    if [ "$got" = "$want" ]; then
        ok "$label fires '$want' and nothing else"
    else
        bad "$label expected only '$want', got: $(printf '%s' "$got" | tr '\n' ' ')"
    fi
}

r="$D/c1"; mkdir -p "$r/scripts"
printf '#!/usr/bin/env bash\nset -u\n# SHORTCOMING: planted\n' > "$r/scripts/a.sh"
one_class "T3 shortcoming" "shortcoming" "$r"

r="$D/c2"; mkdir -p "$r/scripts/gates"
printf '# gate\titem\tnote\nCM-PLANTED\tOWED-GATE-999\tplanted\n' > "$r/scripts/gates/gate_ledger_deferrals.tsv"
one_class "T4 gap" "gap" "$r"

r="$D/c3"; mkdir -p "$r/scripts"
printf '#!/usr/bin/env bash\necho hi\n' > "$r/scripts/b.sh"
one_class "T5 weak_spot" "weak_spot" "$r"

r="$D/c4"; mkdir -p "$r/scripts"
printf '#!/usr/bin/env bash\nset -u\nrm -rf "$T"\n' > "$r/scripts/c.sh"
one_class "T6 danger_zone" "danger_zone" "$r"

r="$D/c5"; mkdir -p "$r/scripts"
printf '#!/usr/bin/env bash\nset -u\n# TODO: planted\n' > "$r/scripts/d.sh"
one_class "T7 todo_fixme_placeholder" "todo_fixme_placeholder" "$r"

r="$D/c6"; mkdir -p "$r/tests"
printf 'import unittest\n\n\n@unittest.skip\ndef test_x():\n    pass\n' > "$r/tests/t.py"
one_class "T8 skipped_test" "skipped_test" "$r"

r="$D/c7"; mkdir -p "$r/scripts/gates"
printf '#!/usr/bin/env bash\nset -u\necho "PASS"\nexit 0\n' > "$r/scripts/gates/cm_planted.sh"
one_class "T9 bluff" "bluff" "$r"

r="$D/c8"; mkdir -p "$r/docs"
printf '## CON-999 — planted\n\n**Status:** Queued\n**Type:** Bug\n' > "$r/docs/Issues.md"
one_class "T10 unresolved_item" "unresolved_item" "$r"

r="$D/c9"; mkdir -p "$r/scripts"
printf 'print("same body")\n' > "$r/scripts/dup_a.py"
printf 'print("same body")\n' > "$r/scripts/dup_b.py"
one_class "T11 divergent_stale_orphan" "divergent_stale_orphan" "$r"

r="$D/c10"; mkdir -p "$r/scripts"
printf '#!/usr/bin/env bash\nset -u\nchmod 777 /tmp/planted\n' > "$r/scripts/e.sh"
one_class "T12 uncatalogued_antipattern" "uncatalogued_antipattern" "$r"

# ── T13 empty tree -> zero findings ─────────────────────────────────────────
r="$D/empty"; mkdir -p "$r"
n="$(count_of "$r")"
if [ "${n:-1}" -eq 0 ]; then ok "T13 empty tree reports zero findings"; else bad "T13 empty tree reported $n finding(s)"; fi

# ── T14 ledger record shape over a mixed fixture ────────────────────────────
r="$D/mixed"; mkdir -p "$r/scripts/gates" "$r/tests" "$r/docs"
printf '#!/usr/bin/env bash\nset -u\n# TODO: planted\nchmod 777 /tmp/p\n' > "$r/scripts/m.sh"
printf '#!/usr/bin/env bash\nset -u\nrm -rf "$T"\n' > "$r/scripts/n.sh"
printf '# gate\titem\tnote\nCM-X\tOWED-GATE-1\tx\n' > "$r/scripts/gates/gate_ledger_deferrals.tsv"
printf '## CON-1 — open\n\n**Status:** Queued\n' > "$r/docs/Issues.md"
printf 'import unittest\n@unittest.skip\ndef test_y():\n    pass\n' > "$r/tests/y.py"
ledger="$D/mixed.jsonl"
bash "$sweep" --root "$r" --out "$ledger" --quiet 2>/dev/null
if python3 - "$ledger" <<'PY'
import json, sys
VOCAB = {
    "shortcoming", "gap", "weak_spot", "danger_zone", "todo_fixme_placeholder",
    "skipped_test", "bluff", "unresolved_item", "divergent_stale_orphan",
    "uncatalogued_antipattern",
}
STATUS = {"closed", "tracked", "open"}
rows = 0
seen_classes = set()
for raw in open(sys.argv[1]):
    raw = raw.strip()
    if not raw:
        continue
    o = json.loads(raw)
    rows += 1
    for k in ("finding_id", "class", "file", "line", "description", "status",
              "tracker_ref", "mitigation_evidence", "sweep_version"):
        assert k in o, "missing field %r in %r" % (k, o)
    assert o["class"] in VOCAB, "class outside the closed vocabulary: %r" % (o["class"],)
    assert o["status"] in STATUS, "status outside the closed set: %r" % (o["status"],)
    assert isinstance(o["line"], int), "line is not a number: %r" % (o["line"],)
    assert not o["file"].startswith("/"), "absolute path leaked into the ledger: %r" % (o["file"],)
    assert o["description"], "empty description"
    seen_classes.add(o["class"])
assert rows > 0, "no rows emitted"
assert len(seen_classes) >= 4, "expected several classes in the mixed fixture, saw %r" % (seen_classes,)
print("rows=%d classes=%d" % (rows, len(seen_classes)))
PY
then ok "T14 ledger record shape valid (required fields, closed vocab, closed status set, relative paths)"; else bad "T14 ledger record shape invalid"; fi

# ── T15 determinism ─────────────────────────────────────────────────────────
a="$D/det_a.jsonl"; b="$D/det_b.jsonl"
bash "$sweep" --root "$r" --out "$a" --quiet 2>/dev/null
bash "$sweep" --root "$r" --out "$b" --quiet 2>/dev/null
if cmp -s "$a" "$b"; then ok "T15 two runs are byte-identical (deterministic, §11.4.50)"; else bad "T15 two runs differ — the ledger is not deterministic"; fi

# ── T16 read-only over the scanned tree ─────────────────────────────────────
h1="$(cd "$r" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum)"
bash "$sweep" --root "$r" --quiet >/dev/null 2>&1
h2="$(cd "$r" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum)"
if [ "$h1" = "$h2" ]; then ok "T16 the sweep does not mutate the tree it audits"; else bad "T16 the sweep changed the scanned tree"; fi

# ── T17 paired §1.1 mutation: break the weak_spot detector ──────────────────
mut="$D/mut"; mkdir -p "$mut"
cp "$sweep" "$mut/zero_findings_sweep.sh"
chmod +x "$mut/zero_findings_sweep.sh"
before_hash="$(sha256sum "$mut/zero_findings_sweep.sh" | cut -d' ' -f1)"
sed -i 's|set\[\[:space:\]\]|IMPOSSBLE|g' "$mut/zero_findings_sweep.sh" 2>/dev/null
after_hash="$(sha256sum "$mut/zero_findings_sweep.sh" | cut -d' ' -f1)"
if [ "$before_hash" = "$after_hash" ]; then
    bad "T17 FAIL-CLOSED: the mutation could not be applied (detector pattern not found) — the mutation proves nothing"
else
    m_out="$(bash "$mut/zero_findings_sweep.sh" --selftest 2>&1)"; m_rc=$?
    if [ "$m_rc" -ne 0 ] && printf '%s\n' "$m_out" | grep -q 'weak_spot'; then
        ok "T17 paired mutation caught: broken weak_spot detector -> --selftest FAILS naming weak_spot (rc=$m_rc)"
    else
        bad "T17 paired mutation SURVIVED: --selftest still exits $m_rc without naming weak_spot: $m_out"
    fi
    # restore: the unmutated copy must pass again (no stuck state)
    cp "$sweep" "$mut/zero_findings_sweep.sh"
    if bash "$mut/zero_findings_sweep.sh" --selftest >/dev/null 2>&1; then
        ok "T17b restore: the unmutated copy passes --selftest again"
    else
        bad "T17b restore: the unmutated copy does NOT pass --selftest"
    fi
fi

# ── T18 gate integration: ratchet PASSes on its own baseline, FAILs on growth ─
gr="$D/gate"; mkdir -p "$gr/scripts" "$gr/docs/findings"
printf '#!/usr/bin/env bash\nset -u\n# TODO: planted\n' > "$gr/scripts/t.sh"
bash "$sweep" --root "$gr" --out "$gr/docs/findings/zero_findings_ledger.jsonl" --quiet 2>/dev/null
{ echo '# generated from --summary-only'; bash "$sweep" --root "$gr" --summary-only 2>/dev/null; } \
    > "$gr/docs/findings/zero_findings_ratchet.tsv"
if bash "$ratchet_gate" --root "$gr" >/dev/null 2>&1; then
    ok "T18a ratchet gate PASSes on the sweep's own measured baseline"
else
    bad "T18a ratchet gate FAILED on its own baseline"
fi
printf '#!/usr/bin/env bash\nset -u\n# TODO: a second finding\n' > "$gr/scripts/t2.sh"
bash "$sweep" --root "$gr" --out "$gr/docs/findings/zero_findings_ledger.jsonl" --quiet 2>/dev/null
if bash "$ratchet_gate" --root "$gr" >/dev/null 2>&1; then
    bad "T18b ratchet gate PASSED although one class GREW above its ceiling (decoration)"
else
    ok "T18b ratchet gate FAILs when a ratcheted class grows (the ratchet is load-bearing)"
fi

# ── T19 the sweep-machinery gate PASSes on this repository ──────────────────
if bash "$sweep_gate" --root "$src" >/dev/null 2>&1; then
    ok "T19 CM-ZERO-FINDINGS-AUDIT-SWEEP PASSes on this repository"
else
    bad "T19 CM-ZERO-FINDINGS-AUDIT-SWEEP FAILs on this repository"
fi

echo "# test_zero_findings_sweep: pass=$pass fail=$fail"
[ "$fail" -eq 0 ] || exit 1
exit 0
