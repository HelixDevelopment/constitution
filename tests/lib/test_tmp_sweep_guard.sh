#!/usr/bin/env bash
# tests/lib/test_tmp_sweep_guard.sh — standing guard for the temp-dir containment of the tests/jev chaos sweeps
# (TMP-LEAK-02; F6 of the independent review 2026-12-03). The heavy sweeps (test_s4_round7..14, the round-12 mc
# variant, fixtures/sweep_s4_round14.sh) take many minutes and are NOT run here. They stay leak-free only
# because of three small pieces of code that a later edit could silently drop; this guard pins them cheaply:
#   S1  every gated() helper creates "$d/tmp" and exports TMPDIR="$d/tmp" (created BEFORE the export) for the
#       SIGKILL-able child
#   S2  round14's SIGKILLed starter A runs under TMPDIR="$T/tmpA", and "$T/tmpA" is created BEFORE that line
#   S3  every directory-creating mktemp CALL (`-d`, `--directory`, clustered short flags) is assigned to a variable
#       and that variable is registered in _JEV_FIXTURE_DIRS on the same line: one registration per call
# S1..S3 are STRUCTURAL (round-2 review T1): comments are stripped by a quote-aware scan before matching, so a
# commented-out `mkdir`, a commented-out registration, a second unregistered call on the same line, or a call
# spelled `--directory` can no longer satisfy them; function bodies are parsed, not grepped as one text blob.
# plus a RUNTIME case per gated() (the real function text is extracted from each file and executed): a child
# started through it and SIGKILLed leaves NOTHING outside the per-case dir, and its mktemp landed INSIDE it.
# Honest scope: S2/S3 stay static analyses (they read the sweep source, they do not run the sweeps); a bare file
# `mktemp` (no -d) is not covered; sweeps y/zd and rounds 7..13 remain un-run since the fix. The S1/S3 tests judge the
# SHAPE a line hands the child, never its spelling (round 4, T1): quoting is not behaviour, so `export TMPDIR="$d/tmp"`,
# `export TMPDIR=$d/tmp` and `export TMPDIR="$d"/tmp` are one shape, while `$d/tmpX` / `$d/tmp/extra` stay bad. A
# registered variable that is later assigned anything other than a mktemp dir is flagged (the registered directory is
# then unreachable for removal). Beyond that one reassignment rule S3 does not follow values: a dir moved through a
# second variable, an array element, or a function call is out of the analysis' reach and is the runtime leg's job.
# N5 (round-2 review): the runtime stub must never outlive its case. Round 4 (guard blindness, RM-A / T-g):
#   * IDENTITY, not text: the stub REGISTERS itself ("<pid> <start-time>" from /proc/<pid>/stat) in a registry
#     under this run's sandbox; "alive" = kill -0 AND the start time still equals the recorded one (a recycled pid
#     does not match). The scan therefore works whatever the interpreter is called (argv0 `bash`, `/bin/bash`, a
#     renamed copy). A second, independent leg scans /proc cmdlines for a place_stub.sh under this sandbox WITHOUT
#     requiring argv0 `bash`, so a stub that forgot to register is still seen (and reported).
#   * SELF-LIMITING: SIGKILL of the guard itself cannot run any trap, so the stub carries an ABSOLUTE deadline baked
#     into its own text at write time (TMP_SWEEP_GUARD_STUB_TTL seconds, default 60, re-baked per case) and exits on
#     its own. A case below SIGKILLs the guard mid-case and asserts that no stub remains after the deadline.
#   * it is killed on every exit path of the case (trap) AND after each case from the outer shell, an EXIT trap
#     sweeps for any stub under this run's sandbox, and the suite asserts at the end that none survived - including
#     after a deliberately failing case (broken copy of one sweep file) whose output must also contain NO
#     "FAIL N5" line (a case that only passed because the safety net reaped its leak is not a pass).
#   usage: test_tmp_sweep_guard.sh [TREE]        TREE = repository root to inspect (default: this repo)
# Env: TMP_SWEEP_GUARD_NO_MUTATION=1   skip the in-file paired mutations (set for the recursive children)
#      TMP_SWEEP_GUARD_FORCE_MUTATION=1  run the mutations although TREE is not this repo (never inherited by children)
#      TMP_SWEEP_GUARD_STATIC_ONLY=1   skip the runtime cases (children of static mutations)
#      TMP_SWEEP_GUARD_RT_ONLY=<tree-relative path>   run the runtime case for that one sweep file only (mutation children)
#      TMP_SWEEP_GUARD_START_TRIES=N   how many 0.1s polls wait for the stub to announce itself (default 100)
#      TMP_SWEEP_GUARD_STUB_TTL=N      the stub's baked self-termination deadline in seconds (default 60)
#      TMP_SWEEP_GUARD_HOLD=N          test seam: keep the control-needle stub alive N seconds before reaping it
#                                      (used only by the SIGKILL-of-the-guard case, which needs a deterministic window)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_HERE="$(cd "$HERE/../.." && pwd)"
TREE="${1:-$REPO_HERE}"
. "$REPO_HERE/scripts/lib/safe_rm.sh"
. "$REPO_HERE/scripts/lib/tmp_run_dir.sh"
tmp_run_dir_init sweep-guard || { echo "FATAL: cannot create run dir" >&2; exit 2; }
SB="${TMP_RUN_DIR:?}"
PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); echo "PASS $1"; }
no() { FAIL=$((FAIL+1)); echo "FAIL $1"; }

# ---- stub process hygiene (N5) -----------------------------------------------------------------------
# proc_start <pid>: the process start time (field 22 of /proc/<pid>/stat; the comm field may contain spaces, so cut after ")")
proc_start() { local s; s="$(cat "/proc/$1/stat" 2>/dev/null)" || return 1; s="${s##*) }"; set -- $s; printf '%s' "${20:-}"; }
# reg_alive: pids registered by a stub of THIS run (or of a nested child guard run) that are alive with the recorded start time
reg_alive() {
  local f pid st cur
  for f in "$SB"/stubreg/* "$SB"/*/stubreg/*; do
    [ -f "$f" ] || continue
    read -r pid st < "$f" 2>/dev/null || continue
    case "$pid" in ''|*[!0-9]*) continue;; esac
    [ "$pid" -gt 1 ] || continue
    kill -0 "$pid" 2>/dev/null || continue
    cur="$(proc_start "$pid")" || continue
    [ -n "$st" ] && [ "$cur" = "$st" ] && printf '%s\n' "$pid"
  done
}
# cmd_scan: second leg - a place_stub.sh beneath this sandbox, whatever argv0 is (one grep over every cmdline: a fork per pid is
# far too slow on a loaded host; hits are re-verified). The "$SB/" part excludes carriers that merely mention the file name.
cmd_scan() {
  local p c
  for p in $(grep -alF -- "place_stub.sh" /proc/[0-9]*/cmdline 2>/dev/null | sed -E 's#^/proc/([0-9]+)/cmdline$#\1#'); do
    [ "$p" -gt 1 ] 2>/dev/null || continue
    c="$({ tr '\0' ' ' <"/proc/$p/cmdline"; } 2>/dev/null)" || continue
    case "$c" in *"$SB/"*place_stub.sh*) printf '%s\n' "$p";; esac
  done
}
# stub_pids: every stub of this sandbox seen by identity (registry) OR by cmdline - sorted, unique
stub_pids() { { reg_alive; cmd_scan; } | sort -un; }
# reap_stub <pid>: kill it ONLY if it is a stub of this sandbox (pid > 1, found by stub_pids), then wait until gone
reap_stub() {
  local pid="${1:-}"
  case "$pid" in ''|*[!0-9]*) return 0;; esac
  [ "$pid" -gt 1 ] || return 0
  stub_pids | grep -qx "$pid" || return 0
  kill -KILL "$pid" 2>/dev/null
  wait "$pid" 2>/dev/null
  for _i in $(seq 1 50); do kill -0 "$pid" 2>/dev/null || return 0; sleep 0.1; done
  return 1
}
reap_all_stubs() { local p; for p in $(stub_pids); do reap_stub "$p"; done; }
# write_stub: (re)writes the stub with a FRESH absolute deadline baked into its text (SIGKILL-of-the-guard defence)
write_stub() {
  local end
  end=$(( $(printf '%(%s)T' -1) + ${TMP_SWEEP_GUARD_STUB_TTL:-60} ))
  {
    echo '#!/usr/bin/env bash'
    echo "END=$end"
    cat <<'STUB'
# stands in for jev-place: registers itself, allocates one temp dir, announces itself, then idles until SIGKILLed
# (its EXIT trap cannot run) or until its absolute deadline END (epoch seconds, baked at write time) - so even a
# SIGKILLed guard cannot leave it running forever.
if [ -n "${STUB_REGDIR:-}" ]; then
  st="$(cat /proc/$$/stat)"; rest="${st##*) }"; set -- $rest
  mkdir -p "$STUB_REGDIR"; printf '%s %s\n' "$$" "${20}" > "$STUB_REGDIR/$$"
fi
[ -z "${STUB_PIDFILE:-}" ] || echo $$ > "$STUB_PIDFILE"
d="$(mktemp -d)"; : > "$d/mine"; : > "$FLOCK_GATE_DIR/started"
while :; do printf -v now '%(%s)T' -1; [ "$now" -lt "$END" ] || exit 0; sleep 0.1; done
STUB
  } > "$SB/place_stub.sh"
  chmod +x "$SB/place_stub.sh"
}
# the caller's EXIT trap: stop every stub, then the run dir (tmp_run_dir runs this trap on INT/TERM/HUP too)
trap 'reap_all_stubs; tmp_run_dir_cleanup' EXIT

shopt -s nullglob
FILES=("$TREE"/tests/jev/test_s4_round*.sh "$TREE"/tests/jev/fixtures/sweep_s4_round*.sh)
shopt -u nullglob
rel() { printf '%s' "${1#"$TREE"/}"; }

# gated_body <file>: the text of the top-level gated() function
gated_body() { awk '/^gated\(\)/{p=1} p{print} p&&/^}/{exit}' "$1"; }

# ---- structural analysis (python; comments stripped by a quote-aware scan) --------------------------------------
PYS='
import re, sys
mode, path = sys.argv[1], sys.argv[2]
lines = open(path, encoding="utf-8", errors="replace").read().split("\n")

def code_of(line):
    """the line without its trailing # comment (a # is a comment only when unquoted and at a word start)"""
    q = None; out = []; i = 0
    while i < len(line):
        c = line[i]
        if q is None:
            if c == "\\":
                out.append(line[i:i+2]); i += 2; continue
            if c in "\x27\"":
                q = c
            elif c == "#" and (i == 0 or line[i-1] in " \t;&|("):
                break
        else:
            if c == "\\" and q == "\"":
                out.append(line[i:i+2]); i += 2; continue
            if c == q:
                q = None
        out.append(c); i += 1
    # behaviour-equivalent spellings are normalised: ${name} -> $name (T-d)
    return re.sub(r"\$\{(\w+)\}", r"$\1", "".join(out).rstrip())

DIRFLAG = re.compile(r"(?:^|\s)(?:--directory\b|-[A-Za-z]*d[A-Za-z]*(?=\s|$|\)))")

# T1 (round 4): the analysis judges a SHAPE, not a spelling. Quoting is not behaviour: `TMPDIR="$d/tmp"`,
# `TMPDIR=$d/tmp` and `TMPDIR="$d"/tmp` all hand the child the same value, so detection runs on the line with its
# double quotes removed (${x} was already normalised to $x by code_of). A VALUE test still needs the delimiter, so
# every pattern below ends with a lookahead: `$d/tmpX` and `$d/tmp/extra` stay bad.
def flat(s):
    return s.replace("\"", "")

END = r"(?=[\s;)|&]|$)"

if mode == "mktemp":
    n = 0; bad = []; seen_reg = set()
    for no, raw in enumerate(lines, 1):
        fc = flat(code_of(raw))
        calls = [m.group(1) for m in re.finditer(r"(?<![\w/-])mktemp\b([^)|;&]*)", fc)]
        dcalls = [a for a in calls if DIRFLAG.search(a)]
        assigned = [m.group(1) for m in re.finditer(r"\b([A-Za-z_]\w*)=\$\(\s*mktemp\b([^)]*)\)", fc) if DIRFLAG.search(m.group(2))]
        regs = re.findall(r"_JEV_FIXTURE_DIRS\+=\(\s*\$([A-Za-z_]\w*)\s*\)", fc)
        # T1 (round 4) - the leaking edit that used to pass: a variable that is registered in _JEV_FIXTURE_DIRS and
        # then assigned something that is NOT a mktemp dir leaves the directory it was registered for unremovable.
        for m in re.finditer(r"(?<![\w.$/+:-])([A-Za-z_]\w*)=(?!\$\(\s*mktemp\b)", fc):
            v = m.group(1)
            if v in seen_reg or v in regs:
                bad.append("line %d: %s is registered in _JEV_FIXTURE_DIRS but later assigned a value that is not a mktemp dir (the registered directory is leaked): %s" % (no, v, raw.strip()[:110]))
        seen_reg.update(regs)
        if not dcalls:
            continue
        n += len(dcalls)
        # per CALL, not per variable (T-e): a second `V=$(mktemp -d)` on the same variable needs its own registration
        if len(dcalls) != len(assigned) or any(regs.count(v) < assigned.count(v) for v in set(assigned)):
            bad.append("line %d: %d dir-mktemp call(s), %d assigned, registered=%s: %s" % (no, len(dcalls), len(assigned), sorted(set(regs)), raw.strip()[:120]))
    print("N=%d" % n)
    for b in bad:
        print("BAD " + b)
elif mode == "gated":
    start = next((i for i, l in enumerate(lines) if l.startswith("gated()")), None)
    if start is None:
        print("NO gated() not found"); sys.exit(0)
    end = next((i for i in range(start, len(lines)) if lines[i].startswith("}")), len(lines) - 1)
    codes = [(i + 1, flat(code_of(lines[i]))) for i in range(start, end + 1)]
    mk = [no for no, c in codes if re.search(r"\bmkdir\s+-p\b[^;]*\$d/tmp" + END, c)]
    # TMPDIR set to $d/tmp by ANY spelling that reaches the child: `export TMPDIR=..`, `TMPDIR=..; export TMPDIR`, `env TMPDIR=..` (T-d)
    ex = [no for no, c in codes if re.search(r"\bTMPDIR=\$d/tmp" + END, c)]
    if not mk: print("NO no executable `mkdir -p ... \"$d/tmp\"` in gated()")
    elif not ex: print("NO no executable `TMPDIR=\"$d/tmp\"` (export / env / assignment) in gated()")
    elif min(mk) > min(ex): print("NO \"$d/tmp\" is created (line %d) AFTER the export (line %d)" % (min(mk), min(ex)))
    else: print("OK")
elif mode == "starterA":
    codes = [(i + 1, flat(code_of(l))) for i, l in enumerate(lines)]
    mk = [no for no, c in codes if re.search(r"^\s*mkdir\s+-p\s+(?:--\s+)?(?:[^\s;]+\s+)*\$T/tmpA" + END, c)]
    st = [no for no, c in codes if re.search(r"^\(\s*export\b[^;]*\bTMPDIR=\$T/tmpA[^;]*;\s*exec\s+\$PLACE\s+acquire\s+sA\b", c)]
    if not mk: print("NO no executable `mkdir -p \"$T/tmpA\"`")
    elif not st: print("NO starter A no longer runs under TMPDIR=\"$T/tmpA\"")
    elif min(mk) > min(st): print("NO \"$T/tmpA\" is created (line %d) AFTER starter A starts (line %d)" % (min(mk), min(st)))
    else: print("OK")
'
struct() { python3 -I -c "$PYS" "$1" "$2"; }

# ---- control needles: the instrument must see what it is supposed to guard ----------------------------------------
NG=0; for f in "${FILES[@]}"; do [ -n "$(gated_body "$f")" ] && NG=$((NG+1)); done
[ "${#FILES[@]}" -ge 10 ] && ok "control needle: ${#FILES[@]} sweep files found (>=10)" || no "control needle: only ${#FILES[@]} sweep files found (want >=10)"
[ "$NG" -ge 10 ] && ok "control needle: $NG gated() definitions extracted (>=10)" || no "control needle: only $NG gated() bodies extracted (want >=10)"
# the structural scanner itself must see a registered call, an unregistered one, and a comment-only one (golden fixtures)
GF="$(mktemp "$SB/golden.XXXXXX")"
cat > "$GF" <<'GOLD'
A="$(mktemp -d)"; _JEV_FIXTURE_DIRS+=("$A")   # good
B="$(mktemp --directory)"                        # unregistered: --directory spelling
C="$(mktemp -d)"; # _JEV_FIXTURE_DIRS+=("$C")   registration only in a comment
D="$(mktemp -dt)"; E="$(mktemp -d)"; _JEV_FIXTURE_DIRS+=("$D")   # second call unregistered
# F="$(mktemp -d)"   commented-out call is not a call
G="$(mktemp -d)"; G="$(mktemp -d)"; _JEV_FIXTURE_DIRS+=("$G")   # same variable twice, ONE registration (RM-C)
H="$(mktemp -d)"; _JEV_FIXTURE_DIRS+=("${H}")   # good: braced registration form
I="$(mktemp -d)"; _JEV_FIXTURE_DIRS+=("$I"); I="/tmp/elsewhere"   # registered then REASSIGNED: leaks $I (T1, round 4)
GOLD
gout="$(struct mktemp "$GF")"; safe_rm_rf "${GF:?}" >/dev/null 2>&1
{ [ "$(sed -n 1p <<<"$gout")" = "N=9" ] && [ "$(grep -c '^BAD' <<<"$gout")" -eq 5 ]; } \
  && ok "control needle: structural mktemp scanner sees 9 dir-calls, flags exactly the 5 bad golden lines (incl. the same-variable-twice shape and a registered-then-reassigned variable)" || no "control needle: structural scanner mis-judged its golden fixture: [$(tr '\n' '|' <<<"$gout")]"

# ---- S1 + S3 per file ---------------------------------------------------------------------------------------------
for f in "${FILES[@]}"; do
  n="$(rel "$f")"
  if [ -n "$(gated_body "$f")" ]; then
    r="$(struct gated "$f")"
    [ "$r" = OK ] && ok "S1 $n: gated() creates \$d/tmp (first) and exports TMPDIR=\$d/tmp" || no "S1 $n: ${r#NO }"
  fi
  r="$(struct mktemp "$f")"; nm="${r%%$'\n'*}"; nm="${nm#N=}"
  nb="$(grep -c '^BAD' <<<"$r")"
  if [ "$nm" -eq 0 ]; then :; elif [ "$nb" -eq 0 ]; then ok "S3 $n: all $nm dir-mktemp call(s) assigned and registered in _JEV_FIXTURE_DIRS"
  else no "S3 $n: $nb of $nm line(s) with unregistered/unassigned dir-mktemp calls"; grep '^BAD' <<<"$r" | sed 's/^/  [/; s/$/]/' >&2; fi
done

# ---- S2: round14's SIGKILLed starter A ------------------------------------------------------------------------------
r14="$TREE/tests/jev/test_s4_round14.sh"
if [ -f "$r14" ]; then
  r="$(struct starterA "$r14")"
  [ "$r" = OK ] && ok "S2 test_s4_round14.sh: starter A runs under TMPDIR=\$T/tmpA (created first)" || no "S2 test_s4_round14.sh: ${r#NO }"
else no "S2 test_s4_round14.sh missing"; fi

# ---- runtime: extract the REAL gated() of each file, start a child through it, SIGKILL it -----------------------------
mkdir -p "$SB/gatebin" "$SB/stubreg"
write_stub
rg_case() { # rg_case <file>: sets RG_OUT (entries beside the case dir), RG_IN (entries inside case/tmp), RG_RDY, RG_REG (registered live stubs seen before the kill)
  local f="$1" outer case body tries="${TMP_SWEEP_GUARD_START_TRIES:-100}" pf
  outer="$(mktemp -d "$SB/outer.XXXXXX")"; case="$outer/case"; body="$(gated_body "$f")"; pf="$outer.pid"
  write_stub                                   # a fresh absolute deadline for THIS case
  RG_RDY=0
  (
    # PLACE/GATEBIN are consumed by the eval'd gated() body below, which shellcheck cannot see: exported, not plain
    # assignments, so the values reach that body and SC2034 does not fire on text it cannot follow.
    export TMPDIR="$outer" STUB_REGDIR="$SB/stubreg" PLACE="$SB/place_stub.sh" GATEBIN="$SB/gatebin"
    jev_track_pid() { :; }
    trap 'reap_stub "${GPID:-}"' EXIT        # N5: the stub dies on EVERY exit path of this subshell, including `exit 3`
    eval "$body"
    gated "$case" 1 0 "$case/o" STUB_PIDFILE="$pf" -- run
    for _i in $(seq 1 "$tries"); do [ -e "$case/started" ] && break; sleep 0.1; done
    [ -e "$case/started" ] || exit 3
    reg_alive | wc -l > "$outer.reg"           # the stub started through the REAL launch path must be visible BY IDENTITY
    kill -KILL "$GPID" 2>/dev/null; wait "$GPID" 2>/dev/null; exit 0
  ) 2>/dev/null; RG_RDY=$?
  reap_stub "$(cat "$pf" 2>/dev/null)"        # N5, belt and braces: again from the outer shell, by recorded pid
  RG_REG="$(cat "$outer.reg" 2>/dev/null || echo 0)"
  RG_OUT="$(find "$outer" -mindepth 1 -maxdepth 1 | wc -l)"   # the .pid/.reg bookkeeping files are SIBLINGS of $outer, so only the case dir may be in it
  RG_IN="$(find "$case/tmp" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l)"
}
if [ "${TMP_SWEEP_GUARD_STATIC_ONLY:-0}" != 1 ]; then
  # control needle 1 for the process scan: it must SEE a live stub, and see none once it is reaped
  nd="$(mktemp -d "$SB/needle.XXXXXX")"
  ( FLOCK_GATE_DIR="$nd" STUB_REGDIR="$SB/stubreg" exec bash "$SB/place_stub.sh" run ) 2>/dev/null &
  np=$!
  for _ in $(seq 1 50); do [ -e "$nd/started" ] && break; sleep 0.1; done
  [ -z "${TMP_SWEEP_GUARD_HOLD:-}" ] || sleep "$TMP_SWEEP_GUARD_HOLD"   # test seam of the SIGKILL-of-the-guard case
  seen="$(stub_pids | grep -cx "$np")"
  reap_stub "$np"; gone="$(stub_pids | grep -cx "$np")"
  { [ "$seen" -eq 1 ] && [ "$gone" -eq 0 ]; } && ok "control needle: the stub scan sees a live place_stub.sh (pid $np) and sees none after reap_stub" || no "control needle: stub scan seen=$seen after-reap=$gone"
  # control needle 2 (RM-A): the same stub under a RENAMED interpreter (argv0 is not `bash`) must still be seen, by identity AND by cmdline
  mkdir -p "$SB/bin"; ln -sf "$(command -v bash)" "$SB/bin/weirdsh"
  nd2="$(mktemp -d "$SB/needle.XXXXXX")"
  ( FLOCK_GATE_DIR="$nd2" STUB_REGDIR="$SB/stubreg" exec "$SB/bin/weirdsh" "$SB/place_stub.sh" run ) 2>/dev/null &
  np2=$!
  for _ in $(seq 1 50); do [ -e "$nd2/started" ] && break; sleep 0.1; done
  seen2="$(stub_pids | grep -cx "$np2")"; seen2r="$(reg_alive | grep -cx "$np2")"; seen2c="$(cmd_scan | grep -cx "$np2")"
  reap_stub "$np2"; gone2="$(stub_pids | grep -cx "$np2")"
  { [ "$seen2" -eq 1 ] && [ "$seen2r" -eq 1 ] && [ "$seen2c" -eq 1 ] && [ "$gone2" -eq 0 ]; } \
    && ok "control needle: a stub under a RENAMED interpreter (pid $np2) is seen by identity (registry) AND by cmdline, and gone after reap_stub" \
    || no "control needle: renamed-interpreter stub seen=$seen2 registry=$seen2r cmdline=$seen2c after-reap=$gone2 (want 1/1/1/0)"
  for f in "${FILES[@]}"; do
    [ -n "$(gated_body "$f")" ] || continue
    n="$(rel "$f")"; [ -z "${TMP_SWEEP_GUARD_RT_ONLY:-}" ] || [ "$n" = "$TMP_SWEEP_GUARD_RT_ONLY" ] || continue
    rg_case "$f"
    if [ "$RG_RDY" -eq 0 ] && [ "$RG_OUT" -eq 1 ] && [ "$RG_IN" -ge 1 ] && [ "$RG_REG" -ge 1 ]; then ok "RT $n: SIGKILLed child left nothing outside its case dir (outside=$((RG_OUT-1)) extra, mktemp inside=$RG_IN), stub seen by identity before the kill ($RG_REG)"
    else no "RT $n: ready-rc=$RG_RDY entries beside the case dir=$RG_OUT (want exactly 1 = the case dir), mktemp entries inside case/tmp=$RG_IN (want >=1), stubs registered+alive before the kill=$RG_REG (want >=1)"; fi
    [ -z "$(stub_pids)" ] || { no "N5 $n: a place_stub.sh survived this case (pids: $(stub_pids | tr '\n' ' '))"; reap_all_stubs; }
  done
fi

# ---- paired mutations: remove one piece, the guard MUST fail (children never inherit FORCE_MUTATION: T3) ----------------
if [ "${TMP_SWEEP_GUARD_NO_MUTATION:-0}" != 1 ] && { [ "$TREE" = "$REPO_HERE" ] || [ "${TMP_SWEEP_GUARD_FORCE_MUTATION:-0}" = 1 ]; }; then
  mkcopy() { # mkcopy <dir>: a scratch copy of the sweep files
    mkdir -p "$1/tests/jev/fixtures"
    cp "$TREE"/tests/jev/test_s4_round*.sh "$1/tests/jev/"; cp "$TREE"/tests/jev/fixtures/sweep_s4_round*.sh "$1/tests/jev/fixtures/"
  }
  child() { # child <tree> [extra VAR=value ...] -> runs this guard on <tree>; prints its stdout; sets CH_RC
    local t="$1"; shift
    env -u TMP_SWEEP_GUARD_FORCE_MUTATION TMP_SWEEP_GUARD_NO_MUTATION=1 "$@" bash "${BASH_SOURCE[0]}" "$t" 2>/dev/null; CH_RC=$?
  }
  mutate() { # mutate <label> <static|full> <file-relative-to-tree> <sed-expression> [want: fail|pass]
    local label="$1" mode="$2" relf="$3" expr="$4" want="${5:-fail}" mt rc sv=0
    mt="$(mktemp -d "$SB/mut.XXXXXX")"; mkcopy "$mt"
    sed -i -E "$expr" "$mt/$relf"
    if cmp -s "$TREE/$relf" "$mt/$relf"; then no "mutation $label: sed did not change $relf (pattern drifted?)"; return; fi
    [ "$mode" = static ] && sv=1
    child "$mt" TMP_SWEEP_GUARD_STATIC_ONLY="$sv" TMP_SWEEP_GUARD_RT_ONLY="$relf" >/dev/null; rc=$CH_RC
    if [ "$want" = fail ]; then
      [ "$rc" -ne 0 ] && ok "mutation $label is caught by the guard (guard rc=$rc)" || no "mutation $label SURVIVED the guard"
    else
      [ "$rc" -eq 0 ] && ok "benign variant $label is NOT a false red (guard rc=0)" || no "benign variant $label FALSE-RED (guard rc=$rc)"
    fi
  }
  # the four original mutations
  mutate "drop-export-TMPDIR-in-gated(round9)" full tests/jev/test_s4_round9.sh 's/ TMPDIR="\$d\/tmp"//'
  mutate "drop-fixture-registration(round11 TRD)" static tests/jev/test_s4_round11.sh 's/_JEV_FIXTURE_DIRS\+=\("\$TRD"\)//'
  mutate "drop-starterA-TMPDIR(round14)" static tests/jev/test_s4_round14.sh 's/ TMPDIR="\$T\/tmpA"//'
  mutate "drop-export-TMPDIR-in-sweep-fixture" static tests/jev/fixtures/sweep_s4_round14.sh 's/ TMPDIR="\$d\/tmp"//'
  # the reviewer's mutations of round 2 (T1) - every one must be caught
  mutate "RS1-registration-commented-out(round12 TRD)" static tests/jev/test_s4_round12.sh 's/_JEV_FIXTURE_DIRS\+=\("\$TRD"\)/#_JEV_FIXTURE_DIRS+=("$TRD")/'
  mutate "RS2-TMPDIR-overridden-in-exec(round13 gated)" full tests/jev/test_s4_round13.sh 's/exec env "\$\{envs\[@\]\}"/exec env TMPDIR="${TMPDIR%\/tmp}" "${envs[@]}"/'
  mutate "RS3-mkdir-tmpA-commented-out(round14)" static tests/jev/test_s4_round14.sh 's/^mkdir -p "\$T\/tmpA"/# mkdir -p "$T\/tmpA"/'
  mutate "RS4-second-unregistered-call-on-TRD-line(round10)" static tests/jev/test_s4_round10.sh 's/NTRACE=0;/NTRACE=0; X2="$(mktemp -d)";/'
  mutate "RS4b-second-inline-call-on-TRD-line(round10)" static tests/jev/test_s4_round10.sh 's/NTRACE=0;/NTRACE=0; echo "$(mktemp -d)";/'
  mutate "RS5-new-mktemp---directory-line(round9)" static tests/jev/test_s4_round9.sh '/^TRD=/a XL="$(mktemp --directory)"'
  mutate "S2-mkdir-tmpA-dropped(round14)" static tests/jev/test_s4_round14.sh 's/^mkdir -p "\$T\/tmpA"/: noop/'
  mutate "S1-mkdir-tmp-dropped(round8)" static tests/jev/test_s4_round8.sh 's/mkdir -p "\$d" "\$d\/tmp"/mkdir -p "$d"/'
  # ordering: the directory is only created AFTER the line that uses it
  mutate "S2-mkdir-tmpA-after-starter(round14)" static tests/jev/test_s4_round14.sh 's/^mkdir -p "\$T\/tmpA"/: noop/; /^\( export[^;]*TMPDIR="\$T\/tmpA"/a mkdir -p "$T/tmpA"'
  mutate "S1-mkdir-tmp-after-export(round8)" static tests/jev/test_s4_round8.sh 's/mkdir -p "\$d" "\$d\/tmp"/mkdir -p "$d"/; /^  GPID=/a \  mkdir -p "$d\/tmp"'
  # RM-C (round-3 reviewer, NOT caught before round 4): a second `TRD="$(mktemp -d)"` on the same variable, ONE registration
  mutate "RM-C-second-call-same-variable(round11 TRD)" static tests/jev/test_s4_round11.sh 's/^TRD="\$\(mktemp -d\)";/TRD="$(mktemp -d)"; TRD="$(mktemp -d)";/'
  # golden-FALSE (§11.4.201): behaviour-equivalent edits must NOT be flagged (T2; round-3 T-d: three FALSE REDS)
  mutate "T2-equivalent-mkdir-form(round8)" static tests/jev/test_s4_round8.sh 's/mkdir -p "\$d" "\$d\/tmp"/mkdir -p "$d\/tmp"/' pass
  mutate "T1a-braced-mkdir-operands(round8 gated)" static tests/jev/test_s4_round8.sh 's/mkdir -p "\$d" "\$d\/tmp"/mkdir -p "${d}" "${d}\/tmp"/' pass
  mutate "T1b-braced-TMPDIR-export(round8 gated)" static tests/jev/test_s4_round8.sh 's/export TMPDIR="\$d\/tmp"/export TMPDIR="${d}\/tmp"/' pass
  mutate "T1c-mkdir-dashdash(round14 tmpA)" static tests/jev/test_s4_round14.sh 's/^mkdir -p "\$T\/tmpA"/mkdir -p -- "$T\/tmpA"/' pass
  mutate "T1d-assign-then-export-TMPDIR(round8 gated)" static tests/jev/test_s4_round8.sh 's/export TMPDIR="\$d\/tmp"/TMPDIR="$d\/tmp"; export TMPDIR/' pass
  mutate "braced-registration-form(round11 TRD)" static tests/jev/test_s4_round11.sh 's/_JEV_FIXTURE_DIRS\+=\("\$TRD"\)/_JEV_FIXTURE_DIRS+=("${TRD}")/' pass
  # round 4 finding T1 (FALSE RED): quoting is not behaviour. The SAME value spelled without quotes, or with the
  # quoting moved onto the parent only, reaches the child identically and must not be a red.
  mutate "T1e-unquoted-TMPDIR-assignment(round8)" static tests/jev/test_s4_round8.sh 's/export TMPDIR="\$d\/tmp"/export TMPDIR=$d\/tmp/' pass
  mutate "T1f-quoted-parent-concat-TMPDIR(round8)" static tests/jev/test_s4_round8.sh 's/export TMPDIR="\$d\/tmp"/export TMPDIR="$d"\/tmp/' pass
  mutate "T1g-unquoted-registration(round11 TRD)" static tests/jev/test_s4_round11.sh 's/_JEV_FIXTURE_DIRS\+=\("\$TRD"\)/_JEV_FIXTURE_DIRS+=($TRD)/' pass
  # round 4 finding T1 (the leaking edit that was NOT caught): registered, then reassigned away from the mktemp dir
  # (the reassignment must land in CODE: appending after the trailing comment would be inert and prove nothing)
  mutate "T1h-registered-var-reassigned(round11 TRD)" static tests/jev/test_s4_round11.sh 's/(; _JEV_FIXTURE_DIRS\+=\("\$TRD"\))/\1; TRD="\/tmp\/elsewhere"/'

  # ---- K (round 4, T-g): SIGKILL of the guard itself cannot run any trap; the stub must END ON ITS OWN (baked deadline) ----
  #   kguard <guard-script> <tree> <ttl> -> sets K_ALIVE_BEFORE (stub alive right after the guard was SIGKILLed: the scenario is real)
  #   and K_ALIVE_AFTER (still alive after its deadline passed); a stub that outlives the deadline is killed here, by identity.
  kguard() {
    local g="$1" t="$2" ttl="$3" kd gp _i rec spid
    kd="$(mktemp -d "$SB/kg.XXXXXX")"; K_ALIVE_BEFORE=0; K_ALIVE_AFTER=0; K_NOSTUB=0
    TMPDIR="$kd" TMP_SWEEP_GUARD_NO_MUTATION=1 TMP_SWEEP_GUARD_STUB_TTL="$ttl" TMP_SWEEP_GUARD_HOLD=25 TMP_SWEEP_GUARD_RT_ONLY=tests/jev/test_s4_round9.sh \
      bash "$g" "$t" >/dev/null 2>&1 &
    gp=$!
    rec=""; for _i in $(seq 1 300); do rec="$(ls "$kd"/*/stubreg/* 2>/dev/null | head -1)"; [ -n "$rec" ] && break; sleep 0.1; done
    if [ -z "$rec" ]; then K_NOSTUB=1; kill -KILL "$gp" 2>/dev/null; wait "$gp" 2>/dev/null; return 0; fi
    spid="$(cut -d' ' -f1 < "$rec")"
    kill -KILL "$gp" 2>/dev/null; wait "$gp" 2>/dev/null          # the guard bash ONLY: no trap runs, its children are orphaned
    sleep 0.3
    kill -0 "$spid" 2>/dev/null && K_ALIVE_BEFORE=1
    sleep $((ttl + 3))
    if kill -0 "$spid" 2>/dev/null && [ "$(proc_start "$spid")" = "$(cut -d' ' -f2 < "$rec")" ]; then
      K_ALIVE_AFTER=1
      kill -KILL "$spid" 2>/dev/null        # identity verified just above (registry start time): ours, never a bystander
    fi
  }
  kguard "${BASH_SOURCE[0]}" "$TREE" 5
  { [ "$K_NOSTUB" -eq 0 ] && [ "$K_ALIVE_BEFORE" -eq 1 ] && [ "$K_ALIVE_AFTER" -eq 0 ]; } \
    && ok "K SIGKILL of the guard mid-case: the orphaned stub was alive right after (scenario real) and is gone after its baked deadline (ttl 5s)" \
    || no "K SIGKILL of the guard: no-stub-seen=$K_NOSTUB alive-after-kill=$K_ALIVE_BEFORE (want 1) alive-after-deadline=$K_ALIVE_AFTER (want 0)"
  # guard-level mutations: a scratch REPO (the guard locates its repo from its own path) with a modified guard script
  gmut() { # gmut <label> <kind: K|RT|NEEDLE> <exact old text> <exact new text>
    local label="$1" kind="$2" old="$3" new="$4" gd rc
    gd="$(mktemp -d "$SB/gm.XXXXXX")"; mkdir -p "$gd/tests/lib" "$gd/scripts/lib"; mkcopy "$gd"
    cp "$REPO_HERE/scripts/lib/tmp_run_dir.sh" "$REPO_HERE/scripts/lib/safe_rm.sh" "$REPO_HERE/scripts/lib/protected_paths.list" "$gd/scripts/lib/"
    if ! OLD="$old" NEW="$new" python3 -I -c 'import os, sys
s = open(sys.argv[1]).read(); o = os.environ["OLD"]; n = os.environ["NEW"]
assert s.count(o) == 1, "old text occurs %d times (want exactly 1)" % s.count(o)
open(sys.argv[2], "w").write(s.replace(o, n))' "${BASH_SOURCE[0]}" "$gd/tests/lib/test_tmp_sweep_guard.sh" 2>"$gd/err"; then
      no "guard mutation $label: could not apply ($(tail -1 "$gd/err"))"; return
    fi
    if [ "$kind" = K ]; then
      kguard "$gd/tests/lib/test_tmp_sweep_guard.sh" "$gd" 5
      reap_all_stubs
      # caught ONLY when the stub was seen, orphaned alive by the SIGKILL, and then OUTLIVED its deadline (never vacuously "no stub")
      { [ "$K_NOSTUB" -eq 0 ] && [ "$K_ALIVE_BEFORE" -eq 1 ] && [ "$K_ALIVE_AFTER" -eq 1 ]; } \
        && ok "guard mutation $label is caught: the SIGKILL case saw the stub, orphaned alive, outlive its deadline" || no "guard mutation $label SURVIVED the SIGKILL case (no-stub-seen=$K_NOSTUB alive-after-kill=$K_ALIVE_BEFORE alive-after-deadline=$K_ALIVE_AFTER)"
    else
      # short stub deadline: a MUTANT guard may be blind to its own stub (that is the point of RM-A) and then cannot reap it;
      # the parent (whose scan is not mutated) reaps whatever the mutant left, so no mutant ever leaks a stub into the suite
      env -u TMP_SWEEP_GUARD_FORCE_MUTATION TMP_SWEEP_GUARD_NO_MUTATION=1 TMP_SWEEP_GUARD_RT_ONLY=tests/jev/test_s4_round9.sh TMP_SWEEP_GUARD_START_TRIES=30 TMP_SWEEP_GUARD_STUB_TTL=6 \
        bash "$gd/tests/lib/test_tmp_sweep_guard.sh" "$gd" >"$gd/out" 2>/dev/null; rc=$?
      reap_all_stubs
      [ "$rc" -ne 0 ] && ok "guard mutation $label is caught by the guard itself (rc=$rc)" || no "guard mutation $label SURVIVED the guard"
    fi
  }
  # the stub's baked deadline removed: SIGKILL of the guard then leaves it running (the round-3 T-g finding)
  gmut "stub-without-deadline" K 'while :; do printf -v now '"'"'%(%s)T'"'"' -1; [ "$now" -lt "$END" ] || exit 0; sleep 0.1; done' 'while :; do sleep 0.1; done'
  # RM-A: the scan restricted to argv0 `bash` and the registry switched off -> the renamed-interpreter needle must go red
  gmut "RM-A-scan-needs-argv0-bash" NEEDLE 'case "$c" in *"$SB/"*place_stub.sh*) printf '"'"'%s\n'"'"' "$p";; esac' 'case "$c" in "bash "*"$SB/"*place_stub.sh*) printf '"'"'%s\n'"'"' "$p";; esac'
  # BOTH legs argv0-restricted = the round-3 scan exactly (a single leg removed is NOT a survivor of interest: the two legs are redundant by design)
  gmut "RM-A-both-legs-argv0-bash-only" NEEDLE $'\nstub_pids() { { reg_alive; cmd_scan; } | sort -un; }\n' $'\nstub_pids() { cmd_scan | while read -r p; do case "$(tr "\\0" " " </proc/$p/cmdline)" in "bash "*) echo "$p";; esac; done; }\n'
  # the stub forgets to register: the RT case (stub started through the real launch path) must notice
  gmut "stub-never-registers" RT '  mkdir -p "$STUB_REGDIR"; printf '"'"'%s %s\n'"'"' "$$" "${20}" > "$STUB_REGDIR/$$"' '  :'
  # N5: a DELIBERATELY failing runtime case must leave no stub behind (round9's gated() no longer reaches the stub's gate dir)
  nt="$(mktemp -d "$SB/n5tree.XXXXXX")"; mkcopy "$nt"
  sed -i -E '/^gated\(\)/,/^}/ s/FLOCK_GATE_DIR="\$d"/FLOCK_GATE_DIR="\/nonexistent"/' "$nt/tests/jev/test_s4_round9.sh"
  if cmp -s "$TREE/tests/jev/test_s4_round9.sh" "$nt/tests/jev/test_s4_round9.sh"; then no "N5 deliberate failure: sed did not change round9 (pattern drifted?)"
  else
    child "$nt" TMP_SWEEP_GUARD_START_TRIES=15 TMP_SWEEP_GUARD_RT_ONLY=tests/jev/test_s4_round9.sh >"$nt.out"; nrc=$CH_RC; nout="$(cat "$nt.out")"   # no $(...): CH_RC must reach this shell
    left="$(stub_pids | tr '\n' ' ')"
    { [ "$nrc" -ne 0 ] && grep -q '^FAIL RT tests/jev/test_s4_round9.sh' <<<"$nout" && grep -q '^PASS N5 no place_stub.sh survives' <<<"$nout" && ! grep -q '^FAIL N5 tests/jev/test_s4_round9.sh' <<<"$nout" && [ -z "$left" ]; } \
      && ok "N5 deliberately failing RT case: guard rc=$nrc, the child asserted it left no stub, and no stub survives (scan: none)" \
      || no "N5 deliberately failing RT case: rc=$nrc stub-left=[$left] child-said-no-survivor=$(grep -c '^PASS N5 no place_stub.sh survives' <<<"$nout") child-needed-safety-net=$(grep -c '^FAIL N5 tests/jev/test_s4_round9.sh' <<<"$nout") rt-failed=$(grep -c '^FAIL RT tests/jev/test_s4_round9.sh' <<<"$nout")"
  fi
fi

# ---- N5: nothing started by this suite - its mutation children included - may still be running ---------------------------
survivors="$(stub_pids | tr '\n' ' ')"
[ -z "$survivors" ] && ok "N5 no place_stub.sh survives the suite" || { no "N5 place_stub.sh process(es) survived the suite: $survivors"; reap_all_stubs; }
echo "RESULT: test_tmp_sweep_guard pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ]
