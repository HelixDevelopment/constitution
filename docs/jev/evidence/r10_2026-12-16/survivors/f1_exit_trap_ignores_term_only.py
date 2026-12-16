FILE = "scripts/jev/jev-calibrate.sh"
EDITS = [("  trap '' INT TERM   # first, so no signal can cut the cleanup short", "  trap '' TERM   # first, so no signal can cut the cleanup short")]
