#!/usr/bin/env bash
# cm_pi_required_extensions_present.sh — CM-PI-REQUIRED-EXTENSIONS-PRESENT gate (§11.4.304).
#
# ── Purpose ────────────────────────────────────────────────────────────────
# Every host that runs Pi for this project MUST carry the DECLARED Pi package set
# (scripts/agent_extensions/pi_required_packages.tsv). A missing package degrades
# SILENTLY — nothing fails, the capability is simply absent — so the requirement
# is asserted here rather than trusted to prose (§11.4.205: a rule that lives only
# in a document does not bind). The concrete defect (§11.4.304): with the working
# spinner installed, pi redraws the transcript 12×/s while the agent works, which
# costs ~40% of a CPU core (fullscreen) / ~18% (regular) instead of 4–6% and makes
# a long session appear STUCK.
#
# ── What it asserts (and what it deliberately does NOT) ────────────────────
# READS ONLY. It runs scripts/agent_extensions/install_pi_required_packages.sh in
# `--check` mode: nothing is installed, no network call is made, every surface is
# read. It asserts that every declared capability GROUP has at least one member
# registered in the live Pi `packages` array AND visible in `pi list`.
#   * It does NOT assert a specific package NAME where the declaration offers an
#     alternative — the group's requirement is one satisfier, not both
#     (§11.4.228 duplicate rule; a gate demanding both would be the §11.4.201(1)
#     false-positive refusal this gate must not become).
#   * It does NOT prove the extension WORKS (§11.4.6 honest boundary): a
#     registered package proves registration, not behaviour, and it proves nothing
#     about any capability of the project. Rule modifications do not excuse it —
#     it is about the HOST's Pi surface, not the repository's code.
#
# ── Exit codes (a skip is never a pass) ────────────────────────────────────
#   0 PASS   every declared required group is satisfied on this host
#   1 FAIL   a declared required group is unsatisfied while pi IS present (the
#            engine is always invoked in --check mode here, so its "deferred"
#            result means VIOLATED for this gate)
#   2 BLIND  the settings surface could not be read while pi IS present, or the
#            declaration itself is unreadable/empty — an uninspected surface is
#            never clean (§11.4.201)
#   3 SKIP   nothing could be inspected because there is nothing to inspect: no
#            `pi` CLI on this host (the requirement is latent, §11.4.96).
#            Reported as SKIP, NEVER as PASS.
#
# ── Usage ──────────────────────────────────────────────────────────────────
#   cm_pi_required_extensions_present.sh [--root <dir>] [--home <dir>] [--quiet]
#     --root <dir>   project root whose script tree is used (default: ../.. of
#                    this file, i.e. the constitution root)
#     --home <dir>   assert <dir> as HOME (a FIXTURE home in tests; the operator's
#                    real ~/.pi is only ever READ, never written)
#     --quiet        suppress the PASS/INFO detail; FAIL/BLIND/SKIP always print
#     -h|--help      print this header
#
# ── Side-effects ───────────────────────────────────────────────────────────
#   None. Read-only: no network, no install, no write, no device.
#
# ── Dependencies ───────────────────────────────────────────────────────────
#   bash, the installer (same directory tree), python3 for the JSON read.
#   Parses clean under `bash -n`.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §11.4.304 (the anchor), §11.4.228(A)(4), §11.4.280, §11.4.3, §11.4.201,
#   §11.4.96 (latent binding), §11.4.6 (honest boundary).
#   Engine: scripts/agent_extensions/install_pi_required_packages.sh
#   Test:   tests/extensions/test_pi_required_packages.sh (+ _mutation.sh)
#   Guide:  docs/scripts/cm_pi_required_extensions_present.md

set -uo pipefail

GATE=CM-PI-REQUIRED-EXTENSIONS-PRESENT
SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
ROOT=$(cd -- "$SELF_DIR/../.." && pwd -P) || exit 2
HOME_ARG=""
QUIET=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)  ROOT=${2:-}; [ -n "$ROOT" ] || { printf '%s: --root needs a value\n' "$GATE" >&2; exit 2; }; shift 2 ;;
        --home)  HOME_ARG=${2:-}; [ -n "$HOME_ARG" ] || { printf '%s: --home needs a value\n' "$GATE" >&2; exit 2; }; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '2,70p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf '%s: unknown argument: %s (try --help)\n' "$GATE" "$1" >&2; exit 2 ;;
    esac
done

ENGINE="$ROOT/scripts/agent_extensions/install_pi_required_packages.sh"
DATA="$ROOT/scripts/agent_extensions/pi_required_packages.tsv"
if [ ! -f "$ENGINE" ]; then
    printf '%s: BLIND — the declared-set engine is missing: %s\n' "$GATE" "$ENGINE" >&2
    printf 'VERDICT: BLIND (%s)\n' "$GATE"
    exit 2
fi
if [ ! -s "$DATA" ]; then
    printf '%s: BLIND — the declared set is missing or empty: %s (an empty declaration is never clean)\n' "$GATE" "$DATA" >&2
    printf 'VERDICT: BLIND (%s)\n' "$GATE"
    exit 2
fi

args=(--check --data "$DATA" --quiet)
[ -n "$HOME_ARG" ] && args+=(--home "$HOME_ARG")

out=$(bash "$ENGINE" "${args[@]}" </dev/null 2>&1); rc=$?

# The engine's own summary is the evidence; never swallow it.
[ "$QUIET" -eq 0 ] && printf '%s\n' "$out"

case "$rc" in
    0)
        printf 'VERDICT: PASS (%s) — every declared required Pi package group is present on this host\n' "$GATE"
        exit 0
        ;;
    1)
        printf '%s: FAIL — a declared required Pi package group is unsatisfied (§11.4.304, strict)\n' "$GATE" >&2
        printf '        remediate: bash %s   (installs what is missing, then re-verifies)\n' \
            "scripts/agent_extensions/install_pi_required_packages.sh" >&2
        printf 'VERDICT: FAIL (%s)\n' "$GATE"
        exit 1
        ;;
    2)
        printf '%s: BLIND — the Pi settings surface could not be read while pi is present\n' "$GATE" >&2
        printf 'VERDICT: BLIND (%s)\n' "$GATE"
        exit 2
        ;;
    5)
        printf '%s: SKIP — no pi CLI on this host; the requirement is latent (§11.4.96). Never a pass.\n' "$GATE" >&2
        printf 'VERDICT: SKIP (%s)\n' "$GATE"
        exit 3
        ;;
    3)
        # The gate always runs the engine in --check mode, so an unsatisfied group
        # here means the declaration is violated on a host that HAS pi: FAIL, never
        # SKIP. (The engine's own SKIP is for a caller that may still install.)
        printf '%s: FAIL — a declared required Pi package group is unsatisfied on this host (§11.4.304)\n' "$GATE" >&2
        printf '        remediate: bash scripts/agent_extensions/install_pi_required_packages.sh   (installs what is missing, then re-verifies both surfaces)\n' >&2
        printf 'VERDICT: FAIL (%s)\n' "$GATE"
        exit 1
        ;;
    *)
        printf '%s: BLIND — the engine exited %d, which asserts nothing either way\n' "$GATE" "$rc" >&2
        printf 'VERDICT: BLIND (%s)\n' "$GATE"
        exit 2
        ;;
esac
