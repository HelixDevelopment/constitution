#!/bin/bash
# hermetic_sandbox.sh — run a command (the live-harness suites or the mutation runner) in a sandbox where no real
# live-window state, agent home, credential or network can be reached (review round 3, finding P3).
#
# PURPOSE  A mutant that disables a live-mode refusal turns a hermetic test into a LIVE run of the code under test.
#          Round 3 showed the consequence: such runs wrote LIVE-labelled records into the real evidence base and
#          anchored the real window. This wrapper makes that impossible by construction, whatever the code does:
#            * no network (bwrap --unshare-net);
#            * tmpfs over the REAL evidence base (read from scripts/testing/live_window.json) and over the REAL
#              anchor registry directory (<passwd home>/.local/state/helix-live-harness);
#            * tmpfs over every agent home and credential directory that exists; /dev/null over credential files;
#            * a canary (exit 96, logs to --hits) bound over curl, wget, nc, ssh and every node/claude binary found;
#            * env -i: only PATH=/usr/bin:/bin, LANG and TMPDIR reach the command.
#          Before running the command it SELF-CHECKS inside the sandbox that the evidence base and the anchor
#          directory are tmpfs and that curl answers as the canary; any failed check refuses (exit 70).
# USAGE    hermetic_sandbox.sh --tmpdir DIR --hits FILE -- COMMAND [ARGS...]
# INPUTS   scripts/testing/live_window.json (evidence_base only); the passwd home of the real uid (never $HOME).
# OUTPUTS  none of its own; the canary appends one line per hit to FILE.
# EXIT     the command's exit code; 64 usage; 70 refused (a mask is missing or the self-check failed).
# SAFETY   It creates no directory outside DIR: a mask target that does not exist is refused, never created.
set -eu
die() { printf 'hermetic_sandbox: %s\n' "$1" >&2; exit "${2:-70}"; }
TMPD="" HITS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --tmpdir) TMPD="${2:?}"; shift 2 ;;
    --hits) HITS="${2:?}"; shift 2 ;;
    --) shift; break ;;
    *) die "usage: $0 --tmpdir DIR --hits FILE -- COMMAND [ARGS...]" 64 ;;
  esac
done
[ -n "$TMPD" ] && [ -n "$HITS" ] && [ $# -gt 0 ] || die "usage: $0 --tmpdir DIR --hits FILE -- COMMAND [ARGS...]" 64
command -v bwrap >/dev/null 2>&1 || die "bwrap is not installed: refusing to run without a sandbox"
REPO=$(cd "$(dirname "$0")/../../.." && pwd)
PWH=$(getent passwd "$(id -u)" | cut -d: -f6)
[ -n "$PWH" ] && [ -d "$PWH" ] || die "passwd home of uid $(id -u) not found"
EB=$(/usr/bin/python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["evidence_base"])' \
     "$REPO/scripts/testing/live_window.json")
AD="$PWH/.local/state/helix-live-harness"
for d in "$EB" "$AD"; do
  [ -d "$d" ] || die "mask target $d does not exist: refusing (a tmpfs over it would create it on the real disk)"
done
mkdir -p "$TMPD"
HITS_DIR=$(dirname "$HITS"); mkdir -p "$HITS_DIR"; : >> "$HITS"
mkcanary() {  # $1 = canary script, $2 = the file it appends its hits to
  printf '#!/bin/sh\nprintf "REALBIN-HIT %%s %%s\\n" "$0" "$*" >> %s\nexit 96\n' "'$2'" > "$1"
  chmod 755 "$1"
}
CAN="$TMPD/.sandbox_canary.sh"; mkcanary "$CAN" "$HITS"
SELF="$TMPD/.sandbox_selfcheck.$$"; mkcanary "$SELF.sh" "$SELF.hits"  # the self-check never touches HITS
ARGS=(--dev-bind / / --unshare-net --die-with-parent --tmpfs "$EB" --tmpfs "$AD" --bind "$HITS_DIR" "$HITS_DIR")
for d in .pi .kimi-code .config/opencode .opencode .local/share/opencode .local/share/claude .local/share/pi-node \
         .claude .claude-shared .ssh .nvm .aws .gnupg .config/gh; do
  [ -d "$PWH/$d" ] && ARGS+=(--tmpfs "$PWH/$d")
done
for d in "$PWH"/.claude-* "$PWH"/.claude[0-9]*; do
  [ -d "$d" ] && ARGS+=(--tmpfs "$d")
done
for f in "$PWH/.claude.json" "$PWH/api_keys.sh" "$PWH/.netrc" "$PWH/.curlrc"; do
  [ -f "$f" ] && ARGS+=(--ro-bind /dev/null "$f")
done
REAL_BINS=()
for b in /usr/bin/curl /usr/bin/wget /usr/bin/nc /usr/bin/nc.openbsd /usr/bin/ncat /usr/bin/ssh /usr/bin/node \
         /usr/local/bin/node /usr/local/bin/claude; do
  [ -e "$b" ] && REAL_BINS+=("$(readlink -f "$b")")
done
canaries() { for r in "${REAL_BINS[@]}"; do printf '%s\0%s\0%s\0' --ro-bind "$1" "$r"; done; }
mapfile -d '' CAN_ARGS < <(canaries "$CAN")
mapfile -d '' SELF_ARGS < <(canaries "$SELF.sh")
CHECK='set -e
[ "$(stat -f -c %T "$1")" = tmpfs ] || { echo "evidence base $1 is not masked" >&2; exit 70; }
[ "$(stat -f -c %T "$2")" = tmpfs ] || { echo "anchor dir $2 is not masked" >&2; exit 70; }
if /usr/bin/curl -q --version >/dev/null 2>&1; then echo "curl is not the canary" >&2; exit 70; fi
rc=0; /usr/bin/curl -q --version >/dev/null 2>&1 || rc=$?
[ "$rc" = 96 ] || { echo "curl canary answered rc=$rc, not 96" >&2; exit 70; }'
bwrap "${ARGS[@]}" "${SELF_ARGS[@]}" env -i PATH=/usr/bin:/bin LANG=C.UTF-8 /bin/sh -c "$CHECK" sh "$EB" "$AD" \
  || die "sandbox self-check failed: refusing to run the command"
rm -f -- "${SELF:?}.sh" "${SELF:?}.hits"
exec bwrap "${ARGS[@]}" "${CAN_ARGS[@]}" env -i PATH=/usr/bin:/bin LANG=C.UTF-8 TMPDIR="$TMPD" "$@"
