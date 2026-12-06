#!/usr/bin/env bash
jq -r '.a' f | grep -v "env"
jq -n --arg x "env" '$x'
jq -n "$ENV"
jq -f prog.jq "env"
jq -n '.a' "env"
echo "env | keys"
