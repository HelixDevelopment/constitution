#!/bin/sh
# CON-138 reproduction probe v2: identify the SLEEP child by its own cmdline
# (not by /proc children snapshot, which can catch transient pipeline pids).
set -u
C=/home/USER/Projects/constitution
W=$(mktemp -d /tmp/con138b.XXXXXX)
OUT="$W/out.txt"
: > "$OUT"
_alive() { case "${1:-}" in ''|*[!0-9]*) return 1 ;; esac; [ "$1" -gt 1 ] && kill -0 "$1" 2>/dev/null; }
_sleep_kids() { cat /proc/"$1"/task/*/children 2>/dev/null | tr ' ' '\n' | grep -E '^[0-9]+$' | while read -r _c; do
    _cl=$(tr '\0' ' ' < /proc/"$_c"/cmdline 2>/dev/null)
    case "$_cl" in "sleep $2 "*) printf '%s\n' "$_c" ;; esac
done; }

probe() {
    _sig=$1; _rc=$2; _clear=$3; _src=$4; _label=$5
    _w="$W/${_label}"; mkdir -p "$_w/state" "$_w/sess"
    _sup="$_w/sup.sh"
    if [ "$_src" = mut ]; then
        grep -v "trap '_sup_watch_stop ${_rc}' ${_sig}" "$C/scripts/multitrack/multitrack_supervisor.sh" > "$_sup"
    else
        cp "$C/scripts/multitrack/multitrack_supervisor.sh" "$_sup"
    fi
    _removed=$(( $(wc -l < "$C/scripts/multitrack/multitrack_supervisor.sh") - $(wc -l < "$_sup") ))
    sh -n "$_sup" || { echo "$_label MUTANT_PARSE_FAIL" >> "$OUT"; return; }
    _tok="9987$$$(date +%s | tail -c 7)"
    if [ "$_clear" = 1 ]; then
        MT_RULER_STATE_DIR="$_w/state" MT_SESSIONS_DIR="$_w/sess" env --default-signal=INT,TERM,HUP \
            sh "$_sup" watch --interval "$_tok" >"$_w/log" 2>&1 &
    else
        MT_RULER_STATE_DIR="$_w/state" MT_SESSIONS_DIR="$_w/sess" \
            sh "$_sup" watch --interval "$_tok" >"$_w/log" 2>&1 &
    fi
    _pid=$!
    _i=0; _kid=""
    while [ "$_i" -lt 20 ]; do
        _kid=$(_sleep_kids "$_pid" "$_tok" | head -1)
        [ -n "$_kid" ] && break
        sleep 0.5 2>/dev/null || sleep 1
        _i=$((_i+1))
    done
    if [ -z "$_kid" ]; then printf '%s NO_SLEEP_CHILD_FOUND\n' "$_label" >> "$OUT"
        _alive "$_pid" && kill -KILL "$_pid" 2>/dev/null; return; fi
    kill "-$_sig" "$_pid" 2>/dev/null || true
    _i=0
    while [ "$_i" -lt 20 ]; do _alive "$_pid" || break; sleep 0.5 2>/dev/null || sleep 1; _i=$((_i+1)); done
    _dalive=no; _alive "$_pid" && _dalive=yes
    _kstate=gone; _alive "$_kid" && _kstate=ALIVE_ORPHAN
    _ppid=$(sed -n 's/^PPid:[[:space:]]*\([0-9]*\).*/\1/p' /proc/"$_kid"/status 2>/dev/null | head -1)
    printf '%s removed=%s daemon=%s sleep_child=%s(sleep_pid=%s ppid_now=%s)\n' \
        "$_label" "$_removed" "$_dalive" "$_kstate" "$_kid" "${_ppid:-none}" >> "$OUT"
    _alive "$_kid" && kill -KILL "$_kid" 2>/dev/null
    _alive "$_pid" && kill -KILL "$_pid" 2>/dev/null
    for _p in $(pgrep -f "^sleep $_tok$" 2>/dev/null); do _alive "$_p" && kill -KILL "$_p" 2>/dev/null; done
    for _p in $(pgrep -f "multitrack_supervisor\.sh watch --interval $_tok" 2>/dev/null); do _alive "$_p" && kill -KILL "$_p" 2>/dev/null; done
    return 0
}

for s in TERM:143:0 INT:130:1 HUP:129:0; do
    sig=${s%%:*}; rest=${s#*:}; rc=${rest%%:*}; clear=${rest##*:}
    probe "$sig" "$rc" "$clear" ctrl "CTRL_$sig"
    probe "$sig" "$rc" "$clear" mut  "MUT_$sig"
done
cat "$OUT"
echo "SCRATCH=$W"
