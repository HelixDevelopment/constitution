#!/usr/bin/env bash
J=jq
# (3) per-line interpreter detection: the jq call through a variable shares the line with grep
grep -q x f && "$J" -n 'env | keys'
# (3b) awk program then a jq-through-variable call on the same line
awk -f /dev/null in; "$J" -n '$ENV'
# (4) literal-path alias variants
JQ=/usr/bin/jq
"$JQ" -n 'env | keys'
readonly JQ2=/usr/local/bin/jq
"$JQ2" -n 'env | keys'
