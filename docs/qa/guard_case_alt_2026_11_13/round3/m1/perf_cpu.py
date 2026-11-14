#!/usr/bin/env python3
"""perf_cpu.py - CPU and wall time of every timed check in test_guard_bypasses.py, for M1 (round 3).

Purpose : the bypass suite compared WALL-CLOCK time of a guard run with a fixed limit, so a loaded host
          failed it while the guard itself was not slower (review round 2, M1). This script measures, for
          every member of that class (each timed_check, the R4/R5/R6 budget checks and every r2(...,
          limit=10) call), the child CPU time (RUSAGE_CHILDREN, user + system) and the wall time, ROUNDS
          times per guard, alternating the guards, so the CPU limits in the suite rest on measured data.
          The texts are built with the same expressions as the suite (line numbers in each row's name).
Usage   : python3 -I perf_cpu.py GUARD [GUARD ...] [--rounds N]   (N default 3)
Output  : TSV: check <TAB> limit <TAB> expected rc <TAB> guard <TAB> rc list <TAB> cpu list <TAB> wall list
          <TAB> cpu max <TAB> wall max, then the load average before and after.
Safety  : every text is sent to the guards as JSON on stdin only; nothing is executed by a shell.
Exit    : 0 after printing; 2 usage error. A measurement, not a gate.
Evidence: gate-logic class (§11.4.289(C)(2)); CPU time is far less load-sensitive than wall time, but a
          host under SMT contention still runs slower per CPU second: record the load with the numbers.
"""
import json
import os
import resource
import subprocess
import sys
import time

RM, HM, RF, SRV = "r" + "m", "/ho" + "me", "-r" + "f", "/s" + "rv"
TAIL = '\nexport HOME="$W/' + 'ho' + 'me"\n' + RM + ' ' + RF + ' "$HOME"'


def wtail(g):
    return 'W="$2"\n' + g + TAIL


def texts():
    out = []  # (name, limit, expected rc or None, text, env[, tool, Write path]); tool default Bash
    out.append(("L321 R4 ReDoS 1000 '<<' arithmetic lines", 5, 0,
                "".join("y%d=$((x << s))\n" % i for i in range(1000)) + 'T=$(mktemp -d)\n' + RM + ' ' + RF + ' "$T/x"\n', None))
    out.append(("L328 R4 ReDoS 4000 unterminated heredoc openers", 5, None,
                "<<a\n" * 4000 + 'T=$(mktemp -d)\n' + RM + ' ' + RF + ' "$T/x"\n', None))
    for k in (24, 40):
        out.append(("L360 R5 ReDoS k=%d" % k, 5, 2, wtail('[ -n "$W" ] || { ' + ('a  ;  ' * k) + '}'), None))
    out.append(("L388 R6 3000 distinct assignments", 15, None,
                "".join('v%d="$1"\n' % i for i in range(3000)) + 'T=$(mktemp -d)\n' + RM + ' ' + RF + ' "$T/x"\n', None))
    tc = [
        ("L673 perf: 1000 heredocs on one line", 6, 0, "cat " + " ".join("<<E%d" % i for i in range(1000)) + "\n"
         + "".join("b\nE%d\n" % i for i in range(1000)), None),
        ("L676 perf: 8000 chained functions", 6, 0, "\n".join("f%d() { f%d; }" % (i, i + 1) for i in range(8000)), None),
        ("L679 perf: mutually calling functions", 8, 0,
         "\n".join("f%d() { f%d; f%d; }" % (i, (i + 1) % 4000, (i + 2) % 4000) for i in range(4000)), None),
        ("L681 perf: mutually calling functions, literal scratch delete", 8, 0,
         "\n".join("f%d() { f%d; f%d; %s %s /tmp/work/build_x; }" % (i, (i + 1) % 4000, (i + 2) % 4000, RM, RF)
                   for i in range(4000)) + "\nf0", None),
        ("L683 perf: mutually calling functions, argument delete", 8, 2,
         "\n".join("f%d() { f%d; f%d; %s %s \"$1\"; }" % (i, (i + 1) % 4000, (i + 2) % 4000, RM, RF)
                   for i in range(4000)) + "\nf0 /home", None),
        ("L684 perf: 200 KB of $(", 8, 0, "$(" * 100000, None),
        ("L685 perf: 200 KB of $((", 8, 0, "$((" * 66666, None),
        ("L686 perf: 5000 lines", 6, 0, "\n".join("echo line %d; ls -l /tmp" % i for i in range(5000)), None),
        ("L687 perf: 200 KB single line", 6, 0, "echo " + "a" * 200000, None),
        ("L688 perf: 200 KB of semicolons", 6, 0, ";" * 200000, None),
        ("L689 perf: 20000-deep nested substitution", 8, 0, "echo " + "$(echo " * 20000 + "x" + ")" * 20000, None),
        ("L691 budget 0, no destructive verb", 6, 0, "echo hi; ls /tmp", {"GUARD_TIME_BUDGET": "0"}),
        ("L692 budget 0, literal scratch delete", 6, 0, "echo hi; %s %s /tmp/work/build_x" % (RM, RF),
         {"GUARD_TIME_BUDGET": "0"}),
        ("L694 budget 0, forced delete of a computed target", 6, 2, "echo hi; %s %s \"$(cat f)\"" % (RM, RF),
         {"GUARD_TIME_BUDGET": "0"}),
        ("L696 budget 0, incident command", 6, 2, "%s %s %s" % (RM, RF, HM), {"GUARD_TIME_BUDGET": "0"}),
    ]
    out += tc
    pad, padc = ": " + "a" * 700000 + "\n", "# " + "a" * 700000 + "\n"
    lines = "".join("echo line%d\n" % i for i in range(60000))
    for name, t in [("B pad + var-split verb", pad + "a=r;b=m;$a$b %s %s" % (RF, SRV)),
                    ("B pad comment + var-split verb", padc + "a=r;b=m;$a$b %s %s" % (RF, SRV)),
                    ("B pad + printf verb", pad + "$(printf '\\x72\\x6d') %s %s" % (RF, SRV)),
                    ("B pad + ansi-c verb", pad + "$'\\x72\\x6d' %s %s" % (RF, SRV)),
                    ("B pad + tr verb", pad + "$(echo cm|tr c r) %s %s" % (RF, SRV)),
                    ("B pad + brace verb", pad + "{r,}m %s %s" % (RF, SRV)),
                    ("B pad + eval of a built string", pad + 'eval "$a$b %s %s"' % (RF, SRV)),
                    ("B pad + literal protected delete + marker", "# guardrails:allow x\n" + pad + "%s %s %s" % (RM, RF, HM))]:
        out.append(("L813-822 r2 " + name, 10, 2, t, None))
    out.append(("L823 r2 B pad + mktemp delete, no marker", 10, 0, lines + 't=$(mktemp); %s -f "$t"' % RM, None))
    out.append(("L824 r2 B pad + harmless delete, marker on line 1", 10, 0,
                "# guardrails:allow generated cleanup\n" + lines + 't=$(mktemp); %s -f "$t"' % RM, None))
    out.append(("L825 r2 B 650 KB .sh, marker after shebang (Write)", 10, 0,
                "#!/bin/sh\n# guardrails:allow tmp\n" + lines + "t=$(mktemp)\n%s -f \"$t\"\n" % RM, None,
                "Write", None))
    out.append(("L827 r2 B 650 KB .sh, mktemp delete, no marker (Write)", 10, 0,
                "#!/bin/sh\n" + lines + "t=$(mktemp)\n%s -f \"$t\"\n" % RM, None, "Write", None))
    out.append(("L828 r2 B pad, nothing that can delete", 10, 0, lines + "ls -l /tmp\n", None))
    out.append(("L833 r2 B 650 KB markdown is data (Write .md)", 10, 0, "a" * 700000 + "\nuse %s carefully\n" % RM, None,
                "Write", "/nonexistent/x.md"))
    # the r3(..., limit=30) checks (round-3 section of the suite, B1 and I1): r3 calls r2 with the limit
    mk1, big = "# guardrails:allow test\n", ": " + "a" * 4100000 + "\n"
    hidden = [("literal", "%s %s %s" % (RM, RF, HM)), ("variable", 'D=%s; %s %s "$D"' % (HM, RM, RF)),
              ("split verb", "a=r;b=m;$a$b %s %s" % (RF, HM)), ("ansi-c verb", "$'\\x72\\x6d' %s /" % RF),
              ("array verb", 'a=(%s %s); "${a[@]}" %s' % (RM, RF, HM)),
              ("function argument", 'f(){ %s %s "$1"; }; f %s' % (RM, RF, HM)),
              ("bash -c", "bash -c '%s %s %s'" % (RM, RF, HM)), ("git clean in home", "cd ~ && git clean -fdx")]
    for name, body in hidden:
        out.append(("L876 r3 B1 %s, padded past the work budget" % name, 30, 2, mk1 + big + body, None))
    out.append(("L879 r3 B1 negative control: padded mktemp delete + marker", 30, 0,
                mk1 + big + 'd=$(mktemp -d); %s %s "$d"' % (RM, RF), None))
    out.append(("L882 r3 B1 negative control: padded, nothing deletes", 30, 0, big + "ls -l /tmp\n", None))
    near = ": " + "a" * 3900000 + "\n"
    out.append(("L886 r3 I1 3.9 MB word, literal protected delete", 30, 2, near + "%s %s %s" % (RM, RF, HM), None))
    out.append(("L887 r3 I1 3.9 MB quoted word, literal protected delete", 30, 2,
                ': "' + "b" * 3900000 + '"\n' + "%s %s %s" % (RM, RF, HM), None))
    out.append(("L888 r3 I1 3.9 MB word, nothing deletes", 30, 0, near + "ls -l /tmp\n", None))
    return [t if len(t) == 7 else t + ("Bash", None) for t in out]


def child_cpu():
    r = resource.getrusage(resource.RUSAGE_CHILDREN)
    return r.ru_utime + r.ru_stime


def measure(guard, text, env, tool="Bash", path=None):
    ti = {"command": text} if tool == "Bash" else {"file_path": path or "/nonexistent/x.sh", "content": text}
    payload = json.dumps({"tool_name": tool, "tool_input": ti})
    c0, t0 = child_cpu(), time.monotonic()
    try:
        rc = subprocess.run([sys.executable, "-I", guard], input=payload, capture_output=True, text=True, timeout=120,
                            env=dict(os.environ, **(env or {}))).returncode
    except subprocess.TimeoutExpired:
        rc = -1
    return rc, child_cpu() - c0, time.monotonic() - t0


def main():
    args, rounds = sys.argv[1:], 3
    if "--rounds" in args:
        i = args.index("--rounds")
        rounds = int(args[i + 1])
        del args[i:i + 2]
    if not args:
        print(__doc__)
        return 2
    print("load before: %s" % open("/proc/loadavg").read().strip())
    for name, limit, exp, text, env, tool, path in texts():
        res = {g: [] for g in args}
        for _ in range(rounds):
            for g in args:
                res[g].append(measure(g, text, env, tool, path))
        for g in args:
            rcs = [r[0] for r in res[g]]
            cpu = [r[1] for r in res[g]]
            wall = [r[2] for r in res[g]]
            print("\t".join([name, str(limit), "any" if exp is None else str(exp), os.path.basename(g),
                             ",".join(map(str, rcs)), ",".join("%.2f" % c for c in cpu),
                             ",".join("%.2f" % w for w in wall), "%.2f" % max(cpu), "%.2f" % max(wall)]), flush=True)
    print("load after: %s" % open("/proc/loadavg").read().strip())
    return 0


if __name__ == "__main__":
    sys.exit(main())
