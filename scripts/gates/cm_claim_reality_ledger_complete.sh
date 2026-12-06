#!/usr/bin/env bash
# cm_claim_reality_ledger_complete.sh — gate CM-CLAIM-REALITY-LEDGER-COMPLETE
# (§11.4.266, §11.4.212, §11.4.227(A) ledger row OWED-GATE-065)
#
# Purpose
#   §11.4.266 keys a claim-vs-reality ledger on what the project ADVERTISES: a capability advertised
#   on any declared advertised surface must resolve to exactly one ledger row, that row must carry a
#   bluff type from the closed seven-member vocabulary and a severity, and it must name a challenge
#   that resolves in the repository (or the explicit `none` plus a tracked item). This gate asserts
#   that over the two artefacts that carry it: the advertised surface (the README badge row, minus
#   the static badges declared in config/static_badges.list) and docs/CLAIM_REALITY_LEDGER.md.
#
# The condition (all must hold)
#   1 CONTROL NEEDLE — the advertised surface yields at least one capability AND the ledger yields at
#     least one row. Either empty is BLIND, never PASS (§11.4.273, §11.4.201(6)).
#   2 BIJECTION — every advertised capability has exactly one ledger row, and every ledger row names
#     an advertised capability. A missing row is the exact defect §11.4.266 exists to catch; an
#     orphan row advertises nothing.
#   3 CLOSED TYPE — the bluff type is one of the seven of §11.4.266(B); an invented type is a FAIL.
#   4 SEVERITY — a non-empty severity from the closed set {critical, major, minor}.
#   5 CHALLENGE RESOLVES — the challenge column names a repository-relative path that exists, or is
#     exactly `none` with a tracked item in the last column (never a silent absence).
#
# Usage
#   cm_claim_reality_ledger_complete.sh [--root DIR] [--quiet]
#
# Inputs
#   <root>/README.md, <root>/docs/CLAIM_REALITY_LEDGER.md, <root>/config/static_badges.list (optional:
#   its `[![alt]`/`![alt]` entries are outside the claim set, exactly as docs/BADGES.md declares).
#
# Outputs
#   `CHECK <n> ok|FAIL …` lines and a `VERDICT: PASS|FAIL|BLIND` line, exit code.
#
# Side-effects
#   None: read-only.
#
# Dependencies
#   bash, grep, awk. Parses clean under `bash -n`.
#
# Exit codes
#   0 PASS · 1 FAIL · 2 BLIND · 64 usage.
#
# Honest boundary (§11.4.6)
#   This gate proves the ledger is COMPLETE and well-typed against the declared advertised surface.
#   It does not run the named challenges and it does not supply the §11.4.266(D) fresh
#   candidate-fingerprinted PASS verdict (no verdict store exists yet); a complete, typed ledger is
#   necessary, never sufficient.
#
# Classification: universal (§11.4.17) — the advertised surface, the ledger path and the challenge
# vocabulary are consumer DATA; the bijection and closed-set typing are not configurable.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
QUIET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --quiet) QUIET=1; shift ;;
    -h|--help) sed -n '2,45p' "$0"; exit 0 ;;
    *) echo "usage: $(basename "$0") [--root DIR] [--quiet]" >&2; exit 64 ;;
  esac
done
say() { [ "$QUIET" = 1 ] || echo "$@"; }
verdict() { echo "VERDICT: $1"; }
fail() { say "CHECK $1 FAIL $2"; verdict FAIL; exit 1; }
blind() { echo "BLIND: $1" >&2; verdict BLIND; exit 2; }

README="$ROOT/README.md"; LEDGER="$ROOT/docs/CLAIM_REALITY_LEDGER.md"; STATIC="$ROOT/config/static_badges.list"
[ -f "$README" ] || blind "README not found at $README"
[ -f "$LEDGER" ] || blind "claim-vs-reality ledger not found at $LEDGER"

# --- advertised set: derived badge alts on the badge row ---------------------------------------
badge_line="$(grep -m1 'shields.io/badge/' "$README" || true)"
[ -n "$badge_line" ] || blind "no badge row (shields.io/badge/) in the README"
advertised="$(printf '%s\n' "$badge_line" \
  | grep -o '!\[[^]]*\](https://img\.shields\.io/badge/[^)]*)' \
  | sed -n 's/^!\[\([^]]*\)\](.*/\1/p' | sort -u)"
if [ -f "$STATIC" ]; then
  st="$(grep -o '!\[[^]]*\]' "$STATIC" 2>/dev/null | sed 's/^!\[//; s/\]$//' | sort -u)"
  [ -n "$st" ] && advertised="$(comm -23 <(printf '%s\n' "$advertised") <(printf '%s\n' "$st"))"
fi
n_adv="$(printf '%s' "$advertised" | grep -c . || true)"
[ "${n_adv:-0}" -ge 1 ] || blind "the advertised surface yields no capability (nothing to check the ledger against)"
say "CHECK 1 ok advertised surface: $n_adv capability/ies"

# --- ledger rows --------------------------------------------------------------------------------
rows="$(awk -F'|' '
  /^\|[[:space:]]*[-:]+[[:space:]]*\|/ { next }
  /^\|/ {
    if (NF < 7) next
    c1=$2; gsub(/^[[:space:]]+|[[:space:]]+$/,"",c1)
    if (c1 == "" || c1 == "Claim (README badge)") next
    print
  }' "$LEDGER")"
n_rows="$(printf '%s' "$rows" | grep -c . || true)"
[ "${n_rows:-0}" -ge 1 ] || blind "the ledger yields no row (nothing is claimed/challenged)"
say "CHECK 1 ok ledger: $n_rows row(s)"

CLOSED_TYPES="green-but-broken coverage-theater rubber-stamp-verified stubbed-core doc-vs-code-drift config-present-but-unwired byte-identical-fork"
seen=""
bad=0
while IFS= read -r row; do
  [ -n "$row" ] || continue
  claim="$(printf '%s' "$row" | awk -F'|' '{v=$2; gsub(/^[[:space:]]+|[[:space:]]+$/,"",v); print v}')"
  typ="$(printf '%s' "$row" | awk -F'|' '{v=$4; gsub(/^[[:space:]]+|[[:space:]]+$/,"",v); print v}')"
  sev="$(printf '%s' "$row" | awk -F'|' '{v=$5; gsub(/^[[:space:]]+|[[:space:]]+$/,"",v); print v}')"
  chal="$(printf '%s' "$row" | awk -F'|' '{v=$6; gsub(/^[[:space:]]+|[[:space:]]+$/,"",v); print v}')"
  item="$(printf '%s' "$row" | awk -F'|' '{v=$7; gsub(/^[[:space:]]+|[[:space:]]+$/,"",v); print v}')"
  seen="$seen$claim"$'\n'
  case " $CLOSED_TYPES " in
    *" $typ "*) : ;;
    *) say "  row '$claim' carries bluff type '$typ' outside the §11.4.266(B) closed set"; bad=$((bad+1)) ;;
  esac
  case "$sev" in critical|major|minor) : ;; *) say "  row '$claim' carries severity '$sev' outside {critical,major,minor}"; bad=$((bad+1)) ;; esac
  if [ "$chal" = "none" ]; then
    case "$item" in ''|-) say "  row '$claim' declares challenge 'none' with no tracked item"; bad=$((bad+1)) ;; esac
  else
    case "$chal" in
      /*) say "  row '$claim' challenge '$chal' is absolute; a challenge is repository-relative"; bad=$((bad+1)) ;;
      *) [ -e "$ROOT/$chal" ] || { say "  row '$claim' challenge '$chal' does not resolve in the repository"; bad=$((bad+1)); } ;;
    esac
  fi
  if ! printf '%s\n' "$advertised" | grep -qxF "$claim"; then
    say "  ledger row '$claim' names a capability that is not advertised on the declared surface"; bad=$((bad+1))
  fi
done <<< "$rows"
[ "$bad" -eq 0 ] || fail 2 "$bad ledger row defect(s) (types/severities/challenges above)"
say "CHECK 3 ok closed types, severities and resolvable challenges"

missing=0
while IFS= read -r cap; do
  [ -n "$cap" ] || continue
  printf '%s' "$seen" | grep -qxF "$cap" || { say "  advertised capability '$cap' has NO ledger row (§11.4.266(D))"; missing=$((missing+1)); }
done <<< "$advertised"
[ "$missing" -eq 0 ] || fail 2 "$missing advertised capability/ies without a ledger row"
dups="$(printf '%s' "$seen" | grep -c . || true)"
[ "${dups:-0}" = "${n_rows:-0}" ] || fail 2 "ledger row count ($n_rows) disagrees with parsed rows ($dups)"
if printf '%s' "$seen" | grep -v '^$' | sort | uniq -d | grep -q .; then
  fail 2 "a capability carries more than one ledger row: $(printf '%s' "$seen" | grep -v '^$' | sort | uniq -d | tr '\n' ' ')"
fi
say "CHECK 2 ok bijection: every advertised capability has exactly one row, and no orphan rows"
verdict PASS
exit 0
