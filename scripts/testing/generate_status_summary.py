#!/usr/bin/env python3
"""generate_status_summary.py -- the ENGINE behind scripts/testing/generate_status_summary.sh (section 11.4.56).

Purpose
-------
Section 11.4.56 requires, for EVERY ``docs/<domain>/<integration>/Status.md``, a companion
``Status_Summary.md`` in a TWO-AUDIENCE format:

  * **Page 1 — for the domain team.** Plain language. What this record is, where things stand, what
    works, what went wrong, what needs a person. NO section-sign references, NO gate names, NO commit
    hashes, NO repository paths -- those are the things that make an engineer's ledger unreadable to
    the team that owns the system.
  * **Page 2 — for software engineers.** The section references found, the gate names, the commit
    hashes, the evidence paths, the per-section inventory and the generator's own derivation
    provenance.

The two pages must be GENUINELY DIFFERENT DOCUMENTS, not one document with two headings: Page 1 is
built from sentences the engine composes out of the facts it read, and its text is post-conditioned to
contain none of the Page 2 vocabulary. Content is derived from the SPECIFIC ``Status.md`` -- the
artefact records the derivation so a reader can audit every sentence.

Before this landed, ``docs/qa/mandated_artefact_audit_2026-12-05/AUDIT.md`` (section F1, row
``§11.4.56``) recorded the mandated path as a SILENT GAP, and the composite parity gate
``CM-DOCS-COMPOSITE-SYNC`` carried a WARN explaining that a stale ``Status_Summary.md`` could not be
regenerated because "no in-tree §11.4.56 generator" existed. That WARN becomes a FAIL now: the
remedy exists.

Usage
-----
    generate_status_summary.py <Status.md path> [--write | --check] [--export | --no-export]
                               [--audience NAME] [--root DIR] [--quiet]

    <Status.md path>  the source document (required; no globbing, no default).
    --write           (default) write ``Status_Summary.md`` beside it and bump 11.4.44 header fields.
    --check           write nothing; exit 1 when the committed summary is absent or stale.
    --export          also regenerate the ``.html`` + ``.pdf`` siblings (default when the formats
                      switch is ON; announced SKIP when it is OFF -- never a silent absence).
    --no-export       skip the format legs entirely (a pure Markdown regeneration).
    --audience NAME   the Page 1 audience label (default: derived from the document's directory).
    --root            project root (default: two levels above ``Status.md``'s directory).

Inputs
------
The source ``Status.md`` (its H1, its header table, its ``## `` sections, its markdown tables and its
dated event headings), an optional hand-curated ``## Plain-language summary`` section (used VERBATIM
for Page 1 when present, so curation is preserved rather than overwritten), and
``scripts/testing/export_docs_formats.sh`` + pandoc/weasyprint for the format legs.

Outputs
-------
``<dir>/Status_Summary.md`` with the section 11.4.44 header (``**Revision:**`` /
``**Last modified:**``, monotonic, bumped only on a real content change) and, when the formats switch
is ON, ``Status_Summary.html`` + ``Status_Summary.pdf`` beside it.

Side-effects
------------
Writes the summary (and the two siblings when exporting). Never edits ``Status.md``, never commits,
never touches the database.

Dependencies
------------
python3 >= 3.9, bash (for the exporter), pandoc + weasyprint for the format legs. Imports the sibling
``generate_summaries.py`` by absolute path (the ONE section 11.4.44 header implementation and the
deterministic timestamp), so it also loads under ``python3 -I``.

Cross-references
----------------
Constitution.md section 11.4.56 (this engine's mandate), 11.4.45 (Status.md), 11.4.44 (revision
header), 11.4.12 / 11.4.53 (the sibling summaries' discipline), 11.4.60 (the composite parity gate),
11.4.106 (docs chain), 11.4.222 / 11.4.6 (a degenerate export is refused, never installed), 1.1
(paired mutation: tests/testing/test_generate_status_summary.sh);
scripts/testing/generate_status_summary.sh (the mandated entry point),
scripts/testing/export_docs_formats.sh (the ONE exporter), scripts/gates/cm_docs_composite_sync.sh
(the gate whose Status_Summary leg this closes), docs/scripts/generate_status_summary.md (the guide).
"""

from __future__ import annotations

import argparse
import contextlib
import hashlib
import importlib.util
import os
import re
import subprocess
import sys

H1_FALLBACK = "Status summary"
PLAIN_SECTION_RE = re.compile(r"^##[ \t]+Plain-language summary[ \t]*$", re.IGNORECASE)
EVENT_HEADING_RE = re.compile(r"^##[ \t]+(?P<stamp>20\d{2}-\d{2}-\d{2}[T0-9:.Z+-]*)[ \t]*[—-]?[ \t]*(?P<rest>.*)$")
HEADER_ROW_RE = re.compile(r"^\|[ \t]*(?P<key>[A-Za-z][A-Za-z /-]{1,40})[ \t]*\|[ \t]*(?P<value>.*?)[ \t]*\|[ \t]*$")
ANCHOR_RE = re.compile(r"§[ \t]?(?:\d+(?:\.\d+)+(?:\([A-Za-z0-9]+\))?|\d+)")
# The one CM-* name boundary of scripts/lib/gate_name_boundary.sh (both sides, and a printf escape `\t` `\n` `\r` before
# a name), written out because this file is also run as a lone copy; scripts/fastcycle/tests/test_gate_token_boundary.sh pins them equal.
GATE_RE = re.compile(
    r"(?:(?<![A-Za-z0-9_-])|(?<=\\[nrt]))CM-[A-Z0-9]+(?:-[A-Z0-9]+)*(?![A-Za-z0-9_]|-[A-Za-z0-9_-])"
)
COMMIT_RE = re.compile(r"\b[0-9a-f]{7,40}\b")
PATH_RE = re.compile(r"\b(?:docs|scripts|tests|config|constitution)/[A-Za-z0-9._/-]+\b")
TICK_RE = re.compile(r"`([^`]+)`")
TABLE_SEP_RE = re.compile(r"^\|[\s:|-]+\|$")
OUTCOME_WORDS = (
    # ORDER MATTERS: a title like "codegraph update FAILED" carries BOTH "update" and "FAILED", and
    # the failure is the fact a reader needs, so the failure classes are tested before the routine
    # ones. (Measured on this repository's own ledger: the reverse order reported 0 failures where
    # the record holds 8.)
    ("failed", ("FAILED", "failed", "FAIL")),
    ("rolled back", ("rolled back", "rollback", "rolled")),
    ("verified", ("PASS", "verified", "GREEN")),
    ("no-op", ("no-op",)),
    ("updated", ("updated", "update ")),
)

# Words that belong ONLY to the engineering page. Page 1 is refused (exit 4) if any of them survives
# its post-conditioning: a summary whose first page carries them is one document with two headings.
PAGE1_FORBIDDEN_RE = re.compile(
    r"§[ \t]?\d|CM-[A-Z0-9]|\b[0-9a-f]{7,40}\b|\b(?:docs|scripts|tests|config)/|`"
)


class Fatal(Exception):
    """Prints and exits with the given code."""

    def __init__(self, code: int, message: str) -> None:
        super().__init__(message)
        self.code = code


EXIT_OK = 0
EXIT_STALE = 1
EXIT_USAGE = 2
EXIT_EXPORT_SKIPPED = 3
EXIT_INTERNAL = 4


def _load_sibling(name: str):
    here = os.path.dirname(os.path.abspath(__file__))
    path = os.path.join(here, f"{name}.py")
    if not os.path.isfile(path):
        raise Fatal(EXIT_INTERNAL, f"sibling module missing: {path}")
    spec = importlib.util.spec_from_file_location(f"_helix_{name}", path)
    if spec is None or spec.loader is None:  # pragma: no cover - defensive
        raise Fatal(EXIT_INTERNAL, f"cannot load sibling module: {path}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


_GS = _load_sibling("generate_summaries")


def out(msg: str) -> None:
    sys.stdout.write(msg + "\n")


def err(msg: str) -> None:
    sys.stderr.write(msg + "\n")


# ── reading the source document ────────────────────────────────────────────────────────────────
def parse(status_text: str) -> dict:
    """Read one Status.md into the fact set both pages are derived from."""
    h1, body, revision, last_modified = _GS.split_doc(status_text)
    lines = body.split("\n")

    header: dict = {}
    for line in lines:
        m = HEADER_ROW_RE.match(line)
        if m:
            key = m.group("key").strip()
            if key.lower() in ("field",) or key in header:
                continue
            header[key] = m.group("value").strip()

    sections: list[dict] = []
    current: dict | None = None
    plain_lines: list[str] | None = None
    for line in lines:
        if line.startswith("## "):
            if PLAIN_SECTION_RE.match(line):
                current = {"heading": line, "lines": [], "plain": True}
                plain_lines = current["lines"]
            else:
                current = {"heading": line, "lines": [], "plain": False}
            sections.append(current)
            continue
        if current is not None:
            current["lines"].append(line)

    events: list[dict] = []
    for sec in sections:
        m = EVENT_HEADING_RE.match(sec["heading"])
        if not m:
            continue
        title = m.group("rest") or sec["heading"].lstrip("# ").strip()
        events.append({"stamp": m.group("stamp").rstrip("—- ").strip(), "title": title,
                       "body": sec["lines"]})

    tables: list[dict] = []
    if any(TABLE_SEP_RE.match(line) for line in lines):
        block: list[str] = []
        for line in lines + [""]:
            if line.startswith("|"):
                block.append(line)
                continue
            if len(block) >= 3:
                head = block[0]
                rows = [r for r in block[2:] if not TABLE_SEP_RE.match(r)]
                cells: dict = {}
                for row in rows:
                    parts = [c.strip() for c in row.strip("|").split("|")]
                    if parts:
                        for value in parts:
                            for word in ("PASS", "FAIL", "PENDING", "CREATED", "CONFIGURED",
                                         "TBD", "TODO"):
                                if value.upper().startswith(word):
                                    cells[word] = cells.get(word, 0) + 1
                tables.append({"header": head, "rows": len(rows), "cells": cells})
            block = []

    text = body
    inventory = {
        "sections": len(sections),
        "tables": len(tables),
        "table_rows": sum(t["rows"] for t in tables),
        "events": len(events),
        "anchors": sorted(set(ANCHOR_RE.findall(text))),
        "gates": sorted(set(GATE_RE.findall(text))),
        "commits": sorted({c for c in COMMIT_RE.findall(text) if not c.isdigit()}),
        "paths": sorted(set(PATH_RE.findall(text))),
        "ticks": sorted(set(TICK_RE.findall(text))),
        "words": len(text.split()),
    }
    return {
        "h1": h1.lstrip("# ").strip(),
        "revision": revision
        if revision is not None
        else _int_or_none(str(header.get("Revision", ""))),
        "last_modified": last_modified
        or (f"**Last modified:** {header['Last modified']}" if header.get("Last modified") else None),
        "header": header,
        "sections": sections,
        "events": events,
        "tables": tables,
        "inventory": inventory,
        "plain": "\n".join(plain_lines).strip() if plain_lines is not None else "",
        "digest": hashlib.sha256(body.encode("utf-8")).hexdigest()[:16],
    }


def _int_or_none(value: str) -> int | None:
    if not re.match(r"^\s*\d+\s*$", value or ""):
        return None
    try:
        return int(value.strip())
    except ValueError:  # pragma: no cover - the regex above already excludes this
        return None


# ── Page 1: for the domain team, in plain language ────────────────────────────────────────────
def _plain(text: str) -> str:
    """Strip the engineering vocabulary out of a fragment of source prose."""
    text = TICK_RE.sub(lambda m: m.group(1), text)
    text = ANCHOR_RE.sub("", text)
    text = GATE_RE.sub("", text)
    text = PATH_RE.sub("", text)
    text = COMMIT_RE.sub("", text)
    text = re.sub(r"\([^)]*\)", "", text)
    text = re.sub(r"\s{2,}", " ", text)
    text = re.sub(r"\s+([,.;:])", r"\1", text)
    return text.strip(" -,;:")


def _event_class(title: str) -> str:
    low = title.lower()
    for name, needles in OUTCOME_WORDS:
        if any(n.lower() in low for n in needles):
            return name
    return "recorded"


def _short_date(stamp: str) -> str:
    m = re.match(r"^(\d{4}-\d{2}-\d{2})", stamp or "")
    return m.group(1) if m else (stamp or "an unrecorded date")


def page_one(doc: dict, audience: str, source_name: str) -> str:
    inv = doc["inventory"]
    events = doc["events"]
    lines: list[str] = [f"## Page 1 — for the {audience} team", ""]

    lines.append(
        f"**What this page is.** A plain-language digest of the {audience} status record. It is "
        "generated from that record each time the record changes, so it never describes a state "
        "the record does not hold. The record itself is the place to look when you need the detail "
        "behind any sentence here; this page deliberately carries none of the engineering detail "
        "that makes the record hard to read."
    )
    lines.append("")

    if doc["plain"]:
        lines.append("**In the words of the record's own author.**")
        lines.append("")
        lines.extend(doc["plain"].split("\n"))
        lines.append("")

    if events:
        first, last = events[0], events[-1]
        classes: dict = {}
        for e in events:
            classes[_event_class(e["title"])] = classes.get(_event_class(e["title"]), 0) + 1
        lines.append(
            f"**Where things stand.** The record holds {len(events)} dated entries, from "
            f"{_short_date(first['stamp'])} to {_short_date(last['stamp'])}. The most recent one, on "
            f"{_short_date(last['stamp'])}, reads: {_plain(last['title']) or 'an untitled entry'}."
        )
        lines.append("")
        if classes:
            tally = ", ".join(
                f"{count} {name}" for name, count in sorted(classes.items(), key=lambda kv: -kv[1])
            )
            lines.append(f"**How it has gone.** Across those entries: {tally}.")
            lines.append("")
        bad = [e for e in events if _event_class(e["title"]) in ("failed", "rolled back")]
        if bad:
            verb = "entry records" if len(bad) == 1 else "entries record"
            lines.append(
                f"**What went wrong.** {len(bad)} {verb} a failure or a rollback. The most recent:"
            )
            for e in bad[-3:]:
                lines.append(f"- {_short_date(e['stamp'])} — {_plain(e['title'])}")
            lines.append(
                "  Each of those was caught and reported by the tool itself; the record is the proof "
                "that the failure was seen rather than passed over."
            )
        else:
            lines.append(
                "**What went wrong.** No entry records a failure or a rollback. That is a statement "
                "about what the record contains, not a guarantee that nothing can go wrong."
            )
        lines.append("")
        if len(events) >= 2:
            lines.append(
                f"**How often it is looked at.** The entries span "
                f"{len({e['stamp'][:10] for e in events})} distinct day(s); the last entry is from "
                f"{_short_date(last['stamp'])}."
            )
            lines.append("")
    else:
        lines.append(
            "**Where things stand.** The record carries no dated entries yet, so there is nothing to "
            "summarise on this page beyond the description above."
        )
        lines.append("")

    status = doc["header"].get("Status", "").strip()
    pending = sum(
        t["cells"].get("PENDING", 0) + t["cells"].get("TODO", 0) + t["cells"].get("TBD", 0)
        for t in doc["tables"]
    )
    lines.append("**What needs a person.**")
    if pending:
        lines.append(
            f"- {pending} row(s) of the record's tables are marked as pending or undecided. "
            "Someone has to decide them; the record will not settle by itself."
        )
    if status and status.lower() not in ("active", "ok", "green", "done"):
        lines.append(f"- The record's own overall state reads: {_plain(status)}.")
    if not pending and (not status or status.lower() in ("active", "ok", "green", "done")):
        lines.append("- Nothing in the record is marked as waiting on a person.")
    if doc["tables"]:
        lines.append(
            f"- The record keeps {len(doc['tables'])} table(s) with {inv['table_rows']} row(s) in "
            "total; check the ones marked pending or undecided."
        )
    lines.append("")
    lines.append(
        "**What this page does not tell you.** It never claims a check was run or passed: it reports "
        "what the record says, and the record itself carries the evidence. If a number here matters "
        "for a decision, read the entry behind it first."
    )
    lines.append("")
    return "\n".join(lines)


# ── Page 2: for software engineers ────────────────────────────────────────────────────────────
def page_two(doc: dict, source_rel: str, summary_rel: str, audience: str) -> str:
    inv = doc["inventory"]
    lines: list[str] = ["## Page 2 — for software engineers", ""]
    lines.append(
        f"Generated by `scripts/testing/generate_status_summary.sh` from `{source_rel}` "
        f"(body sha256 prefix `{doc['digest']}`). Source revision "
        f"{doc['revision'] if doc['revision'] is not None else 'absent'}, source "
        f"`Last modified` {_plain(doc['last_modified'] or '**Last modified:** absent')}. "
        f"Audience label for page 1: `{audience}`."
    )
    lines.append("")
    lines.append("| Property | Value |")
    lines.append("|---|---|")
    for key in sorted(doc["header"]):
        value = doc["header"][key]
        if key.lower() in ("revision", "last modified"):
            continue
        lines.append(f"| {key} | {value.replace('|', '/')} |")
    lines.append("")
    lines.append(
        f"Derivation inventory: {inv['sections']} `## ` section(s), {inv['tables']} table(s) "
        f"({inv['table_rows']} row(s)), {inv['events']} dated event heading(s), {inv['words']} "
        "body word(s)."
    )
    lines.append("")

    if doc["events"]:
        lines.append("### Event ledger")
        lines.append("")
        lines.append("| Event date | Class | Title (verbatim) |")
        lines.append("|---|---|---|")
        for e in doc["events"]:
            title = e["title"].replace("|", "/")
            lines.append(f"| {e['stamp']} | `{_event_class(e['title'])}` | {title} |")
        lines.append("")
        last = doc["events"][-1]
        lines.append(f"Latest event body (`{last['stamp']}`), verbatim:")
        lines.append("")
        for line in last["body"]:
            if line.strip():
                lines.append(line if line.startswith(("-", "|", "#")) else f"    {line}")
        lines.append("")

    if doc["tables"]:
        lines.append("### Tables")
        lines.append("")
        for t in doc["tables"]:
            cells = ", ".join(f"{k}={v}" for k, v in sorted(t["cells"].items())) or "no verdict cells"
            lines.append(f"- `{t['header'].strip('| ')[:90]}` — {t['rows']} row(s); {cells}")
        lines.append("")

    for label, key in (
        ("Constitution anchors referenced by the source", "anchors"),
        ("Gate names referenced by the source", "gates"),
        ("Commit hashes present in the source", "commits"),
        ("Repository paths cited as evidence", "paths"),
    ):
        values = inv[key]
        lines.append(f"### {label}")
        lines.append("")
        if values:
            for v in values:
                lines.append(f"- `{v}`")
        else:
            lines.append("- none in the source")
        lines.append("")

    lines.append("### Provenance of this document")
    lines.append("")
    lines.append(f"- written by `scripts/testing/generate_status_summary.sh` to `{summary_rel}`")
    lines.append(f"- source body digest `{doc['digest']}` (sha256, first 16 hex)")
    lines.append(
        "- page 1 is refused by the generator itself if any `§`-reference, gate name, commit hash or "
        "repository path survives in it (that would make the two pages one document)"
    )
    lines.append(f"- page 1 audience `{audience}`, page 2 audience `software engineers`")
    lines.append("")
    return "\n".join(lines)


# ── assembly ─────────────────────────────────────────────────────────────────────────────────
def audience_for(status_path: str, override: str, source_h1: str = "") -> str:
    """The page 1 audience label.

    Derived, never invented: the source's own directory name, re-spelled the way the source H1 spells
    it when the H1 uses that word (directory `codegraph`, H1 `CodeGraph — Status` -> `CodeGraph`).
    `--audience` overrides. A label is never a claim about who reads the page, only the word the page
    addresses, so a wrong-looking label is a cosmetic defect the operator fixes with one flag.
    """
    if override:
        return override
    parent = os.path.basename(os.path.dirname(os.path.abspath(status_path))) or "domain"
    for word in re.findall(r"[A-Za-z][A-Za-z0-9]*", source_h1 or ""):
        if word.lower() == parent.replace("-", "").replace("_", "").lower():
            return word
    words = re.split(r"[-_]+|\s+", parent)
    return " ".join(w if w.isupper() or not w else w.capitalize() for w in words if w)


def _read(path: str) -> str:
    try:
        with open(path, encoding="utf-8") as fh:
            return fh.read()
    except OSError as exc:
        raise Fatal(EXIT_USAGE, f"cannot read {path}: {exc}") from exc


def _write(path: str, text: str) -> None:
    try:
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(text)
    except OSError as exc:
        raise Fatal(EXIT_USAGE, f"cannot write {path}: {exc}") from exc


def _source_h1(status_text: str) -> str:
    for line in status_text.split("\n"):
        if line.startswith("# "):
            return line.lstrip("# ").strip()
    return ""


def render(status_path: str, status_text: str, audience: str, summary_rel: str,
           source_rel: str) -> tuple[str, str, dict]:
    doc = parse(status_text)
    title = re.sub(r"\s*[—-]\s*Status\s*$", "", doc["h1"] or H1_FALLBACK).strip()
    h1 = f"# {title} — Status Summary"
    p1 = page_one(doc, audience, os.path.basename(status_path))
    p2 = page_two(doc, source_rel, summary_rel, audience)
    body = f"{p1}\n{p2}"
    leak = PAGE1_FORBIDDEN_RE.search(p1)
    if leak:
        raise Fatal(
            EXIT_INTERNAL,
            "the generated page 1 still carries engineering vocabulary ("
            f"{leak.group(0)!r}); refusing to write a summary whose two pages are one document",
        )
    return h1, body, doc


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(add_help=True, description="Status_Summary generator (11.4.56)")
    ap.add_argument("status", nargs="?", default="", help="path to a Status.md")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--write", action="store_true")
    ap.add_argument("--export", dest="export", action="store_true", default=None)
    ap.add_argument("--no-export", dest="export", action="store_false")
    ap.add_argument("--audience", default="")
    ap.add_argument("--root", default="")
    ap.add_argument("--quiet", action="store_true")
    args = ap.parse_args(argv)

    if not args.status:
        raise Fatal(EXIT_USAGE, "a Status.md path is required")
    status_path = os.path.realpath(args.status)
    if not os.path.isfile(status_path):
        raise Fatal(EXIT_USAGE, f"not a file: {status_path}")
    if os.path.basename(status_path) != "Status.md":
        raise Fatal(EXIT_USAGE, f"the source must be named Status.md (got {os.path.basename(status_path)})")
    status_text = _read(status_path)
    summary_path = os.path.join(os.path.dirname(status_path), "Status_Summary.md")
    root = os.path.realpath(args.root or os.path.join(os.path.dirname(status_path), "..", ".."))

    def rel(p: str) -> str:
        try:
            return os.path.relpath(p, root)
        except ValueError:  # pragma: no cover - different drives on Windows
            return p

    audience = audience_for(status_path, args.audience, _source_h1(status_text))
    if not args.quiet:
        err(f"generate_status_summary: {rel(status_path)} -> {rel(summary_path)} (audience {audience})")

    h1, body, _doc = render(status_path, status_text, audience, rel(summary_path), rel(status_path))
    desired, action = _GS.resolve_desired(f"{h1}\n\n{body}\n", summary_path)

    if args.check:
        if not os.path.exists(summary_path):
            out(f"generate_status_summary: STALE -- {rel(summary_path)} does not exist")
            return EXIT_STALE
        committed = _read(summary_path)
        if committed != desired:
            out(
                f"generate_status_summary: STALE -- {rel(summary_path)} differs from the generated "
                f"text ({_GS.first_difference(committed, desired)})"
            )
            return EXIT_STALE
        out(f"generate_status_summary: CURRENT -- {rel(summary_path)}")
        return EXIT_OK

    _write(summary_path, desired)
    out(f"generate_status_summary: {action} -- {rel(summary_path)}")

    want_export = args.export
    if want_export is None:
        want_export = True
    if not want_export:
        out("generate_status_summary: exports NOT requested (--no-export); the Markdown is authoritative")
        return EXIT_OK
    exporter = os.path.join(os.path.dirname(os.path.abspath(__file__)), "export_docs_formats.sh")
    if not os.path.isfile(exporter):
        out(f"generate_status_summary: EXPORT SKIPPED (UNVERIFIED) -- exporter missing: {exporter}")
        return EXIT_EXPORT_SKIPPED
    p = subprocess.run(
        ["bash", exporter, "--root", root, "--quiet"],
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        check=False,
        timeout=1800,
    )
    tail = p.stdout.decode("utf-8", "replace").strip().split("\n")
    for line in tail[-4:]:
        out(f"generate_status_summary: export: {line}")
    html = summary_path[:-3] + ".html"
    pdf = summary_path[:-3] + ".pdf"
    if p.returncode == 0:
        fresh = all(os.path.isfile(f) and os.path.getsize(f) > 1024 for f in (html, pdf))
        if not fresh:
            out(
                "generate_status_summary: EXPORT SKIPPED (UNVERIFIED) -- the exporter exited 0 but "
                f"the siblings are absent or degenerate ({rel(html)}, {rel(pdf)})"
            )
            return EXIT_EXPORT_SKIPPED
        out(f"generate_status_summary: exports CURRENT -- {rel(html)}, {rel(pdf)}")
        return EXIT_OK
    if p.returncode == 3:
        out("generate_status_summary: EXPORT SKIPPED (UNVERIFIED) -- the formats switch is OFF")
        return EXIT_EXPORT_SKIPPED
    out(f"generate_status_summary: EXPORT FAILED -- exporter exit {p.returncode}")
    return p.returncode


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except Fatal as exc:
        err(f"generate_status_summary: {exc}")
        sys.exit(exc.code)
    with contextlib.suppress(BrokenPipeError):
        pass
