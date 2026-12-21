#!/usr/bin/env python3
"""Reviewer-authored mutants for scripts/lib/host_capacity.sh (dynlim_r1 review).

Each mutant is a list of (old, new) exact-text replacements; every `old` must occur
exactly once in the source, else the mutant is reported INVALID (never silently skipped).
The mutant is written to a sandbox file and the author's own test is run against it:
  HC_PROPERTY_SHELLS=bash nice -n 10 timeout -k 5 <bound> bash test_host_capacity.sh --lib <mutant>
rc != 0 -> KILLED, rc == 0 -> SURVIVED. A control run on the unmutated copy must pass first.
"""
import os, subprocess, sys, time, hashlib

REPO = sys.argv[1]
OUT = sys.argv[2]          # output dir (inside the review sandbox)
HOME = sys.argv[3]         # mktemp HOME (passed via env, never reassigned in a shell)
SRC = os.path.join(REPO, "scripts/lib/host_capacity.sh")
TEST = os.path.join(REPO, "scripts/lib/test_host_capacity.sh")
BOUND = "600"

M = [
 ("R27 mem floor boundary -gt -> -ge", [('if [ "$_n" -gt "$_ce" ]; then', 'if [ "$_n" -ge "$_ce" ]; then')]),
 ("R31 empty memory.max/high read as no limit", [("case $_v in max) ;; *) _hc_isnum \"$_v\" || return 2;", "case $_v in max|'') ;; *) _hc_isnum \"$_v\" || return 2;")]),
 ("R32 zero memory limit ignored", [('             if [ "$_l" = max ]; then _l=$_v; else _l=$(_hc_min "$_l" "$_v"); fi ;; esac',
                                      '             if [ "$_v" -eq 0 ]; then :; elif [ "$_l" = max ]; then _l=$_v; else _l=$(_hc_min "$_l" "$_v"); fi ;; esac')]),
 ("R33 empty pids.max read as no limit", [('        if [ "$_pm" != max ]; then', '        if [ "$_pm" != max ] && [ -n "$_pm" ]; then')]),
 ("R34 empty cpu.max read as no limit", [('        set -f; set -- $_cm; _q=${1-}; _p=${2-}; _x=${3-}', '        set -f; set -- $_cm; _q=${1-max}; _p=${2-}; _x=${3-}')]),
 # batch 2b (added after R27 survived): the unsafe direction of the same 60% boundary
 ("R35 mem floor admits need = ceiling + 1 KiB", [('if [ "$_n" -gt "$_ce" ]; then', 'if [ "$_n" -gt "$(( _ce + 1 ))" ]; then')]),
 ("R36 mem floor admits need up to ceiling + 10% (66% of RAM)", [('if [ "$_n" -gt "$_ce" ]; then', 'if [ "$_n" -gt "$(( _ce + _ce / 10 ))" ]; then')]),

 ("D01 cpu.max bare max accepted (F10)", [('        [ -z "$_x" ] && _hc_isnum "$_p" || return 2\n        _p=$(_hc_norm "$_p"); [ "$_p" -gt 0 ] || return 2\n        if [ "$_q" != max ]; then',
                                           '        if [ "$_q" != max ]; then\n          [ -z "$_x" ] && _hc_isnum "$_p" || return 2\n          _p=$(_hc_norm "$_p"); [ "$_p" -gt 0 ] || return 2')]),
 ("D02 cpu.max max: period not validated", [('        [ -z "$_x" ] && _hc_isnum "$_p" || return 2\n        _p=$(_hc_norm "$_p")', '        [ -z "$_x" ] || return 2\n        _p=$(_hc_norm "${_p:-1}")')]),
 ("D03 cpu.max: extra field allowed", [('        [ -z "$_x" ] && _hc_isnum "$_p" || return 2\n        _p=$(_hc_norm "$_p")', '        _hc_isnum "$_p" || return 2\n        _p=$(_hc_norm "$_p")')]),
 ("D04 own level absent allowed (F9)", [('  [ -d "$_d" ] || { _hc_notice "hc_cg_walk: own cgroup level', '  [ -d "$_d" ] || : || { _hc_notice "hc_cg_walk: own cgroup level')]),
 ("D05 dotdot case removed (F9)", [("case /${_rel#/}/ in */../*|*/./*) _hc_notice", "case /${_rel#/}/ in */../NEVER*) _hc_notice")]),
 ("D06 dot segment allowed (F9)", [("case /${_rel#/}/ in */../*|*/./*) _hc_notice", "case /${_rel#/}/ in */../*) _hc_notice")]),
 ("D07 pids.max 0 read as no limit", [('        if [ "$_pm" != max ]; then', '        if [ "$_pm" != max ] && [ "$_pm" != 0 ]; then')]),
 ("D08 cpu quota 0 not floored at 1 (2 CPUs)", [('[ "$_c" -ge 1 ] || _c=1', '[ "$_c" -ge 1 ] || _c=2')]),
 ("D09 memory.high ignored", [('for _f in memory.max memory.high; do', 'for _f in memory.max; do')]),
 ("D10 same-level memory limit: max instead of min", [('if [ "$_l" = max ]; then _l=$_v; else _l=$(_hc_min "$_l" "$_v"); fi ;; esac', 'if [ "$_l" = max ]; then _l=$_v; else _l=$(_hc_max "$_l" "$_v"); fi ;; esac')]),
 ("D11 cross-level memory limit: max instead of min", [('if [ "$_lim" = max ]; then _lim=$_l; else _lim=$(_hc_min "$_lim" "$_l"); fi', 'if [ "$_lim" = max ]; then _lim=$_l; else _lim=$(_hc_max "$_lim" "$_l"); fi')]),
 ("D12 pids over-limit not floored (fail-open headroom)", [('_ph=$(( _pm - $(_hc_norm "$_pc") )); [ "$_ph" -ge 0 ] || _ph=0', '_ph=$(( _pm - $(_hc_norm "$_pc") )); [ "$_ph" -ge 0 ] || _ph=$_pm')]),
 ("D13 pids.max malformed accepted", [('_hc_isnum "$_pm" || return 2; _pm=$(_hc_norm "$_pm")', '_hc_isnum "$_pm" || _pm=0; _pm=$(_hc_norm "$_pm")')]),
 ("D14 memfloor boundary: need == ceiling capped (ce-1)", [('if [ "$_n" -gt "$_ce" ]; then printf', 'if [ "$_n" -gt "$(( _ce - 1 ))" ]; then printf')]),
 ("D15 memfloor capped returns 0", [('printf \'%s\\n\' "$_ce"; return 3; fi', 'printf \'%s\\n\' "$_ce"; return 0; fi')]),
 ("D16 memfloor capped prints the need", [('printf \'%s\\n\' "$_ce"; return 3; fi', 'printf \'%s\\n\' "$_n"; return 3; fi')]),
 ("D17 memfloor ceiling from total+1", [('_ce=$(hc_derive_ceiling_kb "${2-}") || return 2\n  _n=$(_hc_norm "$1")', '_ce=$(hc_derive_ceiling_kb "$(( ${2-} + 100 ))") || return 2\n  _n=$(_hc_norm "$1")')]),
 ("D18 memfloor need not validated", [('  _hc_isnum "${1-}" || return 2\n  _ce=$(hc_derive_ceiling_kb "${2-}")', '  _ce=$(hc_derive_ceiling_kb "${2-}")')]),
 ("D19 empty memory.current read as 0", [('_cur=$(cat "$_d/memory.current" 2>/dev/null) || return 2; _hc_isnum "$_cur" || return 2;', '_cur=$(cat "$_d/memory.current" 2>/dev/null) || return 2; _hc_isnum "$_cur" || _cur=0;')]),
 ("D20 zero memory.high ignored only", [('        case $_v in max) ;; *) _hc_isnum "$_v" || return 2; _v=$(( $(_hc_norm "$_v") / 1024 ))', '        case $_v in max) ;; *) _hc_isnum "$_v" || return 2; _v=$(( $(_hc_norm "$_v") / 1024 )); [ "$_f" = memory.high ] && [ "$_v" -eq 0 ] && continue')]),
 ("D21 whitespace-only cpu.max read as no limit", [('        set -f; set -- $_cm; _q=${1-}; _p=${2-}; _x=${3-}', '        set -f; set -- $_cm; _q=${1-max}; _p=${2-100000}; _x=${3-}')]),
 ("D22 relative path without leading slash accepted", [('  case $_rel in /*|\'\') ;; *) return 2 ;; esac', '  case $_rel in *) ;; esac')]),
]

def run(lib, tag):
    env = dict(os.environ)
    env["HOME"] = HOME
    env["TMPDIR"] = HOME
    env["HC_PROPERTY_SHELLS"] = "bash"
    env.pop("HELIX_JOBS", None); env.pop("HELIX_TIMEOUT_SCALE", None)
    log = os.path.join(OUT, tag + ".log")
    t0 = time.time()
    with open(log, "wb") as fh:
        p = subprocess.run(["nice", "-n", "10", "timeout", "-k", "5", BOUND, "bash", TEST, "--lib", lib],
                           stdout=fh, stderr=subprocess.STDOUT, env=env, cwd=REPO)
    return p.returncode, time.time() - t0, log

def main():
    src = open(SRC, encoding="utf-8").read()
    os.makedirs(OUT, exist_ok=True)
    res = open(os.path.join(OUT, "results.tsv"), "w")
    res.write("id\tverdict\trc\tseconds\tdescription\n")
    ctl = os.path.join(OUT, "control_lib.sh")
    open(ctl, "w").write(src)
    rc, dt, _ = run(ctl, "control")
    res.write(f"CTL\t{'PASS' if rc == 0 else 'CONTROL-FAIL'}\t{rc}\t{dt:.0f}\tunmutated copy\n"); res.flush()
    if rc != 0:
        print("control failed", rc); return 1
    only = set(sys.argv[4].split(",")) if len(sys.argv) > 4 and sys.argv[4] else None
    for desc, reps in M:
        mid = desc.split()[0]
        if only and mid not in only:
            continue
        s = src; bad = None
        for old, new in reps:
            n = s.count(old)
            if n != 1:
                bad = f"old text occurs {n} times: {old!r}"; break
            s = s.replace(old, new)
        if bad:
            res.write(f"{mid}\tINVALID\t-\t0\t{desc} ({bad})\n"); res.flush(); continue
        lib = os.path.join(OUT, mid + "_lib.sh")
        open(lib, "w").write(s)
        rc, dt, log = run(lib, mid)
        v = "KILLED" if rc != 0 else "SURVIVED"
        res.write(f"{mid}\t{v}\t{rc}\t{dt:.0f}\t{desc}\n"); res.flush()
    res.close()
    return 0

if __name__ == "__main__":
    sys.exit(main())
