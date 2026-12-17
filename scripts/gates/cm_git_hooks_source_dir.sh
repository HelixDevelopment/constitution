#!/usr/bin/env bash
# cm_git_hooks_source_dir.sh — CM-GIT-HOOKS-SOURCE-DIR gate (§11.4.75).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# §11.4.75 ("Mechanical Enforcement Without Exception") names the hook family
# as the mechanical seam that makes the constitution's rules bite, and registers
# this gate beside `CM-GIT-HOOKS-INSTALL-SCRIPT`: the INSTALL script wires the
# hooks, this gate proves the hook SOURCE the script installs is real.
#
# The condition is mechanical and lives entirely in the repository:
#   1. the declared hooks source directory EXISTS;
#   2. it is TRACKED — a fresh clone receives the hook bodies (an untracked
#      hooks dir means the installer has nothing to install);
#   3. it holds at least one tracked `*.sh` hook body, and every tracked file in
#      it is non-empty;
#   4. every tracked `*.sh` hook body PARSES (`bash -n`) — a hook that cannot
#      parse fails at install or at invocation time, silently disabling the
#      seam it is supposed to enforce.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_git_hooks_source_dir.sh [--root <project-root>] [--hooks-dir <relpath>] [--verbose]
#   defaults: root = enclosing git work-tree of this script
#             hooks-dir = scripts/hooks
#
# ── Inputs ────────────────────────────────────────────────────────────────
#   <root>/<hooks-dir>/        the hook source tree (consumer DATA)
#   <root> git index           tracked-ness (git ls-files)
#
# ── Outputs ───────────────────────────────────────────────────────────────
#   Per-check OK/FAIL lines, a NEEDLE line proving BOTH instruments (the
#   tracked-file reader and the `bash -n` parser) can see a known-present and a
#   known-broken input, a SUMMARY line, and a final VERDICT line.
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   None on the project tree. Read-only; no network; scratch only under mktemp -d.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, git, mktemp.
#
# ── Exit codes ────────────────────────────────────────────────────────────
#   0 PASS   hooks dir tracked, non-empty, every hook body parses
#   1 FAIL   absent / untracked / empty / zero-length / unparsable hook body
#   2 BLIND  root unreadable, not a git work-tree, or a control needle failed
#   3 SKIP   the hooks dir holds no tracked `*.sh` hook body (nothing to install)
#
# ── Honest boundary (§11.4.6) ─────────────────────────────────────────────
#   Proves the hook SOURCE is present, tracked, non-empty and parse-clean. It
#   does NOT prove any hook is INSTALLED in a live `core.hooksPath`, nor that a
#   hook's logic is correct, nor that it fires — those stay with the install
#   script (`CM-GIT-HOOKS-INSTALL-SCRIPT`) and each hook's own paired test.
#
# ── Cross-references ──────────────────────────────────────────────────────
#   Constitution.md §11.4.75 · §11.4.201 · §11.4.273
#   Paired mutation test: cm_git_hooks_source_dir_mutation_test.sh
#   Guide: docs/scripts/cm_git_hooks_source_dir.md
#
# Classification: universal (§11.4.17). Consumer data: the hooks dir path; the
# tracked + parse-clean rule itself is not configurable.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
set -uo pipefail

GATE="CM-GIT-HOOKS-SOURCE-DIR"
ANCHOR="11.4.75"
_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
root=""
hooks_rel="scripts/hooks"
verbose=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)      root="${2:-}"; shift 2 ;;
        --hooks-dir) hooks_rel="${2:-}"; shift 2 ;;
        --verbose)   verbose=1; shift ;;
        -h|--help)   sed -n '2,55p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown argument '$1'" >&2; exit 2 ;;
    esac
done

if [ -z "$root" ]; then
    root="$(git -C "${_here:?}" rev-parse --show-toplevel 2>/dev/null || true)"
fi
if [ -z "$root" ] || [ ! -d "$root" ]; then
    echo "${GATE}: BLIND — no project root (pass --root)" >&2
    exit 2
fi
root="$(cd "$root" && pwd)"
if ! git -C "${root:?}" rev-parse --git-dir >/dev/null 2>&1; then
    echo "${GATE}: BLIND — ${root} is not a git work-tree; tracked-ness cannot be read" >&2
    exit 2
fi

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT

# ---- control needles (§11.4.273) -----------------------------------------
# (a) the tracked-file reader must SEE a file we know is tracked.
needle_tracked="$(git -C "${root:?}" ls-files | head -n 1)"
if [ -z "$needle_tracked" ] || ! git -C "${root:?}" ls-files --error-unmatch -- "$needle_tracked" >/dev/null 2>&1; then
    echo "${GATE}: NEEDLE-FAIL — the tracked-file reader cannot see any tracked file in ${root}" >&2
    echo "${GATE}: BLIND — refusing a verdict from an unproven instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
# (b) the parser must SEE a known-broken script (a blind `bash -n` would let
#     every unparsable hook through as if clean).
printf 'if then fi\n' > "$D/known_bad.sh"
if bash -n "$D/known_bad.sh" 2>/dev/null; then
    echo "${GATE}: NEEDLE-FAIL — the parser accepts a script that cannot parse; the instrument is blind" >&2
    echo "${GATE}: BLIND — refusing to certify hook bodies from a blind parser (§11.4.201(7)(b))" >&2
    exit 2
fi
# (c) ... and must ACCEPT a known-good one (a parser that rejects everything is
#     equally useless and would produce a false FAIL).
printf '#!/usr/bin/env bash\ntrue\n' > "$D/known_good.sh"
if ! bash -n "$D/known_good.sh" 2>/dev/null; then
    echo "${GATE}: NEEDLE-FAIL — the parser rejects a script that parses cleanly" >&2
    echo "${GATE}: BLIND — the parser cannot discriminate good from bad (§11.4.201(7)(b))" >&2
    exit 2
fi
echo "${GATE}: NEEDLE ok — tracked-file reader sees '${needle_tracked}'; parser rejects a broken script and accepts a clean one"

hooks_abs="${root}/${hooks_rel}"
if [ ! -d "$hooks_abs" ]; then
    echo "${GATE}: FAIL path=${hooks_rel} reason=ABSENT — the declared hooks source directory does not exist; the installer has nothing to install"
    echo "${GATE}: VERDICT: FAIL"
    exit 1
fi

mapfile -t all_files < <(git -C "${root:?}" ls-files -- "$hooks_rel")
if [ "${#all_files[@]}" -eq 0 ]; then
    echo "${GATE}: FAIL path=${hooks_rel} reason=UNTRACKED — the hooks source directory holds no tracked file; a fresh clone would receive no hook body"
    echo "${GATE}: VERDICT: FAIL"
    exit 1
fi

hooks=0
fails=0
for rel in "${all_files[@]}"; do
    abs="${root}/${rel}"
    if [ ! -f "$abs" ]; then continue; fi                      # tracked-but-deleted in the work tree
    if [ ! -s "$abs" ]; then
        fails=$((fails + 1))
        echo "${GATE}: FAIL path=${rel} reason=EMPTY — a zero-length hook body enforces nothing"
        continue
    fi
    case "$rel" in
        *.sh) ;;
        *) continue ;;
    esac
    hooks=$((hooks + 1))
    out="$(bash -n "$abs" 2>&1)"
    rc=$?
    if [ "$rc" -ne 0 ]; then
        fails=$((fails + 1))
        echo "${GATE}: FAIL path=${rel} reason=UNPARSABLE — bash -n rejected the hook body: $(printf '%s' "$out" | head -n 1)"
        continue
    fi
    echo "${GATE}: OK path=${rel} state=tracked+nonempty+parses"
done

if [ "$hooks" -eq 0 ]; then
    echo "${GATE}: SKIP — ${hooks_rel} holds no tracked '*.sh' hook body (nothing to install)"
    echo "${GATE}: VERDICT: SKIP"
    exit 3
fi

[ "$verbose" -eq 0 ] || echo "${GATE}: verbose — root=${root} hooks_dir=${hooks_rel}"
echo "${GATE}: SUMMARY hooks=${hooks} fail=${fails}"
if [ "$fails" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fails} hook source file(s) are not usable (§${ANCHOR})" >&2
    echo "${GATE}: VERDICT: FAIL"
    exit 1
fi
echo "${GATE}: PASS — ${hooks} tracked hook body(ies) present and parse-clean (§${ANCHOR})"
echo "${GATE}: VERDICT: PASS"
exit 0
