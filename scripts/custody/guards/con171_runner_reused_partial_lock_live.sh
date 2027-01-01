#!/usr/bin/env bash
# scripts/custody/guards/con171_runner_reused_partial_lock_live.sh
#
# Purpose : LIVE regression guard for CON-171 -- `scripts/codegraph/fk_index_patch.py`
#           removed a stale `<dst>.partial` on its REUSED path with no coordination with
#           a CONCURRENT `--force` build of the same runner key, which fills exactly that
#           path; the tool had no lock at all, so a concurrent build could lose its
#           `.partial`. The fix (85d5e3a0f) takes `<dst>.build.lock` without blocking on
#           the REUSED path and leaves a partial it does not own alone.
#
#           The defect is a real python3 process's effect on a real directory, so the
#           guard deploys the artifact beside the repository's own `runner_patches/`,
#           builds a real runner from a fixture package, holds the build lock with
#           flock(2) in THIS process, plants a `<dst>.partial` directory and runs the
#           artifact again: a held lock must leave the partial alone, a free lock must
#           remove it. It never greps the tool's source.
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             C0  the fixture package builds a runner (status CREATED, exit 0).
#             N0  positive needle: with the lock FREE a stale partial IS removed on
#                 REUSED, so the instrument can see a removal (a "left alone" verdict
#                 is then a measurement, not a blind probe).
#             N1  determinism: the lock-held observation is repeated in a second
#                 fixture and must agree (§11.4.50).
#
# Usage   : con171_runner_reused_partial_lock_live.sh [--artifact <fk_index_patch.py>]
# Inputs  : the artifact; the repository's `scripts/codegraph/runner_patches/` directory
#           (installed beside the artifact); python3 (fcntl); scripts/lib/safe_rm.sh.
# Outputs : PASS/FAIL line per assertion, ARTIFACT_SHA256 line, final VERDICT: line.
# Exit    : 0 every observation passed | 1 an observation failed | 2 the artifact or a
#           prerequisite is unusable.
# Side-effects: one mktemp station, removed on exit through `safe_rm_rf` (§11.4.287).
# Deps    : bash, python3, mktemp, sha256sum.
# Cross-refs: CON-171 (the item), `scripts/codegraph/tests/test_patch_machinery.py`
#           case P4f (the item's own test), `docs/qa/index_lane_2026_12_07/con171/`,
#           `scripts/custody/probes/live_artifact_probe.sh` / `live_items.tsv`,
#           `docs/scripts/con171_runner_reused_partial_lock_live.md`; §11.4.115(F),
#           §11.4.50, §11.4.226(1), §11.4.289(D), §11.4.292, §11.4.273, §11.4.287.
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${REPO}/scripts/codegraph/fk_index_patch.py"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,40p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] && [ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent or unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing"; exit 2; }
command -v sha256sum >/dev/null 2>&1 || { echo "VERDICT: FAIL sha256sum is missing"; exit 2; }
PATCHES="${REPO}/scripts/codegraph/runner_patches"
[ -d "$PATCHES" ] || { echo "VERDICT: FAIL the runner_patches directory is absent: $PATCHES"; exit 2; }
# shellcheck source=/dev/null
. "${REPO}/scripts/lib/safe_rm.sh" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper"; exit 2; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con171-live.XXXXXX")" || { echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir -p "${STATION}/tool" || exit 2
cp -f "$ARTIFACT" "${STATION}/tool/fk_index_patch.py" || { echo "VERDICT: FAIL could not install the artifact"; exit 2; }
cp -R "$PATCHES" "${STATION}/tool/runner_patches" || { echo "VERDICT: FAIL could not install runner_patches"; exit 2; }

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

python3 -I - "${STATION}/tool/fk_index_patch.py" "$STATION" <<'PY'
import fcntl, json, os, subprocess, sys

tool, station = sys.argv[1], sys.argv[2]
SCHEMA = """CREATE TABLE IF NOT EXISTS nodes (
  id TEXT PRIMARY KEY
);
CREATE TABLE IF NOT EXISTS edges (
  source TEXT,
  other TEXT,
  FOREIGN KEY (source) REFERENCES nodes(id)
);
CREATE INDEX IF NOT EXISTS idx_edges_source ON edges(source);
CREATE INDEX IF NOT EXISTS idx_edges_other ON edges(other);
"""
DBJS = """db.pragma('foreign_keys = ON');
class Db {
  static BULK_PARSE_INDEX_NAMES = [
    'idx_edges_source',
    'idx_edges_other',
  ];
  static BULK_REF_INDEX_NAMES = [
    'idx_edges_other',
  ];
  static BULK_EDGE_INDEX_NAMES = [
    'idx_edges_other',
  ];
}
"""
passed = failed = 0


def check(cid, ok, msg):
    global passed, failed
    print(("PASS " if ok else "FAIL ") + cid + ": " + msg)
    if ok:
        passed += 1
    else:
        failed += 1


def make_pkg(base):
    src = os.path.join(base, "pkg")
    os.makedirs(os.path.join(src, "lib", "dist", "db"))
    os.makedirs(os.path.join(src, "bin"))
    files = {
        "package.json": json.dumps({"version": "9.9.9"}),
        "lib/dist/db/schema.sql": SCHEMA,
        "lib/dist/db/index.js": DBJS,
        "lib/dist/db/queries.js": "const q = 'INSERT OR REPLACE INTO nodes (id) VALUES (?)';\n",
        "lib/dist/other.js": "module.exports = 42;\n" * 20,
        "bin/codegraph": "#!/bin/sh\necho stub\n",
    }
    for rel, text in files.items():
        with open(os.path.join(src, rel), "w") as fh:
            fh.write(text)
    os.chmod(os.path.join(src, "bin", "codegraph"), 0o755)
    return src


def run(src, dst):
    p = subprocess.run(
        [sys.executable, tool, "--src", src, "--dst", dst, "--patches", "fkidx1"],
        capture_output=True, text=True, timeout=120, check=False,
    )
    try:
        st = json.loads(p.stdout).get("status")
    except Exception:  # noqa: BLE001
        st = None
    return p.returncode, st


def fixture(name):
    base = os.path.join(station, name)
    os.makedirs(base)
    src = make_pkg(base)
    dst = os.path.join(base, "run")
    rc, st = run(src, dst)
    return src, dst, rc, st


def lock_held_observation(name):
    src, dst, rc0, st0 = fixture(name)
    os.makedirs(dst + ".partial")
    fd = os.open(dst + ".build.lock", os.O_CREAT | os.O_RDWR, 0o644)
    fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    try:
        rc, st = run(src, dst)
        left = os.path.isdir(dst + ".partial")
    finally:
        os.close(fd)
    rc2, st2 = run(src, dst)
    gone = not os.path.lexists(dst + ".partial")
    return (rc0, st0), (rc, st, left), (rc2, st2, gone)


# C0 + A0 + A1 on the first fixture
b0, held, released = lock_held_observation("f1")
check("C0", b0 == (0, "CREATED"), "the fixture package builds a runner (exit/status %r)" % (b0,))
check("A0", held[0] == 0 and held[1] == "REUSED" and held[2],
      "a .partial held by a live build lock is LEFT ALONE by a REUSED run "
      "(exit %s, status %s, partial kept=%s)" % held)
check("A1", released[0] == 0 and released[1] == "REUSED" and released[2],
      "once the lock is released the stale .partial is removed "
      "(exit %s, status %s, partial gone=%s)" % released)

# N0: positive needle -- with the lock FREE a stale partial is removed
src, dst, _, _ = fixture("f2")
os.makedirs(dst + ".partial")
rc, st = run(src, dst)
check("N0", rc == 0 and st == "REUSED" and not os.path.lexists(dst + ".partial"),
      "positive needle -- with no lock held a stale .partial IS removed on REUSED, so the "
      "instrument can see a removal (exit %s, status %s)" % (rc, st))

# N1: determinism
_, held2, released2 = lock_held_observation("f3")
check("N1", held2 == held[:3] and released2 == released,
      "the lock-held observation is repeatable in a fresh fixture")

print()
if failed == 0:
    print("VERDICT: PASS (%d assertions; the deployed runner patcher ran as a real python3 process against a held build lock)" % passed)
    sys.exit(0)
print("VERDICT: FAIL (%d of %d assertions failed)" % (failed, passed + failed))
sys.exit(1)
PY
