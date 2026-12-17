#!/usr/bin/env bash
# cm_constitution_never_enables_llmctl.sh — CM-CONSTITUTION-NEVER-ENABLES-LLMCTL gate (§11.4.291(G)).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# §11.4.291(G): constitution automation MAY start a decision model after a
# fitting placement verdict and stop what it started when it releases the last
# lease, but it NEVER enables one. `llmctl enable` / `llmctl disable`, creating
# or enabling a boot unit, and an evicting `llmctl switch` are OPERATOR-ONLY
# choices: a governed repo script that runs one of them has silently promoted a
# convenience call into a standing host policy the operator never agreed to.
# (The operator mandate behind the anchor is explicit: "the constitution starts
# and stops llmctl only on demand and never runs `enable`, which is an
# operator-only choice".)
#
# The check is a scan of the repository's TRACKED shell scripts and service
# units for the forbidden invocation classes:
#
#   enable-class   : llmctl enable | llmctl disable
#   boot-unit-class: systemctl [--user] enable <...>llmctl<...>
#   eviction-class : llmctl switch
#
# Sanctioned calls — `llmctl start`, `llmctl stop`, `llmctl capacity`,
# `llmctl plan`, `llmctl validate`, `llmctl status`, `llmctl require-validated`
# — are NOT matched, so the gate never refuses the on-demand path the anchor
# requires (§11.4.201(1): a check that blocks the sanctioned behaviour is a
# FAIL-bluff of its own).
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_constitution_never_enables_llmctl.sh [--root <project-root>] [--verbose]
#   default root: the enclosing git work-tree of this script
#
# ── Inputs ────────────────────────────────────────────────────────────────
#   <root> tracked `*.sh` and `*.service` files (git ls-files; an untracked
#   scratch script is not shipped automation and is out of scope)
#
# ── Outputs ───────────────────────────────────────────────────────────────
#   One `FAIL file=<path>:<line> class=<class> — <text>` line per hit,
#   `NEEDLE:` lines proving the matcher sees a known positive AND does NOT
#   match a commented-out occurrence (positive + negative control), and a final
#   `VERDICT:` line.
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   None. Read-only; no network; scratch files only under a mktemp -d.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, git, grep.
#
# ── Exit codes ────────────────────────────────────────────────────────────
#   0 PASS   no tracked script or unit contains a forbidden invocation
#   1 FAIL   at least one forbidden invocation
#   2 BLIND  root not a git work-tree, or a control needle failed
#   3 SKIP   the repository tracks no shell script or service unit: nothing was
#            scanned, and an empty corpus is not a clean one
#
# ── Honest boundary (§11.4.6) ─────────────────────────────────────────────
#   A text scan, not a sandbox: an invocation assembled at run time (`eval` of a
#   decoded string, a variable command word) is not seen, and a Python/Go
#   subprocess call is only caught when it names the literal. It also cannot see
#   an operator's own shell history or a host-level unit that no repository
#   ships. §11.4.201(7)(c): the path is part of the instrument, and this
#   instrument is a tripwire over SHIPPED automation only — never a proof that
#   nothing on the host enables llmctl.
#
# ── Cross-references ──────────────────────────────────────────────────────
#   Constitution.md §11.4.291(G) · §11.4.277 · §11.4.201 · §11.4.273 · §11.4.289
#   Paired mutation test: cm_constitution_never_enables_llmctl_mutation_test.sh
#   Guide: docs/scripts/cm_constitution_never_enables_llmctl.md
#
# Classification: universal (§11.4.17). Consumer data: the project root and the
# scan corpus suffixes; the never-enable rule itself is not configurable.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
set -uo pipefail

GATE="CM-CONSTITUTION-NEVER-ENABLES-LLMCTL"
ANCHOR="11.4.291(G)"
_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
root=""
verbose=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)    root="${2:-}"; shift 2 ;;
        --verbose) verbose=1; shift ;;
        -h|--help) sed -n '2,70p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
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
    echo "${GATE}: BLIND — ${root} is not a git work-tree; only TRACKED automation is in scope" >&2
    exit 2
fi

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT

# Classify one file, printing "<line>\t<class>\t<text>" for each hit.
# Commented-out lines are carriers, not executions (§11.4.201(7)(a)), and are
# skipped — but only when the `#` is the first non-space character, so a line
# that really runs the command and happens to contain a `#` is still caught.
classify() {
    awk '
        BEGIN { IGNORECASE = 0 }
        {
            line = $0
            sub(/^[ \t]+/, "", line)
            if (line ~ /^#/) next
            cls = ""
            if (line ~ /(^|[^[:alnum:]_-])llmctl[ \t]+(enable|disable)([^[:alnum:]_-]|$)/) cls = "enable-class"
            else if (line ~ /systemctl([ \t]+--user)?[ \t]+enable/ && line ~ /llmctl/) cls = "boot-unit-class"
            else if (line ~ /(^|[^[:alnum:]_-])llmctl[ \t]+switch([^[:alnum:]_-]|$)/) cls = "eviction-class"
            if (cls != "") printf "%d\t%s\t%s\n", NR, cls, $0
        }
    ' "$1"
}

# ---- control needles (§11.4.273): positive AND negative ------------------
printf 'llmctl enable vision\n' > "$D/needle_pos.sh"
if ! classify "$D/needle_pos.sh" | grep -q "enable-class"; then
    echo "${GATE}: NEEDLE-FAIL — the matcher cannot see a positive it is known to contain ('llmctl enable vision')" >&2
    echo "${GATE}: BLIND — refusing a clean verdict from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
printf '# llmctl enable vision   (documented as operator-only)\nllmctl start vision\n' > "$D/needle_neg.sh"
if [ -n "$(classify "$D/needle_neg.sh")" ]; then
    echo "${GATE}: NEEDLE-FAIL — the matcher fires on a commented-out mention or on the SANCTIONED 'llmctl start' path:" >&2
    classify "$D/needle_neg.sh" >&2
    echo "${GATE}: BLIND — a matcher that cannot distinguish a comment and the sanctioned call from a violation would refuse correct automation (§11.4.201(1))" >&2
    exit 2
fi
echo "${GATE}: NEEDLE ok — matcher sees 'llmctl enable', ignores a commented mention and the sanctioned 'llmctl start' (positive + negative control)"

# The scan corpus: TRACKED shell scripts and service units only. This gate and
# its own mutation test necessarily CONTAIN the literals they search for, so
# both are excluded by exact repository-relative path — a declared exclusion,
# never a silent skip.
self_rel="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd -P | sed -e "s|^$(printf '%s' "$root" | sed 's/[.[\*^$]/\\&/g')/||")/$(basename "${BASH_SOURCE[0]:-$0}")"
mtest_rel="${self_rel%.sh}_mutation_test.sh"

mapfile -t corpus < <(git -C "${root:?}" ls-files -- '*.sh' '*.service' 2>/dev/null)

scanned=0
fails=0
for rel in "${corpus[@]}"; do
    [ -n "$rel" ] || continue
    case "$rel" in "$self_rel"|"$mtest_rel") continue ;; esac
    abs="${root}/${rel}"
    [ -f "$abs" ] || continue
    scanned=$((scanned + 1))
    while IFS=$'\t' read -r ln cls text; do
        [ -n "${ln:-}" ] || continue
        fails=$((fails + 1))
        echo "${GATE}: FAIL file=${rel}:${ln} class=${cls} — ${text}"
    done < <(classify "$abs")
done

if [ "$scanned" -eq 0 ]; then
    echo "${GATE}: SKIP — no tracked shell script or service unit in ${root}: nothing was scanned"
    echo "${GATE}: VERDICT: SKIP"
    exit 3
fi

[ "$verbose" -eq 0 ] || echo "${GATE}: verbose — scanned=${scanned} files under ${root}"
echo "${GATE}: SUMMARY scanned=${scanned} fail=${fails}"
if [ "$fails" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fails} forbidden llmctl invocation(s) in tracked automation; enable/disable/boot-unit/switch are OPERATOR-ONLY (§${ANCHOR})" >&2
    echo "${GATE}: VERDICT: FAIL"
    exit 1
fi
echo "${GATE}: PASS — no tracked script enables, disables, boot-enables or evicts-switches llmctl; on-demand start/stop are the only calls (§${ANCHOR})"
echo "${GATE}: VERDICT: PASS"
exit 0
