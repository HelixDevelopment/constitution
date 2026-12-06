#!/usr/bin/env bash
set -u
jq -n "env | keys"
jq -n "\$ENV"
jq -n "env | keys" >/dev/null
