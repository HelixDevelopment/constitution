#!/usr/bin/env bash
# fastcycle-timeout-s: 300
# =============================================================================
# test_fc_safepath_gitenv_scrub.sh -- CON-402 fallout (audit F1, 2026-11-16): the path-operation census
# tests/check_safepath_census.py models exactly ONE form of the CON-402 file-level git-env scrub per language and stays
# fail-closed for every other shape.
#
# Root cause measured on cc51c320 (3/3) and toggled: CON-402 (3281d92e) put `import os as _ge_os` + the environ.pop
# loop into cycle/fc_supervisor.py and the canonical `for _ge_v in ...; do unset "$_ge_v"; done` line into
# cycle/baseline_replay.sh; the census refused both (an unmodelled import; a non-literal NAME of unset), so
# test_fc_safepath_v4r12..v4r15 failed. Reverting the two scrub hunks made the census PASS again.
#
# [GE-real]   the files under test pass the census, with exactly one EXEMPT scrub row per file.
# [GE-py-*]   reshaped Python scrubs are refused: the import alone, a second body statement, a for-else, a
#             non-literal word list, a lowercase word, a displaced pair, another use of _ge_os, another pop.
# [GE-sh-*]   reshaped shell scrubs are refused: a $WORD, an extra unset operand, an indented line, a PROVED variable
#             or BASH among the words (desugared, then refused by the ordinary unset rules); a canonical line inside a
#             here-document body is text (no EXEMPT row).
# [GE-sh-attr-*, GE-sh-sole-*]  CON-450 round 2 (review F1-A, the class): an attribute on the helper variable (declare /
#             local / typeset -l -u -c -i, also through a quoted, escaped, brace or glob NAME) or any other use of
#             `_ge_v` makes the census refuse the desugar (the loop could unset other names; measured in bash).
# [GE-sh-gf-*] golden-false controls: an attribute on another plain NAME, IFS, `unset -v` of a non-proved name are
#             accepted (the new rules do not over-refuse, section 11.4.201(1)).
# [GE-sh-trailing-code, GE-sh-unset-trusted-*, GE-py-expr-first, GE-py-os-receiver]  review F1-B / F1-E / F1-C.
# [GE-sh-pre-*]  CON-450 round 3 (review R2-2, section 11.4.276(E) structural): ANY code before the canonical line (a
#             `command` / `builtin` wrapper, a DEBUG / ERR trap, `set`) is refused by the preamble allow-list; comments
#             and blank lines stay accepted (GE-sh-pre-gf-comments).
# [GE-sh-post-*] CON-450 round 3 (review R2-1 and the rest of the class), text AFTER the canonical line: every spelling
#             of an unset operand (backslash, quotes, brace, variable, command substitution), unset of another function
#             of the file, a wrapper running a file function, a redefinition, a trap that defines a function, and the
#             second-layer blockers (the RVM1 / RVM2 targets); golden-false post rows (GE-sh-gf-*) stay accepted.
# [RVM1-*, RVM2-*] the reviewer's surviving round-2 mutants, adopted verbatim.
# [GE-r4-*]   CON-450 round 4 (review R3-1 / R3-2, section 11.4.276(E) structural): the census reads the file the way bash
#             does (bytes, LF only, strict UTF-8) and admits a CLOSED allow-list of characters; a lone CR, CRLF, VT,
#             FF, FS..US, DEL, NUL, NEL, NBSP and the other Unicode spaces, line / paragraph separators, bidi and
#             zero-width characters, non-UTF-8 bytes and non-ASCII text on a code line are refused in a leading,
#             comment, blank or code position, and line 1 may only be a #! line of the closed set. The B01 / B08 / B10 /
#             B12 / B13 rows are the reviewer's round-3 escapes. GE-r4-gf-* are golden-false controls.
# [RV3M*]     the reviewer's round-3 census mutants (rev_con402r3 tools/mk_rvm.py), adopted verbatim; RV3M1 / RV3M4 /
#             RV3M6 / RV3M7 each have a behaviour row of their own (GE-sh-pre-code-then-comment,
#             GE-sh-post-helper-defined-twice, GE-sh-post-command-file-func, GE-sh-post-dash-c-func).
# [GE-r5-*]   CON-450 round 5 (review R4-1 / R4-2, section 11.4.276(E) structural): the Python file is read the way the
#             interpreter reads it (a coding cookie other than utf-8 / ascii and a NUL byte are refused); an UNQUOTED
#             here-document body holding `$(` or a backtick is refused (bash runs it); the reviewer's D2 / D3 / D4 / D18 /
#             D19 / E4 escapes and SM1 / SM3 / SM4 / SM5 / SM6 / SM8 mutants (adopted verbatim) each have a row.
# [GE-mut-*]  paired mutants of the census itself (each must make at least one row above fail).
#
# Env: FC_CENSUS_UNDER_TEST / FC_SUP_UNDER_TEST / FC_BR_UNDER_TEST -- the files under test.
# Exit: 0 every row held; 1 otherwise.
# =============================================================================
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FC="$(cd "$HERE/.." && pwd)"
CENSUS="${FC_CENSUS_UNDER_TEST:-$HERE/check_safepath_census.py}"
SUP="${FC_SUP_UNDER_TEST:-$FC/cycle/fc_supervisor.py}"
BR="${FC_BR_UNDER_TEST:-$FC/cycle/baseline_replay.sh}"
for f in "$CENSUS" "$SUP" "$BR"; do
  [ -f "$f" ] || { echo "NOT ok file under test not found: $f"; exit 1; }
done
WORK="$(mktemp -d "${TMPDIR:-/tmp}/fc_gescrub.XXXXXX")" || { echo "NOT ok mktemp failed"; exit 1; }
trap 'rm -rf -- "${WORK:?}"' EXIT
python3 - "$CENSUS" "$SUP" "$BR" "${WORK:?}" <<'PY'
import os, re, subprocess, sys
census, sup, br, work = sys.argv[1:5]
SUP_SRC = open(sup, encoding="utf-8").read()
BR_SRC = open(br, encoding="utf-8", newline="").read()   # CON-450 r4: the bytes bash reads (no CR translation)
CEN_SRC = open(census, encoding="utf-8").read()
fails = 0
passes = 0


def ok(m):
    global passes
    passes += 1
    print("ok " + m)


def bad(m):
    global fails
    fails += 1
    print("NOT ok " + m)


PY_PAIR = re.compile(r'^import os as _ge_os[^\n]*\n\n?for _ge_v in "([A-Z_ ]+)"\.split\(\):(?: |[^\n]*\n    )_ge_os\.environ\.pop\(_ge_v, None\)$', re.M)
SH_LINE = re.compile(r'^for _ge_v in ([A-Z_ ]+); do unset "\$_ge_v"; done; unset _ge_v[^\n]*$', re.M)
mp, ms = PY_PAIR.search(SUP_SRC), SH_LINE.search(BR_SRC)
if not mp or not ms:
    print("NOT ok control needle: the canonical scrub is not found in the files under test (py=%s sh=%s)" % (bool(mp), bool(ms)))
    sys.exit(1)
WORDS = mp.group(1)
PAIR = mp.group(0)
LINE = ms.group(0)


def run(cen, sup_text=None, br_text=None, tag="x"):
    s = os.path.join(work, tag + ".py")
    b = os.path.join(work, tag + ".sh")
    open(s, "w", encoding="utf-8").write(SUP_SRC if sup_text is None else sup_text)
    if isinstance(br_text, bytes):          # CON-450 round 4: rows that need exact bytes (a non-UTF-8 byte)
        open(b, "wb").write(br_text)
    else:                                   # newline="": a CR in a row is written as it is (never translated)
        open(b, "w", encoding="utf-8", newline="").write(BR_SRC if br_text is None else br_text)
    p = subprocess.run([sys.executable, cen, "--sup", s, "--br", b], capture_output=True, text=True)
    return p.returncode, p.stdout + p.stderr


def py_variant(new_pair):
    assert SUP_SRC.count(PAIR) == 1
    return SUP_SRC.replace(PAIR, new_pair)


def sh_variant(new_line):
    assert BR_SRC.count(LINE) == 1
    return BR_SRC.replace(LINE, new_line)


IMP = "import os as _ge_os"
POP = "_ge_os.environ.pop(_ge_v, None)"
LOOP = 'for _ge_v in "%s".split(): %s' % (WORDS, POP)
PY_CASES = {
    "GE-py-import-alone": IMP,
    "GE-py-second-stmt": 'for _ge_v in "%s".split():\n    %s\n    os.unlink("/fake/victim")' % (WORDS, POP),
    "GE-py-for-else": 'for _ge_v in "%s".split():\n    %s\nelse:\n    os.unlink("/fake/victim")' % (WORDS, POP),
    "GE-py-nonliteral": 'for _ge_v in " ".join(sys.argv).split(): ' + POP,
    "GE-py-lowercase": 'for _ge_v in "GIT_DIR fake_lower".split(): ' + POP,
    "GE-py-other-pop": 'for _ge_v in "%s".split(): _ge_os.environ.pop("GIT_DIR", None)' % WORDS,
    "GE-py-other-method": 'for _ge_v in "%s".split(): _ge_os.environ.clear(_ge_v, None)' % WORDS,
}
PY_CASES["GE-py-os-receiver"] = 'for _ge_v in "%s".split(): os.environ.pop(_ge_v, None)' % WORDS   # review F1-C (RM6)
PY_FULL = {   # whole-pair replacements (the import line included)
    "GE-py-displaced": "_FAKE_FIRST = 1\n" + IMP + "\n" + LOOP,
    "GE-py-later-use": IMP + "\n" + LOOP + "\n_ge_alias = _ge_os",
    "GE-py-second-pair": IMP + "\n" + LOOP + "\n" + IMP + "\n" + LOOP,
    "GE-py-other-module": "import shutil as _ge_os\n" + LOOP,
}
SH_CASES = {
    "GE-sh-dollar-word": 'for _ge_v in GIT_DIR $FAKE_NAME; do unset "$_ge_v"; done; unset _ge_v',
    "GE-sh-extra-operand": 'for _ge_v in GIT_DIR; do unset "$_ge_v" "$FAKE_NAME"; done; unset _ge_v',
    "GE-sh-indented": '  for _ge_v in GIT_DIR; do unset "$_ge_v"; done; unset _ge_v',
    "GE-sh-proved-word": 'for _ge_v in GIT_DIR _FC_TMPDIR; do unset "$_ge_v"; done; unset _ge_v',
    "GE-sh-bash-word": 'for _ge_v in GIT_DIR BASH; do unset "$_ge_v"; done; unset _ge_v',
    # review F1-B: code after `unset _ge_v` on the canonical line (the desugar would drop it from the analysis)
    "GE-sh-trailing-code": 'for _ge_v in GIT_DIR; do unset "$_ge_v"; done; unset _ge_v; rm -f "$FAKE_TARGET"',
}
WT = LINE.replace("for _ge_v in ", "for _ge_v in WT_PATH ", 1)
BS = "\\"
G_BS = "_g" + BS + "e_v"           # _ge_v spelled with a backslash: the text "_ge_v" does not occur
FS_BS = "_fc_s" + BS + "afe"       # _fc_safe spelled with a backslash
# id: (text inserted before the line, inside a function?, the line, True = refused by the NEW rule ("NOT desugared") /
#      a str = refused with that text in the output / False = golden-false, must be accepted)
SH_INSERT = {
    "GE-sh-attr-declare-l": ("declare -l _ge_v", False, WT, True),       # review S1 (same construction)
    "GE-sh-attr-local-l-func": ("local -l _ge_v", True, WT, True),       # review S13 (same construction)
    "GE-sh-attr-typeset-c": ("typeset -c _ge_v", False, LINE, True),
    "GE-sh-attr-declare-i": ("declare -i _ge_v", False, LINE, True),
    "GE-sh-attr-backslash": ("declare -l _ge\\_v", False, WT, True),
    "GE-sh-attr-dquote": ('declare -l "_ge"_v', False, WT, True),
    "GE-sh-attr-brace": ("declare -l _ge_{v,w}", False, WT, True),
    "GE-sh-attr-glob": ("declare -l _ge_?", False, WT, True),
    "GE-sh-sole-readonly": ("readonly _ge_v", False, LINE, True),
    "GE-sh-sole-assign": ("_ge_v=x", False, LINE, True),
    "GE-sh-unset-trusted-f": ("unset -f _fc_safe", False, LINE, "unset of the trusted function"),
    "GE-sh-unset-trusted-plain": ("unset _fc_safe", False, LINE, "unset of the trusted function"),
    # CON-450 round 3 (review R2-2, the class): the canonical line must be the file's FIRST statement, so any code in
    # front of it is refused, through any wrapper or trap -- the reviewer's members W01..W08, T01..T05, T08, W12
    "GE-sh-pre-command-declare-l": ("command declare -l " + G_BS, False, WT, True),
    "GE-sh-pre-command-declare-emptyquote": ("command declare -l _g''e_v", False, WT, True),
    "GE-sh-pre-command-local-l-func": ("command local -l " + G_BS, True, WT, True),
    "GE-sh-pre-builtin-declare-l": ("builtin declare -l " + G_BS, False, WT, True),
    "GE-sh-pre-command-declare-continued": ("command declare -l _g\\\ne_v", False, WT, True),
    "GE-sh-pre-trap-debug-printf-v": ("trap 'printf -v " + G_BS + " %s wt_path' DEBUG", False, LINE, True),
    "GE-sh-pre-trap-err-declare-l": ("trap 'declare -l " + G_BS + "' ERR\nfalse", False, WT, True),
    "GE-sh-pre-set-option": ("set -o posix", False, WT, True),
    "GE-sh-pre-gf-comments": ("# a comment line\n\n   # an indented comment line", False, LINE, False),
    # review R3-3 (RV3M1): code, then a comment line, then the canonical line -- not only the adjacent line is checked
    "GE-sh-pre-code-then-comment": ("command declare -l " + G_BS + "\n# a comment line", False, WT, True),
}
GATE = "_sh_read_as_bash"
CDL = "command declare -l " + G_BS
# CON-450 round 4 (review R3-1 / R3-2 / R3-7): text before the canonical line that bash reads as CODE and the old census
# read as blank or comment, and the shebang class. id: (text, True = refused by the read-as-bash gate / False =
# golden-false, must be accepted). The reviewer's escapes B01, B08, B10, B12 are the first four rows.
SH_GATE_PRE = {
    "GE-r4-pre-cr-B01": ("\r#;" + CDL, True),
    "GE-r4-pre-cr-debug-trap-B08": ("\r#;trap '[[ ${wt_path-} == /proved ]] && wt_path=/' DEBUG", True),
    "GE-r4-pre-cr-declare-i-B10": ("\r#;command declare -i " + G_BS, True),
    "GE-r4-pre-cr-shadow-unset-B12": ("\r#;unset(){ :; }", True),
}
for _nm, _ch in (("vt", "\x0b"), ("ff", "\x0c"), ("fs", "\x1c"), ("gs", "\x1d"), ("rs", "\x1e"), ("us", "\x1f"),
                 ("del", "\x7f"), ("nul", "\x00"), ("nel", "\u0085"), ("nbsp", "\u00a0"), ("emsp", "\u2003"),
                 ("idsp", "\u3000"), ("lsep", "\u2028"), ("psep", "\u2029"), ("zwsp", "\u200b"), ("rlo", "\u202e"),
                 ("lri", "\u2066"), ("bom", "\ufeff")):
    SH_GATE_PRE["GE-r4-pre-%s-lead" % _nm] = (_ch + "#;" + CDL, True)          # leading position
    SH_GATE_PRE["GE-r4-pre-%s-comment" % _nm] = ("# x" + _ch + "y", True)       # inside a full-line comment
SH_GATE_PRE.update({
    "GE-r4-pre-ff-blank": ("\x0c", True),                                       # a blank-looking line
    "GE-r4-pre-tab-ff-blank": ("\t\x0c\t", True),
    "GE-r4-gf-unicode-comment": ("# a \u2014 \u043c \u00a7 b", False),          # golden-false: letters, punctuation
    "GE-r4-gf-tab-comment": ("\t# a TAB-led comment", False),
    "GE-r4-gf-blank-blanks": (" \t ", False),
})
# whole-file and after-the-line rows: id: (function BR_SRC -> new file text or bytes, True / False as above)
SH_GATE_FILE = {
    "GE-r4-crlf-file": (lambda t: t.replace("\n", "\r\n"), True),
    "GE-r4-cr-hidden-op-after": (lambda t: t.replace(LINE, LINE + '\n:\r#;mkdir -p -- "${RV_UNPROVED:?}/x"'), True),
    "GE-r4-cr-trailing-canonical": (lambda t: t.replace(LINE, LINE + "\r"), True),
    "GE-r4-nonascii-code-after": (lambda t: t.replace(LINE, LINE + "\n: '\u00e9'"), True),
    "GE-r4-nbsp-code-after": (lambda t: t.replace(LINE, LINE + "\n:\u00a0x"), True),
    "GE-r4-invalid-utf8": (lambda t: t.replace(LINE, "# \udcff\n" + LINE).encode("utf-8", "surrogateescape"), True),
    "GE-r4-shebang-env-S-B13": (lambda t: "\n".join(["#!/usr/bin/env -S bash -c 'declare -l _g\\\\e_v; . \"$0\"'"] +
                                                    t.split("\n")[1:]), True),
    "GE-r4-shebang-argument": (lambda t: "\n".join(["#!/bin/bash -O extdebug"] + t.split("\n")[1:]), True),
    "GE-r4-shebang-space": (lambda t: "\n".join(["#! /bin/bash"] + t.split("\n")[1:]), True),
    "GE-r4-gf-shebang-env-bash": (lambda t: "\n".join(["#!/usr/bin/env bash"] + t.split("\n")[1:]), False),
    "GE-r4-gf-no-shebang": (lambda t: "\n".join(["# no shebang line"] + t.split("\n")[1:]), False),
}
# CON-450 round 5 (review R4-1 / R4-2 and the reviewer's SM1 / SM4 / SM5 mutants): whole-file rows. id: (function BR_SRC ->
# new text, True = refused by the read-as-bash gate / False = golden-false, must be accepted)
HD_TAIL = "\ncat <<EOF >/dev/null\n%s\nEOF\n"
SH_GATE_FILE.update({
    "GE-r5-hd-dollar-R4-2-D2": (lambda t: t.rstrip("\n") + HD_TAIL % "$(mkdir -p -- /fake/x)", True),
    "GE-r5-hd-backtick": (lambda t: t.rstrip("\n") + HD_TAIL % "`mkdir -p -- /fake/x`", True),
    "GE-r5-hd-comment-line-R4-2-D3": (lambda t: t.rstrip("\n") + HD_TAIL % "# $(mkdir -p -- /fake/x)", True),
    "GE-r5-hd-dash-R4-2-D4": (lambda t: t.rstrip("\n") + "\ncat <<-EOF >/dev/null\n\t$(mkdir -p -- /fake/x)\n\tEOF\n", True),
    "GE-r5-hd-in-subst-R4-2-D18": (lambda t: t.rstrip("\n") + "\nx=$(cat <<EOF\n$(mkdir -p -- /fake/x)\nEOF\n)\n", True),
    "GE-r5-hd-in-function-R4-2-D19": (lambda t: t.rstrip("\n") + "\n_fake() {\ncat <<EOF >/dev/null\n$(mkdir -p -- /fake/x)\nEOF\n}\n", True),
    "GE-r5-hd-unicode-comment-R4-2-E4": (lambda t: t.rstrip("\n") + HD_TAIL % "# \u00e9 $(mkdir -p -- /fake/x)", True),
    "GE-r5-gf-hd-quoted-substitution": (lambda t: t.rstrip("\n") + "\ncat <<'EOF' >/dev/null\n$(mkdir -p -- /fake/x)\nEOF\n", False),
    "GE-r5-gf-hd-unquoted-plain": (lambda t: t.rstrip("\n") + HD_TAIL % "just words, $HOME and a # sign", False),
    "GE-r5-lastline-no-newline-SM1": (lambda t: t.rstrip("\n") + "\n:\u00a0x", True),
    "GE-r5-section-sign-code-SM4": (lambda t: t.replace(LINE, LINE + "\n: '\u00a7'"), True),
    "GE-r5-del-code-SM5": (lambda t: t.replace(LINE, LINE + "\n:\x7fx"), True),
})
# Python file rows: id: (function SUP_SRC -> new text, text the refusal must hold)
def _py_cookie(ck, line=0):
    def f(t):
        ls = t.split("\n")
        ls.insert(line, "# -*- coding: %s -*-" % ck)
        return "\n".join(ls)
    return f


PY_FILE = {
    "GE-r5-py-cookie-utf7-R4-1": (_py_cookie("utf-7"), "PEP 263"),
    "GE-r5-py-cookie-utf7-line2": (_py_cookie("utf-7", 1), "PEP 263"),
    "GE-r5-py-cookie-latin1": (_py_cookie("latin-1"), "PEP 263"),
    "GE-r5-py-cookie-cp037": (_py_cookie("cp037"), "PEP 263"),
    "GE-r5-py-nul": (lambda t: t.rstrip("\n") + "\n# n\x00\n", "NUL byte"),
    "GE-r5-gf-py-cookie-utf8": (_py_cookie("utf-8"), None),
    "GE-r5-gf-py-cookie-utf8-upper": (_py_cookie("UTF-8"), None),
}
# CON-450 round 3: text inserted AFTER the canonical line (the preamble rule cannot fire there), so each row pins one
# rule on its own. id: (text, True = "NOT desugared" / a str = refused with that text / False = golden-false)
SH_AFTER = {
    # review R2-1 (the class): an unset operand is an allow-listed plain identifier, never a trusted function
    "GE-sh-post-unset-f-backslash": ("unset -f " + FS_BS, "unset of the trusted function"),
    "GE-sh-post-unset-f-squote": ("unset -f '_fc_safe'", "unset of the trusted function"),
    "GE-sh-post-unset-f-brace": ("unset -f _fc_safe{,}", "not a plain identifier"),
    "GE-sh-post-unset-f-var": ('_rvu=_fc_safe\nunset -f "$_rvu"', "not a plain identifier"),
    "GE-sh-post-unset-f-bracevar": ('_rvu=_fc_safe\nunset -f "${_rvu}"', "not a plain identifier"),
    "GE-sh-post-unset-f-cmdsubst": ("unset -f $(printf %s _fc_safe)", "not a plain identifier"),
    "GE-sh-post-unset-plain-trusted": ("unset _fc_safe", "unset of the trusted function"),
    "GE-sh-post-unset-proved-brace": ("unset _FC_TMPDIR{,}", "not a plain identifier"),
    "GE-sh-post-trap-unset-f": ("trap 'unset -f " + FS_BS + "' EXIT", "unset of the trusted function"),
    "GE-sh-post-command-unset-f": ("command unset -f '_fc_safe'", "unset of the trusted function"),
    # FU-2 closed: a function of this file removed, then called (the census reads the call as the censused body)
    "GE-sh-post-unset-other-func": ("unset -f run_gate_once", "of this file"),
    "GE-sh-post-helper-call-after": ("_rvo() {\n_rvi() { :; }\n_rvi\nunset -f _rvi\n_rvi\n}", "of this file"),
    "GE-sh-post-helper-loop": ("_rvo() {\n_rvi() { :; }\nwhile false; do _rvi; unset -f _rvi; done\n}", "of this file"),
    "GE-sh-post-command-func": ('command _fc_safe check "${_FC_TMPDIR:?}"', "not the function"),
    "GE-sh-post-redefine-trusted": ("_fc_safe() { :; }", "defined 2 times"),
    "GE-sh-post-trap-defines-func": ("trap '_fc_safe() { :; }' EXIT", "inside a trap action"),
    # the second, independent layer (blocker 2): a value-transforming attribute on a NAME that may be _ge_v
    # (review R2-4: RVM1 drops -i, RVM2 checks `declare` only -- each row below kills one)
    "GE-sh-post-attr-declare-i-escaped": ("declare -i " + G_BS, "may be _ge_v at run time"),
    "GE-sh-post-attr-local-l-func": ("_rvg() {\nlocal -l " + G_BS + "\n}", "may be _ge_v at run time"),
    "GE-sh-post-attr-typeset-u-escaped": ("typeset -u " + G_BS, "may be _ge_v at run time"),
    # ... and blocker 1 (any other line naming _ge_v), on its own
    "GE-sh-post-sole-readonly": ("readonly _ge_v", True),
    "GE-sh-post-sole-assign": ("_ge_v=x", True),
    # golden-false controls (section 11.4.201(1)): the new rules do not over-refuse
    "GE-sh-gf-other-attr": ("declare -l _rv_other", False),
    "GE-sh-gf-ifs": ("IFS=_", False),
    "GE-sh-gf-unset-v": ("unset -v _fc_safe", False),
    "GE-sh-gf-unset-f-undefined": ("unset -f _rv_no_such_function", False),
    "GE-sh-gf-scoped-helper": ("_rvo() {\n_rvi() { :; }\n_rvi\nunset -f _rvi\n}", False),
    # review R3-3: behaviour rows for the reviewer's round-3 mutants RV3M4, RV3M6, RV3M7 (adopted below)
    "GE-sh-post-helper-defined-twice": ("_rvo() {\n_rvi() { :; }\n_rvi() { :; }\n_rvi\nunset -f _rvi\n}\n_rvo", "of this file"),
    "GE-sh-post-command-file-func": ("command run_gate_once probe", "not the function of this file"),
    "GE-sh-post-dash-c-func": ("\"$BASH\" -c '_rvz() { :; }; _rvz'", "a function defined inside a -c program"),
}


def no_docstring_expr_first():
    """review F1-C (RM3): the module docstring replaced by an ordinary expression statement before the pair"""
    import ast
    t = ast.parse(SUP_SRC)
    d = t.body[0]
    assert isinstance(d, ast.Expr) and isinstance(d.value, ast.Constant) and isinstance(d.value.value, str)
    ls = SUP_SRC.split("\n")
    return "\n".join(ls[:d.lineno - 1] + ['len("x")'] + ls[d.end_lineno:])


def sh_insert(text, fn, line):
    body = text + "\n" + line
    return sh_variant(("_rvf() {\n%s\n}\n_rvf" % body) if fn else body)


def _refused(r):
    return r[0] == 1 and "VIOLATION" in r[1], "rc=%d %s" % (
        r[0], " | ".join(l for l in r[1].splitlines() if l.startswith("VIOLATION"))[:200])


def cases(cen):
    """[(name, thunk -> (held, detail))] -- every row of the suite, evaluated lazily"""
    out = []

    def real():
        rc, o = run(cen, tag="real")
        ex = [l for l in o.splitlines() if l.startswith("EXEMPT") and "git-env scrub" in l]
        return (rc == 0 and len(ex) == 2 and sum("fc_supervisor" in l or ".py:" in l for l in ex) == 1,
                "rc=%d scrub_rows=%d %s" % (rc, len(ex), " | ".join(l for l in o.splitlines() if l.startswith("VIOLATION"))[:300]))
    out.append(("GE-real", real))
    for k, v in PY_CASES.items():
        out.append((k, lambda k=k, v=v: _refused(run(cen, sup_text=py_variant(IMP + "\n" + v), tag=k))))
    for k, v in PY_FULL.items():
        out.append((k, lambda k=k, v=v: _refused(run(cen, sup_text=py_variant(v), tag=k))))
    out.append(("GE-py-expr-first", lambda: _refused(run(cen, sup_text=no_docstring_expr_first(), tag="expr-first"))))
    for k, v in SH_CASES.items():
        out.append((k, lambda k=k, v=v: _refused(run(cen, br_text=sh_variant(v), tag=k))))
    for k, (text, fn, line, want) in SH_INSERT.items():
        def t(k=k, text=text, fn=fn, line=line, want=want):
            rc, o = run(cen, br_text=sh_insert(text, fn, line), tag=k)
            if want is False:
                return rc == 0, "rc=%d (golden-false: must be accepted)" % rc
            needle = "NOT desugared" if want is True else want
            return rc == 1 and needle in o, "rc=%d refusal-reason-present=%s" % (rc, needle in o)
        out.append((k, t))

    for k, (text, want) in SH_AFTER.items():
        def ta(k=k, text=text, want=want):
            assert BR_SRC.count(LINE) == 1
            rc, o = run(cen, br_text=BR_SRC.replace(LINE, LINE + "\n" + text), tag=k)
            if want is False:
                return rc == 0, "rc=%d (golden-false: must be accepted) %s" % (
                    rc, " | ".join(l for l in o.splitlines() if l.startswith("VIOLATION"))[:200])
            needle = "NOT desugared" if want is True else want
            return rc == 1 and needle in o, "rc=%d refusal-reason-present=%s" % (rc, needle in o)
        out.append((k, ta))

    for k, (text, want) in SH_GATE_PRE.items():
        def tg(k=k, text=text, want=want):
            rc, o = run(cen, br_text=sh_variant(text + "\n" + LINE), tag=k)
            if want is False:
                return rc == 0, "rc=%d (golden-false: must be accepted)" % rc
            return rc == 1 and GATE in o, "rc=%d gate-reason-present=%s" % (rc, GATE in o)
        out.append((k, tg))
    for k, (fn, want) in SH_GATE_FILE.items():
        def tf(k=k, fn=fn, want=want):
            rc, o = run(cen, br_text=fn(BR_SRC), tag=k)
            if want is False:
                return rc == 0, "rc=%d (golden-false: must be accepted) %s" % (
                    rc, " | ".join(l for l in o.splitlines() if l.startswith("VIOLATION"))[:200])
            return rc == 1 and GATE in o, "rc=%d gate-reason-present=%s" % (rc, GATE in o)
        out.append((k, tf))

    for k, (fn, want) in PY_FILE.items():
        def tp(k=k, fn=fn, want=want):
            rc, o = run(cen, sup_text=fn(SUP_SRC), tag=k)
            if want is None:
                return rc == 0, "rc=%d (golden-false: must be accepted)" % rc
            return rc == 1 and want in o, "rc=%d reason-present=%s" % (rc, want in o)
        out.append((k, tp))

    def heredoc():   # a canonical line inside a here-document body is TEXT: no EXEMPT row, the census still passes
        hd = BR_SRC.rstrip("\n") + "\n: <<'FAKE_HD_END'\n" + LINE + "\nFAKE_HD_END\n"
        rc, o = run(cen, br_text=hd, tag="heredoc")
        ex = [l for l in o.splitlines() if l.startswith("EXEMPT") and "git-env scrub" in l]
        return rc == 0 and len(ex) == 2, "rc=%d scrub_rows=%d" % (rc, len(ex))
    out.append(("GE-sh-heredoc-text", heredoc))
    return out


def suite(cen, first=(), stop=False):
    """{case: (held, detail)}; stop=True returns at the first row that does not hold, trying the rows named in
    `first` first (any broken row kills a mutant; the order only saves time)"""
    res = {}
    cs = cases(cen)
    cs = [c for c in cs if c[0] in first] + [c for c in cs if c[0] not in first]
    for name, th in cs:
        res[name] = th()
        if stop and not res[name][0]:
            break
    return res


base = suite(census)
for k, (held, d) in base.items():
    (ok if held else bad)("[%s] %s" % (k, d))

# ---- paired mutants of the census (each must break at least one row) ----
MUTANTS = {
    "GE-mut-no-body-len": ("and not loop.orelse and len(loop.body) == 1 and isinstance(loop.body[0], ast.Expr)):",
                           "and not loop.orelse and isinstance(loop.body[0], ast.Expr)):"),
    "GE-mut-no-orelse": ("and not loop.orelse and len(loop.body) == 1", "and len(loop.body) == 1"),
    "GE-mut-no-word-check": ("    if not words or not all(_GE_WORD.match(w) for w in words):\n        return None\n", ""),
    "GE-mut-no-literal-iter": ("and not it.args and not it.keywords and isinstance(it.func.value, ast.Constant)\n            and isinstance(it.func.value.value, str)):",
                               "and not it.args and not it.keywords):"),
    "GE-mut-no-seed": ('    unmodelled = {"_ge_os"} if ge is not None else set()', "    unmodelled = set()"),
    "GE-mut-no-del": ("        del tree.body[ge:ge + 2]\n", ""),
    "GE-mut-anywhere": ("    imp, loop = body[i], body[i + 1]\n",
                        "    i = next((k for k in range(len(body) - 1) if isinstance(body[k], ast.Import)\n"
                        "              and body[k].names[0].asname == \"_ge_os\"), i)\n    imp, loop = body[i], body[i + 1]\n"),
    "GE-mut-sh-indent": ("""r'^for _ge_v in""", """r'^\\s*for _ge_v in"""),
    "GE-mut-sh-no-heredoc": ("        if m and no not in inside:", "        if m:"),
    "GE-mut-sh-drop-words": ('out[no - 1] = f"unset {m.group(1)}; unset _ge_v"', 'out[no - 1] = "unset _ge_v"'),
    # reviewer-style mutants (not derived from a case written first)
    "GE-mut-any-module": ('len(imp.names) == 1 and imp.names[0].name == "os"', "len(imp.names) == 1"),
    "GE-mut-any-method": ('isinstance(c.func, ast.Attribute) and c.func.attr == "pop"', "isinstance(c.func, ast.Attribute)"),
    "GE-mut-pop-target": ("and len(c.args) == 2 and isinstance(c.args[0], ast.Name) and c.args[0].id == \"_ge_v\"",
                          "and len(c.args) == 2"),
}
MUTANTS.update({
    # CON-450 round 2 (review F1-A / F1-B / F1-C / F1-E): the new rules and the review's surviving mutants
    "GE-mut-blockers-ignored": ("    if ge_blockers:                                       # fail-closed",
                                "    if False:                                       # fail-closed"),
    "GE-mut-no-sole-use": ('        if no not in ge and "_ge_v" in raw and not _GE_SH.match(raw):',
                           '        if False:'),
    "GE-mut-no-attr-rule": ('        if not (letters & (_GE_ATTR | {"$"})):\n            continue',
                            '        if True:\n            continue'),
    "GE-mut-attr-name-exact": ('            if not _GE_NAME.match(nm) or nm == "_ge_v":', '            if nm == "_ge_v":'),
    "GE-mut-attr-any-name": ('            if not _GE_NAME.match(nm) or nm == "_ge_v":', '            if True:'),
    "GE-mut-attr-nameref-only": ('_GE_ATTR = set("lucin")', '_GE_ATTR = set("n")'),
    "GE-mut-unset-trusted": ('                    if fn_capable and lit in SH_TRUSTED_FUNCS:', '                    if False:'),
    "GE-mut-RM2-trailing-anything": ('r"unset _ge_v(?:[ \\t]+#.*)?$"', 'r"unset _ge_v(?:.*)?$"'),
    "GE-mut-RM3-any-expr-first": ("    i = 1 if (body and isinstance(body[0], ast.Expr) and isinstance(body[0].value, ast.Constant)\n"
                                  "              and isinstance(body[0].value.value, str)) else 0",
                                  "    i = 1 if (body and isinstance(body[0], ast.Expr)) else 0"),
    "GE-mut-RM6-any-receiver": ('and isinstance(c.func.value.value, ast.Name) and c.func.value.value.id == "_ge_os"',
                                'and isinstance(c.func.value.value, ast.Name)'),
})
MUTANTS.update({
    # CON-450 round 3 (review R2-1 / R2-2 / R2-4): the allow-list rules, and the reviewer's RVM1 / RVM2 VERBATIM
    "RVM1-attr-set-luc": ('_GE_ATTR = set("lucin")', '_GE_ATTR = set("luc")'),
    "RVM2-blocker2-declare-only": ('        if cm["cmd"] not in ("local", "declare", "typeset"):\n            continue\n        letters,',
                                   '        if cm["cmd"] not in ("declare",):\n            continue\n        letters,'),
    "GE-mut-RVM4-f-only": ('                fn_capable = "f" in u_letters or "v" not in u_letters',
                           '                fn_capable = "f" in u_letters'),
    "GE-mut-no-preamble": ('            if (k == 1 and raw.startswith("#!")) or not raw.strip() or raw.lstrip().startswith("#"):',
                           '            if True:'),
    "GE-mut-preamble-set-ok": ('            if (k == 1 and raw.startswith("#!")) or not raw.strip() or raw.lstrip().startswith("#"):',
                               '            if (k == 1 and raw.startswith("#!")) or not raw.strip() or raw.lstrip().startswith(("#", "set ")):'),
    "GE-mut-preamble-no-comment": ('            if (k == 1 and raw.startswith("#!")) or not raw.strip() or raw.lstrip().startswith("#"):',
                                   '            if (k == 1 and raw.startswith("#!")) or not raw.strip():'),
    "GE-mut-unset-nonident-ok": ('                    if lit is None or not _GE_NAME.match(lit):', '                    if lit is None:'),
    "GE-mut-unset-f-expansion-ok": ('                    if lit is None and "f" not in u_letters:', '                    if lit is None:'),
    "GE-mut-unset-file-funcs-ok": ('                    if fn_capable and lit in funcs and not scoped_helper(lit, cm["line"]):',
                                   '                    if False:'),
    "GE-mut-helper-any-mention": ('            if pat.search(code_part(raw)) and not a <= k <= uline:', '            if False:'),
    "GE-mut-helper-loop-ok": ("        return not [k for k in range(a, uline + 1)", "        return not [k for k in range(0)"),
    "GE-mut-helper-always": ('        ext = [e for e in extents if e[0] == nm]\n', '        return True\n'),
    "GE-mut-wrapper-func-ok": ("            if rest and rest[0] in funcs:", "            if False:"),
    "GE-mut-trap-funcdef-ok": ("                    if sub.funcs:\n                        add(cm, \"trap\"",
                               "                    if False:\n                        add(cm, \"trap\""),
    "GE-mut-dup-trusted-ok": ("        if len(funcs.get(nm, [])) > 1:", "        if False:"),
})
MUTANTS.update({
    # CON-450 round 4 (review R3-3): the reviewer's round-3 mutants, VERBATIM (rev_con402r3 tools/mk_rvm.py)
    "RV3M1-preamble-adjacent-only": ("        for k in range(1, no):\n            raw = raw_lines[k - 1]\n",
                                     "        for k in range(max(1, no - 1), no):\n            raw = raw_lines[k - 1]\n"),
    "RV3M2-preamble-admits-set": ("            if (k == 1 and raw.startswith(\"#!\")) or not raw.strip() or raw.lstrip().startswith(\"#\"):",
                                  "            if (k == 1 and raw.startswith(\"#!\")) or not raw.strip() or raw.lstrip().startswith((\"#\", \"set \", \"shopt \")):"),
    "RV3M3-scoped-helper-no-loop-check": ("        return not [k for k in range(a, uline + 1)\n",
                                          "        return True or not [k for k in range(a, uline + 1)\n"),
    "RV3M4-scoped-helper-multi-def": ("        if len(funcs.get(nm, [])) != 1 or len(ext) != 1:\n            return False\n",
                                      "        if len(ext) < 1:\n            return False\n"),
    "RV3M5-trusted-redefined-twice-ok": ("        if len(funcs.get(nm, [])) > 1:", "        if len(funcs.get(nm, [])) > 2:"),
    "RV3M6-wrapper-trusted-only": ("            if rest and rest[0] in funcs:", "            if rest and rest[0] in SH_TRUSTED_FUNCS:"),
    "RV3M7-dash-c-func-ok": ("            if sub.funcs:\n                add(cm, '\"$BASH\" -c', \"VIOLATION\"",
                             "            if False:\n                add(cm, '\"$BASH\" -c', \"VIOLATION\""),
    "RV3M8-unset-file-func-ok": ("                    if fn_capable and lit in funcs and not scoped_helper(lit, cm[\"line\"]):",
                                 "                    if fn_capable and lit in funcs and False:"),
    # CON-450 round 4 (review R3-1 / R3-2): paired mutants of the read-as-bash gate
    "GE-mut-r4-no-gate": ("    if gate:                                              # fail-closed: nothing of the file is censused",
                          "    if False:                                              # fail-closed: nothing of the file is censused"),
    "GE-mut-r4-universal-newline": ('        text = data.decode("utf-8")\n',
                                    '        text = data.decode("utf-8").replace("\\r\\n", "\\n").replace("\\r", "\\n")\n'),
    "GE-mut-r4-any-shebang": ("        if no == 1 and raw.startswith(\"#!\") and raw not in SH_SHEBANGS:",
                              "        if False:"),
    "GE-mut-r4-shebang-prefix": ("        if no == 1 and raw.startswith(\"#!\") and raw not in SH_SHEBANGS:",
                                 "        if no == 1 and raw.startswith(\"#!\") and not raw.startswith(SH_SHEBANGS):"),
    "GE-mut-r4-comment-any-char": ('    return comment_line and o >= 0x80 and unicodedata.category(ch)[0] in "LMNPS" and not ch.isspace()',
                                   '    return comment_line and o >= 0x80'),
    "GE-mut-r4-code-nonascii-ok": ('    return comment_line and o >= 0x80 and unicodedata.category(ch)[0] in "LMNPS" and not ch.isspace()',
                                   '    return o >= 0x80 and unicodedata.category(ch)[0] in "LMNPS" and not ch.isspace()'),
    "GE-mut-r4-c0-ok": ('if ch == "\\t" or 0x20 <= o <= 0x7E:', 'if ch == "\\t" or o < 0x7f:'),
    "GE-mut-r4-utf8-lenient": ('        text = data.decode("utf-8")\n', '        text = data.decode("utf-8", "replace")\n'),
})
MUTANTS.update({
    # CON-450 round 5: paired mutants of the new rules, and the reviewer's SM1 / SM3 / SM4 / SM5 / SM6 / SM8 VERBATIM
    # (SM2, `[ \t]*#` -> `\s*#`, is equivalent: the gate refuses every character that `\s` adds, wherever it stands)
    "GE-mut-r5-hd-ok": ('            elif not hd_quoted and ("$(" in raw or "`" in raw):', '            elif False:'),
    "GE-mut-r5-hd-quoted-too": ('            elif not hd_quoted and ("$(" in raw or "`" in raw):', '            elif ("$(" in raw or "`" in raw):'),
    "GE-mut-r5-hd-dollar-only": ('            elif not hd_quoted and ("$(" in raw or "`" in raw):', '            elif not hd_quoted and "$(" in raw:'),
    "GE-mut-r5-hd-no-open": ('            if _m:\n                hd_end, hd_quoted, hd_open = _m.group(2), bool(_m.group(1)), no', '            if False:\n                hd_end, hd_quoted, hd_open = _m.group(2), bool(_m.group(1)), no'),
    "GE-mut-r5-py-any-encoding": ('    if enc.lower() not in PY_ENCODINGS:', '    if False:'),
    "GE-mut-r5-py-no-nul": ('if b"\\0" in data:', 'if False:'),
    "SM1_lastline_skip": ('    for no, raw in enumerate(text.split("\\n"), 1):\n        if hd_end is not None:',
                          '    for no, raw in enumerate(text.split("\\n")[:-1] if not text.endswith("\\n") else text.split("\\n"), 1):\n        if hd_end is not None:'),
    "SM3_shebang_extra_arg": ('SH_SHEBANGS = ("#!/bin/bash", "#!/usr/bin/env bash")', 'SH_SHEBANGS = ("#!/bin/bash", "#!/usr/bin/env bash", "#!/bin/bash -O extdebug")'),
    "SM4_section_sign_anywhere": ('    return comment_line and o >= 0x80 and unicodedata.category(ch)[0] in "LMNPS" and not ch.isspace()',
                                  '    return (comment_line or ch == "\u00a7") and o >= 0x80 and unicodedata.category(ch)[0] in "LMNPS" and not ch.isspace()'),
    "SM5_del_ok": ('if ch == "\\t" or 0x20 <= o <= 0x7E:', 'if ch == "\\t" or 0x20 <= o <= 0x7f:'),
    "SM6_shebang_slash_prefix": ('        if no == 1 and raw.startswith("#!") and raw not in SH_SHEBANGS:', '        if no == 1 and raw.startswith("#!/") and raw not in SH_SHEBANGS:'),
    "SM8_first_char_only": ('        for col, ch in enumerate(raw, 1):\n            if not _sh_char_ok(ch, com):', '        for col, ch in enumerate(raw[:1], 1):\n            if not _sh_char_ok(ch, com):'),
})
KILLERS = {   # rows tried first (time only; any broken row kills)
    "GE-mut-blockers-ignored": ("GE-sh-attr-declare-l",), "GE-mut-no-sole-use": ("GE-sh-post-sole-readonly",),
    "GE-mut-no-attr-rule": ("GE-sh-attr-backslash",), "GE-mut-attr-name-exact": ("GE-sh-attr-backslash",),
    "GE-mut-attr-any-name": ("GE-sh-gf-other-attr",), "GE-mut-attr-nameref-only": ("GE-sh-attr-backslash",),
    "GE-mut-unset-trusted": ("GE-sh-post-unset-f-squote",), "RVM1-attr-set-luc": ("GE-sh-post-attr-declare-i-escaped",),
    "RVM2-blocker2-declare-only": ("GE-sh-post-attr-local-l-func",), "GE-mut-RVM4-f-only": ("GE-sh-post-unset-plain-trusted",),
    "GE-mut-no-preamble": ("GE-sh-pre-command-declare-l",), "GE-mut-preamble-set-ok": ("GE-sh-pre-set-option",),
    "GE-mut-preamble-no-comment": ("GE-sh-pre-gf-comments", "GE-real"),
    "GE-mut-unset-nonident-ok": ("GE-sh-post-unset-f-brace",), "GE-mut-unset-f-expansion-ok": ("GE-sh-post-unset-f-var",),
    "GE-mut-unset-file-funcs-ok": ("GE-sh-post-unset-other-func",), "GE-mut-helper-any-mention": ("GE-sh-post-helper-call-after",),
    "GE-mut-helper-loop-ok": ("GE-sh-post-helper-loop",), "GE-mut-helper-always": ("GE-sh-post-unset-other-func",),
    "GE-mut-wrapper-func-ok": ("GE-sh-post-command-func",), "GE-mut-trap-funcdef-ok": ("GE-sh-post-trap-defines-func",),
    "GE-mut-dup-trusted-ok": ("GE-sh-post-redefine-trusted",), "GE-mut-RM2-trailing-anything": ("GE-sh-trailing-code",),
    "GE-mut-RM3-any-expr-first": ("GE-py-expr-first",), "GE-mut-RM6-any-receiver": ("GE-py-os-receiver",),
    "RV3M1-preamble-adjacent-only": ("GE-sh-pre-code-then-comment",), "RV3M2-preamble-admits-set": ("GE-sh-pre-set-option",),
    "RV3M3-scoped-helper-no-loop-check": ("GE-sh-post-helper-loop",),
    "RV3M4-scoped-helper-multi-def": ("GE-sh-post-helper-defined-twice",),
    "RV3M5-trusted-redefined-twice-ok": ("GE-sh-post-redefine-trusted",),
    "RV3M6-wrapper-trusted-only": ("GE-sh-post-command-file-func",), "RV3M7-dash-c-func-ok": ("GE-sh-post-dash-c-func",),
    "RV3M8-unset-file-func-ok": ("GE-sh-post-unset-other-func",),
    "GE-mut-r4-no-gate": ("GE-r4-pre-cr-B01",), "GE-mut-r4-universal-newline": ("GE-r4-pre-cr-B01",),
    "GE-mut-r4-any-shebang": ("GE-r4-shebang-env-S-B13",), "GE-mut-r4-shebang-prefix": ("GE-r4-shebang-argument",),
    "GE-mut-r4-comment-any-char": ("GE-r4-pre-nbsp-comment",), "GE-mut-r4-code-nonascii-ok": ("GE-r4-nonascii-code-after",),
    "GE-mut-r4-c0-ok": ("GE-r4-pre-ff-blank",), "GE-mut-r4-utf8-lenient": ("GE-r4-invalid-utf8",),
    "GE-mut-r5-hd-ok": ("GE-r5-hd-dollar-R4-2-D2",), "GE-mut-r5-hd-quoted-too": ("GE-r5-gf-hd-quoted-substitution",),
    "GE-mut-r5-hd-dollar-only": ("GE-r5-hd-backtick",), "GE-mut-r5-hd-no-open": ("GE-r5-hd-dollar-R4-2-D2",),
    "GE-mut-r5-py-any-encoding": ("GE-r5-py-cookie-utf7-R4-1",), "GE-mut-r5-py-no-nul": ("GE-r5-py-nul",),
    "SM1_lastline_skip": ("GE-r5-lastline-no-newline-SM1",), "SM3_shebang_extra_arg": ("GE-r4-shebang-argument",),
    "SM4_section_sign_anywhere": ("GE-r5-section-sign-code-SM4",), "SM5_del_ok": ("GE-r5-del-code-SM5",),
    "SM6_shebang_slash_prefix": ("GE-r4-shebang-space",), "SM8_first_char_only": ("GE-r4-nbsp-code-after",),
}
_TOK = re.compile(r"""[A-Za-z_][A-Za-z_0-9]*|\d+|'[^'\n]*'|"[^"\n]*"|[^\sA-Za-z_0-9]""")


def _toks(t):
    # Layout-insensitive view of Python source: (token, start, end) triples; the formatter (ruff) re-wraps lines, adds/drops a
    # trailing comma and wrapping parentheses and normalises quote style, so an anchor is matched on its token sequence, never its exact whitespace.
    out = []
    for m in _TOK.finditer(t):
        g = m.group(0)
        if g in "()":      # ruff adds/drops wrapping parentheses when it re-wraps a long condition
            continue
        if g[0] == "'" and len(g) >= 2 and '"' not in g:     # ruff normalises single-quoted strings to double quotes
            g = '"' + g[1:-1] + '"'
        out.append((g, m.start(), m.end()))
    return out


def _anchor(src, anc):
    """All (start, end) spans of `anc` in `src`: exact text first, else the layout-insensitive token sequence."""
    n = src.count(anc)
    if n:
        return [(m.start(), m.start() + len(anc)) for m in re.finditer(re.escape(anc), src)]
    a = [t for t, _s, _e in _toks(anc) if t != ","]
    st = [(t, s, e) for t, s, e in _toks(src) if t != ","]
    return [(st[i][1], st[i + len(a) - 1][2]) for i in range(len(st) - len(a) + 1) if [x[0] for x in st[i:i + len(a)]] == a]


# Review F1: the token matcher cannot splice a replacement that carries its own parentheses (it ignores the source's), so the nine
# mutants below are anchored by EXACT text of the formatted census; every mutated source is compile()d in the loop, and a
# SyntaxError is reported as `bad`, never as a kill.
_RET = """    return (
        comment_line
        and o >= 0x80
        and unicodedata.category(ch)[0] in "LMNPS"
        and not ch.isspace()
    )"""
_ISET = """_GE_ATTR = set(
    "lucin"
)"""
_IEXPR = """    i = (
        1
        if (
            body
            and isinstance(body[0], ast.Expr)
            and isinstance(body[0].value, ast.Constant)
            and isinstance(body[0].value.value, str)
        )
        else 0
    )"""
_FN = """fn_capable = (
                    "f" in u_letters or "v" not in u_letters
                )"""
_EXACT = {
 "GE-mut-attr-nameref-only": (_ISET, '_GE_ATTR = set("n")'),
 "RVM1-attr-set-luc": (_ISET, '_GE_ATTR = set("luc")'),
 "GE-mut-RM3-any-expr-first": (_IEXPR, "    i = 1 if (body and isinstance(body[0], ast.Expr)) else 0"),
 "GE-mut-RVM4-f-only": (_FN, 'fn_capable = "f" in u_letters'),
 "GE-mut-helper-loop-ok": ("for k in range(a, uline + 1)", "for k in range(0)"),
 "RV3M3-scoped-helper-no-loop-check": ("""        return not [
            k
            for k in range(a, uline + 1)""", """        return True or not [
            k
            for k in range(a, uline + 1)"""),
 "GE-mut-r4-comment-any-char": (_RET, "    return comment_line and o >= 0x80"),
 "GE-mut-r4-code-nonascii-ok": (_RET, _RET.replace("        comment_line\n        and o", "        o")),
 "SM4_section_sign_anywhere": (_RET, _RET.replace("        comment_line\n", '        (comment_line or ch == "\u00a7")\n')),
}
_BAD = {"GE-mut-attr-nameref-only", "GE-mut-RM3-any-expr-first", "RVM1-attr-set-luc", "GE-mut-RVM4-f-only", "GE-mut-helper-loop-ok",
        "RV3M3-scoped-helper-no-loop-check", "GE-mut-r4-comment-any-char", "GE-mut-r4-code-nonascii-ok", "SM4_section_sign_anywhere"}
assert set(_EXACT) == _BAD
MUTANTS.update(_EXACT)
# no-op control (review F1): replacing an anchor with ITSELF must leave every row holding -- the harness must not kill it
_ctl = '_GE_ATTR = set(\n    "lucin"\n)'
_ctl_src = CEN_SRC.replace(_ctl, _ctl) if CEN_SRC.count(_ctl) == 1 else None
if _ctl_src is None:
    bad("[CONTROL-noop] control anchor found %d times (expected 1)" % CEN_SRC.count(_ctl))
else:
    _cp = os.path.join(work, "CONTROL_noop_census.py")
    open(_cp, "w", encoding="utf-8").write(_ctl_src)
    _cb = sorted(k for k, (held, _d) in suite(_cp).items() if not held)
    if _cb:
        bad("[CONTROL-noop] an identity mutation was KILLED by %s -- the harness kills no-ops" % ",".join(_cb))
    else:
        ok("[CONTROL-noop] an identity mutation is NOT killed (every row holds)")
for name, (old, new) in MUTANTS.items():
    spans = _anchor(CEN_SRC, old)
    n = len(spans)
    if n != 1:
        bad("[%s] mutation anchor found %d times (expected 1) -- source drifted" % (name, n))
        continue
    mp_ = os.path.join(work, name + "_census.py")
    if CEN_SRC.count(old) == 1:
        mut_src = CEN_SRC.replace(old, new)
    else:
        mut_src = CEN_SRC[:spans[0][0]] + new.strip() + CEN_SRC[spans[0][1]:]
    open(mp_, "w", encoding="utf-8").write(mut_src)
    try:    # a mutant that does not parse is "killed" by a SyntaxError, not by the rule it targets (review F1)
        compile(mut_src, mp_, "exec")
    except SyntaxError as e_:
        bad("[%s] the mutated census does not parse (%s) -- a SyntaxError is not a kill; fix the anchor" % (name, e_.msg))
        continue
    r = suite(mp_, first=KILLERS.get(name, ()), stop=True)
    broken = sorted(k for k, (held, _d) in r.items() if not held)
    if broken:
        ok("[%s] KILLED by %s" % (name, ",".join(broken)))
    else:
        bad("[%s] SURVIVED: every row still holds with the mutant" % name)
print("SUMMARY pass=%d fail=%d" % (passes, fails))
sys.exit(1 if fails else 0)
PY
