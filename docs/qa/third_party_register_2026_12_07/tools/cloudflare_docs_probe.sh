#!/usr/bin/env bash
# cloudflare_docs_probe.sh — live probe behind TP-06 (opencode MCP entry `cloudflare-docs` fails with 410).
#
# Purpose
#   Prints the HTTP status of the configured URL (/sse), of the current MCP path (/mcp) and of a
#   fabricated path (negative control) on docs.mcp.cloudflare.com, as recorded in cloudflare_docs_probe.txt.
#   Read-only: three GET requests, no credentials.
# Usage
#   cloudflare_docs_probe.sh
# Outputs
#   a UTC timestamp, then "<url> <http_code>" per URL on stdout
# Dependencies
#   curl
set -u
date -u +%Y-%m-%dT%H:%M:%SZ
for u in https://docs.mcp.cloudflare.com/sse https://docs.mcp.cloudflare.com/mcp https://docs.mcp.cloudflare.com/zz-fabricated-needle-q9; do
  printf '%s ' "$u"
  curl -sS -m 20 -o /dev/null -w '%{http_code}\n' -H 'Accept: text/event-stream' "$u" 2>&1
done
