Triage B4 evidence (CON-PENDING-TRIAGE-B4), 2026-12-23, host dash 0.5.12, no zsh, unshare -Urpf unusable.
RED before fix:
 - sigwin_rig.sh postwait: 3/3 runs timeout 150 s, empty RESULT (old calibration awk picked rt_sigprocmask #9 / a wrong wait4;
   dash 0.5.12 reaps with wait4(WNOHANG) after SIGCHLD, not a blocking wait4).
 - fc_timer_selftest_mutations control under `setsid nohup sh -c 'trap - HUP; ...'`: ft_control_under_nohup_RED.txt
   (5 FAIL: SIGHUP/SIGINT ignored on entry; `trap - HUP` cannot un-ignore a signal ignored at shell entry, POSIX).
 - test_triple_harness_red under setsid (no tty): `set -m` fails, INT case hangs for the tool timeout.
GREEN after fix: triple_harness_green.txt (150 s), foundational_mutations_green.txt (15/15, 154 s),
 ft_mutations_full.txt (all 46 mutants killed, 2092 s), test_sigwin_calib.sh GREEN.
