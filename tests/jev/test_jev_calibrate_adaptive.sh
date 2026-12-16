#!/usr/bin/env bash
# test_jev_calibrate_adaptive.sh — calibration that can EARN enforcement on a loaded host (§11.4.285).
#
# EVIDENCE CLASS: UNIT / GATE-LOGIC (§11.4.289(C)(1)(2)). Every labeller here is a local fake script (or a fake cma_run in a
# fake alias file); the REAL jev-calibrate.sh and jev-calibrate-schedule.sh are invoked through their real entry points. This
# proves the bookkeeping, the timeout arithmetic, the parallelism bound, the ladder refusal and the starvation bound. It
# NEVER proves that a real model labels well, how long a real labelling call takes, or that systemd fires the timers; a live
# calibration run is owed separately (UNCONFIRMED until one exists).
#
# Forensic root cause this file pins (measured 2026-12-09 on the operator host, read-only):
#   R1 every label failure was one opaque counter: stderr was discarded and timeout, a failing command, unparseable output
#      and an out-of-set label all became "label_errors" (51 of 51), so nobody could tell WHY n stayed 0;
#      a label outside the question's criteria was even counted as a DISAGREEMENT.
#   R2 the label timeout was a fixed 120 s literal while measured interactive labelling took 100-117 s.
#   R3 every call ran serially and the whole run had no budget against the unit's TimeoutStartSec=3600.
#   R4 the scheduler skipped for host-busy forever (03:00-14:20 continuous skips): no starvation bound.
#   Round-2 review (r1b) classes, each closed class-wide and pinned here:
#   F1 yes/no <-> true/false vocabulary in the prompt, the validity check, the comparison AND per_endpoint (E1, E1b, A2b, A9)
#   F2 no labelling call while the host is over the 60% RAM ceiling / thread headroom, re-measured per wave (H1..H3)
#   F3 one calibrator at a time, stale-safe by liveness (L1..L3); scheduler read-modify-write serialised (C4)
#   F4 every numeric knob validated strictly, loud refusal (K); F5 TAB/newline-safe records (F5); F6 137 vs a real timeout (F6)
#   F7 host-safety seams only under JEV_TEST (S, C1); F10 run-wide labeller-unavailable (U), budget/TimeoutStartSec pin (T)
#   A1..A9 + E1..E9 calibrator, B1..B5 + S1..S3 + C1..C4 scheduler. Every mutant is tied to the cases that must KILL it, so a
#   mutant run costs seconds (each shard file must fit run_all.sh's 600 s per test even on a loaded host, §12.11); the margins
#   of the wall-clock cases scale with a slack measured on THIS host (SL), never a fixed ~1 s.
#   Round 6 (structural replacement after the round-5 NO-GO): the reply cap is a python3 byte-exact reader that the calibrator
#   checks by its BEHAVIOUR once per run (PF1*), and O1/L3b also run with GNU coreutils first in PATH (O1g, L3bg); the commit
#   renames are deferred against INT/TERM (FF1*); the EXIT trap marks the run stopped and waits for workers that are still
#   setting up a call (FG1, FG2); MY_PGID refuses an unreadable stat line and survives ") " in the process name (MG1*); R1 runs
#   in a bwrap PID namespace (SKIPPED without one). The mutant runner runs a mutant's listed cases one at a time in source order
#   and stops at the first that fails (an unknown case id is a FAIL), so a mutant costs about the time of its killing case.
#   The file is run as 3 shards (this file and test_jev_calibrate_adaptive_shard2.sh / _shard3.sh, which source it): the
#   single file took 535 s and was killed at the 600 s cap under load 36 (see the shard map below).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export FIXTURES="$HERE/fixtures"; REPO="$(cd "$HERE/../.." && pwd)"
_SRC_OVERRIDE="${JEV_ADAPTIVE_SRC:-}"; _SKIP_MUT="${JEV_ADAPTIVE_SKIP_MUTANTS:-0}"   # read before lib_assert scrubs JEV_*: lets the RED run point at the pre-fix scripts
_CASES0="${JEV_ADAPTIVE_CASES:-}"   # round 5: run only these case ids (space-separated; for RED runs and diagnosis); empty = all
_MUTS0="${JEV_ADAPTIVE_MUTANTS:-}"  # round 6: run only these mutants (space-separated names; for diagnosis); empty = all
_SHARD="${JEV_ADAPTIVE_SHARD:-}"    # round 6: 1, 2, 3 or all (see the shard map below)
_CASE_ORDER="$(grep -oE 'if s?begin [A-Za-z0-9]+; then' "${BASH_SOURCE[0]}" | sed -E 's/^if s?begin //; s/; then$//' | tr '\n' ' ')"   # round 6: mutant case order
_MUT_F0=""
# Shard map (round 6, runtime). Measured: the whole file (84 cases, 119 mutants) took 535 s at load about 6 and was killed at
# run_all.sh's 600 s per-test cap when the load rose from 7.7 to 36 (docs/jev/evidence/r6_2026-12-15/superseded_2fc642a2/,
# run 2). So the cases are split into 3 shards of about 180 s each, and each shard is its own test file with its own 600 s
# cap: this file is shard 1, test_jev_calibrate_adaptive_shard2.sh and _shard3.sh source it as shards 2 and 3. A shard runs
# its own cases unmutated first (the control: a case that fails without a mutant would also "kill" every mutant it runs
# for), then every mutant whose case list lies inside the shard. Every case id must be in exactly one shard and every
# mutant's case list must be non-empty and in one shard (both asserted in every shard). The lists were balanced from
# measured case and mutant times. JEV_ADAPTIVE_SHARD=all runs everything in one process (about 540 s); with
# JEV_ADAPTIVE_CASES or JEV_ADAPTIVE_MUTANTS set the default is all.
_SHARD_CASES=(
  "A1 A5 A8 E2 E5 F6 H4 H2 M2 L3 S1 M1 S5 S5c W1g A10 O1g MG1c MV1 PF1u PF1n PF1p PF1b B5 C1 C2 C5 C6 RP2"
  "A2 A3 A9 E7 F5 H1 H3 U K S L1 L2 R1 X1 L3b L3bg RVC MG1a MG1b RG1 FG2 P1 PF1r PF1c B2 S3 B4 C3 FC1 PF1a MV2 MG1e R2"
  "A2b E1 E6 A4 A6 A7 E3 E4 E8 E9 L4 E10 W1a W1b W1c W1d W1e W1f O1 RVE2 MG1d FF1t FF1i FF2 FG1 PF1o B1 B3 C4 C7 N1 N6 N6b MT1 N8 N3 N9"
)
[ -n "$_SHARD" ] || { if [ -n "$_CASES0$_MUTS0" ]; then _SHARD=all; else _SHARD=1; fi; }
case "$_SHARD" in 1|2|3|all) ;; *) echo "FATAL: JEV_ADAPTIVE_SHARD must be 1, 2, 3 or all (got '$_SHARD')" >&2; exit 2 ;; esac
shard_of() { # shard_of <case id> -> prints the shard number, or nothing for an unknown id
  local i; for i in 0 1 2; do case " ${_SHARD_CASES[$i]} " in *" $1 "*) echo $((i + 1)); return 0 ;; esac; done; }
source "$HERE/lib_assert.sh"
command -v jq >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit $?; }
command -v python3 >/dev/null 2>&1 || { assert_skip "python3 absent"; finish; exit $?; }

# Own fixture: HOME is NEVER reassigned (constitution §11.4.287 / operator rule); JEV_HOME roots every default path.
T="$(mktemp -d)"; _JEV_FIXTURE_DIRS+=("$T"); trap _jev_cleanup_fixtures EXIT
case "$T" in /tmp/*|/var/tmp/*|"${TMPDIR:-/tmp}"/*) ;; *) echo "FATAL: fixture outside a temp root ($T)" >&2; exit 2 ;; esac
export JEV_HOME="$T/home" JEV_STATE_DIR="$T/home/.local/state/jev" JEV_CONFIG_DIR="$T/home/.config/jev" JEV_EVIDENCE_DIR="$T/ev"
export JEV_TEST=1 JEV_NOW_EPOCH=1700000000 JEV_CALIBRATE_MIN_SAMPLE=3 GIT_SSH_COMMAND=/bin/false
mkdir -p "$JEV_STATE_DIR" "$JEV_CONFIG_DIR" "$JEV_EVIDENCE_DIR"
# hermetic host inputs (no dependence on the live /proc of a loaded host)
printf 'MemTotal:       100000000 kB\nMemAvailable:    90000000 kB\n' > "$T/meminfo_roomy"
printf 'MemTotal:       100000000 kB\nMemAvailable:    30000000 kB\n' > "$T/meminfo_tight"
export JEV_MEMINFO_FILE="$T/meminfo_roomy" JEV_NPROC_LIMIT=unlimited JEV_NPROC_USED=100

SRC="${_SRC_OVERRIDE:-$REPO/scripts/jev}"
cd "$REPO" || exit 2   # A9 asserts the labeller does NOT inherit this cwd
SMP="$JEV_STATE_DIR/calibration-samples.jsonl"; THR="$JEV_CONFIG_DIR/jev-thresholds.json"; ST="$JEV_STATE_DIR/jev-calibration-status.json"
LOCKF="$JEV_STATE_DIR/jev-calibrate.lock"
printf 'MemTotal:       100000000 kB\nMemAvailable:    40700000 kB\n' > "$T/meminfo_one"     # headroom 700000 kB over the 40% reserve = 1 call of 600 MB
printf 'MemTotal:       100000000 kB\nMemAvailable:    41229800 kB\n' > "$T/meminfo_two"     # headroom 1229800 kB = 2 calls
cp "$T/meminfo_roomy" "$T/meminfo_dyn"
CASES="$_CASES0"
samples() { # samples <count> [answer] — gate-type rows (yes/no criteria)
  local i; : > "$SMP"
  for ((i=0;i<$1;i++)); do
    jq -nc --argjson ts $((1000+i)) --arg a "${2:-yes}" '{ts:$ts,question:"is it safe?",question_type:"gate",criteria:{yes:"y",no:"n"},state_text:"s GT:yes",answer:$a,confidence:0.95,endpoint:"local"}' >> "$SMP"
  done; }
rows() { # rows <count> <type> <criteria-json> <answer> [first-ts]
  local i; : > "$SMP"
  for ((i=0;i<$1;i++)); do
    jq -nc --argjson ts $((${5:-1000}+i)) --arg t "$2" --argjson c "$3" --arg a "$4" '{ts:$ts,question:"q?",question_type:$t,criteria:$c,state_text:"s",answer:$a,confidence:0.95,endpoint:"local"}' >> "$SMP"
  done; }
more_rows() { # more_rows <count> <type> <criteria-json> <answer> — append rows of another type
  local i; for ((i=0;i<$1;i++)); do
    jq -nc --argjson ts $((5000+i)) --arg t "$2" --argjson c "$3" --arg a "$4" '{ts:$ts,question:"q?",question_type:$t,criteria:$c,state_text:"s",answer:$a,confidence:0.95,endpoint:"local"}' >> "$SMP"
  done; }
TF='{"true":"t","false":"f"}'; YN='{"yes":"y","no":"n"}'; GATE='{"allow":"a","ask":"k","deny":"d"}'
fake() { # fake <name> <body> — a labeller script; every call appends one line to $T/calls.<name>
  # round 3: T is written INTO the script (it is not exported), so a body that names "$T/..." reaches the fixture, not "/..."
  printf '#!/usr/bin/env bash\nT="%s"\ncat >/dev/null\necho x >> "%s/calls.%s"\n%s\n' "$T" "$T" "$1" "$2" > "$T/$1"; chmod +x "$T/$1"; : > "$T/calls.$1"; }
calls() { grep -c . "$T/calls.$1" 2>/dev/null || true; }
fake ok        'echo "{\"label\": \"yes\"}"'
fake keytrue   'echo "{\"label\": \"true\"}"'
fake keyfalse  'echo "{\"label\": \"false\"}"'
fake quota     'echo "API Error: 429 weekly limit reached" >&2; exit 1'
fake invalid   'echo "{\"label\": \"maybe\"}"'
fake unparse   'echo "I think it is fine"'
fake slow      'sleep "${SLOW_S:-3}"; echo "{\"label\": \"yes\"}"'
fake conc      'echo "$(date +%s%N) 1" >> "$CONC_LOG"; sleep "${CONC_S:-1}"; echo "$(date +%s%N) -1" >> "$CONC_LOG"; echo "{\"label\": \"yes\"}"'
fake tabby     'printf "%s\n" "{\"label\": \"yes\\tno\"}"'
fake nlby      'printf "%s\n" "{\"label\": \"yes\\nno\"}"'
fake killself  'kill -9 $$'
fake termign   'trap "" TERM; sleep 9; echo "{\"label\": \"yes\"}"'
fake squeeze   'cp "$T/meminfo_tight" "$MEMDYN"; echo "{\"label\": \"yes\"}"'
# leak: a stray that ESCAPES the call's process group (its own session) and so survives the reap: only 9>&- keeps it off the lock
fake leak      '( setsid sleep "${LEAK_S:-60}" & echo $! > "$T/leak.pid" ) ; echo "{\"label\": \"yes\"}"'
fake keyno     'echo "{\"label\": \"no\"}"'
# round 5 fakes. grpsleep (X1): records its own process group (field 5 of /proc/<pid>/stat, cut after the LAST ") "), then sleeps.
# bigpad / flood / smallpad (O1): 1.5 MiB / 3 MiB / 0.5 MiB of padding, then a newline and the label.
fake grpsleep  '_s="$(cat /proc/$$/stat)"; _s="${_s##*) }"; read -r _ _ _pg _ <<<"$_s"; printf "%s" "$_pg" > "$T/grp.pg.tmp" && mv -f "$T/grp.pg.tmp" "$T/grp.pg"; sleep 60; echo "{\"label\": \"yes\"}"'
fake bigpad    'head -c 1572864 /dev/zero | tr "\0" x; echo; echo "{\"label\": \"yes\"}"'
fake flood     'head -c 3145728 /dev/zero | tr "\0" x; echo; echo "{\"label\": \"yes\"}"'
fake smallpad  'head -c 524288 /dev/zero | tr "\0" x; echo; echo "{\"label\": \"yes\"}"'
# S1 bounded-call fakes: holdout answers at once but leaves a stray holding the reply descriptor (the old pipe waited for it);
# hangkeep ignores TERM and never answers, with a TERM-ignoring stray; termstray answers at once with a TERM-ignoring stray
fake holdout   '( sleep "${HOLD_S:-60}" & echo $! > "$T/hold.pid" ) ; echo "{\"label\": \"yes\"}"'
fake hangkeep  'trap "" TERM; ( trap "" TERM; sleep "${HOLD_S:-60}" ) & echo $! > "$T/hold.pid"; sleep "${HOLD_S:-60}"'
fake termstray '( trap "" TERM; sleep "${HOLD_S:-60}" ) & echo $! > "$T/hold.pid"; echo "{\"label\": \"yes\"}"'
# killworker (round 3, S4/T5): the KW_AT-th call (counted across the run, under a lock) SIGKILLs the calibrator's per-call worker
# subshell, so that index gets NO result record. The worker is the ancestor that is a jev-calibrate.sh process whose parent is one
# too and whose grandparent is not (the calibrator's own parent is this test). Every other call answers yes. pid > 1 is checked.
printf '#!/usr/bin/env bash\nT="%s"\n' "$T" > "$T/killworker"
cat >> "$T/killworker" <<'KW'
cat >/dev/null
echo x >> "$T/calls.killworker"
n="$(flock "$T/kw.lk" bash -c 'n=$(( $(cat "$1" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$1"; echo "$n"' _ "$T/kw.n")"
if [ "$n" = "${KW_AT:-0}" ]; then
  is_cal() { tr '\0' ' ' < "/proc/$1/cmdline" 2>/dev/null | grep -q 'jev-calibrate\.sh'; }
  p=$PPID
  while [ "${p:-0}" -gt 1 ]; do
    pp="$(ps -o ppid= -p "$p" | tr -d ' ')"; ppp="$(ps -o ppid= -p "${pp:-1}" | tr -d ' ')"
    if is_cal "$p" && is_cal "$pp" && ! is_cal "$ppp"; then [ "$p" -gt 1 ] && kill -9 "$p"; exit 0; fi
    p="$pp"
  done
fi
echo '{"label": "yes"}'
KW
chmod +x "$T/killworker"
# skew: the first 7 calls are fast, the last 3 take 2 s (nearest-rank p90 of 10 is a slow call; p50 is a fast one)
printf '#!/usr/bin/env bash\ncat >/dev/null\nn=$(cat "%s/skew.n" 2>/dev/null || echo 0); n=$((n+1)); echo $n > "%s/skew.n"\n[ "$n" -gt 7 ] && sleep 2\necho "{\\"label\\": \\"yes\\"}"\n' "$T" "$T" > "$T/skew"; chmod +x "$T/skew"
max_conc() { sort -n "$1" | awk '{c += $2; if (c > m) m = c} END {print m + 0}'; }   # max overlapping calls (start +1, end -1)
# ---- round 6 fixtures ----
# termrec (RG1, F-D): answers at once and leaves a stray IN the call's group that, on TERM, records "TERM", works 0.5 s, records
# "DONE" and exits. A reap that waits its grace after a normal answer lets it finish; a KILL at once (grace 0) leaves no record.
printf '#!/usr/bin/env bash\nT="%s"\n' "$T" > "$T/termrec"
cat >> "$T/termrec" <<'TR'
cat >/dev/null
echo x >> "$T/calls.termrec"
rm -f -- "$T/rec.ready"
( trap 'echo TERM >> "$T/rec.log"; sleep 0.5; echo DONE >> "$T/rec.log"; exit 0' TERM; : > "$T/rec.ready"; sleep 30 & wait ) </dev/null >/dev/null 2>&1 &
for _ in $(seq 1 100); do [ -e "$T/rec.ready" ] && break; sleep 0.05; done
echo '{"label": "yes"}'
TR
chmod +x "$T/termrec"; : > "$T/calls.termrec"
# reply-reader fixtures (PF1, F-A), run through the JEV_TEST_CAP_READER seam as  bash -c "$fixture" _ <cap> <fifo> <out>
pyfx() { printf 'import os,sys,time\nc=int(sys.argv[1])%s;i=os.open(sys.argv[2],os.O_RDONLY);o=os.open(sys.argv[3],os.O_WRONLY|os.O_TRUNC)\n%s\n' "$2" "$3" > "$T/pf_$1.py"; }
pyfx readonce '' 'os.write(o,os.read(i,c))'                                                    # one read only: counts READS
pyfx capnoexit '' $'while c>0:\n b=os.read(i,c)\n if not b:break\n c-=len(b);os.write(o,b)\ntime.sleep(30)'   # never stops at the cap
pyfx overcap '+1' $'while c>0:\n b=os.read(i,c)\n if not b:break\n c-=len(b);os.write(o,b)'           # keeps one byte too many
pyfx good '' $'while c>0:\n b=os.read(i,min(c,65536))\n if not b:break\n c-=len(b)\n while b:b=b[os.write(o,b):]'   # the correct loop
pyfx altertail '' $'while c>0:\n b=os.read(i,min(c,65536))\n if not b:break\n c-=len(b)\n b=b.replace(b"y",b"z")\n while b:b=b[os.write(o,b):]'   # right length, the LAST bytes altered ('xxxxzz')
pyfx alterhead '' $'while c>0:\n b=os.read(i,min(c,65536))\n if not b:break\n c-=len(b)\n b=b.replace(b"x",b"w",1)\n while b:b=b[os.write(o,b):]'   # right length, every chunk's first x altered ('wwwwyy')
pfx() { printf 'exec python3 -I %q "$@"' "$T/pf_$1.py"; }
PF_UNCAPPED='exec cat -- "$2" > "$3"'
# GNU coreutils first on PATH (O1g, L3bg, PF1b; F-A): this host's default dd/head are uutils; /usr/bin/gnu<tool> are GNU builds.
mkdir -p "$T/gnubin"
for _u in dd head timeout mkfifo cat sleep tr mktemp stat sort seq date mv rm cp ls env nice wc tee touch chmod mkdir dirname basename readlink realpath cut; do
  [ -x "/usr/bin/gnu$_u" ] && ln -sf "/usr/bin/gnu$_u" "$T/gnubin/$_u"
done
GNU_OK=no
if "$T/gnubin/dd" --version 2>/dev/null | head -1 | grep -q 'coreutils)' && ! "$T/gnubin/dd" --version 2>/dev/null | head -1 | grep -q uutils \
   && "$T/gnubin/head" --version 2>/dev/null | head -1 | grep -q 'coreutils)' && ! "$T/gnubin/head" --version 2>/dev/null | head -1 | grep -q uutils; then GNU_OK=yes; fi
echo "# tools (default PATH): $(dd --version 2>/dev/null | head -1) | $(head --version 2>/dev/null | head -1) | $(mv --version 2>/dev/null | head -1) | $(python3 --version 2>&1)"
echo "# tools (GNU shim, GNU_OK=$GNU_OK): $("$T/gnubin/dd" --version 2>/dev/null | head -1) | $("$T/gnubin/head" --version 2>/dev/null | head -1)"
# R1 containment (round 6, F-E). reap_group (and, since round 7, reap_inflight, case R2) is only ever run (a) after its source
# passed r1_refuses and (b) inside a new PID namespace (bwrap --unshare-pid), where even a kill that slipped past the filter
# (kill -- -1 included) reaches nothing outside the namespace. THE NAMESPACE IS THE SAFETY LAYER; the filter is a BEST-EFFORT
# TRIPWIRE and is not claimed to be one (round 7, T1/D3a): it is a text scan, and a text scan of shell cannot be complete. The
# round-6 filter was shown bypassable by 10 forms (quote splitting inside a word, `${PWD:0:1}` built paths, `${!x}` indirection,
# BASH_CMDS); round 7 strips quote characters before matching words, refuses every braced expansion `${` (the only one the two
# extracted functions use, "${TMPD:?}" in reap_inflight, is allow-listed as one literal) and BASH_CMDS / BASH_ALIASES, and
# keeps the old rules (any /, $BASH / $SHELL, a dot-source, $'...', any backslash). Known NOT refused (best effort, stated): a
# command name built from plain variables (`a=ev; b=al; $a$b "kill -9 -1"`); anything the shell can compute without a braced
# expansion. Such text is still contained: the harness refuses to run unless the shell inside has pid <= 9, and its PATH holds
# only cat, rm, sleep and tr. Its self-test (in R1) runs it on the known bypasses.
R1_NS=no
if command -v bwrap >/dev/null 2>&1; then
  _r1p="$(bwrap --unshare-pid --die-with-parent --dev-bind / / bash -c 'printf %s "$$"' 2>/dev/null || true)"
  if [[ "$_r1p" =~ ^[0-9]+$ ]] && [ "$_r1p" -le 9 ]; then R1_NS=ok; fi
fi
echo "# R1 PID namespace: $R1_NS (bwrap inner pid '${_r1p:-}')"
R1_ALLOW_INFLIGHT='"${TMPD:?}"/call/*/pg'   # the one literal of reap_inflight that holds a / and a ${ (the scratch dir guard)
r1_refuses() { # r1_refuses <shell text> -> 0 = REFUSE (best effort, see above)
  local s="${1//\/dev\/null/}" q
  s="${s//"$R1_ALLOW_INFLIGHT"/X}"; q="${s//[\'\"]/}"
  printf '%s\n' "$q" | grep -Eq '(^|[^A-Za-z0-9_])(builtin|command|env|exec|eval|enable|unset|source|trap|alias|declare|typeset|hash|PATH|BASH_CMDS|BASH_ALIASES)([^A-Za-z0-9_]|$)' && return 0
  printf '%s\n' "$s" | grep -Eq '\$\{|\$\{?(BASH|SHELL)|(^|[;&|({[:space:]])\.[[:space:]]|/|\$'"'"'|\\' && return 0
  return 1
}
R1_BYPASS=('command -p kill -9 -1' '"$BASH" -c "kill -9 -1"' '${SHELL} -c x' '/bin/kill -9 -1' 'builtin kill -9 -1' 'eval "kill -9 -1"'
  'enable kill; kill -9 -1' 'exec kill -9 -1' '. ./x' 'source x' 'PATH=/usr/bin nohup kill -9 -1' 'unset -f kill; kill -9 -1'
  'env kill -9 -1' "\$'\\057bin\\057kill' -9 -1" 'trap "kill -9 -1" EXIT' 'declare -f kill' 'hash -p x kill' 'k=\kill; $k -9 -1'
  'python3 /dev/stdin <<<x' 'typeset -f' 'alias k=kill'
  # round 7 (T1/D3a): the 10 forms the round-6 reviewer used to get past the round-6 filter
  'bui""ltin kill -9 -1' "en''able kill; bui''ltin kill -9 -1" 'ev""al "ki""ll -9 -1"' 'x=BASH; ${!x} -c "kill -9 -1"'
  '${PWD:0:1}bin${PWD:0:1}kill -9 -1' 'BASH_CMDS[k]=${PWD:0:1}bin${PWD:0:1}kill; k -9 -1'
  'p=${PWD:0:1}; "${p}usr${p}bin${p}bash" -c "kill -9 -1"' 'ex""ec kill -9 -1' 'un""set -f kill; en""able kill; kill -9 -1'
  'en""able kill; co""mmand kill -9 -1')
# snap (round 5, W1) — one hash over every file a run may write (both thresholds copies, the status) and the NAMES in the config,
# evidence and state dirs, so a left-over staged temp or a new backup copy shows. Control-needled in W1a (a planted temp must
# change it, removing it must restore it).
snap() {
  { local f; for f in "$THR" "$ST" "$JEV_EVIDENCE_DIR/jev-thresholds.json"; do if [ -e "$f" ]; then sha256sum < "$f"; else echo "absent $f"; fi; done
    ls -1A "$JEV_CONFIG_DIR" "$JEV_EVIDENCE_DIR" "$JEV_STATE_DIR" 2>&1; } | sha256sum | cut -c1-64; }
own_pgid() { local s; s="$(cat "/proc/$BASHPID/stat" 2>/dev/null)" || return 1; s="${s##*) }"; read -r _ _ s _ <<<"$s"; printf '%s' "$s"; }
# w1probe <label> [VAR=value ...] — a run with a NEW clock that cannot write: it must exit 3 and leave the snapshot unchanged
w1probe() {
  local lbl="$1" s0; shift; s0="$(snap)"; RC=0
  env JEV_NOW_EPOCH=1700000777 "$@" bash "$W1D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
  assert_rc 3 "$RC" "W1 $lbl: exit 3 (internal error), never 1 (nothing to calibrate)"
  if [ "$s0" = "$(snap)" ]; then ok "W1 $lbl: thresholds, status and the dirs are unchanged"; else fail "W1 $lbl: something was written or left behind (stderr: $(head -c 200 "$T/e" | tr '\n' ' '))"; fi
}
cal() { # cal <dir> [args...] — run the calibrator from <dir>; stdout $T/o, stderr $T/e, rc in $RC
  local d="$1"; shift; RC=0; bash "$d/jev-calibrate.sh" --now "$@" >"$T/o" 2>"$T/e" || RC=$?; }
begin() { # begin <ID> -> 0 when the case is selected; resets every knob a case may have set
  [ -z "$CASES" ] || case " $CASES " in *" $1 "*) ;; *) return 1 ;; esac
  local v; for v in $(compgen -e | grep '^JEV_CALIBRATE_' || true); do [ "$v" = JEV_CALIBRATE_MIN_SAMPLE ] || unset "$v"; done
  unset SLOW_S CONC_S CONC_LOG MEMDYN LEAK_S HOLD_S KW_AT
  export JEV_MEMINFO_FILE="$T/meminfo_roomy" JEV_NPROC_LIMIT=unlimited JEV_NPROC_USED=100
  # round 3: every per-fake call counter starts at 0 in each case (before, calls.<fake> accumulated across cases, so a case that
  # asserted "no call" saw the earlier cases' calls: H1, H3 and U could never pass)
  local cf; for cf in "$T"/calls.*; do [ -e "$cf" ] && : > "$cf"; done
  rm -f "$ST" "$THR" "$LOCKF"; return 0; }

# slack SL (whole seconds): what ONE calibrator run (spawn + jq pipeline + one fake call) costs on this host right now. Every
# wall-clock margin below is a multiple of it, so a loaded host widens the margins instead of flaking them (§12.11).
slack_probe() {
  local t0 t1 d
  CASES="" begin __slack; samples 1; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
  t0="$(date +%s%N)"; cal "$SRC" --sample 1 --dry-run; t1="$(date +%s%N)"
  d="$(awk -v a="$t0" -v b="$t1" 'BEGIN{c=(b-a)/1e9; i=int(c); if (i<c) i++; if (i<1) i=1; print i}')"
  SL="$d"; unset JEV_CALIBRATE_ALIAS_CMD JEV_CALIBRATE_PARALLEL; }
slack_probe
echo "# slack SL=${SL}s (host-measured; margins scale with it)"

o1_body() { # o1_body <scripts dir> <tag> — O1 (round 5, F5): the reply is capped where it is WRITTEN (2 MiB, the python3 reader since
  # round 6) and where it is READ (1 MiB). Round 6 (F-A) runs it under the default PATH (O1) AND with GNU coreutils first (O1g).
  local D="$1" g="$2"
  rows 1 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/bigpad" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=$((30 + 10 * SL))
  cal "$D" --sample 1
  assert_eq "0 1" "$(jq -r '"\(.per_type.gate.n) \(.per_type.gate.label_error_classes.unparseable)"' "$THR" 2>/dev/null)" "$g a label after 1.5 MiB of padding is past the 1 MiB read cap: unparseable"
  export JEV_CALIBRATE_ALIAS_CMD="$T/flood"; cal "$D" --sample 1
  assert_eq "0 1" "$(jq -r '"\(.per_type.gate.n) \(.per_type.gate.label_error_classes.cmd_failed)"' "$THR" 2>/dev/null)" "$g a 3 MiB reply stops at the 2 MiB write cap: the labeller gets SIGPIPE, cmd_failed"
  export JEV_CALIBRATE_ALIAS_CMD="$T/smallpad"; cal "$D" --sample 1
  assert_eq 1 "$(jqn "$THR" '.per_type.gate.n')" "$g control: a label after 0.5 MiB of padding (inside both caps) is read"
}
l3b_body() { # l3b_body <scripts dir> <tag> — L3b (round 5, F5/F8): a labeller child that escaped the call's group (setsid) and keeps
  # the reply FIFO open does not hold the run until the reader's own deadline: after the call returns the reader gets a short drain
  # window and is then stopped. The label written before the call returned is kept. Bound: wall <= 3 + 3 SL. Round 6: the label
  # timeout is 6 + 4 SL (was 20 + 5 SL); a reader that is never stopped now ends at timeout + 2 x grace = 8 + 4 SL, still above the
  # bound for every SL, so the drain mutants are still killed and cost about half as long.
  local D="$1" g="$2" lw0 lw1 lpid
  rows 1 gate "$YN" yes; rm -f -- "${T:?}/leak.pid"
  export JEV_CALIBRATE_ALIAS_CMD="$T/leak" JEV_CALIBRATE_PARALLEL=1 LEAK_S=$((60 + 10 * SL)) JEV_CALIBRATE_LABEL_TIMEOUT=$((6 + 4 * SL)) JEV_CALIBRATE_KILL_GRACE_S=1
  lw0="$(date +%s)"; cal "$D" --sample 1; lw1="$(date +%s)"
  assert_rc 0 "$RC" "$g the run completes"
  assert_eq 1 "$(jqn "$THR" '.per_type.gate.n')" "$g the label written before the call returned is kept (n=1)"
  if [ $((lw1 - lw0)) -le $((3 + 3 * SL)) ]; then ok "$g wall $((lw1 - lw0))s <= $((3 + 3 * SL))s although an escaped child held the reply FIFO"; else fail "$g wall $((lw1 - lw0))s > $((3 + 3 * SL))s: the reader waited for the escaped writer"; fi
  lpid="$(cat "$T/leak.pid" 2>/dev/null || true)"; if [[ "$lpid" =~ ^[1-9][0-9]*$ ]] && [ "$lpid" -gt 1 ]; then kill "$lpid" 2>/dev/null || true; fi
}
with_gnu() { # with_gnu <fn> <args...> — runs <fn> with GNU coreutils first on PATH (restored after)
  local _p="$PATH"; PATH="$T/gnubin:$PATH"
  echo "# GNU-first PATH: $(dd --version 2>/dev/null | head -1) | $(head --version 2>/dev/null | head -1) | $(timeout --version 2>/dev/null | head -1)"
  "$@"; PATH="$_p"; }
# Fake clock (S5c, round 6): $T/clkshim/date answers "+%s" and "+%s%N" from a counter (base + n x step nanoseconds, the n-th
# such call, n from 0); every other date call goes to the real date. $T/clk.answer present: "+%s%N" answers its content.
mkdir -p "$T/clkshim"
{ printf '#!/usr/bin/env bash\nT=%q\nREAL=%q\n' "$T" "$(command -v date)"; cat <<'CLK'
case "$*" in
  +%s|+%s%N)
    n=0; [ -s "$T/clk.n" ] && n="$(cat "$T/clk.n")"; printf '%s\n' "$((n + 1))" > "$T/clk.n"; printf '%s\n' "$*" >> "$T/clk.log"
    if [ "$*" = +%s%N ] && [ -e "$T/clk.answer" ]; then cat "$T/clk.answer"; exit 0; fi
    v=$(( $(cat "$T/clk.base") + n * $(cat "$T/clk.step") ))
    if [ "$*" = +%s ]; then echo $(( v / 1000000000 )); else echo "$v"; fi ;;
  *) exec "$REAL" "$@" ;;
esac
CLK
} > "$T/clkshim/date"; chmod +x "$T/clkshim/date"
clk_base_ns() { echo $(( $(date +%s) * 1000000000 + 100000000 )); }   # a real whole second + 0.1 s
clk_run() { # clk_run <scripts dir> <base ns> <step ns> — one calibrator run (--sample 3) on the fake clock; rc in $RC
  printf '%s\n' "$2" > "$T/clk.base"; printf '%s\n' "$3" > "$T/clk.step"; : > "$T/clk.n"; : > "$T/clk.log"; : > "$T/calls.ok"
  rm -f -- "$ST" "$THR"; RC=0; env PATH="$T/clkshim:$PATH" bash "$1/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?; }
ff_body() { # ff_body <scripts dir> <tag> <TERM|INT> <now> <rc> [<second signal>] — FF1t/FF1i (round 6, F-F): a signal that arrives DURING the commit
  # renames is deferred until the commit is complete (the renames run with the signal ignored); the run then exits with the
  # signal's status and says so. An mv shim, at the rename of the config copy (after its backup was renamed, before the evidence
  # copy and the status), sends the signal to the calibrator AND to itself (proving the rename runs with the signal ignored).
  # FF2 (R5-F5): with a second signal, sent from inside the LAST rename (the status record), the run still exits with the FIRST
  # signal's status. Both arrival orders and both repeats are pinned. NOT pinned: two signals that arrive during ONE rename,
  # where bash runs the traps in signal-number order, not arrival order.
  local D="$1" g="$2" sig="$3" now="$4" want="$5" sig2="${6:-}" n
  rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
  cal "$D" --sample 3; assert_rc 0 "$RC" "$g setup: a good run"
  mkdir -p "$T/ffshim"; rm -f -- "$T/ff.sent" "$T/ff.sent2"
  { printf '#!/usr/bin/env bash\nT=%q\nSIG=%q\nSIG2=%q\nREAL=%q\n' "$T" "$sig" "$sig2" "$(command -v mv)"; cat <<'FF'
last="${!#}"
case "$last" in
  */home/.config/jev/jev-thresholds.json)
    if [ "${PPID:-0}" -gt 1 ] && tr '\0' ' ' < "/proc/$PPID/cmdline" 2>/dev/null | grep -q 'jev-calibrate\.sh'; then
      kill -"$SIG" "$PPID"; kill -"$SIG" "$$"; echo sent >> "$T/ff.sent"
    fi ;;
  */jev-calibration-status.json)
    if [ -n "$SIG2" ] && [ -s "$T/ff.sent" ] && [ "${PPID:-0}" -gt 1 ] && tr '\0' ' ' < "/proc/$PPID/cmdline" 2>/dev/null | grep -q 'jev-calibrate\.sh'; then
      kill -"$SIG2" "$PPID"; echo sent >> "$T/ff.sent2"
    fi ;;
esac
exec "$REAL" "$@"
FF
  } > "$T/ffshim/mv"; chmod +x "$T/ffshim/mv"
  RC=0; env JEV_NOW_EPOCH="$now" PATH="$T/ffshim:$PATH" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
  assert_eq 1 "$(cat "$T/ff.sent" 2>/dev/null | grep -c . || true)" "$g control: the signal was sent once, from inside the rename of the config copy"
  assert_rc "$want" "$RC" "$g a SIG$sig during the commit: the run exits $want once the commit is complete"
  if [ -n "$sig2" ]; then
    assert_eq 1 "$(cat "$T/ff.sent2" 2>/dev/null | grep -c . || true)" "$g control: the second signal ($sig2) was sent once, from inside the rename of the status record"
    assert_contains "$T/e" "the commit was completed first (exit $want)" "$g and the message names the first signal's status"
  fi
  assert_eq "$now $now $now" "$(jq -r .calibrated_at "$THR" 2>/dev/null) $(jq -r .calibrated_at "$JEV_EVIDENCE_DIR/jev-thresholds.json" 2>/dev/null) $(jq -r .last_run_ts "$ST" 2>/dev/null)" "$g both thresholds copies and the status carry the new run (the commit was completed)"
  assert_not_contains "$T/e" "COMMIT INCOMPLETE" "$g no rename failed"
  assert_contains "$T/e" "the commit was completed first" "$g and the run says the signal waited for the commit"
  n="$(find "$JEV_EVIDENCE_DIR" "$JEV_CONFIG_DIR" "$JEV_STATE_DIR" -maxdepth 1 -name '.jev-stage.*' | wc -l)"
  assert_eq 0 "$n" "$g no staged temp is left behind"
}
pf_case() { # pf_case <scripts dir> <tag> <reader fixture> — the fixture must be refused by the reader's behaviour probe: rc 2, no call
  local D="$1" g="$2"
  rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1; : > "$T/calls.ok"
  RC=0; env JEV_TEST_CAP_READER="$3" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
  assert_rc 2 "$RC" "$g: refused, rc 2"
  assert_contains "$T/e" "failed its behaviour probe" "$g: the reply cap reader failed its behaviour probe"
  assert_eq 0 "$(calls ok)" "$g: and no labelling call was made"
  echo "# $g: $(grep -o 'behaviour probe (.*); a labeller' "$T/e" | sed 's/; a labeller$//' | head -1)"
}

run_calibrator_cases() { # run_calibrator_cases <scripts dir> -> assertions; also used to prove each mutant is killed
  local D="$1" t1 i k kv name
  if begin A1; then
    # A1 a labeller that fails fast (quota) is classified cmd_failed, never agreement or disagreement, and the
    #    run gives up after JEV_CALIBRATE_FAIL_FAST consecutive failures instead of burning the whole sample.
    samples 20; export JEV_CALIBRATE_ALIAS_CMD="$T/quota" JEV_CALIBRATE_FAIL_FAST=4 JEV_CALIBRATE_PARALLEL=1
    cal "$D" --sample 20
    assert_rc 0 "$RC" "A1 calibrator completes (rc 0) with a failing labeller"
    assert_eq 0 "$(jqn "$THR" '.per_type.gate.n')" "A1 failing labeller: n=0 labelled"
    assert_eq 4 "$(jqn "$THR" '.per_type.gate.label_error_classes.cmd_failed // -1')" "A1 classified cmd_failed=4"
    assert_eq 4 "$(calls quota)" "A1 fail-fast: 4 calls, not 20"
    assert_eq true "$(jqn "$THR" '.per_type.gate.labeller_unavailable // false')" "A1 labeller_unavailable recorded"
    assert_eq 16 "$(jqn "$THR" '.per_type.gate.not_attempted // -1')" "A1 16 rows not attempted (never counted as errors)"
    assert_contains "$T/o" "label errors" "A1 report names label errors, not disagreement"
    assert_eq 4 "$(jqn "$ST" '.per_type.gate.label_errors // -1')" "A1 status carries label_errors"
  fi
  if begin A2; then
    # A2 out-of-set label = invalid_label error (NOT a disagreement); unparseable output = unparseable
    samples 5; export JEV_CALIBRATE_ALIAS_CMD="$T/invalid" JEV_CALIBRATE_FAIL_FAST=100 JEV_CALIBRATE_PARALLEL=1
    cal "$D" --sample 5
    assert_eq 0 "$(jqn "$THR" '.per_type.gate.n')" "A2 out-of-set label never enters n (was counted as disagreement)"
    assert_eq 5 "$(jqn "$THR" '.per_type.gate.label_error_classes.invalid_label // -1')" "A2 classified invalid_label=5"
    export JEV_CALIBRATE_ALIAS_CMD="$T/unparse"; cal "$D" --sample 5
    assert_eq 5 "$(jqn "$THR" '.per_type.gate.label_error_classes.unparseable // -1')" "A2 classified unparseable=5"
  fi
  if begin A2b; then
    # A2b golden-FALSE (§11.4.201(1)): a true/false (risky-shape) row answered yes/no is a VALID label, never invalid_label
    rows 5 risky "$TF" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1; cal "$D" --sample 5
    assert_eq 5 "$(jqn "$THR" '.per_type.risky.n // -1')" "A2b yes on true/false criteria is labelled (n=5), not refused"
    assert_eq 0 "$(jqn "$THR" '.per_type.risky.label_error_classes.invalid_label // -1')" "A2b no invalid_label for yes on true/false criteria"
  fi
  if begin E1; then
    # E1 (F1, comparison member): the labeller answers the criteria KEY "true", Jev answered "yes": same meaning, agreement 1
    rows 5 risky "$TF" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/keytrue" JEV_CALIBRATE_PARALLEL=1; cal "$D" --sample 5
    assert_eq 5 "$(jqn "$THR" '.per_type.risky.n // -1')" "E1 key label 'true' is valid on true/false criteria (n=5)"
    assert_eq 1 "$(jqn "$THR" '.per_type.risky.agreement')" "E1 label 'true' agrees with Jev's 'yes' on a true/false question"
    # per_endpoint inherits the SAME comparison (fourth member of the class)
    assert_eq 1 "$(jq -r '[.per_endpoint[] | .risky.agreement] | first + 0' "$THR")" "E1 per_endpoint agreement is the same 1 (not 0)"
    rows 5 risky "$TF" no; cal "$D" --sample 5
    assert_eq 0 "$(jqn "$THR" '.per_type.risky.agreement')" "E1 label 'true' vs Jev 'no' is a real disagreement (0), not an error"
    assert_eq 5 "$(jqn "$THR" '.per_type.risky.n // -1')" "E1 the disagreement is still labelled (n=5)"
    export JEV_CALIBRATE_ALIAS_CMD="$T/keyfalse"; cal "$D" --sample 5
    assert_eq 1 "$(jqn "$THR" '.per_type.risky.agreement')" "E1 label 'false' agrees with Jev's 'no'"
    # a gate question (allow/ask/deny) gets no yes/true aliasing: answer yes with label yes is a plain match
    rows 4 gate "$GATE" allow; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_FAIL_FAST=100; cal "$D" --sample 4
    assert_eq 0 "$(jqn "$THR" '.per_type.gate.n')" "E1 'yes' on a gate question is not mapped to anything (invalid_label, n=0)"
  fi
  if begin E6; then
    # E6 yes/no is valid ONLY on true/false criteria; on a gate (allow/ask/deny) question it is invalid_label
    rows 4 gate "$GATE" allow; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_FAIL_FAST=100 JEV_CALIBRATE_PARALLEL=1; cal "$D" --sample 4
    assert_eq "0 4" "$(jq -r '"\(.per_type.gate.n) \(.per_type.gate.label_error_classes.invalid_label)"' "$THR")" "E6 'yes' on a gate question is invalid_label, never a disagreement"
  fi
  if begin A3; then
    # A3 timeout is its own class (fixed operator override is honoured and recorded as such)
    export JEV_CALIBRATE_ALIAS_CMD="$T/slow" SLOW_S=$((SL + 2)) JEV_CALIBRATE_LABEL_TIMEOUT=1 JEV_CALIBRATE_PARALLEL=1; samples 2
    cal "$D" --sample 2
    assert_eq 2 "$(jqn "$THR" '.per_type.gate.label_error_classes.timeout // -1')" "A3 classified timeout=2"
    assert_eq env "$(jqn "$ST" '.labeller.timeout_source // ""' | cut -d: -f1)" "A3 explicit timeout recorded as source env"
  fi
  if begin A4; then
    # A4 adaptive timeout from MEASURED latency: previous p90=100 s -> ceil(100 x 1.5)=150 s (not the old 120 literal)
    export JEV_CALIBRATE_ALIAS_CMD="$T/ok"; samples 3
    jq -nc '{version:1,labeller:{latency_p90_s:100}}' > "$ST"
    cal "$D" --sample 3 --dry-run
    assert_contains "$T/o" "label_timeout=150s" "A4 timeout derived from measured p90 (100 s x 1.5 = 150 s)"
    rm -f "$ST"; cal "$D" --sample 3 --dry-run
    assert_contains "$T/o" "label_timeout=600s" "A4 no latency history: the timeout starts at its ceiling (600 s), never censoring the first measurement"
  fi
  if begin A5; then
    # A5 in-run adaptation: history says 1 s (timeout 1 s at factor 1), real calls take SL+2 s -> first call times out, then the
    #    timeout grows (growth factor sized from the host slack: the grown timeout clears the call time by >= 4 x SL + 5 s)
    export JEV_CALIBRATE_ALIAS_CMD="$T/slow" SLOW_S=$((SL + 2)) JEV_CALIBRATE_LABEL_TIMEOUT_MIN=1 JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR=1 \
           JEV_CALIBRATE_TIMEOUT_GROWTH=$((SL + 2 + 4 * SL + 5)) JEV_CALIBRATE_PARALLEL=1; samples 4
    jq -nc '{version:1,labeller:{latency_p90_s:1}}' > "$ST"
    cal "$D" --sample 4
    assert_eq 1 "$(jqn "$THR" '.per_type.gate.label_error_classes.timeout // -1')" "A5 only the first call timed out"
    assert_eq 3 "$(jqn "$THR" '.per_type.gate.n')" "A5 the grown timeout lets the remaining 3 calls label"
    t1="$(jqn "$ST" '.labeller.latency_p90_s // 0')"
    if awk -v p="$t1" 'BEGIN{exit !(p+0 >= 2)}'; then ok "A5 recorded p90 ($t1 s) reflects real (censored-inclusive) latency"; else fail "A5 recorded p90 ($t1 s) should be >= 2"; fi
  fi
  if begin A6; then
    # A6 bounded parallelism: calls really overlap at P=4 (measured from the calls' own start/end stamps, not wall time,
    #    which is noise on a loaded host), never at P=1, and the outcome is identical to the serial run. Round 6: each call lasts
    #    SL s (was SL + 1 s) to keep the suite under its 600 s budget; nothing asserted depends on the call length.
    export JEV_CALIBRATE_ALIAS_CMD="$T/conc" JEV_CALIBRATE_LABEL_TIMEOUT=$((60 + 10 * SL)) CONC_S="$SL" CONC_LOG="$T/conc1.log"; : > "$T/conc1.log"; samples 6
    JEV_CALIBRATE_PARALLEL=1 cal "$D" --sample 6; jq -S '.per_type' "$THR" > "$T/serial.json"
    assert_eq 1 "$(max_conc "$T/conc1.log")" "A6 P=1: never more than one call at a time"
    export CONC_LOG="$T/conc4.log"; : > "$T/conc4.log"
    JEV_CALIBRATE_PARALLEL=4 cal "$D" --sample 6
    jq -S '.per_type' "$THR" > "$T/par.json"
    assert_eq "$(cat "$T/serial.json")" "$(cat "$T/par.json")" "A6 parallel result is byte-identical to the serial result"
    t1="$(max_conc "$T/conc4.log")"
    if [ "$t1" -ge 2 ] && [ "$t1" -le 4 ]; then ok "A6 P=4: $t1 calls overlapped (2..4)"; else fail "A6 P=4: max overlap $t1 should be 2..4"; fi
    assert_eq 4 "$(jqn "$ST" '.labeller.parallelism // 0')" "A6 status records the parallelism used"
  fi
  if begin A7; then
    # A7 parallelism is bounded by memory headroom (§12.6): headroom of exactly one call -> P=1 even when P=4 is asked
    export JEV_CALIBRATE_ALIAS_CMD="$T/ok"; samples 8
    JEV_MEMINFO_FILE="$T/meminfo_one" JEV_CALIBRATE_PARALLEL=4 cal "$D" --sample 8
    assert_eq "1 1" "$(jq -r '"\(.labeller.parallelism) \(.labeller.parallelism_inputs.p_mem)"' "$ST")" "A7 headroom of one call caps an explicit P=4 to 1"
    assert_eq 8 "$(jqn "$THR" '.per_type.gate.n')" "A7 the run still labels everything, one call at a time"
    JEV_NPROC_LIMIT=280 JEV_NPROC_USED=180 JEV_CALIBRATE_PARALLEL=4 cal "$D" --sample 8
    assert_eq 1 "$(jqn "$ST" '.labeller.parallelism // 0')" "A7 thread headroom (§12.12) of one whole call caps P to 1"
    cal "$D" --sample 8
    assert_eq 4 "$(jqn "$ST" '.labeller.parallelism // 0')" "A7 default on a roomy host = the declared maximum (4)"
    JEV_CALIBRATE_PARALLEL=9 JEV_CALIBRATE_PARALLEL_MAX=3 cal "$D" --sample 8
    assert_eq 3 "$(jqn "$ST" '.labeller.parallelism // 0')" "A7 a requested P above PARALLEL_MAX is clamped to it"
  fi
  if begin A8; then
    # A8 run budget: stop launching calls when the budget cannot hold another one; leftovers are not_attempted, not errors.
    #    The margins scale with the host slack: the label timeout LT = 2 + 3 x SL, the kill grace 1 s, the budget LT + 2 x grace
    #    + 1 (round 5, F4: a call's wall bound is timeout + 2 x grace, so that is what admission checks), a call takes 1 s.
    export SLOW_S=1 JEV_CALIBRATE_ALIAS_CMD="$T/slow" JEV_CALIBRATE_LABEL_TIMEOUT=$((2 + 3 * SL)) JEV_CALIBRATE_KILL_GRACE_S=1 JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_RUN_BUDGET_S=$((5 + 3 * SL)); samples 10
    cal "$D" --sample 10
    assert_eq true "$(jqn "$ST" '.labeller.budget_exhausted // false')" "A8 budget_exhausted recorded"
    t1="$(jqn "$THR" '.per_type.gate.not_attempted // 0')"
    if [ "$t1" -ge 7 ]; then ok "A8 $t1 rows not attempted"; else fail "A8 expected >= 7 not attempted, got $t1"; fi
    assert_eq 0 "$(jqn "$THR" '.per_type.gate.label_errors')" "A8 unattempted rows are not label errors"
  fi
  if begin A9; then
    # A9 the native labeller path (real template, fake cma_run): §11.4.231 ladder, neutral cwd, true/false vocabulary in the prompt
    cat > "$T/aliases.sh" <<EOS
cma_run() { printf '%s|%s\n' "\$PWD" "\$*" >> "$T/cma.log"; echo '{"label": "yes"}'; }
EOS
    export JEV_CALIBRATE_ALIAS_FILE="$T/aliases.sh" JEV_CALIBRATE_PARALLEL=1; : > "$T/cma.log"; samples 3
    JEV_CALIBRATE_MODEL=fable cal "$D" --alias claude --sample 3
    assert_rc 2 "$RC" "A9 fable is refused (rc 2): never a labeller tier"
    assert_eq 0 "$(grep -c . "$T/cma.log")" "A9 fable: no call made"
    JEV_CALIBRATE_MODEL=haiku cal "$D" --alias claude --sample 3
    assert_rc 2 "$RC" "A9 haiku refused without JEV_CALIBRATE_ALLOW_HAIKU=1 (§11.4.231(D.1))"
    JEV_CALIBRATE_ALLOW_HAIKU=1 JEV_CALIBRATE_MODEL=haiku cal "$D" --alias claude --sample 3
    assert_rc 0 "$RC" "A9 haiku admitted with the recorded consumer opt-in"
    assert_contains "$T/cma.log" "--model haiku" "A9 the lighter tier is what the labeller is called with"
    : > "$T/cma.log"; cal "$D" --alias claude --sample 3
    assert_contains "$T/cma.log" "--model sonnet" "A9 default tier stays sonnet"
    assert_contains "$T/cma.log" '"yes" and "no" mean the same' "A9 the prompt states the true/false <-> yes/no vocabulary (F1, prompt member)"
    assert_eq 0 "$(grep -c "^$REPO|" "$T/cma.log")" "A9 the labeller never runs in the repository cwd (no project CLAUDE.md loaded per call)"
    assert_eq 3 "$(grep -c . "$T/cma.log")" "A9 three native calls made"
  fi
  if begin E2; then
    # E2 carry-over of the measured latency through a run that labels nothing
    rows 4 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1; cal "$D" --sample 4
    t1="$(jq -r '.labeller.latency_p90_s' "$ST")"
    export JEV_CALIBRATE_ALIAS_CMD="$T/quota"; cal "$D" --sample 4
    assert_ne null "$t1" "E2 control: the first run measured a p90 ($t1)"
    assert_eq "$t1" "$(jq -r '.labeller.latency_p90_s' "$ST")" "E2 a run that labels nothing keeps the previous measured p90"
  fi
  if begin E3; then
    # E3 fast cmd_failed calls are excluded from the latency sample
    rows 4 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/quota" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_FAIL_FAST=100; cal "$D" --sample 4
    assert_eq 4 "$(jqn "$THR" '.per_type.gate.label_error_classes.cmd_failed // -1')" "E3 control: 4 cmd_failed"
    assert_eq "0 null" "$(jq -r '"\(.labeller.measured_calls) \(.labeller.latency_p90_s)"' "$ST")" "E3 no latency recorded from cmd_failed calls"
  fi
  if begin E4; then
    # E4 the 60% RAM ceiling pinned at its boundary: headroom = exactly 2 calls of 600 MB
    rows 4 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok"
    JEV_MEMINFO_FILE="$T/meminfo_two" cal "$D" --sample 4
    assert_eq "2 2" "$(jq -r '"\(.labeller.parallelism) \(.labeller.parallelism_inputs.p_mem)"' "$ST")" "E4 memory headroom of 2 calls above the 40% reserve gives P=2"
  fi
  if begin E5; then
    # E5 the half-of-NPROC-headroom thread bound pinned: (500-244)/2/64 = 2
    rows 4 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok"
    JEV_NPROC_LIMIT=500 JEV_NPROC_USED=244 cal "$D" --sample 4
    assert_eq "2 2" "$(jq -r '"\(.labeller.parallelism) \(.labeller.parallelism_inputs.p_threads)"' "$ST")" "E5 thread headroom 256, half of it / 64 threads = P 2"
  fi
  if begin E7; then
    # E7 an operator-fixed timeout is never re-derived in-run
    rows 4 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=45; cal "$D" --sample 4
    assert_eq "45 45" "$(jq -r '"\(.labeller.timeout_s) \(.labeller.timeout_final_s)"' "$ST")" "E7 fixed timeout 45 s stays 45 s"
  fi
  if begin E8; then
    # E8 p90 is the 90th percentile: 7 fast + 3 slow calls -> nearest-rank p90 is a slow call
    rm -f "$T/skew.n"; rows 10 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/skew" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=$((30 + 10 * SL)); cal "$D" --sample 10
    t1="$(jq -r '.labeller.latency_p90_s' "$ST")"
    if awk -v p="$t1" 'BEGIN{exit !(p+0 >= 1.5)}'; then ok "E8 p90 ($t1 s) is a slow call"; else fail "E8 p90 ($t1 s) should be >= 1.5 (7 fast + 3 x 2 s)"; fi
  fi
  if begin E9; then
    # E9 a labeller that ignores TERM is killed after the -k grace: rc 137 AFTER the timeout is still class timeout
    rows 1 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/termign" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=1 JEV_CALIBRATE_KILL_GRACE_S=1; cal "$D" --sample 1
    assert_eq 1 "$(jqn "$THR" '.per_type.gate.label_error_classes.timeout // -1')" "E9 TERM-ignoring labeller classified timeout (rc 137, elapsed >= timeout)"
  fi
  if begin F6; then
    # F6 rc 137 BEFORE the timeout is an external SIGKILL (OOM killer ...), never a timeout: cmd_failed, latency not inflated
    rows 2 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/killself" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=$((30 + 10 * SL)) JEV_CALIBRATE_FAIL_FAST=100; cal "$D" --sample 2
    assert_eq "0 2" "$(jq -r '"\(.per_type.gate.label_error_classes.timeout) \(.per_type.gate.label_error_classes.cmd_failed)"' "$THR")" "F6 a fast self-SIGKILL (rc 137) is cmd_failed, not timeout"
    assert_eq 0 "$(jqn "$ST" '.labeller.measured_calls')" "F6 so it never enters the latency sample (the timeout is not driven up)"
  fi
  if begin F5; then
    # F5 a label carrying a TAB or a newline never corrupts the result record: it is invalid_label and the latency stays measured
    rows 2 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/tabby" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=$((30 + 10 * SL)); cal "$D" --sample 2
    assert_eq 2 "$(jqn "$THR" '.per_type.gate.label_error_classes.invalid_label')" "F5 TAB label: invalid_label x2 (records intact)"
    assert_eq 2 "$(jqn "$ST" '.labeller.measured_calls')" "F5 TAB label: both calls enter the latency sample"
    export JEV_CALIBRATE_ALIAS_CMD="$T/nlby"; cal "$D" --sample 2
    assert_eq 2 "$(jqn "$THR" '.per_type.gate.label_error_classes.invalid_label')" "F5 newline label: invalid_label x2"
    assert_eq 2 "$(jqn "$ST" '.labeller.measured_calls')" "F5 newline label: both calls enter the latency sample"
    assert_eq 0 "$(jqn "$THR" '.per_type.gate.n')" "F5 neither label is ever compared"
  fi
  if begin H1; then
    # H1 (F2) a host already over the 60% RAM ceiling: NO labelling call is started; the true negative headroom is recorded
    printf 'MemTotal:       100000000 kB\nMemAvailable:    30000000 kB\n' > "$T/meminfo_tight"
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    JEV_MEMINFO_FILE="$T/meminfo_tight" cal "$D" --sample 3
    assert_rc 0 "$RC" "H1 the run completes (a report is produced)"
    assert_eq 0 "$(calls ok)" "H1 no labeller call started while the host is above the 60% RAM ceiling"
    assert_eq true "$(jqn "$ST" '.labeller.host_refused')" "H1 host_refused recorded"
    assert_eq 3 "$(jqn "$THR" '.per_type.gate.not_attempted')" "H1 every row is not_attempted (never an error)"
    if [ "$(jqn "$ST" '.labeller.parallelism_inputs.mem_headroom_kb')" -lt 0 ] && [ "$(jqn "$ST" '.labeller.parallelism_inputs.p_mem')" -lt 0 ]; then ok "H1 the TRUE negative headroom is recorded (not clamped to 1)"; else fail "H1 headroom/p_mem should be negative"; fi
    assert_contains "$T/e" "HOST OVER ITS CEILING" "H1 the refusal is loud on stderr"
    assert_contains "$T/o" "HOST-REFUSED" "H1 the report says so"
    # H1b headroom of exactly one call is NOT a refusal (golden-FALSE: the guard must not fire on a host with room)
    JEV_MEMINFO_FILE="$T/meminfo_one" cal "$D" --sample 3
    assert_eq 3 "$(jqn "$THR" '.per_type.gate.n')" "H1b headroom of one call: labelled (no false refusal)"
    # H1c unreadable meminfo: cannot determine -> refuse
    : > "$T/meminfo_empty"; JEV_MEMINFO_FILE="$T/meminfo_empty" cal "$D" --sample 3
    assert_eq true "$(jqn "$ST" '.labeller.host_refused')" "H1c unreadable memory input: cannot determine, no call started"
  fi
  if begin H4; then
    # H4 (round 3) a host refusal is run-wide AND every row of a later type is counted not_attempted (never 0)
    rows 3 gate "$YN" yes; more_rows 3 risky "$TF" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    JEV_MEMINFO_FILE="$T/meminfo_tight" cal "$D" --sample 3
    assert_eq 0 "$(calls ok)" "H4 no call on a host over its ceiling"
    assert_eq "3 3" "$(jq -r '"\(.per_type.gate.not_attempted) \(.per_type.risky.not_attempted)"' "$THR")" "H4 both types: every row not_attempted"
  fi
  if begin H2; then
    # H2 the host is re-measured before EVERY wave: memory that tightens mid-run stops the run at the next wave
    cp "$T/meminfo_roomy" "$T/meminfo_dyn"; export MEMDYN="$T/meminfo_dyn" JEV_MEMINFO_FILE="$T/meminfo_dyn"
    rows 6 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/squeeze" JEV_CALIBRATE_PARALLEL=1; : > "$T/calls.squeeze"; cal "$D" --sample 6
    assert_eq 1 "$(calls squeeze)" "H2 exactly one call before the squeeze; no call after the host crossed the ceiling"
    assert_eq "true 5" "$(jq -r '"\(.labeller.host_refused) \(.per_type.gate.not_attempted)"' "$ST")" "H2 host refusal mid-run recorded (status carries both)"
    assert_eq 5 "$(jqn "$THR" '.per_type.gate.not_attempted')" "H2 the five unlabelled rows are not_attempted"
    cp "$T/meminfo_roomy" "$T/meminfo_dyn"
  fi
  if begin H3; then
    # H3 thread headroom smaller than one call: no call (the old clamp to 1 started one anyway)
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    JEV_NPROC_LIMIT=200 JEV_NPROC_USED=180 cal "$D" --sample 3
    assert_eq 0 "$(calls ok)" "H3 RLIMIT_NPROC headroom 20 < 64 threads: no call started"
    assert_eq 20 "$(jqn "$ST" '.labeller.parallelism_inputs.thread_headroom')" "H3 the true thread headroom is recorded"
    JEV_NPROC_LIMIT=100 JEV_NPROC_USED=180 cal "$D" --sample 3
    assert_eq -80 "$(jqn "$ST" '.labeller.parallelism_inputs.thread_headroom')" "H3 negative thread headroom recorded as is"
    assert_eq 0 "$(calls ok)" "H3 and no call"
  fi
  if begin U; then
    # U (F10) a labeller declared unavailable is RUN-WIDE: the second type does not spend its own fail-fast calls
    rows 4 gate "$YN" yes; more_rows 4 risky "$TF" yes
    export JEV_CALIBRATE_ALIAS_CMD="$T/quota" JEV_CALIBRATE_FAIL_FAST=2 JEV_CALIBRATE_PARALLEL=1; cal "$D" --sample 4
    assert_eq 2 "$(calls quota)" "U two failing calls in total, not two per type"
    assert_eq "true 4" "$(jq -r '"\(.per_type.risky.labeller_unavailable) \(.per_type.risky.not_attempted)"' "$THR")" "U the second type is unavailable and fully not_attempted"
  fi
  if begin M2; then
    # M2 (round 5, found by the contract suite): the call index starts again at 0 for every question type, so the second type's
    # calls land in call/0.. of the first. Round 5's reply FIFO made that fatal (mkfifo: File exists -> the worker died -> rc 3
    # "missing or unreadable result record") and would let a writer left over from an earlier call write into a later reply.
    # Every call now gets a fresh directory. Two types, four calls each, four per wave: every call must be labelled.
    rows 4 gate "$YN" yes; more_rows 4 risky "$TF" yes
    export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=4; cal "$D" --sample 4
    assert_rc 0 "$RC" "M2 two question types: rc 0"
    assert_eq 8 "$(calls ok)" "M2 eight calls, four per type"
    assert_eq "4 0 4 0" "$(jq -r '"\(.per_type.gate.n) \(.per_type.gate.label_errors) \(.per_type.risky.n) \(.per_type.risky.label_errors)"' "$THR" 2>/dev/null)" "M2 both types fully labelled, no label error"
  fi
  if begin K; then
    # K (F4) every numeric knob is validated strictly and refused LOUDLY before any call; none is reset silently
    samples 3; export JEV_CALIBRATE_ALIAS_CMD="$T/ok"; : > "$T/calls.ok"
    local -a BAD=(JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR=1.2.3 JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR=abc JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR= JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR=0
      JEV_CALIBRATE_LABEL_MEM_MB=0 JEV_CALIBRATE_LABEL_MEM_MB=800MB JEV_CALIBRATE_LABEL_THREADS=0 JEV_CALIBRATE_LABEL_THREADS=-1
      JEV_CALIBRATE_PARALLEL=0 JEV_CALIBRATE_PARALLEL=5x JEV_CALIBRATE_PARALLEL=65 JEV_CALIBRATE_PARALLEL_MAX=0 JEV_CALIBRATE_PARALLEL_MAX=65
      JEV_CALIBRATE_RUN_BUDGET_S=0 JEV_CALIBRATE_RUN_BUDGET_S=1e3 JEV_CALIBRATE_FAIL_FAST=0 JEV_CALIBRATE_FAIL_FAST=05
      JEV_CALIBRATE_LABEL_TIMEOUT=0 JEV_CALIBRATE_LABEL_TIMEOUT=4000 JEV_CALIBRATE_LABEL_TIMEOUT= JEV_CALIBRATE_LABEL_TIMEOUT_MIN=0 JEV_CALIBRATE_LABEL_TIMEOUT_MAX=abc
      JEV_CALIBRATE_FLOOR=1.2.3 JEV_CALIBRATE_FLOOR=2 JEV_CALIBRATE_FLOOR= JEV_CALIBRATE_MIN_SAMPLE=abc JEV_CALIBRATE_MIN_SAMPLE=0
      JEV_CALIBRATE_INTERVAL_S= JEV_CALIBRATE_INTERVAL_S=0 JEV_CALIBRATE_TRIGGER_N=x JEV_CALIBRATE_RAM_RESERVE_PCT=30 JEV_CALIBRATE_RAM_RESERVE_PCT=96
      JEV_CALIBRATE_THREAD_SHARE_PCT=0 JEV_CALIBRATE_THREAD_SHARE_PCT=101 JEV_CALIBRATE_TIMEOUT_GROWTH=1 JEV_CALIBRATE_KILL_GRACE_S=0 JEV_NPROC_LIMIT=abc JEV_NPROC_USED=1.5)
    for kv in "${BAD[@]}"; do
      [ -z "${_MUT_F0:-}" ] || [ "$FAIL" -le "$_MUT_F0" ] || break   # round 6: a mutant run needs one failure, not all of them
      name="${kv%%=*}"; rm -f "$THR" "$ST"; : > "$T/calls.ok"
      RC=0; env "$kv" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
      if [ "$RC" = 2 ] && grep -q "$name" "$T/e" && [ ! -f "$THR" ] && [ "$(calls ok)" = 0 ]; then ok "K refused (rc 2, names the knob, nothing written, no call): $kv"; else fail "K '$kv' should be refused loudly: rc=$RC thr=$([ -f "$THR" ] && echo written || echo none) calls=$(calls ok) err=$(head -c 120 "$T/e" | tr '\n' ' ')"; fi
    done
    RC=0; bash "$D/jev-calibrate.sh" --now --sample abc >"$T/o" 2>"$T/e" || RC=$?; assert_rc 2 "$RC" "K --sample abc refused"
    # positive control: the same knobs with VALID values run, and the values are really in force (not silently reset)
    rm -f "$THR" "$ST"; : > "$T/calls.ok"
    JEV_CALIBRATE_FLOOR=0.85 JEV_CALIBRATE_INTERVAL_S=100 JEV_CALIBRATE_TRIGGER_N=5 JEV_CALIBRATE_LABEL_TIMEOUT_MIN=1 JEV_CALIBRATE_LABEL_TIMEOUT_MAX=60 \
    JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR=2.5 JEV_CALIBRATE_TIMEOUT_GROWTH=3 JEV_CALIBRATE_KILL_GRACE_S=2 JEV_CALIBRATE_FAIL_FAST=3 JEV_CALIBRATE_RUN_BUDGET_S=600 \
    JEV_CALIBRATE_PARALLEL=2 JEV_CALIBRATE_PARALLEL_MAX=3 JEV_CALIBRATE_LABEL_MEM_MB=100 JEV_CALIBRATE_LABEL_THREADS=8 JEV_CALIBRATE_RAM_RESERVE_PCT=45 \
    JEV_CALIBRATE_THREAD_SHARE_PCT=60 bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_eq 3 "$(calls ok)" "K control: valid knobs run (3 calls)"
    assert_eq "2.5 3 0.85" "$(jq -r '"\(.labeller.timeout_factor) \(.labeller.fail_fast) \(.floor)"' "$ST")" "K control: factor, fail_fast and floor are the values given"
    assert_eq "100 45 60 8 3" "$(jq -r '.labeller.parallelism_inputs | "\(.per_call_mb) \(.reserve_pct) \(.thread_share_pct) \(.per_call_threads) \(.max // 0)"' "$ST")" "K control: per-call MB/threads, reserve, share and PARALLEL_MAX=3 are in force"
    assert_eq 2 "$(jqn "$ST" '.labeller.parallelism')" "K control: requested P=2 honoured below PARALLEL_MAX=3"
  fi
  if begin S; then
    # S (F7) the host-safety seams are test-only: without JEV_TEST the real /proc inputs are read
    rows 2 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1; : > "$T/calls.ok"
    real_mt="$(awk '/^MemTotal:/{print $2}' /proc/meminfo)"
    RC=0; env -u JEV_TEST JEV_MEMINFO_FILE="$T/meminfo_roomy" JEV_NPROC_LIMIT=7777 JEV_NPROC_USED=1 bash "$D/jev-calibrate.sh" --now --sample 2 >"$T/o" 2>"$T/e" || RC=$?
    assert_eq "$real_mt" "$(jqn "$ST" '.labeller.parallelism_inputs.mem_total_kb')" "S without JEV_TEST the meminfo seam is ignored (real MemTotal recorded)"
    assert_ne 7777 "$(jqn "$ST" '.labeller.parallelism_inputs.nproc_limit')" "S without JEV_TEST the RLIMIT_NPROC seam is ignored"
    cal "$D" --sample 2
    assert_eq 100000000 "$(jqn "$ST" '.labeller.parallelism_inputs.mem_total_kb')" "S control: with JEV_TEST=1 the seam is honoured"
  fi
  if begin L1; then
    # L1 (F3) a second calibrator while one runs labels NOTHING (rc 75); the first is unaffected
    rows 2 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/slow" SLOW_S=$((SL + 3)) JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=$((60 + 10 * SL))
    : > "$T/calls.slow"; ( bash "$D/jev-calibrate.sh" --now --sample 2 >"$T/o1" 2>"$T/e1"; echo $? > "$T/rc1" ) &
    local bg=$! w=0; jev_track_pid "$bg"
    while [ "$(calls slow)" = 0 ] && [ "$w" -lt $((60 + 10 * SL)) ]; do sleep 1; w=$((w + 1)); done
    : > "$T/calls.ok"; JEV_CALIBRATE_ALIAS_CMD="$T/ok" cal "$D" --sample 2
    assert_rc 75 "$RC" "L1 a concurrent run is refused with rc 75"
    assert_eq 0 "$(calls ok)" "L1 the refused run made no labelling call"
    assert_contains "$T/e" "another calibration run holds" "L1 and says why"
    wait "$bg" 2>/dev/null || true
    assert_eq 0 "$(cat "$T/rc1" 2>/dev/null || echo x)" "L1 the first run completed normally"
    assert_eq 2 "$(jqn "$THR" '.per_type.gate.n')" "L1 the first run's result is intact"
  fi
  if begin L2; then
    # L2 a crashed holder leaves nothing stale: the lock is by liveness (kernel), never by age
    rows 2 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1; mkdir -p "$JEV_STATE_DIR"
    bash -c 'exec 9>>"$1"; flock 9; exec sleep 600' _ "$LOCKF" & local hp=$!; jev_track_pid "$hp"
    sleep 1; touch -d '3 days ago' "$LOCKF"
    : > "$T/calls.ok"; cal "$D" --sample 2
    assert_rc 75 "$RC" "L2 a LIVE holder blocks the run even when the lock file is 3 days old (age is not liveness)"
    kill -9 "$hp" 2>/dev/null; wait "$hp" 2>/dev/null || true
    cal "$D" --sample 2
    assert_rc 0 "$RC" "L2 after the holder is SIGKILLed the next run takes the lock"
    assert_eq 2 "$(calls ok)" "L2 and labels"
  fi
  if begin L3; then
    # L3 the lock is not inherited by labeller descendants: a stray labeller child never keeps it
    rows 1 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/leak" JEV_CALIBRATE_PARALLEL=1 LEAK_S=60; rm -f "$T/leak.pid"
    cal "$D" --sample 1
    assert_rc 0 "$RC" "L3 control: the leaking-labeller run completes"
    RC=0; JEV_CALIBRATE_ALIAS_CMD="$T/ok" bash "$D/jev-calibrate.sh" --now --sample 1 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 0 "$RC" "L3 a stray labeller child does not keep the run lock"
    [ ! -s "$T/leak.pid" ] || kill "$(cat "$T/leak.pid")" 2>/dev/null || true
  fi
  if begin S1; then
    # S1 (round 3) the labelling call is BOUNDED in wall time even when a descendant keeps the reply descriptor open. Before, the
    #    reply was read through a pipe to EOF, so a stray that held stdout made the call last as long as the stray (measured: a 2 s
    #    timeout became a 6 s call). Bound asserted: wall <= timeout + kill grace + 3 SL (one SL is the run's own cost).
    local to=$((2 + SL)) hold=$((30 + 10 * SL)) w0 w1 wall lim pid
    lim=$((to + 1 + 3 * SL))
    # S1a answers at once; the stray (same process group) sleeps $hold s holding stdout
    rows 1 gate "$YN" yes; rm -f "$T/hold.pid"
    export JEV_CALIBRATE_ALIAS_CMD="$T/holdout" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT="$to" JEV_CALIBRATE_KILL_GRACE_S=1 HOLD_S="$hold"
    w0="$(date +%s)"; cal "$D" --sample 1; w1="$(date +%s)"; wall=$((w1 - w0))
    assert_rc 0 "$RC" "S1a the run completes"
    assert_eq 1 "$(jqn "$THR" '.per_type.gate.n')" "S1a the answer given before the stray is labelled (n=1)"
    if [ "$wall" -le "$lim" ]; then ok "S1a wall ${wall}s <= ${lim}s although a stray held stdout ${hold}s"; else fail "S1a wall ${wall}s > ${lim}s: the stray holding stdout made the call unbounded"; fi
    pid="$(cat "$T/hold.pid" 2>/dev/null || true)"
    if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then ok "S1a the stray in the call's group was reaped"; else fail "S1a stray '${pid:-no pid file}' still alive (or never recorded)"; [ -z "$pid" ] || [ "$pid" -le 1 ] || kill -9 "$pid" 2>/dev/null || true; fi
    # S1b never answers, ignores TERM, and its stray ignores TERM too: class timeout, wall bounded, stray killed
    rm -f "$T/hold.pid"; export JEV_CALIBRATE_ALIAS_CMD="$T/hangkeep"
    w0="$(date +%s)"; cal "$D" --sample 1; w1="$(date +%s)"; wall=$((w1 - w0))
    assert_eq 1 "$(jqn "$THR" '.per_type.gate.label_error_classes.timeout // -1')" "S1b a TERM-ignoring hang is class timeout"
    if [ "$wall" -le "$lim" ]; then ok "S1b wall ${wall}s <= ${lim}s with a TERM-ignoring labeller and stray"; else fail "S1b wall ${wall}s > ${lim}s"; fi
    pid="$(cat "$T/hold.pid" 2>/dev/null || true)"
    if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then ok "S1b the TERM-ignoring stray was killed"; else fail "S1b stray '${pid:-no pid file}' still alive (or never recorded)"; [ -z "$pid" ] || [ "$pid" -le 1 ] || kill -9 "$pid" 2>/dev/null || true; fi
    # S1c answers at once; a TERM-ignoring stray is KILLed after the grace (TERM alone would leave it running)
    rm -f "$T/hold.pid"; export JEV_CALIBRATE_ALIAS_CMD="$T/termstray" JEV_CALIBRATE_LABEL_TIMEOUT=$((30 + 10 * SL))
    w0="$(date +%s)"; cal "$D" --sample 1; w1="$(date +%s)"; wall=$((w1 - w0))
    assert_eq 1 "$(jqn "$THR" '.per_type.gate.n')" "S1c answered: labelled"
    if [ "$wall" -le $((1 + 3 * SL)) ]; then ok "S1c wall ${wall}s <= grace + 3 SL"; else fail "S1c wall ${wall}s > $((1 + 3 * SL))s"; fi
    pid="$(cat "$T/hold.pid" 2>/dev/null || true)"
    if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then ok "S1c the TERM-ignoring stray was KILLed after the grace"; else fail "S1c stray '${pid:-no pid file}' still alive (or never recorded)"; [ -z "$pid" ] || [ "$pid" -le 1 ] || kill -9 "$pid" 2>/dev/null || true; fi
  fi
  if begin L4; then
    # L4 (round 3, S2) the run lock is taken BEFORE any status read or write: a run refused by the lock writes nothing, not even the
    #    no-decisions record (it would overwrite the status the lock holder is about to write)
    : > "$SMP"; rm -f "$JEV_STATE_DIR/decisions.jsonl" "$ST"
    ( exec 9>>"$LOCKF"; flock 9; exec sleep $((60 + 10 * SL)) ) & local lh=$! lw=0; jev_track_pid "$lh"
    while flock -n "$LOCKF" true 2>/dev/null && [ "$lw" -lt $((100 * (1 + SL))) ]; do sleep 0.1; lw=$((lw + 1)); done
    cal "$D" --sample 1
    assert_rc 75 "$RC" "L4 no-decisions run while the lock is held: rc 75"
    if [ ! -e "$ST" ]; then ok "L4 and no status file was written"; else fail "L4 a status was written without the lock: $(head -c 120 "$ST")"; fi
    [ "$lh" -gt 1 ] && kill -9 "$lh" 2>/dev/null; wait "$lh" 2>/dev/null || true
    cal "$D" --sample 1
    assert_rc 1 "$RC" "L4 control: with the lock free the no-decisions run says rc 1"
    assert_eq no-decisions "$(jq -r '.result' "$ST" 2>/dev/null)" "L4 control: and records no-decisions"
  fi
  if begin M1; then
    # M1 (round 3, S4/T5) a call whose worker dies before writing its result record is an internal error (rc 3), never a silent rc 1
    #    ("nothing to calibrate") and never a stale record of the previous type at the same index (res/ is cleared per type)
    rows 3 gate "$YN" yes; more_rows 3 risky "$TF" yes; rm -f "$T/kw.n" "$T/kw.lk"
    export JEV_CALIBRATE_ALIAS_CMD="$T/killworker" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=$((30 + 10 * SL)) KW_AT=4
    cal "$D" --sample 3
    assert_rc 3 "$RC" "M1 a missing result record (4th call = first of the second type) exits 3"
    assert_contains "$T/e" "missing or unreadable result record" "M1 and names the missing record"
    unset KW_AT
  fi
  if begin E10; then
    # E10 (round 3, T3) the label "no" on a true/false question is VALID and means false: Jev's "no" agrees with it
    rows 5 risky "$TF" no; export JEV_CALIBRATE_ALIAS_CMD="$T/keyno" JEV_CALIBRATE_PARALLEL=1; cal "$D" --sample 5
    assert_eq "5 1 0" "$(jq -r '"\(.per_type.risky.n) \(.per_type.risky.agreement + 0) \(.per_type.risky.label_error_classes.invalid_label)"' "$THR")" "E10 label 'no' vs Jev 'no' on true/false: n=5, agreement 1, invalid 0"
    rows 5 risky "$TF" yes; cal "$D" --sample 5
    assert_eq "5 0" "$(jq -r '"\(.per_type.risky.n) \(.per_type.risky.agreement + 0)"' "$THR")" "E10 label 'no' vs Jev 'yes': a real disagreement"
  fi
  if begin S5; then
    # S5 (round 3) an adaptive MIN or MAX above the run budget is refused up front (rc 2, names the knob, nothing written, no call).
    #    Round 5, F4: the bound is a call's whole wall time, timeout + 2 x KILL_GRACE (default grace 5 s): with budget 100, MAX 91
    #    (91 + 10 = 101) is refused; the same holds for a FIXED timeout. Round 6 (the S5 flake): a bound EQUAL to the budget is
    #    refused too. Some time always passes between the run's start and its first call, so with an exact clock such a call
    #    could never start; the old whole-second clock let it start only when no second boundary fell in that time (measured
    #    0.09-0.37 s in 45 runs on one host), so it labelled nothing at random.
    samples 3; export JEV_CALIBRATE_ALIAS_CMD="$T/ok"; : > "$T/calls.ok"
    for kv in "JEV_CALIBRATE_LABEL_TIMEOUT_MAX=200" "JEV_CALIBRATE_LABEL_TIMEOUT_MIN=150 JEV_CALIBRATE_LABEL_TIMEOUT_MAX=200" \
              "JEV_CALIBRATE_LABEL_TIMEOUT_MAX=91" "JEV_CALIBRATE_LABEL_TIMEOUT_MIN=91 JEV_CALIBRATE_LABEL_TIMEOUT_MAX=95" \
              "JEV_CALIBRATE_LABEL_TIMEOUT=91" "JEV_CALIBRATE_KILL_GRACE_S=6 JEV_CALIBRATE_LABEL_TIMEOUT=89" \
              "JEV_CALIBRATE_LABEL_TIMEOUT_MAX=90" "JEV_CALIBRATE_LABEL_TIMEOUT_MIN=90 JEV_CALIBRATE_LABEL_TIMEOUT_MAX=90" \
              "JEV_CALIBRATE_LABEL_TIMEOUT=90" "JEV_CALIBRATE_KILL_GRACE_S=6 JEV_CALIBRATE_LABEL_TIMEOUT=88"; do
      name="$(printf '%s' "$kv" | awk '{print $1}')"; name="${name%%=*}"; rm -f "$THR" "$ST"
      RC=0; env JEV_CALIBRATE_RUN_BUDGET_S=100 $kv bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
      if [ "$RC" = 2 ] && grep -q "$name" "$T/e" && [ ! -f "$THR" ] && [ "$(calls ok)" = 0 ]; then ok "S5 refused at or above the budget: $kv"; else fail "S5 '$kv' with budget 100: rc=$RC calls=$(calls ok) err=$(head -c 160 "$T/e" | tr '\n' ' ')"; fi
    done
    # golden-false on the REAL clock: a bound 5 s below the budget runs (the run's start-up must take under 5 s)
    rm -f "$THR" "$ST"; RC=0
    env JEV_CALIBRATE_RUN_BUDGET_S=100 JEV_CALIBRATE_LABEL_TIMEOUT_MAX=85 bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 0 "$RC" "S5 golden-false: MAX + 2 x grace below the budget runs"
    assert_eq 3 "$(calls ok)" "S5 golden-false: and labels"
    rm -f "$THR" "$ST"; RC=0; : > "$T/calls.ok"
    env JEV_CALIBRATE_RUN_BUDGET_S=100 JEV_CALIBRATE_LABEL_TIMEOUT=85 bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 0 "$RC" "S5 golden-false: a FIXED timeout + 2 x grace below the budget runs"
    assert_eq 3 "$(calls ok)" "S5 golden-false: fixed, and labels"
  fi
  if begin S5c; then
    # S5c (round 6, the S5 flake) the admission measures elapsed time exactly. A date shim on PATH is a fake clock: every
    #    "date +%s" or "date +%s%N" advances it by one step from a base (a whole second + 0.1 s), other calls go to the real
    #    date. Fixed timeout 89 + 2 x grace 5 = 99, budget 100, one call per wave. With nothing reading the clock between the
    #    run's start and its first admission, the first admission sees exactly one step:
    #    step 1 s           -> elapsed + 99 = 100, ends AT the budget: the call starts (the control: it also proves one step);
    #    step 1 s + 1 ns    -> ends 1 ns past the budget: no call. Whole-second reads see 1 s here and start it (the old code);
    #    a clock that does not answer with 1 to 19 digits without a leading zero (garbage, a leading zero that the arithmetic
    #    would read as octal, 20 digits that would overflow it) -> exit 3 (internal error), no call, nothing written.
    local _cb; _cb="$(clk_base_ns)"
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=89 JEV_CALIBRATE_RUN_BUDGET_S=100
    clk_run "$D" "$_cb" 1000000000
    assert_rc 0 "$RC" "S5c golden-false: elapsed 1 s exactly, the run completes"
    assert_eq 1 "$(calls ok)" "S5c golden-false: a call whose bound ends exactly at the budget starts (one; the next wave sees 4 s)"
    assert_eq true "$(jqn "$ST" '.labeller.budget_exhausted // false')" "S5c golden-false: and the budget is then exhausted"
    clk_run "$D" "$_cb" 1000000001
    assert_rc 0 "$RC" "S5c elapsed 1 s + 1 ns: the run completes"
    assert_eq 0 "$(calls ok)" "S5c elapsed 1 s + 1 ns: no call (it would end 1 ns past the budget)"
    assert_eq true "$(jqn "$ST" '.labeller.budget_exhausted // false')" "S5c elapsed 1 s + 1 ns: budget_exhausted"
    assert_eq 3 "$(jqn "$THR" '.per_type.gate.not_attempted // 0')" "S5c elapsed 1 s + 1 ns: the 3 rows are not_attempted"
    local _ans
    for _ans in garbage 0123456789 12345678901234567890; do
      printf '%s\n' "$_ans" > "$T/clk.answer"; clk_run "$D" "$_cb" 1000000000; rm -f -- "$T/clk.answer"
      assert_rc 3 "$RC" "S5c a run clock answering '$_ans' is an internal error (exit 3)"
      assert_contains "$T/e" "run clock" "S5c '$_ans': and says so"
      assert_eq "0 no" "$(calls ok) $([ -f "$THR" ] && echo yes || echo no)" "S5c '$_ans': no call, no thresholds written"
    done
  fi
  # ---- round 5 ----
  # W1 (F1) a run that cannot write exits 3 (internal error) and changes NOTHING: never rc 1 ("nothing to calibrate", which the
  #    scheduler reads as an honest outcome and resets its starvation counter on), never new thresholds beside a stale status.
  W1D="$D"
  if begin W1a; then
    # W1a: the snapshot instrument first (control needles), then the evidence dir made read-only after a good run
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    rm -f -- "${JEV_EVIDENCE_DIR:?}/jev-thresholds.json" "${JEV_EVIDENCE_DIR:?}"/jev-thresholds.[0-9]*.json "${JEV_CONFIG_DIR:?}"/jev-thresholds.[0-9]*.json
    cal "$D" --sample 3
    assert_rc 0 "$RC" "W1a setup: a good run"
    local w1s0 w1s1
    w1s0="$(snap)"; : > "$JEV_CONFIG_DIR/.jev-stage.NEEDLE"; w1s1="$(snap)"; rm -f -- "${JEV_CONFIG_DIR:?}/.jev-stage.NEEDLE"
    if [ "$w1s0" != "$w1s1" ] && [ "$w1s0" = "$(snap)" ]; then ok "W1a control needle: a planted staged temp changes the snapshot, removing it restores it"; else fail "W1a the snapshot does not see a left-over staged temp (blind instrument)"; fi
    if [ "$(id -u)" = 0 ]; then assert_skip "W1a running as root: a mode-500 directory does not stop root"; else
      chmod 500 "$JEV_EVIDENCE_DIR"; w1probe "a (evidence dir read-only after a good run)"; chmod 700 "$JEV_EVIDENCE_DIR"
    fi
    # positive control: the same run with the directory writable again DOES change the snapshot, and lands as one consistent set
    w1s0="$(snap)"; RC=0; env JEV_NOW_EPOCH=1700000999 bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 0 "$RC" "W1a control: writable again, the run succeeds"
    if [ "$w1s0" != "$(snap)" ]; then ok "W1a control: a real write changes the snapshot"; else fail "W1a control: a good run did not change the snapshot (blind instrument)"; fi
    assert_eq "1700000999 1700000999 1700000999" "$(jq -r '.last_run_ts' "$ST") $(jq -r '.calibrated_at' "$THR") $(jq -r '.calibrated_at' "$JEV_EVIDENCE_DIR/jev-thresholds.json")" "W1a control: status and both thresholds copies are from the same run"
  fi
  if begin W1b; then
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1; : > "$T/evfile"
    cal "$D" --sample 3; assert_rc 0 "$RC" "W1b setup: a good run (thresholds, status and the run lock exist; they must stay as they are)"
    w1probe "b (the evidence dir is a file)" JEV_EVIDENCE_DIR="$T/evfile"
  fi
  if begin W1c; then
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1; : > "$T/cfgfile"
    cal "$D" --sample 3; assert_rc 0 "$RC" "W1c setup: a good run (thresholds, status and the run lock exist; they must stay as they are)"
    w1probe "c (the config dir is a file)" JEV_CONFIG_DIR="$T/cfgfile"
  fi
  if begin W1d; then
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1; : > "$T/stfile"
    cal "$D" --sample 3; assert_rc 0 "$RC" "W1d setup: a good run (thresholds, status and the run lock exist; they must stay as they are)"
    w1probe "d (the state dir lies under a file)" JEV_STATE_DIR="$T/stfile/st"
  fi
  if begin W1e; then
    # W1e an UNPLANNED failing step (nothing in the script expects it): the status record's per-type summary cannot be built,
    #    after every call was made. The EXIT trap maps it to 3 and says "internal error"; nothing was staged yet, nothing lands.
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    mkdir -p "$T/jqshim"
    printf '#!/usr/bin/env bash\nfor a in "$@"; do case "$a" in *"map_values({n, agreement"*) exit 5 ;; esac; done\nexec %q "$@"\n' "$(command -v jq)" > "$T/jqshim/jq"; chmod +x "$T/jqshim/jq"
    cal "$D" --sample 3; assert_rc 0 "$RC" "W1e setup: a good run"
    w1probe "e (an unplanned step fails: jq exits 5)" PATH="$T/jqshim:$PATH"
    assert_contains "$T/e" "internal error" "W1e and the EXIT trap names it an internal error"
  fi
  if begin W1f; then
    # W1f no decisions at all, and the status record cannot be written (state dir read-only, lock file already there): exit 3, not 1
    if [ "$(id -u)" = 0 ]; then assert_skip "W1f running as root"; else
      mkdir -p "$T/st6"; : > "$T/st6/jev-calibrate.lock"; chmod 500 "$T/st6"
      RC=0; env JEV_STATE_DIR="$T/st6" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
      assert_rc 3 "$RC" "W1f no decisions and an unwritable status: exit 3, never 1"
      assert_eq "jev-calibrate.lock" "$(ls -1A "$T/st6" | tr '\n' ' ' | sed 's/ $//')" "W1f and nothing was left in the state dir"
      chmod 700 "$T/st6"
    fi
  fi
  if begin W1g; then
    # W1g the run lock cannot be opened (its path is a directory): exit 3, nothing labelled
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    mkdir -p "$T/st7/jev-calibrate.lock"; cp "$SMP" "$T/st7/"
    RC=0; env JEV_STATE_DIR="$T/st7" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 3 "$RC" "W1g the run lock cannot be opened: exit 3, never 1"
    assert_eq 0 "$(calls ok)" "W1g and no labelling call was made"
  fi
  if begin R1; then
    # R1 (F2a) reap_group's guards (§11.4.263): the group id must be a plain decimal in 2..4194304 and never this run's own group,
    #    and this run's group must be known - else NOTHING is signalled. kill is a bash BUILTIN, so a fake kill on PATH would never
    #    be called: the guards are exercised through a SHELL-FUNCTION shadow of kill (a function wins over a builtin), in a subshell
    #    that also disables the builtin (enable -n kill) and keeps PATH to cat, rm, sleep and tr (no kill binary at all).
    #    Round 6 (F-E): the round-5 text filter missed `command -p kill`. Now (1) the extracted function must pass r1_refuses (any
    #    word that can reach a kill other than the shadow or change how a name is looked up, any path, $BASH/$SHELL, a dot-source,
    #    $'...' and any backslash are refused; its self-test on known bypasses runs first), and (2) the harness runs ONLY inside a
    #    new PID namespace (bwrap --unshare-pid), where even a kill that slipped past both (kill -- -1 included) reaches nothing
    #    outside it. No namespace: R1 is skipped, never run bare. WARNING: never run reap_group, or a mutant of it, any other way:
    #    with the guards removed, the group id "1" is `kill -- -1`, every process of this user.
    local rgsrc rgres u c want got b nref=0
    for b in "${R1_BYPASS[@]}"; do if r1_refuses "$b"; then nref=$((nref + 1)); else fail "R1 filter self-test: the bypass form '$b' is NOT refused"; fi; done
    assert_eq "${#R1_BYPASS[@]}" "$nref" "R1 filter self-test: all ${#R1_BYPASS[@]} known bypass forms are refused (command -p kill included)"
    rgsrc="$(awk '/^reap_group\(\) \{/{f=1} f{print} f && /^}/{exit}' "$D/jev-calibrate.sh")"
    mkdir -p "$T/rgbin"; for u in cat rm sleep tr; do ln -sf "$(command -v "$u")" "$T/rgbin/$u"; done
    if [ "$R1_NS" != ok ]; then assert_skip "R1 no PID namespace (bwrap --unshare-pid unavailable): reap_group is never run outside one"
    elif [ -z "$rgsrc" ]; then fail "R1 not run: empty extraction of reap_group"
    elif r1_refuses "$rgsrc"; then fail "R1 not run: the extracted reap_group holds a refused form"
    else
    printf '%s\n' "$rgsrc" > "$T/r1.src"
    cat > "$T/r1run.sh" <<'R1RUN'
# r1run.sh <T> — runs reap_group from $T/r1.src under the kill shadow; started ONLY by bwrap --unshare-pid (checked below)
T="$1"; set +e
[ "$$" -le 9 ] || { echo "REFUSED not in a new PID namespace (pid $$)"; exit 0; }
rgsrc="$(cat "$T/r1.src")"; [ -n "$rgsrc" ] || { echo "REFUSED empty extraction"; exit 0; }
enable -n kill
# shellcheck disable=SC2123  # deliberate: only the tools rgcase needs, so nothing named kill can come from PATH
PATH="$T/rgbin"
kill() { printf '%s\n' "$*" >> "$T/rg.klog"; [ "$1" = -0 ] && return 1; return 0; }
[ "$(type -t kill)" = function ] || { echo "REFUSED no shadow"; exit 0; }
eval "$rgsrc"
[ "$(type -t kill)" = function ] && [ "$(type -t reap_group)" = function ] || { echo "REFUSED shadow lost"; exit 0; }
rgcase() { # rgcase <pg-file content | @absent> <MY_PGID> <grace> -> the kill log joined by |, or "none"
  : > "$T/rg.klog"; rm -f -- "$T/rg.pg"
  [ "$1" = @absent ] || printf '%s' "$1" > "$T/rg.pg"
  # shellcheck disable=SC2034  # read by the reap_group code loaded with eval above
  MY_PGID="$2"; reap_group "$T/rg.pg" "$3"
  if [ -s "$T/rg.klog" ]; then tr '\n' '|' < "$T/rg.klog"; else printf none; fi
  [ ! -e "$T/rg.pg" ] || printf ' PGFILE-LEFT'
}
for c in 1 0 777 "" @absent -1 01 " 5" abc 12345678901 99999999999999999999 4194305 $'5\n6'; do
  printf 'case[%q]=%s\n' "$c" "$(rgcase "$c" 777 1)"
done
printf 'own-unknown=%s\n' "$(rgcase 12345 "" 1)"
printf 'control-grace1=%s\n' "$(rgcase 12345 777 1)"
printf 'control-grace0=%s\n' "$(rgcase 12345 777 0)"
R1RUN
    rgres="$(bwrap --unshare-pid --die-with-parent --dev-bind / / bash "$T/r1run.sh" "$T" 2>&1)"
    if printf '%s\n' "$rgres" | grep -q '^REFUSED'; then fail "R1 not run: $(printf '%s' "$rgres" | grep '^REFUSED')"; else
      for c in 1 0 777 "" @absent -1 01 " 5" abc 12345678901 99999999999999999999 4194305 $'5\n6'; do
        want="case[$(printf '%q' "$c")]=none"
        # round 7 (S1): an EMPTY pid file is left for the next tick (the leader may not have written its id yet), never deleted
        [ "$c" != "" ] || want="case[$(printf '%q' "$c")]=none PGFILE-LEFT"
        if printf '%s\n' "$rgres" | grep -qxF -- "$want"; then ok "R1 never signalled: group id $(printf '%q' "$c") (own group 777)"; else fail "R1 group id $(printf '%q' "$c") was signalled or the pid file left: $(printf '%s\n' "$rgres" | grep -F "case[$(printf '%q' "$c")]=" | head -1)"; fi
      done
      got="$(printf '%s\n' "$rgres" | sed -n 's/^own-unknown=//p')"
      assert_eq none "$got" "R1 never signalled while this run's own group is unknown"
      got="$(printf '%s\n' "$rgres" | sed -n 's/^control-grace1=//p')"
      assert_eq "-TERM -- -12345|-0 -- -12345|-KILL -- -12345|" "$got" "R1 control: group 12345 gets TERM, a liveness probe, then KILL (grace 1)"
      got="$(printf '%s\n' "$rgres" | sed -n 's/^control-grace0=//p')"
      assert_eq "-KILL -- -12345|" "$got" "R1 control: grace 0 is KILL at once"
    fi
    fi
  fi
  if begin R2; then
    # R2 (round 7, S1) the EXIT-loop reap (reap_inflight, which walks <run dir>/call/*/pg) must not lose a group to an EMPTY pid
    #    file: the leader of a call that has not written its id yet leaves an empty file, and a reap tick that read '' used to DELETE
    #    it without signalling anything, so the group was never reaped. An empty file is left for the next tick; once the id is
    #    there, a later tick signals the group (KILL at once, grace 0) and removes the file. Same containment as R1: the two functions
    #    run under the kill shadow inside a new PID namespace, never bare. reap_inflight's one literal with a / and a ${ (the scratch
    #    dir guard) is allow-listed by r1_refuses; everything else of the text must pass it.
    local r2src r2res r2want r2k
    r2src="$(awk '/^reap_group\(\) \{/{f=1} f{print} f && /^}/{exit}' "$D/jev-calibrate.sh"; awk '/^reap_inflight\(\) \{/{print; exit}' "$D/jev-calibrate.sh")"
    mkdir -p "$T/rgbin"; for r2k in cat rm sleep tr; do ln -sf "$(command -v "$r2k")" "$T/rgbin/$r2k"; done
    if [ "$R1_NS" != ok ]; then assert_skip "R2 no PID namespace (bwrap --unshare-pid unavailable): the reap functions are never run outside one"
    elif [ -z "$r2src" ] || ! printf '%s' "$r2src" | grep -q '^reap_inflight()'; then fail "R2 not run: empty extraction of reap_group / reap_inflight"
    elif r1_refuses "$r2src"; then fail "R2 not run: the extracted reap functions hold a refused form"
    else
    rm -rf -- "${T:?}/r2t"; mkdir -p "$T/r2t/call/1" "$T/r2t/call/2" "$T/r2t/call/3"
    printf '%s\n' "$r2src" > "$T/r2.src"
    cat > "$T/r2run.sh" <<'R2RUN'
# r2run.sh <T> — runs reap_inflight from $T/r2.src under the kill shadow; started ONLY by bwrap --unshare-pid (checked below)
T="$1"; set +e
[ "$$" -le 9 ] || { echo "REFUSED not in a new PID namespace (pid $$)"; exit 0; }
src="$(cat "$T/r2.src")"; [ -n "$src" ] || { echo "REFUSED empty extraction"; exit 0; }
enable -n kill
# shellcheck disable=SC2123  # deliberate: only the tools needed, so nothing named kill can come from PATH
PATH="$T/rgbin"
kill() { printf '%s\n' "$*" >> "$T/r2.klog"; [ "$1" = -0 ] && return 1; return 0; }
[ "$(type -t kill)" = function ] || { echo "REFUSED no shadow"; exit 0; }
eval "$src"
[ "$(type -t kill)" = function ] && [ "$(type -t reap_inflight)" = function ] || { echo "REFUSED shadow lost"; exit 0; }
TMPD="$T/r2t"; MY_PGID=777; : > "$T/r2.klog"
r2log() { if [ -s "$T/r2.klog" ]; then tr '\n' '|' < "$T/r2.klog"; else printf none; fi; : > "$T/r2.klog"; }
r2left() { local f out=""; for f in 1 2 3; do [ -e "$TMPD/call/$f/pg" ] && out="$out$f"; done; printf '%s' "${out:-none}"; }
: > "$TMPD/call/1/pg"; printf abc > "$TMPD/call/2/pg"; printf 777 > "$TMPD/call/3/pg"
reap_inflight; printf 'tick1 log=%s left=%s\n' "$(r2log)" "$(r2left)"
printf 12345 > "$TMPD/call/1/pg"
reap_inflight; printf 'tick2 log=%s left=%s\n' "$(r2log)" "$(r2left)"
reap_inflight; printf 'tick3 log=%s left=%s\n' "$(r2log)" "$(r2left)"
printf 4194303 > "$TMPD/call/2/pg"
reap_inflight; printf 'tick4 log=%s left=%s\n' "$(r2log)" "$(r2left)"
R2RUN
    r2res="$(bwrap --unshare-pid --die-with-parent --dev-bind / / bash "$T/r2run.sh" "$T" 2>&1)"
    if printf '%s\n' "$r2res" | grep -q '^REFUSED'; then fail "R2 not run: $(printf '%s' "$r2res" | grep '^REFUSED')"; else
      r2want="tick1 log=none left=1"
      if printf '%s\n' "$r2res" | grep -qxF -- "$r2want"; then ok "R2 tick 1: an empty pid file is not signalled and is LEFT; a garbage file and the own group's file are removed without a signal"
      else fail "R2 tick 1 (want '$r2want'): $(printf '%s\n' "$r2res" | grep '^tick1' | head -1)"; fi
      r2want="tick2 log=-KILL -- -12345| left=none"
      if printf '%s\n' "$r2res" | grep -qxF -- "$r2want"; then ok "R2 tick 2: once the id is written the group is signalled (KILL, grace 0) and the file removed"
      else fail "R2 tick 2 (want '$r2want'): $(printf '%s\n' "$r2res" | grep '^tick2' | head -1)"; fi
      r2want="tick3 log=none left=none"
      if printf '%s\n' "$r2res" | grep -qxF -- "$r2want"; then ok "R2 tick 3: nothing is signalled twice"
      else fail "R2 tick 3 (want '$r2want'): $(printf '%s\n' "$r2res" | grep '^tick3' | head -1)"; fi
      r2want="tick4 log=-KILL -- -4194303| left=none"
      if printf '%s\n' "$r2res" | grep -qxF -- "$r2want"; then ok "R2 tick 4: a 7-digit group id inside the bound (4194303) is signalled"
      else fail "R2 tick 4 (want '$r2want'): $(printf '%s\n' "$r2res" | grep '^tick4' | head -1)"; fi
    fi
    fi
  fi
  if begin X1; then
    # X1 (F2b) SIGTERM to the calibrator while a call runs reaps that call's process group (EXIT trap -> reap_inflight): no
    #    labeller outlives the run. The labeller records its own group id, then sleeps 60 s.
    local xcp xg xmine xw xrc
    rows 1 gate "$YN" yes; rm -f -- "${T:?}/grp.pg"
    export JEV_CALIBRATE_ALIAS_CMD="$T/grpsleep" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=$((60 + 10 * SL))
    bash "$D/jev-calibrate.sh" --now --sample 1 >"$T/o" 2>"$T/e" & xcp=$!; jev_track_pid "$xcp"
    xw=0; while [ ! -s "$T/grp.pg" ] && [ "$xw" -lt $((100 * (1 + SL))) ]; do sleep 0.1; xw=$((xw + 1)); done
    xg="$(cat "$T/grp.pg" 2>/dev/null || true)"; xmine="$(own_pgid || true)"
    if [[ "$xg" =~ ^[1-9][0-9]{0,6}$ ]] && [ "$xg" -gt 1 ] && [[ "$xmine" =~ ^[1-9][0-9]*$ ]] && [ "$xg" != "$xmine" ] && [ "$xcp" -gt 1 ]; then
      kill -TERM "$xcp"; xrc=0; wait "$xcp" || xrc=$?
      assert_rc 143 "$xrc" "X1 the TERMed calibrator exits 143"
      assert_not_contains "$T/e" "the commit was completed first" "X1 a TERM before the commit makes no commit claim"
      xw=0; while pgrep -g "$xg" >/dev/null 2>&1 && [ "$xw" -lt $((20 * (1 + SL))) ]; do sleep 0.1; xw=$((xw + 1)); done
      if pgrep -g "$xg" >/dev/null 2>&1; then fail "X1 the labeller's process group $xg outlived the TERMed run"; kill -KILL -- "-$xg" 2>/dev/null || true
      else ok "X1 the labeller's process group was reaped when the run was TERMed"; fi
    else
      fail "X1 the labeller never reported a usable group id (got '$xg', own '$xmine')"
      [ "$xcp" -gt 1 ] && kill -KILL "$xcp" 2>/dev/null; wait "$xcp" 2>/dev/null || true
    fi
  fi
  if begin A10; then
    # A10 (F4) admission uses the CURRENT timeout (grown in-run after a timeout) plus 2 x grace. History says p90 = 1 s, so the run
    #    starts at timeout 1; the labeller takes SL + 2 s, so wave 1 times out and the timeout grows to MAX = budget - 2 x grace
    #    - 1 (round 6: a bound equal to the budget is refused up front). Wave 1 lasts over 1 s, so elapsed + MAX + 2 x grace is
    #    then above the budget: no second call. Admission on the start timeout (TO0), or with one grace (the round-4 code), would
    #    start more calls. grace = 5 + 2 SL keeps that difference wider than wave 1's elapsed time.
    local a10g=$((5 + 2 * SL)) a10b=$((30 + 10 * SL))
    rows 4 gate "$YN" yes; mkdir -p "$JEV_STATE_DIR"; printf '{"version":1,"labeller":{"latency_p90_s":1}}\n' > "$ST"
    export SLOW_S=$((SL + 2)) JEV_CALIBRATE_ALIAS_CMD="$T/slow" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT_MIN=1 \
      JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR=1 JEV_CALIBRATE_TIMEOUT_GROWTH=1000 JEV_CALIBRATE_KILL_GRACE_S="$a10g" \
      JEV_CALIBRATE_RUN_BUDGET_S="$a10b" JEV_CALIBRATE_LABEL_TIMEOUT_MAX=$((a10b - 2 * a10g - 1))
    cal "$D" --sample 4
    assert_rc 0 "$RC" "A10 the run completes"
    assert_eq 1 "$(calls slow)" "A10 one call: once the timeout grew, elapsed + timeout + 2 x grace no longer fits the budget"
    assert_eq "0 1 3" "$(jq -r '"\(.per_type.gate.n) \(.per_type.gate.label_error_classes.timeout) \(.per_type.gate.not_attempted)"' "$THR" 2>/dev/null)" "A10 n=0, one timeout, 3 rows not attempted"
    assert_eq "true $((a10b - 2 * a10g - 1))" "$(jq -r '"\(.labeller.budget_exhausted) \(.labeller.timeout_final_s)"' "$ST" 2>/dev/null)" "A10 budget_exhausted, final timeout = MAX"
  fi
  if begin O1; then o1_body "$D" O1; fi
  if begin O1g; then
    if [ "$GNU_OK" = yes ]; then with_gnu o1_body "$D" O1g; else assert_skip "O1g GNU coreutils not found as /usr/bin/gnu<tool>"; fi
  fi
  if begin L3b; then l3b_body "$D" L3b; fi
  if begin L3bg; then
    if [ "$GNU_OK" = yes ]; then with_gnu l3b_body "$D" L3bg; else assert_skip "L3bg GNU coreutils not found as /usr/bin/gnu<tool>"; fi
  fi
  # ---------------- round 6 (structural replacement of the round-5 NO-GO) ----------------
  if begin RVC; then
    # RVC a rename that fails DURING the commit (an mv shim on PATH, the W1e pattern): exit 3, COMMIT INCOMPLETE, the status
    #     (renamed LAST) is not replaced, no staged temp is left behind
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    rm -f -- "${JEV_EVIDENCE_DIR:?}/jev-thresholds.json"
    cal "$D" --sample 3; assert_rc 0 "$RC" "RVC setup: a good run"
    local rvst0 rvn
    rvst0="$(jq -r .last_run_ts "$ST")"
    mkdir -p "$T/mvshim"
    printf '#!/usr/bin/env bash\nlast="${!#}"\ncase "$last" in */ev/jev-thresholds.json) exit 1 ;; esac\nexec %q "$@"\n' "$(command -v mv)" > "$T/mvshim/mv"; chmod +x "$T/mvshim/mv"
    RC=0; env JEV_NOW_EPOCH=1700000555 PATH="$T/mvshim:$PATH" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 3 "$RC" "RVC a rename failing mid-commit exits 3"
    assert_contains "$T/e" "COMMIT INCOMPLETE" "RVC and says COMMIT INCOMPLETE"
    assert_eq "$rvst0" "$(jq -r .last_run_ts "$ST")" "RVC the status is NOT replaced when an earlier rename failed (status last)"
    rvn="$(find "$JEV_EVIDENCE_DIR" "$JEV_CONFIG_DIR" "$JEV_STATE_DIR" -maxdepth 1 -name '.jev-stage.*' | wc -l)"
    assert_eq 0 "$rvn" "RVC no staged temp is left behind"
    assert_eq 1700000555 "$(jq -r .calibrated_at "$THR")" "RVC positive control: the config copy (renamed first) WAS replaced, so the shim hit the second rename"
  fi
  if begin RVE2; then
    # RVE2 an UNPLANNED step that fails with status 2 (after the lib phase) maps to 3, not kept as 2
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    mkdir -p "$T/jqshim2"
    printf '#!/usr/bin/env bash\nfor a in "$@"; do case "$a" in *"map_values({n, agreement"*) exit 2 ;; esac; done\nexec %q "$@"\n' "$(command -v jq)" > "$T/jqshim2/jq"; chmod +x "$T/jqshim2/jq"
    RC=0; env PATH="$T/jqshim2:$PATH" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 3 "$RC" "RVE2 an unplanned status-2 failure maps to 3"
    assert_contains "$T/e" "internal error" "RVE2 and is named an internal error"
  fi
  # MG1a..d (F-C) this run's own process group. The JEV_TEST-only seams: JEV_SELF_STAT_FILE replaces /proc/$$/stat, and
  #   JEV_SELF_PGID_REPORT=1 prints the group the run derived. ps is shadowed on PATH by a shim that prints garbage, so a right
  #   answer can only come from the stat line. Runs on an EMPTY state dir with --dry-run (nothing to calibrate: rc 1) where no
  #   call is wanted; MG1c uses three rows and the ok labeller to show that a refusal comes BEFORE any call.
  mkdir -p "$T/mgbin"; printf '#!/usr/bin/env bash\necho x9\n' > "$T/mgbin/ps"; chmod +x "$T/mgbin/ps"
  if begin MG1a; then
    # MG1a the group is cut after the LAST ") " of the stat line: a comm that itself holds ") " (the interpreter is started
    #      through a symlink named "b) x) y") still gives the real group, equal to the one this test reads for itself
    local mgsh="$T/b) x) y" mgown
    ln -sf "$(command -v bash)" "$mgsh"; rm -rf -- "${T:?}/mgst"; mkdir -p "$T/mgst"
    if "$mgsh" -c 'read -r l < /proc/$$/stat; printf "%s" "$l"' | grep -qF '(b) x) y)'; then ok "MG1a control: a process started through the symlink has the comm 'b) x) y'"; else fail "MG1a control: the comm is not 'b) x) y' (the needle cannot see the case)"; fi
    mgown="$(own_pgid || true)"
    RC=0; env JEV_STATE_DIR="$T/mgst" JEV_SELF_PGID_REPORT=1 PATH="$T/mgbin:$PATH" "$mgsh" "$D/jev-calibrate.sh" --now --dry-run >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 1 "$RC" "MG1a a run whose comm holds ') ' is not refused (nothing to calibrate: rc 1)"
    assert_contains "$T/e" "own process group $mgown" "MG1a and derives the real group $mgown from the stat line (ps prints garbage)"
  fi
  if begin MG1b; then
    # MG1b a crafted stat line (seam): comm "(a) b) c)", state S, ppid 4000, pgrp 777, session 888 -> the group is field 5 = 777
    rm -rf -- "${T:?}/mgst"; mkdir -p "$T/mgst"
    printf '4242 (a) b) c) S 4000 777 888 0 -1 4194560 0\n' > "$T/mgstat"
    RC=0; env JEV_STATE_DIR="$T/mgst" JEV_SELF_STAT_FILE="$T/mgstat" JEV_SELF_PGID_REPORT=1 PATH="$T/mgbin:$PATH" bash "$D/jev-calibrate.sh" --now --dry-run >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 1 "$RC" "MG1b the crafted line is accepted (nothing to calibrate: rc 1)"
    assert_contains "$T/e" "own process group 777" "MG1b the group is the pgrp field (777), not the session (888) nor a word of the comm"
  fi
  if begin MG1c; then
    # MG1c the run REFUSES (rc 2) before any call when its own group cannot be read: no stat line and ps garbage, or a group <= 1;
    #      a garbage stat line falls back to the real ps (control: the run proceeds and labels)
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    RC=0; env JEV_SELF_STAT_FILE="$T/no-such-stat" PATH="$T/mgbin:$PATH" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 2 "$RC" "MG1c unreadable stat + ps garbage: rc 2"
    assert_contains "$T/e" "cannot read this run's own process group" "MG1c and says it cannot read its own process group"
    assert_eq 0 "$(calls ok)" "MG1c and no labelling call was made"
    printf '4242 (a) S 1 1 1 0 -1 0\n' > "$T/mgstat1"
    RC=0; env JEV_SELF_STAT_FILE="$T/mgstat1" PATH="$T/mgbin:$PATH" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 2 "$RC" "MG1c own group 1 (init's): rc 2"
    assert_eq 0 "$(calls ok)" "MG1c and no labelling call was made"
    printf 'garbage\n' > "$T/mgstatg"
    RC=0; env JEV_SELF_STAT_FILE="$T/mgstatg" JEV_SELF_PGID_REPORT=1 bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 0 "$RC" "MG1c golden-false: a garbage stat line falls back to the real ps and the run proceeds (rc 0)"
    assert_contains "$T/e" "own process group $(own_pgid || true)" "MG1c golden-false: the ps fallback gives the real group"
    assert_eq 3 "$(calls ok)" "MG1c golden-false: three calls were made"
  fi
  if begin MG1d; then
    # MG1d both seams are JEV_TEST-only: without JEV_TEST a stat-file override and the report flag are ignored (the real
    #      /proc/$$/stat is read; nothing is printed)
    rm -rf -- "${T:?}/mgst"; mkdir -p "$T/mgst"
    RC=0; env -u JEV_TEST JEV_STATE_DIR="$T/mgst" JEV_SELF_STAT_FILE="$T/no-such-stat" JEV_SELF_PGID_REPORT=1 PATH="$T/mgbin:$PATH" bash "$D/jev-calibrate.sh" --now --dry-run >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 1 "$RC" "MG1d without JEV_TEST the stat seam is ignored (the real stat is read; nothing to calibrate: rc 1)"
    assert_not_contains "$T/e" "own process group" "MG1d without JEV_TEST the group is not reported"
  fi
  if begin RG1; then
    # RG1 (F-D) after a NORMAL answer the call's group still gets TERM and its grace before KILL: a stray in the group that traps
    #     TERM records "TERM", works 0.5 s, records "DONE" and exits. A KILL at once would leave neither record.
    rows 1 gate "$YN" yes; rm -f -- "${T:?}/rec.log" "$T/rec.ready"
    export JEV_CALIBRATE_ALIAS_CMD="$T/termrec" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_KILL_GRACE_S=$((2 + SL)) JEV_CALIBRATE_LABEL_TIMEOUT=$((30 + 10 * SL))
    cal "$D" --sample 1
    assert_rc 0 "$RC" "RG1 the run completes"
    assert_eq 1 "$(jqn "$THR" '.per_type.gate.n')" "RG1 the label is read (n=1)"
    assert_eq "TERM DONE" "$(tr '\n' ' ' < "$T/rec.log" 2>/dev/null | sed 's/ $//')" "RG1 the stray got TERM, then its grace to finish (TERM then DONE recorded)"
  fi
  if begin FF1t; then ff_body "$D" FF1t TERM 1700000666 143; fi
  if begin FF1i; then ff_body "$D" FF1i INT 1700000667 130; fi
  if begin FF2; then
    local ff2 ff2a ff2b ff2rc ff2now=1700000670
    for ff2 in INT:TERM:130 TERM:INT:143 INT:INT:130 TERM:TERM:143; do
      IFS=: read -r ff2a ff2b ff2rc <<<"$ff2"; rm -f -- "$ST" "$THR"; ff2now=$((ff2now + 1))
      ff_body "$D" "FF2/$ff2a-then-$ff2b" "$ff2a" "$ff2now" "$ff2rc" "$ff2b"
    done
  fi
  if begin FG1; then
    # FG1 (F-G) a TERM that arrives while a worker is still SETTING UP its call (paused, by an rm shim, at `rm -rf -- <run
    #     dir>/call/<idx>`, before it creates the call dir) never lets that worker call the labeller or write into a removed run
    #     dir: the EXIT trap marks the run stopped, waits for the worker (bounded) and only then removes the run dir.
    #     A setsid shim records every call the worker STARTS: the EXIT trap re-reaps on every tick, so a call started after the
    #     TERM is usually killed before the labeller writes anything, and "the labeller was never called" alone let the mutant
    #     worker-no-stop-check survive (measured in round 6: one full run, and 1 of 3 runs of FG1 alone); "no call was started" decides.
    local fgp fgm fgt fgw fgrc
    rows 1 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    mkdir -p "$T/fgshim" "$T/fgtmp"; rm -rf -- "${T:?}/fg.once"; rm -f -- "$T/fg.mark" "$T/fg.release" "$T/fg.setsid"
    { printf '#!/usr/bin/env bash\nT=%q\nREAL=%q\n' "$T" "$(command -v setsid)"; cat <<'FGS'
printf '%s\n' "$*" >> "$T/fg.setsid"
exec "$REAL" "$@"
FGS
    } > "$T/fgshim/setsid"; chmod +x "$T/fgshim/setsid"
    { printf '#!/usr/bin/env bash\nT=%q\nREAL=%q\n' "$T" "$(command -v rm)"; cat <<'FG'
last="${!#}"
if [[ "$last" =~ /call/[0-9]+$ ]] && mkdir "$T/fg.once" 2>/dev/null; then
  printf '%s' "$last" > "$T/fg.mark"
  for _ in $(seq 1 200); do [ -e "$T/fg.release" ] && break; sleep 0.05; done
fi
exec "$REAL" "$@"
FG
    } > "$T/fgshim/rm"; chmod +x "$T/fgshim/rm"
    env TMPDIR="$T/fgtmp" PATH="$T/fgshim:$PATH" bash "$D/jev-calibrate.sh" --now --sample 1 >"$T/o" 2>"$T/e" & fgp=$!; jev_track_pid "$fgp"
    fgw=0; while [ ! -s "$T/fg.mark" ] && [ "$fgw" -lt $((100 * (1 + SL))) ]; do sleep 0.1; fgw=$((fgw + 1)); done
    fgm="$(cat "$T/fg.mark" 2>/dev/null || true)"; fgt="${fgm%/call/*}"
    if [ -n "$fgm" ] && [ "$fgp" -gt 1 ]; then
      kill -TERM "$fgp"
      fgw=0; while [ ! -e "$fgt/stop" ] && [ "$fgw" -lt $((15 * (1 + SL))) ]; do sleep 0.1; fgw=$((fgw + 1)); done
      if [ -e "$fgt/stop" ]; then ok "FG1 the TERMed run marked itself stopped while the worker was still setting up"; else fail "FG1 no stop mark ($fgt/stop) after the TERM"; fi
      sleep 0.5
      if kill -0 "$fgp" 2>/dev/null; then ok "FG1 the TERMed run waits for its paused worker (it did not remove the run dir under it)"; else fail "FG1 the TERMed run exited while its worker was still setting up a call"; fi
      : > "$T/fg.release"
      fgrc=0; wait "$fgp" || fgrc=$?
      assert_rc 143 "$fgrc" "FG1 the TERMed run exits 143"
      assert_not_contains "$T/e" "the commit was completed first" "FG1 a TERM before the commit makes no commit claim"
      sleep $((1 + SL))
      assert_eq 0 "$(calls ok)" "FG1 the worker that resumed after the TERM never called the labeller"
      if [ ! -s "$T/fg.setsid" ]; then ok "FG1 the worker that resumed after the TERM started no call (setsid never ran)"
      else fail "FG1 the worker that resumed after the TERM started a call: $(head -c 200 "$T/fg.setsid" | tr '\n' ' ')"; fi
      assert_eq "" "$(ls -A "$T/fgtmp" 2>/dev/null)" "FG1 nothing is left in TMPDIR (no call dir was re-created after the run dir was removed)"
    else
      fail "FG1 the worker never reached the paused rm (mark '$fgm')"; : > "$T/fg.release"
      [ "$fgp" -gt 1 ] && kill -KILL "$fgp" 2>/dev/null; wait "$fgp" 2>/dev/null || true
    fi
  fi
  if begin FG2; then
    # FG2 (F-G) a TERM that arrives after a worker passed its stop check but before its call created its process group: the EXIT
    #     trap re-reaps on EVERY tick while it waits for the worker, so the group created after the TERM is reaped too. A setsid
    #     shim records the group id to be (its own pid: setsid runs in place, the worker is not a group leader) and pauses.
    local g2p g2g g2w g2rc g2mine
    rows 1 gate "$YN" yes; rm -f -- "${T:?}/grp.pg"
    export JEV_CALIBRATE_ALIAS_CMD="$T/grpsleep" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=$((60 + 10 * SL))
    mkdir -p "$T/g2shim" "$T/g2tmp"; rm -rf -- "${T:?}/g2.once"; rm -f -- "$T/g2.gid" "$T/g2.release"
    { printf '#!/usr/bin/env bash\nT=%q\nREAL=%q\n' "$T" "$(command -v setsid)"; cat <<'G2'
if [ "${1:-}" = -w ] && [ "${2:-}" = bash ] && mkdir "$T/g2.once" 2>/dev/null; then
  printf '%s' "$$" > "$T/g2.gid"
  for _ in $(seq 1 200); do [ -e "$T/g2.release" ] && break; sleep 0.05; done
fi
exec "$REAL" "$@"
G2
    } > "$T/g2shim/setsid"; chmod +x "$T/g2shim/setsid"
    env TMPDIR="$T/g2tmp" PATH="$T/g2shim:$PATH" bash "$D/jev-calibrate.sh" --now --sample 1 >"$T/o" 2>"$T/e" & g2p=$!; jev_track_pid "$g2p"
    g2w=0; while [ ! -s "$T/g2.gid" ] && [ "$g2w" -lt $((100 * (1 + SL))) ]; do sleep 0.1; g2w=$((g2w + 1)); done
    g2g="$(cat "$T/g2.gid" 2>/dev/null || true)"; g2mine="$(own_pgid || true)"
    if [[ "$g2g" =~ ^[1-9][0-9]{0,6}$ ]] && [ "$g2g" -gt 1 ] && [[ "$g2mine" =~ ^[1-9][0-9]*$ ]] && [ "$g2g" != "$g2mine" ] && [ "$g2p" -gt 1 ]; then
      kill -TERM "$g2p"
      g2w=0; while ! compgen -G "$T/g2tmp/*/stop" >/dev/null && [ "$g2w" -lt $((15 * (1 + SL))) ]; do sleep 0.1; g2w=$((g2w + 1)); done
      if compgen -G "$T/g2tmp/*/stop" >/dev/null; then ok "FG2 the TERMed run marked itself stopped"; else fail "FG2 no stop mark after the TERM"; fi
      : > "$T/g2.release"
      g2rc=0; wait "$g2p" || g2rc=$?
      assert_rc 143 "$g2rc" "FG2 the TERMed run exits 143"
      assert_not_contains "$T/e" "the commit was completed first" "FG2 a TERM before the commit makes no commit claim"
      g2w=0; while pgrep -g "$g2g" >/dev/null 2>&1 && [ "$g2w" -lt $((12 * (2 + SL))) ]; do sleep 0.1; g2w=$((g2w + 1)); done
      if pgrep -g "$g2g" >/dev/null 2>&1; then fail "FG2 the call's group $g2g, created after the TERM, outlived the run"; kill -KILL -- "-$g2g" 2>/dev/null || true
      else ok "FG2 the call's group created after the TERM was reaped"; fi
    else
      fail "FG2 the setsid shim never reported a usable group id (got '$g2g', own '$g2mine')"; : > "$T/g2.release"
      [ "$g2p" -gt 1 ] && kill -KILL "$g2p" 2>/dev/null; wait "$g2p" 2>/dev/null || true
    fi
  fi
  if begin RP2; then
    # RP2 (round 7, S1) the leader writes its group id ATOMICALLY: to <call dir>/pg.tmp, then a rename to <call dir>/pg, so a reap tick
    #     can never read a half-written id. An mv shim logs every rename; a run of three calls must log three pg.tmp -> pg renames.
    mkdir -p "$T/rpshim"; rm -f -- "$T/rp.log"
    { printf '#!/usr/bin/env bash\nT=%q\nREAL=%q\n' "$T" "$(command -v mv)"; cat <<'RP'
printf '%s\n' "$*" >> "$T/rp.log"
exec "$REAL" "$@"
RP
    } > "$T/rpshim/mv"; chmod +x "$T/rpshim/mv"
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1; : > "$T/calls.ok"
    RC=0; env PATH="$T/rpshim:$PATH" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 0 "$RC" "RP2 the run completes"
    assert_eq 3 "$(calls ok)" "RP2 three calls were made"
    assert_eq 3 "$(grep -cE -- '/call/[0-9]+/pg\.tmp .*/call/[0-9]+/pg$' "$T/rp.log" 2>/dev/null || true)" "RP2 each call's group id was written to pg.tmp and renamed to pg (3 renames)"
  fi
  if begin N1; then
    # N1 (round 8, review round 2 N1) the call leader's own bookkeeping is FAIL-CLOSED: when it cannot write or rename its group
    #    file (an mv shim fails only for <call dir>/pg.tmp) it exits 126 BEFORE it execs the labeller, so the labeller is never
    #    called (class cmd_failed) and no stray survives (the 'holdout' labeller would leave one holding the reply descriptor).
    #    Before the fix a failed write/rename was followed by `;` and the exec: the labeller ran with no recorded group and nothing
    #    could reap what it left behind. Control: the same run with a working mv calls the labeller once, so "never called" is
    #    a property of the failing step and not of a labeller that was never wired in.
    local n1pid
    mkdir -p "$T/n1shim"; rm -f -- "$T/hold.pid"
    { printf '#!/usr/bin/env bash\nREAL=%q\n' "$(command -v mv)"; cat <<'N1S'
case "$*" in */call/*/pg.tmp*) exit 1 ;; esac
exec "$REAL" "$@"
N1S
    } > "$T/n1shim/mv"; chmod +x "$T/n1shim/mv"
    rows 1 gate "$YN" yes
    export JEV_CALIBRATE_ALIAS_CMD="$T/holdout" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=$((5 + 2 * SL)) JEV_CALIBRATE_KILL_GRACE_S=1 HOLD_S=$((30 + 10 * SL))
    RC=0; env PATH="$T/n1shim:$PATH" bash "$D/jev-calibrate.sh" --now --sample 1 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 0 "$RC" "N1 the run completes (a failed call is a labelling error, not a crash)"
    assert_eq 0 "$(calls holdout)" "N1 the group file could not be written: the labeller was never called"
    if [ ! -e "$T/hold.pid" ]; then ok "N1 no stray was started (the labeller never ran)"
    else n1pid="$(cat "$T/hold.pid" 2>/dev/null || true)"; fail "N1 a stray '$n1pid' exists: the labeller ran without a recorded group"; [[ "$n1pid" =~ ^[1-9][0-9]*$ ]] && [ "$n1pid" -gt 1 ] && kill -KILL "$n1pid" 2>/dev/null || true; fi
    assert_eq 1 "$(jqn "$THR" '.per_type.gate.label_error_classes.cmd_failed // -1')" "N1 the failed call is class cmd_failed"
    # N1b the WRITE itself fails (not the rename): a setsid shim puts a directory at <call dir>/pg.tmp, so `printf > pg.tmp` fails.
    #     With a `;` instead of `&&` the rename would still run (moving that directory to pg) and the labeller would be called.
    mkdir -p "$T/n1sshim"; rm -f -- "$T/hold.pid" "$ST" "$THR"; : > "$T/calls.holdout"
    { printf '#!/usr/bin/env bash\nREAL=%q\n' "$(command -v setsid)"; cat <<'N1SS'
for a in "$@"; do case "$a" in */call/*/pg) mkdir -p -- "$a.tmp" ;; esac; done
exec "$REAL" "$@"
N1SS
    } > "$T/n1sshim/setsid"; chmod +x "$T/n1sshim/setsid"
    RC=0; env PATH="$T/n1sshim:$PATH" bash "$D/jev-calibrate.sh" --now --sample 1 >"$T/o" 2>"$T/e" || RC=$?
    assert_eq 0 "$(calls holdout)" "N1b the group file could not be WRITTEN: the labeller was never called"
    if [ ! -e "$T/hold.pid" ]; then ok "N1b no stray was started"; else n1pid="$(cat "$T/hold.pid" 2>/dev/null || true)"; fail "N1b a stray '$n1pid' exists"; [[ "$n1pid" =~ ^[1-9][0-9]*$ ]] && [ "$n1pid" -gt 1 ] && kill -KILL "$n1pid" 2>/dev/null || true; fi
    assert_eq 1 "$(jqn "$THR" '.per_type.gate.label_error_classes.cmd_failed // -1')" "N1b the failed call is class cmd_failed"
    rm -f -- "$T/hold.pid" "$ST" "$THR"; : > "$T/calls.holdout"
    cal "$D" --sample 1
    assert_eq 1 "$(calls holdout)" "N1 control: with a working mv the labeller is called once"
    n1pid="$(cat "$T/hold.pid" 2>/dev/null || true)"
    if [[ "$n1pid" =~ ^[1-9][0-9]*$ ]] && [ "$n1pid" -gt 1 ] && kill -0 "$n1pid" 2>/dev/null; then fail "N1 control: the stray $n1pid of a normal call was not reaped"; kill -KILL "$n1pid" 2>/dev/null || true; else ok "N1 control: the stray of a normal call was reaped"; fi
  fi
  if begin MT1; then
    # MT1 (round 8, review S5) the commit's rename needs GNU mv -T: a startup probe refuses the run (rc 2, before any call) when
    #     mv cannot do it, instead of discovering that at the commit after every call was paid for. An mv shim fails any call that
    #     carries -fT; the labeller is never called and nothing is written. Control: a pass-through shim runs normally.
    mkdir -p "$T/mtshim"
    { printf '#!/usr/bin/env bash\nREAL=%q\n' "$(command -v mv)"; cat <<'MTS'
for a in "$@"; do [ "$a" = -fT ] && { echo "mv: invalid option -- T" >&2; exit 1; }; done
exec "$REAL" "$@"
MTS
    } > "$T/mtshim/mv"; chmod +x "$T/mtshim/mv"
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    RC=0; env PATH="$T/mtshim:$PATH" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 2 "$RC" "MT1 an mv without -T: refused (rc 2)"
    assert_eq 0 "$(calls ok)" "MT1 refused before any labelling call"
    assert_contains "$T/e" "mv -T" "MT1 the refusal names mv -T"
    if [ ! -e "$THR" ] && [ ! -e "$ST" ]; then ok "MT1 nothing was written"; else fail "MT1 thresholds or status exist after the refusal"; fi
    # MT1b an mv that ACCEPTS -T but ignores it (moves the file INTO a directory, rc 0, like a plain mv -f) is refused too: the
    #      probe renames a file onto a directory and requires the rename to FAIL and leave the source alone.
    { printf '#!/usr/bin/env bash\nREAL=%q\n' "$(command -v mv)"; cat <<'MTS2'
args=(); for a in "$@"; do [ "$a" = -fT ] || args+=("$a"); done
exec "$REAL" -f "${args[@]}"
MTS2
    } > "$T/mtshim/mv"; chmod +x "$T/mtshim/mv"; : > "$T/calls.ok"
    RC=0; env PATH="$T/mtshim:$PATH" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 2 "$RC" "MT1b an mv that ignores -T (moves into a directory): refused (rc 2)"
    assert_eq 0 "$(calls ok)" "MT1b refused before any labelling call"
    # MT1c an mv that "succeeds" onto a directory without doing anything (rc 0): the probe's own failure check catches it.
    # MT1d an mv that fails onto a directory but eats the source file: the probe's "source is left alone" check catches it.
    # Round 9 (review 6.1): each of the three remaining probe checks needs its own shim, or removing that check alone survives:
    # MT1e an mv that returns 0 for the plain rename WITHOUT creating the destination (and removes the source): only the
    #      "destination exists" check catches it; MT1f an mv that COPIES to the destination and keeps the source (rc 0): only the
    #      "source is gone" check catches it; MT1g an mv onto the directory that fails (rc 1) but leaves a COPY inside it: only
    #      the "nothing was moved into the directory" check catches it.
    for mt in c d e f g; do
      { printf '#!/usr/bin/env bash\nREAL=%q\nMODE=%q\n' "$(command -v mv)" "$mt"; cat <<'MTS3'
last="${!#}"; src="${@: -2:1}"
case "$last" in
  */mvt.d)
    case "$MODE" in
      c) exit 0 ;;
      d) rm -f -- "$src"; exit 1 ;;
      g) cp -- "$src" "$last/"; exit 1 ;;
    esac ;;
  */mvt.b)
    case "$MODE" in
      e) rm -f -- "$src"; exit 0 ;;
      f) cp -- "$src" "$last"; exit 0 ;;
    esac ;;
esac
exec "$REAL" "$@"
MTS3
      } > "$T/mtshim/mv"; chmod +x "$T/mtshim/mv"; : > "$T/calls.ok"
      RC=0; env PATH="$T/mtshim:$PATH" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
      assert_rc 2 "$RC" "MT1$mt a probe-defeating mv ($mt): refused (rc 2)"
      assert_eq 0 "$(calls ok)" "MT1$mt refused before any labelling call"
      assert_contains "$T/e" "mv -T" "MT1$mt the refusal names mv -T"
    done
    cal "$D" --sample 3
    assert_rc 0 "$RC" "MT1 golden-false: with a working mv the run completes"
  fi
  if begin N9; then
    # N9 (round 8, class sweep; pins a behaviour measured in review: `jq -Rr` over the samples file reports an error for a row whose ts
    #    has a type it cannot floor and CONTINUES with the next rows, and the calibrator's `|| true` hides the jq status; round 9: with jq 1.8.1
    #    the exit status reflects ONLY the last input row, so the `|| true` is exercised by N9b (bad row LAST), not by this middle-row case). The honest
    #    result is that the bad row is counted in SKIPPED and every good row (before and after it) is still calibrated: a failing row
    #    must neither abort the run nor silently shrink the sample. A jq that dies mid-stream is a residual (the lost rows would also
    #    land in SKIPPED, with no separate message): recorded in the round 8 README.
    local n9i n9rc
    : > "$SMP"
    for n9i in 1 2 3 4; do
      jq -nc --argjson ts $((1000+n9i)) '{ts:$ts,question:"is it safe?",question_type:"gate",criteria:{yes:"y",no:"n"},state_text:"s GT:yes",answer:"yes",confidence:0.95,endpoint:"local"}' >> "$SMP"
      if [ "$n9i" = 2 ]; then printf '%s\n' '{"ts":{"a":1},"question":"is it safe?","question_type":"gate","criteria":{"yes":"y","no":"n"},"state_text":"s GT:yes","answer":"yes","confidence":0.95,"endpoint":"local"}' >> "$SMP"; fi
    done
    export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    cal "$D" --sample 10
    assert_rc 0 "$RC" "N9 a row with an unfloorable ts does not abort the run"
    assert_eq 4 "$(jqn "$THR" '.per_type.gate.n')" "N9 the four good rows (before and after the bad one) are all calibrated"
    assert_contains "$T/o" "rows skipped as uncalibratable: 1 of 5" "N9 the bad row is counted as skipped (1 of 5), not silently dropped"
    # N9b round 9 (review 6.3): jq 1.8.1's exit status depends on the LAST input only (a bad row in the middle exits 0, a bad row LAST
    #     exits non-zero), so the case above never exercised the `|| true`. The same data with the bad row LAST must give the same
    #     result: rc 0, the four good rows calibrated, the bad row skipped.
    : > "$SMP"
    for n9i in 1 2 3 4; do
      jq -nc --argjson ts $((1000+n9i)) '{ts:$ts,question:"is it safe?",question_type:"gate",criteria:{yes:"y",no:"n"},state_text:"s GT:yes",answer:"yes",confidence:0.95,endpoint:"local"}' >> "$SMP"
    done
    printf '%s\n' '{"ts":{"a":1},"question":"is it safe?","question_type":"gate","criteria":{"yes":"y","no":"n"},"state_text":"s GT:yes","answer":"yes","confidence":0.95,"endpoint":"local"}' >> "$SMP"
    # control: THIS host's jq really exits non-zero for this file (else N9b would not reach the `|| true` and proves nothing)
    n9rc=0; ( . "$D/lib_calibrate_rows.sh"; jq -Rr "$JEV_CAL_JQ_RAW" "$SMP" >/dev/null 2>&1 ) || n9rc=$?
    if [ "$n9rc" -ne 0 ]; then ok "N9b control: jq exits non-zero ($n9rc) for a file whose LAST row is bad (the || true is exercised)"; else fail "N9b control: jq exits 0 for a bad LAST row on this host: the case would not reach the || true"; fi
    rm -f -- "$ST" "$THR"
    cal "$D" --sample 10
    assert_rc 0 "$RC" "N9b a bad row LAST (jq exits non-zero): the run is not aborted"
    assert_eq 4 "$(jqn "$THR" '.per_type.gate.n')" "N9b the four good rows before the bad last row are all calibrated"
    assert_contains "$T/o" "rows skipped as uncalibratable: 1 of 5" "N9b the last bad row is counted as skipped (1 of 5)"
  fi
  if begin N8; then
    # N8 (round 8, class sweep) cleanup steps whose failure used to be ignored now SAY so, and change no verdict: (a) the scratch dir
    #    the EXIT trap could not remove, (b) the staged copies it could not remove after a mid-commit rename failure (the RVC setup).
    local n8d
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    mkdir -p "$T/n8shim" "$T/n8tmp"
    { printf '#!/usr/bin/env bash\nT=%q\nREAL=%q\n' "$T" "$(command -v rm)"; cat <<'N8S'
last="${!#}"
case "$last" in
  "$T"/n8tmp/tmp.*/*) ;;
  "$T"/n8tmp/tmp.*) exit 1 ;;
  */.jev-stage.*) [ -e "$T/n8.stage" ] && exit 1 ;;
esac
exec "$REAL" "$@"
N8S
    } > "$T/n8shim/rm"; chmod +x "$T/n8shim/rm"
    RC=0; env TMPDIR="$T/n8tmp" PATH="$T/n8shim:$PATH" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 0 "$RC" "N8a a scratch dir that cannot be removed changes no verdict (rc 0)"
    assert_contains "$T/e" "could not remove the scratch dir" "N8a and the run says so"
    assert_eq 3 "$(jqn "$THR" '.per_type.gate.n')" "N8a the run itself completed (3 labelled)"
    for n8d in "$T"/n8tmp/tmp.*; do [ -d "$n8d" ] && rm -rf -- "${n8d:?}"; done
    # round 9 (review 6.2) GOLDEN-FALSE: the same warnings must be ABSENT when the cleanup works. A warning that is printed
    # unconditionally (the `||` turned into `;`) would pass every assertion above, so absence is asserted on a normal successful run
    # (real rm, same TMPDIR) and, below, on a run whose staged copies exist and ARE removed.
    RC=0; env TMPDIR="$T/n8tmp" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 0 "$RC" "N8c a normal successful run (working rm): rc 0"
    assert_not_contains "$T/e" "could not remove the scratch dir" "N8c golden-false: no scratch-dir warning when the scratch dir is removed"
    assert_not_contains "$T/e" "could not remove the staged copy" "N8c golden-false: no staged-copy warning on a normal successful run"
    assert_not_contains "$T/e" "warning:" "N8c golden-false: a normal successful run prints no warning of any kind"
    if compgen -G "$T/n8tmp/tmp.*" >/dev/null; then fail "N8c the scratch dir was left behind after a normal run"; else ok "N8c the scratch dir was removed after a normal run"; fi
    # (b) the staged copies: a rename failing at the evidence copy leaves the status copy staged; the rm that should remove it fails
    cal "$D" --sample 3; assert_rc 0 "$RC" "N8b setup: a good run"
    : > "$T/n8.stage"
    mkdir -p "$T/mvshim"
    printf '#!/usr/bin/env bash\nlast="${!#}"\ncase "$last" in */ev/jev-thresholds.json) exit 1 ;; esac\nexec %q "$@"\n' "$(command -v mv)" > "$T/mvshim/mv"; chmod +x "$T/mvshim/mv"
    RC=0; env JEV_NOW_EPOCH=1700000556 PATH="$T/n8shim:$T/mvshim:$PATH" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 3 "$RC" "N8b a mid-commit rename failure still exits 3"
    assert_contains "$T/e" "could not remove the staged copy" "N8b and a staged copy that could not be removed is said"
    rm -f -- "$T/n8.stage" "${JEV_EVIDENCE_DIR:?}"/.jev-stage.* "${JEV_CONFIG_DIR:?}"/.jev-stage.* "${JEV_STATE_DIR:?}"/.jev-stage.*
    # N8d GOLDEN-FALSE for (b): the same mid-commit rename failure, but a WORKING rm: the staged copies exist, are removed, and the
    # run says nothing about it (still exit 3: the rename failure is the verdict, not the cleanup).
    RC=0; env TMPDIR="$T/n8tmp" JEV_NOW_EPOCH=1700000557 PATH="$T/mvshim:$PATH" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 3 "$RC" "N8d a mid-commit rename failure with a working rm still exits 3"
    assert_contains "$T/e" "COMMIT INCOMPLETE" "N8d control: the staged-copy path was really taken (COMMIT INCOMPLETE)"
    assert_not_contains "$T/e" "could not remove the staged copy" "N8d golden-false: staged copies that ARE removed produce no staged-copy warning"
    assert_not_contains "$T/e" "could not remove the scratch dir" "N8d golden-false: and no scratch-dir warning"
    if compgen -G "$JEV_EVIDENCE_DIR/.jev-stage.*" >/dev/null || compgen -G "$JEV_CONFIG_DIR/.jev-stage.*" >/dev/null || compgen -G "$JEV_STATE_DIR/.jev-stage.*" >/dev/null; then fail "N8d a staged copy was left behind"; else ok "N8d no staged copy is left behind"; fi
    rm -f -- "${JEV_EVIDENCE_DIR:?}"/.jev-stage.* "${JEV_CONFIG_DIR:?}"/.jev-stage.* "${JEV_STATE_DIR:?}"/.jev-stage.*
  fi
  if begin N3; then
    # N3 (round 8, review N3) a signal that arrives during a commit whose rename then FAILS: the COMMIT INCOMPLETE line is printed,
    #    names the signal, and the run exits 3; it must not claim the commit was completed (it was not). An mv shim sends TERM to the
    #    calibrator from inside the first rename and fails it. The window the fix closes (a signal between the restored handler and
    #    the line) cannot be hit deterministically; this pins the observable result of the path.
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    mkdir -p "$T/n3shim"; rm -f -- "$T/n3.sent"
    { printf '#!/usr/bin/env bash\nT=%q\n' "$T"; cat <<'N3S'
last="${!#}"
case "$last" in
  */home/.config/jev/jev-thresholds.json)
    if [ "${PPID:-0}" -gt 1 ] && tr '\0' ' ' < "/proc/$PPID/cmdline" 2>/dev/null | grep -q 'jev-calibrate\.sh'; then
      kill -TERM "$PPID"; echo sent >> "$T/n3.sent"; exit 1
    fi ;;
esac
exec "$REAL" "$@"
N3S
    } | sed "s|^T=|REAL=$(command -v mv)\nT=|" > "$T/n3shim/mv"; chmod +x "$T/n3shim/mv"
    RC=0; env PATH="$T/n3shim:$PATH" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_eq 1 "$(grep -c . "$T/n3.sent" 2>/dev/null || true)" "N3 control: the TERM was sent once, from inside the failing rename"
    assert_rc 3 "$RC" "N3 a TERM during a commit whose rename fails: exit 3"
    assert_contains "$T/e" "COMMIT INCOMPLETE" "N3 the COMMIT INCOMPLETE line is printed"
    assert_contains "$T/e" "a signal also arrived during the commit" "N3 and it names the signal"
    assert_not_contains "$T/e" "the commit was completed first" "N3 and makes no claim that the commit was completed"
  fi
  if begin N6; then
    # N6 (round 8, review N6) STRUCTURAL pin, not a behavioural test (no hook can place a signal inside the one statement it guards):
    #    the EXIT trap function ignores INT and TERM as its FIRST action, directly after capturing $?, before any other statement.
    #    The two lines below are what the pin reads; it is grep-class evidence and is recorded as such in the evidence README.
    local n6body
    n6body="$(awk '/^_jev_on_exit\(\) \{/{f=1;next} f&&/^\}/{exit} f{print}' "$D/jev-calibrate.sh" | sed -n '1,2p' | sed -E 's/[[:space:]]+#.*$//')"
    assert_eq $'  local rc=$?\n  trap \'\' INT TERM' "$n6body" "N6 _jev_on_exit starts with 'local rc=\$?' then ignores INT/TERM (structural pin)"
  fi
  if begin N6b; then
    # N6b (round 9 review 6.4; round 10 F1: STRUCTURAL) BEHAVIOURAL pin of what N6 only pins as text: INT and TERM that arrive while the
    #     run is working, or while its EXIT trap is already cleaning up, cannot cut the cleanup short. A labeller that ignores TERM
    #     (hangkeep) keeps the EXIT trap waiting for its KILL grace (3 s here), so there is a real window: after the first signal the
    #     run marks itself stopped (the `stop` file), THEN the second signal is sent inside that window.
    #     Round 10 (F1): the round-9 test started the run with `&` from this non-interactive shell, and a background command of a
    #     non-interactive shell has SIGINT IGNORED on entry; bash cannot trap a signal that was ignored on entry, so every INT in N6b
    #     was a no-op and the mutant `trap '' INT TERM` -> `trap '' TERM` survived. The run is now started through a launcher that
    #     resets SIGINT to the default before exec (python3, same pid), and the test PROVES it each time (SigIgn of the process has the
    #     INT bit clear) and proves the old way was blind (control needle: a plain `sleep 30 &` shows the INT bit set).
    #     The class is signal x path, one behavioural case per member (6 + the control):
    #       during-work:           INT alone, TERM alone
    #       during-EXIT-wait:      INT then TERM, TERM then INT   (a second signal of the OTHER kind)
    #       second-signal:         INT then INT, TERM then TERM   (a second signal of the SAME kind)
    local n6p n6w n6s n6rc n6hp n6sig n6first n6second n6want n6ign n6id
    n6_sigign() { awk '/^SigIgn:/{print $2}' "/proc/$1/status" 2>/dev/null; }
    sleep 30 & n6p=$!; jev_track_pid "$n6p"
    n6ign="$(n6_sigign "$n6p")"; kill -KILL "$n6p" 2>/dev/null; wait "$n6p" 2>/dev/null || true
    if [[ "$n6ign" =~ ^[0-9a-f]+$ ]]; then assert_eq 2 "$(( 0x$n6ign & 2 ))" "N6b control needle (positive): a plain background 'sleep &' of this non-interactive shell has SIGINT ignored (the round-9 blind spot, seen by the instrument)"; else fail "N6b control: SigIgn unreadable for the plain background process ('$n6ign')"; fi
    for n6sig in "INT:" "TERM:" "INT:TERM" "TERM:INT" "INT:INT" "TERM:TERM"; do
      n6first="${n6sig%%:*}"; n6second="${n6sig#*:}"; n6id="N6b/$n6first/${n6second:-none}"
      n6want=143; [ "$n6first" = INT ] && n6want=130
      rows 1 gate "$YN" yes; rm -f -- "$T/hold.pid"; rm -rf -- "${T:?}/n6tmp"; mkdir -p "$T/n6tmp"
      export JEV_CALIBRATE_ALIAS_CMD="$T/hangkeep" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=$((60 + 10 * SL)) JEV_CALIBRATE_KILL_GRACE_S=3 HOLD_S=$((60 + 10 * SL))
      python3 -I -c 'import os, signal, sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.execvp(sys.argv[1], sys.argv[1:])' \
        env TMPDIR="$T/n6tmp" bash "$D/jev-calibrate.sh" --now --sample 1 >"$T/o" 2>"$T/e" & n6p=$!; jev_track_pid "$n6p"
      n6w=0; while [ ! -s "$T/hold.pid" ] && [ "$n6w" -lt $((100 * (1 + SL))) ]; do sleep 0.1; n6w=$((n6w + 1)); done
      n6hp="$(cat "$T/hold.pid" 2>/dev/null || true)"
      if [[ "$n6hp" =~ ^[1-9][0-9]*$ ]] && [ "$n6hp" -gt 1 ] && kill -0 "$n6hp" 2>/dev/null && [ "$n6p" -gt 1 ]; then
        n6ign="$(n6_sigign "$n6p")"
        if [[ "$n6ign" =~ ^[0-9a-f]+$ ]]; then assert_eq 0 "$(( 0x$n6ign & 2 ))" "$n6id control (negative): the run was started with SIGINT NOT ignored, so its INT trap is reachable"; else fail "$n6id control: SigIgn unreadable ('$n6ign')"; fi
        kill -"$n6first" "$n6p"
        n6w=0; while ! compgen -G "$T/n6tmp/*/stop" >/dev/null && [ "$n6w" -lt $((15 * (1 + SL))) ]; do sleep 0.05; n6w=$((n6w + 1)); done
        if compgen -G "$T/n6tmp/*/stop" >/dev/null; then ok "$n6id the first $n6first put the run into its EXIT cleanup (stop mark: its INT/TERM trap ran)"; else fail "$n6id no stop mark after the first $n6first"; fi
        if [ -n "$n6second" ]; then
          if kill -0 "$n6p" 2>/dev/null; then ok "$n6id control: the run is still cleaning up when the second signal is sent"; else fail "$n6id control: the run was already gone before the second signal (no window)"; fi
          kill -"$n6second" "$n6p" 2>/dev/null || true
        fi
        n6rc=0; wait "$n6p" || n6rc=$?
        assert_rc "$n6want" "$n6rc" "$n6id the signalled run exits $n6want (the first signal's code)"
        n6w=0; while kill -0 "$n6hp" 2>/dev/null && [ "$n6w" -lt $((50 * (1 + SL))) ]; do sleep 0.1; n6w=$((n6w + 1)); done
        if kill -0 "$n6hp" 2>/dev/null; then fail "$n6id the call's stray $n6hp survived: the cleanup was cut short"; kill -KILL "$n6hp" 2>/dev/null || true
        else ok "$n6id the call's group was reaped to the end"; fi
        if compgen -G "$T/n6tmp/tmp.*" >/dev/null; then fail "$n6id the scratch dir was left behind: the cleanup was cut short"; else ok "$n6id the scratch dir was removed"; fi
      else
        fail "$n6id the hangkeep labeller never reported a usable pid (got '$n6hp')"
        [ "$n6p" -gt 1 ] && kill -KILL "$n6p" 2>/dev/null; wait "$n6p" 2>/dev/null || true
      fi
      for n6s in "$T"/n6tmp/tmp.*; do [ -d "$n6s" ] && rm -rf -- "${n6s:?}"; done
    done
  fi
  if begin MV1; then
    # MV1 (F-H) the destination of every commit rename is a FILE. A directory in its place is refused while staging (nothing is
    #     renamed); a directory that appears between staging and the rename (an mv shim creates it) fails that rename (mv -T never
    #     moves the temp INTO the directory): COMMIT INCOMPLETE, exit 3.
    local mvev="$JEV_EVIDENCE_DIR/jev-thresholds.json" mvst0
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    cal "$D" --sample 3; assert_rc 0 "$RC" "MV1 setup: a good run"
    rm -f -- "$mvev"; mkdir -- "$mvev"; mvst0="$(jq -r .last_run_ts "$ST")"
    RC=0; env JEV_NOW_EPOCH=1700000888 bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 3 "$RC" "MV1 the evidence copy's path is a directory: exit 3"
    assert_eq "1700000000 $mvst0" "$(jq -r .calibrated_at "$THR") $(jq -r .last_run_ts "$ST")" "MV1 nothing was renamed (the config copy and the status are unchanged)"
    assert_eq "" "$(ls -A "$mvev" 2>/dev/null)" "MV1 and nothing was moved into the directory"
    rmdir -- "${mvev:?}"
    mkdir -p "$T/mvshim2"
    { printf '#!/usr/bin/env bash\nREAL=%q\n' "$(command -v mv)"; cat <<'MV'
last="${!#}"
case "$last" in */ev/jev-thresholds.json) mkdir -p -- "$last" ;; esac
exec "$REAL" "$@"
MV
    } > "$T/mvshim2/mv"; chmod +x "$T/mvshim2/mv"
    RC=0; env JEV_NOW_EPOCH=1700000889 PATH="$T/mvshim2:$PATH" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 3 "$RC" "MV1 a directory appears at the destination just before its rename: exit 3"
    assert_contains "$T/e" "COMMIT INCOMPLETE" "MV1 and says COMMIT INCOMPLETE"
    assert_eq "" "$(ls -A "$mvev" 2>/dev/null)" "MV1 the temp was not moved INTO the directory (mv -T)"
    if [ -d "$mvev" ]; then rmdir -- "${mvev:?}" 2>/dev/null || true; fi
  fi
  if begin FC1; then
    # FC1 (round 7, S3 / reviewer mutant M-A) a signal that arrives AFTER the commit, while the old backups are pruned, still exits
    #     130/143 and says so ("the commit was completed first"): the exit code alone must never read as "nothing was written".
    #     The INT/TERM handler restored after the commit must be the one that knows the commit is done (_jev_sigexit). An rm shim
    #     sends the signal to the calibrator at the first prune of an old backup (7 old copies are seeded, so the prune runs).
    local fcsig fcrc fcn=0
    mkdir -p "$T/fcshim"
    for fcsig in TERM INT; do
      fcrc=143; [ "$fcsig" = INT ] && fcrc=130
      fcn=$((fcn + 1)); rm -f -- "$T/fc.sent"
      rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
      mkdir -p "$JEV_CONFIG_DIR" "$JEV_EVIDENCE_DIR"
      for k in 1 2 3 4 5 6 7; do : > "$JEV_CONFIG_DIR/jev-thresholds.150000000$k.json"; done
      { printf '#!/usr/bin/env bash\nT=%q\nSIG=%q\nREAL=%q\n' "$T" "$fcsig" "$(command -v rm)"; cat <<'FC'
case "$*" in
  *jev-thresholds.1500000*.json*)
    if [ ! -e "$T/fc.sent" ] && [ "${PPID:-0}" -gt 1 ] && tr '\0' ' ' < "/proc/$PPID/cmdline" 2>/dev/null | grep -q 'jev-calibrate\.sh'; then
      echo sent >> "$T/fc.sent"; kill -"$SIG" "$PPID"
    fi ;;
esac
exec "$REAL" "$@"
FC
      } > "$T/fcshim/rm"; chmod +x "$T/fcshim/rm"
      RC=0; env JEV_NOW_EPOCH=1700000700 PATH="$T/fcshim:$PATH" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
      assert_eq 1 "$(grep -c . "$T/fc.sent" 2>/dev/null || true)" "FC1/$fcsig control: the signal was sent once, from inside the prune of an old backup"
      assert_rc "$fcrc" "$RC" "FC1/$fcsig a SIG$fcsig during the prune (after the commit): the run exits $fcrc"
      assert_contains "$T/e" "the commit was completed first" "FC1/$fcsig and says the commit was completed first"
      assert_eq "1700000700 1700000700 1700000700" "$(jq -r .calibrated_at "$THR" 2>/dev/null) $(jq -r .calibrated_at "$JEV_EVIDENCE_DIR/jev-thresholds.json" 2>/dev/null) $(jq -r .last_run_ts "$ST" 2>/dev/null)" "FC1/$fcsig both thresholds copies and the status carry the new run"
      rm -f -- "${JEV_CONFIG_DIR:?}"/jev-thresholds.[0-9]*.json "${JEV_EVIDENCE_DIR:?}"/jev-thresholds.[0-9]*.json
    done
    # control: the same run with no signal (the shim is on PATH, nothing sent) exits 0 and prints no such line
    rm -f -- "$T/fc.sent"; for k in 1 2 3 4 5 6 7; do : > "$JEV_CONFIG_DIR/jev-thresholds.150000000$k.json"; done
    { printf '#!/usr/bin/env bash\nexec %q "$@"\n' "$(command -v rm)"; } > "$T/fcshim/rm"; chmod +x "$T/fcshim/rm"
    RC=0; env JEV_NOW_EPOCH=1700000701 PATH="$T/fcshim:$PATH" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 0 "$RC" "FC1 control: no signal, rc 0"
    assert_not_contains "$T/e" "the commit was completed first" "FC1 control: and no such line"
    rm -f -- "${JEV_CONFIG_DIR:?}"/jev-thresholds.[0-9]*.json "${JEV_EVIDENCE_DIR:?}"/jev-thresholds.[0-9]*.json
  fi
  if begin PF1a; then
    # PF1a (round 7, reviewer mutant M-B) a reader that keeps the right NUMBER of bytes with ALTERED content is refused: the probe
    #      compares the whole of what the reader wrote with 'xxxxyy', not its first four bytes (altertail: 'xxxxzz'; alterhead:
    #      'wwwwyy' - both lengths are right). Control: the correct reader (good) is accepted by the same seam (PF1c).
    pf_case "$D" "PF1a altertail (xxxxzz)" "$(pfx altertail)"
    assert_contains "$T/e" "kept 'xxxxzz'" "PF1a altertail: the refusal names what the reader kept"
    pf_case "$D" "PF1a alterhead (wwwwyy)" "$(pfx alterhead)"
    assert_contains "$T/e" "kept 'wwwwyy'" "PF1a alterhead: the refusal names what the reader kept"
  fi
  if begin MV2; then
    # MV2 (round 7, reviewer mutant M-C) the BACKUP copy's path is a directory (the evidence file itself is a regular file): the
    #     backup is refused while STAGING, so nothing is renamed - both config files and the status are exactly as they were. Without
    #     the check in stage_copy the config copy is renamed first and the evidence backup rename then fails (COMMIT INCOMPLETE).
    local mv2bk="$JEV_EVIDENCE_DIR/jev-thresholds.1700000999.json" mv2st0
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    cal "$D" --sample 3; assert_rc 0 "$RC" "MV2 setup: a good run (the evidence file is a regular file)"
    mv2st0="$(jq -r .last_run_ts "$ST")"; [ -f "$JEV_EVIDENCE_DIR/jev-thresholds.json" ] || fail "MV2 setup: no evidence file"
    mkdir -- "$mv2bk"
    RC=0; env JEV_NOW_EPOCH=1700000999 bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 3 "$RC" "MV2 the evidence backup's path is a directory: exit 3"
    assert_contains "$T/e" "it is a directory, not a file" "MV2 and the refusal says why (at staging)"
    assert_not_contains "$T/e" "COMMIT INCOMPLETE" "MV2 so no rename was attempted"
    assert_eq "1700000000 1700000000 $mv2st0" "$(jq -r .calibrated_at "$THR") $(jq -r .calibrated_at "$JEV_EVIDENCE_DIR/jev-thresholds.json") $(jq -r .last_run_ts "$ST")" "MV2 the config copy, the evidence copy and the status are unchanged"
    assert_eq "" "$(ls -A "$mv2bk" 2>/dev/null)" "MV2 and nothing was moved into the directory"
    rmdir -- "${mv2bk:?}" 2>/dev/null || true
  fi
  if begin MG1e; then
    # MG1e (round 7, reviewer mutant M-D) the own-group regex accepts 1 to 7 digits and no more, on the stat path (the fixture feeds
    #      the pgrp, so it does not depend on this host's pids): 6 digits (control) and 7 digits (1234567) are accepted and reported,
    #      8 digits (12345678) is refused (rc 2) - with ps shadowed to garbage so the fallback cannot rescue it.
    local mgd mgn
    for mgd in 123456 1234567; do
      rm -rf -- "${T:?}/mgst"; mkdir -p "$T/mgst"
      printf '4242 (a) S 4000 %s 888 0 -1 4194560 0\n' "$mgd" > "$T/mgstat"
      RC=0; env JEV_STATE_DIR="$T/mgst" JEV_SELF_STAT_FILE="$T/mgstat" JEV_SELF_PGID_REPORT=1 PATH="$T/mgbin:$PATH" bash "$D/jev-calibrate.sh" --now --dry-run >"$T/o" 2>"$T/e" || RC=$?
      assert_rc 1 "$RC" "MG1e a $(printf %s "$mgd" | wc -c)-digit group ($mgd) is accepted (nothing to calibrate: rc 1)"
      assert_contains "$T/e" "own process group $mgd" "MG1e and reported as the own group"
    done
    mgn=12345678
    printf '4242 (a) S 4000 %s 888 0 -1 4194560 0\n' "$mgn" > "$T/mgstat"
    RC=0; env JEV_STATE_DIR="$T/mgst" JEV_SELF_STAT_FILE="$T/mgstat" JEV_SELF_PGID_REPORT=1 PATH="$T/mgbin:$PATH" bash "$D/jev-calibrate.sh" --now --dry-run >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 2 "$RC" "MG1e an 8-digit group ($mgn) is refused: rc 2"
    assert_contains "$T/e" "cannot read this run's own process group" "MG1e and says it cannot read its own group"
    # the same 8 digits through the ps fallback (stat unreadable): refused at the final check too (the 7-digit bound is checked twice)
    mkdir -p "$T/mgbin8"; printf '#!/usr/bin/env bash\necho 12345678\n' > "$T/mgbin8/ps"; chmod +x "$T/mgbin8/ps"
    RC=0; env JEV_STATE_DIR="$T/mgst" JEV_SELF_STAT_FILE="$T/no-such-stat" JEV_SELF_PGID_REPORT=1 PATH="$T/mgbin8:$PATH" bash "$D/jev-calibrate.sh" --now --dry-run >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 2 "$RC" "MG1e an 8-digit group from the ps fallback is refused: rc 2"
  fi
  if begin P1; then
    # P1 (F-I) pruning the old thresholds copies is safe for a config dir whose path holds a space ("$T/c fg"): the copies are an
    #    array from a glob, never a word-split ls, so neither a file named like the first word ("$T/c") nor the same names relative
    #    to the cwd ("fg/...") are touched. Exactly the 5 newest copies are kept.
    local pdir="$T/c fg" pcwd="$T/p1cwd" k pleft
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    mkdir -p "$pdir" "$pcwd/fg"; : > "$T/c"
    RC=0; ( cd "$pcwd" && env JEV_CONFIG_DIR="$pdir" JEV_NOW_EPOCH=1699999000 bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" ) || RC=$?
    assert_rc 0 "$RC" "P1 setup: a good run into a config dir whose path holds a space"
    for k in 1 2 3 4 5 6 7; do printf '{}\n' > "$pdir/jev-thresholds.169999900$k.json"; : > "$pcwd/fg/jev-thresholds.169999900$k.json"; done
    RC=0; ( cd "$pcwd" && env JEV_CONFIG_DIR="$pdir" JEV_NOW_EPOCH=1700000000 bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" ) || RC=$?
    assert_rc 0 "$RC" "P1 the second run completes"
    assert_not_contains "$T/e" "could not prune the old copy" "P1 golden-false: pruning that works prints no prune warning"
    pleft="$(cd "$pdir" && ls -1 -- jev-thresholds.[0-9]*.json 2>/dev/null | tr '\n' ' ')"
    assert_eq "jev-thresholds.1699999004.json jev-thresholds.1699999005.json jev-thresholds.1699999006.json jev-thresholds.1699999007.json jev-thresholds.1700000000.json " "$pleft" "P1 exactly the 5 newest copies are kept"
    if [ -e "$T/c" ]; then ok "P1 a file named like the path's first word survives"; else fail "P1 the file $T/c (the path's first word) was deleted by the prune"; fi
    assert_eq 7 "$(ls -1A "$pcwd/fg" | grep -c .)" "P1 no path relative to the cwd was pruned"
  fi
  # PF1* (F-A) the reply cap reader is checked by its BEHAVIOUR once per run, before any call (§11.4.201(11)): fed one byte at a
  #   time, then more than the cap, it must keep EXACTLY the cap and stop. Each wrong reader below (through the JEV_TEST-only seam
  #   JEV_TEST_CAP_READER) must be refused with rc 2 and no call; a correct one (PF1c) must be accepted.
  if begin PF1r; then pf_case "$D" "PF1r a reader that does one read (counts reads, not bytes)" "$(pfx readonce)"; fi
  if begin PF1u; then pf_case "$D" "PF1u a reader with no cap" "$PF_UNCAPPED"; fi
  if begin PF1n; then pf_case "$D" "PF1n a reader that stops reading at the cap but never exits" "$(pfx capnoexit)"; fi
  if begin PF1o; then pf_case "$D" "PF1o a reader that keeps one byte over the cap" "$(pfx overcap)"; fi
  if begin PF1c; then
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    RC=0; env JEV_TEST_CAP_READER="$(pfx good)" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 0 "$RC" "PF1c control: a correct reader through the same seam is accepted (rc 0)"
    assert_eq 3 "$(calls ok)" "PF1c control: and three calls were made"
  fi
  if begin PF1p; then
    # PF1p the reader seam is JEV_TEST-only: without JEV_TEST a wrong reader in JEV_TEST_CAP_READER is ignored (the production
    #      reader is probed and passes). The host seams are dropped too (they are JEV_TEST-only as well); --dry-run writes nothing.
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    RC=0; env -u JEV_TEST -u JEV_MEMINFO_FILE -u JEV_NPROC_LIMIT -u JEV_NPROC_USED JEV_TEST_CAP_READER="$(pfx readonce)" bash "$D/jev-calibrate.sh" --now --sample 3 --dry-run >"$T/o" 2>"$T/e" || RC=$?
    assert_not_contains "$T/e" "failed its behaviour probe" "PF1p without JEV_TEST the reader seam is ignored (the production reader passes its probe)"
    if [ "$RC" != 2 ]; then ok "PF1p and the run is not refused (rc $RC)"; else fail "PF1p the run was refused with rc 2: $(head -c 200 "$T/e" | tr '\n' ' ')"; fi
  fi
  if begin PF1b; then
    # PF1b the readers the round-5 code and its obvious alternatives used, on GNU coreutils: dd iflag=count_bytes (counts READS on
    #      a pipe), head -c (stdio buffering) and dd iflag=count_bytes,fullblock - each must be refused by the probe
    if [ "$GNU_OK" = yes ]; then
      local gdd ghd; gdd="$(printf %q "$T/gnubin/dd")"; ghd="$(printf %q "$T/gnubin/head")"
      pf_case "$D" "PF1b GNU dd iflag=count_bytes" "exec $gdd if=\"\$2\" of=\"\$3\" bs=65536 iflag=count_bytes count=\"\$1\" status=none"
      pf_case "$D" "PF1b GNU head -c" "exec $ghd -c \"\$1\" -- \"\$2\" > \"\$3\""
      pf_case "$D" "PF1b GNU dd iflag=count_bytes,fullblock" "exec $gdd if=\"\$2\" of=\"\$3\" bs=65536 iflag=count_bytes,fullblock count=\"\$1\" status=none"
    else assert_skip "PF1b GNU coreutils not found as /usr/bin/gnu<tool>"; fi
    # informational (no assertion): the round-5 reader on this host's DEFAULT dd, whatever flavour it is
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1; : > "$T/calls.ok"
    RC=0; env JEV_TEST_CAP_READER='exec dd if="$2" of="$3" bs=65536 iflag=count_bytes count="$1" status=none' bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    echo "# PF1b info: default dd ($(dd --version 2>/dev/null | head -1)) iflag=count_bytes as the reader: rc $RC, calls $(calls ok)$(grep -o '; behaviour probe (.*); a labeller' "$T/e" | head -1)$(grep -o 'behaviour probe (.*); a labeller' "$T/e" | sed 's/^/, /; s/; a labeller$//' | head -1)"
  fi
}

# ---------------- scheduler ----------------
run_scheduler_cases() { # run_scheduler_cases <scripts dir>
  local D="$1" W kv name
  W="$(mktemp -d "$T/schwrap.XXXXXX")"; cp "$D/"*.sh "$W/"; cp -r "$D/systemd" "$W/"
  printf '#!/usr/bin/env bash\necho "called $* P=${JEV_CALIBRATE_PARALLEL:-} nice=$(nice) io=$(ionice -p $$ 2>/dev/null | cut -d: -f1)" >> "%s"\nexit "${FAKECAL_RC:-0}"\n' "$T/fakecal.log" > "$W/jev-calibrate.sh"
  printf 'some avg10=0.00 avg60=0 avg300=0 total=0\n' > "$T/psi_quiet"
  printf 'some avg10=30.00 avg60=0 avg300=0 total=0\n' > "$T/psi_hot"
  printf 'some avg10=8.00 avg60=0 avg300=0 total=0\n' > "$T/psi_mid"
  echo "40.0 1 1 1/1 1" > "$T/load_busy"; echo "0.1 1 1 1/1 1" > "$T/load_quiet"
  sbegin() { # sbegin <ID> -> 0 when selected; quiet CPU/mem PSI, busy load, counters reset
    [ -z "$CASES" ] || case " $CASES " in *" $1 "*) ;; *) return 1 ;; esac
    local v; for v in $(compgen -e | grep '^JEV_CALIBRATE_' || true); do [ "$v" = JEV_CALIBRATE_MIN_SAMPLE ] || unset "$v"; done
    unset FAKECAL_RC JEV_SCHED_RMW_DELAY_S
    export JEV_PSI_CPU_FILE="$T/psi_quiet" JEV_PSI_MEM_FILE="$T/psi_quiet" JEV_LOADAVG_FILE="$T/load_busy" JEV_NPROC=16
    rm -f "$JEV_STATE_DIR/calibration-schedule.state.json" "$JEV_STATE_DIR/calibration-schedule.log" "$JEV_STATE_DIR/calibration-schedule.lock"; : > "$T/fakecal.log"
    return 0; }
  runs() { bash "$W/jev-calibrate-schedule.sh" --run "${1:-daily}" >"$T/so" 2>&1; }
  fcalls() { grep -c called "$T/fakecal.log" || true; }
  if sbegin B1; then
    # B1 starvation bound: N=3 -> skips 1,2 then the 3rd busy window forces a low-priority serial run
    export JEV_CALIBRATE_MAX_BUSY_SKIPS=3
    runs; runs
    assert_eq 0 "$(fcalls)" "B1 two busy windows: still waiting"
    runs
    assert_eq 1 "$(fcalls)" "B1 third busy window: forced run (no starvation)"
    assert_contains "$JEV_STATE_DIR/calibration-schedule.log" "starvation-bound" "B1 the forced run is logged with its reason"
    assert_contains "$T/fakecal.log" "P=1" "B1 forced run is serial (JEV_CALIBRATE_PARALLEL=1)"
    assert_contains "$T/fakecal.log" "nice=19" "S1 the forced run runs at nice 19"
    if command -v ionice >/dev/null 2>&1; then assert_contains "$T/fakecal.log" "io=idle" "B1 forced run is in the idle IO class"; fi
    assert_eq 0 "$(jq -r '.busy_skips' "$JEV_STATE_DIR/calibration-schedule.state.json" 2>/dev/null)" "B1 counter reset after a run"
  fi
  if sbegin B2; then
    # B2/S2 a memory-PSI emergency is never overridden, however long the starvation (CPU PSI quiet, load busy)
    export JEV_CALIBRATE_MAX_BUSY_SKIPS=2 JEV_PSI_MEM_FILE="$T/psi_hot"
    for _ in 1 2 3 4 5; do runs; done
    assert_eq 0 "$(fcalls)" "B2/S2 memory PSI above the hard ceiling: never forced (§12.6), even with quiet CPU PSI"
  fi
  if sbegin S3; then
    # S3 the SOFT memory gate: memory PSI 8 (> 5, < 20), CPU quiet, load low -> skipped, not run
    export JEV_CALIBRATE_MAX_BUSY_SKIPS=16 JEV_PSI_MEM_FILE="$T/psi_mid" JEV_LOADAVG_FILE="$T/load_quiet"
    runs
    assert_eq 0 "$(fcalls)" "S3 memory PSI 8 > 5 with quiet CPU and low load: skipped"
    assert_contains "$JEV_STATE_DIR/calibration-schedule.log" "mem-psi-avg10=8.00" "S3 skip reason names memory PSI"
    export JEV_PSI_MEM_FILE="$T/psi_quiet"; : > "$T/fakecal.log"; rm -f "$JEV_STATE_DIR/calibration-schedule.state.json"
    runs
    assert_eq 1 "$(fcalls)" "S3 control: a quiet host runs at once"
  fi
  if sbegin B3; then
    # B3 busy skips are counted only when there is work: a trigger below threshold is not a starved window
    : > "$SMP"; export JEV_CALIBRATE_MAX_BUSY_SKIPS=16
    runs trigger
    assert_contains "$T/so" "new samples" "B3 trigger without work reports below-threshold, not host-busy"
    assert_eq 0 "$(jq -r '.busy_skips // 0' "$JEV_STATE_DIR/calibration-schedule.state.json" 2>/dev/null || echo 0)" "B3 no busy skip counted without work"
  fi
  if sbegin B4; then
    # B4 quiet host runs normally (not forced), counter stays 0
    export JEV_LOADAVG_FILE="$T/load_quiet"; runs
    assert_eq 1 "$(fcalls)" "B4 quiet host: runs"
    assert_not_contains "$T/fakecal.log" "P=1" "B4 quiet host: parallelism left to the calibrator"
  fi
  if sbegin B5; then
    # B5 the bound is validated consumer DATA
    JEV_CALIBRATE_MAX_BUSY_SKIPS=abc bash "$W/jev-calibrate-schedule.sh" --run daily >/dev/null 2>&1; assert_rc 2 "$?" "B5 non-integer bound: rc 2"
    JEV_CALIBRATE_MAX_BUSY_SKIPS=0 bash "$W/jev-calibrate-schedule.sh" --run daily >/dev/null 2>&1; assert_rc 2 "$?" "B5 zero bound: rc 2 (a bound must exist)"
  fi
  if sbegin C1; then
    # C1 (F7) the PSI / loadavg / nproc seams are test-only: without JEV_TEST the real host inputs decide
    printf 'some avg10=31.37 avg60=0 avg300=0 total=0\n' > "$T/psi_odd"
    export JEV_PSI_CPU_FILE="$T/psi_odd" JEV_CALIBRATE_MAX_BUSY_SKIPS=16
    env -u JEV_TEST bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1 || true
    assert_not_contains "$JEV_STATE_DIR/calibration-schedule.log" "cpu-psi-avg10=31.37" "C1 without JEV_TEST the CPU PSI seam is ignored"
    rm -f "$JEV_STATE_DIR/calibration-schedule.log"; runs
    assert_contains "$JEV_STATE_DIR/calibration-schedule.log" "cpu-psi-avg10=31.37" "C1 control: with JEV_TEST=1 the seam is honoured"
  fi
  if sbegin C2; then
    # C2 (F4) every scheduler knob is validated strictly at the start of --run (rc 2, nothing run)
    local -a BADS=(JEV_CALIBRATE_MAX_CPU_PSI=abc JEV_CALIBRATE_MAX_CPU_PSI=-1 JEV_CALIBRATE_MAX_MEM_PSI=1.2.3 JEV_CALIBRATE_MAX_LOAD_PER_CPU= JEV_CALIBRATE_HARD_MEM_PSI=x
      JEV_CALIBRATE_TRIGGER_N=0 JEV_CALIBRATE_WEEKLY_SAMPLE=abc JEV_CALIBRATE_MAX_BUSY_SKIPS=01 JEV_NPROC=0)
    export JEV_LOADAVG_FILE="$T/load_quiet"
    for kv in "${BADS[@]}"; do
      name="${kv%%=*}"; : > "$T/fakecal.log"; rc=0
      env "$kv" bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1 || rc=$?
      if [ "$rc" = 2 ] && grep -q "$name" "$T/so" && [ "$(fcalls)" = 0 ]; then ok "C2 refused (rc 2, names the knob, nothing run): $kv"; else fail "C2 '$kv': rc=$rc calls=$(fcalls) out=$(head -c 100 "$T/so" | tr '\n' ' ')"; fi
    done
    : > "$T/fakecal.log"; runs; assert_eq 1 "$(fcalls)" "C2 control: valid defaults run"
  fi
  if sbegin C3; then
    # C3 a calibrator that reports rc 75 (another run in progress) is a logged skip, not a failed unit
    export JEV_LOADAVG_FILE="$T/load_quiet" FAKECAL_RC=75
    bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1; assert_rc 0 "$?" "C3 rc 75 from the calibrator: the scheduler exits 0"
    assert_contains "$T/so" "another calibration run is in progress" "C3 and says so"
    export FAKECAL_RC=7
    bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1; assert_rc 7 "$?" "C3 control: any other failing rc still fails the unit"
    # round 3, T4: a calibrator killed by a signal (137 SIGKILL, 143 SIGTERM) fails the unit with that rc; it is never a skip
    export FAKECAL_RC=137
    bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1; assert_rc 137 "$?" "C3 rc 137 (killed) fails the unit"
    export FAKECAL_RC=143
    bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1; assert_rc 143 "$?" "C3 rc 143 (terminated) fails the unit"
    # round 5, F1: rc 3 (internal error) fails the unit; rc 1 (nothing to calibrate, ONLY that) is an honest outcome, exit 0
    export FAKECAL_RC=3
    bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1; assert_rc 3 "$?" "C3 rc 3 (internal error) fails the unit with 3"
    export FAKECAL_RC=1
    bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1; assert_rc 0 "$?" "C3 rc 1 (nothing to calibrate): the scheduler exits 0"
  fi
  if sbegin C4; then
    # C4 (F3) concurrent scheduler windows never lose a busy_skips increment (the read-modify-write is serialised)
    # round 3, T2: JEV_SCHED_RMW_DELAY_S (JEV_TEST only) holds each read-modify-write open for 1 + SL s, wider than the spawn skew
    #   of the windows, so an UNSERIALISED counter loses updates every time (deterministic), not only under unlucky timing.
    #   Round 6: 4 windows (was 6) to keep the suite under its 600 s budget; two overlapping unserialised windows already lose one.
    export JEV_CALIBRATE_MAX_BUSY_SKIPS=1000 JEV_SCHED_RMW_DELAY_S=$((1 + SL)); local n=4 j
    for ((j=0;j<n;j++)); do bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so.$j" 2>&1 & done; wait
    assert_eq "$n" "$(jq -r '.busy_skips' "$JEV_STATE_DIR/calibration-schedule.state.json")" "C4 $n concurrent busy windows counted exactly $n (no lost update)"
  fi
  seed_skips() { mkdir -p "$JEV_STATE_DIR"; printf '{"version":1,"busy_skips":%s,"updated_ts":1}\n' "$1" > "$JEV_STATE_DIR/calibration-schedule.state.json"; }
  skips_now() { jq -r '.busy_skips' "$JEV_STATE_DIR/calibration-schedule.state.json" 2>/dev/null || echo missing; }
  if sbegin C5; then
    # C5 (round 3, S3) the busy-skip counter is reset ONLY by a run that really happened (calibrator rc 0 or 1); rc 75 (another run
    #    held the lock), rc 2 (refused) and any failure leave it as it was, so the starvation bound keeps counting
    export JEV_LOADAVG_FILE="$T/load_quiet" JEV_CALIBRATE_MAX_BUSY_SKIPS=16
    for kv in 75:5 2:5 3:5 7:5 137:5 0:0 1:0; do
      seed_skips 5; export FAKECAL_RC="${kv%%:*}"; runs || true
      assert_eq "${kv#*:}" "$(skips_now)" "C5 calibrator rc ${kv%%:*}: busy_skips 5 -> ${kv#*:}"
    done
  fi
  if sbegin C6; then
    # C6 (round 3, S3) the reset runs under the schedule lock: a busy window B incrementing while a quiet window A resets must not
    #    resurrect the old count. B holds its read-modify-write open (delay seam); A runs and resets; the result is 0, never 6.
    export JEV_CALIBRATE_MAX_BUSY_SKIPS=1000 JEV_SCHED_RMW_DELAY_S=$((2 + 2 * SL)); seed_skips 5
    bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so.b" 2>&1 & local bp=$! bw=0; jev_track_pid "$bp"
    while ! compgen -G "$JEV_STATE_DIR/calibration-schedule.rmw.*" >/dev/null && [ "$bw" -lt $((100 * (1 + SL))) ]; do sleep 0.1; bw=$((bw + 1)); done
    if compgen -G "$JEV_STATE_DIR/calibration-schedule.rmw.*" >/dev/null; then ok "C6 the busy window is inside its read-modify-write"; else fail "C6 the busy window never reached its read-modify-write (marker absent)"; fi
    JEV_SCHED_RMW_DELAY_S=0 JEV_LOADAVG_FILE="$T/load_quiet" FAKECAL_RC=0 bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so.a" 2>&1 || true
    wait "$bp" 2>/dev/null || true
    assert_eq 0 "$(skips_now)" "C6 the reset is serialised after the increment: 0 (an unlocked reset would leave 6)"
  fi
  if sbegin C7; then
    # C7 (round 6, F-I) a busy window whose busy_skips cannot be STORED (state dir read-only; lock, log and state files already
    #    there, so the lock is taken and only the write fails) is a loud rc 2, never a skip that counts a value it did not store;
    #    a quiet window whose reset cannot be stored still runs the calibrator, exits 0 and says the reset failed
    if [ "$(id -u)" = 0 ]; then assert_skip "C7 running as root"; else
      local s8="$T/st8" s8rc
      mkdir -p "$s8"; : > "$s8/calibration-schedule.lock"; : > "$s8/calibration-schedule.log"
      printf '{"version":1,"busy_skips":5,"updated_ts":1}\n' > "$s8/calibration-schedule.state.json"; chmod 500 "$s8"
      export JEV_CALIBRATE_MAX_BUSY_SKIPS=16
      s8rc=0; env JEV_STATE_DIR="$s8" bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1 || s8rc=$?
      assert_rc 2 "$s8rc" "C7 busy window, busy_skips not writable: rc 2 (cannot determine)"
      assert_contains "$T/so" "could not take the schedule state lock or write busy_skips" "C7 and says why"
      assert_eq 0 "$(fcalls)" "C7 and the calibrator was not run"
      assert_eq 5 "$(jq -r .busy_skips "$s8/calibration-schedule.state.json" 2>/dev/null)" "C7 the stored count is unchanged (5)"
      s8rc=0; env JEV_STATE_DIR="$s8" JEV_LOADAVG_FILE="$T/load_quiet" FAKECAL_RC=0 bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1 || s8rc=$?
      assert_rc 0 "$s8rc" "C7 quiet window: the run happened, exit 0"
      assert_eq 1 "$(fcalls)" "C7 quiet window: the calibrator ran once"
      assert_contains "$T/so" "write busy_skips to reset it" "C7 and the failed reset is reported"
      assert_eq 5 "$(jq -r .busy_skips "$s8/calibration-schedule.state.json" 2>/dev/null)" "C7 the stored count is still 5 (the reset was not stored)"
      chmod 700 "$s8"
    fi
  fi
}

# SH the shard map (round 6): every case of this file is in exactly one shard, and no shard names an id that is not a case
_shm_bad=""
for _c in $_CASE_ORDER; do
  _n=0; for _i in 0 1 2; do case " ${_SHARD_CASES[$_i]} " in *" $_c "*) _n=$((_n + 1)) ;; esac; done
  [ "$_n" = 1 ] || _shm_bad="$_shm_bad $_c(in $_n shards)"
done
_all_sh="${_SHARD_CASES[*]}"; for _c in $_all_sh; do case " $_CASE_ORDER " in *" $_c "*) ;; *) _shm_bad="$_shm_bad $_c(not a case)" ;; esac; done
if [ -z "$_shm_bad" ]; then ok "SH shard map: each of the $(wc -w <<<"$_CASE_ORDER") cases is in exactly one of the 3 shards"; else fail "SH shard map is wrong:$_shm_bad"; fi
echo "# shard $_SHARD of 3$([ "$_SHARD" = all ] || printf ' (cases: %s)' "${_SHARD_CASES[$((_SHARD - 1))]}")"

# T the run budget plus slack must sit inside every unit's TimeoutStartSec (a comment tied them before)
bud="$(sed -n 's/.*JEV_CALIBRATE_RUN_BUDGET_S 3300.*/3300/p' "$SRC/jev-calibrate.sh" | head -1)"
if [ "$_SHARD" = all ] || [ "$_SHARD" = 1 ]; then if [ -z "$_SRC_OVERRIDE" ] || [ -d "$SRC/systemd" ]; then
  tmin=""; for u in "$SRC"/systemd/*.service.in; do v="$(sed -n 's/^TimeoutStartSec=//p' "$u")"; [ -n "$v" ] || continue; [ -n "$tmin" ] && [ "$tmin" -le "$v" ] || tmin="$v"; done
  if [ -n "$bud" ] && [ -n "$tmin" ] && [ $((bud + 120)) -le "$tmin" ]; then ok "T run budget $bud s + 120 s fits inside the smallest unit TimeoutStartSec=$tmin"; else fail "T budget '$bud' vs smallest TimeoutStartSec '$tmin' (need budget + 120 <= timeout)"; fi
fi; fi

# this shard's cases (with JEV_ADAPTIVE_CASES also set: only the listed cases of this shard). CASES="" would mean ALL cases in
# begin(), so an empty selection is the id "-" that no case carries.
if [ "$_SHARD" != all ]; then
  _sel=""; for _c in ${_SHARD_CASES[$((_SHARD - 1))]}; do
    [ -z "$_CASES0" ] || case " $_CASES0 " in *" $_c "*) ;; *) continue ;; esac
    _sel="$_sel $_c"
  done
  CASES="${_sel# }"; [ -n "$CASES" ] || CASES="-"
fi
run_calibrator_cases "$SRC"
run_scheduler_cases "$SRC"

# ---------------- paired mutations: each mutant MUST make ITS cases fail ----------------
if [ "$_SKIP_MUT" != 1 ]; then
  # R5-N1: a mutant is KILLED only by a BEHAVIOURAL failure. A mutated script that does not parse, and a case whose only
  # failures are its own setup/control assertions, prove nothing about the mutated behaviour.
  _behavioural_fails() { grep '^FAIL - ' "$1" 2>/dev/null | grep -vwE 'setup|control' | grep -vc 'MUTANT-SETUP' || true; }
  printf '%s\n' 'FAIL - X setup: a good run (expected rc [0] got [2])' 'FAIL - X control: the needle' 'FAIL - X positive control: hit' 'ok 1 - fine' > "$T/bf.fx"
  if [ "$(_behavioural_fails "$T/bf.fx")" = 0 ]; then ok "MT-SELF setup and control failures do not count as a kill"; else fail "MT-SELF setup/control failures are counted as a kill"; fi
  printf '%s\n' 'FAIL - X the run exits 143 (expected rc [143] got [130])' >> "$T/bf.fx"
  if [ "$(_behavioural_fails "$T/bf.fx")" = 1 ]; then ok "MT-SELF one behavioural failure among control failures counts once"; else fail "MT-SELF a behavioural failure is not counted"; fi
  mutant() { # mutant <name> <file> <old> <new> <calibrator|scheduler> <case ids> [nth occurrence]
    [ -z "$_MUTS0" ] || case " $_MUTS0 " in *" $1 "*) ;; *) return 0 ;; esac
    local d before_fail="$FAIL" before_pass="$PASS" killed id ord="" by="" sh=""
    # An id that is not a case of this file is a FAIL (a typo would otherwise select nothing and survive), and so is a case list
    # that spans two shards (no shard could run all of it). Both are checked in every shard; the mutant then runs only in the
    # shard that holds its cases (round 6, runtime).
    for id in $6; do
      case " $_CASE_ORDER " in *" $id "*) ;; *) fail "mutant $1: unknown case id '$id'"; return 0 ;; esac
      if [ -z "$sh" ]; then sh="$(shard_of "$id")"; elif [ "$(shard_of "$id")" != "$sh" ]; then fail "mutant $1: its cases ($6) span two shards"; return 0; fi
    done
    [ -n "$sh" ] || { fail "mutant $1: no case ids (it would run nothing in any shard)"; return 0; }
    [ "$_SHARD" = all ] || [ "$sh" = "$_SHARD" ] || return 0
    d="$(mktemp -d "$T/mut_$1.XXXXXX")"; cp "$SRC/"*.sh "$d/"; cp -r "$SRC/systemd" "$d/"
    if ! python3 -I - "$d/$2" "$3" "$4" "${7:-1}" <<'PY'
import sys
p, old, new, nth = sys.argv[1:5]
s = open(p).read()
nth = int(nth)
idx = -1
for _ in range(nth):
    idx = s.find(old, idx + 1)
    if idx < 0: sys.exit(1)
open(p, "w").write(s[:idx] + new + s[idx + len(old):])
PY
    then fail "mutant $1: target text not found in $2 (no-op mutant)"; return 0; fi
    if ! bash -n "$d/$2" 2>/dev/null; then fail "MUTANT-SETUP-ERROR mutant $1: the mutated $2 does not parse"; return 0; fi
    : > "$d/case.out"
    # round 6 (runtime): the listed cases run one at a time in the order run_*_cases would run them (source order, _CASE_ORDER),
    # and the mutant stops at the first case that fails an assertion: a mutant is killed by ONE failing case, so running the rest
    # proves nothing more.
    for id in $_CASE_ORDER; do case " $6 " in *" $id "*) ord="$ord $id" ;; esac; done
    _MUT_F0="$before_fail"
    for id in $ord; do
      CASES="$id"
      if [ "$5" = calibrator ]; then run_calibrator_cases "$d" >>"$d/case.out" 2>&1; else run_scheduler_cases "$d" >>"$d/case.out" 2>&1; fi
      if [ "$(_behavioural_fails "$d/case.out")" -gt 0 ]; then by="$id"; break; fi
      # a setup/control failure must not stop the later cases from running their assertions
      _MUT_F0="$FAIL"
    done
    CASES=""; _MUT_F0=""
    killed="$(_behavioural_fails "$d/case.out")"; local anyf=$((FAIL - before_fail)); FAIL=$before_fail; PASS=$before_pass
    if [ "$killed" -gt 0 ]; then ok "mutant $1 KILLED by $by ($killed behavioural assertion(s) failed)"
    elif [ "$anyf" -gt 0 ]; then fail "mutant $1 NOT PROVEN: only setup/control assertions failed (cases:$ord)"
    else fail "mutant $1 SURVIVED (cases:$ord)"; fi
  }
  C=jev-calibrate.sh; S=jev-calibrate-schedule.sh
  mutant invalid-as-disagreement $C 'class=invalid_label' 'class=ok' calibrator "A2"
  mutant yes-no-refused          $C '($l == "yes" or $l == "no")' 'false' calibrator "A2b E1"
  mutant yes-no-on-any-criteria  $C '(((.criteria | keys) == ["false","true"]) and ($l == "yes" or $l == "no"))' '($l == "yes" or $l == "no")' calibrator "E6"
  mutant compare-unmapped        $C '[ "$clab" = "$cans" ] && agree=1' '[ "$label" = "$ans" ] && agree=1' calibrator "E1"
  mutant answer-unmapped         $C 'case "$cans" in yes) cans=true ;; no) cans=false ;; esac' ':' calibrator "E1"
  mutant label-unmapped          $C 'case "$clab" in yes) clab=true ;; no) clab=false ;; esac' ':' calibrator "E1 E10"
  mutant prompt-vocab-dropped    $C '; "yes" and "no" mean the same): ' '): ' calibrator "A9"
  mutant no-fail-fast            $C '[ "$consec_failed" -ge "$FAIL_FAST" ]' 'false' calibrator "A1"
  mutant fixed-timeout-literal   $C 'TO="$(timeout_from_p90 "$prev_p90")"' 'TO=120' calibrator "A4"
  mutant no-in-run-growth        $C 'TO="$(next_timeout "$TO")"' ':' calibrator "A5"
  mutant always-serial           $C 'HOST_MAXP="$p"; HOST_WHY="$why"' 'HOST_MAXP=1; HOST_WHY="$why"' calibrator "A6 A7"
  mutant no-mem-cap              $C '[ "$p_mem" -lt "$p" ] && p="$p_mem"' ':' calibrator "A7 E4"
  mutant no-budget               $C '[ "$BUDGET_HIT" = 1 ] && break' ':' calibrator "A8"
  mutant fable-admitted          $C 'use sonnet or opus" >&2; xit 2 ;;' 'use sonnet or opus" >&2 ;;' calibrator "A9"
  mutant repo-cwd                $C 'LABEL_CWD="$TMPD/cwd"' 'LABEL_CWD="$PWD"' calibrator "A9"
  mutant cmdfailed-in-latency    $C '[ "$cls" = cmd_failed ] || printf' 'printf' calibrator "E3"
  mutant 137-not-timeout         $C '[ "$rc" -eq 137 ] && awk' 'false && awk' calibrator "E9"
  mutant 137-always-timeout      $C "BEGIN{exit !(d+0 >= t+0)}'; }; then timedout=1" "BEGIN{exit 0}'; }; then timedout=1" calibrator "F6"
  mutant ceiling-70pct           $C 'head_kb=$(( ma - mt * RESERVE_PCT / 100 ))' 'head_kb=$(( ma - mt * 30 / 100 ))' calibrator "E4"
  mutant no-half-thread-headroom $C 'p_thr=$(( head_thr * THR_SHARE / 100 / PER_THR ))' 'p_thr=$(( head_thr / PER_THR ))' calibrator "E5"
  mutant fixed-timeout-rederived $C '[ "${TO_SRC%%:*}" = adaptive ] && TO=' 'TO=' calibrator "E7"
  mutant history-dropped         $C 'latency_p90_s:(if $p90 == "" then ($prev.latency_p90_s // null)' 'latency_p90_s:(if $p90 == "" then null' calibrator "E2"
  mutant p90-is-median           $C 'i=int(0.9*NR); if(i<0.9*NR) i++' 'i=int(0.5*NR); if(i<0.5*NR) i++' calibrator "E8"
  mutant host-clamp-to-one       $C '[ "$p" -ge 0 ] || p=0' '[ "$p" -ge 1 ] || p=1' calibrator "H1 H3"
  mutant no-per-wave-remeasure   $C 'host_measure; wcap="$HOST_MAXP"' 'wcap="$PAR"' calibrator "H2"
  mutant thread-clamp-to-one     $C 'head_thr" -ge "$PER_THR" ] && p_thr=1 || p_thr=0' 'head_thr" -ge 0 ] && p_thr=1 || p_thr=0' calibrator "H3"
  mutant labeller-down-per-type  $C '[ "$LABELLER_DOWN" = 1 ] && { UNAVAIL=true; skip_type=1; }' ':' calibrator "U"
  mutant no-run-lock             $C 'if ! flock -n 9; then' 'if false; then' calibrator "L1 L2"
  mutant lock-leaks-to-labeller  $C '2>/dev/null 9>&- ) &' '2>/dev/null ) &' calibrator "L3"
  mutant knob-uint-unchecked     $C 'if [[ "$v" =~ ^(0|[1-9][0-9]{0,8})$ ]] && [ "$v" -ge "$lo" ] && [ "$v" -le "$hi" ]; then' 'if true; then' calibrator "K"
  mutant knob-num-unchecked      $C 'if [[ "$v" =~ ^(0|[1-9][0-9]{0,5})(\.[0-9]{1,6})?$ ]] && awk' 'if true || awk' calibrator "K"
  mutant seams-in-production     $C 'if [ "${JEV_TEST:-}" = 1 ]; then   # seams' 'if true; then   # seams' calibrator "S"
  mutant no-starvation-bound     $S '[ "$cnt" -ge "$MAX_SKIPS" ]' 'false' scheduler "B1"
  mutant starvation-off-by-one   $S '[ "$cnt" -ge "$MAX_SKIPS" ]' '[ "$cnt" -gt "$MAX_SKIPS" ]' scheduler "B1"
  mutant hard-mem-overridable    $S 'then hard=1; fi' 'then hard=0; fi' scheduler "B2"
  mutant hard-mem-reads-cpu-psi  $S 'hard=0; mem="$MEM_V"' 'hard=0; mem="$CPU_V"' scheduler "B2"
  mutant busy-mem-reads-cpu-psi  $S '  MEM_V="$(psi_avg10 "$(seam JEV_PSI_MEM_FILE /proc/pressure/memory)")"' '  MEM_V="$(psi_avg10 "$(seam JEV_PSI_CPU_FILE /proc/pressure/cpu)")"' scheduler "S3"
  mutant forced-run-not-niced    $S 'local lowprio=(nice -n 19)' 'local lowprio=(nice -n 0)' scheduler "B1"
  mutant busy-before-work        $S '# WORK-CHECK-BEFORE-BUSY' 'read_host_inputs; if host_busy >/dev/null; then echo "jev-calibrate-schedule: skipped (busy)"; exit 0; fi # mutant' scheduler "B3"
  mutant sched-seams-in-production $S '[ "${JEV_TEST:-}" = 1 ] && [ -n "${!n+x}" ]' '[ -n "${!n+x}" ]' scheduler "C1"
  mutant sched-knob-unchecked    $S 'if [[ "$v" =~ ^(0|[1-9][0-9]{0,8})$ ]] && [ "$v" -ge "$lo" ] && [ "$v" -le "$hi" ]; then printf' 'if true; then printf' scheduler "C2 B5"
  mutant rc75-is-failure         $S '[ "$rc" -eq 75 ]' 'false' scheduler "C3"
  # round 3: T2 runs rmw-unlocked three times (the delay seam makes each run deterministic, so three of three must be killed)
  mutant rmw-unlocked            $S 'flock -w 30 8 || exit 1' 'true' scheduler "C4"
  mutant rmw-unlocked-2          $S 'flock -w 30 8 || exit 1' 'true' scheduler "C4"
  mutant rmw-unlocked-3          $S 'flock -w 30 8 || exit 1' 'true' scheduler "C4"
  # round 3 mutants (S1-S5, T3-T5); rv-* are the round-2 reviewer's mutants, kept by name
  mutant no-group-reap           $C '  pg="$(cat "$pgf" 2>/dev/null || true)"' '  return 0' calibrator "S1"
  mutant reap-term-only          $C '  kill -KILL -- "-$pg" 2>/dev/null || true' '  :' calibrator "S1"
  mutant status-before-lock      $C 'command -v setsid >/dev/null 2>&1 ||' 'mkdir -p "$JEV_STATE_DIR"; [ -s "$JEV_STATE_DIR/decisions.jsonl" ] || [ -s "$JEV_STATE_DIR/calibration-samples.jsonl" ] || printf "{\"result\":\"no-decisions\"}" > "$JEV_STATE_DIR/jev-calibration-status.json"; command -v setsid >/dev/null 2>&1 ||' calibrator "L4"
  mutant missing-record-rc1      $C '[ -r "$TMPD/res/$j" ] && { IFS=$'"'"'\t'"'"' read -r cls dur agree < "$TMPD/res/$j" || true; }' 'IFS=$'"'"'\t'"'"' read -r cls dur agree < "$TMPD/res/$j"' calibrator "M1"
  mutant skipped-type-attempted-0 $C '[ "$LABELLER_DOWN" = 1 ] && { UNAVAIL=true; skip_type=1; }' '[ "$LABELLER_DOWN" = 1 ] && { UNAVAIL=true; skip_type=1; i="$total"; }' calibrator "U"
  mutant refused-type-attempted-0 $C '[ "$HOST_REFUSED" = true ] && skip_type=1' '[ "$HOST_REFUSED" = true ] && { skip_type=1; i="$total"; }' calibrator "H4"
  mutant rv-res-not-cleared      $C 'rm -f "${TMPD:?}/res/"* 2>/dev/null || true' ':' calibrator "M1"
  mutant budget-max-unchecked    $C 'if [ $(( ${_k#*:} + 2 * KILL_GRACE )) -ge "$BUDGET_S" ]; then' 'if false; then' calibrator "S5"
  mutant empty-timeout-adaptive  $C 'if [ -n "${JEV_CALIBRATE_LABEL_TIMEOUT+x}" ]; then' 'if [ -n "${JEV_CALIBRATE_LABEL_TIMEOUT:-}" ]; then' calibrator "K"
  mutant rv-label-no-unmapped    $C 'case "$clab" in yes) clab=true ;; no) clab=false ;; esac' 'case "$clab" in yes) clab=true ;; esac' calibrator "E10"
  mutant rv-label-no-invalid     $C '($l == "yes" or $l == "no")' '($l == "yes")' calibrator "E10"
  mutant rv-rc75-swallows-kills  $S '[ "$rc" -eq 75 ]' '{ [ "$rc" -eq 75 ] || [ "$rc" -gt 128 ]; }' scheduler "C3"
  mutant reset-on-75             $S '    0|1) skips_reset' '    0|1|75) skips_reset' scheduler "C5"
  mutant reset-on-any-rc         $S '    0|1) skips_reset' '    *) skips_reset' scheduler "C5"
  mutant reset-before-run        $S '  local rc=0' '  local rc=0; skips_reset' scheduler "C5"
  mutant reset-unlocked          $S 'flock -w 30 8 || exit 1; skips_put 0' 'skips_put 0' scheduler "C6"
  # round 5: rv4-* are the round-4 reviewer's mutants (its harness lived only in a sandbox copy; re-created here by name)
  mutant rv4-rc1-fails-unit      $S '  [ "$rc" -eq 1 ] && exit 0' '  false && exit 0' scheduler "C3"
  mutant rv4-exit-trap-no-reap   $C 'declare -F reap_inflight >/dev/null && reap_inflight;' ':;' calibrator "X1"
  mutant rv4-budget-uses-TO0     $C 'EL_NS + (TO + 2 * KILL_GRACE) * 1000000000' 'EL_NS + (TO0 + 2 * KILL_GRACE) * 1000000000' calibrator "A10"
  mutant rv4-no-read-cap         $C 'out="$(head -c "$READ_CAP" "$cf/out" 2>/dev/null || true)"' 'out="$(cat "$cf/out" 2>/dev/null || true)"' calibrator "O1"
  # round 6: the dd reader is gone (F-A); no-write-cap is retargeted to the python3 reader's cap argument (disclosed)
  mutant no-write-cap            $C '"${CAP_READER[@]}" "$OUT_CAP"' '"${CAP_READER[@]}" 99999999999' calibrator "O1"
  mutant admission-one-grace     $C 'EL_NS + (TO + 2 * KILL_GRACE) * 1000000000' 'EL_NS + (TO + KILL_GRACE) * 1000000000' calibrator "A10"
  mutant budget-ignores-grace    $C 'if [ $(( ${_k#*:} + 2 * KILL_GRACE )) -ge "$BUDGET_S" ]; then' 'if [ $(( ${_k#*:} + KILL_GRACE )) -ge "$BUDGET_S" ]; then' calibrator "S5"
  mutant fixed-ignores-grace     $C '  if [ $(( TO + 2 * KILL_GRACE )) -ge "$BUDGET_S" ]; then' '  if [ $(( TO + KILL_GRACE )) -ge "$BUDGET_S" ]; then' calibrator "S5"
  mutant drain-no-stop           $C 'if [ "$dp" -gt 1 ] && kill -0 "$dp" 2>/dev/null; then kill -TERM "$dp" 2>/dev/null || true; fi' ':' calibrator "L3b"
  mutant rc-unmapped             $C $'    exit 3\n  fi\n  exit "$rc"' $'    exit "$rc"\n  fi\n  exit "$rc"' calibrator "W1e"
  mutant stage-fail-ignored      $C 'stage_thresholds "$JEV_EVIDENCE_DIR/jev-thresholds.json" || xit 3' 'stage_thresholds "$JEV_EVIDENCE_DIR/jev-thresholds.json" || true' calibrator "W1a"
  mutant stage-no-cleanup        $C 'for f in ${_JEV_STAGED[@]+"${_JEV_STAGED[@]}"}; do rm -f -- "$f" || echo "jev-calibrate: warning: could not remove the staged copy $f" >&2; done' ':' calibrator "W1a"
  mutant nodecisions-write-unchecked $C 'write_status no-decisions 0 0 0 '"'"'{}'"'"' "" "$(prev_wm)" || xit 3' 'write_status no-decisions 0 0 0 '"'"'{}'"'"' "" "$(prev_wm)" || true' calibrator "W1f"
  mutant dirs-mkdir-rc1          $C 'left as they were (exit 3)" >&2; xit 3; }' 'left as they were (exit 3)" >&2; xit 1; }' calibrator "W1b W1c"
  mutant state-mkdir-rc1         $C 'nothing was labelled or written (exit 3)" >&2; xit 3; }' 'nothing was labelled or written (exit 3)" >&2; xit 1; }' calibrator "W1d" 1
  mutant lock-open-rc1           $C 'nothing was labelled or written (exit 3)" >&2; xit 3; }' 'nothing was labelled or written (exit 3)" >&2; xit 1; }' calibrator "W1g" 2
  # R1 mutants run ONLY case R1, which calls reap_group under the kill shadow inside a new PID namespace (never the real kill, never
  # outside the namespace: see R1). Without a namespace they are SKIPPED (reported), never run.
  r1mutant() { if [ "$R1_NS" = ok ]; then mutant "$@"
    elif [ "$_SHARD" = all ] || [ "$(shard_of R1)" = "$_SHARD" ]; then assert_skip "mutant $1 (R1 needs a PID namespace)"; fi; }
  r1mutant r1-pg-gt-0              $C '&& [ "$pg" -gt 1 ] &&' '&& [ "$pg" -gt 0 ] &&' calibrator "R1"
  r1mutant r1-guard-removed        $C '  [[ "$pg" =~ ^[1-9][0-9]{0,6}$ ]] && [ "$pg" -gt 1 ] && [ "$pg" -le 4194304 ] || return 0' '  :' calibrator "R1"
  r1mutant r1-own-group-removed    $C '  [ -n "$MY_PGID" ] && [ "$pg" != "$MY_PGID" ] || return 0' '  :' calibrator "R1"
  r1mutant r1-own-group-fail-open  $C '  [ -n "$MY_PGID" ] && [ "$pg" != "$MY_PGID" ] || return 0' '  [ "$pg" != "$MY_PGID" ] || return 0' calibrator "R1"
  r1mutant r1-pg-unbounded         $C ' && [ "$pg" -le 4194304 ] || return 0' ' || return 0' calibrator "R1"
  # round 6: the call dir is now created with a plain mkdir after the rm (F-G); retargeted to drop the rm alone (disclosed)
  mutant call-dir-reused         $C $'  rm -rf -- "${TMPD:?}/call/${idx:?}"\n' $'  :\n' calibrator "M2"
  # ---- round 6: the round-5 reviewer's rv5-* mutants, adopted by name with its target texts verbatim (one retarget, disclosed:
  # rv5-out-cap-is-read-cap, whose dd text is gone). Case lists are narrowed to the cases that must kill each one (disclosed).
  mutant rv5-status-staged-first $C $'  stage_thresholds "$JEV_CONFIG_DIR/jev-thresholds.json" || xit 3\n  stage_thresholds "$JEV_EVIDENCE_DIR/jev-thresholds.json" || xit 3\n  stage_status calibrated "$TOTAL_ROWS" "$CAL_ROWS" "$SKIPPED" "$PT_STATUS" "$DEMOTED" "$SAMPLES_WM" || xit 3\n' $'  stage_status calibrated "$TOTAL_ROWS" "$CAL_ROWS" "$SKIPPED" "$PT_STATUS" "$DEMOTED" "$SAMPLES_WM" || xit 3\n  stage_thresholds "$JEV_CONFIG_DIR/jev-thresholds.json" || xit 3\n  stage_thresholds "$JEV_EVIDENCE_DIR/jev-thresholds.json" || xit 3\n' calibrator 'RVC'
  mutant rv5-commit-mv-fail-continues $C $'      return 1\n    fi\n    done_list=' $'      continue\n    fi\n    done_list=' calibrator 'RVC'
  mutant rv5-commit-unchecked    $C $'  commit_staged || xit 3\n  prune_backups' $'  commit_staged || true\n  prune_backups' calibrator 'RVC'
  mutant rv5-trap-exit1          $C $'    exit 3\n  fi\n  exit "$rc"' $'    exit 1\n  fi\n  exit "$rc"' calibrator 'W1e'
  mutant rv5-xit-flag-lost       $C 'xit() { _JEV_XIT=1; exit "$1"; }' 'xit() { exit "$1"; }' calibrator 'K L1 X1'
  mutant rv5-lib-rc2-any-phase   $C 'if [ "$_JEV_XIT" = lib ] && [ "$rc" -eq 2 ]; then exit 2; fi' 'if [ "$rc" -eq 2 ]; then exit 2; fi' calibrator 'RVE2'
  mutant rv5-mypgid-field6       $C 'read -r _ _ MY_PGID _ <<<"$_st"' 'read -r _ _ _ MY_PGID _ <<<"$_st"' calibrator 'MG1b'
  mutant rv5-mypgid-refusal-off  $C 'if ! [[ "$MY_PGID" =~ ^[1-9][0-9]{0,6}$ ]] || [ "$MY_PGID" -le 1 ]; then' 'if false; then' calibrator 'MG1c'
  mutant rv5-out-cap-is-read-cap $C '"${CAP_READER[@]}" "$OUT_CAP"' '"${CAP_READER[@]}" "$READ_CAP"' calibrator 'O1'
  mutant rv5-read-cap-doubled    $C 'OUT_CAP=2097152; READ_CAP=1048576' 'OUT_CAP=2097152; READ_CAP=2097152' calibrator 'O1'
  # rv5-admission-ge and rv5-admission-no-elapsed are re-anchored to the round-6 nanosecond admission (same mutation kind);
  # rv5-admission-ge is killed by S5c's control (a call ending exactly at the budget starts), no longer by S5 or A10
  mutant rv5-admission-ge        $C '* 1000000000 )) -gt $(( BUDGET_S * 1000000000 )) ] && BUDGET_HIT=1' '* 1000000000 )) -ge $(( BUDGET_S * 1000000000 )) ] && BUDGET_HIT=1' calibrator 'S5c'
  mutant rv5-admission-no-elapsed $C 'run_clock_ns; EL_NS=$(( CLOCK_NS - RUN_START_NS ))' 'run_clock_ns; EL_NS=0' calibrator 'A10 A8'
  mutant rv5-drain-ticks-400     $C 'DRAIN_TICKS=20' 'DRAIN_TICKS=400' calibrator 'L3b'
  mutant rv5-reap-normal-no-grace $C 'else reap_group "$cf/pg" "$KILL_GRACE"; fi' 'else reap_group "$cf/pg" 0; fi' calibrator 'RG1'
  r1mutant rv5-r1-regex-dropped  $C '  [[ "$pg" =~ ^[1-9][0-9]{0,6}$ ]] && [ "$pg" -gt 1 ]' '  [ "$pg" -gt 1 ]' calibrator 'R1'
  mutant rv5-sched-rc3-resets    $S '    0|1) skips_reset' '    0|1|3) skips_reset' scheduler 'C5'
  # ---- round 6 own mutants, one per changed path (F-A .. F-I)
  mutant mypgid-first-paren      $C '_st="${_st##*) }"' '_st="${_st#*) }"' calibrator 'MG1a MG1b'
  mutant mypgid-seam-in-production $C 'if [ "${JEV_TEST:-}" = 1 ] && [ -n "${JEV_SELF_STAT_FILE+x}" ]; then' 'if [ -n "${JEV_SELF_STAT_FILE+x}" ]; then' calibrator 'MG1d'
  mutant mypgid-report-in-production $C 'if [ "${JEV_TEST:-}" = 1 ] && [ "${JEV_SELF_PGID_REPORT:-}" = 1 ]; then' 'if [ "${JEV_SELF_PGID_REPORT:-}" = 1 ]; then' calibrator 'MG1d'
  mutant mypgid-no-ps-fallback   $C '[[ "$MY_PGID" =~ ^[1-9][0-9]{0,6}$ ]] || MY_PGID="$(ps -o pgid= -p $$ 2>/dev/null | tr -d '"' '"' || true)"' ':' calibrator 'MG1c'
  mutant mypgid-le1-dropped      $C 'if ! [[ "$MY_PGID" =~ ^[1-9][0-9]{0,6}$ ]] || [ "$MY_PGID" -le 1 ]; then' 'if ! [[ "$MY_PGID" =~ ^[1-9][0-9]{0,6}$ ]]; then' calibrator 'MG1c'
  mutant commit-last-sig-wins    $C $'  trap \'_jev_sig=${_jev_sig:-130}\' INT; trap \'_jev_sig=${_jev_sig:-143}\' TERM\n' $'  trap \'_jev_sig=130\' INT; trap \'_jev_sig=143\' TERM\n' calibrator 'FF2'   # reviewer MS1
  mutant commit-signal-not-deferred $C $'  trap \'_jev_sig=${_jev_sig:-130}\' INT; trap \'_jev_sig=${_jev_sig:-143}\' TERM\n' '' calibrator 'FF1t FF1i'
  mutant commit-mv-not-immune    $C '( trap '"''"' INT TERM; exec mv -fT' '( exec mv -fT' calibrator 'FF1t FF1i'
  mutant worker-no-stop-check    $C '[ ! -e "$TMPD/stop" ] || return 0' ':' calibrator 'FG1'
  mutant exit-no-stop-mark       $C ': > "$TMPD/stop" 2>/dev/null' ':' calibrator 'FG1'
  mutant exit-no-worker-wait     $C '[ -n "$(jobs -rp)" ] || break' 'break' calibrator 'FG1'
  mutant exit-reap-first-tick-only $C 'declare -F reap_inflight >/dev/null && reap_inflight;' '[ "$k" -gt 0 ] || reap_inflight;' calibrator 'FG2'
  mutant mv-no-T                 $C 'mv -fT --' 'mv -f --' calibrator 'MV1' 3
  mutant stage-dir-unchecked     $C '  _stage_not_dir "$real" || { cat >/dev/null; return 1; }' '  :' calibrator 'MV1'
  mutant prune-word-split        $C $'  cs=( "$dir"/jev-thresholds.[0-9]*.json ); [ -e "${cs[0]}" ] || return 0\n  for (( k = ${#cs[@]} - 1; k >= 0; k-- )); do\n    c="${cs[$k]}"\n' $'  for c in $(ls -1r -- "$dir"/jev-thresholds.[0-9]*.json 2>/dev/null); do\n' calibrator 'P1'
  mutant prune-oldest-first      $C 'for (( k = ${#cs[@]} - 1; k >= 0; k-- )); do' 'for (( k = 0; k < ${#cs[@]}; k++ )); do' calibrator 'P1'
  mutant sched-put-unchecked     $S 'skips_put "$n" || exit 1; printf' 'skips_put "$n"; printf' scheduler 'C7'
  mutant probe-off               $C $'\ncap_reader_probe\n' $'\n:\n' calibrator 'PF1r'
  mutant probe-no-stop-check     $C 'if _pr_alive; then why="the reader did not stop at the cap"' 'if false; then why="the reader did not stop at the cap"' calibrator 'PF1n PF1u'
  mutant probe-no-extra-check    $C $'\n    elif read -r -N 1 -t 0.05 -u "$r" ch 2>/dev/null; then why="the reader kept more than the cap"; fi' '; fi' calibrator 'PF1o'
  # ---- round 6, the S5 flake: the exact run clock and the strict up-front budget bound (S5, S5c, A10)
  mutant r6c-fixed-allows-equal  $C '  if [ $(( TO + 2 * KILL_GRACE )) -ge "$BUDGET_S" ]; then' '  if [ $(( TO + 2 * KILL_GRACE )) -gt "$BUDGET_S" ]; then' calibrator 'S5'
  mutant r6c-adaptive-allows-equal $C 'if [ $(( ${_k#*:} + 2 * KILL_GRACE )) -ge "$BUDGET_S" ]; then' 'if [ $(( ${_k#*:} + 2 * KILL_GRACE )) -gt "$BUDGET_S" ]; then' calibrator 'S5'
  mutant r6c-whole-second-reads  $C 'run_clock_ns; EL_NS=$(( CLOCK_NS - RUN_START_NS ))' 'run_clock_ns; EL_NS=$(( CLOCK_NS / 1000000000 * 1000000000 - RUN_START_NS / 1000000000 * 1000000000 ))' calibrator 'S5c'
  mutant r6c-elapsed-floor       $C 'run_clock_ns; EL_NS=$(( CLOCK_NS - RUN_START_NS ))' 'run_clock_ns; EL_NS=$(( (CLOCK_NS - RUN_START_NS) / 1000000000 * 1000000000 ))' calibrator 'S5c'
  mutant r6c-clock-not-digits-ok $C "''|0*|*[!0-9]*) echo \"jev-calibrate: internal error: the run clock" "__never__) echo \"jev-calibrate: internal error: the run clock" calibrator 'S5c'
  mutant r6c-clock-leading-zero-ok $C "''|0*|*[!0-9]*) echo \"jev-calibrate: internal error: the run clock" "''|*[!0-9]*) echo \"jev-calibrate: internal error: the run clock" calibrator 'S5c'
  mutant r6c-clock-length-unchecked $C '[ "${#CLOCK_NS}" -le 19 ] ||' ': ||' calibrator 'S5c'
  # ---- round 7: the four reviewer mutants that survived round 6 (M-A..M-D), the ten that were killed (adopted), and own mutants
  mutant rv7-restore-traps-deleted $C $'_JEV_COMMITTED=1\n  trap \'_jev_sigexit 130\' INT; trap \'_jev_sigexit 143\' TERM\n' $'_JEV_COMMITTED=1\n' calibrator 'FC1'   # M-A
  mutant rv7-committed-flag-unset  $C '_STAGE_TMP=(); _JEV_COMMITTED=1' '_STAGE_TMP=()' calibrator 'FC1'
  mutant rv7-sigexit-silent        $C 'if [ "$_JEV_COMMITTED" = 1 ]; then echo "jev-calibrate: stopped by a signal after the commit' 'if false; then echo "jev-calibrate: stopped by a signal after the commit' calibrator 'FC1'
  mutant rv7-probe-prefix-only     $C 'elif [ "$got" != xxxxyy ]; then' 'elif [ "${got:0:4}" != xxxx ]; then' calibrator 'PF1a'   # M-B
  mutant rv7-stage-copy-dir-unchecked $C $'  _stage_not_dir "$real" || return 1\n' '' calibrator 'MV2'   # M-C
  mutant rv7-mypgid-stat-six-digits $C '[[ "$MY_PGID" =~ ^[1-9][0-9]{0,6}$ ]] || MY_PGID="$(ps' '[[ "$MY_PGID" =~ ^[1-9][0-9]{0,5}$ ]] || MY_PGID="$(ps' calibrator 'MG1e'   # M-D
  mutant rv7-mypgid-refusal-six-digits $C 'if ! [[ "$MY_PGID" =~ ^[1-9][0-9]{0,6}$ ]] || [ "$MY_PGID" -le 1 ]; then' 'if ! [[ "$MY_PGID" =~ ^[1-9][0-9]{0,5}$ ]] || [ "$MY_PGID" -le 1 ]; then' calibrator 'MG1e'
  mutant rv7-mypgid-eight-digits   $C 'if ! [[ "$MY_PGID" =~ ^[1-9][0-9]{0,6}$ ]] || [ "$MY_PGID" -le 1 ]; then' 'if ! [[ "$MY_PGID" =~ ^[1-9][0-9]{0,7}$ ]] || [ "$MY_PGID" -le 1 ]; then' calibrator 'MG1e'
  # rv6r-mypgid-six-digits-mg1a (reviewer mutant, killed by MG1a only on a host whose shell group has 7 digits) is NOT adopted: its kill depends on the host's pids; rv7-mypgid-stat-six-digits is the host-independent form
  mutant rv6r-exit-wait-0          $C 'EXIT_WAIT_TICKS=100; _JEV_COMMITTED=0' 'EXIT_WAIT_TICKS=0; _JEV_COMMITTED=0' calibrator 'FG1'
  mutant rv6r-commit-sig-not-acted $C '(exit $_jev_sig)" >&2; xit "$_jev_sig"; }' '(exit $_jev_sig)" >&2; }' calibrator 'FF1t FF1i'
  mutant rv6r-reader-chunk-uncapped $C 'os.read(i,min(c,65536))' 'os.read(i,65536)' calibrator 'O1'
  mutant rv6r-prune-keep-6         $C '[ "$n" -le 5 ] || rm -f --' '[ "$n" -le 6 ] || rm -f --' calibrator 'P1'
  mutant rv6r-clock-20-digits      $C '[ "${#CLOCK_NS}" -le 19 ] ||' '[ "${#CLOCK_NS}" -le 20 ] ||' calibrator 'S5c'
  r1mutant rv6r-reap-pgfile-kept   $C $'  rm -f -- "$pgf"\n' '' calibrator 'R1'
  mutant rv6r-reap-grace-tenth     $C '[ "$i" -lt $((grace * 10)) ]' '[ "$i" -lt $((grace)) ]' calibrator 'RG1'
  mutant rv6r-reset-put-unchecked  $S 'flock -w 30 8 || exit 1; skips_put 0 )' 'flock -w 30 8 || exit 1; skips_put 0; true )' scheduler 'C7'
  mutant rv6r-reset-failure-silent $S '0|1) skips_reset || { log' '0|1) skips_reset || { :; } || { log' scheduler 'C7'
  # S1 (empty pid file) and its atomic write
  r1mutant rv7-reap-empty-pgfile-deleted $C $'  [ -n "$pg" ] || return 0\n' $'  [ -n "$pg" ] || { rm -f -- "$pgf"; return 0; }\n' calibrator 'R2'
  r1mutant rv7-reap-pg-six-digits  $C '  [[ "$pg" =~ ^[1-9][0-9]{0,6}$ ]] && [ "$pg" -gt 1 ]' '  [[ "$pg" =~ ^[1-9][0-9]{0,5}$ ]] && [ "$pg" -gt 1 ]' calibrator 'R2'
  mutant rv7-pgfile-nonatomic      $C '{ printf "%s" "$$" > "$1.tmp" && mv -f -- "$1.tmp" "$1"; } || exit 126; exec' 'printf "%s" "$$" > "$1"; exec' calibrator 'RP2'
  # ---- round 8: the reviewer mutant rv1 (adopted verbatim) and the class-sweep mutants
  mutant rv8-rv1-committed-flag-starts-1 $C 'EXIT_WAIT_TICKS=100; _JEV_COMMITTED=0' 'EXIT_WAIT_TICKS=100; _JEV_COMMITTED=1' calibrator 'X1 FG2'   # reviewer rv1
  mutant rv8-leader-no-fail-closed $C '"$1"; } || exit 126; exec timeout' '"$1"; }; exec timeout' calibrator 'N1'
  mutant rv8-leader-fails-with-0   $C '"$1"; } || exit 126; exec timeout' '"$1"; } || exit 0; exec timeout' calibrator 'N1'
  mutant rv8-leader-write-unchecked $C 'printf "%s" "$$" > "$1.tmp" && mv -f -- "$1.tmp" "$1"; } || exit 126' 'printf "%s" "$$" > "$1.tmp"; mv -f -- "$1.tmp" "$1"; } || exit 126' calibrator 'N1'
  mutant rv8-exit-trap-sig-late    $C $'  local rc=$?\n  trap \'\' INT TERM   # first' $'  local rc=$?\n  : # first' calibrator 'N6'
  mutant rv8-exit-trap-order       $C $'  local rc=$?\n  trap' $'  local rc=$? f k=0\n  trap' calibrator 'N6'
  mutant s1-mv-probe-ignored       $C '  || { echo "jev-calibrate: this host'"'"'s mv cannot rename with -T' '  || true || { echo "jev-calibrate: this host'"'"'s mv cannot rename with -T' calibrator 'MT1'
  mutant rv8-mv-probe-gone         $C '  || { echo "jev-calibrate: this host'"'"'s mv cannot rename with -T' '  || true; { echo "jev-calibrate: this host'"'"'s mv cannot rename with -T' calibrator 'MT1'
  mutant rv8-mv-probe-dir-unchecked $C '&& ! mv -fT -- "$TMPD/mvt.c" "$TMPD/mvt.d" 2>/dev/null &&' '&& { mv -fT -- "$TMPD/mvt.c" "$TMPD/mvt.d" 2>/dev/null || true; } &&' calibrator 'MT1'
  mutant rv8-mv-probe-source-unchecked $C '&& [ -e "$TMPD/mvt.c" ] &&' '&&' calibrator 'MT1'
  mutant rv8-scratch-rm-silent     $C ' || echo "jev-calibrate: warning: could not remove the scratch dir $TMPD" >&2' '' calibrator 'N8'
  mutant rv8-staged-rm-silent      $C ' || echo "jev-calibrate: warning: could not remove the staged copy $f" >&2' '' calibrator 'N8'
  mutant rv8-incomplete-drops-signal-note $C '${_jev_sig:+ (a signal also arrived during the commit)}' '' calibrator 'N3'
  # NOT adopted (recorded residual, equivalent for every observable the harness can reach): restoring the INT/TERM handler (and setting
  # _JEV_COMMITTED=1) before the COMMIT INCOMPLETE line, and reviewer mutant rv2 (_JEV_COMMITTED=1 at the top of commit_staged). Each
  # differs only for a signal that lands inside a window of two builtin statements (between the restore and the exit 3, or before the
  # deferring trap is installed); no hook can place a signal there deterministically (docs/jev/evidence/r8_2026-12-16/README.md).
  # ---- round 9 (review round 3 findings 6.1-6.4): reviewer mutants rvA, rvB, rvC, rvL, rvL2, rvP, rvR adopted verbatim, plus one own
  mutant rv9-rvA-probe-dest-exists-dropped $C '&& [ -e "$TMPD/mvt.b" ] && [ ! -e "$TMPD/mvt.a" ]' '&& [ ! -e "$TMPD/mvt.a" ]' calibrator 'MT1'   # reviewer rvA (killed by MT1e alone)
  mutant rv9-rvB-probe-source-gone-dropped $C '&& [ -e "$TMPD/mvt.b" ] && [ ! -e "$TMPD/mvt.a" ]' '&& [ -e "$TMPD/mvt.b" ]' calibrator 'MT1'   # reviewer rvB (killed by MT1f alone)
  mutant rv9-rvC-probe-dir-empty-dropped $C ' && [ -z "$(ls -A -- "$TMPD/mvt.d")" ]; }' '; }' calibrator 'MT1'   # reviewer rvC (killed by MT1g alone)
  mutant rv9-rvL-scratch-warning-always $C 'rm -rf -- "${TMPD:?}" || echo "jev-calibrate: warning: could not remove the scratch dir' 'rm -rf -- "${TMPD:?}"; echo "jev-calibrate: warning: could not remove the scratch dir' calibrator 'N8'   # reviewer rvL
  mutant rv9-rvL2-staged-warning-always $C 'rm -f -- "$f" || echo "jev-calibrate: warning: could not remove the staged copy' 'rm -f -- "$f"; echo "jev-calibrate: warning: could not remove the staged copy' calibrator 'N8'   # reviewer rvL2
  mutant rv9-prune-warning-always  $C 'rm -f -- "$c" 2>/dev/null || echo "jev-calibrate: warning: could not prune the old copy' 'rm -f -- "$c" 2>/dev/null; echo "jev-calibrate: warning: could not prune the old copy' calibrator 'P1'
  mutant rv9-rvP-jq-status-fatal   $C 'jq -Rr "$JQ_RAW" "$f" >> "$TMPD/all.tsv" 2>/dev/null || true' 'jq -Rr "$JQ_RAW" "$f" >> "$TMPD/all.tsv" 2>/dev/null || xit 3' calibrator 'N9'   # reviewer rvP (killed by N9b: a bad row LAST)
  mutant rv10-exit-trap-ignores-term-only $C $'  trap \'\' INT TERM   # first, so no signal can cut the cleanup short (round 8, N6; pinned structurally by case N6)' $'  trap \'\' TERM   # MUTANT' calibrator 'N6b'   # round-4 reviewer mutant: INT no longer ignored in the EXIT trap (survived the blind round-9 N6b)
  mutant rv10-exit-trap-ignores-int-only  $C $'  trap \'\' INT TERM   # first, so no signal can cut the cleanup short (round 8, N6; pinned structurally by case N6)' $'  trap \'\' INT   # MUTANT' calibrator 'N6b'   # the mirror: TERM no longer ignored
  mutant rv9-rvR-exit-trap-no-shield $C $'  trap \'\' INT TERM   # first, so no signal can cut the cleanup short (round 8, N6; pinned structurally by case N6)' '  :' calibrator 'N6b'   # reviewer rvR (killed by the behavioural N6b, not only by N6's text check)
  mutant reader-seam-in-production $C 'if [ "${JEV_TEST:-}" = 1 ] && [ -n "${JEV_TEST_CAP_READER:-}" ]; then' 'if [ -n "${JEV_TEST_CAP_READER:-}" ]; then' calibrator 'PF1p'
fi
finish
