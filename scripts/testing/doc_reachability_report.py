#!/usr/bin/env python3
# doc_reachability_report.py — measure §11.4.212 document reachability from README.md
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.212 makes the repository-root `README.md` the canonical STARTING POINT
# for every project document: no document may be an orphan, which the anchor
# defines as "no chain of links from README.md reaches it". The anchor states
# the PROPERTY but ships no instrument, so before this tool every measurement of
# it was hand-rolled and re-invented per audit — and §11.4.273 records what a
# hand-rolled census costs: a confident, plausible, wrong number. This tool is
# the durable instrument: it walks markdown links outward from the README to a
# FIXPOINT and reports every in-scope document the walk never reaches.
#
# The single mechanism that makes a whole directory reachable is that a link to
# a DIRECTORY resolves to that directory's `README.md` (the house convention:
# `docs/scripts/README.md` is what cleared the first 63 orphans). This tool
# implements exactly that rule, so an index file is measured as doing its job.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   python3 scripts/testing/doc_reachability_report.py                 # same as --report
#   python3 scripts/testing/doc_reachability_report.py --report        # counts + every orphan
#   python3 scripts/testing/doc_reachability_report.py --summary       # counts only
#   python3 scripts/testing/doc_reachability_report.py --check         # exit 0 clean / 1 orphans
#   python3 scripts/testing/doc_reachability_report.py --check --max-orphans 40
#   python3 scripts/testing/doc_reachability_report.py --report --json
#   python3 scripts/testing/doc_reachability_report.py --max-hops 3 --summary
#   python3 scripts/testing/doc_reachability_report.py --root /path/to/project
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   --root DIR            project root (default: two levels above this file)
#   --start FILE          entry-point document, root-relative (default README.md)
#   --scope GLOB [...]    in-scope document globs (default: *.md docs/**/*.md)
#   --exclude GLOB [...]  extra exclusions, repeatable
#   --no-default-excludes drop the built-in .git / node_modules / submodule skips
#   --max-hops N          bound the walk (default 0 = run to FIXPOINT)
#   --max-orphans N       with --check, tolerate up to N orphans (ratchet mode)
#   --json                machine-readable output
#   --quiet               suppress the per-group breakdown
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   Text report on stdout: total / reached / unreached counts, the maximum hop
#   depth actually needed, an orphan count per directory, and (in --report) the
#   full sorted orphan list.  With --json: one JSON object with the same fields.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0  clean (every in-scope document is reachable), or --check within budget
#   1  orphans found (in --check: above --max-orphans)
#   2  configuration error: no root, no entry document, no in-scope documents,
#      unknown argument, or an entry document outside the root
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   NONE. Read-only: it opens files, never writes, never touches git, never
#   mutates the tree it measures.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   Python 3.8+ standard library only (argparse, fnmatch, json, os, pathlib,
#   re, sys, urllib.parse). No third-party packages, no network.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.212 (the property measured), §11.4.57 / §11.4.59 (README as entry
#   point), §11.4.65 / §11.4.73 (the export scope this walks), §11.4.273
#   (control-needled measurement — this tool reports its own blindness rather
#   than a clean zero), §11.4.201(6) (an empty result is never evidence on its
#   own), §11.4.18 (this block plus `docs/scripts/doc_reachability_report.md`).
#
# ── Self-check (control needle, §11.4.273(7)(b)) ─────────────────────────────
#   The walk reports the number of EDGES it resolved from the entry document.
#   Zero edges is BLIND, not clean: it means the link parser or the entry path
#   is broken, and the tool says so and exits 2 instead of printing "0 orphans".

from __future__ import annotations
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import argparse
import fnmatch
import json
import os
import posixpath
import re
import sys
from collections import deque
from urllib.parse import unquote

DEFAULT_EXCLUDED_DIRS = (
    ".git",
    "node_modules",
    ".codegraph",
    ".helix",
    "submodules",
)

DEFAULT_SCOPE = ("*.md", "docs/**/*.md")

FENCE_RE = re.compile(r"^[ \t]{0,3}(`{3,}|~{3,})")
HTML_COMMENT_RE = re.compile(r"<!--.*?-->", re.DOTALL)

# [text](target) or [text](<target>) or [text](target "title")
INLINE_LINK_RE = re.compile(
    r"\[[^\]]*\]\(\s*<?([^()<>\s]+(?:\([^()<>\s]*\))?[^()<>\s]*)>?(?:\s+[\"'(][^)]*)?\s*\)"
)
# [ref]: target
REF_DEF_RE = re.compile(r"^[ \t]{0,3}\[([^\]]+)\]:[ \t]*<?([^\s>]+)", re.MULTILINE)
# [text][ref]
REF_USE_RE = re.compile(r"\[[^\]]*\]\[([^\]]+)\]")
# <a href="target">
HTML_A_RE = re.compile(r"<a\b[^>]*?\bhref\s*=\s*[\"']([^\"']+)[\"']", re.IGNORECASE)
# autolink <docs/x.md>
AUTOLINK_RE = re.compile(r"<([A-Za-z0-9_./-]+\.md(?:#[^>\s]*)?)>")

SCHEME_RE = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*:")


def strip_noise(text: str) -> str:
    """Drop fenced code blocks and HTML comments so example links never count."""
    out_lines = []
    fence_char = None
    fence_len = 0
    for line in text.splitlines():
        m = FENCE_RE.match(line)
        if fence_char is None:
            if m:
                fence_char = m.group(1)[0]
                fence_len = len(m.group(1))
                continue
            out_lines.append(line)
        else:
            if m and m.group(1)[0] == fence_char and len(m.group(1)) >= fence_len:
                fence_char = None
                fence_len = 0
            continue
    return HTML_COMMENT_RE.sub("", "\n".join(out_lines))


def extract_links(text: str):
    """Return the raw link targets a markdown document declares."""
    body = strip_noise(text)
    targets = []
    targets.extend(INLINE_LINK_RE.findall(body))
    refs = {}
    for name, target in REF_DEF_RE.findall(body):
        refs[name.strip().lower()] = target
    for name in REF_USE_RE.findall(body):
        key = name.strip().lower()
        if key in refs:
            targets.append(refs[key])
    targets.extend(HTML_A_RE.findall(body))
    targets.extend(AUTOLINK_RE.findall(body))
    return targets


def glob_match(pattern: str, path: str) -> bool:
    """Segment-aware glob match.

    Python's `fnmatch` lets `*` cross `/`, so `*.md` would match
    `docs/deep/file.md` and the scope would silently widen to the whole tree
    (a measured FALSE-NULL: 1210 documents instead of 656). Here `*` and `?`
    stay inside one path segment, and only `**` crosses separators.
    """
    pat_segs = [s for s in pattern.split("/") if s not in ("", ".")]
    path_segs = [s for s in path.split("/") if s not in ("", ".")]

    def match_from(pi: int, si: int) -> bool:
        while pi < len(pat_segs):
            seg = pat_segs[pi]
            if seg == "**":
                # `**` matches zero or more whole segments
                if match_from(pi + 1, si):
                    return True
                return si < len(path_segs) and match_from(pi, si + 1)
            if si >= len(path_segs):
                return False
            if not fnmatch.fnmatchcase(path_segs[si], seg):
                return False
            pi += 1
            si += 1
        return si == len(path_segs)

    return match_from(0, 0)


def normalise_scope_globs(globs):
    out = []
    for g in globs:
        g = g.strip()
        if not g:
            continue
        out.append(g)
    return out


def path_in_scope(rel_path: str, scope_globs) -> bool:
    for g in scope_globs:
        if glob_match(g, rel_path):
            return True
        # allow `docs/**` to mean everything below docs/
        if g.endswith("/**") and glob_match(g + "/*", rel_path):
            return True
    return False


def path_excluded(rel_path: str, excluded_dirs, extra_excludes) -> bool:
    parts = rel_path.split("/")
    for d in excluded_dirs:
        if d in parts:
            return True
    for g in extra_excludes:
        if glob_match(g, rel_path):
            return True
        if g.endswith("/**") and glob_match(g + "/*", rel_path):
            return True
    return False


def resolve_target(raw: str, linker_rel: str, root: str, doc_set, verbose_sink=None):
    """Resolve one raw link target to an in-scope document, or None.

    A directory target resolves to that directory's README.md (the house
    convention), then index.md.  A target with no suffix gains `.md`.
    """
    target = raw.strip()
    if not target:
        return None
    target = target.split("#", 1)[0].split("?", 1)[0]
    if not target:
        return None
    if SCHEME_RE.match(target):
        return None
    if target.startswith("//"):
        return None
    target = unquote(target)

    linker_dir = posixpath.dirname(linker_rel)
    if target.startswith("/"):
        candidate = posixpath.normpath(target.lstrip("/"))
    else:
        candidate = posixpath.normpath(posixpath.join(linker_dir, target))
    if candidate == "." or candidate.startswith("../"):
        return None

    roots = [candidate]
    if not candidate.endswith("/") and not posixpath.splitext(candidate)[1]:
        # directory reference, or an extension-less document reference
        roots = [
            posixpath.join(candidate, "README.md"),
            posixpath.join(candidate, "index.md"),
            candidate + ".md",
            candidate,
        ]
    for cand in roots:
        if cand in doc_set:
            return cand
    if verbose_sink is not None:
        verbose_sink.append((linker_rel, raw, candidate))
    return None


def walk(root: str, scope_globs, excluded_dirs, extra_excludes):
    """Enumerate the in-scope markdown corpus."""
    docs = []
    for dirpath, dirnames, filenames in os.walk(root):
        rel_dir = os.path.relpath(dirpath, root).replace(os.sep, "/")
        if rel_dir == ".":
            rel_dir = ""
        dirnames[:] = sorted(
            d
            for d in dirnames
            if d not in excluded_dirs and not d.startswith(".git")
        )
        for name in sorted(filenames):
            if not name.lower().endswith(".md"):
                continue
            rel = f"{rel_dir}/{name}" if rel_dir else name
            if path_excluded(rel, excluded_dirs, extra_excludes):
                continue
            if path_in_scope(rel, scope_globs):
                docs.append(rel)
    return sorted(docs)


def bfs(root, start_rel, doc_set, doc_texts, max_hops):
    """Breadth-first walk of markdown links to the fixpoint (or max_hops)."""
    depth = {start_rel: 0}
    edges = {start_rel: []}
    unresolved = []
    queue = deque([start_rel])
    max_depth = 0
    while queue:
        node = queue.popleft()
        d = depth[node]
        if max_hops and d >= max_hops:
            edges.setdefault(node, [])
            continue
        text = doc_texts.get(node)
        if text is None:
            path = os.path.join(root, node)
            try:
                with open(path, encoding="utf-8", errors="replace") as fh:
                    text = fh.read()
            except OSError:
                text = ""
            doc_texts[node] = text
        resolved = []
        for raw in extract_links(text):
            dest = resolve_target(raw, node, root, doc_set, unresolved)
            if dest is None:
                continue
            resolved.append(dest)
            if dest not in depth:
                depth[dest] = d + 1
                max_depth = max(max_depth, d + 1)
                queue.append(dest)
        edges[node] = resolved
    return depth, edges, max_depth, unresolved


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Measure §11.4.212 document reachability from README.md.",
        add_help=True,
    )
    default_root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    parser.add_argument("--root", default=default_root)
    parser.add_argument("--start", default="README.md")
    parser.add_argument("--scope", nargs="+", default=list(DEFAULT_SCOPE))
    parser.add_argument("--exclude", nargs="+", default=[])
    parser.add_argument("--no-default-excludes", action="store_true")
    parser.add_argument("--max-hops", type=int, default=0)
    parser.add_argument("--max-orphans", type=int, default=None)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--report", action="store_true")
    mode.add_argument("--summary", action="store_true")
    mode.add_argument("--check", action="store_true")
    parser.add_argument("--json", action="store_true")
    parser.add_argument(
        "--quiet",
        action="store_true",
        help="print only `orphans=N` (or nothing but the JSON with --json)",
    )
    parser.add_argument("--list-orphans", action="store_true", default=None)
    args = parser.parse_args(argv)

    root = os.path.abspath(args.root)
    if not os.path.isdir(root):
        print(f"doc_reachability_report: no such directory: {root}", file=sys.stderr)
        return 2

    start_rel = args.start.replace(os.sep, "/")
    while start_rel.startswith("./"):
        start_rel = start_rel[2:]
    if start_rel.startswith("../") or not os.path.isfile(os.path.join(root, start_rel)):
        print(f"doc_reachability_report: entry document missing: {start_rel}", file=sys.stderr)
        return 2

    excluded = () if args.no_default_excludes else DEFAULT_EXCLUDED_DIRS
    scope_globs = normalise_scope_globs(args.scope)
    docs = walk(root, scope_globs, excluded, normalise_scope_globs(args.exclude))
    if not docs:
        print(
            "doc_reachability_report: BLIND — no in-scope documents matched "
            f"scope {scope_globs} under {root}",
            file=sys.stderr,
        )
        return 2

    doc_set = set(docs)
    if start_rel not in doc_set:
        doc_set.add(start_rel)

    doc_texts = {}
    depth, edges, max_depth, unresolved = bfs(
        root, start_rel, doc_set, doc_texts, max(0, args.max_hops)
    )

    reached = sorted(d for d in doc_set if d in depth)
    orphans = sorted(d for d in doc_set if d not in depth)
    edge_count = sum(len(v) for v in edges.values())

    if edge_count == 0:
        print(
            "doc_reachability_report: BLIND — the walk resolved ZERO links out of "
            f"{start_rel}. A zero here is a broken instrument, not a clean tree "
            "(§11.4.201(6), §11.4.273).",
            file=sys.stderr,
        )
        return 2

    by_dir = {}
    for o in orphans:
        d = posixpath.dirname(o) or "."
        by_dir.setdefault(d, []).append(o)

    result = {
        "root": root,
        "start": start_rel,
        "scope": scope_globs,
        "max_hops": args.max_hops,
        "max_hop_reached": max_depth,
        "documents_in_scope": len(doc_set),
        "documents_reached": len(reached),
        "orphans": len(orphans),
        "edges_resolved": edge_count,
        "orphan_paths": orphans,
        "orphans_by_directory": {k: len(v) for k, v in sorted(by_dir.items())},
    }

    if args.json:
        print(json.dumps(result, indent=2, sort_keys=True))
    elif args.quiet:
        # one line, so a script can read the number without parsing prose
        print(f"orphans={len(orphans)}")
    else:
        print(f"root                  {root}")
        print(f"entry document        {start_rel}")
        print(f"scope                 {' '.join(scope_globs)}")
        print(
            "walk                  "
            + ("to fixpoint" if not args.max_hops else f"max {args.max_hops} hops")
            + f" (deepest hop needed: {max_depth})"
        )
        print(f"documents in scope    {len(doc_set)}")
        print(f"documents reached     {len(reached)}")
        print(f"ORPHANS               {len(orphans)}")
        print(f"edges resolved        {edge_count}")
        if orphans and not args.quiet:
            print()
            print("orphans per directory:")
            for d, items in sorted(by_dir.items(), key=lambda kv: (-len(kv[1]), kv[0])):
                print(f"  {len(items):5d}  {d}/")
        if orphans and (args.report or args.list_orphans) and not args.quiet:
            print()
            print("orphan documents:")
            for o in orphans:
                print(f"  {o}")

    if args.check:
        budget = 0 if args.max_orphans is None else args.max_orphans
        return 0 if len(orphans) <= budget else 1
    return 1 if orphans else 0


if __name__ == "__main__":
    sys.exit(main())
