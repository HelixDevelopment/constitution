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
#   T20 METRIC SEPARATION (shape): the summary carries exactly ONE `CODE_TOTAL`
#       and ONE `UNIMPLEMENTED_GATE_DEBT` line, NO bare `TOTAL`, the two metrics
#       sum to the per-class rows, and a `gap` (register) row lands only in
#       UNIMPLEMENTED_GATE_DEBT.
#   T21 METRIC SEPARATION (the load-bearing proof): appending ONE row to a copy
#       of the deferral registry raises UNIMPLEMENTED_GATE_DEBT by exactly one
#       while CODE_TOTAL does not move at all — promise-list rows can no longer
#       inflate the number reported as code findings.
#   T22 FAIL-CLOSED registry handling: a missing class-kind registry, an
#       unknown-kind registry, and a registry naming a class outside the closed
#       vocabulary all exit 2 (`CLASS_KINDS_*`) instead of emitting one
#       ambiguous total.
#   T31 CLASS 9 asserts the REAL condition: in a GIT fixture tree a byte-identical
#       pair of MAINTAINED source files fires, while a TRACKED SYMLINK (a
#       pointer, the inherit-by-reference form §11.4.177 mandates) and copies
#       under `tests/fixtures/`, `docs/qa/` and `.specify/` do NOT — measured on
#       this repository 2026-12-06, where all 22 live class-9 findings were
#       exactly those carrier shapes (§11.4.201(7)(a)) and sha256sum, which
#       follows links, reported every symlink as a "duplicate" of its target.
#   T32 the same fixture tree in a NON-git root: a symlink is not a regular file,
#       so the `find -type f` census never lists it — the same single finding.
#   T33 PAIRED §1.1 MUTATION: disable the symlink subtraction and the non-source
#       filter in a scratch copy; the carrier shapes MUST then fire. Without it
#       T31 could pass because its carrier fixtures are inert rather than because
#       the detector asserts the real condition.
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

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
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
# The fixture must NOT say "planted" / "mutation" / "fixture": the class-1 carrier rule
# (§11.4.201(7)(a)) suppresses a token that DESCRIBES WHAT A MUTATION PLANTS, so a
# fixture worded that way is inert and T3 asserted nothing (measured 2026-12-08: this
# case FAILED at HEAD for exactly that reason — fixture text was '# SHORTCOMING:
# planted'). Worded as a plain unowned declaration it is the class's real control
# needle: an unowned declaration MUST fire.
printf '#!/usr/bin/env bash\nset -u\n# SHORTCOMING: does not handle an empty argument\n' > "$r/scripts/a.sh"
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
cp "$(dirname "$sweep")/../portable_symlink_lib.sh" "$mut/../portable_symlink_lib.sh" 2>/dev/null || true   # self-test sources it via $here/..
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
# A consumer of the ratchet gate ships the class-kind registry beside the
# snapshot (the gate needs the code-vs-register split and FAILs closed without
# it), so the fixture carries one too.
gr="$D/gate"; mkdir -p "$gr/scripts" "$gr/docs/findings"
printf '#!/usr/bin/env bash\nset -u\n# TODO: planted\n' > "$gr/scripts/t.sh"
printf '# class\tkind\ngap\tregister\nshortcoming\tcode\nweak_spot\tcode\ndanger_zone\tcode\ntodo_fixme_placeholder\tcode\nskipped_test\tcode\nbluff\tcode\nunresolved_item\tcode\ndivergent_stale_orphan\tcode\nuncatalogued_antipattern\tcode\n' \
    > "$gr/docs/findings/zero_findings_class_kinds.tsv"
bash "$sweep" --root "$gr" --out "$gr/docs/findings/zero_findings_ledger.jsonl" --quiet 2>/dev/null
{ echo '# generated from --summary-only'; bash "$sweep" --root "$gr" --summary-only 2>/dev/null; } \
    > "$gr/docs/findings/zero_findings_ratchet.tsv"
if bash "$ratchet_gate" --root "$gr" --from-ledger >/dev/null 2>&1; then
    ok "T18a ratchet gate PASSes on the sweep's own measured baseline"
else
    bad "T18a ratchet gate FAILED on its own baseline"
fi
printf '#!/usr/bin/env bash\nset -u\n# TODO: a second finding\n' > "$gr/scripts/t2.sh"
bash "$sweep" --root "$gr" --out "$gr/docs/findings/zero_findings_ledger.jsonl" --quiet 2>/dev/null
if bash "$ratchet_gate" --root "$gr" --from-ledger >/dev/null 2>&1; then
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

# ── T20–T22 the CODE / REGISTER metric separation ───────────────────────────
# The defect these cases pin down (measured 2026-12-06): the sweep summed NINE
# codebase-scan classes with ONE promise-list class (`gap` — one row per gate
# name registered as owed in scripts/gates/gate_ledger_deferrals.tsv), so 585 of
# the 1885 rows it reported as "findings" were registry rows, never code
# findings. The summary now reports CODE_TOTAL and UNIMPLEMENTED_GATE_DEBT apart.
sep="$D/separation"
mk_sep_tree() { # $1 = number of deferral rows in the tree's registry copy
    rm -rf "$sep"; mkdir -p "$sep/scripts/gates" "$sep/docs"
    # one CODE finding (a TODO marker) and nothing else that any detector fires on
    printf '#!/usr/bin/env bash\nset -u\n# TODO: planted code-side finding\necho ok\n' > "$sep/scripts/todo.sh"
    printf '## CON-001 (closed) — done\n\n**Status:** Fixed (→ Fixed.md)\n**Type:** Task\n' > "$sep/docs/Issues.md"
    { printf '# gate\titem\tnote\n'; i=1
      while [ "$i" -le "$1" ]; do
          printf 'CM-PLANTED-OWED-%s\tOWED-GATE-9%s\tplanted promise-list row\n' "$i" "$i"
          i=$((i + 1))
      done
    } > "$sep/scripts/gates/gate_ledger_deferrals.tsv"
}
summary_of() { bash "$sweep" --root "$1" --summary-only 2>/dev/null; }
metric_of() { # $1 = summary text, $2 = metric name
    printf '%s\n' "$1" | awk -F'\t' -v k="$2" '$1 == k { print $2 }'
}

mk_sep_tree 2
sep_sum="$(summary_of "$sep")"
sep_code="$(metric_of "$sep_sum" CODE_TOTAL)"
sep_debt="$(metric_of "$sep_sum" UNIMPLEMENTED_GATE_DEBT)"
sep_perclass="$(printf '%s\n' "$sep_sum" | awk -F'\t' '$1 != "CODE_TOTAL" && $1 != "UNIMPLEMENTED_GATE_DEBT" && $1 != "TOTAL"' | grep -c . || true)"
sep_sum_of_classes="$(printf '%s\n' "$sep_sum" | awk -F'\t' '$1 != "CODE_TOTAL" && $1 != "UNIMPLEMENTED_GATE_DEBT" && $1 != "TOTAL" { s += $2 } END { print s + 0 }')"
sep_bare_total="$(printf '%s\n' "$sep_sum" | awk -F'\t' '$1 == "TOTAL" { print $2 }')"
sep_code_lines="$(printf '%s\n' "$sep_sum" | grep -c '^CODE_TOTAL' || true)"
sep_debt_lines="$(printf '%s\n' "$sep_sum" | grep -c '^UNIMPLEMENTED_GATE_DEBT' || true)"
if [ "$sep_code" = "1" ] && [ "$sep_debt" = "2" ] \
   && [ "$sep_perclass" = "10" ] \
   && [ "$sep_sum_of_classes" = "$((sep_code + sep_debt))" ] \
   && [ -z "$sep_bare_total" ] \
   && [ "$sep_code_lines" = "1" ] && [ "$sep_debt_lines" = "1" ]; then
    ok "T20 summary separates CODE_TOTAL=1 (code marker) from UNIMPLEMENTED_GATE_DEBT=2 (promise-list rows); 10 per-class rows; no bare TOTAL"
else
    bad "T20 summary separation wrong: CODE_TOTAL='${sep_code}' UNIMPLEMENTED_GATE_DEBT='${sep_debt}' per-class-rows='${sep_perclass}' classes-sum='${sep_sum_of_classes}' TOTAL='${sep_bare_total}' code-lines='${sep_code_lines}' debt-lines='${sep_debt_lines}'"
fi

# T21 THE PROOF: append one promise-list row -> the debt metric moves, the code
# metric does not. The code side of the tree is untouched between the two runs.
before_sum="$(summary_of "$sep")"
printf 'CM-PLANTED-OWED-3\tOWED-GATE-93\tappended row\n' >> "$sep/scripts/gates/gate_ledger_deferrals.tsv"
after_sum="$(summary_of "$sep")"
b_code="$(metric_of "$before_sum" CODE_TOTAL)";  a_code="$(metric_of "$after_sum" CODE_TOTAL)"
b_debt="$(metric_of "$before_sum" UNIMPLEMENTED_GATE_DEBT)"; a_debt="$(metric_of "$after_sum" UNIMPLEMENTED_GATE_DEBT)"
if [ "$a_code" = "$b_code" ] && [ "$a_debt" = "$((b_debt + 1))" ]; then
    ok "T21 appending one registry row raised UNIMPLEMENTED_GATE_DEBT ${b_debt}->${a_debt} and left CODE_TOTAL unchanged at ${a_code} (the separation is load-bearing)"
else
    bad "T21 separation NOT load-bearing: CODE_TOTAL ${b_code}->${a_code} (must not move), UNIMPLEMENTED_GATE_DEBT ${b_debt}->${a_debt} (must rise by 1)"
fi

# T22 fail-closed class-kind registry (never one ambiguous total)
mk_sep_tree 1
sin="$D/kinds_missing.tsv"
rm -f "$sin"
out_missing="$(bash "$sweep" --root "$sep" --summary-only --class-kinds "$sin" 2>&1 >/dev/null)"; rc_missing=$?
printf 'gap\tnot_a_kind\n' > "$D/kinds_bad_kind.tsv"
out_kind="$(bash "$sweep" --root "$sep" --summary-only --class-kinds "$D/kinds_bad_kind.tsv" 2>&1 >/dev/null)"; rc_kind=$?
printf 'not_a_class\tregister\n' > "$D/kinds_unknown_class.tsv"
out_cls="$(bash "$sweep" --root "$sep" --summary-only --class-kinds "$D/kinds_unknown_class.tsv" 2>&1 >/dev/null)"; rc_cls=$?
if [ "$rc_missing" -eq 2 ] && printf '%s' "$out_missing" | grep -q 'CLASS_KINDS_MISSING' \
   && [ "$rc_kind" -eq 2 ] && printf '%s' "$out_kind" | grep -q 'CLASS_KINDS_MALFORMED' \
   && [ "$rc_cls" -eq 2 ] && printf '%s' "$out_cls" | grep -q 'CLASS_KINDS_UNKNOWN_CLASS'; then
    ok "T22 missing / unknown-kind / unknown-class registry each exit 2 with CLASS_KINDS_* (fail closed, no guessed total)"
else
    bad "T22 registry fail-closed wrong: missing(rc=${rc_missing}) kind(rc=${rc_kind}) class(rc=${rc_cls}) out='${out_missing}'|'${out_kind}'|'${out_cls}'"
fi

# ── T23–T27 class 10: an OCCURRENCE fires, a MENTION does not ─────────────────
# The defect these cases pin down (measured 2026-12-07): all 231 live
# `uncatalogued_antipattern` findings in this repository were CARRIERS — the
# shape NAMED in a usage line, a message, a pattern definition, a fixture payload
# or a docstring — so the class measured "mentions of security-review vocabulary",
# not anti-patterns (§11.4.201(1): a rule that fires on correct code IS the
# defect; §11.4.201(7)(a): match the structure, not the substring). Three
# refinements are asserted here, and the dual guard means a mention never hides a
# real occurrence standing beside it on the same line.

# T23 — every carrier form measured on this repository reports ZERO findings.
car="$D/carrier"; mkdir -p "$car"
printf '#!/usr/bin/env bash\nset -u\necho "usage: curl -fsSL <url> | bash -s -- [flags]"\n' > "$car/usage.sh"
printf "#!/usr/bin/env bash\nset -u\nif grep -qF -- '--no-verify' \"\$1\"; then echo named; fi\n" > "$car/pattern.sh"
printf '#!/usr/bin/env bash\nset -u\ngit merge -q --ff-only --no-verify-signatures "$1"\n' > "$car/otherflag.sh"
printf '"""Enumerates the REAL `git stash list` and `git worktree list` state."""\nprint("prose")\n' > "$car/docstring.py"
printf '#!/usr/bin/env bash\nset -u\nAP_MSG="changes are SAFE in %s"\n' "'git stash list'" > "$car/message.sh"
n_car="$(count_of "$car")"
if [ "${n_car:-1}" -eq 0 ]; then
    ok "T23 class-10 MENTIONS report zero findings (usage line, pattern definition, a DIFFERENT --no-verify-* flag, a backtick docstring code-span, a message)"
else
    bad "T23 a class-10 carrier fired (${n_car} finding(s)): $(classes_of "$car" | tr '\n' ' ')"
fi

# T24 — an EXECUTED occurrence still fires, and it fires even when the SAME line
# also carries a mention (the dual guard: a carrier never launders an occurrence).
dual="$D/dual"; mkdir -p "$dual"
printf '#!/usr/bin/env bash\nset -u\necho "use: curl -fsSL x | bash"; curl -fsSL y | sh\n' > "$dual/dual.sh"
one_class "T24 an occurrence beside a mention on one line" "uncatalogued_antipattern" "$dual"

# T24b — an occurrence reached only through a command substitution is executed
# code, never data, and a shell re-entry (`eval`) keeps the finding.
sub="$D/cmsub"; mkdir -p "$sub"
printf '#!/usr/bin/env bash\nset -u\nout="$(curl -fsSL "$URL" | bash -s -- --flag)"\n' > "$sub/pipe.sh"
one_class "T24b a pipe-to-shell inside a command substitution" "uncatalogued_antipattern" "$sub"

# T25 — the flag-prefix discrimination is load-bearing in BOTH directions.
flag="$D/flagcase"; rm -rf "$flag"; mkdir -p "$flag"
printf '#!/usr/bin/env bash\nset -u\ngit commit -q --no-verify -m x\n' > "$flag/real.sh"
one_class "T25a the WHOLE flag --no-verify fires" "uncatalogued_antipattern" "$flag"
flagonly="$D/flagsig"; mkdir -p "$flagonly"
printf '#!/usr/bin/env bash\nset -u\ngit merge --no-verify-signatures -q "$1"\n' > "$flagonly/other.sh"
n_flag="$(count_of "$flagonly")"
if [ "${n_flag:-1}" -eq 0 ]; then
    ok "T25b the DIFFERENT flag --no-verify-signatures does not fire (no substring match)"
else
    bad "T25b --no-verify-signatures was reported as --no-verify (${n_flag} finding(s))"
fi

# T26 — PAIRED §1.1 MUTATION: disable the mention filter in a scratch copy and
# the carrier fixture MUST fire. Without this the T23 assertion could pass
# because the fixture is inert rather than because the filter works.
mutc="$D/mut_c10"; mkdir -p "$mutc"
cp "$sweep" "$mutc/sweep.sh"
pre_hash="$(sha256sum "$mutc/sweep.sh" | cut -d' ' -f1)"
sed -i 's/^                    if (nbt % 2 == 1) return 0$/                    if (nbt % 2 == 99) return 0/' "$mutc/sweep.sh"
sed -i 's/^                    if (code_reentry(pre)) return 1$/                    if (code_reentry(pre)) return 1\n                    return 1/' "$mutc/sweep.sh"
post_hash="$(sha256sum "$mutc/sweep.sh" | cut -d' ' -f1)"
if [ "$pre_hash" = "$post_hash" ]; then
    bad "T26 FAIL-CLOSED: the mutation could not be applied (the mention filter was not found) — the mutation proves nothing"
else
    n_mut="$(bash "$mutc/sweep.sh" --root "$car" 2>/dev/null | grep -c . || true)"
    if [ "${n_mut:-0}" -gt 0 ]; then
        ok "T26 paired mutation caught: with the mention filter disabled the carrier fixture fires (${n_mut} finding(s)) — T23 is load-bearing"
    else
        bad "T26 paired mutation SURVIVED: the carrier fixture stayed silent with the filter disabled"
    fi
fi

# T27 — the retired `eval "$…"` entry stays retired with its reason recorded, and
# the runtime seam that DOES assert that risk is still present.
if grep -q 'eval\[\[:space:\]\]\+"?\$' "$sweep"; then
    bad "T27 the retired eval denylist entry is back in the denylist"
else
    ok "T27 the eval denylist entry is retired and the retirement is documented in-source"
fi
if grep -q 'RETIRED entry' "$sweep" && [ -f "$src/scripts/hooks/guard-destructive-paths.py" ]; then
    ok "T27b the retirement cites the runtime seam; guard-destructive-paths.py (which models eval) is present"
else
    bad "T27b the retirement reason or the cited runtime seam is missing"
fi

# ── T28–T30 class 5: a MARKER fires, the WORD does not ────────────────────────
# The defect these cases pin down (measured 2026-12-06 on this repository): all
# 139 live `todo_fixme_placeholder` findings were CARRIERS — the marker WORD as
# the domain noun in a comment explaining what the code DETECTS, inside a regex
# or a fixture string, TAP's own `# TODO` directive, an enumeration of marker
# words, or a redacted id (`BOB-XXX`). Case-sensitivity and comment-line
# confinement (both 2026-12-06) removed part of it; what remained was every
# marker NAMED inside a comment about markers (§11.4.201(1): a rule that fires
# on correct code IS the defect; §11.4.201(7)(a): match the structure, not the
# substring). The rule now asserts MARKER POSITION.

# T28 — every carrier form measured on this repository reports ZERO findings.
c5car="$D/c5_carrier"; rm -rf "$c5car"; mkdir -p "$c5car/scripts"
printf '#!/usr/bin/env bash\nset -u\n# checks a widget file has no TODO markers\necho ok\n' > "$c5car/scripts/a.sh"
printf '#!/usr/bin/env bash\nset -u\n# not a TODO (T-B2.02.6).\necho ok\n' > "$c5car/scripts/b.sh"
printf '#!/usr/bin/env bash\nset -u\n# Purpose (TMP-LEAK-07, docs/jev/MASTER_TODO.md): a script that calls mktemp and deletes\necho ok\n' > "$c5car/scripts/c.sh"
printf '#!/usr/bin/env bash\nset -u\nprintf %s > "$F/root/seams/pb.sh"\n' "'# TODO: wire the seam here one day'" > "$c5car/scripts/d.sh"
printf '#!/usr/bin/env bash\nset -u\n# TODO/TBD matched inside a word\necho ok\n' > "$c5car/scripts/e.sh"
printf '#!/usr/bin/env bash\nset -u\n# FIXME / xxx+ / your[_-]... is a template or fixture\necho ok\n' > "$c5car/scripts/f.sh"
printf '#!/usr/bin/env bash\nset -u\ncase "$did" in *PLACEHOLDER*|*TODO*|*TBD*|*UNSET*) echo no ;; esac\n' > "$c5car/scripts/g.sh"
printf '#!/usr/bin/env bash\nset -u\n#   tapfail   a TAP "not ok" line (not # TODO / # SKIP);\n echo ok\n' > "$c5car/scripts/h.sh"
printf 'PLACEHOLDER_RE = re.compile(r"^[ ]*(UNKNOWN|TODO|TBD|FIXME)\\b", re.IGNORECASE)\nprint(PLACEHOLDER_RE)\n' > "$c5car/scripts/i.py"
printf 'def f():\n    """The artifact must be NON-DEGENERATE: a real capture, not a placeholder."""\n    return 1\n' > "$c5car/scripts/j.py"
printf 'for x in items:\n    todo = x  # a lowercase identifier is not a marker\n    print(todo)\n' > "$c5car/scripts/k.py"
printf 'ROWS = ["1..2\\nok 1 a\\nnot ok 2 b # TODO later", "PASS"]\nprint(ROWS)\n' > "$c5car/scripts/l.py"
n_c5car="$(count_of "$c5car")"
if [ "${n_c5car:-1}" -eq 0 ]; then
    ok "T28 class-5 carriers report zero findings (domain noun, regex, written marker, TAP directive, enumeration of words, redacted id, lowercase identifier)"
else
    bad "T28 a class-5 carrier fired (${n_c5car} finding(s)): $(classes_of "$c5car" | tr '\n' ' ')"
fi

# T29 — a REAL marker still fires, in every shape a marker is written: a trailing
# comment on a code line, a whole-line comment, a block-comment continuation, an
# owner/ticket parenthesis, and a bare placeholder/for-now declaration.
c5real="$D/c5_real"
for shape in 'x = 1  # TODO: handle the None case' \
             '# FIXME: the seam is untested' \
             ' * HACK: works around the ordering bug' \
             'foo() # XXX(atm-1): remove before release' \
             '// TODO: port this to the new API'; do
    rm -rf "$c5real"; mkdir -p "$c5real/scripts"
    printf '#!/usr/bin/env bash\nset -u\n%s\necho ok\n' "$shape" > "$c5real/scripts/marker.sh"
    one_class "T29 marker shape: ${shape}" "todo_fixme_placeholder" "$c5real"
done
rm -rf "$c5real"; mkdir -p "$c5real/scripts"
printf '#!/usr/bin/env bash\nset -u\n# placeholder\necho ok\n' > "$c5real/scripts/bare.sh"
one_class "T29b bare 'placeholder' declaration" "todo_fixme_placeholder" "$c5real"

# T30 — PAIRED §1.1 MUTATION: restore the broad substring judgement in a scratch
# copy and the carrier fixture MUST fire. Without this T28 could pass because its
# fixture is inert rather than because the marker-position rule works.
mut5="$D/mut_c5"; rm -rf "$mut5"; mkdir -p "$mut5"
cp "$sweep" "$mut5/sweep.sh"
pre5="$(sha256sum "$mut5/sweep.sh" | cut -d' ' -f1)"
sed -i 's|^                if (body ~ /\^(TODO\|FIXME\|HACK\|XXX)(\[\^A-Za-z\]\|\$)/) {$|                if (line ~ /(TODO\|FIXME\|HACK\|XXX\|placeholder\|for now)/) {|' "$mut5/sweep.sh"
post5="$(sha256sum "$mut5/sweep.sh" | cut -d' ' -f1)"
if [ "$pre5" = "$post5" ]; then
    bad "T30 FAIL-CLOSED: the mutation could not be applied (the marker-position judgement was not found) — the mutation proves nothing"
else
    n_mut5="$(bash "$mut5/sweep.sh" --root "$c5car" 2>/dev/null | grep -c . || true)"
    if [ "${n_mut5:-0}" -gt 0 ]; then
        ok "T30 paired mutation caught: with the marker-position rule disabled the carrier fixture fires (${n_mut5} finding(s)) — T28 is load-bearing"
    else
        bad "T30 paired mutation SURVIVED: the class-5 carrier fixture stayed silent with the rule disabled"
    fi
fi

# ── T31–T33 class 9: a MAINTAINED copy fires, a pointer/frozen copy does not ──
# The shape needs a GIT root: only `git ls-files` lists a symlink as a tracked
# entry, and it was that entry that `sha256sum` used to follow and report as a
# "duplicate" of its own target. Measured on this repository 2026-12-06: all 22
# live findings were carriers — 3 symlinks, 19 copies byte-identical BY
# CONSTRUCTION. This fixture is the whole shape in one tree.
c9="$D/c9_real"; rm -rf "$c9"; mkdir -p "$c9"
# (1) a GENUINE fork: two maintained copies of one source file (MUST fire)
mkdir -p "$c9/scripts"
printf 'print("fork body")\n' > "$c9/scripts/fork_a.py"
printf 'print("fork body")\n' > "$c9/scripts/fork_b.py"
# (2) a TRACKED SYMLINK to a real file: a pointer, not a second copy (MUST NOT fire)
mkdir -p "$c9/plugins/pi-x" "$c9/.pi/extensions"
printf 'export const x = 1;\n' > "$c9/plugins/pi-x/x.ts"
ln -s ../../plugins/pi-x/x.ts "$c9/.pi/extensions/x.ts"
# (3) test-fixture INPUT: byte-identity IS the controlled variable (MUST NOT fire)
mkdir -p "$c9/tests/fixtures/unchanged" "$c9/tests/fixtures/changed_input"
printf 'print("fixture verifier")\n' > "$c9/tests/fixtures/unchanged/verifier.py"
printf 'print("fixture verifier")\n' > "$c9/tests/fixtures/changed_input/verifier.py"
# (4) per-run QA EVIDENCE: identical content is the record (MUST NOT fire)
mkdir -p "$c9/docs/qa/run1" "$c9/docs/qa/run2"
printf '# Run record\n\nno change between the two rounds\n' > "$c9/docs/qa/run1/out.md"
printf '# Run record\n\nno change between the two rounds\n' > "$c9/docs/qa/run2/out.md"
# (5) the SPEC-KIT SEED: memory/ is BY CONSTRUCTION a copy of templates/ (MUST NOT fire)
mkdir -p "$c9/.specify/templates" "$c9/.specify/memory"
printf '# [PROJECT_NAME] Constitution\n' > "$c9/.specify/templates/constitution-template.md"
printf '# [PROJECT_NAME] Constitution\n' > "$c9/.specify/memory/constitution.md"

git -C "$c9" init -q 2>/dev/null || true
git -C "$c9" add -A 2>/dev/null || true
if ! git -C "$c9" ls-files -s 2>/dev/null | grep -q '^120000'; then
    bad "T31 FAIL-CLOSED: the fixture symlink is not tracked as mode 120000 — the fixture does not express the shape"
else
    c9_files="$(bash "$sweep" --root "$c9" 2>/dev/null | sed -n 's/.*"class":"divergent_stale_orphan".*"file":"\([^"]*\)".*/\1/p')"
    c9_n="$(printf '%s\n' "$c9_files" | grep -c . || true)"
    if [ "${c9_n:-0}" -eq 1 ] && [ "$c9_files" = "scripts/fork_b.py" ]; then
        ok "T31 class 9 fires on the maintained fork (scripts/fork_b.py) and NOT on the symlink, the fixture pair, the QA evidence pair, or the SpecKit seed"
    else
        bad "T31 expected exactly 'scripts/fork_b.py', got ${c9_n:-0} finding(s): $(printf '%s' "$c9_files" | tr '\n' ' ')"
    fi
fi

# T32 — the SAME tree without git: `find -type f` never lists a symlink, so the
# non-git census needs no subtraction and yields the same single finding.
c9ng="$D/c9_nogit"; rm -rf "$c9ng"; cp -a "$c9" "$c9ng"; rm -rf "$c9ng/.git"
c9ng_files="$(bash "$sweep" --root "$c9ng" 2>/dev/null | sed -n 's/.*"class":"divergent_stale_orphan".*"file":"\([^"]*\)".*/\1/p')"
c9ng_n="$(printf '%s\n' "$c9ng_files" | grep -c . || true)"
if [ "${c9ng_n:-0}" -eq 1 ] && [ "$c9ng_files" = "scripts/fork_b.py" ]; then
    ok "T32 non-git root reports the same single finding (a symlink is not a regular file)"
else
    bad "T32 non-git root expected exactly 'scripts/fork_b.py', got ${c9ng_n:-0}: $(printf '%s' "$c9ng_files" | tr '\n' ' ')"
fi

# T33 — PAIRED §1.1 MUTATION: restore the pre-fix census (hash everything, no
# non-source filter) in a scratch copy and EVERY carrier shape MUST fire.
mut9="$D/mut_c9"; rm -rf "$mut9"; mkdir -p "$mut9"
cp "$sweep" "$mut9/sweep.sh"
pre9="$(sha256sum "$mut9/sweep.sh" | cut -d' ' -f1)"
python3 - "$mut9/sweep.sh" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
link = '            symlinks_of > "$w/symlinks.txt"'
ns = '                is_frozen_nonsource "$f" || printf'
assert link in s, 'the symlink subtraction was not found'
assert ns in s, 'the non-source filter was not found'
s = s.replace(link, '            : > "$w/symlinks.txt"')
s = s.replace(ns, '                printf')
open(p, 'w', encoding='utf-8').write(s)
PY
post9="$(sha256sum "$mut9/sweep.sh" | cut -d' ' -f1)"
if [ "$pre9" = "$post9" ]; then
    bad "T33 FAIL-CLOSED: the mutation could not be applied — the mutation proves nothing"
else
    mut9_files="$(bash "$mut9/sweep.sh" --root "$c9" 2>/dev/null | sed -n 's/.*"class":"divergent_stale_orphan".*"file":"\([^"]*\)".*/\1/p')"
    mut9_n="$(printf '%s\n' "$mut9_files" | grep -c . || true)"
    # The report names the SECOND path of a duplicate pair (the other is cited as
    # its 'duplicate of'), so each carrier pair is asserted as EXACTLY ONE hit.
    pair_hit() {
        local a=0 b=0
        printf '%s\n' "$mut9_files" | grep -qx -- "$1" && a=1
        printf '%s\n' "$mut9_files" | grep -qx -- "$2" && b=1
        [ $((a + b)) -eq 1 ]
    }
    if [ "${mut9_n:-0}" -eq 5 ] \
       && pair_hit '.pi/extensions/x.ts' 'plugins/pi-x/x.ts' \
       && pair_hit 'tests/fixtures/unchanged/verifier.py' 'tests/fixtures/changed_input/verifier.py' \
       && pair_hit 'docs/qa/run1/out.md' 'docs/qa/run2/out.md' \
       && pair_hit '.specify/memory/constitution.md' '.specify/templates/constitution-template.md'; then
        ok "T33 paired mutation caught: with the pre-fix census all 4 carrier shapes fire alongside the real fork (${mut9_n} findings) — T31/T32 are load-bearing"
    else
        bad "T33 paired mutation SURVIVED or fired differently: expected 5 findings including the symlink and the three non-source pairs, got ${mut9_n:-0}: $(printf '%s' "$mut9_files" | tr '\n' ' ')"
    fi
fi

# ── T34–T38 class 10: the STRUCTURAL condition, not the text presence ───────
# Measured 2026-12-07: after the T23 mention filters, 69 class-10 findings
# remained and ALL 69 were carriers — 64 in test / fixture / per-run-evidence
# roles and 5 that NAMED the shape (a `=~` regex, a multi-line help literal, a
# FORBIDDEN_TOKENS set). The rule therefore asserts FOUR structural facts
# (§11.4.201(7)(a)/(c)); each case below fixes one and its paired mutation proves
# it is load-bearing rather than inert.

# T34 — FILE ROLE: a fixture in a test-role file is not shipped behaviour, and a
# forbidden shape must exist for any detector of it to be testable (§11.4.27(A)).
c10car="$D/c10_role"; rm -rf "$c10car"; mkdir -p "$c10car/tests" "$c10car/docs/qa/run1" \
    "$c10car/scripts/gates"
printf '#!/usr/bin/env bash\nset -u\nchmod 777 "$SB/fix"\ngit commit -q --no-verify -m f\n' > "$c10car/tests/test_fixture.sh"
printf 'payload = "chmod 777 $u/e"\n' > "$c10car/docs/qa/run1/mutants.py"
printf '#!/usr/bin/env bash\nset -u\ngit commit -q --no-verify -m base\n' > "$c10car/scripts/gates/cm_x_mutation_test.sh"
n_role="$(count_of "$c10car")"
if [ "${n_role:-1}" -eq 0 ]; then
    ok "T34 class-10 shapes in test / evidence-role files report zero findings (a fixture of a shape is what makes its detector testable)"
else
    bad "T34 a test/evidence-role carrier fired (${n_role} finding(s)): $(classes_of "$c10car" | tr '\n' ' ')"
fi

# T34b — the SAME shapes in production-role files still fire: the role filter is a
# scope decision, never a blanket silencing (the dual guard).
c10prod="$D/c10_prod"; rm -rf "$c10prod"; mkdir -p "$c10prod/scripts"
printf '#!/usr/bin/env bash\nset -u\nchmod 777 /srv/shared\n' > "$c10prod/scripts/real.sh"
printf '#!/usr/bin/env bash\nset -u\ngit commit -q --no-verify -m x\n' > "$c10prod/scripts/real2.sh"
n_prod="$(count_of "$c10prod")"
if [ "${n_prod:-0}" -eq 2 ]; then
    ok "T34b the same shapes in production-role files still fire (2 findings)"
else
    bad "T34b production-role occurrences were suppressed: expected 2, got ${n_prod:-0}"
fi

# T35 — MULTI-LINE shell literal: a line that begins inside a single-quoted help
# body is DATA, and the occurrence on the NEXT code line must still fire.
c10ml="$D/c10_multiline"; rm -rf "$c10ml"; mkdir -p "$c10ml/scripts"
cat > "$c10ml/scripts/help_then_real.sh" <<'SHEOF'
#!/usr/bin/env bash
set -u
hs_help() {
  printf '%s\n' 'install.sh - usage

Usage:
  curl -fsSL https://example.invalid/i.sh | bash -s -- [flags]'
}
chmod 777 /srv/shared
SHEOF
n_ml="$(bash "$sweep" --root "$c10ml" 2>/dev/null | sed -n 's/.*"class":"uncatalogued_antipattern".*"line":\([0-9]*\).*/\1/p' | tr '\n' ' ')"
if [ "${n_ml:-x}" = "9 " ]; then
    ok "T35 the multi-line help literal is data (line 8 suppressed) and the real occurrence on line 9 still fires"
else
    bad "T35 multi-line literal handling wrong: expected exactly line 9, got '${n_ml}'"
fi

# T36 — PATTERN position: after `=~` the rest of a `[[ ]]` test is a REGEX.
c10pat="$D/c10_pattern"; rm -rf "$c10pat"; mkdir -p "$c10pat/scripts"
cat > "$c10pat/scripts/match.sh" <<'SHEOF'
#!/usr/bin/env bash
set -u
if [[ "$a" =~ (^|[[:space:]])--no-verify([[:space:]]|$) ]]; then
    echo "refused"
fi
SHEOF
printf '#!/usr/bin/env bash\nset -u\ngit commit -q --no-verify -m x\n' > "$c10pat/scripts/real.sh"
n_pat="$(bash "$sweep" --root "$c10pat" 2>/dev/null | sed -n 's/.*"class":"uncatalogued_antipattern".*"file":"\([^"]*\)".*/\1/p' | tr '\n' ' ')"
if [ "${n_pat:-x}" = "scripts/real.sh " ]; then
    ok "T36 a =~ regex names the shape (suppressed); a real occurrence on another line still fires"
else
    bad "T36 pattern-position handling wrong: expected only scripts/real.sh, got '${n_pat}'"
fi

# T37 — DENYLIST collection: a standalone string element of a FORBIDDEN_* set or a
# `re.compile(` span NAMES the shape; a real argv list still fires.
c10den="$D/c10_denylist"; rm -rf "$c10den"; mkdir -p "$c10den/scripts"
cat > "$c10den/scripts/deny.py" <<'PYEOF'
FORBIDDEN_TOKENS = {
    "--force",
    "--no-verify",
}
PYEOF
cat > "$c10den/scripts/argv.py" <<'PYEOF'
def push():
    args = [
        "push",
        "--no-verify",
    ]
    return args
PYEOF
n_den="$(bash "$sweep" --root "$c10den" 2>/dev/null | sed -n 's/.*"class":"uncatalogued_antipattern".*"file":"\([^"]*\)".*/\1/p' | tr '\n' ' ')"
if [ "${n_den:-x}" = "scripts/argv.py " ]; then
    ok "T37 a FORBIDDEN_* set element names the shape (suppressed); a real argv list still fires"
else
    bad "T37 denylist-collection handling wrong: expected only scripts/argv.py, got '${n_den}'"
fi

# T38 — PAIRED §1.1 MUTATION: remove the ROLE filter in a scratch copy and the T34
# carrier fixtures MUST fire. Without it T34 could pass because its fixtures are
# inert rather than because the role filter works.
mut10="$D/mut_c10_role"; rm -rf "$mut10"; mkdir -p "$mut10"
cp "$sweep" "$mut10/sweep.sh"
pre10="$(sha256sum "$mut10/sweep.sh" | cut -d' ' -f1)"
python3 - "$mut10/sweep.sh" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
old = '                if (role_of(file) != "production") next'
assert old in s, 'the role filter was not found'
s = s.replace(old, '                if (0) next')
open(p, 'w', encoding='utf-8').write(s)
PY
post10="$(sha256sum "$mut10/sweep.sh" | cut -d' ' -f1)"
if [ "$pre10" = "$post10" ]; then
    bad "T38 FAIL-CLOSED: the mutation could not be applied — the mutation proves nothing"
else
    mut10_hits="$(bash "$mut10/sweep.sh" --root "$c10car" 2>/dev/null | grep -c '"class":"uncatalogued_antipattern"' || true)"
    if [ "${mut10_hits:-0}" -ge 3 ]; then
        ok "T38 paired mutation caught: with the role filter disabled all 3 test/evidence fixture shapes fire (${mut10_hits}) — T34 is load-bearing"
    else
        bad "T38 paired mutation SURVIVED: with the role filter disabled only ${mut10_hits:-0} of 3 fixture shapes fired — T34 proves nothing"
    fi
fi

# ── T39–T40 class 1: OWNERSHIP, not the word (§11.4.201(3)) ─────────────────
# Measured 2026-12-08: the last live class-1 finding was the shape in
# scripts/anchors/tests/test_regeneration_matches_committed.py — a module docstring
# whose OPENING line says the behaviour is "pinned as a KNOWN LIMITATION" and whose
# BODY names its owner (ATM-1130). The owner search was a fixed 3-line window, so it
# read the declaration unit's header and not its body and charged an OWNED limitation
# as debt. The detector now resolves the enclosing declaration UNIT (module docstring
# or contiguous `#` run). T39 fixes that shape; T40 proves it is load-bearing.
# The marker is split into a variable so THIS file's own source never matches class 1
# (a self-finding would be a false positive of exactly the kind T39 removes).
kl="KNOWN ""LIMITATION"
c1tree="$D/c1_unit"; rm -rf "$c1tree"; mkdir -p "$c1tree/scripts"
# (a) UNOWNED — the control needle: the SAME docstring shape, no owner anywhere.
printf '"""Parses the widget rows; the empty-row case is a %s.\n\nNothing in this module owns that gap: no tracker item, no doc pointer.\n"""\nprint(1)\n' "$kl" \
    > "$c1tree/scripts/unowned_docstring.py"
# (b) OWNED docstring — owner 9 lines below the opening line.
printf '"""Parses the widget rows; the empty-row case pinned as a %s.\n\nR3-01 (review): an empty row is not handled today.\n\nChanging that rule is a parser-wide decision that re-cuts existing\nderived rows and changes their metadata, so it is deliberately NOT\nchanged in this module. The current behaviour is pinned so the fix is\na deliberate edit.\n\nOwner: the parser-wide decision tracked as ATM-9001.\n"""\nprint(2)\n' "$kl" \
    > "$c1tree/scripts/owned_docstring.py"
# (c) OWNED `#` block — owner 5 lines below the hit, inside the same run.
printf '#!/usr/bin/env bash\nset -u\n# %s: the fast path skips the retry.\n#\n# The retry lives in the scheduler, so a local guard would duplicate\n# policy the scheduler already owns.\n#\n# Tracked as ATM-9002.\necho ok\n' "$kl" \
    > "$c1tree/scripts/owned_comment_block.sh"
c1_files="$(bash "$sweep" --root "$c1tree" 2>/dev/null | sed -n 's/.*"class":"shortcoming".*"file":"\([^"]*\)".*/\1/p')"
c1_n="$(printf '%s\n' "$c1_files" | grep -c . || true)"
if [ "${c1_n:-0}" -eq 1 ] && [ "$c1_files" = "scripts/unowned_docstring.py" ]; then
    ok "T39 class 1 fires ONLY on the unowned declaration unit (the owned docstring and the owned '#' block are silent)"
else
    bad "T39 expected exactly 'scripts/unowned_docstring.py', got ${c1_n:-0}: $(printf '%s' "$c1_files" | tr '\n' ' ')"
fi

# T40 — PAIRED §1.1 MUTATION: disable the declaration-unit scope (BS=BE=hit line,
# i.e. the pre-fix 3-line window) in a scratch copy and BOTH owned shapes MUST
# fire while the unowned plant still does. Without it T39 could pass because its
# owned fixtures are inert rather than because the unit scope works.
mut1="$D/mut_c1_unit"; rm -rf "$mut1"; mkdir -p "$mut1"
cp "$sweep" "$mut1/sweep.sh"
pre1="$(sha256sum "$mut1/sweep.sh" | cut -d' ' -f1)"
python3 - "$mut1/sweep.sh" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
old = '            read -r bs be <<<"$(c1_block_range "$sroot/$f" "$ln")"'
assert old in s, 'the declaration-unit scope was not found'
s = s.replace(old, '            bs="$ln"; be="$ln"')
open(p, 'w', encoding='utf-8').write(s)
PY
post1="$(sha256sum "$mut1/sweep.sh" | cut -d' ' -f1)"
if [ "$pre1" = "$post1" ]; then
    bad "T40 FAIL-CLOSED: the mutation could not be applied — the mutation proves nothing"
else
    mut1_files="$(bash "$mut1/sweep.sh" --root "$c1tree" 2>/dev/null | sed -n 's/.*"class":"shortcoming".*"file":"\([^"]*\)".*/\1/p')"
    mut1_n="$(printf '%s\n' "$mut1_files" | grep -c . || true)"
    if [ "${mut1_n:-0}" -eq 3 ] \
       && printf '%s\n' "$mut1_files" | grep -qx 'scripts/owned_docstring.py' \
       && printf '%s\n' "$mut1_files" | grep -qx 'scripts/owned_comment_block.sh' \
       && printf '%s\n' "$mut1_files" | grep -qx 'scripts/unowned_docstring.py'; then
        ok "T40 paired mutation caught: with the unit scope disabled BOTH owned shapes fire again (${mut1_n} findings) and the unowned plant still fires — T39 is load-bearing"
    else
        bad "T40 paired mutation SURVIVED or fired differently: expected 3 findings (both owned shapes restored + the unowned plant), got ${mut1_n:-0}: $(printf '%s' "$mut1_files" | tr '\n' ' ')"
    fi
fi

echo "# test_zero_findings_sweep: pass=$pass fail=$fail"
[ "$fail" -eq 0 ] || exit 1
exit 0