#!/usr/bin/env bash
# scripts/sweep_base_cache.sh -- verdict cache for the section 11.4.32 sweep, keyed by the swept commit.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Reviewers and landers each re-run the ~21 minute default sweep on `main` (the BASE) to diff it against
# the branch (CON-PENDING-CYCLE-TIME, docs/qa cycle-time analysis item 4). The base verdict set of one commit
# does not change, so it is computed once per commit and replayed. The branch sweep is NEVER cached.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   sweep_base_cache.sh run    [--root DIR] [--cache-dir DIR] [--max-age-hours N] [--json-out FILE] [-- SWEEP-ARGS]
#   sweep_base_cache.sh lookup [--root DIR] [--cache-dir DIR] [--max-age-hours N] [--json-out FILE]
#     run     HIT: replay the stored verdict set; MISS/STALE: run the sweep, store the result, report it.
#     lookup  HIT as above; never runs the sweep (a miss is exit 3).
#   --root       tree to sweep (default: the repository above this script). It MUST be clean and its HEAD is
#                the key: a dirty tree is BLIND, because the key would not describe what was swept.
#   --cache-dir  default ${XDG_CACHE_HOME:-$HOME/.cache}/helix-constitution/sweep_base. A directory inside the
#                swept repository is refused (the cache is never tracked and never part of the audited tree).
#   --max-age-hours  an entry older than this is STALE and recomputed (default 168).
#   --json-out   copy of the verdict artifact (the sweep's own constitution.rules_sweep.v1 JSON).
#   SWEEP-ARGS   forwarded to the sweep on a MISS/STALE only (they are part of no key: pass none for a base run
#                that other people will reuse; a run with extra args is stored under a separate key suffix).
#   SWEEP_BASE_CACHE_SWEEP  override of the sweep command (self-test seam only).
#
# ── Key and validation (the cache can only say what the sweep said) ──────────
# Key = full 40/64-hex commit + the host id (sha256 of the hostname, 12 hex; SKIP verdicts depend on topology)
# + the sweep-args suffix. An entry is the sweep's JSON plus a meta file with its sha256, commit, host, time.
# Every read re-checks: meta + JSON present and the sha256 matches, schema, head == commit[:12],
# result in {PASS,FAIL,PARTIAL-SKIP}, counts consistent with the checks array. Any failure is BLIND (exit 2),
# the entry is not used and not overwritten (a human looks). BLIND sweep results are never stored.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS  1 FAIL  4 PARTIAL-SKIP  (the sweep's own mapping, whether replayed or computed)
#   2 BLIND (dirty tree, bad entry, bad usage, sweep BLIND)   3 lookup MISS or STALE
# Machine line: SWEEP-BASE-CACHE|<HIT|MISS|STALE|BLIND>|commit=<..>|...   Honest boundary: proves the stored
# verdicts are the ones the sweep wrote for that commit on this host; not that the sweep is right.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODE="${1:-}"; [ $# -eq 0 ] || shift
ROOT="$(cd "$HERE/.." && pwd)"; CACHE=""; MAXH=168; JSON_OUT=""; SWEEP_ARGS=()
case "$MODE" in run|lookup) ;; *) sed -n '2,38p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2 ;; esac
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "sweep_base_cache: --root needs a value" >&2; exit 2; }; ROOT="$2"; shift 2 ;;
        --cache-dir) [ $# -ge 2 ] || { echo "sweep_base_cache: --cache-dir needs a value" >&2; exit 2; }; CACHE="$2"; shift 2 ;;
        --max-age-hours) [ $# -ge 2 ] || { echo "sweep_base_cache: --max-age-hours needs a value" >&2; exit 2; }; MAXH="$2"; shift 2 ;;
        --json-out) [ $# -ge 2 ] || { echo "sweep_base_cache: --json-out needs a value" >&2; exit 2; }; JSON_OUT="$2"; shift 2 ;;
        --) shift; SWEEP_ARGS=("$@"); break ;;
        *) echo "sweep_base_cache: unknown argument: $1" >&2; exit 2 ;;
    esac
done
blind() { printf 'SWEEP-BASE-CACHE|BLIND|commit=%s|%s\n' "${COMMIT:-unknown}" "$1"; echo "BLIND sweep_base_cache: $1 (never a PASS)" >&2; exit 2; }
case "$MAXH" in ''|*[!0-9]*) COMMIT=""; blind "--max-age-hours must be a whole number" ;; esac
ROOT="$(cd "$ROOT" 2>/dev/null && pwd -P)" || { COMMIT=""; blind "--root is not a directory"; }
COMMIT="$(git -C "$ROOT" rev-parse HEAD 2>/dev/null)"
case "$COMMIT" in [0-9a-f]*) [ "${#COMMIT}" -eq 40 ] || [ "${#COMMIT}" -eq 64 ] || blind "HEAD is not a full commit id" ;; *) blind "root is not a git work tree with a HEAD" ;; esac
[ -n "$CACHE" ] || CACHE="${XDG_CACHE_HOME:-${HOME:?HOME unset}/.cache}/helix-constitution/sweep_base"
mkdir -p "$CACHE" 2>/dev/null || blind "cannot create the cache directory $CACHE"
CACHE="$(cd "$CACHE" && pwd -P)"
case "$CACHE/" in "$ROOT"/*) blind "the cache directory is inside the swept repository ($ROOT)" ;; esac
if [ -n "$(git -C "$ROOT" status --porcelain 2>/dev/null)" ]; then blind "the tree is not equal to commit ${COMMIT:0:12} (uncommitted or untracked changes): the key would not describe what was swept"; fi
HOST="$(hostname 2>/dev/null | sha256sum | cut -c1-12)"
SUF=""; [ "${#SWEEP_ARGS[@]}" -eq 0 ] || SUF="-a$(printf '%s\0' "${SWEEP_ARGS[@]}" | sha256sum | cut -c1-10)"
KEY="${COMMIT}-${HOST}${SUF}"; REC="$CACHE/$KEY.json"; META="$CACHE/$KEY.meta"

# validate <record> -> prints the sweep result word on stdout, rc 0 ok / 1 invalid (reason on stderr)
validate() {
    python3 -I - "$REC" "$META" "$COMMIT" <<'PY'
import sys, json, hashlib
rec, meta, commit = sys.argv[1:4]
def bad(m): sys.stderr.write(m + "\n"); sys.exit(1)
try: raw = open(rec, "rb").read()
except OSError as e: bad("record unreadable: %s" % e)
try: m = dict(l.rstrip("\n").split("=", 1) for l in open(meta) if "=" in l)
except OSError as e: bad("meta unreadable: %s" % e)
if hashlib.sha256(raw).hexdigest() != m.get("sha256"): bad("sha256 mismatch: the record was changed after it was stored")
if m.get("commit") != commit: bad("meta names another commit")
try: d = json.loads(raw)
except ValueError as e: bad("record is not JSON: %s" % e)
if d.get("schema") != "constitution.rules_sweep.v1": bad("unexpected schema")
if d.get("head") != commit[:12]: bad("record head %s does not match the key commit %s" % (d.get("head"), commit[:12]))
if d.get("result") not in ("PASS", "FAIL", "PARTIAL-SKIP"): bad("result %r is not cacheable" % d.get("result"))
c = d.get("counts") or {}
if not isinstance(d.get("checks"), list) or c.get("checks") != len(d["checks"]): bad("counts do not match the checks array")
print(d["result"])
PY
}
rc_of() { case "$1" in PASS) return 0 ;; FAIL) return 1 ;; PARTIAL-SKIP) return 4 ;; *) return 2 ;; esac; }
emit_json() { [ -z "$JSON_OUT" ] || cp -f "$1" "$JSON_OUT" 2>/dev/null || blind "cannot write --json-out $JSON_OUT"; }

STATE="MISS"
if [ -f "$REC" ] || [ -f "$META" ]; then
    res="$(validate 2>"$CACHE/.reason.$$")" || { r="$(cat "$CACHE/.reason.$$" 2>/dev/null)"; rm -f "${CACHE:?}/.reason.$$"; blind "stored entry invalid: $r"; }
    rm -f "${CACHE:?}/.reason.$$"
    at="$(sed -n 's/^stored_at=//p' "$META" | head -1)"
    case "$at" in ''|*[!0-9]*) blind "meta has no stored_at" ;; esac
    now="$(date +%s)"; age=$(( now - at ))
    if [ "$age" -gt $(( MAXH * 3600 )) ] || [ "$age" -lt 0 ]; then
        STATE="STALE"
        printf 'SWEEP-BASE-CACHE|STALE|commit=%s|age_s=%s|max_age_h=%s\n' "$COMMIT" "$age" "$MAXH"
    else
        printf 'SWEEP-BASE-CACHE|HIT|commit=%s|stored_at=%s|result=%s|host=%s\n' "$COMMIT" "$at" "$res" "$HOST"
        emit_json "$REC"
        rc_of "$res"; exit $?
    fi
fi
if [ "$MODE" = lookup ]; then
    [ "$STATE" = STALE ] || printf 'SWEEP-BASE-CACHE|MISS|commit=%s\n' "$COMMIT"
    exit 3
fi
[ "$STATE" = STALE ] || printf 'SWEEP-BASE-CACHE|MISS|commit=%s|recomputing\n' "$COMMIT"
SWEEP="${SWEEP_BASE_CACHE_SWEEP:-$ROOT/scripts/verify-all-constitution-rules.sh}"
[ -f "$SWEEP" ] || blind "sweep not found: $SWEEP"
TMPJ="$(mktemp "$CACHE/.new.XXXXXX")" || blind "cannot create a temp record"
bash "$SWEEP" --root "$ROOT" --json-out "$TMPJ" "${SWEEP_ARGS[@]+"${SWEEP_ARGS[@]}"}"
src=$?
if ! res="$(REC="$TMPJ" python3 -I - "$TMPJ" "$COMMIT" <<'PY'
import sys, json
d = json.load(open(sys.argv[1])); c = d.get("counts") or {}
ok = d.get("schema") == "constitution.rules_sweep.v1" and d.get("head") == sys.argv[2][:12] and isinstance(d.get("checks"), list) and c.get("checks") == len(d["checks"])
print(d.get("result", "") if ok else "")
PY
)" || [ -z "$res" ]; then rm -f "${TMPJ:?}"; blind "the sweep produced no valid verdict artifact (sweep rc $src)"; fi
case "$res" in
    PASS|FAIL|PARTIAL-SKIP) ;;
    *) emit_json "$TMPJ"; rm -f "${TMPJ:?}"; printf 'SWEEP-BASE-CACHE|NOT-STORED|commit=%s|result=%s\n' "$COMMIT" "$res"; rc_of "$res"; exit $? ;;
esac
sum="$(sha256sum "$TMPJ" | cut -d' ' -f1)"
printf 'commit=%s\nhost=%s\nsha256=%s\nstored_at=%s\nresult=%s\n' "$COMMIT" "$HOST" "$sum" "$(date +%s)" "$res" > "$META.new.$$" || blind "cannot write meta"
mv -f "$TMPJ" "$REC" && mv -f "$META.new.$$" "$META" || blind "cannot publish the entry"
printf 'SWEEP-BASE-CACHE|STORED|commit=%s|result=%s\n' "$COMMIT" "$res"
emit_json "$REC"
rc_of "$res"; exit $?
