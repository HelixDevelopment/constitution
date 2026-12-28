#!/usr/bin/env bash
# tests/context/test_carrier_generate_interrupt.sh — interrupt, full-disk and editor-race fuzz of carrier_generate.py.
#
# Purpose : prove that the full text of every carrier survives a SIGKILL, SIGTERM, SIGINT or SIGHUP delivered
#           right after EVERY counted file operation (replace, rename, unlink, symlink, mkdir, rmdir, link, creating
#           open, renameat2; fsync, fchmod and chmod are not counted, and writes inside a large file are only hit
#           where a MIDWRITE scenario says so, with a stride) of a write, of a recovery and of --abandon-journal (and in the
#           middle of large writes), that the next ordinary run restores the original bytes, links and declaration,
#           that a full disk loses nothing, and that an editor appending to a carrier while the tool runs never
#           loses the edit. Every case runs in a throwaway copy (cp -a, no hardlinks) of a scratch tree.
# Usage   : bash tests/context/test_carrier_generate_interrupt.sh
#           env CG=<tool>  CGI_STRIDE=N (test every Nth point of the signal runs other than SIGKILL; default 2)
#               CGI_KSTRIDE=N (the same for the SIGKILL runs; default 1 = every point)
#               CGI_ONLY=REGEX (run only the scenarios whose name matches)
# Exit    : 0 all points pass | 1 a point failed | 2 setup failed
# Side-effects: scratch trees under ${TMPDIR:-/tmp}, removed on exit. Never touches the checkout or $HOME.
# Deps    : bash, python3, cp, cmp, sha256sum, git.
# Cross-refs: tests/context/carrier_fuzz_runner.py, tests/context/test_carrier_generate.sh, docs/scripts/carrier_generate.md.
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAL="$(cd "$HERE/../.." && pwd)"
CG="${CG:-$REAL/scripts/context/carrier_generate.py}"
RUNNER="$HERE/carrier_fuzz_runner.py"
STRIDE="${CGI_STRIDE:-2}"
KSTRIDE="${CGI_KSTRIDE:-1}"
S="$(mktemp -d "${TMPDIR:-/tmp}/cgfuzz.XXXXXX")" || { echo "mktemp failed"; exit 2; }
trap 'rm -rf "${S:?}"' EXIT
pass=0; fail=0
ok()  { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
FULLREF="$S/fullref"; mkdir -p "$FULLREF" || exit 2
for n in CLAUDE AGENTS GEMINI QWEN; do
  if grep -q '^> Generated thin carrier' "$REAL/$n.md"; then cp -L "$REAL/carriers/full/$n.full.md" "$FULLREF/$n.md" || exit 2
  else cp -L "$REAL/$n.md" "$FULLREF/$n.md" || exit 2; fi
done
mk() {
  local d="$1"; mkdir -p "$d"
  ( cd "$REAL" && cp -a Constitution.md progressive carriers config "$d"/ ) || return 1
  for n in CLAUDE AGENTS GEMINI QWEN; do
    cp "$FULLREF/$n.md" "$d/$n.md" && rm -f "$d/carriers/full/$n.full.md" && ln -s "../../$n.md" "$d/carriers/full/$n.full.md" || return 1
  done
  sed -i -E 's/^(CLAUDE|AGENTS|GEMINI|QWEN)\.md\t(core|cards)\t/\1.md\tfull\t/' "$d/config/carrier_forms.tsv"
  mkdir -p "$d/scripts/context" "$d/scripts/gates/lib"
  cp -a "$REAL/scripts/context/build_layers.py" "$REAL/scripts/context/context_mode.sh" "$d/scripts/context/"
  cp -a "$REAL/scripts/gates/lib/carrier_body.sh" "$d/scripts/gates/lib/"
  cp -a "$REAL/scripts/anchors" "$d/scripts/anchors"
  ( cd "$d" && git init -q . )
}
snap() { ( cd "$1" && sha256sum CLAUDE.md AGENTS.md GEMINI.md QWEN.md config/carrier_forms.tsv; for n in CLAUDE AGENTS GEMINI QWEN; do printf '%s %s\n' "$n" "$(readlink carriers/full/$n.full.md || echo FILE)"; done ); }
tool() { python3 -I "$CG" --skip-layer-check --root "$@"; }
alive() { # alive DIR [EXTRA_DIR...] : the original full text of every carrier is in its root, its real full-text
          # file, or (extra dirs) in a *.fulltext copy there
  python3 -I - "$1" "$FULLREF" "${@:2}" <<'PY'
import glob, hashlib, os, sys
t, r = sys.argv[1:3]; extra = sys.argv[3:]
def h(p): return hashlib.sha256(open(p, "rb").read()).hexdigest()
for n in ("CLAUDE", "AGENTS", "GEMINI", "QWEN"):
    want = h(r + "/%s.md" % n); rp = t + "/%s.md" % n; fp = t + "/carriers/full/%s.full.md" % n
    ok = os.path.isfile(rp) and not os.path.islink(rp) and h(rp) == want
    ok = ok or (os.path.isfile(fp) and not os.path.islink(fp) and h(fp) == want)
    for d in extra:
        for c in glob.glob(d + "/**/%s.md.fulltext" % n, recursive=True):
            ok = ok or h(c) == want
    if not ok: sys.exit(1)
PY
}
no_temps() { [ -z "$(find "$1" -name '.*.cg-*' 2>/dev/null)" ]; }

# master trees: M_full (form full) and M_cards (after an ordinary write to cards)
mk "$S/M_full" || exit 2
cp -a "$S/M_full" "$S/M_cards" && tool "$S/M_cards" --form cards --carrier all --write >/dev/null 2>&1 || { echo "setup failed: cannot flip the cards master"; exit 2; }
cp -a "$S/M_full" "$S/M_core" && tool "$S/M_core" --form core --carrier all --write >/dev/null 2>&1 || { echo "setup failed: cannot flip the core master"; exit 2; }
bash "$S/M_full/scripts/gates/lib/carrier_body.sh" --check "$S/M_full" >/dev/null 2>&1 || { echo "setup failed: carrier_body --check fails on the master tree"; exit 2; }
snap "$S/M_full" > "$S/M_full.snap"; snap "$S/M_cards" > "$S/M_cards.snap"; snap "$S/M_core" > "$S/M_core.snap"
W="$S/w"
fresh() { rm -rf "${W:?}"; cp -a "$S/$1" "$W"; }

runfuzz() { # runfuzz KILL_AT SIGNAL MIDWRITE ARGS... (in $W)
  local k="$1" sg="$2" mid="$3"; shift 3
  FUZZ_KILL_AT="$k" FUZZ_SIGNAL="$sg" FUZZ_MIDWRITE="$mid" python3 -I "$RUNNER" "$CG" --skip-layer-check --root "$W" "$@" >/dev/null 2>&1
}
count_ops() { # count_ops MIDWRITE ARGS... : the number of counted operations of one run in $W
  local mid="$1"; shift; rm -f "$S/count"
  FUZZ_MIDWRITE="$mid" FUZZ_COUNT_FILE="$S/count" python3 -I "$RUNNER" "$CG" --skip-layer-check --root "$W" "$@" >/dev/null 2>&1
  cat "$S/count" 2>/dev/null || echo 0
}
want() { [ -z "${CGI_ONLY:-}" ] || [[ "$1" =~ $CGI_ONLY ]]; }

# scenario NAME MASTER SIGNAL STRIDE MIDWRITE KILL_ARGS... : kill the run `KILL_ARGS` after each operation, check the
# full text, then restore with an ordinary `--form <master form> --write`.
scenario() {
  local name="$1" master="$2" sg="$3" stride="$4" mid="$5"; shift 5
  want "$name" || return 0
  local form=full; [ "$master" = M_cards ] && form=cards; [ "$master" = M_core ] && form=core
  fresh "$master"; local n; n="$(count_ops "$mid" "$@")"
  [ "$n" -gt 0 ] || { bad "$name: no operations counted"; return; }
  local k pts=0 bads=0
  for k in $(seq 1 "$stride" "$n"); do
    fresh "$master"; runfuzz "$k" "$sg" "$mid" "$@"
    pts=$((pts+1))
    if ! alive "$W"; then bad "$name point $k/$n SIG$sg: the full text of a carrier is not on disk outside the journal"; bads=$((bads+1)); continue; fi
    tool "$W" --form "$form" --carrier all --write >/dev/null 2>"$S/rec.err"; local rc=$?
    snap "$W" > "$S/after.snap"
    if [ "$rc" -ne 0 ] || ! cmp -s "$S/after.snap" "$S/$master.snap" || ! no_temps "$W" || [ -e "$W/.git/helix-carrier-journal" ]; then
      bad "$name point $k/$n SIG$sg: the next --form $form --write (rc $rc) did not restore the original state"; bads=$((bads+1))
    else ok; fi
  done
  echo "scenario $name: $pts points, $bads bad (signal $sg, stride $stride, of $n operations)"
}

# recovery scenario: first kill the write after 2 root carriers (a journal remains), then kill the RECOVERY at each point
rscenario() { # rscenario NAME MASTER SIGNAL STRIDE MIDWRITE WRITE_ARGS... (recovery = the same command, no hooks)
  local name="$1" master="$2" sg="$3" stride="$4" mid="$5"; shift 5
  want "$name" || return 0
  local form=full; [ "$master" = M_cards ] && form=cards
  local tgt=core; [ "$master" = M_cards ] && tgt=full
  fresh "$master"; HELIX_CARRIER_GENERATE_KILL_AFTER=2 tool "$W" --form "$tgt" --carrier all --write >/dev/null 2>&1
  [ -f "$W/.git/helix-carrier-journal/journal.json" ] || { bad "$name: setup left no journal"; return; }
  cp -a "$W" "$S/killed"
  local n; n="$(count_ops "$mid" --form "$form" --carrier all --write)"
  local k pts=0 bads=0
  for k in $(seq 1 "$stride" "$n"); do
    rm -rf "${W:?}"; cp -a "$S/killed" "$W"; runfuzz "$k" "$sg" "$mid" --form "$form" --carrier all --write
    pts=$((pts+1))
    if ! alive "$W"; then bad "$name point $k/$n SIG$sg: the full text is not on disk after an interrupted recovery"; bads=$((bads+1)); continue; fi
    tool "$W" --form "$form" --carrier all --write >/dev/null 2>"$S/rec.err"; local rc=$?
    snap "$W" > "$S/after.snap"
    if [ "$rc" -ne 0 ] || ! cmp -s "$S/after.snap" "$S/$master.snap" || ! no_temps "$W" || [ -e "$W/.git/helix-carrier-journal" ]; then
      bad "$name point $k/$n SIG$sg: the run after an interrupted recovery (rc $rc) did not restore the original state"; bads=$((bads+1))
    else ok; fi
  done
  echo "scenario $name: $pts points, $bads bad (recovery interrupted by SIG$sg, stride $stride, of $n operations)"
}

# abandon scenario: kill --abandon-journal at each point; the full text is on disk, in the journal or in the abandoned copy
ascenario() {
  local name="ABANDON-$2-$1"; local master="$2" sg="$1"
  want "$name" || return 0
  local tgt=core; [ "$master" = M_cards ] && tgt=full
  fresh "$master"; HELIX_CARRIER_GENERATE_KILL_AFTER=2 tool "$W" --form "$tgt" --carrier all --write >/dev/null 2>&1
  cp -a "$W" "$S/killed"
  rm -rf "${W:?}"; cp -a "$S/killed" "$W"; rm -f "$S/count"
  FUZZ_COUNT_FILE="$S/count" python3 -I "$RUNNER" "$CG" --root "$W" --abandon-journal >/dev/null 2>&1
  local n; n="$(cat "$S/count" 2>/dev/null || echo 0)"
  [ "$n" -gt 0 ] || { bad "$name: no operations counted (a vacuous scenario is a failure)"; return; }
  rm -rf "${W:?}"; cp -a "$S/killed" "$W"
  local k pts=0 bads=0
  for k in $(seq 1 "$n"); do
    rm -rf "${W:?}"; cp -a "$S/killed" "$W"
    FUZZ_KILL_AT="$k" FUZZ_SIGNAL="$sg" python3 -I "$RUNNER" "$CG" --root "$W" --abandon-journal >/dev/null 2>&1
    pts=$((pts+1))
    if alive "$W" "$W/.git/helix-carrier-journal" "$W/.git/helix-carrier-backups"; then ok; else
      bad "$name point $k/$n: a full text is nowhere (tree, journal, abandoned copy)"; bads=$((bads+1)); fi
  done
  echo "scenario $name: $pts points, $bads bad (of $n operations)"
}

# ---- signals right after every operation, both directions, and in the middle of writes ----
scenario "KILL-full-to-cards"  M_full  KILL "$KSTRIDE" 0 --form cards --carrier all --write
scenario "KILL-cards-to-full"  M_cards KILL "$KSTRIDE" 0 --form full  --carrier all --write
scenario "KILL-midwrite-full-to-cards" M_full KILL "$((KSTRIDE*2))" 1 --form cards --carrier all --write
scenario "TERM-full-to-cards"  M_full  TERM "$STRIDE" 0 --form cards --carrier all --write
scenario "INT-cards-to-full"   M_cards INT  "$STRIDE" 0 --form full  --carrier all --write
scenario "HUP-full-to-core"    M_full  HUP  "$STRIDE" 0 --form core  --carrier all --write
rscenario "KILL-recovery-of-full-to-cards" M_full  KILL "$KSTRIDE" 0
rscenario "KILL-recovery-of-cards-to-full" M_cards KILL "$KSTRIDE" 0
rscenario "TERM-recovery-of-full-to-cards" M_full  TERM "$STRIDE" 0
rscenario "INT-recovery-of-cards-to-full"  M_cards INT  "$STRIDE" 0
rscenario "HUP-recovery-midwrite" M_full HUP 3 1
ascenario KILL M_full
ascenario TERM M_cards

# ---- core master (the other thin form), and the whole write again through the plain os.replace fallback ----
scenario "KILL-core-to-cards"  M_core  KILL "$KSTRIDE" 0 --form cards --carrier all --write
scenario "TERM-core-to-full"   M_core  TERM "$STRIDE" 0 --form full --carrier all --write
export HELIX_CARRIER_GENERATE_NO_EXCHANGE=1
scenario "NOEXCH-KILL-full-to-cards"  M_full  KILL "$KSTRIDE" 0 --form cards --carrier all --write
scenario "NOEXCH-TERM-cards-to-full"  M_cards TERM "$STRIDE" 0 --form full --carrier all --write
scenario "NOEXCH-INT-core-to-cards"   M_core  INT  "$STRIDE" 0 --form cards --carrier all --write
unset HELIX_CARRIER_GENERATE_NO_EXCHANGE

# ---- an editor saves a carrier right after operation K and the tool is then stopped by a signal at the same
# point: the edit must still be on disk somewhere afterwards (in the tree, a backup, a leftover or the journal) ----
if want "EDITSIG"; then
  for sg in KILL TERM INT HUP; do
    for who in QWEN.md CLAUDE.md; do
      fresh M_full; n="$(count_ops 0 --form cards --carrier all --write)"; pts=0; bads=0
      for k in $(seq 1 "$STRIDE" "$n"); do
        fresh M_full
        FUZZ_EDIT_AT="$k" FUZZ_EDIT_FILE="$W/$who" FUZZ_KILL_AT="$k" FUZZ_SIGNAL="$sg" python3 -I "$RUNNER" "$CG" --skip-layer-check --root "$W" --form cards --carrier all --write >/dev/null 2>&1
        tool "$W" --form cards --carrier all --write >/dev/null 2>&1
        pts=$((pts+1))
        if grep -rIlq 'FUZZ-EDIT-MARKER' "$W" 2>/dev/null; then ok; else
          bad "EDITSIG SIG$sg $who point $k/$n: the edit made right after that operation is nowhere on disk"; bads=$((bads+1)); fi
      done
      echo "scenario EDITSIG-$sg-$who: $pts points, $bads bad (of $n operations)"
    done
  done
fi

# ---- a full disk that stays full (also during the rollback) loses nothing, the next run restores everything ----
if want "ENOSPC"; then
  for master in M_full M_cards; do
    form=full; tgt=cards; [ "$master" = M_cards ] && { form=cards; tgt=full; }
    for b in 0 500 20000 150000 400000 900000 1500000 2500000 4000000 6000000; do
      fresh "$master"
      FUZZ_ENOSPC_BYTES="$b" python3 -I "$RUNNER" "$CG" --skip-layer-check --root "$W" --form "$tgt" --carrier all --write >/dev/null 2>&1
      if ! alive "$W"; then bad "ENOSPC $master budget $b: the full text is not on disk"; continue; fi
      tool "$W" --form "$form" --carrier all --write >/dev/null 2>&1; rc=$?; snap "$W" > "$S/after.snap"
      if [ "$rc" -eq 0 ] && cmp -s "$S/after.snap" "$S/$master.snap" && no_temps "$W"; then ok; else bad "ENOSPC $master budget $b: the next run (rc $rc) did not restore the original state"; fi
    done
  done
  echo "scenario ENOSPC: done"
fi

# ---- an editor appending to a carrier at a random moment while the tool runs: the edit is never lost ----
if want "RACE"; then
  for d in 0.02 0.05 0.08 0.12 0.16 0.2 0.25 0.3 0.4 0.55 0.7 0.9 1.2 1.6; do
    for who in QWEN.md CLAUDE.md; do
      fresh M_full
      python3 -I "$CG" --skip-layer-check --root "$W" --form cards --carrier all --write >/dev/null 2>"$S/race.err" &
      pid=$!
      ( sleep "$d"; printf '\nRACE-EDIT-%s\n' "$d" >> "$W/$who" ) &
      ed=$!
      wait "$pid"; rc=$?; wait "$ed"
      base="${who%.md}"
      if grep -q "RACE-EDIT-$d" "$W/$who" 2>/dev/null || grep -q "RACE-EDIT-$d" "$W/carriers/full/$base.full.md" 2>/dev/null; then ok
      else bad "RACE delay $d $who: the edit is in neither the carrier nor its full-text file (writer rc $rc)"; fi
    done
  done
  echo "scenario RACE: done"
fi
echo "RESULT: $pass points passed, $fail failed"
[ "$fail" -eq 0 ]
