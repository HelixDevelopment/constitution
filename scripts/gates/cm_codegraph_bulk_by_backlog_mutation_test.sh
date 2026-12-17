#!/usr/bin/env bash
# cm_codegraph_bulk_by_backlog_mutation_test.sh — §1.1 paired mutation test for
# CM-CODEGRAPH-BULK-BY-BACKLOG.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves both halves of the gate are load-bearing:
#   · the RUNTIME half (B1–B3) by pointing the gate at a DOCTORED helper that classifies by stored
#     rows and mis-handles the threshold boundary — each must make the gate FAIL citing that class;
#   · the SOURCE half (B4) by mutating a COPY of the real launcher into each defect shape the
#     recorded incident produced — a stored-row discriminator, two incremental paths, no pending
#     probe, no incremental path, no classification region at all — each must make the gate FAIL.
# Plus: a project with no launcher is SKIP rather than PASS, and restoring the good state PASSes
# again (the gate re-evaluates live, it is not stuck red).
#
# The launcher under mutation is a COPY; the real `scripts/codegraph/codegraph_safe.sh` is only ever
# READ, never written (§11.4.84 / §11.4.287). Fixture databases are created in a mktemp -d.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_codegraph_bulk_by_backlog_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required.
#   1 — at least one sub-case did NOT behave as required (the gate is decoration).
#
# Classification: universal (§11.4.17).

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
repo_root="$(cd "$here/../.." && pwd)"
gate="${here}/cm_codegraph_bulk_by_backlog.sh"
real_launcher="${repo_root}/scripts/codegraph/codegraph_safe.sh"
helper="${repo_root}/scripts/codegraph/codegraph_safe_helper.py"

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT
OUT="$D/out.txt"
THRESH=5

fail_count=0
note() { echo "MUTATION-TEST: $*"; }
ok()   { note "OK   $*"; }
bad()  { note "BAD  $*"; fail_count=$((fail_count + 1)); }

[ -f "$real_launcher" ] || { echo "MUTATION-TEST: FATAL — real launcher missing: $real_launcher"; exit 1; }
cp "$real_launcher" "$D/launcher.good"

run_gate() {                              # [extra args...]
  bash "$gate" --root "$D" --launcher "$D/launcher.under.test" --helper "${HELPER_OVERRIDE:-$helper}" \
       --threshold "$THRESH" "$@" >"$OUT" 2>&1; echo $?
}

expect() {                                # <label> <expected-rc> [<cite>]
  local label="$1" want="$2" cite="${3:-}" rc
  rc="$(run_gate)"
  if [ "$rc" -ne "$want" ]; then
    bad "$label rc=${rc} (expected ${want}) — output:"; sed 's/^/      /' "$OUT"; return
  fi
  if [ -n "$cite" ] && ! grep -qF "$cite" "$OUT"; then
    bad "$label rc correct but did NOT cite '$cite' — output:"; sed 's/^/      /' "$OUT"; return
  fi
  ok "$label (rc=${rc}${cite:+, cited '$cite'})"
}

use_launcher() { cp "$D/launcher.good" "$D/launcher.under.test"; }

# ---- M1 golden-good: the real launcher wiring -----------------------------
use_launcher
expect "M1 real launcher wiring PASSes" 0 "VERDICT: PASS"

# ---- M2 stored-row discriminator (the recorded defect shape) -------------
use_launcher
python3 - "$D/launcher.under.test" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p).read()
s = s.replace('                0) BULK=0; say "sync classification: INCREMENTAL',
              '                0) if [ "$(python3 "$HELPER" dbinfo "$P" | wc -c)" -lt 999999 ]; then BULK=0; fi; say "sync classification: INCREMENTAL')
open(p, "w").write(s)
PY
expect "M2 stored-row discriminator" 1 "incremental must be reachable ONLY"

# ---- M3 two incremental paths --------------------------------------------
use_launcher
python3 - "$D/launcher.under.test" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
s = s.replace('            say "sync classification: BULK (reason=database missing, empty or unreadable: $dbj)"',
              '            BULK=0; say "sync classification: INCREMENTAL (reason=stored rows)"')
open(p, "w").write(s)
PY
expect "M3 second incremental path" 1 "may select incremental"

# ---- M4 no pending probe at all ------------------------------------------
use_launcher
python3 - "$D/launcher.under.test" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
s = s.replace('pout="$(python3 "$HELPER" pending "$P" --threshold "$PEND_MIN" 2>&1)"; prc=$?',
              'pout=""; prc=1')
open(p, "w").write(s)
PY
expect "M4 pending probe removed" 1 "does not invoke the probe as"

# ---- M5 no incremental path at all --------------------------------------
use_launcher
python3 - "$D/launcher.under.test" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
s = s.replace('0) BULK=0; say', '0) say')
open(p, "w").write(s)
PY
expect "M5 incremental path removed" 1 "no INCREMENTAL path"

# ---- M6 classification region absent ------------------------------------
use_launcher
python3 - "$D/launcher.under.test" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
i = s.find("BULK=1\n")
j = s.find('if [ "$BULK" -eq 0 ]')
if i != -1 and j != -1 and j > i:
    # Remove the default assignment AND the region, so the documented classification shape is
    # genuinely gone rather than empty-but-present.
    s = s[:i] + s[j:]
open(p, "w").write(s)
PY
expect "M6 classification region absent" 1 "region-not-found"

# ---- M7 no launcher at all => SKIP, never PASS --------------------------
rm -f "$D/launcher.under.test"
expect "M7 no launcher in scope" 3 "VERDICT: SKIP"

# ---- M8 doctored helper: threshold boundary mis-handled ------------------
use_launcher
cat > "$D/helper.badins" <<PY
#!$(command -v python3)
import subprocess, sys
args = sys.argv[1:]
# Doctor: report AT_OR_ABOVE one below the threshold (an off-by-one the gate must catch).
if len(args) >= 2 and args[0] == "pending":
    import os, sqlite3
    proj = os.path.realpath(args[1])
    thr = int(args[args.index("--threshold") + 1]) if "--threshold" in args else 150000
    try:
        c = sqlite3.connect("file:%s/.codegraph/codegraph.db?mode=ro" % proj, uri=True, timeout=5)
        n = c.execute("select count(*) from unresolved_refs where status='pending'").fetchone()[0]
        c.close()
    except Exception as e:
        print("PENDING verdict=UNKNOWN reason=%s" % e); raise SystemExit(3)
    hit = n >= thr - 1
    print("PENDING verdict=%s counted=%d threshold=%d" % ("AT_OR_ABOVE" if hit else "BELOW", n, thr))
    raise SystemExit(1 if hit else 0)
raise SystemExit(2)
PY
chmod +x "$D/helper.badins"
HELPER_OVERRIDE="$D/helper.badins" expect "M8 doctored helper breaks the boundary" 1 "threshold-boundary FAIL"
unset HELPER_OVERRIDE

# ---- M9 doctored helper: stored rows drive the verdict ------------------
cat > "$D/helper.badrows" <<PY
#!$(command -v python3)
import sys
args = sys.argv[1:]
if len(args) >= 2 and args[0] == "pending":
    import os, sqlite3
    proj = os.path.realpath(args[1])
    try:
        c = sqlite3.connect("file:%s/.codegraph/codegraph.db?mode=ro" % proj, uri=True, timeout=5)
        files = c.execute("select count(*) from files").fetchone()[0]
        c.close()
    except Exception as e:
        print("PENDING verdict=UNKNOWN reason=%s" % e); raise SystemExit(3)
    # The defect: a database with many stored rows is called AT_OR_ABOVE regardless of backlog.
    hit = files >= 1000
    print("PENDING verdict=%s counted=%d" % ("AT_OR_ABOVE" if hit else "BELOW", files))
    raise SystemExit(1 if hit else 0)
raise SystemExit(2)
PY
chmod +x "$D/helper.badrows"
HELPER_OVERRIDE="$D/helper.badrows" expect "M9 stored rows drive the verdict" 1 "stored-volume-independence FAIL"
unset HELPER_OVERRIDE

# ---- M10 restore => PASS again ------------------------------------------
use_launcher
expect "M10 restore returns to PASS" 0 "VERDICT: PASS"

# ---- M11 the real repository: a definitive verdict, never ambiguous ------
use_launcher
rc="$(bash "$gate" --root "$repo_root" --threshold "$THRESH" >"$OUT" 2>&1; echo $?)"
case "$rc" in
  0) ok "M11 real repository PASSes (rc=0)" ;;
  1) if grep -qE '^BULK_CLASS B[0-9]+ .* FAIL ' "$OUT"; then
       ok "M11 real repository FAILs citing the specific failing assertion"
     else
       bad "M11 real repository FAILed without naming which assertion failed"; sed 's/^/      /' "$OUT"
     fi ;;
  3) ok "M11 real repository SKIP (no launcher in scope) (rc=3)" ;;
  *) bad "M11 real repository rc=${rc} (expected 0/1/3) — output:"; sed 's/^/      /' "$OUT" ;;
esac

echo
if [ "$fail_count" -ne 0 ]; then
  note "RESULT: $fail_count sub-case(s) INCORRECT — CM-CODEGRAPH-BULK-BY-BACKLOG is decoration"
  exit 1
fi
note "RESULT: every sub-case behaved as required — CM-CODEGRAPH-BULK-BY-BACKLOG is load-bearing"
exit 0
