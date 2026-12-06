#!/usr/bin/env bash
# cm_antimess_invariant_catalogue.sh — CM-ANTIMESS-INVARIANT-CATALOGUE gate (§11.4.233(A)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.233(A) mandates ONE machine-readable, consumer-owned catalogue enumerating every
# consistency invariant across the four persistent planes, each row carrying `{id, plane,
# desired-condition, detector, reconcile-class, evidence-shape}`, and says in the same
# breath that "an un-catalogued mess class is an honest tracked GAP, never silently claimed
# covered". A catalogue nobody validates decays into prose: a row can name a detector that
# does not exist, a plane can go uncovered, a duplicate id can quietly overwrite another
# invariant, and every downstream reader (the loop, the sweep, a reviewer) then trusts a
# ghost. This gate asserts the catalogue is REAL: structurally complete, closed-set valued,
# plane-complete, and naming only detectors that EXIST in the tree and are EXECUTABLE.
#
# ── The condition, not an artefact (D43) ─────────────────────────────────────
# Every check below is a property of the CATALOGUE'S CLAIM, never of a string planted in a
# file: a row that names a non-executable or absent detector fails because the inventory it
# asserts is false, not because a token is missing. The control needle does the same thing
# the gate does — it hands a deliberately false inventory to the SAME validator and requires
# a failure naming the ghost.
#
# ── What it FAILs on (exit 1) ────────────────────────────────────────────────
#   C2  a row without exactly SEVEN fields, or with an empty field
#   C3  an id outside `INV-<plane>-NN`, or an id used twice
#   C4  a plane outside {R,G,S,P}, or a plane with ZERO rows
#   C5  a reconcile_class outside {auto-safe, operator-gated} and not `owned-by:<CM-name>`
#   C6  a detector path that is absent, not a regular file, or NOT EXECUTABLE in this tree
#   C7  an evidence tag outside {verdict-log, tsv-row, exit-code, ratchet-count}
# Every offending row is printed as `FAIL: <line> <field> <reason>` (§11.4.32(3): name the
# rule and the offending path).
#
# ── What it reports BLIND (exit 2) on ───────────────────────────────────────
#   the catalogue is absent/unreadable        nothing was measured
#   the catalogue declares ZERO rows          an empty catalogue is not a clean one
#                                             (§11.4.201(6)) — a broken reader and a
#                                             fully-covered system look identical there
#   python3 absent, --repo not a directory    the instrument cannot run
#   the control needle fails                  the validator cannot reject a false inventory
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/gates/cm_antimess_invariant_catalogue.sh
#   bash scripts/gates/cm_antimess_invariant_catalogue.sh --repo /path/to/tree
#   bash scripts/gates/cm_antimess_invariant_catalogue.sh --config FILE --quiet
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   --repo DIR     the tree BOTH the catalogue and its detectors are resolved in
#                  (default: the tree that owns this gate). Detector paths are
#                  repository-relative, so a shadow tree needs both the catalogue and the
#                  detector files copied — which is what the mutation suite does.
#   --config FILE  the catalogue (default: <repo>/config/antimess_invariants.tsv)
#   --quiet        suppress the per-row `ROW:` lines; diagnoses and the verdict are kept
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout: the measured tree, one `ROW: <id> <plane> <detector> ok` line per row, the
#   control-needle result, a human verdict and a machine line beginning `PASS` / `FAIL` /
#   `BLIND` (what scripts/verify-all-constitution-rules.sh reads).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (never compliance, never a pass)
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   READ-ONLY on the measured tree. The needle writes one throwaway catalogue under
#   `$(mktemp -d)` and removes it on exit (§11.4.287(C)(3)).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   config/antimess_invariants.tsv                       — the catalogue
#   scripts/gates/cm_antimess_loop_is_a_guard.sh         — §11.4.233(E), the SAME rows,
#                                                          a different condition (each
#                                                          detector is a guard)
#   scripts/gates/cm_antimess_control_data_plane_split.sh — §11.4.233(F), the SAME rows,
#                                                          a different condition (no
#                                                          data-plane work)
#   §11.4.233 · §11.4.201(6) · §11.4.227(A) · §11.4.251 · §11.4.273 · §1.1
set -uo pipefail

GATE="CM-ANTIMESS-INVARIANT-CATALOGUE"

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

impl="$(mktemp "${TMPDIR:-/tmp}/amic_impl.XXXXXX")" || verdict_blind USAGE "mktemp failed; nothing was measured."
needle_dir=""
cleanup() { [ -n "${impl:-}" ] && rm -f -- "$impl"; [ -n "${needle_dir:-}" ] && [ -d "$needle_dir" ] && rm -rf -- "${needle_dir:?}"; }
trap cleanup EXIT

cat >"$impl" <<'PY'
import os, re, sys

PLANES = ("R", "G", "S", "P")
EVIDENCE = ("verdict-log", "tsv-row", "exit-code", "ratchet-count")
ID_RE = re.compile(r'^INV-([RGSP])-([0-9]{2})$')
CLASS_RE = re.compile(r'^(auto-safe|operator-gated|owned-by:CM-[A-Z0-9-]+)$')

def read_rows(path):
    rows = []
    with open(path, encoding='utf-8', errors='replace') as fh:
        for n, line in enumerate(fh, 1):
            line = line.rstrip("\n")
            if not line.strip() or line.lstrip().startswith('#'):
                continue
            rows.append((n, line.split("\t")))
    return rows

def validate(repo, path):
    """The ONE validator. Returns (status, rows_ok, diagnostics).

    status: 'PASS' | 'FAIL' | 'BLIND'
    A diagnostic is a (line, field, reason) triple so every refusal names its evidence
    (§11.4.201(5)).
    """
    rows = read_rows(path)
    if not rows:
        return "BLIND", 0, [(0, "catalogue", "declares ZERO rows — an empty catalogue and a "
                                           "fully-covered system are indistinguishable there")]
    bad = []
    seen_ids = {}
    planes = {p: 0 for p in PLANES}
    okrows = 0
    for n, f in rows:
        if len(f) != 7:
            bad.append((n, "fields", f"carries {len(f)} fields, want exactly 7")); continue
        inv_id, plane, condition, detector, paired, klass, evidence = (x.strip() for x in f)
        row_fail = []
        for name, val in (("id", inv_id), ("plane", plane), ("desired_condition", condition),
                          ("detector", detector), ("paired_test", paired),
                          ("reconcile_class", klass), ("evidence", evidence)):
            if not val:
                row_fail.append((n, name, "is empty"))
        m = ID_RE.match(inv_id)
        if not m:
            row_fail.append((n, "id", f"'{inv_id}' does not match INV-<R|G|S|P>-NN"))
        else:
            if inv_id in seen_ids:
                row_fail.append((n, "id", f"'{inv_id}' is already used on line {seen_ids[inv_id]}"))
            else:
                seen_ids[inv_id] = n
        if plane not in PLANES:
            row_fail.append((n, "plane", f"'{plane}' is not one of {sorted(PLANES)}"))
        else:
            planes[plane] += 1
            if m and m.group(1) != plane:
                row_fail.append((n, "plane", f"'{plane}' disagrees with the id's own plane '{m.group(1)}'"))
        dp = os.path.join(repo, detector)
        if detector and not os.path.isfile(dp):
            row_fail.append((n, "detector", f"'{detector}' does not exist in the measured tree"))
        elif detector and not os.access(dp, os.X_OK):
            row_fail.append((n, "detector", f"'{detector}' is not executable, so it cannot decide anything"))
        if not CLASS_RE.match(klass):
            row_fail.append((n, "reconcile_class", f"'{klass}' is outside the closed set"))
        if evidence not in EVIDENCE:
            row_fail.append((n, "evidence", f"'{evidence}' is not one of {list(EVIDENCE)}"))
        if row_fail:
            bad.extend(row_fail)
        else:
            okrows += 1
    for p in PLANES:
        if planes[p] == 0:
            bad.append((0, "plane", f"plane '{p}' carries ZERO invariants — an uncovered plane is "
                                    f"a mess class nobody watches (§11.4.233(A))"))
    if bad:
        return "FAIL", okrows, bad
    return "PASS", okrows, []

def cmd_measure(repo, path):
    status, okrows, diags = validate(repo, path)
    if status == "FAIL":
        for n, field, reason in diags:
            print(f"FAIL: line {n} {field}: {reason}")
        print("FAIL catalogue-invalid"); return 1
    if status == "BLIND":
        for n, field, reason in diags:
            print(f"BLIND: {field}: {reason}")
        print("BLIND empty-catalogue"); return 2
    rows = read_rows(path)
    for n, f in rows:
        print(f"ROW: {f[0]} {f[1]} {f[3]} ok")
    print(f"PASS rows={okrows} planes=4"); return 0

def cmd_needle(tmp, repo):
    """Same validator, a deliberately FALSE inventory. It MUST be refused."""
    os.makedirs(tmp, exist_ok=True)
    good = os.path.join(tmp, "needle_good.tsv")
    ghost = os.path.join(tmp, "needle_ghost.tsv")
    dup = os.path.join(tmp, "needle_dup.tsv")
    head = ("# fixture\n"
            "INV-R-01\tR\tcondition\tscripts/gates/cm_hub_engine_no_ownorg_nesting.sh\t"
            "scripts/gates/cm_hub_engine_no_ownorg_nesting_mutation_test.sh\tauto-safe\texit-code\n"
            "INV-G-01\tG\tcondition\tscripts/gates/cm_anchor_block_integrity.sh\t"
            "scripts/gates/cm_anchor_block_integrity_mutation_test.sh\tauto-safe\tverdict-log\n"
            "INV-S-01\tS\tcondition\tscripts/gates/cm_zero_findings_monotone_ratchet.sh\t"
            "scripts/gates/cm_zero_findings_monotone_ratchet_mutation_test.sh\tauto-safe\tratchet-count\n"
            "INV-P-01\tP\tcondition\tscripts/gates/cm_codegraph_single_writer.sh\t"
            "scripts/gates/cm_codegraph_single_writer_mutation_test.sh\toperator-gated\texit-code\n")
    open(good, "w").write(head)
    open(ghost, "w").write(head + "INV-G-02\tG\tcondition\tscripts/gates/no_such_detector.sh\t"
                                 "scripts/gates/no_such_test.sh\tauto-safe\tverdict-log\n")
    open(dup, "w").write(head + "INV-G-01\tG\tcondition\tscripts/gates/cm_anchor_block_integrity.sh\t"
                               "scripts/gates/cm_anchor_block_integrity_mutation_test.sh\tauto-safe\tverdict-log\n")
    ok = True
    st, _, _ = validate(repo, good)
    if st != "PASS":
        print(f"NEEDLE valid-fixture expected PASS got {st}"); ok = False
    st, _, d = validate(repo, ghost)
    if st != "FAIL" or not any("does not exist" in r for _, _, r in d):
        print(f"NEEDLE ghost-detector expected FAIL naming the ghost, got {st}"); ok = False
    st, _, d = validate(repo, dup)
    if st != "FAIL" or not any("already used" in r for _, _, r in d):
        print(f"NEEDLE duplicate-id expected FAIL naming the reuse, got {st}"); ok = False
    print("NEEDLE PASS rejects-false-inventory" if ok else "NEEDLE FAIL validator-too-lenient")
    return 0 if ok else 1

if __name__ == "__main__":
    mode = sys.argv[1]
    if mode == "measure":
        sys.exit(cmd_measure(sys.argv[2], sys.argv[3]))
    if mode == "needle":
        sys.exit(cmd_needle(sys.argv[2], sys.argv[3]))
    sys.exit(2)
PY

out="$(python3 "$impl" measure "$repo" "$config")"; rc=$?
if [ "$quiet" -eq 1 ]; then printf '%s\n' "$out" | grep -v '^ROW[: ]' || true; else printf '%s\n' "$out"; fi

case "$rc" in
    0) ;;
    1) verdict_fail "the declared invariant catalogue is incomplete or names a detector the tree does not provide; see the named lines." ;;
    *) verdict_blind UNVERIFIED "the catalogue could not be measured (see the line above); nothing is claimed." ;;
esac

needle_dir="$(mktemp -d "${TMPDIR:-/tmp}/amic_needle.XXXXXX")" || verdict_blind USAGE "mktemp failed, so the control needle cannot run."
n_out="$(python3 "$impl" needle "$needle_dir" "$repo")"; n_rc=$?
printf '%s\n' "$n_out"
[ "$n_rc" -eq 0 ] || verdict_blind BLIND "the validator accepted a catalogue naming a ghost detector or a reused id, so its verdict on the real catalogue is a blind instrument talking (§11.4.201(6)/(7)(b))."

rows="$(printf '%s\n' "$out" | grep -c '^ROW[: ]' || true)"
verdict_pass "all ${rows} declared invariants resolve to an executable detector in this tree, every plane is covered, and the validator was needle-proven able to refuse a false inventory."
