#!/usr/bin/env python3
"""git_option_table.py - generator and drift check for the git option table that
guard-git-identity.sh uses to read the options of commit-class git commands.

Ground truth is git itself: `git <sub> -h` (the option list with argument
markers: `<arg>` / `(a|b)` / `...` = required value, `[=<arg>]` or `[<arg>]` =
optional value written in the same word, `--[no-]x` = both x and no-x accepted)
cross-checked against `git <sub> --git-completion-helper-all` (run in a scratch
repository; `--x=` = the option takes a required value). Options git declares
with PARSE_OPT_LASTARG_DEFAULT (tag --contains, --no-contains, --merged,
--no-merged) take the next word only when there is one; they are marked "l".

Usage:
  git_option_table.py --print            print the table generated from the git on PATH
  git_option_table.py --check GUARD      exit 0 when the table embedded in GUARD equals
                                         the generated one; 1 on a difference; 3 when the
                                         git on PATH is not the version the table records
                                         (the check cannot decide, nothing is compared)
  git_option_table.py --write GUARD      replace the embedded table in GUARD
Exit codes: 0 ok, 1 difference, 2 git or the guard could not be read, 3 other git
version, 64 usage. The table sits between the lines "# BEGIN GIT OPTION TABLE" and
"# END GIT OPTION TABLE" of the guard. Classification: universal.
"""
import os
import re
import subprocess
import sys
import tempfile

SUBS = ("commit", "merge", "cherry-pick", "revert", "rebase", "am", "pull", "tag")
LASTARG_DEFAULT = {"tag": {"contains", "no-contains", "merged", "no-merged"}}
BEGIN = "# BEGIN GIT OPTION TABLE"
END = "# END GIT OPTION TABLE"
ENV = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "LC_ALL": "C", "LANG": "C",
       "HOME": "/nonexistent", "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null",
       "GIT_TERMINAL_PROMPT": "0"}
LINE = re.compile(r"^    (?:-(?P<s>[A-Za-z0-9])(?P<sarg>\[<[^>]*>\]| <[^>]*>)?(?:, |\s|$))?"
                  r"(?:--(?P<neg>\[no-\])?(?P<l>[a-z0-9][a-z0-9-]*)"
                  r"(?P<larg>\[=[^\]]*\]|\[<[^>]*>\]| [<(\[][^ ]*| \.\.\.)?)?")


def git(args, cwd=None):
    r = subprocess.run(["git"] + args, cwd=cwd, env=ENV, capture_output=True, text=True, timeout=20,
                       stdin=subprocess.DEVNULL)
    return r.returncode, r.stdout + r.stderr


def argtype(spec):
    """' <x>', ' (a|b)', ' [(a|b):]x', ' ...' = a required value (a separate word allowed);
    '[=<x>]' or '[<x>]' = an optional value in the same word; nothing = no value."""
    if not spec:
        return "n"
    return "r" if spec.startswith(" ") else "o"


def parse_help(sub):
    rc, out = git([sub, "-h"])
    if rc != 129:
        raise RuntimeError("git %s -h exited %s" % (sub, rc))
    longs, shorts = {}, {}
    for line in out.splitlines():
        if not line.startswith("    -"):
            continue
        m = LINE.match(line)
        if not m or not (m.group("s") or m.group("l")):
            raise RuntimeError("git %s -h: unreadable option line %r" % (sub, line))
        s, l = m.group("s"), m.group("l")
        t = argtype(m.group("larg") if l else m.group("sarg"))
        if l:
            if l in LASTARG_DEFAULT.get(sub, ()):
                t = "l"
            longs[l] = t
            if m.group("neg"):
                longs["no-" + l] = "n"
        if s:
            shorts[s] = (argtype(m.group("sarg")) if not l else t, l or "-" + s)
    return longs, shorts


def completion(sub, repo):
    rc, out = git([sub, "--git-completion-helper-all"], cwd=repo)
    if rc != 0:
        raise RuntimeError("git %s --git-completion-helper-all exited %s" % (sub, rc))
    res = {}
    for w in out.split():
        if w.startswith("--") and w != "--":
            name = w[2:]
            res[name.rstrip("=")] = name.endswith("=")
    return res


def generate():
    rc, ver = git(["--version"])
    if rc:
        raise RuntimeError("git --version failed")
    table = {}
    with tempfile.TemporaryDirectory(prefix="gig_opt.") as d:
        git(["init", "-q", d])
        for sub in SUBS:
            longs, shorts = parse_help(sub)
            comp = completion(sub, d)
            for name, req in comp.items():
                if name not in longs:
                    # hidden option (not in -h): its value form comes from the completion helper
                    longs[name] = "r" if req else "n"
                elif req and longs[name] not in ("r", "l"):
                    raise RuntimeError("git %s --%s: -h says no required value, completion says '='" % (sub, name))
                elif not req and longs[name] == "r" and not name.startswith("no-"):
                    # git lists some value options without '=' (callbacks); -h is the authority there
                    pass
            table[sub] = {"long": dict(sorted(longs.items())), "short": dict(sorted(shorts.items()))}
    return ver.strip(), table


def render(ver, table):
    lines = [BEGIN, "# generated by scripts/hooks/git_option_table.py --write from: %s" % ver,
             "# n = no value, r = a required value (the next word when not written --x=v / -xv),",
             "# o = an optional value written in the same word only, l = the next word when there is one",
             "GIT_OPT_VERSION = %r" % ver, "GIT_OPTS = {"]
    for sub in SUBS:
        lines.append("    %r: {" % sub)
        lines.append("        \"long\": {%s}," % ", ".join("%r: %r" % kv for kv in table[sub]["long"].items()))
        lines.append("        \"short\": {%s}}," % ", ".join("%r: %r" % (k, v) for k, v in table[sub]["short"].items()))
    lines.append("}")
    lines.append(END)
    return "\n".join(lines)


def embedded(text):
    i, j = text.find(BEGIN), text.find(END)
    if i < 0 or j < i:
        return None
    return text[i:j + len(END)]


def main(argv):
    if len(argv) == 1 and argv[0] == "--print":
        ver, t = generate()
        print(render(ver, t))
        return 0
    if len(argv) != 2 or argv[0] not in ("--check", "--write"):
        sys.stderr.write(__doc__)
        return 64
    try:
        text = open(argv[1], encoding="utf-8").read()
        ver, t = generate()
    except (OSError, RuntimeError, subprocess.SubprocessError) as exc:
        sys.stderr.write("git_option_table: %s\n" % exc)
        return 2
    cur = embedded(text)
    new = render(ver, t)
    if argv[0] == "--write":
        if cur is None:
            sys.stderr.write("git_option_table: no table markers in %s\n" % argv[1])
            return 2
        open(argv[1], "w", encoding="utf-8").write(text.replace(cur, new))
        print("written: %s" % ver)
        return 0
    if cur is None:
        sys.stderr.write("git_option_table: no table markers in %s\n" % argv[1])
        return 1
    m = re.search(r"^GIT_OPT_VERSION = '([^']*)'", cur, re.M)
    if not m or m.group(1) != ver:
        print("git_option_table: the table records %r, the git on PATH is %r: not compared"
              % (m.group(1) if m else None, ver))
        return 3
    if cur != new:
        import difflib
        sys.stdout.writelines(difflib.unified_diff(cur.splitlines(True), new.splitlines(True), "embedded", "generated"))
        return 1
    print("git option table matches %s" % ver)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
