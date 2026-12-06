#!/usr/bin/env bash
# cm_multitrack_autoinstall_wired.sh — CM-MULTITRACK-AUTOINSTALL-WIRED gate
# (§11.4.187(4) — the multi-track bootstrap is wired into the constitution-pull
# seam, not merely present: the installer exists, parses, is executable, and the
# post-update hook INVOKES it; configured-is-not-in-use is the failure mode).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.187(4) requires ONE idempotent bootstrap that wires the multi-track
# system out of the box, "auto-invoked on every constitution pull via the
# §11.4.164 post_update_hook.sh skill-register seam". A shipped installer that
# no seam invokes is exactly the §11.4.196(F) CONFIGURED ≠ IN USE state: it
# looks complete and does nothing. This gate asserts the CONDITION (the wiring),
# never the artefact's mere existence:
#   1. the agent-label definition installer exists, is a regular file, is
#      executable, and parses under `bash -n`;
#   2. the constitution-pull hook (scripts/post_update_hook.sh) INVOKES that
#      installer by its repository path — a commented-out or mentioned-only
#      reference does not count (comment lines are stripped before matching);
#   3. the invocation carries the consent gate the anchor mandates (the hook's
#      DRY-RUN-by-default / AGENT_LABEL_DEFS_AUTOWIRE apply switch), so the
#      bootstrap is wired WITHOUT silently writing agent config.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_multitrack_autoinstall_wired.sh [--root <dir>]
#     --root <dir>   project root (default: the gate's own repo root).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   PASS/FAIL banner naming the installer, the invoking hook and the consent
#   switch on PASS; the exact unmet condition on FAIL.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only; writes nothing, runs neither the installer nor the hook).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, grep, sed, awk. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.187(4) (this gate's mandate), §11.4.164 (the post-update hook seam),
#   §11.4.196(F) (configured-is-not-in-use), §11.4.205 (prose is not a seam),
#   §11.4.201 (a guard must assert the REAL condition), §1.1 (paired mutation
#   test cm_multitrack_autoinstall_wired_mutation_test.sh).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — installer present+executable+parseable AND invoked by the pull hook
#       with the consent switch.
#   1 — a condition above is unmet (named in the message).
#   2 — BLIND: the project root, the installer or the hook cannot be read.
#   3 — SKIP: the repository carries no multi-track system at all (no
#       scripts/multitrack/ directory) — §11.4.96 latent binding; never PASS.
#
# Classification: universal (§11.4.17).

set -u

GATE="CM-MULTITRACK-AUTOINSTALL-WIRED"
ANCHOR="11.4.187"
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

root=""
while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="$2"; shift 2 ;;
        -h|--help) sed -n '1,50p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done
if [ -z "$root" ]; then
    root="$(cd "${here}/../.." && pwd)"
fi
[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"

mt_dir="${root}/scripts/multitrack"
if [ ! -d "$mt_dir" ]; then
    echo "${GATE}: SKIP — no scripts/multitrack/ present; this repository carries no multi-track system (§11.4.96 latent binding, never PASS)"
    exit 3
fi

installer="${mt_dir}/install_agent_label_defs.sh"
hook="${root}/scripts/post_update_hook.sh"

# ---- control needle: the instruments below must be able to SEE a known string
# before any PASS is reported (§11.4.201(7)(b), §11.4.273). A gate that cannot
# read the hook must BLIND, never PASS on an empty result.
[ -f "$hook" ] || { echo "${GATE}: BLIND — post-update hook not found: $hook" >&2; exit 2; }
needle="post_update"
grep -q "$needle" "$hook" || {
    echo "${GATE}: BLIND — control needle '$needle' not found in ${hook}; the instrument cannot read the hook, so no verdict is possible" >&2
    exit 2
}

# ---- condition 1: the installer exists, is regular, executable, parseable
[ -f "$installer" ] || { echo "${GATE}: FAIL — multi-track auto-install hook is not wired: installer ${installer} does not exist (§${ANCHOR}(4))" >&2; exit 1; }
[ -x "$installer" ] || { echo "${GATE}: FAIL — installer ${installer} is not executable; the pull seam cannot invoke it (§${ANCHOR}(4))" >&2; exit 1; }
bash -n "$installer" 2>/dev/null || { echo "${GATE}: FAIL — installer ${installer} does not parse under bash -n (§11.4.67)" >&2; exit 1; }

# ---- condition 2: the hook INVOKES it by repository path, in live code.
# Comment lines are stripped first so a commented-out or merely-mentioned
# invocation cannot satisfy the check.
invoked="$(grep -vE '^[[:space:]]*#' "$hook" | grep -c 'multitrack/install_agent_label_defs\.sh')"
if [ "${invoked:-0}" -lt 1 ]; then
    echo "${GATE}: FAIL — ${hook} never invokes multitrack/install_agent_label_defs.sh in live (non-comment) code: the bootstrap is present but not WIRED (§${ANCHOR}(4), §11.4.196(F))" >&2
    exit 1
fi

# ---- condition 3: the invocation carries the consent switch (DRY-RUN default).
consent="$(grep -c 'AGENT_LABEL_DEFS_AUTOWIRE' "$hook")"
if [ "${consent:-0}" -lt 1 ]; then
    echo "${GATE}: FAIL — the pull-seam invocation of the auto-installer carries no AGENT_LABEL_DEFS_AUTOWIRE consent switch: an auto-install that silently writes agent config is not the idempotent, consent-gated bootstrap §${ANCHOR}(4) mandates" >&2
    exit 1
fi

echo "${GATE}: PASS — installer scripts/multitrack/install_agent_label_defs.sh is present, executable and parseable, INVOKED by scripts/post_update_hook.sh (${invoked} live call site(s)) under the AGENT_LABEL_DEFS_AUTOWIRE consent switch (§${ANCHOR}(4))"
exit 0
