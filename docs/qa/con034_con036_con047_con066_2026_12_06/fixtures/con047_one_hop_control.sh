#!/usr/bin/env bash
read -r -d '' SHAWK <<'AWKEOF' || true
pv ~ /^(sudo|env|command)$/
AWKEOF
awk -f "$SHAWK" /dev/null
jq -e . "$0" >/dev/null
