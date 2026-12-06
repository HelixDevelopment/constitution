#!/usr/bin/env bash
# cm_release_toggle_tracked_expiry.sh — gate CM-RELEASE-TOGGLE-TRACKED-EXPIRY
# (§11.4.230(D.2), §11.4.197, §11.4.54, §11.4.227(A) ledger row OWED-GATE-120 sibling)
#
# Purpose
#   §11.4.230(D.2) lets an unfinished surface ship LATENT behind a release toggle, and says every such
#   toggle "carries a tracked removal item and a consumer-declared expiry"; a toggle past its expiry
#   is a §11.4.261 finding, and a toggle may outlive its expiry only through a §11.4.271 waiver. The
#   registry (config/release_toggles.tsv, consumer DATA per §11.4.35) is the single place a toggle is
#   declared, so this gate reads it and FAILs on an untracked, unexpiring, stale-location or
#   expired toggle. It parses a SYNTHETIC row first, so "no toggles declared" is an instrumented
#   answer rather than a blind zero (§11.4.273, §11.4.201(6)).
#
# The condition (all must hold)
#   1 CONTROL NEEDLE — the row parser sees a synthetic well-formed row as a row, and a synthetic
#     expired row as expired. A parser that cannot see either is BLIND.
#   2 HEADER — the registry's column header line matches the declared five-column layout.
#   3 TRACKED REMOVAL — every row's removal_item is a non-empty stable id, and (when the tracker DB
#     is readable) resolves to a real item; an unreachable DB makes the leg BLIND, never a PASS.
#   4 EXPIRY — every row's expiry parses as YYYY-MM-DD and is not earlier than today; an absent,
#     unparsable or elapsed expiry is a FAIL.
#   5 LOCATION — every row's location resolves to a file in the repository (a toggle whose code is
#     gone is a stale row: remove the row in the same change that removes the switch).
#
# Usage
#   cm_release_toggle_tracked_expiry.sh [--root DIR] [--registry FILE] [--db FILE] [--quiet]
#
# Outputs
#   `CHECK <n> ok|FAIL …` lines, a `VERDICT: PASS|FAIL|BLIND` line, exit code.
#
# Side-effects
#   None: read-only (the DB is opened read-only by sqlite3's `file:…?mode=ro` URI).
#
# Dependencies
#   bash, awk, date; sqlite3 for the tracker join (absent sqlite3 ⇒ that leg is BLIND).
#   Parses clean under `bash -n`.
#
# Exit codes
#   0 PASS · 1 FAIL · 2 BLIND · 64 usage.
#
# Honest boundary (§11.4.6)
#   The gate proves the DECLARED toggles are tracked and unexpired. It does not discover an
#   undeclared switch in the tree (a scan for one is a separate, owed detector) and it does not
#   prove the latent path behind a toggle is unproven-but-safe.
#
# Classification: universal (§11.4.17) — the registry path, DB path and date basis are consumer
# DATA; the tracked-and-unexpired rule is not configurable.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
REGISTRY=""; DB=""; QUIET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --registry) REGISTRY="$2"; shift 2 ;;
    --db) DB="$2"; shift 2 ;;
    --quiet) QUIET=1; shift ;;
    -h|--help) sed -n '2,45p' "$0"; exit 0 ;;
    *) echo "usage: $(basename "$0") [--root DIR] [--registry FILE] [--db FILE] [--quiet]" >&2; exit 64 ;;
  esac
done
say() { [ "$QUIET" = 1 ] || echo "$@"; }
verdict() { echo "VERDICT: $1"; }
fail() { say "CHECK $1 FAIL $2"; verdict FAIL; exit 1; }
blind() { echo "BLIND: $1" >&2; verdict BLIND; exit 2; }
[ -n "$REGISTRY" ] || REGISTRY="$ROOT/config/release_toggles.tsv"
[ -n "$DB" ] || DB="$ROOT/docs/workable_items.db"
[ -f "$REGISTRY" ] || blind "release-toggle registry not found at $REGISTRY"
TODAY="$(date -u +%Y-%m-%d)"
TAB="$(printf '\t')"

is_date() { case "$1" in [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) return 0 ;; *) return 1 ;; esac; }

# --- CONTROL NEEDLE: the validator distinguishes a live row from an expired one ------------------
is_date "2031-01-01" || blind "control needle: a well-formed date is not recognised by the validator"
if ! { is_date "2020-01-01" && [ "2020-01-01" \< "$TODAY" ]; }; then
  blind "control needle: an elapsed date is not seen as elapsed (today=$TODAY)"
fi
[ "$(awk -F "$TAB" '{print NF; exit}' <<< "$(printf 'a\tb\tc\td\te')")" = "5" ] || blind "control needle: the 5-column row reader cannot see a 5-field row"
say "CHECK 1 ok control-needle: date validator and row reader both discriminate"

# --- HEADER -------------------------------------------------------------------------------------
hdr="$(grep -m1 '^name	location	removal_item	expiry	owner' "$REGISTRY" || true)"
[ -n "$hdr" ] || fail 2 "the registry's header line does not match the declared 5-column layout (name/location/removal_item/expiry/owner)"
say "CHECK 2 ok header: 5-column layout present"

# --- ROWS ---------------------------------------------------------------------------------------
total=0; bad=0
while IFS= read -r line; do
  case "$line" in ''|'#'*) continue ;; esac
  case "$line" in name'	'*) continue ;; esac
  total=$((total+1))
  name="$(cut -f1 <<< "$line")"; loc="$(cut -f2 <<< "$line")"
  item="$(cut -f3 <<< "$line")"; exp="$(cut -f4 <<< "$line")"
  fields="$(awk -F "$TAB" '{print NF}' <<< "$line")"
  [ "$fields" = "5" ] || { say "  row '$name' has $fields TAB-separated fields, expected 5"; bad=$((bad+1)); continue; }
  case "$name" in ''|*[!a-z0-9-]*) say "  row name '$name' is not lowercase kebab (§11.4.29)"; bad=$((bad+1)) ;; esac
  case "$item" in ''|-|none|N/A|TBD|TODO) say "  toggle '$name' declares no tracked removal item"; bad=$((bad+1)) ;; esac
  if ! is_date "$exp"; then
    say "  toggle '$name' declares no parsable expiry (got '${exp}')"; bad=$((bad+1))
  elif [ "$exp" \< "$TODAY" ] || [ "$exp" = "$TODAY" ]; then
    say "  toggle '$name' expired on $exp (today $TODAY) — §11.4.230(D.2) requires removal or a §11.4.271 waiver"
    bad=$((bad+1))
  fi
  case "$loc" in ''|-|none) say "  toggle '$name' declares no code location"; bad=$((bad+1)) ;; esac
  [ -z "$loc" ] || [ -e "$ROOT/$loc" ] || { say "  toggle '$name' location '$loc' does not resolve (a stale row: remove it with the switch)"; bad=$((bad+1)); }
  case "$item" in ''|-|none|N/A|TBD|TODO) : ;; *)
    if [ -f "$DB" ] && command -v sqlite3 >/dev/null 2>&1; then
      got="$(sqlite3 "file:$DB?mode=ro" "select atm_id from items where atm_id='$item';" 2>/dev/null)"
      if [ -z "$got" ]; then say "  toggle '$name' removal item '$item' does not exist in the tracker"; bad=$((bad+1)); fi
    else
      blind "the tracker DB is unreadable ($DB) and sqlite3 is unavailable, so a removal item cannot be resolved"
    fi ;;
  esac
done < "$REGISTRY"
[ "$bad" -eq 0 ] || fail 3 "$bad release-toggle row defect(s) above"
say "CHECK 3 ok tracked removal items resolve"
say "CHECK 4 ok expiries are present and unexpired"
say "CHECK 5 ok locations resolve — declared release toggles: $total"
verdict PASS
exit 0
