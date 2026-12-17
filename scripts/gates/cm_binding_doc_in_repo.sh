#!/usr/bin/env bash
# cm_binding_doc_in_repo.sh — CM-BINDING-DOC-IN-REPO gate (§11.4.215).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# §11.4.215: "a doc that BINDS work MUST live, tracked, in the repository where
# that work happens" — an untracked or out-of-tree binding document cannot be
# honoured (unreadable), reviewed (no diff), version-controlled (no revision or
# rollback) or reconciled against the source of truth. The anchor's test is
# mechanical: *can someone who clones ONLY that repository read the binding text
# at its declared path?*
#
# The registry `binding_docs_registry.tsv` is the consumer DATA this anchor
# calls for: the paths a project DECLARES as binding. For each registered path
# the gate asserts:
#
#   1. it EXISTS in this repository (not a sibling checkout, not a scratch dir,
#      not a chat message);
#   2. it is TRACKED (a fresh clone contains it);
#   3. it is NON-EMPTY and readable;
#   4. it does not resolve OUTSIDE the repository root (a `..` path, an
#      absolute path elsewhere, or a symlink whose target leaves the root is
#      the out-of-tree case the anchor forbids).
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_binding_doc_in_repo.sh [--root <project-root>] [--registry <file>] [--verbose]
#   default root:     the enclosing git work-tree of this script
#   default registry: scripts/gates/binding_docs_registry.tsv
#
# ── Inputs ────────────────────────────────────────────────────────────────
#   binding_docs_registry.tsv   `<rel-path>\t<why it binds>` rows ('#' comments)
#   <root> git index            tracked-ness
#
# ── Outputs ───────────────────────────────────────────────────────────────
#   One `OK`/`FAIL` line per registered document, a `NEEDLE:` line proving both
#   the registry reader and the tracked-ness probe can see a known-present
#   positive, and a final `VERDICT:` line.
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   None. Read-only; no network; scratch files only under a mktemp -d.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, git, realpath/readlink -f.
#
# ── Exit codes ────────────────────────────────────────────────────────────
#   0 PASS   every registered binding document is in-repo, tracked, non-empty
#   1 FAIL   at least one registered document is absent, untracked, empty or
#            resolves outside the repository
#   2 BLIND  root/registry unreadable, not a git work-tree, or a control needle
#            failed
#   3 SKIP   the registry declares zero documents: nothing binds here, and a
#            project with no binding declaration has not been measured
#
# ── Honest boundary (§11.4.6) ─────────────────────────────────────────────
#   This gate proves the registered binding text is AVAILABLE, ATTRIBUTABLE and
#   VERSION-CONTROLLED inside this repository. It does NOT prove the document is
#   CORRECT, current or well-seated (§11.4.44 / §11.4.106 / §11.4.120 keep
#   those), and it can only check what the registry DECLARES: a binding
#   obligation that nobody registered is invisible to it by construction — the
#   registry itself is reviewed data, not a discovered set.
#
# ── Cross-references ──────────────────────────────────────────────────────
#   Constitution.md §11.4.215 · §11.4.212 · §11.4.11 · §11.4.201 · §11.4.273
#   Paired mutation test: cm_binding_doc_in_repo_mutation_test.sh
#   Guide: docs/scripts/cm_binding_doc_in_repo.md
#
# Classification: universal (§11.4.17). Consumer data: the registry path and its
# rows; the in-repo-and-tracked rule itself is not configurable.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
set -uo pipefail

GATE="CM-BINDING-DOC-IN-REPO"
ANCHOR="11.4.215"
_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
root=""
registry="$_here/binding_docs_registry.tsv"
verbose=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)     root="${2:-}"; shift 2 ;;
        --registry) registry="${2:-}"; shift 2 ;;
        --verbose)  verbose=1; shift ;;
        -h|--help)  sed -n '2,70p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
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

if [ ! -r "$registry" ]; then
    echo "${GATE}: BLIND — the binding-document registry is not readable: ${registry} (a registry that cannot be read is not an empty registry)" >&2
    exit 2
fi

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT

rows() { grep -vE '^[[:space:]]*(#|$)' -- "$1" | cut -f1; }

# ---- control needles (§11.4.273) -----------------------------------------
# (a) the registry reader must see a row it is known to contain;
printf '# needle\n__needle_doc__.md\tthe needle\n' > "$D/needle_registry.tsv"
if ! rows "$D/needle_registry.tsv" | grep -qx "__needle_doc__.md"; then
    echo "${GATE}: NEEDLE-FAIL — the registry reader cannot see a row it is known to contain" >&2
    echo "${GATE}: BLIND — refusing to report 'no binding documents' from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
# (b) the tracked-ness probe must SEE a file we know is tracked. Without this,
# a zero-match registry would be indistinguishable from a broken `ls-files`.
needle_tracked=""
while IFS= read -r cand; do
    [ -n "$cand" ] || continue
    if git -C "${root:?}" ls-files --error-unmatch -- "$cand" >/dev/null 2>&1; then needle_tracked="$cand"; break; fi
done < <(git -C "${root:?}" ls-files | grep -E '\.(md|py|sh|yaml)$' | head -n 5)
if [ -z "$needle_tracked" ]; then
    echo "${GATE}: NEEDLE-FAIL — the tracked-ness probe cannot see ANY tracked file in ${root}; the probe is blind" >&2
    echo "${GATE}: BLIND — refusing a verdict from an unproven instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
echo "${GATE}: NEEDLE ok — registry reader sees a known row, tracked-ness probe sees '${needle_tracked}' (positive controls)"

mapfile -t docs < <(rows "$registry")
if [ "${#docs[@]}" -eq 0 ]; then
    echo "${GATE}: SKIP — ${registry} declares 0 binding documents: nothing binds here"
    echo "${GATE}: VERDICT: SKIP"
    exit 3
fi

fails=0
checked=0
root_real="$(cd "${root:?}" && pwd -P)"

for rel in "${docs[@]}"; do
    checked=$((checked + 1))
    case "$rel" in
        /*) fails=$((fails + 1)); echo "${GATE}: FAIL path=${rel} reason=ABSOLUTE_PATH — a binding document must be declared repository-relative"; continue ;;
        *..*) fails=$((fails + 1)); echo "${GATE}: FAIL path=${rel} reason=ESCAPES_ROOT — a '..' path names a location outside the repository"; continue ;;
    esac

    abs="${root}/${rel}"
    if [ ! -e "$abs" ]; then
        fails=$((fails + 1))
        echo "${GATE}: FAIL path=${rel} reason=ABSENT — not present in this repository (the anchor's out-of-tree / sibling-checkout case)"
        continue
    fi
    if [ ! -r "$abs" ]; then
        fails=$((fails + 1))
        echo "${GATE}: FAIL path=${rel} reason=UNREADABLE — present but not readable, so it cannot be honoured"
        continue
    fi
    if [ -f "$abs" ] && [ ! -s "$abs" ]; then
        fails=$((fails + 1))
        echo "${GATE}: FAIL path=${rel} reason=EMPTY — present but zero-length; an empty binding text binds nothing"
        continue
    fi

    real="$(readlink -f "$abs" 2>/dev/null || true)"
    case "$real" in
        "$root_real"/*) : ;;
        "")
            fails=$((fails + 1)); echo "${GATE}: FAIL path=${rel} reason=UNRESOLVABLE — readlink -f could not resolve the target"; continue ;;
        *)
            fails=$((fails + 1)); echo "${GATE}: FAIL path=${rel} reason=RESOLVES_OUTSIDE_ROOT — resolves to ${real}, outside ${root_real}"; continue ;;
    esac

    if ! git -C "${root:?}" ls-files --error-unmatch -- "$rel" >/dev/null 2>&1; then
        fails=$((fails + 1))
        echo "${GATE}: FAIL path=${rel} reason=UNTRACKED — present on disk but not tracked; a fresh clone cannot read it"
        continue
    fi

    echo "${GATE}: OK path=${rel} state=in-repo+tracked+nonempty"
done

[ "$verbose" -eq 0 ] || echo "${GATE}: verbose — registry=${registry} root=${root}"
echo "${GATE}: SUMMARY registry=${registry} declared=${checked} fail=${fails}"
if [ "$fails" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fails}/${checked} registered binding document(s) are not in-repo, tracked and readable (§${ANCHOR})" >&2
    echo "${GATE}: VERDICT: FAIL"
    exit 1
fi
echo "${GATE}: PASS — all ${checked} registered binding document(s) live, tracked and readable inside this repository (§${ANCHOR})"
echo "${GATE}: VERDICT: PASS"
exit 0
