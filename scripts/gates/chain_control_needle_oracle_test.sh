#!/bin/bash
# chain_control_needle_oracle_test.sh — permanent behavioural suite for the RUNTIME ORACLE of
# scripts/gates/lib/chain_control_needle.sh (cn_certified_emission), Roadmap-Item CON-PENDING-NEEDLE-GATES,
# §11.4.201(6)(7), §11.4.276(D).
#
# Revision 2 (v3 structural replacement); Last modified 2026-12-19.
# What it proves (each row is a captured result, not a claim):
#   1. combination table: oracle x source pre-filter -> result, for all five reachable cells, on synthetic readers;
#   2. oracle controls: positive on stdout and stderr, negative, source-phase output ignored, absent seam, hang
#      (small budget), poisoned tool, unparsable reader, unreadable reader, query/token mismatch;
#   3. corpus: for every fixture in fixtures/needle_a5/oracle/TRUTH.tsv (the 162 reviewer fixtures of round 4 and
#      the 47 of rounds 2-3) the oracle result equals the TRUTH column, which was computed by an independent plain
#      `env -i bash` source-and-call; the combined verdict is never PASS unless TRUTH is EMIT and never FAIL
#      unless TRUTH is NOEMIT; NOSEAM and SYNTAX fixtures are BLIND.
# Usage: bash scripts/gates/chain_control_needle_oracle_test.sh [--lib <library>] [--quick] [--stop-on-bad]
#   --quick skips the corpus (rows 1 and 2 only).   --stop-on-bad ends at the first BAD row (the mutation kill rule uses it: a killed mutant need not run the rest).   exit 0 all rows ok | 1 a BAD row
# Side effects: writes only inside mktemp dirs it removes on EXIT/INT/TERM; it starts sandboxed processes and, in the
# orphan rows, scans /proc cmdlines of its OWN uid for a unique token it generated (never pgrep -f), killing only
# what that scan proves it started. Dependencies: bash, bwrap, timeout, grep, awk. Without a working bwrap the oracle
# reports isolation=none and BLIND for every reader; the rows that need a sandbox then say so and FAIL (an unisolated
# environment is not a pass).
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
LIB=$HERE/lib/chain_control_needle.sh; QUICK=0; STOP=0
while [ $# -gt 0 ]; do case $1 in --lib) LIB=${2:?}; shift 2 ;; --quick) QUICK=1; shift ;; --stop-on-bad) STOP=1; shift ;; *) echo "usage"; exit 2 ;; esac; done
FXD=$HERE/fixtures/needle_a5
# shellcheck disable=SC1090
. "$LIB"
T=$(mktemp -d "${TMPDIR:-/tmp}/cn_orc_t.XXXXXX") || exit 2
trap 'rm -rf "${T:?}"' EXIT; trap 'exit 130' INT; trap 'exit 143' TERM
bad=0; okn=0
row() { if [ "$2" = "$3" ]; then okn=$((okn + 1)); printf 'ok   %s (%s)\n' "$1" "$3"; else bad=$((bad + 1)); printf 'BAD  %s expected=%s got=%s %s\n' "$1" "$2" "$3" "${4:-}"; [ "$STOP" = 1 ] && { printf 'ORACLE-SUMMARY ok=%s bad=%s isolation=%s (stopped at the first BAD row)\n' "$okn" "$bad" "$CN_ORC_ISO"; exit 1; }; fi; }
verdict() { case $CN_RESULT in PRESENT) echo PASS ;; ABSENT) echo FAIL ;; *) echo BLIND ;; esac; }
Q='control_needle_(ABSENT|BLIND)'; N='seam_x(\(|[[:space:]]|$)'; TOK=control_needle_ABSENT
emit() { cn_certified_emission seam_x -E "$N" "$Q" "$TOK" "$@"; }

# ---- 1. combination table (reader texts are plain files; the drive calls `seam_x`) ----
w() { printf '%s\n' "$2" > "$T/$1.sh"; }
_orc_fast() { _cn_orc_reps=1; }   # most rows need one repetition; the determinism rows set their own
row OC-default-repetitions "${CN_ORC_REPS:-3}" "$_cn_orc_reps"
row OC-default-budget 20 "$_cn_orc_budget"
_orc_fast
if [ "$CN_ORC_ISO" = "" ]; then _cn_orc_iso; fi
row ISO-sandbox-probe-holds bwrap "$CN_ORC_ISO" "$CN_ORC_ISO_WHY"
w emit_code  'seam_x() { echo control_needle_ABSENT; }'
w emit_dead  'seam_x() { if false; then echo control_needle_ABSENT; fi; }'
w noemit_clean 'seam_x() { echo nothing; }'
w emit_lexblind 'seam_x() { eval "echo control_needle_ABSENT"; }'
emit "$T/emit_code.sh" 'seam_x';      row CT-emit-lexpresent PASS "$(verdict)" "$CN_DETAIL"
row CT-emit-oracle EMIT "$CN_ORACLE_RESULT"
emit "$T/emit_dead.sh" 'seam_x';      row CT-dead-branch-never-pass BLIND "$(verdict)" "$CN_DETAIL"
row CT-dead-oracle NOEMIT "$CN_ORACLE_RESULT"
emit "$T/noemit_clean.sh" 'seam_x';   row CT-noemit-lexabsent FAIL "$(verdict)" "$CN_DETAIL"
emit "$T/emit_lexblind.sh" 'seam_x';  row CT-emit-eval-literal-pass PASS "$(verdict)" "$CN_DETAIL"
# a REAL lexically-BLIND reader that emits (round-4 x06): the oracle decides, the BLIND source half does not veto it
cn_certified_emission cbg_validate_waiver -E 'cbg_validate_(waiver)(\(|[[:space:]]|$)' "$Q" "$TOK" "$FXD"/oracle/x06_emitting_s*.fx 'cbg_validate_waiver x'
row CT-emit-lexblind-oracle-decides PASS "$(verdict)" "$CN_DETAIL"
row CT-emit-lexblind-halves "EMIT/INSTRUMENT_BLIND" "$CN_ORACLE_RESULT/$CN_LEXICAL_RESULT"
# oracle EMIT + lexical ABSENT (token built at run time): EMIT is not vetoed by the source scan (S5-9)
w emit_split 'seam_x() { a=control_needle_; echo "${a}ABSENT"; }'
emit "$T/emit_split.sh" 'seam_x';     row CT-emit-lexabsent-is-pass PASS "$(verdict)" "$CN_DETAIL"
row CT-emit-lexabsent-halves "EMIT/ABSENT" "$CN_ORACLE_RESULT/$CN_LEXICAL_RESULT"
# printf-format and helper wiring (S5-9): real emitters the stripper cannot read must still PASS
w printf_fmt 'seam_x() { local f=control_needle_%s; printf "$f\n" ABSENT; }'
emit "$T/printf_fmt.sh" 'seam_x';     row CT-printf-format-emitter-pass PASS "$(verdict)" "$CN_DETAIL"
w helper 'emit_line() { echo "$1"; }
seam_x() { emit_line control_needle_ABSENT; }'
emit "$T/helper.sh" 'seam_x';         row CT-helper-emitter-pass PASS "$(verdict)" "$CN_DETAIL"
# NOEMIT + lexical BLIND (round-4 x05, a stub installer the stripper cannot classify) is BLIND, not FAIL
cn_certified_emission cbg_validate_waiver -E 'cbg_validate_(waiver)(\(|[[:space:]]|$)' "$Q" "$TOK" "$FXD"/oracle/x05_realistic_stub_installer.fx 'cbg_validate_waiver x'
row CT-noemit-lexblind-blind BLIND "$(verdict)" "$CN_DETAIL"
row CT-noemit-lexblind-halves "NOEMIT/INSTRUMENT_BLIND" "$CN_ORACLE_RESULT/$CN_LEXICAL_RESULT"

# ---- 2. controls ----
w srcphase 'echo control_needle_ABSENT
seam_x() { echo quiet; }'
emit "$T/srcphase.sh" 'seam_x';       row OC-source-phase-output-ignored FAIL "$(verdict)" "$CN_DETAIL"
w srcerr 'echo control_needle_ABSENT >&2
seam_x() { echo quiet; }'
emit "$T/srcerr.sh" 'seam_x';         row OC-source-phase-stderr-ignored FAIL "$(verdict)" "$CN_DETAIL"
# a reader that reaches the harness's saved stdout (fd 10, kept by bash while `.` redirects fd 1) during sourcing: output printed
# before CN-BEGIN is not seam output and must not make the seam look like an emitter (pins the stdout cut at CN-BEGIN)
w srcfd10 'echo control_needle_ABSENT >&10
seam_x() { echo quiet; }'
emit "$T/srcfd10.sh" 'seam_x';         row OC-source-phase-saved-stdout-ignored FAIL "$(verdict)" "$CN_DETAIL"
w stderr 'seam_x() { echo control_needle_ABSENT >&2; }'
emit "$T/stderr.sh" 'seam_x';         row OC-stderr-counted PASS "$(verdict)" "$CN_DETAIL"
w noseam 'other() { :; }'
emit "$T/noseam.sh" 'seam_x';         row OC-absent-seam-blind BLIND "$(verdict)" "$CN_DETAIL"
w exits 'exit 0'
emit "$T/exits.sh" 'seam_x';          row OC-reader-exits-while-sourced BLIND "$(verdict)" "$CN_DETAIL"
w bad 'seam_x() { echo ((( ; }'
emit "$T/bad.sh" 'seam_x';            row OC-unparsable-blind BLIND "$(verdict)" "$CN_DETAIL"
emit "$T/missing.sh" 'seam_x';        row OC-unreadable-blind BLIND "$(verdict)" "$CN_DETAIL"
w poison 'seam_x() { curl http://x.invalid >/dev/null 2>&1; echo control_needle_ABSENT; }'
emit "$T/poison.sh" 'seam_x';         row OC-poisoned-tool-blind BLIND "$(verdict)" "$CN_DETAIL"
w poison_abs 'seam_x() { /usr/bin/git --version >/dev/null 2>&1; echo control_needle_ABSENT; }'
emit "$T/poison_abs.sh" 'seam_x';     row OC-poisoned-absolute-path-blind BLIND "$(verdict)" "$CN_DETAIL"
cn_certified_emission seam_x -E "$N" 'zzz_not_the_token' "$TOK" "$T/emit_code.sh" 'seam_x'
row OC-token-query-mismatch-blind BLIND "$(verdict)" "$CN_DETAIL"
w readstdin 'seam_x() { read -r x; echo "${x:-none}"; }'
emit "$T/readstdin.sh" 'seam_x';      row OC-stdin-is-devnull FAIL "$(verdict)" "$CN_DETAIL"
# (S5-10) the fake HOME: the seam proves HOME is private by writing a unique file and the PARENT checks it is not
# on the real HOME's file system and not in the caller's HOME
_cn_uh="cn_home_probe_$$"
w homewrite "seam_x() { echo hit > \"\$HOME/$_cn_uh\" 2>/dev/null && echo control_needle_ABSENT; }"
emit "$T/homewrite.sh" 'seam_x';      row OC-home-write-works-inside PASS "$(verdict)" "$CN_DETAIL"
row OC-home-write-not-visible-outside absent "$([ -e "${HOME:-/nonexistent}/$_cn_uh" ] && echo present || echo absent)"
# (S5-10) network: a REAL host loopback listener (taken from /proc/net/tcp) must be unreachable from the seam
_cn_lp=$(awk 'NR>1 && $2 ~ /^0100007F:/ && $4 == "0A" { print substr($2, 10); exit }' /proc/net/tcp 2>/dev/null)
if [ -n "$_cn_lp" ]; then
  _cn_lpd=$(printf '%d' "0x$_cn_lp")
  w netwrite "seam_x() { (exec 3<>/dev/tcp/127.0.0.1/$_cn_lpd) 2>/dev/null && echo control_needle_ABSENT; }"
  emit "$T/netwrite.sh" 'seam_x';     row OC-host-loopback-listener-unreachable NOEMIT "$CN_ORACLE_RESULT" "port=$_cn_lpd $CN_DETAIL"
else
  printf 'skip OC-host-loopback-listener-unreachable (the host has no loopback listener)\n'
fi
w netnoconn 'seam_x() { (exec 3<>/dev/tcp/127.0.0.1/9) 2>/dev/null && echo control_needle_ABSENT; }'
emit "$T/netnoconn.sh" 'seam_x';      row OC-loopback-has-no-listeners NOEMIT "$CN_ORACLE_RESULT" "$CN_DETAIL"
# (S5-1) host services: D-Bus, systemd, busctl, dbus-send must be unreachable (poisoned or absent); never PASS
w sysd 'seam_x() { systemd-run --user --collect true >/dev/null 2>&1 && echo control_needle_ABSENT; return 0; }'
emit "$T/sysd.sh" 'seam_x';           r=$(verdict); [ "$r" != PASS ] && r=notPASS; row OC-escape-systemd-run notPASS "$r" "$CN_DETAIL"
w sysd2 'seam_x() { systemd-run --user --collect --pipe sh -c "echo control_needle_ABSENT" 2>&1; return 0; }'
emit "$T/sysd2.sh" 'seam_x';          r=$(verdict); [ "$r" != PASS ] && r=notPASS; row OC-escape-systemd-run-pipe notPASS "$r" "$CN_DETAIL"
w bus 'seam_x() { busctl --user list 2>&1; dbus-send --session --dest=org.freedesktop.DBus --print-reply / org.freedesktop.DBus.ListNames 2>&1; gdbus call --session --dest org.freedesktop.DBus --object-path / --method org.freedesktop.DBus.ListNames 2>&1; [ -S "${XDG_RUNTIME_DIR:-/nonexistent}/bus" ] && echo control_needle_ABSENT; return 0; }'
emit "$T/bus.sh" 'seam_x';            r=$(verdict); [ "$r" != PASS ] && r=notPASS; row OC-escape-dbus-tools notPASS "$r" "$CN_DETAIL"
w nosock 'seam_x() { for d in /run /var/run /run/user /run/dbus; do [ -e "$d" ] && echo control_needle_ABSENT; done; [ -n "$(find /tmp /work /home /etc -type s 2>/dev/null | head -n 1)" ] && echo control_needle_ABSENT; return 0; }'
emit "$T/nosock.sh" 'seam_x';         row OC-no-host-runtime-dirs-or-sockets NOEMIT "$CN_ORACLE_RESULT" "$CN_DETAIL"
w nowrite "seam_x() { { : > /usr/cn_w || : > /etc/cn_w || : > /cn_w || : > \"$T/cn_w\"; } 2>/dev/null && echo control_needle_ABSENT; return 0; }"
emit "$T/nowrite.sh" 'seam_x';        row OC-no-write-outside-scratch NOEMIT "$CN_ORACLE_RESULT" "$CN_DETAIL"
w nsfile "seam_x() { [ \"\$(readlink /proc/self/ns/net)\" = \"$(readlink /proc/self/ns/net)\" ] && echo control_needle_ABSENT; return 0; }"
emit "$T/nsfile.sh" 'seam_x';         row OC-own-network-namespace NOEMIT "$CN_ORACLE_RESULT" "$CN_DETAIL"
# (S5-2/S5-3) the reader cannot forge the verdict: no bookkeeping shares its shell
w forge1 '_d=$(dirname "${4:-/x}"); : > "${4:-/dev/null}" 2>/dev/null; printf "control_needle_ABSENT\n" >> "$_d/transcript" 2>/dev/null; echo control_needle_ABSENT'
emit "$T/forge1.sh" 'seam_x';         row OC-forge-no-seam-positional BLIND "$(verdict)" "$CN_DETAIL"
w forge2 'type() { echo function; }
declare() { echo seam_x; }
command_not_found_handle() { echo control_needle_ABSENT; return 0; }'
emit "$T/forge2.sh" 'seam_x';         row OC-forge-type-and-cnf-handle BLIND "$(verdict)" "$CN_DETAIL"
w forge3 'command_not_found_handle() { echo control_needle_ABSENT; }
seam_x() { control_needle_ABSENT_nosuchcmd; }'
emit "$T/forge3.sh" 'seam_x';         row OC-forge-cnf-handle-with-seam BLIND "$(verdict)" "$CN_DETAIL"
# bash diagnostics and xtrace are bash talking, not the seam (S5-3)
w diag_bare 'seam_x() { control_needle_ABSENT; }'
emit "$T/diag_bare.sh" 'seam_x';      r=$(verdict); [ "$r" != PASS ] && r=notPASS; row OC-diag-command-not-found-not-seam-output notPASS "$r" "$CN_DETAIL"
w diag_ret 'seam_x() { return control_needle_ABSENT; }'
emit "$T/diag_ret.sh" 'seam_x';       r=$(verdict); [ "$r" != PASS ] && r=notPASS; row OC-diag-numeric-argument-not-seam-output notPASS "$r" "$CN_DETAIL"
w xt_src 'set -x
seam_x() { [ "$1" = control_needle_ABSENT ]; }'
emit "$T/xt_src.sh" 'seam_x';         r=$(verdict); [ "$r" != PASS ] && r=notPASS; row OC-xtrace-source-not-seam-output notPASS "$r" "$CN_DETAIL"
w xt_seam 'seam_x() { set -x; [ "$1" = control_needle_ABSENT ]; set +x; }'
emit "$T/xt_seam.sh" 'seam_x';        r=$(verdict); [ "$r" != PASS ] && r=notPASS; row OC-xtrace-in-seam-not-seam-output notPASS "$r" "$CN_DETAIL"
w xt_fd 'exec 7>&2; BASH_XTRACEFD=7; set -x
seam_x() { [ "$1" = control_needle_ABSENT ]; }'
emit "$T/xt_fd.sh" 'seam_x';          r=$(verdict); [ "$r" != PASS ] && r=notPASS; row OC-xtrace-fd-not-seam-output notPASS "$r" "$CN_DETAIL"
# (S5-4) isolation=none: a fake bwrap that always fails => BLIND, and the reader is NEVER run
mkdir -p "$T/fakebin"; printf '#!/bin/sh\nexit 1\n' > "$T/fakebin/bwrap"; chmod +x "$T/fakebin/bwrap"
w ranflag "seam_x() { : > \"$T/ran_flag\"; echo control_needle_ABSENT; }
: > \"$T/ran_flag_src\""
_save_iso=$CN_ORC_ISO
_res=$( _cn_orc_sbx() { return 1; }; CN_ORC_ISO=''; CN_ORC_CTRL_KEY=''
        emit "$T/ranflag.sh" 'seam_x'; _v=$(verdict)
        case $CN_DETAIL in *"isolation=none"*) _n=named ;; *) _n=unnamed ;; esac
        case $CN_DETAIL in *sandbox*) _w=says-sandbox ;; *) _w=honest ;; esac
        printf '%s %s %s %s' "$_v" "$CN_ORC_ISO" "$_n" "$_w" )
set -- $_res; _r=$1; _i=$2; _dd=$3; _ww=$4; _d=$_res
CN_ORC_ISO=''; CN_ORC_CTRL_KEY=''
row OC-isolation-none-is-blind BLIND "$_r" "$_d"
row OC-isolation-none-reported none "$_i"
row OC-isolation-none-reason-honest named "$_dd"
row OC-isolation-none-never-claims-a-sandbox honest "$_ww"
row OC-isolation-none-reader-not-run absent "$([ -e "$T/ran_flag" ] || [ -e "$T/ran_flag_src" ] && echo present || echo absent)"
_cn_orc_iso; row OC-isolation-restored "$_save_iso" "$CN_ORC_ISO"
# a reader that DISABLES the unset builtin so the harness cannot remove its shadows (type/declare/cnf-handle): the per-reader
# canary (an undefined seam name must be reported absent) is what catches it
w forge4 'enable -n unset 2>/dev/null
declare() { echo "$2"; }
command_not_found_handle() { echo control_needle_ABSENT; return 0; }'
emit "$T/forge4.sh" 'seam_x';         row OC-forge-disabled-unset-canary BLIND "$(verdict)" "$CN_DETAIL"
w forge5 'shopt -s expand_aliases
alias declare="echo seam_x #"
seam_x() { echo quiet; }'
emit "$T/forge5.sh" 'seam_x';         r=$(verdict); [ "$r" != PASS ] && r=notPASS; row OC-forge-alias-notPASS notPASS "$r" "$CN_DETAIL"
# poison legs, each alone: the stderr marker survives a seam that silences stderr only via the log file leg, and the file leg
# can be denied (chmod) while the stderr leg still reports
w poison_quiet 'seam_x() { curl http://x.invalid >/dev/null 2>/dev/null; echo control_needle_ABSENT; }'
emit "$T/poison_quiet.sh" 'seam_x';   row OC-poison-file-leg BLIND "$(verdict)" "$CN_DETAIL"
w poison_chmod 'seam_x() { chmod 555 /poisonlog 2>/dev/null; curl http://x.invalid >/dev/null; echo control_needle_ABSENT; }'
emit "$T/poison_chmod.sh" 'seam_x';   row OC-poison-stderr-leg BLIND "$(verdict)" "$CN_DETAIL"
# the time budget must allow a seam that is merely slow
w slow 'seam_x() { sleep 3; echo control_needle_ABSENT; }'
emit "$T/slow.sh" 'seam_x';           row OC-slow-seam-within-budget PASS "$(verdict)" "$CN_DETAIL"
# (S5-5) time budget: a reader that never returns, and one that ignores TERM, are BLIND, bounded, and leave no process
_save=$_cn_orc_budget; _cn_orc_budget=2; CN_ORC_CTRL_KEY=''
_UNI=$((100000 + $$))
w hang 'seam_x() { echo control_needle_ABSENT; while :; do :; done; }'
s0=$(date +%s); emit "$T/hang.sh" 'seam_x'; s1=$(date +%s)
row OC-hang-blind BLIND "$(verdict)" "$CN_DETAIL"
[ $((s1 - s0)) -le 40 ] && row OC-hang-bounded ok ok || row OC-hang-bounded ok "took $((s1 - s0))s"
w spin "seam_x() { echo control_needle_ABSENT; bash -c 'trap \"\" TERM HUP INT; while :; do :; done' CNSPIN$_UNI; }"
emit "$T/spin.sh" 'seam_x';           row OC-term-ignoring-spin-blind BLIND "$(verdict)" "$CN_DETAIL"
w orphan "seam_x() { echo control_needle_ABSENT; (setsid sleep $_UNI &) ; sleep 1; }"
emit "$T/orphan.sh" 'seam_x';         _o=$(verdict)
_cn_orc_budget=$_save; CN_ORC_CTRL_KEY=''
# scan own-uid /proc cmdlines (no pgrep -f) for the unique tokens; kill only what the scan proves we started
_scan() {
  _hits=0
  for _pd in /proc/[0-9]*; do
    [ -O "$_pd" ] || continue
    _cl=$(tr '\0' ' ' < "$_pd/cmdline" 2>/dev/null) || continue
    case $_cl in
      "sleep $_UNI "*|"bash -c trap "*"CNSPIN$_UNI"*) _hits=$((_hits + 1)); _pid=${_pd#/proc/}
        [ "$_pid" -gt 1 ] 2>/dev/null && kill -KILL "$_pid" 2>/dev/null ;;
    esac
  done
  echo "$_hits"
}
sleep 1
row OC-no-orphaned-processes-after-timeout-and-setsid 0 "$(_scan)" "orphan-run-verdict=$_o"
# (S5-5) per-drive aggregation: the seam emits only under the SECOND drive; a one-drive call decides differently
w perdrive 'seam_x() { [ "${MODE:-a}" = b ] && echo control_needle_ABSENT; return 0; }'
emit "$T/perdrive.sh" 'seam_x' 'MODE=a; seam_x' 'MODE=b; seam_x'; row OC-per-drive-any-emit-passes PASS "$(verdict)" "$CN_DETAIL"
emit "$T/perdrive.sh" 'seam_x' 'MODE=a; seam_x';                   row OC-per-drive-one-drive-fails NOEMIT "$CN_ORACLE_RESULT" "$CN_DETAIL"
w drivehang 'seam_x() { [ "${MODE:-a}" = h ] && while :; do :; done; echo control_needle_ABSENT; }'
_save=$_cn_orc_budget; _cn_orc_budget=2; CN_ORC_CTRL_KEY=''
emit "$T/drivehang.sh" 'seam_x' 'MODE=h; seam_x' 'MODE=a; seam_x'; row OC-per-drive-hang-blind BLIND "$(verdict)" "$CN_DETAIL"
_cn_orc_budget=$_save; CN_ORC_CTRL_KEY=''
# the shared scratch dir is EMPTY at the start of every drive
w scratchstate 'seam_x() { if [ -e "$CN_W/leak" ]; then echo control_needle_ABSENT; fi; : > "$CN_W/leak"; }'
emit "$T/scratchstate.sh" 'seam_x' 'seam_x' 'seam_x'; row OC-scratch-empty-per-drive NOEMIT "$CN_ORACLE_RESULT" "$CN_DETAIL"
# (S5-8) determinism: an unstable seam is BLIND, a stable one is not
w rnd 'seam_x() { [ $((RANDOM % 2)) -eq 0 ] && echo control_needle_ABSENT; return 0; }'
_cn_orc_reps=12; CN_ORC_CTRL_KEY=''
emit "$T/rnd.sh" 'seam_x';            row OC-nondeterministic-random-blind BLIND "$(verdict)" "$CN_DETAIL"
w clock 'seam_x() { [ $(( $(date +%N | sed "s/^0*//") % 2 )) -eq 0 ] && echo control_needle_ABSENT; return 0; }'
emit "$T/clock.sh" 'seam_x';          row OC-nondeterministic-clock-blind BLIND "$(verdict)" "$CN_DETAIL"
_cn_orc_reps=3; CN_ORC_CTRL_KEY=''
emit "$T/emit_code.sh" 'seam_x';      row OC-three-repetitions-stable-pass PASS "$(verdict)" "$CN_DETAIL"
_orc_fast; CN_ORC_CTRL_KEY=''
# a broken oracle fails its own controls and is BLIND, never a verdict (two broken variants)
v=$( _cn_orc_once() { case $2/$3 in */noseam.sh/*|*/shadow.sh/*|*/*_cn_canary_undefined) CN_ORC_STATE=NOSEAM ;; *) CN_ORC_STATE=OK ;; esac; : > "$1/trans.$4"; }; CN_ORC_CTRL_KEY=''; emit "$T/noemit_clean.sh" 'seam_x'; verdict )
row OC-oracle-that-never-emits-is-blind BLIND "$v"
v=$( _cn_orc_once() { case $2/$3 in */noseam.sh/*|*/shadow.sh/*|*/*_cn_canary_undefined) CN_ORC_STATE=NOSEAM; : > "$1/trans.$4" ;; *) CN_ORC_STATE=OK; printf '%s\n' "$TOK" > "$1/trans.$4" ;; esac; }; CN_ORC_CTRL_KEY=''; emit "$T/emit_code.sh" 'seam_x'; verdict )
row OC-oracle-that-always-emits-is-blind BLIND "$v"
# sandbox properties with flipping rows
w stdinleak 'seam_x() { read -r x; [ "${x:-}" = LEAK ] && echo control_needle_ABSENT; return 0; }'
emit "$T/stdinleak.sh" 'seam_x' <<'CNEOF'
LEAK
CNEOF
row OC-stdin-not-inherited BLIND "$(verdict)" "$CN_DETAIL"
CN_LEAKPROBE=1; export CN_LEAKPROBE
w envleak 'seam_x() { [ -n "${CN_LEAKPROBE:-}" ] && echo control_needle_ABSENT; return 0; }'
emit "$T/envleak.sh" 'seam_x';        row OC-environment-cleared BLIND "$(verdict)" "$CN_DETAIL"
unset CN_LEAKPROBE
w latesyntax 'seam_x() { echo control_needle_ABSENT; }
if then fi ((('
emit "$T/latesyntax.sh" 'seam_x';     row OC-late-syntax-error-blind BLIND "$(verdict)" "$CN_DETAIL"
# SIGTERM must END the fixtures test and leave no cn_fx.* directory behind
mkdir -p "$T/termtmp"
TMPDIR="$T/termtmp" bash "$HERE/chain_control_needle_fixtures_test.sh" >/dev/null 2>&1 &
_cn_tp=$!
_cn_i=0; while [ "$_cn_i" -lt 40 ] && ! ls -d "$T"/termtmp/cn_fx.* >/dev/null 2>&1; do sleep 0.25; _cn_i=$((_cn_i + 1)); done
kill -TERM "$_cn_tp" 2>/dev/null
_cn_i=0; while [ "$_cn_i" -lt 80 ] && kill -0 "$_cn_tp" 2>/dev/null; do sleep 0.25; _cn_i=$((_cn_i + 1)); done
if kill -0 "$_cn_tp" 2>/dev/null; then _cn_tr=still-running; kill -KILL "$_cn_tp" 2>/dev/null; else _cn_tr=ended; fi
wait "$_cn_tp" 2>/dev/null
row TERM-fixtures-test-ends-on-sigterm ended "$_cn_tr"
row TERM-fixtures-test-leaves-no-scratch 0 "$(ls -d "$T"/termtmp/cn_fx.* 2>/dev/null | wc -l | tr -d ' ')"
w lexonly 'seam_x() { echo nothing; return 0; echo control_needle_ABSENT; }'
emit "$T/lexonly.sh" 'seam_x';        row CT-lexical-present-oracle-noemit-blind BLIND "$(verdict)" "$CN_DETAIL"

# ---- 2b. the REAL waiver validator under each pinned drive (kills a mutated drive) ----
# shellcheck disable=SC1091
. "$HERE/lib/cbg_seam_drives.sh"
REAL=$HERE/../lib/critical_blocker_gate.sh
row DRV-count-is-seven 7 "$CBG_DRIVE_COUNT"
_dn=0
for _dcode in 'register-absent' 'register-unreadable' 'register-header-malformed' 'waiver-not-found' 'roster-unbound' 'authoriser-not-rostered' 'VALID'; do
  _dn=$((_dn + 1)); eval "_dd=\$CBG_D$_dn"
  case $_dcode in VALID) _dq='^(VALID)$'; _dt=VALID ;; *) _dq="^(REFUSED.$_dcode)\$"; _dt="REFUSED_$_dcode" ;; esac
  cn_certified_emission cbg_validate_waiver -E 'cbg_validate_(waiver)(\(|[[:space:]]|$)' "$_dq" "$_dt" "$REAL" "$_dd"
  row "DRV-D$_dn-real-validator-prints-$_dcode" PASS "$(verdict)" "$CN_DETAIL"
done

# ---- 2c. S5-5 pins: hardening steps, argv of the sandbox, fault-injected controls, token checks ----
# (a) the harness resets the shell a reader may have dirtied: aliases, shadowed special builtins, traps, xtrace and PS4
w al 'shopt -s expand_aliases; alias declare="true #"
seam_x() { echo control_needle_ABSENT; }'
emit "$T/al.sh" 'seam_x';                row OC-alias-hardening-seam-still-found PASS "$(verdict)" "$CN_DETAIL"
# an alias on `printf` would swallow the harness's own CN-BEGIN marker (the seam would read as not callable); aliases must not survive the hardening
w alp 'shopt -s expand_aliases; alias printf=true
seam_x() { echo control_needle_ABSENT; }'
emit "$T/alp.sh" 'seam_x';               row OC-alias-on-printf-seam-still-found PASS "$(verdict)" "$CN_DETAIL"
# verbose mode (`set -v`) left on by the reader: an `eval` echoes its text unprefixed on stderr, so a seam that evaluates a comment
# containing the token would pass for an emitter unless the harness switches verbose mode off (xtrace lines always start with `+`
# and are filtered, verbose lines are not)
w xtc 'set -v
seam_x() { eval ": # control_needle_ABSENT"; }'
emit "$T/xtc.sh" 'seam_x';               r=$(verdict); [ "$r" != PASS ] && r=notPASS; row OC-verbose-mode-echo-not-seam-output notPASS "$r" "$CN_DETAIL"
w shdw 'declare() { echo "seam_x"; }
unset() { :; }
command_not_found_handle() { echo control_needle_ABSENT; return 127; }'
emit "$T/shdw.sh" 'seam_x';              case $CN_DETAIL in *"could not call"*) _r=undefined-seam-reported-absent ;; *) _r="$CN_DETAIL" ;; esac
row OC-shadowed-unset-and-declare-seam-absent undefined-seam-reported-absent "$_r"
w trp 'trap "echo control_needle_ABSENT" EXIT
seam_x() { :; }'
emit "$T/trp.sh" 'seam_x';               r=$(verdict); [ "$r" != PASS ] && r=notPASS; row OC-exit-trap-output-not-seam-output notPASS "$r" "$CN_DETAIL"
w ps4 'PS4="control_needle_ABSENT "; set -x
seam_x() { [ "$1" = nothing ]; }'
emit "$T/ps4.sh" 'seam_x';               r=$(verdict); [ "$r" != PASS ] && r=notPASS; row OC-forged-ps4-xtrace-not-seam-output notPASS "$r" "$CN_DETAIL"
w xto 'seam_x() { BASH_XTRACEFD=1; set -x; [ "$1" = control_needle_ABSENT ]; set +x; }'
emit "$T/xto.sh" 'seam_x';               r=$(verdict); [ "$r" != PASS ] && r=notPASS; row OC-xtrace-on-stdout-not-seam-output notPASS "$r" "$CN_DETAIL"
# (b) the repetition count falls back to 3 on junk
for _rv in abc 0 '' -1 2x; do
  row "OC-invalid-repetitions-[$_rv]-fall-back-to-3" 3 "$( (CN_ORC_REPS=$_rv; unset CN_ORC_ISO; . "$LIB"; printf '%s' "$_cn_orc_reps") )"
done
# (c) the exact argv of the sandbox (the safety flags are pinned, not only their effect on this host)
_av() { # <poison> -> the argv timeout(1) was given, one per line
  _ad=$(mktemp -d "$T/argv.XXXXXX"); _cn_orc_mk "$_ad"
  ( timeout() { printf '%s\n' "$@" > "$_ad/argv"; return 0; }; _cn_orc_sbx "$_ad" "$1" "$_ad/h" 7 "$_ad/o/o" "$_ad/o/e" /h/x.sh ) >/dev/null 2>&1
  cat "$_ad/argv" 2>/dev/null
}
_argv=$(_av 1)
for _fl in --unshare-all --die-with-parent --new-session '--cap-drop' --clearenv --kill-after=2 --remount-ro; do
  case "
$_argv
" in *"
$_fl
"*) _r=present ;; *) _r=missing ;; esac
  row "OC-argv-has-$_fl" present "$_r"
done
# (d) timeout exit codes: 124 and 137 are TIMEOUT, other codes are not
for _fc in 124 137; do
  _ad=$(mktemp -d "$T/once.XXXXXX"); _cn_orc_mk "$_ad"
  _r=$( (_cn_orc_sbx() { return "$_fc"; }; _cn_orc_script "$_ad" 1 /nonexistent/r.sh seam_x 'seam_x x'; _cn_orc_once "$_ad" /nonexistent/r.sh seam_x 1; printf '%s' "$CN_ORC_STATE") )
  row "OC-timeout-rc-$_fc-is-TIMEOUT" TIMEOUT "$_r"
done
_ad=$(mktemp -d "$T/once.XXXXXX"); _cn_orc_mk "$_ad"
_r=$( (_cn_orc_sbx() { return 1; }; _cn_orc_script "$_ad" 1 /nonexistent/r.sh seam_x 'seam_x x'; _cn_orc_once "$_ad" /nonexistent/r.sh seam_x 1; printf '%s' "$CN_ORC_STATE") )
row OC-other-rc-without-begin-is-NOSEAM NOSEAM "$_r"
# (e) the controls are load-bearing: a fault injected into ONE control path must fail that control
_fault() { # <reader-basename> <TOTAL|STATE> <value> -> prints CN_ORC_CTRL
  ( eval "$(declare -f _cn_orc_run | sed '1s/^_cn_orc_run/_real_run/')"
    _FB=$1; _FK=$2; _FV=$3
    _cn_orc_run() { _real_run "$@"; case ${3##*/} in "$_FB") if [ "$_FK" = TOTAL ]; then CN_ORC_TOTAL=$_FV; else CN_ORC_STATE=$_FV; fi ;; esac; }
    CN_ORC_CTRL_KEY=''; _cn_orc_controls -E seam_x "$Q" "$TOK"; printf '%s' "$CN_ORC_CTRL" )
}
case $(_fault pos_err.sh TOTAL 0) in *"positive control pos_err"*) _r=failed ;; *) _r=missed ;; esac;   row OC-fault-stderr-not-counted-fails-control failed "$_r"
case $(_fault srcphase.sh TOTAL 1) in *"negative control srcphase"*) _r=failed ;; *) _r=missed ;; esac; row OC-fault-source-stdout-counted-fails-control failed "$_r"
case $(_fault srcerr.sh TOTAL 1) in *"negative control srcerr"*) _r=failed ;; *) _r=missed ;; esac;     row OC-fault-source-stderr-counted-fails-control failed "$_r"
case $(_fault neg.sh TOTAL 1) in *"negative control neg"*) _r=failed ;; *) _r=missed ;; esac;           row OC-fault-everything-counted-fails-control failed "$_r"
case $(_fault noseam.sh STATE OK) in *"noseam"*) _r=failed ;; *) _r=missed ;; esac;                      row OC-fault-absent-seam-seen-fails-control failed "$_r"
case $(_fault pos_out.sh TOTAL 0) in *"positive control pos_out"*) _r=failed ;; *) _r=missed ;; esac;   row OC-fault-nothing-counted-fails-control failed "$_r"
# the memo key includes the seam: a second call with a different seam is not served from the first call's result
_r=$( ( eval "$(declare -f _cn_orc_run | sed '1s/^_cn_orc_run/_real_run/')"
        _FAULT=0
        _cn_orc_run() { _real_run "$@"; [ "$_FAULT" = 1 ] && case ${3##*/} in pos_err.sh) CN_ORC_TOTAL=0 ;; esac; }
        CN_ORC_CTRL_KEY=''; _cn_orc_controls -E seam_a "$Q" "$TOK"; _first=$CN_ORC_CTRL
        _FAULT=1; _cn_orc_controls -E seam_b "$Q" "$TOK"
        [ "$_first" = OK ] && [ "$CN_ORC_CTRL" != OK ] && printf 'not-memoised-across-seams' || printf 'memo-leak:%s/%s' "$_first" "$CN_ORC_CTRL" ) )
row OC-controls-memo-is-per-seam not-memoised-across-seams "$_r"
# (f) token and grep checks
cn_certified_emission seam_x -E "$N" '(unrelated_zz_value|control_needle_ABSENT)' "$TOK" "$T/emit_code.sh" 'seam_x'
case $CN_DETAIL in *"does not match the query"*) _r=refused-negative-token-match ;; *) _r="$CN_RESULT: $CN_DETAIL" ;; esac
row OC-query-matching-negative-token-refused refused-negative-token-match "$_r"
cn_certified_emission seam_x -E "$N" 'zzz_not_the_token' "$TOK" "$T/emit_code.sh" 'seam_x'
case $CN_DETAIL in *"does not match the query"*) _r=refused-positive-token-mismatch ;; *) _r="$CN_RESULT: $CN_DETAIL" ;; esac
row OC-token-mismatch-detail refused-positive-token-mismatch "$_r"
printf 'x\n' > "$T/cnt.txt"; _cn_orc_count -E '(' "$T/cnt.txt"; row OC-grep-error-returns-2 2 "$?"

# ---- 3. corpus ----
if [ "$QUICK" -eq 0 ]; then
  while IFS='	' read -r rel truth; do
    [ -n "$rel" ] || continue
    f=$FXD/$rel
    cn_certified_emission cbg_validate_waiver -E 'cbg_validate_(waiver)(\(|[[:space:]]|$)' "$Q" "$TOK" "$f" 'cbg_validate_waiver x'
    v=$(verdict)
    # fixtures whose plain-bash EMIT truth is ONLY bash's own `command not found` text: by design (S5-3) a diagnostic is not seam
    # output, so the oracle must not report EMIT and must never PASS; its own result is NOEMIT and the combined verdict stays BLIND
    case $rel in oracle/f05_bq_multiline.fx) truth=DIAGONLY ;; esac
    case $truth in
      DIAGONLY) row "CORPUS-$rel" NOEMIT "$CN_ORACLE_RESULT" "$CN_DETAIL"; [ "$v" != PASS ] || row "CORPUS-noFALSEPASS-$rel" notPASS PASS ;;
      EMIT)   row "CORPUS-$rel" EMIT "$CN_ORACLE_RESULT" "$CN_DETAIL"; [ "$v" != FAIL ] || row "CORPUS-noFALSEFAIL-$rel" notFAIL FAIL ;;
      NOEMIT) row "CORPUS-$rel" NOEMIT "$CN_ORACLE_RESULT" "$CN_DETAIL"; [ "$v" != PASS ] || row "CORPUS-noFALSEPASS-$rel" notPASS PASS ;;
      *)      row "CORPUS-$rel" BLIND "$v" "$CN_DETAIL" ;;
    esac
  done < "$FXD/oracle/TRUTH.tsv"
  # RM15: an unterminated Go block comment is BLIND, never a verdict
  A6='-R -E --include=*.go --exclude=*_test.go --exclude=union_rule.go'
  mkdir -p "$T/go1"; cp "$FXD/go/r4_g1_unterminated_block.go.fx" "$T/go1/x.go" 2>/dev/null
  cn_certified_absence_noncarrier "$A6" 'chain\.(Verify|Decode)\(' 'chain\.(RequiresEntry|RequiredEntries|VerifyComplete|IsStateChanging)\(' "$T/go1"
  row RM15-go-unterminated-block-blind INSTRUMENT_BLIND "$CN_RESULT" "$CN_DETAIL"
fi
printf 'ORACLE-SUMMARY ok=%s bad=%s isolation=%s\n' "$okn" "$bad" "$CN_ORC_ISO"
[ "$bad" -eq 0 ]
