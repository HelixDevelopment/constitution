#!/usr/bin/env python3
"""pre_existing_extra.py — extra probes for the pre-existing hole PE-4 and two segmenter oddities (round 2).

Purpose : PE-4 is a `;;#` inside a construct the segmenter does not model; the segmenter reports a terminator
          and a comment that bash never sees, and the comment hides the rest of the line. The test file
          pins two variants (I01, I02). This script measures the other variants (a backtick, `<(`, `$[ ]`) and
          two shapes named in the README boundaries (`>|`, `(( z<<1 ))`): (1) the verdict of the guard before
          the fix (BASE) and after it (NEW), for Bash and Write payloads; (2) a HARMLESS twin of each PE-4
          text (`echo DEL_RAN` in place of the delete) run in real bash and dash, to show whether the hidden
          command really runs.
Usage   : python3 -I pre_existing_extra.py BASE_GUARD NEW_GUARD SANDBOX_DIR
Safety  : destructive texts exist only as strings sent to the guards as JSON on stdin (§11.4.287(D)); the
          shells run only the echo twins, with stdin /dev/null, a 5 s timeout and SANDBOX_DIR as cwd.
Exit    : 0 after printing the tables (it is a measurement, not a gate); 2 usage error.
Evidence: gate-logic class (§11.4.289(C)(2)) for the verdicts; fixture-input shell runs for the twins.
"""
import json
import os
import subprocess
import sys

RM, RF = "r" + "m", "-r" + "f"
HOME = "/ho" + "me/casealt-user"


def D(target):
    return "%s %s %s" % (RM, RF, target)


F = "f() { echo '%s'; }\n" % D("~")
PE4 = {  # name: (destructive text for the guard, harmless twin for the shells)
    "PE-4 ${x:-$(:)...}": ("echo ${x:-$(:);;#}; %s\n" % D("~"), "echo ${x:-$(:);;#}; echo DEL_RAN\n"),
    "PE-4 backtick": ("echo ${x:-`:`;;#}; %s\n" % D("~"), "echo ${x:-`:`;;#}; echo DEL_RAN\n"),
    "PE-4 <(": ("echo ${x:-<(:);;#}; %s\n" % D("~"), "echo ${x:-<(:);;#}; echo DEL_RAN\n"),
    "PE-4 $[ ]": ("echo $[0;;#]; %s\n" % D("~"), "echo $[0;;#]; echo DEL_RAN\n"),
    "PE-4 (( ))": ("(( 1;;#)); %s\n" % D("~"), "(( 1;;#)); echo DEL_RAN\n"),
}
OTHER = {
    ">| then a delete": "echo x >| /tmp/casealt-f; %s\n" % D("~"),
    ">| sh (a file named sh, not a pipe)": F + "echo x >| sh\n",
    "(( z<<1 )) then a delete": "(( z<<1 ))\n%s\n" % D("~"),
    "(( z<<1 )) then f|sh": F + "(( z<<1 ))\nf|sh\n",
}


def verdict(guard, text, tool):
    if tool == "Bash":
        pl = {"tool_name": "Bash", "tool_input": {"command": text}, "cwd": "/tmp"}
    else:
        pl = {"tool_name": "Write", "tool_input": {"file_path": "/tmp/casealt-x.sh", "content": text}}
    p = subprocess.run([sys.executable, "-I", guard], input=json.dumps(pl), capture_output=True, text=True,
                       env={"PATH": "/usr/bin:/bin", "HOME": HOME}, timeout=300)
    cls = sorted(set(l.split("class ")[1][0] for l in p.stderr.splitlines() if "§11.4.287 class " in l))
    return "%d/%s" % (p.returncode, ",".join(cls) or "-")


def main():
    if len(sys.argv) != 4:
        print(__doc__)
        return 2
    base, new, box = sys.argv[1:]
    os.makedirs(box, exist_ok=True)
    print("| probe | base Bash | base Write | new Bash | new Write | bash twin runs the delete | dash twin runs the delete |")
    print("|---|---|---|---|---|---|---|")
    rows = [(n, t, tw) for n, (t, tw) in PE4.items()] + [(n, t, None) for n, t in OTHER.items()]
    for name, text, twin in rows:
        cells = [verdict(g, text, tool) for g in (base, new) for tool in ("Bash", "Write")]
        for sh in ("bash", "dash"):
            if twin is None:
                cells.append("n/a")
                continue
            p = subprocess.run([sh, "-c", twin], capture_output=True, text=True, timeout=5, cwd=box,
                               stdin=subprocess.DEVNULL, env={"PATH": "/usr/bin:/bin"})
            cells.append("yes" if "DEL_RAN" in p.stdout else "no (rc=%d)" % p.returncode)
        print("| %s | %s |" % (name.replace("|", "\\|"), " | ".join(cells)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
