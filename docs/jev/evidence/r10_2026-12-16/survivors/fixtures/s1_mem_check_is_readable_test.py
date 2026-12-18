FILE = "scripts/jev/jev-calibrate-schedule.sh"
EDITS = [("[ -n \"$(psi_avg10 \"$f\")\" ] || _note_unreadable psi-unreadable \"memory", "[ -r \"$f\" ] || _note_unreadable psi-unreadable \"memory")]
