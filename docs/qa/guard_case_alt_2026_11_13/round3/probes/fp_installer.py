"""fp_installer.py - round-3 fixer: reduce the one survey file the round-3 guard newly blocks.

scripts/gates/cm_installer_no_push_no_force_mutation_test.sh is allowed by bd0036bd and by round 2 and blocked
(class V) by the round-3 guard. Its heredoc of mutant lines is the input of a `while read` loop whose body calls
functions; one of them runs `bash "$gate" ...` inside `$( )`. This script sends reduced variants (as Write
payloads of a .sh file, like the survey) to each guard and prints exit status and class, so the consumer the
round-3 rule credits with the heredoc can be named.
Usage: python3 -I fp_installer.py [--twins=BOX_DIR] GUARD_NAME=GUARD_PATH [...]
       --twins runs harmless twins (heredoc line `echo HEREDOC_RAN`) in bash and dash in BOX_DIR
Safety: every text is built here and sent as JSON on stdin; nothing is executed by a shell.
"""
import json
import os
import re
import subprocess
import sys

RM = "r" + "m"
DATA = RM + ' -rf "$O_ROOT/$HI_SUB"\n'


def v(name, text):
    return name, text


def variants():
    hd = "done <<'M'\n" + DATA + "M\n"
    head = 'gate="$here/g.sh"\n'
    out = []
    out.append(v("full: loop + run() with bash \"$gate\" in $( )",
                 head + 'run() { local out; out="$(bash "$gate" --file x 2>&1)"; }\n'
                 "while IFS= read -r line; do\n  run \"$line\"\n" + hd))
    out.append(v("no function: bash \"$gate\" in $( ) in the body",
                 head + "while IFS= read -r line; do\n  out=\"$(bash \"$gate\" --file x)\"\n" + hd))
    out.append(v("no $( ): bash \"$gate\" in the body",
                 head + "while IFS= read -r line; do\n  bash \"$gate\" --file x\n" + hd))
    out.append(v("literal script path: bash /x/g.sh in the body",
                 "while IFS= read -r line; do\n  bash /x/g.sh --file x\n" + hd))
    out.append(v("control: body without bash",
                 "while IFS= read -r line; do\n  printf '%s\\n' \"$line\"\n" + hd))
    out.append(v("positive control: bash -s in the body reads the heredoc",
                 "while IFS= read -r line; do\n  bash -s\n" + hd))
    out.append(v("positive control: plain bash in the body",
                 "while IFS= read -r line; do\n  bash\n" + hd))
    out.append(v("unknown first word: bash \"$x\" (x never assigned)",
                 "while IFS= read -r line; do\n  bash \"$x\"\n" + hd))
    return out


def twins(box):
    """Harmless twins in a real shell: does the loop's heredoc run when the body calls `bash FILE`?
    The heredoc is `first` then `echo HEREDOC_RAN`; g.sh is `:`. Positive control: `bash -s` in the body."""
    os.makedirs(box, exist_ok=True)
    with open(os.path.join(box, "g.sh"), "w", encoding="utf-8") as fh:
        fh.write(":\n")
    # two lines: `read` takes the first, so the second is still on the input when the body runs
    hd = "done <<'M'\nfirst\necho HEREDOC_RAN\nM\n"
    rows = [("bash ./g.sh in $( ) in the body", 'while IFS= read -r line; do out="$(bash ./g.sh --file x)"; ' + hd, False),
            ("bash ./g.sh in the body", "while IFS= read -r line; do bash ./g.sh --file x; " + hd, False),
            ("control: bash -s in the body", "while IFS= read -r line; do bash -s; " + hd, True)]
    bad = 0
    for name, text, want in rows:
        for sh in ("bash", "dash"):
            p = subprocess.run([sh, "-c", text], cwd=box, capture_output=True, text=True, timeout=20,
                               stdin=subprocess.DEVNULL)
            ran = "HEREDOC_RAN" in p.stdout
            bad += ran != want
            print("twin %s %s: heredoc ran=%s (want %s) rc=%d" % (sh, name, ran, want, p.returncode))
    print("twins: %s (%d mismatches)" % ("PASS" if not bad else "FAIL", bad))
    return bad


def main():
    args = sys.argv[1:]
    box = None
    if args and args[0].startswith("--twins="):
        box = args.pop(0).split("=", 1)[1]
    guards = [a.split("=", 1) for a in args]
    if not guards:
        print(__doc__)
        return 2
    print("variant\t" + "\t".join(g for g, _ in guards))
    for name, text in variants():
        cells = []
        for _, path in guards:
            payload = json.dumps({"tool_name": "Write", "tool_input": {"file_path": "/nonexistent/x.sh",
                                                                       "content": text}})
            p = subprocess.run([sys.executable, "-I", path], input=payload, capture_output=True, text=True,
                               timeout=120)
            m = re.search(r"class ([A-Z])", p.stderr)
            cells.append("%d/%s" % (p.returncode, m.group(1) if m else "-"))
        print(name + "\t" + "\t".join(cells))
    if box:
        return 1 if twins(box) else 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
