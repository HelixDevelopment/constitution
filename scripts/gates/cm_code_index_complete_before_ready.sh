#!/usr/bin/env bash
# cm_code_index_complete_before_ready.sh — gate CM-CODE-INDEX-COMPLETE-BEFORE-READY (§11.4.275(C))
#
# ── Purpose ─────────────────────────────────────────────────────────────
# Assert that a code index is COMPLETE before it is called ready. §11.4.275(C): "An index is called
# ready only when its PENDING work is zero (unresolved-reference backlog, files still to parse,
# embedding queue), its state reports complete, its file count is within the consumer tolerance of
# the accepted expected count, and its required schema indexes exist. Calling a partial index ready
# is a §11.4 PASS-bluff."
#
# Why a gate (§11.4.275(C), §11.4.196(F)): "configured is not indexed". A half-built index answers
# every query — with fewer or wrong results — and nothing errors. The failure is a silent partial:
# the only signal is the index's own internal accounting, which is exactly what this gate reads.
#
# ── Design: delegate, never re-implement (§11.4.74 / §11.4.224(A)) ──────
# The completeness contract (state / files / pending / count-vs-expected) is ALREADY implemented by
# the sanctioned helper `codegraph_safe_helper.py verify`, which is the same code path the writer
# uses to accept its own runs. This gate INVOKES that path rather than re-deriving its arithmetic,
# so the gate and the writer can never drift apart. The gate adds the ONE condition the helper does
# not check — §11.4.275(C)'s "required schema indexes exist" — which it reads directly from the
# index's own schema, and it refuses to report a verdict from an instrument that produced no
# evaluation at all.
#
# ── What it asserts ─────────────────────────────────────────────────────
#   C1 DELEGATED   — `codegraph_safe_helper.py verify <root> [--expected N --tolerance-pct P]`
#                    exits 0. Every failing `VERIFY <name> FAIL ...` line is quoted verbatim, so a
#                    FAIL is diagnosable without re-running anything (§11.4.201(5)).
#   C2 SCHEMA      — the required indexes exist: `idx_unresolved_status` on
#                    `unresolved_refs(status)` (the pending-probe's own indexed path — without it,
#                    "pending is small" cannot be proven at bounded cost) and the primary key of
#                    `files`. Read from `sqlite_master`, read-only.
#   C3 EVALUATED   — the helper's output must contain at least one `VERIFY ... PASS` line. An empty
#                    or silent helper run is BLIND, never a pass.
#   C4 NEEDLE      — the same read-only instrument that answered C2 must FIND a known-present table
#                    (`files`) and must NOT find a fabricated table name; either failing is BLIND
#                    (§11.4.201(6)-(7)(b), §11.4.273). A zero result is never evidence on its own.
#
# ── Usage ─────────────────────────────────────────────────────────────
#   cm_code_index_complete_before_ready.sh [--root DIR] [--helper FILE]
#                                          [--expected N] [--tolerance-pct P] [--json]
#     --root DIR        project root holding .codegraph/codegraph.db (default: this repo's root)
#     --helper FILE     sanctioned helper (default: <this repo>/scripts/codegraph/codegraph_safe_helper.py)
#     --expected N      accepted expected file count; enables the count-within-tolerance assertion
#     --tolerance-pct P tolerance for --expected, in percent (default 0)
#     --json            machine-readable summary on stdout after the human lines
#
# ── Exit codes ────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND / config error (unreadable or corrupt index, helper unusable, no
#   evaluation produced) · 3 SKIP (no index in scope — not a PASS)
#
# ── Side effects ──────────────────────────────────────────────────────────
#   None: read-only. The index is opened with `mode=ro`; nothing is written, no server started.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, python3 (stdlib: sqlite3), the sanctioned helper.
#
# ── Inputs / Outputs / Cross-references ───────────────────────────────────
#   Inputs : <root>/.codegraph/codegraph.db, the helper, optional expected-count DATA.
#   Outputs: `CODE_INDEX <check> PASS|FAIL|SKIP|BLIND <detail>` lines, a final `VERDICT:` line, and
#            the helper's own `VERIFY ...` lines passed through verbatim.
#   Cross-refs: scripts/codegraph/codegraph_safe_helper.py (the delegated contract, sub-command
#               `verify`), scripts/codegraph/codegraph_safe.sh (the only sanctioned writer, which
#               gates its own runs on the same contract), scripts/gates/cm_codegraph_bulk_by_backlog.sh
#               (sibling: the pending probe that depends on `idx_unresolved_status`),
#               docs/scripts/cm_code_index_complete_before_ready.md,
#               constitution §11.4.74 / §11.4.196(F) / §11.4.201 / §11.4.224 / §11.4.273 / §11.4.275(C).
# Classification: universal (§11.4.17). Paired §1.1 mutation: cm_code_index_complete_before_ready_mutation_test.sh.
set -uo pipefail
GATE="CM-CODE-INDEX-COMPLETE-BEFORE-READY"
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
repo_root="$(cd "$here/../.." && pwd)"

ROOT=""; HELPER=""; EXPECTED=""; TOL="0"; JSON=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root)          [ $# -ge 2 ] || { echo "$GATE: --root needs a value" >&2; exit 2; }; ROOT="$2"; shift 2 ;;
    --root=*)        ROOT="${1#--root=}"; shift ;;
    --helper)        [ $# -ge 2 ] || { echo "$GATE: --helper needs a value" >&2; exit 2; }; HELPER="$2"; shift 2 ;;
    --helper=*)      HELPER="${1#--helper=}"; shift ;;
    --expected)      [ $# -ge 2 ] || { echo "$GATE: --expected needs a value" >&2; exit 2; }; EXPECTED="$2"; shift 2 ;;
    --expected=*)    EXPECTED="${1#--expected=}"; shift ;;
    --tolerance-pct) [ $# -ge 2 ] || { echo "$GATE: --tolerance-pct needs a value" >&2; exit 2; }; TOL="$2"; shift 2 ;;
    --tolerance-pct=*) TOL="${1#--tolerance-pct=}"; shift ;;
    --json)          JSON=1; shift ;;
    -h|--help)       awk 'NR>1 && /^#/ {print; next} NR>1 {exit}' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "$GATE: unknown argument $1" >&2; exit 2 ;;
  esac
done
[ -n "$ROOT" ] || ROOT="$repo_root"
[ -d "$ROOT" ] || { echo "$GATE: BLIND — root does not exist: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
[ -n "$HELPER" ] || HELPER="$repo_root/scripts/codegraph/codegraph_safe_helper.py"
case "$EXPECTED" in ''|*[!0-9]*) [ -z "$EXPECTED" ] || { echo "$GATE: --expected must be a non-negative integer" >&2; exit 2; } ;; esac
python3 - "$TOL" <<'PY' || exit 2
import sys
try:
    v = float(sys.argv[1])
except ValueError:
    print("CM-CODE-INDEX-COMPLETE-BEFORE-READY: --tolerance-pct must be a number", file=sys.stderr); raise SystemExit(2)
raise SystemExit(0 if v >= 0 else 2)
PY
command -v python3 >/dev/null 2>&1 || { echo "$GATE: BLIND — python3 not found" >&2; exit 2; }

DB="$ROOT/.codegraph/codegraph.db"
if [ ! -f "$DB" ]; then
  echo "CODE_INDEX present SKIP no index database at $DB — there is no index in scope to call ready (latent, §11.4.96); absence is not evidence the index was complete"
  echo "VERDICT: SKIP $GATE — no code index in scope"
  [ "$JSON" -eq 1 ] && printf '{"gate":"%s","verdict":"SKIP","reason":"no_index_database","db":"%s"}\n' "$GATE" "$DB"
  exit 3
fi
[ -f "$HELPER" ] || { echo "$GATE: BLIND — sanctioned helper not found at $HELPER; the completeness contract cannot be evaluated without it (refusing to re-implement it here)" >&2; exit 2; }

fail=0

# ---- C4 NEEDLE first: prove the read-only instrument can see this index --------------------
needle_out="$(CM_GATE_DB="$DB" python3 - <<'PY'
import os, sqlite3, sys
db = os.environ["CM_GATE_DB"]
pos, neg = "files", "__control_table_absent_zzq__"
try:
    c = sqlite3.connect("file:%s?mode=ro" % db, uri=True, timeout=5)
    c.execute("pragma busy_timeout=5000")
    names = {r[0] for r in c.execute("select name from sqlite_master")}
    c.close()
except sqlite3.Error as e:
    print("BLIND unreadable-index %s: %s" % (type(e).__name__, e)); raise SystemExit(0)
if not names:
    print("BLIND empty-schema sqlite_master returned 0 rows — a zero here proves nothing"); raise SystemExit(0)
if pos not in names:
    print("BLIND positive-needle-missed table '%s' not found among %d schema objects" % (pos, len(names))); raise SystemExit(0)
if neg in names:
    print("BLIND negative-needle-matched fabricated table '%s' WAS found" % neg); raise SystemExit(0)
print("PASS %d schema objects; positive needle '%s' found, negative needle absent" % (len(names), pos))
PY
)"
case "$needle_out" in
  PASS*) echo "CODE_INDEX needle PASS ${needle_out#PASS }" ;;
  *)     echo "$GATE: BLIND — the read-only instrument cannot see this index reliably: ${needle_out#BLIND }"
         echo "VERDICT: BLIND $GATE — index not reliably readable"
         [ "$JSON" -eq 1 ] && printf '{"gate":"%s","verdict":"BLIND","reason":"instrument_blind"}\n' "$GATE"
         exit 2 ;;
esac

# ---- C1 DELEGATED completeness contract (real invocation path) -----------------------------
verify_args=("$ROOT")
[ -n "$EXPECTED" ] && verify_args+=(--expected "$EXPECTED" --tolerance-pct "$TOL")
vout="$(python3 "$HELPER" verify "${verify_args[@]}" 2>&1)"; vrc=$?
printf '%s\n' "$vout" | grep -E '^VERIFY ' | sed 's/^/    /'
if [ "$vrc" -eq 0 ]; then
  echo "CODE_INDEX delegated PASS the sanctioned completeness contract accepted this index"
else
  fail=1
  echo "CODE_INDEX delegated FAIL the sanctioned completeness contract rejected this index (exit $vrc) — failing conditions above; this index is NOT ready (§11.4.275(C))"
fi

# ---- C3 EVALUATED: a silent run is never a pass -------------------------------------------
if printf '%s\n' "$vout" | grep -qE '^VERIFY [a-z_]+ PASS '; then
  echo "CODE_INDEX evaluated PASS the contract produced $(printf '%s\n' "$vout" | grep -cE '^VERIFY ') evaluated conditions"
else
  echo "$GATE: BLIND — the contract produced no '\''VERIFY ... PASS'\'' line, so it evaluated nothing; a silent instrument is not a clean index (§11.4.201(6))"
  echo "VERDICT: BLIND $GATE — contract evaluated nothing"
  exit 2
fi

# ---- C2 SCHEMA: the required indexes exist (§11.4.275(C), final clause) --------------------
schema_out="$(CM_GATE_DB="$DB" python3 - <<'PY'
import os, sqlite3
db = os.environ["CM_GATE_DB"]
c = sqlite3.connect("file:%s?mode=ro" % db, uri=True, timeout=5)
c.execute("pragma busy_timeout=5000")
rows = list(c.execute("select name, tbl_name, sql from sqlite_master where type='index'"))
c.close()
have = {r[0]: r for r in rows}
if "idx_unresolved_status" in have:
    print("SCHEMA idx_unresolved_status PASS on %s" % have["idx_unresolved_status"][1])
else:
    print("SCHEMA idx_unresolved_status FAIL missing — the bounded pending-backlog probe requires "
          "`index by idx_unresolved_status`; without it 'pending is small' cannot be proven at bounded cost")
# files primary key: sqlite autoindex (sqlite_autoindex_*) is not used for INTEGER PRIMARY KEY,
# so accept either an explicit unique/primary index on files or an INTEGER PRIMARY KEY column.
c = sqlite3.connect("file:%s?mode=ro" % db, uri=True, timeout=5)
cols = list(c.execute("pragma table_info(files)"))
c.close()
if not cols:
    print("SCHEMA files_pk FAIL the `files` table does not exist — the index has no file accounting at all")
else:
    has_pk = any((r[5] or 0) > 0 for r in cols)
    explicit = any(r[1] == "files" for r in rows)
    if has_pk or explicit:
        print("SCHEMA files_pk PASS primary/unique key present on files")
    else:
        print("SCHEMA files_pk FAIL `files` has neither a primary-key column nor an explicit index — a file count cannot be proven unique/accounted")
PY
)"
printf '%s\n' "$schema_out" | sed 's/^/    /'
if printf '%s\n' "$schema_out" | grep -qE '^SCHEMA .* FAIL '; then
  fail=1
  echo "CODE_INDEX schema FAIL a required schema index is missing (§11.4.275(C) requires 'required schema indexes exist')"
else
  echo "CODE_INDEX schema PASS every required schema index exists"
fi

if [ "$fail" -ne 0 ]; then
  echo "VERDICT: FAIL $GATE — this index is not complete and must not be called ready"
  [ "$JSON" -eq 1 ] && printf '{"gate":"%s","verdict":"FAIL","db":"%s"}\n' "$GATE" "$DB"
  exit 1
fi
echo "VERDICT: PASS $GATE — pending is zero, state is complete, counts agree, required indexes exist"
[ "$JSON" -eq 1 ] && printf '{"gate":"%s","verdict":"PASS","db":"%s"}\n' "$GATE" "$DB"
exit 0
