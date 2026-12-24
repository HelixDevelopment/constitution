#!/usr/bin/env python3
"""scripts/release/render_release_entry.py — fill a release-entry template mechanically (§11.4.274).

Usage:
  python3 -I scripts/release/render_release_entry.py [--draft] [--gaps GAPFILE] TEMPLATE FACTS MANUAL > entry.md
  python3 -I scripts/release/render_release_entry.py --check-changelog-gaps GAPFILE CHANGELOG

TEMPLATE  Markdown with {{key}} placeholders (keys of FACTS) and {{MANUAL:name}} placeholders; a
          leading HTML comment (the template's own instructions) is dropped.
FACTS     output of scripts/release/derive_release_facts.sh (KEY=VALUE lines).
MANUAL    the hand-supplied values: blocks that start with a line "@@name" and run to the next "@@"
          line or the end of the file (values may span several lines).

Derived keys built here from FACTS: states_block (one line per non-UNSET state with its ids),
unmerged_refs_block (one line per remote counted). An empty FACTS value renders as
"(none recorded in the tracker)".

Refuses (exit 3, nothing on stdout) when a placeholder has no value, a MANUAL value is empty or still
says TODO/TBD, a MANUAL block is unused (a typo would otherwise drop text silently), or a FACTS count
key open_status[...] / open_severity[...] is not rendered by the template (a status or severity value
new at cut time would otherwise drop silently; extend the template), or the MANUAL value retest_statement
does not START with a verdict word (the §11.4.40 retest sentence of an entry is conditional on a recorded verdict,
so an entry never implies a pass; the word is checked, the base, tier and log that follow it are not). Exit 2 = usage.

Verdict words (B-M1 of the v73.4 dry run): the words of RETEST_RESULTS in scripts/full_suite/run_full_suite.py (the
runner's own table, read with ast.literal_eval and never imported; a missing or malformed table is refused with exit 3)
plus NOT RUN (no run at all). A word of class "retest" (PASS-FULL) or "fail" (FAIL) and NOT RUN render as written. A
word of class "retest-gaps" (PASS-FULL-WITH-TOPOLOGY-GAPS) renders with the fixed note naming the gaps and is refused unless
the statement enumerates exactly the recorded gap set (a line `Topology gaps:` then one `- <member>` line each, compared as a SET with the
TOPOLOGY-SKIP lines of the file named by `--gaps FILE`; a statement with no --gaps file is refused); `--check-changelog-gaps GAPFILE CHANGELOG` makes the
same comparison against the first `## ` section of a changelog (the tagging gate calls it); a word of class "gap" (PASS-FULL-WITH-KNOWN and every PARTIAL-*) renders with the fixed note
"[gap: not a section 11.4.40 full retest; (L6) stays open]" right after it, and a word of class "gap-not-run"
(MANIFEST-MISMATCH, REFUSED-TOPOLOGY) with "[gap: nothing was run; not a section 11.4.40 retest; (L6) stays open]",
so a gap can never read as a pass. The longest word is matched first, so PASS-FULL-WITH-KNOWN is never PASS-FULL.

Placeholders (B-M4 of the v73.4 dry run): a MANUAL value is also refused (exit 3) when it still carries a lander placeholder
or draft text: an angle-bracket token that is neither an autolink <http(s)://...> nor a plain lower-case HTML tag
(<details>, <br/>, <a href="x">; every attribute written name="value") -- so <CON-NNN>, <...>, <paste ...>, <all 10 remotes> are refused --, the upper-case word
DRAFT, the token UNCONFIRMED-CUT-DATE, or a cut_date that is not a real calendar date written YYYY-MM-DD.
--draft renders such values anyway (a rehearsal) and puts the fixed line DRAFT_MARK right after the first "## " heading
(first line when there is none); scripts/release/tag_and_release.sh refuses to cut a release from notes holding that line.
--draft relaxes ONLY the placeholder check: missing values, TODO/TBD, unused blocks and unrendered facts still refuse.
Known limit: a lower-case one-word angle token such as <sha> reads as an HTML tag and is not refused.

FACTS integrity (review of f4c6e8ab, N4): every FACTS line must be KEY=VALUE with a key of the shape
derive_release_facts.sh prints (lower-case name, optionally one [..] part without [, ] or =), no key may occur
twice (so this reader, which would keep the last copy, and a reader that keeps the first copy cannot disagree), and
no key or value may hold a character of the Unicode categories Cc, Cf, Zl or Zp (controls, line separators, bidi
controls, invisible format characters) or bytes that are not UTF-8. Any violation: exit 3, nothing on stdout, and the
message names the line number, never the value.
Marker words (CON-423 / CON-521, merged with B-M4 at the landing on main): TODO, TBD and DRAFT are matched with no
ASCII letter (A-Z, a-z) on either side (CON-423 review r1, M4; r3, N2): DRAFT_1, DRAFT2, 2DRAFT, v-DRAFT-3, TODO_1 and
MY_TODO are markers, DRAFTED, DRAFTS, REDRAFT and TODOS are other words. The value is folded first (CON-423 r3): NFKD
with combining marks removed, NFKC (a full-width DRAFT is DRAFT), format characters such as U+200B removed, then the
Cyrillic and Greek look-alike map CONFUSABLES (the same table as scripts/validation/check_provisional_verification_lines.py;
the render suite checks the two copies are equal). Lower and mixed case (draft, Draft) are accepted by design.
Look-alikes outside that small map are a known limit. cut_date (the entry heading takes it whole) must be a real
calendar date YYYY-MM-DD; at the landing the B-M4 design was kept, so --draft relaxes that check together with the other
placeholder checks (the CON-521 D9 rule "a date also with --draft" is a tracked follow-up, not enforced here).
"""
import ast
import datetime
import os
import re
import sys
import unicodedata

EMPTY = "(none recorded in the tracker)"
# B-M4: the one marker of a --draft render; tag_and_release.sh refuses notes containing "DRAFT RENDER — not a release entry".
DRAFT_MARK = ("> **DRAFT RENDER — not a release entry.** Made by render_release_entry.py --draft; it may carry placeholders, "
              "and scripts/release/tag_and_release.sh refuses to cut a release from notes that contain this line.")
ANGLE = re.compile(r"<[^<>\n]*>")
AUTOLINK = re.compile(r"<https?://[^\s<>]+>")
HTML_TAG = re.compile(r'</?[a-z][a-z0-9]*(\s+[a-z][a-z-]*="[^"<>]*")*\s*/?>')   # every attribute needs ="value"


# Cyrillic and Greek letters that look like Latin ones (CON-423 r3). Keep equal to the copy in
# scripts/validation/check_provisional_verification_lines.py (tests/release/test_render_release_entry.sh compares them).
CONFUSABLES = {
    "А": "A", "В": "B", "Е": "E", "К": "K", "М": "M", "Н": "H", "О": "O",
    "Р": "P", "С": "C", "Т": "T", "Х": "X", "У": "Y", "І": "I", "Ј": "J",
    "Ѕ": "S", "Ԁ": "D", "Ү": "Y", "а": "a", "е": "e", "о": "o", "р": "p",
    "с": "c", "у": "y", "х": "x", "і": "i", "ј": "j", "ѕ": "s", "ԁ": "d",
    "ԛ": "q", "ԝ": "w", "һ": "h", "ӏ": "l", "ү": "y",
    "Α": "A", "Β": "B", "Ε": "E", "Ζ": "Z", "Η": "H", "Ι": "I", "Κ": "K",
    "Μ": "M", "Ν": "N", "Ο": "O", "Ρ": "P", "Τ": "T", "Υ": "Y", "Χ": "X",
    "α": "a", "ι": "i", "κ": "k", "ν": "v", "ο": "o", "ρ": "p", "υ": "u",
    "χ": "x",
}
DRAFT_WORD = re.compile(r"(?<![A-Za-z])DRAFT(?![A-Za-z])")
PLACEHOLDER_WORD = re.compile(r"(?<![A-Za-z])(TODO|TBD)(?![A-Za-z])")


def fold(val):
    """What the marker words see: NFKD with combining marks (Mn) removed, NFKC, format characters (Cf, such as U+200B)
    removed, then the look-alike letters of CONFUSABLES mapped to Latin."""
    val = "".join(ch for ch in unicodedata.normalize("NFKD", val) if unicodedata.category(ch) != "Mn")
    val = "".join(ch for ch in unicodedata.normalize("NFKC", val) if unicodedata.category(ch) != "Cf")
    return "".join(CONFUSABLES.get(ch, ch) for ch in val)


def placeholder_reason(name, val):
    """Why a MANUAL value is still a placeholder (B-M4), or None."""
    for m in ANGLE.finditer(val):
        t = m.group(0)
        if not (AUTOLINK.fullmatch(t) or HTML_TAG.fullmatch(t)):
            return f"angle-bracket placeholder {t}"
    if DRAFT_WORD.search(fold(val)):
        return "the word DRAFT"
    if "UNCONFIRMED-CUT-DATE" in val:
        return "UNCONFIRMED-CUT-DATE"
    if name == "cut_date":
        v = val.strip()
        try:
            if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", v):
                raise ValueError
            datetime.date.fromisoformat(v)
        except ValueError:
            return "cut_date is not a calendar date YYYY-MM-DD"
    return None


def die(msg, rc):
    sys.stderr.write(f"render_release_entry: {msg}\n")
    sys.exit(rc)


# The retest sentence of a release entry is conditional on a recorded verdict (§11.4.40, §11.4.230(F.3)(1)):
# the manual value must START with a verdict word, so a claim of a pass cannot be written without it.
RUNNER = os.path.join(os.path.dirname(os.path.abspath(__file__)), os.pardir, "full_suite", "run_full_suite.py")
NOTES = {"retest": "", "fail": "", "not-run": "",
         "gap": "[gap: not a section 11.4.40 full retest; (L6) stays open]",
         "gap-not-run": "[gap: nothing was run; not a section 11.4.40 retest; (L6) stays open]",
         "retest-gaps": "[retest with enumerated topology gaps: the members listed under \"Topology gaps:\" were NOT run on the retest host (honest gaps, section 11.4.118; not passes); every other unit ran]"}


def verdict_words():
    """(word, class) pairs: RETEST_RESULTS of the runner (one source, B-M1) plus NOT RUN; refuses (exit 3) otherwise."""
    try:
        tree = ast.parse(open(RUNNER, encoding="utf-8").read())
        node = [n for n in tree.body if isinstance(n, ast.Assign)
                and any(getattr(t, "id", "") == "RETEST_RESULTS" for t in n.targets)]
        table = ast.literal_eval(node[0].value) if len(node) == 1 else None
        # Explicit rather than relying on the TypeError the iteration below would raise:
        # a missing or duplicated RETEST_RESULTS is a malformed runner, and saying so
        # directly keeps the refusal reason honest instead of incidental.
        if table is None:
            raise ValueError("RETEST_RESULTS missing or duplicated")
        words = [(w, c) for (w, rc, c) in table
                 if isinstance(w, str) and re.fullmatch(r"[A-Z][A-Z-]*[A-Z]", w) and isinstance(rc, int) and c in NOTES]
        if len(words) != len(table) or not words or len({w for w, _ in words}) != len(words):
            raise ValueError("bad row")
    except (OSError, SyntaxError, ValueError, TypeError, IndexError):
        die(f"cannot read the verdict words: RETEST_RESULTS of {os.path.normpath(RUNNER)} is missing or malformed (B-M1: the runner's table is the one "
            "source; nothing is guessed)", 3)
    return sorted(words + [("NOT RUN", "not-run")], key=lambda x: -len(x[0]))


GAP_HEAD = re.compile(r"(?m)^Topology gaps:[ \t]*$")
GAP_ITEM_LINE = re.compile(r"- (\S.*)$")
GAP_FILE_LINE = re.compile(r"TOPOLOGY-SKIP  (\S+)  ")


def statement_gaps(val):
    """The set of gap paths a statement lists: the contiguous `- <path> ...` lines right after a line `Topology gaps:`
    (the first token of an item, backticks stripped); None when there is no header or no item (section 11.4.135, 11.4.118)."""
    m = GAP_HEAD.search(val)
    if not m:
        return None
    items = []
    for line in val[m.end():].lstrip("\n").split("\n"):
        im = GAP_ITEM_LINE.match(line)
        if not im:
            break
        items.append(im.group(1).split()[0].strip("`"))
    return set(items) if items else None


def recorded_gaps(path):
    """The gap set the retest record names (the TOPOLOGY-SKIP lines of docs/qa/release-evidence/retest-topology-gaps.txt);
    exit 3 when the file is unreadable or holds none, since nothing can then back a gaps statement."""
    try:
        txt = open(path, encoding="utf-8").read()
    except OSError as e:
        die("cannot read the recorded gap list {}: {}".format(path, e.strerror), 3)
    got = {m.group(1) for m in GAP_FILE_LINE.finditer(txt)}
    if not got:
        die("the recorded gap list {} names no gap".format(path), 3)
    return got


def gap_set_problem(listed, recorded, path):
    """None when the listed set equals the recorded one, else the sentence naming the difference (F2: count and members)."""
    if listed == recorded:
        return None
    return "the listed gaps differ from {} ({} listed, {} recorded): missing {}; unexpected {}".format(
        path, len(listed or ()), len(recorded), sorted(recorded - (listed or set())) or "none", sorted((listed or set()) - recorded) or "none")


def first_section(text):
    """The text of the FIRST `## ` section of a changelog (the heading line included)."""
    heads = [m.start() for m in re.finditer(r"(?m)^## (?!#)", text)]
    if not heads:
        return ""
    return text[heads[0]:heads[1]] if len(heads) > 1 else text[heads[0]:]


def check_changelog_gaps(gaps_path, changelog):
    """--check-changelog-gaps GAPS CHANGELOG: exit 0 only when the changelog's first release section lists exactly the
    recorded gap set after a `Topology gaps:` line; the tagging gate calls this so a changelog cannot drop a gap."""
    rec = recorded_gaps(gaps_path)
    try:
        txt = open(changelog, encoding="utf-8").read()
    except OSError as e:
        die("cannot read the changelog {}: {}".format(changelog, e.strerror), 3)
    listed = statement_gaps(first_section(txt))
    why = gap_set_problem(listed, rec, gaps_path)
    if why:
        die("the first section of {} must enumerate the gaps of the retest: {}".format(changelog, why), 3)
    return 0


def retest_class(val, words):
    v = val.strip()
    for w, c in words:
        if v.startswith(w) and not re.match(r"[\w-]", v[len(w):len(w) + 1]):
            return c
    return None


def retest_value(val, words):
    """The rendered retest_statement, or None when it does not start with a verdict word."""
    v = val.strip()
    for w, c in words:   # longest first
        if v.startswith(w) and not re.match(r"[\w-]", v[len(w):len(w) + 1]):
            if not NOTES[c]:
                return val
            lead = val[:len(val) - len(val.lstrip())]
            return lead + w + " " + NOTES[c] + v[len(w):]
    return None


FACT_KEY = re.compile(r"[a-z][a-z0-9_]*(\[[^\[\]=]*\])?\Z")
BAD_CATEGORIES = {"Cc", "Cf", "Zl", "Zp", "Cs"}


def read_facts(path):
    """KEY=VALUE lines of derive_release_facts.sh, checked line by line (N4); exit 3 on the first bad line"""
    try:
        data = open(path, "rb").read().decode("utf-8")
    except UnicodeDecodeError:
        die("FACTS is not UTF-8", 3)
    facts = {}
    lines = data.split("\n")
    if lines and lines[-1] == "":
        lines.pop()
    for no, line in enumerate(lines, 1):
        if any(unicodedata.category(c) in BAD_CATEGORIES for c in line):
            die("FACTS line %d holds a control, line-separator, bidi or invisible format character (not shown)" % no, 3)
        if "=" not in line:
            die("FACTS line %d is not KEY=VALUE" % no, 3)
        k, v = line.split("=", 1)
        if not FACT_KEY.match(k):
            die("FACTS line %d has a malformed key (not shown)" % no, 3)
        if k in facts:
            die("FACTS key %s occurs twice (line %d); a first-match and a last-match reader would disagree" % (k, no), 3)
        facts[k] = v
    return facts


def main(argv):
    if len(argv) == 4 and argv[1] == "--check-changelog-gaps":
        return check_changelog_gaps(argv[2], argv[3])
    draft, gaps_file, rest = False, "", list(argv[1:])
    while rest and rest[0].startswith("--"):
        flag = rest.pop(0)
        if flag == "--draft":
            draft = True
        elif flag == "--gaps" and rest:
            gaps_file = rest.pop(0)
        else:
            die("usage: render_release_entry.py [--draft] [--gaps GAPFILE] TEMPLATE FACTS MANUAL | --check-changelog-gaps GAPFILE CHANGELOG", 2)
    argv = argv[:1] + rest
    if len(argv) != 4 or any(a.startswith("--") for a in argv[1:]):
        die("usage: render_release_entry.py [--draft] [--gaps GAPFILE] TEMPLATE FACTS MANUAL | --check-changelog-gaps GAPFILE CHANGELOG", 2)
    tpl = open(argv[1], encoding="utf-8").read()
    tpl = re.sub(r"\A\s*<!--.*?-->\s*", "", tpl, count=1, flags=re.DOTALL)
    facts = read_facts(argv[2])
    manual, cur = {}, None
    for line in open(argv[3], encoding="utf-8"):
        if line.startswith("@@"):
            cur = line[2:].strip()
            if not cur or cur in manual:
                die(f"bad or duplicate manual block name: {cur!r}", 3)
            manual[cur] = []
        elif cur is not None:
            manual[cur].append(line)
    manual = {k: "".join(v).strip("\n") for k, v in manual.items()}

    states = [(k[len("open_states_ids["):-1], v) for k, v in facts.items() if k.startswith("open_states_ids[")]
    facts["states_block"] = "\n".join(
        "- {}: {} ({})".format(s, facts.get(f"open_states[{s}]", "?"), v) for s, v in sorted(states)) or EMPTY
    refs = [(k[len("unmerged_refs_count["):-1], v) for k, v in facts.items() if k.startswith("unmerged_refs_count[")]
    facts["unmerged_refs_block"] = "\n".join(
        "- {}: {} ref(s): {}".format(r, n, facts.get(f"unmerged_refs[{r}]") or "-") for r, n in sorted(refs)) or EMPTY

    used, used_facts, missing = set(), set(), []

    def sub(m):
        key = m.group(1)
        if key.startswith("MANUAL:"):
            name = key[len("MANUAL:"):]
            val = manual.get(name)
            if val is None or not val.strip() or PLACEHOLDER_WORD.search(fold(val)):
                missing.append(key)
                return m.group(0)
            why = None if draft else placeholder_reason(name, val)
            if why:
                missing.append(f"{key} (still a placeholder: {why}; render with --draft for a rehearsal)")
                return m.group(0)
            if name == "retest_statement":
                words = verdict_words()
                rv = retest_value(val, words)
                if rv is None:
                    missing.append("MANUAL:retest_statement (must start with one of: {})".format(", ".join(sorted(w for w, _ in words))))
                    return m.group(0)
                if retest_class(val, words) == "retest-gaps":
                    if not gaps_file:
                        missing.append("MANUAL:retest_statement (a PASS-FULL-WITH-TOPOLOGY-GAPS statement needs --gaps FILE, the recorded gap list, to be checked against)")
                        return m.group(0)
                    why = gap_set_problem(statement_gaps(val), recorded_gaps(gaps_file), gaps_file)
                    if why:
                        missing.append("MANUAL:retest_statement (a PASS-FULL-WITH-TOPOLOGY-GAPS statement must enumerate the gaps: a line `Topology gaps:` then one `- <member>` line per gap; {})".format(why))
                        return m.group(0)
                val = rv
            used.add(name)
            return val
        if key not in facts:
            missing.append(key)
            return m.group(0)
        used_facts.add(key)
        return facts[key] if facts[key] != "" else EMPTY

    out = re.sub(r"\{\{([^{}]+)\}\}", sub, tpl)
    if missing:
        die("unfilled placeholders: {}".format(", ".join(sorted(set(missing)))), 3)
    unused = sorted(set(manual) - used)
    if unused:
        die("manual blocks not used by the template: {}".format(", ".join(unused)), 3)
    unrendered = sorted(k for k in facts
                        if k.startswith(("open_status[", "open_severity[")) and k not in used_facts)
    if unrendered:
        die("facts the template does not render (a value new at cut time; extend the template): {}".format(", ".join(unrendered)), 3)
    if draft:
        lines = out.split("\n")
        at = next((i + 1 for i, item in enumerate(lines) if item.startswith("## ")), 0)
        lines.insert(at, DRAFT_MARK)
        out = "\n".join(lines)
        sys.stderr.write("render_release_entry: DRAFT render (placeholders allowed; tag_and_release.sh refuses it)\n")
    sys.stdout.write(out)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
