#!/usr/bin/env python3
"""scripts/gates/lib/gate_env_census.py -- static census of ambient environment reads in gate scripts (11.4.201(6)-(8)).

A gate verdict must not be changeable by a stray environment variable. This instrument lists, per gate file, every
variable the file READS but never ASSIGNS (an "ambient read": its value can only come from the environment), plus every
explicit environment read (printenv NAME, python os.environ / os.getenv, awk ENVIRON["NAME"], perl $ENV{NAME}, jq env.NAME /
$ENV.NAME, node process.env.NAME, `env | grep ^NAME=`, declare -p NAME, bash ${!NAME}-free forms).

Forms covered (shell text outside single quotes and outside quoted heredoc bodies):
    $NAME  ${NAME}  ${NAME:-x}  ${NAME-x}  ${NAME:=x}  ${NAME=x}  ${NAME:+x}  ${NAME:?x}  ${#NAME}  ${NAME[..]}  [ -n "$NAME" ]
    printenv NAME ; [[ -v NAME ]] ; declare -p NAME ; ${!NAME} is reported as INDIRECT (the census cannot resolve it: a finding).
Forms covered everywhere (also inside single quotes / quoted heredocs, i.e. embedded python / awk / perl / jq / node programs):
    os.environ["N"] os.environ.get("N") os.getenv("N") environ["N"] ENVIRON["N"] $ENV{N} env.N $ENV.N process.env.N
    process.env["N"]; a python alias (`from os import environ as E`, `E = os.environ`, `import os as o`) is followed.

WHICH quoted text counts as jq code (the `jq-env` row). A quoted region is jq code when the SIMPLE COMMAND that owns it
runs jq/yq/gojq (`_region_owner`), or assigned to a variable a jq command line expands, or written to a file a jq command
line names -- and a DOUBLE-quoted region is jq code when it is the PROGRAM OPERAND of a jq invocation whatever the quoting
(`jq -n "env | keys"` and the same program written with every dollar escaped: CON-066), decided by `is_jq_program` on that
simple command only, skipping the options that consume words, so a data value (`jq -n --arg x "env"`), a program read from
a file (`jq -f p.jq "env"`) and a region with an unescaped dollar (the shell expands it, so it is not a jq program) stay
quiet. Interpreter detection is PER SIMPLE COMMAND, not per line (CON-036 cast 3): `awk -f f in; "$J" -n 'env | keys'` is
not disowned by awk.

INDIRECT / UNRESOLVED reads (kind=indirect, always a finding; they can be covered ONLY by an allowlist row naming the
pseudo-variable, because the census cannot say WHICH variable is read -- indirect reads need allowlist rows):
    pseudo-variable      form
    os.environ           whole-environment python use: dict(os.environ) os.environ.copy() os.environ.items() **os.environ ...
    process.env          whole-environment node use (Object.keys(process.env), {...process.env})
    %ENV                 perl whole-hash or non-literal $ENV{$k}
    <env-dump>           `env` / `printenv` with no variable name (env | grep ^X= also reports X as env-api)
    <declare-dump>       declare -p / typeset -p / export -p / compgen -e|-v / bare `set`
    <eval>#<sha12>       `eval` whose argument is built from an expansion (the code it runs is not visible); <sha12> is
                         the first 12 hex digits of sha256(the stripped source line), so each eval needs its own row
    <proc-environ>       a read of /proc/<pid>/environ
    jq-env               jq bare `env` / `$ENV`
    <name>               ${!name}, os.environ.get(name), getenv(name), ENVIRON[name] with a non-literal key

A variable counts as ASSIGNED when the file (or a file it sources) contains, IN COMMAND POSITION (a `NAME=value` word that is
only an argument, or a prefix assignment `NAME=1 cmd` which lasts for that one command, does not count): NAME=, NAME+=,
local NAME[=], declare/typeset NAME=..  (NAME alone only with -a/-A), readonly/export NAME=.. (a bare `export NAME` /
`readonly NAME` / `declare -x NAME` does NOT assign: it re-exports the AMBIENT value), read [-opts] .. NAME, for NAME in,
printf -v NAME, mapfile/readarray .. NAME, getopts .. NAME, or cm_gate_env_set NAME (the guarded-override helper: its OUTVAR
is a local result, its ENV_NAME is a GUARDED read reported with kind=guarded). A read whose FIRST occurrence (in file order)
precedes the first assignment AND uses a default-bearing form (${N:-..}, ${N-..}, ${N:=..}, ${N=..}) is reported as
kind=ambient-default (the default form only makes sense when the value may come from outside): conservative, a finding.

SOURCE CLOSURE (--closure): every file reachable by `.` / `source` is censused. A source argument is resolved for real:
a literal path, `$VAR/rel/path` and `"$(...)/rel/path"` (the tail after the last expansion is tried against the script's
directory, every ancestor up to the root, and the root), a whole variable (`. "$LIB"`), or a `<dir>/<variable>` whose final
component is the variable (`. "$ROOT/$LIB_REL"`) — both forms of the last kind through ITS assignments in the file, the value
tried against the same directories (including `for f in dir/*.sh`). A bare concatenation (`x$LIB`, `$A$B`) is NOT resolved
that way: there the expansion is part of one component, so resolving it alone would census a file the statement does not
source. A source statement that cannot be resolved to a file is NOT skipped silently: the run
prints `UNRESOLVED-SOURCE file:line token` on stderr and exits 2 (BLIND).

BEST-EFFORT TRIPWIRE, NOT A PROOF (honest boundary, precedent: the 11.4.287 destructive-path guard). This is a static TEXT scan.
It does NOT detect: `declare -n` namerefs; a bare `declare | grep`-style dump pipeline beyond the forms listed above;
python `getattr(os, "environ")` / `posix.environ`; ruby `ENV[...]`
and other languages not listed; variables inherited by a child process the gate runs (that tool's read, not the gate's);
PATH/HOME (SPECIAL, above); gates in nested directories (only scripts/gates/cm_*.sh are enumerated, not scripts/gates/*/cm_*.sh);
`JEV_GATE_TIMEOUT=0` (a numeric knob that disables a timeout, not a name read). BASH_SOURCE is in SPECIAL: that is safe in bash
gates, but a POSIX-sh-capable library can receive an ambient BASH_SOURCE (dash/busybox import it; bash keeps an imported scalar),
so execution_record.sh uses it only after a content-sentinel check. `[ -v X ]`, `test -v X` and `printenv "$n"` ARE detected
(the last as <printenv-var>, indirect). A clean census means none of the detected forms were found, nothing more.

Output (TSV, one row per (file, var, kind)): file<TAB>var<TAB>kind<TAB>line
kinds: ambient (never assigned) | ambient-default | env-api (printenv/os.environ/ENVIRON/...) | guarded (cm_gate_env_set)
       | indirect (unresolvable, always a finding).
Bash special/standard variables (positional, BASH_SOURCE, ...) are ignored: they are not overrides a caller sets to steer
a verdict (listed in SPECIAL below). BOUNDARY: PATH and HOME ARE in SPECIAL and are therefore NOT censused. They are
environment-controlled by definition (every command lookup and every `~` depends on them); a gate whose verdict an attacker can
steer by PATH/HOME is out of scope of this instrument and is covered by the host-safety and PATH-trust rules (not by this
allowlist). A gate that exports or reads them to change behaviour deliberately is a finding for review, not for the census.
"""

import glob as _glob
import hashlib
import os
import re
import sys

SPECIAL = {
    "BASH_SOURCE",
    "BASH_LINENO",
    "BASH_REMATCH",
    "BASHPID",
    "BASH_VERSION",
    "BASH_VERSINFO",
    "BASH",
    "BASH_ARGV",
    "BASH_ARGC",
    "BASH_COMMAND",
    "BASH_SUBSHELL",
    "FUNCNAME",
    "LINENO",
    "RANDOM",
    "SECONDS",
    "PIPESTATUS",
    "IFS",
    "OPTIND",
    "OPTARG",
    "OPTERR",
    "PPID",
    "UID",
    "EUID",
    "GROUPS",
    "HOSTNAME",
    "HOSTTYPE",
    "OSTYPE",
    "MACHTYPE",
    "PWD",
    "OLDPWD",
    "HOME",
    "PATH",
    "SHELL",
    "USER",
    "LOGNAME",
    "TERM",
    "LANG",
    "LC_ALL",
    "LC_CTYPE",
    "LC_COLLATE",
    "TZ",
    "SHLVL",
    "REPLY",
    "COLUMNS",
    "LINES",
    "EPOCHSECONDS",
    "EPOCHREALTIME",
    "SRANDOM",
    "TMPDIR",
    "ZSH_EVAL_CONTEXT",
    "ZSH_VERSION",
    "BASHOPTS",
    "SHELLOPTS",
    "PS4",
    "HISTFILE",
    "COMP_WORDS",
    "MAPFILE",
    "XDG_RUNTIME_DIR",
    "XDG_CACHE_HOME",
}

NAME = r"[A-Za-z_][A-Za-z0-9_]*"
# assignment forms other than NAME=value / local / declare / export / readonly / for (those go through assign_table)
RE_ASSIGN = [
    re.compile(r"\bfor\s+\(\(\s*(" + NAME + r")\s*="),
    re.compile(r"\bprintf\s+-v\s+['\"]?(" + NAME + r")"),
    re.compile(r"\bgetopts\s+\S+\s+(" + NAME + r")"),
    re.compile(r"\bcm_gate_env_set\s+(" + NAME + r")\s"),
    re.compile(r"\bcm_hdeps_override\s+(" + NAME + r")\s"),
]
RE_READCMD = re.compile(r"(?:^|[\s;&|(!])(read|mapfile|readarray)\b")
RE_GUARDED = re.compile(r"\bcm_gate_env_set\s+" + NAME + r"\s+(" + NAME + r")\b")
RE_HDEPS = re.compile(r"\bcm_hdeps_override\s+" + NAME + r"\s+(" + NAME + r")\b")
# a source statement: `.` / `source` in COMMAND position (start of line, after ; & | ( { ` ! or a keyword), never an argument
# such as `jq -e . "$f"`.
RE_SRC_CMD = re.compile(
    r"(?:^|[;&|({`!]|\$\(|\b(?:then|do|else|elif|if|while|until)\b)\s*(?:(?:builtin|command)\s+)?(?:\.|source)\s+(?=\S)"
)
# `eval ". lib"` / `eval 'source lib'`: the sourced word lives inside a string eval re-parses, so it cannot be resolved here
RE_SRC_EVAL = re.compile(
    r"\beval\s+(?:\S+\s+)*?[\"']\s*(?:(?:builtin|command)\s+)?(?:\.|source)\s+\S"
)
RE_SRC_SPLICE = re.compile(
    r"(?:^|[\s;&|({])(?:\.|source)\s+\"?'\"\$\{?(" + NAME + r")\}?\"'\""
)
RE_ENVAPI = [
    re.compile(r"\bprintenv\s+(" + NAME + r")"),
    re.compile(r"\benviron(?:\.get)?\s*[\[(]\s*['\"](" + NAME + r")['\"]"),
    re.compile(r"\bgetenv\s*\(\s*['\"](" + NAME + r")['\"]"),
    re.compile(r"\bENVIRON\s*\[\s*\\?\"(" + NAME + r")\\?\"\s*\]"),
    re.compile(r"\bos\.environ\.setdefault\s*\(\s*['\"](" + NAME + r")['\"]"),
    re.compile(r"\[\[\s+-v\s+(" + NAME + r")"),
    re.compile(r"(?:^|[\s;&|({!])\[\s+-v\s+(" + NAME + r")\s"),  # [ -v NAME ]
    re.compile(r"(?:^|[\s;&|({!])test\s+-v\s+(" + NAME + r")\b"),  # test -v NAME
    re.compile(r"\$ENV\s*\{\s*['\"]?(" + NAME + r")['\"]?\s*\}"),  # perl
    re.compile(r"\bprocess\.env\.(" + NAME + r")\b"),  # node
    re.compile(r"\bprocess\.env\s*\[\s*['\"](" + NAME + r")['\"]\s*\]"),
    re.compile(
        r"\bdeclare\s+-[a-zA-Z]*p[a-zA-Z]*\s+(" + NAME + r")\b"
    ),  # declare -p NAME
    re.compile(r"\btypeset\s+-[a-zA-Z]*p[a-zA-Z]*\s+(" + NAME + r")\b"),
]
# jq: only meaningful in a file that mentions jq/yq (avoids `config/env.sh` style false hits)
RE_JQ_ENV = [
    re.compile(r"(?<![\w./$-])env\.(" + NAME + r")\b"),
    re.compile(r"\$ENV\.(" + NAME + r")\b"),
    re.compile(r"\$ENV\s*\[\s*\"(" + NAME + r")\"\s*\]"),
    re.compile(r"(?<![\w./$-])env\s*\[\s*\"(" + NAME + r")\"\s*\]"),
]
RE_JQ_ENV_DUMP = [
    re.compile(r"(?<![\w./$-])env\s*(?:\||\)|$)"),
    re.compile(r"\$ENV\b(?!\s*[.\[])"),
]
RE_ENVAPI_INDIRECT = [
    re.compile(r"\benviron(?:\.get)?\s*[\[(]\s*(?!['\"])([A-Za-z_][\w.]*)\s*[\])]"),
    re.compile(r"\bgetenv\s*\(\s*(?!['\"])([A-Za-z_][\w.]*)\s*\)"),
    re.compile(r"\bENVIRON\s*\[\s*(?!\\?\")([A-Za-z_]\w*)\s*\]"),
]
RE_HEREDOC = re.compile(r"<<-?\s*(['\"]?)([A-Za-z_][A-Za-z0-9_]*)\1")
CMDPOS = r"(?:^|[;&|({`!]|\$\(|\b(?:then|do|else|elif|if|while|until)\b)\s*"
RE_PRINTENV_VAR = re.compile(
    r"(?:^|[\s;&|({!])printenv\s+[\"']?\$"
)  # printenv "$n": a name chosen at run time
RE_ENV_DUMP_ENV = re.compile(
    CMDPOS + r"(?:env(?:\s+(?:-0|--null))*|printenv)\s*(?=$|[|;&)<>])"
)
RE_ENV_DUMP_DECL = re.compile(
    CMDPOS
    + r"(?:export\s+-p|(?:declare|typeset)\s+-[a-zA-Z]*p[a-zA-Z]*(?:\s+-[a-zA-Z]+)*|compgen\s+-[ev]|set)\s*(?=$|[|;&)<>])"
)
RE_EVAL = re.compile(CMDPOS + r"eval\b(.*)$")
RE_PROC_ENVIRON = re.compile(r"/proc/(?:self|\$\$|\$\{?\w+\}?|\d+)/environ")
RE_PERL_DUMP = [re.compile(r"(?<![\w%$@])%ENV\b"), re.compile(r"\$ENV\s*\{\s*\$")]
RE_PY_FROM = re.compile(r"\bfrom\s+os\s+import\s+([^\n;]+)")
RE_PY_MODALIAS = re.compile(r"\bimport\s+os\s+as\s+(" + NAME + r")")
RE_PY_ASSIGNALIAS = re.compile(
    r"\b(" + NAME + r")\s*=\s*(?:os\.)?environ\b(?!\s*[\[.(])"
)
RE_ENV_GREP = re.compile(r"\^(" + NAME + r")=")


RE_JQ_WORD = re.compile(r"(?<![\w./-])(?:jq|yq|gojq)(?![\w.-])")
RE_OWNER_ASSIGN = re.compile(r"(?:^|[\s;&|(])([A-Za-z_]\w*)\+?=\$?$")
RE_OWNER_READ = re.compile(r"\bread\b[^;&|]*?\s([A-Za-z_]\w*)\s*$")
# A command line that PROVABLY runs a non-jq interpreter at command position (awk/perl/python/sed/grep/...; wrappers such as
# env/command/exec/sudo/nice/time/timeout and VAR=val prefixes allowed). Only such a line disowns the quoted text on it.
# CLASS RULE (CON-015, 11.4.201(4)): the jq whole-environment check reads a quoted region unless its owner is decided as
# non-jq. Owner order: (1) the line has a jq/yq/gojq word -> jq; (2) the region is assigned to / read into a variable ->
# owned by that variable, whatever else the assignment line runs; the variable stays ARMED unless EVERY expansion of it
# is on a line that provably runs a non-jq interpreter (so it is also armed when never expanded, or expanded on an
# unknown line); (3) otherwise the WHOLE logical line runs a known interpreter at some command position -> disarmed;
# (4) cat/printf/echo/tee writes it to a file not named on a jq line -> disarmed, where "a jq line" means a line with a
# bare jq/yq/gojq word (RE_JQ_WORD), so `/usr/bin/jq -f "$f"`, `"${JQ:-jq}" -f "$f"` and `jq -f "${f}"` do NOT arm the
# generated file (known false negatives, CON-047); (5) anything else stays ARMED. Rule (2) reads any `NAME=` before the
# quote, so an awk `-v NAME='..'` option or a `NAME='..' interp` environment prefix is armed too (known false positives
# in the fail-closed direction, pinned as KNOWN-FAIL cases K1..K5 in tests/gates/test_gate_env_census_jq_regions.sh and
# owned by CON-047; no further regex owner rule is added here, section 11.4.250).
# Known, pre-existing and NOT closed here (the line is classified as a whole, not per simple command): a jq program
# inside a line that ALSO runs an interpreter in another pipeline stage (`"${JQ:-jq}" -n '$ENV' | sed ...`), and a
# jq-through-variable call on a line that also runs an interpreter in a command substitution
# (`x=$(grep -c f g); jq_run -n 'env | keys'`) -- both quiet on main too (CON-015).
_INTERP = (
    r"(?:awk|gawk|mawk|nawk|perl|python[\d.]*|ruby|node|nodejs|php|lua|sed|gsed|grep|egrep|fgrep|rg|expect|tclsh|"
    r"(?:ba|z|da|k)?sh\s+-c)"
)
RE_NONJQ_CMD = re.compile(
    r"(?:^|[;&|(`!{]|\$\(|\b(?:then|do|else|elif|if|while|until)\b)\s*"
    r"(?:(?:\w+=\S*|env|command|exec|sudo|nice(?:\s+-n\s*\d+)?|time|builtin|stdbuf\s+\S+|timeout\s+\S+)\s+)*"
    r"(?:\S*/)?" + _INTERP + r"(?![\w.-])"
)


# A `(ba|z|da|k)sh -c` command word whose PROGRAM is the quoted region opening right after it: the child shell expands
# `$NAME` inside that region, so those reads are ambient reads of THIS file even though the region is literal text to the
# outer shell (CON-035). Command-position anchored like RE_NONJQ_CMD, so a string literal that merely MENTIONS `bash -c`
# is not credited (golden-FALSE carrier); empty quote pairs are flattened first, so a spliced word (`ba""sh`) matches.
# Known false negatives, documented not closed: a combined flag (`sh -ec '...'`) and a program held in a variable.
RE_SH_CHILD = re.compile(
    r"(?:^|[;&|(`!{]|\$\(|\b(?:then|do|else|elif|if|while|until)\b)\s*"
    r"(?:(?:\w+=\S*|env|command|exec|sudo|nice(?:\s+-n\s+\d+)?|time|builtin|stdbuf\s+\S+|timeout\s+\S+)\s+)*"
    r"(?:\S*/)?(?:ba|z|da|k)?sh\s+-c\s*$"
)


def is_sh_child_program(logical, prefix):
    """True when the quoted region opening at `prefix` is the program string of a `...sh -c` command word in `logical`.
    `prefix` is the text before the quote on the backslash-continuation-joined command line, so `builtin \\` on the
    previous physical line still resolves to `builtin bash -c` here."""
    return RE_SH_CHILD.search((prefix or "").replace('"', "")) is not None


# The PROGRAM OPERAND of a jq/yq/gojq invocation (CON-066): the quoted region opening right after the jq command word and
# its options is the jq program WHATEVER the quoting, because the shell hands jq the same characters from `jq -n "env|"
# and `jq -n 'env|'`. Ownership is decided on the simple command that owns the quote (`_segment`), and the options that
# CONSUME the following words are skipped, so `jq -n --arg x "env" ..` (a data value) and `jq -f prog.jq "env"` (a
# program read from a file) are never mistaken for a program operand.
RE_JQ_ANY = re.compile(r"jq|yq|gojq")
JQ_OPTS_TWO_ARGS = {"--arg", "--argjson", "--slurpfile", "--rawfile"}
JQ_OPTS_ONE_ARG = {"-f", "--from-file", "-L", "--indent", "--argfile", "--library-path"}
RE_SEGMENT_SEP = re.compile(r"\$\(|`|[;&|(]")


def _segment(prefix):
    """The text of the simple command that owns a region opening after `prefix`: everything after the last command
    separator OUTSIDE quotes (quote characters are kept as token boundaries, their contents are kept)."""
    out, i, n, q = [], 0, len(prefix or ""), None
    while i < n:
        c = prefix[i]
        if q is not None:
            if c == q:
                q = None
                out.append(" ")
            else:
                out.append(c)
            i += 1
            continue
        if c in "'\"":
            q = c
            out.append(" ")
        else:
            out.append(c)
        i += 1
    txt = "".join(out)
    last = None
    for last in RE_SEGMENT_SEP.finditer(txt):
        pass
    return txt[last.end() :] if last else txt


def is_jq_program(logical, prefix):
    """True when the quoted region opening at `prefix` is the PROGRAM OPERAND of a jq/yq/gojq invocation (CON-066).
    `logical` is the backslash-continuation-joined command line, `prefix` the text before the quote on it."""
    toks = _segment(prefix).split()
    if not toks or not RE_JQ_ANY.search(toks[0]):
        return False
    i = 1
    while i < len(toks):
        t = toks[i]
        if t in JQ_OPTS_TWO_ARGS:
            i += 3  # the option and its two words (name + value / name + file)
        elif t in JQ_OPTS_ONE_ARG:
            if t in ("-f", "--from-file"):
                return False  # the program is a FILE; a quoted positional after it is a data argument
            i += 2
        elif t.startswith("-") and t != "-":
            i += 1  # a flag that takes no word
        else:
            return False  # a positional operand already given: this quote is a data argument
    return True


def dq_jq_program(raw):
    """The jq program text of a double-quoted region body `raw`, or None when it is not a literal jq program: the outer
    shell EXPANDS an unescaped `$` or a backquote, so such a region is shell text (`jq -n "$ENV"` passes the shell's
    expanded value, not the jq program `$ENV`), and an escape other than `$ ` \\ " is not modelled -> undecidable."""
    if not raw or raw.endswith("\\"):
        return None
    out, i, n = [], 0, len(raw)
    while i < n:
        c = raw[i]
        if c == "\\" and i + 1 < n:
            nx = raw[i + 1]
            if nx not in '$`\\"':
                return None
            out.append(nx)
            i += 2
            continue
        if c in "$`":
            return None
        out.append(c)
        i += 1
    return "".join(out)


def _dq_child_program(raw):
    """The program strings a `...sh -c "..."` child shell actually receives from the double-quoted region body `raw`.
    Returns (text, reads): `text` is what the CHILD parses (each `\\$` the outer shell did not expand becomes `$`), and
    `reads` is `text` with the child's OWN single-quoted spans blanked, because the child does not expand inside them.
    Two texts are needed because one shape is a read and the other is not: `bash -c "echo \\$X"` makes the child expand
    `$X` (a read of THIS file's environment, CON-036 cast 2, measured quiet before this), while `bash -c "jq -n '\\$ENV'"`
    hands jq the literal `$ENV` (the jq whole-environment object, not a shell read). Unbalanced quotes and a trailing
    backslash are returned as-is: the region is then undecidable, so the readers fail closed on their own rules."""
    out, i, n = [], 0, len(raw)
    while i < n:
        c = raw[i]
        if c == "\\" and i + 1 < n:
            nx = raw[i + 1]
            if nx in '$`\\"':
                out.append(nx)
                i += 2
                continue
            return raw, raw
        out.append(c)
        i += 1
    text = "".join(out)
    return text, _blank_child_sq(text)


def _blank_child_sq(text):
    """`text` with every single-quoted span blanked to spaces (the child shell does not expand inside them). A span with
    no closing quote runs to the end of the text, which is the shell's own reading of it."""
    out, i, n, q = [], 0, len(text), False
    while i < n:
        c = text[i]
        if c == "\\" and q is False and i + 1 < n:
            out.append(text[i : i + 2])
            i += 2
            continue
        if c == "'":
            q = not q
            out.append(" ")
            i += 1
            continue
        out.append(" " if q else c)
        i += 1
    return "".join(out)


def child_runs_jq(prog):
    """True when the LAST simple command of a `...sh -c` program `prog` runs jq/yq/gojq: the child program is code the
    child shell executes, so a jq env dump in it is a dump whatever quoting carried it there. The FIRST-token test keeps
    a program that merely echoes jq text quiet (`bash -c "echo 'jq -n env|'"`), which is the golden-FALSE carrier."""
    toks = _segment(prog).split()
    return bool(toks) and RE_JQ_ANY.search(toks[0]) is not None


def has_jq_env_dump(text):
    """True when `text` holds a jq whole-environment dump (the same closed pattern set the region rule uses)."""
    return any(rx.search(text) for rx in RE_JQ_ENV_DUMP)


# A redirect target that is NOT a foreign program file: the running script itself (`$0`, `${BASH_SOURCE[0]}`) and a
# per-process descriptor path (`/dev/stdin|stdout|stderr`, `/dev/fd/N`, `/proc/self/fd/N`). Text written there becomes
# script source (it is appended to the script) or is re-read by a later consumer of this script's stdin, so it never
# disowns the region it carries (CON-034, measured quiet before this: `printf '%s\n' 'jq -n "env|"' >> "$0"`).
RE_SELF_OR_FD_TARGET = re.compile(
    r"^(?:\$0|\$\{0\}|\$\{?BASH_SOURCE(?:\[0\])?\}?|/dev/std(?:in|out|err)|/dev/fd/\d+|/proc/(?:self|\d+)/fd/\d+)$"
)


# text written to a file by cat/tee/printf/echo (`cat >FILE <<'EOF'`, `echo '..' >>FILE`, `tee FILE`): a generated file is
# someone else's program unless FILE is a jq-looking name, is named on a jq command line, or receives the script's own
# text (checked in census())
RE_OUT_FILE = re.compile(
    r"\b(?:cat|printf|echo)\b[^|;&]*?>>?\s*(\"[^\"]*\"|'[^']*'|[^\s;&|)]+)|\btee\s+(?:-[a-z]+\s+)*(\"[^\"]*\"|'[^']*'|[^\s;&|)]+)"
)


def _norm_target(t):
    return t.strip("\"'")


def _runs_nonjq(logical):
    """True when the command line `logical` runs a known non-jq interpreter and mentions no jq/yq/gojq word."""
    return not RE_JQ_WORD.search(logical) and RE_NONJQ_CMD.search(logical) is not None


def _owning_command(logical, prefix):
    """The SINGLE simple command that owns a region opening after `prefix` (CON-036 cast 3): the text after the last
    command separator before the quote, plus the text after the quote up to the next separator. Interpreter detection is
    judged on THAT command, not on the whole line, so a jq call reached through a variable on a line that ALSO runs
    grep/awk (`awk -f f in; "$J" -n 'env | keys'`) is not disowned by the other command's interpreter (measured
    RED 2026-12-06: that shape and `grep -q x f && "$J" -n 'env | keys'` were quiet)."""
    head = _segment(prefix)
    tail, q = [], None
    if prefix and logical.startswith(prefix):
        for c in logical[len(prefix) :]:
            if q is not None:
                if c == q:
                    q = None
                tail.append(c)
                continue
            if c in "'\"":
                q = c
            elif c in ";&|(`":
                break
            tail.append(c)
    return head + "".join(tail)


def _region_owner(logical, prefix):
    """Owner of a quoted region (single-quoted text or a heredoc body) that opens after `prefix` on a command line whose
    text (backslash continuations joined) is `logical`: ("jq",) when that command line runs jq/yq/gojq, ("nonjq",) when it
    provably runs another interpreter (see RE_NONJQ_CMD), ("var", NAME) when the region is assigned to NAME (`NAME='...'`,
    `read ... NAME <<'X'`), ("file", TARGET) when cat/printf/echo/tee writes it to a file, else ("other",), which the census treats as ARMED (undecidable ownership)."""
    if RE_JQ_WORD.search(logical):
        return ("jq",)
    # a region assigned to / read into a variable is owned by whoever expands the variable later, whatever else the
    # assignment line runs (CON-015 review F1): check this BEFORE the whole-line nonjq / file classification
    m = RE_OWNER_ASSIGN.search(prefix)
    if m:
        return ("var", m.group(1))
    m = RE_OWNER_READ.search(prefix)
    if m:
        return ("var", m.group(1))
    if _runs_nonjq(_owning_command(logical, prefix)):
        return ("nonjq",)
    m = RE_OUT_FILE.search(logical)
    if m:
        return ("file", _norm_target(m.group(1) or m.group(2)))
    return ("other",)


def split_code(text, regions=None, shc=None):
    """Return (expanding, literal) lists of lines (line structure preserved).
    expanding: shell text where $ expands (outside single quotes / $'..' / quoted heredoc bodies; comments blanked).
    literal:   single-quoted text and quoted heredoc bodies: scanned only for env-API calls (embedded python/awk/jq).
    Single-quoted text is rendered as \\x02 (opening quote) + \\x03 per character (including the closing quote): one
    non-blank run, so a word such as `NAME='a b'"$x"` stays ONE word for the structural scanners.
    Quote state is a stack: `$(`, a backquote and `(`-subshells open a fresh quoting context even inside "..."
    When `shc` is a list it receives, per line, the text of every quoted region that is the PROGRAM of a `...sh -c`
    command word (see RE_SH_CHILD): the outer shell treats that text as literal, but the child shell expands `$NAME` in
    it, so its reads are ambient reads of this file (CON-035; before this, `bash -c 'echo $X'` was documented as covered
    and reported NOTHING, measured 2026-12-06 on four shapes). Additive and fail-closed: region OWNERS are unchanged, so
    the jq whole-environment rule still treats a `sh -c` region as non-jq text.
    When `regions` is a list it receives, per line, a list of (owner, text) for the literal text of that line (owner from
    _region_owner): the jq whole-environment rule reads only regions that are jq code. Each single-quoted region ends
    with an (owner, "\n") separator, so two regions of one line are never glued into one word (`'v' 'env | keys'` must
    not read as `venv | keys`; review round 2 N3 / F7)."""
    exp, lit, code = [], [], []
    owner = ("other",)
    cont = ""  # text of the preceding backslash-continued physical lines of the current command line
    lines = text.split("\n")
    i = 0
    stack = [
        "top"
    ]  # contexts: top | dq | cmd (inside $( ) / backquote) ; sq handled by flag
    sq = None  # None | "'" (plain) | "$'" (ANSI-C, honours backslash escapes)
    while i < len(lines):
        line = lines[i]
        e, item, k = [], [], []
        rl = []
        rl_sh = []  # shell-child program regions of THIS line (see RE_SH_CHILD)
        shc_buf = None  # text buffer of the region currently open, when it is a `...sh -c` program
        dq_prog = False  # the double-quoted region opening next is the program operand of a jq invocation (CON-066)
        dq_shc = False  # the double-quoted region opening next is the PROGRAM of a `...sh -c` command word (CON-036)
        dq_start = 0  # index of the body of that region (the character after its opening quote)
        pending = []
        j, n = 0, len(line)
        logical = cont + line

        def emit(txt, _e=e, _k=k, _stack=stack):  # bind per-iteration state (B023)
            _e.append(txt)
            _k.append(" " * len(txt) if (_stack[-1] == "dq" and txt != '"') else txt)

        while j < n:
            c = line[j]
            if sq:
                if sq == "$'" and c == "\\" and j + 1 < n:
                    item.append(line[j : j + 2])
                    if shc_buf is not None:
                        shc_buf.append(line[j : j + 2])
                    rl.append((owner, line[j : j + 2]))
                    emit("\x03\x03")
                    j += 2
                    continue
                if c == "'":
                    rl.append((owner, "\n"))
                    if shc_buf is not None:
                        rl_sh.append("".join(shc_buf))
                        shc_buf = None
                    sq = None
                    emit("\x03")
                else:
                    item.append(c)
                    if shc_buf is not None:
                        shc_buf.append(c)
                    rl.append((owner, c))
                    emit("\x03")
                j += 1
                continue
            top = stack[-1]
            if c == "\\" and j + 1 < n:
                emit(line[j : j + 2])
                j += 2
                continue
            if top != "dq":
                if c == "$" and line.startswith("$'", j):
                    owner = _region_owner(logical, cont + line[:j])
                    sq = "$'"
                    shc_buf = (
                        [] if is_sh_child_program(logical, cont + line[:j]) else None
                    )
                    emit("\x02\x03")
                    j += 2
                    continue
                if c == "'":
                    owner = _region_owner(logical, cont + line[:j])
                    sq = "'"
                    shc_buf = (
                        [] if is_sh_child_program(logical, cont + line[:j]) else None
                    )
                    emit("\x02")
                    j += 1
                    continue
                if c == "#" and (j == 0 or line[j - 1] in " \t;&|()"):
                    break
                if (
                    c == "<"
                    and line.startswith("<<", j)
                    and not line.startswith("<<<", j)
                ):
                    m = RE_HEREDOC.match(line, j)
                    if m:
                        pending.append(
                            (
                                m.group(2),
                                bool(m.group(1)),
                                line.startswith("<<-", j),
                                _region_owner(logical, cont + line[:j]),
                            )
                        )
                        emit(line[j : m.end()])
                        j = m.end()
                        continue
                if c == ")" and top in ("cmd", "par"):
                    stack.pop()
                    emit(c)
                    j += 1
                    continue
                if c == "(":
                    stack.append("par")
                    emit(c)
                    j += 1
                    continue
                if c == "`":
                    if top == "bq":
                        stack.pop()
                    else:
                        stack.append("bq")
                    emit(c)
                    j += 1
                    continue
            else:
                if c == "`":
                    stack.append("bq")
                    emit(c)
                    j += 1
                    continue
            if c == "$" and line.startswith("$(", j) and not line.startswith("$((", j):
                stack.append("cmd")
                emit("$(")
                j += 2
                continue
            if c == '"':
                if top == "dq":
                    if dq_prog:
                        prog = dq_jq_program(line[dq_start:j])
                        if prog is not None:
                            rl.append((("jq",), prog))
                            rl.append(
                                (("jq",), "\n")
                            )  # region separator: two regions are never glued (see docstring)
                        dq_prog = False
                    elif dq_shc:
                        # the child shell PARSES this body, so both of its readings are censused (CON-036 cast 2): the
                        # reads the child expands, and a jq env dump the child hands to jq
                        text, reads = _dq_child_program(line[dq_start:j])
                        rl_sh.append(reads)
                        if child_runs_jq(text) and has_jq_env_dump(text):
                            rl.append((("jq",), text))
                            rl.append((("jq",), "\n"))
                        dq_shc = False
                    stack.pop()
                else:
                    stack.append("dq")
                    dq_prog = is_jq_program(logical, cont + line[:j])
                    dq_shc = (not dq_prog) and is_sh_child_program(
                        logical, cont + line[:j]
                    )
                    dq_start = j + 1
                emit(c)
                j += 1
                continue
            emit(c)
            j += 1
        exp.append("".join(e))
        lit.append("".join(item))
        code.append("".join(k))
        if regions is not None:
            regions.append(rl)
        if shc is not None:
            shc.append(rl_sh)
        cont = (
            (logical[:-1] + " ")
            if (not sq and line.endswith("\\") and not line.endswith("\\\\"))
            else ""
        )
        i += 1
        for word, quoted, dash, howner in pending:
            while i < len(lines):
                body = lines[i]
                if (body.lstrip("\t") if dash else body) == word:
                    exp.append("")
                    lit.append("")
                    code.append("")
                    i += 1
                    if regions is not None:
                        regions.append([])
                    if shc is not None:
                        shc.append([])
                    break
                if quoted:
                    exp.append("")
                    lit.append(body)
                else:
                    exp.append(body)
                    lit.append(body)
                if regions is not None:
                    regions.append([(howner, body)])
                if shc is not None:
                    shc.append([])  # a heredoc is not a `sh -c` program string
                code.append(
                    ""
                )  # heredoc bodies hold no assignments of the gate's own shell
                i += 1
    return exp, lit, code


def var_reads(line):
    out = []  # (name, defaultform, indirect)
    for m in re.finditer(
        r"\$\{(#|!)?(" + NAME + r")(\[[^\]]*\])?(:?[-=+?#%/^,]|\})?", line
    ):
        if m.group(1) == "!":
            # ${!NAME} indirect, ${!NAME[@]} key list, ${!prefix*} name list
            rest = line[m.end(2) : m.end(2) + 2]
            if m.group(3) or rest.startswith(("*", "@")):
                continue
            out.append((m.group(2), False, True))
            continue
        op = m.group(4) or ""
        out.append((m.group(2), op in (":-", "-", ":=", "="), False))
    for m in re.finditer(r"(?<!\\)\$(" + NAME + r")", line):
        out.append((m.group(1), False, False))
    return out


# ---------------------------------------------------------------------------------------------------------------------
# shell word scanning and the assignment table
# ---------------------------------------------------------------------------------------------------------------------
def _skip_balanced(s, j, o, c):
    """s[j] == o; return the index after the matching c (quote aware); len(s) if unbalanced."""
    depth, n = 0, len(s)
    while j < n:
        ch = s[j]
        if ch == "\\":
            j += 2
            continue
        if ch == '"':
            j = _skip_dq(s, j)
            continue
        if ch == "'":
            k = s.find("'", j + 1)
            j = n if k < 0 else k + 1
            continue
        if ch == o:
            depth += 1
        elif ch == c:
            depth -= 1
            if depth == 0:
                return j + 1
        j += 1
    return n


def _skip_dq(s, j):
    n = len(s)
    j += 1
    while j < n:
        ch = s[j]
        if ch == "\\":
            j += 2
            continue
        if ch == '"':
            return j + 1
        if ch == "$" and s.startswith("$(", j):
            j = _skip_balanced(s, j + 1, "(", ")")
            continue
        if ch == "$" and s.startswith("${", j):
            j = _skip_balanced(s, j + 1, "{", "}")
            continue
        if ch == "`":
            k = s.find("`", j + 1)
            j = n if k < 0 else k + 1
            continue
        j += 1
    return n


def scan_word(s, i):
    """End index of the shell word starting at s[i] (quote and $()/${} aware; stops at unquoted blank or ; & | < > )."""
    n = len(s)
    j = i
    while j < n:
        c = s[j]
        if c == "\\":
            j += 2
            continue
        if c in " \t;&|<>)":
            break
        if c == '"':
            j = _skip_dq(s, j)
            continue
        if c == "'":
            k = s.find("'", j + 1)
            j = n if k < 0 else k + 1
            continue
        if c == "$" and s.startswith("$(", j):
            j = _skip_balanced(s, j + 1, "(", ")")
            continue
        if c == "$" and s.startswith("${", j):
            j = _skip_balanced(s, j + 1, "{", "}")
            continue
        if c == "`":
            k = s.find("`", j + 1)
            j = n if k < 0 else k + 1
            continue
        if c == "(" and j > 0 and s[j - 1] == "=":
            j = _skip_balanced(s, j, "(", ")")
            continue
        j += 1
    return j


RE_KW_BEFORE = re.compile(
    r"(?:^|[\s;&|({])(?:then|do|else|elif|if|while|until|time|!)$"
)


def _is_cmd_start(code, p):
    """True when a command word may start at code[p]: only blanks (or nothing) between it and line start / a command
    separator / a control keyword."""
    k = p - 1
    while k >= 0 and code[k] in " \t":
        k -= 1
    if k < 0:
        return True
    if code[k] in ";&|({`!)":
        return True
    return bool(RE_KW_BEFORE.search(code[: k + 1]))


RE_ASSIGN_AT = re.compile(r"(" + NAME + r")(?:\[[^\]]*\])?(\+?=)")
RE_KEYWORD = re.compile(r"(?<![\w.-])(local|declare|typeset|readonly|export)(?=\s)")
RE_FOR_IN = re.compile(r"\bfor\s+(" + NAME + r")\s+in\s+([^;]*?)\s*(?:;|$)")
_TERM = ";&|)}#<>"


def assign_table(code_lines, exp_lines):
    """Return (names, values): names = {var: first line of a PERSISTENT assignment}, values = {var: [value words]}.
    Persistent: `NAME=v` in command position that is NOT followed by a command word (a prefix assignment `NAME=1 cmd`
    lasts for that command only), `local NAME[=v]`, `declare|typeset NAME=v` (NAME alone only with -a/-A), `readonly|export
    NAME=v` (a bare `export NAME` / `readonly NAME` / `declare -x NAME` re-exports the AMBIENT value and assigns nothing),
    `for NAME in words`."""
    names, values = {}, {}

    def rec(nm, ln, word=None):
        names.setdefault(nm, ln)
        if word is not None:
            values.setdefault(nm, []).append(word)

    for ln, (code, exp) in enumerate(zip(code_lines, exp_lines, strict=True), 1):
        if len(code) != len(exp):
            exp = code  # heredoc body lines carry no code
        consumed = set()
        for m in RE_ASSIGN_AT.finditer(code):
            s = m.start()
            if s in consumed or (
                s > 0 and (code[s - 1].isalnum() or code[s - 1] in "_$")
            ):
                continue
            if not _is_cmd_start(code, s):
                continue
            chain, p = [], s
            while True:
                mm = RE_ASSIGN_AT.match(code, p)
                if not mm:
                    break
                e = scan_word(exp, mm.end())
                chain.append((mm.group(1), exp[mm.end() : e]))
                consumed.add(p)
                q = e
                while q < len(code) and code[q] in " \t":
                    q += 1
                if q == e:  # no blank after the word: end of the chain
                    p = e
                    break
                p = q
            q = p
            while q < len(code) and code[q] in " \t":
                q += 1
            # a trailing line-continuation backslash is not a command word
            has_cmd = (
                q < len(code)
                and code[q] not in _TERM
                and code[q] != "#"
                and code[q:].strip() != "\\"
            )
            if not has_cmd:
                for nm, w in chain:
                    rec(nm, ln, w)
            # a prefix assignment (has_cmd) is deliberately NOT recorded
        for km in RE_KEYWORD.finditer(code):
            if not _is_cmd_start(code, km.start()):
                continue
            kw, p, flags = km.group(1), km.end(), ""
            while p < len(code):
                while p < len(code) and code[p] in " \t":
                    p += 1
                if p >= len(code) or code[p] in _TERM:
                    break
                e = scan_word(exp, p)
                if e == p:
                    break
                w = exp[p:e]
                if w.startswith("-") and len(w) > 1:
                    flags += w[1:]
                else:
                    wm = re.match(
                        r"(" + NAME + r")(?:\[[^\]]*\])?(=(.*))?$", w, re.DOTALL
                    )
                    if wm:
                        has_val = wm.group(2) is not None
                        if (
                            has_val
                            or kw == "local"
                            or (
                                kw in ("declare", "typeset")
                                and ("a" in flags or "A" in flags)
                            )
                        ):
                            rec(wm.group(1), ln, wm.group(3) if has_val else None)
                p = e
        for m in re.finditer(
            r"(?<![\w.-])cm_gate_env_set\s+(" + NAME + r")\s+" + NAME + r"\s+", code
        ):
            if not _is_cmd_start(code, m.start()):
                continue
            p = m.end()
            e = scan_word(exp, p)
            if e > p:
                rec(m.group(1), ln, exp[p:e])
        for m in RE_FOR_IN.finditer(code):
            vals = exp[m.start(2) : m.end(2)]
            i = 0
            while i < len(vals):
                while i < len(vals) and vals[i] in " \t":
                    i += 1
                if i >= len(vals):
                    break
                e = scan_word(vals, i)
                if e == i:
                    break
                rec(m.group(1), ln, vals[i:e])
                i = e
            names.setdefault(m.group(1), ln)
    return names, values


def _first(names, k, ln):
    if k not in names or ln < names[k]:
        names[k] = ln


def assigned_names(code_lines, exp_lines=None):
    if exp_lines is None:
        exp_lines = code_lines
    names, _ = assign_table(code_lines, exp_lines)
    for ln, line in enumerate(code_lines, 1):
        for rx in RE_ASSIGN:
            for m in rx.finditer(line):
                _first(names, m.group(1), ln)
        for m in RE_READCMD.finditer(line):
            toks = re.split(
                r"[\s]+", re.split(r"[;&|)<>]", line[m.end(1) :])[0].strip()
            )
            argopt = set("dnNptuCcO") if m.group(1) == "read" else set("dnOsuC")
            skip = False
            for t in toks:
                if not t:
                    continue
                if skip:
                    skip = False
                    continue
                if t.startswith("-") and len(t) > 1:
                    if t[-1] in argopt:
                        skip = True
                    continue
                if re.fullmatch(NAME, t):
                    _first(names, t, ln)
        for m in re.finditer(r"\(\(\s*(" + NAME + r")\s*(?:[-+*/%]?=|\+\+|--)", line):
            _first(names, m.group(1), ln)
    return names


# ---------------------------------------------------------------------------------------------------------------------
# source resolution
# ---------------------------------------------------------------------------------------------------------------------
def _pieces(word):
    """Split a shell word into [('lit', text) | ('exp', text)] with quotes removed."""
    out, buf, i, n = [], [], 0, len(word)

    def flush():
        if buf:
            out.append(("lit", "".join(buf)))
            buf.clear()

    while i < n:
        c = word[i]
        if c == "\\" and i + 1 < n:
            buf.append(word[i + 1])
            i += 2
            continue
        if c in "\"'":
            i += 1
            continue
        if c == "$" and word.startswith("$(", i):
            e = _skip_balanced(word, i + 1, "(", ")")
            flush()
            out.append(("exp", word[i:e]))
            i = e
            continue
        if c == "$" and word.startswith("${", i):
            e = _skip_balanced(word, i + 1, "{", "}")
            flush()
            out.append(("exp", word[i:e]))
            i = e
            continue
        if c == "$":
            m = re.compile(NAME).match(word, i + 1)
            if m:
                flush()
                out.append(("exp", word[i : m.end()]))
                i = m.end()
                continue
        if c == "`":
            k = word.find("`", i + 1)
            e = n if k < 0 else k + 1
            flush()
            out.append(("exp", word[i:e]))
            i = e
            continue
        buf.append(c)
        i += 1
    flush()
    return out


def _bases(here, root):
    out, d = [], here
    while True:
        out.append(d)
        if os.path.abspath(d) == os.path.abspath(root) or os.path.dirname(d) == d:
            break
        d = os.path.dirname(d)
    if root not in out:
        out.append(root)
    return out


def _inside(p, root):
    return os.path.abspath(p).startswith(os.path.abspath(root) + os.sep)


def _try_tail(tail, here, root, self_path):
    found = set()
    rel = tail.lstrip("/")
    if not rel:
        return found
    for b in _bases(here, root):
        cand = os.path.normpath(os.path.join(b, rel))
        hits = _glob.glob(cand) if any(ch in cand for ch in "*?[") else [cand]
        for h in hits:
            if (
                os.path.isfile(h)
                and _inside(h, root)
                and os.path.abspath(h) != os.path.abspath(self_path)
            ):
                found.add(os.path.abspath(h))
    return found


def dirs_of_word(word, values, here, root, depth=0):
    """Directories a shell word can denote: `$(cd [--] ARG && pwd)`, `$(dirname X)` (X = this script), `$VAR`/`${VAR}` through
    its assignments, and `<expansion>/rel/dir` (rel tried against the script's directory, its ancestors and the root)."""
    out = set()
    if depth > 6:
        return out
    w = word.strip()
    if w.startswith('"') and w.endswith('"') and len(w) >= 2:
        w = w[1:-1]
    m = re.match(r"\$\(\s*cd\s+(?:--\s+)?(.*?)\s*(?:&&|;)\s*pwd\s*\)$", w, re.DOTALL)
    if m:
        return dirs_of_word(m.group(1), values, here, root, depth + 1)
    m = re.match(r"\$\(\s*dirname\s+(?:--\s+)?(.*?)\s*\)$", w, re.DOTALL)
    if m:
        arg = m.group(1)
        if re.search(r"BASH_SOURCE|\$0\b|\$\{0[:}]", arg):
            return {here}
        for f in resolve_word(arg, values, here, root, "", depth + 1) or ():
            out.add(os.path.dirname(f))
        return out
    pcs = _pieces(w)
    if not pcs:
        return out
    if (
        len(pcs) == 1
        and pcs[0][0] == "exp"
        and pcs[0][1].startswith("$")
        and not pcs[0][1].startswith("$(")
    ):
        t = pcs[0][1]
        inner = t[2:-1] if t.startswith("${") else t[1:]
        mm = re.match(r"(" + NAME + r")(?::?[-=](.*))?$", inner, re.DOTALL)
        if mm:
            for v in values.get(mm.group(1), []) + (
                [mm.group(2)] if mm.group(2) else []
            ):
                out |= dirs_of_word(v, values, here, root, depth + 1)
        return out
    if pcs[-1][0] == "lit":
        rel = pcs[-1][1].lstrip("/")
        for b in _bases(here, root):
            cand = os.path.normpath(os.path.join(b, rel)) if rel else b
            if os.path.isdir(cand) and _inside(cand + os.sep + "x", root):
                out.add(cand)
    return out


def _final_component_variable(pieces):
    """The trailing variable of a source word whose FINAL path component is that variable itself, else None.

    Two shapes qualify: a whole-variable source (`. "$LIB"`) and a `<dir>/<variable>` one (`. "$ROOT/$LIB_REL"`), where the
    piece before it is a literal ending in a path separator. A bare concatenation (`x$LIB`, `$A$B`) does NOT: there the
    expansion is part of one component, so resolving it alone could census a file the statement does not source.
    """
    if not pieces:
        return None
    kind, text = pieces[-1]
    if kind != "exp" or not text.startswith("$") or text.startswith("$("):
        return None
    if len(pieces) == 1:
        return text
    if pieces[-2][0] == "lit" and pieces[-2][1].endswith("/"):
        return text
    return None


def resolve_word(word, values, here, root, self_path, depth=0, seen=None):
    """Files a sourced shell word can name, or None when nothing resolves."""
    seen = set() if seen is None else seen
    if depth > 6:
        return None
    pieces = _pieces(word)
    if not pieces:
        return None
    if all(k == "lit" for k, _ in pieces):
        lit = "".join(t for _, t in pieces)
        if os.path.isabs(lit):
            if _inside(lit, root):
                f = _try_tail(os.path.relpath(lit, root), root, root, self_path)
                return f or None
            return (
                set() if os.path.exists(lit) else None
            )  # an existing literal path outside the repo: external, not censused
        f = _try_tail(lit, here, root, self_path)
        return f or None
    last_k, last_t = pieces[-1]
    if last_k == "lit":
        f = _try_tail(last_t, here, root, self_path)
        if len(pieces) >= 2 and pieces[-2][0] == "exp":
            # the expansion before the literal tail may be a directory variable (`_dm="$(cd "$(dirname ..)/../x" && pwd)"`)
            pre = "".join(t for _, t in pieces[:-1])
            for d in dirs_of_word(pre, values, here, root):
                cand = os.path.normpath(os.path.join(d, last_t.lstrip("/")))
                if (
                    os.path.isfile(cand)
                    and _inside(cand, root)
                    and os.path.abspath(cand) != os.path.abspath(self_path)
                ):
                    f.add(os.path.abspath(cand))
        return f or None
    # The FINAL path component is a variable: resolve it through ITS assignments and try the value against the script's
    # directory, its ancestors and the root -- the same convention a literal tail already uses, because the preceding
    # pieces only ever make the path longer, never a different file inside the root. A value that resolves nowhere leaves
    # the word unresolved (BLIND), never a guess. See _final_component_variable for why `x$LIB` is not this case.
    fin = _final_component_variable(pieces)
    if fin:
        inner = fin[2:-1] if fin.startswith("${") else fin[1:]
        dflt = None
        m = re.match(r"(" + NAME + r")(?::?[-=])(.*)$", inner, re.DOTALL)
        vn = inner
        if m:
            vn, dflt = m.group(1), m.group(2)
        elif not re.fullmatch(NAME, inner):
            return None
        out, ok = set(), False
        if vn in seen:
            return None
        seen = seen | {vn}
        for w in values.get(vn, []):
            r = resolve_word(w, values, here, root, self_path, depth + 1, seen)
            if r is not None:
                out |= r
                ok = True
        if dflt:
            r = resolve_word(dflt, values, here, root, self_path, depth + 1, seen)
            if r is not None:
                out |= r
                ok = True
        return out if ok else None
    return None


def resolve_sources(path, code_lines, exp_lines, root, raw_lines=None):
    """(found, unresolved): files the script sources and the source statements that name nothing resolvable."""
    here = os.path.dirname(os.path.abspath(path))
    _, values = assign_table(code_lines, exp_lines)
    found, unresolved = set(), []

    def one(ln, word):
        r = resolve_word(word, values, here, root, path)
        if r is None:
            unresolved.append((ln, word))
        else:
            found.update(r)

    for ln, (code, exp) in enumerate(zip(code_lines, exp_lines, strict=True), 1):
        if len(code) != len(exp):
            continue
        for m in RE_SRC_CMD.finditer(code):
            st = m.end()
            while st < len(exp) and exp[st] in " \t":
                st += 1
            e = scan_word(exp, st)
            if exp.startswith(
                "<", st
            ):  # `source <(cat lib)` / `. <file`: never a plain file word
                unresolved.append((ln, "<(process-substitution)"))
            elif e > st:
                w = exp[st:e]
                if w.startswith(
                    ("<(", "<")
                ):  # `source <(cat lib)`: process substitution, never a file
                    unresolved.append((ln, "<(process-substitution)"))
                else:
                    one(ln, w)
    if raw_lines:
        for ln, line in enumerate(raw_lines, 1):
            # `eval` must be a live command word (comments / string bodies are blanked in `code`); the string is read from raw
            cl = code_lines[ln - 1] if ln - 1 < len(code_lines) else ""
            if len(cl) == len(line):
                for em in re.finditer(r"\beval\b", cl):
                    if RE_SRC_EVAL.match(line, em.start()):
                        unresolved.append((ln, "eval-of-source-string"))
                        break
            for m in RE_SRC_SPLICE.finditer(line):
                one(ln, "$" + m.group(1))
    return sorted(found), unresolved


def read_gate_text(path):
    """Read a censused file the way bash splits it. newline='' keeps a lone CR (python's universal newlines would turn it into a
    line break, so a `echo hi<CR>#"$X"` line would look like a comment to the census while bash expands $X). bash does not
    treat CR as a line end and a gate holding one cannot be followed by a line scan, so it is refused (the caller records
    the OSError and the run is BLIND, exit 2) instead of being guessed."""
    with open(path, encoding="utf-8", errors="replace", newline="") as fh:
        text = fh.read()
    if "\r" in text:
        raise OSError("contains a carriage return: bash does not end a line at CR, a line scan cannot follow it")
    return text


def closure(files, root, unresolved_out=None):
    """Every file reachable by sourcing from `files` (the census scope: a sourced library runs inside the gate)."""
    seen, todo = set(), [os.path.abspath(f) for f in files]
    while todo:
        f = todo.pop()
        if f in seen or not os.path.isfile(f):
            continue
        seen.add(f)
        try:
            text = read_gate_text(f)
        except OSError as exc:
            if unresolved_out is not None:
                unresolved_out.append((os.path.relpath(f, root), 0, f"unreadable: {exc}"))
            continue
        exp, _, code = split_code(text)
        found, unres = resolve_sources(f, code, exp, root, text.split("\n"))
        todo.extend(found)
        if unresolved_out is not None:
            for ln, w in unres:
                unresolved_out.append((os.path.relpath(f, root), ln, w))
    return sorted(seen)


def same_line_assigned_first(line, name):
    """`X=$(cmd); X=${X:-0}`: a complete assignment of X in an EARLIER ;/&&/|| segment of the same line runs
    before the read. `X="${X:-d}"` (read inside its own assignment) does not."""
    segs = re.split(r";|&&|\|\|", line)
    first_assign = first_read = None
    for i, sg in enumerate(segs):
        if first_assign is None and (
            re.search(
                r"(?:^|[\s(`{!])" + re.escape(name) + r"(?:\[[^\]]*\])?\+?=(?!=)", sg
            )
            or re.search(
                r"\b(?:read|mapfile|readarray)\b[^$]*\b" + re.escape(name) + r"\b", sg
            )
        ):
            first_assign = i
        if first_read is None and re.search(r"\$\{?[#]?" + re.escape(name) + r"\b", sg):
            first_read = i
    return (
        first_assign is not None
        and first_read is not None
        and first_assign < first_read
    )


def _py_aliases(blob):
    """Names under which python code in `blob` can reach the environment mapping, and aliases of the os module."""
    env_names, mod_names = set(), {"os"}
    for m in RE_PY_FROM.finditer(blob):
        for part in m.group(1).split(","):
            mm = re.match(
                r"\s*\(?\s*environ(?:\s+as\s+(" + NAME + r"))?\s*\)?\s*$", part
            )
            if mm:
                env_names.add(mm.group(1) or "environ")
    for m in RE_PY_MODALIAS.finditer(blob):
        mod_names.add(m.group(1))
    for m in RE_PY_ASSIGNALIAS.finditer(blob):
        env_names.add(m.group(1))
    return env_names, mod_names


def census(path, root, _seen=None):
    try:
        text = read_gate_text(path)
    except OSError as exc:
        # Name the file in the error. The CALLER (main, below) catches this per file and
        # records it in `unresolved`, so one unreadable file neither aborts the whole
        # census nor vanishes silently - the run still exits 2 and names it on stderr.
        raise OSError(f"cannot read {path}: {exc}") from exc
    regions = []
    shregions = []
    exp, lit, code = split_code(text, regions, shregions)
    # a region assigned to a variable is disowned only when that variable is expanded, and every expansion is on a command
    # line that provably runs a non-jq interpreter; never expanded, or expanded anywhere else, stays armed
    logical, cont = [], ""
    for e_ in exp:
        logical.append(cont + e_)
        cont = (
            (cont + e_[:-1] + " ")
            if e_.endswith("\\") and not e_.endswith("\\\\")
            else ""
        )
    var_lines = {}
    for lg in logical:
        for nm in set(re.findall(r"\$\{?[#!]?([A-Za-z_]\w*)", lg)):
            var_lines.setdefault(nm, []).append(lg)
    jq_text = "\n".join(lg for lg in logical if RE_JQ_WORD.search(lg))

    def _file_armed(t):
        """A generated file (`cat >F`, `echo '..' >F`, `tee F`) is a foreign program file -- its text is NOT jq code of
        this file -- unless it looks like a jq program, a jq command line of this file names it, or it is not a file at
        all: the running script and a per-process descriptor path receive text this script executes or re-reads, so they
        never disown (CON-034)."""
        return (
            RE_SELF_OR_FD_TARGET.match(t) is not None
            or re.search(r"jq|yq", t, re.IGNORECASE) is not None
            or (t != "" and t in jq_text)
        )

    def _forwards_to_foreign_file(lg, nm):
        """True when `lg` sends the value of $nm into a redirect target that is a foreign program file: the value leaves
        this script into a file nothing here runs as jq code, which is the two-hop `V -> file -> awk -f file` shape of
        CON-047 (the awk classifier SHAWK is forwarded by `printf '%s\n' "$SHAWK" > "$SHAWKF"` and run by
        `awk -f "$SHAWKF"`, so no line that expands SHAWK runs an interpreter). An undecidable target stays ARMED, so
        this can only ever disown a value that provably never reaches jq."""
        pat = re.compile(r"\$\{?" + re.escape(nm) + r"\b")
        for m in RE_OUT_FILE.finditer(lg):
            if pat.search(m.group(0)) and not _file_armed(
                _norm_target(m.group(1) or m.group(2))
            ):
                return True
        return False

    nonjq_vars = {
        nm
        for nm, lgs in var_lines.items()
        if all(_runs_nonjq(lg) or _forwards_to_foreign_file(lg, nm) for lg in lgs)
    }

    def _armed(o):
        if o[0] in ("jq", "other"):
            return True
        if o[0] == "var":
            return o[1] not in nonjq_vars
        if (
            o[0] == "file"
        ):  # generated file: armed when it looks like a jq program or a jq command line names it
            return _file_armed(o[1])
        return False

    jqlit = ["".join(t for o, t in rl if _armed(o)) for rl in regions]
    assigned = assigned_names(code, exp)
    # assignments made by sourced libraries count (their reads are censused as their own units)
    found, _unres = resolve_sources(path, code, exp, root, text.split("\n"))
    for lib in found:
        try:
            lt = read_gate_text(lib)
            le, _, lc = split_code(lt)
            for k, v in assigned_names(lc, le).items():
                assigned.setdefault(k, 0)
        except OSError:
            pass
    rows = {}
    raw_lines = text.split("\n")

    def add(var, kind, ln):
        rows.setdefault((var, kind), ln)

    def note_read(name, dflt, ind, ln, line):
        """Classify one shell-style `$NAME` read of line `ln` (shared by the outer shell line and a `sh -c` program)."""
        if ind:
            add(name, "indirect", ln)
            return
        if name in SPECIAL or re.fullmatch(r"\d+", name):
            return
        a = assigned.get(name)
        if a is None:
            add(name, "ambient", ln)
        elif a and a == ln and same_line_assigned_first(line, name):
            return
        elif a and a >= ln and dflt:
            add(name, "ambient-default", ln)
        elif a and a > ln:
            add(name, "read-before-assign", ln)

    for ln, line in enumerate(exp, 1):
        for m in RE_GUARDED.finditer(line):
            add(m.group(1), "guarded", ln)
        for m in RE_HDEPS.finditer(line):
            add(m.group(1), "guarded", ln)
        for name, dflt, ind in var_reads(line):
            note_read(name, dflt, ind, ln, line)
    # CON-035: a `...sh -c '...'` child program is literal to the outer shell but the CHILD shell expands `$NAME` in it,
    # so those reads are ambient reads of this file. A name the program assigns for itself before reading it is not an
    # ambient read (the assignment is checked inside the program, the only scope the child has).
    for ln, progs in enumerate(shregions, 1):
        for blob in progs:
            local = set(re.findall(r"(?:^|[;&|(]\s*)([A-Za-z_]\w*)=", blob))
            for name, dflt, ind in var_reads(blob):
                if not ind and name in local:
                    continue
                note_read(name, dflt, ind, ln, blob)
    alltext = "\n".join(exp) + "\n" + "\n".join(lit)
    has_jq = re.search(r"\b(?:jq|yq|gojq)\b", alltext) is not None
    env_alias, mod_alias = _py_aliases(alltext)
    if env_alias:
        al = "|".join(re.escape(a) for a in sorted(env_alias))
        rx_alias_lit = re.compile(
            r"(?<![\w.])(?:" + al + r")(?:\.get)?\s*[\[(]\s*['\"](" + NAME + r")['\"]"
        )
        rx_alias_bare = re.compile(
            r"(?<![\w.])(?:" + al + r")\b(?!\s*(?:[\[(]|\.get\s*\())"
        )
        rx_alias_dyn = re.compile(
            r"(?<![\w.])(?:" + al + r")(?:\.get)?\s*[\[(]\s*(?!['\"])"
        )
    ma = "|".join(re.escape(a) for a in sorted(mod_alias))
    rx_os_bare = re.compile(
        r"(?<![\w.])(?:"
        + ma
        + r")\.environ\b(?!\s*(?:\[|\.get\s*\(|\.setdefault\s*\())"
    )
    for ln, (e, item) in enumerate(zip(exp, lit, strict=True), 1):
        for blob in (e, item):
            for rx in RE_ENVAPI:
                for m in rx.finditer(blob):
                    if m.group(1) not in SPECIAL:
                        add(m.group(1), "env-api", ln)
            for rx in RE_ENVAPI_INDIRECT:
                for m in rx.finditer(blob):
                    add(m.group(1), "indirect", ln)
            if has_jq:
                for rx in RE_JQ_ENV:
                    for m in rx.finditer(blob):
                        add(m.group(1), "env-api", ln)
            if has_jq and blob is item:
                # only quoted text that is jq code (see _region_owner); an awk/python program in the same file is not
                for rx in RE_JQ_ENV_DUMP:
                    if rx.search(jqlit[ln - 1]):
                        add("jq-env", "indirect", ln)
            if rx_os_bare.search(blob):
                add("os.environ", "indirect", ln)
            if env_alias:
                for m in rx_alias_lit.finditer(blob):
                    add(m.group(1), "env-api", ln)
                if rx_alias_bare.search(blob) or rx_alias_dyn.search(blob):
                    add("os.environ", "indirect", ln)
            if re.search(r"\bprocess\.env\b(?!\s*(?:\.\s*[A-Za-z_]|\[\s*['\"]))", blob):
                add("process.env", "indirect", ln)
            for rx in RE_PERL_DUMP:
                if rx.search(blob):
                    add("%ENV", "indirect", ln)
            if RE_PROC_ENVIRON.search(blob):
                add("<proc-environ>", "indirect", ln)
        # whole-environment dumps and eval (command position, shell text; sq text is blanked in e, so also test `l`)
        if RE_ENV_DUMP_ENV.search(e):
            add("<env-dump>", "indirect", ln)
            for m in RE_ENV_GREP.finditer(e + " " + item):
                if m.group(1) not in SPECIAL:
                    add(m.group(1), "env-api", ln)
        if RE_ENV_DUMP_DECL.search(e):
            add("<declare-dump>", "indirect", ln)
        if RE_PRINTENV_VAR.search(item) or RE_PRINTENV_VAR.search(e):
            add("<printenv-var>", "indirect", ln)
        mv = RE_EVAL.search(e)
        if mv and (
            "$" in mv.group(1) or "`" in mv.group(1) or "$" in item or "`" in item
        ):
            # content-pinned: one pseudo-variable per distinct eval statement (sha256 of the stripped source line),
            # so an allowlist row covers that eval only, never a later one in the same file (CON-121 F113-1)
            src = (
                raw_lines[ln - 1].strip()
                if ln <= len(raw_lines)
                else (e + item).strip()
            )
            add(
                "<eval>#" + hashlib.sha256(src.encode("utf-8")).hexdigest()[:12],
                "indirect",
                ln,
            )
    # an env-API read (embedded python/awk) of a variable this file guards through cm_gate_env_set AND re-assigns
    # (export NAME="$guarded") reads the guarded value: covered by the guard, reported as guarded.
    guarded = {v for (v, k) in rows if k == "guarded"}
    for v, k in list(rows):
        if k == "env-api" and v in guarded and v in assigned:
            rows.pop((v, k))
    return sorted((v, k, ln) for (v, k), ln in rows.items())


def main(argv):
    root = None
    files = []
    closure_mode = False
    it = iter(argv)
    for a in it:
        if a == "--root":
            root = next(it)
        elif a == "--closure":
            closure_mode = True
        else:
            files.append(a)
    if root is None:
        root = os.path.abspath(
            os.path.join(os.path.dirname(__file__), "..", "..", "..")
        )
    unresolved = []
    # N1 (round-2 review): an input path that does not exist is BLIND, never silently ignored (a gate whose name was split elsewhere would drop out of the census)
    for p in files:
        if not os.path.isfile(p):
            unresolved.append((os.path.relpath(os.path.abspath(p), root), 0, "input path does not exist or is not a file"))
    if closure_mode:
        files = closure(files, root, unresolved)
    for p in files:
        rel = os.path.relpath(p, root)
        try:
            found = list(census(p, root))
        except OSError as exc:
            # One unreadable file MUST NOT abort the whole census, and MUST NOT be
            # silently absent either. It joins `unresolved`, which prints to stderr and
            # makes the run exit 2 -- loud, per-file, and without losing the other files.
            unresolved.append((rel, 0, f"unreadable: {exc}"))
            continue
        for var, kind, ln in found:
            print(f"{rel}\t{var}\t{kind}\t{ln}")
    if unresolved:
        for rel, ln, w in unresolved:
            print(f"UNRESOLVED-SOURCE {rel}:{ln} {w}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
