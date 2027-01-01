#!/bin/sh
# Inputs: fixtures/sigwin_calib/*.strace (strace logs); fixtures/triple_harness/sigwin_calib.awk (the unit under test).
# Outputs: one ok/FAIL line per case; exit 0 when all hold.
# Side-effects: none.
# Dependencies: awk.
# Cross-refs: sigwin_rig.sh (consumer of the awk), triage batch B4 (CON-PENDING-TRIAGE-B4), §11.4.102, §11.4.289.
# Regression test for the postwait calibration of the signal-window rig. Root cause of B4: the rig assumed the shell
# reaps the tool with a BLOCKING wait4 (flags 0); dash 0.5.12 polls wait4(WNOHANG) after SIGCHLD, so the old awk
# picked an unrelated earlier wait, the delay was injected at the wrong place, the watcher never fired and the rig
# printed an empty RESULT after its 150 s timeout (RED observed 3/3 on this host before the fix).
# The dash log is a real capture from this host; blocking_wait is a hand-written fixture INPUT for the other shape.
here=$(cd "$(dirname "$0")" && pwd)
A="$here/fixtures/triple_harness/sigwin_calib.awk"; F="$here/fixtures/sigwin_calib"
fail=0
chk() { got=$(awk -f "$A" "$F/$1" 2>/dev/null); [ "$got" = "$2" ] && echo "ok $1 -> '$got'" || { echo "FAIL $1: got '$got' want '$2'"; fail=1; }; }
chk dash_0512_wnohang.strace "wait 9"
chk blocking_wait.strace "rt 5"
chk no_pattern.strace ""
[ "$fail" -eq 0 ] && echo "GREEN: sigwin_calib" || echo "RED: sigwin_calib"
exit "$fail"
