#!/usr/bin/env python3
"""Census of the lifecycle and proof-of-death branch atoms of tests/agents/pi/pi_live_matrix.py, and the mutants derived from it.

The class (round-3 review of the Pi live matrix): a branch of the process lifecycle or of the sandbox self-proof that no passing
case falsifies. This tool ENUMERATES every branch atom of that class from the harness's syntax tree, and DERIVES one mutant per
atom mechanically, so no member of the class can be left out by choice:

  test       the test of an if / elif / while / conditional expression  -> forced False (the branch never runs)
  operand    one operand of an and/or inside such a test                  -> forced True for and, False for or (the check is dropped)
  compif     the condition of a comprehension                             -> forced True (nothing is filtered out)
  check      a value of a dict literal of checks (pin_child's checks)    -> forced True (the check always passes)
  except     an except handler                                            -> its body re-raises (the error is no longer handled)
  bound      the timeout of pidfd_exited(...) or of .wait/.communicate(timeout=...) -> 0 (no wait)
  effect     a lifecycle effect statement: a call of a name in EFFECTS, or an assignment to _SIG[...] or L[...]
                                                                          -> pass (the effect never happens)

Scope: the functions in SCOPE and, of outer(), the statements from the one that saves the signal handlers to the one that
reads the received signal (the run's lifecycle region). An atom is either falsified by its derived mutant (the mutation driver
tests/agents/pi/test_pi_live_matrix_mutations.py runs every derived mutant through the whole suite: group K) or registered in
EQUIVALENT with the reason no case can tell it apart. UNIT-CLASS: reads the harness's source only.

Control needles (§11.4.273): a known atom must be found (positive); a scope name that does not exist in the harness, an
EQUIVALENT entry that names no derived mutant, or a derived mutant whose anchor is not unique or whose text does not change the
code make the census BLIND or STALE rather than clean.
usage: pi_lifecycle_census.py [--harness PATH] [--list] [--json] [--scope-extra NAME ...]
Exit: 0 every atom has an applicable derived mutant or a registered EQUIVALENT | 1 an EQUIVALENT entry is stale or an anchor is
not unique | 2 BLIND (a scope function is missing, the positive needle was not found, or the harness does not parse).
"""
import argparse, ast, json, pathlib, sys

HERE = pathlib.Path(__file__).resolve().parent
SCOPE = ("ns_ids", "set_parent_death_signal", "parent_death_signal", "sandbox_proof", "rm_sandbox", "wait_bounds", "temp_root_fstype",
         "_on_signal", "pidfd_exited", "parse_info", "read_bwrap_info", "_proc_status", "_descends_from", "pin_child", "_send_kill",
         "_killed", "_kill_started", "_kill_now", "new_life", "start_sandbox", "stop_sandbox")
EFFECTS = {"signal", "_kill_now", "_kill_started", "_killed", "rm_sandbox", "set_parent_death_signal", "wait", "close",
           "pidfd_send_signal", "send_signal", "update", "append", "unregister", "register", "set_blocking", "not_dumpable"}
OUTER_FROM, OUTER_TO = "old_handlers = ", 'got = _SIG["got"]'
POSITIVE = ("pin_child", "test", "if fails:")  # a known atom: the census must see it
# Derived mutants no hermetic case can tell apart from the harness, each with the reason (name -> reason). Every entry must name
# a derived mutant that exists (a stale entry is reported, exit 1).
EQUIVALENT = {
    # po.unregister(info_r) runs only right after info_open became False, and info_open False ends the while loop before the
    # next poll; the poll object is then dropped. Without the unregister no further poll happens, so no case can observe it.
    "K_read_bwrap_info_effect_3": "info_open=False ends the loop before any further poll; the unregister has no observable effect",
    # pin_child's `isinstance(child, bool) or not isinstance(child, int) or child <= 1`: a bool is True (== 1) or False (== 0),
    # so `child <= 1` refuses it with the same message; the bool test is kept for intent (a bool is not a pid), not behaviour.
    "K_pin_child_operand_1": "a bool is 0 or 1, so `child <= 1` refuses it with the identical result and message",
    # stop_sandbox: `if proc.stdout and not proc.stdout.closed: proc.stdout.close()`; closing an already-closed file object is a
    # no-op, so dropping the `closed` test changes nothing observable (kept to state the intent).
    "K_stop_sandbox_operand_5": "file.close() on a closed file object is a no-op",
    # outer's finally `_SIG["kill"] = None`: the kill hook is armed only by start_sandbox, which runs inside the inner try whose
    # finally calls stop_sandbox, and stop_sandbox clears the hook as its first statement; so it is already None here (a second,
    # defensive clear).
    "K_outer_effect_7": "stop_sandbox, always run after start_sandbox, clears the hook first; the outer clear is a second one",
    # outer's `if base is not None and L["dead"]`: L['dead'] is set True only by stop_sandbox, which runs only after mkdtemp set
    # base; with base None, L['dead'] is still the new_life False, so the base test never decides the branch.
    "K_outer_operand_3": "L['dead'] is True only after stop_sandbox, which runs only once base is set",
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

    def add(self, fn, kind, node, new, text=None):
        a, z = self.seg(node)
        old, rep = self.mutant(a, z, new)
        self.atoms.append({"func": fn, "kind": kind, "line": node.lineno, "text": text or self.b[a:z].decode(), "old": old, "new": rep})

    def add_except(self, fn, h):
        first = h.body[0]
        a = self.pos(first.lineno, 0)
        z = self.pos(first.lineno, first.col_offset)
        indent = self.b[a:z].decode()
        old, rep = self.mutant(z, z, "raise\n" + indent)
        hdr = self.b[self.pos(h.lineno, h.col_offset):self.b.find(b"\n", self.pos(h.lineno, h.col_offset))].decode().strip()
        self.atoms.append({"func": fn, "kind": "except", "line": h.lineno, "text": hdr, "old": old, "new": rep})

    def effect(self, fn, n):
        if isinstance(n, ast.Expr) and isinstance(n.value, ast.Call):
            f = n.value.func
            nm = f.attr if isinstance(f, ast.Attribute) else (f.id if isinstance(f, ast.Name) else None)
            if nm in EFFECTS:
                self.add(fn, "effect", n, "pass")
        elif isinstance(n, ast.Assign) and any(isinstance(t, ast.Subscript) and isinstance(t.value, ast.Name) and t.value.id in ("_SIG", "L")
                                               for t in n.targets):
            self.add(fn, "effect", n, "pass")

    def visit(self, fn, nodes):
        for top in nodes:
            for n in ast.walk(top):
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
                    if isinstance(f, ast.Attribute) and f.attr in ("wait", "communicate"):
                        for kw in n.keywords:
                            if kw.arg == "timeout":
                                self.add(fn, "bound", kw.value, "0")

    def run(self, scope):
        funcs = {n.name: n for n in self.tree.body if isinstance(n, ast.FunctionDef)}
        self.missing = [f for f in scope if f not in funcs]
        for f in scope:
            if f in funcs:
                self.visit(f, funcs[f].body)
        o = funcs.get("outer")
        if o is None:
            self.missing.append("outer")
            return
        body, on = [], False
        for st in ast.walk(o):
            pass
        stmts = o.body
        for st in stmts:
            seg = ast.get_source_segment(self.src, st)
            if seg.lstrip().startswith(OUTER_FROM):
                on = True
            if on:
                body.append(st)
            if seg.lstrip().startswith(OUTER_TO):
                break
        if not body or not ast.get_source_segment(self.src, body[-1]).lstrip().startswith(OUTER_TO):
            self.missing.append("outer lifecycle region")
        self.visit("outer", body)


def name_atoms(atoms):
    """Stable names: K_<func>_<kind>_<k>, k counting atoms of that kind in that function in source order."""
    seen = {}
    for a in sorted(atoms, key=lambda a: (a["func"], a["line"], a["kind"])):
        k = seen[(a["func"], a["kind"])] = seen.get((a["func"], a["kind"]), 0) + 1
        a["name"] = "K_%s_%s_%d" % (a["func"].strip("_"), a["kind"], k)
    return atoms


def census(src, scope=SCOPE, parse=True):
    """(atoms, problems, blind): atoms carry name/old/new; problems are stale or non-unique entries; blind lists why the census
    cannot be trusted."""
    blind, problems = [], []
    try:
        c = Census(src)
    except SyntaxError as e:
        return [], [], ["the harness does not parse: %s" % e]
    c.run(scope)
    blind += ["scope function not in the harness: %s" % m for m in c.missing]
    atoms = name_atoms(c.atoms)
    if not any(a["func"] == POSITIVE[0] and a["kind"] == POSITIVE[1] and a["text"] == POSITIVE[2][3:-1] for a in atoms):
        blind.append("positive needle not found: %s %s %r" % POSITIVE)
    names = {a["name"] for a in atoms}
    for n in EQUIVALENT:
        if n not in names:
            problems.append("EQUIVALENT names no derived mutant: %s" % n)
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
    return [(a["name"], a["old"], a["new"]) for a in atoms if a["name"] not in EQUIVALENT]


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
            print("%-44s %4d  %s%s" % (x["name"], x["line"], x["text"][:90], "  [EQUIVALENT]" if x["name"] in EQUIVALENT else ""))
    kinds = {}
    for x in atoms:
        kinds[x["kind"]] = kinds.get(x["kind"], 0) + 1
    print("atoms=%d derived_mutants=%d equivalent=%d kinds=%s problems=%d blind=%d" % (
        len(atoms), sum(x["name"] not in EQUIVALENT for x in atoms), len(EQUIVALENT), json.dumps(kinds, sort_keys=True), len(problems), len(blind)))
    for p in blind:
        print("BLIND  %s" % p)
    for p in problems:
        print("STALE  %s" % p)
    return 2 if blind else (1 if problems else 0)


if __name__ == "__main__":
    sys.exit(main())
