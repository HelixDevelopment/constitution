#!/usr/bin/env bash
# cm_idempotency_db_level_unique_guard.sh — gate CM-IDEMPOTENCY-DB-LEVEL-UNIQUE-GUARD
# (§11.4.253 idempotency under retry; §11.4.227(A) ledger row OWED-GATE-192 family)
#
# Purpose
#   §11.4.253 is explicit that a retryable write must be deduplicated at the LOWEST layer where "same
#   end state" is durably provable — "typically DATABASE UNIQUENESS CONSTRAINT on caller-supplied
#   idempotency key, NEVER only application-layer check-then-insert (races)". A schema whose natural
#   keys are enforced only by application code accepts the second row of a retried write: the
#   double-charge / double-effect class. This gate reads the shipped DDL and PROVES the constraint is
#   the DB's, by driving a duplicate through the database itself on a private copy.
#
# The condition (all must hold)
#   1 CONTROL NEEDLE — the duplicate probe is calibrated on a synthetic pair of tables: a constrained
#     one whose duplicate insert MUST be refused, and an unconstrained one whose duplicate insert MUST
#     be accepted. A probe that cannot tell the two apart is BLIND (§11.4.201(6)).
#   2 SUBJECT — the shipped DDL exists (absent ⇒ exit 3 SKIP, latent §11.4.96; unreadable ⇒ BLIND).
#   3 EVERY TABLE DECLARES KEY UNIQUENESS — every CREATE TABLE in the DDL carries a PRIMARY KEY or a
#     UNIQUE constraint; a keyless table is exactly the shape an application-layer check-then-insert
#     ends up guarding.
#   4 THE CONSTRAINTS ARE LIVE — on a private COPY of the shipped database, a duplicate of a natural
#     key is REFUSED by SQLite itself. Constraint text alone is not evidence (§11.4.108).
#
# Usage
#   cm_idempotency_db_level_unique_guard.sh [--root DIR] [--ddl FILE] [--db FILE] [--quiet]
#
# Exit codes
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP · 64 usage.
#
# Honest boundary (§11.4.6)
#   Proves the shipped schema enforces key uniqueness at the database layer and that the constraint is
#   LIVE on the shipped database. It does NOT prove every retryable write path routes through such a
#   key (that needs the §11.4.85 chaos replay: simultaneous retries, mid-operation crash, retry after
#   apparent success), and it does not inspect an external provider's own idempotency support — an
#   operation whose effect lands outside the database is fully idempotent only if that provider honours
#   the key too (§11.4.253 limits, which must be labelled honestly).
#
# Classification: universal (§11.4.17) — the DDL path, the database path and the probe payloads are
# consumer DATA (CM_WI_DDL / CM_WI_DB); the DB-enforced-uniqueness rule is not configurable.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"

# verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ temp path for paths)
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi

# Both are ROOT-RELATIVE paths (joined as "$ROOT/$DDL"), not standalone scan roots, so they are guarded as values:
# a path-kind value would be resolved to an absolute path that the join would then mangle.
cm_gate_env_set DDL CM_WI_DDL "scripts/workable-items/schema.sql" value
cm_gate_env_set DB CM_WI_DB "docs/workable_items.db" value
QUIET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --ddl) DDL="$2"; shift 2 ;;
    --db) DB="$2"; shift 2 ;;
    --quiet) QUIET=1; shift ;;
    *) echo "usage: $0 [--root DIR] [--ddl FILE] [--db FILE] [--quiet]" >&2; exit 64 ;;
  esac
done
say(){ [ "$QUIET" -eq 1 ] || echo "$*"; }
fails=0; n=0
ck(){ n=$((n+1)); if [ "$1" = ok ]; then say "CHECK $n ok: $2"; else say "CHECK $n FAIL: $2"; fails=$((fails+1)); fi; }
command -v sqlite3 >/dev/null 2>&1 || { echo "BLIND: sqlite3 required" >&2; exit 2; }

D="$ROOT/$DDL"
[ -f "$D" ] || { say "SKIP: no shipped DDL at $DDL (§11.4.96 latent binding, never a PASS)"; exit 3; }

TMPD="$(mktemp -d "${TMPDIR:-/tmp}/cm_idem.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMPD:?}"' EXIT

# ---- C1 control needle ------------------------------------------------------------------------
sqlite3 "$TMPD/needle.db" "create table constrained (k text primary key, v text);
  create table unconstrained (k text, v text);" >/dev/null 2>&1 || { echo "BLIND: cannot build the needle database" >&2; exit 2; }
REFUSED=0; ACCEPTED=0
sqlite3 "$TMPD/needle.db" "insert into constrained values('a','1'); insert into constrained values('a','2');" >/dev/null 2>&1 || REFUSED=1
sqlite3 "$TMPD/needle.db" "insert into unconstrained values('a','1'); insert into unconstrained values('a','2');" >/dev/null 2>&1 && ACCEPTED=1
if [ "$REFUSED" -eq 1 ] && [ "$ACCEPTED" -eq 1 ]; then
  ck ok "control needle: the probe sees a DB refusal and, on an unconstrained table, an acceptance"
else
  echo "BLIND: duplicate probe cannot distinguish a constrained from an unconstrained table (refused=$REFUSED accepted=$ACCEPTED)" >&2
  exit 2
fi

# ---- C3 every CREATE TABLE declares key uniqueness --------------------------------------------
KEYLESS="$(python3 - "$D" <<'PY'
import re, sys
sql = open(sys.argv[1], encoding="utf-8").read()
# Strip line comments so a commented-out constraint cannot satisfy the check.
sql = re.sub(r"--[^\n]*", "", sql)
tables = re.findall(r"CREATE\s+TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?([A-Za-z0-9_]+)\s*\((.*?)\)\s*;", sql, re.S | re.I)
keyless = []
for name, body in tables:
    if re.search(r"PRIMARY\s+KEY|UNIQUE", body, re.I):
        continue
    keyless.append(name)
print(",".join(keyless) if keyless else "none/%d" % len(tables))
PY
)"
case "$KEYLESS" in
  none/*) ck ok "every CREATE TABLE in the shipped DDL declares PRIMARY KEY or UNIQUE (${KEYLESS#none/} tables)" ;;
  ""|BLIND*) echo "BLIND: DDL parser produced no table census" >&2; exit 2 ;;
  *) ck FAIL "table(s) with no database-level key uniqueness: $KEYLESS" ;;
esac

# ---- C4 the constraint is LIVE on a private copy of the shipped database ----------------------
LIVE_DB="$ROOT/$DB"
if [ ! -f "$LIVE_DB" ]; then
  say "SKIP: no shipped database at $DB to prove the constraint live (§11.4.108 layer ordering)"
  exit 3
fi
cp -- "$LIVE_DB" "$TMPD/live.db" || { echo "BLIND: cannot copy the shipped database" >&2; exit 2; }
# meta(key) is the schema's own natural key; a duplicate MUST be refused by SQLite.
LIVE_REFUSED=0
if sqlite3 "$TMPD/live.db" "insert into meta(key, value) select key, value from meta limit 1;" >/dev/null 2>&1; then
  LIVE_REFUSED=0
else
  LIVE_REFUSED=1
fi
if [ "$LIVE_REFUSED" -eq 1 ]; then
  ck ok "the shipped database REFUSES a duplicate natural key (constraint is live, not just declared)"
else
  ck FAIL "the shipped database ACCEPTED a duplicate key row — the uniqueness guard is not live"
fi

say "ddl=$DDL db=$DB checks=$n failures=$fails"
if [ "$fails" -eq 0 ]; then echo "VERDICT: PASS ($n checks)"; exit 0; fi
echo "VERDICT: FAIL ($fails of $n checks)"; exit 1
