#!/usr/bin/env python3
"""Reviewer-authored mutants and fault injection for vehicle/guard-case-alt (independent review 2026-11-13).

Usage: python3 -I rev_mutants.py FIX_GUARD TEST_FILE WORKDIR OUT_TXT
Each mutant is a one-place textual change to the fixed guard, written to WORKDIR; the author's
test_guard_case_alternation.py is run against it (GUARD=...). KILLED = the test exits non-zero.
Fault injections raise inside the new code and must make the guard BLOCK (class X, fail closed).
Payloads are built in Python and sent as JSON on stdin; nothing is executed by a shell.
"""
import json
import os
import subprocess
import sys

FIX, TEST, WORK, OUT = sys.argv[1:5]
src = open(FIX, encoding="utf-8").read()
ENV = {"PATH": "/usr/bin:/bin", "HOME": "/ho" + "me/casealt-user"}

MUTANTS = [
    ("RM01", "earlier-bar chain also accepts a real pipe as the previous separator",
     "    if prev_sep == CASE_ALT_SEP:\n        return True",
     "    if prev_sep in (CASE_ALT_SEP, \"|\"):\n        return True"),
    ("RM02", "case-alt also applied to a `|&` run",
     'if run_sep == "|" and _case_alternation(', 'if run_sep in ("|", "|&") and _case_alternation('),
    ("RM03", "next-character check also accepts a newline after the bar",
     '_CASE_NEXT_RE = re.compile(r"[ \\t]*[" + _CASE_PAT_CHARS + r"]")',
     '_CASE_NEXT_RE = re.compile(r"[ \\t\\n]*[" + _CASE_PAT_CHARS + r"]")'),
    ("RM04", "header regex no longer requires the word `in`",
     '_CASE_HDR = r"[ \\t]*case[ \\t]+(?:\\"(?:[^\\"\\\\`]|\\\\.)*\\"|\'[^\']*\'|[^\\s\'\\"`\\\\;&|<>()])+[ \\t]+in"',
     '_CASE_HDR = r"[ \\t]*case[ \\t]+(?:\\"(?:[^\\"\\\\`]|\\\\.)*\\"|\'[^\']*\'|[^\\s\'\\"`\\\\;&|<>()])+[ \\t]*\\w*"'),
    ("RM05", "the separator walk-back does not stop at the previous non-empty statement",
     "    while k >= 0 and not segs[k][0].strip():", "    while k >= 0 and (not segs[k][0].strip() or segs[k][1] in _CASE_TERMINATORS):"),
    ("RM06", "terminator set gains the zsh `;|`",
     '_CASE_TERMINATORS = (";;", ";&", ";;&")', '_CASE_TERMINATORS = (";;", ";&", ";;&", ";|")'),
    ("RM07", "CASE_ALT_SEP equals the plain separator `;`",
     'CASE_ALT_SEP = "case-alt"', 'CASE_ALT_SEP = ";"'),
    ("RM08", "pattern-word characters gain `)`",
     '_CASE_PAT_CHARS = r"A-Za-z0-9_.*?\\[\\]+\\-/:=@%,^~!"', '_CASE_PAT_CHARS = r"A-Za-z0-9_.*?\\[\\]+\\-/:=@%,^~!)"'),
    ("RM09", "pattern-word characters gain `{` and `}`",
     '_CASE_PAT_CHARS = r"A-Za-z0-9_.*?\\[\\]+\\-/:=@%,^~!"', '_CASE_PAT_CHARS = r"A-Za-z0-9_.*?\\[\\]+\\-/:=@%,^~!{}"'),
    ("RM10", "word stripped of all white space (spaces inside a word ignored)",
     '    word = cur_text.strip(" \\t")', '    word = "".join(cur_text.split())'),
    ("RM11", "previous-line header matched with .match (prefix) instead of fullmatch",
     "    return k >= 0 and bool(_CASE_HDR_RE.fullmatch(segs[k][0]))", "    return k >= 0 and bool(_CASE_HDR_RE.match(segs[k][0]))"),
    ("RM12", "esac exclusion on the header path compares case-insensitively wrong way (always passes)",
     '        return cur_text.split()[-1] != "esac"', '        return cur_text.split()[-1] != "ESAC"'),
]

lines = []


def runtest(path):
    p = subprocess.run([sys.executable, "-I", TEST], capture_output=True, text=True, env=dict(ENV, GUARD=path), timeout=3600)
    last = (p.stdout.strip().splitlines() or [""])[-1]
    first_fail = next((l for l in p.stdout.splitlines() if l.startswith("FAIL")), "")
    return p.returncode, last, first_fail[:160]


for mid, desc, old, new in MUTANTS:
    if src.count(old) != 1:
        lines.append("%s\tNOT-APPLIED (anchor count %d)\t%s" % (mid, src.count(old), desc))
        print(lines[-1])
        continue
    path = os.path.join(WORK, "mut_%s.py" % mid)
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(src.replace(old, new))
    rc, last, ff = runtest(path)
    lines.append("%s\t%s\t%s\t%s\t%s" % (mid, "KILLED" if rc else "SURVIVED", desc, last, ff))
    print(lines[-1])

# ---- fault injection: an exception in the new code must block (class X), never allow ----
GENUINE = 'case "$m" in a|sh|bash) echo ok ;; esac\n'
NOBAR = 'echo hello\n'
INJ = [
    ("FI1", "raise at the top of _case_alternation",
     '    """True when the `|` ending `cur_text` (the next character is text[j]) separates case patterns."""\n',
     '    """True when the `|` ending `cur_text` (the next character is text[j]) separates case patterns."""\n'
     '    raise RuntimeError("reviewer-injected fault")\n'),
    ("FI2", "raise in segment() right where the separator type is chosen",
     "                run_sep = CASE_ALT_SEP\n",
     "                raise RuntimeError(\"reviewer-injected fault in segment\")\n"),
]
for fid, desc, old, new in INJ:
    assert src.count(old) == 1, fid
    path = os.path.join(WORK, "inj_%s.py" % fid)
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(src.replace(old, new))
    for tool in ("Bash", "Write"):
        for name, text in (("genuine-alternation", GENUINE), ("no-bar", NOBAR)):
            if tool == "Bash":
                pl = {"tool_name": "Bash", "tool_input": {"command": text}}
            else:
                pl = {"tool_name": "Write", "tool_input": {"file_path": "/tmp/rev-fi.sh", "content": text}}
            p = subprocess.run([sys.executable, "-I", path], input=json.dumps(pl), capture_output=True, text=True,
                               env=ENV, timeout=300)
            err = p.stderr.strip().replace("\n", " | ")[:200]
            lines.append("%s\t%s\t%s\t%s\trc=%d\t%s" % (fid, desc, tool, name, p.returncode, err))
            print(lines[-1])
with open(OUT, "w") as fh:
    fh.write("\n".join(lines) + "\n")
