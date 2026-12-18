FILE = "scripts/jev/jev-calibrate-schedule.sh"
EDITS = [("[ -n \"$(awk '{print $1}' \"$f\" 2>/dev/null || true)\" ] || _note_unreadable loadavg-unreadable", "[ -r \"$f\" ] || _note_unreadable loadavg-unreadable")]
