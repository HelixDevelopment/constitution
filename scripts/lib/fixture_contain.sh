#!/usr/bin/env bash
# fixture_contain.sh — physical containment for scripts that build throwaway git repositories (layer C)
#
# Purpose
#   scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh builds fixture repositories and commits in them.
#   When a fixture failed, a git or cd command once acted on the CALLER's repository (an empty path stays in the current
#   directory). Rounds 3 to 6 tried to prevent that by reading the script text (a lexical checker over an open set of
#   interpreters) and each round lost to a new spelling. This helper does not read any text. It runs the script so that
#   the caller's repository is physically read-only, whatever the script does:
#     run <script> [args...]   copy the files the script needs into a private root inside a fresh scratch dir, then run the
#                              copy in a bubblewrap sandbox with the WHOLE file system mounted read-only except the scratch
#                              dir (own pid, ipc and network namespaces, HOME and TMPDIR inside the scratch dir);
#                              the script's variables name the private copy, which is not a repository, and any other path of
#                              the host (the caller, a hard-coded path, another repository) can be read but not written;
#     probe                    verify from INSIDE that this holds: the root mount is read-only, a write outside the scratch
#                              dir fails and the scratch dir is writable. The script calls it first and exits 2 on failure.
#   No bubblewrap (or no user namespaces), no run: `run` exits 2 with a message. There is no switch that runs unprotected.
# Honest limits
#   * a read-only mount stops WRITES. It does not hide the caller from reads, and it does not stop a write to a path the sandbox
#     leaves writable: only the scratch dir (and the sandbox's own /dev and /proc);
#   * it relies on the kernel's user namespaces and bubblewrap; on a host where they are off the script refuses (exit 2);
#   * the scratch dir lives under TMPDIR; whatever the script does inside it is outside this protection (that is the point).
# Usage: fixture_contain.sh run <script> [args...] | probe
# Exit: the script's own status for run; 2 setup or containment failure; 0/2 for probe.
# Dependencies: bash, bwrap (bubblewrap), realpath, mktemp, cp, awk. Classification: universal (§11.4.17).
set -u -o pipefail
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_v"; done; unset _v  # git-env-hermetic
export LC_ALL=C
die() { echo "fixture_contain: $1" >&2; exit 2; }

case "${1:-}" in
probe)
    [ "${HELIX_FIXTURE_CONTAINED:-}" = 1 ] || die "probe: not started by 'run' (HELIX_FIXTURE_CONTAINED is not 1)"
    t="${HELIX_FIXTURE_T:-}"; [ -n "$t" ] && [ -d "$t" ] || die "probe: no scratch dir"
    # the mount that holds / must be read-only (the last entry whose mount point is /)
    opts="$(awk '$5 == "/" { o = $6 } END { print o }' /proc/self/mountinfo)" || die "probe: cannot read mountinfo"
    case ",$opts," in ,ro,* | *,ro,*) ;; *) die "probe: the root mount is not read-only ($opts)" ;; esac
    # active write tests: outside the scratch dir MUST fail, inside MUST work
    for d in /usr /etc "${HELIX_FIXTURE_CALLER:-/usr}"; do
        if ( : >"$d/.fixture_probe_$$" ) 2>/dev/null; then rm -f -- "${d:?}/.fixture_probe_$$"; die "probe: could write to $d"; fi
    done
    ( : >"$t/.fixture_probe_$$" ) 2>/dev/null && rm -f -- "${t:?}/.fixture_probe_$$" || die "probe: the scratch dir is not writable"
    exit 0
    ;;
run)
    shift
    [ $# -ge 1 ] || die "usage: run <script> [args...]"
    sut="$(realpath -e -- "$1")" || die "script not found: $1"; shift
    name="${sut##*/}"; gates="${sut%/*}"; root="$(realpath -e -- "$gates/../..")" || die "no root above $sut"
    [ "${gates##*/}" = gates ] || die "the script must live in <root>/scripts/gates"
    t="$(realpath -e -- "$(mktemp -d)")" || die "cannot create the scratch dir"
    # shellcheck disable=SC2064
    trap "rm -rf -- '${t:?}'" EXIT
    priv="$t/priv"
    for f in "scripts/gates/$name" scripts/gates/cm_full_suite_manifest_complete.sh scripts/run_full_suite.sh \
             scripts/full_suite/run_full_suite.py scripts/lib/safe_rm.sh scripts/lib/protected_paths.list scripts/lib/fixture_contain.sh; do
        [ -f "$root/$f" ] || die "missing $root/$f"
        mkdir -p -- "$priv/${f%/*}" && cp -- "$root/$f" "$priv/$f" || die "copy $f"
    done
    mkdir -p -- "$t/home" || die "mkdir home"
    if ! command -v bwrap >/dev/null 2>&1 || ! bwrap --ro-bind / / --dev /dev --proc /proc true >/dev/null 2>&1; then
        die "bubblewrap is missing or cannot create a sandbox: refusing to run without containment"
    fi
    rc=0
    bwrap --ro-bind / / --dev /dev --proc /proc --bind "$t" "$t" \
        --unshare-pid --unshare-ipc --unshare-net --die-with-parent --chdir "$t" \
        --setenv HOME "$t/home" --setenv TMPDIR "$t" --setenv HELIX_FIXTURE_CONTAINED 1 --setenv HELIX_FIXTURE_T "$t" --setenv HELIX_FIXTURE_CALLER "$root" \
        bash "$priv/scripts/gates/$name" "$@" || rc=$?
    exit "$rc"
    ;;
*) die "usage: fixture_contain.sh run <script> [args...] | probe" ;;
esac
