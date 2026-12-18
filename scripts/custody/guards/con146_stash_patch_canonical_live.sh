#!/usr/bin/env bash
# scripts/custody/guards/con146_stash_patch_canonical_live.sh
#
# Purpose : LIVE regression guard for CON-146 — `custody_sweep.py` derived a
#           stash's patch with `git stash show -p <CANONICAL_PATCH_OPTS>`. On
#           git 2.53.0 that command IGNORES --src-prefix/--dst-prefix and prints
#           `diff --git` headers whose prefixes are mangled and change on every
#           run (`diff --git one.txt ~one.txt`, earlier `diff --git uone.txt
#           one.txt`). Two consequences, both measured live:
#             (a) the file list parsed from those headers comes back EMPTY, and
#             (b) the patch bytes are not reproducible, so no backup can ever
#                 byte-match and every stash land is REFUSED (fail-closed, no
#                 data loss — but the sweep can never land a stash).
#           The fix derives the patch with `git diff <CANONICAL_PATCH_OPTS>
#           <ref>^1 <ref>` and self-checks every header's a/ b/ prefixes.
#
#           The defect is a property of REAL git OUTPUT, not of the source text:
#           the pre-fix line is a perfectly ordinary `git stash show -p`, and
#           only the bytes a real `git stash show -p` really prints on this
#           host's git show that the prefixes are dropped. The guard never greps
#           the source: it builds a real repository, makes a real stash with real
#           `git stash push`, and asks the DEPLOYED module what it derived.
#
#           Assertions (§11.4.273 — every one of them needle-backed):
#             E0  instrument needle — a canonical derivation of the SAME two trees
#                 (`git diff` with the canonical options) has headers the
#                 checker ACCEPTS, so the checker can pass and a failing check
#                 below is about the artifact.
#             P0  precondition (§11.4.199) — the pre-fix route's own output
#                 (`git stash show -p …`) is NOT canonical on this git; if a
#                 future git prints canonical prefixes the defect is not
#                 reachable here and the guard REFUSES (exit 2) rather than
#                 passing on an unreachable precondition.
#             L1  the defect — the derived file list must name both fixture files.
#             L2  the defect — every `diff --git` header the deriver produced must
#                 carry the a/ and b/ prefixes.
#             L3  the defect — two consecutive derivations must be BYTE-identical
#                 (a patch that changes between runs cannot be a backup oracle).
#             L4  the harm — the derived patch must apply to the fixture's own
#                 base tree (`git apply --check` rc 0).
#
# Usage   : con146_stash_patch_canonical_live.sh [--artifact <path>]
#           --artifact   the custody_sweep.py under test. Default: this
#                        repository's scripts/fastcycle/orchestration/
#                        custody_sweep.py. The CON-146 custody pair points this
#                        at the artifact the live deployment target installed, so
#                        the guard asks the DEPLOYED bytes.
#
# Inputs  : the artifact file; git (the version matters and is REPORTED, never
#           assumed); python3; the module's own support tree (`../lib` beside it,
#           mirrored into the deployment root by the live target so the deployed
#           module imports fc_common/fc_entry exactly as it does in place).
#           The fixture runs with GIT_CONFIG_GLOBAL=/dev/null and
#           GIT_CONFIG_NOSYSTEM=1 and fixed author/committer identities so a
#           caller's git config cannot shape it.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error: the artifact is absent or unreadable, git
#           or python3 is missing, the deployed module cannot be imported, the
#           fixture stash could not be made, or the defect's precondition is not
#           reachable on this git version, in which case a PASS would be a bluff.
# Side-effects: one mktemp station under $TMPDIR holding the fixture repository
#           and the derived patch, removed on exit through `safe_rm_rf`
#           (§11.4.287). The deployed artifact is only read; nothing is pushed.
# Deps    : bash, git, python3 (3.9+), mktemp, sha256sum.
# Cross-refs: CON-146 (vehicle ids CON-108/CON-116, §11.4.214); the subject
#           scripts/fastcycle/orchestration/custody_sweep.py; the item's own
#           suite
#           scripts/fastcycle/tests/test_custody_sweep_stash_patch_r22_regression.sh;
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and its
#           per-item DATA row); §11.4.115(F), §11.4.50, §11.4.199, §11.4.273,
#           §11.4.289(D), §11.4.292, §11.4.287.
# Classification: universal (§11.4.17) — the fixture shape and the two files are
#           DATA; the mechanism carries no project literal.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Resolved by the ONE shared resolver (§11.4.251), never by a copied
# line: $CUSTODY_GUARD_REPO wins, then `git rev-parse --show-toplevel`
# of this guard, then the guard's own relative fallback (a live-target
# deployment root is not a git work tree). See guard_paths.sh.
# Out of the box for EVERY consumer project: an override names the tree, so
# the resolver is loaded from THERE when this guard is invoked from a copy
# outside the repository; otherwise from beside the guard (§11.4.35).
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/fastcycle/orchestration/custody_sweep.py}"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,86p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v git >/dev/null 2>&1 || { echo "VERDICT: FAIL git is missing, so no real stash can be made"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing; it is the interpreter the module runs under"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=con146-fixture GIT_AUTHOR_EMAIL=con146@example.invalid
export GIT_COMMITTER_NAME=con146-fixture GIT_COMMITTER_EMAIL=con146@example.invalid

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con146-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

REPO_FIX="${STATION}/fixture"
PATCH_A="${STATION}/derived-a.patch"
PATCH_B="${STATION}/derived-b.patch"
GIT_VERSION="$(git --version | awk '{print $3}')"

# ── the fixture: two files, one with a space, stashed by a real git stash push ─
# A spaced name is deliberate: git quotes per side, and a checker that only
# looks at "the first two tokens" would mis-read a mixed-quoting header.
mkdir -p "$REPO_FIX" || { echo "VERDICT: FAIL could not create the fixture"; exit 2; }
git init -q -b main "$REPO_FIX" || { echo "VERDICT: FAIL git init failed"; exit 2; }
printf 'alpha\n' > "$REPO_FIX/one.txt"
printf 'gamma\n' > "$REPO_FIX/sp ace.txt"
git -C "$REPO_FIX" add -A >/dev/null 2>&1 || { echo "VERDICT: FAIL git add failed"; exit 2; }
git -C "$REPO_FIX" commit -qm "con146 fixture base" >/dev/null 2>&1 || { echo "VERDICT: FAIL git commit failed"; exit 2; }
printf 'alpha\nbeta\n' > "$REPO_FIX/one.txt"
printf 'gamma\ndelta\n' > "$REPO_FIX/sp ace.txt"
git -C "$REPO_FIX" stash push -q -m "con146 fixture stash" >/dev/null 2>&1 || {
    echo "VERDICT: FAIL git stash push failed, so there is no stash to derive"; exit 2; }
if [ -z "$(git -C "$REPO_FIX" stash list 2>/dev/null)" ]; then
    echo "VERDICT: FAIL the fixture has no stash entry, so the defect cannot be observed"; exit 2
fi

# canonical_headers <file>: prints 1 when every `diff --git` header carries the
# a/ and b/ prefixes (quotes allowed per side, as git emits them), else 0.
canonical_headers() {
    python3 -I - "$1" <<'PY'
import re, sys
pattern = re.compile(r'^diff --git (a/.*|"a/.*") (b/.*|"b/.*")$')
try:
    text = open(sys.argv[1], "rb").read().decode("utf-8", "replace")
except OSError:
    print("2")
    sys.exit(0)
headers = [line for line in text.splitlines() if line.startswith("diff --git ")]
if not headers:
    print("2")            # no header at all: the instrument saw nothing
    sys.exit(0)
print("1" if all(pattern.match(h) for h in headers) else "0")
PY
}

# ── E0 instrument needle: a canonical derivation of the SAME trees ──────────
# `git diff` with the canonical options over the stash commit's two trees is the
# canonical form. If the checker does not accept THIS, the checker is blind and
# every later verdict is meaningless — so E0 refuses rather than passing.
git -C "$REPO_FIX" diff --binary --no-color --no-ext-diff --no-textconv --no-relative \
    --src-prefix=a/ --dst-prefix=b/ --ignore-submodules=none \
    'stash@{0}^1' 'stash@{0}' > "${STATION}/control.patch" 2>"${STATION}/control.err"
E0="$(canonical_headers "${STATION}/control.patch")"
case "$E0" in
    1) ok "E0: instrument needle -- the canonical derivation of the same two trees has a/ b/ headers the checker ACCEPTS" ;;
    0) bad "E0: instrument needle -- the checker rejects even the canonical derivation, so it is blind and no verdict below means anything" ;;
    *) bad "E0: instrument needle -- the canonical derivation produced no diff --git header at all ($(head -1 "${STATION}/control.err" 2>/dev/null))" ;;
esac

# ── P0 precondition: the pre-fix route is genuinely non-canonical here ──────
git -C "$REPO_FIX" stash show -p --binary --no-color --no-ext-diff --no-textconv --no-relative \
    --src-prefix=a/ --dst-prefix=b/ --ignore-submodules=none \
    'stash@{0}' > "${STATION}/preptr-route.patch" 2>/dev/null
P0="$(canonical_headers "${STATION}/preptr-route.patch")"
PREPTR_HEADER="$(sed -n 's/^diff --git //p' "${STATION}/preptr-route.patch" | head -1)"
case "$P0" in
    0) ok "P0: precondition -- on git ${GIT_VERSION} 'git stash show -p' prints the NON-canonical header '${PREPTR_HEADER}', so the defect's input is reachable here" ;;
    1) echo "VERDICT: FAIL (refusing: on git ${GIT_VERSION} 'git stash show -p' already prints canonical a/ b/ prefixes, so this host cannot reach the CON-146 defect and a verdict would be a bluff)"
       echo "OBSERVED: ${PREPTR_HEADER}"
       exit 2 ;;
    *) echo "VERDICT: FAIL (refusing: 'git stash show -p' produced no diff --git header on git ${GIT_VERSION}, so the precondition cannot be established)"
       exit 2 ;;
esac

# ── ask the DEPLOYED module what IT derived ────────────────────────────────
# Prints key=value facts and writes the first derived patch to $PATCH_A and the
# second to $PATCH_B, so L3 compares BYTES and L4 hands real bytes to git apply.
DERIVED="${STATION}/derived.out"
python3 -I - "$ARTIFACT" "$REPO_FIX" "$PATCH_A" "$PATCH_B" > "$DERIVED" 2>&1 <<'PY'
import hashlib, importlib.util, sys
path, repo, out_a, out_b = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
try:
    spec = importlib.util.spec_from_file_location("custody_sweep_probe", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
except Exception as exc:                     # noqa: BLE001 - the import IS the observation
    print("import_error=%s: %s" % (type(exc).__name__, exc))
    sys.exit(0)

def derive():
    return module.stash_files_touched(repo, "stash@{0}")

try:
    files_a, patch_a = derive()
    files_b, patch_b = derive()
except Exception as exc:                     # noqa: BLE001
    print("derive_error=%s: %s" % (type(exc).__name__, exc))
    sys.exit(0)

patch_a = patch_a or b""
patch_b = patch_b or b""
open(out_a, "wb").write(patch_a)
open(out_b, "wb").write(patch_b)
print("files=%s" % "\t".join(sorted(files_a or [])))
headers = [line for line in patch_a.decode("utf-8", "replace").splitlines()
           if line.startswith("diff --git ")]
print("headers=%s" % " ;; ".join(headers))
print("sha_a=%s" % hashlib.sha256(patch_a).hexdigest())
print("sha_b=%s" % hashlib.sha256(patch_b).hexdigest())
PY

field() { sed -n "s/^$2=//p" "$1" | head -1; }
IMPORT_ERR="$(field "$DERIVED" import_error)"
DERIVE_ERR="$(field "$DERIVED" derive_error)"
if [ -n "$IMPORT_ERR" ] || [ -n "$DERIVE_ERR" ]; then
    echo "VERDICT: FAIL (the deployed module could not be driven, so nothing is observed: ${IMPORT_ERR:-}${DERIVE_ERR:-})"
    exit 2
fi

# ── L1 the file list ────────────────────────────────────────────────────────
FILES="$(field "$DERIVED" files)"
L1_OK=1
for want_file in "one.txt" "sp ace.txt"; do
    printf '%s' "$FILES" | tr '\t' '\n' | grep -qxF -- "$want_file" || L1_OK=0
done
if [ "$L1_OK" -eq 1 ]; then
    ok "L1: the deriver names both fixture files ($(printf '%s' "$FILES" | tr '\t' ' '))"
else
    bad "L1: the deriver's file list is '${FILES:-<empty>}' but the stash changes 'one.txt' and 'sp ace.txt' -- a list parsed from a mangled header loses the files a backup must cover (the CON-146 defect)"
fi

# ── L2 the headers ─────────────────────────────────────────────────────────
L2="$(canonical_headers "$PATCH_A")"
HEADERS="$(field "$DERIVED" headers)"
case "$L2" in
    1) ok "L2: every diff --git header the deriver produced carries the a/ b/ prefixes" ;;
    0) bad "L2: the deriver produced a header without the a/ b/ prefixes: '$(printf '%s' "$HEADERS" | tr ';' ' ' | sed 's/  */ /g')' -- git cannot apply such a patch and no backup can byte-match it" ;;
    *) bad "L2: the deriver produced no diff --git header at all, so the patch is empty or unreadable" ;;
esac

# ── L3 byte-identical across two derivations ───────────────────────────────
SHA_A="$(field "$DERIVED" sha_a)"
SHA_B="$(field "$DERIVED" sha_b)"
if [ -n "$SHA_A" ] && [ "$SHA_A" = "$SHA_B" ]; then
    ok "L3: two consecutive derivations are byte-identical (sha256 ${SHA_A:0:16}), so the patch can be a backup oracle"
else
    bad "L3: two consecutive derivations differ (${SHA_A:0:16} vs ${SHA_B:0:16}) -- a patch that changes between runs makes every stash land REFUSED (the CON-146 defect)"
fi

# ── L4 the derived patch is restorable ─────────────────────────────────────
APPLY_ERR="$(git -C "$REPO_FIX" apply --check "$PATCH_A" 2>&1)"; APPLY_RC=$?
if [ "$APPLY_RC" -eq 0 ]; then
    ok "L4: the derived patch applies to the fixture's own base tree (git apply --check rc 0)"
else
    bad "L4: the derived patch does not apply (git apply --check rc ${APPLY_RC}): $(printf '%s' "$APPLY_ERR" | head -1)"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; artifact sha256 $(sha256sum "$ARTIFACT" | cut -d' ' -f1), git ${GIT_VERSION})"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed; git ${GIT_VERSION})"
exit 1
