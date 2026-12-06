#!/usr/bin/env bash
jq -n 'env | keys'
jq -n '$ENV'
