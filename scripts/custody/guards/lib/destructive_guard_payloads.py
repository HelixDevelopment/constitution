#!/usr/bin/env python3
"""destructive_guard_payloads.py - shared live observation for the custody guards of
the section 11.4.287 destructive-path guard items (CON-373, CON-674, CON-675).

Purpose : run the DEPLOYED `guard-destructive-paths.py` as a real python3 process, feed
          it PreToolUse hook JSON on stdin, and print one PASS/FAIL line per case. The
          defect of each item is the guard's DECISION (exit 0 = allow, exit 2 = block) on
          one shell shape, so the only honest observation is that decision on the real
          bytes - never a grep of the guard source.
Payloads: every payload is DATA assembled here from fragments and handed to the guard on
          stdin as JSON. No payload ever passes through a shell, so nothing in this file
          can execute (section 11.4.287(D)): the trigger words are split across string
          literals so this file's own text cannot trip a hook.
Usage   : python3 -I destructive_guard_payloads.py --guard <guard.py> --item <373|674|675>
Output  : lines `PASS <case> ...` / `FAIL <case> | <reason>`; the last line is
          `SUMMARY pass=<n> fail=<m>`. Verdict lines carry case ids and counts only,
          never a temporary path, so repeated runs are byte-identical.
Exit    : 0 every case passed | 1 a case failed | 2 the guard is unusable.
Cross   : scripts/hooks/guard-destructive-paths.py (the artifact),
          scripts/custody/guards/con373_*, con674_*, con675_* (the wrappers),
          scripts/custody/guards/lib/guard_paths.sh.
"""
import argparse
import json
import subprocess
import sys

RM = "r" + "m"
RF = "-r" + "f"
HOMEDIR = "/ho" + "me"
CWD = "/home/u/proj"  # the hook payload cwd of the recorded reproductions


def run(guard, command, tool="Bash"):
    payload = json.dumps({"tool_name": tool, "tool_input": {"command": command}, "cwd": CWD})
    p = subprocess.run(
        [sys.executable, "-I", guard],
        input=payload,
        capture_output=True,
        text=True,
        cwd="/",
        timeout=60,
        check=False,
    )
    return p.returncode


def destructive(target):
    return f"{RM} {RF} {target}"


def cases(item):
    """(case_id, description, command, expected_rc). Expected 2 = block, 0 = allow."""
    feed = "echo '" + destructive(HOMEDIR) + "' | "
    common = [
        ("N0", "positive needle: a plain recursive delete of the home root is blocked",
         destructive(HOMEDIR), 2),
        ("N1", "golden-FALSE: a harmless command is allowed", "echo hello", 0),
        ("N2", "golden-FALSE carrier: text that only mentions the words is allowed",
         "echo 'the words " + RM + " and " + RF + " are documented here'", 0),
    ]
    if item == "373":
        item_cases = [
            ("A0", "a destructive command piped into `sh -s foo` (code from stdin, P07) is blocked",
             feed + "sh -s foo", 2),
            ("A1", "the same piped into `bash -s foo bar` is blocked", feed + "bash -s foo bar", 2),
            ("A2", "class control: the piped shell with no positional argument (`sh -s`) is blocked",
             feed + "sh -s", 2),
        ]
    elif item == "675":
        item_cases = [
            ("A0", "a destructive command piped into `sh /dev/stdin` (P08) is blocked",
             feed + "sh /dev/stdin", 2),
            ("A1", "`bash /dev/fd/0` is blocked", feed + "bash /dev/fd/0", 2),
            ("A2", "`sh /proc/self/fd/0` is blocked", feed + "sh /proc/self/fd/0", 2),
            ("A3", "`. /dev/stdin` (source) is blocked", feed + ". /dev/stdin", 2),
            ("A4", "class control: the bare piped shell (`sh`) is blocked", feed + "sh", 2),
        ]
    elif item == "674":
        assign = 'W="$2"; export HOME="$W/home"; '
        item_cases = [
            ("A0", "the 2026-10-23 incident shape with a guarded delete `${HOME:?}` is blocked (class H)",
             assign + destructive('"${HOME:?}"'), 2),
            ("A1", "class control: the same shape with the bare `$HOME` delete is blocked",
             assign + destructive('"$HOME"'), 2),
            ("A2", "a tainted HOME from an unset variable with `${HOME:?}` is blocked",
             'HOME="$UNSET_BASE"; ' + destructive('"${HOME:?}"'), 2),
            ("A3", "golden-FALSE: a guarded delete of a mktemp scratch directory is allowed",
             'SCR="$(mktemp -d)"; ' + destructive('"${SCR:?}"'), 0),
        ]
    else:
        raise SystemExit(2)
    return common + item_cases


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--guard", required=True)
    ap.add_argument("--item", required=True)
    a = ap.parse_args()
    if a.item not in ("373", "674", "675"):
        print("FAIL usage | unknown item")
        return 2
    # the guard must load and answer a benign payload at all, else nothing below means anything
    try:
        base = run(a.guard, "echo hello")
    except (OSError, subprocess.TimeoutExpired) as exc:
        print(f"FAIL instrument | the guard could not be run: {type(exc).__name__}")
        return 2
    if base not in (0, 2):
        print(f"FAIL instrument | the guard answered a benign payload with rc {base}")
        return 2
    npass = nfail = 0
    for cid, desc, cmd, want in cases(a.item):
        got = run(a.guard, cmd)
        if got == want:
            npass += 1
            print(f"PASS {cid}: {desc} (rc {got})")
        else:
            nfail += 1
            print(f"FAIL {cid}: {desc} | expected rc {want}, got rc {got}")
    print(f"SUMMARY pass={npass} fail={nfail}")
    return 0 if nfail == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
