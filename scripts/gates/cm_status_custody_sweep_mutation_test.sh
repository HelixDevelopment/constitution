#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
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
#   control       the unmutated sandbox must give the SAME exit code, verdict,
#                 CUSTODY line and finding set as the real tree, and each exit
#                 code must agree with its verdict (PASS=0, FAIL=1) (proves the
#                 copy is faithful and the run deterministic);
#   blind-detect  a sandbox with the engine removed must be classified BLIND
#                 (proves the unit can tell an instrument failure from a kill);
#   D1            ratchet rows deleted -> every incomplete item that has not
#                 permanently exited custody becomes growth, verdict FAIL, exit 1
#                 (its exit-code check is load-bearing: an engine that returns 0
#                 on FAIL only when the ratchet is empty is killed by it alone);
#   D2            current growth ids added to the ratchet -> no RATCHET-GROWTH
#                 finding and new = the exited ids that are not ratcheted. D2a leaves the
#                 widening uncommitted (the anti-widening path must report one
#                 RATCHET-WIDENED-UNCOMMITTED per id); D2b commits it in the
#                 sandbox repository (no widening finding);
#   C1            engine growth computation neutralised -> RATCHET-GROWTH lost;
#   G1            gate stops invoking the engine -> VERDICT line lost.
# A BLIND run (rc 2 / VERDICT: BLIND) of any mutant is an instrument FAILURE,
# never a kill. Each mutation is asserted to change bytes and to apply exactly
# once. The baseline verdict is NOT asserted to be PASS: it is compared with the
# real tree, so the unit is independent of the backlog state. Legitimate data
# states are handled, not failed: D1/D2/C1 SKIP with a reason when there is
# nothing for the mutation to act on (empty ratchet, zero backlog) and the
# expected counts exclude items in config/custody_ratchet_exited.tsv (reported
# EXITED-RE-ENTRY, never RATCHET-GROWTH).
#
# The sandbox is a faithful copy: a `git clone --shared --no-checkout` of the
# repository at the real tree's HEAD (so `git show HEAD:...` and commit proofs
# behave as on the real tree; a clone carries no refs/remotes/*, so every real ref
# is also fetched into refs/real/* and "some ref contains the commit" holds as on
# the real tree), overlaid with the real tree's
# WORKING-TREE files (uncommitted ratchet edits are therefore seen), including
# every evidence_closures evidence/subject file. Without git (or when ROOT is
# not a repository) the sandbox has no repository and a NOTE says so.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/gates/cm_status_custody_sweep_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
# The tracked tree (read-only): scripts/custody, the gate, config/custody*.{conf,
# tsv,log}, docs/custody.db, docs/workable_items.db, and the guard/evidence
# files docs/custody.db names. No network, no real tracker write.
# CUSTODY_MUT_ROOT (optional, self-test seam): when set, the unit runs against
# that tree instead of the repository it lives in; a visible NOTE is printed.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
# One "PASS <case>" / "FAIL <case>" / "SKIP <case>" line per case, then a
# summary line. Exit 0 when no case failed, 1 otherwise.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
# Creates a mktemp sandbox under $TMPDIR (a shared-object git clone, a few KB of
# refs) and removes it on exit. Never writes to the tracked tree, never
# reassigns HOME (§11.4.287).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
# bash, python3, sqlite3 (python3 sqlite3 module), git, the gate, the engine.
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
if [ -n "${CUSTODY_MUT_ROOT:-}" ]; then
  ROOT="$CUSTODY_MUT_ROOT"
  echo "NOTE: CUSTODY_MUT_ROOT is set; running against $ROOT, NOT the repository this unit lives in"
fi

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
# The git-environment scrub of line 2 clears every repository-locating variable (R1).
sgit() { git -c core.hooksPath=/dev/null "$@"; }
HEADSHA="$(sgit -C "$ROOT" rev-parse --verify -q 'HEAD^{commit}' 2>/dev/null)"
if [ -n "$HEADSHA" ]; then
  # A resolvable HEAD means a real repository: a clone or HEAD mismatch is an
  # instrument failure (FAIL), never a quiet SKIP of the git-dependent cases (R5).
  if ! sgit clone -q --shared --no-checkout "$ROOT" "$BASE" >/dev/null 2>&1 \
     || [ "$(sgit -C "$BASE" rev-parse HEAD 2>/dev/null)" != "$HEADSHA" ]; then
    echo "FAIL sandbox: $ROOT has HEAD $HEADSHA but the shared clone or its HEAD check failed"; exit 1
  fi
  sgit -C "$BASE" read-tree HEAD >/dev/null 2>&1 || true
  # `git clone` carries no refs/remotes/*; the engine's commit-containment test
  # (for-each-ref --contains) would then fail for a commit reachable only from a
  # remote-tracking ref. Bring EVERY real ref in under refs/real/* (R2).
  # A ref created or deleted in the source between the fetch and the count is a race, not a
  # defect: on a count mismatch the fetch and the count are retried (bounded), and the unit
  # FAILs only when a ref the sandbox lacks still exists in the source after the last try.
  SB_TRIES=0; SB_OK=0
  while [ "$SB_TRIES" -lt 3 ]; do
    SB_TRIES=$((SB_TRIES+1))
    sgit -C "$BASE" fetch -q "$ROOT" "+refs/*:refs/real/*" >/dev/null 2>&1 \
      || { echo "FAIL sandbox: could not fetch the real refs into the sandbox"; exit 1; }
    # Enumerate the source refnames ONCE per try; the count and the missing-ref listing below
    # both derive from this one list. Only a failing enumeration is an instrument failure: a
    # repository with zero refs (checked out by SHA) is valid and yields an empty list.
    REAL_REFS="$(sgit -C "$ROOT" for-each-ref --format='%(refname)')" \
      || { echo "FAIL sandbox: could not enumerate the real refs"; exit 1; }
    REAL_NREFS="$(printf '%s\n' "$REAL_REFS" | sed '/^$/d' | wc -l)"
    # An EMPTY list beside a symbolic HEAD is a silent enumeration failure, not a ref-less
    # repository. A non-empty list that lacks HEAD's target is a HEAD switched (checkout -b,
    # branch -m) after the enumeration: a race, retried like any ref created mid-run.
    _hd="$(sgit -C "$ROOT" symbolic-ref -q HEAD 2>/dev/null)" || _hd=""
    if [ -n "$_hd" ] && [ -z "$REAL_REFS" ]; then
      echo "FAIL sandbox: HEAD points at $_hd but the enumeration of the real refs is empty"; exit 1
    fi
    SB_NREFS="$(sgit -C "$BASE" for-each-ref --format=x refs/real | wc -l)"
    if [ "$REAL_NREFS" = "$SB_NREFS" ]; then SB_OK=1; break; fi
  done
  if [ "$SB_OK" != 1 ]; then
    SB_MISSING=0
    while IFS= read -r _rn; do
      [ -n "$_rn" ] || continue
      # rc 1 = the ref is gone (a race); any other status (e.g. 128) is an unreadable source, counted as missing
      sgit -C "$ROOT" show-ref --verify -q "$_rn" 2>/dev/null; [ $? -eq 1 ] || SB_MISSING=$((SB_MISSING+1))
    done < <(comm -23 <(printf '%s\n' "$REAL_REFS" | sed '/^$/d' | sort) \
                      <(sgit -C "$BASE" for-each-ref --format='%(refname)' refs/real | sed 's,^refs/real/,refs/,' | sort))
    [ "$SB_MISSING" -eq 0 ] \
      || { echo "FAIL sandbox: $SB_NREFS of $REAL_NREFS real refs present under refs/real/* ($SB_MISSING still missing after $SB_TRIES tries)"; exit 1; }
  fi
else
  [ -d "$BASE" ] && rm -rf -- "${BASE:?}"
  echo "NOTE: $ROOT is not a usable git repository; the sandbox has no git history (anti-widening and evidence-only paths are not faithful)"
fi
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
try:  # evidence-only closures: the evidence file and every declared subject file
    for ev, subj in con.execute("select evidence_path, subject_paths from evidence_closures"):
        paths.add(ev)
        paths |= {s.strip() for s in (subj or "").replace(",", "\n").splitlines()}
except sqlite3.Error:
    pass  # store predates evidence_closures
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
# changed <mutated-dir> <file-rel>: true when the mutation changed the file's bytes vs base.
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
# rc_for <verdict>: the exit code the contract ties to a verdict ("" when unknown).
rc_for() { case "$1" in PASS) echo 0;; FAIL) echo 1;; esac; }
chk "baseline: real gate exit code agrees with its verdict" "$(rc_for "$(verdict "$REAL_OUT")")" "$REAL_RC"
chk "baseline: real gate reports exactly one VERDICT line" 1 "$(grep -c '^VERDICT:' <<<"$REAL_OUT")"
chk "baseline: real gate reports exactly one CUSTODY counter line" 1 "$(grep -c '^CUSTODY:' <<<"$REAL_OUT")"
if blind "$CTL_RC" "$CTL_OUT"; then
  fail "control: unmutated sandbox is BLIND (copy unfaithful, rc=$CTL_RC)"
else
  chk "control: sandbox exit code equals real-tree exit code" "$REAL_RC" "$CTL_RC"
  chk "control: sandbox exit code agrees with its verdict" "$(rc_for "$(verdict "$CTL_OUT")")" "$CTL_RC"
  chk "control: sandbox verdict equals real-tree verdict" "$(verdict "$REAL_OUT")" "$(verdict "$CTL_OUT")"
  chk "control: sandbox CUSTODY line equals real-tree CUSTODY line" "$(counter "$REAL_OUT")" "$(counter "$CTL_OUT")"
  chk "control: sandbox finding set equals real-tree finding set" \
      "$(grep '^CUSTODY-FINDING' <<<"$REAL_OUT" | sort | sha256sum)" \
      "$(grep '^CUSTODY-FINDING' <<<"$CTL_OUT" | sort | sha256sum)"
  run_gate "$BASE"
  chk "control: a second sandbox run is byte-identical (deterministic)" "$CTL_OUT" "$OUT"
fi
C_INC="$(kv "$CTL_OUT" incomplete)"; C_NEW="$(kv "$CTL_OUT" new)"
C_GROWTH="$(ngrowth "$CTL_OUT")"
# Items that permanently exited custody: reported EXITED-RE-ENTRY (never growth,
# never excused by the ratchet) yet still counted in new=.
C_EXITED="$(grep -c '^CUSTODY-FINDING\[EXITED-RE-ENTRY\]' <<<"$CTL_OUT")"
# The engine's new= is incomplete minus the ratchet, so an exited id that is also
# ratcheted is not counted in it (R6).
C_EXITED_NEW=0
while IFS= read -r _xid; do
  [ -n "$_xid" ] || continue
  grep -q "^${_xid}[[:space:]]" "$BASE/config/custody_ratchet.tsv" 2>/dev/null || C_EXITED_NEW=$((C_EXITED_NEW+1))
done < <(grep '^CUSTODY-FINDING\[EXITED-RE-ENTRY\]' <<<"$CTL_OUT" | sed 's/^[^]]*\]: \([^ ]*\) .*/\1/')
nwiden() { grep -c '^CUSTODY-FINDING\[RATCHET-WIDENED-UNCOMMITTED\]' <<<"$1"; }

# ── Blind detector self-proof: engine removed -> must be BLIND, not a kill ───
M="$(newmut blind)"; rm -f -- "${M:?}/$ENGINE_REL"
run_gate "$M"
if blind "$RC" "$OUT"; then pass "blind-detect: a sandbox without the engine is classified BLIND (rc=$RC)"
else fail "blind-detect: removed engine not classified BLIND (rc=$RC verdict=$(verdict "$OUT"))"; fi

# ── D1: ratchet rows deleted -> every non-exited incomplete item is growth ───
M="$(newmut d1)"
D1_ROWS="$(grep -cv '^[[:space:]]*\(#\|$\)' "$BASE/config/custody_ratchet.tsv" 2>/dev/null)"
# A missing or non-numeric counter means the engine's CUSTODY line changed shape:
# an instrument failure, never "zero backlog" (R4).
case "$C_INC" in ''|*[!0-9]*) fail "D1: control CUSTODY line has no numeric incomplete= counter (got '${C_INC}')"; D1_BAD=1;; esac
case "$C_NEW" in ''|*[!0-9]*) fail "C1: control CUSTODY line has no numeric new= counter (got '${C_NEW}')"; C1_BAD=1;; esac
D1_EXPECT=$(( ${C_INC:-0} - C_EXITED ))
if [ "${D1_BAD:-0}" = 1 ]; then :
elif [ "${D1_ROWS:-0}" -eq 0 ]; then
  skip "D1: the ratchet has no data rows, so deleting them changes nothing (reason: empty ratchet)"
elif [ "$D1_EXPECT" -le 0 ]; then
  skip "D1: no non-exited incomplete item (incomplete=${C_INC:-0} exited=$C_EXITED), so no growth is expected (reason: zero backlog)"
else
  grep '^#' "$BASE/config/custody_ratchet.tsv" > "$M/config/custody_ratchet.tsv" || : > "$M/config/custody_ratchet.tsv"
  if ! changed "$M" config/custody_ratchet.tsv; then fail "D1: mutation did not change the ratchet bytes"
  else
    run_gate "$M"
    if blind "$RC" "$OUT"; then fail "D1: BLIND run (instrument failure, rc=$RC)"
    else
      chk "D1: ratchet emptied -> ratchet=0" 0 "$(kv "$OUT" ratchet)"
      chk "D1: ratchet emptied -> every non-exited incomplete item is growth" "$D1_EXPECT" "$(ngrowth "$OUT")"
      chk "D1: ratchet emptied -> verdict FAIL" FAIL "$(verdict "$OUT")"
      chk "D1: ratchet emptied -> exit code 1" 1 "$RC"
    fi
  fi
fi

# ── D2: current growth ids added to the ratchet -> excused ───────────────────
if [ "${C_GROWTH:-0}" -eq 0 ]; then
  skip "D2: control has no RATCHET-GROWTH finding, so nothing to excuse (reason: backlog already ratcheted or guarded)"
else
  d2_ids() { grep '^CUSTODY-FINDING\[RATCHET-GROWTH\]' <<<"$CTL_OUT" | sed 's/^[^]]*\]: \([^ ]*\) .*/\1/'; }
  # D2a: widened in the working tree only -> excused as growth, but the
  # anti-widening path must flag every id as uncommitted.
  M="$(newmut d2a)"
  d2_ids | while IFS= read -r id; do printf '%s\tmutation-D2 fake-reason\n' "$id"; done >> "$M/config/custody_ratchet.tsv"
  if ! changed "$M" config/custody_ratchet.tsv; then fail "D2a: mutation did not change the ratchet bytes"
  else
    run_gate "$M"
    if blind "$RC" "$OUT"; then fail "D2a: BLIND run (instrument failure, rc=$RC)"
    else
      chk "D2a: growth ids ratcheted -> no RATCHET-GROWTH finding" 0 "$(ngrowth "$OUT")"
      chk "D2a: exit code agrees with verdict" "$(rc_for "$(verdict "$OUT")")" "$RC"
      chk "D2a: growth ids ratcheted -> new equals the exited re-entries not ratcheted" "$C_EXITED_NEW" "$(kv "$OUT" new)"
      if [ -d "$M/.git" ]; then
        chk "D2a: uncommitted widening -> one RATCHET-WIDENED-UNCOMMITTED per id (plus any the control already had)" "$((C_GROWTH + $(nwiden "$CTL_OUT")))" "$(nwiden "$OUT")"
      else
        skip "D2a: no git history in the sandbox, so the anti-widening path is not exercised (reason: see NOTE above)"
      fi
    fi
  fi
  # D2b: the same widening committed in the sandbox repository -> no widening finding.
  if [ -d "$BASE/.git" ]; then
    M="$(newmut d2b)"
    d2_ids | while IFS= read -r id; do printf '%s\tmutation-D2 fake-reason\n' "$id"; done >> "$M/config/custody_ratchet.tsv"
    if sgit -C "$M" add -f config/custody_ratchet.tsv >/dev/null 2>&1 \
       && sgit -C "$M" -c commit.gpgsign=false -c user.name=mut -c user.email=mut@example.invalid commit -q -m "mutation D2b: ratchet widened" >/dev/null 2>&1; then
      run_gate "$M"
      if blind "$RC" "$OUT"; then fail "D2b: BLIND run (instrument failure, rc=$RC)"
      else
        chk "D2b: committed widening -> no RATCHET-GROWTH finding" 0 "$(ngrowth "$OUT")"
        chk "D2b: exit code agrees with verdict" "$(rc_for "$(verdict "$OUT")")" "$RC"
        chk "D2b: committed widening -> no RATCHET-WIDENED-UNCOMMITTED finding" 0 "$(nwiden "$OUT")"
      fi
    else
      fail "D2b: could not commit the widening in the sandbox repository"
    fi
  else
    skip "D2b: no git history in the sandbox (reason: see NOTE above)"
  fi
fi

# ── C1: engine growth computation neutralised -> RATCHET-GROWTH disappears ───
if [ "${C1_BAD:-0}" = 1 ]; then :
elif [ "${C_GROWTH:-0}" -eq 0 ]; then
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
      chk "C1: exit code agrees with verdict" "$(rc_for "$(verdict "$OUT")")" "$RC"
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
echo "#   path on the real rows, D2a/D2b the anti-widening path (uncommitted vs committed) when"
echo "#   the sandbox has git history. The evidence-only closure path is carried faithfully"
echo "#   (files + history) but no mutant targets it; owed: an evidence-only mutant."

printf '\n# %s: pass=%d fail=%d skip=%d\n' "$(basename "$0")" "$p" "$f" "$s"
[ "$f" -eq 0 ] && exit 0 || exit 1
