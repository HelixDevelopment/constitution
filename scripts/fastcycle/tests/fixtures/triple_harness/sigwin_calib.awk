# sigwin_calib.awk: reads a strace -e trace=rt_sigprocmask,wait4,kill log of a calibration run and prints ONE line
# naming the postwait injection point (consumed by sigwin_rig.sh):
#   "rt N"   the wait that reaps the tool is a BLOCKING wait4 (flags 0, shells that sigsuspend/block): N is the
#            1-based rt_sigprocmask that follows it
#   "wait K" the wait that reaps the tool is a WNOHANG poll after the SIGCHLD (dash 0.5.12 and later): K is the
#            1-based index among the wait4 calls of the one that returns the reaped pid
# Both only look at calls before the first kill(-pgid, SIGKILL) (the group kill that follows the reap) and use the
# LAST wait4 that returned a pid before it. Prints nothing when no such pattern exists (caller SKIPs).
/^kill\(-[0-9]+, SIGKILL\)/ && !k { k = NR }
/^rt_sigprocmask/ { c++ }
/^wait4\(/ { nw++ }
/^wait4\(-1, \[.*\], 0, NULL\) = [0-9]+$/ && !k { w = NR; cw = c; form = "rt" }
/^wait4\(-1, \[.*\], WNOHANG, NULL\) = [0-9]+$/ && !k { w = NR; kw = nw; form = "wait" }
END {
  if (!k || !w) exit
  if (form == "rt") print "rt " cw + 1
  else print "wait " kw
}
