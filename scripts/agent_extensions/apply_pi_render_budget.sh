#!/usr/bin/env bash
# apply_pi_render_budget.sh — the POLICY seam that applies Pi's render-budget
# tuning automatically (§11.4.304), and the ONE place its opt-out lives.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# scripts/setup.sh and scripts/update.sh must both apply the render-budget tuning
# (scripts/agent_extensions/tune_pi_render_budget.sh) on every pass. The POLICY —
# when to skip, what to do under --dry-run, how a refusal is reported — is held
# here ONCE so it cannot be copied into two large scripts and drift (§11.4.227);
# each call site adds a few lines and relays this script's verdict.
#
# This wrapper is NOT the mechanism. It decides WHETHER and HOW, then delegates
# to the tuner. The settings edit itself is never reimplemented here.
#
# Measured effect of the tuning it applies: pi CPU 95% -> 38% in one live session
# on a 40.5 MB transcript (root cause and method: docs/research/
# pi_tui_slowdown_root_cause.md). Without this seam the tuner existed but nothing
# ran it, so the cost returned silently on every fresh host (§11.4.205: a rule
# with no seam is worse than none).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/agent_extensions/apply_pi_render_budget.sh           # apply
#   bash scripts/agent_extensions/apply_pi_render_budget.sh           # again = no-op
#   PI_RENDER_BUDGET=off     bash scripts/agent_extensions/apply_pi_render_budget.sh
#   PI_RENDER_BUDGET=dry-run bash scripts/agent_extensions/apply_pi_render_budget.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   PI_RENDER_BUDGET  apply (default) | dry-run | check | off
#                     `off`, `false` and `0` are the same opt-out.
#                     An UNRECOGNISED value is REFUSED (nothing written, exit 3):
#                     a typo must neither silently disable a measured CPU
#                     safeguard nor write a config the operator did not ask for.
#   PI_SETTINGS       path to Pi's settings.json; passed straight to the tuner.
#   HOME              consulted only when PI_SETTINGS is unset (Pi's default is
#                     ~/.pi/agent/settings.json).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   The tuner's own RESULT / SUMMARY lines, then exactly one verdict line on
#   stdout so a caller can report the outcome without parsing prose:
#     RENDER-BUDGET: VERDICT:APPLIED          the two keys were written
#     RENDER-BUDGET: VERDICT:ALREADY-APPLIED  already set; the file is untouched
#     RENDER-BUDGET: VERDICT:CHECKED          dry-run/check: reported, wrote nothing
#     RENDER-BUDGET: VERDICT:SKIP(<reason>)   not applicable — never a pass
#   A failure prints RENDER-BUDGET: VERDICT:FAIL(<reason>) on stderr.
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0  the tuning is in place, already was, was checked, or is honestly SKIPped
#      for a stated reason. SKIP is NOT a pass and MUST NOT be reported as one.
#   3  tuning was ATTEMPTED and did not succeed (settings unparsable / write
#      failed / unrecognised mode / tuner missing). The caller prints a warning
#      and CONTINUES: a settings write must never break setup or an update.
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   Only what the tuner does: rewrites PI_SETTINGS preserving every unrelated key,
#   idempotent, and backs it up once as <name>.bak-renderbudget. Under dry-run /
#   check NOTHING is written. Nothing is created when no settings file exists.
#   This script never touches the repository, the network, or any other file.
#
# ── Dependencies ────────────────────────────────────────────────────────────
#   bash, cksum (POSIX), the tuner beside this script
#
# ── Cross-references ────────────────────────────────────────────────────────
#   scripts/agent_extensions/tune_pi_render_budget.sh (the mechanism),
#   scripts/setup.sh §2e, scripts/update.sh step 8,
#   tests/extensions/test_pi_render_budget.sh (proof),
#   docs/research/pi_tui_slowdown_root_cause.md, §11.4.304, §11.4.6, §11.4.227
set -uo pipefail

HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || {
    printf 'RENDER-BUDGET: VERDICT:FAIL(own-directory-unresolvable)\n' >&2
    exit 3
}
TUNER=$HERE/tune_pi_render_budget.sh

MODE=$(printf '%s' "${PI_RENDER_BUDGET:-apply}" | tr '[:upper:]' '[:lower:]')

case "$MODE" in
    off|false|0)
        printf 'RENDER-BUDGET: VERDICT:SKIP(off) — PI_RENDER_BUDGET=%s, settings untouched\n' "$MODE"
        exit 0
        ;;
    apply|dry-run|check) ;;
    *)
        printf 'RENDER-BUDGET: VERDICT:FAIL(unrecognised-mode:%s) — expected apply, dry-run, check or off; nothing written\n' "$MODE" >&2
        exit 3
        ;;
esac

# Resolve the settings path EXACTLY as the tuner does, so this script's existence
# check and the tuner's own read can never disagree.
if [ -n "${PI_SETTINGS:-}" ]; then
    SETTINGS=$PI_SETTINGS
elif [ -n "${HOME:-}" ]; then
    SETTINGS=$HOME/.pi/agent/settings.json
else
    printf 'RENDER-BUDGET: VERDICT:SKIP(no-home) — neither PI_SETTINGS nor HOME is set; nothing to tune\n'
    exit 0
fi

if [ ! -f "$TUNER" ]; then
    printf 'RENDER-BUDGET: VERDICT:FAIL(tuner-missing:%s) — Pi keeps its unbounded transcript render cost (§11.4.304)\n' "$TUNER" >&2
    exit 3
fi

# No settings file is the NORMAL state of a host that does not run Pi. The tuner
# would report BLIND (exit 2) for it, which is correct for a direct invocation but
# would be noise printed by every setup/update on every such host, so it is a
# stated SKIP here. Nothing is created: an absent config is never conjured.
if [ ! -f "$SETTINGS" ]; then
    printf 'RENDER-BUDGET: VERDICT:SKIP(no-settings-file) — nothing at %s; not applicable on this host\n' "$SETTINGS"
    exit 0
fi

ARGS=()
case "$MODE" in
    dry-run|check) ARGS+=(--check) ;;
esac

BEFORE=$(cksum <"$SETTINGS" 2>/dev/null) || BEFORE=""

RB_RC=0
RB_OUT=$(bash "$TUNER" ${ARGS[@]+"${ARGS[@]}"} 2>&1) || RB_RC=$?
if [ -n "$RB_OUT" ]; then printf '%s\n' "$RB_OUT"; fi

case "$RB_RC" in
    0)
        case "$MODE" in
            dry-run|check)
                printf 'RENDER-BUDGET: VERDICT:CHECKED — reported only, settings untouched\n'
                ;;
            *)
                AFTER=$(cksum <"$SETTINGS" 2>/dev/null) || AFTER=""
                if [ -n "$BEFORE" ] && [ "$BEFORE" = "$AFTER" ]; then
                    printf 'RENDER-BUDGET: VERDICT:ALREADY-APPLIED — settings unchanged (idempotent)\n'
                else
                    printf 'RENDER-BUDGET: VERDICT:APPLIED — hideThinkingBlock + compaction.enabled\n'
                fi
                ;;
        esac
        exit 0
        ;;
    2)
        # The tuner refuses rather than overwriting a config it cannot parse. That
        # refusal is the correct outcome and it is reported as a FAILURE of tuning,
        # never as done: an unparsable settings.json keeps Pi's render cost unbounded
        # AND is a config the operator should look at.
        printf 'RENDER-BUDGET: VERDICT:FAIL(settings-refused) — %s was not written; fix it and re-run\n' "$SETTINGS" >&2
        exit 3
        ;;
    *)
        printf 'RENDER-BUDGET: VERDICT:FAIL(tuner-exit:%s)\n' "$RB_RC" >&2
        exit 3
        ;;
esac
