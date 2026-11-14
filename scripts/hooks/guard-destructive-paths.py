#!/usr/bin/env python3
"""scripts/hooks/guard-destructive-paths.py

Claude Code PreToolUse guard (mechanical block) for constitution §11.4.287:
a recursive delete / recursive permission change / `find -delete` /
`rsync --delete` / `mv` of a protected directory must NEVER be able to reach `/`,
`/home`, a user's home, or a well-known top-level system / personal directory —
whether the path is written literally or arrives through a variable that can
expand to nothing or to the wrong place.

FORENSIC ANCHOR (2026-10-23): a reviewer subagent wrote a scratch script whose
header was `W="$2"; export HOME="$W/home"; rm -rf "$HOME"` and ran it with no
arguments. `W` was empty, so `HOME` became `/home` and `rm -rf /home` ran as the
operator until a timeout killed it.

CONTRACT (PreToolUse hook): JSON on stdin; exit 0 = allow; exit 2 = BLOCK with
the reason on stderr. Tools inspected: Bash (the command, plus the bodies of
`bash -c`, `eval`, `trap`, `$(...)`, backticks, strings piped or here-stringed
into a shell, functions at their call sites, and heredocs written to a script or
fed to a shell), Write / Edit / MultiEdit (shell scripts, Makefiles, justfiles,
CI yaml). Any other exit status of the hook process is treated by Claude Code as
ALLOW, so this guard never lets an exception escape: an internal failure in the
analysis of a text is class X (blocked, with a fallback scan for the reason),
an internal failure anywhere else in run() blocks with exit 2, and a command or
content that is not a string is class X. The one deliberate exception is a
payload that is not JSON at all: Claude Code always sends JSON, so that input is
not a reachable tool call, and blocking on it would block all work
(§11.4.201(1)); it is allowed (with a warning on stderr) only when its raw text
shows no destructive command, and blocked with exit 2 when `raw_scan` sees one
(tested).

WORKING DIRECTORY (fix round 4, structural). The guard threads the effective cwd
through the analysis as state with three values: KNOWN (a literal path), None
(the hook payload gave none) and LOST (a marker: something moved the shell to a
place the text cannot resolve). A cwd-changing construct sets it: `cd`/`pushd`/
`popd`, `CDPATH` lookups, `env -C`/`--chdir`, `sudo -D`/`--chdir`/`-i`/`-R`,
`run0 -D`/`--chdir`, `systemd-run --working-directory`, `unshare -w`, `su -`,
`pkexec`, `nsenter`, `chroot`. Wrappers not in that table are assumed to keep
the cwd. While the cwd is LOST, a RELATIVE destructive target blocks (class V,
overridable with a reasoned marker) when it walks `..`, is a whole-directory
token (`*`, `.*`, `.`) of a recursive delete, or its components equal the tail
of a protected path (`home`, `Projects`, `usr`, ...). Names like `build` or
`dist/out` stay allowed. Remedy: cd to a literal path, guard the cd with
`${VAR:?}`, or use an absolute path.
HONEST LIMITS of the cwd model: a destructive string run on another host
(`ssh`), inside an interpreter (`python -c`), under an unlisted wrapper that
changes directory (strace, ltrace, gdb, faketime, proot, firejail, bwrap), an
INHERITED CDPATH (not set in the text), a failed `cd` (the shell stays where it
was), `shopt cdable_vars`, and sourced scripts are not modelled; Write/Edit
payloads carry no cwd (None).

CLASSES
  P  PROTECTED TARGET  (NOT overridable): the target, resolved from literals and
     the real $HOME only, is `/`, a system directory, `/home`, a user home, the
     home directory, ANY ancestor of the home directory at any depth (both the
     resolved home and $HOME as written), a protected child of it, or a glob that
     can match one.
  X  UNPARSABLE / TOO DEEP (NOT overridable): the text cannot be parsed reliably
     (unterminated quote, `$(`, backtick or heredoc; shell re-parse depth over
     MAX_DEPTH=5 or total analysis nesting over MAX_FRAMES=40) and it contains a
     destructive command. Fail closed.
  H  HOME REASSIGNED THEN USED (overridable): HOME was assigned from an expansion
     that can be empty or tainted, then a destructive command runs under it.
  V  EMPTY OR TAINTED VARIABLE (overridable): the target derives from an
     unguarded positional parameter, an indirect expansion, or an unknown/empty
     variable that composes a protected path once it is empty; also an
     unresolved command word used with recursive/force flags, `xargs` /
     `parallel` input that cannot be inspected, a RECURSIVE delete of a whole
     target that is a variable the analysed text never assigns (round 7), and an
     inline `python3 -c` / `node -e` / `perl -e` / `ruby -e` that removes a tree
     whose path it computes (a literal protected path there is class P).
  U  UNINSPECTABLE CODE (overridable): code is fed to a shell from a source the
     guard cannot read (a pipe from an unknown producer, an unknown variable).

ESCAPE HATCH: a real single-line shell comment `# guardrails:allow <reason>` at
the TOP level of the command (non-empty reason; text inside quotes, heredoc
bodies, `bash -c`, traps or `$(...)` does not count) downgrades H, V and U to a
warning. Classes P and X have no escape hatch.

HONEST BOUNDARY (§11.4.6): this is a text scan at the tool-call boundary, not a
security boundary. It cannot see a path produced by `eval` of a decoded string,
command-substitution output used as a target, a downloaded script, a binary or a
language runtime deleting through its own API (only inline -c/-e code is read,
never a script FILE an interpreter runs); variable values are tracked in
statement order. A static command classifier cannot be exhaustive. Known limits
(round 7): namerefs, array appends and extglob; scripts written with `echo >` and
run later; environment inherited from the parent (XDG_* and any variable the
text does not set); a Unicode slash look-alike; `/HOME` on a case-sensitive
filesystem; IFS tricks; non-recursive rmdir/unlink; the run-time working
directory of a script that Write/Edit only creates (the payload `cwd` is the
start directory for a Bash call); script files run by `source` or an interpreter.
The runtime layer `scripts/lib/safe_rm.sh` is the second layer.

DECISIONS (round 7): `rm -rf /tmp/*` is class P and no marker allows it (use
`/tmp/build-*` or a `mktemp -d` value); `rm -rf ~/.cache/*` is class V (a reasoned
`# guardrails:allow` marker allows it). The former GUARD_R7_UV_OFF survey switch was removed in
review round 1 (finding 11): the anchor has no escape hatch, so the class-V unknown-target rule
has no environment switch; the paired mutation test turns it off by editing a copy of this file.
"""
import bisect
import fnmatch
import functools
import json
import os
import posixpath
import pwd
import re
import shlex
import sys
import time

MAX_DEPTH = 5
MAX_FRAMES = 40  # total nesting of substitutions, function calls and strings

# Work budget (a backstop against adversarial input; every known quadratic path is fixed at its
# cause). The PRIMARY limits are deterministic — characters of text handed to analyse() and function
# expansions — so the verdict does not depend on host speed. A wall clock (DEFAULT_CLOCK_SECS) is only
# a last-resort net. Whichever runs out first, the WHOLE input is re-checked by fallback_scan(): class P
# stays P, an uncertain recursive/forced delete or a hidden command word used with one is class X
# (not overridable), any other uncertain delete is class U, which only a marker on the first line (after
# a shebang) can allow. GUARD_TIME_BUDGET (seconds) overrides the clock for the tests; operators MUST NOT
# set it in the live hook environment.
MAX_FUNC_EXPANSIONS = 3000
MAX_WORK_CHARS = 4_000_000  # cumulative text handed to analyse()
# one entry per distinct statement: _seg_infos reads every statement before the walk reads it again, so a
# cache smaller than the statement count is evicted between the two reads (60 000-line scripts: 2x CPU)
_SEG_CACHE = 1 << 16
DEFAULT_CLOCK_SECS = 25.0
_budget = {"deadline": None, "funcs": 0, "chars": 0, "hit": False, "secs": DEFAULT_CLOCK_SECS}


def _start_budget():
    try:
        secs = float(os.environ.get("GUARD_TIME_BUDGET", str(DEFAULT_CLOCK_SECS)))
    except ValueError:
        secs = DEFAULT_CLOCK_SECS
    if not (0 <= secs <= DEFAULT_CLOCK_SECS):  # can only shorten the clock; NaN/inf/negative -> default
        secs = DEFAULT_CLOCK_SECS
    _budget["secs"] = secs
    _budget["deadline"] = time.monotonic() + secs
    _budget["funcs"] = 0
    _budget["chars"] = 0
    _budget["hit"] = False


def _over_budget():
    d = _budget["deadline"]
    return (d is not None and time.monotonic() > d) or _budget["chars"] > MAX_WORK_CHARS

SYSTEM_DIRS = {
    "/", "/bin", "/boot", "/dev", "/etc", "/lib", "/lib32", "/lib64", "/libx32",
    "/opt", "/proc", "/root", "/run", "/sbin", "/srv", "/sys", "/usr", "/var",
    "/mnt", "/media", "/snap", "/home", "/Users", "/tmp", "/var/lib", "/usr/lib",
    "/usr/bin", "/usr/local", "/var/log",
}
HOME_CHILDREN = {
    "Projects", "backups", "Documents", "Desktop", "Downloads", "Pictures",
    "Music", "Videos", "Obsidian", "scripts", "bin", "go", "opt", "Android",
    ".ssh", ".gnupg", ".config", ".local", ".cache", ".claude", ".claude-shared",
    ".git", ".aws", ".kube", ".docker", ".password-store", "vasic", "ytdlp",
}
HOME_CHILD_PREFIXES = (".claude",)  # matches the list entry ~/.claude*
RECURSIVE_CMDS = {"rm", "shred"}
OWNERSHIP_CMDS = {"chmod", "chown", "chgrp"}
WRAPPERS = {"sudo", "env", "command", "exec", "nice", "ionice", "nohup", "time",
            "timeout", "stdbuf", "setsid", "builtin", "doas", "run0", "pkexec",
            "flock", "chroot", "busybox", "coproc", "watch", "systemd-run",
            "chrt", "taskset", "runuser", "unshare", "nsenter", "setpriv", "prlimit", "numactl",
            "gosu", "su-exec", "fakeroot", "eatmydata"}
# ---- the option grammar of every wrapper (fix round 5: ONE getopt-faithful parser, review round 4 finding I-1) ----
# One row per wrapper, read by `take_wrapper_options` (the only place wrapper options are decoded; `strip_wrappers`
# and `_cwd_effect` both consume its events). Keys:
#   flags   short letters that take NO argument
#   args    short letters that take a REQUIRED argument: the rest of the cluster is that argument (`-uroot`,
#           `-Eu root` = flag E, option u with argument root); with nothing left in the cluster the next word is it
#   opt     short letters with an OPTIONAL argument, which getopt only accepts ATTACHED (`nsenter -mFILE`): the rest
#           of the cluster is the argument, the next word never is
#   longs   long option -> takes an argument. getopt_long accepts any UNIQUE PREFIX (`--chd`), and an argument either
#           after `=` or as the next word; a long option with an optional argument takes it only after `=`
#   digits  `-5` style options (nice)
#   strict  the optstring is complete: an unknown letter or long option is not skipped silently, it leaves the
#           working directory LOST (the command still runs, but the guard cannot know where)
WRAP_SPEC = {
    "sudo": {"flags": "AbBEeHiKklnPSsVv", "args": "uDgCprtUThR", "strict": True,
             "longs": {"askpass": 0, "background": 0, "bell": 0, "close-from": 1, "chdir": 1, "preserve-env": 0,
                       "edit": 0, "group": 1, "set-home": 0, "help": 0, "host": 1, "login": 0,
                       "remove-timestamp": 0, "reset-timestamp": 0, "list": 0, "non-interactive": 0,
                       "preserve-groups": 0, "prompt": 1, "chroot": 1, "role": 1, "stdin": 0, "shell": 0,
                       "type": 1, "other-user": 1, "update": 0, "user": 1, "version": 0, "validate": 0,
                       "command-timeout": 1, "login-class": 1, "auth-type": 1}},
    "env": {"flags": "iv0hV", "args": "uCSaf", "strict": True,
            "longs": {"ignore-environment": 0, "null": 0, "unset": 1, "chdir": 1, "split-string": 1, "debug": 0,
                      "argv0": 1, "file": 1, "block-signal": 0, "default-signal": 0, "ignore-signal": 0,
                      "list-signal-handling": 0, "help": 0, "version": 0}},
    "doas": {"flags": "Lns", "args": "uC", "strict": True, "longs": {}},
    "timeout": {"flags": "fpv", "args": "sk", "strict": True,
                "longs": {"foreground": 0, "preserve-status": 0, "verbose": 0, "signal": 1, "kill-after": 1,
                          "help": 0, "version": 0}},
    "nice": {"flags": "", "args": "n", "digits": True, "strict": True,
             "longs": {"adjustment": 1, "help": 0, "version": 0}},
    "ionice": {"flags": "thV", "args": "cnpPu", "strict": True,
               "longs": {"class": 1, "classdata": 1, "pid": 1, "pgid": 1, "uid": 1, "ignore": 0, "help": 0,
                         "version": 0}},
    "stdbuf": {"flags": "", "args": "ioe", "strict": True,
               "longs": {"input": 1, "output": 1, "error": 1, "help": 0, "version": 0}},
    "setsid": {"flags": "cfwVh", "args": "", "strict": True,
               "longs": {"ctty": 0, "fork": 0, "wait": 0, "help": 0, "version": 0}},
    "nohup": {"flags": "", "args": "", "strict": True, "longs": {"help": 0, "version": 0}},
    "exec": {"flags": "cl", "args": "a", "longs": {}},
    "command": {"flags": "pvV", "args": "", "longs": {}},
    "builtin": {"flags": "", "args": "", "longs": {}},
    "time": {"flags": "apvVqh", "args": "of",
             "longs": {"output": 1, "format": 1, "append": 0, "portability": 0, "verbose": 0, "quiet": 0,
                       "help": 0, "version": 0}},
    "run0": {"flags": "tEn", "args": "ugDp",
             "longs": {"user": 1, "group": 1, "chdir": 1, "property": 1, "unit": 1, "description": 1, "slice": 1,
                       "setenv": 1, "nice": 1, "background": 1, "machine": 1}},
    "pkexec": {"flags": "", "args": "", "longs": {"user": 1, "disable-internal-agent": 0, "keep-cwd": 0,
                                                  "help": 0, "version": 0}},
    "chrt": {"flags": "", "args": "TPD",
             "longs": {"sched-runtime": 1, "sched-period": 1, "sched-deadline": 1}},
    "runuser": {"flags": "lmp", "args": "ugGswc",
                "longs": {"user": 1, "group": 1, "supp-group": 1, "shell": 1, "whitelist-environment": 1,
                          "command": 1, "login": 0, "preserve-environment": 0, "pty": 0}},
    "flock": {"flags": "nxsuoF", "args": "wEc",
              "longs": {"timeout": 1, "wait": 1, "conflict-exit-code": 1, "command": 1, "shared": 0,
                        "exclusive": 0, "unlock": 0, "nonblock": 0, "nb": 0, "close": 0, "no-fork": 0,
                        "verbose": 0}},
    "chroot": {"flags": "", "args": "", "longs": {"userspec": 1, "groups": 1, "skip-chdir": 0}},
    "watch": {"flags": "dtbecxgp", "args": "n", "longs": {"interval": 1}},
    "systemd-run": {"flags": "qdtPSGr", "args": "puEMHC",
                    "longs": {"property": 1, "unit": 1, "uid": 1, "gid": 1, "setenv": 1, "description": 1,
                              "slice": 1, "working-directory": 1, "machine": 1, "host": 1, "on-active": 1,
                              "on-calendar": 1, "service-type": 1, "same-dir": 0, "wait": 0, "pty": 0,
                              "pipe": 0, "quiet": 0, "collect": 0, "scope": 0, "user": 0, "system": 0}},
    "unshare": {"flags": "rfc", "args": "SGRw", "opt": "muinpUCT",
                "longs": {"setuid": 1, "setgid": 1, "root": 1, "wd": 1, "propagation": 1, "map-user": 1,
                          "map-group": 1, "map-users": 1, "map-groups": 1, "monotonic": 1, "boottime": 1}},
    "nsenter": {"flags": "rFZac", "args": "tSG", "opt": "muinpCTUw",
                "longs": {"target": 1, "setuid": 1, "setgid": 1, "wd": 0}},
    "setpriv": {"flags": "", "args": "",
                "longs": {"reuid": 1, "regid": 1, "ruid": 1, "euid": 1, "rgid": 1, "egid": 1, "groups": 1,
                          "inh-caps": 1, "ambient-caps": 1, "bounding-set": 1, "securebits": 1, "pdeathsig": 1,
                          "selinux-label": 1, "apparmor-profile": 1, "landlock-access": 1, "landlock-rule": 1}},
    "prlimit": {"flags": "", "args": "p", "longs": {"pid": 1}},
    "numactl": {"flags": "lsHhV", "args": "NCmip",
                "longs": {"cpunodebind": 1, "physcpubind": 1, "membind": 1, "interleave": 1, "preferred": 1}},
    "taskset": {"flags": "ap", "args": "", "opt": "c", "longs": {"cpu-list": 0, "all-tasks": 0, "pid": 0}},
    "fakeroot": {"flags": "uhv", "args": "lfisb", "longs": {"lib": 1, "faked": 1, "unknown-is-real": 0}},
    "gosu": {"flags": "", "args": "", "longs": {}},
    "su-exec": {"flags": "", "args": "", "longs": {}},
    "eatmydata": {"flags": "", "args": "", "longs": {}},
    "busybox": {"flags": "", "args": "", "longs": {}},
    "coproc": {"flags": "", "args": "", "longs": {}},
}
WRAP_POS = {"flock": 1, "chroot": 1, "chrt": 1, "taskset": 1, "gosu": 1, "su-exec": 1}
# a shell-string runner (`-c STR`): the shells proper, plus `su`/`sg`/`script`, whose `-c`/`--command`/
# `--session-command` carries a command line exactly as `sh -c` does
SHELLS = {"bash", "sh", "zsh", "dash", "ksh", "su", "ash", "hush", "fish", "csh", "tcsh", "mksh", "rbash",
          "sg", "script"}
# the runners whose `-c` argument may be attached (`-cSTR`) and which spell it `--command[=STR]`
_C_ATTACHED = {"su", "runuser", "flock", "sg", "script"}
_LONG_C = {"--command", "--session-command"}
STDIN_SHELLS = {"bash", "sh", "zsh", "dash", "ksh"}
DECLARERS = {"export", "local", "declare", "readonly", "typeset"}
MARKER_RE = re.compile(r"^#\s*guardrails:allow\s+(\S.*)$")
ASSIGN_RE = re.compile(r"^([A-Za-z_]\w*)(\+?)=(.*)$", re.S)
VAR_RE = re.compile(r"\$(?:\{([^}]*)\}|([A-Za-z_]\w*|[0-9]|[@*#?!$-]))")
GLOB_RE = re.compile(r"[*?\[]")
RECUR_FLAG_RE = re.compile(r"-[A-Za-z]*(?:rf|fr|Rf|fR)[A-Za-z]*|--recursive|--force")
DESTRUCT_RE = re.compile(
    r"\b(?:rm|shred|rmdir|unlink)\b"
    r"|\b(?:chmod|chown|chgrp)\b[^\n]*(?:\s-\w*R|--rec)"
    r"|\bfind\b[^\n]*(?:-delete|-exec|-ok)"
    r"|\brsync\b[^\n]*--(?:del|remove)"
    r"|\bmv\b\s+(?:-\S+\s+)*[/~$]"
    r"|\bdd\b[^\n]*\bof=/dev/"
    r"|\bgit\b[^\n]*\bclean\b[^\n]*(?:\s-\w*f|--force)")
HEREDOC_RE = re.compile(r"<<(-?)[ \t]*(?:'([^']*)'|\"([^\"]*)\"|\\?([^\s;&|<>()'\"\\]+))")

XARGS_ITEM = "\0T\0"    # an item xargs reads from input the guard cannot see
HOMEVAR = "\0HOME\0"   # symbolic $HOME
TV = "\0T\0"           # tainted: derives from an unguarded positional parameter
UV = "\0U\0"           # unknown / possibly empty
SV = "\0S\0"           # guarded or sandbox-derived: cannot be judged
CV = "\0C\0"           # output of a command substitution the guard cannot compute (may be empty)
MARKERS = (TV, UV, SV, CV)
STRENGTH = (TV, CV, UV, SV)  # strongest first: the marker an operation on a mixed value inherits
_PH_RE = re.compile("\0E([0-9]+)\0")  # a live $(...) / backtick, kept as ONE word by words_of()
_SUBST = []                            # placeholder id -> body of that substitution
BLOCKDEV_RE = re.compile(r"/dev/(?:sd[a-z]+\d*|nvme\d+n\d+(?:p\d+)?|hd[a-z]+\d*|vd[a-z]+\d*|xvd[a-z]+\d*"
                         r"|mmcblk\d+(?:p\d+)?|md\d+|dm-\d+|loop\d+|mapper/.+|disk/.+)")
# command names a command word that is a glob or a brace expansion may resolve to, destructive first
DCMDS = ("rm", "shred", "rmdir", "unlink", "find", "rsync", "mv", "chmod", "chown", "chgrp", "dd", "git",
         "xargs", "parallel", "eval", "bash", "sh", "zsh", "dash", "ksh")


ARRAY_TAG = "\x03"
ARRAY_SEP = "\x01"


def strongest(s):
    for mk in STRENGTH:
        if mk in s:
            return mk
    return None


def real_home():
    return os.path.realpath(os.environ.get("HOME", "") or "/nonexistent")


def home_ancestors(rh=None):
    """Every proper ancestor of the home directory, below `/` (`/` has its own rule): a delete of any of
    them deletes the home directory too. Both the resolved home and the home as written in $HOME count,
    so a symlinked home is covered on both sides. Matches scripts/lib/safe_rm.sh (review round 5 I1-r5:
    the guard protected only /home/<user> and /Users/<user> shapes, so /data/users stayed open)."""
    out = set()
    raw = os.environ.get("HOME", "")
    for h in {rh or real_home(), posixpath.normpath(raw) if raw.startswith("/") else ""}:
        d = posixpath.dirname(h) if h else ""
        while d not in ("", "/"):
            out.add(d)
            d = posixpath.dirname(d)
    return out


def protected_paths(rh):
    prot = set(SYSTEM_DIRS) | {rh} | home_ancestors(rh)
    prot |= {rh + "/" + c for c in HOME_CHILDREN}
    prot |= {rh + "/" + p + "x" for p in HOME_CHILD_PREFIXES}
    return prot


# --------------------------------------------------------------------------
# Quote-aware segmenter. Returns (segments, heredocs, comments, problems).
# Each segment is (text, separator_before). Heredoc bodies and real comments are
# collected apart; comments carry a flag saying they sit inside $(...) / backticks.
# --------------------------------------------------------------------------
def _heredoc_end(text, k_nl, pending):
    """From the index of a newline, skip the bodies of `pending` heredocs; return the index after the
    last terminator, or -1 if any terminator is missing (then the opener was not a real heredoc)."""
    i, n = k_nl + 1, len(text)
    for strip, delim in pending:
        found = False
        while i < n:
            j = text.find("\n", i)
            line = text[i:] if j == -1 else text[i:j]
            i = n if j == -1 else j + 1
            if (line.lstrip("\t") if strip else line) == delim:
                found = True
                break
        if not found:
            return -1
    return i


def ansic_end(text, i):
    """Index just past the closing quote of the ANSI-C string `$'...'` that opens at text[i]
    (backslash escapes are honoured, so \\' does not end it). Unterminated: end of text."""
    j, n = i + 2, len(text)
    while j < n:
        c = text[j]
        if c == "\\":
            j += 2
            continue
        if c == "'":
            return j + 1
        j += 1
    return n


def arith_span(text, i):
    """text[i:i+3] == '$(('. Returns (end, kind): kind 'arith' when the span closes with two
    adjacent ')' that pair with the two opening ones (end is just past them), 'cmdsub' when it
    does not (bash then reads `$(` + a subshell, e.g. `$((cmd) )` or `$((cmd); other)`), and
    'open' when it never closes (end is len(text)). Quotes and ANSI-C strings are honoured."""
    return _arith_from(text, i + 3)


def param_span(text, i):
    """End index (exclusive) of the `${...}` that starts at text[i], or -1 when it does not close.

    Inside ${...} bash gives each quote its own context, also when the whole expansion sits in
    double quotes: `"${v//"'"/"''"}"` is ONE word (checked against bash 5.3). Single-quoted and
    double-quoted runs therefore shield `}` from the brace count, and a nested ${...} is matched
    recursively. The caller copies the span verbatim only when it holds no command substitution,
    so a delete inside `${u:-$(...)}` is still analysed by the normal path."""
    n = len(text)
    j = i + 2
    while j < n:
        c = text[j]
        if c == "\\":
            j += 2
            continue
        if c == "'":
            k = text.find("'", j + 1)
            if k == -1:
                return -1
            j = k + 1
            continue
        if c == '"':
            j += 1
            while j < n and text[j] != '"':
                if text[j] == "\\":
                    j += 2
                    continue
                if text.startswith("${", j):
                    k = param_span(text, j)
                    if k == -1:
                        return -1
                    j = k
                    continue
                j += 1
            if j >= n:
                return -1
            j += 1
            continue
        if text.startswith("${", j):
            k = param_span(text, j)
            if k == -1:
                return -1
            j = k
            continue
        if c == "}":
            return j + 1
        j += 1
    return -1


def plain_param_span(text, i):
    """param_span, but only for a span that holds no `$(`, backtick, `<(` or `>(`; else -1."""
    j = param_span(text, i)
    if j == -1:
        return -1
    body = text[i:j]
    if "$(" in body or "`" in body or "<(" in body or ">(" in body:
        return -1
    return j


def matching_paren(text, start, heredocs=True):
    """Index just past the ')' that closes the '(' whose content starts at `start`. Heredoc bodies
    inside are skipped (a ')' or quote in a body must not end or unbalance the substitution)."""
    depth, k, n = 1, start, len(text)
    sq = dq = False
    pend = []
    while k < n and depth:
        c = text[k]
        if heredocs and not sq and not dq and c == "<" and text.startswith("<<", k) and not text.startswith("<<<", k):
            m = HEREDOC_RE.match(text, k)
            if m:
                delim = m.group(2) if m.group(2) is not None else (m.group(3) if m.group(3) is not None else m.group(4))
                if delim and (m.group(4) is None or re.match(r"[A-Za-z_]", delim)):
                    pend.append((m.group(1) == "-", delim))
                    k = m.end()
                    continue
        if heredocs and pend and c == "\n" and not sq:
            e = _heredoc_end(text, k, pend)
            pend = []
            if e != -1:
                k = e
                continue
        if not sq and not dq and c == "$" and text.startswith("$'", k):
            k = ansic_end(text, k)
            continue
        if sq:
            if c == "'":
                sq = False
        elif c == "\\":
            k += 1
        elif c == "'" and not dq:
            sq = True
        elif c == '"':
            dq = not dq
        elif not dq and c == "(":
            depth += 1
        elif not dq and c == ")":
            depth -= 1
        k += 1
    return k if depth == 0 else -1


# ---- PE-2/PE-3 (2026-11-13): line continuations are removed where bash removes them, and only there ----
# The old `text.replace("\\\n", "")` also removed a backslash-newline that bash KEEPS: at the end of a
# comment, inside single quotes or $'...', in a quoted heredoc body, and after an escaped backslash (`a\\`).
# A comment ending in a backslash then swallowed the next line, and `echo a\\` joined the next line into
# echo's argument: both hid a delete bash runs. join_continuations() reads the text with a small context
# stack (code, $( ), ${ }, bash 5.3 ${ cmd; }, backticks, double and single quotes, $'...', comments,
# arithmetic) and removes a backslash-newline only in a context where bash removes it. Heredoc bodies are
# handled at the newline that ends their command line: a quoted body is copied as is, an unquoted body is
# joined line by line before its delimiter is matched (bash and dash both do this, also with <<-).
# Checked against bash 5.3 and dash: see docs/qa/guard_pe_g1_2026_11_13/.
_JOIN_WORD_END = " \t\n;&|()<>"
_JOIN_CMD_KW = frozenset(("if", "then", "else", "elif", "while", "until", "do", "!", "time", "for", "{"))


def _arith_from(text, j):
    """arith_span() from just past an opening `((` (bare or after `$`): (end, 'arith' | 'cmdsub' | 'open')."""
    n, depth = len(text), 2
    sq = dq = False
    last_close = (-1, 0)
    while j < n:
        c = text[j]
        if sq:
            if c == "'":
                sq = False
        elif c == "\\":
            j += 1
        elif c == "$" and not dq and text.startswith("$'", j):
            j = ansic_end(text, j)
            continue
        elif c == "'" and not dq:
            sq = True
        elif c == '"':
            dq = not dq
        elif not dq and c == "(":
            depth += 1
        elif not dq and c == ")":
            depth -= 1
            last_close_prev = last_close
            last_close = (j, depth)
            if depth == 0:
                if last_close_prev == (j - 1, 1):
                    return j + 1, "arith"
                return j + 1, "cmdsub"
        j += 1
    return n, "open"


def _bare_arith_pos(prefix):
    """True when `((` after the text `prefix` (of the same statement) would start an arithmetic command:
    at the start of a command, after an opening paren or brace, or after a keyword that starts one."""
    tail = prefix.rstrip(" \t")
    if not tail or tail[-1] in "\n;&|({":
        return True
    return re.split(r"[\s;&|({]", tail)[-1] in _JOIN_CMD_KW


@functools.lru_cache(maxsize=256)
def join_continuations(text):
    """`text` with every backslash-newline bash removes removed, and every other one kept (see above)."""
    if "\\\n" not in text:
        return text
    n = len(text)
    ob = []                 # output characters
    stack = [["top", 0]]    # [mode, paren or brace depth]; modes: top cs fs pa dq bt sq an com ar
    hd = []                 # output index of each `<<` whose body has not been read yet
    subst_close = False     # the last output character closed a substitution or expansion (mid-word)
    case = [0, False]       # in a $( ): open `case` count, a pattern list is pending (its `)` is not a paren)
    i = 0
    while i < n:
        top = stack[-1]
        mode = top[0]
        c = text[i]
        if mode == "sq":
            ob.append(c)
            i += 1
            if c == "'":
                stack.pop()
            continue
        if mode == "an":
            if c == "\\" and i + 1 < n:
                ob.append(text[i:i + 2])
                i += 2
                continue
            ob.append(c)
            i += 1
            if c == "'":
                stack.pop()
            continue
        if mode == "com":
            if c == "\n":
                stack.pop()
                continue  # the newline is read by the enclosing context (it may end a heredoc line)
            ob.append(c)
            i += 1
            continue
        if c == "\\":
            if i + 1 < n and text[i + 1] == "\n":
                i += 2  # a continuation bash removes in every remaining context
                continue
            ob.append(text[i:i + 2])
            i += 2
            subst_close = False
            continue
        if mode == "ar":
            ob.append(c)
            i += 1
            if c == "(":
                top[1] += 1
            elif c == ")":
                top[1] -= 1
                if top[1] == 0:
                    stack.pop()
                    subst_close = True
            continue
        if mode == "dq":
            if c == '"':
                ob.append(c)
                i += 1
                stack.pop()
                subst_close = False
                continue
            if text.startswith("$(", i) or text.startswith("${", i) or c == "`":
                pass  # opened below
            else:
                ob.append(c)
                i += 1
                continue
        if mode == "bt" and c == "`":
            ob.append(c)
            i += 1
            stack.pop()
            subst_close = True
            continue
        if mode == "pa" and c == "}":
            ob.append(c)
            i += 1
            stack.pop()
            subst_close = True
            continue
        # openers shared by code, ${ }, double quotes and backticks
        if c == "$" and text.startswith("$((", i):
            kind = "cmdsub"  # past the scan budget a `$((` is read as `$(`: code, so a comment keeps its continuation
            if _ARITH_WORK[0] < ARITH_SCAN_LIMIT:
                _e, kind = arith_span(text, i)
                _ARITH_WORK[0] += _e - i
            if kind == "arith":
                ob.append("$((")
                i += 3
                stack.append(["ar", 2])
                continue
            ob.append("$(")
            i += 2
            stack.append(["cs", 0])
            continue
        if c == "$" and text.startswith("$(", i):
            ob.append("$(")
            i += 2
            stack.append(["cs", 0])
            continue
        if c == "$" and text.startswith("${", i):
            ob.append("${")
            i += 2
            stack.append(["fs" if i < n and text[i] in " \t\n|" else "pa", 0])
            continue
        if c == "`" and mode != "bt":
            ob.append(c)
            i += 1
            stack.append(["bt", 0])
            continue
        if mode in ("dq", "bt", "pa"):
            if mode != "dq" and c == "'":
                ob.append(c)
                i += 1
                stack.append(["sq", 0])
                continue
            if mode != "dq" and c == '"':
                ob.append(c)
                i += 1
                stack.append(["dq", 0])
                continue
            if mode != "dq" and c == "$" and text.startswith("$'", i):
                ob.append("$'")
                i += 2
                stack.append(["an", 0])
                continue
            ob.append(c)
            i += 1
            subst_close = False
            continue
        # ---- code: top, cs ($( ) / <( ) / >( )), fs (${ cmd; }) ----
        if c == "'":
            ob.append(c)
            i += 1
            stack.append(["sq", 0])
            continue
        if c == '"':
            ob.append(c)
            i += 1
            stack.append(["dq", 0])
            continue
        if c == "$" and text.startswith("$'", i):
            ob.append("$'")
            i += 2
            stack.append(["an", 0])
            continue
        if c in "<>" and text.startswith("(", i + 1):
            ob.append(text[i:i + 2])
            i += 2
            stack.append(["cs", 0])
            continue
        if c == "#":
            prev = ob[-1][-1] if ob else "\n"
            if prev in " \t\n;&|(<>" or (prev == ")" and not subst_close):
                ob.append(c)
                i += 1
                stack.append(["com", 0])
                continue
        if c == "<" and text.startswith("<<", i) and not text.startswith("<<<", i):
            hd.append(len(ob))
            ob.append("<<")
            i += 2
            subst_close = False
            continue
        if c == "<" and text.startswith("<<<", i):
            ob.append("<<<")
            i += 3
            subst_close = False
            continue
        if c == "(" and text.startswith("((", i) and _ARITH_WORK[0] < ARITH_SCAN_LIMIT \
                and _bare_arith_pos("".join(ob[-64:])):
            _e, kind = _arith_from(text, i + 2)
            _ARITH_WORK[0] += _e - i
            if kind == "arith":
                ob.append("((")
                i += 2
                stack.append(["ar", 2])
                continue
        if mode == "cs" and c in "ce" and (not ob or ob[-1][-1] in " \t\n;&|("):
            m = re.match(r"(case|esac)(?=[\s;&|()]|$)", text[i:i + 5] + text[i + 5:i + 6])
            if m and m.group(1) == "case":
                case[0] += 1
            elif m:
                case[0] = max(0, case[0] - 1)
                case[1] = False
        if mode == "cs" and case[0] and c == "i" and text.startswith("in", i) and (not ob or ob[-1][-1] in " \t") \
                and (i + 2 >= n or text[i + 2] in " \t\n;"):
            case[1] = True
        if c == "(":
            if not (mode == "cs" and case[1]):
                top[1] += 1
            ob.append(c)
            i += 1
            subst_close = False
            continue
        if c == ")":
            ob.append(c)
            i += 1
            if mode == "cs" and case[1]:
                case[1] = False   # the `)` that ends a case pattern list
                subst_close = False
                continue
            if mode in ("cs", "fs") and top[1] == 0 and mode == "cs":
                stack.pop()
                subst_close = True
                continue
            top[1] = max(0, top[1] - 1)
            subst_close = False
            continue
        if mode == "fs" and c == "{" and (not ob or ob[-1][-1] in " \t\n;&|(") and (i + 1 >= n or text[i + 1] in " \t\n"):
            top[1] += 1
        if mode == "fs" and c == "}":
            prev = "".join(ob[-8:]).rstrip(" \t")
            if not prev or prev[-1] in ";\n&":
                if top[1] == 0:
                    ob.append(c)
                    i += 1
                    stack.pop()
                    subst_close = True
                    continue
                top[1] -= 1
        if c in ";&" and mode == "cs" and case[0] and (text.startswith(";;", i) or text.startswith(";&", i)):
            case[1] = True
        if c == "\n" and hd:
            ob.append(c)
            i = _join_heredocs(text, i + 1, ob, hd)
            hd = []
            subst_close = False
            continue
        ob.append(c)
        i += 1
        subst_close = False
    return "".join(ob)


def _join_heredocs(text, i, ob, hd):
    """Read the bodies of the heredocs opened on the line that just ended (`hd`: output index of each `<<`)
    from text[i:], append them to `ob`, and return the index after the last body."""
    n = len(text)
    for p in hd:
        m = HEREDOC_RE.match("".join(ob[p:p + 400]))
        if not m:
            continue
        delim = m.group(2) if m.group(2) is not None else (m.group(3) if m.group(3) is not None else m.group(4))
        quoted = m.group(4) is None or m.group(0).find("\\") != -1
        strip = m.group(1) == "-"
        while i < n:
            j = text.find("\n", i)
            end = n if j == -1 else j
            line = text[i:end]
            i = n if j == -1 else j + 1
            if not quoted:
                # an unquoted body joins a line that ends in an odd number of backslashes with the next one
                while (len(line) - len(line.rstrip("\\"))) % 2 == 1 and i < n:
                    j = text.find("\n", i)
                    end = n if j == -1 else j
                    line = line[:-1] + text[i:end]
                    i = n if j == -1 else j + 1
            ob.append(line)
            if j != -1:
                ob.append("\n")
            if (line.lstrip("\t") if strip else line) == delim:
                break
    return i


def param_span_full(text, i):
    """End index (exclusive) of the `${...}` that starts at text[i], or -1 when it does not close. Unlike
    plain_param_span() it reads a `$( )`, `$(( ))`, backtick, `<( )`, `>( )`, `$'...'` and a nested `${ }`
    inside the expansion as ONE unit (PE-4: `${x:-$(:);;#}` holds no `;;` and no comment), and a bash 5.3
    `${ cmd; }` / `${| cmd; }` ends at its own closing brace (funsub_end)."""
    n = len(text)
    if i + 2 < n and text[i + 2] in " \t\n|":
        return funsub_end(text, i)
    j = i + 2
    while j < n:
        c = text[j]
        if c == "\\":
            j += 2
            continue
        if c == "'":
            k = text.find("'", j + 1)
            if k == -1:
                return -1
            j = k + 1
            continue
        if c == '"':
            j += 1
            while j < n and text[j] != '"':
                if text[j] == "\\":
                    j += 2
                    continue
                k = _span_unit(text, j)
                if k == -1:
                    return -1
                j = k if k > j else j + 1
            if j >= n:
                return -1
            j += 1
            continue
        if c == "}":
            return j + 1
        k = _span_unit(text, j)
        if k == -1:
            return -1
        j = k if k > j else j + 1
    return -1


def _span_unit(text, j):
    """For param_span_full: the end of a substitution or expansion that starts at text[j], j itself when none
    starts there, -1 when it does not close."""
    c = text[j]
    if c == "$" and text.startswith("$((", j):
        e, kind = arith_span(text, j)
        if kind == "arith":
            return e
        if kind == "open":
            return -1
        k = matching_paren(text, j + 2)
        return k
    if c == "$" and text.startswith("$(", j):
        return matching_paren(text, j + 2)
    if c in "<>" and text.startswith("(", j + 1):
        return matching_paren(text, j + 2)
    if c == "$" and text.startswith("${", j):
        return param_span_full(text, j)
    if c == "$" and text.startswith("$'", j):
        return ansic_end(text, j)
    if c == "`":
        k = j + 1
        n = len(text)
        while k < n and text[k] != "`":
            k += 2 if text[k] == "\\" else 1
        return -1 if k >= n else k + 1
    return j


def funsub_end(text, i):
    """End index (exclusive) of the bash 5.3 `${ cmd; }` / `${| cmd; }` that starts at text[i], or -1. The
    body is code: it ends at a `}` in command position (after `;`, `&`, a newline or the start), and a brace
    group, quote, comment or substitution inside it is read as a unit."""
    n = len(text)
    j = i + 2
    if j < n and text[j] == "|":
        j += 1
    depth, start = 0, j
    while j < n:
        c = text[j]
        if c == "\\":
            j += 2
            continue
        if c == "'":
            k = text.find("'", j + 1)
            if k == -1:
                return -1
            j = k + 1
            continue
        if c == '"':
            j += 1
            while j < n and text[j] != '"':
                if text[j] == "\\":
                    j += 2
                    continue
                k = _span_unit(text, j)
                if k == -1:
                    return -1
                j = k if k > j else j + 1
            if j >= n:
                return -1
            j += 1
            continue
        if c == "#" and (j == start or text[j - 1] in " \t\n;&|("):
            k = text.find("\n", j)
            if k == -1:
                return -1
            j = k
            continue
        if c in "{}":
            before = text[start:j].rstrip(" \t")
            cmdpos = not before or before[-1] in ";\n&|({" or before.split()[-1] in _JOIN_CMD_KW
            if c == "{" and cmdpos and (j + 1 >= n or text[j + 1] in " \t\n"):
                depth += 1
            elif c == "}" and cmdpos:
                if depth == 0:
                    return j + 1
                depth -= 1
            j += 1
            continue
        k = _span_unit(text, j)
        if k == -1:
            return -1
        j = k if k > j else j + 1
    return -1


def funsub_bodies(text):
    """Bodies of the bash 5.3 `${ cmd; }` and `${| cmd; }` that are live in `text` (not single-quoted, not in
    a comment): they run in the CURRENT shell. The body starts after `${`, an optional `|` and one blank."""
    out, i, n = [], 0, len(text)
    sq = dq = False
    while i < n:
        c = text[i]
        if sq:
            if c == "'":
                sq = False
            i += 1
            continue
        if c == "\\":
            i += 2
            continue
        if c == "'" and not dq:
            sq = True
            i += 1
            continue
        if c == '"':
            dq = not dq
            i += 1
            continue
        if not dq and c == "$" and text.startswith("$'", i):
            i = ansic_end(text, i)
            continue
        if text.startswith("${", i) and i + 2 < n and text[i + 2] in " \t\n|":
            e = funsub_end(text, i)
            b = i + 2
            if b < n and text[b] == "|":
                b += 1
            if b < n and text[b] in " \t\n":
                b += 1
            out.append(text[b:(e - 1) if e != -1 else n])
            if e == -1:
                break
            i = e
            continue
        i += 1
    return out


# ---- PE-1 / PE-5 (2026-11-13): compound structure and alternative states ----
# Before this fix the statements of a text were walked one after the other with ONE working directory and
# ONE set of variables, so (PE-1) a `cd` or an assignment inside a function DEFINITION moved the shell
# although nothing runs until the function is called, and a call never brought the body's effect back; and
# (PE-5) a `cd` or assignment that runs only sometimes (after && or ||, in an if/elif/else branch, a case
# arm, a loop body that may run zero times, an async or piped element) was read as always run (or, for a
# piped one, as never run, with only the directory put back). Neither single reading covers every path.
#
# The fix reads the compound structure of the statements (_struct_tree) and walks it with a SET of
# alternative states ("worlds": working directory, variables, defined functions, pipe producer). A branch
# that may or may not run yields the union of both; a function definition only records its body (the body
# is still analysed for its own deletes, with the state put back afterwards); a call adopts the states the
# body leaves (a subshell body `f() ( ... )` adopts nothing; `local` names and the positional parameters
# are put back); a loop body is walked twice and joined with the zero-iteration state; break/continue/return
# keep their state for the loop end / function end. Worlds that differ only in variables no sensitive
# statement reads are merged; more than MAX_WORLDS different worlds in a text with a destructive command is
# class X (fail closed). Text whose structure does not match (a stray `fi`, `done`, `}`, `)`, `then`, ...,
# e.g. an Edit fragment) joins the state the text started with at that point, so the prefix may or may
# not have run: more readings, never fewer.
MAX_WORLDS = 64
_SWORD_RE = re.compile(r"[^\s;&|()<>]+")
_SDEF_RE = re.compile(r"([A-Za-z_][\w:.-]*)[ \t]*\([ \t]*\)")
_SDEFKW_RE = re.compile(r"function[ \t]+([A-Za-z_][\w:.-]*)(?:[ \t]*\([ \t]*\))?")
_SBODY_OPEN = frozenset(("{", "(", "if", "while", "until", "for", "select", "case"))
_SCLOSE = {"fi": "if", "done": "loop", "esac": "case"}
_FLOW_RE = re.compile(r"\s*(break|continue|return)(?![\w.-])")


class _SStmt:
    """One statement of segment()'s output (index k) in the structure tree."""
    __slots__ = ("k", "op", "bg", "live", "lout")

    def __init__(self, k):
        self.k, self.op, self.bg, self.live, self.lout = k, ";", False, None, None


class _SNode:
    """A compound command (brace, sub, if, loop, case), a function definition (def) or a stray token."""
    __slots__ = ("kind", "op", "bg", "items", "branches", "else_", "arms", "hdr", "cond", "body", "name",
                 "body_text", "dkind", "tail", "live", "lout")

    def __init__(self, kind):
        self.kind, self.op, self.bg, self.live, self.lout = kind, ";", False, None, None
        self.items, self.branches, self.else_, self.arms, self.hdr = [], [], None, [], []
        self.cond, self.body, self.name, self.body_text, self.dkind, self.tail = [], [], None, "", None, []


def _skip_unit(s, p):
    """End of the quote, substitution or expansion that starts at s[p]; p when none starts there; -1 when
    it does not close."""
    c = s[p]
    if c == "\\":
        return p + 2
    if c == "'":
        k = s.find("'", p + 1)
        return -1 if k == -1 else k + 1
    if c == '"':
        j, n = p + 1, len(s)
        while j < n and s[j] != '"':
            if s[j] == "\\":
                j += 2
                continue
            k = _span_unit(s, j)
            if k == -1:
                return -1
            j = k if k > j else j + 1
        return -1 if j >= n else j + 1
    return _span_unit(s, p)


def _word_end(s, p):
    """End of the shell word that starts at s[p] (quotes and substitutions are part of it)."""
    n = len(s)
    while p < n and s[p] not in " \t\n;&|<>()":
        k = _skip_unit(s, p)
        if k == -1:
            return n
        p = k if k > p else p + 1
    return p


def _paren_scan(s, p, first_only):
    """Positions of `)` at paren depth 0 from s[p] (quotes, substitutions and comments skipped). first_only:
    the first one or -1 (a case pattern list); else every unbalanced one (the subshells a command closes)."""
    n, depth, out = len(s), 0, []
    while p < n:
        c = s[p]
        if c in "\\'\"$`<>":
            k = _skip_unit(s, p)
            if k == -1:
                break
            if k > p:
                p = k
                continue
        elif c == "#" and (p == 0 or s[p - 1] in " \t\n;&|()"):
            k = s.find("\n", p)
            if k == -1:
                break
            p = k
            continue
        if c == "(":
            depth += 1
        elif c == ")":
            if depth:
                depth -= 1
            elif first_only:
                return p
            else:
                out.append(p)
        p += 1
    return -1 if first_only else out


def _skip_blank(s, p):
    n = len(s)
    while p < n:
        if s[p] in " \t\n":
            p += 1
        elif s[p] == "#":
            k = s.find("\n", p)
            p = n if k == -1 else k
        else:
            break
    return p


def _struct_tree(text, segs, info):
    """(tree, stray) for segment()'s statements: the compound structure as a list of _SStmt / _SNode items
    (see above); stray is True when a structure token did not match."""
    root = []
    frames = []  # [kind, node, outer container, phase, body start]
    st = {"cur": root, "last": None, "op": ";", "pdef": None, "stray": False, "closed": None}

    def container():
        if st["cur"] is None:  # case pattern words, before the arm opens
            for fr in reversed(frames):
                if fr[0] == "case":
                    return fr[1].hdr
            return root
        return st["cur"]

    def place(node):
        node.op, st["op"] = st["op"], ";"
        container().append(node)

    def stray():
        st["stray"] = True
        place(_SNode("stray"))

    def open_(kind, pos):
        outer = container()
        if st["pdef"] is not None:
            d = _SNode("def")
            d.name = st["pdef"]
            place(d)
            frames.append(["def", d, outer, None, pos + 1 if kind in ("brace", "sub") else pos])
            st["pdef"], outer = None, d.items
            st["cur"] = d.items
        node = _SNode(kind)
        place(node)
        frames.append([kind, node, outer, "cond" if kind in ("if", "loop") else None, None])
        if kind == "if":
            node.branches.append([[], []])
            st["cur"] = node.branches[0][0]
        elif kind == "loop":
            st["cur"] = node.cond
        elif kind == "case":
            frames[-1][3] = "subject"
            st["cur"] = node.hdr
        else:
            st["cur"] = node.items

    def close(kind, pos, end):
        if not frames or frames[-1][0] != kind:
            stray()
            return
        fr = frames.pop()
        st["cur"], st["last"], st["closed"], st["op"] = fr[2], fr[1], fr[1], ";"
        if frames and frames[-1][0] == "def":
            d = frames.pop()
            d[1].body_text = text[d[4]:(pos if kind in ("brace", "sub") else end)]
            d[1].dkind = kind if kind in ("brace", "sub") else "compound"
            st["cur"], st["last"], st["closed"] = d[2], d[1], d[1]

    for k in range(len(segs)):
        a, b, seps = info[k]
        s = text[a:b]
        st["op"], st["closed"], made = ";", None, False
        for sp in seps:
            t = sp.strip() or "\n"
            fr = frames[-1] if frames else None
            in_pat = fr is not None and fr[0] == "case" and fr[3] in ("pat", "subject", "in")
            if t in (";;", ";&", ";;&"):
                if fr is not None and fr[0] == "case" and fr[3] == "body":
                    fr[1].arms[-1][1] = t
                    fr[3], st["cur"] = "pat", None
                else:
                    stray()
                st["op"] = ";"
            elif t == "&":
                if st["last"] is not None:
                    st["last"].bg = True
                st["op"] = ";"
            elif t in ("&&", "||"):
                st["op"] = t
            elif t in ("|", "|&"):
                st["op"] = ";" if in_pat else "|"
            elif t == CASE_ALT_SEP:
                st["op"] = ";" if in_pat else "?"  # a bar the strict reader labels and this reader does not
            else:
                st["op"] = ";"
        p, n = 0, len(s)
        while True:
            p = _skip_blank(s, p)
            if p >= n:
                break
            fr = frames[-1] if frames else None
            m = _SWORD_RE.match(s, p)
            w = m.group(0) if m else None
            if fr is not None and fr[0] == "case" and fr[3] in ("subject", "in", "pat"):
                if fr[3] == "subject":
                    p = _word_end(s, p)
                    fr[3] = "in"
                    continue
                if fr[3] == "in":
                    fr[3] = "pat"
                    if w == "in":
                        p += 2
                        continue
                if w == "esac":
                    close("case", a + p, a + p + 4)
                    p += 4
                    continue
                e = _paren_scan(s, p + 1 if s[p] == "(" else p, True)
                if e == -1:
                    p = n  # the pattern list goes on in the next statement (an alternation)
                    break
                fr[1].arms.append([[], None])
                fr[3], st["cur"], st["op"] = "body", fr[1].arms[-1][0], ";"
                p = e + 1
                continue
            c = s[p]
            if st["pdef"] is not None and not (c in "({" or w in _SBODY_OPEN):
                if not s.startswith("[[", p):
                    st["pdef"] = None
                break
            if c == "(":
                if s.startswith("((", p) and _ARITH_WORK[0] < ARITH_SCAN_LIMIT:
                    e, kind = _arith_from(s, p + 2)
                    _ARITH_WORK[0] += e - p
                    if kind == "arith":
                        break
                open_("sub", a + p)
                p += 1
                continue
            if c == ")":
                close("sub", a + p, a + p + 1)
                p += 1
                continue
            if w == "{":
                open_("brace", a + p)
                p += 1
                continue
            if w == "}":
                close("brace", a + p, a + p + 1)
                p += 1
                continue
            if w in ("!", "time"):
                p += len(w)
                if w == "time":
                    q = _skip_blank(s, p)
                    if s.startswith("-p", q):
                        p = q + 2
                continue
            if w == "if":
                open_("if", a + p)
                p += 2
                continue
            if w in ("while", "until"):
                open_("loop", a + p)
                p += len(w)
                continue
            if w in ("for", "select"):
                open_("loop", a + p)
                frames[-1][3] = "hdr"
                break  # the rest of the statement is the header (handle() binds the loop variable)
            if w == "case":
                open_("case", a + p)
                p += 4
                continue
            if w in ("then", "elif", "else", "do"):
                fr = frames[-1] if frames else None
                node = fr[1] if fr is not None else None
                if w == "then" and fr is not None and fr[0] == "if" and fr[3] == "cond":
                    fr[3], st["cur"] = "body", node.branches[-1][1]
                elif w == "elif" and fr is not None and fr[0] == "if" and fr[3] == "body":
                    node.branches.append([[], []])
                    fr[3], st["cur"] = "cond", node.branches[-1][0]
                elif w == "else" and fr is not None and fr[0] == "if" and fr[3] == "body":
                    node.else_ = []
                    fr[3], st["cur"] = "else", node.else_
                elif w == "do" and fr is not None and fr[0] == "loop" and fr[3] in ("cond", "hdr"):
                    fr[3], st["cur"] = "body", node.body
                else:
                    stray()
                st["op"] = ";"
                p += len(w)
                continue
            if w in _SCLOSE:
                close(_SCLOSE[w], a + p, a + p + len(w))
                p += len(w)
                continue
            md = _SDEF_RE.match(s, p) or _SDEFKW_RE.match(s, p)
            if md and (s.startswith("function", p) or md.group(0).endswith(")")):
                st["pdef"] = md.group(1)
                p = md.end()
                continue
            break
        closers = _paren_scan(s, p, False) if p < n else []
        cmd_end = closers[0] if closers else n
        if s[p:cmd_end].strip():
            item = _SStmt(k)
            made = True
            if st["pdef"] is not None:  # `f() (( ... ))` / `f() [[ ... ]]`: the body is this command
                d = _SNode("def")
                d.name, d.body_text, d.dkind = st["pdef"], s[p:cmd_end].strip(), "compound"
                place(d)
                d.items.append(item)
                st["pdef"], st["last"] = None, d
            elif st["closed"] is not None:
                st["closed"].tail.append(item)  # a redirection or substitution on a closer: part of it
            else:
                place(item)
                st["last"] = item
        for q in closers:
            close("sub", a + q, a + q + 1)
        if not made:
            # a statement with no command of its own (a keyword, a closer, pattern words): handle() still
            # reads it (its substitutions, and the pipe producer it leaves), as before this fix
            item = _SStmt(k)
            if st["closed"] is not None:
                st["closed"].tail.append(item)
            else:
                container().append(item)
    tail = info[len(segs)][2] if len(info) > len(segs) else []
    if "&" in [x.strip() for x in tail] and st["last"] is not None:
        st["last"].bg = True
    while frames:  # not closed: the text ended inside a compound (an Edit fragment); close it here
        fr = frames.pop()
        if fr[0] == "def":
            fr[1].body_text = text[fr[4]:]
            fr[1].dkind = "brace"
    return root, st["stray"]


class _World:
    """One alternative state: working directory, variables, defined functions (name -> (body, kind)) and the
    pipe producer. The dicts are shared between forks and copied before the first change (oe/of: owned)."""
    __slots__ = ("cwd", "env", "fdefs", "prev", "oe", "of")

    def __init__(self, cwd, env, fdefs, prev, oe=True, of=False):
        self.cwd, self.env, self.fdefs, self.prev, self.oe, self.of = cwd, env, fdefs, prev, oe, of

    def fork(self):
        self.oe = self.of = False
        return _World(self.cwd, self.env, self.fdefs, self.prev, False, False)

    def peek(self):
        """A copy for a walk whose result is thrown away: this world keeps owning its dicts."""
        return _World(self.cwd, self.env, self.fdefs, self.prev, False, False)


def _loop_invariant(ws, rel):
    """The product of the keyed values seen in ws (one world per combination), or None: the worlds differ
    in something other than keyed variable values (directory, functions, pipe producer), or the product
    has more than MAX_WORLDS combinations. An unset variable is one of its values."""
    if not ws:
        return None
    w0 = ws[0]
    if any(w.cwd != w0.cwd or w.fdefs is not w0.fdefs or repr(w.prev) != repr(w0.prev) for w in ws):
        return None
    pos = "#POS" in rel
    names = set()
    for w in ws:
        names.update(k for k in w.env if k in rel or (pos and (k.isdigit() or k in _POS_NAMES)))
    _absent = object()
    dims = []
    for nm in sorted(names):
        vals, seen = [], set()
        for w in ws:
            v = w.env.get(nm, _absent)
            key = ("absent",) if v is _absent else ("v", type(v) is _DeadStr, str(v))
            if key not in seen:
                seen.add(key)
                vals.append(v)
        if len(vals) > 1:
            dims.append((nm, vals))
    total = 1
    for _nm, vals in dims:
        total *= len(vals)
        if total > MAX_WORLDS:
            return None
    out = [w0.peek()]
    for nm, vals in dims:
        nxt = []
        for w in out:
            for v in vals:
                env = dict(w.env)
                if v is _absent:
                    env.pop(nm, None)
                else:
                    env[nm] = v
                nxt.append(_World(w.cwd, env, w.fdefs, w.prev, True, False))
        out = nxt
    return out


def _fork_all(ws):
    return [w.fork() for w in ws]


_SPECIAL_NAMES = frozenset(("HOME", "CDPATH", "IFS", "PWD", "0"))  # always part of a state's identity
_POS_NAMES = frozenset(("@", "*", "#"))
_WREF_RE = re.compile(r"\$\{?[#!]?([A-Za-z_]\w*)")
_WPOS_RE = re.compile(r"\$\{?#?(?:[0-9]|[@*#](?![A-Za-z_]))")  # a positional parameter reference
_WASSIGN_RE = re.compile(r"(?:^|[\s;&|(){])([A-Za-z_]\w*)\+?=")
_WPARAM_ASSIGN_RE = re.compile(r"\$\{([A-Za-z_]\w*):?=")      # `${X:=v}` assigns X
# Statements whose words can change a verdict or a state the guard follows: their variable references are
# relevant. Every other statement (a literal external command, echo, test, ...) only reads values; it is
# still analysed in every state, but two states that differ only on names nothing sensitive reads are one.
_SENSITIVE_HEADS = (frozenset(("cd", "pushd", "popd", "eval", "trap", "source", ".", "xargs", "parallel", "ln",
                               "set", "alias", "unalias", "enable", "rmdir", "unlink", "dd", "mv", "find", "rsync",
                               "git"))
                    | RECURSIVE_CMDS | OWNERSHIP_CMDS | WRAPPERS | SHELLS)
_FUNC_NAME_RE = re.compile(r"(?:^|[\s;&|(){])(?:function[ \t]+([A-Za-z_][\w:.+-]*)|([A-Za-z_][\w:.+-]*)[ \t]*\(\s*\))")
_REL = [frozenset()]  # names relevant to the current top-level text (see _relevant_names)
_FDIV = set()         # functions defined (on some path) with a body other than find_functions() recorded
_LP = [False]         # the top-level text mentions `lastpipe`: a pipeline's last element may run in this shell
_FD_INTERN = {}       # function-definition dicts by content: equal definitions are one object (one state)


_FD_HASH = {}         # id(interned dict) -> (dict, content hash): the hash is kept up to date per definition


def _fd_hash(d):
    got = _FD_HASH.get(id(d))
    if got is not None and got[0] is d:
        return got[1]
    h = 0
    for item in d.items():
        h ^= hash(item)
    return h


def _fd_intern(d, parent=None, name=None):
    """One object per function-definition content. The content hash is built from the parent's hash
    when the dict is the parent plus one definition (O(1) instead of O(size)); equal hashes are then
    compared by content, so the result is exactly the old content interning."""
    if parent is not None:
        h = _fd_hash(parent) ^ hash((name, d[name]))
        if name in parent:
            h ^= hash((name, parent[name]))
    else:
        h = _fd_hash(d)
    bucket = _FD_INTERN.get((len(d), h))
    if bucket is not None:
        for got in bucket:
            if got == d:
                return got
    if len(_FD_HASH) > 65536:
        _FD_INTERN.clear()
        _FD_HASH.clear()
    _FD_INTERN.setdefault((len(d), h), []).append(d)
    _FD_HASH[id(d)] = (d, h)
    return d


# ---- loop-convergence narrowing (2026-11-14): which statements make a value matter ----
# A statement's reads count for the state budget (relevant names) and for the merged-value check (step()) only
# where they can reach something the guard decides on. Three shapes no longer count as a whole statement:
#   N1  a statement that is sensitive ONLY because it holds a $( ) or backtick substitution: the names the
#       SUBSTITUTION BODIES need count (the same predicate, recursively, depth-bounded); the outer reads only
#       flow into what the statement assigns (assignment edges stay whole-statement);
#   N3  a pipe producer whose consumer is a plain filter (it reads its input as data, never as code), when
#       the text cannot redefine that filter (no alias, PATH change, dynamic function name);
#   P1  a call of a known function whose body never lets a positional parameter reach a relevant place: its
#       arguments do not count (the body's own statements still count where they read the arguments).
# Everything else is unchanged. A value merged under the narrowed set that is later read by a statement that
# IS relevant still fails closed (class X, step()); an unknown shape keeps the whole-statement reading.
_NCTX = [(frozenset(), frozenset(), False)]  # (function names, functions whose arguments matter, N3 on)
_SUBST_WHOLE_RE = re.compile(r"<\(|>\(|\$\{[ \t\n|]|\$\(\(")
_SUBST_ANY_RE = re.compile(r"\$\(|`|<\(|>\(|\$\{[ \t\n|]")
_POS_IMPLICIT_RE = re.compile(r"\b(?:for|select)\s+[A-Za-z_]\w*\s*(?:;|\n|do\b)|\bgetopts\b|(?:^|[\s;&|(){])(?:source|\.)[ \t]")
_N3_OFF_RE = re.compile(r"(?:^|[;&|(){}`'\"\\]|\b(?:then|do|else|elif))[ \t]*(?:builtin[ \t]+|command[ \t]+)?['\"]?alias['\"]?(?:\s|$)"
                        r"|\balias[ \t]+(?:-\w+[ \t]+)*['\"]?[\w.:+/-]+=|expand_aliases|\bshopt\b|-o[ \t]+posix|--posix"
                        r"|POSIXLY_CORRECT|\$\{?\w+\}?[ \t]*\([ \t]*\)|\bfunction[ \t]+[$`\"']"
                        r"|\bPATH\+?=|\b(?:export|declare|typeset|local|readonly)\b[^\n;]*\bPATH\b|(?:^|[\s;&|(){])hash[ \t]"
                        r"|(?:^|[\s;&|(){])enable[ \t]|\bBASH_ENV\b|\bENV\+?=|\bcommand_not_found_handle\b", re.M)
_PLAIN_FILTERS = frozenset(("tr", "grep", "egrep", "fgrep", "wc", "head", "tail", "cut", "uniq", "sort", "sed"))
_SED_S_RE = re.compile(r"s([/|,:#@!%])((?:(?!\1)[^\\\n])*)\1((?:(?!\1)[^\\\n])*)\1([gpI0-9]*)")
_INNER_MAX_DEPTH = 3


def _plain_filter(seg, funcs):
    """The statement reads its standard input as data only: a known filter, literal words, no redirection,
    expansion or assignment, not a function name, and (sort) no compress program / (sed) one s/// command
    without the e or w flag."""
    c = seg.strip()
    if not c or re.search(r"[$`\\(){}<>&;\0\n]", c):
        return False
    try:
        ws = words_of(seg)
    except Exception:
        return False
    if not ws or ASSIGN_RE.match(ws[0]):
        return False
    head = ws[0]
    if head in funcs or head not in _PLAIN_FILTERS:
        return False
    args = ws[1:]
    if head == "sort":
        return not any(a.startswith("--co") for a in args)
    if head == "sed":
        # every script is one s/// command without the e or w flag (-e SCRIPT or the first operand)
        scripts, files, opts, i = [], [], True, 0
        while i < len(args):
            a = args[i]
            if opts and a in ("-n", "-E", "-r", "-u", "-z", "--posix"):
                pass
            elif opts and a == "-e" and i + 1 < len(args):
                scripts.append(args[i + 1])
                i += 1
            elif opts and a == "--":
                opts = False
            elif opts and a.startswith("-"):
                return False
            else:
                files.append(a)
            i += 1
        if not scripts and files:
            scripts.append(files.pop(0))
        return bool(scripts) and all(_SED_S_RE.fullmatch(x) is not None for x in scripts)
    return True


def _seg_reads(seg):
    names = set(_WREF_RE.findall(seg))
    if _WPOS_RE.search(seg):
        names.add("#POS")
    return names


def _seg_kind(seg, ws, rest, head, producer_ns, ctx):
    """'all' (every name the statement reads counts), 'inner' (only what its $( )/backtick bodies need,
    N1) or None (nothing it reads counts by itself)."""
    funcs, posrel, _n3 = ctx
    if ws is None:
        return "all"
    other = bool(rest) and (
        producer_ns or head in _SENSITIVE_HEADS or (head in funcs and head in posrel)
        or bool(INTERP_RE.fullmatch(head)) or (head == "printf" and "-v" in rest)
        or (rest[0] not in ("[", "[[") and re.search(r"[$`{}*?\[\\\0]", rest[0]) is not None))
    if other or destructive_text(seg) or _SUBST_WHOLE_RE.search(seg):
        return "all"
    if _SUBST_ANY_RE.search(seg):
        return "inner"
    return None


_NO_STDIN_HEADS = frozenset(("echo", "printf", "continue", "break", "return", "true", "false", ":", "exit"))
_CASE_PAT_RE = re.compile(r"\s*\(?(?:'[^']*'|\"[^\"\\$`]*\"|[^\s()|;&<>'\"`\\])+\)[ \t]*")


def _data_consumer(seg, funcs):
    """N3: the pipe reader reads its input as data or not at all: a plain filter (_plain_filter), or a
    command that never reads standard input (echo, printf, continue, ...) with nothing in it that could
    (a substitution, an input redirection), optionally after a case pattern `pat)` (a case header
    followed by `|` is a pattern alternation in bash, the guard's statement split cannot always tell)."""
    if _plain_filter(seg, funcs):
        return True
    m = _CASE_PAT_RE.match(seg)
    body = seg[m.end():] if m else seg
    if re.search(r"\$\(|`|<|>\(|\$\{[ \t\n|]|\0", body):
        return False
    try:
        ws = words_of(body)
    except Exception:
        return False
    if not ws or ASSIGN_RE.match(ws[0]) or ws[0] in funcs:
        return False
    return ws[0] in _NO_STDIN_HEADS


def _producer_ns(segs, k, ctx):
    """Statement k feeds a pipe whose reader may read it as code (N3: a data reader does not)."""
    if not (k + 1 < len(segs) and segs[k + 1][1] in ("|", "|&")):
        return False
    return not (ctx[2] and _data_consumer(segs[k + 1][0], ctx[0]))


_OUT_MODELLED = frozenset(("echo", "printf", "which", "type", "dirname", "basename", "realpath", "readlink", "command"))


def _output_may_read(body):
    """Can the value the guard computes for `$(body)` (_cmd_output) depend on a variable in the body?
    False only where _cmd_output returns a value that ignores the words: a compound body (CV), an empty
    one, mktemp (SV), pwd (the directory) or a command it does not model (CV)."""
    try:
        if re.search(r"[;&|\n<>()]", strip_quoted(subst_placeholders(body))):
            return False
        w = list(words_of(body))
        _a, w = split_assign(w)
        if w and w[0] == "command":
            return True
        w = strip_wrappers(w)
    except Exception:
        return True
    if not w:
        return False
    if re.search(r"[$`\0]", w[0]):
        return True
    return os.path.basename(w[0]) in _OUT_MODELLED


def _edge_names(seg, names):
    """The names an assignment in seg can take its value from: every name the statement reads, except one
    read ONLY inside top-level $( ) / backtick bodies whose computed value cannot depend on it (a subshell
    cannot assign the caller's variables; a ${ cmd; } body or a process substitution keeps every name)."""
    if not names or _SUBST_WHOLE_RE.search(seg) or ("$(" not in seg and "`" not in seg) or len(seg) > _SI_MAX_INNER:
        return names
    try:
        bodies = balanced_subst(seg)
    except Exception:
        return names
    inside = {}
    for b in bodies:
        if isinstance(b, _FunsubBody) or _output_may_read(b):
            continue
        for nm in _WREF_RE.findall(b):
            inside[nm] = inside.get(nm, 0) + 1
        if _WPOS_RE.search(b):
            inside["#POS"] = inside.get("#POS", 0) + len(_WPOS_RE.findall(b))
    if not inside:
        return names
    total = {}
    for nm in _WREF_RE.findall(seg):
        total[nm] = total.get(nm, 0) + 1
    total["#POS"] = len(_WPOS_RE.findall(seg))
    return {nm for nm in names if total.get(nm, 0) > inside.get(nm, 0)}


def _direct_rel(segs, heredocs, ctx, depth=0):
    """(names the statements of segs make relevant before the assignment closure, assignment edges).
    Raises _InnerWhole when a substitution body cannot be read within the bounds (the caller then keeps
    the whole statement)."""
    rel, edges = set(), {}
    for k, (seg, _sep) in enumerate(segs):
        names = _seg_reads(seg)
        c = clean_segment(seg)
        enames = None
        for m in _WASSIGN_RE.finditer(c):
            if enames is None:
                enames = _edge_names(seg, names)
            edges.setdefault(m.group(1), set()).update(enames)
        for m in _WPARAM_ASSIGN_RE.finditer(seg):
            edges.setdefault(m.group(1), set()).update(names)
        mf = re.match(r"(?:for|select)\s+([A-Za-z_]\w*)", c)
        if mf:
            edges.setdefault(mf.group(1), set()).update(names)
        if not names and not _SUBST_ANY_RE.search(seg):
            continue
        try:
            ws = words_of(seg)
            rest = split_assign(ws)[1] if ws else []
        except Exception:
            ws, rest = None, []
        head = os.path.basename(rest[0]) if rest else ""
        kind = _seg_kind(seg, ws, rest, head, _producer_ns(segs, k, ctx), ctx)
        if kind == "all":
            rel |= names
        elif kind == "inner":
            got = _inner_rel(seg, ctx, depth)
            if got is None:
                rel |= names
            else:
                rel |= got[0]
                for x, ys in got[1].items():
                    edges.setdefault(x, set()).update(ys)
    for hd in heredocs:
        rel |= set(_WREF_RE.findall(hd[1]))
        if _WPOS_RE.search(hd[1]):
            rel.add("#POS")
    return rel, edges


def _inner_rel(seg, ctx, depth):
    """N1: (names, edges) the substitution bodies of seg make relevant, or None (read the whole statement)."""
    if depth >= _INNER_MAX_DEPTH or len(seg) > _SI_MAX_INNER:
        return None
    names, edges = set(), {}
    try:
        for body in balanced_subst(seg):
            if isinstance(body, _FunsubBody) or "<<" in body:
                return None
            if _POS_IMPLICIT_RE.search(body):
                names.add("#POS")
            sub = segment(join_continuations(body))
            if sub[3]:
                return None
            n, e = _direct_rel(sub[0], sub[1], ctx, depth + 1)
            names |= n
            for x, ys in e.items():
                edges.setdefault(x, set()).update(ys)
    except Exception:
        return None
    return names, edges


def _closure(rel, edges):
    rel = set(rel)
    todo = list(rel)
    while todo:
        for y in edges.get(todo.pop(), ()):
            if y not in rel:
                rel.add(y)
                todo.append(y)
    return rel


def _pos_matters(body, rel, ctx):
    """P1: can an argument of a call of this body reach a relevant place?"""
    if _POS_IMPLICIT_RE.search(body) or "${!" in body or "BASH_ARGV" in body or "<<" in body:
        return True
    try:
        sub = segment(join_continuations(body))
    except Exception:
        return True
    if sub[3]:
        return True
    n, e = _direct_rel(sub[0], sub[1], ctx)
    if "#POS" in n:
        return True
    # a body name assigned (transitively) from a positional parameter that is relevant
    derived, changed = {"#POS"}, True
    while changed:
        changed = False
        for x, ys in e.items():
            if x not in derived and ys & derived:
                derived.add(x)
                changed = True
    return bool((derived - {"#POS"}) & rel)


def _relevant_names(text, segs, heredocs, defs=None):
    """Variables whose value can matter to a sensitive statement (a destructive one, a directory change, a
    command run as code, a function call whose arguments matter, a pipe producer read as code, a command
    word the guard must resolve, ...), closed under assignment. "#POS" stands for every positional
    parameter, "#OLD" for OLDPWD (only when the text can read it). The guard does not follow `${!name}`
    (always a tainted value, whatever the state) nor namerefs (a plain variable to it), so neither makes
    another name relevant to what the guard reads. Also sets _NCTX for the statement facts (_stmt_info)."""
    funcs = frozenset({a or b for a, b in _FUNC_NAME_RE.findall(text)})
    # statement text only (comments are not code); heredoc bodies may be run as code: they count too
    n3 = _N3_OFF_RE.search("\n".join([sg for sg, _ in segs] + [hd[1] for hd in heredocs])) is None
    bodies = {}
    for name, body in (defs or ()):
        bodies.setdefault(name, []).append(body)
    posrel = frozenset()
    while True:
        ctx = (funcs, posrel, n3)
        rel, edges = _direct_rel(segs, heredocs, ctx)
        if _POS_IMPLICIT_RE.search(text):
            rel.add("#POS")  # read positional parameters without naming them
        if "OLDPWD" in text or "~-" in text or re.search(r"\b(?:cd|pushd)\s+-(?:\s|$|;|&|\|)", text):
            rel.add("#OLD")
        rel |= _SPECIAL_NAMES  # always keyed: what is assigned into them is relevant too (HOME=$X; rm ~)
        if "#OLD" in rel:
            rel.add("OLDPWD")
        rel = _closure(rel, edges)
        # a function whose body the guard does not know as text (or knows twice) keeps its arguments
        new = frozenset(n for n in funcs if n not in bodies
                        or any(_pos_matters(b, rel, ctx) for b in bodies[n]))
        if new <= posrel:
            break
        posrel = posrel | new
    _NCTX[0] = (funcs, posrel, n3)
    return frozenset(rel)


def _world_key(w, rel):
    pos = "#POS" in rel
    env = tuple(sorted((k, v) for k, v in w.env.items()
                       if k in rel or (pos and (k.isdigit() or k in _POS_NAMES))))
    return (w.cwd, env, id(w.fdefs), repr(w.prev))


_LIVE_INTERN = {}
_SINFO = {}           # statement facts for liveness, by (text, producer, consumer, function names)
_RMAP = [{}]          # function name -> names its body (and what it calls) can read, for the top-level text
_RALL = [frozenset()]  # names any known function body can read (a computed command may call any of them)
_KNOWN = [frozenset()]  # function bodies the summaries were computed from
_FNAMES = [frozenset()]  # function names of the top-level text
_FDOK = {}            # id(fdefs) -> (fdefs, every body is known)
_CODE_WORDS = frozenset(("eval", "trap", "source", "alias", "xargs", "parallel", "runuser", "flock", "env",
                         "command", "builtin", "exec", "find", "watch", "timeout", "nohup", "sudo", "doas"))
_STOK_RE = re.compile(r"[A-Za-z_][\w:.+-]*")
_SDOT_RE = re.compile(r"(?:^|[\s;&|(){}`])\.[ \t]")


class _SInfo:
    __slots__ = ("reads", "sens", "strict", "calls", "comp", "defs", "kill", "flow")


class _DeadStr(str):
    """A value the states disagreed on, merged where liveness says no later statement reads it. It reads as
    UV everywhere; a SENSITIVE statement that reads it fails closed (class X, see step()): liveness is a
    precision device, never a reason to allow."""
    __slots__ = ()


_HIT = [False]  # a _DeadStr value was read while the current statement was analysed


def _dead_read(v):
    if type(v) is _DeadStr:
        _HIT[0] = True
    return v


_SI_DEPTH = [0]  # current substitution depth of the liveness facts
_SI_MAX_INNER = 8192  # substitution body length the liveness facts segment (longer: comp=True)
_SI_MAX_DEPTH = 8  # substitution nesting the liveness facts follow (deeper: conservative, comp=True)
_SI_MAX_WORDS = 65536  # statement length the liveness facts split into words (longer: ws=None, conservative)


_SEGS_CACHE = {}


def _segs_cached(text):
    """segment(text)[0] as a tuple, cached: the liveness facts of a substitution body segment the same
    text the walker segments again one level down; reading it twice per level dominated deep nesting."""
    got = _SEGS_CACHE.get(text)
    if got is None:
        if len(_SEGS_CACHE) > 256:
            _SEGS_CACHE.clear()
        got = _SEGS_CACHE[text] = tuple(segment(text)[0])
    return got


def _stmt_info(seg, producer, consumer, fnames):
    """What a statement means to liveness (PE-1/PE-5 state budget):
    reads  names written in it (quoted text and literal code strings included) plus "#POS";
    sens   the guard's verdicts or followed state can depend on it (the _relevant_names predicate);
    calls  function names it mentions (a call reads what the body reads);
    comp   it may run code the guard computes from a value (eval/trap/source/a shell of a computed string,
           a command word that is an expansion, a shell fed by a pipe): any function may run;
    defs   names it may assign from its words (assignments, declare/export/local/readonly/typeset,
           ${X:=v}, a for/select variable); kill: the names a plain all-assignment statement replaces;
    flow   break / continue / return."""
    key = (seg, producer, consumer, fnames, _NCTX[0])
    got = _SINFO.get(key)
    if got is not None:
        return got
    r = _stmt_info_uncached(seg, producer, consumer, fnames)
    if len(_SINFO) > 20000:
        _SINFO.clear()
    _SINFO[key] = r  # a result the depth cap decided is comp=True: conservative wherever it is reused
    return r


def _stmt_info_uncached(seg, producer, consumer, fnames):
    r = _SInfo()
    reads = set(_WREF_RE.findall(seg))
    if _WPOS_RE.search(seg):
        reads.add("#POS")
    c = clean_segment(seg)
    try:
        if len(seg) > _SI_MAX_WORDS:
            raise ValueError("too long for the liveness facts")
        ws = words_of(seg)
        rest = split_assign(ws)[1] if ws else []
    except Exception:
        # unknown words: sens, strict and comp all become True (a merged value it reads is class X, any
        # function may run) and no def or kill is recorded, so liveness keeps more states apart, never fewer
        ws, rest = None, None
    head = os.path.basename(rest[0]) if rest else ""
    defs, kill = set(), set()
    if ws and all(ASSIGN_RE.match(x) for x in ws):
        for x in ws:
            m = ASSIGN_RE.match(x)
            defs.add(m.group(1))
            if m.group(2):
                reads.add(m.group(1))  # X+=v reads X
            else:
                kill.add(m.group(1))
    elif head in DECLARERS:
        for x in rest[1:]:
            m = re.match(r"([A-Za-z_]\w*)(?:\[[^]]*\])?\+?(?:=|$)", x)
            if m:
                defs.add(m.group(1))
    defs.update(_WPARAM_ASSIGN_RE.findall(seg))
    mf = re.match(r"(?:for|select)\s+([A-Za-z_]\w*)", c)
    if mf:
        defs.add(mf.group(1))
    toks = set(_STOK_RE.findall(c)) | set(_STOK_RE.findall(seg))
    r.calls = frozenset(toks & fnames)
    r.sens = bool(ws is None or (rest and (
        producer or head in _SENSITIVE_HEADS or head in fnames or bool(INTERP_RE.fullmatch(head))
        or (head == "printf" and "-v" in rest)
        or (rest[0] not in ("[", "[[") and re.search(r"[$`{}*?\[\\\0]", rest[0]) is not None)))
        or destructive_text(seg) or re.search(r"\$\(|`|<\(|>\(|\$\{[ \t\n|]", seg) is not None)
    # strict: what it reads counts where it is read (step(): a merged value read here is class X); an N1
    # statement is not strict, its substitution bodies are analysed as statements of their own
    r.strict = _seg_kind(seg, ws, rest or [], head, producer, _NCTX[0]) == "all"
    r.comp = ws is None
    if rest and not r.comp:
        try:
            sw = strip_wrappers(list(rest)) or rest
        except Exception:
            sw = rest
        h = os.path.basename(sw[0])
        dyn = any(re.search(r"[$`\0]", x) for x in sw[1:])
        if re.search(r"[$`\0]", sw[0]) or re.search(r"[$`\0]", rest[0]):
            r.comp = True  # a command word that is an expansion: it may name any function
        elif h in ("eval", "trap", "source", ".", "alias"):
            r.comp = dyn or consumer or "<(" in seg
        elif h in SHELLS or h in STDIN_SHELLS:
            r.comp = (consumer or ("<<<" in seg or "<(" in seg) and "$" in seg
                      or any(re.fullmatch(r"-[A-Za-z]*c[A-Za-z]*|--(?:session-)?command\S*", x) for x in sw[1:]) and dyn)
        elif h in ("xargs", "parallel", "find", "watch"):
            r.comp = bool(toks & (SHELLS | STDIN_SHELLS | {"eval"})) and (dyn or consumer)
    if not r.comp and ("$(" in seg or "`" in seg or "<(" in seg or ">(" in seg or "${" in seg):
        if _SI_DEPTH[0] >= _SI_MAX_DEPTH or len(seg) > _SI_MAX_INNER:
            r.comp = True  # nested deeper, or longer, than the liveness facts follow: any function may run
        else:
            _SI_DEPTH[0] += 1
            try:
                for inner in balanced_subst(seg):
                    if len(inner) > _SI_MAX_INNER:
                        r.comp = True  # a body too long to segment again here: assume any function may run
                        break
                    try:
                        if any(i.comp for i in _seg_infos(_segs_cached(inner), fnames)):
                            r.comp = True
                            break
                    except Exception:
                        r.comp = True
                        break
            finally:
                _SI_DEPTH[0] -= 1
    r.reads, r.defs, r.kill = frozenset(reads), frozenset(defs), frozenset(kill)
    r.flow = _FLOW_RE.match(c) is not None
    return r


def _seg_infos(segs, fnames):
    out = []
    for k, (seg, sep) in enumerate(segs):
        producer = _producer_ns(segs, k, _NCTX[0])  # N3: a plain filter reads its input as data
        out.append(_stmt_info(seg, producer, sep in ("|", "|&"), fnames))
    return out


def _tree_defs(items, acc):
    """Function definitions (name, body text) anywhere in a structure tree."""
    for it in items:
        if isinstance(it, _SStmt):
            continue
        if it.kind == "def" and it.name:
            acc.append((it.name, it.body_text))
        for lst in [it.items, it.else_ or [], it.hdr, it.cond, it.body, it.tail]:
            _tree_defs(lst, acc)
        for c, b in it.branches:
            _tree_defs(c, acc)
            _tree_defs(b, acc)
        for b, _t in it.arms:
            _tree_defs(b, acc)
    return acc


def _func_summaries(defs, fnames, rel):
    """R(f): the names a call of f can make the guard read (the body's own text, what it calls, and every
    function's when the body runs computed code)."""
    lex, calls, comp = {}, {}, {}
    for name, body in defs:
        L = set(_WREF_RE.findall(body)) & rel
        bt = clean_segment(body)
        C = (set(_STOK_RE.findall(bt)) | set(_STOK_RE.findall(body))) & fnames
        try:
            bsegs = segment(join_continuations(body))[0]
            P = any(i.comp for i in _seg_infos(bsegs, fnames))
        except Exception:
            P = True
        lex[name] = lex.get(name, set()) | L
        calls[name] = calls.get(name, set()) | C
        comp[name] = comp.get(name, False) or P
    rall = set().union(*lex.values()) if lex else set()
    R = {n: set(lex[n]) | (rall if comp[n] else set()) for n in lex}
    changed = True
    while changed:
        changed = False
        for n in R:
            for g in calls[n]:
                add = R.get(g, set())
                if not add <= R[n]:
                    R[n] |= add
                    changed = True
    out = {n: frozenset(v) for n, v in R.items()}
    for n in fnames:  # a name with no body known here: a call runs nothing the guard reads (a body defined
        if n not in out:  # at run time switches the liveness merge off, see _fdefs_known)
            out[n] = frozenset()
    return out, frozenset(rall)


def _fdefs_known(fd):
    got = _FDOK.get(id(fd))
    if got is not None and got[0] is fd:
        return got[1]
    ok = all(v[0] in _KNOWN[0] for v in fd.values())
    if len(_FDOK) > 4096:
        _FDOK.clear()
    _FDOK[id(fd)] = (fd, ok)
    return ok


def _annotate_live(tree, infos, rel, out, keep_all):
    """Backward liveness over the structure tree (PE-1/PE-5 state budget, 2026-11-13/14). item.live (on the
    first item of every and-or list but the first in a list) and item.lout (after an item) are the relevant
    names the GUARD can still read later before a plain assignment replaces them; the walker merges states
    that differ only on other names (those become _DeadStr, see step()). A sensitive statement uses what it
    reads, what the functions it mentions read, and (computed code) what any function reads; a
    non-sensitive statement that assigns uses what it reads only when an assigned name is still live; any
    other statement uses nothing. Conservative where it is not exact: a pipeline element, a background
    list and an optional (&&/||) pipeline kill nothing; break/continue/return keep their targets' names;
    a loop keeps everything its statements use; a subshell or a definition body ends with nothing live (its
    states are dropped); `always` names (alias bodies, the special names) never die."""
    rmap, rall = _RMAP[0], _RALL[0]
    flow_targets = [frozenset(out)]

    def keep(live):
        k = frozenset((live & rel) | keep_all)
        got = _LIVE_INTERN.get(k)
        if got is None:
            if len(_LIVE_INTERN) > 4096:
                _LIVE_INTERN.clear()
            _LIVE_INTERN[k] = got = k
        return got

    def uses(r, o):
        if r.sens:
            u = set(r.reads)
            for f in r.calls:
                u |= rmap.get(f, ())
            if r.comp:
                u |= rall
            return u
        if r.defs and r.defs & (o | keep_all):  # the special names are read implicitly (~, cd, splitting)
            return set(r.reads)
        return set()

    def weak(items, acc):
        for it in items:
            if isinstance(it, _SStmt):
                r = infos[it.k]
                acc |= r.reads
                for f in r.calls:
                    acc |= rmap.get(f, ())
                if r.comp:
                    acc |= rall
                continue
            if it.kind == "def":
                acc |= rmap.get(it.name, rel)
                continue
            if it.kind == "stray":
                acc |= rel
            for lst in [it.items, it.else_ or [], it.hdr, it.cond, it.body, it.tail]:
                weak(lst, acc)
            for c, b in it.branches:
                weak(c, acc)
                weak(b, acc)
            for b, _t in it.arms:
                weak(b, acc)
        return acc

    def lv_list(items, o):
        starts = [j for j, it in enumerate(items) if j == 0 or it.op == ";"]
        live = set(o)
        for gi in range(len(starts) - 1, -1, -1):
            a = starts[gi]
            b = starts[gi + 1] if gi + 1 < len(starts) else len(items)
            live = lv_group(items[a:b], live)
            if gi:
                items[a].live = keep(live)
        return live

    def lv_group(g, o):
        pipes = [[g[0]]]
        for it in g[1:]:
            if it.op == "|":
                pipes[-1].append(it)
            else:
                pipes.append([it])
        live = set(o)
        for p in reversed(pipes[1:]):  # after && / || a pipeline may not run
            live |= lv_pipe(p, live)
        live = lv_pipe(pipes[0], live)
        if g[-1].bg:  # a background list: the state before it and the state after it are both read on
            live |= o
        return live

    def lv_pipe(elems, o):
        if len(elems) == 1:
            return lv_item(elems[0], o)
        live = set(o)
        for e in reversed(elems):  # each element may or may not leave its state (kills ignored)
            live |= lv_item(e, live)
        return live

    def lv_item(it, o):
        if isinstance(it, _SStmt):
            r = infos[it.k]
            it.lout = keep(o)
            if r.flow:
                return uses(r, o) | set(o) | set().union(*flow_targets)
            return uses(r, o) | (set(o) - r.kill) | keep_all
        if it.tail:
            o = lv_list(it.tail, o)
        it.lout = keep(o)
        kind = it.kind
        if kind == "brace":
            return lv_list(it.items, o)
        if kind == "sub":
            return set(o) | lv_list(it.items, set())
        if kind == "if":
            live = lv_list(it.else_, o) if it.else_ is not None else set(o)
            for cond, body in reversed(it.branches):
                live = lv_list(cond, lv_list(body, o) | live)
            return live
        if kind == "case":
            ins, acc = [], set(o)
            for body, term in reversed(it.arms):
                ao = (set(o) | set().union(*ins)) if term in (";&", ";;&") else set(o)
                li = lv_list(body, ao)
                ins.append(li)
                acc |= li
            return lv_list(it.hdr, acc)
        if kind == "loop":
            x = set(o) | weak(it.cond + it.body, set())
            flow_targets.append(frozenset(x))
            try:
                lv_list(it.body, x)
                lv_list(it.cond, x)
            finally:
                flow_targets.pop()
            return x
        if kind == "def":  # the body runs at a call: walked here for its findings only, its states dropped
            flow_targets.append(frozenset())
            try:
                lv_list(it.items, set())
            finally:
                flow_targets.pop()
            return set(o) | rmap.get(it.name, rel)
        return set(rel)  # a stray token

    lv_list(tree, set(out) | keep_all)


def _env_differs(a, b):
    """Two variable sets differ: a value, or whether it is a _DeadStr (a dead value never hides behind an
    equal live one)."""
    if a != b:
        return True
    return any((type(v) is _DeadStr) != (type(b[k]) is _DeadStr) for k, v in a.items())


def _merge_worlds(ws, dead=False):
    """One world standing for all of `ws`: a value they disagree on is LOST (UV), or, for a liveness merge
    (`dead`), a _DeadStr (a sensitive statement that reads it is class X). A value that is dead in one of
    them stays dead."""
    if len(ws) == 1:
        return ws[0]
    cwds = {w.cwd for w in ws}
    cwd = cwds.pop() if len(cwds) == 1 else UV
    env = {}
    for key in set().union(*(w.env for w in ws)):
        vals = [w.env.get(key, None) for w in ws]
        isdead = any(type(v) is _DeadStr for v in vals)
        uniq = set(vals)
        if len(uniq) == 1 and None not in uniq:
            env[key] = next(v for v in vals if type(v) is _DeadStr) if isdead else vals[0]
        else:
            env[key] = _DeadStr(UV) if (dead or isdead) else UV
    fdefs = ws[0].fdefs
    if any(w.fdefs is not fdefs for w in ws):
        fdefs = {}
        for key in set().union(*(w.fdefs for w in ws)):
            vals = {w.fdefs.get(key) for w in ws}
            if len(vals) == 1 and None not in vals:
                fdefs[key] = vals.pop()
        fdefs = _fd_intern(fdefs)
    return _World(cwd, env, fdefs, ws[0].prev)


_LOCAL_RE = re.compile(r"(?:^|[\s;&|(){])(?:local|declare|typeset)\b([^;&|\n]*)")


def _local_names(body):
    """Names a function body declares local (local/declare/typeset without -g): put back after a call."""
    out = set()
    for m in _LOCAL_RE.finditer(body):
        args = m.group(1)
        if any("g" in f for f in re.findall(r"(?:^|\s)-([A-Za-z]+)", args)):
            continue
        out.update(re.findall(r"(?:^|\s)([A-Za-z_]\w*)(?=[=\s]|$)", args))
    return out


def _call_results(outw, caller_env, body):
    """The states a call of a `{ }` / compound body leaves in the caller: the states its analysis ended in,
    with the caller's positional parameters and every name the body declares local put back."""
    names = _local_names(body) | {"@", "*", "#"}
    out = []
    for ow in outw:
        e = {k: v for k, v in ow.env.items() if not k.isdigit() and k not in names}
        for k, v in caller_env.items():
            if k.isdigit() or k in names:
                e[k] = v
        out.append(_World(ow.cwd, e, ow.fdefs, None, True, False))
    return out


def _lose_state(st, body):
    """The state a body leaves when the guard cannot follow it: a body that can change directory leaves it
    LOST, and every name it assigns (or reads into) is LOST."""
    if _CD_WORD_RE.search(body):
        st.cwd = UV
        st.env["OLDPWD"] = UV
    for nm in set(_WASSIGN_RE.findall(body)) | set(re.findall(
            r"(?:^|[\s;&|(){])(?:read|mapfile|readarray)\b[^;&|\n]*?\s([A-Za-z_]\w*)\s*(?=$|[;&|\n])", body)):
        st.env[nm] = UV


# Case-pattern alternation (2026-11-13, operator decision "Fix it, keep fail-closed"). In
# `case "$e" in txt|sh|bash) ...` the bars separate alternative PATTERNS, not pipeline stages; the
# segmenter used to read the bare middle word `sh` as a shell fed by a pipe (a false class U). A
# `|` is reclassified ONLY when bash grammar makes it an alternation, and everything this cannot
# prove keeps the pipe reading (fail closed):
#   - the separator run is exactly `|` (never `||` or `|&`);
#   - the text before it is ONE plain pattern word (letters, digits and `_ . * ? [ ] + - / : = @ % , ^ ~ !`;
#     no quote, `$`, backtick, backslash, paren, brace, redirection or `#`), and that word is not `esac`
#     (`case x in esac | sh` is an empty case piped into a shell);
#   - that word starts a pattern list: it shares its statement with a `case WORD in` header, or the
#     statement before it (blank and comment-only lines skipped) is a whole `case WORD in` header or ended
#     with `;;`, `;&` or `;;&` (each is a syntax error outside a case), or it directly follows another
#     alternation bar of the same list (no newline between);
#   - after the bar (spaces and tabs skipped) comes another plain pattern-word character (a newline after
#     the bar is a syntax error in a pattern list, so it stays a pipe).
# A case header that does not start its statement (`{ case`, `then case`, a one-line nested case) and a
# leading `(` before the first pattern are not recognised: those lists keep today's verdict.
CASE_ALT_SEP = "case-alt"  # plain letters: never equal to a real separator run, never a pipe
_CASE_PAT_CHARS = r"A-Za-z0-9_.*?\[\]+\-/:=@%,^~!"
_CASE_PAT_WORD = r"[" + _CASE_PAT_CHARS + r"]+"
_CASE_WORD_RE = re.compile(_CASE_PAT_WORD)
_CASE_NEXT_RE = re.compile(r"[ \t]*[" + _CASE_PAT_CHARS + r"]")
_CASE_HDR = r"[ \t]*case[ \t]+(?:\"(?:[^\"\\`]|\\.)*\"|'[^']*'|[^\s'\"`\\;&|<>()])+[ \t]+in"
_CASE_HDR_RE = re.compile(_CASE_HDR + r"[ \t]*")
_CASE_HDR_FIRST_RE = re.compile(_CASE_HDR + r"[ \t]+" + _CASE_PAT_WORD + r"[ \t]*")
_CASE_TERMINATORS = (";;", ";&", ";;&")


def _case_alternation(segs, cur_text, prev_sep, text, j):
    """True when the `|` ending `cur_text` (the next character is text[j]) separates case patterns."""
    if not _CASE_NEXT_RE.match(text, j):
        return False
    if _CASE_HDR_FIRST_RE.fullmatch(cur_text):
        # `case WORD in first|`; `case WORD in esac | sh` is an empty case piped into a shell
        return cur_text.split()[-1] != "esac"
    word = cur_text.strip(" \t")
    if not _CASE_WORD_RE.fullmatch(word) or word == "esac":
        return False
    if prev_sep == CASE_ALT_SEP:
        return True  # `...|word|`: an earlier bar of the same pattern list
    seps, k = [prev_sep], len(segs) - 1
    while k >= 0 and not segs[k][0].strip():
        seps.append(segs[k][1])
        k -= 1
    # the separators between the previous real statement and this word: newlines, plus the clause
    # terminator when it stands on a line of its own (`echo a\n  ;;\n  dash|sh)`)
    if any(s != "\n" and s not in _CASE_TERMINATORS for s in seps):
        return False
    if any(s in _CASE_TERMINATORS for s in seps):
        return True  # first pattern of the next clause
    return k >= 0 and bool(_CASE_HDR_RE.fullmatch(segs[k][0]))


# Round 2 (2026-11-13, review NO-GO F1/F2): _case_alternation() above is a narrow syntactic gate; it
# reads only the statement before the bar, so text the segmenter misreads could fake its context
# (`${x:-$(:);;#}`, `(( 1;;#))`, `$[0;;#]`, a backtick or `<(` inside `${...}` all made the segmenter
# report a `;;` that bash never sees). A bar is now labelled only when ALSO an independent, strict
# reading of the whole text up to it (_AltScan) proves bash grammar makes it a case alternation, and
# the segmenter's own split events (separators, newlines, comments) up to that bar match that reading
# one for one (_AltTrack). The reader accepts a deliberately small subset of shell; everything it does
# not model exactly STOPS it, and no bar at or after a stop is labelled. It stops on, among others:
# backticks, $' and $", $(( and $[, bare (( and every `(` that is not `name()` or `NAME=(` with plain
# words, a `${...}` holding a quote, backslash, newline or `<(`, or (outside double quotes) a `$(`;
# heredocs and here-strings, `>|`, `<>`, a newline, comment, paren or `case` inside `$(`, a comment the
# segmenter would read differently (`)#`, `\;#`), a line continuation the segmenter's join removes but
# bash keeps (inside single quotes or a comment, after `\\`), and any separator bash rejects. It also
# marks a STATE RISK at the first command that could change how LATER text is parsed (eval, source,
# `.`, enable, builtin, fc, a command word that is not a plain literal, a declaration, read or
# assignment of a BASH*/SHELLOPTS/... name, a nameref, `${NAME:=v}` of such a name, `set` with a
# computed or history/posix option, a trap on anything but EXIT); bars after it are not labelled.
# Text naming alias, shopt, BASH_ENV, BASH_COMPAT, SHELLOPTS, BASHOPTS or posix anywhere disables the
# labels altogether. Bash parses a whole top-level command (a function definition included) before it
# runs any of it, so a risk only affects text after it; a function body may therefore be labelled when
# the function is CALLED from the top-level text (not from inside eval, sh -c or a heredoc fed to a
# shell) if its definition starts before the first risk and was read completely. Only
# the top-level text and such function bodies are labelled: eval, sh -c, heredocs fed to a shell and
# command substitutions keep the pipe reading. Any internal error in this reader means "no label".
class _AltStop(Exception):
    def __init__(self, pos, why):
        Exception.__init__(self, why)
        self.pos, self.why = pos, why


_ALT_RUNS = (";", ";;", ";&", ";;&", "|", "||", "|&", "&", "&&")
_ALT_PAT_RE = re.compile(_CASE_PAT_WORD)                       # a plain case-pattern word
_ALT_CMD_RE = re.compile(r"\[|[A-Za-z0-9_./:+@%,-]+")          # a plain command word: no glob, quote or expansion
_ALT_NAME_RE = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
_ALT_FUNC_RE = re.compile(r"[A-Za-z_][\w:.-]*")
_ALT_ASSIGN_RE = re.compile(r"([A-Za-z_][A-Za-z0-9_]*)(\[[^\]\"'`$\\]*\])?\+?=")
_ALT_DENY = frozenset(("alias", "unalias", "eval", "source", ".", "shopt", "enable", "builtin", "fc"))
_ALT_DECL = frozenset(("declare", "typeset", "local", "export", "readonly"))
_ALT_NAMEARGS = frozenset(("read", "mapfile", "readarray", "unset", "getopts", "let"))
_ALT_RISK_TEXT = ("alias", "shopt", "bash_env", "bash_compat", "shellopts", "bashopts", "posix")
_ALT_OPEN_STATES = ("case_word", "case_in", "pat", "pat_bar", "for_name", "dbrack")


def _alt_risky_name(name):
    return name.startswith("BASH") or name in ("SHELLOPTS", "POSIXLY_CORRECT", "ENV", "PS0", "PS1", "PS2", "PS3",
                                                  "PS4", "PROMPT_COMMAND")


def _alt_risky_text(raw):
    return any(_alt_risky_name(x) for x in _ALT_NAME_RE.findall(raw))


class _AltScan:
    """Strict reading of shell text; see the comment above. After run(): `bars` (joined positions of
    proven alternation bars), `events` (the separator, newline and comment events segment() must report,
    in order), `cap` (joined position from which nothing is proven), `risk` (joined position of the
    first state risk, or None) and `defs` ((start, body start, body end) of each fully read function
    definition). Joined positions index the text segment() reads: the input with every
    backslash-newline removed."""

    def __init__(self, text):
        self.t, self.n = text, len(text)
        self.conts = [m.start() for m in re.finditer(r"\\\n", text)]
        self.j = text.replace("\\\n", "")
        self.genuine = set()
        self.bars_o, self.events_o, self.defs_o, self.frames = [], [], [], []
        self.risk_o = None
        self.cmd, self.args = None, []
        self.why = ""

    def J(self, p):
        return p - 2 * bisect.bisect_left(self.conts, p)

    def stop(self, p, why):
        raise _AltStop(p, why)

    def mark_risk(self, p, why):
        if self.risk_o is None:
            self.risk_o = (p, why)

    def emit(self, *ev):
        self.events_o.append(ev)

    def run(self):
        try:
            self.code()
            stop = self.frames[0][1] if self.frames else self.n  # an unclosed compound proves nothing
            self.why = "a compound command is not closed" if self.frames else ""
        except _AltStop as e:
            stop, self.why = e.pos, e.why
        bad = next((c for c in self.conts if c < stop and c not in self.genuine), None)
        if bad is not None:
            stop, self.why = bad, "a line continuation bash keeps (quote, comment or escaped backslash)"
        self.cap = self.J(stop)
        self.bars = frozenset(self.J(b) for b in self.bars_o if b < stop)
        self.events = [(e[0], self.J(e[1])) + tuple(e[2:]) for e in self.events_o if e[1] < stop]
        self.risk = self.J(self.risk_o[0]) if self.risk_o is not None and self.risk_o[0] < stop else None
        self.defs = [(self.J(s), self.J(b), self.J(e)) for s, b, e in self.defs_o if e < stop]
        return self

    # ---- characters ----
    def blank(self, p):
        """Skip spaces, tabs and line continuations (bash removes an unquoted backslash-newline)."""
        t, n = self.t, self.n
        while p < n:
            if t[p] in " \t":
                p += 1
            elif t[p] == "\\" and t.startswith("\\\n", p):
                self.genuine.add(p)
                p += 2
            else:
                break
        return p

    def prev_joined(self, p):
        q = self.J(p)
        return self.j[q - 1] if q > 0 else "\n"

    # ---- words ----
    def word(self, p, depth):
        """End of the word starting at p, its raw text (continuations removed) and whether it is plain
        (no quote, escape or expansion)."""
        t, n, start, plain = self.t, self.n, p, True
        while p < n:
            c = t[p]
            if c in " \t\n;&|()<>":
                break
            if c < " " or c == "\x7f":
                self.stop(p, "control character")
            if c == "\\":
                if p + 1 >= n:
                    self.stop(p, "backslash at the end")
                if t[p + 1] == "\n":
                    self.genuine.add(p)
                else:
                    plain = False
                p += 2
                continue
            if c == "'":
                q = t.find("'", p + 1)
                if q < 0:
                    self.stop(p, "unterminated single quote")
                plain, p = False, q + 1
                continue
            if c == '"':
                plain, p = False, self.dquote(p + 1, depth)
                continue
            if c == "`":
                self.stop(p, "backtick")
            if c == "$":
                plain, p = False, self.dollar(p, depth)
                continue
            if c == "#" and p > start and self.prev_joined(p) in " \t\n;&|(":
                self.stop(p, "a # the segmenter would read as a comment")
            p += 1
        return p, t[start:p].replace("\\\n", ""), plain

    def dquote(self, p, depth):
        t, n = self.t, self.n
        while p < n:
            c = t[p]
            if c == '"':
                return p + 1
            if c == "\\":
                if p + 1 >= n:
                    self.stop(p, "backslash at the end")
                if t[p + 1] == "\n":
                    self.genuine.add(p)
                p += 2
                continue
            if c == "`":
                self.stop(p, "backtick in double quotes")
            if c == "$":
                if t.startswith("$((", p) or t.startswith("$[", p):
                    self.stop(p, "arithmetic expansion")
                if t.startswith("$(", p):
                    p = self.cmdsub(p + 2, depth + 1, quoted=True)
                    continue
                if t.startswith("${", p):
                    p = self.param(p, True, depth)
                    continue
            elif (c < " " and c not in "\t\n") or c == "\x7f":
                self.stop(p, "control character")
            p += 1
        self.stop(p, "unterminated double quote")

    def dollar(self, p, depth):
        t = self.t
        if t.startswith("$'", p) or t.startswith('$"', p):
            self.stop(p, "$' or $\" quoting")
        if t.startswith("$((", p) or t.startswith("$[", p):
            self.stop(p, "arithmetic expansion")
        if t.startswith("$(", p):
            return self.cmdsub(p + 2, depth + 1, quoted=False)
        if t.startswith("${", p):
            return self.param(p, False, depth)
        return p + 1

    def param(self, p, quoted, depth):
        """End of the ${...} at p. Its body may hold $name, a nested ${...} and (in double quotes only)
        a $(...); anything that could give bash and the segmenter different ends stops the reader."""
        t, n, q, has_sub = self.t, self.n, p + 2, False
        if depth > 8:
            self.stop(p, "nesting too deep")
        while True:
            if q >= n:
                self.stop(p, "unterminated ${")
            c = t[q]
            if c == "}":
                break
            if c in "\"'\\`\n" or c < " " or c == "\x7f":
                self.stop(q, "quote, backslash, backtick or newline inside ${...}")
            if t.startswith("$(", q):
                if not quoted or t.startswith("$((", q):
                    self.stop(q, "$( inside an unquoted ${...}")
                q = self.cmdsub(q + 2, depth + 1, quoted=True)
                has_sub = True
                continue
            if t.startswith("${", q):
                q = self.param(q, quoted, depth + 1)
                continue
            if t.startswith("<(", q) or t.startswith(">(", q) or t.startswith("$[", q):
                self.stop(q, "process substitution or $[ inside ${...}")
            q += 1
        end = q + 1
        if not has_sub and plain_param_span(self.j, self.J(p)) != self.J(end):
            self.stop(p, "the segmenter reads this ${...} differently")
        body = t[p + 2:q]
        if "=" in body and (body.startswith("!") or _alt_risky_text(body)):
            self.mark_risk(p, "${...} assigns a name that changes parsing")
        return end

    def cmdsub(self, p, depth, quoted):
        """End of the $(...) whose content starts at p (just past `$(`). Its commands run in a subshell,
        so they are not state risks for the text around it."""
        t, n, start = self.t, self.n, p
        if depth > 8:
            self.stop(p, "nesting too deep")
        while True:
            p = self.blank(p)
            if p >= n:
                self.stop(p, "unterminated $(")
            c = t[p]
            if c == ")":
                p += 1
                break
            if c in "\n#(":
                self.stop(p, "newline, comment or paren inside $(...)")
            if c in ";&|":
                if c == "&" and t.startswith("&>", p):
                    p = self.redirect(p, depth)
                    continue
                q = p
                while q < n and t[q] in ";&|":
                    q += 1
                if t[p:q] not in _ALT_RUNS or t[p:q] in _CASE_TERMINATORS:
                    self.stop(p, "separator run inside $(...)")
                p = q
                continue
            if c in "<>":
                p = self.redirect(p, depth)
                continue
            e, raw, _plain = self.word(p, depth)
            if e == p:
                self.stop(p, "unexpected character")
            if raw in ("case", "esac"):
                self.stop(p, "case inside $(...)")
            if raw.isdigit() and e < n and t[e] in "<>":
                p = self.redirect(e, depth)
                continue
            p = e
        if quoted and matching_paren(self.j, self.J(start)) != self.J(p):
            self.stop(start, "the segmenter reads this $(...) differently")
        return p

    def redirect(self, p, depth):
        t, n = self.t, self.n
        for bad in ("<<", ">|", "<>", "<(", ">("):
            if t.startswith(bad, p):
                self.stop(p, "heredoc, here-string, >|, <> or process substitution")
        for op in ("&>>", "&>", ">>", ">&", "<&", ">", "<"):
            if t.startswith(op, p):
                p += len(op)
                break
        p = self.blank(p)
        if p >= n or t[p] in " \t\n;&|()<>#":
            self.stop(p, "redirection without a plain target")
        e, _raw, _plain = self.word(p, depth)
        if e == p:
            self.stop(p, "redirection without a target")
        return e

    def array(self, p, depth):
        """End of the compound assignment whose words start at p (just past `NAME=(`)."""
        t, n = self.t, self.n
        while True:
            p = self.blank(p)
            if p >= n:
                self.stop(p, "unterminated array")
            c = t[p]
            if c == ")":
                return p + 1
            if c in "\n#;&|<>(":
                self.stop(p, "newline, comment or operator inside an array")
            e, raw, _plain = self.word(p, depth)
            if e == p or "#" in raw:
                self.stop(p, "unexpected array word")
            p = e

    # ---- commands ----
    def end_cmd(self):
        """Mark a state risk for the command just read (its words are in self.cmd / self.args)."""
        cmd, args = self.cmd, self.args
        self.cmd, self.args = None, []
        if cmd is None:
            return
        if cmd == "trap":
            rest = [a for a in args if not (a[1] and a[0] in ("-p", "-l", "--"))]
            for raw, plain, pos in rest[1:]:
                if not plain or raw.upper() not in ("EXIT", "0", "SIGEXIT"):
                    self.mark_risk(pos, "trap on a signal that can fire while later text is parsed")
            return
        for k, (raw, plain, pos) in enumerate(args):
            if cmd in _ALT_DECL:
                if plain and raw[:1] in "-+":
                    if "n" in raw[1:]:
                        self.mark_risk(pos, "nameref")
                    continue
                m = _ALT_ASSIGN_RE.match(raw)
                if not (m or (plain and _ALT_NAME_RE.fullmatch(raw))) or _alt_risky_text(raw.split("=", 1)[0]):
                    self.mark_risk(pos, "declaration of a computed name or of a name that changes parsing")
            elif cmd in _ALT_NAMEARGS:
                if not plain or (cmd in ("mapfile", "readarray") and raw.startswith("-C")) or _alt_risky_text(raw):
                    self.mark_risk(pos, "%s with a computed name, a callback or a name that changes parsing" % cmd)
            elif cmd == "printf":
                if raw.startswith("-v") and (not plain or len(raw) > 2 and _alt_risky_text(raw) or len(raw) == 2 and (
                        k + 1 >= len(args) or not args[k + 1][1] or _alt_risky_text(args[k + 1][0]))):
                    self.mark_risk(pos, "printf -v of a computed name or of a name that changes parsing")
            elif cmd == "set":
                if not plain or raw in ("history", "histexpand", "posix") or (raw[:1] in "-+" and "H" in raw):
                    self.mark_risk(pos, "set with a computed argument or a history/posix option")
            elif cmd == "command":
                if not plain or raw in _ALT_DENY or raw in _ALT_DECL or raw in _ALT_NAMEARGS or raw in (
                        "printf", "set", "trap", "command"):
                    self.mark_risk(pos, "command with a computed or state-changing argument")

    def code(self):
        t, n = self.t, self.n
        p, st, reserved_ok, cont = 0, "start", True, False
        while True:
            p = self.blank(p)
            if p >= n:
                self.end_cmd()
                if cont or st in _ALT_OPEN_STATES:
                    self.stop(p, "text ends inside a statement")
                return
            c = t[p]
            if (c < " " and c not in "\t\n") or c == "\x7f":
                self.stop(p, "control character")
            if c == "\n":
                if st in _ALT_OPEN_STATES:
                    self.stop(p, "newline inside a statement")
                self.emit("nl", p, False)
                p += 1
                if cont:  # `a |`, `a &&` at the end of a line: the statement goes on
                    continue
                self.end_cmd()
                if st != "pat_start":
                    st, reserved_ok = "start", True
                continue
            if c == "#":
                if self.prev_joined(p) not in " \t\n;&|(":
                    self.stop(p, "a comment the segmenter would not see")
                if st in _ALT_OPEN_STATES:
                    self.stop(p, "comment inside a statement")
                self.emit("com", p, False)
                q = t.find("\n", p)
                p = n if q < 0 else q
                continue
            if c in ";&|":
                if c == "&" and t.startswith("&>", p):
                    if st not in ("start", "args", "after"):
                        self.stop(p, "redirection inside a statement")
                    p = self.redirect(p, 0)
                    reserved_ok = reserved_ok and st != "start"
                    cont = False
                    continue
                q = p
                while q < n and t[q] in ";&|":
                    q += 1
                run = t[p:q]
                if run not in _ALT_RUNS:
                    self.stop(p, "separator run bash rejects")
                if st == "pat":
                    nx = self.blank(q)
                    if run != "|" or nx >= n or not _ALT_PAT_RE.match(t, nx):
                        self.stop(p, "not a pattern alternation")
                    self.frames[-1][2].append(p)
                    self.emit("sep", p, run)
                    st, p = "pat_bar", q
                    continue
                if st == "for_list" and run == ";":
                    self.emit("sep", p, run)
                    st, reserved_ok, p = "start", True, q
                    continue
                if st not in ("start", "args", "after") or (st == "start" and run not in _CASE_TERMINATORS):
                    self.stop(p, "separator without a command")
                self.end_cmd()
                self.emit("sep", p, run)
                if run in _CASE_TERMINATORS:
                    if not self.frames or self.frames[-1][0] != "case" or self.frames[-1][3] != "body":
                        self.stop(p, "case terminator outside a case arm")
                    self.frames[-1][3] = "pat"
                    st = "pat_start"
                else:
                    st, reserved_ok, cont = "start", True, run in ("|", "||", "&&", "|&")
                p = q
                continue
            if c == ")" and st == "pat":
                fr = self.frames[-1]
                self.bars_o.extend(fr[2])
                del fr[2][:]
                fr[3] = "body"
                st, reserved_ok, p = "start", True, p + 1
                continue
            if c in "()":
                self.stop(p, "parenthesis")
            if c in "<>":
                if st not in ("start", "args", "after"):
                    self.stop(p, "redirection inside a statement")
                p = self.redirect(p, 0)
                reserved_ok = reserved_ok and st != "start"
                cont = False
                continue
            e, raw, plain = self.word(p, 0)
            if e == p:
                self.stop(p, "unexpected character")
            cont = False
            if raw.isdigit() and e < n and t[e] in "<>":
                if st not in ("start", "args", "after"):
                    self.stop(p, "redirection inside a statement")
                p = self.redirect(e, 0)
                reserved_ok = reserved_ok and st != "start"
                continue
            if raw.startswith("{") and e < n and t[e] in "<>":
                self.stop(p, "{fd} redirection")
            if st == "case_word":
                st, p = "case_in", e
            elif st == "case_in":
                if not (plain and raw == "in"):
                    self.stop(p, "case header without in")
                st, p = "pat_start", e
            elif st in ("pat_start", "pat_bar"):
                if st == "pat_start" and plain and raw == "esac":
                    self.frames.pop()
                    st, p = "after", e
                elif plain and raw != "esac" and _ALT_PAT_RE.fullmatch(raw):
                    st, p = "pat", e
                else:
                    self.stop(p, "a pattern word that is not plain")
            elif st == "for_name":
                if not (plain and _ALT_NAME_RE.fullmatch(raw)):
                    self.stop(p, "for without a plain name")
                st, p = "for_list", e
            elif st in ("for_list", "dbrack"):
                if st == "dbrack" and plain and raw == "]]":
                    st = "after"
                p = e
            elif st in ("pat", "after"):
                self.stop(p, "word where bash expects an operator")
            elif st == "args":
                self.args.append((raw, plain, p))
                if self.cmd in _ALT_DECL and e < n and t[e] == "(" and _ALT_ASSIGN_RE.fullmatch(raw):
                    e = self.array(e + 1, 0)
                p = e
            else:
                st, reserved_ok, p = self.command_start(p, e, raw, plain, reserved_ok)

    def command_start(self, p, e, raw, plain, reserved_ok):
        """A word at the start of a command: assignment, reserved word, function definition or command
        name. Returns the new (state, reserved_ok, position)."""
        t, n = self.t, self.n
        m = _ALT_ASSIGN_RE.match(raw)
        if m:
            if _alt_risky_name(m.group(1)) or (m.group(2) and ("=" in m.group(2) or _alt_risky_text(m.group(2)))):
                self.mark_risk(p, "assignment that can change how later text is parsed")
            if e < n and t[e] == "(" and m.end() == len(raw):
                e = self.array(e + 1, 0)
            return "start", False, e
        if plain and reserved_ok:
            fr = self.frames[-1][0] if self.frames else None
            if raw == "case":
                self.frames.append(["case", p, [], "head"])
                return "case_word", False, e
            if raw == "esac":
                if fr != "case" or self.frames[-1][3] != "body":
                    self.stop(p, "esac outside a case arm")
                self.frames.pop()
                return "after", False, e
            if raw == "{":
                if e < n and t[e] not in " \t\n":
                    self.stop(p, "{ not followed by a blank")
                self.frames.append(["brace", p, None, None])
                return "start", True, e
            if raw == "}":
                if fr != "brace":
                    self.stop(p, "} without its {")
                b = self.frames.pop()
                if b[2] is not None:
                    self.defs_o.append((b[2], b[3], p))
                return "after", False, e
            if raw in ("if", "while", "until"):
                self.frames.append(["if" if raw == "if" else "loop", p, None, None])
                return "start", True, e
            if raw in ("then", "elif", "else", "do"):
                if fr != ("loop" if raw == "do" else "if"):
                    self.stop(p, "%s outside its compound command" % raw)
                return "start", True, e
            if raw in ("fi", "done"):
                if fr != ("if" if raw == "fi" else "loop"):
                    self.stop(p, "%s outside its compound command" % raw)
                self.frames.pop()
                return "after", False, e
            if raw == "!":
                return "start", True, e
            if raw == "for":
                self.frames.append(["loop", p, None, None])
                return "for_name", False, e
            if raw == "[[":
                return "dbrack", False, e
            if raw in ("in", "function", "select", "coproc", "time"):
                self.stop(p, "a reserved word this reader does not model")
            q = self.blank(e)
            if _ALT_FUNC_RE.fullmatch(raw) and q < n and t[q] == "(":
                q2 = self.blank(q + 1)
                q3 = self.blank(q2 + 1) if q2 < n and t[q2] == ")" else n
                if q3 + 1 < n and t[q3] == "{" and t[q3 + 1] in " \t\n":
                    self.frames.append(["brace", p, p, q3 + 1])
                    return "start", True, q3 + 1
                self.stop(p, "a function definition this reader does not model")
        if not plain or not _ALT_CMD_RE.fullmatch(raw):
            self.mark_risk(p, "a command word that is not a plain literal")
        elif raw in _ALT_DENY:
            self.mark_risk(p, "%s can change how later text is parsed" % raw)
        self.cmd, self.args = (raw if plain else None), []
        return "args", False, e


@functools.lru_cache(maxsize=256)
def _alt_scan(text):
    """_AltScan(text).run(), or None when the reader itself fails (then no bar is labelled)."""
    try:
        return _AltScan(text).run()
    except Exception:
        return None


class _AltTrack:
    """Follows segment()'s split events against an _AltScan reading: segment() labels a bar only while
    every event so far matched, the bar is a proven alternation and it lies before `cap`."""

    def __init__(self, scan, cap):
        self.bars, self.events, self.cap = scan.bars, scan.events, cap
        self.k, self.agree = 0, True

    def note(self, *ev):
        if self.agree:
            if self.k < len(self.events) and self.events[self.k] == ev:
                self.k += 1
            else:
                self.agree = False

    def ok(self, pos):
        # Defensive (round-2 review N1, mutant RV01 equivalent): segment() notes the bar's event right before
        # it asks ok(), so while `agree` holds the latest event IS this bar. The check is kept so that ok()
        # stays correct for any other caller or call order; do not remove it on sight (§11.4.124).
        return (self.agree and pos < self.cap and pos in self.bars and self.k > 0
                and self.events[self.k - 1] == ("sep", pos, "|"))


_ALTCTX = {"off": True, "good": frozenset(), "bad": frozenset()}
# Bash runs a case arm's body only when one of its patterns matches. Each single reading misses one
# direction: `a|b) cd / ;;` then a relative delete of `home` (the body may run), and `a|b) cd /tmp/x ;;`
# run from /home then a delete of the home (the body may NOT run). Round 2 read the whole text twice for
# this; since PE-5 (2026-11-13) the structure walk keeps both states for every case arm (and for every
# other conditional), so the second reading is gone.


def _alt_root(text, raw):
    """Set up the labelling context for one top-level text (raw: before the join) and return its
    tracker, or None. Records which function bodies may be labelled when they are called."""
    _ALTCTX.update(off=True, good=frozenset(), bad=frozenset())
    low = raw.lower()
    if any(w in low for w in _ALT_RISK_TEXT):
        return None
    sc = _alt_scan(raw)
    if sc is None:
        return None
    lim = sc.cap if sc.risk is None else min(sc.cap, sc.risk)
    good, bad = set(), set()
    for start, b, e in sc.defs:
        (good if start < lim else bad).add(text[b:e])
    _ALTCTX.update(off=False, good=frozenset(good), bad=frozenset(bad))
    return _AltTrack(sc, lim)


def _alt_body(body):
    """Tracker for a called function's body, or None: the body must be the text of a definition the
    top-level reading proved, started before any state risk, and with no unproven twin."""
    if _ALTCTX["off"] or body not in _ALTCTX["good"] or body in _ALTCTX["bad"]:
        return None
    sc = _alt_scan(body)
    return None if sc is None else _AltTrack(sc, sc.cap)


_ALT_LAST_RE = re.compile(r"[ \t]*" + _CASE_PAT_WORD + r"[ \t]*\)(.*)", re.S)
_ALT_FIRST_RE = re.compile(r"(.*?)" + _CASE_PAT_WORD + r"[ \t]*", re.S)


def _alt_statement(segs, k):
    """(text, separator, pipe) to analyse for statement k of segment()'s output. A case-pattern word
    next to an alternation bar is matched, never run, so it is not analysed (text None): a pattern word
    `cd` must not move the guard's working directory (round-2 review F1). After the last pattern's `)`
    the arm body starts, and that is analysed. A shape that does not fit falls back to the pipe
    reading, the verdict before the case-alternation fix (pipe True)."""
    seg_text, sep = segs[k]
    nxt = k + 1 < len(segs) and segs[k + 1][1] == CASE_ALT_SEP
    if sep == CASE_ALT_SEP:
        if nxt:
            if _CASE_WORD_RE.fullmatch(seg_text.strip(" \t")):
                return None, sep, False
            return seg_text, "|", True
        m = _ALT_LAST_RE.fullmatch(seg_text)
        if not m:
            return seg_text, "|", True
        return (m.group(1) if m.group(1).strip() else None), sep, False
    if nxt:
        m = _ALT_FIRST_RE.fullmatch(seg_text)
        head = m.group(1) if m else None
        # Defensive (round-2 review N1, mutant RV11 equivalent): the narrow gate labels a first bar only after a
        # header that ends in `in` or a lone pattern word, so `head` already fits; kept so a shape the gate
        # might admit later still falls back to the pipe reading. Do not remove it on sight (§11.4.124).
        if head is not None and (not head or head[-1] in " \t\n") and (not head.strip() or head.split()[-1] == "in"):
            return (head if head.strip() else None), sep, False
        return seg_text, sep, True
    return seg_text, sep, False


# ---- standard input of statements inside compound commands (round 3, review C1 and PE-6) ----
# segment() returns a flat list of statements, so only a statement whose OWN separator is `|` / `|&` used to
# see the producer that feeds it. Bash gives every statement inside a compound command (`{ }`, `( )`, `if`,
# `while`, `until`, `for`, `select`, `case`, and a function body at the call) the compound's standard input
# unless the statement redirects its own. A pipe into the compound (`P | { ...; }`, `P | case ... esac`), a
# here-string / heredoc / `< <(P)` / `< file` on its closer (`} <<< S`, `esac < <(P)`, `done <<E`) and the
# input of a function call reach every statement of the body, every arm of a case (labelled alternation arms
# included) and every condition. _stdin_frames() rebuilds the compound structure of a statement list;
# _analyse() hands each statement the input of its innermost compound that has one (one rule, all kinds).
_STRUCT_TOKEN_RE = re.compile(r"\(\(|\)\)|[()]|\d*(?:<<<|<<-?|<>|<&|>&|>>|&>>?|<|>)|[^\s()<>]+")
# an unquoted `<` is an operator wherever it stands (`cat<<<S`, `sh<file`); digits before it name the descriptor
# only when they start a word of their own (`2<x`; in `a2<x` and `2>&1<x` the input is standard input)
_REDIR_IN_RE = re.compile(r"(?:(?<![\w$&<>])(\d+))?(?<![<>&])(<<<|<<-?|<>|<&|<)")
_FRAME_CLOSE = {"}": ("{",), "fi": ("if",), "done": ("while", "until", "for", "select"), "esac": ("case",),
                ")": ("(",)}


def _blank_struct(s):
    """`s` with quoted strings, `${...}`, `$(...)`, `<(...)`, `>(...)`, `$((...))` and backticks replaced by
    `_` of the same length: what is left are the words and operators that give the statement its structure,
    at the positions they have in `s`."""
    out, i, n = list(s), 0, len(s)

    def blank(a, b):
        for k in range(a, min(b, n)):
            out[k] = "_"
    while i < n:
        c = s[i]
        if c == "\\":
            blank(i, i + 2)
            i += 2
            continue
        if c == "'":
            j = s.find("'", i + 1)
            j = n if j < 0 else j + 1
            blank(i, j)
            i = j
            continue
        if c == "$" and s.startswith("$'", i):
            j = ansic_end(s, i)
            blank(i, j)
            i = j
            continue
        if s.startswith("${", i):
            j = plain_param_span(s, i)
            if j != -1:
                blank(i, j)
                i = j
                continue
        if s.startswith("$(", i) or (c in "<>" and s.startswith("(", i + 1)):
            j = matching_paren(s, i + 2)
            j = n if j == -1 else j
            blank(i, j)
            i = j
            continue
        if c == '"' or c == "`":
            j = i + 1
            while j < n and s[j] != c:
                if s[j] == "\\":
                    j += 2
                    continue
                if c == '"' and s.startswith("$(", j):
                    k = matching_paren(s, j + 2)
                    j = n if k == -1 else k
                    continue
                j += 1
            j = min(n, j + 1)
            blank(i, j)
            i = j
            continue
        i += 1
    return "".join(out)


def _input_redir(raw, blank=None, paths=True):
    """The LAST standard-input redirection in `raw` (bash applies them left to right, the last one wins):
    ("here", text from `<<<` on), ("heredoc",), ("psub", body of `< <(...)`), ("file",) for `< file`, `<>`
    and `<&-`, ("fd",) for `<&N` (another descriptor: unknown content); `<&0` changes nothing and is
    skipped. None when there is none. Only file descriptor 0 counts (`2<x` is not standard input).
    paths=False (the reading of a CONSUMER, a shell that runs what it reads): `< path` and `<> path` are skipped
    like `<&0`, because a path may name the standard input the command already has (`/dev/stdin`, `/dev/fd/0`,
    `/proc/self/fd/0`, or a symlink to one, which the text cannot rule out): `P | sh < /dev/stdin` runs P, and
    `sh <<< S < /dev/stdin` runs S (round 3, PE-20). A regular script file is still not scanned (as before)."""
    if "<" not in raw:
        return None
    if blank is None:
        blank = _blank_struct(raw)
    if "<" not in blank:
        return None
    last = None
    for m in _REDIR_IN_RE.finditer(blank):
        if (m.group(1) or "0") != "0":
            continue
        op = m.group(2)
        if op == "<<<":
            last = ("here", raw[m.start(2):])
        elif op.startswith("<<"):
            last = ("heredoc",)
        elif op == "<":
            k = m.end(2)
            while k < len(raw) and raw[k] in " \t":
                k += 1
            if raw.startswith("<(", k):
                j = matching_paren(raw, k + 2)
                last = ("psub", raw[k + 2:(len(raw) if j == -1 else j - 1)])
            elif paths:
                last = ("file",)
        elif op == "<&":
            arg = raw[m.end(2):].lstrip(" \t")
            if re.match(r"0(?![0-9A-Za-z_])", arg):
                continue  # `<&0`: standard input stays what it was
            last = ("file",) if arg.startswith("-") else ("fd",)
        elif paths:
            last = ("file",)  # `<> path`
    return last


def _skip_case_pattern(toks, i):
    """Index after a case pattern `(? word... )` that starts at toks[i], or None when there is none."""
    j = i + 1 if i < len(toks) and toks[i][0] == "(" else i
    k = j
    while k < len(toks) and toks[k][0] not in ("(", ")", "((", "))"):
        k += 1
    if k > j and k < len(toks) and toks[k][0] == ")" and toks[j][0] != "esac":
        return k + 1
    return None


@functools.lru_cache(maxsize=256)
def _stdin_frames(segs):
    """The compound commands of a statement list (segs: tuple of (text, separator)). Returns (frames, enc,
    cuts): frames[f] = [kind, open index, close index or None, lead, fdef, closer redirection, separator of
    the opening statement, opened before a command word]; enc[k] = ids of the frames that enclose statement
    k, outermost first; cuts[k] = offset in segs[k] where statement k ends because a compound closer with an
    input redirection follows it in the same text (`sh ) <<< S`: the here-string is the subshell's, not
    sh's), else None. `lead`: the frame is the first one its statement opens before any command word, so a
    pipe into that statement feeds it; `fdef`: a function body (it runs at the call, with the caller's
    input, never here)."""
    frames, stack, enc, cuts = [], [], [], []
    st = {"k": 0, "sep": "", "cmd": False, "fdef": False, "opened": 0, "here": None}

    def push(kind):
        frames.append([kind, st["k"], None, not st["cmd"] and st["opened"] == 0, st["fdef"], None, st["sep"],
                       not st["cmd"]])
        st["opened"] += 1
        st["fdef"] = False
        stack.append(len(frames) - 1)
        st["here"].append(len(frames) - 1)

    def pop(tok, raw, blank, end):
        want = _FRAME_CLOSE[tok]
        for d in range(len(stack) - 1, -1, -1):
            if frames[stack[d]][0] in want:
                fid = stack[d]
                frames[fid][5] = _input_redir(raw[end:], blank[end:], paths=False)  # read by consumers only
                for x in stack[d:]:
                    frames[x][2] = st["k"]
                del stack[d:]
                return fid
        return None

    for k, (raw, sep) in enumerate(segs):
        blank = _blank_struct(raw)
        toks = [(m.group(0), m.end()) for m in _STRUCT_TOKEN_RE.finditer(blank)]
        st.update(k=k, sep=sep, cmd=False, fdef=False, opened=0, here=list(stack))
        start, closed, i, cut = True, False, 0, None
        if stack and frames[stack[-1]][0] == "case":
            j = _skip_case_pattern(toks, 0)  # a clause starts with its pattern: `b)`, `(b)`, `x|y)` (split)
            if j is not None:
                i = j
            elif toks and toks[0][0] == "(":
                i = len(toks)  # `(a|`: a pattern list that a bar continues, never a subshell
        while i < len(toks):
            tok, end = toks[i]
            i += 1
            if not start:
                if tok == ")" or (closed and tok in _FRAME_CLOSE):
                    fid = pop(tok, raw, blank, end)  # `sh )` ends a subshell; `} }`, `done )` close two
                    # the cut asks for ANY input redirection: a path counts here though f[5] skips it (PE-20)
                    if (cut is None and not closed and fid is not None
                            and _input_redir(raw[end:], blank[end:]) is not None
                            and (frames[fid][1] < k or frames[fid][7])):
                        cut = end - len(tok)  # `sh ) <<< S` (not an array `a=(x) <<< S`)
                elif tok == "(" and not closed:
                    push("(")  # an array `a=(`, a nested `( (`: kept balanced with its `)`
                continue
            if tok in ("!", "then", "do", "else", "elif"):
                continue
            if tok == "time":
                if i < len(toks) and toks[i][0] == "-p":
                    i += 1
                continue
            if tok in ("if", "while", "until", "{", "("):
                push(tok)
                continue
            if tok in ("for", "select"):
                push(tok)
                while i < len(toks) and toks[i][0] != "do":
                    i += 1  # `NAME in words` / `((init; test; step))` is no command
                continue
            if tok == "case":
                push("case")
                while i < len(toks) and toks[i][0] != "in":
                    i += 1
                j = _skip_case_pattern(toks, i + 1)
                if j is None and i + 1 < len(toks) and toks[i + 1][0] == "(":
                    j = len(toks)  # `case x in (a|`: the pattern list goes on after the bar
                i = j if j is not None else i + 1
                continue
            if tok in _FRAME_CLOSE:
                pop(tok, raw, blank, end)
                start, closed = False, True
                continue
            if tok == "((":
                while i < len(toks) and toks[i][0] != "))":
                    i += 1  # an arithmetic command, not a subshell
                i += 1
                start, st["cmd"] = False, True
                continue
            if tok == "function" and i < len(toks):
                i += 1
                if i + 1 < len(toks) and toks[i][0] == "(" and toks[i + 1][0] == ")":
                    i += 2
                st["fdef"] = True
                continue
            if i + 1 < len(toks) and toks[i][0] == "(" and toks[i + 1][0] == ")" \
                    and re.fullmatch(r"[A-Za-z_][\w:.-]*", tok):
                i += 2
                st["fdef"] = True
                continue
            start, st["cmd"] = False, True
        enc.append(tuple(st["here"]))
        cuts.append(cut)
    return frames, enc, cuts


def segment(text, alt=None, info=None):
    """Statements of `text` as [(text, separator before it)], heredocs, comments and problems. `info`, when
    a list, receives (start, end, separators) for each statement returned: its span in `text` and every
    separator since the previous statement returned (an empty statement, e.g. before `;;`, is dropped from
    the list but its separator is kept here); the last entry is (None, None, separators after the last one)."""
    segs, heredocs, comments, problems = [], [], [], []
    i, n = 0, len(text)
    cur, quote, pending, prev_sep = [], None, [], "\n"
    sub, bt = 0, False
    # PE-4 (2026-11-13): paren kinds, to tell a `)` that closes a substitution (`$(x)#y` is one word) from
    # one that ends a subshell, a case pattern or an arithmetic command (a `#` after it starts a comment)
    pk, closed_subst = [], False
    starts, seg_start = [], 0
    while i < n:
        c = text[i]
        if quote:
            if quote == '"' and text.startswith("${", i):
                j = param_span_full(text, i)
                if j == -1:
                    j = plain_param_span(text, i)
                if j != -1:
                    cur.append(text[i:j])
                    i = j
                    continue
            if quote == '"' and c == "$" and text.startswith("$(", i):
                # a substitution inside double quotes is its own quoting context: `"$(echo "it's")"`
                # is valid bash. Copy the whole span verbatim (its body is analysed separately).
                if text.startswith("$((", i):
                    j, kind = arith_span(text, i)
                    if kind == "arith":
                        cur.append(text[i:j])
                        i = j
                        continue
                    if kind == "open":
                        problems.append("unterminated $(( arithmetic")
                        cur.append(text[i:])
                        i = n
                        continue
                j = matching_paren(text, i + 2)
                if j == -1:
                    problems.append("unterminated $( / <( / >(")
                    cur.append(text[i:])
                    i = n
                    continue
                cur.append(text[i:j])
                i = j
                continue
            if quote == '"' and c == "`":
                j = i + 1
                while j < n and text[j] != "`":
                    j += 2 if text[j] == "\\" else 1
                if j >= n:
                    problems.append("unterminated backtick")
                    cur.append(text[i:])
                    i = n
                    continue
                cur.append(text[i:j + 1])
                i = j + 1
                continue
            cur.append(c)
            if c == "\\" and quote in ('"', "$'") and i + 1 < n:
                cur.append(text[i + 1])
                i += 2
                continue
            if (quote == '"' and c == '"') or (quote in ("'", "$'") and c == "'"):
                quote = None
            i += 1
            continue
        if c == "\\" and i + 1 < n:
            cur.append(c)
            cur.append(text[i + 1])
            i += 2
            continue
        if text.startswith("${", i):
            # PE-4: the whole expansion is one unit, also when it holds a substitution, a backtick or a
            # bash 5.3 `${ cmd; }` (their bodies are analysed separately); `;;#` inside it is no separator
            j = param_span_full(text, i)
            if j == -1:
                j = plain_param_span(text, i)
            if j != -1:
                cur.append(text[i:j])
                closed_subst = True
                i = j
                continue
        if c == "$" and text.startswith("$'", i):
            quote = "$'"
            cur.append("$'")
            i += 2
            continue
        if c in "'\"":
            quote = c
            cur.append(c)
            i += 1
            continue
        if c == "`":
            bt = not bt
            cur.append(c)
            i += 1
            continue
        if text.startswith("$((", i):
            j, kind = arith_span(text, i)
            if kind != "cmdsub":
                if kind == "open":
                    problems.append("unterminated $(( arithmetic")
                cur.append(text[i:j])
                closed_subst = True
                i = j
                continue
            # `$((cmd) )`: not arithmetic, bash reads `$(` followed by a subshell: fall through
        if text.startswith("$(", i) or (c in "<>" and text.startswith("(", i + 1)):
            sub += 1
            pk.append("s")
            cur.append(text[i:i + 2])
            i += 2
            continue
        if c == "(" and text.startswith("((", i) and _bare_arith_pos("".join(cur)):
            # PE-4: an arithmetic command `(( ... ))` (bare, or after for/if/while/!): its text is no code,
            # so `;;` and `#` inside it neither split nor comment. Not arithmetic (`((cd /x) ; y)`): two parens.
            if _ARITH_WORK[0] >= ARITH_SCAN_LIMIT:
                problems.append("arithmetic scan limit reached")
            else:
                j, kind = _arith_from(text, i + 2)
                _ARITH_WORK[0] += j - i
                if kind == "arith":
                    cur.append(text[i:j])
                    closed_subst = False  # `))` ends a command: a `#` after it starts a comment
                    i = j
                    continue
        if c == "(":
            pk.append("p")
        elif c == ")":
            closed_subst = (pk.pop() if pk else "p") == "s"
        if sub and c == "(":
            sub += 1
        elif sub and c == ")":
            sub -= 1
        if c == "#" and (not cur or cur[-1] in " \t\n;&|(<>" or (cur[-1] == ")" and not closed_subst)):
            if alt is not None:
                alt.note("com", i, bool(sub or bt))
            j = text.find("\n", i)
            end = n if j == -1 else j
            comments.append((text[i:end], bool(sub or bt)))
            i = end
            continue
        if c == "<" and text.startswith("<<<", i):
            cur.append("<<<")
            i += 3
            continue
        if c == "<" and text.startswith("<<", i):
            m = HEREDOC_RE.match(text, i)
            if m:
                delim = m.group(2) if m.group(2) is not None else (m.group(3) if m.group(3) is not None else m.group(4))
                quoted = m.group(4) is None or m.group(0).find("\\") != -1
                # owner = the statement that holds `<<` (not the last statement on the line)
                owner = ("seg", len(segs))
                pending.append((m.group(1) == "-", delim, quoted, owner))
                cur.append(m.group(0))
                i += len(m.group(0))
                continue
        if c == "\n":
            if alt is not None:
                alt.note("nl", i, bool(sub or bt))
            seg_text = "".join(cur)
            i += 1
            body_start = i
            embedded = bool(sub or bt) and bool(pending)
            for strip, delim, quoted, owner in pending:
                body, found = [], False
                while i < n:
                    j = text.find("\n", i)
                    line = text[i:] if j == -1 else text[i:j]
                    i = n if j == -1 else j + 1
                    chk = line.lstrip("\t") if strip else line
                    if chk == delim:
                        found = True
                        break
                    body.append(line)
                if not found:
                    problems.append("unterminated heredoc <<%s" % delim)
                if not embedded:
                    heredocs.append([owner, "\n".join(body), quoted])
            pending = []
            if sub or bt:
                cur.append("\n")
                if embedded:
                    # inside $( ) / backticks: keep the heredoc (opener, body, terminator) in the
                    # substitution text, so the recursive analysis of that text sees a real
                    # top-level heredoc with its true owner statement and pipeline
                    cur.append(text[body_start:i])
                continue
            if not seg_text.strip() and prev_sep.strip() in ("||", "&&", "|", "|&"):
                cur = []
                seg_start = i
                continue  # operator at end of line continues onto the next line
            segs.append((seg_text, prev_sep))
            starts.append((seg_start, body_start - 1))
            seg_start = i
            prev_sep = "\n"
            cur = []
            continue
        if c in ";&|" and not sub and not bt:
            if c == "&" and ((cur and cur[-1] in "<>") or text.startswith("&>", i)):
                cur.append(c)
                i += 1
                continue
            j = i
            while j < n and text[j] in ";&|":
                j += 1
            run_sep = text[i:j]
            if alt is not None:
                alt.note("sep", i, run_sep)
            # a `|` that bash grammar makes a case-pattern alternation (`dash|sh|bash)`) is not a pipe:
            # the statements are split as before, only the separator type differs (and _alt_statement()
            # keeps the pattern words themselves out of the analysis). Both the narrow gate and the strict
            # whole-text reading (alt, root text and proven function bodies only) must agree.
            if run_sep == "|" and _case_alternation(segs, "".join(cur), prev_sep, text, j) \
                    and alt is not None and alt.ok(i):
                run_sep = CASE_ALT_SEP
            segs.append(("".join(cur), prev_sep))
            starts.append((seg_start, i))
            seg_start = j
            cur = []
            prev_sep = run_sep
            i = j
            continue
        cur.append(c)
        i += 1
    if quote:
        problems.append("unterminated quote")
    if sub:
        problems.append("unterminated $( / <( / >(")
    if bt:
        problems.append("unterminated backtick")
    segs.append(("".join(cur), prev_sep))
    starts.append((seg_start, n))
    # resolve each heredoc to (owner statement text, body, quoted, later stages of its pipeline)
    resolved = []
    for owner, body_h, quoted_h in heredocs:
        k = owner[1]
        otext = segs[k][0] if k < len(segs) else ""
        stages, k0, k = [], k, k + 1
        while k < len(segs) and segs[k][1].strip() in ("|", "|&"):
            stages.append(segs[k][0])
            k += 1
        if k > k0 + 1:
            # a pipeline stage that opens a compound command (`cat <<E | while read -r l; do sh; done`)
            # passes the heredoc to every statement inside it (round 3, PE-6)
            frames = _stdin_frames(tuple(segs))[0]
            for f in frames:
                if k0 < f[1] < k and f[3] and not f[4]:
                    stages.extend(segs[m][0] for m in range(f[1] + 1, len(segs) if f[2] is None else f[2] + 1))
        # a heredoc on a compound command's closer (`{ sh; } <<E`, `done <<E`, `fi <<E`, `) <<E`)
        # feeds the statements INSIDE the block: bind it to them
        first = otext.strip().split(None, 1)[0] if otext.strip() else ""
        if first in ("}", "fi", "done", "esac", ")") or otext.strip().startswith(")"):
            opener_found = False
            for j in range(k0 - 1, max(-1, k0 - 401), -1):
                stages.append(segs[j][0])
                if re.match(r"^\s*(?:\{|\(|if\b|while\b|until\b|for\b|case\b|select\b)", segs[j][0]):
                    opener_found = True
                    break
            if not opener_found:
                stages.append("bash")  # block opener not found: fail closed, treat the body as shell input
        resolved.append((otext, body_h, quoted_h, stages))
    heredocs = resolved
    if info is not None:
        seps = []
        for (seg_text, sep), (a, b) in zip(segs, starts):
            seps.append(sep)
            if seg_text.strip():
                info.append((a, b, seps))
                seps = []
        info.append((None, None, seps))
    return [s for s in segs if s[0].strip()], heredocs, comments, problems


def destructive_text(t):
    """A destructive verb anywhere in `t`, also when obfuscated by backslashes or quotes (r\\m, 'r'm)."""
    return bool(DESTRUCT_RE.search(t) or DESTRUCT_RE.search(re.sub(r"[\\'\"]", "", t)))


def _bt_unescape(body):
    """Inside backticks bash removes the backslash before `, $ and \\ before parsing the body, so
    an escaped backtick is a NESTED substitution, not the end of this one."""
    return re.sub(r"\\([`$\\])", r"\1", body)


def balanced_subst(text):
    return [b for b, _out in _balanced_subst_cached(text)]


def balanced_subst_kinds(text):
    """(body, writer-fed) pairs: writer-fed is True for `>(...)`, whose standard input is what the outer
    command writes into it; a `$(...)`, backtick or `<(...)` body reads the outer statement's input."""
    return list(_balanced_subst_cached(text))


class _FunsubBody(str):
    """A body balanced_subst() found in a bash 5.3 `${ cmd; }` / `${| cmd; }`: unlike $( ), it runs in the
    CURRENT shell, so the caller adopts the state it leaves (PE-5, 2026-11-13)."""
    __slots__ = ()


ARITH_SCAN_LIMIT = 2_000_000  # characters arith_span may scan in one run; past it a `$((` is
_ARITH_WORK = [0]  # read as `$(` + subshell, so more text is analysed as code, never less


@functools.lru_cache(maxsize=_SEG_CACHE)
def _balanced_subst_cached(text):
    """Bodies of $(...), <(...), >(...), backticks and bash 5.3 ${ cmd; } / ${| cmd; } that are live (not
    single-quoted)."""
    out, i, n = [], 0, len(text)
    sq = dq = False
    while i < n:
        c = text[i]
        if sq:
            if c == "'":
                sq = False
            i += 1
            continue
        if c == "\\":
            i += 2
            continue
        if c == "'" and not dq:
            sq = True
            i += 1
            continue
        if c == '"':
            dq = not dq
            i += 1
            continue
        if not dq and c == "$" and text.startswith("$'", i):
            i = ansic_end(text, i)
            continue
        if text.startswith("${", i) and i + 2 < n and text[i + 2] in " \t\n|":
            # PE-4: a bash 5.3 `${ cmd; }` runs `cmd` (in this shell); older bash rejects it as a bad
            # substitution, so reading it as code is never less safe
            e = funsub_end(text, i)
            b = i + 3 if text[i + 2] == "|" else i + 2
            if b < n and text[b] in " \t\n":
                b += 1
            out.append((_FunsubBody(text[b:(e - 1) if e != -1 else n]), False))  # PE-1/PE-5: runs in THIS shell
            if e == -1:
                break
            i = e
            continue
        if text.startswith("$((", i) and _ARITH_WORK[0] < ARITH_SCAN_LIMIT:
            e, kind = arith_span(text, i)
            _ARITH_WORK[0] += e - i  # bounded per run: 200 KB of '$((' is otherwise quadratic
            if kind != "cmdsub":
                # arithmetic is NOT code: `a * b / 2` names no command and no path. Only the command
                # substitutions inside it run, so scanning continues inside the span, where the
                # `$(` and backtick branches below pick them up (a nested `$((` is handled again).
                i += 3
                continue
        if text.startswith("$(", i) or (not dq and c in "<>" and text.startswith("(", i + 1)):
            start = i + 2
            k = matching_paren(text, start)
            if k == -1:
                out.append((text[start:], c == ">"))
                break
            out.append((text[start:k - 1], c == ">"))
            i = k
            continue
        if c == "`":
            j = i + 1
            while j < n and text[j] != "`":
                j += 2 if text[j] == "\\" else 1
            if j >= n:
                out.append((_bt_unescape(text[i + 1:]), False))
                break
            out.append((_bt_unescape(text[i + 1:j]), False))
            i = j + 1
            continue
        i += 1
    return out


_FUNC_DEF_RE = re.compile(
    r"(?:^|[\s;&|(){])(?:function\s+)?([A-Za-z_][\w:.-]*)\s*\(\)\s*\{"
    r"|(?:^|[\s;&|(){])function\s+([A-Za-z_][\w:.-]*)\s*\{")


def find_functions(text):
    out = {}
    qs = _QuoteScan(text)  # one forward scan for all matches: linear, not O(n*m)
    for m in _FUNC_DEF_RE.finditer(text):
        name = m.group(1) or m.group(2)
        start, depth, i, n, q = m.end(), 1, m.end(), len(text), None
        while i < n and depth:
            c = text[i]
            if q:
                if c == "\\" and q == '"':
                    i += 2
                    continue
                if c == q:
                    q = None
            elif c == "\\":
                i += 2  # an escaped quote or brace is literal
                continue
            elif c == "#" and (i == start or text[i - 1] in " \t\n;"):
                j = text.find("\n", i)  # a comment: an apostrophe in it opens no string
                i = n if j < 0 else j
                continue
            elif c in "'\"":
                q = c
            elif c == "{":
                depth += 1
            elif c == "}":
                depth -= 1
            i += 1
        body = text[start:i - 1] if depth == 0 else text[start:]
        if qs.inside(m.start(0) + (1 if text[m.start(0)] in " \t\n;&|(){" else 0)) and segment(body)[3]:
            # a "definition" spelled inside quoted text (a sed expression, a
            # mutation spec) whose body does not even parse is data, not code:
            # recording it would report valid bash as unparseable (class X,
            # review round 4 I1-r4). A quoted body that DOES parse is kept,
            # so eval 'f(){ rm -rf ~; }'; f stays resolved.
            continue
        out[name] = body
    return out


class _QuoteScan:
    """Quote state of ``text`` at increasing positions, from ONE forward scan
    (comments and escapes honoured). Queries must not go backwards; a query
    at a smaller position restarts the scan, so it is still correct."""

    def __init__(self, text):
        self.text, self.i, self.q, self.comment_end = text, 0, None, -1

    def inside(self, pos):
        if pos < self.i:
            self.i, self.q, self.comment_end = 0, None, -1
        text = self.text
        while self.i < pos:
            if self.comment_end > self.i:
                if self.comment_end >= pos:
                    return True  # pos lies inside a comment
                self.i = self.comment_end
                continue
            c, i, q = text[self.i], self.i, self.q
            if q == "'":
                if c == "'":
                    self.q = None
            elif q == '"':
                if c == "\\":
                    self.i += 2
                    continue
                if c == '"':
                    self.q = None
            elif c == "\\":
                self.i += 2
                continue
            elif c == "#" and (i == 0 or text[i - 1] in " \t\n;"):
                j = text.find("\n", i)
                self.comment_end = len(text) if j < 0 else j
                if self.comment_end >= pos:
                    return True
                continue
            elif c in "'\"":
                self.q = c
            self.i += 1
        return self.q is not None


def _in_quotes(text, pos):
    """True when text[pos] lies inside a single- or double-quoted string."""
    return _QuoteScan(text).inside(pos)


# --------------------------------------------------------------------------
# Words
# --------------------------------------------------------------------------
CASE_RE = re.compile(r"^\s*case\b.*?\bin\b\s+\(?[^\s()]*\)\s*")  # `(b)`: a pattern may start with `(`
ARM_RE = re.compile(r"^\s*[\w*?\[\]|.\-'\"]+\)\s+")
FUNC_RE = re.compile(r"^\s*(?:function\s+)?[A-Za-z_][\w:.-]*\s*\(\)\s*")
FUNCKW_RE = re.compile(r"^\s*function\s+[A-Za-z_][\w:.-]*\s*")
LEAD_RE = re.compile(r"^\s*(?:\(+|\{\s|\}\s*|!\s|(?:if|then|else|elif|do|while|until|fi|done|esac)\b\s*)")
_ANSI_RE = re.compile(r"\$'((?:[^'\\]|\\.)*)'", re.S)
_ARRAY_RE = re.compile(r"(?<![\w$])([A-Za-z_]\w*)=\(([^()]*)\)")
_IFS_RE = re.compile(r"\$\{IFS\}|\$IFS(?![A-Za-z0-9_])")


@functools.lru_cache(maxsize=_SEG_CACHE)
def clean_segment(seg):
    s = seg.strip()
    for _ in range(16):
        before = s
        for rx in (CASE_RE, ARM_RE, FUNC_RE, FUNCKW_RE, LEAD_RE):
            s = rx.sub("", s, 1)
        s = s.strip()
        if s == before:
            break
    while s.endswith(")") and s.count(")") > s.count("("):
        s = s[:-1].rstrip()
    return s


def decode_ansic(s):
    def rep(m):
        try:
            val = m.group(1).encode("latin-1", "backslashreplace").decode("unicode_escape")
        except Exception:
            val = m.group(1)
        return shlex.quote(val)
    return _ANSI_RE.sub(rep, s)


def arrays_flat(s):
    def rep(m):
        try:
            items = shlex.split(m.group(2))
        except ValueError:
            items = m.group(2).split()
        return m.group(1) + "=" + shlex.quote(ARRAY_TAG + ARRAY_SEP.join(items))
    return _ARRAY_RE.sub(rep, s)


def strip_quoted(s):
    return re.sub(r"\$'(?:[^'\\]|\\.)*'|'[^']*'|\"(?:[^\"\\]|\\.)*\"", "", s)


def words_of(seg):
    return list(_words_of_cached(seg)[0])


def split_set(seg):
    """Words of `seg` that contain an UNQUOTED variable or command expansion: bash word-splits their
    value, so `D="/tmp/x /home"; rm -rf $D` deletes two paths. (Quote information is lost by shlex,
    so a word that is unquoted ANYWHERE in the segment counts: fewer missed splits, never fewer checks.)"""
    return _words_of_cached(seg)[1]


_UNQ_MARK = "\x05"


def mark_unquoted(s):
    """Insert a sentinel before every `$` / command-substitution placeholder that sits outside quotes."""
    if "$" not in s and "\0E" not in s:
        return s
    out, i, n, sq, dq = [], 0, len(s), False, False
    while i < n:
        c = s[i]
        if c == "\\" and not sq and i + 1 < n:
            out.append(s[i:i + 2])
            i += 2
            continue
        if sq:
            if c == "'":
                sq = False
        elif dq:
            if c == '"':
                dq = False
        elif c == "'":
            sq = True
        elif c == '"':
            dq = True
        elif c == "$" and i + 1 < n and (s[i + 1].isalnum() or s[i + 1] in "_{@*"):
            out.append(_UNQ_MARK)
        elif c == "\0" and s.startswith("\0E", i):
            out.append(_UNQ_MARK)
        out.append(c)
        i += 1
    return "".join(out)


_SUBST_IDS = {}


def _ph(body):
    """A placeholder word for a live command substitution: it survives word splitting as part of ONE
    word, and expand() later replaces it with what the guard can compute about the output."""
    k = _SUBST_IDS.get(body)
    if k is None:
        k = _SUBST_IDS[body] = len(_SUBST)
        _SUBST.append(body)
    return "\0E%d\0" % k


def subst_placeholders(s):
    """Replace every live `$(...)` and backtick substitution with a placeholder, and a locale string
    `$"..."` with a plain double-quoted one. Single-quoted and ANSI-C text is literal and kept.
    Linear: an unterminated construct stops the pass (the rest is kept verbatim)."""
    if "$" not in s and "`" not in s:
        return s
    out, i, n, dq = [], 0, len(s), False
    while i < n:
        c = s[i]
        if c == "\\" and i + 1 < n:
            out.append(s[i:i + 2])
            i += 2
            continue
        if not dq and c == "'":
            j = s.find("'", i + 1)
            if j < 0:
                out.append(s[i:])
                break
            out.append(s[i:j + 1])
            i = j + 1
            continue
        if not dq and s.startswith("$'", i):
            j = ansic_end(s, i)
            out.append(s[i:j])
            i = j
            continue
        if c == '"':
            dq = not dq
            out.append(c)
            i += 1
            continue
        if not dq and s.startswith('$"', i):
            out.append('"')
            dq = True
            i += 2
            continue
        if s.startswith("$((", i):
            end, kind = arith_span(s, i)
            if kind == "arith":
                # an arithmetic expansion is ONE word whose value is a number: its operators and
                # operands (`a * b / 2`) are never command words or paths. Command substitutions
                # inside it are analysed separately (balanced_subst).
                out.append("0")
                i = end
                continue
            if kind == "open":
                out.append(s[i:])
                break
        if s.startswith("$(", i):
            j = matching_paren(s, i + 2)
            if j < 0:
                out.append(s[i:])
                break
            out.append(_ph(s[i + 2:j - 1]))
            i = j
            continue
        if c == "`":
            j = i + 1
            while j < n and s[j] != "`":
                j += 2 if s[j] == "\\" else 1
            if j >= n:
                out.append(s[i:])
                break
            out.append(_ph(_bt_unescape(s[i + 1:j])))
            i = j + 1
            continue
        out.append(c)
        i += 1
    return "".join(out)


_PSUB_WORD = "/dev/fd/63"


def psub_words(s):
    """Replace every unquoted process substitution `<(...)` / `>(...)` that starts a word with the path
    bash gives it, so it is ONE word: `sh < <(P)` reads as `sh < /dev/fd/63` (a redirection the word
    splitter drops), `diff <(a) <(b)` as two path words. Before round 3 the body leaked into the words
    (`sh < <(echo x)` gave `sh x)`), which hid a stdin shell and made words out of quoted text. The
    bodies themselves are analysed separately (balanced_subst). Linear; an unterminated one stops the pass."""
    if "<(" not in s and ">(" not in s:
        return s
    out, i, n, dq = [], 0, len(s), False
    while i < n:
        c = s[i]
        if c == "\\" and i + 1 < n:
            out.append(s[i:i + 2])
            i += 2
            continue
        if not dq and c == "'":
            j = s.find("'", i + 1)
            if j < 0:
                out.append(s[i:])
                break
            out.append(s[i:j + 1])
            i = j + 1
            continue
        if not dq and s.startswith("$'", i):
            j = ansic_end(s, i)
            out.append(s[i:j])
            i = j
            continue
        if c == '"':
            dq = not dq
        elif (not dq and c in "<>" and i + 1 < n and s[i + 1] == "("
              and (i == 0 or s[i - 1] in " \t\n;|&(")):
            j = matching_paren(s, i + 2)
            if j < 0:
                out.append(s[i:])
                break
            out.append(_PSUB_WORD)
            i = j
            continue
        out.append(c)
        i += 1
    return "".join(out)


_LONG_RUN = 512
_LONG_RUN_RE = re.compile(r"[^\s'\"\\\x02\x03]{%d,}" % _LONG_RUN)
_LONG_PH_RE = re.compile(r"\x02(\d+)\x03")


@functools.lru_cache(maxsize=_SEG_CACHE)
def _words_of_cached(seg):
    s = clean_segment(seg)
    s = psub_words(subst_placeholders(s))
    s = _IFS_RE.sub(" ", s)
    s = decode_ansic(s)
    s = arrays_flat(s)
    s = mark_unquoted(s.replace(_UNQ_MARK, "_"))
    # shlex builds each token one character at a time (quadratic on a long word: a 4 MB word took
    # minutes, so the hook would time out and the call would go through uninspected). A long run of
    # ordinary word characters is swapped for a short placeholder and restored afterwards; \x02 and
    # \x03 are reserved for the placeholder, so any in the input are neutralised first.
    longs = []
    if len(s) > _LONG_RUN:
        s = s.replace("\x02", "_").replace("\x03", "_")

        def _keep(m):
            longs.append(m.group(0))
            return "\x02%d\x03" % (len(longs) - 1)
        s = _LONG_RUN_RE.sub(_keep, s)
    try:
        raw = shlex.split(s, posix=True, comments=False)
    except ValueError:
        raw = s.split()
    if longs:
        raw = [_LONG_PH_RE.sub(lambda m: longs[int(m.group(1))], x) if "\x02" in x else x for x in raw]
    out, skip, spl = [], False, set()
    for x in raw:
        if skip:
            skip = False
            continue
        # an operator spelled as its own word takes the next word as its target (`sh <> /dev/stdin`, `sh 3<> f`,
        # `sh <& 0`: the target is no operand, round 3 PE-21); `<<` and `<<-` stay out (the heredoc pass reads them)
        if re.fullmatch(r"\d*(?:>>?|<<<|<>|<&|<|&>>?|>&)", x):
            skip = True
            continue
        if "<" in x or ">" in x:
            head = re.split(r"[<>]", x, maxsplit=1)[0]
            if head and not head.isdigit():
                out.append(head.replace(_UNQ_MARK, ""))
            continue
        if _UNQ_MARK in x:
            spl.add(x.replace(_UNQ_MARK, ""))
            x = x.replace(_UNQ_MARK, "")
        out.append(x)
    return tuple(out), frozenset(spl)


def herestrings(seg):
    out = []
    for m in re.finditer(r"<<<\s*('[^']*'|\"(?:[^\"\\]|\\.)*\"|\S+)", seg):
        try:
            parts = shlex.split(m.group(1))
        except ValueError:
            parts = [m.group(1)]
        out.extend(parts)
    return out


def split_assign(words):
    i = 0
    while i < len(words) and ASSIGN_RE.match(words[i]):
        i += 1
    return words[:i], words[i:]


def shnorm(words):
    """Canonical spelling of the shell-string option of `su`/`runuser`/`flock`/`sg`/`script`/shells: `--command STR`,
    `--command=STR`, `--session-command[=STR]` and (for the runners that take it attached) `-cSTR` all become
    the separate pair `-c STR`, so one scan finds the string whatever spelling the caller used (F3: the option
    SPELLING is the class; each spelling missed in review round 2 was one more member of it)."""
    if not words:
        return words
    base = os.path.basename(words[0])
    out = [words[0]]
    for x in words[1:]:
        if x == "--":
            out.append(x); continue
        m = re.match(r"^(--command|--session-command)=(.*)$", x, re.S)
        if m:
            out += ["-c", m.group(2)]
        elif x in _LONG_C:
            out.append("-c")
        elif base in _C_ATTACHED and len(x) > 2 and x.startswith("-c") and not x.startswith("--"):
            out += ["-c", x[2:]]
        elif base in _C_ATTACHED and re.match(r"^-[A-Za-z]+c.+$", x, re.S) and not x.startswith("--"):
            # a cluster of flag letters ending in `c` with the string attached (`script -qcSTR`)
            m = re.match(r"^(-[A-Za-z]+)c(.+)$", x, re.S)
            out += [m.group(1), "-c", m.group(2)]
        else:
            out.append(x)
    return out


# ---- the working directory a wrapper runs its command in (fix round 4) --------------------------------------
# The effective cwd is threaded as STATE: every wrapper is assumed to KEEP the caller's cwd (nice, timeout, nohup,
# time, stdbuf, setsid, flock, ...); the options below move it to a named directory, and the wrappers/options in
# `_CWD_LOST_WRAPPERS` and `_cwd_effect` move it somewhere the guard cannot name. Anything that moves it to an
# unnameable place leaves the cwd LOST (see lost_cwd()), and a RELATIVE destructive target that could name a
# protected path from there fails closed. This replaces the earlier per-spelling table rows: the question asked
# is "where does the command run", not "which spelling did the caller use".
_CHDIR_OPTS = {"env": ("-C", "--chdir"), "sudo": ("-D", "--chdir"), "run0": ("-D", "--chdir"),
               "systemd-run": (None, "--working-directory"), "unshare": ("-w", "--wd")}
_CWD_LOST_WRAPPERS = {"pkexec", "nsenter", "chroot"}       # run in another user's home / namespace / root


_EMPTY_SPEC = {"flags": "", "args": "", "longs": {}}


def _resolve_long(spec, name):
    """getopt_long resolves a long option by any UNIQUE PREFIX (`--chd` is `--chdir`); an exact name always wins.
    None when the name is unknown or ambiguous (getopt would refuse the command line)."""
    longs = spec["longs"]
    if name in longs:
        return name
    hit = [k for k in longs if k.startswith(name)] if name else []
    return hit[0] if len(hit) == 1 else None


def take_wrapper_options(base, w):
    """The ONE decoder of a wrapper's leading options (fix round 5, review round 4 finding I-1). Reads `w` the way
    getopt does for wrapper `base` (table: WRAP_SPEC) and returns (events, rest, dashdash): `events` is a list of
    (option, argument-or-None) with the option spelled canonically (`-u`, `--chdir`), `rest` is what follows the
    options, and `dashdash` says an explicit `--` ended them. A short-option CLUSTER is read letter by letter: a
    flag letter is a flag, a letter that takes an argument takes the REST of the cluster (`-uroot`, `-Eroot`) or,
    when nothing is left, the next word (`-Eu root`), and the cluster ends there. A lone `-` is `-i` for env. An
    unknown letter or long option of a wrapper whose optstring is complete (`strict`) becomes the event
    ("?", token): the caller cannot know what it does, so the working directory is LOST, never assumed kept.
    Both `strip_wrappers` (what runs) and `_cwd_effect` (where it runs) consume these events, so the two can never
    disagree about where one option ends and the next begins."""
    spec = WRAP_SPEC.get(base, _EMPTY_SPEC)
    strict = bool(spec.get("strict"))
    ev = []
    i, n = 0, len(w)
    while i < n:
        t = w[i]
        if t == "--":
            return ev, w[i + 1:], True
        if t == "-" and base == "env":
            ev.append(("-i", None)); i += 1
            continue
        if len(t) < 2 or t[0] != "-":
            break
        i += 1
        if t.startswith("--"):
            name, eq, val = t[2:].partition("=")
            full = _resolve_long(spec, name)
            if full is None:
                if strict:
                    ev.append(("?", t))
                else:
                    ev.append((t.split("=", 1)[0], val if eq else None))
                continue
            if eq:
                ev.append(("--" + full, val))
            elif spec["longs"][full] and i < n:
                ev.append(("--" + full, w[i])); i += 1
            else:
                ev.append(("--" + full, None))
            continue
        j = 1
        while j < len(t):
            ch = t[j]
            if ch in spec["args"]:
                rest = t[j + 1:]
                if rest:
                    ev.append(("-" + ch, rest))
                elif i < n:
                    ev.append(("-" + ch, w[i])); i += 1
                else:
                    ev.append(("-" + ch, None))
                break
            if ch in spec.get("opt", ""):
                rest = t[j + 1:]
                ev.append(("-" + ch, rest or None))
                break
            if ch in spec["flags"] or (spec.get("digits") and ch.isdigit()):
                ev.append(("-" + ch, None)); j += 1
                continue
            ev.append(("?" if strict else "-" + ch, "-" + ch if strict else None)); j += 1
    return ev, w[i:], False


def _cwd_effect(base, o, arg):
    """The cwd effect of option event (`o`, `arg`) of wrapper `base`, as produced by take_wrapper_options:
    ("set", RAW_PATH), ("lost",), ("keep",) or None when the option has no effect on the working directory."""
    if o == "?":
        return ("lost",)
    ent = _CHDIR_OPTS.get(base)
    if ent and o in ent:
        return ("set", arg) if arg is not None else ("lost",)
    if base in ("run0", "systemd-run") and o in ("-p", "--property") and arg and arg.startswith("WorkingDirectory="):
        return ("set", arg.split("=", 1)[1])
    if base == "systemd-run" and o in ("-d", "--same-dir"):
        return ("keep",)
    if base == "sudo" and o in ("-i", "--login", "-R", "--chroot"):
        return ("lost",)
    if base == "runuser" and o in ("-l", "--login"):
        return ("lost",)
    if base == "unshare" and o in ("-R", "--root"):
        return ("lost",)
    return None


_DESTRUCTIVE_HEADS = {"rm", "shred", "rmdir", "unlink", "find", "rsync", "chmod", "chown", "chgrp", "mv", "dd", "git"}


def strip_wrappers(words, collect=None, cwd_eff=None):
    """Words with the wrapper commands and leading `NAME=value` assignments removed. When `collect` is a
    list, the dropped assignments (and a marker `-i` for `env -i`) are appended in order: they are the
    environment the wrapped command runs with."""
    w = list(words)
    unknown_opt = False   # a wrapper option the table does not know: its argument may be the next word
    while w:
        head = w[0]
        if ASSIGN_RE.match(head):
            if collect is not None:
                collect.append(head)
            w.pop(0)
            continue
        base = os.path.basename(head)
        if base not in WRAPPERS:
            break
        w.pop(0)
        if cwd_eff is not None and base in _CWD_LOST_WRAPPERS:
            cwd_eff.append(("lost",))
        saw_dir = False
        if base in ("runuser", "flock"):
            w = shnorm([base] + w)[1:]
            if cwd_eff is not None and base == "runuser" and any(
                    x in ("-l", "--login", "-") for x in (w[:w.index("--")] if "--" in w else w)):
                cwd_eff.append(("lost",))
            hit = _shell_string_of(base, w)
            if hit is not None:
                return ["sh", "-c", hit]
        attached_list = False
        while True:
            events, w, dashdash = take_wrapper_options(base, w)
            resplit = False
            for o, a in events:
                if o == "?":
                    unknown_opt = True
                if base == "taskset" and o in ("-c", "--cpu-list") and a:
                    attached_list = True
                if base == "env" and o in ("-i", "--ignore-environment") and collect is not None:
                    collect.append("-i")
                if base == "env" and o in ("-S", "--split-string"):
                    if a is not None:
                        try:
                            parts = shlex.split(a)
                        except ValueError:
                            parts = a.split()
                        w = parts + w
                        resplit = True
                    continue
                if cwd_eff is not None:
                    ce = _cwd_effect(base, o, a)
                    if ce:
                        saw_dir = saw_dir or ce[0] in ("set", "keep")
                        if ce[0] != "keep":
                            cwd_eff.append(ce)
            if not resplit or dashdash:
                break
        if cwd_eff is not None and base in ("run0", "systemd-run") and not saw_dir:
            cwd_eff.append(("lost",))    # runs in the service manager's directory, not the caller's
        if base == "timeout" and w and re.fullmatch(r"\d+(?:\.\d+)?[smhd]?", w[0]):
            w.pop(0)
        for _ in range(0 if attached_list else WRAP_POS.get(base, 0)):
            if w:
                w.pop(0)
    if unknown_opt:
        # An unknown option may take an argument (`env -P DIR cmd` on BSD, `sudo -a TYPE cmd`): the next word is
        # then NOT the command. Fail closed: the first later word that is a destructive command is the command
        # (a false positive for `env -P x echo rm`-style text, which is accepted: it needs an unknown option).
        for k, x in enumerate(w):
            if os.path.basename(x) in _DESTRUCTIVE_HEADS:
                return w[k:]
    return w


def _shell_string_of(base, w):
    """The `-c STR` command line of a normalised `flock`/`runuser` argument list, or None. `runuser -u USER cmd`
    wraps a command (no string); `runuser [-l] USER -c STR` and `flock [opts] FILE -c STR` / `flock -c STR FILE`
    run a shell string. The scan stops at `--`, so a `-c` that belongs to the wrapped command is never read."""
    head = []
    for x in w:
        if x == "--":
            break
        head.append(x)
    if base == "runuser" and any(x in ("-u", "--user") or x.startswith("--user=") or
                                 re.fullmatch(r"-u.+", x) for x in head):
        return None
    for k, x in enumerate(head):
        if x == "-c" and k + 1 < len(w):
            return w[k + 1]
    return None


# --------------------------------------------------------------------------
# Variables and expansion
# --------------------------------------------------------------------------
def inert_stripped(text):
    """Drop comments and single-quoted strings: a guard token there never runs."""
    out, i, n = [], 0, len(text)
    dq = False
    while i < n:
        c = text[i]
        if c == "\\" and i + 1 < n:
            out.append(text[i:i + 2]); i += 2; continue
        if not dq and c == "$" and text.startswith("$'", i):
            i = ansic_end(text, i)
            out.append("$''"); continue
        if not dq and c == "'":
            j = text.find("'", i + 1)
            i = n if j < 0 else j + 1
            out.append("''"); continue
        if c == '"':
            dq = not dq
        elif c == "#" and not dq and (i == 0 or text[i - 1] in " \t\n;&|("):
            j = text.find("\n", i)
            i = n if j < 0 else j
            continue
        out.append(c); i += 1
    return "".join(out)


_EXIT_WORDS = {"exit", "return"}  # `die` is not a builtin: an undefined one does not leave
_PRE_SAFE = {"echo", "printf", ":", "true", "logger"}
_COMPOUND = {"if", "then", "else", "elif", "fi", "while", "until", "do", "done", "case", "esac", "for",
             "select", "function", "!", "time", "coproc", "}", "{", "(", ")"}
_CONT_STRIP = re.compile(r"^(?:\{|then|else|do)\s+")


@functools.lru_cache(maxsize=64)
def live_segments(text):
    """Executable statements only, as the segmenter sees them (heredoc bodies and comments are
    already dropped; quoting is respected, so text inside a string is never a separate statement)."""
    return tuple(segment(join_continuations(text))[0])


def _plain_seps(sep):
    return sep != "" and all(ch in ";\n" for ch in sep)


def _leaves(segs, j):
    """From statement j: simple statements (separated by ';' or newline) up to a bare exit/return/die.
    Compound commands, subshells, and other operators before the exit make this False."""
    first = True
    for k in range(j, min(len(segs), j + 40)):
        seg, sep = segs[k]
        if not first and not _plain_seps(sep):
            return False
        text = seg.strip()
        if first:
            text = _CONT_STRIP.sub("", text, count=1)
        first = False
        if text in ("{", "then", "else", "do"):
            continue  # opener on its own line: the body follows
        words = text.split()
        w = words[0] if words else ""
        if w in _EXIT_WORDS:
            return True
        if not w or w in _COMPOUND or w[0] in "({":
            return False
        # a statement that runs BEFORE the exit also runs when the guard fires: it must be harmless
        if w not in _PRE_SAFE or "`" in text or "$(" in text or "<(" in text or ">(" in text or destructive_text(text):
            return False
    return False


_TEST_GENERIC = re.compile(r"^(?:(?:if|then|elif|while)\s+|\{\s*)?(\[\[|\[|test)\s+(-n|!\s+-z|-z)\s+(\"?)\$\{?([A-Za-z_]\w*|[0-9]|[@*])\}?(\"?)\s*(?:\]\]?)?\s*$")


@functools.lru_cache(maxsize=1024)
def guarded_vars(text):
    """Names of variables guarded by a real statement in `text` (computed once per text)."""
    segs = live_segments(text)
    joined = inert_stripped("".join(("" if i == 0 else sp) + sg for i, (sg, sp) in enumerate(segs)))
    names = set(re.findall(r"\$\{([A-Za-z_]\w*|[0-9]|[@*]):\?", joined))
    n = len(segs)
    for i in range(n - 1):
        m = _TEST_GENERIC.match(segs[i][0].strip())
        if not m:
            continue
        form, op, q1, name, q2 = m.groups()
        kind = "z" if op == "-z" else "n"
        # `[ -n $V ]` / `test -n $V` with an empty V is `[ -n ]`, which is TRUE: quotes are required there
        if kind == "n" and form != "[[" and not (q1 and q2):
            continue
        if kind == "n" and form != "[[" and name == "@":
            continue  # "$@" with no arguments expands to nothing: `[ -n ]` is TRUE
        nxt_sep = segs[i + 1][1].strip()
        if kind == "n" and nxt_sep == "||" and _leaves(segs, i + 1):
            names.add(name)
        elif kind == "z":
            if nxt_sep == "&&" and _leaves(segs, i + 1):
                names.add(name)
            elif _plain_seps(segs[i + 1][1]) and re.match(r"^\s*if\b", segs[i][0]) \
                    and segs[i + 1][0].strip().startswith("then") and _leaves(segs, i + 1):
                names.add(name)
    return frozenset(names)


def has_guard(var, text):
    """A guard counts only if it is a real statement: `${VAR:?}` in executable text, or a whole
    `[ -n "$V" ]` / `[ ! -z "$V" ]` statement followed by `|| <leave>`, or a whole `[ -z $V ]`
    statement followed by `&& <leave>` or `; then <leave>`. Linear, no backtracking."""
    return var in guarded_vars(text)


def _ctx_text(ctx):
    """`ctx` is the text seen so far, or the State that owns it (joined only when a guard lookup
    really needs it: joining it eagerly for every child made deep chains quadratic)."""
    return ctx if isinstance(ctx, str) else ctx.ctx


def _ctx_guards(ctx):
    """Guarded names visible in `ctx` (a State keeps them incrementally: re-segmenting the whole
    text seen so far for every assignment made deep scripts quadratic)."""
    g = getattr(ctx, "guards", None)
    return g if g is not None else guarded_vars(_ctx_text(ctx))


def var_value(name, env, ctx):
    if name in env:
        return _dead_read(env[name])
    if name == "HOME":
        return HOMEVAR
    if name == "PWD" and getattr(ctx, "cwd", None):
        return ctx.cwd
    if (name.isdigit() and name != "0") or name in ("@", "*"):
        return SV if name in _ctx_guards(ctx) else TV
    if name in ("0", "#", "?", "$", "!", "-"):
        return SV
    return SV if name in _ctx_guards(ctx) else UV


def unph(s):
    """Put the original `$(...)` text back for every placeholder (for text that is analysed again)."""
    if "\0E" not in s:
        return s
    return _PH_RE.sub(lambda m: "$(" + _SUBST[int(m.group(1))] + ")", s)


def _plain(s):
    """A marker-free value with the symbolic home replaced by the real one (for string operations)."""
    return s.replace(HOMEVAR, real_home())


def _glob_rx(pat):
    rx = fnmatch.translate(pat)
    return rx[:-2] if rx.endswith("\\Z") else rx


def _trim(s, op, pat):
    """${v#p} ${v##p} ${v%p} ${v%%p}: shell pattern removal, smallest or largest match."""
    n = len(s)
    if op == "#":
        rng = (s[i:] for i in range(0, n + 1) if fnmatch.fnmatchcase(s[:i], pat))
    elif op == "##":
        rng = (s[i:] for i in range(n, -1, -1) if fnmatch.fnmatchcase(s[:i], pat))
    elif op == "%":
        rng = (s[:i] for i in range(n, -1, -1) if fnmatch.fnmatchcase(s[i:], pat))
    else:
        rng = (s[:i] for i in range(0, n + 1) if fnmatch.fnmatchcase(s[i:], pat))
    return next(rng, s)


def _case(s, op):
    if op == "^":
        return s[:1].upper() + s[1:]
    if op == "^^":
        return s.upper()
    if op == ",":
        return s[:1].lower() + s[1:]
    if op == ",,":
        return s.lower()
    if op == "~":
        return s[:1].swapcase() + s[1:]
    return s.swapcase()


def _param(inner, env, ctx, lvl):
    """Value of `${inner}`: every operator the guard can compute is computed; one it cannot yields
    the strongest marker of what it was applied to (or CV when the operand itself is known)."""
    if re.fullmatch(r"#(?:[A-Za-z_]\w*(?:\[[^\]]*\])?|[0-9]+|[@*])", inner):
        return "1"                                   # a length is a number, never a path
    if inner.startswith("!"):
        return TV                                    # indirect expansion: any variable's value
    mm = re.match(r"([A-Za-z_]\w*|[0-9]+|[@*#?!$-])(?:\[([^\]]*)\])?(.*)$", inner, re.S)
    if not mm:
        return UV
    name, idx, op = mm.group(1), mm.group(2), mm.group(3)
    base = var_value(name, env, ctx)
    if idx is not None and idx not in ("@", "*"):
        ix = expand(idx, env, ctx, lvl)
        elems = base.split(ARRAY_SEP)
        if base in MARKERS:
            pass
        elif re.fullmatch(r"-?\d+", ix.strip()):
            k = int(ix)
            base = elems[k] if -len(elems) <= k < len(elems) else UV
        # an index the guard cannot compute: any element (each one is checked)
    if op == "":
        return base
    if op[:2] in (":?",) or op[:1] == "?":
        return SV if (base == "" or strongest(base)) else base
    dm = re.match(r"(:?[-=])(.*)$", op, re.S)
    if dm:
        dflt = expand(dm.group(2), env, ctx, lvl)
        if dflt and base in (UV, TV, CV, ""):
            if dm.group(1)[-1] == "=" and re.fullmatch(r"[A-Za-z_]\w*", name) and idx is None \
                    and isinstance(env, dict):
                env[name] = dflt  # `${X:=v}` / `${X=v}` ASSIGNS: later uses of $X see the default
            return dflt
        return base
    if op.startswith(":+") or op.startswith("+"):
        word = op[2:] if op.startswith(":+") else op[1:]
        return UV + expand(word, env, ctx, lvl)
    mk = strongest(base)
    sm = re.fullmatch(r":\s*(-?\d+|\(\s*-\d+\s*\))\s*(?::\s*(-?\d+))?\s*", op)
    if sm:
        if mk:
            return mk
        s = _plain(base)
        off = int(sm.group(1).strip("() "))
        start = max(len(s) + off, 0) if off < 0 else off
        if sm.group(2) is None:
            return s[start:]
        ln = int(sm.group(2))
        return s[start:start + ln] if ln >= 0 else s[start:len(s) + ln]
    tm = re.match(r"(##|#|%%|%)(.*)$", op, re.S)
    if tm:
        pat = expand(tm.group(2), env, ctx, lvl)
        if mk or strongest(pat):
            return mk or CV
        return _trim(_plain(base)[:4096], tm.group(1), pat)
    if op.startswith("/"):
        mode = op[1] if len(op) > 1 and op[1] in "/#%" else ""
        body = op[1 + len(mode):]
        parts = re.split(r"(?<!\\)/", body, maxsplit=1)
        pat = expand(parts[0], env, ctx, lvl)
        rep = expand(parts[1], env, ctx, lvl) if len(parts) > 1 else ""
        if mk or strongest(pat + rep):
            return mk or strongest(pat + rep)
        if pat == "":
            return _plain(base)
        rx = _glob_rx(pat)
        s = _plain(base)[:4096]
        try:
            if mode == "#":
                return re.sub("^(?:%s)" % rx, lambda m: rep, s, count=1)
            if mode == "%":
                m2 = re.search("(?:%s)$" % rx, s)
                return s[:m2.start()] + rep if m2 else s
            return re.sub(rx, lambda m: rep, s, count=0 if mode == "/" else 1)
        except re.error:
            return CV
    cm = re.fullmatch(r"(\^\^|\^|,,|,|~~|~).*", op, re.S)
    if cm:
        return mk or _case(_plain(base), cm.group(1))
    am = re.fullmatch(r"@([A-Za-z])", op)
    if am:
        if mk:
            return mk
        f = am.group(1)
        s = _plain(base)
        if f == "U":
            return s.upper()
        if f == "u":
            return s[:1].upper() + s[1:]
        if f == "L":
            return s.lower()
        if f == "E":
            try:
                return s.encode("latin-1", "backslashreplace").decode("unicode_escape")
            except Exception:
                return CV
        return CV
    return mk or CV


_ESC1 = {"n": "\n", "t": "\t", "r": "\r", "a": "\a", "b": "\b", "f": "\f", "v": "\v",
         "e": "\x1b", "E": "\x1b", "\\": "\\", "'": "'", '"': '"', "?": "?"}


def unescape_sh(t, b_mode=False):
    """Backslash escapes as `echo -e`, `printf` and `%b` read them. Returns (text, stopped_by_\\c)."""
    out, i, n = [], 0, len(t)
    while i < n:
        c = t[i]
        if c != "\\" or i + 1 >= n:
            out.append(c)
            i += 1
            continue
        d = t[i + 1]
        if d == "c":
            return "".join(out), True
        if d in _ESC1:
            out.append(_ESC1[d])
            i += 2
            continue
        if d in "01234567":
            j = i + 2 if d == "0" else i + 1
            digs = ""
            while j < n and len(digs) < 3 and t[j] in "01234567":
                digs += t[j]
                j += 1
            out.append(chr(int(digs or "0", 8) & 0xFF))
            i = j
            continue
        if d in "xuU":
            width = {"x": 2, "u": 4, "U": 8}[d]
            j, digs = i + 2, ""
            while j < n and len(digs) < width and t[j] in "0123456789abcdefABCDEF":
                digs += t[j]
                j += 1
            if digs:
                out.append(chr(int(digs, 16)))
                i = j
                continue
        out.append(c)
        i += 1
    return "".join(out), False


_PRINTF_CONV = re.compile(r"%(%|[a-zA-Z])")


def sh_printf(fmt, args):
    """What `printf FMT ARGS...` prints, or None when the format uses something this does not model
    (width, precision, flags, `%q`, `%(..)T`): the caller then treats the output as unknown."""
    if re.search(r"%[-+ #0'*.\d(]", fmt.replace("%%", "")):
        return None
    pieces, last = [], 0
    for m in _PRINTF_CONV.finditer(fmt):
        pieces.append(("lit", unescape_sh(fmt[last:m.start()])[0]))
        pieces.append(("pct", m.group(1)))
        last = m.end()
    pieces.append(("lit", unescape_sh(fmt[last:])[0]))
    convs = [p for p in pieces if p[0] == "pct" and p[1] != "%"]
    if any(c[1] not in "sbdiuxXoc" for c in convs):
        return None
    out, ai = [], 0
    while True:
        for kind, v in pieces:
            if kind == "lit":
                out.append(v)
            elif v == "%":
                out.append("%")
            else:
                a = args[ai] if ai < len(args) else None
                ai += 1
                if v == "s":
                    out.append(a or "")
                elif v == "b":
                    out.append(unescape_sh(a or "", True)[0])
                elif v == "c":
                    out.append((a or "")[:1])
                else:
                    try:
                        out.append(str(int(a, 0)) if a is not None else "0")
                    except ValueError:
                        out.append("0")
        if not convs or ai >= len(args):
            break
    return "".join(out)


def lit_output(base, args):
    """The text `echo ARGS` / `printf ARGS` writes to stdout, or None when it cannot be computed."""
    if base == "echo":
        k, interp, nl = 0, False, True
        while k < len(args) and re.fullmatch(r"-[neE]+", args[k]):
            for ch in args[k][1:]:
                if ch == "n":
                    nl = False
                elif ch == "e":
                    interp = True
                elif ch == "E":
                    interp = False
            k += 1
        text = " ".join(args[k:])
        if interp:
            text, stop = unescape_sh(text, True)
            if stop:
                return text
        return text + ("\n" if nl else "")
    k = 0
    while k < len(args) and args[k].startswith("-") and args[k] != "--":
        k += 1
    if k < len(args) and args[k] == "--":
        k += 1
    if k >= len(args):
        return ""
    return sh_printf(args[k], args[k + 1:])


def _cmd_output(body, env, ctx, lvl):
    """What `$(body)` prints, when the guard can compute it; otherwise CV (anything, maybe empty)."""
    if lvl >= 3:
        return CV
    flat = strip_quoted(subst_placeholders(body))
    if re.search(r"[;&|\n<>()]", flat):
        return CV
    w = list(words_of(body))
    _, w = split_assign(w)
    if not w:
        return ""
    if w[0] == "command" and len(w) > 2 and w[1] in ("-v", "-V"):
        return os.path.basename(expand(w[2], env, ctx, lvl + 1))
    w = strip_wrappers(w)
    if not w:
        return ""
    cmd, args = os.path.basename(w[0]), w[1:]

    def ex(a):
        return expand(tilde(a, getattr(ctx, "cwd", None)), env, ctx, lvl + 1)

    if cmd == "mktemp":
        return SV
    if cmd == "pwd":
        cwd = getattr(ctx, "cwd", None)
        return cwd if cwd else CV
    if cmd == "echo":
        while args and re.fullmatch(r"-[neE]+", args[0]):
            args = args[1:]
        return " ".join(ex(a) for a in args)
    if cmd == "printf" and args:
        if "%" not in args[0] and "\\" not in args[0]:
            return ex(args[0])
        if args[0] == "%s" and len(args) == 2:
            return ex(args[1])
        return CV
    if cmd in ("which", "type") and args:
        names = [a for a in args if not a.startswith("-")]
        if cmd == "type" and "-P" not in args and "-p" not in args:
            return CV
        return os.path.basename(ex(names[0])) if names else CV
    if cmd in ("dirname", "basename", "realpath", "readlink"):
        opts = [a for a in args if a.startswith("-")]
        pos = [a for a in args if not a.startswith("-")]
        if not pos or (cmd == "readlink" and not any(re.search(r"[fem]", o) for o in opts)):
            return CV
        v = ex(pos[0] if cmd == "basename" else pos[-1])
        mk = strongest(v)
        if mk:
            return mk
        p = _plain(v)
        if cmd == "basename":
            return posixpath.basename(p.rstrip("/")) or "/"
        if cmd == "dirname":
            q = p.rstrip("/") or "/"
            return posixpath.dirname(q) or "."
        cwd = getattr(ctx, "cwd", None)
        if not p.startswith("/"):
            if not cwd or strongest(cwd):
                return CV
            p = _plain(cwd).rstrip("/") + "/" + p
        try:
            return os.path.realpath(p)
        except Exception:
            return posixpath.normpath(p)
    return CV


def expand(tok, env, ctx, _lvl=0):
    def rep(m):
        if m.group(1) is not None:
            return _param(m.group(1), env, ctx, _lvl)
        return var_value(m.group(2), env, ctx)
    out = VAR_RE.sub(rep, tok) if "$" in tok else tok
    if "\0E" in out:
        out = _PH_RE.sub(lambda m: _cmd_output(_SUBST[int(m.group(1))], env, ctx, _lvl), out)
    return out


def tilde(tgt, cwd=None):
    m = re.match(r"~([^/]*)(.*)$", tgt, re.S)
    if not m:
        return tgt
    name, rest = m.group(1), m.group(2)
    if name == "":
        return "${HOME}" + rest
    if name == "+":
        return (cwd + rest) if cwd else "${PWD}" + rest
    if name == "-":
        return "${OLDPWD}" + rest
    try:
        home = pwd.getpwnam(name).pw_dir
    except KeyError:
        return tgt
    if os.path.realpath(home) == real_home():
        return "${HOME}" + rest
    return home + rest


def _find_brace(t):
    for i, ch in enumerate(t):
        if ch != "{" or (i and t[i - 1] == "$"):
            continue
        depth, parts, last = 0, [], i + 1
        for j in range(i, len(t)):
            c = t[j]
            if c == "{":
                depth += 1
            elif c == "}":
                depth -= 1
                if depth == 0:
                    parts.append(t[last:j])
                    if len(parts) > 1:
                        return t[:i], parts, t[j + 1:]
                    break
            elif c == "," and depth == 1:
                parts.append(t[last:j])
                last = j + 1
    return None


def brace_expand(tok):
    out = [tok]
    for _ in range(4):
        nxt, changed = [], False
        for t in out:
            m = _find_brace(t)
            if not m:
                nxt.append(t)
                continue
            pre, alts, post = m
            nxt.extend(pre + a + post for a in alts)
            changed = True
        out = nxt[:64]
        if not changed:
            break
    return out


def normpath_home(s):
    parts = s.split("/")
    symbolic = parts[0] == HOMEVAR
    stack = [HOMEVAR] if symbolic else []
    seq = parts[1:] if (symbolic or parts[0] == "") else parts
    for p in seq:
        if p in ("", "."):
            continue
        if p == "..":
            if stack == [HOMEVAR]:
                stack = [q for q in real_home().split("/") if q][:-1]
            elif stack:
                stack.pop()
            continue
        stack.append(p)
    if stack and stack[0] == HOMEVAR:
        return "/".join(stack)
    return "/" + "/".join(stack)


def lost_cwd(cwd):
    """True when the working directory is LOST: a cd, popd, CDPATH lookup or cwd-changing wrapper moved it to a
    place the guard cannot name. Distinct from None (the start directory was never supplied, a documented limit)
    and from a guarded value (SV, a `${VAR:?}` or mktemp directory, judged safe)."""
    return isinstance(cwd, str) and any(m in cwd for m in (TV, UV, CV))


def resolve_path(s, cwd):
    if not (s.startswith("/") or s.startswith(HOMEVAR)):
        if cwd is None or (isinstance(cwd, str) and any(m in cwd for m in MARKERS)):
            return s
        s = cwd.rstrip("/") + "/" + s
    return normpath_home(s)


def strip_tail(t):
    changed = True
    while changed:
        changed = False
        for suf in ("/*", "/.*", "/.", "/"):
            if len(t) > len(suf) and t.endswith(suf):
                t = t[:-len(suf)]
                changed = True
    return t


# /proc/<pid>/root is the filesystem root of that process and /proc/<pid>/cwd its working directory: both are
# symlinks the kernel resolves at use time, so `rm -rf /proc/self/root/*` is `rm -rf /*` (review round 5 M-1).
PROC_ALIAS_RE = re.compile(r"/proc/(?:self|thread-self|\d+)(?:/task/\d+)?/(root|cwd)(?=/|$)")


def proc_alias(path):
    """('root'|'cwd', remainder) when `path` goes through a /proc/<pid>/root or /proc/<pid>/cwd link, else None."""
    m = PROC_ALIAS_RE.match(re.sub(r"/{2,}", "/", path))
    if not m:
        return None
    return m.group(1), re.sub(r"/{2,}", "/", path)[m.end():].lstrip("/")


def real_alias(path):
    """The on-disk realpath of a plain absolute path when it differs (symlinks). A glob is resolved through
    the longest glob-free directory prefix, so `<symlink-to-/>/*` is judged as `/*`."""
    if any(mk in path for mk in MARKERS):
        return None
    if path.startswith(HOMEVAR):
        path = real_home() + path[len(HOMEVAR):]
    if not path.startswith("/"):
        return None
    pa = proc_alias(path)
    if pa is not None:
        if pa[0] == "cwd":
            return None  # the process the link names is not the shell the command runs in: handled as a LOST cwd
        return "/" + pa[1] if pa[1] else "/"  # also right for a pid the guard may not read (sudo)
    if GLOB_RE.search(path):
        comps = path.split("/")
        k = next(i for i, c in enumerate(comps) if GLOB_RE.search(c))
        prefix, rest = "/".join(comps[:k]) or "/", "/".join(comps[k:])
        try:
            rp = os.path.realpath(prefix)
        except (ValueError, OSError):
            # "no extra resolution" (embedded NUL / unreadable). NUL text is analysed stripped by run(), so
            # this is not a bypass; any other exception propagates to main()'s fail-closed block.
            return None
        if rp == (prefix.rstrip("/") or "/"):
            return None
        return (rp.rstrip("/") + "/" + rest) if rest else rp
    try:
        rp = os.path.realpath(strip_tail(path))
    except (ValueError, OSError):
        return None  # same contract as above: only "cannot resolve" is silent, anything else fails closed
    return rp if rp != strip_tail(path) else None


def glob_below_protected_child(t):
    """True for a glob exactly one level BELOW a protected home child (~/.cache/*, ~/.config/fo*).

    The list contract (protected_paths.list) protects the child itself, not its contents; a glob that
    names the children is a bulk deletion of contents, overridable (class V), not a hard class P.
    """
    t = re.sub(r"/{2,}", "/", t).rstrip("/")
    rh = real_home()
    if t.startswith(rh + "/"):
        t = HOMEVAR + t[len(rh):]
    if not t.startswith(HOMEVAR + "/"):
        return False
    parts = t[len(HOMEVAR) + 1:].split("/")
    if len(parts) != 2 or GLOB_RE.search(parts[0]) or not GLOB_RE.search(parts[1]):
        return False
    return parts[0] in HOME_CHILDREN or parts[0].startswith(HOME_CHILD_PREFIXES)


def protected_reason(t):
    if not t or t.startswith("-"):
        return None
    t = re.sub(r"/{2,}", "/", t)
    if t in ("/", "/*", "/.*", "/."):
        return "the filesystem root"
    rh = real_home()
    if (t.startswith("/") or t.startswith(HOMEVAR)) and GLOB_RE.search(t):
        probe = rh + t[len(HOMEVAR):] if t.startswith(HOMEVAR) else t
        prot = protected_paths(rh)
        for pat in (probe, strip_tail(probe)):
            if GLOB_RE.search(pat):
                for p in sorted(prot):
                    if fnmatch.fnmatchcase(p, pat):
                        return "a glob that can match a protected path (%s)" % p
    t = strip_tail(t)
    if t == "":
        return "the filesystem root"
    if t.startswith("/"):
        if t == rh:
            t = HOMEVAR
        elif t.startswith(rh + "/"):
            t = HOMEVAR + t[len(rh):]
    if t == HOMEVAR:
        return "the home directory"
    if t.startswith(HOMEVAR + "/"):
        rest = t[len(HOMEVAR) + 1:]
        first = rest.split("/")[0]
        if "/" not in rest and (first in HOME_CHILDREN or first.startswith(HOME_CHILD_PREFIXES) or first in ("*", ".*")):
            return "a protected directory under the home directory (%s)" % first
        return None
    if t in SYSTEM_DIRS:
        return "a system directory (%s)" % t
    if t in home_ancestors(rh):
        return "an ancestor of the home directory (%s)" % t
    if BLOCKDEV_RE.fullmatch(t):
        return "a raw block device (%s)" % t
    if re.fullmatch(r"/home/[^/]+", t) or re.fullmatch(r"/Users/[^/]+", t):
        return "a user's home directory"
    return None


def lost_cwd_reason(s, kind):
    """Why the RELATIVE target `s` may name a protected path when the working directory is unknown (LOST), or
    None. Whole-directory targets (`.`, `*`, `.*`) count for a recursive delete only; otherwise `s` must be a
    `..` walk or its components must match the tail of a protected path (`home` for /home, `Projects` for
    ~/Projects): from some directory the guard cannot rule out, that relative name IS the protected path."""
    t = re.sub(r"/{2,}", "/", s)
    comps = [c for c in strip_tail(t).split("/") if c not in ("", ".")]
    if ".." in comps:
        return "a parent of that directory (a '..' walk)"
    recursive = kind.startswith(RECURSIVE_DELETE_KINDS)
    if not comps or comps in (["*"], [".*"]):
        return "the whole directory it runs in" if recursive else None
    rh = real_home()
    prot = protected_paths(rh) | {"/"}
    for p in sorted(prot):
        pc = [c for c in p.split("/") if c]
        if len(comps) <= len(pc) and all(fnmatch.fnmatchcase(pc[len(pc) - len(comps) + i], comps[i])
                                         for i in range(len(comps))):
            return "a protected path (%s)" % p
    return None


def at_risk(path):
    """Full paths a `find` rooted at `path` could delete that are protected: itself and protected children."""
    rh = real_home()
    base = rh + path[len(HOMEVAR):] if path.startswith(HOMEVAR) else path
    base = base.rstrip("/") or "/"
    prot = protected_paths(rh)
    return {base} | {p for p in prot if posixpath.dirname(p) == base and p != base}


# --------------------------------------------------------------------------
# Destructive commands
# --------------------------------------------------------------------------
# a recursive delete whose whole target is unknown is class V (round 7). A constant, not an environment
# switch (review round 1, finding 11): only the mutation test edits it, in a scratch copy of this file.
R7_UNKNOWN_RECURSIVE = True
RECURSIVE_DELETE_KINDS = ("rm -r", "shred -r", "find -delete", "git clean")
INTERP_RE = re.compile(r"(?:python[0-9.]*|perl[0-9.]*|node(?:js)?|ruby[0-9.]*|php[0-9.]*)")
INTERP_DELETE_RE = re.compile(r"(?:\brmtree|\bremove_tree|\brm_rf|\brm_r|\brmSync|\brimraf(?:\.sync)?|\brmdirSync|\bFileUtils\.rm_rf|\bshutil\.rmtree)\s*\(\s*([^,)]*)")
_SCRIPT_TEXT = [""]
_REF_RE = re.compile(r"\$\{?([A-Za-z_][A-Za-z0-9_]*)")


def never_assigned_target(tgt):
    """True when the delete target is nothing but variable references, none of whose names appears
    anywhere in the analysed text except as a `$NAME` reference: it is never assigned, read, looped
    over or declared in the text, so its value comes from the caller's environment and can be empty.
    A name that is assigned somewhere (a `mktemp -d` result, a `read` loop variable) is not provably
    unknown, so ordinary scratch-directory cleanup is not flagged. Command substitutions are not
    covered here."""
    if "$(" in tgt or "`" in tgt or "\x00" in tgt:
        return False
    names = _REF_RE.findall(tgt)
    if tgt.strip("'\"") == "~-":
        names = ["OLDPWD"]  # `~-` is $OLDPWD; unset-in-the-text means it comes from the caller's environment
    if not names:
        return False
    text = _SCRIPT_TEXT[0]
    for n in set(names):
        if re.search(r"(?<![$\w{])" + re.escape(n) + r"(?!\w)", text):
            return False
    return True
XARGS_ARG = {"-n", "-I", "-P", "-d", "-L", "-s", "-E", "-a", "-J"}
PARALLEL_ARG = {"-j", "-n", "-N", "-a", "-S", "-I", "--jobs", "--max-args", "--arg-file",
                "--sshlogin", "--replace"}
FIND_ACTIONS = ("-exec", "-execdir", "-ok", "-okdir")
FIND_NAMES = ("-name", "-iname", "-path", "-ipath", "-wholename", "-iwholename",
              "-regex", "-iregex")


def parse_find(args):
    i = 0
    while i < len(args):
        a = args[i]
        if a in ("-H", "-L", "-P") or re.fullmatch(r"-O\d?", a):
            i += 1
        elif a == "-D":
            i += 2
        else:
            break
    paths = []
    while i < len(args) and not args[i].startswith("-") and args[i] not in ("(", "!", ")"):
        paths.append(args[i])
        i += 1
    return paths, args[i:]


def find_expr(rest):
    info = {"delete": False, "execs": [], "names": [], "unsafe": False, "action_idx": len(rest)}
    k = 0
    while k < len(rest):
        a = rest[k]
        if a == "-delete":
            info["delete"] = True
            info["action_idx"] = min(info["action_idx"], k)
        elif a in FIND_ACTIONS:
            j, cmd = k + 1, []
            while j < len(rest) and rest[j] not in (";", "+"):
                cmd.append(rest[j])
                j += 1
            info["execs"].append(cmd)
            info["action_idx"] = min(info["action_idx"], k)
            k = j
        elif a in FIND_NAMES and k + 1 < len(rest):
            info["names"].append((a, rest[k + 1], k))
            k += 1
        elif a in ("!", "-not", "-o", "-or", "(", ")"):
            info["unsafe"] = True
        k += 1
    return info


def find_paths(words):
    w = strip_wrappers(words)
    if not w or os.path.basename(w[0]) != "find":
        return None
    paths, _ = parse_find(w[1:])
    return paths or ["."]


_ASSIGN_PARAM_RE = re.compile(r"\$\{[A-Za-z_]\w*:?=")


def _split_words(ws, sp, env, st):
    """Word splitting: an unquoted expansion whose value holds whitespace becomes several words
    (`D="/tmp/x /home"; rm -rf $D` deletes both). Only fully known values are split."""
    out = []
    for x in ws:
        if x in sp and not ASSIGN_RE.match(x) and ("$" in x or "\0E" in x):
            v = expand(tilde(x, st.cwd), env, st)
            if not strongest(v) and ARRAY_SEP not in v:
                parts = v.split()
                if len(parts) > 1:
                    out.extend(parts)
                    continue
        out.append(x)
    return out


def xargs_split(args):
    """(replace-string or None, command words) of an `xargs`/`xargs -I` argument list."""
    i, repl = 0, None
    while i < len(args) and args[i].startswith("-") and args[i] != "--":
        a = args[i]
        if a in ("-I", "-J") and i + 1 < len(args):
            repl = args[i + 1]
            i += 2
        elif (a.startswith("-I") or a.startswith("-J")) and len(a) > 2:
            repl = a[2:]
            i += 1
        elif a == "-i" or a.startswith("--replace"):
            repl = a.split("=", 1)[1] if "=" in a else "{}"
            i += 1
        elif a.startswith("-i") and len(a) > 2:
            repl = a[2:]
            i += 1
        else:
            i += 2 if a in XARGS_ARG else 1
    if i < len(args) and args[i] == "--":
        i += 1
    return repl, args[i:]


def _xargs_like(cmd, args, pipe):
    i = 0
    if cmd == "xargs":
        file_input = False
        while i < len(args) and args[i].startswith("-"):
            if args[i] in ("-a", "--arg-file"):
                file_input = True
            i += 2 if args[i] in XARGS_ARG else 1
        r = delete_targets(args[i:], None)
        if not r:
            return None
        kind, tg, extra = r
        repl = xargs_split(args)[0]
        if repl:
            # `-I%`/`-J@`/`--replace=X`: the replace string stands for the piped item
            # (also when embedded, `%/x`), it is not a literal path
            tg = [("{}" if repl in x else x) for x in tg]
    else:
        prepl = None
        while i < len(args) and args[i].startswith("-"):
            a = args[i]
            if a in ("-I", "--replace") and i + 1 < len(args):
                prepl = args[i + 1]
            elif a.startswith("--replace="):
                prepl = a.split("=", 1)[1]
            elif a.startswith("-I") and len(a) > 2:
                prepl = a[2:]
            elif a in ("-i", "--replace"):
                prepl = "{}"
            i += 2 if a in PARALLEL_ARG else 1
        body = args[i:]
        if prepl and prepl != "{}":
            # parallel -I%: the replace string stands for the input item, not a literal path
            body = [("{}" if prepl in x else x) for x in body]
        file_input = False
        sep = next((s for s in (":::", "::::") if s in body), None)
        if sep:
            k = body.index(sep)
            cmdw, vals = body[:k], body[k + 1:]
            variants = ([[v if x == "{}" else x for x in cmdw] for v in vals]
                        if "{}" in cmdw else [cmdw + vals])
            kind, tgs = None, []
            for var in variants:
                r = delete_targets(var, None)
                if r:
                    kind = r[0]
                    tgs.extend(r[1])
            if kind is None:
                return None
            return kind + " via parallel", tgs, {}
        r = delete_targets(body, None)
        if not r:
            return None
        kind, tg, extra = r
    explicit = [x for x in tg if x not in ("{}", "")]
    if explicit:
        targets, unknown = explicit, False
    elif not file_input and pipe and pipe[0] in ("find", "lit"):
        targets, unknown = list(pipe[1]), False
        if pipe[0] == "lit" and len(pipe) > 2 and pipe[2]:
            targets += [x for x in pipe[2].split("\0") if x.strip()]
    else:
        targets, unknown = [], True
    ex = dict(extra)
    ex["unknown_input"] = unknown
    return kind + " via " + cmd, targets, ex


def delete_targets(words, pipe=None):
    """Return (kind, [targets], extra) for a destructive invocation, else None."""
    w = strip_wrappers(words)
    if not w:
        return None
    cmd = os.path.basename(w[0])
    args = w[1:]
    if cmd in ("xargs", "parallel"):
        return _xargs_like(cmd, args, pipe)
    if cmd in RECURSIVE_CMDS:
        recursive = cmd == "shred"
        tgts, end = [], False
        for a in args:
            if not end and a == "--":
                end = True
                continue
            if not end and a.startswith("-"):
                if a.startswith("--"):
                    if len(a) >= 3 and "--recursive".startswith(a.split("=")[0]):
                        recursive = True
                elif re.search(r"[rR]", a):
                    recursive = True
                continue
            tgts.append(a)
        return ("%s -r" % cmd, tgts, {}) if recursive else None
    if cmd in OWNERSHIP_CMDS:
        rec, mode_done, pos, end = False, False, [], False
        for a in args:
            if end:
                pos.append(a)
                continue
            if a == "--":
                end = True
                continue
            if a.startswith("--"):
                name = a.split("=")[0]
                if len(name) >= 5 and "--recursive".startswith(name):
                    rec = True
                elif len(name) >= 5 and "--reference".startswith(name):
                    mode_done = True
                continue
            if a.startswith("-") and len(a) > 1:
                letters = a[1:]
                if cmd == "chmod" and not re.fullmatch(r"[RvcfHLP]+", letters):
                    mode_done = True   # a symbolic mode such as -w or -rwx
                    continue
                if "R" in letters:
                    rec = True
                continue
            pos.append(a)
        if not rec:
            return None
        return cmd + " -R", (pos if mode_done else pos[1:]), {}
    if cmd == "find":
        paths, rest = parse_find(args)
        info = find_expr(rest)
        deletes, strings, own = info["delete"], [], None
        for ex in info["execs"]:
            cw = strip_wrappers(ex)
            if not cw:
                continue
            b = os.path.basename(cw[0])
            if b in ("rm", "shred", "unlink", "rmdir"):
                deletes = True
            elif b in OWNERSHIP_CMDS:
                own = own or b   # find recurses by itself: no -R needed
            elif b in SHELLS:
                cw = shnorm(cw)
                for k, x in enumerate(cw[1:], 1):
                    if re.fullmatch(r"-[A-Za-z]*c[A-Za-z]*", x) and k + 1 < len(cw):
                        strings.append(cw[k + 1])
                        if DESTRUCT_RE.search(cw[k + 1]):
                            deletes = True
                        break
        if not deletes:
            if own:
                return "find -exec %s" % own, (paths or ["."]), {"find": info, "shell_strings": strings}
            return None
        return "find -delete", (paths or ["."]), {"find": info, "shell_strings": strings}
    if cmd == "rsync":
        flag = any(a == "--del" or a.startswith("--delete") or a in ("--remove-source-files", "--remove-sent-files")
                   for a in args)
        if flag:
            pos = [a for a in args if not a.startswith("-")]
            rem = "--remove-source-files" in args or "--remove-sent-files" in args
            return "rsync --delete", (pos if rem else pos[-1:]), {}
        return None
    if cmd == "mv":
        pos, tdir, end, k = [], False, False, 0
        while k < len(args):
            a = args[k]
            k += 1
            if end:
                pos.append(a)
                continue
            if a == "--":
                end = True
                continue
            if a == "-t" or a.startswith("--target-directory"):
                tdir = True
                if a == "-t" and k < len(args):
                    k += 1
                continue
            if a.startswith("-t") and not a.startswith("--") and len(a) > 2:
                tdir = True
                continue
            if a in ("-S", "--suffix"):
                k += 1
                continue
            if a.startswith("-"):
                continue
            pos.append(a)
        srcs = pos if tdir else pos[:-1]
        return ("mv", srcs, {}) if srcs else None
    if cmd == "git":
        # git [-C dir] [-c k=v] [--git-dir=..] [--work-tree=..] clean -f...: deletes untracked files
        # under the work tree (with -x also ignored ones, with -d whole directories)
        k, wd = 0, None
        while k < len(args) and args[k].startswith("-"):
            a = args[k]
            if a in ("-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path"):
                if a in ("-C", "--work-tree") and k + 1 < len(args):
                    nxt = args[k + 1]
                    wd = nxt if (wd is None or a == "--work-tree" or nxt.startswith(("/", "~", "$"))) else wd.rstrip("/") + "/" + nxt
                k += 2
                continue
            if a.startswith("--work-tree="):
                wd = a.split("=", 1)[1]
            k += 1
        if k >= len(args) or args[k] != "clean":
            return None
        opts = args[k + 1:]
        dry = any(o == "--dry-run" or re.fullmatch(r"-[A-Za-z]*n[A-Za-z]*", o) for o in opts)
        force = any(o == "--force" or re.fullmatch(r"-[A-Za-z]*f[A-Za-z]*", o) for o in opts)
        if dry or not force:
            return None
        return ("git clean -f", [wd or "."], {})
    if cmd == "dd":
        dest = [a.split("=", 1)[1] for a in args if a.startswith("of=")]
        return ("dd", dest, {}) if dest else None
    return None


# --------------------------------------------------------------------------
# Analysis
# --------------------------------------------------------------------------
def _match(name, pat, ci):
    if ci:
        name, pat = name.lower(), pat.lower()
    return fnmatch.fnmatchcase(name, pat)


# --------------------------------------------------------------------------
# G1: which destructive text in the payload can reach a string the guard cannot read
# --------------------------------------------------------------------------
# The class U check in run_string asks whether a string the guard cannot read (an eval'd variable or
# command output) could carry a destructive command taken from THIS payload. Before G1 it searched the
# whole text seen so far, so an `eval "$X"` in one function and a guarded delete in another function of
# the same script blocked the script. Destructive text in a DATA position (a quoted string, a heredoc
# body, a comment, an argument, an assignment value) can become a run-time value and keeps counting. The
# command word of a statement the shell RUNS cannot become a value, except through the channels in
# _INTROSPECT_RE (or a self-read the guard cannot see, a documented limit); only that word is blanked.
_LIVE_VERBS = frozenset(("rm", "shred", "rmdir", "unlink", "chmod", "chown", "chgrp", "find", "rsync", "mv",
                         "dd", "git"))
_HEAD_KEYWORDS = frozenset(("!", "time", "{", "then", "do", "else", "elif", "if", "while", "until"))
_HEAD_WRAPPERS = frozenset(("command", "exec", "nohup"))
_HEAD_NAME_RE = re.compile(r"[A-Za-z_][\w:.+-]*")
_HEAD_FDEF_RE = re.compile(r"[ \t]*\([ \t]*\)")
_HEAD_CASE_RE = re.compile(r"[ \t]+\S+[ \t]+in\b")
_HEAD_ASSIGN_RE = re.compile(r"[A-Za-z_]\w*(?:\[[^\]\n]*\])?\+?=")
_HEAD_VERB_RE = re.compile(r"[\w./+-]+")
# a payload that can read its own code (or the code of its functions) as data: the full text decides
_INTROSPECT_RE = re.compile(
    r"\$\{?0(?![0-9])|\bBASH_(?:SOURCE|COMMAND|EXECUTION_STRING|ARGV0?|XTRACEFD|LINENO)\b|\bPS4\b"
    r"|/proc/|/dev/fd/|/dev/stdin\b|\bSHELLOPTS\b"
    r"|\b(?:declare|typeset|local|readonly|export)\b[^\n;&|]*\s-\w*[fFp]"
    r"|\b(?:type|compgen|complete|history|fc|jobs|caller|ps|pgrep|alias)\b"
    r"|\bcommand\s+-\w*[vV]|\btrap\s+-p"
    r"|\bset\b[^\n;&|]*\s(?:-\w*[xv]|-o\s+(?:xtrace|verbose))"
    r"|\bshopt\b[^\n;&|]*\b(?:xtrace|verbose)\b"
    r"|\b(?:bash|sh|zsh|dash|ksh)\s+-\w*[xv]"
    r"|(?:^|[\s;&|({`])(?:set|declare|typeset|export|readonly|local|env|printenv|trap|alias)\s*(?=$|[;&|)}`#])",
    re.M)
_DEST_NAME = [""]  # basename of the file a Write/Edit payload writes: a script can read itself by name


def _head_word_end(s, i):
    """End of the shell word that starts at s[i] (quotes, $(...), ${...}, backticks kept whole), or -1."""
    n = len(s)
    while i < n and s[i] not in " \t\n;&|<>":
        c = s[i]
        if c == "\\":
            i += 2
            continue
        if c == "'":
            j = s.find("'", i + 1)
            if j < 0:
                return -1
            i = j + 1
            continue
        if c == '"':
            j = i + 1
            while j < n and s[j] != '"':
                if s[j] == "\\":
                    j += 2
                    continue
                if s.startswith("$(", j):
                    j = matching_paren(s, j + 2)
                    if j == -1:
                        return -1
                    continue
                j += 1
            if j >= n:
                return -1
            i = j + 1
            continue
        if s.startswith("$(", i):
            i = matching_paren(s, i + 2)
            if i == -1:
                return -1
            continue
        if s.startswith("${", i):
            i = param_span(s, i)
            if i == -1:
                return -1
            continue
        if c == "`":
            j = s.find("`", i + 1)
            if j < 0:
                return -1
            i = j + 1
            continue
        if c in "()":
            return i
        i += 1
    return min(i, n)


def _live_verb_span(seg):
    """(start, end) of the command word of the statement `seg` when it is a destructive verb the shell RUNS,
    else None. Recognised before that word: blanks, `(`, the keywords in _HEAD_KEYWORDS, a function definition
    head (`f()`, `function f`), a case pattern (`pat)` first in the statement, `case W in pat)`), prefix
    assignments and the option-less wrappers in _HEAD_WRAPPERS. Anything else returns None, which keeps the
    text counted (the conservative side)."""
    i, n, first, steps = 0, len(seg), True, 0
    while steps < 64:
        steps += 1
        while i < n and seg[i] in " \t\n":
            i += 1
        if i >= n:
            return None
        if seg[i] == "(":
            if seg.startswith("((", i):
                return None  # arithmetic, not a command
            i, first = i + 1, False
            continue
        j = _head_word_end(seg, i)
        if j == -1 or j == i:
            return None
        tok = seg[i:j]
        if tok in _HEAD_KEYWORDS:
            i, first = j, False
            continue
        if tok == "function":
            k = j
            while k < n and seg[k] in " \t":
                k += 1
            m = _HEAD_NAME_RE.match(seg, k)
            if not m:
                return None
            i, first = m.end(), False
            mm = _HEAD_FDEF_RE.match(seg, i)
            if mm:
                i = mm.end()
            continue
        if tok == "case":
            m = _HEAD_CASE_RE.match(seg, j)
            if not m:
                return None
            i, first = m.end(), True  # the pattern follows
            continue
        if _HEAD_NAME_RE.fullmatch(tok):
            mm = _HEAD_FDEF_RE.match(seg, j)
            if mm:
                i, first = mm.end(), False  # `f ()` / `f()`: a function definition
                continue
        if first and j < n and seg[j] == ")" and "$" not in tok and "`" not in tok:
            i, first = j + 1, False  # a case pattern `pat)` at the start of a statement
            continue
        if j < n and seg[j] == "(":
            return None  # `A=(...)` is an array literal (data), `w(` is not a command word
        if _HEAD_ASSIGN_RE.match(tok):
            i, first = j, False
            continue
        if tok in _HEAD_WRAPPERS:
            k = j
            while k < n and seg[k] in " \t":
                k += 1
            if k < n and seg[k] == "-":
                return None
            i, first = j, False
            continue
        if _HEAD_VERB_RE.fullmatch(tok) and posixpath.basename(tok) in _LIVE_VERBS:
            return (i, j)
        return None
    return None


@functools.lru_cache(maxsize=256)
def data_residual(text):
    """`text` with the command word of every live destructive statement blanked (see _LIVE_VERBS). Statements
    keep their separators, so line-based patterns read as before; comments and heredoc bodies (fed to a shell
    or not) are appended unchanged: they are data and keep counting."""
    t = text.replace("\\\n", "")
    segs, heredocs, comments, _problems = segment(t)
    out = []
    for seg, sep in segs:
        span = _live_verb_span(seg)
        if span:
            seg = seg[:span[0]] + " " * (span[1] - span[0]) + seg[span[1]:]
        out.append(sep)
        out.append(seg)
    for c, _nested in comments:
        out.append("\n" + c)
    for _owner, body, _quoted, _stages in heredocs:
        out.append("\n" + body + "\n")
    return "".join(out)


_PATH_GLOB_RE = re.compile(r"[^\s'\"=;|&<>()`]*[*?\[][^\s'\"=;|&<>()`]*")


def _names_destination(ctx):
    """True when a Write/Edit payload can name the file it writes: its basename as a word, or a path-like glob
    (one holding `/` or `.`) whose last component matches that basename."""
    dn = _DEST_NAME[0]
    if not dn:
        return False
    if re.search(r"(?<![\w.-])" + re.escape(dn) + r"(?![\w-])", ctx):
        return True
    for m in _PATH_GLOB_RE.finditer(ctx):
        g = m.group(0)
        if ("/" in g or "." in g) and fnmatch.fnmatchcase(dn, g.rsplit("/", 1)[-1] or "*"):
            return True
    return False


def payload_may_feed(st, value):
    """True when the run-time string `value` (it holds TV, UV or CV) may carry a destructive command this
    payload holds as data. Never broader than the check before G1 (the full text must contain a destructive
    command). The full text still decides when the payload can read its own code: an introspection channel
    (_INTROSPECT_RE), or, for a Write/Edit payload, its destination named literally or matched by a path glob."""
    ctx = st.ctx
    if not DESTRUCT_RE.search(ctx):
        return False
    if _INTROSPECT_RE.search(ctx) or _names_destination(ctx):
        return True
    return bool(DESTRUCT_RE.search(st.dctx))


class State:
    def __init__(self, ctx, env=None, cwd=None, findings=None, markers=None,
                 funcs=None, links=None, active=None, _lazy=None):
        self._ctx = ctx
        self._lazy = _lazy  # (parent State, text, fresh): ctx is joined on first use
        self.env = env if env is not None else {}
        self.cwd = cwd
        self.findings = findings if findings is not None else []
        self.markers = markers if markers is not None else []
        self.funcs = funcs if funcs is not None else {}
        self.links = links if links is not None else {}
        self.active = active if active is not None else set()
        self._guards = None
        self._gsrc = None  # (parent State, text): guards = parent's guards plus those in text
        self._dctx = None
        self._dsrc = None  # (parent State, text, fresh): dctx = parent's dctx joined with data_residual(text)
        self.alt_body = False  # analysing the body of a called function (case-alternation labels, _alt_body)
        self.stdin = None  # (descriptor,) of the standard input this text inherits (a function call, eval, sh -c, $( )), or None
        # PE-1/PE-5: the functions defined on the path walked so far (name -> (body, kind)), the states the
        # analysed text can end in (set by _analyse), and the states a statement leaves when it is more than
        # one (a call, eval, trap, an unresolvable command word; read and cleared by the walker)
        self.fdefs = {}
        self.out_worlds = None
        self.adopt_worlds = None

    @property
    def guards(self):
        """Names guarded in the text seen so far. A child's set is its parent's plus the guards in
        its own text (a guard split across the join is not counted: fewer guards, never more)."""
        if self._guards is None:
            if self._gsrc is not None:
                parent, text = self._gsrc
                self._guards = parent.guards | guarded_vars(text)
                self._gsrc = None
            else:
                self._guards = guarded_vars(self.ctx)
        return self._guards

    @property
    def ctx(self):
        if self._ctx is None:
            parent, text, fresh = self._lazy
            pc = parent.ctx
            self._ctx = (text + "\n" + pc) if fresh else (pc + "\n" + text)
            self._lazy = None
        return self._ctx

    @property
    def dctx(self):
        """The text seen so far as data_residual() sees it (G1): live destructive command words blanked."""
        if self._dctx is None:
            if self._dsrc is not None:
                parent, text, fresh = self._dsrc
                pc, own = parent.dctx, data_residual(text)
                self._dctx = (own + "\n" + pc) if fresh else (pc + "\n" + own)
                self._dsrc = None
            else:
                self._dctx = data_residual(self.ctx)
        return self._dctx

    def child(self, text, fresh=False, positional=None, zero=None):
        if fresh:
            st = State(None, {}, None, self.findings, self.markers,
                       self.funcs, self.links, self.active, _lazy=(self, text, True))
        else:
            st = State(None, dict(self.env), self.cwd, self.findings,
                       self.markers, self.funcs, self.links, self.active, _lazy=(self, text, False))
            st.fdefs = self.fdefs  # shared, never changed in place (_World copies before a definition)
        st._gsrc = (self, text)
        st._dsrc = (self, text, fresh)
        if positional is not None:
            for k in [k for k in st.env if k.isdigit()]:
                del st.env[k]
            for n, v in enumerate(positional, 1):
                st.env[str(n)] = v
            st.env["@"] = st.env["*"] = ARRAY_SEP.join(positional)
            st.env["#"] = SV
        if zero is not None:
            st.env["0"] = zero
        return st

    def add(self, cls, msg):
        self.findings.append((cls, unph(msg)))  # show `$(...)`, never the internal placeholder

    def apply_assign(self, name, raw, plus, env):
        if raw.startswith(ARRAY_TAG):
            body = raw[1:]
            val = ARRAY_SEP.join(expand(x, env, self) for x in body.split(ARRAY_SEP)) if body else ""
        else:
            val = expand(raw, env, self)
        # a variable holding unknown command output behaves like any unknown variable
        val = val.replace(CV, UV)
        if plus and name in env:
            val = _dead_read(env[name]) + val
        if name in self.guards:
            val = val.replace(TV, SV).replace(UV, SV).replace(CV, SV)
        env[name] = val

    def link_resolve(self, path):
        p = strip_tail(path)
        hit_any = False
        for _ in range(8):
            hit = None
            for link, target in self.links.items():
                if p == link or p.startswith(link + "/"):
                    hit = target + p[len(link):]
                    break
            if hit is None:
                break
            p, hit_any = hit, True
        return p if hit_any else path

    def find_ok(self, path, filt):
        """True when a name/path filter placed before the action keeps `find` away from protected names."""
        if filt["unsafe"]:
            return False
        fulls = at_risk(path)
        names = [posixpath.basename(f) for f in fulls if posixpath.basename(f)]
        for flag, pat, idx in filt["names"]:
            if idx > filt["action_idx"]:
                continue
            ci = flag.startswith("-i")
            if flag in ("-name", "-iname"):
                if not any(_match(n, pat, ci) for n in names):
                    return True
            elif flag in ("-path", "-ipath", "-wholename", "-iwholename"):
                if not any(_match(f, pat, ci) for f in fulls):
                    return True
        return False

    def loop_value(self, vals):
        """Value a literal `for` variable takes: the first literal that is protected (so the protected check
        applies to the loop body), else the first literal, else SV (empty word list)."""
        vals = [v for v in vals if v != ""]
        if not vals:
            return SV
        for v in vals:
            for piece in brace_expand(v):
                path = self.link_resolve(resolve_path(piece, self.cwd))
                if glob_below_protected_child(path) or protected_reason(path) or protected_reason(real_alias(path) or "/nonexistent-x"):
                    return piece
        return vals[0]

    def check_target(self, kind, tgt, env, filt=None, only_p=False):
        if not tgt or tgt.startswith("-"):
            return
        for variant in brace_expand(tgt):
            self._check_one(kind, variant, env, filt, only_p)

    def _check_one(self, kind, tgt, env, filt, only_p):
        if not tgt or tgt.startswith("-"):
            return
        hv = _dead_read(env.get("HOME"))
        if hv is not None and re.search(r"\$\{?HOME\b|^~(?:/|$)", tgt):
            home_taint = TV in hv or UV in hv  # MUT-H
            home_taint = home_taint or CV in hv
            if home_taint:
                if not only_p:
                    self.add("H", "HOME is reassigned from an expansion that can be empty or tainted, then %s deletes %s — if the expansion is empty HOME becomes a real directory such as /home" % (kind, tgt))
                return
        expanded = expand(tilde(tgt, self.cwd), env, self)
        for piece in expanded.split(ARRAY_SEP):
            self._check_expanded(kind, tgt, piece, filt, only_p)

    def _check_expanded(self, kind, tgt, s, filt, only_p):
        if TV in s:  # MUT-V
            if not only_p:
                self.add("V", "%s deletes %s but it derives from an unguarded positional parameter, input read at run time (read/mapfile) or an indirect expansion — an empty or wrong value makes the target wrong; use ${VAR:?}" % (kind, tgt))
            return
        if SV in s:
            if not re.search(r"(?:^|/)\.\.(?:/|$)", s):
                return
            # a safe prefix followed by '..' can land anywhere (even on a sibling of the prefix)
            if not only_p:
                self.add("V", "%s deletes %s: a '..' component after a guarded or temporary prefix can leave that prefix's subtree" % (kind, tgt))
            return
        if UV in s or CV in s:
            u = s.replace(UV, "").replace(CV, "")
            if u and (u.startswith("/") or u.startswith(HOMEVAR)):
                why = protected_reason(self.link_resolve(resolve_path(u, None)))
                if why and not only_p:
                    self.add("V", "%s deletes %s; if the unknown/empty expansion in it is empty the target is %s — use ${VAR:?} or safe_rm_rf" % (kind, tgt, why))
                return
            whole = u in ("", "*", ".*", ".", "./")
            if UV in s and CV not in s and whole and not only_p and R7_UNKNOWN_RECURSIVE and kind.startswith(RECURSIVE_DELETE_KINDS) and never_assigned_target(tgt):
                # round 7: a recursive delete whose WHOLE target is a value the guard cannot know (an
                # unset or computed variable) can be empty or anything, `/` and `$HOME` included
                if filt is not None and not filt["unsafe"] and any(idx < filt["action_idx"] for _f, _p, idx in filt["names"]):
                    return
                self.add("V", "%s deletes %s: the whole target is a value the guard cannot know (unset, empty or computed) — if it is empty or wrong a protected path is deleted; guard it with ${VAR:?} or compute it from a literal" % (kind, tgt))
                return
            if CV in s and whole and not only_p:
                if filt is not None and not filt["unsafe"] and any(idx < filt["action_idx"] for _f, _p, idx in filt["names"]):
                    return
                self.add("V", "%s deletes %s: the whole target is the output of a command the guard cannot compute — it can be any path, including a protected one; compute it into a guarded variable (${VAR:?}) first" % (kind, tgt))
            return
        if lost_cwd(self.cwd) and not only_p and not (s.startswith("/") or s.startswith(HOMEVAR)):
            why = lost_cwd_reason(s, kind)
            if why:
                self.add("V", "%s deletes %s: the working directory is not known here (a cd, popd, CDPATH lookup or "
                         "wrapper moved it somewhere the guard cannot resolve) and this relative target can name %s "
                         "from there — cd to a literal directory first, guard the cd with ${VAR:?}, or use an "
                         "absolute path" % (kind, tgt, why))
                return
        pa = proc_alias(s) if s.startswith("/") else None
        if pa is not None and pa[0] == "cwd" and not only_p:
            # /proc/<pid>/cwd is that process's working directory: not the shell's, so it is a LOST directory
            why = lost_cwd_reason(pa[1] or ".", kind)
            if why:
                self.add("V", "%s deletes %s: /proc/<pid>/cwd is a working directory the guard cannot name and this "
                         "target can name %s from there — use a literal directory" % (kind, tgt, why))
                return
        path = self.link_resolve(resolve_path(s, self.cwd))
        if glob_below_protected_child(path):
            if not only_p:
                self.add("V", "%s deletes the contents of a protected home directory (%s) in bulk — overridable with a reasoned '# guardrails:allow' marker" % (kind, tgt))
            return
        why = protected_reason(path)
        if not why:
            real = real_alias(path)
            if real:
                why = protected_reason(real)
        if why:
            if filt is not None and self.find_ok(path, filt):
                return
            self.add("P", "%s targets %s (%s)" % (kind, why, tgt))


READ_ARG_OPTS = {"read": set("dnNptui"), "mapfile": set("dnOsuCc"), "readarray": set("dnOsuCc")}


def read_targets(base, args):
    """Variable names a `read`/`mapfile` assigns (options that take an argument are skipped)."""
    names, i = [], 0
    takes = READ_ARG_OPTS[base]
    while i < len(args):
        a = args[i]
        if a == "--":
            names.extend(args[i + 1:])
            break
        if a.startswith("-") and len(a) > 1:
            # a clustered option whose last letter takes an argument consumes the next word
            if a[-1] in takes and len(a) == 2 or (len(a) > 2 and a[-1] in takes and a[1] not in takes):
                i += 1
            i += 1
            continue
        names.append(a)
        i += 1
    names = [x for x in names if re.fullmatch(r"[A-Za-z_]\w*", x)]
    return names or (["MAPFILE"] if base != "read" else ["REPLY"])


_STMT_SPLIT_RE = re.compile(r"[;&|\n]")
_HIDE_HEADS = {"eval", "source", ".", "bash", "sh", "zsh", "dash", "ksh", "xargs", "parallel"}
_LEAD_KEYWORDS = {"if", "then", "else", "elif", "do", "while", "until", "!", "{", "(", "time"}


def _hiding_head(stmt):
    """True when the command word of `stmt` is a construct a delete can hide behind: an expansion,
    a quoted expansion, a brace/glob head, an escaped word, or a command that runs another string.
    A case header and an arm pattern before the command word (`case $1 in b) sh`, `(b) sh`, `b) sh`) are
    skipped like the reserved words: round 3 found `g() { case $1 in b) sh ;; esac; }` read as inert, so
    the call `P | g b` was never analysed."""
    toks = clean_segment(stmt).split()
    i = 0
    while i < len(toks) and (ASSIGN_RE.match(toks[i]) or toks[i] in WRAPPERS or toks[i] in _LEAD_KEYWORDS):
        i += 1
        if toks[i - 1] == "time" and i < len(toks) and toks[i] == "-p":
            i += 1
    if i >= len(toks):
        return False
    t = toks[i]
    if t in ("[", "[[", "]", "]]"):
        return False  # the test builtins: a bracket here is not a glob
    if t.startswith("#"):
        return False  # a comment
    if not re.search(r"[A-Za-z_]|\$\{?[@*0-9]", " ".join(toks[i:])):
        return False  # punctuation only and no positional parameter: no command can be named
    if t[0] in "$`\\" or (t[0] in "'\"" and ("$" in t or "`" in t)):
        return True  # also "$@" / $* / $1: the caller's arguments become the command
    if (t[0] == "{" and len(t) > 1) or GLOB_RE.search(t):
        return True
    return os.path.basename(t.strip("'\"")) in _HIDE_HEADS


# PE-1 (2026-11-13): a call now adopts the state its body leaves, so a body that can change that state
# (directory, variables, positional parameters, functions, traps) is not inert: skipping its call would lose
# the change. Read conservatively: any mention counts.
_STATEFUL_RE = re.compile(
    r"(?<![\w./-])(?:cd|pushd|popd|read|mapfile|readarray|set|shift|unset|export|local|declare|typeset|"
    r"readonly|eval|source|trap|exec|getopts)(?![\w./-])|(?<![\w./-])printf[ \t]+-v"
    r"|(?<![\w./-])\.[ \t]|(?:^|[\s;&|(){])[A-Za-z_]\w*(?:\[[^]\n]*\])?\+?="
    r"|\$\{[ \t\n|]|\$\{[A-Za-z_]\w*:?=|\(\s*\)|(?<![\w./-])function(?![\w./-])")
_STATEFUL_CACHE = {}


def _stateful_body(body):
    hit = _STATEFUL_CACHE.get(body)
    if hit is None:
        hit = _STATEFUL_CACHE[body] = bool(_STATEFUL_RE.search(body))
    return hit


def _body_inert(body):
    """True when nothing in `body` can delete, link, run code the guard cannot see, or change the caller's
    state: no destructive verb (also obfuscated), no `ln`, no statement (also inside a substitution) whose
    command word is an expansion or a command that runs another string, and no cd / assignment / read /
    set / definition (_STATEFUL_RE)."""
    if destructive_text(body) or re.search(r"(?<![\w.-])ln(?![\w.-])", body) or _stateful_body(body):
        return False
    for chunk in [body] + balanced_subst(body):
        for stmt in _STMT_SPLIT_RE.split(chunk):
            if stmt.strip() and _hiding_head(stmt):
                return False
    return True


_INERT_CACHE = {}


def inert_functions(funcs):
    """Names of functions whose call cannot produce a finding: their body is inert and every known
    function they mention is inert too (a fixpoint, so recursion is handled). Analysing such a call
    again for every call site was the dominant cost on large test scripts; the analysis of a call
    never changes the caller's environment (a child state copies it), so skipping it loses nothing."""
    key = (id(funcs), len(funcs), sum(map(len, funcs.values())))
    hit = _INERT_CACHE.get(key)
    if hit is not None:
        return hit
    names = set(funcs)
    bad = {n for n, b in funcs.items() if not _body_inert(b)}
    calls = {n: set(re.findall(r"[A-Za-z_][\w:.-]*", b)) & names for n, b in funcs.items()}
    changed = True
    while changed:
        changed = False
        for n in names - bad:
            if calls[n] & bad:
                bad.add(n)
                changed = True
    out = frozenset(names - bad)
    _INERT_CACHE.clear()
    _INERT_CACHE[key] = out
    return out


class _BudgetExhausted(BaseException):
    """Raised when the deterministic work budget (or the last-resort clock) runs out. BaseException,
    so no `except Exception` inside the analysis can swallow it; run() catches it and hands the whole
    input to fallback_scan()."""


class _StateOverflow(_BudgetExhausted):
    """Raised when the full analysis meets more alternative states than it follows (MAX_WORLDS, a loop
    that has not settled after two passes, a ${ ...; } that leaves several states). Operator decision
    2026-11-13: never merged into a lossy state; run() reports class X (not overridable) when the text has
    a destructive command and hands the text to fallback_scan(), the degraded check."""

    def __init__(self, why):
        super().__init__(why)
        self.why = why


def _worlds_differ(ws):
    """True when the states in `ws` are not all the same (directory, variables or functions)."""
    w0 = ws[0]
    return any(w.cwd != w0.cwd or w.fdefs != w0.fdefs or _env_differs(w.env, w0.env) or set(w.env) != set(w0.env)
               for w in ws[1:])


MAX_FALLBACK_DEPTH = 3            # eval / sh -c strings re-scanned on the degraded path
MAX_FALLBACK_WORK = 20_000_000    # characters of expanded words before the degraded path gives up
FALLBACK_VALUE_CAP = 4096         # a longer variable value is treated as unknown on the degraded path
_FN_HEAD_RE = re.compile(r"^(?:function\s+)?[A-Za-z_][\w.:-]*\s*\(\s*\)\s*")
_FORCE_RE = re.compile(r"-[A-Za-z]*[rRf][A-Za-z]*|--recursive|--force|-delete|--del\S*|--remove\S*")
_FB_SKIP_WORDS = _LEAD_KEYWORDS | {"}", ")", "fi", "done", "esac", ";;"}


def _forceful(words):
    """A recursive or forced delete flag among `words` (rm -r/-f, find -delete, git clean -f, ...)."""
    return any(_FORCE_RE.fullmatch(x) for x in words)


_FB_VERBS = ("rm", "shred", "rmdir", "unlink", "chmod", "chown", "chgrp", "find", "rsync", "mv", "dd",
             "git", "eval", "xargs", "env", "sudo", "doas", "command", "exec", "busybox", "trap",
             "sh", "bash", "dash", "zsh", "ksh", "mksh", "fish", "mkfs", "wipefs")


def _fb_glob_can_name_verb(head):
    """True when a glob command word could expand to a destructive or command-running program.
    A test bracket ('[', '[['), a jq-style '[.x]' or any pattern that cannot match such a name is
    not a hidden command."""
    import fnmatch
    if head in ("[", "[[", "]", "]]"):
        return False
    base = head.rsplit("/", 1)[-1] or head
    try:
        return any(fnmatch.fnmatchcase(v, base) for v in _FB_VERBS)
    except Exception:
        return True


def fallback_scan(text, st, why):
    """The ONE degraded check, used on every exit where the full analysis cannot finish: the work
    budget, the last-resort clock, nesting deeper than MAX_DEPTH, and an internal error. It is linear
    in the text and cannot raise. Per statement it follows plain assignments, mktemp/read/for values
    and cd, re-checks every delete for class P, and blocks with class X (not overridable) any delete
    it cannot judge that is recursive or forced, and any command word it cannot resolve (a variable,
    a function argument, an ANSI-C or split verb, eval or sh -c of an unreadable string) that is used
    with a recursive/force flag, a destructive verb or a protected path. An uncertain delete without
    such a flag is class U, which only a '# guardrails:allow' marker on the first line can allow."""
    try:
        _fallback(text, st, 0, [0], why)
    except Exception as exc:
        st.add("X", "%s, and the degraded check itself failed (%s: %s) — the text cannot be inspected" % (why, type(exc).__name__, exc))


def _fb_expand(tok, env, local, work):
    if tok.count("$") * FALLBACK_VALUE_CAP > 1_000_000:
        return UV  # too many references to expand cheaply
    v = expand(tok, env, local)
    work[0] += len(v)
    return v


def _fb_assign(local, m, env, work):
    if m.group(3).count("$") * FALLBACK_VALUE_CAP > 1_000_000:
        env[m.group(1)] = UV
        return
    local.apply_assign(m.group(1), m.group(3), bool(m.group(2)), env)
    work[0] += len(env[m.group(1)])
    if len(env[m.group(1)]) > FALLBACK_VALUE_CAP:
        env[m.group(1)] = UV


def _fb_protected_arg(args, env, local, work):
    for a in args:
        if a.startswith("-"):
            continue
        v = _fb_expand(tilde(a, local.cwd), env, local, work)
        if strongest(v):
            continue
        for piece in brace_expand(v)[:64]:
            path = local.link_resolve(resolve_path(piece, local.cwd))
            if glob_below_protected_child(path) or protected_reason(path):
                return True
    return False


_SHELLISH = ("bash", "sh", "zsh", "dash", "ksh", "mksh", "source", ".", "su", "eval", "sudo", "doas")


def _fb_statements(text, st, why):
    """The statements of `text` for the degraded check, split by the SAME tokenizer the full analysis
    uses (quotes respected), plus the statements inside every command substitution, and the body of
    a heredoc when it is fed to a shell or written to a file. The old quote-blind split on [;&|\n]
    made a quoted awk program ('$0 ~ /x/') look like a command (review round 4 B2-r4). When the
    tokenizer cannot parse the text, the quote-blind split is used, and a text that also contains a
    destructive command is class X, exactly as on the full path."""
    out, todo, n, chars = [], [text], 0, 0
    limit = max(4 * len(text), 400_000)  # nested bodies re-scan the same text: bound the total
    while todo and n < 20000 and chars < limit:
        t = todo.pop()
        n += 1
        chars += len(t)
        try:
            segs, heredocs, _comments, problems = segment(t)
        except Exception:
            segs, heredocs, problems = None, [], ["tokenizer failure"]
        if problems or segs is None:
            if destructive_text(t):
                st.add("X", "%s; the command cannot be parsed reliably (%s) and it contains a destructive command" % (why, "; ".join(sorted(set(problems)))))
            out.extend(_STMT_SPLIT_RE.split(t))
            continue
        for seg_text, _sep in segs:
            out.append(seg_text)
            todo.extend(balanced_subst(seg_text))
        for owner, body, quoted, stages in heredocs:
            otext = " ".join([owner] + list(stages))
            if any(re.search(r"(?<![\w.-])%s(?![\w.-])" % re.escape(x), otext) for x in _SHELLISH) or ">" in otext or "tee" in otext:
                todo.append(body)
            elif not quoted:
                todo.extend(balanced_subst(body))
    if todo and (destructive_text(text) or any(destructive_text(t) for t in todo[:200])):
        # a pending body is a substring of `text` (a backtick body is unescaped, hence the extra look)
        st.add("X", "%s; the degraded check reached its statement limit on text that contains a destructive command" % why)
    return out


def _fallback(text, st, depth, work, why):
    text = join_continuations(text)
    env = dict(st.env)
    found = []
    local = State(text, env, st.cwd, findings=found, markers=[], funcs=st.funcs, links=st.links)
    fb_restore = []  # cwd to put back after a command whose wrapper changed it

    def run_str(s):
        v = _fb_expand(s, env, local, work)
        if strongest(v):
            if destructive_text(text) or destructive_text(unph(s)):
                st.add("U", "%s; a shell would run %s, whose value the guard cannot read, in text that contains a destructive command" % (why, unph(s).strip()))
            return
        v = unph(v)
        if depth >= MAX_FALLBACK_DEPTH:
            if destructive_text(v):
                st.add("X", "%s; a string run by eval or sh -c is nested too deeply to inspect and contains a destructive command" % why)
            return
        _fallback(v, State(v, dict(env), local.cwd, findings=st.findings, markers=[], funcs=st.funcs, links=st.links), depth + 1, work, why)

    for raw in _fb_statements(text, st, why):
        if work[0] > MAX_FALLBACK_WORK:
            if destructive_text(text):
                st.add("X", "%s, and the degraded check reached its own work limit on text that contains a destructive command" % why)
            return
        s = _FN_HEAD_RE.sub("", raw.strip())
        if not s or s.startswith("#"):
            continue
        work[0] += len(s)
        try:
            words = words_of(s)
        except Exception:
            words = s.split()
        while words and (words[0] in _FB_SKIP_WORDS or words[0][:1] in "({"):
            first = words[0].lstrip("({")
            words = ([first] if first and words[0] not in _FB_SKIP_WORDS else []) + words[1:]
        assigns, rest = split_assign(words)
        for a in assigns:
            _fb_assign(local, ASSIGN_RE.match(a), env, work)
        weff = []
        w = strip_wrappers(rest, None, weff)
        if fb_restore:
            local.cwd = fb_restore.pop()
        if weff:
            fb_restore.append(local.cwd)
            for e in weff:
                if e[0] == "lost":
                    local.cwd = UV
                else:
                    v = _fb_expand(tilde(e[1], local.cwd), env, local, work)
                    sg = strongest(v)
                    local.cwd = (None if sg == SV else UV) if sg else (
                        local.cwd if (lost_cwd(local.cwd) and not v.startswith("/")) else resolve_path(v, local.cwd))
        if not w:
            continue
        base = os.path.basename(w[0])
        if base in DECLARERS:
            for x in w[1:]:
                m = ASSIGN_RE.match(x)
                if m:
                    _fb_assign(local, m, env, work)
            continue
        if base in READ_ARG_OPTS:
            for n in read_targets(base, w[1:]):
                env[n] = TV
            continue
        if base == "for" and len(w) >= 3 and w[2] == "in":
            vals = [_fb_expand(tilde(x, local.cwd), env, local, work) for x in w[3:]]
            if any(TV in v for v in vals):
                env[w[1]] = TV
            elif any(UV in v or CV in v for v in vals):
                env[w[1]] = UV
            else:
                env[w[1]] = local.loop_value(vals)
            continue
        if base in ("cd", "pushd"):
            def _fb_resolve(raw):
                v = _fb_expand(tilde(raw, local.cwd), env, local, work)
                sg = strongest(v)
                if sg is None:
                    return resolve_path(v, local.cwd) if not (lost_cwd(local.cwd) and not v.startswith("/")) else local.cwd
                return None if sg == SV else UV
            _old = local.cwd if isinstance(local.cwd, str) else UV
            local.cwd = cwd_transition(base, w[1:], local.cwd, env, _fb_resolve)
            env["OLDPWD"] = _old
            continue
        if base == "popd":
            local.cwd = UV
            continue
        # resolve the command word: a variable, a brace expansion or a glob can name a delete
        hidden = False
        for _ in range(4):
            head = w[0]
            if "$" in head or "\0E" in head:
                v = _fb_expand(head, env, local, work)
                if strongest(v) or not v.strip() or v == head:
                    hidden = True
                    break
                if ARRAY_SEP in v:
                    # "${a[@]}": each element is one word, never re-split
                    parts = [x for x in v.split(ARRAY_SEP) if x]
                else:
                    try:
                        parts = shlex.split(v) if len(v) <= 4096 else v.split()
                    except ValueError:
                        parts = v.split()
                if not parts:
                    hidden = True
                    break
                w = strip_wrappers(parts + w[1:])
            elif head[:1] == "{" and len(head) > 1:
                variants = brace_expand(head)
                if len(variants) < 2:
                    break
                w = strip_wrappers(variants + w[1:])
            elif head[:1] in "\\'\"" or ("\\" in head and not GLOB_RE.search(head)):
                # quoting does not hide a literal word: 'r'm -> rm
                plain = head.replace("\\", "").replace("'", "").replace('"', "")
                if not plain or plain == head:
                    break
                w = strip_wrappers([plain] + w[1:])
            elif GLOB_RE.search(head):
                # a glob hides a command only if it can name a destructive one (/bin/r?, r[m])
                hidden = _fb_glob_can_name_verb(head)
                break
            else:
                break
            if not w:
                break
        if not w:
            continue
        base = os.path.basename(w[0])
        args = w[1:]
        force = _forceful(args)
        if hidden:
            # X (not overridable) only for a recursive/force flag or a protected path; a hidden
            # command word next to a destructive word alone is uncertain, so class U (a marker can
            # allow it). Review round 4 B2-r4: '$0' in awk text was a non-overridable X.
            if force or _fb_protected_arg(args, env, local, work):
                st.add("X", "%s; in the text the guard could not fully analyse, the command word %s cannot be resolved and is used with a recursive/force flag or a protected path" % (why, unph(w[0])))
            elif destructive_text(unph(" ".join(w))):
                st.add("U", "%s; in the text the guard could not fully analyse, the command word %s cannot be resolved and is used with a destructive command" % (why, unph(w[0])))
            continue
        if base == "eval":
            run_str(" ".join(args))
            if _CD_WORD_RE.search(" ".join(args)) or "$" in " ".join(args):
                local.cwd = UV      # the string runs in this shell and may move it (fix round 5, M-2)
        elif base in SHELLS:
            args = shnorm([base] + list(args))[1:]
            for k, x in enumerate(args):
                if re.fullmatch(r"-[A-Za-z]*c[A-Za-z]*", x) and k + 1 < len(args):
                    run_str(args[k + 1])
                    break
        elif base == "trap" and args and not args[0].startswith("-"):
            run_str(args[0])
            if _CD_WORD_RE.search(args[0]):
                local.cwd = UV      # a trap body runs in this shell and can move it before a later command
        try:
            res = delete_targets(w)
        except Exception:
            res = None
            if destructive_text(s) and force:
                st.add("X", "%s; a recursive or forced delete could not be parsed: %s" % (why, unph(s)[:120]))
        if not res:
            continue
        kind, targets, extra = res
        for ss in extra.get("shell_strings", []):
            run_str(ss)
        hard = force or kind.startswith("git clean") or extra.get("find") is not None
        if extra.get("unknown_input"):
            found.append(("V", "%s reads its targets from input the guard cannot inspect" % kind))
        for tgt in targets:
            local.check_target(kind, tgt, env, extra.get("find"))
        for cls, msg in found:
            if cls == "P":
                st.add("P", msg)
            elif hard:
                st.add("X", "%s; %s — recursive or forced, so not overridable" % (why, msg))
            else:
                st.add("U", "%s; %s" % (why, msg))
        del found[:]


_FRAMES = [0]


def new_cwd(raw, env, st):
    """The working directory after moving to `raw` (a cd/pushd argument or a wrapper's chdir value), as one of:
    a resolved path (known), UV (LOST: the guard cannot name it), or None (guarded value, judged safe).
    A relative target while the cwd is already LOST stays LOST; a non-empty CDPATH makes a bare relative name
    ambiguous (bash searches CDPATH first), so it is LOST too."""
    s = expand(tilde(raw, st.cwd), env, st)
    if any(mk in s for mk in (TV, UV, CV)):
        return UV
    if SV in s:
        return None
    if GLOB_RE.search(s):
        return UV
    absolute = s.startswith("/") or s.startswith(HOMEVAR)
    pa = proc_alias(s) if s.startswith("/") else None
    if pa is not None and pa[0] == "cwd":
        return UV  # /proc/<pid>/cwd is a working directory the guard cannot name
    if not absolute and lost_cwd(st.cwd):
        return st.cwd
    cdpath = _dead_read(env.get("CDPATH"))
    if (isinstance(cdpath, str) and cdpath and not absolute and s not in (".", "..")
            and not s.startswith("./") and not s.startswith("../")):
        return UV
    return resolve_path(s, st.cwd)


_CD_WORD_RE = re.compile(r"(?<![\w./-])(?:cd|pushd|popd)(?![\w./-])")


def cwd_transition(base, args, cur, env, resolve):
    """The working directory after ONE `cd`/`pushd` command: the single implementation both the main walk and the
    degraded (fallback) walk call, so a fix cannot be applied to one copy only (review round 5 N-2).
    `args` are the words after the command name, `cur` the directory before it, `env` the variables known so far
    and `resolve(raw)` the caller's way of turning one path word into a directory (a path, UV = LOST, or None =
    a guarded value judged safe). A bare `cd` goes to the HOME the command text assigned (`resolve("~")` reads
    the tracked value), never to the startup HOME (review round 5 I-1)."""
    argv = [x for x in args if x == "-" or not x.startswith("-")]
    argv = [x for x in argv if x != "--"]
    if base == "pushd" and any(re.fullmatch(r"[+-]\d+", x) for x in args):
        return UV           # `pushd +N` / `-N` rotates the directory stack: the guard does not track it
    if base == "pushd" and "-n" in args:
        return cur          # `pushd -n DIR` adds to the stack WITHOUT changing the directory
    if not argv:
        return resolve("~") if base == "cd" else UV
    if argv[0] == "-":
        ov = _dead_read(env.get("OLDPWD", UV))
        return UV if (not isinstance(ov, str) or any(mk in ov for mk in MARKERS)) else ov
    return resolve(argv[0])


def analyse(text, st, depth=0):
    """`depth` counts how many times a STRING was re-parsed as code (eval, sh -c, a heredoc fed
    to a shell, a word that expands to several words): that is where obfuscation layers stack, so
    it stays bounded by MAX_DEPTH. Command substitutions and function calls do not raise `depth`
    (review round 4 B2-r4: ordinary libraries chain $(f) calls deeper than five levels); they are
    bounded by MAX_FRAMES, the total analysis nesting, and a function cannot re-enter itself."""
    root = _FRAMES[0] == 0
    _FRAMES[0] += 1
    try:
        _analyse(text, st, depth, root)
    finally:
        _FRAMES[0] -= 1


def _analyse(text, st, depth, root):
    raw = text
    text = join_continuations(text)
    _budget["chars"] += len(text)
    if _over_budget():
        raise _BudgetExhausted()
    if depth > MAX_DEPTH or _FRAMES[0] > MAX_FRAMES:
        fallback_scan(text, st, "nesting deeper than %d levels cannot be fully analysed"
                      % (MAX_DEPTH if depth > MAX_DEPTH else MAX_FRAMES))
        return
    # case-pattern alternations are labelled only in the top-level text and in proven function bodies
    alt = _alt_root(text, raw) if root else (_alt_body(text) if st.alt_body else None)
    info = []
    segs, heredocs, comments, problems = segment(text, alt, info)
    if problems and destructive_text(text):
        st.add("X", "the command cannot be parsed reliably (%s) and it contains a destructive command" % "; ".join(sorted(set(problems))))
    if root:
        for c, nested in comments:
            if nested:
                continue
            m = MARKER_RE.match(c.strip())
            if m:
                st.markers.append(m.group(1).strip())
    st.funcs.update(find_functions(text))

    def _shell_child(text, env, args):
        """State for a string run by a child shell: it sees the caller's variables (a prefix assignment
        or `env NAME=v` included); `sh -c STR a b` binds $0=a and $1..=rest; no args leaves $0 as the shell."""
        if args:
            vals = [expand(tilde(a, st.cwd), env, st) for a in args]
            ch = st.child(text, positional=vals[1:], zero=vals[0])
        else:
            ch = st.child(text)
        base_env = dict(env)
        for k in [k for k in ch.env if k.isdigit() or k in ("@", "*", "#")]:
            base_env[k] = ch.env[k]
        if not args:
            for k in [k for k in base_env if k.isdigit() or k in ("@", "*", "#")]:
                if k not in st.env:
                    del base_env[k]
        ch.env = base_env
        return ch

    def run_string(s, env, args=None, adopt=False, stdin=None):
        """Analyse a string a shell will execute; a lone variable reference is resolved first. `adopt` is for
        `eval`, which runs the string in the CURRENT shell: the working directory the string leaves is the
        caller's from then on (fix round 5, M-2); a string the guard cannot read leaves it LOST. `stdin`:
        the (descriptor,) of the input the string's statements read (eval, `sh -c` fed by a pipe)."""
        if re.fullmatch(r"\s*(?:\$\{?[A-Za-z_]\w*\}?|\0E\d+\0)\s*", s):
            s2 = expand(s, env, st)
            if not any(mk in s2 for mk in MARKERS):
                ch = _shell_child(s2, env, args)
                ch.stdin = stdin
                analyse(s2, ch, depth + 1)
                if adopt:
                    st.adopt_worlds = list(ch.out_worlds or [])
            elif TV in s2 or UV in s2 or CV in s2:
                if payload_may_feed(st, s2):
                    st.add("U", "a shell would run %s, whose value the guard cannot read, in a command that also contains a destructive command" % unph(s).strip())
                if adopt:
                    st.cwd = UV
            elif adopt:
                st.cwd = UV
            return
        s = unph(s)
        ch = _shell_child(s, env, args)
        ch.stdin = stdin
        analyse(s, ch, depth + 1)
        if adopt:
            # eval runs the string in THIS shell: every state it can leave (directory, variables, functions)
            # is the caller's from then on (PE-1/PE-5 2026-11-13; before, only the directory was adopted)
            st.adopt_worlds = list(ch.out_worlds or [])

    def arg_protected(args, env):
        """True when an argument of an unresolved command word is, as written, a protected path."""
        for a in args:
            if a.startswith("-"):
                continue
            v = expand(tilde(a, st.cwd), env, st)
            if strongest(v):
                continue
            for piece in brace_expand(v):
                path = st.link_resolve(resolve_path(piece, st.cwd))
                if glob_below_protected_child(path) or protected_reason(path):
                    return True
        return False

    def resolve_head(w, env, n=0):
        if not w:
            return w  # the command word expanded to wrappers only: nothing runs here
        head = w[0]
        if n > 4 or head in ("[", "[[", "{", "}", "!"):
            return w
        if "$" not in head and "\0E" not in head and "{" not in head and not GLOB_RE.search(head):
            return w
        if "$" not in head and "\0E" not in head:
            variants = brace_expand(head)
            if len(variants) > 1:
                # bash expands `{r,}m -rf X` to `rm m -rf X`: the first word runs, the rest are arguments
                return resolve_head(strip_wrappers(variants + w[1:]), env, n + 1)
            if GLOB_RE.search(head):
                pat = os.path.basename(head)
                hits = [c for c in DCMDS if fnmatch.fnmatchcase(c, pat)]
                for extra in hits[1:]:
                    t = shlex.join([extra] + [unph(x) for x in w[1:]])
                    analyse(t, st.child(t), depth + 1)
                if hits:
                    return [hits[0]] + w[1:]
            return w
        h2 = expand(head, env, st)
        mk = strongest(h2)
        if not mk:
            if h2 == head:
                return w  # nothing was resolved (e.g. an unterminated `$(`)
            if not h2.strip():
                # an empty command word disappears: the next word is the command
                return resolve_head(strip_wrappers(w[1:]), env, n + 1) if w[1:] else w
            if ARRAY_SEP in h2:
                parts = [x for x in h2.split(ARRAY_SEP) if x != ""]
            elif len(h2) > 4096:
                parts = h2.split()  # shlex is too slow on a huge value; plain splitting keeps the words
            else:
                try:
                    parts = shlex.split(h2)
                except ValueError:
                    parts = h2.split()
            return resolve_head(strip_wrappers(parts + w[1:]), env, n + 1) if parts else w
        # a guarded (${X:?}) command word is non-empty but still unknown: it can name a delete
        if any(RECUR_FLAG_RE.fullmatch(a) for a in w[1:]) or arg_protected(w[1:], env):
            st.add("V", "the command word %s is an expansion the guard cannot resolve, used with recursive/force flags or a protected path — it may be a destructive command; use a literal command" % unph(head))
            return w
        if mk == SV:
            return w
        if not h2.replace(TV, "").replace(UV, "").replace(CV, "").strip() and len(w) > 1:
            # an unknown, possibly empty command word: if it is empty the next word runs
            return resolve_head(strip_wrappers(w[1:]), env, n + 1)
        return w

    def xargs_shell(w, pipe, env):
        """`... | xargs [-I{}] sh -c STR [a b]`: the items become $0 $1.. (or replace {}) of STR."""
        repl, cmdw = xargs_split(w[1:])
        cmdw = strip_wrappers(cmdw)
        if not cmdw or os.path.basename(cmdw[0]) not in SHELLS:
            return
        cmdw = shnorm(cmdw)
        for k, x in enumerate(cmdw[1:], 1):
            if re.fullmatch(r"-[A-Za-z]*c[A-Za-z]*", x) and k + 1 < len(cmdw):
                script, extra = cmdw[k + 1], [a for a in cmdw[k + 2:] if a != "--"]
                break
        else:
            return
        known = pipe is not None and pipe[0] in ("find", "lit")
        items = [x for x in (pipe[1] if known else []) if x not in ("", "{}")]
        if known and pipe[0] == "lit" and len(pipe) > 2 and pipe[2]:
            items += [x for x in pipe[2].split("\0") if x.strip()]
        if repl:
            for it in (items if known else [XARGS_ITEM]):
                run_string(script.replace(repl, it), env, extra)
            return
        if known:
            run_string(script, env, extra + items)
            for it in items:
                run_string(script, env, extra + [it])
            if not items:
                run_string(script, env, extra)
        else:
            run_string(script, env, extra + [XARGS_ITEM])

    cwdbox = []

    def handle(seg_text, sep, prev):
        # a wrapper's chdir (env -C, sudo -D, ...) applies to ONE command: the cwd is put back afterwards
        saved = [st.cwd]
        cwdbox.append(saved)
        try:
            return _handle(seg_text, sep, prev)
        finally:
            cwdbox.pop()
            if len(saved) > 1:
                st.cwd = saved[0]

    def lit_desc(base, w, env):
        """What `echo`/`printf` with words w writes, as a pipe descriptor ("lit", items, text or None). A 4th
        field True marks output computed from a value the guard cannot know (piped into a shell: class U)."""
        raw_items = [x for x in w[1:] if not (x.startswith("-") and base == "echo")]
        vals = [expand(tilde(x, st.cwd), env, st) for x in w[1:]]
        text = None
        computed = any(strongest(v) for v in vals)
        if not computed:
            text = lit_output(base, vals)
        if text is None:
            return ("lit", raw_items, None, computed)
        items = [x for x in re.split(r"[\s\0]+", text) if x]
        items += [x for x in raw_items if x not in items]
        return ("lit", items, text)

    def psub_desc(body):
        """Descriptor of what `< <(body)` feeds: a literal echo/printf or a find is read, anything else is not."""
        ss = live_segments(body)
        if len(ss) == 1:
            w = strip_wrappers(words_of(ss[0][0]))
            b = os.path.basename(w[0]) if w else ""
            if b == "find":
                return ("find", find_paths(w) or ["."])
            if b in ("echo", "printf"):
                return lit_desc(b, w, dict(st.env))
        return ("other", None)

    def here_desc(tail):
        """Descriptor of the here-string(s) at the start of `tail` (`<<< WORD`)."""
        strs = herestrings(tail)[:1]
        vals = [expand(tilde(x, st.cwd), dict(st.env), st) for x in strs]
        if not strs or any(strongest(v) for v in vals):
            return ("lit", list(strs), None)
        return ("lit", [x for x in re.split(r"[\s\0]+", vals[0]) if x] or list(strs), vals[0])

    def redir_desc(r):
        """(descriptor,) for a closer / statement redirection, None when it gives no readable input (a file)."""
        if r[0] == "here":
            return (here_desc(r[1]),)
        if r[0] == "heredoc":
            return (("heredoc", None),)
        if r[0] == "psub":
            return (psub_desc(r[1]),)
        if r[0] == "fd":
            return (("other", None),)  # `<&3`: another descriptor, content unknown
        return None

    def writer_desc(seg_text, pin):
        """(descriptor,) of what a statement writes into its `>( )` bodies: for tee / cat what they READ, their own
        LAST input redirection when there is one (it beats the pipe, as in bash), else the pipe (`P | tee >(sh)`);
        a cat with a file operand writes that file (unknown); its literal output for echo / printf (`echo S >
        >(sh)`); unknown (None,) for anything else."""
        w = strip_wrappers(split_assign(words_of(seg_text))[1])
        b = os.path.basename(w[0]) if w else ""
        if b in ("tee", "cat"):
            own = _input_redir(seg_text)
            if b == "cat" and not all(x == "-" for x in w[1:] if x == "-" or not x.startswith("-")):
                return (None,)
            if own is not None:
                return redir_desc(own) or (None,)
            if pin is not None:
                return pin
        if b in ("echo", "printf"):
            return (lit_desc(b, w, dict(st.env)),)
        return (None,)

    def _handle(seg_text, sep, prev):
        pin = (prev,) if sep in ("|", "|&") else None
        wdesc = None
        for inner, writer_fed in balanced_subst_kinds(seg_text):
            ch = st.child(inner)
            # a $( ), backtick or <( ) body reads this statement's input; a >( ) body reads what it writes
            if writer_fed:
                if wdesc is None:
                    wdesc = writer_desc(seg_text, pin)
                ch.stdin = wdesc
            else:
                ch.stdin = pin
            analyse(inner, ch, depth)
            if isinstance(inner, _FunsubBody) and ch.out_worlds:
                # a bash 5.3 ${ cmd; } runs in THIS shell: its state is kept. Paths that leave different states
                # cannot be followed inside one statement, and merging them would lose a value (operator decision
                # 2026-11-13: no lossy merge): fail closed through the degraded check
                if _worlds_differ(ch.out_worlds):
                    raise _StateOverflow("a ${ ...; } substitution leaves alternative states")
                w0 = ch.out_worlds[0]
                st.cwd = w0.cwd
                st.env.clear()
                st.env.update(w0.env)
                st.fdefs = w0.fdefs
        words = words_of(seg_text)
        if not words:
            return None
        assigns, rest = split_assign(words)
        env = st.env
        if assigns and rest:
            env = dict(st.env)
        for a in assigns:
            m = ASSIGN_RE.match(a)
            st.apply_assign(m.group(1), m.group(3), bool(m.group(2)), env)
        # `${X:=v}` assigns X as a side effect of being expanded, even in `: "${X:=v}"`
        for x in rest:
            if "${" in x and _ASSIGN_PARAM_RE.search(x):
                expand(x, env, st)
        wrapped = []
        weff = []
        w = strip_wrappers(rest, wrapped, weff)
        if weff:
            cwdbox[-1].append(True)
            for e in weff:
                st.cwd = UV if e[0] == "lost" else new_cwd(e[1], env, st)
        if wrapped:
            if env is st.env:
                env = dict(st.env)
            for a in wrapped:
                if a == "-i":
                    env.clear()
                    continue
                m = ASSIGN_RE.match(a)
                if m:
                    st.apply_assign(m.group(1), m.group(3), bool(m.group(2)), env)
        if not w:
            return None
        w = resolve_head(w, env)
        if not w:
            return None
        hd0 = w[0]
        if ("$" in hd0 or "`" in hd0 or "\0E" in hd0) and strongest(expand(hd0, env, st)) in (TV, UV, CV):
            bodies = [b for b in set(st.funcs.values()) | {v[0] for v in st.fdefs.values()} if _stateful_body(b)]
            if bodies:
                # PE-1: a command word the guard cannot resolve may name a defined function whose body moves
                # the shell or assigns: either it did not (this state) or it did (what it changes is LOST)
                lw = _World(st.cwd, dict(st.env), st.fdefs, None, True, False)
                for b in bodies:
                    _lose_state(lw, b)
                st.adopt_worlds = [_World(st.cwd, st.env, st.fdefs, None, False, False), lw]
        sp = split_set(seg_text)
        if sp and len(w) > 1:
            w = [w[0]] + _split_words(w[1:], sp, env, st)
        if re.search(r"\s", w[0]) and not w[0].startswith("-"):
            t = unph(" ".join(w))
            analyse(t, st.child(t), depth + 1)
            return None
        base = os.path.basename(w[0])
        if base == "for" and len(w) >= 3 and w[2] == "in":
            vals = [expand(tilde(x, st.cwd), env, st) for x in w[3:]]
            if any(TV in v for v in vals):
                env[w[1]] = TV
            elif any(UV in v or CV in v for v in vals):
                env[w[1]] = UV
            else:
                env[w[1]] = st.loop_value(vals)
            return None
        if base in ("read", "mapfile", "readarray"):
            # data read at run time can be empty or anything: TAINTED (class V), like a positional parameter
            for nme in read_targets(base, w[1:]):
                env[nme] = TV
            return None
        if base == "set":
            if "--" in w:
                vals = [expand(x, env, st) for x in w[w.index("--") + 1:]]
                for k in [k for k in env if k.isdigit()]:
                    del env[k]
                for n, v in enumerate(vals, 1):
                    env[str(n)] = v
                env["@"] = env["*"] = ARRAY_SEP.join(vals)
            return None
        if base == "printf" and "-v" in w:
            k = w.index("-v")
            if k + 1 < len(w):
                fmt = w[k + 2] if k + 2 < len(w) else ""
                vals = [expand(tilde(x, st.cwd), env, st) for x in w[k + 2:]]
                out = None
                if not any(strongest(v) for v in vals) and vals:
                    out = sh_printf(vals[0], vals[1:])
                if out is None:
                    out = UV if "%" in fmt or "\\" in fmt else expand(fmt, env, st)
                if re.fullmatch(r"[A-Za-z_]\w*", w[k + 1]):
                    env[w[k + 1]] = out
            return None
        if base == "popd":
            st.cwd = UV  # the directory stack is not tracked: popd lands somewhere the guard cannot name
            return None
        if base in ("cd", "pushd"):
            old = st.cwd if isinstance(st.cwd, str) else UV
            new = cwd_transition(base, w[1:], st.cwd, env, lambda raw: new_cwd(raw, env, st))
            st.cwd = new
            st.env["OLDPWD"] = env["OLDPWD"] = old
            return None
        if base in DECLARERS:
            for x in w[1:]:
                m = ASSIGN_RE.match(x)
                if m:
                    st.apply_assign(m.group(1), m.group(3), bool(m.group(2)), env)
            return None
        if base == "ln" and any(x.startswith("-") and "s" in x for x in w[1:]):
            pos = [x for x in w[1:] if not x.startswith("-")]
            if len(pos) >= 2:
                tgt = expand(tilde(pos[0]), env, st)
                link = expand(tilde(pos[-1]), env, st)
                if not any(mk in tgt + link for mk in MARKERS):
                    st.links[strip_tail(resolve_path(link, st.cwd))] = strip_tail(resolve_path(tgt, st.cwd))
            return None
        # PE-1 (2026-11-13): a call runs the body defined on THIS path (st.fdefs) and the caller adopts the
        # states the body ends in. A function defined somewhere else in the text (later, in another branch, in
        # a string) may or may not be defined here: its body is still read, and the caller keeps both readings.
        fd = st.fdefs.get(base)
        maybe = fd is None and base in st.funcs
        if maybe:
            fd = (st.funcs[base], "brace")
        if fd is not None and base not in st.active:
            body, fkind = fd
            if body == st.funcs.get(base) and not _FDIV and base in inert_functions(st.funcs):
                return None  # nothing in the body (or what it calls) can delete, hide a command or change state
            _budget["funcs"] += 1
            if _budget["funcs"] > MAX_FUNC_EXPANSIONS:
                raise _BudgetExhausted()  # function expansions can grow exponentially
            st.active.add(base)
            try:
                pos = [expand(x, env, st) for x in w[1:]]
                ch = st.child(body, positional=pos)
                # the body reads the call's input: a pipe into the call, or a here-string on it
                ch.stdin = pin if pin is not None or not herestrings(seg_text) else (here_desc(seg_text[seg_text.find("<<<"):]),)
                # case-alternation labels only for a call in the top-level text (depth 0): a body
                # defined or called inside a re-parsed string (eval, sh -c, a heredoc fed to a shell)
                # keeps the pipe reading, even when its text equals a proven top-level definition
                ch.alt_body = depth == 0
                analyse(body, ch, depth)
            finally:
                st.active.discard(base)
            if fkind != "sub":  # a `f() ( ... )` body runs in a subshell: nothing to adopt
                res = _call_results(ch.out_worlds or [], st.env, body)
                if maybe:
                    res.append(_World(st.cwd, st.env, st.fdefs, None, False, False))
                st.adopt_worlds = res
            return None
        if fd is not None and _stateful_body(fd[0]):
            _lose_state(st, fd[0])  # a recursive call: what it leaves cannot be followed (LOST)
        if base in SHELLS:
            has_c = False
            w = shnorm(w)
            for k, x in enumerate(w[1:], 1):
                if re.fullmatch(r"-[A-Za-z]*c[A-Za-z]*", x) and k + 1 < len(w):
                    has_c = True
                    # `su -`, `su -l`, `su --login` start the string in the target user's home, not here
                    login = base == "su" and any(a in ("-", "-l", "--login") for a in w[1:k])
                    saved_cwd = st.cwd
                    if login:
                        st.cwd = UV
                    try:
                        run_string(w[k + 1], env, [a for a in w[k + 2:] if a != "--"] or None, stdin=pin)
                    finally:
                        st.cwd = saved_cwd
                    break
            if not has_c and base in STDIN_SHELLS and all(x.startswith("-") for x in w[1:]):
                for s in herestrings(seg_text):
                    run_string(s, env)
                if sep in ("|", "|&"):
                    if prev and prev[0] == "lit":
                        raw = [prev[2]] if len(prev) > 2 and prev[2] else []
                        for s in [unph(" ".join(prev[1]))] + [unph(x) for x in prev[1]] + raw:
                            analyse(s, st.child(s), depth + 1)
                        if len(prev) > 3 and prev[3]:
                            # PE-4 (R35): echo/printf of a value the guard cannot know writes code it cannot read
                            st.add("U", "code computed at run time (echo/printf of a value the guard cannot know) is piped into a shell — it could contain a destructive command")
                    elif not (prev and prev[0] == "heredoc"):
                        st.add("U", "code is piped into a shell from a source the guard cannot read — it could contain a destructive command")
        elif base == "eval":
            run_string(" ".join(w[1:]), env, adopt=True, stdin=pin)
        elif base == "trap" and len(w) > 1 and not w[1].startswith("-"):
            run_string(w[1], env, adopt=True)
            ran = st.adopt_worlds or []
            cur = _World(st.cwd, st.env, st.fdefs, None, False, False)
            if _CD_WORD_RE.search(w[1]):
                cur.cwd = UV  # a trap body (DEBUG/ERR/RETURN/EXIT) runs in this shell and can move it (review round 5 M-2)
            # PE-1/PE-5: the body may run before any later command (or never): both readings
            st.adopt_worlds = [cur] + ran
        elif INTERP_RE.fullmatch(base):
            # round 7: inline interpreter code (`python3 -c`, `perl -e`, `node -e`, `ruby -e`) that deletes a
            # tree. A literal protected argument is judged like `rm -rf <it>`; a computed argument is class V.
            # Script FILES run by an interpreter are not scanned (documented limit).
            for k, x in enumerate(w[1:], 1):
                if re.fullmatch(r"-[A-Za-z]*[ceE][A-Za-z]*|--eval|--command|-r", x) and k + 1 < len(w):
                    code = expand(w[k + 1], env, st)
                    for m in INTERP_DELETE_RE.finditer(code):
                        arg = m.group(1).strip()
                        lit = re.fullmatch(r"""(['"])([^'"]*)\1""", arg)
                        if lit:
                            st.check_target("rm -r", lit.group(2), env, None, False)
                        else:
                            st.add("V", "inline %s code deletes a tree whose path (%s) is computed at run time — the guard cannot know it; delete a literal, guarded path instead" % (base, arg[:60]))
                    break
        pipe = prev if sep in ("|", "|&") else None
        if base == "xargs":
            xargs_shell(w, pipe, env)
        res = delete_targets(w, pipe)
        if res:
            kind, targets, extra = res
            for s in extra.get("shell_strings", []):
                run_string(s, env)
            if extra.get("unknown_input"):
                st.add("V", "%s reads its targets from input the guard cannot inspect — pass explicit, guarded paths" % kind)
            for tgt in targets:
                st.check_target(kind, tgt, env, extra.get("find"), kind == "mv")
        if base == "find":
            return ("find", find_paths(w) or ["."])
        if base in ("echo", "printf"):
            return lit_desc(base, w, env)
        if base == "cat" and "<<" in seg_text:
            # cat passes its input on: its LAST input redirection decides it (a here-string is not a heredoc,
            # whose body is read with the heredoc; a later file, `< <(P)` or `<&N` is unknown content). With a
            # file operand other than `-`, cat writes that file: unknown content.
            own = _input_redir(seg_text)
            if own is not None and own[0] == "here":
                ops = [x for x in w[1:] if x == "-" or not x.startswith("-")]
                return here_desc(own[1]) if all(x == "-" for x in ops) else ("other", None)
            if own is not None and own[0] != "heredoc":
                return ("other", None)
            return ("heredoc", None)
        return ("other", None)

    # the compound structure is needed when input can reach a statement other than through its own pipe
    frames = enc = cuts = None
    if st.stdin is not None or "<" in text or any(sp in ("|", "|&") for _t, sp in segs):
        frames, enc, cuts = _stdin_frames(tuple(segs))
    src_at, armbar = {}, set()

    def stdin_of(k, h_text, h_sep, maybe_arm=False):
        """The input statement k reads when it is not (only) its own pipe's: None keeps the statement's own
        reading, () gives it no readable input, (descriptor,) hands it that input as a pipe would.
        maybe_arm: an unlabelled `| word) body` inside a case; when the case has an input, the body reads it
        (a real pipe there is a syntax error), otherwise the pipe reading is kept (fail closed)."""
        own = _input_redir(h_text, paths=False)
        if own is not None:
            # its own redirection wins: `< <(P)` and `<&N` are read like a pipe, `<&-` gives nothing readable, a
            # here-string / heredoc keeps today's handling; `< path` is not counted (it may name the input the
            # statement already has, PE-20)
            if own[0] in ("psub", "fd"):
                return redir_desc(own)
            return () if own[0] == "file" else None
        chain = enc[k] if enc is not None else ()
        if h_sep in ("|", "|&"):
            for fid in chain:
                f = frames[fid]
                if f[1] == k and f[4]:
                    return ()  # `P | { g() { sh; }; }`: a body defined here does not run here
                if f[1] == k and f[3] and f[5] is not None:
                    return redir_desc(f[5]) or ()  # `P | { sh; } <<< S`: the closer's redirection wins
            if not maybe_arm:
                return None
            got = enclosing(chain)
            return got if got else None
        return enclosing(chain)

    def enclosing(chain):
        """The input of the innermost compound in `chain` (or of this text) that has one."""
        for i in range(len(chain) - 1, -1, -1):
            f = frames[chain[i]]
            if f[4]:
                return None  # a function body is not run at its definition
            if f[5] is not None:
                return redir_desc(f[5])  # `} <<< S`, `done <<E`, `esac < <(P)`; `<&-` gives nothing readable
            if f[3] and f[6] in ("|", "|&"):
                if f[1] in armbar:
                    # `(a|b) { sh; }`: the bar before the compound is an unlabelled case pattern bar (stdin_of,
                    # maybe_arm): the body reads the case's input when the case has one, else the pipe reading
                    # is kept (fail closed)
                    got = enclosing(chain[:i])
                    if got:
                        return got
                return (src_at.get(f[1]),)  # `P | { ...; }`, `P | case ... esac`, `P | while ...; done`
        return st.stdin  # the input of the function call / eval / sh -c / $( ) this text runs in

    # ---- PE-1 / PE-5 (2026-11-13): walk the compound structure with alternative states (see _struct_tree) ----
    tree, has_stray = _struct_tree(text, segs, info)
    if root:
        fnames = frozenset({a or b for a, b in _FUNC_NAME_RE.findall(text)} | set(st.funcs))
        defs = _tree_defs(tree, []) + list(st.funcs.items())
        _REL[0] = _relevant_names(text, segs, heredocs, defs)
        _FDIV.clear()
        _LP[0] = "lastpipe" in text
        _RMAP[0], _RALL[0] = _func_summaries(defs, fnames, _REL[0])
        _KNOWN[0] = frozenset(b for _n, b in defs)
        _FNAMES[0] = frozenset(_RMAP[0])
        _FDOK.clear()
    rel = _REL[0]
    sinfo = _seg_infos(segs, _FNAMES[0])
    if True:  # a stray token is live-set rel (see _annotate_live), the walker joins the start state there
        keep_all = rel & (_SPECIAL_NAMES | {"#POS", "#OLD", "OLDPWD"})
        always = set()
        for seg, _sep in segs:  # an alias body may be read wherever the alias is used later
            if re.match(r"\s*alias\b", clean_segment(seg)):
                always.update(_WREF_RE.findall(seg))
        if root:
            out = set()
            for hd in heredocs:  # unquoted heredoc substitutions are read at the end (hd_worlds)
                if not hd[2]:
                    for inner in balanced_subst(hd[1]):
                        out.update(_WREF_RE.findall(inner))
                        if _WPOS_RE.search(inner):
                            out.add("#POS")
        else:
            out = set(rel)  # a body or string: what the caller reads afterwards is not known here
        _annotate_live(tree, sinfo, rel, out & rel | always, frozenset(keep_all | (always & rel)))
    start = _World(st.cwd, st.env, st.fdefs, None, True, False)
    pristine = _World(st.cwd, dict(st.env), st.fdefs, None, True, False) if has_stray else None
    ctx = []          # targets of break / continue / return: {"k": "loop" | "func", "b": [...], "c": [...]}
    ret_exits = []    # states at a `return` outside every function walked here (this text is a body)
    replay = [0]      # > 0 while a loop body is walked a second time (its statements cost budget again)
    ghost = [0]       # > 0 while unreachable statements are walked for their findings only

    def norm(ws, live=None):
        """Drop duplicate states (equal on every name a sensitive statement reads; at a list boundary, on every
        such name a later statement can still read, see _annotate_live); states equal on those but different
        on other names are merged as dead values (a later read of one is class X, see step). More than
        MAX_WORLDS states raise _StateOverflow (run(): class X when the text has a destructive command, and the
        degraded check)."""
        if len(ws) < 2:
            return ws
        groups = {}
        keyset = rel if live is None or not all(_fdefs_known(w.fdefs) for w in ws) else live
        for w in ws:
            groups.setdefault(_world_key(w, keyset), []).append(w)
        out = []
        for grp in groups.values():
            first = grp[0]
            if len(grp) > 1 and any(x.env is not first.env and _env_differs(x.env, first.env) for x in grp[1:]):
                m = _merge_worlds(grp, dead=True)
                m.prev = first.prev
                out.append(m)
            else:
                out.append(first)
        if len(out) > MAX_WORLDS:
            # operator decision 2026-11-13: more states than the guard follows is never merged (a merge loses the
            # values a later delete is judged on): the analysis stops and run() hands the text to the degraded check
            raise _StateOverflow("the command has more alternative paths (conditional cd, assignments or "
                                 "definitions) than the guard follows (%d)" % MAX_WORLDS)
        return out

    def bind(w):
        if not w.oe:
            w.env, w.oe = dict(w.env), True
        st.cwd, st.env, st.fdefs = w.cwd, w.env, w.fdefs

    def flow(word, ws):
        """`break` / `continue` / `return` hand the states to their target; the statements after them on
        this path do not run. A target this walk does not see (break outside a loop, return in a sourced
        text) is not followed: the path goes on (more readings, never fewer)."""
        if ghost[0]:
            return []
        for fr in reversed(ctx):
            if fr["k"] == "loop" and word != "return":
                fr["b" if word == "break" else "c"].extend(ws)
                return []
            if fr["k"] == "func":
                if word == "return":
                    fr["b"].extend(ws)
                    return []
                return ws
        if word == "return":
            ret_exits.extend(ws)
            return []
        return ws

    def step(ws, k, lout=None):
        h_text, h_sep, h_pipe = _alt_statement(segs, k)
        si = sinfo[k]
        seg_text, sep = segs[k]
        # round 3 (PE-7), on top of the structure walk: an UNLABELLED bar inside a case followed by `word) ...`
        # is a case arm or a syntax error; walk_pipe keeps both cwd readings for it (armbar), and its body reads
        # the case's input (stdin_of). The case is the innermost compound opened BEFORE this statement
        outer = [fid for fid in enc[k] if frames[fid][1] < k] if enc else []
        maybe_arm = (sep == "|" and h_sep == "|" and h_text is not None and not h_pipe and bool(outer)
                     and frames[outer[-1]][0] == "case" and _ALT_LAST_RE.fullmatch(h_text) is not None)
        if maybe_arm:
            armbar.add(k)
        # the producer feeding this statement, for the compounds it opens (enclosing): one per path, or unknown
        # when the paths disagree (a pipe from an unknown producer into a shell is class U: fail closed)
        if ws:
            ps = {repr(w.prev) for w in ws}
            src_at[k] = ws[0].prev if len(ps) == 1 else ("other", None)
        tail = None
        if h_text is not None and cuts is not None and cuts[k] is not None and h_text == seg_text:
            # `sh ) <<< S`: the statement is `sh`; the closer and its redirection are the subshell's
            h_text, tail = h_text[:cuts[k]], h_text[cuts[k]:]
        out = []
        for idx, w in enumerate(ws):
            if h_text is None:
                w.prev = None
                out.append(w)
                continue
            if idx or replay[0]:
                _budget["chars"] += len(h_text)  # the same statement analysed again for another state
                if _over_budget():
                    raise _BudgetExhausted()
            bind(w)
            cwd0 = st.cwd
            st.adopt_worlds = None
            hit0, _HIT[0] = _HIT[0], False
            nf = len(st.findings)
            try:
                e_sep, e_prev = h_sep, w.prev
                if enc is not None or st.stdin is not None:
                    got = stdin_of(k, h_text, h_sep, maybe_arm)
                    if got is not None:
                        e_sep, e_prev = ("|", got[0]) if got else ("\n", None)
                p = handle(h_text, e_sep, e_prev)
                if tail is not None:
                    handle(tail, "\n", None)  # the closer's redirection: its substitutions are still analysed
                if _HIT[0]:
                    if si.strict or len(st.findings) > nf:
                        # a value merged as unused (liveness) is read where it matters: fail closed
                        st.add("X", "the guard merged alternative values of a variable it judged unused, and this "
                                    "statement reads it (%s) — split the command or make the assignments "
                                    "unconditional" % h_text.strip()[:80])
                    else:
                        for nm in si.defs:  # what it assigns from the merged value stays merged
                            if nm in st.env and type(st.env[nm]) is not _DeadStr:
                                st.env[nm] = _DeadStr(st.env[nm])
            finally:
                _HIT[0] = hit0
            if h_pipe:
                st.cwd = cwd0  # read as a pipeline element (a case-alternation shape that did not fit)
            if st.fdefs is not w.fdefs:
                w.of = False
            w.cwd, w.env, w.fdefs, w.prev = st.cwd, st.env, st.fdefs, p
            res = [w]
            if st.adopt_worlds is not None:
                res = st.adopt_worlds
                st.adopt_worlds = None
                for a in res:
                    a.prev = p
                    if h_pipe:
                        a.cwd = cwd0
            m = _FLOW_RE.match(clean_segment(h_text))
            if m:
                res = flow(m.group(1), res)
            out.extend(res)
        return norm(out, lout)

    def walk_ghost(items, w):
        ghost[0] += 1
        try:
            walk_list(items, [w.peek()])
        finally:
            ghost[0] -= 1

    def walk_list(items, ws):
        i, n = 0, len(items)
        while i < n:
            j = i + 1
            while j < n and items[j].op != ";":
                j += 1
            nxt = walk_andor(items[i:j], ws)
            if not nxt and j < n:
                walk_ghost(items[j:], ws[0])  # unreachable here: still read for its findings
                return []
            if j < n:
                for x in nxt:
                    x.prev = None  # a pipe producer matters only inside its own and-or list
                nxt = norm(nxt, items[j].live)
            ws, i = nxt, j
        return ws

    def subsh(ws, run, keep_cwd=False):
        """Something bash runs in a subshell (a pipeline element, an async list): nothing it does persists.
        The reading before this fix kept its variables (and, for an async list, its directory): the result
        is the state before it plus the state after it with the directory put back."""
        out = []
        for b in ws:
            res = run([b.fork()])
            if not keep_cwd:
                for r in res:
                    r.cwd = b.cwd
            out.append(b)
            out.extend(res)
        return norm(out)

    def walk_andor(items, ws):
        def core(cur):
            pipes, ops = [[items[0]]], []
            for it in items[1:]:
                if it.op == "|":
                    pipes[-1].append(it)
                else:
                    ops.append(it.op)
                    pipes.append([it])
            cur = walk_pipe(pipes[0], cur)
            for p in pipes[1:]:
                # after && / || (or a bar only one reader labels) the pipeline may or may not run
                cur = norm(cur + walk_pipe(p, _fork_all(cur)), p[-1].lout) if cur else cur
            return cur
        if items[-1].bg:
            return subsh(ws, core)
        return core(ws)

    def walk_pipe(elems, ws):
        if len(elems) == 1:
            return walk_item(elems[0], ws)

        def run(cur):
            for idx, e in enumerate(elems):
                keep = _LP[0] and idx == len(elems) - 1
                nxt = []
                for c in cur:
                    cwd0 = c.cwd
                    rs = walk_item(e, [c])
                    if not keep:
                        # an unlabelled case arm (step, maybe_arm, round 3 PE-7) is an arm or a syntax error: its
                        # cwd may be kept (an arm) as well as put back (a pipeline element)
                        kept = ([r.peek() for r in rs if r.cwd != cwd0]
                                if isinstance(e, _SStmt) and e.k in armbar else [])
                        for r in rs:
                            r.cwd = cwd0  # each element is a subshell
                        rs = rs + kept
                    nxt.extend(rs)
                if not nxt:
                    if idx + 1 < len(elems):
                        walk_ghost(elems[idx + 1:], cur[0])
                    return []
                cur = norm(nxt)
            return cur
        return subsh(ws, run, keep_cwd=True)

    def walk_loop(it, ws):
        c0 = walk_list(it.cond, ws)
        exits, brks = list(c0), []

        def body_pass(cur):
            fr = {"k": "loop", "b": [], "c": []}
            ctx.append(fr)
            try:
                r = walk_list(it.body, cur)
            finally:
                ctx.pop()
            brks.extend(fr["b"])
            return norm(r + fr["c"])
        c1 = walk_list(it.cond, body_pass(_fork_all(c0))) if c0 else []
        exits.extend(c1)
        k0 = {_world_key(w, rel) for w in c0}
        if c1 and any(_world_key(w, rel) not in k0 for w in c1):
            replay[0] += 1
            try:
                c2 = walk_list(it.cond, body_pass(_fork_all(c1)))
            finally:
                replay[0] -= 1
            exits.extend(c2)
            k1 = k0 | {_world_key(w, rel) for w in c1}
            if any(_world_key(w, rel) not in k1 for w in c2):
                # the second pass still reached new states. When only COMBINATIONS of already-seen values
                # grow (option parsing: each pass sets another variable to one of its few values), the
                # product of the seen values is a candidate invariant: it holds when one more pass from
                # every combination reaches no state outside it, and then every pass of the loop stays in
                # it. Otherwise (a value that keeps changing: a relative cd, an accumulator the guard must
                # read) the loop is not followed. Operator decision 2026-11-13: no widening to LOST; the
                # text goes to the degraded check (run())
                inv = _loop_invariant(c0 + c1 + c2, rel)
                if inv is None:
                    raise _StateOverflow("a loop changes the state on every pass the guard follows (2)")
                kinv = {_world_key(w, rel) for w in inv}
                replay[0] += 1
                try:
                    c3 = walk_list(it.cond, body_pass(_fork_all(inv)))
                finally:
                    replay[0] -= 1
                if any(_world_key(w, rel) not in kinv for w in c3):
                    raise _StateOverflow("a loop changes the state on every pass the guard follows (2)")
                exits.extend(inv)
                exits.extend(c3)
        return norm(exits + brks, it.lout)

    def walk_case(it, ws):
        base = walk_list(it.hdr, ws)
        outs, fall, testing = list(base), [], []
        for body, term in it.arms:
            r = walk_list(body, _fork_all(base) + fall + _fork_all(testing))
            fall = []
            if term == ";&":
                fall = r          # falls through into the next arm's body
            else:
                outs.extend(r)
                if term == ";;&":
                    testing = norm(testing + r)  # goes on testing the next patterns
        return norm(outs + fall, it.lout)

    def walk_def(it, ws):
        # the body runs only when the function is called: read it now for its findings (with the state of
        # each path here), then put that state back and record the definition
        fr = {"k": "func", "b": [], "c": []}
        ctx.append(fr)
        try:
            walk_list(it.items, [w.peek() for w in ws])
        finally:
            ctx.pop()
        val = (it.body_text, it.dkind or "brace")
        if st.funcs.get(it.name) != it.body_text:
            _FDIV.add(it.name)
        made = {}
        for w in ws:
            nd = made.get(id(w.fdefs))
            if nd is None:
                nd = dict(w.fdefs)
                nd[it.name] = val
                nd = made[id(w.fdefs)] = _fd_intern(nd, w.fdefs, it.name)
            w.fdefs, w.of = nd, False
        return ws

    def walk_item(it, ws):
        if isinstance(it, _SStmt):
            return step(ws, it.k, it.lout)
        kind = it.kind
        if kind == "brace":
            r = walk_list(it.items, ws)
        elif kind == "sub":
            r = []
            for b in ws:
                inner = walk_list(it.items, [b.fork()])
                if inner:
                    ps = {repr(x.prev) for x in inner}
                    b.prev = inner[0].prev if len(ps) == 1 else ("other", None)
                r.append(b)
            r = norm(r, it.lout)
        elif kind == "if":
            cur, outs = ws, []
            for cond, body in it.branches:
                c = walk_list(cond, cur)
                outs.extend(walk_list(body, _fork_all(c)))
                cur = c
            outs.extend(walk_list(it.else_, cur) if it.else_ is not None else cur)
            r = norm(outs, it.lout)
        elif kind == "case":
            r = walk_case(it, ws)
        elif kind == "loop":
            r = walk_loop(it, ws)
        elif kind == "def":
            r = walk_def(it, ws)
        else:  # a structure token that does not match: the text before it may not have run
            r = norm(ws + [pristine.peek()]) if pristine is not None else ws
        if it.tail and r:
            r = walk_list(it.tail, r)
        return r

    final = walk_list(tree, [start])
    outw = norm(final + ret_exits) if ret_exits else final
    if not outw:
        outw = [start.peek()]
    for hw in (outw if heredocs else ()):  # every state (at most MAX_WORLDS): no merge
        bind(hw)
        for seg_text, body, quoted, stages in heredocs:
            sw = strip_wrappers(words_of(seg_text))
            head = os.path.basename(sw[0]) if sw else ""
            stage_heads = []
            for stg in stages:
                sws = strip_wrappers(words_of(stg))
                stage_heads.append(os.path.basename(sws[0]) if sws else "")
            if not quoted:
                for inner in balanced_subst(body):
                    analyse(inner, st.child(inner), depth)
            writes_file = ">" in seg_text or head == "tee"
            shellish = ("bash", "sh", "zsh", "dash", "ksh", "source", ".", "su", "eval")

            def starts_shell(t):
                ws = words_of(t)
                if not ws:
                    return False
                b0 = os.path.basename(ws[0])
                if b0 in ("sudo", "doas", "pkexec", "run0") and any(x in ("--shell", "--login") or re.fullmatch(r"-[A-Za-z]*[si][A-Za-z]*", x) for x in ws[1:]):
                    return True
                sw2 = strip_wrappers(ws)
                h2 = os.path.basename(sw2[0]) if sw2 else ""
                if h2 in shellish:
                    return True
                return h2 == "xargs" and any(os.path.basename(x) in shellish for x in sw2[1:])

            def subst_shell(t, owner, d=0):
                # PE-15: a substitution body that starts a shell and reads the heredoc: any kind in a later stage or a
                # called function (it reads that statement's input) or nested in such a body, only a >( ) in the owner
                # (`tee >(sh) <<E`: it reads what the owner writes; the owner's $( ) and <( ) read the outer input).
                # Deeper than the nesting limit: read as a shell (the body is analysed, fail closed)
                if d > 40:
                    return True
                return any((wf or not owner) and (any(starts_shell(pc) for pc in re.split(r"[;&|\n]+", inner))
                                                  or subst_shell(inner, False, d + 1))
                           for inner, wf in balanced_subst_kinds(t))

            feeds_shell = head in shellish or starts_shell(seg_text) or any(starts_shell(t) for t in stages)
            # a function the heredoc reaches as the owner or as a later stage (`cat <<E | g`, round 3) runs its
            # body with the heredoc as input
            for fh in [head] + stage_heads:
                if feeds_shell:
                    break
                if fh in st.funcs:
                    feeds_shell = (any(starts_shell(pc) for pc in re.split(r"[;&|\n{}]+", st.funcs[fh]))
                                   or subst_shell(st.funcs[fh], False))
            if not feeds_shell:
                # the `<<` may sit inside a substitution of the owner statement: `x=$(bash <<E); y=$(...)`
                for inner in balanced_subst(seg_text):
                    if "<<" in inner and any(starts_shell(pc) for pc in re.split(r"[;&|\n]+", inner)):
                        feeds_shell = True
                        break
            psub_shell = subst_shell(seg_text, True) or any(subst_shell(t, False) for t in stages)
            if head in ("cat", "tee") and writes_file and not psub_shell:
                dest = heredoc_dest(seg_text, head)
                if scriptish(dest, body):
                    code = script_text(dest, body, extless_is_script=True)
                    code = body if code is None else code
                    analyse(code, st.child(code, fresh=True), depth + 1)
            elif feeds_shell or psub_shell:
                analyse(body, st.child(body, fresh=True), depth + 1)
    st.out_worlds = outw
    # every caller that follows states reads out_worlds; the state left bound here is read by nothing
    bind(outw[0])


def heredoc_dest(seg_text, head):
    m = list(re.finditer(r">>?\s*([^\s;&|<>()]+)", seg_text))
    if m:
        return m[-1].group(1)
    if head == "tee":
        pos = [x for x in words_of(seg_text)[1:] if not x.startswith("-")]
        return pos[-1] if pos else ""
    return ""


SHEBANG_SHELL_RE = re.compile(r"\s*#!.*\b(ba|z|da|k)?sh\b")


def file_kind(path, body, head="", extless_is_script=False):
    """ONE rule set for 'is this file code a shell/build tool will run' (used for Write/Edit/MultiEdit content
    and for heredoc destinations). Returns shell|make|just|yaml|docker, or None for data.
    `head` is the existing on-disk start of the file (Edit/MultiEdit); `extless_is_script` is the fail-closed
    reading used when the destination is only a name in a command and the content is unknown."""
    path = path or ""
    low = os.path.basename(path).lower()
    ext = os.path.splitext(low)[1]
    if ext in (".sh", ".bash", ".zsh", ".ksh") or SHEBANG_SHELL_RE.match(body) or (head and SHEBANG_SHELL_RE.match(head)):
        return "shell"
    if low in ("makefile", "gnumakefile") or ext == ".mk":
        return "make"
    if low == "justfile":
        return "just"
    if low == ".gitlab-ci.yml" or re.search(r"(^|/)\.github/workflows/[^/]+\.ya?ml$", path):
        return "yaml"
    if re.match(r"(dockerfile|containerfile)(\..+)?$", low) or re.search(r"\.(dockerfile|containerfile)$", low):
        return "docker"
    if extless_is_script and (not path or "$" in path or ext == ""):
        return "shell"
    return None


def scriptish(dest, body):
    return body.startswith("#!") or file_kind(dest, body, extless_is_script=True) is not None


def make_lines(body, just=False):
    out = []
    for line in body.split("\n"):
        if line[:1] == "\t" or (just and line[:1] == " " and line.strip()):
            l = line.strip()
            l = re.sub(r"^[@\-+]+", "", l)
            l = l.replace("$(RM)", "rm -f").replace("${RM}", "rm -f").replace("$$", "$")
            l = re.sub(r"\$\(([A-Za-z_][\w-]*)\)", r"${\1}", l)
            out.append(l)
    return "\n".join(out)


def yaml_lines(body):
    out = []
    for line in body.split("\n"):
        l = line.strip()
        l = re.sub(r"^-\s+", "", l)
        l = re.sub(r"^(?:run|script|command|cmd|shell|before_script|after_script)\s*:\s*", "", l)
        l = l.strip()
        if len(l) > 1 and l[0] == l[-1] and l[0] in "'\"":
            l = l[1:-1]
        if l in ("|", ">", "|-", ">-"):
            continue
        out.append(l)
    return "\n".join(out)


def script_text(path, body, head="", extless_is_script=False):
    """The part of a written file that a shell would execute, or None when the file is data."""
    kind = file_kind(path, body, head, extless_is_script)
    if kind == "shell":
        return body
    if kind == "make":
        return make_lines(body)
    if kind == "just":
        return make_lines(body, just=True)
    if kind == "yaml":
        return yaml_lines(body)
    if kind == "docker":
        return "\n".join(re.sub(r"^\s*RUN\s+", "", l) for l in body.split("\n") if re.match(r"\s*RUN\s", l))
    return None


def disk_head(path, n=512):
    """First bytes of an existing file (for the shebang of a file being edited), "" when unreadable."""
    try:
        with open(path, "rb") as fh:
            return fh.read(n).decode("utf-8", "replace")
    except (OSError, ValueError):
        return ""


def early_marker(text):
    """The marker on line 1, or on line 2 when line 1 is a shebang; None otherwise."""
    lines = text.split("\n", 2)
    for k, line in enumerate(lines[:2]):
        if k == 0 and line.startswith("#!"):
            continue
        m = MARKER_RE.match(line.strip())
        return m.group(1).strip() if m else None
    return None


def run(payload):
    _start_budget()
    _FRAMES[0] = 0
    _ARITH_WORK[0] = 0
    _balanced_subst_cached.cache_clear()  # its results depend on the per-run arith budget
    tool = payload.get("tool_name", "")
    ti = payload.get("tool_input", {}) or {}
    texts = []
    _DEST_NAME[0] = ""
    if tool == "Bash":
        cmd = ti.get("command", "")
        if not isinstance(cmd, str):
            print("guardrails: BLOCKED — §11.4.287 class X: the command is not a string (%s), so it cannot be inspected (fail closed)" % type(cmd).__name__, file=sys.stderr)
            return 2
        texts.append(cmd)
    elif tool in ("Write", "Edit", "MultiEdit"):
        path = ti.get("file_path", "") or ""
        body = ti.get("content") or ti.get("new_string") or ""
        if tool == "MultiEdit":
            body = "\n".join(str(e.get("new_string", "")) for e in ti.get("edits", []) or [])
        if not isinstance(body, str):
            print("guardrails: BLOCKED — §11.4.287 class X: the content is not a string (%s), so it cannot be inspected (fail closed)" % type(body).__name__, file=sys.stderr)
            return 2
        head = ""
        if tool in ("Edit", "MultiEdit"):
            head = disk_head(path)
            if not head:  # file unreadable: the text being replaced is the best available context
                olds = [str(e.get("old_string", "")) for e in ti.get("edits", []) or []] if tool == "MultiEdit" else [str(ti.get("old_string", ""))]
                head = next((o for o in olds if SHEBANG_SHELL_RE.match(o)), "")
        _DEST_NAME[0] = posixpath.basename(path) if isinstance(path, str) else ""
        text = script_text(path, body, head)
        if text is not None:
            texts.append(text)
    # A shell fed text on stdin silently DROPS NUL bytes (measured: `printf 'echo ho\0me' | bash` prints
    # `home`), so `rm -rf /ho<NUL>me` runs as `rm -rf /home`. The guard's own sentinels use NUL, and
    # realpath() raises ValueError on one, so the original text is analysed AND the NUL-stripped text the
    # shell would actually execute (§11.4.287; was a silent allow, see canon_self_scan_triage_2026_10_31.md).
    texts = texts + [t.replace("\0", "") for t in texts if "\0" in t]
    findings, markers = [], []
    pcwd = payload.get("cwd")
    start_cwd = None
    if tool == "Bash" and isinstance(pcwd, str) and pcwd.startswith("/") and "\0" not in pcwd:
        # the hook payload's cwd is where a Bash command really runs: relative targets (`./*`, `.`,
        # `..`, `Projects`) are judged against it. A Write/Edit script body runs elsewhere (cwd unknown).
        start_cwd = posixpath.normpath(pcwd)
    _SCRIPT_TEXT[0] = "\n".join(texts)
    for t in texts:
        st = State(t, findings=findings, markers=markers, cwd=start_cwd)
        try:
            analyse(t, st)
        except _StateOverflow as exc:
            # operator decision 2026-11-13: fail closed through the existing degraded check, never overridable
            _budget["hit"] = True
            if destructive_text(t):
                findings.append(("X", "%s, and it contains a destructive command — the guard does not merge them "
                                      "(fail closed); split the command or make the state changes unconditional"
                                      % exc.why))
            fallback_scan(t, State(t, findings=findings, markers=[]), exc.why)
        except _BudgetExhausted:
            _budget["hit"] = True
            fallback_scan(t, State(t, findings=findings, markers=[]),
                          "the analysis budget ran out (%d characters of work, %d function expansions, or the %gs clock)" % (MAX_WORK_CHARS, MAX_FUNC_EXPANSIONS, _budget["secs"]))
        except Exception as exc:  # an analysis bug must never allow an uninspected command
            findings.append(("X", "internal failure in the guard (%s: %s) — the command was not fully inspected; blocked (fail closed)" % (type(exc).__name__, exc)))
            fallback_scan(t, State(t, findings=findings, markers=[]), "the full analysis failed")
    # a statement read once per alternative state (PE-1/PE-5) reports the same finding once
    findings[:] = list(dict.fromkeys(findings))
    if not findings:
        return 0
    if _budget["hit"]:
        # under budget exhaustion only a marker the guard is guaranteed to have read counts
        markers = [m for m in (early_marker(t) for t in texts) if m]
    marker = markers[0] if markers else None
    hard = ("P", "X")
    blocking = [f for f in findings if f[0] in hard or marker is None]
    for cls, msg in findings:
        tag = "BLOCKED" if (cls in hard or marker is None) else "WARNING (allowed by '# guardrails:allow %s')" % marker
        print("guardrails: %s — §11.4.287 class %s: %s" % (tag, cls, msg), file=sys.stderr)
    if blocking:
        print("Use scripts/lib/safe_rm.sh (safe_rm_rf), guard variables with ${VAR:?}, and never reassign HOME from an expansion that can be empty. Classes P and X are not overridable.", file=sys.stderr)
        return 2
    return 0


_RAW_FIELD_RE = re.compile(r'"(command|content|new_string)"\s*:\s*"((?:[^"\\]|\\.)*)', re.S)


def raw_candidates(raw):
    """Texts to inspect when the payload is not valid JSON (truncated, mangled): every `command` / `content` /
    `new_string` string value found by a tolerant scan (an unterminated last value included), JSON-unescaped
    as far as it parses, plus the raw text itself."""
    out = []
    for m in _RAW_FIELD_RE.finditer(raw):
        val = m.group(2)
        try:
            val = json.loads('"' + val + '"')
        except Exception:
            val = val.replace("\\n", "\n").replace('\\"', '"').replace("\\\\", "\\")
        out.append((m.group(1), val))
    return out


def raw_scan(raw):
    """Unparsable payload: the guard still cannot know the intent (allow-by-default, §11.4.201(4) tension,
    documented), but a destructive command visible in the raw text is blocked with the same analysis a
    well-formed payload gets. Returns 2 on a block, 0 otherwise."""
    cands = [("command", v) if k == "command" else ("content", v) for k, v in raw_candidates(raw)]
    cands.append(("command", raw))
    for kind, text in cands:
        if not text.strip():
            continue
        payload = {"tool_name": "Bash", "tool_input": {"command": text}}
        try:
            if run(payload) == 2:
                return 2
        except Exception:
            return 2
    return 0


def main():
    raw = sys.stdin.read()
    try:
        payload = json.loads(raw)
    except Exception:
        if raw_scan(raw) == 2:
            print("guard-destructive-paths: BLOCKED — the payload is not valid JSON, but a destructive command is visible in its raw text (§11.4.287; unparsable input is otherwise allowed because the guard cannot know the intent)", file=sys.stderr)
            return 2
        print("guard-destructive-paths: WARNING — unparsable payload, allowing (cannot inspect)", file=sys.stderr)
        return 0
    try:
        return run(payload)
    except Exception as exc:  # fail closed: an uninspected command is never allowed
        print("guard-destructive-paths: ERROR — internal failure (%s: %s); BLOCKED, the command could not be inspected (fail closed)" % (type(exc).__name__, exc), file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
