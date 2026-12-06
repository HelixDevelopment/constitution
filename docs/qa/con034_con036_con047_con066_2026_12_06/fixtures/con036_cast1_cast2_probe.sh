#!/usr/bin/env bash
# shape 1: jq program produced by sed and run later
P=$(printf 'env | keys\n' | sed 's/keys/keys/')
jq -n -f <(printf '%s\n' "$P") >/dev/null
# shape 2: bash -c whose inner script has a single quote inside a double-quoted string
bash -c "echo 'x $AMBIENT_SQ_IN_DQ' ; echo done"
# shape 2b: single-quoted child program containing a double-quoted string
bash -c 'echo "v=$AMBIENT_CHILD_DQ"'
# shape 3: per-line interpreter detection: awk program then a command var
awk -f "$F" in; "$cmd" "$F"
# shape 4: literal-path alias
J=/usr/bin/jq
"$J" -n '$ENV' >/dev/null
