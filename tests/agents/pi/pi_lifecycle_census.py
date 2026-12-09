#!/usr/bin/env python3
"""Census of the lifecycle, proof-of-death, budget and signal branch atoms of tests/agents/pi/pi_live_matrix.py, and the mutants
derived from it.

The class (rounds 3 and 4 of the review of the Pi live matrix): a branch, comparison, ordering or magnitude of the process
lifecycle, the sandbox self-proof, the byte budget or the signal path that no passing case falsifies. This tool ENUMERATES every
atom of that class from the harness's syntax tree, over WHOLE functions (the round-3 census covered branch atoms only and, of
outer(), a region: every survivor of that round sat in a kind or region it did not mutate), and DERIVES one mutant per atom
mechanically, so no member of the class can be left out by choice:

  test       the test of an if / elif / while / conditional expression  -> forced False (the branch never runs)
  operand    one operand of an and/or inside such a test or assigned/returned value -> forced True for and, False for or
  compif     the condition of a comprehension                             -> forced True (nothing is filtered out)
  check      a value of a dict literal of checks (pin_child's checks)    -> forced True (the check always passes)
  except     an except handler                                            -> its body re-raises (the error is no longer handled)
  bound      the timeout of pidfd_exited(...) or of .wait/.communicate/.join(timeout=...) -> 0 (no wait)
  effect     a lifecycle effect statement: a call of a name in EFFECTS, or an assignment to _SIG[...] or L[...]
                                                                          -> pass (the effect never happens)
  vcompare   a comparison (any operator, any operands)                    -> negated: not (<comparison>)
  vbound     an ordering comparison < <= > >=                             -> the neighbouring operator (off by one at the edge)
  arith      an arithmetic operator + - * / // %                          -> another operator
  numconst   a number that is an operand of arithmetic                    -> a tenth of it (the unit or magnitude is wrong)
  csub       a constant subscript or slice bound                          -> the next index
  sigconst   a signal constant (signal.SIGKILL, SIGTERM, SIGHUP)          -> another signal
  boolconst  a True/False assigned, returned or held in a dict literal    -> its negation
  order      two ADJACENT statements of one block                         -> swapped
  defer      an assignment to _SIG[...]                                   -> moved to the end of its block (just before a final return)

Scope: the functions in SCOPE, whole. NOT mutated (stated, not hidden): module-level constants (INFO_WAIT_S, REAP_WAIT_S,
DEATH_WAIT_S, LOAD_FACTOR_MAX, BYTE_BUDGET, FREE_FLOOR, BUDGET_POLL_S: a scaled bound is a timing parameter whose kill would
depend on host load; the magnitude of the bounds the lifecycle USES is pinned by U_death_wait_has_the_full_magnitude and
U_wait_bounds_follow_the_load), string subscripts (dict keys), messages, and statements outside SCOPE (the pure helpers of the
write boundary, the verdict channel and the P01..P13 tests, which have their own mutation groups R*/RV*/O*/A*..G* in the
mutation driver). An atom is either falsified by its derived mutant (the mutation driver tests/agents/pi/
test_pi_live_matrix_mutations.py runs every derived mutant through the whole suite: group K, with a control run before and after
every batch, a kill counted only when the control passed in the same window) or registered in EQUIVALENT with the argument no case
can tell it apart; an EQUIVALENT entry is keyed by function | kind | source text, so it survives edits elsewhere.
UNIT-CLASS: reads the harness's source only.

Control needles (§11.4.201(7)(b), §11.4.273): every kind must be seen at its known place (NEEDLES; a kind that finds nothing makes
the census BLIND); a scope name that does not exist in the harness, an EQUIVALENT entry that names no derived mutant, or a derived
mutant whose anchor is not unique or whose text does not change the code make the census BLIND or STALE rather than clean.
usage: pi_lifecycle_census.py [--harness PATH] [--list] [--json] [--scope-extra NAME ...]
Exit: 0 every atom has an applicable derived mutant or a registered EQUIVALENT | 1 an EQUIVALENT entry is stale or an anchor is
not unique | 2 BLIND (a scope function is missing, a needle was not found, or the harness does not parse).
"""
import argparse, ast, json, pathlib, sys

HERE = pathlib.Path(__file__).resolve().parent
SCOPE = ("ns_ids", "set_parent_death_signal", "parent_death_signal", "sandbox_proof", "rm_sandbox", "cgroup_cpu_quota", "cpu_budget",
         "wait_bounds", "temp_root_fstype", "tmp_space_problem", "used_bytes", "start_budget_monitor", "_on_signal", "pidfd_exited",
         "parse_info", "read_bwrap_info", "_proc_status", "_descends_from", "pin_child", "_send_kill", "_killed", "_kill_started",
         "_kill_now", "new_life", "start_sandbox", "stop_sandbox", "outer", "_outer")
EFFECTS = {"signal", "_kill_now", "_kill_started", "_killed", "rm_sandbox", "set_parent_death_signal", "wait", "close",
           "pidfd_send_signal", "send_signal", "update", "append", "unregister", "register", "set_blocking", "not_dumpable", "set",
           "join", "start"}
SIGNALS = {"SIGKILL": "SIGTERM", "SIGTERM": "SIGKILL", "SIGHUP": "SIGTERM"}
# a statement is lifecycle-significant when it calls one of these or writes _SIG[...] / L[...]; only a swap of two significant
# statements is an order atom (a swap with a statement that touches neither the processes, fds nor the signal state is trivially
# equivalent and is not enumerated: stated, not hidden)
SIGNIFICANT_CALLS = set(SCOPE) | EFFECTS | {"pidfd_open", "pidfd_send_signal", "poll", "mkdtemp", "mkdir", "rmtree", "Popen", "communicate",
                                            "pipe", "read", "open", "listdir", "scandir", "readlink", "unlink"}
ORDER_SKIP = (ast.Return, ast.Raise, ast.Break, ast.Continue, ast.Pass, ast.FunctionDef, ast.Global, ast.Nonlocal, ast.Import,
              ast.ImportFrom)
# (function, kind, text the atom must contain): a known atom of every kind; the census is BLIND when one is not found
NEEDLES = (("pin_child", "test", "fails"), ("_outer", "vcompare", 'fs != "tmpfs"'), ("pin_child", "vbound", "child <= 1"),
           ("pidfd_exited", "arith", "timeout * 1000"), ("pidfd_exited", "numconst", "1000"), ("pin_child", "csub", "-1"),
           ("_send_kill", "sigconst", "signal.SIGKILL"), ("_send_kill", "boolconst", "True"),
           ("start_sandbox", "order", '_SIG["kill"] = lambda'), ("stop_sandbox", "defer", '_SIG["kill"] = None'))
# Derived mutants no hermetic case can tell apart from the harness, each with the argument (key -> reason). The key is
# "<function>|<kind>|<source text>" (a second atom with the same key is "...#2"). Every entry must name a derived mutant that
# exists (a stale entry is reported, exit 1).
EQUIVALENT = {
    # po.unregister(info_r) runs only right after info_open became False, and info_open False ends the while loop before the
    # next poll; the poll object is then dropped. Without the unregister no further poll happens, so no case can observe it.
    "read_bwrap_info|effect|po.unregister(info_r)": "info_open=False ends the loop before any further poll; the unregister has no observable effect",
}


def _offsets(src):
    """Byte offset of the start of every line (ast column offsets are UTF-8 byte offsets)."""
    b = src.encode()
    starts, i = [0], 0
    while True:
        i = b.find(b"\n", i)
        if i < 0:
            return b, starts
        i += 1
        starts.append(i)


class Census:
    def __init__(self, src):
        self.src = src
        self.b, self.starts = _offsets(src)
        self.tree = ast.parse(src)
        self.atoms = []
        self.missing = []

    def pos(self, line, col):
        return self.starts[line - 1] + col

    def seg(self, node):
        return self.pos(node.lineno, node.col_offset), self.pos(node.end_lineno, node.end_col_offset)

    def line_start(self, lineno):
        return self.starts[lineno - 1]

    def line_end(self, lineno):
        """Byte offset of the newline that ends the line (or the end of the file)."""
        return self.starts[lineno] - 1 if lineno < len(self.starts) else len(self.b)

    def mutant(self, a, z, new):
        """(old, new) text anchors: the full lines around bytes a..z with a..z replaced by `new`; widened upward until unique."""
        lo = self.b.rfind(b"\n", 0, a) + 1
        hi = self.b.find(b"\n", z)
        hi = len(self.b) if hi < 0 else hi + 1
        while True:
            old = self.b[lo:hi].decode()
            if self.src.count(old) == 1 or lo == 0:
                break
            lo = self.b.rfind(b"\n", 0, lo - 1) + 1
        rep = (self.b[lo:a] + new.encode() + self.b[z:hi]).decode()
        return old, rep

    def put(self, fn, kind, line, text, a, z, new):
        old, rep = self.mutant(a, z, new)
        self.atoms.append({"func": fn, "kind": kind, "line": line, "text": text, "old": old, "new": rep})

    def add(self, fn, kind, node, new, text=None):
        a, z = self.seg(node)
        self.put(fn, kind, node.lineno, text or self.b[a:z].decode(), a, z, new)

    def add_except(self, fn, h):
        first = h.body[0]
        a = self.pos(first.lineno, 0)
        z = self.pos(first.lineno, first.col_offset)
        indent = self.b[a:z].decode()
        hdr = self.b[self.pos(h.lineno, h.col_offset):self.b.find(b"\n", self.pos(h.lineno, h.col_offset))].decode().strip()
        self.put(fn, "except", h.lineno, hdr, z, z, "raise\n" + indent)

    def effect(self, fn, n):
        if isinstance(n, ast.Expr) and isinstance(n.value, ast.Call):
            f = n.value.func
            nm = f.attr if isinstance(f, ast.Attribute) else (f.id if isinstance(f, ast.Name) else None)
            if nm in EFFECTS:
                self.add(fn, "effect", n, "pass")
        elif isinstance(n, ast.Assign) and any(isinstance(t, ast.Subscript) and isinstance(t.value, ast.Name) and t.value.id in ("_SIG", "L")
                                               for t in n.targets):
            self.add(fn, "effect", n, "pass")

    def between(self, left, right):
        """The bytes between two sibling nodes (where an infix operator sits) and their start offset."""
        a = self.seg(left)[1]
        z = self.seg(right)[0]
        return a, z, self.b[a:z].decode()

    def lines_of(self, st):
        return self.b[self.line_start(st.lineno):self.line_end(st.end_lineno)].decode()

    def order(self, fn, nodes):
        """Adjacent statements of every block: swapped; an assignment to _SIG[...] moved to the end of its block."""
        for blk in ([getattr(n, f) for f in ("body", "orelse", "finalbody") if isinstance(getattr(n, f, None), list)] for n in nodes):
            for stmts in blk:
                self.order_block(fn, stmts)

    def order_block(self, fn, stmts):
        def significant(st):
            for x in ast.walk(st):
                if isinstance(x, ast.Call):
                    f = x.func
                    nm = f.attr if isinstance(f, ast.Attribute) else (f.id if isinstance(f, ast.Name) else None)
                    if nm in SIGNIFICANT_CALLS:
                        return True
                if isinstance(x, (ast.Assign, ast.AugAssign)) and any(
                        isinstance(t, ast.Subscript) and isinstance(t.value, ast.Name) and t.value.id in ("_SIG", "L")
                        for t in (x.targets if isinstance(x, ast.Assign) else [x.target])):
                    return True
            return False

        def keep(st):
            if isinstance(st, ORDER_SKIP):
                return False
            return not (isinstance(st, ast.Expr) and isinstance(st.value, ast.Constant) and isinstance(st.value.value, str))
        for s1, s2 in zip(stmts, stmts[1:]):
            if not (keep(s1) and keep(s2) and significant(s1) and significant(s2)) or s1.end_lineno >= s2.lineno:
                continue
            A = self.lines_of(s1).split("\n")
            gap = self.b[self.line_end(s1.end_lineno) + 1:self.line_start(s2.lineno)].decode().rstrip("\n")
            B = self.lines_of(s2).split("\n")
            new = "\n".join(B + ([gap] if gap else []) + A)
            first = lambda st: self.lines_of(st).split("\n")[0].strip()
            self.put(fn, "order", s1.lineno, "%s <-> %s" % (first(s1), first(s2)), self.line_start(s1.lineno), self.line_end(s2.end_lineno), new)
        last = stmts[-1] if stmts else None
        for i, st in enumerate(stmts[:-1]):
            if isinstance(st, ast.Assign) and any(isinstance(t, ast.Subscript) and isinstance(t.value, ast.Name) and t.value.id == "_SIG"
                                                  for t in st.targets):
                rest = stmts[i + 1:-1] if isinstance(last, ast.Return) else stmts[i + 1:]
                if not rest or any(x.end_lineno >= y.lineno for x, y in zip([st] + rest, rest + [last])):
                    continue
                end = last if isinstance(last, ast.Return) else rest[-1]
                after = rest[-1].end_lineno
                mid = self.b[self.line_end(st.end_lineno) + 1:self.line_end(after)].decode()
                tail = self.b[self.line_end(after) + 1:self.line_end(end.end_lineno)].decode() if end is last and isinstance(last, ast.Return) else ""
                new = mid + "\n" + self.lines_of(st) + ("\n" + tail if tail else "")
                self.put(fn, "defer", st.lineno, self.lines_of(st).strip(), self.line_start(st.lineno), self.line_end(end.end_lineno), new)

    def visit(self, fn, node):
        parent = {}
        for n in ast.walk(node):
            for ch in ast.iter_child_nodes(n):
                parent[ch] = n
        self.order(fn, list(ast.walk(node)))
        for n in ast.walk(node):
            if n is node:
                continue
            self.effect(fn, n)
            if isinstance(n, (ast.If, ast.While, ast.IfExp)):
                self.add(fn, "test", n.test, "False")
                if isinstance(n.test, ast.BoolOp):
                    for v in n.test.values:
                        self.add(fn, "operand", v, "True" if isinstance(n.test.op, ast.And) else "False")
            elif isinstance(n, (ast.Assign, ast.Return)) and isinstance(n.value, ast.BoolOp):
                for v in n.value.values:
                    self.add(fn, "operand", v, "True" if isinstance(n.value.op, ast.And) else "False")
                for v in n.value.values:  # a nested and/or in an operand: its operands too (L['dead'] = a or (b and c))
                    if isinstance(v, ast.BoolOp):
                        for w in v.values:
                            self.add(fn, "operand", w, "True" if isinstance(v.op, ast.And) else "False")
            elif isinstance(n, ast.comprehension):
                for c in n.ifs:
                    self.add(fn, "compif", c, "True")
            elif isinstance(n, ast.ExceptHandler):
                self.add_except(fn, n)
            elif isinstance(n, ast.Assign) and any(isinstance(t, ast.Name) and t.id == "checks" for t in n.targets) \
                    and isinstance(n.value, ast.Dict):
                for k, v in zip(n.value.keys, n.value.values):
                    self.add(fn, "check", v, "True", text="%s: %s" % (ast.literal_eval(k), ast.get_source_segment(self.src, v)))
            elif isinstance(n, ast.Call):
                f = n.func
                if isinstance(f, ast.Name) and f.id == "pidfd_exited" and len(n.args) == 2 and \
                        not (isinstance(n.args[1], ast.Constant) and n.args[1].value == 0):
                    self.add(fn, "bound", n.args[1], "0")
                if isinstance(f, ast.Attribute) and f.attr in ("wait", "communicate", "join"):
                    for kw in n.keywords:
                        if kw.arg == "timeout":
                            self.add(fn, "bound", kw.value, "0")
            if isinstance(n, ast.Compare):
                a, z = self.seg(n)
                self.add(fn, "vcompare", n, "not (%s)" % self.b[a:z].decode())
                if len(n.ops) == 1 and isinstance(n.ops[0], (ast.Lt, ast.LtE, ast.Gt, ast.GtE)):
                    ma, mz, mid = self.between(n.left, n.comparators[0])
                    op = mid.strip().strip("()").strip()
                    nb = {"<": "<=", "<=": "<", ">": ">=", ">=": ">"}.get(op)
                    if nb:
                        at = mid.index(op)
                        self.put(fn, "vbound", n.lineno, self.b[a:z].decode(), ma + at, ma + at + len(op), nb)
            elif isinstance(n, ast.BinOp) and not any(isinstance(x, (ast.Constant, ast.JoinedStr)) and (
                    isinstance(getattr(x, "value", None), (str, bytes)) or isinstance(x, ast.JoinedStr)) for x in (n.left, n.right)):
                opmap = {ast.Add: "-", ast.Sub: "+", ast.Mult: "+", ast.Div: "*", ast.FloorDiv: "*", ast.Mod: "*"}
                new = opmap.get(type(n.op))
                if new:
                    ma, mz, mid = self.between(n.left, n.right)
                    sym = {ast.Add: "+", ast.Sub: "-", ast.Mult: "*", ast.Div: "/", ast.FloorDiv: "//", ast.Mod: "%"}[type(n.op)]
                    at = mid.find(sym)
                    if at >= 0:
                        a, z = self.seg(n)
                        self.put(fn, "arith", n.lineno, self.b[a:z].decode(), ma + at, ma + at + len(sym), new)
            elif isinstance(n, ast.Constant) and isinstance(n.value, (int, float)) and not isinstance(n.value, bool):
                if isinstance(parent.get(n), ast.BinOp) and n.value and not isinstance(parent[n].left, ast.Constant) \
                        or (isinstance(parent.get(n), ast.BinOp) and n.value and isinstance(parent[n].left, ast.Constant)
                            and not isinstance(parent[n].left.value, (str, bytes))):
                    v = n.value
                    new = str(v // 10) if isinstance(v, int) and v % 10 == 0 else repr(v / 10)
                    self.add(fn, "numconst", n, new)
            elif isinstance(n, ast.Subscript):
                sl = n.slice
                def val(x):
                    if isinstance(x, ast.Constant) and isinstance(x.value, int) and not isinstance(x.value, bool):
                        return x.value
                    if isinstance(x, ast.UnaryOp) and isinstance(x.op, ast.USub) and isinstance(x.operand, ast.Constant) \
                            and isinstance(x.operand.value, int):
                        return -x.operand.value
                    return None
                targets = [sl] if val(sl) is not None else ([sl.lower, sl.upper] if isinstance(sl, ast.Slice) else [])
                for x in targets:
                    if x is not None and val(x) is not None:
                        self.add(fn, "csub", x, str(val(x) + 1))
            elif isinstance(n, ast.Attribute) and isinstance(n.value, ast.Name) and n.value.id == "signal" and n.attr in SIGNALS:
                self.add(fn, "sigconst", n, "signal." + SIGNALS[n.attr])
            if isinstance(n, (ast.Assign, ast.Return)) and isinstance(n.value, ast.Constant) and isinstance(n.value.value, bool):
                self.add(fn, "boolconst", n.value, str(not n.value.value))
            elif isinstance(n, ast.Dict):
                for v in n.values:
                    if isinstance(v, ast.Constant) and isinstance(v.value, bool):
                        self.add(fn, "boolconst", v, str(not v.value))

    def run(self, scope):
        funcs = {n.name: n for n in self.tree.body if isinstance(n, ast.FunctionDef)}
        self.missing = [f for f in scope if f not in funcs]
        for f in scope:
            if f in funcs:
                self.visit(f, funcs[f])


def name_atoms(atoms):
    """Stable names: K_<func>_<kind>_<k> (k counts the atoms of that kind in that function in source order) and a key
    '<func>|<kind>|<text>' (with '#n' for the n-th atom of an identical key) that EQUIVALENT uses."""
    seen, keys = {}, {}
    for a in sorted(atoms, key=lambda a: (a["func"], a["line"], a["kind"], a["text"])):
        k = seen[(a["func"], a["kind"])] = seen.get((a["func"], a["kind"]), 0) + 1
        a["name"] = "K_%s_%s_%d" % (a["func"].strip("_"), a["kind"], k)
        base = "%s|%s|%s" % (a["func"], a["kind"], a["text"])
        keys[base] = keys.get(base, 0) + 1
        a["key"] = base if keys[base] == 1 else "%s#%d" % (base, keys[base])
    return atoms


def census(src, scope=SCOPE, parse=True):
    """(atoms, problems, blind): atoms carry name/key/old/new; problems are stale or non-unique entries; blind lists why the
    census cannot be trusted."""
    blind, problems = [], []
    try:
        c = Census(src)
    except SyntaxError as e:
        return [], [], ["the harness does not parse: %s" % e]
    c.run(scope)
    blind += ["scope function not in the harness: %s" % m for m in c.missing]
    atoms = name_atoms(c.atoms)
    if scope == SCOPE:
        for fn, kind, text in NEEDLES:
            if not any(a["func"] == fn and a["kind"] == kind and text in a["text"] for a in atoms):
                blind.append("needle not found: %s %s %r" % (fn, kind, text))
    keys = {a["key"] for a in atoms}
    for k in EQUIVALENT:
        if k not in keys:
            problems.append("EQUIVALENT names no derived mutant: %s" % k)
    for a in atoms:
        if src.count(a["old"]) != 1:
            problems.append("%s: anchor found %d times" % (a["name"], src.count(a["old"])))
        elif a["old"] == a["new"]:
            problems.append("%s: the mutant does not change the code" % a["name"])
        elif parse:
            try:
                ast.parse(src.replace(a["old"], a["new"]))
            except SyntaxError as e:
                problems.append("%s: the mutant does not parse (%s)" % (a["name"], e))
    return atoms, problems, blind


def derived_mutants(src):
    """(name, old, new) for every atom not registered EQUIVALENT; raises when the census is blind or stale."""
    atoms, problems, blind = census(src)
    if blind or problems:
        raise RuntimeError("lifecycle census not clean: %s" % (blind + problems))
    return [(a["name"], a["old"], a["new"]) for a in atoms if a["key"] not in EQUIVALENT]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--harness", default=str(HERE / "pi_live_matrix.py"))
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--scope-extra", action="append", default=[])
    a = ap.parse_args()
    src = pathlib.Path(a.harness).read_text()
    atoms, problems, blind = census(src, SCOPE + tuple(a.scope_extra))
    if a.json:
        print(json.dumps({"atoms": atoms, "problems": problems, "blind": blind}, indent=1))
    elif a.list:
        for x in atoms:
            print("%-44s %4d  %s%s" % (x["name"], x["line"], x["text"][:90], "  [EQUIVALENT]" if x["key"] in EQUIVALENT else ""))
    kinds = {}
    for x in atoms:
        kinds[x["kind"]] = kinds.get(x["kind"], 0) + 1
    print("atoms=%d derived_mutants=%d equivalent=%d kinds=%s problems=%d blind=%d" % (
        len(atoms), sum(x["key"] not in EQUIVALENT for x in atoms), len(EQUIVALENT), json.dumps(kinds, sort_keys=True), len(problems), len(blind)))
    for p in blind:
        print("BLIND  %s" % p)
    for p in problems:
        print("STALE  %s" % p)
    return 2 if blind else (1 if problems else 0)


if __name__ == "__main__":
    sys.exit(main())
