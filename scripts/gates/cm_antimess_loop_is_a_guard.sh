#!/usr/bin/env bash
# cm_antimess_loop_is_a_guard.sh — CM-ANTIMESS-LOOP-IS-A-GUARD gate (§11.4.233(E)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.233(E) states the requirement twice: "Every detector ships golden-TRUE +
# golden-FALSE-with-carrier fixtures (§11.4.107(10)); a false-positive REFUSAL of a clean
# state is a §11.4.201(1) FAIL-bluff exactly as a false-negative PASS is a §11.4 PASS-bluff".
# §11.4.115(F) supplies the mechanical half: "a guard never observed FAILing on the
# genuinely-broken artifact is unvalidated instrumentation and mints no verdicts". A
# catalogue that names detectors nobody ever tested is the organisation-layer instance of
# exactly that — the loop is registered, so it is believed, and nothing can prove it can
# refuse.
#
# This gate asserts the GUARD-NESS of every declared detector, and nothing else. It
# deliberately does NOT re-check the catalogue's schema, its plane coverage or its
# reconcile classes: those are CM-ANTIMESS-INVARIANT-CATALOGUE's condition, and restating
# them here would be the second-source-of-truth decay §11.4.251 forbids. One catalogue,
# three independently-failing conditions.
#
# ── The condition (D43), asserted on the CLAIM ──────────────────────────────
#   C1  the row declares a `paired_test` at all
#   C2  that file EXISTS in the measured tree and is a regular file
#   C3  it is EXECUTABLE, so a seam or a human can actually run it
#   C4  it is NOT the detector itself (a detector certifying itself is the §11.4.249
#       gate=verifier collapse, not a paired test)
#   C5  it is not merely the detector with a different suffix in a directory that holds no
#       tests — the file must be a distinct, existing path (C2 already forces existence; C4
#       and C5 together forbid the trivial aliases)
#
# What this gate CANNOT see, stated as the honest boundary (§11.4.6): that the paired test
# really asserts the detector's own refusal and really ships a golden-good AND a
# golden-bad fixture. A text instrument cannot read intent; that half stays with
# §11.4.107(10) review and with the detector's own suite.
#
# ── What it reports BLIND (exit 2) on ───────────────────────────────────────
#   catalogue absent / zero rows / python3 absent / --repo invalid /
#   the control needle fails (the validator accepted a ghost paired test)
#
# ── Usage / Inputs / Outputs / Exit codes ───────────────────────────────────
#   bash scripts/gates/cm_antimess_loop_is_a_guard.sh [--repo DIR] [--config FILE] [--quiet]
#   exit 0 PASS · 1 FAIL (a named detector has no runnable paired test) · 2 BLIND
#   stdout: the measured tree, one `ROW: <id> <paired_test> ok` line per row, the needle
#   result, a human verdict and a machine line beginning PASS / FAIL / BLIND.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   READ-ONLY on the measured tree; the needle uses one throwaway catalogue under
#   `$(mktemp -d)`.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   config/antimess_invariants.tsv                        — the shared catalogue
#   scripts/gates/cm_antimess_invariant_catalogue.sh      — §11.4.233(A) (Catalogue schema)
#   scripts/gates/cm_antimess_control_data_plane_split.sh — §11.4.233(F) (plane split)
#   §11.4.233(E) · §11.4.107(10) · §11.4.115(F) · §11.4.201(1) · §11.4.249 · §11.4.251 · §1.1
set -uo pipefail

GATE="CM-ANTIMESS-LOOP-IS-A-GUARD"

verdict_pass() { echo "✅ $GATE: PASS — $*"; echo "PASS $GATE — $*"; exit 0; }
verdict_fail() { echo "❌ $GATE: FAIL — $*"; echo "FAIL $GATE — $*"; exit 1; }
verdict_blind() { echo "⚠ $GATE: BLIND [$1] — $2"; echo "BLIND $GATE [$1] — $2"; exit 2; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate_repo="$(cd "$here/../.." && pwd)"
repo="$gate_repo"; config=""; quiet=0
while [ $# -gt 0 ]; do
    case "$1" in
        --repo)   repo="${2:-}"; shift 2 ;;
        --config) config="${2:-}"; shift 2 ;;
        --quiet)  quiet=1; shift ;;
        -h|--help)
            awk 'NR>1 && /^#/ { sub(/^# ?/, ""); print; seen=1; next }
                 NR>1 && /^$/ { if (seen) exit; next }
                 NR>1 { exit }' "${BASH_SOURCE[0]}"
            exit 0 ;;
        *) verdict_blind USAGE "unknown argument '$1'; nothing was measured." ;;
    esac
done
[ -n "$repo" ] && [ -d "$repo" ] || verdict_blind USAGE "the tree to measure '$repo' is not a directory; nothing was measured."
repo="$(cd "$repo" && pwd)"
[ -n "$config" ] || config="$repo/config/antimess_invariants.tsv"
[ -f "$config" ] && [ -r "$config" ] || verdict_blind USAGE "the invariant catalogue '$config' is absent or unreadable; nothing was measured."
command -v python3 >/dev/null 2>&1 || verdict_blind USAGE "python3 is required; nothing was measured."

echo "$GATE: measuring repo=$repo"
echo "$GATE: catalogue=$config"

impl="$(mktemp "${TMPDIR:-/tmp}/amlg_impl.XXXXXX")" || verdict_blind USAGE "mktemp failed; nothing was measured."
needle_dir=""
cleanup() { [ -n "${impl:-}" ] && rm -f -- "$impl"; [ -n "${needle_dir:-}" ] && [ -d "$needle_dir" ] && rm -rf -- "${needle_dir:?}"; }
trap cleanup EXIT

cat >"$impl" <<'PY'
import os, sys

def rows(path):
    out = []
    with open(path, encoding='utf-8', errors='replace') as fh:
        for n, line in enumerate(fh, 1):
            line = line.rstrip("\n")
            if not line.strip() or line.lstrip().startswith('#'):
                continue
            out.append((n, line.split("\t")))
    return out

def validate(repo, path):
    rs = rows(path)
    if not rs:
        return "BLIND", 0, [(0, "guarded", "the catalogue declares ZERO rows, so guard-ness was not measured")]
    bad, okrows = [], 0
    for n, f in rs:
        if len(f) < 7:
            bad.append((n, "paired_test", f"row carries {len(f)} fields, so no paired_test is declared")); continue
        inv_id, detector, paired = f[0].strip(), f[3].strip(), f[4].strip()
        if not paired:
            bad.append((n, "paired_test", f"{inv_id} declares no paired test — an untested detector mints no verdicts (§11.4.115(F))")); continue
        pp = os.path.join(repo, paired)
        if not os.path.isfile(pp):
            bad.append((n, "paired_test", f"{inv_id} names '{paired}', which does not exist in the measured tree")); continue
        if not os.access(pp, os.X_OK):
            bad.append((n, "paired_test", f"{inv_id} names '{paired}', which is not executable")); continue
        if os.path.normpath(paired) == os.path.normpath(detector):
            bad.append((n, "paired_test", f"{inv_id} names the DETECTOR ITSELF as its paired test — that is the §11.4.249 gate=verifier collapse, not a §1.1 mutation test")); continue
        okrows += 1
    if bad:
        return "FAIL", okrows, bad
    return "PASS", okrows, []

def cmd_measure(repo, path):
    st, okrows, diags = validate(repo, path)
    if st == "FAIL":
        for n, field, reason in diags:
            print(f"FAIL: line {n} {field}: {reason}")
        print("FAIL untested-detector"); return 1
    if st == "BLIND":
        print(f"BLIND: {diags[0][2]}"); return 2
    for n, f in rows(path):
        print(f"ROW: {f[0]} {f[4].strip()} ok")
    print(f"PASS rows={okrows}"); return 0

def cmd_needle(tmp, repo):
    os.makedirs(tmp, exist_ok=True)
    good = os.path.join(tmp, "good.tsv")
    ghost = os.path.join(tmp, "ghost.tsv")
    selfref = os.path.join(tmp, "selfref.tsv")
    base = ("INV-R-01\tR\tc\tscripts/gates/cm_hub_engine_no_ownorg_nesting.sh\t"
            "scripts/gates/cm_hub_engine_no_ownorg_nesting_mutation_test.sh\tauto-safe\texit-code\n"
            "INV-G-01\tG\tc\tscripts/gates/cm_anchor_block_integrity.sh\t"
            "scripts/gates/cm_anchor_block_integrity_mutation_test.sh\tauto-safe\tverdict-log\n"
            "INV-S-01\tS\tc\tscripts/gates/cm_zero_findings_monotone_ratchet.sh\t"
            "scripts/gates/cm_zero_findings_monotone_ratchet_mutation_test.sh\tauto-safe\tratchet-count\n"
            "INV-P-01\tP\tc\tscripts/gates/cm_codegraph_single_writer.sh\t"
            "scripts/gates/cm_codegraph_single_writer_mutation_test.sh\toperator-gated\texit-code\n")
    open(good, "w").write(base)
    open(ghost, "w").write(base + "INV-G-02\tG\tc\tscripts/gates/cm_anchor_seam_coverage.sh\t"
                                 "scripts/gates/absent_paired_test.sh\tauto-safe\tverdict-log\n")
    open(selfref, "w").write(base + "INV-G-03\tG\tc\tscripts/gates/cm_anchor_seam_coverage.sh\t"
                                  "scripts/gates/cm_anchor_seam_coverage.sh\tauto-safe\tverdict-log\n")
    ok = True
    st, _, _ = validate(repo, good)
    if st != "PASS":
        print(f"NEEDLE valid-fixture expected PASS got {st}"); ok = False
    st, _, d = validate(repo, ghost)
    if st != "FAIL" or not any("does not exist" in r for _, _, r in d):
        print(f"NEEDLE ghost-paired-test expected FAIL, got {st}"); ok = False
    st, _, d = validate(repo, selfref)
    if st != "FAIL" or not any("DETECTOR ITSELF" in r for _, _, r in d):
        print(f"NEEDLE self-referencing-paired-test expected FAIL, got {st}"); ok = False
    print("NEEDLE PASS rejects-untested-detector" if ok else "NEEDLE FAIL validator-too-lenient")
    return 0 if ok else 1

if __name__ == "__main__":
    if sys.argv[1] == "measure":
        sys.exit(cmd_measure(sys.argv[2], sys.argv[3]))
    if sys.argv[1] == "needle":
        sys.exit(cmd_needle(sys.argv[2], sys.argv[3]))
    sys.exit(2)
PY

out="$(python3 "$impl" measure "$repo" "$config")"; rc=$?
if [ "$quiet" -eq 1 ]; then printf '%s\n' "$out" | grep -v '^ROW[: ]' || true; else printf '%s\n' "$out"; fi
case "$rc" in
    0) ;;
    1) verdict_fail "at least one declared detector has no runnable paired test; the loop is registered but not proven able to refuse." ;;
    *) verdict_blind UNVERIFIED "guard-ness could not be measured (see the line above); nothing is claimed." ;;
esac

needle_dir="$(mktemp -d "${TMPDIR:-/tmp}/amlg_needle.XXXXXX")" || verdict_blind USAGE "mktemp failed, so the control needle cannot run."
n_out="$(python3 "$impl" needle "$needle_dir" "$repo")"; n_rc=$?
printf '%s\n' "$n_out"
[ "$n_rc" -eq 0 ] || verdict_blind BLIND "the validator accepted a detector whose paired test is a ghost or is the detector itself, so its verdict here is a blind instrument talking."

rows="$(printf '%s\n' "$out" | grep -c '^ROW[: ]' || true)"
verdict_pass "all ${rows} declared detectors name a distinct, existing, executable paired test, and the validator was needle-proven able to refuse an untested detector. Honest boundary: it proves a paired test EXISTS and is runnable — that it really ships a golden-good AND a golden-bad fixture stays §11.4.107(10) review territory."
