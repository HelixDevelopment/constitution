#!/usr/bin/env python3
"""recent_work_validate.py -- the ENGINE behind scripts/testing/recent_work_validate.sh (section 11.4.46).

Purpose
-------
Section 11.4.46 makes one precondition binding before any post-flash / full-suite run: the RECENT
work must have been re-validated first. "Recent" is defined by the anchor itself, not by taste:

  * ``docs/Issues.md``   items whose Status is ``In progress``, ``Ready for testing`` or ``Reopened``
                         (the anchor's own three values, read with the section 11.4.15 field window);
  * ``docs/Fixed.md``    items closed within the last ``--window-days`` days (default 7);
  * ``docs/CONTINUATION.md``  the document's ACTIVE-WORK section (its numbered section 3, or the
                         heading this repository uses for the same thing).

The engine turns that set into TARGETED test runs, and writes ONE machine-readable artefact whose
fingerprint binds it to the exact tree it validated (HEAD sha + a hash of the working-tree status).
Freshness is therefore a fact about content, never about a file's mtime: a commit, or any edit that
shows up in ``git status``, invalidates the artefact. That is the contract the full-suite wrapper
enforces (it refuses to start without a fresh artefact -- see ``scripts/run_full_suite.sh``).

The anchor's own path is ``/data/local/tmp/.recent_work_validated`` on a device. The repo-local
equivalent is an out-of-tree cache path (an in-repo marker file would dirty the working tree, and
section 11.4.40's runner refuses a dirty tree -- a marker that invalidates itself). The runner's own
default output directory is the precedent:

    ${XDG_CACHE_HOME:-$HOME/.cache}/helix/recent_work/<repo>-<head12>/recent_work_validated.json

Usage
-----
    recent_work_validate.py [--root DIR] [--check | --write | --list]
                            [--artifact FILE] [--window-days N] [--ttl-hours N]
                            [--max-items N] [--max-tests N] [--timeout SEC]
                            [--allow-failures] [--strict] [--quiet]

    --check    (DEFAULT) read-only: is a FRESH artefact present for this exact tree? exit 0/1.
    --write    select the recent items, run their mapped tests, write the artefact.
    --list     print the recent-item inventory and the test the engine WOULD run; write nothing.
    --root     project root (default: two levels above this file).
    --artifact marker path (default: the cache path described above).
    --window-days  Fixed.md look-back window (default 7 -- the anchor's "last 7 days").
    --ttl-hours    maximum artefact age in hours (default 24; 0 disables the age leg).
    --max-items    cap on the number of items validated (default 60; the cap is REPORTED).
    --max-tests    cap on tests run per item (default 4; an over-cap item is REPORTED as capped).
    --timeout      per-test timeout in seconds (default 300).
    --allow-failures  --check accepts an artefact whose verdict is FAIL (recorded, not ignored).
    --strict       --write exits 1 when any recent item has no test mapped or no RED signal
                   (section 11.4.43); the default records that state instead of failing, because the
                   existing backlog is brownfield and a hard floor would be a section 11.4.201(1)
                   false refusal on day one.
    --quiet        suppress per-item progress lines (the verdict lines still print).

Inputs
------
The three tracker documents named above (Markdown -- the same files the anchor names; the SQLite DB
is NOT read, so the engine works on a checkout that has no built engine binary), an optional
``config/full_suite_manifest.tsv`` (used to resolve a file-scope token to declared test entries), and
``git`` (for HEAD, the working-tree status hash, and per-item closure dates via one ``git blame``).
Every input that is absent makes the corresponding SOURCE state honest and explicit in the artefact
(``absent`` / ``no-active-work-section`` / ``unparsed``) -- never silently empty.

Outputs
-------
``--write``: the artefact (JSON, written temp-then-rename with an fsync), schema
``recent-work-validation/1``. Every test record names its SUBJECT: ``path`` equals ``argv[1]`` for
every runnable record, including one mapped by TRIMMING a prose-bearing declared command, so a
verdict can always be traced back to the file it judged. ``--check``/``--list``: stdout/stderr only. Every run prints a
one-line verdict: ``RECENT-WORK: VALIDATED|FRESH|STALE|MISSING|EXPIRED|BLIND|LIST``.

Side-effects
------------
``--write`` executes the MAPPED test commands. A command is run as an ARGV LIST, never through a
shell: only ``bash``/``sh``/``python3`` (or an executable script) applied to a regular, non-symlink
file inside the root, with at most four literal arguments from a restricted character set. Anything
else is REFUSED and recorded, never executed. No other side effect: nothing is committed, nothing is
deleted, no network call is made, no host state outside the cache path is touched.

Dependencies
------------
python3 >= 3.9, git, bash/sh for the mapped tests. No third-party module. Imports the sibling
``generate_summaries.py`` (loaded by absolute path, so it also works under ``python3 -I``) for the ONE
implementation of the section 11.4.44 header rule and of the deterministic timestamp.

Cross-references
----------------
Constitution.md section 11.4.46 (this engine's mandate), 11.4.43 (RED-then-GREEN per fix),
11.4.50 (N-iteration determinism of the work it guards), 11.4.201 (control needles: an empty
selection is proven to be an empty SELECTION, not a blind parser), 11.4.273 (a zero needs a needle),
11.4.15 (Status closed set), 11.4.54 (ATM-NNN ids), 12.10 (CONTINUATION.md), 11.4.40 (the full
suite that must refuse), 1.1 (paired mutation: tests/testing/test_recent_work_validate.sh);
scripts/testing/recent_work_validate.sh (the mandated entry point), scripts/run_full_suite.sh (the
consumer), docs/scripts/recent_work_validate.md (the guide), docs/qa/mandated_artefact_audit_2026-12-05/
(the audit whose F1 row this file closes).
"""

from __future__ import annotations
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import argparse
import contextlib
import hashlib
import importlib.util
import json
import os
import re
import shlex
import subprocess
import sys
import time

SCHEMA = "recent-work-validation/1"
GENERATOR = "scripts/testing/recent_work_validate.sh"
# The repository's own SKIP convention (docs/guides/full_suite_runner_guide.md, "How a unit says it"):
# print `SKIP reason=<code>` last and exit 77. It is a DECISION about this host, never a failure.
SKIP_RC = 77

EXIT_OK = 0
EXIT_NOT_FRESH = 1
EXIT_USAGE = 2
EXIT_INTERNAL = 4
EXIT_BLIND = 5

ISSUE_STATUSES = ("In progress", "Ready for testing", "Reopened")

# A heading that opens a workable item: `## CON-123 — title`, `## §11.4.55 [ATM-9] title`.
ITEM_HEADING_RE = re.compile(r"^##[ \t]+(?P<id>[A-Z][A-Z0-9]*-\d+)\b")
ID_RE = re.compile(r"\b[A-Z][A-Z0-9]*-\d{2,}\b")
FIELD_RE = re.compile(r"^\*\*(?P<name>[^*]+):\*\*[ \t]*(?P<value>.*)$")
ISO_RE = re.compile(r"\b(20\d{2}-\d{2}-\d{2}(?:T\d{2}:\d{2}(?::\d{2})?Z?)?)\b")
TICK_RE = re.compile(r"`([^`]+)`")
RUNNERS = ("bash", "sh", "python3")
SAFE_ARG_RE = re.compile(r"^[A-Za-z0-9._/=:@%+,-]+$")
MAX_ARGS = 4
# `<checkout>`, `<fixture dir>`: a declared evidence command whose arguments are placeholders the
# tracker prose never supplies. See trim_command.
PLACEHOLDER_RE = re.compile(r"<[^<>]{1,80}>")
MAX_FIELD_WINDOW = (
    8  # section 11.4.15: the field lives within 8 non-blank lines of the heading
)

# Heads the engine accepts as the CONTINUATION "active work" section (numbered 3 first, then the
# names this repository and its consumers use for the same thing).
ACTIVE_HEADING_RE = re.compile(
    r"^##[ \t]+(?:§[ \t]*)?(?:3[.)][ \t]*|3[ \t]+)(?P<rest>.*)$|"
    r"^##[ \t]+(?P<named>.*\b(?:CURRENT STATE|CURRENT WORK|ACTIVE WORK|ACTIVE ITEMS|IN FLIGHT)\b.*)$",
    re.IGNORECASE,
)


class Fatal(Exception):
    """A usage/environment/internal problem: prints and exits with the given code."""

    def __init__(self, code: int, message: str) -> None:
        super().__init__(message)
        self.code = code


# ── the ONE section 11.4.44 header implementation (reuse, never a fork: 11.4.28 / 11.4.251) ─────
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
now_utc_z = _GS.now_utc_z


# ── small helpers ───────────────────────────────────────────────────────────────────────────────
def out(msg: str) -> None:
    sys.stdout.write(msg + "\n")


def err(msg: str) -> None:
    sys.stderr.write(msg + "\n")


def read_text(path: str) -> str | None:
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            return fh.read()
    except OSError:
        return None


def git(root: str, *args: str) -> str | None:
    try:
        p = subprocess.run(
            ["git", "-C", root, *args],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            check=False,
            timeout=120,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    if p.returncode != 0:
        return None
    return p.stdout.decode("utf-8", "replace")


def fingerprint(root: str) -> dict:
    """HEAD sha + a hash of the working-tree status -- the artefact's binding to one exact tree."""
    head = (git(root, "rev-parse", "HEAD") or "").strip()
    status = git(root, "status", "--porcelain", "--untracked-files=normal")
    tree = "unknown"
    if status is not None:
        tree = hashlib.sha256(status.encode("utf-8", "replace")).hexdigest()[:16]
    return {"head": head or "nogit", "tree_state": tree}


def artifact_default(root: str) -> str:
    """Out-of-tree artefact path (an in-repo marker would dirty the tree it certifies)."""
    cache = os.environ.get("XDG_CACHE_HOME") or os.path.join(
        os.path.expanduser("~"), ".cache"
    )
    head = fingerprint(root)["head"][:12]
    repo = os.path.basename(os.path.abspath(root)) or "repo"
    safe = re.sub(r"[^A-Za-z0-9._-]", "-", f"{repo}-{head}")
    return os.path.join(
        cache, "helix", "recent_work", safe, "recent_work_validated.json"
    )


def write_atomic(path: str, text: str) -> None:
    parent = os.path.dirname(os.path.abspath(path)) or "."
    os.makedirs(parent, exist_ok=True)
    tmp = os.path.join(parent, f".{os.path.basename(path)}.tmp.{os.getpid()}")
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(text)
        fh.flush()
        os.fsync(fh.fileno())
    os.replace(tmp, path)
    # fsync the directory so the rename is durable (11.4.205(6) discipline); a filesystem that
    # refuses a directory fsync makes the rename no less visible, so the failure is not fatal.
    with contextlib.suppress(OSError):
        dfd = os.open(parent, os.O_RDONLY)
        try:
            os.fsync(dfd)
        finally:
            os.close(dfd)


# ── document parsing ────────────────────────────────────────────────────────────────────────────
def split_items(text: str) -> tuple[list[tuple[str, int, int]], int]:
    """Return ([(item_id, start_line, end_line)], total_h2_count).

    ``total_h2_count`` is the CONTROL NEEDLE for a zero result (section 11.4.201(6)-(7)): an engine
    that found no items while the document is full of ``## `` headings is blind, not reported-empty.
    """
    lines = text.split("\n")
    starts: list[tuple[str, int]] = []
    h2 = 0
    for i, line in enumerate(lines):
        if line.startswith("## "):
            h2 += 1
            m = ITEM_HEADING_RE.match(line)
            if m:
                starts.append((m.group("id"), i))
    items = []
    for idx, (item_id, start) in enumerate(starts):
        end = starts[idx + 1][1] if idx + 1 < len(starts) else len(lines)
        items.append((item_id, start, end))
    return items, h2


def block_fields(lines: list[str], start: int, end: int) -> tuple[dict, dict]:
    """Return (fields whose name line sits in the section 11.4.15 window, all fields).

    A field value is MULTILINE: the remainder of the name line plus every following non-blank line
    until the next `**Name:**` line. That matters because this repository's trackers put the
    file-scope manifest and the evidence commands on the lines BELOW their label, and a parser that
    read only the name line reported an empty scope for 33 of 60 items (measured 2026-12-05) -- an
    empty value indistinguishable from an absent one, the false-null section 11.4.201(6) forbids.
    """
    window: dict = {}
    wide: dict = {}
    cur: str | None = None
    nonblank = 0
    for line in lines[start + 1 : end]:
        if line.strip():
            nonblank += 1
        m = FIELD_RE.match(line)
        if m:
            cur = m.group("name").strip()
            value = m.group("value").strip()
            if cur not in wide:
                wide[cur] = value
                if nonblank <= MAX_FIELD_WINDOW:
                    window[cur] = value
            continue
        if cur is not None and line.strip():
            wide[cur] = f"{wide[cur]}\n{line.strip()}".strip()
    return window, wide


def continuation_section(text: str) -> tuple[str, list[str], str]:
    """Return (heading, body_lines, state) for the CONTINUATION active-work section."""
    lines = text.split("\n")
    for i, line in enumerate(lines):
        if ACTIVE_HEADING_RE.match(line):
            body = []
            for nxt in lines[i + 1 :]:
                if nxt.startswith(("## ", "# ")):
                    break
                body.append(nxt)
            return line.strip(), body, "ok"
    return "", [], "no-active-work-section"


# ── item selection ──────────────────────────────────────────────────────────────────────────────
def select_issues(root: str) -> dict:
    path = os.path.join(root, "docs", "Issues.md")
    text = read_text(path)
    src = {
        "name": "issues",
        "path": "docs/Issues.md",
        "state": "ok",
        "items": 0,
        "seen": 0,
    }
    if text is None:
        src["state"] = "absent"
        return {"source": src, "items": []}
    blocks, h2 = split_items(text)
    src["seen"] = h2
    items = []
    lines = text.split("\n")
    statuses_seen: dict = {}
    for item_id, start, end in blocks:
        window, wide = block_fields(lines, start, end)
        status = (window.get("Status") or wide.get("Status") or "").strip()
        statuses_seen[status] = statuses_seen.get(status, 0) + 1
        if status not in ISSUE_STATUSES:
            continue
        items.append(
            {
                "id": item_id,
                "source": "issues",
                "status": status,
                "title": lines[start].lstrip("# ").strip(),
                "included_reason": f"open-status:{status}",
                "fields": wide,
            }
        )
    src["items"] = len(items)
    src["statuses"] = dict(sorted(statuses_seen.items()))
    if h2 > 0 and not blocks:
        src["state"] = (
            "unparsed"  # headings present, no item heading matched: a parser defect
        )
    return {"source": src, "items": items}


def blame_dates(root: str, rel: str) -> dict[int, str]:
    """One `git blame --line-porcelain` pass: line number -> committer date of that line's commit."""
    raw = git(root, "blame", "--line-porcelain", "--", rel)
    if not raw:
        return {}
    dates: dict[int, str] = {}
    cur_time = ""
    for line in raw.split("\n"):
        if line.startswith("committer-time "):
            cur_time = line.split(" ", 1)[1].strip()
        elif line.startswith("\t"):
            continue
        else:
            m = re.match(r"^[0-9a-f]{40} \d+ (\d+)", line)
            if m and cur_time:
                with contextlib.suppress(ValueError, OSError):
                    dates[int(m.group(1))] = time.strftime(
                        "%Y-%m-%d", time.gmtime(int(cur_time))
                    )
    return dates


def select_fixed(root: str, window_days: int, now: float) -> dict:
    path = os.path.join(root, "docs", "Fixed.md")
    text = read_text(path)
    src = {
        "name": "fixed",
        "path": "docs/Fixed.md",
        "state": "ok",
        "items": 0,
        "seen": 0,
    }
    if text is None:
        src["state"] = "absent"
        return {"source": src, "items": []}
    blocks, h2 = split_items(text)
    src["seen"] = h2
    lines = text.split("\n")
    blame = blame_dates(root, "docs/Fixed.md")
    cut = now - window_days * 86400
    items = []
    undated = 0
    for item_id, start, end in blocks:
        window, wide = block_fields(lines, start, end)
        block_text = "\n".join(lines[start:end])
        date, how = "", ""
        for name in ("Fixed-On", "Closed", "Closed-On", "Fixed-Date", "Completed-On"):
            value = str(window.get(name) or wide.get(name) or "")
            if value:
                m = ISO_RE.search(value)
                if m:
                    date, how = m.group(1)[:10], f"field:{name}"
                break
        if not date:
            found = ISO_RE.findall(block_text)
            if found:
                date, how = max(found)[:10], "inline-iso-token"
        if not date and blame:
            days = [
                blame[n]
                for n in range(start + 1, min(end, start + 1 + 40))
                if n in blame
            ]
            if days:
                date, how = max(days), "git-blame"
        epoch = None
        if date:
            try:
                epoch = time.mktime(time.strptime(date, "%Y-%m-%d"))
            except (ValueError, OverflowError):
                epoch = None
        if epoch is None:
            undated += (
                1  # safe direction: an undated recent fix is VALIDATED, never skipped
            )
            include, reason = True, "date-unknown"
        elif epoch >= cut:
            include, reason = True, f"closed-within-{window_days}d:{date}"
        else:
            include, reason = False, ""
        if not include:
            continue
        items.append(
            {
                "id": item_id,
                "source": "fixed",
                "status": (window.get("Status") or wide.get("Status") or "").strip(),
                "title": lines[start].lstrip("# ").strip(),
                "included_reason": reason,
                "closed_on": date or "unknown",
                "date_source": how or "none",
                "fields": wide,
            }
        )
    src["items"] = len(items)
    src["undated_included"] = undated
    if h2 > 0 and not blocks:
        src["state"] = "unparsed"
    return {"source": src, "items": items}


def select_continuation(root: str) -> dict:
    path = os.path.join(root, "docs", "CONTINUATION.md")
    text = read_text(path)
    src = {
        "name": "continuation",
        "path": "docs/CONTINUATION.md",
        "state": "ok",
        "items": 0,
        "section": "",
    }
    if text is None:
        src["state"] = "absent"
        return {"source": src, "items": []}
    heading, body, state = continuation_section(text)
    src["state"] = state
    src["section"] = heading
    ids: list[str] = []
    for line in body:
        for m in ID_RE.findall(line):
            if m not in ids:
                ids.append(m)
    digest = "\n".join(body[:40]).strip()
    src["digest"] = digest[:400]
    src["items"] = len(ids)
    items = [
        {
            "id": i,
            "source": "continuation",
            "status": "active-work",
            "title": f"{i} -- named in the active-work section",
            "included_reason": "continuation-active-work",
            "fields": {},
        }
        for i in ids
    ]
    return {"source": src, "items": items}


# ── test mapping ───────────────────────────────────────────────────────────────────────────────
def manifest_entries(root: str) -> list[str]:
    path = os.path.join(root, "config", "full_suite_manifest.tsv")
    text = read_text(path)
    if text is None:
        return []
    rows = []
    for line in text.split("\n"):
        if not line or line.startswith("#"):
            continue
        f = line.split("\t")
        if len(f) >= 3 and f[2] == "entry":
            rows.append(f[0])
    return rows


def manifest_timeout_class(root: str) -> dict:
    """Map a declared test path to its manifest CLASS (``heavy`` / ``default`` / ...).

    MEASURED 2026-12-07: the manifest has always carried this column and this validator never
    read it, so a ``heavy`` test got the same 300 s budget as a trivial one. That is the
    instrument ignoring data it already has, and it manufactured five of the nine reported
    "failures". A test the project itself declares heavy deserves the budget that declaration
    implies -- the fix is to honour the declaration, not to speed up a thorough test.
    """
    path = os.path.join(root, "config", "full_suite_manifest.tsv")
    text = read_text(path)
    if text is None:
        return {}
    out = {}
    for line in text.split("\n"):
        if not line or line.startswith("#"):
            continue
        f = line.split("\t")
        if len(f) >= 4 and f[2] == "entry":
            out[f[0].strip()] = f[3].strip()
    return out


COVERED_VERDICT = "COVERED-BY-MEMBERS"


def aggregator_members(root: str, path: str) -> int:
    """How many member rows really cover the ``runall-members`` aggregator ``path``; 0 = not coverable.

    MEASURED 2026-12-22: ``scripts/fastcycle/tests/run_all.sh`` runs 186 members serially (hours), so
    NO per-item budget (300 s, or heavy 3600 s) can ever fit it -- it was recorded TIMEOUT, a budget
    defect, not a product hang. Its members are individually declared in the manifest, so the honest
    remedy is to record the aggregator as covered by them, not to raise a budget or to pass it.
    Coverage is claimed ONLY when ALL of: the manifest row is ``kind=runall``, ``class=entry`` with
    runner ``runall-members`` (``runall-whole`` is a real single run and is never coverable); at least
    one ``member`` row names it in ``covered_by``; and EVERY such member file exists on disk. Any
    other state returns 0 and the aggregator is executed, so a failing aggregator is never excused.
    """
    text = read_text(os.path.join(root, "config", "full_suite_manifest.tsv"))
    if text is None:
        return 0
    is_agg = False
    members: list[str] = []
    for line in text.split("\n"):
        if not line or line.startswith("#"):
            continue
        f = line.split("\t")
        if len(f) < 6:
            continue
        if f[0].strip() == path and f[1] == "runall" and f[2] == "entry" and f[4] == "runall-members":
            is_agg = True
        elif f[2] == "member" and f[5].strip() == path:
            members.append(f[0].strip())
    if not is_agg or not members:
        return 0
    if not all(os.path.isfile(os.path.join(root, m)) for m in members):
        return 0
    return len(members)


# A heavy test builds a fresh tree per mutation, so its cost is a multiple of a default test's.
# MEASURED 2026-12-07, not guessed: cm_agent_type_label_mutation_test.sh runs M0..M14 (15 mutations)
# and ONE gate run takes 78.5 s (902 traced commands, longest single gap 2.2 s -- it is thorough, not
# stuck). 15 x 78.5 = ~1178 s of unavoidable gate work, so a 4x budget (1200 s) landed exactly on the
# boundary and would still have timed out. 6x = 1800 s leaves real headroom for fixture setup.
# OBSERVED UNDER LOAD 2026-12-07: the same test reached M11 of M0..M14 after ~35 min of concurrent
# agent activity -- ~2.2 min per mutation, i.e. ~45 min end to end. That is 2x the pure gate cost
# (15 x 78.5 s = 20 min), so roughly half the time is fixture setup and process overhead. 6x (1800 s)
# was therefore STILL too small, and I would have shipped a third timeout by guesswork.
# 12x = 3600 s is set from that observation and is deliberately generous.
# This is a CEILING, not a duration: a fast heavy test still finishes in seconds.
# KNOWN DEBT (tracked, not hidden): 45 min for one mutation test is expensive. The optimisation
# target is the ~2x fixture overhead, not the gate. Do not shrink the mutation set to win time.
HEAVY_TIMEOUT_MULTIPLIER = 12


def path_tokens(value: str) -> list[str]:
    toks: list[str] = []
    for raw in re.split(r"[,\s]+", value):
        t = raw.strip("`'\"").rstrip(",;:")
        if not t or "/" not in t:
            continue
        if not re.match(r"^[A-Za-z0-9._/-]+$", t):
            continue
        toks.append(t.lstrip("./"))
    return toks


def interpreter_for(target: str) -> str:
    """The interpreter a tracked test file is run with, chosen by its EXTENSION.

    Measured defect (2026-12-07): every `.py` entry was run as `bash <file.py>`, so a python test
    died with `from: command not found` / `syntax error near unexpected token` and was recorded as a
    product failure. The extension decides the runner; an unknown extension falls back to bash, which
    is what a shebang-less shell test needs.
    """
    return "python3" if target.endswith(".py") else "bash"


def command_argv(cmd: str) -> tuple[list[str] | None, str]:
    """Return (argv, refusal_reason). Only a repository FILE run by a known runner is runnable."""
    try:
        argv = shlex.split(cmd)
    except ValueError:
        return None, "unparseable-command"
    if not argv:
        return None, "empty-command"
    if argv[0] in RUNNERS:
        if len(argv) < 2:
            return None, "no-target"
    elif len(argv) == 1 and argv[0].endswith((".sh", ".py")):
        argv = [interpreter_for(argv[0]), argv[0]]
    else:
        return None, "unsafe-command-shape"
    if len(argv) - 2 > MAX_ARGS:
        return None, "too-many-arguments"
    for a in argv[2:]:
        if not SAFE_ARG_RE.match(a):
            return None, "unsafe-argument"
    target = argv[1]
    if target.startswith("/") or ".." in target.split("/"):
        return None, "unsafe-command-shape"
    return argv, ""


def trim_command(cmd: str) -> tuple[list[str] | None, str]:
    """Take the RUNNABLE PREFIX of a declared command line.

    The trackers' evidence lines mix the command with prose (`bash x.sh -> pass=172 fail=0`,
    `bash y.sh (same command on the fixed tree)`). The targeted test to re-run is the leading
    runner + path [+ safe literal arguments]; the trailing prose is not part of it. The original
    declared text is preserved on the record as `declared_command`, so the trim is visible and
    never a silent rewrite (section 11.4.6).
    """
    try:
        toks = shlex.split(cmd)
    except ValueError:
        return None, "unparseable-command"
    if not toks:
        return None, "empty-command"
    if PLACEHOLDER_RE.search(cmd):
        # A declared command whose arguments are placeholders (`bash x.sh <checkout> <fixture dir>`)
        # cannot be run as written. Running the bare prefix dies on the script's own `${1:?}` guard and
        # the engine recorded that as a product FAIL (measured 2026-12-07 on
        # docs/qa/con030_review/con030_class_repro.sh). Refused, and the reason names why.
        return None, "declared-command-requires-arguments"
    if toks[0] in RUNNERS:
        argv = toks[:2]
    elif toks[0].endswith((".sh", ".py")):
        argv = [interpreter_for(toks[0]), toks[0]]
    else:
        return None, "unsafe-command-shape"
    if len(argv) < 2:
        return None, "no-target"
    for tok in toks[2:]:
        if not SAFE_ARG_RE.match(tok) or len(argv) - 2 >= MAX_ARGS:
            break
        argv.append(tok)
    return argv, ""


def declared_commands(wide: dict) -> list[str]:
    """The commands an item itself declares (11.4.43 / 11.4.292 evidence lines)."""
    cmds: list[str] = []
    for name in ("Regression-Test", "Test", "Guard", "Green-Command"):
        cmds.extend(path_tokens(wide.get(name, "")))
    repro = wide.get("Reproduction", "")
    if repro:
        m = re.search(r"green-command\s+(.*)$", repro)
        if m:
            ticks = TICK_RE.findall(m.group(1))
            if ticks:
                cmds.append(ticks[0])
        else:
            role = re.search(r"role\s+`?([^`—]+)`?", repro)
            if role:
                candidate = role.group(1).strip()
                if re.match(r"^(bash|sh|python3|/)\s", candidate) or candidate.endswith(
                    (".sh", ".py")
                ):
                    cmds.append(candidate)
    ctx = wide.get("Reproduction / context", "")
    if ctx:
        for line in ctx.split("\n"):
            s = line.strip().strip("`")
            if re.match(r"^(bash|sh|python3) [A-Za-z0-9._/-]+$", s) or re.match(
                r"^[A-Za-z0-9._/-]+\.(sh|py)$", s
            ):
                cmds.append(s)
                break
    return cmds


SHARD_NAME_RE = re.compile(r"^(?P<stem>.+)_shard_(?P<idx>[0-9]+)of(?P<n>[0-9]+)\.(?P<ext>sh|py)$")


def shard_group(path: str) -> str:
    """`dir/x_shard_2of4.sh` -> `dir/x_shard_*of4.sh`; "" for a file that is not a shard wrapper."""
    m = SHARD_NAME_RE.match(path)
    if not m:
        return ""
    return f"{m.group('stem')}_shard_*of{m.group('n')}.{m.group('ext')}"


def shard_siblings(root: str, path: str) -> list[str]:
    """Every regular-file sibling shard of `path` (same stem, count and extension), sorted by shard index.

    CON-313: the shards of ONE runner are one test split for time, not four alternatives; selecting one
    and silently dropping the others would run a quarter of the runner and call it done.
    """
    m = SHARD_NAME_RE.match(path)
    if not m:
        return []
    d = os.path.dirname(os.path.join(root, path))
    found = []
    try:
        names = os.listdir(d)
    except OSError:
        return []
    for name in names:
        sm = SHARD_NAME_RE.match(name)
        if (
            sm
            and sm.group("n") == m.group("n")
            and sm.group("ext") == m.group("ext")
            and os.path.basename(sm.group("stem")) == os.path.basename(m.group("stem"))
            and os.path.isfile(os.path.join(d, name))
            and not os.path.islink(os.path.join(d, name))
        ):
            found.append((int(sm.group("idx")), os.path.relpath(os.path.join(d, name), root)))
    return [rel for _, rel in sorted(found)]


def slots_used(chosen: list[dict]) -> int:
    """Cap accounting: the sibling shards of one runner count as ONE test against --max-tests."""
    groups = {c["shard_group"] for c in chosen if c.get("shard_group")}
    return sum(1 for c in chosen if not c.get("shard_group")) + len(groups)


def resolve_tests(root: str, item: dict, entries: list[str], max_tests: int) -> dict:
    wide = item.get("fields", {})
    declared = declared_commands(wide)
    scope_raw = str(
        wide.get("Affected scope / file-scope manifest", "")
        or wide.get("Affected scope", "")
        or ""
    )
    scope = path_tokens(scope_raw) if scope_raw else []
    chosen: list[dict] = []
    seen: set[str] = set()

    def take(cmd: str, why: str) -> None:
        if cmd in seen:
            return
        seen.add(cmd)
        argv, refusal = command_argv(cmd)
        trimmed = False
        target = ""
        if argv:
            target = argv[1]
            full = os.path.join(root, target)
            if not (os.path.isfile(full) and not os.path.islink(full)):
                argv, refusal = None, "target-not-a-regular-file"
        if argv is None and why == "declared-in-item":
            # Declared evidence lines carry prose after the command; re-run the leading command
            # prefix, and say so on the record (no silent rewrite).
            alt, alt_refusal = trim_command(cmd)
            if alt:
                # The trimmed prefix HAS a target: record it as the run's subject exactly as the
                # untrimmed branch above does. Without this the record carries `runnable=true`,
                # `trimmed=true` and `path=""` -- a verdict that names no test file (measured
                # 2026-12-06: 8 FAIL records, and 11 on a later tree).
                target = alt[1]
                full = os.path.join(root, target)
                if os.path.isfile(full) and not os.path.islink(full):
                    argv, refusal, trimmed = alt, "", True
                else:
                    refusal = "target-not-a-regular-file"
            elif alt_refusal:
                refusal = alt_refusal
        chosen.append(
            {
                "command": " ".join(argv) if argv else cmd,
                "declared_command": cmd,
                "trimmed": trimmed,
                "path": target,
                "mapped_by": why,
                "runnable": bool(argv),
                "argv": argv or [],
                "refusal": refusal,
                "shard_group": shard_group(target) if argv else "",
            }
        )
        if argv and shard_group(target):
            for sib in shard_siblings(root, target):
                sib_cmd = f"{interpreter_for(sib)} {sib}"
                if sib_cmd in seen or any(c["path"] == sib for c in chosen):
                    continue
                seen.add(sib_cmd)
                chosen.append(
                    {
                        "command": sib_cmd,
                        "declared_command": sib_cmd,
                        "trimmed": False,
                        "path": sib,
                        "mapped_by": f"shard-sibling-of:{target}",
                        "runnable": True,
                        "argv": [interpreter_for(sib), sib],
                        "refusal": "",
                        "shard_group": shard_group(sib),
                    }
                )

    for cmd in declared:
        if slots_used(chosen) >= max_tests:
            break
        take(cmd, "declared-in-item")

    if slots_used(chosen) < max_tests and scope:
        for entry in entries:
            if slots_used(chosen) >= max_tests:
                break
            for tok in scope:
                if entry == tok or entry.startswith(tok.rstrip("/") + "/"):
                    take(f"{interpreter_for(entry)} {entry}", f"file-scope:{tok}")
                    break
                head = "/".join(tok.split("/")[:2])
                if (
                    head
                    and entry.startswith(head + "/")
                    and entry.endswith((".sh", ".py"))
                ):
                    take(f"{interpreter_for(entry)} {entry}", f"module:{head}")
                    break

    capped = slots_used(chosen) >= max_tests
    runnable = [c for c in chosen if c["runnable"]]
    unmapped = (
        ""
        if runnable
        else ("no-test-mapped" if not chosen else "all-mapped-tests-refused")
    )
    return {"tests": chosen, "capped": capped, "unmapped_reason": unmapped}


def red_signal(wide: dict) -> str:
    """section 11.4.43: does the item carry the RED half of the pair?"""
    repro = (wide.get("Reproduction") or "").strip()
    if repro and not repro.lower().startswith("none"):
        return "linked"
    if (wide.get("Reproduction / context") or "").strip():
        return "linked"
    if (wide.get("Investigation") or "").strip():
        return "linked"
    return "missing"


# ── execution ──────────────────────────────────────────────────────────────────────────────────
def skip_reason(tail: list[str]) -> str:
    """The closed code a SKIPped suite printed on its LAST non-empty line (`SKIP reason=<code>`).

    The runner guide's contract (docs/guides/full_suite_runner_guide.md: `How a unit says it`) is a
    visible line naming what is missing and `SKIP reason=<code>` last, then exit 77. The code is
    recorded as written by the suite -- this engine does not police the closed set (the unit does,
    section 11.4.69), and an absent code is recorded honestly as `suite_reported_skip`.
    """
    for line in reversed(tail):
        m = re.search(r"\breason\s*[= ]\s*([A-Za-z0-9_.:-]+)", line)
        if m:
            return m.group(1)
    return "suite_reported_skip"


def run_argv(root: str, argv: list[str], timeout: int) -> dict:
    """Run one mapped test as an argv list -- no shell, so no metacharacter can escape.

    The verdict vocabulary distinguishes three outcomes that the pre-fix single-bit mapping
    collapsed into FAIL (measured on the 2026-12-07 artefact): exit 77 is the repository's own
    documented SKIP-with-reason (section 11.4.3 / 11.4.69) and is its own verdict; an OSError that
    is the ROOT ITSELF missing (a snapshot removed under a concurrent run) is an INSTRUMENT failure
    -> BLIND; only a real non-zero exit of a test that really ran is FAIL. A SKIP is never PASS
    (the runner guide: a run with any SKIP never ends PASS-FULL) and a lost tree never slanders
    product code as broken (section 11.4.201(6): a false null is not a finding).
    """
    started = time.time()
    blind = False
    try:
        p = subprocess.run(
            argv,
            cwd=root,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            timeout=timeout,
            check=False,
            env={**os.environ, "HELIX_RECENT_WORK_VALIDATION": "1"},
        )
        rc = p.returncode
        tail = p.stdout.decode("utf-8", "replace").strip().split("\n")[-3:]
    except subprocess.TimeoutExpired:
        rc, tail = 124, [f"TIMEOUT after {timeout}s"]
    except OSError as exc:
        rc = 126
        if isinstance(exc, FileNotFoundError) and not os.path.isdir(root):
            blind = True
            tail = [
                f"BLIND: the validation root is gone ({root}) -- the test did not fail, it never ran: {exc}"
            ]
        else:
            tail = [f"cannot execute: {exc}"]
    if rc == 0:
        verdict = "PASS"
    elif rc == 124:
        verdict = "TIMEOUT"
    elif rc == SKIP_RC:
        verdict = "SKIP"
    elif blind:
        verdict = "BLIND"
    else:
        verdict = "FAIL"
    return {
        "rc": rc,
        "verdict": verdict,
        "skip_reason": skip_reason(tail) if verdict == "SKIP" else "",
        "duration_s": round(time.time() - started, 2),
        "tail": tail,
    }


# ── modes ─────────────────────────────────────────────────────────────────────────────────────
def collect(
    root: str,
    window_days: int,
    now: float,
    max_items: int,
    max_tests: int,
    entries: list[str],
    quiet: bool,
) -> dict:
    # Fixed.md FIRST: a today-closed fix is the most recent work there is, and putting the tracker
    # with 500+ open items first would let the --max-items cap hide every closure.
    parts = [
        select_fixed(root, window_days, now),
        select_issues(root),
        select_continuation(root),
    ]
    sources = [p["source"] for p in parts]
    raw_items: list[dict] = []
    for p in parts:
        raw_items.extend(p["items"])
    truncated = 0
    if len(raw_items) > max_items:
        truncated = len(raw_items) - max_items
        raw_items = raw_items[:max_items]
    items = []
    for item in raw_items:
        mapped = resolve_tests(root, item, entries, max_tests)
        entry = {
            "id": item["id"],
            "source": item["source"],
            "status": item["status"],
            "title": item["title"],
            "included_reason": item["included_reason"],
            "red_signal": red_signal(item.get("fields", {})),
            "tests": mapped["tests"],
            "tests_capped": mapped["capped"],
            "unmapped_reason": mapped["unmapped_reason"],
        }
        if "closed_on" in item:
            entry["closed_on"] = item["closed_on"]
            entry["date_source"] = item["date_source"]
        items.append(entry)
        if not quiet:
            err(f"  recent: {item['source']:<13} {item['id']:<12} {item['title'][:70]}")
    return {
        "sources": sources,
        "items": items,
        "truncated": truncated,
        "seen_total": sum(s.get("seen", 0) for s in sources),
    }


def totals(items: list[dict]) -> dict:
    tests = [t for i in items for t in i["tests"]]
    return {
        "items": len(items),
        "tests_declared": len(tests),
        "tests_run": sum(1 for t in tests if t.get("verdict") not in (None, COVERED_VERDICT)),
        "pass": sum(1 for t in tests if t.get("verdict") == "PASS"),
        "fail": sum(1 for t in tests if t.get("verdict") in ("FAIL", "TIMEOUT")),
        # A documented SKIP (exit 77, section 11.4.3 / 11.4.69) and a BLIND run (the tree the tests
        # needed was gone) are counted in their OWN columns: neither is a failure of the product.
        "skip": sum(1 for t in tests if t.get("verdict") == "SKIP"),
        # Aggregators recorded as covered by their member rows: NOT run, NOT a pass (own column).
        "covered": sum(1 for t in tests if t.get("verdict") == COVERED_VERDICT),
        "blind": sum(1 for t in tests if t.get("verdict") == "BLIND"),
        "unmapped": sum(1 for i in items if i["unmapped_reason"]),
        "red_missing": sum(1 for i in items if i["red_signal"] == "missing"),
    }


def overall_verdict(t: dict) -> str:
    """The one word the artefact records, from the pre-fix binary PASS/FAIL plus two honest states.

    BLIND outranks everything: if the engine could not run a test because the tree vanished, the run
    proved nothing and must not be reported as either green or red (section 11.4.201(6)). A run with
    any SKIP is PARTIAL-SKIPS, never PASS (the runner guide: "a run with any SKIP ends
    PARTIAL-SKIPS ..., never PASS-FULL").
    """
    if t["blind"]:
        return "BLIND"
    if t["fail"]:
        return "FAIL"
    if t["skip"]:
        return "PARTIAL-SKIPS"
    if t.get("covered"):
        return "PARTIAL-COVERED"
    return "PASS"


def do_list(root, args, entries) -> int:
    data = collect(
        root,
        args.window_days,
        time.time(),
        args.max_items,
        args.max_tests,
        entries,
        args.quiet,
    )
    for src in data["sources"]:
        out(
            f"source {src['name']:<12} {src['path']:<26} state={src['state']:<22} "
            f"items={src['items']} seen={src.get('seen', '-')}"
        )
    for item in data["items"]:
        out(
            f"{item['id']:<12} {item['status'] or '-':<18} red={item['red_signal']:<8} "
            f"tests={len(item['tests'])} {item['unmapped_reason'] or ''}"
        )
    t = totals(data["items"])
    out(
        f"RECENT-WORK: LIST items={t['items']} tests={t['tests_declared']} "
        f"unmapped={t['unmapped']} red_missing={t['red_missing']} truncated={data['truncated']}"
    )
    return EXIT_OK


def do_write(root, args, entries) -> int:
    # ROOT CAUSE FIX (measured 2026-12-07): this used to run happily against a root
    # that is NOT a git tree, recording `fingerprint.head = "nogit"` and then
    # reporting dozens of ENOENT-driven FAILs. The artefact that carried 31 FAILs
    # was exactly that (head=nogit, root an already-deleted temp snapshot), while
    # every artefact with a real 40-char SHA was verdict=PASS. A validation of a
    # tree whose identity cannot be established is not a failed tree -- it is a
    # BLIND instrument, and per 11.4.201(4) it must refuse rather than publish
    # failures it cannot attribute. Refuse BEFORE running 63 tests for hours.
    if fingerprint(root)["head"] == "nogit":
        err(
            f"RECENT-WORK: BLIND -- {root} is not a git work tree (fingerprint head=nogit). "
            "A run here would report failures it cannot attribute to a tree. "
            "Point --root at a real checkout, or at a snapshot that was `git init`-ed."
        )
        out("RECENT-WORK: BLIND")
        return EXIT_USAGE  # 2 = BLIND convention across this project (never a PASS, never a plain FAIL)
    now = time.time()
    data = collect(
        root, args.window_days, now, args.max_items, args.max_tests, entries, args.quiet
    )
    sources = data["sources"]
    # CONTROL NEEDLE (11.4.201(6)-(7) / 11.4.273): a zero must be proven to be a zero SELECTION.
    # The signal is a source whose document HAS `## ` headings and matched NO item heading: that is
    # a blind parser, not an empty tracker. A tracker whose items all fall outside the anchor's
    # status filter is a legitimate zero and stays silent here (a needle must never fire on a
    # correct empty result -- section 11.4.201(1)).
    unparsed = [s["name"] for s in sources if s["state"] == "unparsed"]
    if unparsed:
        err(
            f"RECENT-WORK: BLIND -- {', '.join(unparsed)}: headings were parsed but NO item heading "
            "matched, so the selection is unreadable rather than empty. A parser that sees "
            "headings and no items is blind (11.4.201(6))."
        )
        out("RECENT-WORK: BLIND (nothing written)")
        return EXIT_BLIND
    if not data["items"]:
        absent = ", ".join(s["name"] for s in sources if s["state"] == "absent")
        err(
            f"RECENT-WORK: NOTE -- 0 recent items; at least one source is absent ({absent})."
        )
    # DEDUPE (measured 2026-12-07): the same test is mapped from several items, so it ran ONCE PER
    # ITEM. cm_agent_type_label_mutation_test.sh ran 4 times at 300 s each for CON-066/044/015/016 --
    # 1200 s of pure waste that also made 4 of the 9 reported "failures" the same single timeout.
    # A test's verdict depends on the TREE, not on which item cited it, so one run answers all.
    #
    # Cached by the exact argv tuple (the runner is deterministic per tree). REFUSED is NOT cached --
    # it never runs, so it costs nothing and must stay attributed to its own item.
    _ran: dict[tuple, dict] = {}
    _classes = manifest_timeout_class(root)
    for item in data["items"]:
        for test in item["tests"]:
            if not test["runnable"]:
                test["verdict"] = "REFUSED"
                test["rc"] = None
                continue
            key = tuple(test["argv"])
            if key in _ran:
                if not args.quiet:
                    err(f"  reuse {test['command']} ({item['id']}) -- already run for a sibling item")
                test.update(_ran[key])
                test["reused_from_sibling_item"] = True
                continue
            # Honour the manifest's own class: a test the project declares `heavy` gets
            # HEAVY_TIMEOUT_MULTIPLIER x the base budget instead of a flat timeout that punishes it
            # for being thorough (2026-12-07: 5 of 9 "failures" were exactly this).
            _n_members = aggregator_members(root, test.get("path") or "")
            if _n_members:
                if not args.quiet:
                    err(f"  covered {test['command']} ({item['id']}) -- aggregator of {_n_members} declared member row(s), not run")
                test.update({
                    "verdict": COVERED_VERDICT, "rc": None, "duration_s": 0.0,
                    "covered_by_members": _n_members,
                    "tail": [f"aggregator not executed: covered by {_n_members} member row(s) in config/full_suite_manifest.tsv"],
                })
                _ran[key] = {k: v for k, v in test.items()
                             if k in ("verdict", "rc", "duration_s", "tail", "argv", "command", "path", "covered_by_members")}
                continue
            _cls = _classes.get(test.get("path") or "", "")
            _tmo = args.timeout * HEAVY_TIMEOUT_MULTIPLIER if _cls == "heavy" else args.timeout
            if not args.quiet:
                err(f"  run {test['command']} ({item['id']})" + (f" [heavy, {_tmo}s]" if _cls == "heavy" else ""))
            test.update(run_argv(root, test["argv"], _tmo))
            test["timeout_budget_s"] = _tmo
            _ran[key] = {
                k: v for k, v in test.items()
                if k in ("verdict", "rc", "duration_s", "tail", "blind", "argv", "command", "path")
            }
    t = totals(data["items"])
    verdict = overall_verdict(t)
    payload = {
        "schema": SCHEMA,
        "generated_at": now_utc_z(),
        "generated_by": GENERATOR,
        "root": os.path.abspath(root),
        "fingerprint": fingerprint(root),
        "window_days": args.window_days,
        "ttl_hours": args.ttl_hours,
        "sources": sources,
        "items": data["items"],
        "totals": t,
        "truncated_items": data["truncated"],
        "verdict": verdict,
        "honest_boundary": (
            "Proves which recent items the trackers named, which test each was mapped to, and the "
            "exit status of each mapped test on this exact tree. It does NOT prove a test is the "
            "right oracle (11.4.245), that an unmapped item is safe (11.4.43), or that a passing "
            "test exercises the item's defect rather than a neighbour (11.4.115(F))."
        ),
    }
    write_atomic(args.artifact, json.dumps(payload, indent=2, sort_keys=True) + "\n")
    out(
        f"RECENT-WORK: VALIDATED items={t['items']} tests_run={t['tests_run']} pass={t['pass']} "
        f"fail={t['fail']} skip={t['skip']} covered={t['covered']} blind={t['blind']} unmapped={t['unmapped']} "
        f"red_missing={t['red_missing']} verdict={verdict} artifact={args.artifact}"
    )
    if verdict == "BLIND":
        err(
            f"RECENT-WORK: BLIND -- {t['blind']} mapped test(s) never ran because this run lost its "
            "root (a concurrent snapshot refresh removes the deterministic snapshot path). Nothing "
            "is proven about the product by such a run; re-run on a stable root (11.4.201(6))."
        )
        return EXIT_BLIND
    if t["skip"]:
        err(
            f"RECENT-WORK: PARTIAL-SKIPS -- {t['skip']} mapped test(s) reported a documented SKIP "
            "(exit 77, section 11.4.69 closed reason in `skip_reason`); they are neither a pass nor "
            "a failure, so this run is not PASS."
        )
    if t["covered"]:
        err(
            f"RECENT-WORK: PARTIAL-COVERED -- {t['covered']} mapped aggregator(s) covered by member rows, "
            "not executed here; this run is not PASS (section 11.4.40 runs them in full)."
        )
    if args.strict and (t["unmapped"] or t["red_missing"] or t["skip"]):
        err(
            f"RECENT-WORK: STRICT -- {t['unmapped']} item(s) have no runnable mapped test, "
            f"{t['red_missing']} have no RED signal (11.4.43) and {t['skip']} mapped test(s) "
            "skipped (11.4.69: a skip is not a green)."
        )
        return EXIT_NOT_FRESH
    return EXIT_OK if verdict in ("PASS", "PARTIAL-SKIPS", "PARTIAL-COVERED") else EXIT_NOT_FRESH


def do_check(root, args) -> int:
    path = args.artifact
    if not os.path.isfile(path):
        err(
            f"RECENT-WORK: MISSING -- no validation artefact at {path}. Run "
            "scripts/testing/recent_work_validate.sh --write first (11.4.46)."
        )
        out("RECENT-WORK: MISSING")
        return EXIT_NOT_FRESH
    text = read_text(path)
    if text is None:
        err(f"RECENT-WORK: UNREADABLE -- {path} cannot be read.")
        out("RECENT-WORK: MISSING")
        return EXIT_NOT_FRESH
    try:
        data = json.loads(text)
    except ValueError as exc:
        err(f"RECENT-WORK: UNREADABLE -- {path} is not JSON: {exc}")
        out("RECENT-WORK: MISSING")
        return EXIT_NOT_FRESH
    if not isinstance(data, dict) or data.get("schema") != SCHEMA:
        err(f"RECENT-WORK: UNREADABLE -- {path} is not schema {SCHEMA}.")
        out("RECENT-WORK: MISSING")
        return EXIT_NOT_FRESH
    fp = fingerprint(root)
    saved = data.get("fingerprint") or {}
    if saved.get("head") != fp["head"]:
        err(
            f"RECENT-WORK: STALE -- the artefact validated HEAD {saved.get('head', '?')}, this "
            f"tree is {fp['head']}."
        )
        out("RECENT-WORK: STALE")
        return EXIT_NOT_FRESH
    if saved.get("tree_state") != fp["tree_state"]:
        err(
            "RECENT-WORK: STALE -- the working tree changed since validation "
            f"({saved.get('tree_state', '?')} -> {fp['tree_state']})."
        )
        out("RECENT-WORK: STALE")
        return EXIT_NOT_FRESH
    ttl = int(data.get("ttl_hours") or 0)
    if ttl > 0:
        stamp = data.get("generated_at") or ""
        try:
            age_h = (
                time.time() - time.mktime(time.strptime(stamp, "%Y-%m-%dT%H:%M:%SZ"))
            ) / 3600.0
        except (ValueError, OverflowError):
            age_h = None
        if age_h is None or age_h > ttl:
            err(
                f"RECENT-WORK: EXPIRED -- generated_at {stamp or '?'} is older than {ttl}h."
            )
            out("RECENT-WORK: EXPIRED")
            return EXIT_NOT_FRESH
    verdict_saved = data.get("verdict")
    tot = data.get("totals") or {}
    if verdict_saved == "BLIND" and not args.allow_failures:
        err(
            "RECENT-WORK: BLIND -- the artefact records "
            f"{tot.get('blind', '?')} mapped test(s) that never ran because the run lost its root; "
            "such a run proves nothing (11.4.201(6)), so it can never satisfy the 11.4.46 seam."
        )
        out("RECENT-WORK: BLIND")
        return EXIT_NOT_FRESH
    if verdict_saved not in ("PASS", "PARTIAL-SKIPS", "PARTIAL-COVERED") and not args.allow_failures:
        err(
            "RECENT-WORK: FAIL -- the artefact records "
            f"{tot.get('fail', '?')} failing mapped test(s); re-validate after fixing, or pass "
            "--allow-failures to record the decision."
        )
        out("RECENT-WORK: FAIL")
        return EXIT_NOT_FRESH
    out(
        f"RECENT-WORK: FRESH items={tot.get('items', 0)} tests_run={tot.get('tests_run', 0)} "
        f"pass={tot.get('pass', 0)} fail={tot.get('fail', 0)} skip={tot.get('skip', 0)} "
        f"covered={tot.get('covered', 0)} verdict={verdict_saved} artifact={path}"
    )
    if tot.get("covered"):
        err(
            f"RECENT-WORK: NOTE -- {tot.get('covered')} mapped aggregator(s) covered by member rows, "
            "NOT executed by this validation (they run in the full-suite stage, section 11.4.40)."
        )
    if tot.get("skip"):
        err(
            f"RECENT-WORK: NOTE -- {tot.get('skip')} mapped test(s) reported a documented SKIP "
            "(exit 77); an absent dependency is not a green and not a failure (11.4.3 / 11.4.69)."
        )
    return EXIT_OK


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(
        add_help=True, description="recent-work validation (11.4.46)"
    )
    ap.add_argument("--root", default="")
    g = ap.add_mutually_exclusive_group()
    g.add_argument(
        "--check", action="store_true", help="(default) is a fresh artefact present?"
    )
    g.add_argument(
        "--write", action="store_true", help="run mapped tests, write the artefact"
    )
    g.add_argument(
        "--list", action="store_true", help="print the inventory, write nothing"
    )
    ap.add_argument("--artifact", default="")
    ap.add_argument("--window-days", type=int, default=7)
    ap.add_argument("--ttl-hours", type=int, default=24)
    ap.add_argument("--max-items", type=int, default=60)
    ap.add_argument("--max-tests", type=int, default=4)
    ap.add_argument("--timeout", type=int, default=300)
    ap.add_argument("--allow-failures", action="store_true")
    ap.add_argument("--strict", action="store_true")
    ap.add_argument("--quiet", action="store_true")
    args = ap.parse_args(argv)

    root = os.path.realpath(
        args.root
        or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
    )
    if not os.path.isdir(root):
        raise Fatal(EXIT_USAGE, f"no such root: {root}")
    if not args.artifact:
        args.artifact = artifact_default(root)
    args.artifact = os.path.realpath(os.path.expanduser(args.artifact))
    for name in ("window_days", "max_items", "max_tests", "timeout"):
        if getattr(args, name) < 1:
            raise Fatal(EXIT_USAGE, f"--{name.replace('_', '-')} must be >= 1")
    if args.ttl_hours < 0:
        raise Fatal(EXIT_USAGE, "--ttl-hours must be >= 0")

    if args.list:
        return do_list(root, args, manifest_entries(root))
    if args.write:
        return do_write(root, args, manifest_entries(root))
    return do_check(root, args)


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except Fatal as exc:
        err(f"recent_work_validate: {exc}")
        sys.exit(exc.code)
    except BrokenPipeError:  # pragma: no cover
        sys.exit(EXIT_OK)
