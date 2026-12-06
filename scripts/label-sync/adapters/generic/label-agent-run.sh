#!/usr/bin/env bash
# scripts/label-sync/adapters/generic/label-agent-run.sh
#
# Purpose : GUARANTEED-FALLBACK adapter for ANY CLI agent, installed or not,
#           hook-capable or not: run the agent as a supervised child of a
#           wrapper that owns its label-bus entity. The label is published for
#           exactly as long as the agent runs, regardless of what the agent
#           itself supports. (Same supervision discipline as render/labelrun:
#           no exec, exact exit code, signals forwarded to the ONE child we
#           started — never a process group, §11.4.263.)
# Usage   : label-agent-run.sh --agent NAME [--alias A] [--model M] [--effort E]
#                              [--cwd DIR] -- <agent command> [args...]
#           e.g. label-agent-run.sh --agent codex --model gpt-5 -- codex "fix the tests"
# Inputs  : flags; env of adapter_lib.sh. The child inherits
#           LABEL_SYNC_ENTITY_ID (its own entity id) and LABEL_SYNC_AGENT_ALIAS so
#           an agent-side hook (aider-notify.sh, codex-notify.sh, ...) updates THE
#           SAME entity instead of creating a second one.
# Outputs : the child's own output; on a tty, one `label-agent-run: <label>` line
#           on stderr. Command arguments are NEVER recorded or printed (§11.4.10).
# Exit    : the child's exit status verbatim (127 not found, 126 not executable,
#           128+N on signal N); 2 only for wrapper usage errors. FAIL-SOFT: if the
#           bus is unusable the agent still runs and its exit code still returns.
# Side-effects: register at start, unregister at exit (also on TERM/INT/HUP,
#           including one that arrives while registering: the agent is then
#           never started). A SIGKILL'd wrapper cannot clean up: its entity goes
#           stale on TTL and is swept later (CONTRACT, stale sweeper).
# Signals : the agent runs with DEFAULT SIGINT/SIGQUIT (a terminal Ctrl-C
#           stops it); TERM/HUP are forwarded to the ONE child; INT/QUIT are
#           forwarded only when the child is NOT in the terminal's foreground
#           process group (else the tty already delivered them — exactly once).
#           The dispositions are taken on the FIRST lines of this script, before
#           any other work (CON-020 / review F-LS5): a signal that arrives while
#           the wrapper is still starting is remembered, never fatal.
# Deps    : bash>=4, labelctl.sh.
# Cross-refs: §11.4.182, §11.4.263, render/labelrun, docs/label-sync/ADAPTERS.md.
# Classification: universal (§11.4.17).
set -u
# CON-020 (review 2026-11-04 F-LS5): a USR1 delivered BEFORE `trap on_ready USR1`
# killed the wrapper with the default action (rc 138 = 128+USR1); the same window
# killed it on TERM/INT/QUIT/HUP, without the documented 128+N status path (measured
# 2026-12-06 on the unmodified script: 10/10 deaths at a 0-10 ms delay, 0/10 at
# 20 ms — a real ~15 ms window on the shipped path, hit by any external sender).
# So the dispositions are taken HERE, before the library is sourced and the options
# are parsed: this first stage only REMEMBERS. USR1 has no meaning before a child
# exists (the readiness report comes FROM the child), so it is ignored; the other
# four are replayed through on_sig once the real handlers exist, so they follow the
# documented path (register, then exit 128+N, never starting the agent).
early=""
trap 'early="${early:-TERM}"' TERM
trap 'early="${early:-INT}"' INT
trap 'early="${early:-QUIT}"' QUIT
trap 'early="${early:-HUP}"' HUP
trap ':' USR1   # MUT:early
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
. "$HERE/../lib/adapter_lib.sh"
usage() { sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'; }
agent="" alias="" mdl="" eff="" cwd="$PWD"
# an option that takes a value but is last on the line used to make `shift 2`
# fail and loop forever (review-2 finding I)
needv() { [ "$1" -ge 2 ] || { echo "label-agent-run: $2 requires a value" >&2; exit 2; }; }
while [ $# -gt 0 ]; do
  case "$1" in
    --agent|--alias|--model|--effort|--cwd) needv $# "$1" ;;
  esac
  case "$1" in
    --agent) agent="${2:-}"; shift 2 ;;
    --alias) alias="${2:-}"; shift 2 ;;
    --model) mdl="${2:-}"; shift 2 ;;
    --effort) eff="${2:-}"; shift 2 ;;
    --cwd) cwd="${2:-}"; shift 2 ;;
    --) shift; break ;;
    -h|--help) usage; exit 0 ;;
    *) echo "label-agent-run: unknown option '$1'" >&2; exit 2 ;;
  esac
done
[ -n "$agent" ] && [ $# -gt 0 ] || { usage >&2; exit 2; }
[ -n "$alias" ] && export LABEL_SYNC_AGENT_ALIAS="$alias"

# Inputs (test only): LABEL_SYNC_TEST_MODE=1 + LABEL_AGENT_RUN_TEST_SIGNAL_BEFORE_SPAWN=<SIG>
# make the wrapper signal itself right before it starts the agent (proves the
# spawn-window re-check); both ignored otherwise.
# Also test only (same gating): LABEL_AGENT_RUN_TEST_READY_DELAY / _SIG_DELAY=<seconds>
# delay the USR1 / forwarding handler, so a child that exits while a handler runs
# is deterministic in the tests (2026-11-04, wait-status fix below).
# Signals are trapped BEFORE the entity is registered (review-2 finding F): a
# TERM that arrives while registering used to kill the wrapper with the default
# action, leaving a `running` ghost entity. Now it is remembered (stop) and the
# wrapper exits 128+N right after registering, through the EXIT cleanup —
# never starting the agent.
registered=0 id="" child=0 stop="" pend="" ready=0 spawned=0 traps=0 werr=""
# Test-only delay (LABEL_SYNC_TEST_MODE=1): the value must be a short decimal
# (0 to 9.99 s); anything else (`infinity`, `-1`, `1e9`) is ignored, never slept.
test_delay() {
  [ "${LABEL_SYNC_TEST_MODE:-}" = 1 ] || return 0
  case "$1" in [0-9]|[0-9].[0-9]|[0-9].[0-9][0-9]) sleep "$1" 2>/dev/null || : ;; esac
  return 0
}
# Single child pid only, validated > 1 — never a process group (§11.4.263).
fwd() { case "$child" in ''|*[!0-9]*) return 0 ;; esac; [ "$child" -gt 1 ] && kill -s "$1" "$child" 2>/dev/null; return 0; }
# INT/QUIT: NOT forwarded when the child sits in the terminal's foreground
# process group — the tty already delivered the same signal (review-2 finding
# B: a Ctrl-C used to reach the child twice). /proc/<pid>/stat after ')':
# state ppid pgrp session tty_nr tpgid ...
fwd_tty() {
  local st rest f
  case "$child" in ''|*[!0-9]*) return 0 ;; esac
  if { IFS= read -r st <"/proc/$child/stat"; } 2>/dev/null; then
    rest="${st##*) }"; read -r -a f <<<"$rest"
    if [ "${f[5]:-0}" -gt 0 ] 2>/dev/null && [ "${f[2]:-x}" = "${f[5]}" ]; then return 0; fi  # MUT:fwdtty
  fi
  fwd "$1"
}
on_sig() { # signal
  traps=$((traps + 1))
  if [ "$ready" = 1 ] && [ "$child" -gt 1 ] 2>/dev/null; then
    case "$1" in INT|QUIT) fwd_tty "$1" ;; *) fwd "$1" ;; esac
    # test-only seam: hold the handler so the child can exit (and be reaped) while it runs
    test_delay "${LABEL_AGENT_RUN_TEST_SIG_DELAY:-}"
  elif [ "$spawned" = 1 ]; then
    pend="$1"                                   # child forked, not yet ready (see on_ready)
  else
    stop="$1"                                   # before the child exists
  fi
  return 0
}
# The freshly forked child is a bash subshell that still carries OUR trap
# handlers until bash resets them; a signal forwarded in that window is caught
# by the inherited handler and silently dropped (measured: 11 of 300 seam runs
# lost the TERM and the agent ran to completion). So the child reports USR1
# right after its own trap reset, and nothing is forwarded before that.
on_ready() {
  traps=$((traps + 1))
  # test-only seam: delay the handler so the child can exit (and be reaped) while it runs
  test_delay "${LABEL_AGENT_RUN_TEST_READY_DELAY:-}"
  [ "$spawned" = 1 ] || return 0
  [ "$child" -gt 1 ] 2>/dev/null || child=$!    # USR1 may run before `child=$!`
  ready=1
  if [ -n "$stop" ]; then fwd "$stop"           # arrived before the fork: plain fwd   # MUT:spawnrecheck
  elif [ -n "$pend" ]; then
    case "$pend" in INT|QUIT) fwd_tty "$pend" ;; *) fwd "$pend" ;; esac
  fi
  pend=""
  return 0
}
cleanup() {
  [ -n "$werr" ] && rm -f -- "${werr:?}"
  [ "$registered" = 1 ] && al_ctl unregister --id "$id" >/dev/null; return 0
}
trap 'on_sig TERM' TERM
trap 'on_sig INT' INT
trap 'on_sig QUIT' QUIT
trap 'on_sig HUP' HUP
trap on_ready USR1
trap cleanup EXIT
# a signal remembered by the first stage (before these handlers existed) is now
# delivered through the real one, so it takes the same path as any later signal
[ -n "$early" ] && on_sig "$early"

if al_init; then
  sess="run$$-${EPOCHSECONDS:-0}"
  unset LABEL_SYNC_ENTITY_ID
  id="$(al_entity_id "$agent" "$sess")"
  export LABEL_SYNC_ENTITY_ID="$id"
  LABEL_SYNC_AGENT_PID="$$" al_upsert "$agent" "$sess" "$cwd" "$mdl" "$eff" running
  if al_ctl get --id "$id" >/dev/null; then registered=1; fi
  if [ "$registered" = 1 ] && [ -t 2 ]; then
    printf 'label-agent-run: %s\n' "$(al_ctl label "$id" | tr -d '[:cntrl:]')" >&2
  fi
fi
if [ -n "$stop" ]; then                        # signalled while registering
  case "$stop" in HUP) exit 129 ;; INT) exit 130 ;; QUIT) exit 131 ;; *) exit 143 ;; esac
fi

# The agent must keep a DEFAULT SIGINT/SIGQUIT: an `&` child of a non-interactive
# bash inherits them IGNORED, so Ctrl-C did not stop the agent (review-2
# finding B; measured: SigIgn 0x6 before, 0x0 with the subshell reset). Its
# stdin is the wrapper's (`<&0`: an async command otherwise reads /dev/null).
# Test-only seam (honoured ONLY with LABEL_SYNC_TEST_MODE=1): signal ourselves
# in the window after the "signalled while registering" check and before the
# child pid is known (adapters/tests/test_adapters.sh, re-review finding 7).
if [ "${LABEL_SYNC_TEST_MODE:-}" = 1 ] && [ -n "${LABEL_AGENT_RUN_TEST_SIGNAL_BEFORE_SPAWN:-}" ]; then
  kill -s "$LABEL_AGENT_RUN_TEST_SIGNAL_BEFORE_SPAWN" "$$" 2>/dev/null || :
fi
spawned=1
# The child resets every trap and only THEN reports ready (USR1 to this
# wrapper, `$$`), so a forwarded signal meets the DEFAULT action or the agent's
# own handler, never our inherited one.
( trap - INT QUIT TERM HUP USR1; kill -s USR1 $$ 2>/dev/null; exec "$@" ) <&0 &   # MUT:sigreset
child=$!
# A signal that arrived after the check above but before the child was ready
# was only remembered (stop / pend): on_ready delivers it — to this ONE child
# pid (re-review finding 7). One that arrived before the fork did not reach the
# child through the tty either: plain fwd, not fwd_tty.
# A trapped signal makes `wait` return 128+N whether or not the child is done,
# and bash 5.3.9 sometimes CONSUMES the child's status in that interrupted wait
# (measured 2026-11-04 under load: 2 of 1473 interrupted waits, the next `wait`
# said "not a child of this shell"). The old `while kill -0` loop also returned
# the interrupted 138 whenever the child had exited and been reaped during the
# handler (bash reaps in its SIGCHLD handler: no zombie stays), 1 of 100 runs
# under load, 5 of 5 with the handler delayed.
# So (1) the USR1 readiness report is taken BEFORE `wait`, by polling: a USR1
# that arrives during the poll's `sleep` runs its handler after the sleep and
# interrupts nothing; (2) a wait interrupted by a FORWARDED signal is repeated,
# and when bash has lost the status the interrupted 128+N is kept (the child
# normally died of that forwarded signal).   # MUT:readypoll
# "Lost" is decided from bash's own complaint, never from the value 127: bash
# keeps a reaped child's status, so a re-wait that returns 127 SILENTLY is the
# agent's real 127 (review 2026-11-04 F-LS1: deciding on the value turned an
# agent's 127 after a forwarded TERM into 143, 5 of 5). `wait` prints nothing
# when it returns a real status and an error naming the pid when the pid is
# unknown, in any locale; so a non-empty stderr that names the pid means lost.
# The stderr file exists only for re-waits (mktemp on demand, removed on exit);
# if it cannot be made, a re-wait's 127 is kept as the agent's status.
while [ "$ready" != 1 ] && kill -0 "$child" 2>/dev/null; do sleep 0.01 || :; done
last="" lost=0
while :; do
  t0=$traps
  if [ -n "$last" ] && [ -n "$werr" ]; then
    wait "$child" 2>"$werr"; rc=$?
  else
    wait "$child" 2>/dev/null; rc=$?
  fi
  if [ "$rc" = 127 ] && [ -n "$last" ] && [ -n "$werr" ] && [ -s "$werr" ] && grep -qF -- "$child" "$werr"; then
    lost=1; break                                                # MUT:lostdecide
  fi
  { [ "$rc" -gt 128 ] && [ "$traps" != "$t0" ]; } || break   # MUT:waitloop
  last=$rc
  [ -n "$werr" ] || werr="$(mktemp "${TMPDIR:-/tmp}/label-agent-run.XXXXXX" 2>/dev/null)" || werr=""
done
if [ "$lost" = 1 ]; then rc=$last; fi
exit "$rc"
