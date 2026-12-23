#!/usr/bin/env bash
# test_parse_mutation.sh -- behaviour + paired-mutation test of scripts/catalog-engine/lib/parse_mutation.py (CON-083)
#
# Purpose
#   parse_mutation.py turns a section 1.1 meta-test file into one catalog record per mutation block
#   (`— CM-<ID> mutation: <what> —`). Until this test no test exercised it: its full-suite manifest row said
#   "imported by parse_gate.py; tested by scripts/catalog-engine/tests", but parse_gate.py only mentions it in a
#   comment (the importer is scan.py) and the only test there covers parse_gate.py. This test runs the parser
#   through its real import path on golden fixtures (one record per distinct gate, first block wins, the
#   expect_prebuild_fail window of 12 lines, ATM id extraction, gate-header description inheritance, an
#   unreadable path), and then runs the same checks against deliberately broken copies of the parser, each of
#   which must make a check fail (paired mutants, Constitution 1.1; oracle: SPECIFIED by the parser's header).
# Usage
#   bash scripts/catalog-engine/tests/test_parse_mutation.sh
# Exit codes
#   0 every check passed and every mutant was killed | 1 a check failed or a mutant survived | 2 environment error
# Dependencies
#   bash, python3. Writes only under a mktemp directory removed on exit.
# Classification: universal (Constitution 11.4.17) -- no project literal.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOL="$HERE/../lib/parse_mutation.py"
[ -f "$TOOL" ] || { echo "ENV: parser not found: $TOOL" >&2; exit 2; }
command -v python3 >/dev/null || { echo "ENV: python3 missing" >&2; exit 2; }
# shellcheck source=../../lib/safe_rm.sh
. "$HERE/../../lib/safe_rm.sh" || { echo "ENV: scripts/lib/safe_rm.sh not loadable" >&2; exit 2; }
WORK="$(mktemp -d)" || exit 2
: "${WORK:?}"
trap 'safe_rm_rf "${WORK:?}"' EXIT

pass=0; fail=0
ok()  { pass=$((pass + 1)); echo "  PASS  $1"; }
bad() { fail=$((fail + 1)); echo "  FAIL  $1"; }

# ---- golden fixture ------------------------------------------------------------------------------------------------
cat >"$WORK/meta.sh" <<'FIX'
#!/usr/bin/env bash
# ---- Gate CM-PM-ONE: first gate description ----
echo; echo "— CM-PM-ONE mutation: strip the ONE literal (ATM-1234) —"
mutate_x
expect_prebuild_fail "CM-PM-ONE"
restore_x
echo; echo "— CM-PM-ONE mutation: a second block for the same gate must not make a second record —"
echo; echo "— CM-PM-FAR mutation: the assertion is past the 12-line window —"
l1
l2
l3
l4
l5
l6
l7
l8
l9
l10
l11
l12
expect_prebuild_fail "CM-PM-FAR"
echo; echo "— CM-PM-EDGE mutation: the assertion is exactly on the 12th line after the banner —"
e1
e2
e3
e4
e5
e6
e7
e8
e9
e10
e11
expect_prebuild_fail_count 1 "CM-PM-EDGE"
# a cross-reference comment (no em-dash banner) must not register: CM-PM-NOTHERE mutation: no banner
echo "— CM-PM-BARE mutation: —"
FIX

# ---- CON-085 fixture: banners written inside a shell string with NO closing em-dash ---------------------------------
# The description must not carry the shell quote that closes the echo string. A balanced quote pair in the description
# text itself is kept.
cat >"$WORK/meta_quotes.sh" <<'QFIX'
#!/usr/bin/env bash
echo; echo "— CM-PM-NOEM mutation: remove the guard"
expect_prebuild_fail "CM-PM-NOEM"
echo '— CM-PM-SINGLE mutation: drop the probe'
expect_prebuild_fail "CM-PM-SINGLE"
echo "— CM-PM-BALANCED mutation: rename "guard" to "check""
expect_prebuild_fail "CM-PM-BALANCED"
echo; echo "— CM-PM-DASHED mutation: keep the em-dash form clean —"
expect_prebuild_fail "CM-PM-DASHED"
QFIX

cat >"$WORK/check_quotes.py" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
recs = {r["pairs_gate"]: r for r in d["recs"]}
want = {
    "CM-PM-NOEM": "remove the guard",             # CON-085: no trailing double quote
    "CM-PM-SINGLE": "drop the probe",             # ... and no trailing single quote
    "CM-PM-BALANCED": 'rename "guard" to "check"',  # a balanced pair is description text, kept
    "CM-PM-DASHED": "keep the em-dash form clean",  # control: the em-dash form never leaked
}
fails = []
for gate, expected in want.items():
    got = recs.get(gate, {}).get("description")
    if got != expected:
        fails.append("%s=%r (want %r)" % (gate, got, expected))
leaked = [g for g, r in recs.items()
          if (r.get("description") or "").endswith(('"', "'"))
          and (r["description"].count(r["description"][-1]) % 2 == 1)]
if leaked:
    fails.append("description-ends-with-unbalanced-shell-quote:" + ",".join(sorted(leaked)))
# helper-level invariant: a BALANCED trailing pair is the description's own text and must survive (kills a
# strip-every-trailing-quote variant, which byte-identical-fixture output would otherwise let survive).
helper_want = ['reject the "x"', 'remove the guard', 'drop the probe', 'keep the em-dash form']
if d.get("helper") != helper_want:
    fails.append("helper=%r (want %r)" % (d.get("helper"), helper_want))
print("FAILED:" + ";".join(fails) if fails else "ALL-OK")
sys.exit(1 if fails else 0)
PY

cat >"$WORK/dump_quotes.py" <<'PY'
import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("pm_under_test", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
print(json.dumps({"recs": m.parse_mutation_file(sys.argv[2], "meta-test-mutation"),
                  "helper": [m._strip_shell_terminator(t) for t in
                             ['reject the "x"',            # balanced pair at the end: description text, keep
                              'remove the guard"',          # unbalanced: the shell terminator, strip
                              "drop the probe'",            # same, single quoted
                              'keep the em-dash form']]}, ensure_ascii=False))
PY

run_quote_checks() { # run_quote_checks <parser.py> <outdir> ; rc 0 = the CON-085 checks hold
  local tool="$1" d="$2"
  mkdir -p "$d"
  python3 -I "$WORK/dump_quotes.py" "$tool" "$WORK/meta_quotes.sh" >"$d/out.json" 2>"$d/err" \
    || { echo "LOAD-FAILED" >"$d/verdict"; return 1; }
  python3 -I "$WORK/check_quotes.py" "$d/out.json" >"$d/verdict" 2>&1
}

cat >"$WORK/dump.py" <<'PY'
import importlib.util, json, sys
tool, fixture = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("pm_under_test", tool)
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
recs = m.parse_mutation_file(fixture, "meta-test-mutation")
missing = m.parse_mutation_file(fixture + ".does-not-exist", "meta-test-mutation")
print(json.dumps({"recs": recs, "missing": missing}, ensure_ascii=False))
PY

cat >"$WORK/check.py" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
recs = {r["pairs_gate"]: r for r in d["recs"]}
fails = []
def need(name, cond):
    if not cond:
        fails.append(name)
need("ids-exact", sorted(recs) == ["CM-PM-BARE", "CM-PM-EDGE", "CM-PM-FAR", "CM-PM-ONE"])
need("one-record-per-gate", len(d["recs"]) == 4)
need("order-by-line", [r["pairs_gate"] for r in d["recs"]] == ["CM-PM-ONE", "CM-PM-FAR", "CM-PM-EDGE", "CM-PM-BARE"])
one = recs.get("CM-PM-ONE", {})
need("first-block-wins", one.get("description") == "strip the ONE literal (ATM-1234)")
need("one-source-line", one.get("source_line") == 3)
need("one-proves-fail", one.get("bluff_proofed") is True and one.get("derivation_gaps") == [])
need("one-atm", one.get("atm_id") == "ATM-1234")
need("one-gate-desc", one.get("gate_description") == "first gate description")
need("one-type", one.get("type") == "meta-test-mutation" and one.get("id") == "CM-PM-ONE-mutation")
need("one-file", one.get("source_file") == "meta.sh" and one.get("source_path") is None)
need("one-step", one.get("step_by_step", [{}])[0].get("result") == "FAIL-asserted")
far = recs.get("CM-PM-FAR", {})
need("far-window-12", far.get("bluff_proofed") is False
     and far.get("derivation_gaps") == ["expect_prebuild_fail-not-found-in-window"])
need("far-no-atm", far.get("atm_id") is None and far.get("gate_description") == "")
edge = recs.get("CM-PM-EDGE", {})
need("edge-in-window-count-form", edge.get("bluff_proofed") is True)
bare = recs.get("CM-PM-BARE", {})
need("bare-no-description", bare.get("description") == ""
     and "no-mutation-description" in bare.get("derivation_gaps", [])
     and bare.get("name") == "CM-PM-BARE mutation"
     and bare.get("description_quality") == "header-only")
need("missing-file-empty", d["missing"] == [])
need("not-physical-evidence", all(r.get("physical_evidence") is False for r in d["recs"]))
print("FAILED:" + ",".join(fails) if fails else "ALL-OK")
sys.exit(1 if fails else 0)
PY

run_checks() { # run_checks <parser.py> <outdir> ; rc 0 = all checks hold
  local tool="$1" d="$2"
  mkdir -p "$d"
  python3 -I "$WORK/dump.py" "$tool" "$WORK/meta.sh" >"$d/out.json" 2>"$d/err" || { echo "LOAD-FAILED" >"$d/verdict"; return 1; }
  python3 -I "$WORK/check.py" "$d/out.json" >"$d/verdict" 2>&1
}

echo "== real parser"
if run_checks "$TOOL" "$WORK/real"; then ok "real parser: $(cat "$WORK/real/verdict")"; else bad "real parser: $(cat "$WORK/real/verdict")"; fi
if run_quote_checks "$TOOL" "$WORK/real_quotes"; then ok "real parser, CON-085 shell-quote banners: $(cat "$WORK/real_quotes/verdict")"; else bad "real parser, CON-085 shell-quote banners: $(cat "$WORK/real_quotes/verdict")"; fi

# ---- paired mutants: each must break at least one check -------------------------------------------------------------
mutant() { # mutant <name> <python expression transforming source text s>
  local name="$1" expr="$2" mfile="$WORK/m_$1.py"
  python3 -I - "$TOOL" "$mfile" "$expr" <<'PY' || { bad "mutant $name: could not be built"; return; }
import sys
src = open(sys.argv[1], encoding="utf-8").read()
s = src
# eval is safe here: the expression is a string literal written in this test file (the mutant
# table below), never input from outside; it only rewrites the parser source text s.
s = eval(sys.argv[3])
if s == src:
    sys.exit(3)
open(sys.argv[2], "w", encoding="utf-8").write(s)
PY
  if run_checks "$mfile" "$WORK/mut_$name"; then
    bad "mutant $name SURVIVED"
  else
    ok "mutant $name killed ($(cat "$WORK/mut_$name/verdict"))"
  fi
}
echo "== paired mutants"
mutant window11      's.replace("lines[lineno : lineno + 12]", "lines[lineno : lineno + 11]")'
mutant window13      's.replace("lines[lineno : lineno + 12]", "lines[lineno : lineno + 13]")'
mutant no_dedup      's.replace("        if gate_id in seen:\n            continue\n", "")'
# Pre-existing breakage found while landing CON-085 (tracked as its own item, Constitution 11.4.302): this mutant's
# replacement target was the `%s`-formatted assignment, but the parser now builds the id with an f-string, so the
# mutant never applied and the whole suite reported "could not be built" instead of pinning the ATM extraction.
mutant no_atm        's.replace("atm_id = f\"ATM-{matm.group(1)}\" if matm else None", "atm_id = None")'
mutant no_hdr        's.replace("gate_hdr_desc.setdefault(mh.group(1), mh.group(2).strip())", "pass")'
mutant no_count_form 's.replace("(?:_count)?", "")'
mutant gap_flip      's.replace("if not proves_fail:\n            # ", "if proves_fail:\n            # ")'
mutant crash_missing 's.replace("    except OSError:\n        return []", "    except ValueError:\n        return []")'
mutant line0         's.replace("enumerate(lines, start=1)", "enumerate(lines, start=0)")'

# CON-085 paired mutant: drop the shell-terminator strip -> a no-em-dash banner keeps its closing quote again.
_mut_quote() { # <name> <python expression transforming source text s>
  local name="$1" expr="$2" mfile="$WORK/mq_$1.py"
  python3 -I - "$TOOL" "$mfile" "$expr" <<'PY' || { bad "mutant $name: could not be built"; return; }
import sys
src = open(sys.argv[1], encoding="utf-8").read()
s = src
s = eval(sys.argv[3])
if s == src:
    sys.exit(3)
open(sys.argv[2], "w", encoding="utf-8").write(s)
PY
  if run_quote_checks "$mfile" "$WORK/mutq_$name"; then
    bad "mutant $name SURVIVED (CON-085 checks still pass without the strip)"
  else
    ok "mutant $name killed ($(cat "$WORK/mutq_$name/verdict"))"
  fi
}
echo "== CON-085 paired mutant"
_mut_quote no_quote_strip 's.replace("what = _strip_shell_terminator((m.group(2) or \"\").strip())", "what = (m.group(2) or \"\").strip()")'
# ... and the unconditional-strip mutant must be killed too: stripping every trailing quote would eat the
# balanced pair a description legitimately ends with (CM-PM-BALANCED).
_mut_quote strip_every_quote 's.replace("if text.endswith(quote) and text.count(quote) % 2 == 1:", "if text.endswith(quote):")'

echo
echo "RESULT: passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
