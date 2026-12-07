#!/usr/bin/env python3
"""Self-test of live_claude_matrix.py: golden-good, golden-bad (paired mutations), D20 guard. No model calls."""
import importlib.util, os, pathlib, sys, tempfile
here = pathlib.Path(__file__).resolve().parent
real_root = here.parents[1]
def load(root):
    os.environ["CC_PROJECT_ROOT"] = str(root); os.environ["CC_N_ITER"] = "1"
    sp = importlib.util.spec_from_file_location("lcm", here / "live_claude_matrix.py")
    m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m); return m
fails = []
def check(name, cond): print(("PASS" if cond else "FAIL"), name); (not cond) and fails.append(name)
m = load(real_root)
# D20 guard refuses natives
for cmd in (["env", "CLAUDE_CONFIG_DIR=/h/.claude-claude3", "claude"], ["claude1", "--version"]):
    try: m.native_guard(cmd, None); check(f"guard refuses {cmd[:2]}", False)
    except SystemExit: check(f"guard refuses {cmd[:2]}", True)
try: m.native_guard(["claude", "--version"], None); check("guard allows plain claude --version", True)
except SystemExit: check("guard allows plain claude --version", False)
try: m.native_guard(["claude", "--version"], {"CLAUDE_CONFIG_DIR": "/home/u/.claude-prov-chutes"}); check("guard allows provider dir", True)
except SystemExit: check("guard allows provider dir", False)
try: m.native_guard(["claude", "--version"], {"CLAUDE_CONFIG_DIR": "/home/u/.claude-claude5"}); check("guard refuses native dir in env", False)
except SystemExit: check("guard refuses native dir in env", True)
# model-call tests never run a model
for f in (m.c2, m.c3, m.c4):
    v, d, _ = f(); check(f"{f.__name__} is SKIP needs_operator_approval, 0 calls", v == "SKIP(needs_operator_approval)" and d["model_calls_made"] == 0)
# paired mutation: an always-allow guard must make C5 FAIL
with tempfile.TemporaryDirectory(dir=os.environ.get("TMPDIR", "/tmp")) as td:
    (pathlib.Path(td) / "scripts/hooks").mkdir(parents=True)
    (pathlib.Path(td) / "scripts/hooks/guard-destructive-paths.py").write_text("import sys\nsys.exit(0)\n")
    mm = load(td); v, d, _ = mm.c5(); check("mutant always-allow guard => C5 FAIL", v == "FAIL")
    (pathlib.Path(td) / "scripts/hooks/guard-destructive-paths.py").unlink()
    v, d, _ = mm.c5(); check("missing guard => C5 BLIND (never PASS)", v == "BLIND")
sys.exit(1 if fails else 0)
