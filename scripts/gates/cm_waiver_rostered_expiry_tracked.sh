#!/usr/bin/env bash
# cm_waiver_rostered_expiry_tracked.sh — CM-WAIVER-ROSTERED-EXPIRY-TRACKED gate
# (§11.4.271 — the waiver mechanism: rostered non-producer authoriser +
# unelapsed expiry + named tracked item, ALL three required).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.271 makes a waiver the ONE allow-with-known-debt path, and makes it
# strict on purpose. This gate is the enforcement point; the classifier itself
# lives in `scripts/lib/critical_blocker_gate.sh` so a gate, a release seam and
# a status writer all judge a waiver IDENTICALLY (one classifier, never a
# second opinion). This file adds only what a gate needs:
#
#   * the binding-discovery order (flag -> env -> project default),
#   * the release-seam strictness switch (`--require-register`, which turns
#     "no register bound" from an honest SKIP into a FAIL, because a release
#     seam must not read "I never bound a register" as "nothing to waive"),
#   * the house exit convention and the single `VERDICT:` line.
#
# A waiver that is REFUSED here reverts its gate to BLOCKING (§11.4.271(E): a
# lapsed or invalid waiver is not an allow, it is a defect). Both directions
# matter (§11.4.201(1)): this gate must refuse a bad waiver AND accept a good
# one — a gate that refuses every waiver is a deadlock, not enforcement.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_waiver_rostered_expiry_tracked.sh [--root <dir>] [--config <file>]
#                                        [--at <iso8601>] [--waiver <id>]
#                                        [--require-register]
#                                        [--require-tracked-store] [--json]
#   cm_waiver_rostered_expiry_tracked.sh --print-example-config
#   cm_waiver_rostered_expiry_tracked.sh --selftest
#
#   Every flag is forwarded verbatim to the classifier; see
#   scripts/lib/critical_blocker_gate.sh --help for the full contract.
#   Binding discovery when --config is omitted: $CM_WAIVER_CONFIG (a TEST SEAM
#   honoured only under HELIX_TEST_MODE=1 — §11.4.201(6)-(8); an ambient binding
#   names a different register and so answers a real FAIL as SKIP, measured
#   rc 1 -> rc 4 on this tree), then
#   <root>/docs/operator_decisions/waivers/binding.conf. `--root <dir>` names the
#   PROJECT whose register is being checked (default: this gate's own repo root);
#   the wiring seam passes it so one hub gate can check any consumer project.
#
# ── Inputs ───────────────────────────────────────────────────────────────────
# The consumer-owned key=value binding described in
# scripts/lib/critical_blocker_gate.sh (`waiver_register`, `authoriser_roster`,
# `tracked_items`, `tracked_item_pattern`) and the three TSVs it names. The
# engine carries no project literal (§11.4.28 / §11.4.35).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
# The classifier's evidence lines, its `WAIVER:` machine lines, and exactly one
# `VERDICT: <PASS|FAIL|SKIP|ERROR>` line last.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
# None — read-only over the register, the roster and the tracked-item store.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
# bash, awk, sed, date. `bash -n` clean. Requires
# scripts/lib/critical_blocker_gate.sh beside the repo root.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — PASS: every in-scope waiver is valid.
#   1 — FAIL: at least one waiver is refused, or --require-register was passed
#       with no register bound.
#   2 — CONFIG ERROR / BLIND: an argument is invalid, the classifier library is
#       missing, or a bound artefact is unreadable/wrong-shaped.
#   4 — SKIP: no binding (feature_disabled_by_config) — nothing to enforce.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.271 (the mandate), §11.4.240 (producer≠verifier), §11.4.146(D3)
#   (absent field is refused), §11.4.201(1)/(5)/(6) (both directions + resolved
#   evidence + BLIND is not a pass), §11.4.273 (control needles), §11.4.3
#   (SKIP-with-reason), §11.4.21 (a lapsed waiver returns its block),
#   §11.4.234 (an always-unblocked commit path — this gate never edits state),
#   §11.4.28/§11.4.35 (engine vs consumer DATA), §1.1 (paired mutation:
#   cm_waiver_rostered_expiry_tracked_mutation_test.sh).
#
# Classification: universal (§11.4.17) — no project-specific data in the engine.

set -uo pipefail

GATE="CM-WAIVER-ROSTERED-EXPIRY-TRACKED"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# GATE_REPO is where THIS gate and its classifier live and never changes.
# ROOT is the PROJECT whose register is being checked and IS changed by --root,
# so the library path must not be derived from it after parsing.
GATE_REPO="$(cd "${HERE}/../.." && pwd)"
ROOT="$GATE_REPO"
LIB="${GATE_REPO}/scripts/lib/critical_blocker_gate.sh"

verdict() { printf 'VERDICT: %s\n' "$1"; }

args=()
config=""
explicit_config=0
while [ $# -gt 0 ]; do
    case "$1" in
        --config)
            [ $# -ge 2 ] || { echo "${GATE}: --config needs a value" >&2; verdict ERROR; exit 2; }
            config="$2"; explicit_config=1; args+=("--config" "$2"); shift 2 ;;
        --at|--waiver)
            [ $# -ge 2 ] || { echo "${GATE}: $1 needs a value" >&2; verdict ERROR; exit 2; }
            args+=("$1" "$2"); shift 2 ;;
        --require-register|--require-tracked-store|--json)
            args+=("$1"); shift ;;
        --root)
            [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; verdict ERROR; exit 2; }
            ROOT="$(cd "$2" 2>/dev/null && pwd)" || { echo "${GATE}: --root '$2' is not a directory" >&2; verdict ERROR; exit 2; }
            shift 2 ;;
        --print-example-config|--selftest)
            [ -f "$LIB" ] || { echo "${GATE}: BLIND — classifier library absent at ${LIB}" >&2; verdict ERROR; exit 2; }
            exec bash "$LIB" "$1" ;;
        -h|--help)
            sed -n '1,80p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown argument '$1'" >&2; verdict ERROR; exit 2 ;;
    esac
done

[ -f "$LIB" ] || { echo "${GATE}: BLIND — classifier library absent at ${LIB}" >&2; verdict ERROR; exit 2; }

# ── Binding discovery (flag -> guarded test seam -> project default) ────────
# verdict-affecting ambient override is guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set CM_WAIVER_CONFIG CM_WAIVER_CONFIG '' value
if [ -z "$config" ] && [ -n "${CM_WAIVER_CONFIG:-}" ]; then
    config="$CM_WAIVER_CONFIG"
fi
if [ -z "$config" ]; then
    default_binding="${ROOT}/docs/operator_decisions/waivers/binding.conf"
    if [ -f "$default_binding" ]; then
        config="$default_binding"
        echo "${GATE}: binding discovered at the project default: ${default_binding}"
    else
        echo "${GATE}: no binding at the project default (${default_binding}) — reported, not guessed"
    fi
fi

# A binding found by discovery (test seam or project default) must reach the classifier too: before this line only
# an explicit --config did, so a discovered binding was printed and then ignored (measured: rc 4 SKIP on a tree whose
# default binding was bound, 2027-01-01).
if [ -n "$config" ] && [ "$explicit_config" -eq 0 ]; then args+=("--config" "$config"); fi

out=""
rc=0
out="$(bash "$LIB" ${args[@]+"${args[@]}"} 2>&1)"
rc=$?
printf '%s\n' "$out" | grep -vE '^VERDICT: ' || true

# The classifier's exit code IS the class (0/1/2/4). Mapping it here rather than
# re-deriving it from the message text is what stops a BLIND from being read as
# an ordinary refusal (§11.4.273 — match structure, not substring).
case "$rc" in
    0)  echo "PASS ${GATE} — every in-scope waiver holds all three §11.4.271 conditions"; verdict PASS; exit 0 ;;
    1)  echo "FAIL ${GATE} — a waiver was REFUSED (§11.4.271(B)/(C)/(D), its gate reverts to blocking) or a register was required and is unbound"; verdict FAIL; exit 1 ;;
    4)  echo "SKIP ${GATE} — feature_disabled_by_config: no waiver-register binding on this host"; verdict SKIP; exit 4 ;;
    *)  echo "ERROR ${GATE} — config error or BLIND instrument (classifier exit ${rc})"; verdict ERROR; exit 2 ;;
esac
