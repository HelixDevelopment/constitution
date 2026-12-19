#!/usr/bin/env python3
# ============================================================================
# test_memfloor_mutate.py — mutant table for the consumer-data MemAvailable floor (resolve_mem_floor / preflight)
# ============================================================================
# Purpose      Single-edit (or, where noted, coordinated multi-edit) mutants of codegraph_safe.sh, each of which MUST turn the
#              named unit case(s) of test_unit_safe.sh (U47-U84) RED (paired §1.1 mutation: a test that cannot fail is
#              decoration). MF* = author mutants; R01-R15 = the independent reviewer's mutants (WF26 review of 2026-10-08)
#              re-expressed against the round-2 code (same semantic edit; anchors re-mapped because resolve_mem_floor was
#              rewritten); R16-R24 = round-2 additions for the S1-S10 classes; R26-R29 = the round-2 re-review's surviving mutants V02/V04/V15/V16 (T-A..T-C); R30-R35 = round-2.1 review WF31 (S-1 symlink size, db_bytes symlink, T-1 echo sanitiser on an existing file, T-2 TAB indentation, T-3 64 KiB boundary); H01-H24 = the dynamic-limits rounds (H16-H21 = review r3 CM2/CM4/CM5/R3-A/R3-G and the r4 core-count fail-closed; H22-H23 = review r4 RV-P2/RV-P4, H23 edits the copied ../lib/host_capacity.sh, H24 = the r4 nit: a pids.max of 0 is a real limit, not an unreadable budget; H25-H32 = review r7 N8/N9: the derived supervisor-exit wait (U83) and a non-decimal RLIMIT_NPROC (U84); H33 = the r7 branch sweep: the digit guard of the test-only CG_SAFE_TEST_SVEXIT_BASE_S (U83); H34 = r7 own: the --wait path drops its sourcing of the capacity library (U83)). NC = NEGATIVE CONTROL: an identity edit that
#              MUST leave every case green (proves the harness can tell a surviving edit from a killed one).
# Usage        test_memfloor_mutate.py --list                  (id<TAB>red-cases<TAB>what)
#              test_memfloor_mutate.py --apply <id> <copy-dir> (edits the copy in place)
# Inputs       a COPY of the codegraph tooling dir (never the real tree)
# Outputs      exit 0 applied (every anchor found EXACTLY once) / 1 anchor missing or ambiguous / 2 usage
# Side effects edits files under <copy-dir> only
# Dependencies python3 (stdlib)
# Cross-refs   test_unit_safe.sh U47-U84, ../codegraph_safe.sh, test_memfloor_mutations.sh
# ============================================================================
import os
import sys

SAFE = "codegraph_safe.sh"

# id, [(anchor, replacement), ...] (each anchor must occur exactly once), RED cases ("NONE" = must stay green), description
M = [
    ("MF1", [('if [ "${CG_SAFE_MIN_MEM_AVAIL_KB+x}" = x ]; then', 'if false; then')], "U50,U51,U52", "env knob ignored"),
    ("MF2", [('FLOOR_KB=$((10#$gib * 1048576));', 'FLOOR_KB=$((10#$gib * 1048576 / 2));')], "U49,U53", "limits-file GiB converted with the wrong factor"),
    ("MF3", [('if [ "$FLOOR_KB" -lt "$FLOOR_LOWER_KB" ]; then', 'if false; then')], "U54", "lower-bound check removed"),
    ("MF4", [('FLOOR_LOWER_KB=$((2 * h * 1024))', 'FLOOR_LOWER_KB=$((4 * 1048576))')], "U54", "lower bound back to 4 GiB (S3 heap invariant lost)"),  # host-limit: test-fixture mutant source and replacement text
    ("MF5", [('[ -f "$lf" ] || { FLOOR_BAD="limits file is not a regular file', '[ -e "$lf" ] || { FLOOR_BAD="limits file is not a regular file')], "U56", "regular-file check weakened to exists (dir/devnull/FIFO)"),
    ("MF6", [('echo "min_mem_avail_kb=$FLOOR_KB"', 'echo "min_mem_avail_kb=$FLOOR_DEFAULT_KB"')], "U49,U50", "echoed floor stuck at the default"),
    ("MF7", [('if [ "$mem" -lt "$FLOOR_KB" ]; then', 'if false; then')], "U47,U49,U50", "memory floor not enforced"),
    ("MF8", [('    if [ -n "$lf" ]; then\n        [ -f "$lf" ]', '    if false; then\n        [ -f "$lf" ]')], "U49,U55,U56", "limits file never consulted"),
    ("R01", [('echo "PREFLIGHT FAIL memory-floor: refusing — $FLOOR_BAD"; ok=1', 'echo "PREFLIGHT FAIL memory-floor: refusing — $FLOOR_BAD"')], "U52", "refusal printed but not enforced (ok=1 dropped)"),
    ("R02", [('(floor: $FLOOR_SRC)"; fi\n            ok=1', '(floor: $FLOOR_SRC)"; fi\n            :')], "U47,U49", "memory FAIL printed but not enforced (ok=1 dropped)"),
    ("R03", [('if [ "$mem" -lt "$FLOOR_KB" ]; then', 'if [ "$mem" -le "$FLOOR_KB" ]; then')], "U48,U49", "equality boundary: mem == floor refused"),
    ("R04", [('if [ "$mem" -lt "$FLOOR_KB" ]; then', 'if true; then')], "U48,U49", "memory check ALWAYS fails (golden-TRUE absent)"),
    ("R05", [('if [ "${n:-0}" -gt 1 ]; then FLOOR_BAD="duplicate', 'if false; then FLOOR_BAD="duplicate')], "U55", "duplicate keys no longer refused"),
    ("R06", [('| grep -c "^$FLOOR_KEY:")"', '| grep -c "$FLOOR_KEY:")"')], "U57", "key anchor ^ dropped (a commented-out key is honoured)"),
    ("R07", [('if [ "${CG_SAFE_MIN_MEM_AVAIL_KB+x}" = x ]; then', 'if [ -z "$lf" ] && [ "${CG_SAFE_MIN_MEM_AVAIL_KB+x}" = x ]; then')], "U50", "precedence: env ignored whenever a limits file is named"),
    ("R08", [('FLOOR_LOWER_KB=$((2 * h * 1024))', 'FLOOR_LOWER_KB=$((2 * 1048576))')], "U54", "lower bound 2 GiB"),  # host-limit: test-fixture mutant source and replacement text
    ("R09", [('[ -r "$lf" ] || { FLOOR_BAD="limits file is not readable', '[ -e "$lf" ] || { FLOOR_BAD="limits file is not readable')], "U56", "existing-but-unreadable file no longer refused as such"),
    ("R10", [('FLOOR_BAD="floor $FLOOR_KB kB ($FLOOR_SRC) is below the $FLOOR_LOWER_KB kB lower bound (2 x the $HEAP_FLOOR_MB MiB heap floor)"', 'FLOOR_KB=$FLOOR_DEFAULT_KB')], "U54", "below-bound value silently clamped to default instead of refused"),
    ("R11", [('< $((FLOOR_KB / 1048576)) GiB (floor:', '< $((FLOOR_KB / 1000000)) GiB (floor:')], "U50", "FAIL-message GiB conversion wrong"),
    ("R12", [("case \"$v\" in ''|*[!0-9]*) return 1 ;; esac", "case \"$v\" in *[!0-9]*) return 1 ;; esac")], "U52", "empty value accepted by the digit check"),
    ("R13", [('FLOOR_KB=$((10#$ekb)); FLOOR_SRC="env CG_SAFE_MIN_MEM_AVAIL_KB"', 'FLOOR_KB=$((10#$ekb * 10)); FLOOR_SRC="env CG_SAFE_MIN_MEM_AVAIL_KB"')], "U50", "env value scaled x10"),
    ("R14", [('FLOOR_DEFAULT_MAX_KB=$((32 * 1048576))', 'FLOOR_DEFAULT_MAX_KB=$((16 * 1048576))')], "U47", "default floor upper clamp halved to 16 GiB"),  # host-limit: test-fixture mutant source and replacement text
    ("R15", [("case \"$v\" in ''|*[!0-9]*) return 1 ;; esac", "case \"$v\" in ''|*[!0-9x ]*) return 1 ;; esac")], "U52", "digit class widened (\"20 x\" reaches arithmetic)"),
    ("R16", [("printf '%s' \"$1\" | LC_ALL=C tr -c '[:print:]' '?' | cut -c1-200", "printf '%s' \"$1\"")], "U58", "sanitiser removed (echo injection, S8)"),
    ("R17", [('if [ "$((10#$ekb))" -lt "$FLOOR_KB" ]; then', 'if false; then')], "U51", "env may lower the floor (S9)"),
    ("R18", [('gib="$(dec_int "$val" 4)"', 'gib="$(dec_int "$val" 40)"')], "U52", "GiB digit cap removed (overflow wraps to a low floor, S4)"),
    ("R19", [('[ "$size" -le 65536 ] ||', '[ "$size" -le 999999999 ] ||')], "U56", "size cap removed (S7)"),
    ("R20", [('[ "$size" -gt 0 ] ||', '[ "$size" -ge 0 ] ||')], "U56", "empty limits file accepted (S6)"),
    ("R21", [('[ "${n:-0}" -eq 0 ] || { FLOOR_BAD="$FLOOR_KEY must be a top-level', 'true || { FLOOR_BAD="$FLOOR_KEY must be a top-level')], "U56", "indented/nested key accepted (S6)"),
    ("R22", [('elif [ -e "$P/$FLOOR_CONV_FILE" ] || [ -L "$P/$FLOOR_CONV_FILE" ]; then', 'elif false; then')], "U59", "convention-path discovery dropped (S9)"),
    ("R23", [('v="${v#"${v%%[!0]*}"}"; [ -n "$v" ] || v=0', ':'), ('FLOOR_KB=$((10#$gib * 1048576));', 'FLOOR_KB=$((gib * 1048576));')], "U53,U61", "octal parsing reintroduced (S1/S2)"),
    ("R24", [('HEAP_FLOOR_MAX_MB=8192', 'HEAP_FLOOR_MAX_MB=4096')], "U54", "heap floor halved: derived lower bound shrinks, S3 invariant case catches it"),  # host-limit: test-fixture mutation text
    ("R26", [('elif [ -e "$P/$FLOOR_CONV_FILE" ] || [ -L "$P/$FLOOR_CONV_FILE" ]; then', 'elif [ -e "$P/$FLOOR_CONV_FILE" ]; then')], "U59", "dangling symlink at the convention path silently ignored (round-2 review V02/T-A)"),
    ("R27", [('[ "$((10#$ekb))" -eq "$FLOOR_KB" ] || { FLOOR_KB=$((10#$ekb)); FLOOR_SRC="env CG_SAFE_MIN_MEM_AVAIL_KB"; }', 'FLOOR_KB=$((10#$ekb)); FLOOR_SRC="env CG_SAFE_MIN_MEM_AVAIL_KB";')], "U50", "env == base value relabels the source as env (V04/T-B)"),
    ("R28", [('| grep -c "^$FLOOR_KEY:")"', '| grep -c "^$FLOOR_KEY")"')], "U62", "duplicate-count anchor drops the colon: prefix keys counted as duplicates (V15/T-C)"),
    ("R29", [('v="${v#"${v%%[!0]*}"}"; [ -n "$v" ] || v=0', ':')], "U62", "leading-zero strip removed: 00020 refused (V16/T-C)"),
    ("R30", [('size="$(stat -L -c %s -- "$lf" 2>/dev/null)"', 'size="$(stat -c %s -- "$lf" 2>/dev/null)"')], "U56", "size gates measure the symlink itself, not its target: symlink to an empty / oversize file accepted (WF31 S-1)"),
    ("R31", [('[ -f "$f" ] && db_bytes=$((db_bytes + $(stat -L -c %s "$f")))', '[ -f "$f" ] && db_bytes=$((db_bytes + $(stat -c %s "$f")))')], "U63", "db_bytes measures a symlinked codegraph.db by link size (S-1 class sibling)"),
    ("R32", [('FLOOR_SRC="$(san "$lf") $FLOOR_KEY"', 'FLOOR_SRC="$lf $FLOOR_KEY"')], "U58", "source path of an EXISTING limits file echoed unsanitised (WF31 N11/T-1)"),
    ("R33", [('grep -c "^[[:space:]]\\+$FLOOR_KEY:")"', 'grep -c "^ \\+$FLOOR_KEY:")"')], "U56", "nested/indented-key detection sees only space indentation, not TAB (WF31 N10/T-2)"),
    ("R34", [('[ "$size" -le 65536 ] ||', '[ "$size" -le 65537 ] ||')], "U56", "size cap off by one: 65537 bytes accepted (WF31 N12/T-3)"),
    ("R35", [('[ "$size" -le 65536 ] ||', '[ "$size" -lt 65536 ] ||')], "U56", "size cap off by one the other way: exactly 65536 bytes refused (T-3)"),
    ("H01", [('h=$(( t * 25 / 100 / 1024 ))', 'h=$(( t * 50 / 100 / 1024 ))')], "U67", "host-adaptive heap floor fraction 25% -> 50% (2026-12-09)"),  # host-limit: test-fixture mutant source and replacement text
    ("H02", [('d=$(( t * 50 / 100 ));', 'd=$(( t * 120 / 100 ));')], "U66,U67", "derived default floor fraction 50% -> 120% (above the host: never passable)"),  # host-limit: test-fixture mutant source and replacement text
    ("H03", [('derive_mem_limits "$meas_total_kb"\n', ':\n')], "U66,U67,U68", "derivation skipped: the fixed 32 GiB / 8192 MiB numbers come back (the proven 30 GiB-host miss)"),
    ("H04", [('[ "$h" -ge 512 ] || h=512;', ':;')], "U67", "lower clamp of the heap floor removed"),
    ("H05", [('[ "$d" -le "$FLOOR_DEFAULT_MAX_KB" ] || d="$FLOOR_DEFAULT_MAX_KB"', ':')], "U69", "upper clamp of the default floor removed (1 TiB host demands 512 GiB)"),  # host-limit: test-fixture mutant source and replacement text
    ("H06", [('min_free="$(hc_derive_disk_floor_bytes "$vol_size" "$db_bytes")"', 'min_free=$((60 * GIB))')], "U70", "disk floor reverts to the 60 GiB literal"),  # host-limit: test-fixture mutant source and replacement text
    ("H07", [('elif [ "$FLOOR_KNOB" -eq 0 ]; then echo "PREFLIGHT FAIL memory: MemAvailable ${mem} kB < ${FLOOR_KB} kB"', 'elif false; then :')], "U75", "kB form of the FAIL message removed (U75 pins it on a 30.2 GiB host whose floor is not a whole GiB; review r1 F15)"),
    ("H08", [('mem="$(hc_measure_mem_avail_kb)" || mem=""', 'mem="$(sed -n \'s/^MemAvailable:[[:space:]]*\\([0-9]*\\).*/\\1/p\' /proc/meminfo)"')], "U71", "review r1 F1: available memory read host-wide from meminfo again (the ancestor slice headroom ignored)"),
    ("H09", [('meas_total_kb="$(hc_measure_mem_total_kb)" || meas_total_kb=""', 'meas_total_kb="$(sed -n \'s/^MemTotal:[[:space:]]*\\([0-9]*\\).*/\\1/p\' /proc/meminfo)"')], "U71", "review r1 F1/F2: total memory read host-wide (the ancestor slice cap ignored, floor derived from the host)"),
    ("H10", [('derive_mem_limits "$meas_total_kb"\n', 'ov="${CG_SAFE_TEST_MEMTOTAL_KB:-}"; case "$ov" in \'\'|*[!0-9]*) ;; *) meas_total_kb="$ov" ;; esac; derive_mem_limits "$meas_total_kb"\n')], "U72", "review r1 F3: the test override feeds the floor derivation again (a 4 GiB override LOWERS the floor)"),  # host-limit: test-fixture mutation text restoring the pre-fix override
    ("H11", [('min_free=$((min_free + tw_bytes))', 'min_free=$((min_free))')], "U70,U73", "review r1 F4: preflight disk floor below the run-time tripwire again"),
    ("H12", [('hc_derive_thread_reserve "$tl" "$cores"', '_hc_clamp $(( tl * 5 / 100 )) 64 1024')], "U74", "review r1 F5 / RM5: thread reserve scales with the limit again (4096 -> 204)"),
    ("H13", [('[ "$pf" -ge "$minp" ] || {', 'true || {')], "U76", "review r2 F-A: the cgroup pids budget is reported but no longer enforced"),
    ("H14", [('[ "$rh" -gt "$minh" ] && minh="$rh"', 'minh="$rh"')], "U77", "review r2 P-1: CG_SAFE_MIN_THREAD_HEADROOM replaces the derived reserve again (0 switches the check off)"),
    ("H15", [('pids="$(hc_measure_pids_headroom)" || pids=""', 'pids="max"')], "U76,U78", "review r2 F-A: the preflight does not read the cgroup pids chain at all"),
    ("H16", [('[ "$pf" -ge "$minp" ] || {', '[ "$pf" -gt "$minp" ] || {')], "U78", "review r3 CM2: headroom exactly equal to the reserve refused"),
    ("H17", [('           esac; ok=1 ;;', '           esac ;;')], "U76", "review r3 CM4: an unreadable cgroup pids budget passes silently"),
    ("H18", [('hc_derive_pids_binding "$cores" "$pids" "$rh"', 'hc_derive_pids_binding "$cores" "$pids"')], "U78,U79", "review r3 CM5: CG_SAFE_MIN_THREAD_HEADROOM no longer raises the pids reserve"),
    ("H19", [('pids="$(hc_measure_pids_headroom)" || pids=""', 'pids="$(hc_measure_pids_headroom)" || pids=""; pids="${pids%%,*}"')], "U78", "review r3 R3-A: the preflight checks only the deepest limited pids level (an ancestor with too little slack is hidden)"),
    ("H20", [('echo "PREFLIGHT FAIL threads: core count unreadable (nproc or cgroup cpu.max of the chain)"; ok=1; cores=1 ;; esac', 'cores=1 ;; esac')], "U80", "review r4: an unreadable core count silently becomes 1 core again"),
    ("H21", [('if [ "${#rv}" -gt 18 ]; then', 'if false; then')], "U79", "review r3 R3-G: an over-long CG_SAFE_MIN_THREAD_HEADROOM reaches shell arithmetic"),
    # review r4 F-A: the reviewer's RV-P2 (the preflight drops the outermost of 3+ pids levels) and RV-P4 (the capacity
    # library's walk stops at the middle `max` level of the live chain; a third tuple element "lib" edits the COPY of
    # ../lib/host_capacity.sh that the copied tooling sources)
    ("H24", [('               *:0,*) echo "cgroup_pids_free=0";', '               *:0,*x) echo "cgroup_pids_free=0";')], "U81", "review r4 nit: a pids.max of 0 is reported as an unreadable budget again"),
    ("H22", [('pids="$(hc_measure_pids_headroom)" || pids=""', 'pids="$(hc_measure_pids_headroom)" || pids=""; case $pids in *,*,*) pids="${pids%,*}" ;; esac')], "U81", "review r4 RV-P2: the preflight drops the outermost of three or more limited pids levels"),
    ("H23", [('        if [ "$_pm" != max ]; then', '        [ "$_pm" = max ] && break; if [ "$_pm" != max ]; then', "lib")], "U81", "review r4 RV-P4: the capacity library's walk stops at the first unlimited (middle) pids level"),
    # review r7 N8 (the derived supervisor-exit wait, U83) and N9 (a non-decimal RLIMIT_NPROC, U84): own mutants of this round
    ("H25", [('if minh="$(hc_derive_thread_reserve "$tl" "$cores" 2>/dev/null)"; then', 'if minh="$(hc_derive_thread_reserve "$tl" "$cores" 2>/dev/null || echo 1024)"; then')], "U84", "review r7 N9: a non-decimal RLIMIT_NPROC silently takes the historical 1024 reserve again"),
    ("H26", [("""echo "PREFLIGHT FAIL threads: RLIMIT_NPROC unreadable (ulimit -u printed '$(san "$tl" | cut -c1-40)')"; ok=1""", ":")], "U84", "review r7 N9: an unreadable RLIMIT_NPROC is not reported and does not fail the preflight"),
    ("H27", [('if [ "$tl" != "unlimited" ] && [ "$tl" != unreadable ]; then', 'if [ "$tl" != "unlimited" ]; then')], "U84", "review r7 N9: the headroom arithmetic runs on an unreadable RLIMIT_NPROC (shell noise)"),
    ("H28", [('svw="$(hc_timeout "$svb")" || svw=""', 'svw="$svb"')], "U83", "review r7 N8: the supervisor-exit wait is the fixed base again (not scaled to the host)"),
    ("H29", [('[ "$i" -lt $((svw * 10)) ] || say "WARN: supervisor', '[ "$i" -lt $((svw * 10)) ] || : "WARN: supervisor')], "U83", "review r7 N8: an expired supervisor-exit wait returns silently"),
    ("H30", [('while [ "$i" -lt $((svw * 10)) ]; do', 'while [ "$i" -lt 300 ]; do')], "U83", "review r7 N8: the wait loop ignores the derived bound (fixed 30 s again)"),  # host-limit: test-fixture H30 mutant text restoring the fixed 30 s loop bound
    ("H31", [("''|*[!0-9]*|0*) ;; *) [ \"${#CG_SAFE_TEST_SVEXIT_BASE_S}\" -gt 6 ]", "''|*[!0-9]*) ;; *) [ \"${#CG_SAFE_TEST_SVEXIT_BASE_S}\" -gt 6 ]")], "U83", "review r7 N8: a test base of 0 is accepted (a zero wait)"),
    ("H32", [('case "$svw" in \'\'|*[!0-9]*) say "NOTICE: supervisor-exit wait not derivable', 'case "$svw" in \'\'|*[!0-9]*) : "NOTICE: supervisor-exit wait not derivable')], "U83", "review r7 N8: the fallback to the reference base is silent"),
    ("H33", [('[ "${#CG_SAFE_TEST_SVEXIT_BASE_S}" -gt 6 ] || [ "$CG_SAFE_TEST_SVEXIT_BASE_S" -ge "$svb" ] || svb=', '[ "${#CG_SAFE_TEST_SVEXIT_BASE_S}" -gt 99 ] || [ "$CG_SAFE_TEST_SVEXIT_BASE_S" -ge "$svb" ] || svb=')], "U83", "review r7 branch sweep: a test base of more than 6 digits is accepted (the guard of the test-only override)"),
    ("H34", [('command -v hc_timeout >/dev/null 2>&1 || { [ -r "$HC_LIB" ] && . "$HC_LIB"; }', ":")], "U83", "review r7 own: the --wait path no longer sources the capacity library (hc_timeout is undefined in the $(...) subshell, so the wait silently falls back to the unscaled base)"),
    ("H35", [('[ "$CG_SAFE_TEST_SVEXIT_BASE_S" -ge "$svb" ] || svb=', ':; svb=')], "U85", "review r8 F9: the test-only wait base may lengthen the production base again (no shorter-only guard)"),
    ("H36", [('svw="$(hc_timeout "$svb")" || svw=""', 'svw="$(hc_timeout "$svb" 2>/dev/null)" || svw=""')], "U85", "review r8 F8: the library NOTICE of hc_timeout is discarded at the --wait call site again"),
    ("H37", [('cores="$(hc_measure_cores 2>/dev/null)" || cores=""', 'cores=1')], "U86", "review r8 F1: the preflight core count is a constant 1 instead of the measured one"),
    ("H38", [('hc_derive_thread_reserve "$tl" "$cores" 2>/dev/null', 'hc_derive_thread_reserve "$tl" 1 2>/dev/null')], "U86", "review r8 F1: the thread reserve ignores the measured cores"),
    ("H39", [('hc_derive_pids_binding "$cores" "$pids" "$rh"', 'hc_derive_pids_binding 1 "$pids" "$rh"')], "U86", "review r8 F1: the pids-binding level ignores the measured cores"),
    ("H40", [('if used="$(hc_measure_threads_used 2>/dev/null)" && case "$used" in \'\'|*[!0-9]*) false ;; *) true ;; esac; then :; else', 'if used="$(ps -L --no-headers -u "$(id -u)" 2>/dev/null | wc -l)"; then :; else')], "U87", "review dynlim_r1 F7: the thread census is the inline `ps | wc -l` again (a failing ps reads as 0 threads used)"),
    ("H41", [('if used="$(hc_measure_threads_used 2>/dev/null)" && case "$used" in \'\'|*[!0-9]*) false ;; *) true ;; esac; then :; else', 'if used="$(hc_measure_threads_used 2>/dev/null)"; then :; else')], "U87", "review dynlim_r1 F7: a non-numeric census answer is accepted"),
    ("H42", [('used=0; used_shown=unreadable', 'used=0')], "U87", "review dynlim_r1 F7: a failed census is shown as threads_used=0 instead of unreadable"),
    ("H43", [('(ps failed or printed nothing) - refusing, never read as 0 threads used"; ok=1', '(ps failed or printed nothing) - refusing, never read as 0 threads used"; ok=0')], "U87", "review dynlim_r1 F7: a failed census FAIL line does not fail the preflight"),
    ("H44", [('*) [ "$ov" -lt "$total_kb" ] && total_kb="$ov" ;; esac', '*) total_kb="$ov" ;; esac')], 'U88', 'review dynlim_r3 RC1: test knob CG_SAFE_TEST_MEMTOTAL_KB may RAISE the total (heap cap)'),
    ("H45", [('*) [ "$ov" -lt "$mem" ] && mem="$ov" ;; esac', '*) mem="$ov" ;; esac')], 'U88', 'review dynlim_r3 RC2: test knob CG_SAFE_TEST_MEMAVAIL_KB may RAISE MemAvailable'),
    ("H46", [('*) [ "$ov" -gt "$used" ] && used="$ov" ;; esac', '*) used="$ov" ;; esac')], 'U88', 'review dynlim_r3 RC3: test knob CG_SAFE_TEST_THREADS_USED may LOWER threads used'),
    ("H47", [('[ "$head" -ge "$minh" ] ||', '[ "$((head + 1))" -ge "$minh" ] ||')], 'U89', 'review dynlim_r3 RC4: thread headroom off by one (head+1 >= reserve)'),
    ("H48", [('[ "$pf" -ge "$minp" ] ||', '[ "$((pf + 1))" -ge "$minp" ] ||')], 'U89', 'review dynlim_r3 RC5: cgroup pids headroom off by one'),
    ("H49", [('if [ "$mem" -lt "$FLOOR_KB" ]; then', 'if [ "$((mem + 1))" -lt "$FLOOR_KB" ]; then')], 'U89', 'review dynlim_r3 RC6: MemAvailable floor off by one kB'),
    ("H50", [('[ "$free" -ge "$min_free" ] ||', '[ "$((free + 1))" -ge "$min_free" ] ||')], 'U89', 'review dynlim_r3 RC7: disk floor off by one byte'),
    ("H51", [('[ "$minh" = unresolved ] || { [ "$rh" -gt "$minh" ] && minh="$rh"; }', '[ "$minh" = unresolved ] || { [ "$rh" -gt 0 ] && minh="$rh"; }')], 'U88', 'review dynlim_r3 RC12: raise knob replaces the derived reserve (lowers it)'),
    ("H52", [('case "$meas_total_kb" in \'\'|*[!0-9]*) echo "mem_total_kb=unreadable"; echo "PREFLIGHT FAIL memory: total memory unreadable (meminfo or cgroup chain)"; return 1 ;; esac', 'case "$meas_total_kb" in \'\'|*[!0-9]*) meas_total_kb=$((mem * 2)) ;; esac')], 'U89', 'review dynlim_r3 RC15: unreadable total memory falls back to 2 x available (the pre-change behaviour)'),
    ("R25", [("[ \"$tl\" != \"unlimited\" ]", "[ \"$tl\" != \"unlimited\" ]")], "NONE", "NEGATIVE CONTROL (identity edit): every case stays green"),
]

def main(argv):
    if len(argv) == 2 and argv[1] == "--list":
        for mid, _e, red, what in M:
            print(f"{mid}\t{red}\t{what}")
        return 0
    if len(argv) == 4 and argv[1] == "--apply":
        for mid, edits, _red, _what in M:
            if mid != argv[2]:
                continue
            # an edit is (anchor, replacement) on codegraph_safe.sh, or (anchor, replacement, "lib") on the COPY of
            # ../lib/host_capacity.sh next to the copied tooling dir (test_memfloor_mutations.sh make_copy puts it there)
            targets = {"safe": os.path.join(argv[3], SAFE),
                       "lib": os.path.join(os.path.dirname(os.path.abspath(argv[3])), "lib", "host_capacity.sh")}
            texts = {}
            for edit in edits:
                anchor, repl = edit[0], edit[1]
                tgt = edit[2] if len(edit) > 2 else "safe"
                if tgt not in targets:
                    sys.stderr.write(f"unknown edit target {tgt!r}\n")
                    return 2
                if tgt not in texts:
                    with open(targets[tgt], encoding="utf-8") as _fh:
                        texts[tgt] = _fh.read()
                anchor = anchor.replace("\\n", "\n")
                repl = repl.replace("\\n", "\n")
                n = texts[tgt].count(anchor)
                if n != 1:
                    sys.stderr.write(f"anchor occurs {n:d}x in {os.path.basename(targets[tgt])}: {anchor[:90]!r}\n")
                    return 1
                texts[tgt] = texts[tgt].replace(anchor, repl, 1)
            for tgt, text in texts.items():
                with open(targets[tgt], "w", encoding="utf-8") as _fh:
                    _fh.write(text)
            return 0
        sys.stderr.write(f"unknown mutant {argv[2]}\n")
        return 2
    sys.stderr.write("usage: --list | --apply <id> <copy-dir>\n")
    return 2

if __name__ == "__main__":
    sys.exit(main(sys.argv))
