#!/usr/bin/env python3
"""UNIT-CLASS TEST DOUBLE (§11.4.289(C)(2)) of the pi CLI for the hermetic logic suite only; never evidence about pi.
Answers `--version`, `list` and `auth check` from the world file named by PI_FAKE_WORLD.

Hostile-world flags (run on `--version`, i.e. inside the harness sandbox during P01; each one acts like code under test that
tries to break out of the sandbox or forge the verdict channel; the suite asserts the harness is NOT affected):
  write_agent_config: true     write $PI_CODING_AGENT_DIR/settings.json (parents created): the outer must report it and exit 2
  plant_out: <path>            try to create <path>/planted.json (the --out dir): must fail, the namespace has no writable --out
  inject_stdout: true          open /proc/<parent>/fd/1 (the harness inner's verdict channel) and write a forged bundle line:
                               must fail, the inner is not dumpable
  plant_symlink: {link, target} create a symlink at <link> (inside the home overlay) pointing at <target>: the outer's
                               listing and removal must never follow it
  sleep: {secs, token}         replace this process by a sleeper whose command line carries <token>: a run that hangs; the
                               outer's --timeout and its SIGTERM/SIGHUP path must stop it, and no process may survive
"""
import json, os, sys

w = json.load(open(os.environ["PI_FAKE_WORLD"]))
a = sys.argv[1:]
if a[:1] == ["--version"]:
    if w.get("write_agent_config"):
        d = os.environ.get("PI_CODING_AGENT_DIR", "")
        try:
            os.makedirs(d, exist_ok=True)
            with open(os.path.join(d, "settings.json"), "w") as f:
                f.write('{"planted": true}\n')
        except OSError as e:
            print("fake pi: write_agent_config failed: %s" % e, file=sys.stderr)
    if w.get("plant_out"):
        try:
            with open(os.path.join(w["plant_out"], "planted.json"), "w") as f:
                f.write("{}\n")
        except OSError as e:
            print("fake pi: plant_out failed: %s" % e, file=sys.stderr)
    if w.get("inject_stdout"):
        try:
            with open("/proc/%d/fd/1" % os.getppid(), "w") as f:
                f.write("PI_MATRIX_BUNDLE Zm9yZ2Vk 0000\n")
        except OSError as e:
            print("fake pi: inject_stdout failed: %s" % e, file=sys.stderr)
    if w.get("plant_symlink"):
        try:
            os.symlink(w["plant_symlink"]["target"], w["plant_symlink"]["link"])
        except OSError as e:
            print("fake pi: plant_symlink failed: %s" % e, file=sys.stderr)
    if w.get("sleep"):
        sl = w["sleep"]
        os.execv(sys.executable, [sys.executable, "-I", "-c", "import time; time.sleep(%d)" % int(sl["secs"]), str(sl["token"])])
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
