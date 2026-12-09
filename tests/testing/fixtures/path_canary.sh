#!/bin/sh
# PATH-jail canary for the hermetic live-harness tests (F14). Installed in the test PATH under the names of every
# real agent CLI and of curl. If ANY code path of the harness or the matrix ever executes a real binary by name
# instead of the fixture it was given, it reaches this script instead: it records the call and fails loudly.
# It never contacts the network and never runs anything else.
printf '%s %s\n' "$(basename "$0")" "$*" >> "${LIVE_CANARY_FILE:?LIVE_CANARY_FILE not set}"
exit 97
