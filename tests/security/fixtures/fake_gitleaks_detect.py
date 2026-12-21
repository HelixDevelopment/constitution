#!/usr/bin/env python3
"""tests/security/fixtures/fake_gitleaks_detect.py -- emulates `gitleaks detect` for the
gitleaks_run_scan.sh tests (gate-logic tests only, section 11.4.289: never evidence of what the
real gitleaks finds; the real binary is driven by the same test with GLRS_GITLEAKS set).

`detect --source DIR --report-path P [--report-format json] [--no-banner] [--config C]
[--log-opts OPTS] ...` runs `git -C DIR log -p -U0 OPTS` (OPTS split on spaces), or without
--log-opts `git -C DIR log -p -U0 --full-history --all --diff-filter=tuxdb` (the commands the real
gitleaks 8.30.1 runs, read from its argv; git therefore follows refs/replace/* unless
GIT_NO_REPLACE_OBJECTS is set, and applies git attributes unless --text/--no-textconv are given)
and reports every ADDED line that matches ghp_[A-Za-z0-9]{36} as a JSON array
{RuleID, File, StartLine, Commit, Secret}. Exit 1 with findings, 0 without. Like the real binary
(measured), when git exits non-zero or writes anything to stderr the scan reads nothing: the report
is [] and the exit is 0 (a false PASS the caller must guard against).
$FAKE_GLD_IGNORE_LOGOPTS=1 drops --log-opts (emulates a scanner that does not pass them to git);
$FAKE_GLD_STRIP="W1 W2 ..." drops only those words from them (for example --text).
$FAKE_GL_CFGLOG=FILE appends one line per call: the --config value (or NONE), the GITLEAKS_CONFIG
environment value (or UNSET), whether GITLEAKS_CONFIG_TOML is set, and SELFCHECK or MAIN.
$FAKE_GLD_MAIN (calls whose source is not the self-check needle repository): exit0 = findings in the
report but exit 0, noreport = exit 0 and no report file, garbage = exit 0 and an unparseable report,
exit1empty = exit 1 and an empty report, object = exit 0 and a JSON object {} as the report (each a scanner whose verdict contradicts its report).
$FAKE_GLD_MSGS (calls with --no-git on a message directory): blind_self = the self-check directory reports
nothing (a scanner that cannot see the message needles), blind_tag / blind_hdr / blind_msgc = the self-check
directory misses only the tag-message / commit-header / commit-message needle, noreport = the real run's
message directory gets exit 0 and no report, exit1empty = the real run's message directory gets exit 1 and an
empty report. A config file that contains the text fake-no-rules makes every call report nothing
(a configuration with no rule that matches the needles). `--no-git` scans the files of --source (no git).
`version` prints a fake version line. If $FAKE_GL_ENVLOG is set, the value of
GIT_NO_REPLACE_OBJECTS seen by this process (or the word UNSET) is appended to that file.
"""
import json
import os
import re
import subprocess
import sys

a = sys.argv[1:]
if a and a[0] == "version":
    print("v0.0.0-fake-detect")
    sys.exit(0)
if not a or a[0] != "detect":
    sys.stderr.write("fake gitleaks detect: only `detect` and `version` are supported\n")
    sys.exit(2)
src, rep, opts, cfg, nogit = ".", None, None, None, False
i = 1
while i < len(a):
    x = a[i]
    if x == "--source" and i + 1 < len(a):
        src = a[i + 1]
        i += 2
        continue
    if x == "--report-path" and i + 1 < len(a):
        rep = a[i + 1]
        i += 2
        continue
    if x == "--log-opts" and i + 1 < len(a):
        opts = a[i + 1]
        i += 2
        continue
    if x.startswith("--log-opts="):
        opts = x[len("--log-opts="):]
        i += 1
        continue
    if x == "--config" and i + 1 < len(a):
        cfg = a[i + 1]
        i += 2
        continue
    if x in ("--no-git", "--no-git=true"):
        nogit = True
        i += 1
        continue
    if x == "--report-format" and i + 1 < len(a):
        i += 2
        continue
    i += 1
log = os.environ.get("FAKE_GL_ENVLOG")
if log:
    with open(log, "a") as f:
        f.write("{}\n".format(os.environ.get("GIT_NO_REPLACE_OBJECTS", "UNSET")))
cfglog = os.environ.get("FAKE_GL_CFGLOG")
if cfglog:
    with open(cfglog, "a") as f:
        f.write("CFG={} ENV={} TOML={} SRC={} GLV={}\n".format(
            cfg or "NONE", os.environ.get("GITLEAKS_CONFIG", "UNSET"),
            "SET" if "GITLEAKS_CONFIG_TOML" in os.environ else "UNSET",
            "SELFCHECK" if "glrs_selfcheck" in src else ("MSGS" if "glrs_msgs" in src else "MAIN"),
            len([k for k in os.environ if k.startswith("GITLEAKS_")])))

pat = re.compile(r"ghp_[A-Za-z0-9]{36}")
norules = False
if cfg:
    try:
        norules = "fake-no-rules" in open(cfg).read()
    except OSError:
        pass
if nogit:
    msgs = os.environ.get("FAKE_GLD_MSGS", "")
    real_run = "glrs_msgs" in src
    if msgs == "noreport" and real_run:
        sys.exit(0)
    if msgs == "exit1empty" and real_run:
        if rep:
            with open(rep, "w") as f:
                json.dump([], f)
        sys.exit(1)
    found = []
    if not (msgs == "blind_self" and "glrs_selfcheck" in src) and not norules:
        for root, dirs, files in os.walk(src):
            dirs[:] = [d for d in dirs if d != ".git"]
            for fn in sorted(files):
                fp = os.path.join(root, fn)
                if msgs == "blind_tag" and "glrs_selfcheck" in src and fn.startswith("tag_"):
                    continue
                with open(fp, errors="replace") as fh:
                    for n, ln in enumerate(fh, 1):
                        if "glrs_selfcheck" in src and msgs == "blind_hdr" and ln.startswith("glrshdr "):
                            continue
                        if "glrs_selfcheck" in src and msgs == "blind_msgc" and fn == "commit_objects.txt" and ln.startswith("T="):
                            continue
                        for m in pat.finditer(ln):
                            found.append({"RuleID": "github-pat", "File": fp, "StartLine": n,
                                          "Commit": "", "Secret": m.group(0)})
    if rep:
        with open(rep, "w") as f:
            json.dump(found, f)
    sys.exit(1 if found else 0)
if opts is None or os.environ.get("FAKE_GLD_IGNORE_LOGOPTS") == "1":
    words = ["--full-history", "--all", "--diff-filter=tuxdb"]
else:
    strip = os.environ.get("FAKE_GLD_STRIP", "").split()
    words = [w for w in opts.split() if w not in strip]
p = subprocess.run(["git", "-C", src, "log", "-p", "-U0"] + words, capture_output=True, text=True, errors="replace", check=False)
if p.returncode != 0 or p.stderr:
    sys.stderr.write("fake gitleaks detect: stderr is not empty\n")
    if rep:
        with open(rep, "w") as f:
            json.dump([], f)
    sys.exit(0)
out, commit, fname, line = [], None, None, 0
for ln in p.stdout.splitlines():
    if ln.startswith("commit "):
        commit = ln.split()[1]
    elif ln.startswith("+++ "):
        fname = ln[6:] if ln.startswith("+++ b/") else ln[4:]
    elif ln.startswith("@@"):
        m = re.search(r"\+(\d+)", ln)
        line = int(m.group(1)) if m else 0
    elif ln.startswith("+") and not ln.startswith("+++"):
        for m in pat.finditer(ln):
            out.append({"RuleID": "github-pat", "File": fname, "StartLine": line,
                        "Commit": commit, "Secret": m.group(0)})
        line += 1
if norules:
    out = []
main_mode = "" if "glrs_selfcheck" in src else os.environ.get("FAKE_GLD_MAIN", "")
if main_mode == "object":
    if rep:
        with open(rep, "w") as f:
            f.write("{}")
    sys.exit(0)
if main_mode == "noreport":
    sys.exit(0)
if main_mode == "garbage":
    if rep:
        with open(rep, "w") as f:
            f.write("not json")
    sys.exit(0)
if main_mode == "exit1empty":
    if rep:
        with open(rep, "w") as f:
            json.dump([], f)
    sys.exit(1)
if rep:
    with open(rep, "w") as f:
        json.dump(out, f)
if main_mode == "exit0":
    sys.exit(0)
sys.exit(1 if out else 0)
