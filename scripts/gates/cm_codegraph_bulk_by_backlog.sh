#!/usr/bin/env bash
# cm_codegraph_bulk_by_backlog.sh — gate CM-CODEGRAPH-BULK-BY-BACKLOG (§11.4.275(G), §11.4.80(5))
#
# ── Purpose ─────────────────────────────────────────────────────────────
# Assert that the CodeGraph launcher classifies a `sync` as BULK by its PENDING BACKLOG — never by a
# stored-row count — and that it takes the conservative supervised path when the backlog cannot be
# proven small.
#
# Why a gate (§11.4.275 forensic FACT 5, §11.4.80(5)): the recorded incident was a launcher that
# classified `sync` by ROWS ALREADY STORED instead of by pending backlog, and therefore ran a bulk
# job of tens of millions of references on the stock runner, foreground and unsupervised. The trap is
# asymmetric and silent: a database that is already large looks "done" by stored rows while a huge
# unresolved-reference backlog is still owed, so the wrong classification picks the unsafe path
# precisely when the bulk window is most dangerous (the FK-cascade full-scan hazard).
#
# ── What it asserts, and the evidence class of each part (§11.4.226) ─────
# B1–B3 are RUNTIME-class: they EXECUTE the launcher's own decision point
# (`codegraph_safe_helper.py pending`, the same sub-command the launcher calls) against fixture
# databases and read its exit code. B4 is SOURCE-class: a static guard on the launcher's wiring,
# because the launcher's own classification cannot be driven end-to-end without a real CodeGraph
# distribution and a multi-hour index run. The verdict composes both and says which is which.
#
#   B1 PENDING_BASED — a fixture with MANY stored rows (files/nodes) and ZERO pending refs classifies
#                      as BELOW threshold. This is the decisive direction: it proves stored volume
#                      does not drive the decision.
#   B2 THRESHOLD     — the threshold is INCLUSIVE at the pending count: pending == N is AT_OR_ABOVE
#                      (supervised path), pending == N-1 is BELOW. An off-by-one here silently
#                      routes a full backlog down the stock path.
#   B3 UNKNOWN_SAFE  — with the required schema index absent the probe returns UNKNOWN (3), never a
#                      small-backlog verdict, and the launcher maps every non-{BELOW} outcome to the
#                      supervised path (UNKNOWN is never read as "small").
#   B4 WIRING        — the launcher's sync-classification region consults the pending probe with the
#                      declared threshold and derives its branches from the probe's exit code; it
#                      must not carry a stored-row/files-count term as the discriminator.
#
# ── Control needles (§11.4.201(7)(b), §11.4.273) ────────────────────────
#   The runtime probe is needled: a fixture that must be BELOW (positive control) has to come back
#   rc 0 before its neighbours' results mean anything, and a fabricated counting mode must not
#   appear in the probe's output. A probe that cannot see returns BLIND, never a clean verdict.
#
# ── Usage ─────────────────────────────────────────────────────────────
#   cm_codegraph_bulk_by_backlog.sh [--root DIR] [--launcher FILE] [--helper FILE]
#                                   [--threshold N] [--json]
#     --root DIR        project whose launcher wiring is asserted (default: this repo's root)
#     --launcher FILE   the launcher (default: <root>/scripts/codegraph/codegraph_safe.sh)
#     --helper FILE     the sanctioned helper (default: <root>/scripts/codegraph/codegraph_safe_helper.py)
#     --threshold N     threshold used for the boundary fixtures (default 150000, the launcher's own)
#     --json            machine-readable summary on stdout after the human lines
#
# ── Exit codes ────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND / config error · 3 SKIP (no CodeGraph launcher in scope — not a PASS)
#
# ── Side effects ──────────────────────────────────────────────────────────
#   None on the project: fixture databases are created in a mktemp -d removed on exit. The real
#   index is never opened. The launcher is READ, never executed (running it needs the real dist).
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, python3 (stdlib: sqlite3).
#
# ── Inputs / Outputs / Cross-references ───────────────────────────────────
#   Inputs : the launcher source, the helper, the declared threshold.
#   Outputs: `BULK_CLASS <check> PASS|FAIL|SKIP <detail>` lines and a final `VERDICT:` line.
#   Cross-refs: scripts/codegraph/codegraph_safe.sh (the only sanctioned writer, whose classification
#               this gate guards), scripts/codegraph/codegraph_safe_helper.py (`pending` sub-command —
#               the decision point executed here), scripts/gates/cm_code_index_complete_before_ready.sh
#               (sibling: the same `idx_unresolved_status` index is a completeness requirement),
#               docs/scripts/cm_codegraph_bulk_by_backlog.md,
#               constitution §11.4.80(5) / §11.4.201 / §11.4.226 / §11.4.273 / §11.4.275(G).
# Classification: universal (§11.4.17). Paired §1.1 mutation: cm_codegraph_bulk_by_backlog_mutation_test.sh.
set -uo pipefail
GATE="CM-CODEGRAPH-BULK-BY-BACKLOG"
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
repo_root="$(cd "$here/../.." && pwd)"

ROOT=""; LAUNCHER=""; HELPER=""; THRESH="150000"; JSON=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root)      [ $# -ge 2 ] || { echo "$GATE: --root needs a value" >&2; exit 2; }; ROOT="$2"; shift 2 ;;
    --root=*)    ROOT="${1#--root=}"; shift ;;
    --launcher)  [ $# -ge 2 ] || { echo "$GATE: --launcher needs a value" >&2; exit 2; }; LAUNCHER="$2"; shift 2 ;;
    --launcher=*) LAUNCHER="${1#--launcher=}"; shift ;;
    --helper)    [ $# -ge 2 ] || { echo "$GATE: --helper needs a value" >&2; exit 2; }; HELPER="$2"; shift 2 ;;
    --helper=*)  HELPER="${1#--helper=}"; shift ;;
    --threshold) [ $# -ge 2 ] || { echo "$GATE: --threshold needs a value" >&2; exit 2; }; THRESH="$2"; shift 2 ;;
    --threshold=*) THRESH="${1#--threshold=}"; shift ;;
    --json)      JSON=1; shift ;;
    -h|--help)   awk 'NR>1 && /^#/ {print; next} NR>1 {exit}' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "$GATE: unknown argument $1" >&2; exit 2 ;;
  esac
done
[ -n "$ROOT" ] || ROOT="$repo_root"
[ -d "$ROOT" ] || { echo "$GATE: BLIND — root does not exist: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
[ -n "$LAUNCHER" ] || LAUNCHER="$ROOT/scripts/codegraph/codegraph_safe.sh"
[ -n "$HELPER" ]   || HELPER="$ROOT/scripts/codegraph/codegraph_safe_helper.py"
case "$THRESH" in ''|*[!0-9]*) echo "$GATE: --threshold must be a positive integer, got '$THRESH'" >&2; exit 2 ;; esac
[ "$THRESH" -ge 1 ] || { echo "$GATE: --threshold must be >= 1" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "$GATE: BLIND — python3 not found" >&2; exit 2; }

if [ ! -f "$LAUNCHER" ]; then
  echo "BULK_CLASS launcher SKIP no CodeGraph launcher at $LAUNCHER — this project runs no CodeGraph writer (latent, §11.4.96); absence is not evidence the classification was correct"
  echo "VERDICT: SKIP $GATE — no CodeGraph launcher in scope"
  [ "$JSON" -eq 1 ] && printf '{"gate":"%s","verdict":"SKIP","reason":"no_launcher","launcher":"%s"}\n' "$GATE" "$LAUNCHER"
  exit 3
fi
[ -f "$HELPER" ] || { echo "$GATE: BLIND — sanctioned helper not found at $HELPER; the decision point cannot be exercised without it (refusing to re-implement it)" >&2; exit 2; }

TMPD="$(mktemp -d)"
trap 'rm -rf "${TMPD:?}"' EXIT
fail=0

# make_db <dir> <nfiles> <npending> <with_index:0|1>
make_db() {
  CM_MDB_DIR="$1" CM_MDB_F="$2" CM_MDB_P="$3" CM_MDB_IDX="$4" python3 - <<'PY'
import os, sqlite3
d = os.environ["CM_MDB_DIR"]; nf = int(os.environ["CM_MDB_F"]); np_ = int(os.environ["CM_MDB_P"])
widx = os.environ["CM_MDB_IDX"] == "1"
os.makedirs(os.path.join(d, ".codegraph"), exist_ok=True)
p = os.path.join(d, ".codegraph", "codegraph.db")
if os.path.exists(p):
    os.remove(p)
c = sqlite3.connect(p)
c.executescript("""
create table files (id integer primary key, path text not null unique);
create table nodes (id integer primary key, kind text);
create table unresolved_refs (id integer primary key, to_symbol text, status text);
""")
c.executemany("insert into files (id,path) values (?,?)", [(i, "f%d" % i) for i in range(1, nf + 1)])
c.executemany("insert into nodes (id,kind) values (?,?)", [(i, "file") for i in range(1, nf + 1)])
c.executemany("insert into unresolved_refs (id,to_symbol,status) values (?,?,?)",
              [(i, "s%d" % i, "pending") for i in range(1, np_ + 1)])
if widx:
    c.execute("create index idx_unresolved_status on unresolved_refs(status)")
c.commit(); c.close()
PY
}

probe() {                                # <dir> <threshold> ; echoes "rc=<n> <one line summary>"
  local out rc
  out="$(python3 "$HELPER" pending "$1" --threshold "$2" 2>&1)"; rc=$?
  echo "rc=$rc $out"
}

# ---- B0/B1 stored volume must NOT drive the decision (runtime class) ----------------------
make_db "$TMPD/bigstored" 5000 0 1
r="$(probe "$TMPD/bigstored" "$THRESH")"; rc="${r#rc=}"; rc="${rc%% *}"
case "$rc" in
  3) echo "$GATE: BLIND — the probe could not evaluate a readable fixture with the required schema index (UNKNOWN/3), so no neighbouring result is interpretable: $r"
     echo "VERDICT: BLIND $GATE — probe returned UNKNOWN on a valid fixture"
     [ "$JSON" -eq 1 ] && printf '{"gate":"%s","verdict":"BLIND","reason":"probe_unknown_on_valid_fixture"}\n' "$GATE"
     exit 2 ;;
  1) fail=1
     echo "BULK_CLASS B1 stored-volume-independence FAIL a fixture with 5000 stored rows and ZERO pending refs was classified AT_OR_ABOVE — the decision is driven by stored volume, not by the backlog (this is the recorded defect shape): $r" ;;
  0) if printf '%s' "$r" | grep -qF 'verdict=BELOW'; then
       echo "BULK_CLASS B1 stored-volume-independence PASS 5000 stored rows + 0 pending resolved BELOW threshold — stored rows do not decide ($r)"
     else
       fail=1
       echo "BULK_CLASS B1 stored-volume-independence FAIL the probe exited 0 but did not report the BELOW verdict: $r"
     fi ;;
  *) fail=1
     echo "BULK_CLASS B1 stored-volume-independence FAIL the probe returned an unrecognised exit code $rc — the classification contract is not honoured: $r" ;;
esac
if printf '%s' "$r" | grep -qE '__control_needle_absent_zzq__'; then
  echo "$GATE: BLIND — negative control needle matched in the probe output"
  echo "VERDICT: BLIND $GATE — negative control matched"; exit 2
fi

# ---- B2 threshold is INCLUSIVE at the pending count (runtime class) -----------------------
make_db "$TMPD/atthresh" 10 "$THRESH" 1
r="$(probe "$TMPD/atthresh" "$THRESH")"; rc="${r#rc=}"; rc="${rc%% *}"
if [ "$rc" -eq 1 ] && printf '%s' "$r" | grep -qF 'verdict=AT_OR_ABOVE'; then
  echo "BULK_CLASS B2 threshold-inclusive PASS pending == $THRESH resolved AT_OR_ABOVE (supervised path)"
else
  fail=1
  echo "BULK_CLASS B2 threshold-inclusive FAIL pending == $THRESH did not resolve AT_OR_ABOVE (rc=$rc): $r"
fi
make_db "$TMPD/underthresh" 10 $((THRESH - 1)) 1
r="$(probe "$TMPD/underthresh" "$THRESH")"; rc="${r#rc=}"; rc="${rc%% *}"
if [ "$rc" -eq 0 ] && printf '%s' "$r" | grep -qF 'verdict=BELOW'; then
  echo "BULK_CLASS B2b threshold-boundary PASS pending == $((THRESH - 1)) resolved BELOW (the boundary is exactly inclusive)"
else
  fail=1
  echo "BULK_CLASS B2b threshold-boundary FAIL pending == $((THRESH - 1)) did not resolve BELOW (rc=$rc): $r"
fi

# ---- B3 UNKNOWN is never read as "small" (runtime + wiring) -------------------------------
make_db "$TMPD/noindex" 10 "$THRESH" 0
r="$(probe "$TMPD/noindex" "$THRESH")"; rc="${r#rc=}"; rc="${rc%% *}"
if [ "$rc" -eq 3 ] && printf '%s' "$r" | grep -qF 'verdict=UNKNOWN'; then
  echo "BULK_CLASS B3 unknown-not-small PASS without idx_unresolved_status the probe returns UNKNOWN (3), never a small-backlog verdict"
else
  fail=1
  echo "BULK_CLASS B3 unknown-not-small FAIL an unprovable backlog did not return UNKNOWN/3 (rc=$rc): $r"
fi

# ---- B4 launcher wiring (source class, declared as such) ---------------------------------
# The decidable invariant: the launcher has exactly ONE way to reach the INCREMENTAL path
# (`BULK=0`), and it sits in the branch where the pending probe returned 0. Everything else —
# forced bulk, an absent/unreadable DB precondition, a big backlog, an UNKNOWN probe, an
# unrecognised exit — leaves the supervised BULK default in force. `dbinfo` is therefore allowed
# as a PRECONDITION (is there a readable populated DB at all?) but may never be the term that
# selects incremental; that is the recorded defect shape. Checking "no dbinfo at all" would be a
# §11.4.201(1) false refusal, since its failing branch is the conservative one.
wire_out="$(CM_GATE_LAUNCHER="$LAUNCHER" python3 - <<'PY'
import os, re
launcher = os.environ["CM_GATE_LAUNCHER"]
try:
    src = open(launcher, encoding="utf-8", errors="replace").read()
except OSError as e:
    print("BLIND unreadable-launcher %s" % e); raise SystemExit(0)
if not src.strip():
    print("BLIND empty-launcher the file is empty — a zero result proves nothing"); raise SystemExit(0)
m = re.search(r"\nBULK=1\n(.*?)\nif \[ \"\$BULK\" -eq 0 \]", src, re.S)
if not m:
    print("FAIL region-not-found could not locate the sync-classification region (the `BULK=1` "
          "default through the `if [ \"$BULK\" -eq 0 ]` branch); the classification its own header "
          "documents is not present in a shape this gate can verify")
    raise SystemExit(0)
region = m.group(1)
probs = []
if "pending" not in region:
    probs.append("the region does not mention the pending-backlog probe at all")
# The probe must actually be INVOKED against the project with the declared threshold — the word
# "pending" alone also occurs in the reason messages, so presence of the word proves nothing.
if not re.search(r'HELPER"\s+pending\s+"?\$P"?\s+--threshold', region):
    probs.append("the region does not invoke the probe as `\"$HELPER\" pending \"$P\" --threshold ...` "
                 "— the classification is not derived from a real backlog measurement")
if "--threshold" not in region:
    probs.append("the region does not pass the declared threshold to the probe")
# Every assignment to BULK=0, with the branch label it sits on.
inc = [ln.strip() for ln in region.splitlines() if re.search(r"BULK=0", ln)]
if not inc:
    probs.append("the region has no INCREMENTAL path at all (no `BULK=0`) — a classifier that can "
                 "only choose bulk cannot be backlog-driven")
elif len(inc) > 1:
    probs.append("the region reaches `BULK=0` on %d separate paths (%s); exactly one — the pending "
                 "probe returning 0 — may select incremental" % (len(inc), " | ".join(inc)))
else:
    line = inc[0]
    if not re.match(r"^0\)\s*BULK=0\b", line):
        probs.append("the only `BULK=0` sits on `%s`, which is not the pending probe's 0/"
                     "BELOW branch — incremental must be reachable ONLY from a proven-small backlog" % line)
if probs:
    print("FAIL wiring " + "; ".join(probs))
    raise SystemExit(0)
print("PASS wiring the sole INCREMENTAL path is the pending probe's BELOW branch; every other "
      "outcome (forced, unreadable/absent DB, at-or-above threshold, UNKNOWN) keeps the supervised "
      "BULK default")
PY
)"
case "$wire_out" in
  PASS*) echo "BULK_CLASS B4 launcher-wiring PASS ${wire_out#PASS }" ;;
  FAIL*) fail=1; echo "BULK_CLASS B4 launcher-wiring FAIL ${wire_out#FAIL }" ;;
  *)     echo "$GATE: BLIND — launcher wiring could not be inspected: ${wire_out#BLIND }"
         echo "VERDICT: BLIND $GATE — launcher not inspectable"
         [ "$JSON" -eq 1 ] && printf '{"gate":"%s","verdict":"BLIND","reason":"launcher_uninspectable"}\n' "$GATE"
         exit 2 ;;
esac

if [ "$fail" -ne 0 ]; then
  echo "VERDICT: FAIL $GATE — the bulk classification is not provably backlog-driven"
  [ "$JSON" -eq 1 ] && printf '{"gate":"%s","verdict":"FAIL","launcher":"%s","threshold":%s}\n' "$GATE" "$LAUNCHER" "$THRESH"
  exit 1
fi
echo "VERDICT: PASS $GATE — classification is backlog-driven (runtime) and wired to the probe (source)"
[ "$JSON" -eq 1 ] && printf '{"gate":"%s","verdict":"PASS","launcher":"%s","threshold":%s}\n' "$GATE" "$LAUNCHER" "$THRESH"
exit 0
