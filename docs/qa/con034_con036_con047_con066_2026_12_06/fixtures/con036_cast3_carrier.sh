#!/usr/bin/env bash
sed -n 's/^(env|x)$/y/p' f | grep -E 'env|x'
jq --version
awk -v re='^(sudo|env|time)$' '$1 ~ re' f
echo "env | keys"
printf '%s\n' 'env | keys'
