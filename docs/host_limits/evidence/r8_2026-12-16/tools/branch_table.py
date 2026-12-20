#!/usr/bin/env python3
"""Review r7 (round-2 fixer): the fallback / override / error-branch table.

Joins the branch enumeration (enumerate_error_branches.py + branches_added.py: file, line, marker, text, status) with
the sweep results (branch_sweep.py TSVs: line, marker, spot, mutant line, result, detail) and with the hand-written
dispositions below (precheck rows: the paired mutant that covers each; spots argued equivalent or unreachable).

Usage: branch_table.py <root> <status tsv> <sweep tsv for host_capacity> <sweep tsv for the scanner> <sweep tsv for the gate>
       [<re-run tsv for host_capacity> <re-run tsv for the scanner> <re-run tsv for the gate>]
A re-run TSV (branch_sweep.py --only, after test-only fixes, same production text) replaces the rows of the lines it
covers. Prints a TSV: file, line, marker, status, spots, killed, other, disposition.
Control needles (§11.4.273): every sweep table must hold at least one KILLED row, and every hand-written anchor must
match exactly one line of the enumeration (else BLIND, exit 2).
"""
import sys

HC = "scripts/lib/host_capacity.sh"
PC = "scripts/fastcycle/review/lib/precheck_pack_run.py"
SC = "scripts/host_limits/scan_host_literals.py"
GT = "scripts/gates/cm_host_limits_derived.sh"
ROOT = ""

# precheck: the added rows are covered by the paired mutants of test_precheck_mem_cap_host_adaptive.py --mutations
# (mapped in main() by the row text). Spots argued equivalent or unreachable (not killed by any test, by construction); anchor -> reason
ARGUED = {   # (file, function header, line text): the first line after the header that contains the text
    (HC, "hc_derive_pids_binding() (", '_r=$(hc_derive_thread_reserve "$_l" "$_c") || return 2'):
        "unreachable: _l and _c are already checked numeric and >= 1 on the lines above, so hc_derive_thread_reserve "
        "cannot fail here",
    (HC, "hc_derive_pids_binding() (", '[ -n "$_out" ] || return 2'):
        "unreachable: an empty or comma-edged level list returns 2 above, and every level either returns 2 or sets _out",
    (HC, "hc_jobs() (", "|| _mem_cap=1"):
        "unreachable: the nocpu call takes the same measured arguments as the call above, which succeeded, and nocpu "
        "drops a bound, it never adds a refusal",
}


def load(p):
    rows = [l.rstrip("\n").split("\t") for l in open(p, encoding="utf-8")]
    return rows[1:] if rows and rows[0][0] in ("file", "line") else rows


def main():
    global ROOT
    if len(sys.argv) not in (6, 9):
        print(__doc__, file=sys.stderr)
        return 64
    ROOT, st, s_hc, s_sc, s_gt = sys.argv[1:6]
    status = load(st)
    sweeps = {HC: load(s_hc), SC: load(s_sc), GT: load(s_gt)}
    reruns = {}
    if len(sys.argv) == 9:
        reruns = {HC: load(sys.argv[6]), SC: load(sys.argv[7]), GT: load(sys.argv[8])}
    for f, rows in list(sweeps.items()) + list(reruns.items()):
        if not any(len(r) > 4 and r[4] == "KILLED" for r in rows):
            print(f"BLIND: no KILLED row in a sweep table of {f}", file=sys.stderr)
            return 2
    for f, rows in reruns.items():   # the re-run replaces every row of each line it covers
        lines = {int(r[0]) for r in rows}
        sweeps[f] = [r for r in sweeps[f] if int(r[0]) not in lines] + rows
    argued_line = {}
    for (f, header, text), why in ARGUED.items():
        src = open(f"{ROOT}/{f}", encoding="utf-8").read().split("\n")
        heads = [i for i, ln in enumerate(src) if ln.startswith(header)]
        if len(heads) != 1:
            print(f"BLIND: argued header {header!r} matches {len(heads)} lines", file=sys.stderr)
            return 2
        after = [i + 1 for i in range(heads[0] + 1, len(src)) if text in src[i]]
        if not after or not any(r[0] == f and int(r[1]) == after[0] for r in status):
            print(f"BLIND: argued line {text!r} after {header!r} is not an enumerated branch row", file=sys.stderr)
            return 2
        argued_line[(f, after[0])] = why
    print("file\tline\tmarker\tstatus\tspots\tkilled\tother\tdisposition")
    for f, ln, marker, text, stat in status:
        n = int(ln)
        if f == PC:
            if stat != "added":
                disp = "pre-existing on main a420d8c7, not changed by this vehicle, not swept (owed, findings row 19)"
            elif text.strip().startswith("except (OSError, ValueError"):
                disp = "R7-P1, R7-P2, R7-P3 (each exception type dropped from the handler)"
            elif text.strip() == "except OSError:":
                disp = "R7-P6 (the return becomes 0, not None), R7-P8 (handler narrowed to ValueError)"
            elif text.strip() == "return None":
                disp = "R7-P6 / R7-P7 (the no-chain exits return exactly None)"
            elif text.strip().startswith('raise ValueError(f"{fp}: {v!r}")'):
                disp = "R7-P9 (a malformed limit value is skipped instead of raised)"
            else:
                disp = "UNMAPPED"
            print(f"{f}\t{n}\t{marker}\t{stat}\t-\t-\t-\t{disp}")
            continue
        res = [r for r in sweeps[f] if int(r[0]) == n]
        spots = [r for r in res if r[4] != "-"]
        killed = [r for r in spots if r[4] == "KILLED"]
        other = [r for r in spots if r[4] != "KILLED"]
        if stat != "added":
            disp = "pre-existing on main, not swept"
        elif not spots:
            disp = "no spot (prose, comment or a branch with nothing to mutate)"
        elif not other:
            disp = "every spot KILLED; first failing check: " + killed[0][5][:120]
        elif (f, n) in argued_line:
            disp = "ARGUED " + "/".join(r[2] for r in other) + ": " + argued_line[(f, n)]
        else:
            disp = "OPEN: " + "; ".join(f"{r[2]} {r[4]}" for r in other)
        print(f"{f}\t{n}\t{marker}\t{stat}\t{len(spots)}\t{len(killed)}\t{len(other)}\t{disp}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
