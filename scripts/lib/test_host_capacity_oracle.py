#!/usr/bin/env python3
"""test_host_capacity_oracle.py - independent reference implementation of hc_cg_walk (scripts/lib/host_capacity.sh).

Purpose  : the property test of scripts/lib/test_host_capacity.sh compares the shell walk with this oracle over many
           deterministic random cgroup-v2 fixture chains (review r5: fixed fixtures only ever had the OUTER level smaller,
           so a walk that kept the outermost value instead of the minimum passed). Written from the documented contract
           in the library header, not translated line by line from the shell.
Usage    : test_host_capacity_oracle.py gen <seed> <outdir> <n>   build n fixture chains, print "<root>\t<rel>" per case
           test_host_capacity_oracle.py walk <root> <rel> <sel>   print the expected walk line, exit 0, or exit 2
           test_host_capacity_oracle.py expect <casefile>         for every "<root>\t<rel>" line and every selector
                                                                  print "<i> <sel> <rc> <line>" (one process for all)
           test_host_capacity_oracle.py live                      direct read of THIS process's chain:
                                                                  "<mem_limit_kb|max> <cpus|max> <MemTotal_kb>"
Contract : mem_limit_kb = min over the chain of min(memory.max, memory.high) in KiB (floor of bytes / 1024);
           mem_free_kb = min over the LIMITED levels of max(0, level_limit - current/1024 + inactive_file/1024);
           cpus = min over the chain of max(1, ceil(quota / period)); pids = every limited level "free:limit",
           deepest first. A limit file that exists but is unreadable or malformed (not 1..18 decimal digits, `max`
           allowed) -> exit 2; a limited memory level without a readable numeric memory.current -> exit 2; an unreadable
           or malformed memory.stat counts inactive_file as 0. A selector reads only its controller ("-" elsewhere).
Exit     : 0 ok, 2 unmeasurable / bad input, 64 usage.
"""
import os
import random
import re
import sys

NUM = re.compile(r"[0-9]{1,18}")
ERR = object()


def _read(p):
    with open(p, "rb") as fh:
        return fh.read().decode("ascii", "replace").rstrip("\n")


def _isnum(s):
    return NUM.fullmatch(s) is not None


def _exists(p):
    return os.path.exists(p)


def _readable(p):
    return os.path.exists(p) and os.access(p, os.R_OK)


def _level_memory(d):
    """Return (limit_kb|None, free_kb|None) of one level, or ERR."""
    lim = None
    for f in ("memory.max", "memory.high"):
        p = os.path.join(d, f)
        if not _exists(p):
            continue
        if not _readable(p):
            return ERR
        v = _read(p)
        if v == "max":
            continue
        if not _isnum(v):
            return ERR
        kb = int(v) // 1024
        lim = kb if lim is None else min(lim, kb)
    if lim is None:
        return (None, None)
    pc = os.path.join(d, "memory.current")
    if not _readable(pc):
        return ERR
    cur = _read(pc)
    if not _isnum(cur):
        return ERR
    ina = 0
    ps = os.path.join(d, "memory.stat")
    if _readable(ps):
        for line in _read(ps).split("\n"):
            fields = line.split()
            if fields and fields[0] == "inactive_file":
                v = fields[1] if len(fields) > 1 else ""
                ina = int(v) if _isnum(v) else 0   # host-limit: test-fixture oracle parse default for a non-number
                break
    return (lim, max(0, lim - int(cur) // 1024 + ina // 1024))


def _level_cpu(d):
    p = os.path.join(d, "cpu.max")
    if not _exists(p):
        return None
    if not _readable(p):
        return ERR
    text = _read(p)
    if "\n" in text:
        return ERR
    fields = text.split()
    if not fields:
        return ERR
    if fields[0] == "max":
        return None
    if len(fields) != 2 or not _isnum(fields[0]) or not _isnum(fields[1]) or int(fields[1]) == 0:
        return ERR
    q, per = int(fields[0]), int(fields[1])
    return max(1, -(-q // per))


def _level_pids(d):
    p = os.path.join(d, "pids.max")
    if not _exists(p):
        return None
    if not _readable(p):
        return ERR
    pm = _read(p)
    if pm == "max":
        return None
    if not _isnum(pm):
        return ERR
    pc = os.path.join(d, "pids.current")
    if not _readable(pc):
        return ERR
    cur = _read(pc)
    if not _isnum(cur):
        return ERR
    return "%d:%d" % (max(0, int(pm) - int(cur)), int(pm))


def walk(root, rel, sel):
    if not root or not os.path.isdir(root) or not (rel == "" or rel.startswith("/")):
        return None
    if sel not in ("all", "memory", "cpu", "pids"):
        return None
    d = root + (rel[:-1] if rel.endswith("/") else rel)
    lim = free = cpu = None
    pids = []
    while True:
        if os.path.isdir(d):
            if sel in ("all", "memory"):
                m = _level_memory(d)
                if m is ERR:
                    return None
                if m[0] is not None:
                    lim = m[0] if lim is None else min(lim, m[0])
                    free = m[1] if free is None else min(free, m[1])
            if sel in ("all", "cpu"):
                c = _level_cpu(d)
                if c is ERR:
                    return None
                if c is not None:
                    cpu = c if cpu is None else min(cpu, c)
            if sel in ("all", "pids"):
                p = _level_pids(d)
                if p is ERR:
                    return None
                if p is not None:
                    pids.append(p)
        if d == root:
            break
        d = d.rsplit("/", 1)[0]
        if not d or not d.startswith(root):
            break
    out = ["max" if lim is None else str(lim), "max" if free is None else str(free),
           "max" if cpu is None else str(cpu), ",".join(pids) if pids else "max"]
    if sel == "memory":
        out[2] = out[3] = "-"
    elif sel == "cpu":
        out[0] = out[1] = out[3] = "-"
    elif sel == "pids":
        out[0] = out[1] = out[2] = "-"
    return " ".join(out)


# ------------------------------------------------------------------ generator ---
GIB = 1024 ** 3


def _num(rng, v):
    s = str(v)
    return "0" + s if rng.random() < 0.12 else s          # leading zero: must stay decimal (octal hazard)


def _w(path, text):
    with open(path, "w") as fh:
        fh.write(text)


def _gen_level(rng, d, shape):
    """Write one level. shape: dict of forced choices (named shapes) or None."""
    shape = shape or {}
    mode = shape.get("mem", rng.choice(["none", "max", "max-val", "high-val", "both-val", "both-max"]))
    lim = None
    if mode != "none":
        mx = "max" if mode in ("max", "high-val", "both-max") else None
        hi = None
        if mode in ("max-val", "both-val"):
            v = shape.get("max_b", rng.randint(1, 64) * GIB + rng.choice([0, 0, 17, 1023]))
            mx = _num(rng, v)
            lim = v // 1024
        if mode in ("high-val", "both-val"):
            v = shape.get("high_b", rng.randint(1, 64) * GIB + rng.choice([0, 0, 513]))
            hi = _num(rng, v)
            lim = v // 1024 if lim is None else min(lim, v // 1024)
        if mode == "both-max":
            hi = "max"
        if mx is not None:
            _w(os.path.join(d, "memory.max"), mx + "\n")
        if hi is not None:
            _w(os.path.join(d, "memory.high"), hi + "\n")
    cap = (lim or 64 * 1024 * 1024) * 1024  # host-limit: test-fixture random range bound for memory.current when no level limits
    cur = shape.get("cur_b", rng.randint(0, int(cap * 1.3)))
    _w(os.path.join(d, "memory.current"), _num(rng, cur) + "\n")
    if rng.random() < 0.8:
        ina = shape.get("ina_b", rng.randint(0, cur))
        body = "anon %d\n" % rng.randint(0, cur)
        if rng.random() < 0.9:
            body += "inactive_file %s\n" % _num(rng, ina)
        body += "active_file %d\n" % rng.randint(0, cur)
        _w(os.path.join(d, "memory.stat"), body)
    cmode = shape.get("cpu", rng.choice(["none", "max", "val", "val", "val"]))
    if cmode == "max":
        _w(os.path.join(d, "cpu.max"), "max 100000\n")
    elif cmode == "val":
        per = shape.get("per", rng.choice([100000, 50000, 250000]))
        q = shape.get("quota", rng.randint(1, 64) * per + rng.choice([0, 0, 1, per // 2]))
        nl = "\n" if rng.random() < 0.75 else ""            # no trailing newline: read -r used to fail
        _w(os.path.join(d, "cpu.max"), "%s %s%s" % (_num(rng, q), _num(rng, per), nl))
    pmode = rng.choice(["none", "max", "val"])
    if pmode == "max":
        _w(os.path.join(d, "pids.max"), "max\n")
    if pmode == "val":
        pm = rng.randint(100, 40000)
        _w(os.path.join(d, "pids.max"), _num(rng, pm) + "\n")
        _w(os.path.join(d, "pids.current"), _num(rng, rng.randint(0, int(pm * 1.2))) + "\n")


FAULTS = ["mem-garbage", "mem-19digits", "unreadable-max", "unreadable-high", "unreadable-cpu", "unreadable-pids",
          "unreadable-current", "missing-current", "cpu-x", "cpu-3fields", "cpu-empty", "cpu-multiline",
          "cpu-zero-period", "unreadable-stat", "stat-garbage"]


def _fault(rng, levels, kind):
    d = rng.choice(levels)
    j = os.path.join
    if kind == "mem-garbage":
        _w(j(d, "memory.max"), "garbage\n")
    elif kind == "mem-19digits":
        _w(j(d, "memory.high"), "1234567890123456789\n")
    elif kind.startswith("unreadable-"):
        name = {"max": "memory.max", "high": "memory.high", "cpu": "cpu.max", "pids": "pids.max",
                "current": "memory.current", "stat": "memory.stat"}[kind.split("-", 1)[1]]
        if not os.path.exists(j(d, name)):
            _w(j(d, name), {"memory.max": "%d\n" % GIB, "memory.high": "%d\n" % GIB, "cpu.max": "200000 100000\n",
                            "pids.max": "100\n", "memory.current": "0\n", "memory.stat": "inactive_file 0\n"}[name])
            if name == "pids.max":
                _w(j(d, "pids.current"), "1\n")
        os.chmod(j(d, name), 0)
    elif kind == "missing-current":
        _w(j(d, "memory.max"), "%d\n" % GIB)
        os.unlink(j(d, "memory.current"))
    elif kind == "cpu-x":
        _w(j(d, "cpu.max"), "1 x\n")
    elif kind == "cpu-3fields":
        _w(j(d, "cpu.max"), "100000 100000 7\n")
    elif kind == "cpu-empty":
        _w(j(d, "cpu.max"), "")
    elif kind == "cpu-multiline":
        _w(j(d, "cpu.max"), "100000 100000\njunk\n")
    elif kind == "cpu-zero-period":
        _w(j(d, "cpu.max"), "100000 0\n")
    elif kind == "stat-garbage":
        _w(j(d, "memory.stat"), "inactive_file lots\n")


# Named shapes (review r5 RV5-1/2/3/5/7): each one is a chain where a wrong walk gives a different answer.
NAMED = {
    "deepest-smaller": [{"mem": "max-val", "max_b": 32 * GIB, "cur_b": GIB, "ina_b": 0, "cpu": "val", "per": 100000,  # host-limit: test-fixture named cgroup chain shape
                         "quota": 1600000},
                        {"mem": "max-val", "max_b": 16 * GIB, "cur_b": GIB, "ina_b": 0, "cpu": "val", "per": 100000,  # host-limit: test-fixture named cgroup chain shape
                         "quota": 800000},
                        {"mem": "max-val", "max_b": 2 * GIB, "cur_b": GIB // 2, "ina_b": 0, "cpu": "val",  # host-limit: test-fixture named cgroup chain shape
                         "per": 100000, "quota": 200000}],
    "outer-smaller": [{"mem": "max-val", "max_b": 2 * GIB, "cpu": "val", "per": 100000, "quota": 200000},  # host-limit: test-fixture named cgroup chain shape
                      {"mem": "max-val", "max_b": 16 * GIB, "cpu": "val", "per": 100000, "quota": 800000},  # host-limit: test-fixture named cgroup chain shape
                      {"mem": "max-val", "max_b": 32 * GIB, "cpu": "val", "per": 100000, "quota": 1600000}],  # host-limit: test-fixture named cgroup chain shape
    "middle-max": [{"mem": "max-val", "max_b": 8 * GIB, "cpu": "val", "per": 100000, "quota": 400000},  # host-limit: test-fixture named cgroup chain shape
                   {"mem": "both-max", "cpu": "max"},
                   {"mem": "max-val", "max_b": 4 * GIB, "cpu": "val", "per": 100000, "quota": 300000}],  # host-limit: test-fixture named cgroup chain shape
    "current-above-limit": [{"mem": "max-val", "max_b": 8 * GIB, "cur_b": GIB, "ina_b": 0},  # host-limit: test-fixture named cgroup chain shape
                            {"mem": "max-val", "max_b": 2 * GIB, "cur_b": 3 * GIB, "ina_b": 0}],  # host-limit: test-fixture named cgroup chain shape
    "outer-free-binds": [{"mem": "max-val", "max_b": 8 * GIB, "cur_b": 7 * GIB + GIB // 2, "ina_b": 0},  # host-limit: test-fixture named cgroup chain shape
                         {"mem": "max-val", "max_b": 4 * GIB, "cur_b": GIB, "ina_b": 0}],  # host-limit: test-fixture named cgroup chain shape
}


def _build(rng, root, n_levels, shapes=None):
    os.makedirs(root, exist_ok=True)
    levels = [root]
    d = root
    for i in range(n_levels):
        d = os.path.join(d, "l%d" % i)
        os.makedirs(d, exist_ok=True)
        levels.append(d)
    # shapes are given outermost first for the levels BELOW the root
    for i, lv in enumerate(levels):
        shape = None
        if shapes is not None:
            shape = shapes[i - 1] if i >= 1 and i - 1 < len(shapes) else {"mem": "none", "cpu": "none"}
        _gen_level(rng, lv, shape)
    return levels, "/" + "/".join("l%d" % i for i in range(n_levels))


def gen(seed, outdir, n):
    rng = random.Random(seed)
    can_chmod = os.geteuid() != 0                         # root reads mode-000 files: no unreadable faults then
    cases = []
    for name, shapes in sorted(NAMED.items()):
        root = os.path.join(outdir, "named-" + name)
        _, rel = _build(random.Random(name), root, len(shapes), shapes)
        cases.append((root, rel))
    root = os.path.join(outdir, "named-unreadable-ancestor")
    levels, rel = _build(random.Random(7), root, 3, NAMED["deepest-smaller"])
    if can_chmod:
        os.chmod(os.path.join(levels[1], "memory.max"), 0)  # an unreadable ANCESTOR limit: exit 2, never skipped
    cases.append((root, rel))
    for i in range(n):
        root = os.path.join(outdir, "c%03d" % i)
        levels, rel = _build(rng, root, rng.randint(1, 5))
        if rng.random() < 0.3:
            kinds = [k for k in FAULTS if can_chmod or not k.startswith("unreadable-")]
            _fault(rng, levels, rng.choice(kinds))
        cases.append((root, rel))
    for root, rel in cases:
        print("%s\t%s" % (root, rel))


def live():
    lim = cpu = None
    try:
        with open("/proc/self/cgroup") as fh:
            rel = next((l[3:].rstrip("\n") for l in fh if l.startswith("0::")), None)
    except OSError:
        rel = None
    if rel and os.path.isdir("/sys/fs/cgroup"):
        line = walk("/sys/fs/cgroup", rel, "all")
        if line is None:
            print("unmeasurable")
            return 2   # host-limit: test-fixture exit status, not a limit
        f = line.split()
        lim, cpu = f[0], f[2]
    total = None
    with open("/proc/meminfo") as fh:
        for l in fh:
            if l.startswith("MemTotal:"):
                total = l.split()[1]
    print("%s %s %s" % (lim or "max", cpu or "max", total))
    return 0


def main(argv):
    if len(argv) >= 2 and argv[1] == "gen" and len(argv) == 5:
        gen(int(argv[2]), argv[3], int(argv[4]))
        return 0
    if len(argv) == 5 and argv[1] == "walk":
        out = walk(argv[2], argv[3], argv[4])
        if out is None:
            return 2   # host-limit: test-fixture exit status, not a limit
        print(out)
        return 0
    if len(argv) == 3 and argv[1] == "expect":
        with open(argv[2]) as fh:
            for i, line in enumerate(l.rstrip("\n") for l in fh):
                root, rel = line.split("\t")
                for sel in ("all", "memory", "cpu", "pids"):
                    out = walk(root, rel, sel)
                    print("%d %s %d %s" % (i, sel, 2 if out is None else 0, "" if out is None else out))
        return 0
    if len(argv) == 2 and argv[1] == "live":
        return live()
    sys.stderr.write(__doc__)
    return 64


if __name__ == "__main__":
    sys.exit(main(sys.argv))
