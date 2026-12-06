#!/usr/bin/env bash
echo "touch M" >> /dev/stdin
echo "touch M" >> "$0"
echo 'os.system("rm -rf /")' >> "$0"
jq -n 'env | keys'
