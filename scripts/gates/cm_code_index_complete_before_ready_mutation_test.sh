#!/usr/bin/env bash
# cm_code_index_complete_before_ready_mutation_test.sh — §1.1 paired mutation test for
# CM-CODE-INDEX-COMPLETE-BEFORE-READY.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1): a complete index PASSes; each distinct
# INCOMPLETENESS CLASS the anchor names — non-complete state, non-zero pending backlog, file count
# outside tolerance, file-accounting disagreement, a missing required schema index — makes it FAIL
# citing that class; a corrupt index is BLIND rather than a pass; no index at all is SKIP rather
# than a pass; and restoring the complete index PASSes again.
#
# Every mutation changes the INDEX STATE the gate asserts — never the gate, never the helper. The
# helper under test is the REPOSITORY'S REAL ONE (inherited by reference, §11.4.177), so the
# delegated completeness contract is exercised through the same code path the writer uses.
#
# All work happens in a disposable mktemp -d scratch tree (§11.4.84 — never the real working tree,
# §11.4.287). Fixture databases are built by this script only.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_code_index_complete_before_ready_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required.
#   1 — at least one sub-case did NOT behave as required (the gate is decoration).
#
# Classification: universal (§11.4.17).

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
repo_root="$(cd "$here/../.." && pwd)"
gate="${here}/cm_code_index_complete_before_ready.sh"
helper="${repo_root}/scripts/codegraph/codegraph_safe_helper.py"

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT
OUT="$D/out.txt"

fail_count=0
note() { echo "MUTATION-TEST: $*"; }
ok()   { note "OK   $*"; }
bad()  { note "BAD  $*"; fail_count=$((fail_count + 1)); }

# build_db <project-dir> <files> <pending> <state> <accounted|-> <with_index:0|1>
build_db() {
  local proj="$1" nfiles="$2" npend="$3" state="$4" acc="$5" widx="$6"
  rm -rf "$proj/.codegraph"; mkdir -p "$proj/.codegraph"
  CM_BD_PROJ="$proj" CM_BD_FILES="$nfiles" CM_BD_PENDING="$npend" CM_BD_STATE="$state" \
  CM_BD_ACC="$acc" CM_BD_WIDX="$widx" python3 - <<'PY'
import os, sqlite3
proj = os.environ["CM_BD_PROJ"]; nfiles = int(os.environ["CM_BD_FILES"])
npend = int(os.environ["CM_BD_PENDING"]); state = os.environ["CM_BD_STATE"]
acc = os.environ["CM_BD_ACC"]; widx = os.environ["CM_BD_WIDX"] == "1"
p = os.path.join(proj, ".codegraph", "codegraph.db")
c = sqlite3.connect(p)
c.executescript("""
create table files (id integer primary key, path text not null unique);
create table nodes (id integer primary key, kind text);
create table project_metadata (key text primary key, value text);
create table unresolved_refs (id integer primary key, to_symbol text, status text);
""")
c.executemany("insert into files (id, path) values (?,?)",
              [(i, "f%d.txt" % i) for i in range(1, nfiles + 1)])
c.execute("insert into nodes (id, kind) values (1,'file')")
c.execute("insert or replace into project_metadata (key,value) values ('index_state',?)", (state,))
if acc != "-":
    c.execute("insert or replace into project_metadata (key,value) values ('index_files_accounted',?)", (acc,))
c.executemany("insert into unresolved_refs (id, to_symbol, status) values (?,?,?)",
              [(i, "s%d" % i, "pending") for i in range(1, npend + 1)])
if widx:
    c.execute("create index idx_unresolved_status on unresolved_refs(status)")
c.commit(); c.close()
PY
}

run_gate() { bash "$gate" --root "$D/proj" --helper "$helper" "$@" >"$OUT" 2>&1; echo $?; }

expect() {                              # <label> <expected-rc> [<cite>] [extra gate args...]
  local label="$1" want="$2" cite="${3:-}"; shift 3 || true
  local rc
  rc="$(run_gate "$@")"
  if [ "$rc" -ne "$want" ]; then
    bad "$label rc=${rc} (expected ${want}) — output:"; sed 's/^/      /' "$OUT"; return
  fi
  if [ -n "$cite" ] && ! grep -qF "$cite" "$OUT"; then
    bad "$label rc correct but did NOT cite '$cite' — output:"; sed 's/^/      /' "$OUT"; return
  fi
  ok "$label (rc=${rc}${cite:+, cited '$cite'})"
}

mkdir -p "$D/proj"

# ---- M1 golden-good: complete index ---------------------------------------
build_db "$D/proj" 10 0 complete 10 1
expect "M1 complete index PASSes" 0 "VERDICT: PASS"

# ---- M2 index_state not complete -----------------------------------------
build_db "$D/proj" 10 0 running - 1
expect "M2 state!=complete" 1 "VERIFY index_state FAIL"

# ---- M3 non-zero pending backlog -----------------------------------------
build_db "$D/proj" 10 3 complete - 1
expect "M3 pending>0" 1 "VERIFY pending_zero FAIL"

# ---- M4 missing required schema index ------------------------------------
build_db "$D/proj" 10 0 complete - 0
expect "M4 missing idx_unresolved_status" 1 "idx_unresolved_status FAIL"

# ---- M5 no files indexed --------------------------------------------------
build_db "$D/proj" 0 0 complete - 1
expect "M5 files==0" 1 "VERIFY files_nonzero FAIL"

# ---- M6 count outside the consumer tolerance -----------------------------
build_db "$D/proj" 10 0 complete - 1
expect "M6 count outside tolerance" 1 "VERIFY files_vs_expected FAIL" --expected 100 --tolerance-pct 5

# ---- M7 file accounting disagreement ------------------------------------
build_db "$D/proj" 10 0 complete 99 1
expect "M7 files != index_files_accounted" 1 "VERIFY files_eq_accounted FAIL"

# ---- M8 no index at all => SKIP, never PASS ------------------------------
rm -rf "${D:?}/proj/.codegraph"
expect "M8 no index in scope" 3 "VERDICT: SKIP"

# ---- M9 corrupt index => BLIND, never PASS ------------------------------
mkdir -p "$D/proj/.codegraph"; printf 'this is not a sqlite database at all\n' > "$D/proj/.codegraph/codegraph.db"
expect "M9 corrupt index is BLIND" 2 "VERDICT: BLIND"

# ---- M10 missing helper => BLIND, never PASS ---------------------------
build_db "$D/proj" 10 0 complete - 1
rc="$(bash "$gate" --root "$D/proj" --helper "$D/nonexistent_helper.py" >"$OUT" 2>&1; echo $?)"
if [ "$rc" -eq 2 ] && grep -qF "refusing to re-implement it here" "$OUT"; then
  ok "M10 missing helper is BLIND, not PASS (rc=2)"
else
  bad "M10 missing helper rc=${rc} (expected 2 BLIND) — output:"; sed 's/^/      /' "$OUT"
fi

# ---- M11 restore => PASS again ----------------------------------------
build_db "$D/proj" 10 0 complete 10 1
expect "M11 restore returns to PASS" 0 "VERDICT: PASS"

# ---- M12 the real repository: a DEFINITIVE verdict, never an ambiguous one ---------------
# The real index may legitimately be incomplete (an index whose books do not balance MUST fail).
# What must hold is that the gate is decisive: PASS, a FAIL that quotes the specific measured
# condition, or SKIP — never BLIND, and never a bare "something is wrong".
rc="$(bash "$gate" --root "$repo_root" >"$OUT" 2>&1; echo $?)"
case "$rc" in
  0|3) ok "M12 real repository definitive verdict (rc=${rc})" ;;
  1) if grep -qE '^    VERIFY [a-z_]+ FAIL ' "$OUT"; then
       ok "M12 real repository FAILs citing the specific measured condition(s)"
     else
       bad "M12 real repository FAILed without quoting a failing VERIFY condition — a FAIL must name what it measured"; sed 's/^/      /' "$OUT"
     fi ;;
  *) bad "M12 real repository rc=${rc} (expected a definitive 0/1/3, never BLIND) — output:"; sed 's/^/      /' "$OUT" ;;
esac

echo
if [ "$fail_count" -ne 0 ]; then
  note "RESULT: $fail_count sub-case(s) INCORRECT — CM-CODE-INDEX-COMPLETE-BEFORE-READY is decoration"
  exit 1
fi
note "RESULT: every sub-case behaved as required — CM-CODE-INDEX-COMPLETE-BEFORE-READY is load-bearing"
exit 0
