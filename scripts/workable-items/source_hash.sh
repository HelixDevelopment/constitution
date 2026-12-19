#!/usr/bin/env bash
# source_hash.sh — the ONE formula of bin/.source.sha256 (review gm_s4 N2).
#
# ── Purpose ────────────────────────────────────────────────────────────────
# Prints the sha256 of the engine's build inputs: every *.go, go.mod and go.sum under this directory (tests included) AND
# cmd/workable-items/schema_embed.sql, the file db.go embeds with go:embed (an embedded file is a build input; the earlier
# formula missed it, so a schema edit left the recorded digest unchanged). Files are sorted with LC_ALL=C so the
# digest does not depend on the host's locale. bin/ is excluded.
#
# ── Usage ──────────────────────────────────────────────────────────────────
#   scripts/workable-items/source_hash.sh            print the digest
#   scripts/workable-items/source_hash.sh --check    exit 0 when bin/.source.sha256 equals it, 1 when not, 2 when unreadable
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   stdout: the digest (or `OK|STALE <digest>` with --check) · exit 0/1/2 as above
# ── Dependencies ───────────────────────────────────────────────────────────
#   bash, find, sort, sha256sum
# Classification: universal (§11.4.17).
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
cd "$here" || exit 2
digest="$(find . -type f \( -name '*.go' -o -name go.mod -o -name go.sum -o -name schema_embed.sql \) -not -path './bin/*' -print0 \
    | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1)"
[ -n "$digest" ] || exit 2
if [ "${1:-}" = "--check" ]; then
    rec="$(tr -d '[:space:]' < bin/.source.sha256 2>/dev/null)" || exit 2
    [ -n "$rec" ] || exit 2
    if [ "$rec" = "$digest" ]; then echo "OK $digest"; exit 0; fi
    echo "STALE recorded=$rec current=$digest"; exit 1
fi
printf '%s\n' "$digest"
