#!/usr/bin/env bash
# cm_status_custody_sweep_mutation_test.sh — §1.1 paired mutation for
# CM-STATUS-CUSTODY-SWEEP.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the custody sweep gate is load-bearing rather than decorative. Every
# mutant is applied to a SANDBOX COPY of the tree the gate really reads, and the
# REAL gate is run on that copy with --root/--config pointing into the sandbox,
# so the mutation is what the gate measures (revision 2; revision 1 wrote gate
# copies into a mktemp dir where ROOT resolved outside the repo, every run was
# BLIND and its checks passed vacuously).
#
# Cases:
#   control       the unmutated sandbox must give the SAME verdict, CUSTODY line
#                 and finding set as the real tree (proves the copy is faithful
#                 and the run deterministic);
#   blind-detect  a sandbox with the engine removed must be classified BLIND
#                 (proves the unit can tell an instrument failure from a kill);
#   D1            ratchet rows deleted  -> every incomplete item becomes growth;
#   D2            current growth ids added to the ratchet -> new=0 and no
#                 RATCHET-GROWTH finding (the ratchet is what excuses);
#   C1            engine growth computation neutralised -> RATCHET-GROWTH lost;
#   G1            gate stops invoking the engine -> VERDICT line lost.
# A BLIND run (rc 2 / VERDICT: BLIND) of any mutant is an instrument FAILURE,
# never a kill. Each mutation is asserted to change bytes and to apply exactly
# once. The baseline verdict is NOT asserted to be PASS: it is compared with the
# real tree, so the unit is independent of the backlog state.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/gates/cm_status_custody_sweep_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
# The tracked tree (read-only): scripts/custody, the gate, config/custody*.{conf,
# tsv,log}, docs/custody.db, docs/workable_items.db, and the guard/evidence
# files docs/custody.db names. No network, no real tracker write.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
# One "PASS <case>" / "FAIL <case>" / "SKIP <case>" line per case, then a
# summary line. Exit 0 when no case failed, 1 otherwise.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
# Creates a mktemp sandbox under $TMPDIR and removes it on exit. Never writes to
# the tracked tree, never reassigns HOME (§11.4.287).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
# bash, python3, sqlite3 (python3 sqlite3 module), the gate, the engine.
#
# ── Cross-references ─────────────────────────────────────────────────────────
# §1.1 (mutation-paired gates), §11.4.146(D3) (Seam B custody sweep),
# §11.4.201(6)-(8) (instrument must see), §11.4.226, §11.4.273,
# docs/scripts/cm_status_custody_sweep_mutation_test.md
#
# ── Last verified ────────────────────────────────────────────────────────────
# 2027-01-01

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
GATE_REL="scripts/gates/cm_status_custody_sweep.sh"
ENGINE_REL="scripts/custody/custody_sweep.py"
# Test seam for the unit's own self-test only; default is the real tree.
ROOT="${CUSTODY_MUT_ROOT:-$ROOT}"

p=0; f=0; s=0
pass() { printf 'PASS %s\n' "$1"; p=$((p+1)); }
fail() { printf 'FAIL %s\n' "$1"; f=$((f+1)); }
skip() { printf 'SKIP %s\n' "$1"; s=$((s+1)); }
chk() { # chk <name> <expected> <actual>
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1 (expected $2, got $3)"; fi
}

[ -f "$ROOT/$GATE_REL" ]   || { echo "FAIL gate missing: $ROOT/$GATE_REL"; exit 1; }
[ -f "$ROOT/$ENGINE_REL" ] || { echo "FAIL engine missing: $ROOT/$ENGINE_REL"; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo "FAIL python3 missing"; exit 1; }

SB="$(mktemp -d "${TMPDIR:-/tmp}/cm_custody_mut.XXXXXX")" || exit 1
cleanup() { [ -n "${SB:-}" ] && [ -d "$SB" ] && rm -rf -- "${SB:?}"; }
trap cleanup EXIT

# ── Build the base sandbox: everything the gate + engine read ────────────────
BASE="$SB/base"
mkdir -p "$BASE/scripts/gates" "$BASE/scripts/lib" "$BASE/config" "$BASE/docs" || exit 1
cp -R "$ROOT/scripts/custody" "$BASE/scripts/custody" || exit 1
cp "$ROOT/$GATE_REL" "$BASE/$GATE_REL" || exit 1
[ -f "$ROOT/scripts/lib/gate_env_override.sh" ] && cp "$ROOT/scripts/lib/gate_env_override.sh" "$BASE/scripts/lib/"
cp "$ROOT/config/custody.conf" "$BASE/config/" || exit 1
for x in custody_ratchet.tsv custody_ratchet_exited.tsv custody_ratchet_adoptions.log; do
  [ -f "$ROOT/config/$x" ] && cp "$ROOT/config/$x" "$BASE/config/"
done
cp "$ROOT/docs/custody.db" "$ROOT/docs/workable_items.db" "$BASE/docs/" || exit 1
# Guard scripts and evidence files named by the custody store (read-only query).
python3 - "$ROOT" "$BASE" <<'PY' || exit 1
import sqlite3, sys, shutil, pathlib
root, base = map(pathlib.Path, sys.argv[1:3])
con = sqlite3.connect(f"file:{root/'docs/custody.db'}?mode=ro", uri=True)
paths = {r[0] for r in con.execute("select guard_path from guard_registry")}
paths |= {r[0] for r in con.execute("select evidence_path from verdicts")}
for rel in sorted(x for x in paths if x):
    src = root / rel
    if src.is_file():
        dst = base / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
PY

# run_gate <sandbox> : the REAL gate, rooted in the sandbox. Sets OUT and RC.
run_gate() {
  OUT="$(cd "$1" && bash "$1/$GATE_REL" --root "$1" --config "$1/config/custody.conf" 2>&1)"; RC=$?
}
verdict() { grep -m1 '^VERDICT:' <<<"$1" | sed 's/^VERDICT: *//'; }
counter() { grep -m1 '^CUSTODY:' <<<"$1"; }
kv() { grep -m1 '^CUSTODY:' <<<"$1" | tr ' ' '\n' | sed -n "s/^$2=//p"; }
ngrowth() { grep -c '^CUSTODY-FINDING\[RATCHET-GROWTH\]' <<<"$1"; }
blind() { [ "$1" = 2 ] || [ "$(verdict "$2")" = "BLIND" ]; }

newmut() { # newmut <name> -> copies base into $SB/<name>, echoes path
  cp -R "$BASE" "$SB/$1" && printf '%s' "$SB/$1"
}
# applied_once <name> <file-rel-in-base> <mutated-dir>: assert bytes changed.
changed() { ! cmp -s "$BASE/$2" "$1/$2"; }
# pyreplace <file> <old> <new>: replace exactly one occurrence or exit 3.
pyreplace() {
  python3 - "$1" "$2" "$3" <<'PY'
import sys
path, old, new = sys.argv[1:4]
t = open(path).read()
if t.count(old) != 1:
    sys.exit(3)
open(path, "w").write(t.replace(old, new))
PY
}

# ── Real-tree baseline (read-only) and faithful-copy control ─────────────────
REAL_OUT="$(bash "$ROOT/$GATE_REL" 2>&1)"; REAL_RC=$?
run_gate "$BASE"; CTL_OUT="$OUT"; CTL_RC=$RC
if blind "$REAL_RC" "$REAL_OUT"; then fail "baseline: real gate is BLIND (instrument failure, rc=$REAL_RC)"; fi
chk "baseline: real gate reports exactly one VERDICT line" 1 "$(grep -c '^VERDICT:' <<<"$REAL_OUT")"
chk "baseline: real gate reports exactly one CUSTODY counter line" 1 "$(grep -c '^CUSTODY:' <<<"$REAL_OUT")"
if blind "$CTL_RC" "$CTL_OUT"; then
  fail "control: unmutated sandbox is BLIND (copy unfaithful, rc=$CTL_RC)"
else
  chk "control: sandbox verdict equals real-tree verdict" "$(verdict "$REAL_OUT")" "$(verdict "$CTL_OUT")"
  chk "control: sandbox CUSTODY line equals real-tree CUSTODY line" "$(counter "$REAL_OUT")" "$(counter "$CTL_OUT")"
  chk "control: sandbox finding set equals real-tree finding set" \
      "$(grep '^CUSTODY-FINDING' <<<"$REAL_OUT" | sort | sha256sum)" \
      "$(grep '^CUSTODY-FINDING' <<<"$CTL_OUT" | sort | sha256sum)"
  run_gate "$BASE"
  chk "control: a second sandbox run is byte-identical (deterministic)" "$CTL_OUT" "$OUT"
fi
C_VERDICT="$(verdict "$CTL_OUT")"; C_INC="$(kv "$CTL_OUT" incomplete)"; C_NEW="$(kv "$CTL_OUT" new)"
C_GROWTH="$(ngrowth "$CTL_OUT")"

# ── Blind detector self-proof: engine removed -> must be BLIND, not a kill ───
M="$(newmut blind)"; rm -f -- "${M:?}/$ENGINE_REL"
run_gate "$M"
if blind "$RC" "$OUT"; then pass "blind-detect: a sandbox without the engine is classified BLIND (rc=$RC)"
else fail "blind-detect: removed engine not classified BLIND (rc=$RC verdict=$(verdict "$OUT"))"; fi

# ── D1: ratchet rows deleted -> every incomplete item is growth ──────────────
M="$(newmut d1)"
grep '^#' "$BASE/config/custody_ratchet.tsv" > "$M/config/custody_ratchet.tsv" || : > "$M/config/custody_ratchet.tsv"
if ! changed "$M" config/custody_ratchet.tsv; then fail "D1: mutation did not change the ratchet bytes"
else
  run_gate "$M"
  if blind "$RC" "$OUT"; then fail "D1: BLIND run (instrument failure, rc=$RC)"
  else
    chk "D1: ratchet emptied -> ratchet=0" 0 "$(kv "$OUT" ratchet)"
    chk "D1: ratchet emptied -> every incomplete item is growth" "$C_INC" "$(ngrowth "$OUT")"
    chk "D1: ratchet emptied -> verdict FAIL" FAIL "$(verdict "$OUT")"
  fi
fi

# ── D2: current growth ids added to the ratchet -> excused ───────────────────
if [ "${C_GROWTH:-0}" -eq 0 ]; then
  skip "D2: control has no RATCHET-GROWTH finding, so nothing to excuse (reason: backlog already ratcheted or guarded)"
else
  M="$(newmut d2)"
  grep '^CUSTODY-FINDING\[RATCHET-GROWTH\]' <<<"$CTL_OUT" | sed 's/^[^]]*\]: \([^ ]*\) .*/\1/' \
    | while IFS= read -r id; do printf '%s\tmutation-D2 fake-reason\n' "$id"; done >> "$M/config/custody_ratchet.tsv"
  if ! changed "$M" config/custody_ratchet.tsv; then fail "D2: mutation did not change the ratchet bytes"
  else
    run_gate "$M"
    if blind "$RC" "$OUT"; then fail "D2: BLIND run (instrument failure, rc=$RC)"
    else
      chk "D2: growth ids ratcheted -> new=0" 0 "$(kv "$OUT" new)"
      chk "D2: growth ids ratcheted -> no RATCHET-GROWTH finding" 0 "$(ngrowth "$OUT")"
    fi
  fi
fi

# ── C1: engine growth computation neutralised -> RATCHET-GROWTH disappears ───
if [ "${C_GROWTH:-0}" -eq 0 ]; then
  skip "C1: control has no RATCHET-GROWTH finding, so a lost finding is unobservable (reason: backlog already ratcheted or guarded)"
else
  M="$(newmut c1)"
  if ! pyreplace "$M/$ENGINE_REL" 'growth = sorted(incomplete_ids - set(ratchet))' 'growth = []'; then
    fail "C1: mutation pattern did not apply exactly once (engine source changed; update the unit)"
  elif ! changed "$M" "$ENGINE_REL"; then fail "C1: mutation did not change the engine bytes"
  else
    run_gate "$M"
    if blind "$RC" "$OUT"; then fail "C1: BLIND run (instrument failure, rc=$RC)"
    else
      chk "C1: growth neutralised -> RATCHET-GROWTH findings lost" 0 "$(ngrowth "$OUT")"
      chk "C1: growth neutralised -> new=0" 0 "$(kv "$OUT" new)"
      chk "C1: the control had growth that the mutant hid" yes "$([ "$C_NEW" -gt 0 ] && echo yes || echo no)"
    fi
  fi
fi

# ── G1: gate no longer invokes the engine -> VERDICT line lost ───────────────
M="$(newmut g1)"
if ! pyreplace "$M/$GATE_REL" 'exec python3 "$ENGINE" "${extra[@]}" "$@"' 'exit 0'; then
  fail "G1: mutation pattern did not apply exactly once (gate source changed; update the unit)"
elif ! changed "$M" "$GATE_REL"; then fail "G1: mutation did not change the gate bytes"
else
  run_gate "$M"
  chk "G1: engine not invoked -> no VERDICT line" 0 "$(grep -c '^VERDICT:' <<<"$OUT")"
  chk "G1: the control did emit a VERDICT line (so its loss is observable)" 1 "$(grep -c '^VERDICT:' <<<"$CTL_OUT")"
fi

# ── Negative control: the engine answers --help ──────────────────────────────
chk "negative-control: the custody engine responds to --help" 0 \
    "$(python3 "$ROOT/$ENGINE_REL" --help >/dev/null 2>&1; echo $?)"

# ── LIMITATION, stated rather than hidden (§11.4.6) ──────────────────────────
echo "# LIMITATION: a synthetic NEW done-claim (fresh tracker row, no chain) is not built here;"
echo "#   it needs a faithful writer of the tracker schema. D1/D2/C1 cover the ratchet's growth"
echo "#   path on the real rows instead. Owed: tracker-row synthesis through the tracker engine."

printf '\n# %s: pass=%d fail=%d skip=%d\n' "$(basename "$0")" "$p" "$f" "$s"
[ "$f" -eq 0 ] && exit 0 || exit 1
