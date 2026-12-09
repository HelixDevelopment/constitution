#!/usr/bin/env python3
# ============================================================================
# test_memlimit_mutate.py — mutant table for the COMPUTED memory limits of codegraph_safe.sh
# ============================================================================
# Purpose      Single-edit mutants of the computed memory model (compute_mem_model / resolve_mem_floor / preflight heap
#              and scope), the policy DATA (mem_policy.conf), the run ledger + memory tripwire (supervisor) and the heap
#              probe (heap_probe.cjs). Each MUST turn the named unit case(s) of test_unit_safe.sh (U71-U90) RED (paired
#              §1.1 mutation: a test that cannot fail is decoration). A1-A8 = the round-1 reviewer's mutants re-expressed
#              for the computed design (the tracked limits file they edited no longer exists): A1/A2 policy value
#              changes, A3 policy deleted, A4 convention-path auto-discovery disabled, A5 lower bound 0, A6 heap =
#              MemAvailable instead of /2, A7 trailing-comment tolerance removed (the reviewer's equivalent file edit is
#              now an input of U86, so the suite must stay GREEN on it and RED when the tolerance goes), A8 = the whole
#              suite run from a relocated copy (that is how this harness runs: its GOLD run is A8). M01-M21 = author
#              mutants (M15-M21, A9: memory pressure / PSI). NC = NEGATIVE CONTROL (identity edit, every case must stay green).
# Usage        test_memlimit_mutate.py --list                  (id<TAB>red-cases<TAB>what)
#              test_memlimit_mutate.py --apply <id> <copy-dir> (edits the copy in place)
# Inputs       a COPY of the codegraph tooling dir (never the real tree)
# Outputs      exit 0 applied (every anchor found EXACTLY once) / 1 anchor missing or ambiguous / 2 usage
# Side effects edits or deletes files under <copy-dir> only
# Dependencies python3 (stdlib)
# Cross-refs   test_unit_safe.sh U71-U90, ../codegraph_safe.sh, ../mem_policy.conf, ../heap_probe.cjs,
#              test_memlimit_mutations.sh
# ============================================================================
import os
import sys

SAFE = "codegraph_safe.sh"
POL = "mem_policy.conf"
PROBE = "heap_probe.cjs"
DELETE = object()

# id, [(file, anchor, replacement-or-DELETE), ...] (each anchor must occur exactly once), RED cases ("NONE" = stays green), what
M = [
    ("A1", [(POL, "\nreserve_pct=10\n", "\nreserve_pct=9\n")], "U71,U72", "policy reserve_pct 10 -> 9"),
    ("A2", [(POL, "\nneed_heap_margin_pct=25\n", "\nneed_heap_margin_pct=50\n")], "U73", "policy need_heap margin 25 -> 50"),
    ("A3", [(POL, None, DELETE)], "U71,U78", "policy file deleted"),
    ("A4", [(SAFE, 'elif [ -e "$P/$FLOOR_CONV_FILE" ] || [ -L "$P/$FLOOR_CONV_FILE" ]; then', "elif false; then")],
     "U86", "convention-path auto-discovery disabled"),
    ("A5", [(SAFE, 'if [ "$FLOOR_KB" -lt $(( MM_NEED_HEAP_KB + MM_NATIVE_KB )) ]; then', 'if [ "$FLOOR_KB" -lt 0 ]; then')],
     "U77", "lower bound 0"),
    ("A6", [(SAFE, "heap_kb=$(( mem / 2 ))", "heap_kb=$(( mem ))")], "U71,U73,U76", "heap = MemAvailable (not /2)"),
    ("A7", [(SAFE, "s/[[:space:]]*#.*$//; s/[[:space:]]*$//", "s/[[:space:]]*$//")], "U86", "trailing-comment tolerance removed"),
    ("M01", [(SAFE, 'if [ "$fk" -lt "$MM_FLOOR_KB" ] && [ -z "$FLOOR_DECISION" ]; then', 'if [ "$fk" -lt "$MM_FLOOR_KB" ]; then')],
     "U77", "operator_decision ignored (a lowered floor is refused even with a recorded decision)"),
    ("M02", [(SAFE, 'if [ "$fk" -lt "$MM_FLOOR_KB" ] && [ -z "$FLOOR_DECISION" ]; then', "if false; then")],
     "U77", "file may LOWER the floor without an operator decision"),
    ("M03", [(SAFE, "    if [ $(( 2 * (MM_NATIVE_KB + MM_RESERVE_KB) )) -gt \"$MM_FLOOR_KB\" ]; then", "    if false; then")],
     "U87", "2 x (native + reserve) term dropped (heap = MemAvailable/2 could leave less than the reserve)"),
    ("M04", [(SAFE, 'read_mem_ledger "$CGD/index_runs/mem_ledger.tsv" "$POL_ledger_window"', 'read_mem_ledger "$CGD/index_runs/mem_ledger.tsv" 1000000')],
     "U73", "ledger window ignored (an old outlier row keeps raising the floor)"),
    ("M05", [(SAFE, "-p MemorySwapMax=0 -p OOMPolicy=continue --)", "-p OOMPolicy=continue --)")], "U80", "MemorySwapMax=0 dropped from the scope"),
    ("M06", [(SAFE, 'if [ "$trip" -gt 0 ] && [ "$ma" -lt "$trip" ]; then', "if false; then")], "U83", "memory tripwire disabled"),
    ("M07", [(SAFE, '[ "$heap_kb" -le $(( MM_CAP_KB - MM_NATIVE_KB )) ] || heap_kb=$(( MM_CAP_KB - MM_NATIVE_KB ))', ":")],
     "U87", "heap not capped at cap - native"),
    ("M08", [(SAFE, "MM_NATIVE_KB=$(( MM_NEED_HEAP_KB * POL_native_default_pct / 100 ))", "MM_NATIVE_KB=0")], "U71,U76", "unmeasured native default 0"),
    ("M09", [(SAFE, "MM_CAP_KB=$(( t * 60 / 100 ))", "MM_CAP_KB=$(( t * 90 / 100 ))")], "U71,U74", "cap 90% of MemTotal (§12.6 is 60%)"),
    ("M10", [(SAFE, 'if [ -n "$HEAP_PROBE_OUT" ]; then export CG_SAFE_HEAP_PROBE_OUT="$HEAP_PROBE_OUT"; else unset CG_SAFE_HEAP_PROBE_OUT; fi', ":")],
     "U82", "heap probe output path not exported to the indexer"),
    ("M11", [(SAFE, '            local tml; tml="$(mem_ledger_row "$hwm" 143)"; printf \'%s\\n\' "$tml"', '            local tml="MEM_LEDGER: SKIP (mutant)"')],
     "U83", "tripwire does not record the measured peak"),
    ("M12", [(PROBE, "      flush();\n      if (process.listenerCount(sig) === 1) {", "      if (process.listenerCount(sig) === 1) {")],
     "U85", "probe no longer flushes on SIGTERM"),
    ("M13", [(SAFE, "scope_kb=$(( (CG_SAFE_HEAP_MB * 1024 + MM_NATIVE_KB) * (100 + POL_scope_margin_pct) / 100 ))",
              "scope_kb=$(( (CG_SAFE_HEAP_MB * 1024 + MM_NATIVE_KB) * 200 / 100 ))")], "U80", "scope MemoryMax margin not from policy"),
    ("M14", [(SAFE, "k++; h[k] = $3 + 0; nt[k] = $4 - $3; next }", "k++; h[k] = $3 + 0; nt[k] = $4; next }")],
     "U73", "native taken as the whole RSS instead of RSS - heap"),
    ("A9", [(POL, "\npsi_full_avg10_max_pct=2\n", "\npsi_full_avg10_max_pct=3\n")], "U89", "policy PSI full limit 2 -> 3 (policy really read)"),
    ("M15", [(SAFE, 'if [ "$ps" -gt $(( POL_psi_some_avg10_max_pct * 100 )) ]; then', "if false; then")], "U89", "PSI some gate disabled"),
    ("M16", [(SAFE, 'if [ "$pf" -gt $(( POL_psi_full_avg10_max_pct * 100 )) ]; then', "if false; then")], "U89", "PSI full gate disabled"),
    ("M17", [(SAFE, 'if [ "$pf" -gt $(( POL_psi_full_avg10_max_pct * 100 )) ]; then', 'if [ "$pf" -ge $(( POL_psi_full_avg10_max_pct * 100 )) ]; then')],
     "U89", "PSI full gate inclusive (a value exactly at the limit refused)"),
    ("M18", [(SAFE, '        2)  echo "mem_psi=SKIP', '        2)  ok=1; echo "mem_psi=SKIP')], "U89", "kernel without PSI refused (SKIP turned into a FAIL)"),
    ("M19", [(SAFE, 'if [ "$pfull" -gt "$ptrip" ]; then', "if false; then")], "U90", "tripwire ignores memory pressure"),
    ("M20", [(SAFE, ' CG_SV_PSI_TRIP_X100="$PSI_TRIP_X100"', "")], "U90", "PSI trip level not exported to the supervisor"),
    ("M21", [(SAFE, "if ($i ~ /^avg10=[0-9]{1,6}(\\.[0-9]{1,2})?$/) {", "if ($i ~ /^avg10=/) {")], "U89", "PSI parser accepts any avg10 text (malformed file read as 0)"),
    ("NC", [(SAFE, "HC_LIB=\"$HERE/../lib/host_capacity.sh\"", "HC_LIB=\"$HERE/../lib/host_capacity.sh\"   # identity")], "NONE",
     "identity edit (negative control)"),
]


def main(argv):
    if len(argv) == 2 and argv[1] == "--list":
        for mid, _edits, red, what in M:
            print(f"{mid}\t{red}\t{what}")
        return 0
    if len(argv) == 4 and argv[1] == "--apply":
        for mid, edits, _red, _what in M:
            if mid != argv[2]:
                continue
            for fname, anchor, repl in edits:
                path = os.path.join(argv[3], fname)
                if repl is DELETE:
                    if not os.path.isfile(path):
                        sys.stderr.write(f"{fname} not present to delete\n")
                        return 1
                    os.remove(path)
                    continue
                with open(path, encoding="utf-8") as fh:
                    text = fh.read()
                n = text.count(anchor)
                if n != 1:
                    sys.stderr.write(f"anchor occurs {n:d}x in {fname}: {anchor[:90]!r}\n")
                    return 1
                with open(path, "w", encoding="utf-8") as fh:
                    fh.write(text.replace(anchor, repl, 1))
            return 0
        sys.stderr.write(f"unknown mutant {argv[2]}\n")
        return 2
    sys.stderr.write("usage: --list | --apply <id> <copy-dir>\n")
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
