FILE = "scripts/jev/jev-calibrate-schedule.sh"
EDITS = [("  note_unreadable_inputs\n  if reason=", "  if reason="),
         ("  [ -z \"$stale_note\" ] || log \"run kind=stale", "  [ \"$forced\" = 1 ] || note_unreadable_inputs\n  [ -z \"$stale_note\" ] || log \"run kind=stale")]
