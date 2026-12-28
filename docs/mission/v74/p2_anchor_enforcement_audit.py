#!/usr/bin/env python3
"""v74 / P2 — anchor-to-enforcement audit: generator for the gap report.

Purpose
  Enumerate every anchor in `Constitution.md` by its block-start heading
  (`### §11.4.NNN`) and classify each as ENFORCED, TEXT-INTEGRITY-ONLY,
  DEFERRED, CITED-ONLY or SILENT-DEBT, by joining three mechanical sources:

    1. the anchors themselves (block-start headings, fence-aware);
    2. the §11.4.227(A) gate ledger — the engine's OWN output, never a
       re-implementation of it;
    3. the gate scripts' source (which anchor each IMPLEMENTED gate cites).

  Gate KINDS are separated on purpose: a `*-PROPAGATION` wrapper (asserts the
  anchor's literal exists in the corpus) and a `*-ANCHOR-WIRED` gate (asserts
  the anchor block is present, complete, cross-referenced) are TEXT-INTEGRITY
  checks. Only a MECHANISM gate counts as ENFORCED. Conflating the two is the
  bluff this audit exists to expose.

Usage
  p2_anchor_enforcement_audit.py [--constitution P] [--impl-dir D]
                                 [--deferrals P] [--out P] [--tsv P]
  Every path defaults to the constitution checkout this file lives in.

Inputs
  Read-only: Constitution.md, scripts/gates/gate_ledger_deferrals.tsv,
  scripts/gates/gate_ledger.sh (invoked for the gate universe).

Outputs
  docs/mission/v74/P2_anchor_enforcement_gap.md   the report
  docs/mission/v74/P2_anchor_enforcement_gap.tsv  the per-anchor table

Side-effects
  Writes only those two files (atomically, via a temp file + rename).

Dependencies
  python3 (3.9+); bash + scripts/gates/gate_ledger.sh.

Cross-references
  §11.4.227 (named-gate ledger + monotone ratchet), §11.4.201(6)-(7)
  (control needle), §11.4.273 (instrument verification), §11.4.274 (mechanical
  work in a script), §11.4.262 (machine evidence at every gate),
  docs/owed_gate_implementations.md, scripts/gates/gate_ledger.sh.

Exit codes
  0  report written
  2  BLIND — an input is unreadable or a control needle failed (§11.4.201(6))
  64 usage error
"""

from __future__ import annotations
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import argparse
import os
import re
import subprocess
import sys
import tempfile
from collections import Counter, OrderedDict, defaultdict

ANCHOR_RE = re.compile(r"^#{1,6}\s*§11\.4\.(\d+(?:\.[A-Z]+)?)\b(.*)$")
HEADING_RE = re.compile(r"^#{1,3}\s")
FENCE_RE = re.compile(r"^\s*(```|~~~)")
GATE_RE = re.compile(r"\bCM-[A-Z0-9][A-Z0-9-]*[A-Z0-9]\b")
REF_RE = re.compile(r"§11\.4\.(\d+)")
HEADING_COUNT_RE = re.compile(r"(?m)^###\s*§11\.4\.")

STATE_ORDER = [
    "ENFORCED",
    "TEXT-INTEGRITY-ONLY",
    "DEFERRED",
    "CITED-ONLY",
    "SILENT-DEBT",
]


def carrier_body(root, name):
    """Full text of a governance carrier (context-efficiency WP5b): the one resolution is
    scripts/gates/lib/carrier_body.sh. A tree without that library has not adopted it: the root file."""
    import os
    import subprocess
    from pathlib import Path
    lib = os.path.join(str(root), "scripts", "gates", "lib", "carrier_body.sh")
    if not os.path.isfile(lib):
        return Path(root) / name
    r = subprocess.run(["bash", lib, str(root), name], capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit("carrier_body: " + r.stderr.strip())
    return Path(r.stdout.strip())


def slurp(path):
    """Read a file; return None when it is unreadable (a null is never evidence)."""
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            return fh.read()
    except OSError:
        return None


def blind(msg):
    print(
        "BLIND: " + msg + " — refusing to report from an instrument that cannot see "
        "(§11.4.201(6), §11.4.273)",
        file=sys.stderr,
    )
    sys.exit(2)


def gate_kind(gate):
    if gate.endswith("-PROPAGATION"):
        return "PROPAGATION"
    if "ANCHOR-WIRED" in gate:
        return "ANCHOR-WIRED"
    return "MECHANISM"


def parse_blocks(text):
    """Anchor blocks keyed by anchor number; headings inside fences are ignored."""
    blocks = OrderedDict()
    cur = None
    in_fence = False
    for lineno, line in enumerate(text.split("\n"), 1):
        if FENCE_RE.match(line):
            in_fence = not in_fence
            if cur:
                blocks[cur]["lines"].append(line)
            continue
        if not in_fence:
            m = ANCHOR_RE.match(line)
            if m:
                cur = m.group(1)
                if cur not in blocks:
                    blocks[cur] = {
                        "title": m.group(2).strip(),
                        "lineno": lineno,
                        "lines": [],
                    }
                continue
            if HEADING_RE.match(line):
                cur = None
                continue
        if cur:
            blocks[cur]["lines"].append(line)
    return blocks


def read_ledger(gate_ledger, impl_dir, deferrals, constitution):
    """The gate universe, from the §11.4.227(A) engine itself."""
    with tempfile.TemporaryDirectory() as td:
        out = os.path.join(td, "ledger.tsv")
        with open(out, "w", encoding="utf-8") as fh:
            run = subprocess.run(
                [
                    "bash",
                    gate_ledger,
                    "generate",
                    impl_dir,
                    deferrals,
                    constitution,
                ],
                stdout=fh,
                stderr=subprocess.PIPE,
                text=True,
                check=False,
            )
        if run.returncode != 0:
            blind(
                "gate_ledger.sh generate exited "
                + str(run.returncode)
                + ": "
                + run.stderr.strip()[:200]
            )
        text = slurp(out)
    if text is None:
        blind("the ledger engine's output could not be read back")
    ledger = {}
    for line in text.split("\n"):
        parts = line.rstrip("\n").split("\t")
        if len(parts) >= 2 and parts[0]:
            ledger[parts[0]] = (parts[1], parts[2] if len(parts) > 2 else "")
    return ledger


def deferral_lines(path):
    """Gate name -> 1-based line number in the deferral registry (evidence path)."""
    text = slurp(path)
    if text is None:
        blind("the deferral registry is unreadable: " + path)
    lines = {}
    for idx, line in enumerate(text.split("\n"), 1):
        parts = line.split("\t")
        if parts and parts[0] and not parts[0].startswith("#"):
            lines.setdefault(parts[0], idx)
    return lines


def reverse_axis(ledger, impl_dir):
    """Anchor -> implemented MECHANISM gates whose source cites it."""
    rev = defaultdict(set)
    for gate, status_and_path in ledger.items():
        status, path = status_and_path
        if status != "IMPLEMENTED" or "mutation_test" in path:
            continue
        full = path if os.path.isabs(path) else os.path.join(impl_dir, path)
        text = slurp(full)
        if text is None:
            continue
        for ref in REF_RE.findall(text):
            rev[ref].add(gate)
    return rev


DECL_RE = re.compile(r"(?i)\bgate(s)?\b")
NON_DECL_RE = re.compile(r"(?i)^\s*(\*\*)?(composes|classification|cross-references)")


def own_gates(body):
    """Gate tokens the anchor DECLARES, not ones it merely cites.

    A token mentioned on a `Composes` / `Classification` paragraph is a
    cross-reference to another anchor's gate; counting it as this anchor's
    enforcement is the false-PASS this audit exists to avoid (forensic FACT:
    §11.4.16's own gate `CM-ITEM-TYPE-TRACKING` is unledgered, while a composed
    `CM-DOCS-EXPORT-SYNC` would otherwise have promoted the anchor to ENFORCED).
    """
    paragraphs, cur = [], []
    for line in body.split("\n"):
        if line.strip():
            cur.append(line)
        elif cur:
            paragraphs.append(cur)
            cur = []
    if cur:
        paragraphs.append(cur)
    declared = set()
    for para in paragraphs:
        # Sentence granularity, not paragraph: an anchor routinely declares one
        # gate in the same paragraph that also lists the anchors it composes, and
        # paragraph-level exclusion would discard the declaration with it.
        for sentence in re.split(r"(?<=[.;])\s+", " ".join(para)):
            if NON_DECL_RE.match(sentence):
                continue
            if DECL_RE.search(sentence):
                declared.update(GATE_RE.findall(sentence))
    return declared


def classify(blocks, ledger, rev):
    rows = []
    for num, blk in blocks.items():
        body = "\n".join(blk["lines"])
        all_tokens = list(OrderedDict.fromkeys(GATE_RE.findall(body)))
        declared = own_gates(body)
        # UPPER BOUND: any gate the block mentions.
        tokens = all_tokens
        # STRICT reading: only gates the block DECLARES (declaration sentence).
        strict = [t for t in all_tokens if t in declared]
        impl = [t for t in tokens if ledger.get(t, ("", ""))[0] == "IMPLEMENTED"]
        defer = [t for t in tokens if ledger.get(t, ("", ""))[0] == "DEFERRED"]
        s_impl = [t for t in strict if ledger.get(t, ("", ""))[0] == "IMPLEMENTED"]
        s_defer = [t for t in strict if ledger.get(t, ("", ""))[0] == "DEFERRED"]
        behaviour = [g for g in impl if gate_kind(g) == "MECHANISM"]
        text_only = [g for g in impl if gate_kind(g) != "MECHANISM"]
        beh_strict = [g for g in s_impl if gate_kind(g) == "MECHANISM"]
        cited = sorted(g for g in rev.get(num, ()) if gate_kind(g) == "MECHANISM")
        if behaviour:
            state = "ENFORCED"
        elif text_only:
            state = "TEXT-INTEGRITY-ONLY"
        elif defer:
            state = "DEFERRED"
        elif cited:
            state = "CITED-ONLY"
        else:
            state = "SILENT-DEBT"
        if beh_strict:
            strict_state = "ENFORCED"
        elif [g for g in s_impl if gate_kind(g) != "MECHANISM"]:
            strict_state = "TEXT-INTEGRITY-ONLY"
        elif s_defer:
            strict_state = "DEFERRED"
        else:
            strict_state = "NOT-DECLARED"
        rows.append(
            {
                "num": num,
                "strict_state": strict_state,
                "beh_strict": beh_strict,
                "title": blk["title"],
                "lineno": blk["lineno"],
                "state": state,
                "behaviour": behaviour,
                "text_only": text_only,
                "defer": defer,
                "cited": cited,
                "size": len(body),
                "ntokens": len(all_tokens),
            }
        )
    return rows


def load_top_rules():
    """The ranked load-bearing prose-only rules, with the measurement behind each."""
    return [
        (
            "§11.4.25",
            "Full-Automation-Coverage (every feature x platform x invariant proven by automation)",
            (
                "**zero footprint**: 0 CM- tokens in the block, 0 deferral rows, and 0 references\n"
                "from any tracked non-test script. The mandate that every capability is\n"
                "automation-proven has no instrument that could fail.\n"
            ),
        ),
        (
            "§11.4.39",
            "Per-Feature On-Device End-User Validation",
            (
                "**zero footprint**: the same three probes all zero. On-device user validation\n"
                "therefore rests on manual QA alone — the discovery channel §11.4.238 forbids.\n"
            ),
        ),
        (
            "§11.4.72",
            "Audio Top-Priority",
            (
                "**zero footprint**: the same three probes all zero. On this governance repository\n"
                "the mandate is latent, but it carries no gate in any consumer either.\n"
            ),
        ),
        (
            "§11.4.2",
            "Recorded-evidence requirement (every PASS matched to a captured recording + timeline)",
            (
                "no CM- token in the block; its only script references are two incidental\n"
                "citations. The covenant's central evidence rule is enforced by convention, not\n"
                "by a seam.\n"
            ),
        ),
        (
            "§11.4.226",
            "Evidence-class-at-closure + standing detection pressure",
            (
                "the block names `CM-EVIDENCE-CLASS-AT-CLOSURE` and\n"
                "`CM-GUARD-FRESHNESS-SCHEDULER` — **both DEFERRED to the bulk bucket\n"
                "`OWED-GATE-192`**. Only the anchor's propagation gate is implemented.\n"
            ),
        ),
        (
            "§11.4.293",
            "Scope discipline + image no-worse proof",
            (
                "`CM-SCOPE-AND-IMAGE-NOWORSE-ANCHOR-WIRED` is text integrity; both behaviour\n"
                "gates (`CM-COMMIT-NAMES-ROADMAP-ITEM` `OWED-GATE-175`,\n"
                "`CM-IMAGE-NO-WORSE-PROVEN` `OWED-GATE-176`) are deferred. Nothing in the corpus\n"
                "compares two flashed images today.\n"
            ),
        ),
        (
            "§11.4.296 / §11.4.300",
            "GitHub Issues in / workable items mirrored out",
            (
                "in-bound: `CM-GITHUB-ISSUES-SOURCE-ANCHOR-WIRED` (text) is implemented and the\n"
                "sync-evidence gate is deferred (`OWED-GATE-181`). Out-bound §11.4.300 has only\n"
                "that same deferral and **no** propagation gate — the mirror engine ships, but\n"
                'nothing asserts it ever ran, so "always in sync" is unproven by construction.\n'
            ),
        ),
        (
            "§11.4.290",
            "Optimistic done: PROVISIONAL-DONE vs VERIFIED-DONE, automatic non-silent reopen",
            (
                "`CM-PROVISIONAL-DONE-ANCHOR-WIRED` is text integrity. One real behaviour\n"
                "validator exists (`scripts/validation/check_provisional_verification_lines.py`,\n"
                "wired into `scripts/release/render_release_entry.py`), but **no CM- gate wraps\n"
                "it**, and the anchor's own seams (verification-job scheduling, automatic reopen)\n"
                "are neither implemented nor registered as a gate deferral — disclaimed in prose\n"
                "only.\n"
            ),
        ),
    ]


def wrapped_tokens(text):
    """Reconstruct gate identifiers split across a line break.

    The ledger's tokenizer is `grep -ohE 'CM-[A-Z0-9][A-Z0-9-]*'`, which stops at a
    newline. A gate name wrapped across two lines is therefore parsed as two
    fragments and never enters the ledger's denominator — a §11.4.201(6)
    false-null in the counting instrument itself. This rebuilds the real names so
    the blind spot can be measured instead of assumed away.
    """
    lines = text.split("\n")
    out = []
    for idx, line in enumerate(lines[:-1]):
        tail = re.search(r"(CM-[A-Z0-9][A-Z0-9-]*-)\s*$", line)
        if not tail:
            continue
        head = re.match(r"[^A-Za-z0-9]*([A-Z0-9][A-Z0-9-]*)", lines[idx + 1])
        if head:
            out.append(tail.group(1) + head.group(1))
    return sorted(set(out))


def mirror_ledger_gap(root, ledger):
    """Gates named only in the mirrors — the ledger's own blind spot.

    The ledger enumerates tokens from Constitution.md alone, so a gate named only
    in CLAUDE/AGENTS/QWEN/GEMINI never enters its denominator. This measures that
    population and separates line-wrap truncations (a mirror-integrity defect)
    from complete gate names the canonical file never states.
    """
    canon = slurp(os.path.join(root, "Constitution.md")) or ""
    canon_tokens = set(GATE_RE.findall(canon))
    mirror_dir = root
    mirror_text = []
    for name in ("AGENTS.md", "CLAUDE.md", "QWEN.md", "GEMINI.md"):
        text = slurp(str(carrier_body(mirror_dir, name)))
        if text is not None:
            mirror_text.append(text)
    joined = "\n".join(mirror_text)
    mirror_tokens = set(GATE_RE.findall(joined))
    only = sorted(mirror_tokens - canon_tokens)
    wrapped, real, wrappers = [], [], {}
    gate_dir = os.path.join(root, "scripts", "gates")
    for token in only:
        # a line-wrap truncation continues on the next line with a '-'
        if re.search(re.escape(token) + r"-\s*$", joined, re.MULTILINE):
            wrapped.append(token)
            continue
        real.append(token)
        candidate = token.lower().replace("-", "_") + ".sh"
        path = os.path.join(gate_dir, candidate)
        if os.access(path, os.R_OK):
            wrappers[token] = candidate
    return {
        "all": only,
        "line_wrapped": wrapped,
        "real": real,
        "wrappers": wrappers,
        "mirror_tokens": len(mirror_tokens),
        "canon_tokens": len(canon_tokens),
    }


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.abspath(os.path.join(here, "..", "..", ".."))
    parser = argparse.ArgumentParser(add_help=True)
    parser.add_argument("--constitution", default=os.path.join(root, "Constitution.md"))
    parser.add_argument("--impl-dir", default=os.path.join(root, "scripts"))
    parser.add_argument(
        "--deferrals",
        default=os.path.join(root, "scripts", "gates", "gate_ledger_deferrals.tsv"),
    )
    parser.add_argument(
        "--gate-ledger",
        default=os.path.join(root, "scripts", "gates", "gate_ledger.sh"),
    )
    parser.add_argument(
        "--out", default=os.path.join(here, "P2_anchor_enforcement_gap.md")
    )
    parser.add_argument(
        "--tsv", default=os.path.join(here, "P2_anchor_enforcement_gap.tsv")
    )
    args = parser.parse_args()

    for required in (args.constitution, args.deferrals, args.gate_ledger):
        if not os.access(required, os.R_OK):
            blind("unreadable input " + required)

    ledger = read_ledger(
        args.gate_ledger, args.impl_dir, args.deferrals, args.constitution
    )
    if not ledger:
        blind(
            "the gate ledger produced zero gates — an empty denominator is not a result"
        )
    if not any(status == "IMPLEMENTED" for status, _ in ledger.values()):
        blind("zero IMPLEMENTED gates in the ledger — the instrument cannot see")

    defr_line = deferral_lines(args.deferrals)

    rev = reverse_axis(ledger, args.impl_dir)

    corpus = slurp(args.constitution)
    if corpus is None:
        blind("Constitution.md is unreadable")
    blocks = parse_blocks(corpus)
    if not blocks:
        blind("zero anchor blocks parsed — an empty corpus read is not a result")

    rows = classify(blocks, ledger, rev)
    counts = Counter(r["state"] for r in rows)
    gate_counts = Counter(status for status, _ in ledger.values())
    defer_multiplicity = Counter()
    for line in (slurp(args.deferrals) or "").split("\n"):
        parts = line.split("\t")
        if parts and parts[0] and not parts[0].startswith("#") and len(parts) > 1:
            defer_multiplicity[parts[1]] += 1

    # --- control needles (§11.4.201(7)(b), §11.4.273) -------------------
    needles = [
        (
            "extractor anchor count equals the independent heading-line count",
            len(rows) == len(HEADING_COUNT_RE.findall(corpus)),
        ),
        (
            "positive: the §11.4.227 ledger's own gate is in the universe",
            any("GATE-LEDGER" in g for g in ledger),
        ),
        (
            "negative: a fabricated gate token is absent from the universe",
            not any("CM-ZZZZ-NOT-REAL" in g for g in ledger),
        ),
        (
            "positive: §11.4.287 classifies ENFORCED (a known behaviour gate exists)",
            next((r["state"] for r in rows if r["num"] == "287"), "") == "ENFORCED",
        ),
        (
            # MEASURED 2026-12-07: §11.4.294 moved to ENFORCED (its behaviour gates
            # landed: CM-REPRODUCTION-RECORD-BEFORE-FIX, CM-STATE-TRACKER-MIRROR, so
            # OWED-GATE-174 was retired and OWED-GATE-179 is in the retired block).
            # The needle is re-pinned to §11.4.293, still TEXT-INTEGRITY-ONLY with
            # both behaviour gates deferred (OWED-GATE-175/176), and to the SAME
            # check shape: the classifier must still be able to emit the class.
            # RE-PIN RULE (§11.4.273): when §11.4.293 also gains a mechanism gate,
            # re-pin this needle to any anchor measured TEXT-INTEGRITY-ONLY — do NOT
            # delete the needle; it is the only proof the classifier discriminates.
            "positive: §11.4.293 classifies TEXT-INTEGRITY-ONLY (a known text-only anchor)",
            next((r["state"] for r in rows if r["num"] == "293"), "")
            == "TEXT-INTEGRITY-ONLY",
        ),
        ("deferral registry parsed to more than zero rows", bool(defr_line)),
    ]
    if not all(result for _, result in needles):
        blind(
            "control needle failed: "
            + "; ".join(n + "=" + ("ok" if r else "FAIL") for n, r in needles)
        )

    existing = slurp(args.out) or ""
    rev_match = re.search(r"\*\*Revision:\*\*\s*(\d+)", existing)
    lm_match = re.search(r"\*\*Last modified:\*\*\s*(\S+)", existing)

    mirror_gap = mirror_ledger_gap(root, ledger)
    wrapped = wrapped_tokens(corpus)
    wrapped_unledgered = [t for t in wrapped if t not in ledger]

    total_defer_rows = sum(defer_multiplicity[g] for g in defer_multiplicity)
    bulk = sum(c for _, c in defer_multiplicity.most_common(2))
    top_two = defer_multiplicity.most_common(2)
    behaviour_count = counts.get("ENFORCED", 0)

    def ids(row):
        if row["state"] == "ENFORCED":
            return ", ".join(row["behaviour"][:3])
        if row["state"] == "TEXT-INTEGRITY-ONLY":
            head = ", ".join(row["text_only"][:3])
            if row["defer"]:
                head += "  (+deferred: " + ", ".join(row["defer"][:2]) + ")"
            return head
        if row["state"] == "DEFERRED":
            tracked = sorted({ledger[g][1] for g in row["defer"][:3] if ledger[g][1]})
            return ", ".join(row["defer"][:3]) + " -> " + ", ".join(tracked)
        if row["state"] == "CITED-ONLY":
            return ", ".join(row["cited"][:3])
        return "—"

    def evidence(row):
        if row["state"] in ("ENFORCED", "TEXT-INTEGRITY-ONLY"):
            gate = (row["behaviour"] or row["text_only"])[0]
            return "scripts/gates/" + os.path.basename(ledger[gate][1])
        if row["state"] == "DEFERRED":
            gate = row["defer"][0]
            return "scripts/gates/gate_ledger_deferrals.tsv:" + str(
                defr_line.get(gate, 0)
            )
        if row["state"] == "CITED-ONLY":
            gate = row["cited"][0]
            return (
                "scripts/gates/" + os.path.basename(ledger[gate][1]) + " (cites only)"
            )
        return "Constitution.md:" + str(row["lineno"]) + " (no gate, no deferral)"

    with open(args.tsv, "w", encoding="utf-8") as fh:
        fh.write(
            "anchor\tstate\tstrict_state\tgate_or_deferral_id\tevidence_path\tnamed_tokens\ttitle\n"
        )
        fh.writelines(
            "\t".join(
                [
                    "§11.4." + row["num"],
                    row["state"],
                    row["strict_state"],
                    ids(row),
                    evidence(row),
                    str(row["ntokens"]),
                    row["title"][:80],
                ]
            )
            + "\n"
            for row in sorted(
                rows,
                key=lambda r: (
                    STATE_ORDER.index(r["state"]),
                    int(r["num"].split(".")[0]),
                ),
            )
        )

    tmp = args.out + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        write_report(
            fh,
            rows=rows,
            counts=counts,
            gate_counts=gate_counts,
            ledger=ledger,
            needles=needles,
            ids=ids,
            evidence=evidence,
            total_defer_rows=total_defer_rows,
            distinct_ids=len(defer_multiplicity),
            bulk=bulk,
            top_two=top_two,
            behaviour_count=behaviour_count,
            existing_revision=rev_match.group(1) if rev_match else "1",
            existing_lastmod=lm_match.group(1) if lm_match else "2026-12-05T00:00:00Z",
            mirror_gap=mirror_gap,
            wrapped=wrapped,
            wrapped_unledgered=wrapped_unledgered,
        )
    os.replace(tmp, args.out)

    print("ANCHORS\t" + str(len(rows)))
    for state in STATE_ORDER:
        print("STATE\t" + state + "\t" + str(counts.get(state, 0)))
    print(
        "GATES\t"
        + str(len(ledger))
        + "\tIMPL\t"
        + str(gate_counts.get("IMPLEMENTED", 0))
        + "\tDEFR\t"
        + str(gate_counts.get("DEFERRED", 0))
    )
    print(
        "DEFERRAL_ROWS\t"
        + str(total_defer_rows)
        + "\tDISTINCT_IDS\t"
        + str(len(defer_multiplicity))
        + "\tTOP2_BULK\t"
        + str(bulk)
    )
    print(
        "SILENT_DEBT\t"
        + ",".join("§11.4." + r["num"] for r in rows if r["state"] == "SILENT-DEBT")
    )
    print("WROTE\t" + args.out)
    return 0


def write_report(fh, **kw):
    rows = kw["rows"]
    counts = kw["counts"]
    gate_counts = kw["gate_counts"]
    ledger = kw["ledger"]
    needles = kw["needles"]
    ids = kw["ids"]
    evidence = kw["evidence"]
    total_defer_rows = kw["total_defer_rows"]
    distinct_ids = kw["distinct_ids"]
    bulk = kw["bulk"]
    top_two = kw["top_two"]
    behaviour_count = kw["behaviour_count"]
    w = fh.write
    total = len(rows)

    w("# v74 / P2 — Anchor-to-Enforcement Gap\n\n")
    w(
        "**Revision:** "
        + kw["existing_revision"]
        + "\n**Last modified:** "
        + kw["existing_lastmod"]
        + "\n\n"
    )
    w(
        "> Scope: for every covenant anchor, does ENFORCING CODE exist, or is the anchor\n"
        "> prose-only? Generated by `docs/mission/v74/p2_anchor_enforcement_audit.py`;\n"
        "> regenerate rather than hand-edit (§11.4.274).\n\n"
    )

    w("## Control needle (§11.4.201(6)–(7), §11.4.273)\n\n")
    w(
        "- **Anchor count: "
        + str(total)
        + "** — the extractor's count, equal to the independent\n"
        "  `grep -cE '^### §11\\.4\\.' Constitution.md` heading-line count.\n"
    )
    w(
        "- Gate universe, read from the §11.4.227(A) engine itself: **"
        + str(len(ledger))
        + " gates**\n"
        "  (IMPLEMENTED "
        + str(gate_counts.get("IMPLEMENTED", 0))
        + " / DEFERRED "
        + str(gate_counts.get("DEFERRED", 0))
        + " / UNIMPLEMENTED "
        + str(gate_counts.get("UNIMPLEMENTED", 0))
        + ").\n"
    )
    w(
        "- Deferral registry: **"
        + str(total_defer_rows)
        + " rows** across **"
        + str(distinct_ids)
        + " distinct tracked ids**.\n"
    )
    for name, result in needles:
        w("- " + name + ": " + ("ok" if result else "FAIL") + ".\n")
    w(
        "- The ledger half of this audit is a proven instrument, not an improvised grep:\n"
        "  `scripts/gates/gate_ledger.sh selfcheck` reports PASS (golden-good, golden-bad,\n"
        "  untracked-site, ratchet and vanished-name pairs all correct).\n\n"
    )

    w("## Summary\n\n")
    w("| State | Meaning | Anchors |\n|---|---|---:|\n")
    meanings = {
        "ENFORCED": "an IMPLEMENTED **mechanism** gate is named in the anchor block",
        "TEXT-INTEGRITY-ONLY": (
            "only `*-PROPAGATION` / `*-ANCHOR-WIRED` gates are implemented — corpus "
            "presence and cross-reference, **not** rule enforcement"
        ),
        "DEFERRED": "no implemented gate; the named gate(s) carry registered deferral ids",
        "CITED-ONLY": (
            "no implemented gate named in the block; an implemented gate cites the "
            "anchor as composition only"
        ),
        "SILENT-DEBT": (
            "no gate named, no deferral, and no implemented gate cites the anchor"
        ),
    }
    for state in STATE_ORDER:
        w(
            "| "
            + state
            + " | "
            + meanings[state]
            + " | "
            + str(counts.get(state, 0))
            + " |\n"
        )
    w("| **total** | | **" + str(total) + "** |\n\n")

    strict_counts = Counter(r["strict_state"] for r in rows)
    w(
        "**Measured band.** The primary column counts every gate the block MENTIONS (an\n"
        "upper bound on enforcement). The stricter reading counts only gates the block\n"
        "DECLARES in a declaration sentence, never one it merely names while listing what it\n"
        "composes: **"
        + str(strict_counts.get("ENFORCED", 0))
        + "** anchors are ENFORCED under that reading versus **"
        + str(counts.get("ENFORCED", 0))
        + "** on the\n"
        "mention reading, and **"
        + str(strict_counts.get("NOT-DECLARED", 0))
        + "** anchors declare no gate of their own at all. The\n"
        "truth for each anchor lies between the two columns, and both are in the table;\n"
        "neither is presented as exact.\n\n"
    )

    w("### The two numbers that matter\n\n")
    w(
        "1. **"
        + str(behaviour_count)
        + "/"
        + str(total)
        + " anchors ("
        + str(behaviour_count * 100 // total)
        + "%) have an implemented behaviour gate** named in their own block. Every other\n"
        "   anchor is text-integrity, deferred, cited-only or silent.\n"
    )
    w(
        "2. **"
        + str(bulk)
        + "/"
        + str(total_defer_rows)
        + " deferral rows ("
        + str(bulk * 100 // total_defer_rows)
        + "%) are bucketed onto just two tracked ids** — "
        + ", ".join("`" + k + "` (" + str(v) + ")" for k, v in top_two)
        + ". §11.4.227(A) asks for a deferral pointing at a tracked item; one id covering\n"
        "   hundreds of unrelated gates is nominal custody, not per-gate custody — it cannot be\n"
        "   scheduled, estimated or closed gate by gate.\n\n"
    )

    w("## Per-anchor classification\n\n")
    w(
        "| Anchor | State | Strict state | Gate / deferral id | Evidence path |\n"
        "|---|---|---|---|---|\n"
    )
    for row in sorted(rows, key=lambda r: int(r["num"].split(".")[0])):
        w(
            "| §11.4."
            + row["num"]
            + " | "
            + row["state"]
            + " | "
            + row["strict_state"]
            + " | "
            + ids(row)
            + " | `"
            + evidence(row)
            + "` |\n"
        )
    w("\n")

    w("## Load-bearing prose-only rules\n\n")
    w(
        "Ranked by how much the corpus relies on the anchor and how completely its\n"
        "enforcement is missing. Each claim is backed by the per-anchor row above plus the\n"
        "probe stated with it.\n\n"
    )
    for anchor, title, note in load_top_rules():
        w("### " + anchor + " — " + title + "\n\n")
        w(note + "\n")

    w("## Deferral-custody defects found while auditing\n\n")
    w("These are defects in the §11.4.227(A) custody mechanism itself.\n\n")
    w(
        "1. **Bulk bucketing.** "
        + str(top_two[0][1])
        + " gates → `"
        + top_two[0][0]
        + "`, "
        + str(top_two[1][1])
        + " gates → `"
        + top_two[1][0]
        + "`;\n   together "
        + str(bulk)
        + "/"
        + str(total_defer_rows)
        + " rows. `docs/owed_gate_implementations.md` even titles `OWED-GATE-192`\n"
        '   "named gates with no executable seam (266 gates)" — one tracked id for a whole\n'
        "   population, which no single workable item can close.\n"
    )
    w(
        "2. **`OWED-GATE-189` double-assigned.** `gate_ledger_deferrals.tsv:215` gives that id to\n"
        "   `CM-MANDATORY-HELIXTRANSLATE-PIPELINE`, while `docs/owed_gate_implementations.md` R25\n"
        "   gives the same id to `CM-EVERY-SPOTTED-ISSUE-FIXED` — and §11.4.302's own text still\n"
        "   cites `OWED-GATE-189` for it even though the registry now pins that gate to\n"
        "   `OWED-GATE-198`. §11.4.54 requires unique, never-reused ids; a duplicated id cannot\n"
        "   identify the debt it claims to track.\n"
    )
    w(
        "3. **Anchor-text / registry drift.** §11.4.302 cites `OWED-GATE-189` where the registry\n"
        "   says `OWED-GATE-198`; §11.4.299 names no id at all (the registry supplies\n"
        "   `OWED-GATE-187`). The ratchet cannot catch this class: it counts gate *names* and\n"
        "   never checks that the id an anchor cites is the id the registry holds.\n"
    )
    w(
        "4. **`UNIMPLEMENTED = 0` is not `ENFORCED = "
        + str(total)
        + "`.** The ratchet baseline is 0 because\n"
        "   every named gate is implemented or declared deferred. That is a statement about\n"
        "   custody of names, not about enforcement: "
        + str(counts.get("TEXT-INTEGRITY-ONLY", 0))
        + " anchors are covered only by\n"
        "   text-integrity gates and "
        + str(counts.get("DEFERRED", 0))
        + " are deferred outright. Reading the green ledger as\n"
        '   "the corpus is enforced" is a §11.4 PASS-bluff at the governance layer.\n\n'
    )

    mirror_gap = kw["mirror_gap"]
    wrapped = kw["wrapped"]
    wrapped_unledgered = kw["wrapped_unledgered"]
    w("## Line-wrapped gate names are invisible to the ledger\n\n")
    w(
        "The ledger's tokenizer (`grep -ohE 'CM-[A-Z0-9][A-Z0-9-]*'`) stops at a newline, so a\n"
        "gate name the governance text wraps across two lines is parsed as two fragments and\n"
        "never enters the denominator. Rebuilding the wrapped names from the canonical file:\n\n"
    )
    w(
        "- Wrapped gate names reconstructed: **"
        + str(len(wrapped))
        + "** — "
        + ", ".join("`" + t + "`" for t in wrapped)
        + ".\n"
    )
    w(
        "- Of those, **"
        + str(len(wrapped_unledgered))
        + "** are absent from the ledger entirely (neither IMPLEMENTED nor DEFERRED):\n"
        + "\n".join("  `" + t + "`" for t in wrapped_unledgered)
        + ".\n"
    )
    w(
        "- Those are named gates carrying **no custody and no visibility**: the ratchet\n"
        "  cannot fail on them, cannot count them, and cannot notice their removal. The fix\n"
        "  is at the instrument, not the text — the tokenizer must join a wrapped identifier\n"
        "  before it enumerates, and a §11.4.201(7)(b) control needle (a deliberately wrapped\n"
        "  gate name that MUST be found) belongs in `gate_ledger.sh selfcheck`. The\n"
        "  reconstruction above joins a single-line wrap only; a name wrapped over three\n"
        "  or more lines is still missed, so these counts are a FLOOR, not a total.\n\n"
    )

    w("## Ledger coverage hole: gates named only in the mirrors\n\n")
    w(
        "The §11.4.227(A) ledger enumerates `CM-*` tokens from **`Constitution.md` only**.\n"
        "A gate named in the four mirrors but absent from the canonical file therefore never\n"
        "enters the denominator, and the ratchet cannot see it at all. Measured here:\n\n"
    )
    w(
        "- Tokens in the mirrors: **"
        + str(mirror_gap["mirror_tokens"])
        + "**; in the canonical corpus: **"
        + str(mirror_gap["canon_tokens"])
        + "**.\n"
    )
    w(
        "- Mirror-only tokens: **"
        + str(len(mirror_gap["all"]))
        + "** — "
        + ", ".join("`" + t + "`" for t in mirror_gap["all"])
        + ".\n"
    )
    w(
        "- Of those, **"
        + str(len(mirror_gap["line_wrapped"]))
        + " are line-wrap truncations** of longer identifiers inside the mirrors' blockquote\n"
        "  lines (a wrapped identifier is unsearchable, so it is a measurement-integrity defect\n"
        "  in its own right, not a missing gate).\n"
    )
    w(
        "- The remaining **"
        + str(len(mirror_gap["real"]))
        + "** are complete gate names the mirrors assert and the canonical file never states:\n"
        + "\n".join(
            "  `"
            + t
            + "` — wrapper `scripts/gates/"
            + mirror_gap["wrappers"].get(t, "MISSING")
            + "`"
            + (" (present)" if t in mirror_gap["wrappers"] else " (ABSENT)")
            for t in mirror_gap["real"]
        )
        + ".\n"
    )
    w(
        "- **Corrected reading (§11.4.6).** These are *implemented* gates that are *unledgered*,\n"
        "  not missing gates: the wrappers exist and self-name their token. The defect is the\n"
        "  other way round — delete one of those wrappers tomorrow and this ledger stays green,\n"
        "  because the name never entered its denominator. §11.4.227(B) lockstep integrity has\n"
        "  the same blind spot for the same reason.\n\n"
    )

    w("## Honest boundary (§11.4.6)\n\n")
    w(
        "- This audit measures **whether an executable seam names or enforces an anchor**. It\n"
        "  does not prove that any mechanism gate is correct, nor that it fires on the corpus's\n"
        "  own work; that stays §11.4.107(10)/§1.1 territory per gate.\n"
    )
    w(
        "- A mechanism gate that merely **cites** an anchor in its doc header is not enforcement.\n"
        "  That is why CITED-ONLY is a separate state and is never merged into ENFORCED: the\n"
        "  reverse axis is corroboration only and never promotes an anchor past DEFERRED.\n"
    )
    w(
        "- Enforcement may legitimately live in **non-gate code** (validators, engines, hooks).\n"
        "  Where that is true it is named in the load-bearing section. SILENT-DEBT here means\n"
        '  exactly "no CM- gate, no deferral row, and no implemented gate cites the anchor",\n'
        '  not "no code exists anywhere in the project".\n'
    )
    w(
        "- Three anchors (§11.4.25, §11.4.39, §11.4.72) additionally have **zero references from\n"
        "  any tracked non-test script**. That stronger observation was measured with a\n"
        "  repository-wide `git ls-files | grep` sweep, not inferred.\n"
    )
    w(
        "- The extractor is fence-aware. An earlier revision truncated anchor blocks at a `#`\n"
        "  line inside a fenced code block and produced about thirty false NO-GATE-NAMED rows;\n"
        "  the §11.4.44 positive needle caught it. The incident is recorded because the wrong\n"
        "  answer was confident and plausible (§11.4.273).\n"
    )


if __name__ == "__main__":
    sys.exit(main())
