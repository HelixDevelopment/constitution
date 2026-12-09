#!/usr/bin/env python3
"""check_upstream_fork_register.py -- integrity and schema check for the third-party upstream register.

Purpose
  Checks docs/third_party/upstream_fork_register.md (the register) and docs/dependencies/upstream_forks.tsv
  (the machine fork register) against their sources, with allow-lists instead of recognisers:
    * generated blocks: the four blocks between the fixed marker lines are rendered by render() of
      scripts/upstream_forks/render_register.py from the tracked data (candidates.tsv, id_mapping.tsv,
      codegraph_patches.tsv, sources.tsv, the fork TSV, the item database) and compared byte for byte. A
      block missing or present twice, a malformed marker, an END without its BEGIN and any byte
      difference FAIL; a difference prints the first differing line and a diff of at most 20 lines;
    * character set: every byte of the register is LF, printable ASCII (0x20..0x7E) or U+00A7; anything
      else (CR included) FAILs with its code point and line;
    * tables: the only table outside the blocks is the metadata header directly under the H1; its keys
      are a closed ordered list, each exactly once; every other table line, and every '|' outside a
      code span outside the blocks and the header, FAILs;
    * markup: '<' and '\\' FAIL everywhere except on the eight marker lines; only inline links
      [text](target) are allowed (no image, reference definition or reference use); a target is a
      '#heading' of the register, a relative path to a tracked file, or a declared https URL;
    * code spans: one line each, closed by a backtick run of the same length; an unmatched run FAILs;
    * TP tokens: in prose, every 'T', optional non-alphanumerics, 'P', optional non-alphanumerics, then
      a digit or one of O o I l | (at a word start, any case) must be exactly TP-<two or more digits>,
      the id of a row of candidates.tsv; in a code span the same holds for an upper-case T and P, and for
      a 't' or 'p' of any case followed by '-' and a digit, so code identifiers such as tp1, tp.x1 and
      tpl.Execute stay legal there;
    * item ids: every [A-Z][A-Z0-9]+-<digits> token, in prose and in code spans, is a TP id, an item of
      the database, or an old id in id_mapping.tsv. An id look-alike is a known prefix, a separator and
      digits. With an upper-case prefix any separator but '-' (ANY run of characters other than letters,
      digits and line ends, so repeated and mixed marks are one class) makes a look-alike that FAILs in
      prose and in a code span: CON_424242, CON 424242, CON.424242, CON - 424242, CON__424242,
      CON#424242, CON_-424242. A lower-case or mixed-case prefix makes a look-alike only when its separator
      holds no blank: in prose any such separator (tp-01, con-424242, con.2, con:2 FAIL; 'con: 2' is a
      word), in a code span only '-' and '_' (`con-424242` and `tp_01` FAIL; `con.424242`, `con:424242`,
      `con#424242`, `tp(1)` and `tp[0]` are code and pass: class A21). Whatever follows the digits up to the
      next blank must be one of ID_TRAILERS ("'s", then closing marks), else the id is a look-alike
      (CON-424242a, CON-2002.1, CON-2002_x, CON-2002-1, CON-2002:1); only PREFIX-<digits> is not a
      look-alike;
    * one claim tokenizer: the shapes below (SHAPE_ALTS: section number with its clauses, a section sign
      not followed by a number, 'section N.N' written without the sign, id range, IPv4 address, #N,
      detached :N, id look-alike) are read by ONE regular expression, applied
      identically to the prose of a line (code spans and link targets blanked) and to the content of each
      code span, after fold(): NFKC one character at a time, then a map of the Cyrillic and Greek
      look-alikes of T, P, O, I and l (CONFUSABLES). Item descriptions are folded the same way before
      the TP binding check, so a Cyrillic or fullwidth TP is a TP;
    * prose words (default deny): on every line outside code spans and link targets, the lines of the
      generated blocks included, '&' and '@' FAIL, and every word must fully match the closed prose word
      grammar: a plain or hyphenated word or a version of at most three parts (round-1, v1.6.7,
      Apache-2.0, v1.6.7-rc1), an id range X..Y, #N, :N or :N-M, ~N%, an ISO timestamp, a clock time, a
      section number (section-sign form), an --option, a heading or list marker, a table rule, a number
      with thousands commas or a factor (1,231, 3.5x), a fraction (1/2), HTTP/<digit>, an abbreviation of
      single letters (e.g, i.e) or one of the closed words and/or, TCP/IP, I/O, read/write,
      input/output, client/server, Node.js, ASP.NET, C++, C#, F#, .NET, each also with "'s" in prose
      (a closed word is also legal as a code-span token and is never a citation there). Each alternative (PROSE_ALTS) and each closed
      word is one line of the source, proven by a generated mutant. Anything else (a path, URL, host
      name, IPv4 address, file name, character reference, symbol, '~' word) FAILs and belongs in a code
      span. A prose word with '.' or '/' that names a tracked file or a path segment of this repository
      FAILs (cite it in a code span);
    * free-text claims (closed grammar): an id range names two ids of one prefix, ascending, at most 200
      apart, every id existing; a detached :N or :N-M names a line range 1 <= a <= b <= lines of the
      nearest citation earlier on the same line, which must be one repository file (no citation, or any
      other citation there, FAILs; a declared upstream file there is accepted, its lines unchecked); a #N
      is quoted, as #N not followed by a digit and not preceded by a letter, digit or '&', in a file the
      register cites; a section number, written §N or 'section N.N' (any case, at least one dot; the word
      joined to its number by blanks or by '-', ':' or '_', not after a hyphen), names a heading of the
      anchor file; a section sign must be followed directly by its number, a section number must not run
      into a letter, digit, '_' or '%' (§11.4.66Z, 11.4.999b), and a clause must be attached to it
      (§11.4.66 (Z) FAILs; write §11.4.66(Z)) (section 11.4.305 itself
      excepted: its absence is the anchor BLIND), and each clause written after it, (A)(2) and the like,
      occurs as '(A)' and '(2)' in the text of that section (for 11.4.305 only when its clause (F) was
      read); an id range in which the second id has no prefix (TP-01..99) and an IPv4 address FAIL;
    * citations: a code span word holding '://' or a path shape ('/', '@', 'github.com', a dot before a
      letter), and a token that is a tracked file once any :N or :N-M is removed (a dotless name such as
      LICENSE:5), is a citation. A name that is a path of this repository once any :N, :N-M or #... part is
      removed is always judged as that path: a tracked file, a tracked directory ending '/', or a glob,
      with a line range 1 <= a <= b <= lines, no range on a directory or an input file, and no '#' part.
      Otherwise it must be exactly one of: a declared code-term, a declared url, github.com/OWNER/REPO
      naming a known repository, github.com/OWNER/REPO/<an upstream-path declared for OWNER/REPO>, or a
      declared upstream-path or npm-package of docs/third_party/external_names.tsv (kinds github-repo,
      npm-package, upstream-path, url, code-term, each with its own grammar). A code-term is an
      identifier path from an allow-list grammar (identifiers joined by dots, optional '()', or the
      tok:${hash12(entry.access)} template form; no '/', ':N', '@' or '://'), is not a tracked file or a
      path segment of this repository, and has a known upstream. Every external name must be used, and
      every npm-package, upstream-path, url and code-term must be quoted, with identifier boundaries, in
      a file the register cites;
    * citation manifest (docs/third_party/upstream_fork_register.sha256): the sha256 of every cited file
      and line range; a missing entry, a changed hash, a duplicate and an unused entry FAIL;
    * SHA256SUMS: every tracked SHA256SUMS between a cited file and the root is verified by running
      `sha256sum --check --strict --quiet SHA256SUMS` in its directory (exit 0 required; the tool
      and its version are printed; tool absent or timeout is BLIND). Its lines must match
      '<64 hex> <space or *><name>' (CRLF allowed); a name is mapped by realpath, as the OS opens it;
      an absolute name or one resolving outside the SUMS directory FAILs; a cited file below a
      SHA256SUMS must be listed by one of them;
    * bindings (default deny, whatever the word order): a TP token (the prose rule above) may appear
      in an item description only (1) in the item of that TP row, which also holds its rendered binding
      line exactly once and names no other row, or (2) in an item listed in
      docs/third_party/tp_mentions.tsv (tracked; columns item, reason; each item once, existing, not a
      row's item), which names existing rows as exactly TP-<digits> and holds no binding line. Every
      other item naming a row FAILs;
    * the fork TSV against clause (F) of section 11.4.305, read at run time from --anchor: every row
      field phrase maps to one column, every vocabulary value is in its closed set; the anchor absent
      makes the verdict BLIND when everything else passed.
  Without --offline every distinct GitHub repository (row upstreams, TSV URLs, github-repo external
  names) is probed with an anonymous `git ls-remote --heads`; an empty answer is NOT-FOUND, a timeout
  is BLIND.

Usage
  check_upstream_fork_register.py [--repo DIR] [--db SQLITE] [--anchor CONSTITUTION_MD] [--offline]
                                  [--timeout SECONDS] [--print-manifest]
  Defaults: --repo the git top level of the current directory; --db docs/workable_items.db;
  --anchor Constitution.md (relative to --repo). --print-manifest prints the manifest the current cited
  content needs and exits 0; it writes nothing.

Controls (run first; any failure makes the verdict BLIND)
  path-positive / path-negative, db-positive / db-negative, sums-right / sums-wrong (the sha256sum tool
  accepts a right hash and refuses a wrong one), repo-positive / repo-negative (network mode only).

Outputs
  every line goes through one sink (render_register.redact) that rewrites a path under the checkout
  root to its repository-relative form and the root alone to '.', the home directory to <HOME> and any
  other absolute path to <abs>/<basename>; an uncaught exception goes through it too.

Exit
  0 PASS; 1 FAIL; 2 BLIND (a control failed, a source is unreadable, the anchor is absent with every
  other check passing, a probe or the SUMS tool timed out, or an internal error); 3 PASS-OFFLINE (never
  a pass); 64 usage error.

Limits (stated, not closed; each pinned by a test of the suite)
  The manifest is written by --print-manifest, so a cited file outside every SHA256SUMS can be
  rewritten together with its manifest line; review of the manifest diff is the control. A cited line
  is not proven to say what the prose claims, and a code span without a path shape (runStdio, EOF) is
  not a citation and is not checked. An external name is declared, not verified (except github-repo
  names online); its quoting in a cited file proves only that the name occurs there. A link fragment
  into another file is not checked. L1: an upstream-path's line range, and a detached :N after an
  upstream-path, are not checked (its lines are not in this repository). L2: an id with an unknown
  lower-case prefix (zzq-424242) passes. L3: a row number spelled out in words passes. L6: an id
  look-alike with no separator at all (CON424242) passes. L7: a clause is checked by the literal
  presence of '(X)' anywhere in the text of its section, so a nested clause ((A)(2)) is not proven to be
  clause (2) of clause (A). L9 (closed in round 3 of the structural item): every clause run after a
  section number, and every section number of a list, is read with ONE connector set (LIST_CONNECTORS:
  , - ; : / | & + .. and or to through plus; the same in prose and in code spans), inside one parenthesis,
  between parentheses and between numbers; a clause label may be dotted (E.4); a run that cannot be read
  fails, and so does a label-like group reached through any other mark ('§N(B) ~ (Z)', '§N: (Z)', a stray
  bracket '§N(B) ( (Z)', in a code span also '.', '!' and '?') or through ONE lower-case word ('§N(B) versus
  (Z)', '§N until (Z)'); connector words are read in any case ('AND', 'To'); a glued mark that is no connector,
  then a digit, runs into the number ('§11.4.66'11.4.999'). The class inventory behind this (every printable
  ASCII mark, glued and spaced, and a word list, between two groups, inside a group and between numbers, in
  prose and in code spans) is docs/qa/third_party_register_2026_12_07/runs_structural4/r8_class_probes_*.txt.
  L16: a gap of two or more words ('§N(B) and then (Z)', '§N(B), and more (Z1)') or of one word with a
  capital ('§11.4.305 Terms, (C)(2)', a heading's name) ends the run, and so does a sentence end in prose ('(B). (Z)', '(B)! (Z)': the mark glued to the run, then a blank); the group after
  it is not read. L17: an abbreviated section number ('§11.4.107(10)/.112') is not read. L11: a line number written in words after a
  citation ('line 5') is not read. L12: an id whose prefix is spelled with separators inside it (C-O-N-5)
  is not read. L13: a section or id list continued across a line break after its connector ('§N and' then
  'M' on the next line) is not read; a section word ('section', 'sec.', '§§') or an upper-case id prefix
  that ends one line is joined to a number that starts the next. L10: a detached :N glued to a '.' or ':' (.:5, ::5) is not read, so
  an address such as ::1 stays literal. L8: fold() maps only the listed confusables; another script's look-alike of
  T or P (and every look-alike of other letters) is not folded. By design (refusals, not limits): L4 a
  TP look-alike inside a code span is refused, L5 'e.g.' written inside a code span is refused and L5b
  'HTTP/2' written inside a code span is refused (write them in prose); L14 a bare dotted number of three
  or more parts of one of the anchor's heading families (11.4.N) is a section claim, so a version of that
  shape is written with 'v' (a two-part number such as 12.5 or 12.30 is an ordinary number); L15 an
  upper-case id prefix followed by punctuation and digits ('TP: 9') is refused as a look-alike; L18 a bare
  number joined to a canonical id by a connector ('CON-2002, 3 findings', 'CON-2002 and 2 others') is read
  as a continued id and refused (write the number in words or reorder the sentence).
  The fork TSV maps one column to each phrase of the clause (F) row-field list, fix_commits to 'fix
  commits' included; an anchor whose list lacks a phrase the TSV maps (an earlier text without 'fix
  commits') FAILs that mapping: the TSV follows the anchor text it lands with.

Side-effects
  none: reads files, the database (read-only URI), `git ls-files`, runs sha256sum in a temporary
  directory for its control; network reads only.

Dependencies
  python3 (standard library), git, sha256sum supporting --check --strict (GNU or uutils coreutils)

Cross-references
  docs/scripts/check_upstream_fork_register.md, scripts/upstream_forks/render_register.py,
  scripts/upstream_forks/tests/test_check_upstream_fork_register.py, section 11.4.305 (F), 11.4.294 (H),
  11.4.273 (control needles), 11.4.201 (BLIND is never a pass).
"""
import argparse
import difflib
import fnmatch
import hashlib
import os
import posixpath
import re
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import traceback
import unicodedata

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_register as rr  # noqa: E402

MANIFEST = "docs/third_party/upstream_fork_register.sha256"
CHECKER = "scripts/upstream_forks/check_upstream_fork_register.py"
SUMS = "SHA256SUMS"
METADATA_KEYS = ["Revision", "Created", "Last modified", "Status", "Status summary", "Authority", "Landing order",
                 "Scope", "Issues", "Item ids", "Issues summary", "Fixed", "Fixed summary", "Continuation"]
META_ROW = re.compile(r"^\| ([^|]+) \| ([^|]+) \|$")
CITATION = re.compile(r"^([A-Za-z0-9_.@*-]+(?:/[A-Za-z0-9_.@*-]+)*/?)(?::([0-9]+)(?:-([0-9]+))?)?$")
TOKEN_SHAPE = re.compile(r"^([A-Za-z0-9_.*-]+(?:/[A-Za-z0-9_.*-]+)*)(?::([0-9]+)(?:-([0-9]+))?)?$")
TP_TRIGGER = re.compile(r"(?<![A-Za-z0-9])[Tt][^A-Za-z0-9\n]*[Pp][^A-Za-z0-9\n]*[0-9OoIl|]")
TP_CANON = re.compile(r"TP-[0-9]{2,}(?![A-Za-z0-9])")
ITEM_TOKEN = re.compile(r"(?<![A-Za-z0-9])[A-Z][A-Z0-9]+-[0-9]+(?![A-Za-z0-9])")
LINK = re.compile(r"\[([^\[\]\n]*)\]\(([^\s()<>]*)\)")
BAD_LINK = re.compile(r"\]\(|!\[|\]\[|^ {0,3}\[[^\]]*\]:")
TABLE_LINE = re.compile(r"^\s*(?:>\s*)?\|")
HEADING = re.compile(r"^#{1,6}\s+(.*?)\s*#*\s*$")
SUMS_LINE = re.compile(r"^([0-9A-Fa-f]{64}) ([ *])(.+?)\r?$")
NPM_NAME = re.compile(r"^(?:@[a-z0-9][a-z0-9._-]*/)?[a-z0-9][a-z0-9._-]*$")
UPSTREAM_PATH = re.compile(r"^[A-Za-z0-9_.@-]+(?:/[A-Za-z0-9_.@-]+)*$")
URL_NAME = re.compile(r"^https://((?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,})(/[A-Za-z0-9_.~%/-]*)?$")
KINDS = ("github-repo", "npm-package", "upstream-path", "url", "code-term")
# a code-term is an identifier path (two or more identifiers joined by '.', optionally '()'), or the one
# template form IDENT:${IDENT(IDENT.IDENT...)}; it never holds '/', ':N', '#', '-' or a space, so it can
# never be read as a path, a line citation or a host name (an allow-list, not a recogniser)
IDENT = r"[A-Za-z_$][A-Za-z0-9_$]*"
CODE_TERM = re.compile(r"^(?:{i}(?:\.{i})+(?:\(\))?|{i}:\$\{{{i}\({i}(?:\.{i})+\)\}})$".format(i=IDENT))
# a declared external name (npm-package, upstream-path, url, code-term) must be quoted, at token
# boundaries, in a file the register cites: its provenance is the evidence, not the declaration
QUOTE_EDGE = (r"(?<![A-Za-z0-9_$])", r"(?![A-Za-z0-9_$]|\.[A-Za-z0-9])")
TP_MENTIONS = "docs/third_party/tp_mentions.tsv"
TP_MENTIONS_COLUMNS = ["item", "reason"]
SECTION_HEAD = re.compile(r"^#{2,4} §([0-9]+(?:\.[0-9]+)*) —", re.M)
SECTION_SELF = "11.4.305"  # read and checked by read_anchor(); its absence is the anchor BLIND
RANGE_MAX = 200
ANCHOR_HEAD = "### §11.4.305 —"
ANCHOR_DEFAULT = "Constitution.md"
VOCAB_LABELS = {
    "lifecycle state": "Lifecycle state of a fork-register row:",
    "contribution channel": "Contribution channel:",
    "contribution state": "Contribution state, as read back:",
    "return trigger": "Return trigger:",
    "return basis": "Return basis:",
}
FIELDS_LABEL = re.compile(r"Fork-register row fields, at minimum(?:\s*\([^()]*\))?:")
VTOK = re.compile(r"`([a-z][a-z0-9-]*)`")
VRUN = re.compile(r"\s*`[a-z][a-z0-9-]*`(?:\s*/\s*`[a-z][a-z0-9-]*`)*")
VMORE = re.compile(r"\s*;\s*and\b[^;:`]*:((?:\s*(?:/|,|and)?\s*`[a-z][a-z0-9-]*`)+)\s*(?=;|$)")
FIELD_LINE = re.compile(r"^#\s*field\s+([a-z0-9_]+)\s*=\s*(.+?)\s*$")
# inside a code span only an upper-case T..P..digit, or T..P followed by '-' and a digit in any case, is a
# TP token: 'tp1', 'tp.x1' and 'tpl.Execute' are code identifiers (prose keeps the any-case TP_TRIGGER)
TP_SPAN = re.compile(r"(?<![A-Za-z0-9_$])(?:T[^A-Za-z0-9\n]*P[^A-Za-z0-9\n]*[0-9OoIl|]"
                     r"|[Tt][^A-Za-z0-9\s]*[Pp][^A-Za-z0-9\s]*-[^A-Za-z0-9\s]*[0-9OoIl|])")
# the prose word grammar (default-deny): outside code spans and link targets every word, after removing
# ( ) [ ] " * and stripping a leading ' _ and trailing . , ; : ! ? ' _, must fully match one of these named
# alternatives. Each alternative is on its own line: the paired mutation run removes each line in turn and
# the suite must fail (a case depends on every alternative); the same holds for each closed word.
PROSE_CLOSED_WORDS = [
    "and/or",
    "TCP/IP",
    "I/O",
    "read/write",
    "input/output",
    "client/server",
    "Node.js",
    "ASP.NET",
    "C++",
    "C#",
    "F#",
    ".NET",
]
PROSE_ALTS = [
    ("word", r"[A-Za-z0-9]+(?:[-'_][A-Za-z0-9]+)*(?:\.[0-9]+){0,2}(?:'s)?"),  # word, version 'v1.6.7', "v1.6.7's"
    ("id-range", r"[A-Z][A-Z0-9]+-[0-9]+\.\.[A-Z][A-Z0-9]+-[0-9]+"),  # 'TP-01..TP-09' (every id must exist)
    ("issue", r"#[0-9]+"),  # '#1567' (quoted in a cited file)
    ("line", r":[0-9]+(?:-[0-9]+)?"),  # ':2459' (after a file citation on the same line)
    ("percent", r"~?[0-9]+(?:\.[0-9]+)?%"),  # '40%', '~40%', '12.5%'
    ("timestamp", r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z"),
    ("option", r"--[a-z][a-z0-9-]*"),  # '--mcp'
    ("heading-mark", r"#{1,6}"),
    ("list-mark", r"[-+]"),
    ("table-rule", r"[|:-]+"),
    ("abbreviation", r"[a-z](?:\.[a-z])+"),  # 'e.g', 'i.e'
    ("fraction", r"[0-9]+/[0-9]+"),  # '1/2'
    ("http-version", r"HTTP/[0-9](?:\.[0-9])?"),  # 'HTTP/2'
    ("thousands", r"[0-9]{1,3}(?:,[0-9]{3})+"),  # '1,231'
    ("factor", r"[0-9]+(?:\.[0-9]+)?x"),  # '3.5x'
    ("clock", r"(?:[01]?[0-9]|2[0-3]):[0-5][0-9]"),  # '12:30'
    ("pre-release", r"v[0-9]+(?:\.[0-9]+){1,2}-(?:rc|alpha|beta|pre)[0-9]*"),  # 'v1.6.7-rc1'
    ("closed-word", "(?:%s)(?:'s)?" % "|".join(re.escape(w) for w in PROSE_CLOSED_WORDS)),  # the list above, "ASP.NET's"
]
PROSE_WORD = re.compile("(?:" + "|".join(p for _, p in PROSE_ALTS) + ")")
# a code-span token is path-shaped (so it must resolve) when it holds '/', '@', 'github.com' or a dotted name
PATH_SHAPED = re.compile(r"/|@|github\.com|(?:^|[^A-Za-z0-9])\.[A-Za-z]|[A-Za-z0-9_)\]}]\.[A-Za-z]", re.I)
EMPTY = "-"


# confusable folding, one character in and one out (so columns stay put): NFKC first (fullwidth and
# mathematical letters and digits become ASCII), then this map of look-alikes of the letters and digits
# the TP rules read (T, P, O, I, l and their lower-case forms). One entry per line: each is proven by a
# mutant and a suite case. The register itself is printable ASCII (the character-set check), so folding
# changes nothing there; it matters for item descriptions, which are free text.
CONFUSABLES = {
    "\u0422": "T",  # CYRILLIC CAPITAL LETTER TE
    "\u0442": "t",  # CYRILLIC SMALL LETTER TE
    "\u03a4": "T",  # GREEK CAPITAL LETTER TAU
    "\u03c4": "t",  # GREEK SMALL LETTER TAU
    "\u0420": "P",  # CYRILLIC CAPITAL LETTER ER
    "\u0440": "p",  # CYRILLIC SMALL LETTER ER
    "\u03a1": "P",  # GREEK CAPITAL LETTER RHO
    "\u03c1": "p",  # GREEK SMALL LETTER RHO
    "\u041e": "O",  # CYRILLIC CAPITAL LETTER O
    "\u043e": "o",  # CYRILLIC SMALL LETTER O
    "\u039f": "O",  # GREEK CAPITAL LETTER OMICRON
    "\u03bf": "o",  # GREEK SMALL LETTER OMICRON
    "\u0406": "I",  # CYRILLIC CAPITAL LETTER BYELORUSSIAN-UKRAINIAN I
    "\u0399": "I",  # GREEK CAPITAL LETTER IOTA
    "\u04c0": "I",  # CYRILLIC LETTER PALOCHKA
    "\u04cf": "l",  # CYRILLIC SMALL LETTER PALOCHKA
}


def fold(text):
    """NFKC, then CONFUSABLES, one character at a time; a character whose NFKC form is longer than one
    character is kept (then mapped), so every column of the input is a column of the output."""
    out = []
    for c in text:
        if c < "\x80":
            out.append(c)
            continue
        n = unicodedata.normalize("NFKC", c)
        if len(n) != 1:
            n = c
        out.append(CONFUSABLES.get(n, n))
    return "".join(out)


# the claim tokenizer: ONE ordered list of shapes, applied identically, after fold(), to the prose of a line
# (code spans and link targets blanked) and to the content of each code span. A free-text claim is judged by
# its shape wherever it is written; each alternative is on its own line and proven by a mutant.
SHAPE_ALTS = [
    ("section", r"§(?:§[ \t]*)?(?P<sec>[0-9]+(?:\.[0-9]+)*)"),
    ("section-sign-bare", r"§(?![0-9§])"),
    ("section-word", r"(?<![A-Za-z0-9_$-])(?i:(?:sub)?sections?(?:[ \t]+|[ \t]*[-:_][ \t]*)|secs?(?:\.[ \t]*|[ \t]+))(?P<swn>[0-9]+(?:\.[0-9]+)+)(?![0-9])"),
    ("clause-word", r"(?<![A-Za-z0-9_$])(?i:clauses?)[ \t]*[(\[][A-Za-z0-9]"),
    ("range", r"(?<![A-Za-z0-9_$])(?P<rp>[A-Za-z][A-Za-z0-9]*)-(?P<ra>[0-9]+)\.\.(?:(?P<rq>[A-Za-z][A-Za-z0-9]*)-)?"
              r"(?P<rb>[0-9]+)(?![A-Za-z0-9])"),
    ("ipv4", r"(?<![A-Za-z0-9_$.])[0-9]{1,3}(?:\.[0-9]{1,3}){3}(?![A-Za-z0-9_$]|\.[0-9])"),
    ("section-bare", r"(?<![A-Za-z0-9_$.§/@#:'-])(?P<sbn>(?>[0-9]+(?:\.[0-9]+)+))"),
    ("hash", r"(?<![A-Za-z0-9_$&#])#(?P<hn>[0-9]+)(?![A-Za-z0-9_])"),
    ("line", r"(?<![A-Za-z0-9_$.:])(?P<line>:(?P<la>[0-9]+)(?:-(?P<lb>[0-9]+))?)(?![A-Za-z0-9_])"),
    ("idlike", r"(?<![A-Za-z0-9_$])(?P<ip>{prefixes})(?P<isep>{seps})(?P<inum>[0-9]+)(?![0-9])"),
]
# an id look-alike is a known prefix, a separator and digits. An upper-case prefix with any separator but '-'
# is a look-alike; a lower-case or mixed-case one is a look-alike only when its separator holds no blank: in
# prose any such separator (con.2, con:2, con-2 fail; 'con: 2' and 'con, 2' are words), in a code span only
# '-' and '_' (`con.2`, `tp(1)`, `tp[0]` and `con = 2` are code). Whatever follows the digits up to the next blank is part
# of the id: it must be one of ID_TRAILERS (in this order), else the id is a look-alike (CON-2002-1, CON-2002:1,
# CON-2002x); and a bare number joined to a canonical id by a connector (CON-2002 and 2099) fails.
LOOKALIKE_SEPS = [
    ("non-alnum-run", r"[^A-Za-z0-9\n]+"),
]
LOWER_LOOKALIKE_SEP = {"prose": r"[^A-Za-z0-9\s]+", "span": r"[-_]+"}
ID_TRAILERS = [
    ("possessive", r"(?:'s)?"),
    ("closing", r"[.,;:!?)\]}'\"*_~]*"),
]


def shape_regex(prefixes):
    seps = "|".join(p for _, p in LOOKALIKE_SEPS)
    pre = "|".join(re.escape(p) for p in sorted(prefixes, key=lambda x: (-len(x), x)))
    alts = []
    for kind, pat in SHAPE_ALTS:
        if kind == "idlike":
            pat = pat.replace("{prefixes}", "(?i:%s)" % pre).replace("{seps}", "(?:%s)" % seps)
        alts.append("(?P<k_%s>%s)" % (kind.replace("-", "_"), pat))
    return re.compile("|".join(alts))


# ONE connector set (review round 2 of the structural item, F1: a clause after a connector outside the old set,
# such as 'to', ';' or '|', was never read). The same set joins the labels of one clause group, joins clause
# groups, and joins the numbers of a section list, in prose and in code spans alike. It holds every connector
# the anchor writes in those three places (class inventory: docs/qa/third_party_register_2026_12_07/tools/
# connector_inventory.py, run on the real anchor). One entry per line, each removed in turn by a generated
# mutant. A punctuation connector may stand with or without blanks; a word connector needs a non-letter on both
# sides ('and(Z)' is read, 'andC' is not). Every entry is a literal; connector_pattern() builds the regex.
LIST_CONNECTORS = [
    ("comma", ","),
    ("hyphen", "-"),
    ("semicolon", ";"),
    ("colon", ":"),
    ("slash", "/"),
    ("pipe", "|"),
    ("ampersand", "&"),
    ("plus-sign", "+"),
    ("dots", ".."),
    ("and", "and"),
    ("or", "or"),
    ("to", "to"),
    ("through", "through"),
    ("plus", "plus"),
]


def connector_pattern(entries):
    """The regex of a list connector: one punctuation entry (a run of dots for '..') or one word entry in any
    case ('AND', 'To'), with optional blanks around it."""
    punct = [re.escape(v) + (r"\.*" if v == ".." else "") for _, v in entries if not v.isalpha()]
    words = [re.escape(v) for _, v in entries if v.isalpha()]
    alts = [r"[ \t]*(?:%s)[ \t]*" % "|".join(punct)] if punct else []
    alts += [r"[ \t]*(?<![A-Za-z0-9])(?i:%s)(?![A-Za-z0-9])[ \t]*" % "|".join(words)] if words else []
    return "(?:%s)" % "|".join(alts)


# a section claim: its number, then every clause run, then every number joined by a list connector, each with
# its own clause run. A run is groups '(X)' or '[X]' (X a list of clause labels joined by a connector; a label
# may be dotted, E.4), joined directly or by a connector. What follows the claim decides: a letter, digit, '_' or
# '%' runs into it; '(' or '[' starts a run that cannot be read; and a clause group reached through a gap (blanks,
# connectors and any mark that is not a letter, digit, blank, bracket or sentence end) is either a title or fails:
# after a plain gap (blanks, one comma, the word 'clause') it fails as written apart when its labels are joined by
# connectors and each is short (at most three characters) or holds a digit; after any other gap it fails as a run
# that cannot be read when every word in it is such a label.
CONN = connector_pattern(LIST_CONNECTORS)
CLAUSE_TOK = r"[A-Za-z0-9]+(?:\.[A-Za-z0-9]+)*"
CLAUSE_GROUP = r"(?:\({t}(?:{c}{t})*\)|\[{t}(?:{c}{t})*\])".format(t=CLAUSE_TOK, c=CONN)
CLAUSE_RUN = re.compile(r"{g}(?:{c}?{g})*".format(g=CLAUSE_GROUP, c=CONN))
SECTION_CONT = re.compile(CONN + r"(?P<n>(?>[0-9]+(?:\.[0-9]+)+))(?![0-9A-Za-z_%])")
# a clause label written apart is short (A, 9, zz) or holds a digit (Z1Z9, 2026), dotted or not; '(Zzzz)' and
# '(fork-fix)' are titles
CLAUSE_APART_TOK = r"(?:[A-Za-z0-9]{1,3}|[A-Za-z0-9]*[0-9][A-Za-z0-9]*)(?:\.[A-Za-z0-9]+)*"
CLAUSE_APART = re.compile(r"[(\[][ \t]*{t}(?:{c}{t})*[ \t]*[)\]]".format(t=CLAUSE_APART_TOK, c=CONN))
# the pieces of a gap between a read claim and a clause group: a connector, blanks, the word 'clause', a stray
# bracket followed by another bracket ('(B) ( (Z)'), and any other mark; '.', '!' and '?' are a mark too, except a
# sentence end in prose (clause_gap); one word that is no connector is read by clause_gap itself
GAP_PIECE = re.compile(CONN + r"|[ \t]+|(?i:clauses?)(?![A-Za-z0-9])|[(\[](?=[ \t]*[(\[])|[^A-Za-z0-9\s(\[]")
GAP_WORD = re.compile(r"[a-z]+(?![A-Za-z0-9])")
SENTENCE_END = re.compile(r"[.!?](?=\s|$)")
PLAIN_GAP = re.compile(r"[ \t]*,?[ \t]*(?:(?i:clauses?)[ \t]*)?")
CARRIED_SECTION = re.compile(r"(?:(?<![A-Za-z0-9_$])(?i:(?:sub)?sections?|secs?\.?)|§§)[ \t]*$")
CARRIED_NUMBER = re.compile(r"[ \t>]*(?P<n>[0-9]+(?:\.[0-9]+)+)(?![0-9])")
ID_TRAILER = re.compile("".join(p for _, p in ID_TRAILERS))
LIST_ITEM = re.compile(r"[ \t]*[-+*][ \t]+[0-9]")
ID_CONTINUATION = re.compile(r"(?:[ \t]*[,/-][ \t]*|[ \t]+(?:and|or|to|through)[ \t]+)[0-9]+(?![0-9A-Za-z:/-]|\.[0-9])")


def read_section(text, end, sec, span=False):
    """Read the clause runs and list continuation of a section claim whose number ends at end.
    Returns ([(number, [clause, ...]), ...], stop, problem); problem is None, 'runs-into', 'unparsable' or
    'apart'. span: the text is a code span, where '.', '!' and '?' end no sentence."""
    claims, n = [], sec
    while True:
        clauses = []
        r = CLAUSE_RUN.match(text, end)
        if r is not None:
            for g in re.findall(r"[(\[]([^()\[\]]*)[)\]]", r.group(0)):
                clauses += [c for c in re.split(CONN, g) if c]
            end = r.end()
        claims.append((n, clauses))
        c = SECTION_CONT.match(text, end)
        if c is None:
            break
        n, end = c.group("n"), c.end()
    after = text[end:]
    # a letter, digit, '_' or '%' runs into the number; so does a glued mark that is no connector, then a digit
    # ('§11.4.66'11.4.999', '§1#2')
    if re.match(r"[A-Za-z0-9_%]", after) or (re.match(r"[^A-Za-z0-9\s(\[]+[0-9]", after)
                                             and not re.match(CONN + r"[0-9]", after)):
        return claims, end, "runs-into"
    if after[:1] in ("(", "["):
        return claims, end, "unparsable"
    return claims, end, clause_gap(after, span)


def clause_gap(after, span=False):
    """'apart', 'unparsable' or None for what follows a read claim: a clause group reached through a gap. The
    gap is read piece by piece (GAP_PIECE); it may hold at most one word in all, a connector word included
    ('§N and (Z)', '§N(B) versus (Z)'), and that word, when it is no connector, is lower case: a gap of two or
    more words, or a word with a capital ('§11.4.305 Terms, (C)(2)': a heading's name), ends the claim (L16),
    and so does a sentence end in prose ('.', '!' or '?' glued to what precedes it and followed by a blank)."""
    pos, words = 0, 0
    while True:
        if not span and (pos == 0 or not after[pos - 1].isspace()) and SENTENCE_END.match(after, pos):
            return None
        m = GAP_PIECE.match(after, pos)
        if m is not None and m.end() > pos:
            words += len([w for w in re.findall(r"[A-Za-z]+", m.group(0)) if w.lower() not in ("clause", "clauses")])
            pos = m.end()
            continue
        w = GAP_WORD.match(after, pos)
        if w is None:
            break
        words, pos = words + 1, w.end()
    if words > 1 or pos == 0 or after[pos:pos + 1] not in ("(", "["):
        return None
    if PLAIN_GAP.fullmatch(after[:pos]):
        return "apart" if CLAUSE_APART.match(after, pos) else None
    g = re.match(r"[(\[]([^()\[\]\n]*)[)\]]", after[pos:])
    parts = re.split("(%s)" % CLAUSE_TOK, g.group(1)) if g else []
    words, seps = parts[1::2], parts[2:-1:2]
    # every word a label and every gap between two of them a mark, not a bare blank ('(C ~ D)', not '(the x)')
    if words and all(re.fullmatch(CLAUSE_APART_TOK, w) for w in words) and all(x.strip() for x in seps):
        return "unparsable"
    return None


def id_trailer(text, end):
    """What follows an id's digits up to the next blank, when it is not one of ID_TRAILERS (closing punctuation
    removed from its end), else None."""
    run = re.match(r"\S*", text[end:]).group(0)
    if ID_TRAILER.fullmatch(run):
        return None
    return re.sub(r"[.,;:!?)\]}'\"*_~]+$", "", run)


def id_continuation(text, end):
    """A bare number joined to the id ending at end by a list connector ('and 2099', ', 2099', 'to 99')."""
    return ID_CONTINUATION.match(text, end)


def tracked_prefix(tok, fileset):
    """The longest tracked path that a code-span token begins with, followed by the token's end or by a
    character that cannot continue a name (so 'NOTICE#L5', 'NOTICE:5:1' and 'NOTICE.' cite NOTICE), else None."""
    for k in range(len(tok), 0, -1):
        if tok[:k] in fileset and (k == len(tok) or not re.match(r"[A-Za-z0-9_]", tok[k])):
            return tok[:k]
    return None


def scan_claims(text, shapes, carry=False, span=False):
    """The claim tokenizer's events on one unit: (kind, start, end, match, info). A section claim with its
    clause runs and list continuation is one event (info = (claims, problem, conditional, number start));
    matches inside it are skipped. carry: the previous line ended with a section word, so a dotted number that
    starts this unit is a section claim. span: the unit is a code span (read_section)."""
    events, stop = [], 0
    c = CARRIED_NUMBER.match(text) if carry else None
    if c is not None:
        claims, stop, problem = read_section(text, c.end("n"), c.group("n"), span)
        events.append(("section_word", c.start("n"), stop, None, (claims, problem, False, c.start("n"))))
    for m in shapes.finditer(text):
        if m.start() < stop:
            continue
        k = next(g[2:] for g, v in m.groupdict().items() if g.startswith("k_") and v is not None)
        if k in ("section", "section_word", "section_bare"):
            g = {"section": "sec", "section_word": "swn", "section_bare": "sbn"}[k]
            claims, stop, problem = read_section(text, m.end(g), m.group(g), span)
            events.append((k, m.start(), stop, m, (claims, problem, k == "section_bare",
                                                   m.start() if k == "section" else m.start(g))))
        else:
            events.append((k, m.start(), m.end(), m, None))
    return events


SUMS_RIGHT = "abc\n"


class Blind(Exception):
    pass


class Out:
    """The one output sink: every line, diff and exception message passes rr.redact()."""

    def __init__(self):
        self.repo = None

    def line(self, text, err=False):
        stream = sys.stderr if err else sys.stdout
        stream.write(rr.redact(text, self.repo).rstrip("\n") + "\n")
        stream.flush()


OUT = Out()


def excepthook(etype, value, tb):
    OUT.line("".join(traceback.format_exception(etype, value, tb)), err=True)
    OUT.line("VERDICT: BLIND (internal error: %s)" % etype.__name__)
    os._exit(2)


# ---- tracked tree -----------------------------------------------------------------------------------

def tracked_files(repo):
    out = subprocess.run(["git", "-C", repo, "ls-files", "-z"], capture_output=True)
    if out.returncode != 0:
        raise Blind("git ls-files failed in %s" % repo)
    return [p for p in out.stdout.decode("utf-8", "replace").split("\0") if p]


def read_bytes(repo, path):
    try:
        with open(os.path.join(repo, path), "rb") as fh:
            return fh.read()
    except OSError as exc:
        raise Blind("cannot read %s (%s)" % (os.path.join(repo, path), exc.strerror))


def glob_match(path, pattern):
    """Shell-like: '*' never crosses a '/'."""
    a, b = path.split("/"), pattern.split("/")
    return len(a) == len(b) and all(fnmatch.fnmatchcase(x, y) for x, y in zip(a, b))


class Tree:
    def __init__(self, repo):
        self.repo = repo
        self.files = tracked_files(repo)
        self.fileset = set(self.files)
        self.tops = {f.split("/", 1)[0] for f in self.files if "/" in f}
        self.segments = {seg for f in self.files for seg in f.split("/")}

    def is_dir(self, path):
        return any(f.startswith(path.rstrip("/") + "/") for f in self.files)

    def expand(self, token):
        """Return (list of (key, path, lo, hi), reason)."""
        m = TOKEN_SHAPE.match(token)
        if m is None:
            return [], "not a normalised path"
        path, lo, hi = m.group(1), m.group(2), m.group(3)
        segs = path.split("/")
        if any(s in ("", ".", "..") for s in segs):
            return [], "not a normalised path (empty, '.' or '..' segment)"
        if "*" in path:
            if lo:
                return [], "a glob cannot carry a line range"
            hits = sorted(f for f in self.files if glob_match(f, path))
            if not hits:
                return [], "glob matches no tracked file"
            return [(f, f, None, None) for f in hits], ""
        if path not in self.fileset:
            return [], "not a tracked file"
        if not os.path.isfile(os.path.join(self.repo, path)):
            return [], "tracked but missing from the work tree"
        if lo:
            a, b = int(lo), int(hi or lo)
            n = read_bytes(self.repo, path).count(b"\n")
            if a < 1:
                return [], "line range starts before line 1"
            if a > b:
                return [], "line range has its start after end (%d > %d)" % (a, b)
            if b > n:
                return [], "line %d is beyond the file's %d lines" % (b, n)
            return [(token, path, a, b)], ""
        return [(path, path, None, None)], ""

    def content_sha(self, path, lo, hi):
        data = read_bytes(self.repo, path)
        if lo is not None:
            data = b"".join(data.splitlines(True)[lo - 1:hi])
        return hashlib.sha256(data).hexdigest()


def repo_exists(owner, name, timeout):
    url = "https://github.com/%s/%s" % (owner, name)
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GIT_ASKPASS="/bin/false")
    try:
        r = subprocess.run(["git", "ls-remote", "--heads", url], capture_output=True, timeout=timeout, env=env)
    except subprocess.TimeoutExpired:
        return None
    return r.returncode == 0 and bool(r.stdout.strip())


# ---- anchor -----------------------------------------------------------------------------------------

def read_anchor(path):
    """Return (vocabularies dict phrase->set, field sentence)."""
    if not os.path.isfile(path):
        raise Blind("anchor file not found: %s" % path)
    lines = open(path, encoding="utf-8").read().split("\n")
    start = next((i for i, l in enumerate(lines) if l.startswith(ANCHOR_HEAD)), None)
    if start is None:
        raise Blind("section 11.4.305 is not in %s; this register lands after that anchor" % path)
    end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith("### ")), len(lines))
    para = next((l for l in lines[start:end] if l.startswith("**(F)")), None)
    if para is None:
        raise Blind("clause (F) of section 11.4.305 not found")
    vocab = {}
    for phrase, label in VOCAB_LABELS.items():
        i = para.find(label)
        if i < 0:
            raise Blind("clause (F) label not found: %r" % label)
        seg = para[i + len(label):]
        while re.search(r"\([^()]*\)", seg):
            seg = re.sub(r"\([^()]*\)", "", seg)
        seg = re.split(r"\.\s|\.$", seg, maxsplit=1)[0]
        run = VRUN.match(seg)
        if run is None:
            raise Blind("clause (F) vocabulary %r does not start with a `token` list" % label)
        members = VTOK.findall(run.group(0))
        rest = seg[run.end():]
        more = VMORE.match(rest)
        while more is not None:
            members += VTOK.findall(more.group(1))
            rest = rest[more.end():]
            more = VMORE.match(rest)
        if len(members) < 2 or len(set(members)) != len(members):
            raise Blind("clause (F) vocabulary %r parsed to %r" % (label, members))
        vocab[phrase] = set(members)
    lab = FIELDS_LABEL.search(para)
    if lab is None:
        raise Blind("clause (F) field list not found")
    sentence = re.split(r"\.\s|\.$", para[lab.end():], maxsplit=1)[0].strip()
    return vocab, sentence


# ---- document structure -----------------------------------------------------------------------------

def markers():
    return {rr.begin_marker(b): ("begin", b) for b in rr.BLOCKS} | {rr.end_marker(b): ("end", b) for b in rr.BLOCKS}


def split_blocks(lines, report):
    """Return ({block: content bytes}, {line index: block} for content lines, set of marker indices)."""
    mk = markers()
    content, inside, marker_lines, open_block = {}, {}, set(), None
    start = None
    for i, l in enumerate(lines):
        if l.startswith("<!--"):
            if l not in mk:
                report(False, "line %d is a comment or marker outside the closed marker set" % (i + 1))
                continue
            marker_lines.add(i)
            kind, name = mk[l]
            if kind == "begin":
                if open_block is not None:
                    report(False, "line %d: BEGIN %s inside block %s" % (i + 1, name, open_block))
                if name in content:
                    report(False, "block %s appears more than once" % name)
                open_block, start = name, i
            else:
                if open_block != name:
                    report(False, "line %d: END %s without its BEGIN" % (i + 1, name))
                    continue
                body = lines[start + 1:i]
                content.setdefault(name, ("".join(x + "\n" for x in body)).encode("utf-8"))
                content.setdefault("@" + name, start + 2)
                for j in range(start + 1, i):
                    inside[j] = name
                open_block = None
        elif open_block is not None:
            pass
    if open_block is not None:
        report(False, "block %s has no END marker" % open_block)
    for b in rr.BLOCKS:
        if b not in content:
            report(False, "block %s is missing" % b)
    return content, inside, marker_lines


def compare_blocks(content, rendered, report):
    for b in rr.BLOCKS:
        if b not in content:
            continue
        got, want = content[b], rendered[b]
        if got == want:
            report(True, "block %s equals its rendering (%d bytes)" % (b, len(want)))
            continue
        g, w = got.decode("utf-8", "replace").split("\n"), want.decode("utf-8").split("\n")
        first = next((k for k in range(max(len(g), len(w))) if k >= len(g) or k >= len(w) or g[k] != w[k]), 0)
        report(False, "block %s differs from its rendering, first at register line %d" % (b, content["@" + b] + first))
        diff = list(difflib.unified_diff(w, g, "rendered", "register", lineterm="", n=1))[:20]
        for d in diff:
            OUT.line("        | " + d)


def check_charset(text, report):
    for n, line in enumerate(text.split("\n"), start=1):
        for c in line:
            if not rr.char_ok(c):
                report(False, "line %d holds U+%04X, outside LF, printable ASCII and U+00A7" % (n, ord(c)))


def check_metadata(lines, report):
    """Return the set of line indices of the metadata table."""
    meta = set()
    if not lines or not lines[0].startswith("# "):
        report(False, "line 1 is not the H1 title")
        return meta
    if len(lines) < 4 or lines[1] != "" or lines[2] != "| Field | Value |" or lines[3] != "| --- | --- |":
        report(False, "the metadata table '| Field | Value |' / '| --- | --- |' is not directly under the H1")
        return meta
    meta.update({2, 3})
    keys, i = [], 4
    while i < len(lines) and lines[i] != "":
        m = META_ROW.match(lines[i])
        meta.add(i)
        if m is None:
            report(False, "metadata line %d is not '| <key> | <value> |'" % (i + 1))
        else:
            keys.append(m.group(1))
        i += 1
    ok = keys == METADATA_KEYS
    report(ok, "metadata keys are the closed ordered list, each once" if ok else
           "metadata keys %r differ from the closed ordered list %r" % (keys, METADATA_KEYS))
    return meta


def code_spans(line):
    """Return (list of (start, end, content)) or raise ValueError for an unmatched backtick run."""
    spans, i = [], 0
    while i < len(line):
        if line[i] != "`":
            i += 1
            continue
        j = i
        while j < len(line) and line[j] == "`":
            j += 1
        run = j - i
        k = j
        close = None
        while k < len(line):
            if line[k] == "`":
                e = k
                while e < len(line) and line[e] == "`":
                    e += 1
                if e - k == run:
                    close = (k, e)
                    break
                k = e
            else:
                k += 1
        if close is None:
            raise ValueError("unmatched backtick run at column %d" % (i + 1))
        body = line[j:close[0]]
        if len(body) >= 2 and body[0] == " " and body[-1] == " " and body.strip():
            body = body[1:-1]
        spans.append((i, close[1], body))
        i = close[1]
    return spans


def heading_slugs(lines):
    slugs, counts = set(), {}
    for l in lines:
        m = HEADING.match(l)
        if not m:
            continue
        base = re.sub(r"[^\w\- ]", "", m.group(1).strip().lower()).replace(" ", "-")
        n = counts.get(base, 0)
        counts[base] = n + 1
        slugs.add(base if n == 0 else "%s-%d" % (base, n))
    return slugs


def blank(s, a, b):
    return s[:a] + " " * (b - a) + s[b:]


# ---- external names ---------------------------------------------------------------------------------

def external_names(repo, tree, known_repos, report):
    """Read external_names.tsv; return ({name: kind}, github repos, {name: upstream}) of the valid entries."""
    try:
        rows = rr.read_tsv(repo, rr.EXTERNAL_NAMES, rr.COLUMNS[rr.EXTERNAL_NAMES])
    except rr.Refusal as exc:
        report(False, "external names: %s" % exc)
        return {}, set(), {}
    names, github, upstreams = {}, set(), {}
    for r in rows:  # github-repo names first, so an upstream-path may name one declared below it
        if r["kind"] == "github-repo":
            try:
                github.add(rr.parse_github_repo(r["name"], "bare"))
            except rr.Refusal:
                pass
    for r in rows:
        name, kind, up = r["name"], r["kind"], r["upstream"]
        why = None
        if name in names:
            why = "listed twice"
        elif kind not in KINDS:
            why = "kind %r is not one of %s" % (kind, ", ".join(KINDS))
        elif kind not in ("upstream-path", "code-term") and up != EMPTY:
            why = "only an upstream-path or a code-term names an upstream"
        elif kind == "github-repo":
            try:
                rr.parse_github_repo(name, "bare")
            except rr.Refusal as exc:
                why = str(exc)
        elif kind == "npm-package":
            if NPM_NAME.match(name) is None or len(name) > 214:
                why = "not an npm package name"
        elif kind in ("upstream-path", "code-term"):
            if kind == "upstream-path" and (UPSTREAM_PATH.match(name) is None or
                                            any(s in (".", "..") for s in name.split("/"))):
                why = "not a normalised relative path"
            elif kind == "code-term" and CODE_TERM.match(name) is None:
                why = ("not a code term (an identifier path such as process.env or os.Exit(), or "
                       "IDENT:${IDENT(IDENT.IDENT)}; no '/', ':', '#', '-' or space)")
            elif kind == "code-term" and (name in tree.segments or name in tree.fileset):
                why = "names a file or directory of this repository (cite it as a path instead)"
            else:
                try:
                    if rr.parse_github_repo(up, "bare") not in known_repos | github:
                        why = "its upstream %s is not a known repository" % up
                except rr.Refusal as exc:
                    why = "upstream: %s" % exc
        elif kind == "url":
            m = URL_NAME.match(name)
            if m is None:
                why = "not an https URL with a host"
            elif m.group(1) == "github.com" or m.group(1).endswith(".github.com"):
                why = "a GitHub URL is declared as github-repo"
        if why is not None:
            report(False, "external name %s (%s): %s" % (name, kind, why))
            continue
        names[name] = kind
        upstreams[name] = up
    return names, github, upstreams


# ---- the register document --------------------------------------------------------------------------

def check_document(args, tree, data, conn, report, cited, post):
    """Check the register; fill post with the claims judged after every citation is known (external names
    and their upstreams, '#N' and section numbers)."""
    rel = rr.REGISTER
    text = read_bytes(args.repo, rel).decode("utf-8", "replace")
    check_charset(text, report)
    lines = text.split("\n")
    meta = check_metadata(lines, report)
    content, inside, marker_lines = split_blocks(lines, report)
    compare_blocks(content, rr.render(data), report)

    tps = {r["id"] for r in data["candidates"]}
    olds = {r["old"] for r in data["id_mapping"]}
    known = set()
    for r in data["candidates"]:
        for u in r["upstreams"].split(";"):
            known.add(rr.parse_github_repo(u.strip(), "bare"))
    names, github, upstreams = external_names(args.repo, tree, known, report)
    known_l = {(o.lower(), n.lower()) for o, n in known | github}
    used = set()
    slugs = heading_slugs(lines)
    inputs = {rr.REGISTER, MANIFEST, rr.CANDIDATES, rr.EXTERNAL_NAMES, rr.ID_MAPPING, rr.TP05_PATCHES, rr.SOURCES,
              rr.FORK_TSV, rr.RENDERER, CHECKER, rr.DATABASE, TP_MENTIONS, ANCHOR_DEFAULT,
              os.path.relpath(args.db, args.repo), os.path.relpath(args.anchor, args.repo)}
    items_cache = {}
    prefixes = {"TP"} | {r[0].split("-", 1)[0] for r in conn.execute("select atm_id from items") if r[0]} | \
        {o.split("-", 1)[0] for o in olds}
    shapes = shape_regex(prefixes)
    upper = "|".join(re.escape(x) for x in sorted(prefixes, key=lambda x: (-len(x), x)))
    carried_id = re.compile(r"(?<![A-Za-z0-9_$])(?:%s)[^A-Za-z0-9]*$" % upper)
    post.update(names=names, upstreams=upstreams, hashes=[], sections=[])
    carry_sec = carry_id = False  # the previous line ended with a section word or an upper-case id prefix

    def item_exists(i):
        if i not in items_cache:
            items_cache[i] = conn.execute("select 1 from items where atm_id=?", (i,)).fetchone() is not None
        return items_cache[i]

    def id_exists(i):
        return i in tps if i.startswith("TP-") else (item_exists(i) or i in olds)

    def repo_path(c, path, lo, where):
        """Judge a citation whose name (any :N, :N-M or #... removed) is a path of this repository."""
        if "#" in c:
            report(False, "%s %s names this repository's %s with a '#' part, which is not a citation "
                   "(write path:N or path:N-M)" % (where, c, path))
            return None
        if path.endswith("/"):
            ok = lo is None and all(s not in ("", ".", "..") for s in path[:-1].split("/")) and tree.is_dir(path)
            report(ok, "%s directory %s %s" % (where, c, "is tracked" if ok else
                                               "is not a tracked directory (or carries a range)"))
            return None
        if path in inputs:
            ok = lo is None and path in tree.fileset
            report(ok, "%s input %s %s" % (where, c, "is tracked" if ok else "is not tracked or carries a range"))
            return ("file", path) if ok else None
        units, why = tree.expand(c)
        report(bool(units), "%s citation %s%s" % (where, c, "" if units else " UNRESOLVED: " + why))
        for key, p, a, b in units:
            cited.setdefault(key, (p, a, b))
        return ("file", units[0][1]) if len(units) == 1 else None

    def cite(c, where):
        """Judge one code-span citation. Returns ("file", path), ("upstream-path", name) or None: what a
        detached ':N' after it on the same line refers to. Precedence: a name that is a path of this
        repository (after removing any :N, :N-M or #... part) is always judged as that path."""
        base = re.sub(r"(?::[0-9]+(?:-[0-9]+)?|#.*)$", "", c)
        m = CITATION.match(c)
        if base.split("/", 1)[0] in tree.tops or base in tree.fileset or base.rstrip("/") in tree.fileset:
            return repo_path(c, m.group(1) if m else base, m.group(2) if m else None, where)
        if names.get(c) == "code-term":
            used.add(c)
            report(True, "%s %s is a declared code-term" % (where, c))
            return None
        if "://" in c:
            ok = names.get(c) == "url"
            if ok:
                used.add(c)
            report(ok, "%s URL %s %s" % (where, c, "is a declared url" if ok else "is not a declared url"))
            return None
        if m is None:
            report(False, "%s citation %r is not a path, github.com/OWNER/REPO or a declared name" % (where, c))
            return None
        path, lo = m.group(1), m.group(2)
        if path.startswith("github.com/"):
            segs = path.split("/")
            rest = "/".join(segs[3:])
            if rest:  # github.com/OWNER/REPO/<declared upstream-path>[:N-M], the qualified form
                ok = names.get(rest) == "upstream-path" and \
                    upstreams.get(rest, "").lower() == "/".join(segs[:3]).lower()
                if ok:
                    used.add(rest)
                report(ok, "%s %s %s" % (where, c, "is a declared upstream-path of its repository" if ok else
                                         "is not github.com/OWNER/REPO/<an upstream-path declared for OWNER/REPO>"))
                return ("upstream-path", rest) if ok else None
            try:
                o, n = rr.parse_github_repo(path, "bare")
                ok = lo is None and (o.lower(), n.lower()) in known_l
            except rr.Refusal:
                ok = False
            if ok and path in names:
                used.add(path)
            report(ok, "%s %s %s" % (where, c, "is a known repository" if ok else
                                     "is not a known github.com/OWNER/REPO"))
            return None
        if path in names and names[path] in ("upstream-path", "npm-package") and \
                (lo is None or names[path] == "upstream-path"):
            used.add(path)
            report(True, "%s %s is a declared %s" % (where, c, names[path]))
            return ("upstream-path", path) if names[path] == "upstream-path" else None
        report(False, "%s %s is not a tracked path, a known repository or a declared external name" % (where, c))
        return None

    for i, line in enumerate(lines):
        cs, ci = carry_sec, carry_id
        carry_sec = carry_id = False
        if i in marker_lines:
            continue
        where = "line %d:" % (i + 1)
        for ch in "<\\":
            if ch in line:
                report(False, "%s holds %r outside a marker line" % (where, ch))
        if i not in inside and i not in meta and TABLE_LINE.match(line):
            report(False, "%s is a table line outside the metadata header and the generated blocks" % where)
        try:
            spans = code_spans(line)
        except ValueError as exc:
            report(False, "%s %s" % (where, exc))
            continue
        masked = line
        for a, b, _ in spans:
            masked = blank(masked, a, b)
        scan = line
        for m in LINK.finditer(masked):
            target = m.group(2)
            masked = blank(masked, m.start(2) - 2, m.end(2) + 1)
            scan = blank(scan, m.start(2), m.end(2))
            if target.startswith("#"):
                report(target[1:] in slugs, "%s link %s %s" % (where, target, "names a heading" if target[1:] in
                                                               slugs else "names no heading"))
            elif target.startswith("https://"):
                ok = names.get(target) == "url"
                if not ok:
                    try:
                        o, n = rr.parse_github_repo(target[len("https://"):], "bare")
                        ok = (o.lower(), n.lower()) in known_l
                        if ok and target[len("https://"):] in names:
                            used.add(target[len("https://"):])
                    except rr.Refusal:
                        ok = False
                elif ok:
                    used.add(target)
                report(ok, "%s link %s %s" % (where, target, "is declared" if ok else "is not a declared URL"))
            else:
                t = posixpath.normpath(posixpath.join(posixpath.dirname(rel), target.split("#", 1)[0]))
                ok = bool(target) and t in tree.fileset
                report(ok, "%s link %s %s" % (where, target, ("resolves to " + t) if ok else
                                              "does not resolve to a tracked file"))
        if BAD_LINK.search(masked):
            report(False, "%s holds an image, a reference link or a link that is not [text](target)" % where)
        if i not in inside and i not in meta and "|" in masked:
            report(False, "%s holds '|' outside a code span" % where)
        if i in meta and i >= 4:
            mm = META_ROW.match(line)
            if mm and "|" in mm.group(2):
                report(False, "%s metadata value holds '|'" % where)
        # prose (default-deny), on every line outside code spans and link targets, generated block lines
        # included: '&' (a character reference renders as any character) and '@' (an email autolink) are
        # refused, and every word must match PROSE_WORD
        for ch in "&@":
            if ch in masked:
                report(False, "%s holds %r outside a code span" % (where, ch))
        # the claim tokenizer's events, after fold(), on the prose of the line and on each code span; a section
        # claim that reads cleanly is a claim, not a word, so it is blanked before the word grammar
        prose_text = fold(masked)
        units = [(0, prose_text, "prose", scan_claims(prose_text, shapes, cs))] + \
            [(a + 1, fold(c), "span", scan_claims(fold(c), shapes, span=True)) for a, b, c in spans]
        words = masked
        for k, st, en, m, info in units[0][3]:
            if info is not None and info[1] is None and not info[2]:
                words = blank(words, info[3], en)
        carry_sec = CARRIED_SECTION.search(prose_text) is not None
        carry_id = carried_id.search(prose_text) is not None
        if ci and LIST_ITEM.match(prose_text):
            ci = False  # a list item ('- 3 more') is not an id continued from the previous line
        if ci and re.match(r"[^A-Za-z0-9\n]*[0-9]", prose_text):
            report(False, "%s a number starting this line after an id prefix ending the previous line looks like "
                   "an item or TP id (write PREFIX-<digits> on one line)" % where)
        for w in re.split(r"[\s|]+", words):
            w = re.sub(r"[()\[\]\"*]", "", w).lstrip("'_").rstrip(".,;:!?'_")
            if not w or "&" in w or "@" in w:
                continue
            if PROSE_WORD.fullmatch(w) is None:
                report(False, "%s word %r is outside the prose word grammar (a path, URL, file name or "
                       "other non-word belongs in a code span, where it must resolve)" % (where, w))
                continue
            if ("." in w or "/" in w) and (w in tree.segments or w in tree.fileset):
                report(False, "%s word %r names a file or directory of this repository (cite it in a code "
                       "span)" % (where, w))
        refs = []  # (column, what the citation names) for the detached ':N' rule
        for a, b, c in spans:
            for tm in re.finditer(r"\S+", c):  # a span with spaces is a list of tokens; each is judged alone
                tok = tm.group(0)
                tok = tok.strip("`*_~").rstrip(".,;:!?").strip("`*_~") if len(c.split()) > 1 else tok
                fm = shapes.fullmatch(fold(tok))
                if fm is not None and fm.group("k_range") is not None:
                    continue  # an id range is a claim the tokenizer below judges, not a path citation
                if tok in PROSE_CLOSED_WORDS:
                    continue  # a closed word (.NET, Node.js, TCP/IP) names no file, in a span as in prose
                bare = tracked_prefix(tok, tree.fileset)
                if "://" in tok or PATH_SHAPED.search(tok) or bare in tree.fileset:
                    refs.append((a + 1 + tm.start(), cite(tok, where) or ("other", tok)))
            for m in TP_SPAN.finditer(c):
                canon = TP_CANON.match(c, m.start())
                ok = canon is not None and canon.group(0) in tps
                report(ok, "%s TP token %r in a code span %s" % (where, c[m.start():m.end() + 2], "is a register row"
                                                                 if ok else "is not exactly TP-<digits> naming a row"))
        # the claim tokenizer: the same shapes, after fold(), on the prose of the line and on each code span
        for base, text, unit, events in units:
            for k, st, en, m, info in events:
                pos, w = base + st, text[st:en]
                if k in ("section", "section_word", "section_bare"):
                    claims, problem, cond, nst = info
                    msg = None
                    if problem == "runs-into":
                        msg = "%s section number %r runs into %r (write §N or §N(X))" % (where, w, text[en:en + 1])
                    elif problem == "unparsable":
                        msg = ("%s %r is followed by a clause list that cannot be read (write §N(X), §N(X)(Y) or "
                               "§N(X, Y))" % (where, w + text[en:en + 6]))
                    elif problem == "apart":
                        msg = "%s %r has a clause written apart from its section number (write §N(X))" % (
                            where, w + re.match(r"[^)\]]*[)\]]?", text[en:]).group(0))
                    for j, (n, clauses) in enumerate(claims):
                        post["sections"].append((where, n, clauses, cond, msg if j == len(claims) - 1 else None))
                    if msg is not None and not cond:
                        report(False, msg)
                elif k == "clause_word":
                    report(False, "%s %r: a clause must be written attached to its section number (write §N(X))"
                           % (where, text[st:st + 12]))
                elif k == "section_sign_bare":
                    report(False, "%s a section sign must be followed directly by a section number" % where)
                elif k == "hash":
                    post["hashes"].append((where, "#" + m.group("hn")))
                elif k == "ipv4":
                    report(False, "%s %r is an IPv4 address (an address is not a citation)" % (where, w))
                elif k == "range":
                    if m.group("rq") is None:
                        report(False, "%s range %r has a bare second half (write PREFIX-a..PREFIX-b)" % (where, w))
                        continue
                    p1, a1, p2, b1 = m.group("rp", "ra", "rq", "rb")
                    lo, hi = int(a1), int(b1)
                    ids = ["%s-%0*d" % (p1, len(a1), n) for n in range(lo, hi + 1)] if hi - lo <= RANGE_MAX else []
                    missing = [x for x in ids if not id_exists(x)]
                    ok = p1 == p2 and lo < hi and len(b1) >= len(a1) and ids and not missing
                    report(ok, "%s range %s %s" % (where, w, "names existing ids only" if ok else
                                                   "is not two ids of one prefix, ascending, at most %d apart, every "
                                                   "id existing (missing: %s)" % (RANGE_MAX, " ".join(missing[:5]) or
                                                                                  "-")))
                elif k == "line":
                    before = [r for end, r in refs if end <= pos]
                    ref = before[-1] if before else None
                    if ref is None or ref[0] == "other":
                        report(False, "%s detached %s does not follow a file citation on the same line"
                               % (where, m.group("line")))
                    elif ref[0] == "file":
                        a, b = int(m.group("la")), int(m.group("lb") or m.group("la"))
                        n = read_bytes(args.repo, ref[1]).count(b"\n")
                        ok = 1 <= a <= b <= n
                        report(ok, "%s detached %s on %s %s" % (where, m.group("line"), ref[1], "is within its %d "
                                                                "lines" % n if ok else
                                                                "is not a range 1 <= a <= b <= %d" % n))
                    else:  # an upstream file: its lines are not in this repository (a stated limit)
                        report(True, "%s detached %s refers to upstream %s (line not checked)"
                               % (where, m.group("line"), ref[1]))
                elif k == "idlike":
                    p, sep = m.group("ip", "isep")
                    suf = id_trailer(text, en)
                    if p != p.upper():
                        if re.fullmatch(LOWER_LOOKALIKE_SEP[unit], sep):
                            report(False, "%s %r looks like an item or TP id but is lower-case (ids are written in "
                                   "upper case as PREFIX-<digits>)" % (where, w))
                    elif sep != "-" or suf is not None:
                        report(False, "%s %r looks like an item or TP id but is not one (write PREFIX-<digits>)"
                               % (where, w + (suf or "")))
                    elif id_continuation(text, en) is not None:
                        report(False, "%s %r: a bare number continues the id %s (write each id in full, "
                               "PREFIX-<digits>)" % (where, w + id_continuation(text, en).group(0), w))
        prose_scan = scan
        for a, b, _ in spans:
            prose_scan = blank(prose_scan, a, b)
        for m in TP_TRIGGER.finditer(prose_scan):
            canon = TP_CANON.match(prose_scan, m.start())
            ok = canon is not None and canon.group(0) in tps
            report(ok, "%s TP token %r %s" % (where, prose_scan[m.start():m.end() + 2],
                                               "is a register row" if ok else
                                               "is not exactly TP-<digits> naming a row of candidates.tsv"))
        for m in ITEM_TOKEN.finditer(scan):
            tok = m.group(0)
            if tok.startswith("TP-"):
                continue
            ok = item_exists(tok) or tok in olds
            if not ok:
                report(False, "%s item id %s is not in the database or id_mapping.tsv" % (where, tok))
    for n in sorted(names):
        shadow = n.split("/", 1)[0] in tree.tops or n in tree.fileset
        report(n in used, "external name %s is %s" % (n, "used" if n in used else "not used in the register" + (
            " (it is also a path of this repository: cite it as github.com/OWNER/REPO/%s)" % n if shadow else "")))
    return known | github


def check_quoted(args, tree, cited, post, anchor_text, report, anchor_ok=True):
    """The claims that need every cited file: each declared npm-package, upstream-path, url and code-term is
    quoted in a cited file; each '#N' is quoted in a cited file; each section number names a heading of the
    anchor file (skipped when the anchor file cannot be read: the verdict is then BLIND)."""
    texts = {}
    for p in sorted({p for p, _, _ in cited.values()}):
        texts[p] = read_bytes(args.repo, p).decode("utf-8", "replace")
    def quoted(needle):
        pat = re.compile(QUOTE_EDGE[0] + re.escape(needle) + QUOTE_EDGE[1])
        return next((p for p, t in sorted(texts.items()) if pat.search(t)), None)
    for n, kind in sorted(post["names"].items()):
        if kind == "github-repo":
            continue  # probed online
        hit = quoted(n)
        report(hit is not None, "external name %s (%s) is %s" % (n, kind, ("quoted in " + hit) if hit else
                                                                "not quoted in any file the register cites"))
    for where, w in post["hashes"]:
        pat = re.compile(r"(?<![A-Za-z0-9&])" + re.escape(w) + r"(?![0-9])")
        hit = next((p for p, t in sorted(texts.items()) if pat.search(t)), None)
        report(hit is not None, "%s %s is %s" % (where, w, ("quoted in " + hit) if hit else
                                                 "not quoted in any file the register cites"))
    if anchor_text is None:
        return
    at = [(m.start(), m.group(1)) for m in SECTION_HEAD.finditer(anchor_text)]
    heads = {n for _, n in at}
    bodies = {}
    for j, (s, n) in enumerate(at):
        bodies.setdefault(n, anchor_text[s:at[j + 1][0] if j + 1 < len(at) else len(anchor_text)])
    families = {(h.rsplit(".", 1)[0], h.count(".")) for h in heads if "." in h}
    for where, n, clauses, cond, problem in post["sections"]:
        if cond:  # a bare dotted number is a section claim when it has the shape of a heading family
            if n.count(".") < 2 or (n.rsplit(".", 1)[0], n.count(".")) not in families:
                continue
            if problem is not None:
                report(False, problem)
        if n == SECTION_SELF:
            if not anchor_ok:
                continue  # its clause (F) did not parse: the anchor control is UNAVAILABLE, the verdict BLIND
        else:
            report(n in heads, "%s section %s %s" % (where, n, "names a heading of the anchor file" if n in heads
                                                     else "names no heading of the anchor file"))
        if n not in heads:
            continue
        for p in clauses:
            ok = "(%s)" % p in bodies[n]
            report(ok, "%s section %s clause (%s) %s" % (where, n, p, "occurs in that section of the anchor file"
                                                         if ok else "does not occur in that section of the anchor file"))


# ---- bindings ---------------------------------------------------------------------------------------

def check_bindings(args, tree, data, conn, report):
    """Default deny: a TP token (TP_TRIGGER: T, P and a digit or look-alike, any case, any separators) may
    appear in an item description only (1) in the item of that TP row, which also holds its rendered binding
    line exactly once, or (2) in an item listed in docs/third_party/tp_mentions.tsv, which names existing
    rows in the canonical form and holds no binding line. Every other item naming a row FAILs, whatever the
    word order or the line it is on."""
    rows_by_tp = {r["id"]: r["item"] for r in data["candidates"]}
    bound = {r["item"]: r["id"] for r in data["candidates"]}
    try:
        listed_rows = rr.read_tsv(args.repo, TP_MENTIONS, TP_MENTIONS_COLUMNS)
    except rr.Unreadable as exc:
        raise Blind("%s" % exc)
    except rr.Refusal as exc:
        report(False, "tp mentions: %s" % exc)
        listed_rows = []
    report(TP_MENTIONS in tree.fileset, "%s is tracked" % TP_MENTIONS)
    listed = {}
    for r in listed_rows:
        i = r["item"]
        why = None
        if i in listed:
            why = "listed twice"
        elif conn.execute("select 1 from items where atm_id=?", (i,)).fetchone() is None:
            why = "is not an item of the database"
        elif i in bound:
            why = "is a register row's item (its mentions are judged by its binding)"
        report(why is None, "tp mentions: item %s %s" % (i, "is listed with a reason" if why is None else why))
        listed[i] = r["reason"]
    binding_lines = {rr.binding_line(t, rr.REGISTER) for t in rows_by_tp}
    seen = set()
    for atm_id, desc in conn.execute("select atm_id, description from items order by atm_id"):
        lines = fold(desc or "").split("\n")
        hits = [(n, l[m.start():m.end() + 2], TP_CANON.match(l, m.start()))
                for n, l in enumerate(lines) for m in TP_TRIGGER.finditer(l)]
        if atm_id in bound:
            seen.add(atm_id)
            own = bound[atm_id]
            want = rr.binding_line(own, rr.REGISTER)
            got = sum(1 for l in lines if l.strip() == want)
            report(got == 1, "item %s description holds its binding line exactly once%s" % (
                atm_id, "" if got == 1 else " (found it %d times)" % got))
            for n, tok, canon in hits:
                ok = canon is not None and canon.group(0) == own
                report(ok, "item %s description line %d: %r %s" % (
                    atm_id, n + 1, tok, "names its own row" if ok else
                    "names a row of this register other than its own (%s), or is not exactly TP-<digits>" % own))
        elif atm_id in listed:
            for n, tok, canon in hits:
                ok = canon is not None and canon.group(0) in rows_by_tp
                report(ok, "item %s (tp_mentions.tsv) line %d: %r %s" % (
                    atm_id, n + 1, tok, "names an existing row" if ok else "is not exactly TP-<digits> naming a row"))
            for n, l in enumerate(lines):
                if l.strip() in binding_lines:
                    report(False, "item %s (tp_mentions.tsv) line %d holds a binding line" % (atm_id, n + 1))
        elif hits:
            report(False, "item %s names a row of this register (%s) but is neither that row's item nor listed "
                   "in %s" % (atm_id, ", ".join(repr(t) for _, t, _ in hits[:3]), TP_MENTIONS))
    for item in sorted(set(bound) - seen):
        report(False, "item %s of a register row is not in the database" % item)


# ---- SHA256SUMS -------------------------------------------------------------------------------------

def sums_tool(timeout):
    exe = shutil.which("sha256sum")
    if exe is None:
        raise Blind("sha256sum is not on PATH")
    try:
        v = subprocess.run([exe, "--version"], capture_output=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        raise Blind("sha256sum --version timed out")
    first = (v.stdout.decode("utf-8", "replace").splitlines() or ["?"])[0]
    return exe, "%s (%s)" % (first, os.path.realpath(exe))


def run_sums(exe, directory, timeout):
    try:
        r = subprocess.run([exe, "--check", "--strict", "--quiet", SUMS], cwd=directory, capture_output=True,
                           timeout=timeout)
    except subprocess.TimeoutExpired:
        raise Blind("sha256sum timed out in %s" % directory)
    return r.returncode, (r.stdout + r.stderr).decode("utf-8", "replace")


def sums_control(exe, timeout):
    d = tempfile.mkdtemp(prefix="tp_sums_control_")
    try:
        with open(os.path.join(d, "f.txt"), "w") as fh:
            fh.write(SUMS_RIGHT)
        right = hashlib.sha256(SUMS_RIGHT.encode()).hexdigest()
        with open(os.path.join(d, SUMS), "w") as fh:
            fh.write("%s  f.txt\n" % right)
        a, _ = run_sums(exe, d, timeout)
        with open(os.path.join(d, SUMS), "w") as fh:
            fh.write("%s  f.txt\n" % ("0" * 64))
        b, _ = run_sums(exe, d, timeout)
        return a == 0, b != 0
    finally:
        shutil.rmtree(d, ignore_errors=True)


def check_sums(args, tree, cited, exe, report):
    files = sorted({p for p, _, _ in cited.values()})
    above = {}
    for path in files:
        d = posixpath.dirname(path)
        if posixpath.basename(path) == SUMS:
            d = posixpath.dirname(d) if d else None
        while d is not None:
            s = posixpath.join(d, SUMS) if d else SUMS
            if s in tree.fileset:
                above.setdefault(path, []).append(s)
            if not d:
                break
            d = posixpath.dirname(d)
    listed = {}
    for s in sorted({s for v in above.values() for s in v}):
        sdir = os.path.join(args.repo, posixpath.dirname(s))
        real_dir = os.path.realpath(sdir)
        rc, out = run_sums(exe, sdir, args.timeout)
        report(rc == 0, "%s verified by sha256sum --check --strict (exit %d)%s" % (
            s, rc, "" if rc == 0 else ": " + " ".join(out.split())[:200]))
        names = set()
        for n, raw in enumerate(read_bytes(args.repo, s).decode("utf-8", "replace").split("\n"), start=1):
            if raw == "":
                continue
            m = SUMS_LINE.match(raw)
            if m is None:
                report(False, "%s line %d is not '<sha256> <space or *><name>' (BSD tag and escaped names "
                       "are refused)" % (s, n))
                continue
            name = m.group(3)
            if name.startswith("\\") or os.path.isabs(name):
                report(False, "%s line %d names %r: escaped or absolute names are refused" % (s, n, name))
                continue
            real = os.path.realpath(os.path.join(sdir, name))
            if not real.startswith(real_dir + os.sep):
                report(False, "%s line %d names %r, which resolves outside its directory" % (s, n, name))
                continue
            names.add(real)
        listed[s] = names
    for path, sums in sorted(above.items()):
        real = os.path.realpath(os.path.join(args.repo, path))
        ok = any(real in listed.get(s, ()) for s in sums)
        report(ok, "%s is listed by %s" % (path, ", ".join(sums)) if ok else
               "%s is not listed by %s (a SHA256SUMS above it)" % (path, ", ".join(sums)))


def check_manifest(args, tree, cited, report):
    path = os.path.join(args.repo, MANIFEST)
    if not os.path.isfile(path):
        report(False, "citation manifest not found: %s" % MANIFEST)
        return
    report(MANIFEST in tree.fileset, "citation manifest %s is tracked" % MANIFEST)
    entries = {}
    for n, line in enumerate(read_bytes(args.repo, MANIFEST).decode("utf-8", "replace").splitlines(), start=1):
        parts = line.split("  ", 1)
        if len(parts) != 2 or not re.match(r"^[0-9a-f]{64}$", parts[0]):
            report(False, "citation manifest line %d is not '<sha256>  <token>'" % n)
            continue
        if parts[1] in entries:
            report(False, "citation manifest: %s is listed more than once" % parts[1])
        entries[parts[1]] = parts[0]
    for key, (p, lo, hi) in sorted(cited.items()):
        if key not in entries:
            report(False, "%s has no citation manifest entry" % key)
            continue
        got = tree.content_sha(p, lo, hi)
        report(got == entries[key], "%s sha256 %s the citation manifest" % (
            key, "matches" if got == entries[key] else "differs from"))
    for key in sorted(set(entries) - set(cited)):
        report(False, "citation manifest entry %s is not cited by the register" % key)


# ---- fork TSV ---------------------------------------------------------------------------------------

def check_tsv(args, tree, conn, vocab, sentence, report, data, cited, gh):
    raw = read_bytes(args.repo, rr.FORK_TSV).decode("utf-8", "replace").split("\n")
    register_items = {r["item"] for r in data["candidates"]}
    row_upstream = {r["item"]: "https://github.com/%s/%s" % rr.parse_github_repo(r["upstreams"].split(";")[0].strip())
                    for r in data["candidates"]}
    fieldmap = {}
    for l in raw:
        m = FIELD_LINE.match(l)
        if m:
            report(m.group(1) not in fieldmap, "TSV field line for %s is unique" % m.group(1))
            fieldmap[m.group(1)] = m.group(2)
    body = [l for l in raw if l and not l.startswith("#")]
    if not body:
        raise Blind("TSV has no header line")
    header = body[0].split("\t")
    report(len(set(header)) == len(header), "TSV header columns are unique")
    for col in header:
        report(col in fieldmap, "TSV column %s has a field line" % col)
    for col in fieldmap:
        report(col in header, "TSV field line %s names a header column" % col)
    enum_cols = {}
    if vocab is not None:
        rest = sentence
        for col, phrase in sorted(fieldmap.items(), key=lambda kv: -len(kv[1])):
            found = phrase in rest
            report(found, "TSV column %s maps to clause (F) phrase %r" % (col, phrase))
            if found:
                rest = rest.replace(phrase, " ", 1)
        left = [w for w in re.findall(r"[A-Za-z0-9`]+", rest) if w not in ("and", "with")]
        report(not left, "every clause (F) row field is mapped (unmapped words: %s)" % (" ".join(left) or "none"))
        enum_cols = {col: vocab[ph] for col, ph in fieldmap.items() if ph in vocab}
    item_col = next((c for c, p in fieldmap.items() if p == "tracked item id"), None)
    path_col = next((c for c, p in fieldmap.items() if p == "the evidence path"), None)
    sum_col = next((c for c, p in fieldmap.items() if p.startswith("its sha256")), None)
    life_col = next((c for c, p in fieldmap.items() if p == "lifecycle state"), None)
    up_col = next((c for c, p in fieldmap.items() if p == "upstream URL"), None)
    for n, l in enumerate(body[1:], start=1):
        cells = l.split("\t")
        if len(cells) != len(header):
            report(False, "TSV row %d has %d cells, header has %d" % (n, len(cells), len(header)))
            continue
        row = dict(zip(header, cells))
        for col, members in enum_cols.items():
            v = row[col]
            report(v in members or (v == EMPTY and col != life_col), "TSV row %d %s=%r in clause (F) set" % (n, col, v))
        if any(v == "security-private" for v in row.values()):
            report(False, "TSV row %d is security-private in a public register (clause (F), (I)(4))" % n)
        if item_col in row:
            hit = conn.execute("select 1 from items where atm_id=?", (row[item_col],)).fetchone()
            report(hit is not None, "TSV row %d item %s in database" % (n, row[item_col]))
            report(row[item_col] in register_items, "TSV row %d item %s is an item of a register row" % (n, row[item_col]))
        to_bind = []
        for col in header:
            v = row[col]
            if "github" not in v.lower() and "://" not in v:
                continue
            try:
                owner, name = rr.parse_github_repo(v, "tsv")
            except rr.Refusal:
                report(False, "TSV row %d %s=%r is not an https://github.com/<owner>/<repo> URL" % (n, col, v))
                continue
            gh.add((owner, name))
            if col == up_col and row.get(item_col) in row_upstream:
                want = row_upstream[row[item_col]]
                report("https://github.com/%s/%s" % (owner, name) == want,
                       "TSV row %d upstream_url %r == register row upstream %r" % (n, v, want))
            elif col != up_col:
                to_bind.append((col, owner, name))
        evidence_text = None
        if path_col in row and row[path_col] != EMPTY:
            units, why = tree.expand(row[path_col])
            ok = len(units) == 1 and units[0][2] is None and units[0][0] == row[path_col]
            report(ok, "TSV row %d evidence %s%s" % (n, row[path_col], "" if ok else " UNRESOLVED: " + (
                why or "not one whole file named without a glob")))
            if ok:
                cited.setdefault(units[0][0], (units[0][1], None, None))
                evidence_text = read_bytes(args.repo, units[0][1]).decode("utf-8", "replace")
                if sum_col in row:
                    report(row[sum_col] == tree.content_sha(units[0][1], None, None),
                           "TSV row %d evidence sha256 matches the file" % n)
        for col, owner, name in to_bind:
            if evidence_text is None:
                report(False, "TSV row %d %s github.com/%s/%s cannot be bound (no valid evidence file)"
                       % (n, col, owner, name))
                continue
            pat = re.compile(r"(?<![A-Za-z0-9.-])github\.com/%s/%s(?:\.git)?(?![A-Za-z0-9_.-])" % (
                re.escape(owner), re.escape(name)), re.I)
            report(pat.search(evidence_text) is not None, "TSV row %d %s github.com/%s/%s is %s" % (
                n, col, owner, name, "found in its evidence file" if pat.search(evidence_text)
                else "not found in its evidence file"))
    return len(body) - 1


# ---- main -------------------------------------------------------------------------------------------

def main(argv=None):
    ap = rr.SinkParser(description=__doc__.split("\n\n")[0], sink=lambda t: OUT.line(t, err=True))
    ap.add_argument("--repo")
    ap.add_argument("--db", default=rr.DATABASE)
    ap.add_argument("--anchor", default=ANCHOR_DEFAULT)
    ap.add_argument("--offline", action="store_true")
    ap.add_argument("--timeout", type=int, default=30)
    ap.add_argument("--print-manifest", action="store_true")
    try:
        args = ap.parse_args(argv)
    except SystemExit as exc:
        return 0 if exc.code == 0 else 64
    if not args.repo:
        top = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True)
        if top.returncode != 0:
            OUT.line("VERDICT: BLIND (not inside a git work tree; pass --repo)")
            return 2
        args.repo = top.stdout.strip()
    args.repo = os.path.abspath(args.repo)
    OUT.repo = args.repo
    for name in ("db", "anchor"):
        val = getattr(args, name)
        setattr(args, name, val if os.path.isabs(val) else os.path.join(args.repo, val))
    quiet = args.print_manifest
    bad = []

    def report(ok, text):
        if not quiet:
            OUT.line(("ok      " if ok else "FAIL    ") + text)
        if not ok:
            bad.append(text)

    if not quiet:
        OUT.line("INPUT   db=%s anchor=%s" % (args.db, args.anchor))
    anchor_blind = None
    try:
        tree = Tree(args.repo)
        if not os.path.isfile(args.db):
            raise Blind("database not found: %s" % args.db)
        conn = rr.open_ro(args.db)
        try:
            n_items = conn.execute("select count(*) from items").fetchone()[0]
            fab = conn.execute("select 1 from items where atm_id='ZZQ-999999'").fetchone()
            conn.execute("select reproduction_state, reproduction_surface, investigation_state, description "
                         "from items limit 1").fetchall()
        except sqlite3.Error as exc:
            raise Blind("database unreadable: %s" % exc)
        try:
            vocab, sentence = read_anchor(args.anchor)
        except Blind as exc:
            vocab, sentence, anchor_blind = None, None, str(exc)
        exe, identity = sums_tool(args.timeout)
        right, wrong = sums_control(exe, args.timeout)
        controls = [
            ("path-positive", bool(tree.expand(rr.REGISTER + ":1-2")[0]), True),
            ("path-negative", bool(tree.expand("docs/findings/zz-fabricated-needle-q9.md")[0]), False),
            ("db-positive", n_items > 0, True),
            ("db-negative", fab is not None, False),
            ("sums-right", right, True),
            ("sums-wrong", wrong, True),
        ]
        if not args.offline and not quiet:
            controls += [("repo-positive", repo_exists("git", "git", args.timeout), True),
                         ("repo-negative", repo_exists("git", "zz-fabricated-needle-q9", args.timeout), False)]
        blind = False
        for name, got, want in controls:
            ok = got is want
            if not quiet:
                OUT.line("CONTROL %-14s got=%s want=%s %s" % (name, got, want, "ok" if ok else "FAILED"))
            blind = blind or not ok
        if not quiet:
            OUT.line("CONTROL %-14s %s" % ("anchor", "ok" if anchor_blind is None else "UNAVAILABLE: " + anchor_blind))
            OUT.line("TOOL    sha256sum %s" % identity)
        if blind:
            OUT.line("VERDICT: BLIND (a control failed; no finding is reported)")
            return 2
        try:
            data = rr.collect(args.repo, args.db)
            rr.render(data)
        except rr.Unreadable as exc:
            raise Blind("a register source cannot be read: %s" % exc)
        except rr.Refusal as exc:
            report(False, "the register data cannot be rendered: %s" % exc)
            OUT.line("VERDICT: FAIL (the register data cannot be rendered)")
            return 1
        cited = {}
        for s in data["sources"]:
            units, why = tree.expand(s["path"])
            ok = len(units) == 1 and units[0][2] is None and units[0][0] == s["path"]
            report(ok, "source %s %s%s" % (s["kind"], s["path"], "" if ok else " UNRESOLVED: " + (why or "not one file")))
            if ok:
                cited.setdefault(s["path"], (s["path"], None, None))
        post = {}
        known = check_document(args, tree, data, conn, report, cited, post)
        check_bindings(args, tree, data, conn, report)
        gh = set(known)
        n_tsv = check_tsv(args, tree, conn, vocab, sentence, report, data, cited, gh)
        try:
            anchor_text = open(args.anchor, encoding="utf-8").read()
        except (OSError, UnicodeDecodeError):
            anchor_text = None  # the anchor control is already UNAVAILABLE, so the verdict is at best BLIND
        check_quoted(args, tree, cited, post, anchor_text, report, vocab is not None)
        if quiet:
            for key, (p, lo, hi) in sorted(cited.items()):
                OUT.line("%s  %s" % (tree.content_sha(p, lo, hi), key))
            return 0
        check_sums(args, tree, cited, exe, report)
        check_manifest(args, tree, cited, report)
    except Blind as exc:
        OUT.line("VERDICT: BLIND (%s)" % exc)
        return 2
    probes = {}
    for owner, name in sorted(gh):
        probes.setdefault((owner.lower(), name.lower()), (owner, name))
    timeouts = 0
    for owner, name in probes.values():
        if args.offline:
            OUT.line("skip    github.com/%s/%s (offline)" % (owner, name))
            continue
        ok = repo_exists(owner, name, args.timeout)
        if ok is None:
            timeouts += 1
            OUT.line("BLIND   github.com/%s/%s TIMEOUT" % (owner, name))
        else:
            report(ok, "github.com/%s/%s %s" % (owner, name, "EXISTS" if ok else "NOT-FOUND"))
    summary = "%d register rows, %d TSV rows, %d GitHub repositories, %d failed checks" % (
        len(data["candidates"]), n_tsv, len(probes), len(bad))
    if bad:
        OUT.line("VERDICT: FAIL (%s)" % summary)
        return 1
    if anchor_blind is not None:
        OUT.line("VERDICT: BLIND (anchor unavailable: %s; every other check passed%s: %s)" % (
            anchor_blind, " (offline: upstream reachability NOT checked)" if args.offline else "", summary))
        return 2
    if timeouts:
        OUT.line("VERDICT: BLIND (%d upstream probes timed out; %s)" % (timeouts, summary))
        return 2
    if args.offline:
        OUT.line("VERDICT: PASS-OFFLINE (%s; upstream reachability NOT checked; a cited file outside every "
                 "SHA256SUMS can be rewritten together with its manifest line, see Limits)" % summary)
        return 3
    OUT.line("VERDICT: PASS (%s)" % summary)
    return 0


def cli():
    sys.excepthook = excepthook
    sys.exit(main())


if __name__ == "__main__":
    cli()
