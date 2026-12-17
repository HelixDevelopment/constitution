#!/usr/bin/env bash
# cm_dependency_pointer_preflight_fail_closed.sh — CM-DEPENDENCY-POINTER-PREFLIGHT-FAIL-CLOSED gate (§11.4.233(G)).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# §11.4.233(G) extends the anti-mess dependency-pointer preflight from ONE
# mess class to THREE, and requires it to FAIL CLOSED on each:
#
#   1. ABSENT          — a submodule is DECLARED in `.gitmodules` but has no
#                        gitlink recorded in the parent index, so a fresh clone
#                        gets nothing where a dependency was declared.
#   2. UNINITIALISED   — a gitlink is recorded but the working tree path is
#                        missing or empty: an empty directory silently read as a
#                        satisfied dependency (the "missing thing read as a
#                        present, correct thing" shape the anchor names).
#   3. DRIFTED         — the checked-out submodule HEAD differs from the
#                        recorded gitlink: the fix is in the submodule but the
#                        parent ships a different commit.
#   4. UNFETCHABLE     — the recorded gitlink commit does not resolve in the
#                        submodule's object store (the `not our ref` condition):
#                        invisible in the checkout that created it and fatal on
#                        a fresh clone.
#
# Classes 3 and 4 are the two a plain "does the directory exist" check cannot
# see; they are the reason this gate exists rather than a `[ -d ]` one-liner.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_dependency_pointer_preflight_fail_closed.sh [--root <project-root>]
#                                                  [--gitmodules <file>]
#                                                  [--verbose]
#   default root: the enclosing git work-tree of this script.
#
# ── Inputs ────────────────────────────────────────────────────────────────
#   <root>/.gitmodules       declared submodule names, paths and URLs
#   <root> index             recorded gitlinks (`git ls-tree`/`ls-files -s`)
#   <root>/<path>/.git       initialised submodule work trees
#   The submodules' own object stores (local only — no network, ever).
#
# ── Outputs ───────────────────────────────────────────────────────────────
#   One `OK`/`FAIL` line per declared submodule naming its class, one
#   `NEEDLE:` line proving the instrument can see, and a final `VERDICT:` line.
#   Machine-readable; callers parse the VERDICT line, never the prose.
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   None. Read-only; no network; writes nothing outside a mktemp scratch dir.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, git.
#
# ── Exit codes ────────────────────────────────────────────────────────────
#   0 PASS   every declared dependency pointer is recorded, initialised,
#            undrifted and fetchable
#   1 FAIL   at least one pointer is absent, uninitialised, drifted or
#            unfetchable
#   2 BLIND  the root is not a git work-tree, or the control needle could not
#            be seen by the same instrument (an unproven instrument never
#            reports PASS — §11.4.201(6)(7)(b), §11.4.273)
#   3 SKIP   no submodule is declared at all: nothing was inspected, and a
#            repository with no declared dependency is not one that passed
#
# ── Honest boundary (§11.4.6) ─────────────────────────────────────────────
#   This gate proves the pointer is RECORDED, PRESENT, ALIGNED with the
#   checkout and RESOLVABLE IN THE LOCAL OBJECT STORE. It does NOT prove the
#   recorded commit exists on any REMOTE: that requires a network probe
#   (`git ls-remote`), and a hermetic pre-build run has no guaranteed reach.
#   A pointer whose commit is present locally but absent upstream is the
#   network half of the UNFETCHABLE class and stays owed to a network-capable
#   seam — never claimed covered here.
#
# ── Cross-references ──────────────────────────────────────────────────────
#   Constitution.md §11.4.233(G) · §11.4.31 · §11.4.28 · §11.4.201 · §11.4.273
#   Paired mutation test: cm_dependency_pointer_preflight_fail_closed_mutation_test.sh
#   Guide: docs/scripts/cm_dependency_pointer_preflight_fail_closed.md
#
# Classification: universal (§11.4.17). Consumer data: the project root and the
# .gitmodules path; the fail-closed rule itself is not configurable.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
set -uo pipefail

GATE="CM-DEPENDENCY-POINTER-PREFLIGHT-FAIL-CLOSED"
ANCHOR="11.4.233(G)"
_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
root=""
gm=""
verbose=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)       root="${2:-}"; shift 2 ;;
        --gitmodules) gm="${2:-}"; shift 2 ;;
        --verbose)    verbose=1; shift ;;
        -h|--help)    sed -n '2,70p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown argument '$1'" >&2; exit 2 ;;
    esac
done

if [ -z "$root" ]; then
    root="$(git -C "${_here:?}" rev-parse --show-toplevel 2>/dev/null || true)"
fi
if [ -z "$root" ] || [ ! -d "$root" ]; then
    echo "${GATE}: BLIND — no project root (pass --root); refusing to report a pass over nothing" >&2
    exit 2
fi
root="$(cd "$root" && pwd)"

if ! git -C "${root:?}" rev-parse --git-dir >/dev/null 2>&1; then
    echo "${GATE}: BLIND — ${root} is not a git work-tree; pointer state cannot be read" >&2
    exit 2
fi

[ -n "$gm" ] || gm="${root}/.gitmodules"
if [ ! -e "$gm" ]; then
    echo "${GATE}: SKIP — no .gitmodules at ${gm}: no dependency pointer is declared to preflight"
    echo "${GATE}: VERDICT: SKIP"
    exit 3
fi
if [ ! -r "$gm" ]; then
    echo "${GATE}: BLIND — ${gm} exists but is unreadable; an unreadable declaration is not an absent one" >&2
    exit 2
fi

# Declared paths, one per line. `git config -f` is the same parser git itself
# uses for this file, so a quoted or oddly-spaced declaration is read the way
# git reads it (§11.4.199 — drive the real tool, not an approximation).
mapfile -t decl_paths < <(git config -f "$gm" --get-regexp '^submodule\..*\.path$' 2>/dev/null | awk '{ $1=""; sub(/^ /,""); print }')

if [ "${#decl_paths[@]}" -eq 0 ]; then
    echo "${GATE}: SKIP — ${gm} declares 0 submodule paths: nothing to preflight"
    echo "${GATE}: VERDICT: SKIP"
    exit 3
fi

fails=0
checked=0
needled=0
declare -a fail_lines=()

while IFS= read -r p; do
    [ -n "$p" ] || continue
    checked=$((checked + 1))

    # ---- class ABSENT: no gitlink recorded in the parent index -------------
    gitlink_line="$(git -C "${root:?}" ls-files -s -- "$p" 2>/dev/null | head -n 1)"
    case "$gitlink_line" in
        160000\ *)
            rec_sha="$(printf '%s' "$gitlink_line" | awk '{print $2}')"
            ;;
        *)
            fails=$((fails + 1))
            fail_lines+=("FAIL path=${p} class=absent — declared in .gitmodules but no 160000 gitlink is recorded in the parent index (a fresh clone gets nothing here)")
            continue
            ;;
    esac

    # ---- class UNINITIALISED: empty or missing working tree ----------------
    if [ ! -d "${root}/${p}" ] || [ -z "$(find "${root}/${p}" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null)" ]; then
        fails=$((fails + 1))
        fail_lines+=("FAIL path=${p} class=uninitialised — gitlink ${rec_sha} recorded but ${p} is missing or empty (an empty directory must never read as a satisfied dependency)")
        continue
    fi

    # ---- class DRIFTED: checkout HEAD differs from the recorded gitlink ----
    # A plain directory inside a git work-tree still resolves `rev-parse` to the
    # ENCLOSING repository (git walks up), so the probe must assert that the
    # submodule is its OWN top level — otherwise every un-checked-out directory
    # reports the parent's HEAD and is misclassified as drifted (the instrument
    # footgun this comment exists to keep fixed).
    sub_top="$(git -C "${root}/${p}" rev-parse --show-toplevel 2>/dev/null || true)"
    if [ "$sub_top" != "${root}/${p}" ]; then
        fails=$((fails + 1))
        fail_lines+=("FAIL path=${p} class=uninitialised — ${p} carries content but is not its own git checkout (git resolves upward to '${sub_top:-<none>}'), so its content cannot be matched to gitlink ${rec_sha}")
        continue
    fi
    co_sha="$(git -C "${root}/${p}" rev-parse HEAD 2>/dev/null || true)"
    if [ "$co_sha" != "$rec_sha" ]; then
        fails=$((fails + 1))
        fail_lines+=("FAIL path=${p} class=drifted — checkout HEAD=${co_sha:-<none>} != recorded gitlink ${rec_sha}")
        continue
    fi

    # ---- class UNFETCHABLE: recorded commit not in the local object store --
    if ! git -C "${root}/${p}" cat-file -e "${rec_sha}^{commit}" 2>/dev/null; then
        fails=$((fails + 1))
        fail_lines+=("FAIL path=${p} class=unfetchable — gitlink ${rec_sha} does not resolve in ${p}'s object store ('not our ref' on a fresh clone)")
        continue
    fi

    # ---- control needle (§11.4.273): the same cat-file instrument must SEE
    # a commit we know is present. If it cannot, every later "resolves" is
    # meaningless and the class we report would be a FALSE-NULL.
    if [ "$needled" -eq 0 ]; then
        if git -C "${root}/${p}" cat-file -e "HEAD^{commit}" 2>/dev/null; then
            needled=1
            echo "${GATE}: NEEDLE ok — \`git cat-file -e\` sees a known-present commit in ${p} (positive control)"
        else
            echo "${GATE}: NEEDLE-FAIL — \`git cat-file -e\` cannot see HEAD in ${p}; the instrument is blind, so no fetchability verdict is trustworthy" >&2
            echo "${GATE}: BLIND — refusing to report PASS/FAIL on an unproven instrument (§11.4.201(7)(b))" >&2
            exit 2
        fi
    fi

    echo "${GATE}: OK path=${p} gitlink=${rec_sha} state=recorded+initialised+aligned+fetchable"
done < <(printf '%s\n' "${decl_paths[@]}")

if [ "$needled" -eq 0 ] && [ "$fails" -eq 0 ]; then
    echo "${GATE}: BLIND — no submodule reached the needle step; instrument unproven" >&2
    exit 2
fi

for l in "${fail_lines[@]:-}"; do
    [ -n "$l" ] || continue
    echo "${GATE}: ${l}"
done

echo "${GATE}: SUMMARY checked=${checked} fail=${fails} needle=${needled}"

if [ "$fails" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fails}/${checked} declared dependency pointer(s) are absent, uninitialised, drifted or unfetchable (§${ANCHOR})" >&2
    echo "${GATE}: VERDICT: FAIL"
    exit 1
fi

echo "${GATE}: PASS — all ${checked} declared dependency pointer(s) recorded, initialised, aligned and fetchable (§${ANCHOR})"
echo "${GATE}: VERDICT: PASS"
exit 0
