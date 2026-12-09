#!/usr/bin/env bash
# cm_lumen_scoped_fresh.sh — gate CM-LUMEN-SCOPED-FRESH (constitution §11.4.275(B))
#
# ── Purpose ─────────────────────────────────────────────────────────────
# Assert that the semantic (Lumen) index scope is GENERATED from the SAME class source as the
# structural scope, and is FRESH — i.e. the tracked ignore artifact is the generator's own output
# for the tracked scope DATA, carries a provenance stamp that matches that DATA, excludes the
# mandated classes, and (when a Lumen index exists for the project) is not older than the code it
# is supposed to describe.
#
# Why this is a gate and not a convenience lint (§11.4.275(B), §11.4.201(7)):
#   A hand-edited or stale ignore file silently changes WHAT the semantic index can ever answer.
#   §11.4.275(B) requires the semantic scope to be generated "from the SAME class source as the
#   structural scope ... so third-party and secret classes are excluded identically". The failure
#   mode is silent: nothing errors, the index just stops covering (or starts covering) a class.
#   A stale generated file is the exact shape found when this gate landed: the tracked
#   `.lumenignore` lacked two exclusion classes the current generator emits, so the index scope
#   and the declared scope disagreed with no signal anywhere.
#
# The four decidable assertions (each independently able to FAIL):
#   F1 PRESENT      — the scope DATA exists (else SKIP: a project with no semantic scope is latent
#                     per §11.4.96, never a PASS); scope present but the generated artifact missing
#                     is a FAIL, because a declared scope that emits nothing is an unbound scope.
#   F2 REGENERATES  — regenerating from the scope DATA with the sanctioned generator yields a
#                     byte-identical artifact. Any difference is drift: the tracked file is either
#                     hand-edited (forbidden by its own header) or generated from other DATA.
#   F3 STAMP        — the artifact's `# scope-sha256:` provenance line equals sha256(scope DATA).
#                     A matching FILE with a stale STAMP means the two disagree about provenance.
#   F4 MANDATED     — the artifact excludes the mandated classes: VCS metadata, third-party
#                     submodules (§11.4.79), and the secret class (§11.4.10). Removing any of
#                     these from the scope DATA is a scope-narrowing change requiring a recorded
#                     operator decision (§11.4.66), so an absent class is a FAIL, not a warning.
#   F5 FRESHNESS    — only when a Lumen index for the project is locatable: the index is newer than
#                     the newest in-scope source file and younger than --ttl-hours. Absent index
#                     ⇒ recorded SKIP-note (never silently green), because freshness of a
#                     non-existent index proves nothing.
#
# ── Control needles (§11.4.201(7)(b), §11.4.273) ────────────────────────
#   Every assertion above reads the artifact through the same instrument. A POSITIVE needle
#   (`/.git/`, known present in any conforming scope) MUST be found and a NEGATIVE needle (a
#   fabricated token that cannot occur) MUST NOT be; either failing yields BLIND (exit 2), never a
#   clean PASS. A zero-length read is therefore never mistaken for "no violations".
#
# ── Usage ─────────────────────────────────────────────────────────────
#   cm_lumen_scoped_fresh.sh [--root DIR] [--scope FILE] [--ignore FILE] [--generator FILE]
#                            [--ttl-hours N] [--no-freshness] [--json]
#     --root DIR        project root (default: this repo's root)
#     --scope FILE      scope DATA (default: <root>/config/lumen/scope.json)
#     --ignore FILE     generated artifact (default: <root>/.lumenignore)
#     --generator FILE  sanctioned generator (default: <root>/scripts/lumen/gen_lumenignore.py)
#     --ttl-hours N     freshness ceiling for the index (default 168)
#     --no-freshness    skip F5 entirely (for hosts with no Lumen index at all)
#     --json            machine-readable summary on stdout after the human lines
#
# ── Exit codes ────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND / config error · 3 SKIP (no semantic scope declared — not a PASS)
#
# ── Side effects ──────────────────────────────────────────────────────────
#   None on the project: the generator is invoked with --out into a mktemp directory that is
#   removed on exit. The tracked artifact is never written (§11.4.84).
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, python3 (stdlib only). The generator is invoked, never re-implemented (§11.4.74).
#
# ── Inputs / Outputs / Cross-references ───────────────────────────────────
#   Inputs : scope DATA, generated artifact, generator, (optional) Lumen index metadata.
#   Outputs: one `LUMEN_SCOPE <check> PASS|FAIL|SKIP <detail>` line per assertion; a final
#            `VERDICT:` line; `--json` adds one JSON document.
#   Cross-refs: scripts/lumen/gen_lumenignore.py (the only sanctioned producer of the artifact),
#               scripts/lumen/lumen_mcp.sh (the only sanctioned MCP route, which refuses an
#               unindexed project), scripts/gates/cm_lumen_model_proven.sh (sibling: proves the
#               embedding model behind the index), docs/scripts/cm_lumen_scoped_fresh.md,
#               constitution §11.4.96 / §11.4.79 / §11.4.10 / §11.4.66 / §11.4.201 / §11.4.273.
# Classification: universal (§11.4.17). Paired §1.1 mutation: cm_lumen_scoped_fresh_mutation_test.sh.
set -uo pipefail
GATE="CM-LUMEN-SCOPED-FRESH"
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
repo_root="$(cd "$here/../.." && pwd)"

ROOT=""; SCOPE=""; IGNORE=""; GENERATOR=""; TTL=168; FRESH=1; JSON=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root)       [ $# -ge 2 ] || { echo "$GATE: --root needs a value" >&2; exit 2; }; ROOT="$2"; shift 2 ;;
    --root=*)     ROOT="${1#--root=}"; shift ;;
    --scope)      [ $# -ge 2 ] || { echo "$GATE: --scope needs a value" >&2; exit 2; }; SCOPE="$2"; shift 2 ;;
    --scope=*)    SCOPE="${1#--scope=}"; shift ;;
    --ignore)     [ $# -ge 2 ] || { echo "$GATE: --ignore needs a value" >&2; exit 2; }; IGNORE="$2"; shift 2 ;;
    --ignore=*)   IGNORE="${1#--ignore=}"; shift ;;
    --generator)  [ $# -ge 2 ] || { echo "$GATE: --generator needs a value" >&2; exit 2; }; GENERATOR="$2"; shift 2 ;;
    --generator=*) GENERATOR="${1#--generator=}"; shift ;;
    --ttl-hours)  [ $# -ge 2 ] || { echo "$GATE: --ttl-hours needs a value" >&2; exit 2; }; TTL="$2"; shift 2 ;;
    --ttl-hours=*) TTL="${1#--ttl-hours=}"; shift ;;
    --no-freshness) FRESH=0; shift ;;
    --json)       JSON=1; shift ;;
    -h|--help)    awk 'NR>1 && /^#/ {print; next} NR>1 {exit}' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "$GATE: unknown argument $1" >&2; exit 2 ;;
  esac
done
case "$TTL" in ''|*[!0-9]*) echo "$GATE: --ttl-hours must be a non-negative integer, got '$TTL'" >&2; exit 2 ;; esac
[ -n "$ROOT" ] || ROOT="$repo_root"
[ -d "$ROOT" ] || { echo "$GATE: BLIND — root does not exist: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
[ -n "$SCOPE" ]     || SCOPE="$ROOT/config/lumen/scope.json"
[ -n "$IGNORE" ]    || IGNORE="$ROOT/.lumenignore"
[ -n "$GENERATOR" ] || GENERATOR="$ROOT/scripts/lumen/gen_lumenignore.py"
command -v python3 >/dev/null 2>&1 || { echo "$GATE: BLIND — python3 not found" >&2; exit 2; }

TMPD="$(mktemp -d)"
trap 'rm -rf "$TMPD"' EXIT
GEN_OUT="$TMPD/generated.lumenignore"

# ---- F1 PRESENT ----------------------------------------------------------------------------
if [ ! -f "$SCOPE" ]; then
  echo "LUMEN_SCOPE present SKIP no scope DATA at $SCOPE — this project maintains no semantic index scope (latent, §11.4.96); absence is not evidence that the scope was correct"
  echo "VERDICT: SKIP $GATE — no semantic scope declared"
  [ "$JSON" -eq 1 ] && printf '{"gate":"%s","verdict":"SKIP","reason":"no_scope_data","scope":"%s"}\n' "$GATE" "$SCOPE"
  exit 3
fi
if [ ! -f "$IGNORE" ]; then
  echo "LUMEN_SCOPE present FAIL scope DATA is declared at $SCOPE but no generated artifact exists at $IGNORE — a declared scope that emits nothing constrains nothing (§11.4.275(B))"
  echo "VERDICT: FAIL $GATE — declared scope has no generated artifact"
  [ "$JSON" -eq 1 ] && printf '{"gate":"%s","verdict":"FAIL","reason":"generated_artifact_missing","scope":"%s","ignore":"%s"}\n' "$GATE" "$SCOPE" "$IGNORE"
  exit 1
fi
[ -f "$GENERATOR" ] || { echo "$GATE: BLIND — sanctioned generator not found at $GENERATOR (cannot prove the artifact is generated; refusing to guess)" >&2; exit 2; }

# ---- F2 REGENERATES (real invocation path, §11.4.224(A)) -----------------------------------
gen_rc=0
python3 "$GENERATOR" --repo "$ROOT" --scope "$SCOPE" --out "$GEN_OUT" >"$TMPD/gen.log" 2>&1 || gen_rc=$?
if [ "$gen_rc" -ne 0 ]; then
  echo "$GATE: BLIND — the sanctioned generator failed (exit $gen_rc); a broken generator proves nothing about the artifact:"
  sed 's/^/    /' "$TMPD/gen.log"
  echo "VERDICT: BLIND $GATE — generator invocation failed"
  exit 2
fi

fail=0
if cmp -s "$IGNORE" "$GEN_OUT"; then
  echo "LUMEN_SCOPE regenerates PASS tracked artifact is byte-identical to the generator's output for $SCOPE ($(wc -l <"$IGNORE" | tr -d ' ') lines)"
else
  fail=1
  echo "LUMEN_SCOPE regenerates FAIL tracked artifact DIFFERS from the generator's output — it is hand-edited, stale, or generated from other DATA (§11.4.275(B)):"
  diff -u "$IGNORE" "$GEN_OUT" | sed -n '1,40p' | sed 's/^/    /'
  echo "    (< tracked/in-tree, > regenerated)"
fi

# ---- F3 STAMP (provenance) -----------------------------------------------------------------
want_sha="$(python3 -c 'import hashlib,sys;print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$SCOPE")"
have_sha="$(awk '/^# scope-sha256:/ {print $3; exit}' "$IGNORE")"
if [ -z "$have_sha" ]; then
  fail=1
  echo "LUMEN_SCOPE stamp FAIL the artifact carries no '# scope-sha256:' provenance line — its origin is unprovable (expected $want_sha)"
elif [ "$have_sha" != "$want_sha" ]; then
  fail=1
  echo "LUMEN_SCOPE stamp FAIL recorded scope-sha256=$have_sha does not match the scope DATA ($want_sha) — the stamp describes different DATA than the file does"
else
  echo "LUMEN_SCOPE stamp PASS scope-sha256=$have_sha matches $SCOPE"
fi

# ---- control needles over the SAME instrument (§11.4.201(7)(b), §11.4.273) -----------------
pos_needle="/.git/"
neg_needle="__control_needle_absent_zzq__"
pos_hits="$(grep -cF -- "$pos_needle" "$IGNORE" 2>/dev/null || true)"
neg_hits="$(grep -cF -- "$neg_needle" "$IGNORE" 2>/dev/null || true)"
[ -n "$pos_hits" ] || pos_hits=0
[ -n "$neg_hits" ] || neg_hits=0
if [ "$pos_hits" -eq 0 ]; then
  echo "$GATE: BLIND — positive control needle '$pos_needle' was NOT found in $IGNORE; the reading instrument cannot see this artifact, so no verdict from it is evidence"
  echo "VERDICT: BLIND $GATE — positive control needle missed"
  exit 2
fi
if [ "$neg_hits" -ne 0 ]; then
  echo "$GATE: BLIND — negative control needle '$neg_needle' WAS found ($neg_hits hits); the instrument matches things that cannot occur"
  echo "VERDICT: BLIND $GATE — negative control needle matched"
  exit 2
fi
echo "LUMEN_SCOPE needle PASS positive='$pos_needle' (${pos_hits} hit) negative='$neg_needle' (0 hits)"

# ---- F4 MANDATED classes -------------------------------------------------------------------
# §11.4.201(1) dual assertion: a class the TREE does not contain cannot appear in a scope that is
# generated FROM that tree, so demanding its exclusion unconditionally would be a false-positive
# refusal. Each structural class is therefore required only when it is actually present, EXCEPT the
# secret class, which is demanded unconditionally: a `.env` may appear at any time, so excluding it
# is a data-safety invariant (§11.4.10), never a property of today's tree.
if [ -e "$ROOT/.git" ]; then
  if grep -qE '/\.git' "$IGNORE"; then
    echo "LUMEN_SCOPE mandated-vcs PASS artifact excludes the vcs class"
  else
    fail=1
    echo "LUMEN_SCOPE mandated-vcs FAIL the tree is a git root but the artifact does not exclude the vcs class (pattern '/\.git') — VCS metadata must never enter an index"
  fi
else
  echo "LUMEN_SCOPE mandated-vcs SKIP no .git entry at $ROOT, so there is no vcs class here to exclude"
fi
if [ -d "$ROOT/submodules" ] || [ -d "$ROOT/upstreams" ]; then
  if grep -qE '/submodules/|/upstreams/' "$IGNORE"; then
    echo "LUMEN_SCOPE mandated-submodules PASS artifact excludes the third-party submodule class"
  else
    fail=1
    echo "LUMEN_SCOPE mandated-submodules FAIL the tree carries submodule roots but the artifact does not exclude them (pattern '/submodules/') — third-party code must stay out of a first-party index (§11.4.79)"
  fi
else
  echo "LUMEN_SCOPE mandated-submodules SKIP no submodules/ or upstreams/ directory at $ROOT, so there is no third-party submodule class here to exclude"
fi
if grep -qE '\.env' "$IGNORE"; then
  echo "LUMEN_SCOPE mandated-secret-env PASS artifact excludes the secret-env class"
else
  fail=1
  echo "LUMEN_SCOPE mandated-secret-env FAIL the artifact does not exclude the secret-env class (pattern '\.env') — a .env may appear at any time, so this exclusion is demanded unconditionally (§11.4.10); removing it is scope narrowing that requires a recorded operator decision (§11.4.66)"
fi

# ---- F5 FRESHNESS (only when an index is locatable) ----------------------------------------
if [ "$FRESH" -eq 0 ]; then
  echo "LUMEN_SCOPE fresh SKIP --no-freshness was passed; freshness is not claimed either way"
else
  fresh_out="$(python3 - "$ROOT" "$TTL" <<'PY'
import json, os, sqlite3, sys, time
root, ttl_h = sys.argv[1], int(sys.argv[2])
data = os.environ.get("XDG_DATA_HOME") or os.path.join(os.path.expanduser("~"), ".local", "share")
base = os.path.join(data, "lumen")
if not os.path.isdir(base):
    print("SKIP no Lumen data directory (%s) — freshness of an absent index proves nothing" % base); raise SystemExit(0)
found = None
for d in sorted(os.listdir(base)):
    p = os.path.join(base, d)
    db = os.path.join(p, "index.db")
    if not os.path.isfile(db):
        continue
    try:
        c = sqlite3.connect("file:%s?mode=ro" % db, uri=True, timeout=5)
        row = c.execute("select path from projects limit 1").fetchone()
        c.close()
    except sqlite3.Error:
        continue
    if row and os.path.realpath(row[0]) == os.path.realpath(root):
        found = db
        break
if not found:
    print("SKIP no Lumen index is registered for this project root — nothing to be fresh")
    raise SystemExit(0)
idx_mtime = os.path.getmtime(found)
age_h = (time.time() - idx_mtime) / 3600.0
if age_h > ttl_h:
    print("FAIL index is %.1f h old, beyond the %d h TTL (ttl_hours=%d, index=%s)" % (age_h, ttl_h, ttl_h, found))
    raise SystemExit(1)
newest, newest_rel, scanned = 0.0, "", 0
import subprocess
# Enumerate what git sees (tracked + untracked-but-not-ignored): gitignored runtime state (.remember/tmp, logs, caches)
# is not source and must not make the index look stale (measured 2026-12-09: .remember/tmp/capture-alive false FAIL).
# A non-git root falls back to the directory walk.
files = None
try:
    out = subprocess.run(["git", "-C", root, "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
                         capture_output=True, timeout=60, check=True).stdout
    files = [f for f in out.decode("utf-8", "surrogateescape").split("\0") if f]
except (OSError, subprocess.SubprocessError):
    files = None
if files is None:
    files = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in (".git", ".codegraph", "node_modules", "__pycache__", "submodules", ".fc_worktrees")]
        files += [os.path.relpath(os.path.join(dirpath, fn), root) for fn in filenames]
else:
    files = [f for f in files if not f.startswith(("submodules/", ".fc_worktrees/"))]
for rel in files:
    fp = os.path.join(root, rel)
    try:
        m = os.path.getmtime(fp)
    except OSError:
        continue
    scanned += 1
    if m > newest:
        newest, newest_rel = m, rel
if scanned == 0:
    print("SKIP instrument enumerated 0 source files — a zero result here proves nothing")
    raise SystemExit(0)
if newest > idx_mtime:
    print("FAIL newest in-scope source %s (%.1f h old) is NEWER than the index (%.1f h old) — the index is stale relative to the code it describes" % (newest_rel, (time.time()-newest)/3600.0, age_h))
    raise SystemExit(1)
print("PASS index is %.1f h old (ttl %d h) and newer than the newest in-scope source (%s); %d files enumerated" % (age_h, ttl_h, newest_rel, scanned))
PY
)"
  f_rc=$?
  f_status="$(printf '%s' "$fresh_out" | awk '{print $1}')"
  f_detail="$(printf '%s' "$fresh_out" | cut -d' ' -f2-)"
  case "$f_status" in
    PASS) echo "LUMEN_SCOPE fresh PASS $f_detail" ;;
    SKIP) echo "LUMEN_SCOPE fresh SKIP $f_detail" ;;
    FAIL) fail=1; echo "LUMEN_SCOPE fresh FAIL $f_detail" ;;
    *)    echo "$GATE: BLIND — the freshness instrument produced no usable verdict (rc=$f_rc): $fresh_out"
          echo "VERDICT: BLIND $GATE — freshness instrument unusable"; exit 2 ;;
  esac
fi

if [ "$fail" -ne 0 ]; then
  echo "VERDICT: FAIL $GATE — the semantic index scope is not the generated, stamped, mandated-class-excluding scope of the declared DATA"
  [ "$JSON" -eq 1 ] && printf '{"gate":"%s","verdict":"FAIL","scope":"%s","ignore":"%s"}\n' "$GATE" "$SCOPE" "$IGNORE"
  exit 1
fi
echo "VERDICT: PASS $GATE — scope regenerates byte-identically, stamp matches, mandated classes excluded"
[ "$JSON" -eq 1 ] && printf '{"gate":"%s","verdict":"PASS","scope":"%s","ignore":"%s","ttl_hours":%s}\n' "$GATE" "$SCOPE" "$IGNORE" "$TTL"
exit 0
