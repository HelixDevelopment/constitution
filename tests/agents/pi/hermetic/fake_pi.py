#!/usr/bin/env python3
"""UNIT-CLASS TEST DOUBLE (§11.4.289(C)(2)) of the pi CLI for the hermetic logic suite only; never evidence about pi.
Answers `--version`, `list` and `auth check` from the world file named by PI_FAKE_WORLD."""
import json, os, sys

w = json.load(open(os.environ["PI_FAKE_WORLD"]))
a = sys.argv[1:]
if a[:1] == ["--version"]:
    print(w.get("pi_version", "1.8.0")); sys.exit(0)
if a[:1] == ["list"]:
    print("User packages:")
    for p in w.get("packages", []):
        print("  " + p); print("    /fake/path")
    sys.exit(0)
if a[:2] == ["auth", "check"]:
    st = w.get("auth", {}).get(a[a.index("--provider") + 1], "not_ready")
    print(json.dumps({"status": st})); sys.exit({"ready": 0, "not_ready": 1, "invalid": 2}[st])
print("fake pi: unsupported %s" % a, file=sys.stderr); sys.exit(64)
