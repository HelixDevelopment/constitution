#!/usr/bin/env python3
"""reviewer_mutants.py <mutant name> <scripts/jev dir> -- apply ONE round-5 reviewer mutant to a COPY of the scripts.
Each target must occur exactly once (exit 1 otherwise), so a mutant is never a silent no-op."""
import sys

S, C = "jev-calibrate-schedule.sh", "jev-calibrate.sh"
LOAD = '  LOAD_V="$(loadavg_1 "$(seam JEV_LOADAVG_FILE /proc/loadavg)")"\n'
REFUSE = 'if [ -z "$MEM_V" ]; then\n    log "skip'
ECHO = '    echo "jev-calibrate-schedule: skipped (memory pressure cannot'
CPU_END = 'the cpu-busy check does not apply; the run continues"; fi\n  if [ -z "$MEM_V" ]; then _note'
MUTANTS = {
    "MA_nopsi_mem0": (S, LOAD, LOAD + '  if [ -z "$CPU_V" ] && [ -z "$MEM_V" ]; then MEM_V=0; fi\n'),
    "MA2_refuse_only_with_cpu": (S, REFUSE, 'if [ -z "$MEM_V" ] && [ -n "$CPU_V" ]; then\n    log "skip'),
    "MB_weekly_bypass": (S, REFUSE, 'if [ -z "$MEM_V" ] && [ "$kind" != weekly ]; then\n    log "skip'),
    "MD_refusal_counts_skip": (S, ECHO, '    skips_incr >/dev/null || true\n' + ECHO),
    "ME_first_note_only": (S, CPU_END, 'the cpu-busy check does not apply; the run continues"\n  elif [ -z "$MEM_V" ]; then _note'),
    "MS1_commit_last_sig_wins": (C, "trap '_jev_sig=${_jev_sig:-130}' INT; trap '_jev_sig=${_jev_sig:-143}' TERM",
                                 "trap '_jev_sig=130' INT; trap '_jev_sig=143' TERM"),
}

name, d = sys.argv[1:3]
f, old, new = MUTANTS[name]
p = d + "/" + f
s = open(p).read()
if s.count(old) != 1:
    sys.exit("MUTANT-SETUP-ERROR %s: target occurs %d times" % (name, s.count(old)))
open(p, "w").write(s.replace(old, new, 1))
