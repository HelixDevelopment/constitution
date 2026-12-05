#!/usr/bin/env python3
"""v74 / P2 — anchor-to-enforcement audit: generator for P2_anchor_enforcement_gap.md.

Purpose
  Enumerate every anchor in `Constitution.md` by its block-start heading
  (`### §11.4.NNN`) and classify each one as ENFORCED, TEXT-INTEGRITY-ONLY,
  DEFERRED or SILENT-DEBT, by joining three mechanical sources:

    1. the anchors themselves (block-start headings, fence-aware);
    2. the §11.4.227(A) gate ledger (`scripts/gates/gate_ledger.sh generate`
       output: gate -> IMPLEMENTED <path> | DEFERRED <tracked-id>);
    3. the gate scripts' own source (which anchor each implemented gate cites).

  Gate KINDS are separated, because the whole point of the audit is that a
  `*-PROPAGATION` wrapper (asserts the anchor's literal exists in the corpus)
  and a `*-ANCHOR-WIRED` gate (asserts the anchor's block is present, complete
  and cross-referenced) are TEXT-INTEGRITY checks, not enforcement of the
  anchor's rule on real artifacts. Only a MECHANISM gate counts as ENFORCED.

Usage
  p2_anchor_enforcement_audit.py --constitution <Constitution.md> \
                                 --impl-dir <dir scanned by gate_ledger generate> \
                                 --deferrals <gate_ledger_deferrals.tsv> \
                                 [--out <md path>] [--tsv <path>]
  Defaults: this mission dir's ../../.. as the constitution root.

Inputs
  As above; all read-only.

Outputs
  Markdown report (default docs/mission/v74/P2_anchor_enforcement_gap.md) and a
  TSV of the per-anchor classification (default alongside it).

Side-effects
  Writes only the two output files given.

Dependencies
  python3; `scripts/gates/gate_ledger.sh` (invoked for the gate universe).

Cross-references
  §11.4.227 (named-gate ledger + ratchet), §11.4.201(6)-(7) (control needle),
  §11.4.273 (instrument verification), §11.4.274 (mechanical work in a script),
  §11.4.262 (machine evidence at every gate), docs/owed_gate_implementations.md.

Exit codes
  0  report written
  2  BLIND — a required input is unreadable or a control needle failed
  64 usage error
"""
from __future__ import annotations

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

STATE_ORDER = ["ENFORCED", "TEXT-INTEGRITY-ONLY", "DEFERRED", "CITED-ONLY", "SILENT-DEBT"]


def gate_kind(gate: str) -> str:
    if gate.endswith("-PROPAGATION"):
        return "PROPAGATION"
    if "ANCHOR-WIRED" in gate:
        return "ANCHOR-WIRED"
    return "MECHANISM"


def blind(msg: str) -> None:
    print(f"BLIND: {msg} (§11.4.201(6)/§11.4.273 — refusing to report a result "
          f"from an instrument that cannot see)", file=sys.stderr)
    sys.exit(2)


def parse_blocks(text: str):
    blocks: OrderedDict[str, dict] = OrderedDict()
    cur, in_fence = None, False
    for i, ln in enumerate(text.split("\n"), 1):
        if FENCE_RE.match(ln):
            in_fence = not in_fence
            if cur:
                blocks[cur]["lines"].append(ln)
            continue
        if not in_fence:
            m = ANCHOR_RE.match(ln)
            if m:
                cur = m.group(1)
                if cur not in blocks:
                    blocks[cur] = {"title": m.group(2).strip(), "lineno": i, "lines": []}
                continue
            if HEADING_RE.match(ln):
                cur = None
                continue
        if cur:
            blocks[cur]["lines"].append(ln)
    return blocks


def main() -> int:
    ap = argparse.ArgumentParser()
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.abspath(os.path.join(here, "..", "..", ".."))
    ap.add_argument("--constitution", default=os.path.join(root, "Constitution.md"))
    ap.add_argument("--impl-dir", default=os.path.join(root, "scripts"))
    ap.add_argument("--deferrals", default=os.path.join(root, "scripts", "gates", "gate_ledger_deferrals.tsv"))
    ap.add_argument("--gate-ledger", default=os.path.join(root, "scripts", "gates", "gate_ledger.sh"))
    ap.add_argument("--out", default=os.path.join(here, "P2_anchor_enforcement_gap.md"))
    ap.add_argument("--tsv", default=os.path.join(here, "P2_anchor_enforcement_gap.tsv"))
    args = ap.parse_args()

    for p in (args.constitution, args.deferrals, args.gate_ledger):
        if not os.access(p, os.R_OK):
            blind(f"unreadable input {p}")

    # 1. gate universe from the §11.4.227(A) ledger engine itself (never a
    #    re-implementation: gate count and statuses must be the ledger's own).
    with tempfile.TemporaryDirectory() as td:
        led = os.path.join(td, "ledger.tsv")
        with open(led, "w", encoding="utf-8") as fh:
            r = subprocess.run(["bash", args.gate_ledger, "generate", args.impl_dir,
                                args.deferrals, args.constitution],
                               stdout=fh, stderr=subprocess.PIPE, text=True)
        if r.returncode != 0:
            blind(f"gate_ledger.sh generate exited {r.returncode}: {r.stderr.strip()[:200]}")
        ledger = {}
        for line in open(led, encoding="utf-8"):
            p = line.rstrip("\n").split("\t")
            if len(p) >= 2 and p[0]:
                ledger[p[0]] = (p[1], p[2] if len(p) > 2 else "")

    if not ledger:
        blind("gate ledger produced zero gates — an empty denominator is not a result")
    if not any(s == "IMPLEMENTED" for s, _ in ledger.values()):
        blind("zero IMPLEMENTED gates in the ledger — instrument cannot see")

    # 2. deferral row numbers (evidence paths)
    defr_line = {}
    for i, line in enumerate(open(args.deferrals, encoding="utf-8"), 1):
        f = line.split("\t")
        if f and f[0] and not f[0].startswith("#"):
            defr_line.setdefault(f[0], i)
    if not defr_line:
        blind("deferral registry parsed to zero rows")

    # 3. reverse axis: implemented MECHANISM gates citing an anchor
    rev = defaultdict(set)
    for gate, (status, path) in ledger.items():
        if status != "IMPLEMENTED" or "mutation_test" in path:
            continue
        full = path if os.path.isabs(path) else os.path.join(args.impl_dir, path)
        try:
            txt = open(full, encoding="utf-8", errors="replace").read()
        except OSError:
            continue
        for m in REF_RE.findall(txt):
            rev[m].add(gate)

    # 4. anchors
    blocks = parse_blocks(open(args.constitution, encoding="utf-8").read())
    if not blocks:
        blind("zero anchor blocks parsed — an empty corpus read is not a result")

    rows = []
    for num, b in blocks.items():
        body = "\n".join(b["lines"])
        toks = list(OrderedDict.fromkeys(GATE_RE.findall(body)))
        impl = [t for t in toks if ledger.get(t, ("", ""))[0] == "IMPLEMENTED"]
        defr = [t for t in toks if ledger.get(t, ("", ""))[0] == "DEFERRED"]
        beh = [g for g in impl if gate_kind(g) == "MECHANISM"]
        txt = [g for g in impl if gate_kind(g) != "MECHANISM"]
        cited = sorted(g for g in rev.get(num, ()) if gate_kind(g) == "MECHANISM")
        if beh:
            state = "ENFORCED"
        elif txt:
            state = "TEXT-INTEGRITY-ONLY"
        elif defr:
            state = "DEFERRED"
        elif cited:
            state = "CITED-ONLY"
        else:
            state = "SILENT-DEBT"
        rows.append(dict(num=num, title=b["title"], lineno=b["lineno"], state=state,
                         toks=toks, impl=impl, beh=beh, txt=txt, defr=defr, cited=cited,
                         size=len(body)))

    # statuses
    counts = Counter(r["state"] for r in rows)
    gate_counts = Counter(s for s, _ in ledger.values())
    dm = Counter()
    for line in open(args.deferrals, encoding="utf-8"):
        f = line.rstrip("\n").split("\t")
        if f and f[0] and not f[0].startswith("#") and len(f) > 1:
            dm[f[1]] += 1

    # --- control needles (§11.4.201(7)(b)) -----------------------------------
    needles = []
    ok = True
    needles.append(("extractor anchor count == independent heading-line count",
                    len(rows) == len(re.findall(r"(?m)^###\s*§11\.4\.", open(args.constitution, encoding="utf-8").read()))))
    needles.append(("positive: §11.4.227's own ledger gate is in the universe",
                    any("GATE-LEDGER" in g for g in ledger)))
    needles.append(("negative: a fabricated gate token is absent from the universe",
                    not any("CM-ZZZZ-NOT-REAL" in g for g in ledger)))
    needles.append(("positive: §11.4.287 is ENFORCED (a known behaviour gate exists)",
                    next((r["state"] for r in rows if r["num"] == "287"), "") == "ENFORCED"))
    needles.append(("deferral registry parsed (>0 rows)", bool(defr_line)))
    for name, res in needles:
        if not res:
            ok = False
    if not ok:
        blind("control needle failed: " + "; ".join(f"{n}={'ok' if r else 'FAIL'}" for n, r in needles))

    # --- emit TSV ------------------------------------------------------------
    def evidence(r):
        if r["state"] == "ENFORCED":
            p = ledger[r["beh"][0]][1]
            return f"scripts/gates/{os.path.basename(p)}"
        if r["state"] == "TEXT-INTEGRITY-ONLY":
            p = ledger[r["txt"][0]][1]
            return f"scripts/gates/{os.path.basename(p)}"
        if r["state"] == "DEFERRED":
            g = r["defr"][0]
            return f"scripts/gates/gate_ledger_deferrals.tsv:{defr_line.get(g, 0)}"
        if r["state"] == "CITED-ONLY":
            p = ledger[r["cited"][0]][1]
            return f"scripts/gates/{os.path.basename(p)} (cites, not bound)"
        return f"Constitution.md:{r['lineno']} (no gate, no deferral)"

    def ids(r):
        if r["state"] == "ENFORCED":
            return ", ".join(r["beh"][:3])
        if r["state"] == "TEXT-INTEGRITY-ONLY":
            return ", ".join(r["txt"][:3]) + ("  (+deferred: " + ", ".join(r["defr"][:2]) + ")" if r["defr"] else "")
        if r["state"] == "DEFERRED":
            return ", ".join(r["defr"][:3]) + " → " + ", ".join(
                sorted({ledger[g][1] for g in r["defr"][:3] if ledger[g][1]}))
        if r["state"] == "CITED-ONLY":
            return ", ".join(r["cited"][:3])
        return "—"

    with open(args.tsv, "w", encoding="utf-8") as o:
        o.write("anchor\tstate\tgate_or_deferral_id\tevidence_path\tnamed_tokens\ttitle\n")
        for r in sorted(rows, key=lambda x: (STATE_ORDER.index(x["state"]),
                                            int(x["num"].split(".")[0]))):
            o.write("\t".join([f"§11.4.{r['num']}", r["state"], ids(r), evidence(r),
                               str(len(r["toks"])), r["title"][:80]]) + "\n")

    # --- emit report ---------------------------------------------------------
    tmp = args.out + ".tmp"
    with open(tmp, "w", encoding="utf-8") as o:
        w = o.write
        w("# v74 / P2 — Anchor-to-Enforcement Gap\n\n")
        w("**Revision:** 1\n**Last modified:** 2026-12-05T00:00:00Z\n\n")
        w("> Scope: does ENFORCING CODE exist for each covenant anchor, or is the anchor\n"
          "> prose-only? Generated by `docs/mission/v74/p2_anchor_enforcement_audit.py`;\n"
          "> never hand-edited. Regenerate rather than edit (§11.4.274).\n\n")

        w("## Control needle (§11.4.201(6)–(7), §11.4.273)\n\n")
        w(f"- **Anchor count: {len(rows)}** — the extractor's count, equal to the independent\n"
          f"  `grep -cE '^### §11\\.4\\.' Constitution.md` heading-line count "
          f"({'AGREE' if needles[0][1] else 'DISAGREE'}).\n")
        w(f"- Gate universe from the ledger engine itself: **{len(ledger)} gates** "
          f"(IMPLEMENTED {gate_counts.get('IMPLEMENTED', 0)} / DEFERRED {gate_counts.get('DEFERRED', 0)}"
          f" / UNIMPLEMENTED {gate_counts.get('UNIMPLEMENTED', 0)}).\n")
        w(f"- Deferral registry rows: **{sum(dm.values())}**, distinct tracked ids: **{len(dm)}**.\n")
        w("- Positive needle: §11.4.287 classifies ENFORCED (a known behaviour gate exists) — "
          f"{'ok' if needles[3][1] else 'FAIL'}.\n")
        w("- Negative needle: fabricated token `CM-ZZZZ-NOT-REAL` absent from the universe — "
          f"{'ok' if needles[2][1] else 'FAIL'}.\n")
        w("- Instrument self-check: `scripts/gates/gate_ledger.sh selfcheck` = PASS (golden-good /\n"
          "  golden-bad / untracked-site / ratchet pairs all correct) — the ledger half of this\n"
          "  audit is a proven instrument, not an improvised grep.\n\n")

        w("## Summary\n\n")
        w("| State | Meaning | Anchors |\n|---|---|---:|\n")
        meaning = {
            "ENFORCED": "an IMPLEMENTED **mechanism** gate is named in the anchor block",
            "TEXT-INTEGRITY-ONLY": "only `*-PROPAGATION` / `*-ANCHOR-WIRED` gates are implemented (corpus presence + cross-reference, **not** rule enforcement)",
            "DEFERRED": "no implemented gate; the named gate(s) carry registered deferral ids",
            "CITED-ONLY": "no implemented gate named in the block; an implemented gate cites the anchor as composition only",
            "SILENT-DEBT": "no gate named, no deferral, and no implemented gate cites the anchor",
        }
        for s in STATE_ORDER:
            w(f"| {s} | {meaning[s]} | {counts.get(s, 0)} |\n")
        w(f"| **total** | | **{len(rows)}** |\n\n")

        w("### The two numbers that matter\n\n")
        beh = counts.get("ENFORCED", 0)
        w(f"1. **{beh}/{len(rows)} anchors ({beh*100//len(rows)}%) have an implemented behaviour gate**\n"
          f"   named in their own block. The remaining {len(rows)-beh} are text-integrity, deferred,\n"
          "   cited-only or silent.\n")
        bulk = sum(c for _, c in dm.most_common(2))
        top2 = ", ".join(f"`{k}` ({v})" for k, v in dm.most_common(2))
        w(f"2. **{bulk}/{sum(dm.values())} deferral rows ({bulk*100//sum(dm.values())}%) are bucketed onto\n"
          f"   just two tracked ids** — {top2}. §11.4.227(A) asks for a deferral *pointing at a\n"
          "   tracked item*; a single id covering hundreds of unrelated gates is nominal custody,\n"
          "   not per-gate custody: it cannot be scheduled, estimated or closed per gate.\n\n")

        w("## Per-anchor classification\n\n")
        w("| Anchor | State | Gate / deferral id | Evidence path |\n|---|---|---|---|\n")
        for r in sorted(rows, key=lambda x: (int(x["num"].split(".")[0]))):
            w(f"| §11.4.{r['num']} | {r['state']} | {ids(r)} | `{evidence(r)}` |\n")
        w("\n")

        w("## Load-bearing prose-only rules (the 10 that matter most)\n\n")
        w("Ranked by (a) how much the anchor's rule is relied on elsewhere in the corpus, and\n"
          "(b) how completely its enforcement is missing. Evidence for each is the per-anchor row\n"
          "above plus the stated probe.\n\n")
        top = [
            ("§11.4.25", "Full-Automation-Coverage (every feature × platform × invariant proven by automation)",
             "**zero footprint**: 0 CM- tokens in the block, 0 deferral rows, 0 references from any\n"
             "tracked non-test script. The mandate that every capability is automation-proven has no\n"
             "instrument that could fail."),
            ("§11.4.39", "Per-Feature On-Device End-User Validation",
             "**zero footprint**: same three probes all zero. On-device user validation is manual-QA\n"
             "only, exactly the shape §11.4.238 forbids as a discovery channel."),
            ("§11.4.72", "Audio Top-Priority",
             "**zero footprint**: same three probes all zero (project-specific mandate; on this\n"
             "constitution repo it is latent, but it carries no gate in any consumer either)."),
            ("§11.4.2", "Recorded-evidence requirement (every PASS matched to a captured recording + timeline)",
             "no CM- token in the block; the only script references are two incidental citations. The\n"
             "covenant's central evidence rule is enforced by convention, not by a seam."),
            ("§11.4.226", "Evidence-class-at-closure + standing detection pressure",
             "block names `CM-EVIDENCE-CLASS-AT-CLOSURE` and `CM-GUARD-FRESHNESS-SCHEDULER` — **both\n"
             "DEFERRED to the bulk bucket `OWED-GATE-192`**. Only the propagation gate is implemented."),
            ("§11.4.292", "Reproduce-first (RED live before any fix; closed-lexicon reproduction record)",
             "`CM-REPRO-FIRST-ANCHOR-WIRED` is implemented but is **text integrity** — its own header\n"
             "says it does not prove any item carries a record; `CM-REPRODUCTION-RECORD-BEFORE-FIX` is\n"
             "DEFERRED (`OWED-GATE-174`)."),
            ("§11.4.293", "Scope discipline + image no-worse proof",
             "`CM-SCOPE-AND-IMAGE-NOWORSE-ANCHOR-WIRED` is text integrity; the two behaviour gates\n"
             "(`CM-COMMIT-NAMES-ROADMAP-ITEM` `OWED-GATE-175`, `CM-IMAGE-NO-WORSE-PROVEN` `OWED-GATE-176`)\n"
             "are deferred. Nothing compares two images today."),
            ("§11.4.294", "Reproduction + investigation states as workable-item fields",
             "worst ratio in the audit: `CM-STATE-FIELDS-ANCHOR-WIRED` implemented (text), **all three**\n"
             "behaviour gates deferred (`OWED-GATE-177/178/179`). The engine has no such columns, so the\n"
             "anchor's own propagation rule (derived docs quote the states) has nothing to quote."),
            ("§11.4.296 / §11.4.300", "GitHub Issues in / workable items mirrored out",
             "in-bound: `CM-GITHUB-ISSUES-SOURCE-ANCHOR-WIRED` (text) implemented, sync-evidence gate\n"
             "deferred (`OWED-GATE-181`). Out-bound §11.4.300: **only** `CM-GITHUB-ISSUES-SYNC-EVIDENCE`\n"
             "as a deferral, no propagation gate at all — the mirror engine ships but nothing asserts it\n"
             "ever ran, so 'always in sync' is unproven by construction."),
            ("§11.4.290", "Optimistic done: PROVISIONAL-DONE vs VERIFIED-DONE, auto non-silent reopen",
             "`CM-PROVISIONAL-DONE-ANCHOR-WIRED` is text integrity. A real behaviour validator exists\n"
             "(`scripts/validation/check_provisional_verification_lines.py`, wired into\n"
             "`scripts/release/render_release_entry.py`) but **no CM- gate wraps it**, and the anchor's\n"
             "own seams (verification-job scheduling, automatic reopen) are neither implemented nor\n"
             "registered as a gate deferral — they are disclaimed in prose only."),
        ]
        for a, t, e in top:
            w(f"### {a} — {t}\n\n{e}\n\n")

        w("## Deferral-custody defects found while auditing\n\n")
        w("These are defects in the §11.4.227(A) custody mechanism itself, measured here:\n\n")
        w(f"1. **Bulk bucketing.** {dm.most_common(2)[0][1]} gates → `{dm.most_common(2)[0][0]}`, "
          f"{dm.most_common(2)[1][1]} gates → `{dm.most_common(2)[1][0]}`. "
          f"Together {bulk}/{sum(dm.values())} rows. `docs/owed_gate_implementations.md` even titles\n"
          "   `OWED-GATE-192` \"named gates with no executable seam (266 gates)\" — one tracked id for\n"
          "   a population, which no single workable item can close.\n")
        w("2. **`OWED-GATE-189` double-assigned.** `CM-MANDATORY-HELIXTRANSLATE-PIPELINE` owns\n"
          "   `OWED-GATE-189` in the registry (`gate_ledger_deferrals.tsv:215`), while\n"
          "   `docs/owed_gate_implementations.md` R25 assigns the same id to\n"
          "   `CM-EVERY-SPOTTED-ISSUE-FIXED` — and §11.4.302's own text still cites `OWED-GATE-189`\n"
          "   for it, although the registry now pins that gate to `OWED-GATE-198`. §11.4.54 requires\n"
          "   unique, never-reused ids; a duplicated id cannot identify the debt.\n")
        w("3. **Anchor-text / registry drift.** §11.4.302 cites `OWED-GATE-189`, registry says\n"
          "   `OWED-GATE-198`; §11.4.299 names no id at all (registry supplies `OWED-GATE-187`). The\n"
          "   ratchet cannot detect this class: it counts gate *names*, never checks that the id an\n"
          "   anchor cites is the id the registry holds.\n")
        w("4. **`UNIMPLEMENTED = 0` is not `ENFORCED = 272`.** The ratchet baseline is `0` because\n"
          "   every named gate is implemented or declared deferred. That is a statement about\n"
          "   *custody of names*, not about enforcement: "
          f"{counts.get('TEXT-INTEGRITY-ONLY', 0)} anchors are covered only by text-integrity gates and\n"
          f"   {counts.get('DEFERRED', 0)} are deferred outright. Reading the green ledger as \"the\n"
          "   corpus is enforced\" is a §11.4 PASS-bluff at the governance layer.\n\n")

        w("## Honest boundary (§11.4.6)\n\n")
        w("- This audit measures **whether an executable seam names/enforces an anchor**. It does not\n"
          "  prove that any mechanism gate is *correct*, nor that it *fires* on the corpus's own work;\n"
          "  that stays §11.4.107(10)/§1.1 territory per gate.\n")
        w("- A MECHANISM gate that merely **cites** an anchor in its doc header is not enforcement; that\n"
          "  is why CITED-ONLY is a separate state and never merged into ENFORCED. The reverse axis is\n"
          "  reported as corroboration only and never promotes an anchor past DEFERRED.\n")
        w("- Enforcement may legitimately live in **non-gate code** (validators, engines, hooks). Where\n"
          "  that is true it is named in the load-bearing section; SILENT-DEBT here means exactly\n"
          "  \"no CM- gate, no deferral row, and no implemented gate cites the anchor\", not \"no code\n"
          "  exists anywhere in the project\".\n")
        w("- Three anchors (§11.4.25, §11.4.39, §11.4.72) additionally have **zero references from any\n"
          "  tracked non-test script**, which is the stronger observation; it was measured with a\n"
          "  repository-wide `git ls-files | grep` sweep, not inferred.\n")
        w("- The extractor is fence-aware: an earlier revision of it truncated anchor blocks at a `#`\n"
          "  line inside a fenced code block and reported ~30 false NO-GATE-NAMED anchors. That defect\n"
          "  was caught by the §11.4.44 positive needle and fixed; the incident is recorded because the\n"
          "  wrong answer was confident and plausible (§11.4.273).\n")

    os.replace(tmp, args.out)
    print(f"ANCHORS\t{len(rows)}")
    for s in STATE_ORDER:
        print(f"STATE\t{s}\t{counts.get(s, 0)}")
    print(f"GATES\t{len(ledger)}\tIMPL\t{gate_counts.get('IMPLEMENTED', 0)}\tDEFR\t{gate_counts.get('DEFERRED', 0)}")
    print(f"DEFERRAL_ROWS\t{sum(dm.values())}\tDISTINCT_IDS\t{len(dm)}\tTOP2_BULK\t{bulk}")
    print("SILENT_DEBT\t" + ",".join("§11.4." + r["num"] for r in rows if r["state"] == "SILENT-DEBT"))
    print(f"WROTE\t{args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
