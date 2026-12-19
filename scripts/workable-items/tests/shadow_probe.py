#!/usr/bin/env python3
"""One shadow probe for the census battery (slice 4a): runs today's scan of a git directory's state (git_state_tips) and the
table-driven one (git_state_tips_table) on the repository and appends one JSON line (tips or BLIND text of each) to a file.
Usage: shadow_probe.py <id_allocator.py> <repository> <out.jsonl> <step>. Throwaway repositories only; the tool is only read, never reserved."""
from __future__ import annotations

import importlib.util
import json
import sys

tool, repo, out, step = sys.argv[1:5]
spec = importlib.util.spec_from_file_location("idalloc_probe", tool)
m = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = m
spec.loader.exec_module(m)
m._stable_sleep = lambda s: None   # the repository is quiet: no waiting between the two walks
top = m.one_path(m.git(repo, "rev-parse", "--show-toplevel"), "top")
common = m._git_path(top, "--git-common-dir", "common directory")
gitdir = m._git_path(top, "--git-dir", "git directory")
rec = {"step": step}
for key, fn in (("old", m.git_state_tips), ("new", m.git_state_tips_table)):
    try:
        rec[key] = {"tips": sorted(fn(top, common, gitdir, m.Scan(prefix="CON")))}
    except m.Blind as e:
        rec[key] = {"blind": str(e)}
with open(out, "a", encoding="utf-8") as fh:
    fh.write(json.dumps(rec, sort_keys=True) + "\n")
