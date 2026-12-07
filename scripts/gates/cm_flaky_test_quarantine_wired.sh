#!/usr/bin/env bash
# cm_flaky_test_quarantine_wired.sh — CM-FLAKY-TEST-QUARANTINE-WIRED gate
# (§11.4.248(A)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.248: flaky tests are the silent anti-bluff decay vector — "every flake
# conditions team to ignore red until real regression is dismissed as 'probably
# flaky, re-run'". Clause (A) bounds the remedy: a flaky test moves to
# `tests/quarantine/` (per §11.4.35), OPENS A TRACKED STABILISATION DEADLINE,
# and the blocking suite runs WITHOUT the quarantined test "so green means
# green"; "deadline past = §11.4.66 extension or violation".
#
# A quarantine directory alone is decoration. This gate asserts the CONDITION:
#   (i)   every quarantined test states a stabilisation DEADLINE and a TRACKED
#         ITEM id (§11.4.197 keeps the debt traceable);
#   (ii)  a deadline already ELAPSED without an extension record naming a FUTURE
#         deadline is a violation, named — never silently tolerated;
#   (iii) every declared blocking suite runner REFUSES the quarantine directory
#         (an exclusion marker on a line naming it) — otherwise the quarantined
#         test still blocks and "green means green" is false.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_flaky_test_quarantine_wired.sh [--root DIR]
#
# ── Inputs (consumer DATA — §11.4.35; no project path is hardcoded here) ─────
#   CM_QUARANTINE_DIR          repo-relative quarantine directory
#                              (default: tests/quarantine)
#   CM_QUARANTINE_DEADLINE_KEY header key naming the deadline
#                              (default: stabilisation-deadline)
#   CM_QUARANTINE_ITEM_KEY     header key naming the tracked item
#                              (default: quarantine-item)
#   CM_QUARANTINE_EXTENSION_KEY header key recording an extension + its new
#                              deadline (default: stabilisation-extension)
#   CM_BLOCKING_SUITE_RUNNERS  colon-separated repo-relative paths of the
#                              blocking suite runner(s) (default: empty)
#   CM_QUARANTINE_EXCLUDE_RE   extended regex marking an exclusion idiom
#                              (default: ! -path|--exclude-dir|--exclude|-prune|
#                              -not -path|skip)
#   CM_TODAY                   ISO date used as "today" (default: `date -u
#                              +%F`; set explicitly in tests for determinism)
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : `VERDICT: PASS|FAIL|BLIND|SKIP` + one line per finding
#   exit   : 0 PASS · 1 FAIL · 2 BLIND (extractor or config unusable) ·
#            3 SKIP (no quarantine directory AND no declared runner — latent,
#            never a PASS) · 64 usage
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None. Read-only.
#
# ── Honest boundary (§11.4.6) ────────────────────────────────────────────────
#   Proves each quarantined test carries a live, tracked, future-dated debt and
#   that the declared runner NAMES the quarantine dir beside an exclusion idiom.
#   It does NOT prove the runner's every code path honours it (branch-dependent
#   discovery is out of a text instrument's reach — the declared NOT-CHECKED
#   gap), and it does not judge whether a test genuinely is flaky; the
#   aggregator of §11.4.248(A) owns that.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.248(A) (mandate) · §11.4.248(B) (sibling: CM-PROTECTED-REGRESSION-
#   SPEC-GATE) · §11.4.197 (tracked item) · §11.4.50 (deterministic
#   consistency; the ideal quarantine is empty) · §11.4.201 · §1.1 (paired
#   test: cm_flaky_test_quarantine_wired_mutation_test.sh)
#   guide: docs/scripts/cm_flaky_test_quarantine_wired.md
# Classification: universal (§11.4.17).
set -uo pipefail

GATE="CM-FLAKY-TEST-QUARANTINE-WIRED"
ROOT="."
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        -h|--help) sed -n '1,62p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done

blind() { echo "VERDICT: BLIND"; echo "${GATE}: BLIND -- $1"; exit 2; }
[ -d "$ROOT" ] || blind "root not found: $ROOT"

# verdict-affecting ambient overrides are guarded (§11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1; anything else is
# IGNORED and the real default used (fail closed). The quarantine directory + key names decide WHAT is read, the runner and
# exclude pattern decide WHICH suites count as blocking, and CM_TODAY moves the deadline comparison itself.
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set QREL CM_QUARANTINE_DIR "tests/quarantine" value
cm_gate_env_set DKEY CM_QUARANTINE_DEADLINE_KEY "stabilisation-deadline" value
cm_gate_env_set IKEY CM_QUARANTINE_ITEM_KEY "quarantine-item" value
cm_gate_env_set XKEY CM_QUARANTINE_EXTENSION_KEY "stabilisation-extension" value
cm_gate_env_set RUNNERS CM_BLOCKING_SUITE_RUNNERS "" value
cm_gate_env_set XRE CM_QUARANTINE_EXCLUDE_RE "! -path|--exclude-dir|--exclude|-prune|-not -path|skip" value
cm_gate_env_set TODAY CM_TODAY "$(date -u +%F)" value
for v in "$QREL" "$DKEY" "$IKEY" "$XKEY"; do [ -n "$v" ] || blind "a declared quarantine key/path is empty"; done
printf '%s' "$TODAY" | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' || blind "CM_TODAY is not an ISO date: $TODAY"

qdir="$ROOT/$QREL"
findings=0
bad() { echo "${GATE}: FAIL -- $*"; findings=$((findings+1)); }

# ── CONTROL NEEDLE: the deadline instrument must SEE a known-present deadline,
#    and must NOT invent one where none exists. Both directions, before use.
probe=$(mktemp "${TMPDIR:-/tmp}/cm_ftq.XXXXXX")
printf '# %s: 2099-01-01\n# %s: ATM-001\n' "$DKEY" "$IKEY" > "$probe"
if ! grep -qE "(^|[^A-Za-z0-9_-])${DKEY}([^A-Za-z0-9_-]|)[: =]*[0-9]{4}-[0-9]{2}-[0-9]{2}" "$probe"; then
    rm -f "$probe"; blind "control needle not seen: the deadline extractor is blind"
fi
printf 'x\n' > "$probe"
if grep -qE "(^|[^A-Za-z0-9_-])${DKEY}([^A-Za-z0-9_-]|)[: =]*[0-9]{4}-[0-9]{2}-[0-9]{2}" "$probe"; then
    rm -f "$probe"; blind "control needle: the deadline extractor invents a deadline where none exists"
fi
rm -f "$probe"

# ── (i)+(ii) every quarantined test carries a live tracked debt ──────────────
n_q=0
if [ -d "$qdir" ]; then
    while IFS= read -r tf; do
        [ -n "$tf" ] || continue
        n_q=$((n_q+1))
        rel="${tf#"$ROOT"/}"
        dl=$(grep -oE "(^|[^A-Za-z0-9_-])${DKEY}([^A-Za-z0-9_-]|)[: =]*[0-9]{4}-[0-9]{2}-[0-9]{2}" "$tf" 2>/dev/null \
             | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | head -1)
        if [ -z "$dl" ]; then
            bad "$rel is quarantined with NO '$DKEY:' deadline — an untracked flake is a permanent exemption (§11.4.248(A))"
        fi
        it=$(grep -oE "(^|[^A-Za-z0-9_-])${IKEY}([^A-Za-z0-9_-]|)[: =]*[A-Za-z][A-Za-z0-9]*-[0-9]{3,}" "$tf" 2>/dev/null \
             | grep -oE '[A-Za-z][A-Za-z0-9]*-[0-9]{3,}' | head -1)
        if [ -z "$it" ]; then
            bad "$rel is quarantined with NO '$IKEY:' tracked item — the stabilisation debt is untraceable (§11.4.197)"
        fi
        if [ -n "$dl" ] && [ "$dl" \< "$TODAY" ]; then
            ext=$(grep -oE "(^|[^A-Za-z0-9_-])${XKEY}([^A-Za-z0-9_-]|)[: =]*[0-9]{4}-[0-9]{2}-[0-9]{2}" "$tf" 2>/dev/null \
                  | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | head -1)
            if [ -z "$ext" ]; then
                bad "$rel deadline $dl has ELAPSED (today $TODAY) with no '$XKEY:' record — §11.4.66 extension or violation"
            elif [ "$ext" \< "$TODAY" ]; then
                bad "$rel extension deadline $ext has itself elapsed (today $TODAY) — the exemption was never renewed"
            fi
        fi
    done < <(find "$qdir" -type f \( -name '*.sh' -o -name '*.py' -o -name '*.md' -o -name '*.*' \) 2>/dev/null)
fi

# ── (iii) the blocking suite refuses the quarantine directory ────────────────
if [ -n "$RUNNERS" ]; then
    IFS=':' read -r -a rlist <<< "$RUNNERS"
    for rel in "${rlist[@]}"; do
        [ -n "$rel" ] || continue
        rf="$ROOT/$rel"
        if [ ! -f "$rf" ]; then bad "declared blocking suite runner does not exist: $rel"; continue; fi
        hit=$(grep -nF -- "$QREL" "$rf" | grep -vE '^[0-9]+:[[:space:]]*#' | grep -E "$XRE" | head -1)
        if [ -z "$hit" ]; then
            bad "$rel names no exclusion of $QREL beside an exclusion idiom — the quarantined test still blocks, so green does not mean green"
        fi
    done
fi

if [ "$findings" -gt 0 ]; then echo "VERDICT: FAIL"; exit 1; fi
if [ ! -d "$qdir" ] && [ -z "$RUNNERS" ]; then
    echo "VERDICT: SKIP"
    echo "${GATE}: SKIP -- no quarantine directory ($QREL) and no declared runner: the discipline has no subject in this tree (§11.4.96 latent binding, never a PASS)"
    exit 3
fi
echo "VERDICT: PASS"
echo "${GATE}: PASS -- $n_q quarantined test(s), each with a live tracked deadline${RUNNERS:+; every declared runner refuses $QREL} (needle-certified)"
exit 0
