#!/usr/bin/env bash
# source_hash.sh — the ONE formula of bin/.source.sha256 (review gm_s4 N2).
#
# ── Purpose ────────────────────────────────────────────────────────────────
# Prints the sha256 of the engine's build inputs: every *.go, go.mod and go.sum under this directory (tests included) AND
# every file a `//go:embed` directive of those Go files names (patterns and directories expanded relative to the Go file's
# directory). The embed inputs are DERIVED from the directives, never listed by hand, so a new embedded file is hashed the day
# it is embedded (review gm_s5 N2-R: history_effects.json, the second embed, was missing from a hand-written list; the review
# before it had found schema_embed.sql missing). A directive that cannot be resolved (a pattern matching nothing, a quoted
# pattern) and an input that cannot be read are exit 2, never a digest over part of the input (review gm_s5 SH-UNREAD).
# Files are sorted with LC_ALL=C so the digest does not depend on the host's locale. bin/ is excluded.
#
# ── Usage ──────────────────────────────────────────────────────────────────
#   scripts/workable-items/source_hash.sh            print the digest
#   scripts/workable-items/source_hash.sh --check    exit 0 when bin/.source.sha256 equals it, 1 when not, 2 when unreadable
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   stdout: the digest (or `OK|STALE <digest>` with --check) · exit 0/1/2 as above
# ── Dependencies ───────────────────────────────────────────────────────────
#   bash, find, sort, sha256sum, grep
#   2 also when a //go:embed directive cannot be resolved (matches nothing, or quotes its pattern).
# Classification: universal (§11.4.17).
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
cd "$here" || exit 2
tmp="$(mktemp -d)" || { echo "source_hash: no scratch directory" >&2; exit 2; }
trap 'rm -rf -- "${tmp:?}"' EXIT
refuse() { echo "source_hash: $1" >&2; exit 2; }

# 1. the Go sources and module files
find . -type f \( -name '*.go' -o -name go.mod -o -name go.sum \) -not -path './bin/*' -print0 > "$tmp/go.list" || refuse "find failed"
# 2. the files their //go:embed directives name (derived)
: > "$tmp/embed.list"
while IFS= read -r -d '' gf; do
    gd="$(dirname -- "$gf")"
    while IFS= read -r line; do
        args="${line#//go:embed}"
        case "$args" in *\"*|*\`*) refuse "a quoted //go:embed pattern in $gf is not supported by this tool (refusing rather than hashing part of the input)" ;; esac
        for pat in $args; do
            pat="${pat#all:}"
            matches="$(cd "$gd" && compgen -G "$pat")" || refuse "the //go:embed pattern '$pat' in $gf matches nothing"
            while IFS= read -r m; do
                if [ -d "$gd/$m" ]; then find "$gd/$m" -type f -print0 >> "$tmp/embed.list" || refuse "find failed under $gd/$m"
                else printf '%s\0' "$gd/$m" >> "$tmp/embed.list"; fi
            done <<< "$matches"
        done
    done < <(grep -a '^//go:embed[[:space:]]' -- "$gf")
done < "$tmp/go.list"
cat "$tmp/go.list" "$tmp/embed.list" | LC_ALL=C sort -zu > "$tmp/all.list" || refuse "sort failed"
[ -s "$tmp/all.list" ] || refuse "no input file found"
# 3. every input is read; one that cannot be is a refusal, not a partial digest
xargs -0 sha256sum < "$tmp/all.list" > "$tmp/sums" 2> "$tmp/err" || { cat "$tmp/err" >&2; refuse "an input file could not be read"; }
digest="$(sha256sum < "$tmp/sums" | cut -d' ' -f1)"
[ -n "$digest" ] || exit 2
if [ "${1:-}" = "--check" ]; then
    rec="$(tr -d '[:space:]' < bin/.source.sha256 2>/dev/null)" || exit 2
    [ -n "$rec" ] || exit 2
    if [ "$rec" = "$digest" ]; then echo "OK $digest"; exit 0; fi
    echo "STALE recorded=$rec current=$digest"; exit 1
fi
printf '%s\n' "$digest"
