#!/usr/bin/env bash
# cm_host_limits_derived.sh — CM-HOST-LIMITS-DERIVED gate (operator mandate 2026-12-09; §12.6, §12.11, §12.12, §11.4.6).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# Hosts that run Constitution-driven projects range from 2 cores / 4 GiB to 128 cores / 1 TiB, so a host-dependent
# limit (memory floor or ceiling, RAM fraction, heap size, -j / worker count, thread or process limit, timeout,
# watchdog budget, sleep, load / PSI threshold, disk floor, scratch budget, retry or batch count) MUST be derived from
# capacity measured at run time (scripts/lib/host_capacity.sh), or sit behind a documented consumer override
# (§11.4.35), or carry a reviewed `host-limit: <derived|override|constant|test-fixture> <reason>` annotation.
# This gate FAILS on any NEW host-dependent literal in first-party tracked source that has none of those. Existing
# literals are listed in the ratchet baseline (config/host_limits/baseline.tsv, a multiset: one row per key with the
# count of identical lines); the gate FAILs on a new literal, on an extra copy, on a stale row (prune it in the same
# change) and on a baseline that allows more than the baseline at --base-ref (default: merge-base with main).
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_host_limits_derived.sh [--root <dir>] [--baseline <file>] [--base-ref <ref>|--no-base-ref]
#   default root: the constitution checkout this script lives in; default baseline: <root>/config/host_limits/baseline.tsv
#   default base ref: `git merge-base HEAD main` in <root> when it resolves (else the growth check is reported skipped)
#
# ── Inputs / Outputs ──────────────────────────────────────────────────────
#   tracked files (git ls-files) under scripts/ tests/ progressive/ actions/ plugins/ mcp/ upstreams/ skills/
#   templates/ and top-level scripts; submodules are separate repositories and are not scanned.
#   stdout: NEEDLES line, CORPUS line, NEW-LITERAL lines, BASELINE line, final `VERDICT:` line.
#
# ── Exit codes ────────────────────────────────────────────────────────────
#   0 PASS   no new unjustified host-dependent literal
#   1 FAIL   at least one new literal (each printed with path:line)
#   2 BLIND  an in-memory needle failed, the corpus control needle was not seen through the real file walk, a walked
#            file is unreadable, the corpus is empty, the baseline is missing or unreadable, the base-ref baseline
#            cannot be read, python3 is absent, the scanner crashed, or no `VERDICT:` line was printed
#            (an unproven instrument never reports PASS — §11.4.201(6)(7), §11.4.273)
#   64       usage error
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   None. Read-only; no network.
#
# ── Honest boundary (§11.4.6) ─────────────────────────────────────────────
#   The scanner is a regex classifier: it finds literal SHAPES (`timeout 30`, `-j 8`, `32 * 1048576`, ...). A
#   host-dependent number computed in an unusual way, or stored in a data file it does not read, is not seen; a
#   number in a string printed to the user is a false positive that is annotated or baselined. Derived/override
#   classification is per line (a derivation on the next line is not credited).
#
# host-limit-control-needle: timeout 7 — the scanner must see THIS comment line through its real file walk, or BLIND
#
# ── Cross-references ──────────────────────────────────────────────────────
#   scripts/host_limits/scan_host_literals.py (the one instrument) · scripts/lib/host_capacity.sh (the one deriver)
#   Paired mutation test: cm_host_limits_derived_mutation_test.sh · Guide: docs/scripts/cm_host_limits_derived.md
#
# Classification: universal (§11.4.17). Consumer data: the baseline file and the annotations.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
set -uo pipefail
GATE="CM-HOST-LIMITS-DERIVED"
_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
root="$(cd "$_here/../.." && pwd)"
scanner="$root/scripts/host_limits/scan_host_literals.py"   # the instrument always comes from THIS checkout, whatever --root says
baseline=""; base_ref=""; no_base=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root)     root="$(cd "${2:-.}" && pwd)" || { echo "VERDICT: BLIND ($GATE)"; exit 2; }; shift 2 ;;
    --baseline) baseline="${2:-}"; shift 2 ;;
    --base-ref) base_ref="${2:-}"; shift 2 ;;
    --no-base-ref) no_base=1; shift ;;
    -h|--help)  sed -n '2,50p' "${BASH_SOURCE[0]:-$0}"; exit 0 ;;
    *) echo "$GATE: unknown argument $1" >&2; exit 64 ;;
  esac
done
[ -n "$baseline" ] || baseline="$root/config/host_limits/baseline.tsv"
command -v python3 >/dev/null 2>&1 || { echo "$GATE: BLIND — python3 not found" >&2; echo "VERDICT: BLIND ($GATE)"; exit 2; }
[ -r "$scanner" ] || { echo "$GATE: BLIND — scanner not readable: $scanner" >&2; echo "VERDICT: BLIND ($GATE)"; exit 2; }
if [ "$no_base" -eq 0 ] && [ -z "$base_ref" ]; then
  base_ref="$(git -C "$root" merge-base HEAD main 2>/dev/null)" || base_ref=""
  [ -n "$base_ref" ] || echo "BASE: no merge-base with main in $root — baseline growth not checked"
fi
args=(--gate --root "$root" --baseline "$baseline"); [ -n "$base_ref" ] && args+=(--base-ref "$base_ref")
out="$(python3 "$scanner" "${args[@]}" 2>&1)"; rc=$?
printf '%s\n' "$out"
verdict="$(printf '%s\n' "$out" | sed -n 's/^VERDICT: \([A-Z]*\).*/\1/p' | tail -n 1)"
# an exit code is believed only together with the matching VERDICT line (a crash without one is BLIND)
case "$rc:$verdict" in
  0:PASS) exit 0 ;;
  1:FAIL) exit 1 ;;
  64:*)   exit 64 ;;
  *) echo "VERDICT: BLIND ($GATE: scanner exit $rc, verdict '${verdict:-none}')"; exit 2 ;;
esac
