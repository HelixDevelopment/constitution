#!/usr/bin/env python3
"""build_layers.py — generate the L1 index and the per-anchor cards from Constitution.md (WP1).

Purpose
    Context-efficiency plan (docs/superpowers/plans/2026-12-24-context-efficiency.md, section 2.1
    and WP1). Constitution.md keeps every anchor in full; this tool derives, as a PURE FUNCTION of
    it plus two small data files, the delivery layers a router can hand out instead of the whole text:

      L1  progressive/index.md     one row per anchor group: the literal anchor ids, trigger words,
                                   and where the cards and rule files are.   budget 6,144 B
      L2  progressive/cards.json   one card per anchor: id, a verbatim operative excerpt of canon,
                                   the rule file path, a source hash of that file.
                                   350 B target, 600 B normal limit, 2,000 B for a recorded long card
      L3  progressive/rules/*.md   the unchanged canon text of each anchor (written by
                                   progressive/generate_split.py, which this tool runs)

    It also (re)writes progressive/catalog.json and progressive/rules_manifest.json through
    generate_split.build(), so one command regenerates the whole progressive/ tree.
    config/context/layer_limits.json is DERIVED: it records the measured size of the `cards`
    carrier form (L0 budget + L1 + cards) and the limit set from it (measured + 10%, never above
    210,000 B). --check refuses to run on a stale or hand-loosened limits file.

    WP2 adds the L0 core: progressive/core.md is generated too, from config/context/core_anchors.json
    (the list of always-on rules, the router status check and the pointers) and the cards of the
    anchors it names. It holds only rules and pointers: no date, host path or project-specific path.
    L0 must fit 6,144 B and the core form (L0 + L1) 12,288 B; both are checked, and the limits file
    records the measured L0 and core-form sizes.

Usage
    build_layers.py --write [--source F] [--out DIR] [--config DIR]
    build_layers.py --check [--source F] [--out DIR] [--config DIR]

    --source  canon file            (default: <repo>/Constitution.md)
    --out     progressive/ directory (default: <repo>/progressive)
    --config  config/context directory holding group_triggers.json (input, hand-edited data) and
              layer_limits.json (output, derived)   (default: <repo>/config/context)

Exit codes
    0  written / every check passed
    1  --check: drift, an anchor without a card, a budget breach, a stale limits file;
       --write: an anchor with no group, a card that cannot be built, a measured size that
       does not fit the hard ceiling (WP1 stops and the limit goes to review)
    2  canon (or a required input) unreadable; an unreadable input is never a pass

Guarantees
    Deterministic: no clock, no host path, sorted keys, '\\n' endings; running twice gives the same
    bytes. Cards are copied from canon, never paraphrased: every card text is a byte-exact substring
    of its own rule file. No canon hash is written into index.md or cards.json (only a per-rule
    hash), so an edit to one anchor changes that anchor's card and nothing else.

Side-effects: --write writes the files named above (and removes rule files of anchors that no longer
    exist); --check writes only to a temporary directory it removes.
See also: docs/scripts/build_layers.md, tests/context/test_build_layers.sh, scripts/gates/cm_context_layers.sh
"""
from __future__ import annotations
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)

import argparse
import hashlib
import importlib.util
import json
import re
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent

# Budgets fixed by the plan (section 2.1). They are constants here, not read from the limits file,
# so a hand-edited limits file can never loosen them.
L0_BUDGET = 6144
L1_MAX = 6144
CARD_TARGET = 350
CARD_NORMAL_MAX = 600
CARD_LONG_MAX = 2000
CARDS_FORM_HARD_CEILING = 210000
CORE_FORM_LIMIT = 12288          # L0 + L1 (WP2, plan section 2.1)
CORE_DATA = "core_anchors.json"
DATE_RE = re.compile(r"\d{4}[-/.]\d{1,2}[-/.]\d{1,2}|\b\d{1,2}(?:st|nd|rd|th)? (?:(?:January|February|March|April|May|June|July|August|September|October|November|December|Jan|Feb|Mar|Apr|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec))\b,? \d{4}|\b(?:(?:January|February|March|April|May|June|July|August|September|October|November|December|Jan|Feb|Mar|Apr|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec))\.? \d{1,2}(?:st|nd|rd|th)?,? \d{4}|\b(?:January|February|March|April|May|June|July|August|September|October|November|December|Jan|Feb|Mar|Apr|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)\.?,? \d{4}\b|\b\d{1,2}[/.-]\d{1,2}[/.-]\d{4}\b|\b(?:19|20)\d{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])\b", re.I)
HOST_PATH_RE = re.compile(r"(?<![\w.])(?:/(?:home|mnt|Users|tmp|root|var|opt|srv)/|~/)")
SHA_LEN = 16
MIN_SENTENCE = 40

# Primary modal words are the upper-case operative words canon uses for a rule; the lower-case set is a
# fallback for anchors that never use them. "required" in lower case is NOT a modal ("no account required").
MODAL1_RE = re.compile(r"\b(MUST|NEVER|FORBIDDEN|REQUIRED|MANDATORY|SHALL)\b")
MODAL2_RE = re.compile(r"\b(must|never|forbidden|mandatory)\b")
SKIP_LEAD_RE = re.compile(r"^[*_ \"]*(Forensic|Verbatim|Operator mandate|User mandate)\b")
PRIMARY_WINDOW = 8


class Fatal(Exception):
    def __init__(self, msg, code=1):
        super().__init__(msg)
        self.code = code


def _load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def split_module():
    return _load("generate_split", ROOT / "progressive" / "generate_split.py")


def group_of(anchor_id: str) -> str:
    sys.path.insert(0, str(ROOT / "scripts" / "anchors"))
    import anchor_lib  # noqa: E402
    try:
        return anchor_lib.assign_group(anchor_id.lstrip("§"))
    except anchor_lib.UnclassifiedAnchorError:
        raise Fatal(f"anchor {anchor_id} has no group (add it to EXPLICIT_ID_GROUPS or an id range in scripts/anchors/anchor_lib.py)")


def sha256_bytes(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()


# --------------------------------------------------------------------- cards
# Single words that fire on ordinary prompts ("make it red", "load the page", "build the table"); a trigger must be a
# specific word or phrase. Reviewed list, extend when a false trigger is found (tests/context/test_build_layers.sh T21).
GENERIC_TRIGGERS = frozenset({"red", "green", "load", "build", "gate", "force", "tag", "process", "agent", "ui", "token",
                              "delete", "lock", "label", "image", "cycle", "effort", "quality", "guess", "status",
                              "feature", "component", "screen", "hook", "kill", "item", "run", "file", "code", "change"})

JOIN = " […] "   # separates the verbatim spans of a hand-reviewed card; each span is a verbatim substring of canon
ABBREV_TOK = {"e.g.", "i.e.", "vs.", "cf.", "no.", "etc.", "approx."}
LIST_MARK_TOK = re.compile(r"^[(\[*`\"_]*(?:\d{1,2}|[A-Za-z])[.)]$")
SECTION_TOK = re.compile(r"^[(\[*`\"_]*§[\d.]*\.$")
# A sentence that is ABOUT the rule (a gap, an incident, a citation note, a mutation list, a quotation) is
# never the operative sentence. Matched on the sentence with leading emphasis marks and a label removed.
BAD_LEAD_RE = re.compile(
    r"^(?:spec\.md|\w+\.md:\d|Forensic|Verbatim|Operator mandate|User mandate|Operator decision|Measured|FACT|Honest (?:boundary|scope)|"
    r"Classification|Composes|Propagation gate|Canonical authority|Non-compliance|No escape hatch|Provenance|"
    r"CITATION|Citation|Gate\b|The gap|The GAP|Why a new|Why NEW|Terms\b|Process note|Amended|Amendment|Precedence note|"
    r"Interim|Status:|Evidence|Reference|Gaps this|Not claimed|Forensic motivation|Research grounding|"
    r"No anchor|No rule|None of|Neither|Nothing in|Full anchor text|This shall be|Dated|See also|Example|Examples|"
    r"Recommended|Gates?:|Paired|Mutation|Golden|Prior mandate|The lesson|The fix|The remediation|The discipline exists|"
    r"The 20\d\d|Because|Removing|Across one|Triggered|Both organisations|Refines|Extends|Strengthens|§\d)\b", re.I)
BAD_ANY_RE = re.compile(
    r"(?:\bNo anchor\b|\bpaired §1\.1 mutation\b|\bgate-code\b|\bpropagation gate\b|\bforensic\b|\bverbatim (?:operator|user) mandate\b|"
    r"\bFull anchor text\b|\bnot claimed shipped\b|\bmeasured \d|\bCITATION NOTE\b)", re.I)
SUMMARY_LABEL_RE = re.compile(r"^[*_ ]*(?:Compact summary|Summary|The mandate|Operative rule|The rule|Rule)[:.]?[*_ ]*:?[*_ ]*", re.I)
FULL_ANCHOR_PREFIX_RE = re.compile(r"^Full anchor per Phase 3 landing brief §[\d.]+\.\s*")
LABEL_ONLY_RE = re.compile(r"^\*{1,2}[^*\n]{3,160}\*{1,2}$")
HOLLOW_LEAD_RE = re.compile(
    r"^(?:\d{1,2}[.)]\s|[-*]\s|Rules?:|Per\s|(?:They|It|Its|This|These|Those|Such|Their|Each such|The operation|MUST|Must|Never|NEVER)\b|[a-z])")
LEAD_STRIP_RE = re.compile(r"^[*_ \"“`(\[]+")
BOLD_RUN_RE = re.compile(r"\*\*[^*]+\*\*")
RULE_WORD_RE = re.compile(r"\b(MUST|NEVER|FORBIDDEN|SHALL|REQUIRED|PROHIBITED|MAY NOT|MUST NOT)\b|\b(must|never|forbidden)\b")
# the note a hand-reviewed card with a 'see' pointer ends with: it gives the pointer its meaning in the card text itself
SEE_NOTE_RE = re.compile(r"\[governed by (§[^\]:]+): where this card and that anchor differ, that anchor governs\]$")


def see_note(ids):
    return "[governed by " + ", ".join(ids) + ": where this card and that anchor differ, that anchor governs]"


def split_see_note(text: str, see):
    """(spans_text, problem|None): drop the trailing governed-by note of a card that has a 'see' pointer."""
    if not see:
        return text, None
    tail = JOIN + see_note(see)
    if text.endswith(tail):
        return text[:-len(tail)], None
    return text, "the card has a 'see' pointer but does not end with its governed-by note"


def override_problem(t: str):
    """Why a HAND-REVIEWED card text is still not acceptable (the cut and label shapes a reviewer can overlook), or None."""
    if t.count("`") % 2:
        return "unbalanced backtick (the card is cut inside a code span)"
    if label_only(t):
        return "only bold labels, no rule text"
    return None


def label_only(t: str) -> bool:
    """True when the text is nothing but bold labels / list markers (no sentence of its own)."""
    if any(RULE_WORD_RE.search(m.group(0)) for m in BOLD_RUN_RE.finditer(t)):
        return False   # a bold run that itself carries a rule word is the rule, not a label
    rest = BOLD_RUN_RE.sub(" ", t)
    rest = re.sub(r"\([A-Za-z0-9]\)|[*_`#>:.,;—-]", " ", rest)
    return len(re.sub(r"\s+", "", rest)) < 20 and bool(BOLD_RUN_RE.search(t) or len(t) < 200)


def sentences(block: str):
    """Spans (start, end) of the sentences of one paragraph block. Spans are slices of the block."""
    out = []
    start = 0
    n = len(block)
    for m in re.finditer(r"[.!?][*_)\"'`]*(?=\s)", block):
        end = m.end()
        j = end
        while j < n and block[j] in " \t\n":
            j += 1
        if j >= n:
            continue
        nxt = block[j]
        if not (nxt.isupper() or nxt.isdigit() or nxt in "*`(§\"[<_"):
            continue
        tok = re.search(r"(\S+)$", block[:end]).group(1)
        low = tok.lower().lstrip("([*`\"_")
        if low in ABBREV_TOK or SECTION_TOK.match(tok) or LIST_MARK_TOK.match(tok):
            continue
        out.append((start, end))
        start = end
    if start < n:
        out.append((start, n))
    return out


def bare(t: str) -> str:
    """The sentence with leading emphasis marks, quotes and a 'Compact summary:' style label removed (for matching only)."""
    u = LEAD_STRIP_RE.sub("", t)
    u2 = SUMMARY_LABEL_RE.sub("", u)
    return LEAD_STRIP_RE.sub("", u2) if u2 != u else u


def bad_shape(t: str):
    """Why a HEURISTIC card text is not acceptable as an operative card, or None. Hand-reviewed cards skip this."""
    t = re.sub(r"\s+", " ", t)     # a line break inside a phrase must not hide it from the patterns below
    u = bare(t)
    if len(t) < MIN_SENTENCE:
        return "too short"
    if t.count("`") % 2:
        return "unbalanced backtick (cut inside a code span)"
    if label_only(t):
        return "only bold labels, no rule text"
    stripped = t.rstrip("*_ \n`")
    if stripped.endswith(":"):
        return "ends in a colon (a list lead-in with no list)"
    if re.search(r"(?:\(e\.g\.|\(i\.e\.|\bvs\.|\be\.g\.|\bi\.e\.)\s*$", stripped):
        return "cut at an abbreviation"
    if re.search(r"(?:\*\*|:)\s*(?:\d{1,2}|\([A-Za-z0-9]\))[.)]?\s*$", stripped):
        return "cut at a list marker"
    if t.lstrip().startswith(">"):
        return "a quotation, not the rule"
    if t.count('"') % 2:
        return "unbalanced quote"
    if BAD_LEAD_RE.match(u) or BAD_ANY_RE.search(t):
        return "describes a gap, incident, citation, mutation, quotation or gate instead of stating the rule"
    return None


def operative(clause_text: str):
    """Return (text, reason|None) for one rule file text. The text is a verbatim slice of clause_text."""
    lines = clause_text.split("\n")
    head = lines[0]
    bold = re.match(r"^\*\*(?:§\d+(?:\.\d+)*(?:\([A-Z]\))?|§?Appendix\.[A-Z])\s*(?:—|-)\s*.*?\*\*", head)
    if bold:
        src = head[bold.end():] + "\n" + "\n".join(lines[1:])
    else:
        src = "\n".join(lines[1:])
    title_words = set(re.findall(r"[a-z][a-z-]{4,}", head.lower()))
    cands = []   # (score, order, abs_start, abs_end)
    pos = 0
    order = 0
    for block in src.split("\n\n"):
        bstart = pos
        pos += len(block) + 2
        lead = block.lstrip()
        if not lead or lead.startswith(("#", "|", ">", "```", "---", "- ", "* ")):
            continue
        for k, (s, e) in enumerate(sentences(block)):
            raw = block[s:e]
            t = raw.strip()
            if len(t) < MIN_SENTENCE or SKIP_LEAD_RE.match(t) or t.count('"') % 2 or t.startswith(("\"", "“")):
                continue
            off = len(raw) - len(raw.lstrip())
            a = bstart + s + off
            u = bare(t)
            score = 0
            if MODAL1_RE.search(t):
                score += 3
            elif MODAL2_RE.search(t):
                score += 1
            if SUMMARY_LABEL_RE.match(LEAD_STRIP_RE.sub("", t)) or re.match(r"^\(A\)", u) or re.match(r"^\*{0,2}\(A\)", t.lstrip("*_ ")):
                score += 4
            if re.search(r"\bMUST\b|\bNEVER\b", t[:160]):
                score += 1
            bs = bad_shape(t)
            if bs and not (bs.startswith("only bold labels") and LABEL_ONLY_RE.match(t)):
                score -= 8     # (a bold label alone is expanded with the sentence that follows it, below)
            if HOLLOW_LEAD_RE.match(u):
                score -= 5     # a list item, a bare label or a pronoun with no antecedent states no rule on its own
            ov = len(title_words & set(w for w in re.findall(r"[a-z][a-z-]{4,}", t.lower())))
            score += min(ov, 4)
            if len(t.encode("utf-8")) > CARD_NORMAL_MAX:
                score -= 2
            cands.append((score, order, a, a + len(t)))
            order += 1
    if not cands:
        t = head.strip()
        if not t:
            raise Fatal("empty clause text")
        return t, None
    best = max(cands, key=lambda c: (c[0], -c[1]))
    a, b = best[2], best[3]
    m = FULL_ANCHOR_PREFIX_RE.match(src[a:b])
    if m:
        a += m.end()
    # a bold label alone ('**(A) Heading.**') carries the sentence that follows it (possibly in the next paragraph)
    if LABEL_ONLY_RE.match(src[a:b].strip()):
        nxt = re.compile(r"\s+").match(src, b)
        c0 = nxt.end() if nxt else b
        sents = None
        blk_end = src.find("\n\n", c0)
        blk = src[c0:blk_end if blk_end != -1 else len(src)]
        for (s2, e2) in sentences(blk):
            if e2 - s2 >= MIN_SENTENCE:
                b = c0 + e2
                break
    # a list lead-in ('...MUST verify:') carries its first items, whole lines, inside the normal limit
    # (the first item is always carried, even over the limit; a blank line before the list is allowed)
    if src[a:b].rstrip("*_ `").endswith(":"):
        rest = src[b:].split("\n")           # rest[0] is the remainder of the lead-in line (empty)
        end = b
        taken = 0
        off = b
        for k, ln in enumerate(rest):
            if k > 0:
                off += 1                       # the newline before this line
            if k == 0:
                off += len(ln)
                continue
            if not ln.strip():
                off += len(ln)
                continue
            if not re.match(r"^\s*(?:[-*]|\d{1,2}[.)])\s", ln) and taken == 0:
                break
            if not re.match(r"^\s*(?:[-*]|\d{1,2}[.)]|\S)", ln):
                break
            if taken and len(src[a:off + len(ln)].encode("utf-8")) > CARD_NORMAL_MAX:
                break
            if taken and re.match(r"^\S", ln) and not re.match(r"^(?:[-*]|\d{1,2}[.)])\s", ln):
                break
            off += len(ln)
            end = off
            taken += 1
            if len(src[a:end].encode("utf-8")) > CARD_NORMAL_MAX:
                break
        if end > b:
            b = end
    pick = src[a:b].rstrip()
    n = len(pick.encode("utf-8"))
    if n <= CARD_NORMAL_MAX:
        return pick, None
    if n <= CARD_LONG_MAX:
        return pick, f"operative sentence is {n} B, over {CARD_NORMAL_MAX} B"
    cut = pick.encode("utf-8")[:CARD_LONG_MAX].decode("utf-8", "ignore")
    sp = cut.rfind(" ")
    if sp > CARD_LONG_MAX // 2:
        cut = cut[:sp]
    return cut, f"operative sentence is {n} B; a verbatim prefix of at most {CARD_LONG_MAX} B is carried"


def verbatim_problem(card_text: str, rule_text: str):
    """None when every ' […] '-separated span of the card is a verbatim, non-empty substring of the rule text."""
    parts = card_text.split(JOIN)
    for p in parts:
        if not p.strip():
            return "empty span"
        if p not in rule_text:
            return "span is not a verbatim substring of the rule file: " + p[:50].replace("\n", " ")
    return None


def render_cards(cards) -> str:
    lines = [json.dumps(c, sort_keys=True, ensure_ascii=False, separators=(",", ":")) for c in cards]
    return '{"cards":[\n' + ",\n".join(lines) + '\n],"schema_version":1}\n'


# --------------------------------------------------------------------- L1
def render_index(entries, groups_in_order, triggers) -> str:
    out = ["# L1 index — generated by scripts/context/build_layers.py from Constitution.md; do not edit.",
           "Ids are written without the section sign. Card: progressive/cards.json (key id). "
           "Full rule: progressive/rules/<id>.md ('11.4.184(I)' is 11.4.184_I.md)."]
    for g in groups_in_order:
        ids = [e["id"].lstrip("§") for e in entries if e["group"] == g]
        out.append(f"## {g}")
        out.append("triggers: " + ", ".join(triggers[g]))
        out.append("ids: " + ",".join(ids))
    return "\n".join(out) + "\n"


# --------------------------------------------------------------------- build
def read_triggers(cfg: Path):
    p = cfg / "group_triggers.json"
    try:
        d = json.loads(p.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise Fatal(f"cannot read {p}: {e.__class__.__name__}", 2)
    g = d.get("groups")
    if not isinstance(g, dict):
        raise Fatal(f"{p}: no 'groups' object", 2)
    for k, v in g.items():
        if not (isinstance(v, list) and v and all(isinstance(w, str) and w and w == w.strip().lower() for w in v)
                and len(set(v)) == len(v)):
            raise Fatal(f"{p}: group {k}: triggers must be a non-empty list of unique lowercase words")
    seen = {}
    for k, v in g.items():
        for w in v:
            if len(w) < 3:
                raise Fatal(f"{p}: group {k}: trigger {w!r} is shorter than 3 characters")
            if w in GENERIC_TRIGGERS:
                raise Fatal(f"{p}: group {k}: trigger {w!r} is a generic word that fires on ordinary prompts; use a specific phrase")
            if w in seen:
                raise Fatal(f"{p}: trigger {w!r} is in both {seen[w]} and {k}; a trigger names one group")
            seen[w] = k
    return g


def check_triggers_grounded(triggers, entries, clauses):
    """Every trigger must occur in the text of an anchor of its own group (kills nonsense triggers)."""
    text = {}
    group = {e["id"]: e["group"] for e in entries}
    for c in clauses:
        text[group[c["id"]]] = text.get(group[c["id"]], "") + "\n" + c["text"].lower()
    for g, words in triggers.items():
        for w in words:
            if w not in text.get(g, ""):
                raise Fatal(f"trigger {w!r} of group {g} occurs in no anchor of that group; triggers must come from the canon text")


def read_overrides(cfg: Path):
    """config/context/card_overrides.json: {"cards": {"§id": {"spans": ["verbatim span", ...], "why": "..."}}}.
    Hand-reviewed cards for anchors whose heuristic card is misleading or empty of a rule. Optional file."""
    p = cfg / "card_overrides.json"
    if not p.is_file():
        return {}
    try:
        d = json.loads(p.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise Fatal(f"cannot read {p}: {e.__class__.__name__}", 2)
    c = d.get("cards")
    if not isinstance(c, dict):
        raise Fatal(f"{p}: no 'cards' object", 2)
    for k, v in c.items():
        if not (isinstance(v, dict) and isinstance(v.get("spans"), list) and v["spans"]
                and all(isinstance(x, str) and x.strip() for x in v["spans"])
                and isinstance(v.get("why"), str) and v["why"].strip()
                and isinstance(v.get("reviewed_sha"), str) and re.fullmatch(r"[0-9a-f]{%d}" % SHA_LEN, v["reviewed_sha"])
                and (v.get("see") is None or (isinstance(v["see"], list) and all(isinstance(x, str) and x for x in v["see"])))):
            raise Fatal(f"{p}: override {k}: needs a non-empty 'spans' list of strings, a 'why', the 'reviewed_sha' of the rule file it was reviewed against and, optionally, a 'see' list of anchor ids")
    return c


def read_core(cfg: Path):
    """Read and validate config/context/core_anchors.json (hand-edited data of the L0 core)."""
    p = cfg / CORE_DATA
    try:
        d = json.loads(p.read_text(encoding="utf-8"))
    except OSError as e:
        raise Fatal(f"cannot read {p}: {e}", 2)
    except ValueError as e:
        raise Fatal(f"{p} is not valid JSON: {e}", 2)
    if not isinstance(d, dict):
        raise Fatal(f"{CORE_DATA} must be a JSON object")
    for k in ("title", "intro"):
        if not isinstance(d.get(k), str) or not d[k].strip():
            raise Fatal(f"{CORE_DATA}: '{k}' must be a non-empty string")
    for k in ("status_check", "pointers"):
        v = d.get(k)
        if not isinstance(v, list) or not v or not all(isinstance(x, str) and x.strip() for x in v):
            raise Fatal(f"{CORE_DATA}: '{k}' must be a non-empty list of non-empty strings")
    rules = d.get("rules")
    if not isinstance(rules, list) or not rules:
        raise Fatal(f"{CORE_DATA}: 'rules' must be a non-empty list")
    seen = set()
    for r in rules:
        if not isinstance(r, dict) or not isinstance(r.get("anchor"), str) or not isinstance(r.get("label"), str) or not r["label"].strip():
            raise Fatal(f"{CORE_DATA}: every rule needs a string 'anchor' and a non-empty 'label'")
        if r["anchor"] in seen:
            raise Fatal(f"{CORE_DATA}: anchor {r['anchor']} listed twice")
        seen.add(r["anchor"])
        if "spans" in r:
            sp = r["spans"]
            if not isinstance(sp, list) or not sp or not all(isinstance(x, str) and x for x in sp) or not isinstance(r.get("reviewed_sha"), str):
                raise Fatal(f"{CORE_DATA}: rule {r['anchor']}: 'spans' needs a non-empty list of strings and a reviewed_sha")
    for k, v in d.items():
        blob = json.dumps(v, ensure_ascii=False)
        if DATE_RE.search(blob) or HOST_PATH_RE.search(blob):
            raise Fatal(f"{CORE_DATA}: '{k}' holds a date or a host path; the core must stay byte-stable and project-neutral")
    return d


def render_core(core, cards, rule_bytes_of):
    """L0 core text: status check, always-on rules (verbatim cards), pointers. Pure function of its inputs."""
    by_id = {c["id"]: c for c in cards}
    lines = [core["title"], "", core["intro"], "", "## Status check", ""]
    lines += [x for t in core["status_check"] for x in (t, "")]
    lines += ["## Always-on rules", ""]
    for r in core["rules"]:
        a = r["anchor"]
        if a not in by_id:
            raise Fatal(f"{CORE_DATA}: anchor {a} is not in canon")
        if r.get("spans"):
            rb = rule_bytes_of(a)
            if r["reviewed_sha"] != sha256_bytes(rb)[:SHA_LEN]:
                raise Fatal(f"core rule {a} was reviewed against rule file {r['reviewed_sha']}, which is now "
                            f"{sha256_bytes(rb)[:SHA_LEN]}: the rule changed, re-review and update reviewed_sha")
            text = JOIN.join(r["spans"])
            vp = verbatim_problem(text, rb.decode("utf-8"))
            if vp:
                raise Fatal(f"core rule {a}: {vp}")
        else:
            text = by_id[a]["text"]
        lines.append(f"- **{r['label']}** ({a}): {text}")
    lines += ["", "## Where the rest lives", ""]
    lines += [f"- {t}" for t in core["pointers"]]
    out = "\n".join(lines) + "\n"
    if DATE_RE.search(out) or HOST_PATH_RE.search(out) or "docs/accesses" in out:
        raise Fatal("the generated core holds a date, a host path or a project-specific path; give that rule a reviewed `spans` entry without it")
    n = len(out.encode("utf-8"))
    if n > L0_BUDGET:
        raise Fatal(f"L0 core is {n} B, over the {L0_BUDGET} B budget: shorten a rule with `spans` or drop a pointer")
    return out


def build_into(src: Path, out: Path, cfg_in: Path):
    """Generate every progressive/ file into out. Returns (files: {relname: bytes}, info)."""
    gs = split_module()
    if not src.is_file():
        raise Fatal(f"canon unreadable: {src}", 2)
    triggers = read_triggers(cfg_in)
    overrides = read_overrides(cfg_in)
    core_data = read_core(cfg_in)
    clauses = gs.parse(src)
    with tempfile.TemporaryDirectory() as td:
        gs.build(src, Path(td))
        files = {}
        for p in sorted(Path(td).rglob("*")):
            if p.is_file():
                files[str(p.relative_to(td))] = p.read_bytes()
    entries = []
    cards = []
    for c in clauses:
        fname = gs.rule_file_name(c["id"])
        rule_bytes = files["rules/" + fname]
        ov = overrides.get(c["id"])
        if ov:
            text = JOIN.join(ov["spans"])
            if ov["reviewed_sha"] != sha256_bytes(rule_bytes)[:SHA_LEN]:
                raise Fatal(f"override of {c['id']} was reviewed against rule file {ov['reviewed_sha']}, which is now "
                            f"{sha256_bytes(rule_bytes)[:SHA_LEN]}: the rule changed, re-review the card and update reviewed_sha")
            op = override_problem(text)
            if op:
                raise Fatal(f"override of {c['id']}: {op}")
            if ov.get("see"):
                text_spans = text
                text = text + JOIN + see_note(ov["see"])
            else:
                text_spans = text
            n = len(text.encode("utf-8"))
            reason = None if n <= CARD_NORMAL_MAX else f"hand-reviewed card is {n} B, over {CARD_NORMAL_MAX} B"
            if n > CARD_LONG_MAX:
                raise Fatal(f"override of {c['id']} is {n} B, over {CARD_LONG_MAX} B")
            vp = verbatim_problem(text_spans, rule_bytes.decode("utf-8"))
            if vp:
                raise Fatal(f"override of {c['id']}: {vp}")
            bad_see = sorted(set(ov.get("see") or []) - {x["id"] for x in clauses})
            if bad_see:
                raise Fatal(f"override of {c['id']}: 'see' names anchor(s) canon does not have: " + ", ".join(bad_see))
        else:
            text, reason = operative(c["text"])
            if text.encode("utf-8") not in rule_bytes:
                raise Fatal(f"card text of {c['id']} is not a verbatim substring of its rule file")
            why = bad_shape(text)
            if why:
                raise Fatal(f"card of {c['id']} has a bad shape ({why}): {text[:70]!r}; add a hand-reviewed span to config/context/card_overrides.json")
        card = {"id": c["id"], "rule": "progressive/rules/" + fname,
                "sha": sha256_bytes(rule_bytes)[:SHA_LEN], "text": text}
        if ov:
            card["rev"] = 1
            if ov.get("see"):
                card["see"] = list(ov["see"])
        if reason:
            card["long"] = reason
        cards.append(card)
        entries.append({"id": c["id"], "group": group_of(c["id"])})
    groups = sorted({e["group"] for e in entries})
    missing = [g for g in groups if g not in triggers]
    unused = [g for g in triggers if g not in groups]
    if missing:
        raise Fatal("group(s) without trigger words in group_triggers.json: " + ", ".join(missing))
    if unused:
        raise Fatal("group_triggers.json names group(s) no anchor uses: " + ", ".join(unused))
    stale = sorted(set(overrides) - {c["id"] for c in clauses})
    if stale:
        raise Fatal("card_overrides.json names anchor(s) canon does not have: " + ", ".join(stale))
    check_triggers_grounded(triggers, entries, clauses)
    index = render_index(entries, groups, triggers)
    files["index.md"] = index.encode("utf-8")
    files["cards.json"] = render_cards(cards).encode("utf-8")
    ids = {c["id"] for c in clauses}
    unknown = [r["anchor"] for r in core_data["rules"] if r["anchor"] not in ids]
    if unknown:
        raise Fatal(f"{CORE_DATA} names anchor(s) canon does not have: " + ", ".join(unknown))
    files["core.md"] = render_core(core_data, cards, lambda a: files["rules/" + gs.rule_file_name(a)]).encode("utf-8")
    l0 = len(files["core.md"])
    l1 = len(files["index.md"])
    cards_b = len(files["cards.json"])
    measured = L0_BUDGET + l1 + cards_b
    limits = {
        "_note": "Derived by scripts/context/build_layers.py --write; do not edit. cards_form_limit_bytes = measured + 10%, never above the hard ceiling (plan section 2.6).",
        "card_long_max_bytes": CARD_LONG_MAX,
        "card_normal_max_bytes": CARD_NORMAL_MAX,
        "card_target_bytes": CARD_TARGET,
        "cards_bytes": cards_b,
        "cards_form_hard_ceiling_bytes": CARDS_FORM_HARD_CEILING,
        "cards_form_limit_bytes": min(-(-measured * 11 // 10), CARDS_FORM_HARD_CEILING),
        "core_form_bytes": l0 + l1,
        "core_form_limit_bytes": CORE_FORM_LIMIT,
        "l0_budget_bytes": L0_BUDGET,
        "l0_bytes": l0,
        "l1_bytes": l1,
        "l1_max_bytes": L1_MAX,
        "measured_cards_form_bytes": measured,
    }
    if l0 + l1 > CORE_FORM_LIMIT:
        raise Fatal(f"core form (L0 {l0} B + L1 {l1} B) is {l0 + l1} B, over the {CORE_FORM_LIMIT} B limit")
    info = {"cards": cards, "l0": l0, "l1": l1, "cards_b": cards_b, "measured": measured, "limits": limits,
            "anchors": len(entries)}
    if measured > CARDS_FORM_HARD_CEILING:
        raise Fatal(f"cards form is {measured} B, over the {CARDS_FORM_HARD_CEILING} B ceiling: WP1 stops and the limit goes to review")
    return files, info


def gs_rule_name(anchor_id: str) -> str:
    return split_module().rule_file_name(anchor_id)


def limits_bytes(limits) -> bytes:
    return (json.dumps(limits, indent=1, sort_keys=True, ensure_ascii=False) + "\n").encode("utf-8")


def do_write(src, out, cfg):
    files, info = build_into(src, out, cfg)
    out.mkdir(parents=True, exist_ok=True)
    (out / "rules").mkdir(parents=True, exist_ok=True)
    want_rules = {n.split("/", 1)[1] for n in files if n.startswith("rules/")}
    base = out / "rules"
    for p in sorted(base.rglob("*"), key=lambda q: -len(q.parts)):   # deepest first
        rel = str(p.relative_to(base))
        if p.is_symlink() or p.is_file():
            if rel not in want_rules:
                p.unlink()
        elif p.is_dir():
            try:
                p.rmdir()          # only an empty directory goes; one that still holds a wanted file cannot be there
            except OSError:
                pass
    for name, data in files.items():
        (out / name).write_bytes(data)
    cfg.mkdir(parents=True, exist_ok=True)
    (cfg / "layer_limits.json").write_bytes(limits_bytes(info["limits"]))
    print(f"generated: {info['anchors']} anchors; L1 {info['l1']} B; cards {info['cards_b']} B; "
          f"cards form {info['measured']} B (limit {info['limits']['cards_form_limit_bytes']} B)")
    return 0


def do_check(src, out, cfg):
    files, info = build_into(src, out, cfg)
    problems = []
    have = {}
    for rel in ("catalog.json", "rules_manifest.json", "index.md", "cards.json", "core.md"):
        p = out / rel
        if p.is_file():
            have[rel] = p.read_bytes()
    # every entry under rules/ at any depth: a stray non-.md file, a subdirectory or a link is drift too
    # (WP1 round 2, review F5)
    odd = set()
    base = out / "rules"
    if base.is_dir():
        for p in sorted(base.rglob("*")):
            rel = "rules/" + str(p.relative_to(base))
            if p.is_symlink() or p.is_dir() or not p.is_file():
                odd.add(rel)
            else:
                have[rel] = p.read_bytes()
    for k in sorted(set(files) - set(have)):
        problems.append(f"missing: {k}")
    for k in sorted((set(have) - set(files)) | odd):
        problems.append(f"extra: {k}")
    for k in sorted(set(files) & set(have)):
        if files[k] != have[k]:
            problems.append(f"differs: {k}")
    lp = cfg / "layer_limits.json"
    if not lp.is_file():
        problems.append("missing: layer_limits.json")
    elif lp.read_bytes() != limits_bytes(info["limits"]):
        problems.append("differs: layer_limits.json (stale or hand-edited; it is derived)")
    # independent budget and coverage checks on the COMMITTED files (they equal the regenerated ones
    # when no drift is reported, and are reported separately so a breach is named)
    try:
        cat = json.loads(have.get("catalog.json", b"{}").decode("utf-8"))
        committed = json.loads(have.get("cards.json", b"{}").decode("utf-8"))["cards"]
    except (ValueError, KeyError):
        committed = []
        cat = {"anchors": []}
    cids = {c["id"] for c in committed}
    for a in cat.get("anchors", []):
        if a["id"] not in cids:
            problems.append(f"no card for {a['id']}")
    for c in committed:
        rp = out / "rules" / (gs_rule_name(c["id"]))
        ctext, snp = split_see_note(c["text"], c.get("see"))
        try:
            vp = snp or verbatim_problem(ctext, rp.read_text(encoding="utf-8"))
        except OSError:
            vp = "its rule file is unreadable"
        if vp:
            problems.append(f"card {c['id']} is not verbatim canon: {vp}")
        elif c.get("see") and not set(c["see"]) <= cids:
            problems.append(f"card {c['id']} 'see' names anchor(s) with no card: " + ", ".join(sorted(set(c["see"]) - cids)))
        elif not c.get("rev"):
            why = bad_shape(c["text"])
            if why:
                problems.append(f"card {c['id']} has a bad shape: {why}")
        else:
            op = override_problem(ctext)
            if op:
                problems.append(f"card {c['id']} (hand-reviewed) has a bad shape: {op}")
        n = len(c["text"].encode("utf-8"))
        if n > CARD_LONG_MAX:
            problems.append(f"card {c['id']} is {n} B, over {CARD_LONG_MAX} B")
        elif n > CARD_NORMAL_MAX and not c.get("long"):
            problems.append(f"card {c['id']} is {n} B with no recorded reason")
    l1 = len(have.get("index.md", b""))
    l0 = len(have.get("core.md", b""))
    if l0 > L0_BUDGET:
        problems.append(f"L0 is {l0} B, over {L0_BUDGET} B")
    if l0 + l1 > CORE_FORM_LIMIT:
        problems.append(f"core form is {l0 + l1} B, over {CORE_FORM_LIMIT} B")
    if l1 > L1_MAX:
        problems.append(f"L1 is {l1} B, over {L1_MAX} B")
    if lp.is_file():
        try:
            lim = json.loads(lp.read_text(encoding="utf-8"))
            if lim.get("l1_max_bytes", 0) < l1:
                problems.append(f"L1 {l1} B exceeds the limits file's l1_max_bytes {lim.get('l1_max_bytes')}")
            if lim.get("cards_form_limit_bytes", 0) > CARDS_FORM_HARD_CEILING:
                problems.append(f"layer_limits.json: cards_form_limit_bytes {lim.get('cards_form_limit_bytes')} is over the hard ceiling {CARDS_FORM_HARD_CEILING} B")
            if lim.get("cards_form_limit_bytes", 0) < info["measured"]:
                problems.append(f"cards form {info['measured']} B exceeds the limits file's {lim.get('cards_form_limit_bytes')} B")
        except ValueError:
            problems.append("layer_limits.json unreadable")
    longs = sum(1 for c in committed if c.get("long"))
    sizes = sorted(len(c["text"].encode("utf-8")) for c in committed)
    med = sizes[len(sizes) // 2] if sizes else 0
    print(f"anchors      : {info['anchors']}")
    print(f"L0 core      : {l0} B (limit {L0_BUDGET} B)")
    print(f"L1 index     : {l1} B (limit {L1_MAX} B)")
    print(f"core form    : {l0 + l1} B (limit {CORE_FORM_LIMIT} B)")
    print(f"cards        : {info['cards_b']} B in cards.json; card text median {med} B, max {sizes[-1] if sizes else 0} B, "
          f"over target {sum(1 for s in sizes if s > CARD_TARGET)}, long {longs}")
    print(f"cards form   : {info['measured']} B (L0 budget {L0_BUDGET} + L1 {l1} + cards {info['cards_b']}); "
          f"limit {info['limits']['cards_form_limit_bytes']} B; est tokens {-(-info['measured'] // 4)} (bytes/4, not a tokenizer)")
    if problems:
        print("check: FAIL", file=sys.stderr)
        for p in problems[:25]:
            print("  " + p, file=sys.stderr)
        return 1
    print(f"check: reproducible and complete ({len(files)} progressive file(s), {len(committed)} card(s))")
    return 0


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--write", action="store_true")
    g.add_argument("--check", action="store_true")
    ap.add_argument("--source", default=str(ROOT / "Constitution.md"))
    ap.add_argument("--out", default=str(ROOT / "progressive"))
    ap.add_argument("--config", default=str(ROOT / "config" / "context"))
    a = ap.parse_args(argv)
    src, out, cfg = Path(a.source), Path(a.out), Path(a.config)
    if a.write and (ROOT / "config" / "context" / "card_overrides.json").is_file() and not (cfg / "card_overrides.json").is_file() \
            and not (cfg / "group_triggers.json").is_file():
        cfg.mkdir(parents=True, exist_ok=True)
        (cfg / "card_overrides.json").write_bytes((ROOT / "config" / "context" / "card_overrides.json").read_bytes())
    if a.write and not (cfg / CORE_DATA).is_file() and (ROOT / "config" / "context" / CORE_DATA).is_file():
        cfg.mkdir(parents=True, exist_ok=True)
        (cfg / CORE_DATA).write_bytes((ROOT / "config" / "context" / CORE_DATA).read_bytes())
    if a.write and not (cfg / "group_triggers.json").is_file():
        # a fresh --config directory: seed the hand-edited input from the repository copy
        default = ROOT / "config" / "context" / "group_triggers.json"
        if default.is_file():
            cfg.mkdir(parents=True, exist_ok=True)
            (cfg / "group_triggers.json").write_bytes(default.read_bytes())
    try:
        return do_write(src, out, cfg) if a.write else do_check(src, out, cfg)
    except Fatal as e:
        print(f"FATAL: {e}", file=sys.stderr)
        return e.code


if __name__ == "__main__":
    sys.exit(main())
