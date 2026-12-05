#!/usr/bin/env bash
# =============================================================================
# scripts/lib/agent_wiring_verdict.sh — the ONE classifier for agent-wiring
# outcomes (SC-09, §11.4.201 both directions).
#
# ── Purpose ─────────────────────────────────────────────────────────────────
# The stack-conflict audit's SC-09 row measured a fail-open pipeline: EVERY
# agent-wiring failure in scripts/post_update_hook.sh was downgraded to a WARNING,
# the summary decided its exit code on ERRORS alone, and the hook printed
# "completed successfully" on a host where nothing had been wired. A guard that
# cannot fail is decoration.
#
# The fix is NOT "make every failure non-zero": that would fire a defect on a host
# that legitimately cannot do the work (a CI container with no CLI agent installed,
# a minimal checkout that does not carry the mechanism), which is exactly the
# false refusal §11.4.201(1) forbids as strongly as a false pass. So the outcome is
# classified into THREE verdicts, each from EVIDENCE:
#
#   PASS      the wiring happened
#   EXTERNAL  it cannot happen on THIS host for a NAMED external reason:
#               * no platform from platforms.tsv is installed anywhere on the host
#               * the external `claude` CLI is absent (quoted from the installer's
#                 own line, never inferred)
#               * this checkout does not CARRY the mechanism (git says HEAD never
#                 tracked it) — a minimal vendored subset or a test fixture
#             -> a WARNING in the summary; the hook still exits 0
#   DEFECT    the wiring this repository is responsible for did not happen:
#               * the installer exited non-zero for a reason that is not external
#               * the installer reported detected=0 (BLIND) while platforms.tsv
#                 shows a platform IS installed — a self-contradiction
#               * the mechanism is tracked at HEAD but absent/broken on disk
#             -> recorded in DEFECTS; the hook runs every remaining step and then
#                exits with a DISTINCT non-zero code (3), never 0
#
# ── Why "tracked at HEAD" is the right line for a missing mechanism ─────────
# A file's absence means two different things depending on whether the repository
# says it should be there. git answers that question with evidence; a stat does
# not. Without this rule the classifier would report a DEFECT against every
# consumer whose vendored constitution omits an optional mechanism — the exact
# false-positive shape that teaches operators to bypass a guard.
#
# ── Inputs / outputs ───────────────────────────────────────────────────────
# Sourced, not executed. Requires: CONST_DIR, HOME (and optionally
# HELIX_AGENT_PLATFORMS_FILE). Pure functions, no side effects, no writes.
#
# ── Cross-references ──────────────────────────────────────────────────────
# §11.4.201(1)(6) · §11.4.108 (source-present is not runtime-active) ·
# §11.4.107(10) (self-validated: tests/lib/test_agent_wiring_verdict.sh runs the
# golden BOTH ways) · docs/guides/agent_stack_safe_defaults_guide.md · SC-09
# Classification: universal (§11.4.17).
# =============================================================================

# _agent_mechanism_tracked <constitution-relative path>
#   0 = tracked at HEAD   1 = not tracked   2 = undeterminable (not a git repo)
_agent_mechanism_tracked() {
    local rel=$1
    [ -n "${CONST_DIR:-}" ] || return 2
    git -C "$CONST_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 2
    if git -C "$CONST_DIR" cat-file -e "HEAD:${rel}" 2>/dev/null; then
        return 0
    fi
    return 1
}

# _agent_platform_present -> 0 when ANY platform in platforms.tsv is installed here
# Reads the SAME data file the installer reads (§11.4.35), so "no platform" is a
# measured fact. A row's detect_cli is a binary name; detect_dirs is a
# ';'-separated list where '~' means $HOME.
_agent_platform_present() {
    local tsv="${HELIX_AGENT_PLATFORMS_FILE:-${CONST_DIR:-}/scripts/agent_extensions/platforms.tsv}"
    local pid cli dirs rest one
    [ -r "$tsv" ] || return 1
    while IFS=$'\t' read -r pid cli dirs _rest; do
        case $pid in '' | '#'*) continue ;; esac
        [ "$pid" = platform ] && continue
        if [ -n "$cli" ] && [ "$cli" != "-" ] && command -v "$cli" >/dev/null 2>&1; then
            return 0
        fi
        [ "$dirs" = "-" ] && continue
        rest="$dirs"
        while [ -n "$rest" ]; do
            one=${rest%%;*}
            case $rest in *';'*) rest=${rest#*;} ;; *) rest='' ;; esac
            case $one in '~'*) one="${HOME:-}${one#\~}" ;; esac
            [ -n "$one" ] && [ -d "$one" ] && return 0
        done
    done <"$tsv"
    return 1
}

# _agent_wiring_classify_extensions <rc> -> PASS | EXTERNAL | DEFECT
_agent_wiring_classify_extensions() {
    case "$1" in
        0) printf 'PASS' ;;
        4) if _agent_platform_present; then printf 'DEFECT'; else printf 'EXTERNAL'; fi ;;
        *) printf 'DEFECT' ;;
    esac
}

# _agent_wiring_classify_plugins <rc> <installer output> -> PASS | EXTERNAL | DEFECT
# The only EXTERNAL cause install_cli_agent_plugins.sh reports is the absence of
# the external `claude` CLI, quoted from its own line. Everything else is a defect:
# the skills/commands this repository links did not get linked.
_agent_wiring_classify_plugins() {
    local rc=$1 out=$2
    [ "$rc" -eq 0 ] && {
        printf 'PASS'
        return
    }
    if printf '%s' "$out" | grep -q 'the `claude` CLI is NOT on PATH'; then
        printf 'EXTERNAL'
        return
    fi
    printf 'DEFECT'
}

# _agent_wiring_missing_mechanism <constitution-relative path>
#   MISSING-DEFECT   tracked at HEAD but absent on disk (broken checkout)
#   MISSING-EXTERNAL not tracked at HEAD (this checkout does not carry it) or the
#                    question is undeterminable
_agent_wiring_missing_mechanism() {
    _agent_mechanism_tracked "$1"
    case $? in
        0) printf 'MISSING-DEFECT' ;;
        *) printf 'MISSING-EXTERNAL' ;;
    esac
}
