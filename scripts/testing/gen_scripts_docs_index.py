#!/usr/bin/env python3
# gen_scripts_docs_index.py — keep `docs/scripts/README.md` COMPLETE so no
# script guide is an orphan (§11.4.212).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.18 requires a companion guide under `docs/scripts/` for every script a
# project runs; §11.4.212 requires a link path from `README.md` to EVERY
# in-scope document. A whole directory becomes reachable through ONE link to its
# index, so `docs/scripts/README.md` is the single artifact that makes all ~1500
# guides reachable. It was HAND maintained, and a hand-maintained index falls
# behind silently: measured 2026-12-07 it linked 1358 of 1551 guides, leaving 193
# orphans — every one of them a guide some generator had just added, with no
# human remembering to add the line (§11.4.274: a mechanical sequence performed
# by hand is a tooling defect, not a task).
#
# This tool makes the index complete by CONSTRUCTION. The curated, hand-written
# area sections are preserved untouched; everything they do not link is emitted
# in ONE generated, delimited, alphabetical block at the end. Re-running it is
# how a newly added guide becomes reachable — no human step, no drift.
#
# ── What it never does ───────────────────────────────────────────────────────
# It invents nothing (§11.4.6). Each row's description is the first sentence of
# that guide's OWN `## Overview` section, read from the guide. A guide with no
# `## Overview` still gets a row, honestly marked as having none, rather than
# being dropped to make the output tidy.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   python3 scripts/testing/gen_scripts_docs_index.py            # same as --check
#   python3 scripts/testing/gen_scripts_docs_index.py --check    # exit 1 if stale, naming the gaps
#   python3 scripts/testing/gen_scripts_docs_index.py --write    # rewrite the generated block
#   python3 scripts/testing/gen_scripts_docs_index.py --root DIR [--index FILE]
#   python3 scripts/testing/gen_scripts_docs_index.py --quiet
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   --root DIR     project root (default: two levels above this file)
#   --index FILE   index file, root-relative (default: docs/scripts/README.md);
#                  its directory is the guide set that must be covered
#   --check        report only (DEFAULT) — never writes
#   --write        rewrite the generated block in place
#   --quiet        suppress the per-guide gap dump; the verdict line always prints
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `GEN-INDEX-VERDICT<TAB><PASS|FAIL|BLIND><TAB><unlinked><TAB><total>` and, on
#   the check path, one `GEN-INDEX-GAP<TAB><guide>` line per unlinked guide.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only unless `--write`, which rewrites the index file (the region between
#   the BEGIN and END markers only, plus the file's own trailing newline). Never
#   touches git, the network or a device.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   python3 (3.8+), standard library only.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.212 (the no-orphan rule this keeps satisfied), §11.4.18 (the guide
#   mandate whose output this indexes), §11.4.274 (mechanical work is a script),
#   §11.4.201(6)/(7) (a zero must not be a FALSE-NULL — see the control needle
#   in --check), §11.4.44/§11.4.106 (the index is a revisioned document),
#   §11.4.135 (the gate `cm_readme_doc_entrypoint_complete.sh` is the backstop),
#   §1.1 (paired mutants: `tests/testing/test_gen_scripts_docs_index.sh`).
#
# Classification: universal (§11.4.17) — every path is consumer DATA.

from __future__ import annotations
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import argparse
import os
import re
import sys

BEGIN = "<!-- gen-scripts-docs-index:begin"
END = "<!-- gen-scripts-docs-index:end -->"
BLOCK_TITLE = "## Complete index — guides not listed by area above"
MAX_DESC = 160

LINK_RE = re.compile(r"\]\(([^)]*)\)")
FENCE_RE = re.compile(r"^\s*```")


def read_text(path):
    with open(path, encoding="utf-8", errors="replace") as fh:
        return fh.read()


def strip_block(text):
    """Return `text` with the generated region (markers included) removed."""
    lines = text.split("\n")
    out = []
    inside = False
    for line in lines:
        if not inside and line.startswith(BEGIN):
            inside = True
            continue
        if inside:
            if line.strip() == END or line.startswith(END):
                inside = False
            continue
        out.append(line)
    return "\n".join(out)


def links_without_fences(text):
    """Every markdown link target OUTSIDE fenced code blocks (a link example
    inside a fence is documentation, not a link — §11.4.201(7)(a))."""
    body = []
    fence = False
    for line in text.split("\n"):
        if FENCE_RE.match(line):
            fence = not fence
            continue
        if not fence:
            body.append(line)
    targets = []
    for raw in LINK_RE.findall("\n".join(body)):
        t = raw.split("#")[0].split("?")[0].strip().strip("<>").strip()
        if not t:
            continue
        if re.match(r"^(https?:|mailto:|tel:|ftp:|#)", t):
            continue
        targets.append(t)
    return targets


def first_sentence(text, limit=MAX_DESC):
    """The first sentence of `text`, whitespace-collapsed and length-capped."""
    flat = " ".join(text.split())
    if not flat:
        return ""
    m = re.search(r"(?<=[.!?])\s+(?=[\"'(\[`*A-Z0-9])", flat)
    s = flat[: m.start() + 1] if m else flat
    if len(s) > limit:
        cut = s[:limit]
        if " " in cut:
            cut = cut[: cut.rindex(" ")]
        s = cut.rstrip(" ,;:") + " …"
    return s


def overview_of(path):
    """The first paragraph of the guide's own `## Overview`, or '' when the
    guide has no such heading (reported honestly, never invented)."""
    lines = read_text(path).split("\n")
    start = None
    for i, line in enumerate(lines):
        if line.rstrip() == "## Overview":
            start = i + 1
            break
    if start is None:
        return ""
    para = []
    for line in lines[start:]:
        if line.startswith("## "):
            break
        if not line.strip():
            if para:
                break
            continue
        para.append(line.strip())
    return " ".join(para)


def cell(text):
    """Make text safe inside a markdown table cell."""
    return text.replace("|", "\\|").replace("\n", " ").strip()


def main(argv):
    ap = argparse.ArgumentParser(add_help=True)
    ap.add_argument("--root", default="")
    ap.add_argument("--index", default="docs/scripts/README.md")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--write", action="store_true")
    ap.add_argument("--quiet", action="store_true")
    args = ap.parse_args(argv)

    root = args.root or os.path.dirname(
        os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    )
    root = os.path.abspath(root)
    index_path = os.path.join(root, args.index)
    guides_dir = os.path.dirname(index_path)
    index_name = os.path.basename(index_path)

    if not os.path.isfile(index_path):
        print("GEN-INDEX-VERDICT\tBLIND\t0\t0")
        print(
            f"gen_scripts_docs_index: BLIND — no index at {index_path}; "
            "§11.4.212 has no subject here",
            file=sys.stderr,
        )
        return 2
    if not os.path.isdir(guides_dir):
        print("GEN-INDEX-VERDICT\tBLIND\t0\t0")
        print(
            f"gen_scripts_docs_index: BLIND — guide directory absent: {guides_dir}",
            file=sys.stderr,
        )
        return 2

    current = read_text(index_path)
    curated = strip_block(current)

    # The guide set: every Markdown file in the directory except the index itself.
    names = sorted(
        n
        for n in os.listdir(guides_dir)
        if n.endswith(".md")
        and n != index_name
        and os.path.isfile(os.path.join(guides_dir, n))
    )

    # CONTROL NEEDLE, positive (§11.4.201(7)(b)): the reader must SEE a link the
    # curated body is known to contain, else a zero here would be instrument
    # blindness reported as a complete index.
    curated_links = links_without_fences(curated)
    linked = {os.path.basename(t) for t in curated_links}
    needle = sorted(linked & set(names))
    if not needle:
        print(f"GEN-INDEX-VERDICT\tBLIND\t0\t{len(names)}")
        print(
            "gen_scripts_docs_index: BLIND — the link reader found NO curated link to any "
            "existing guide; an unlinked count under a blind reader is a FALSE-NULL "
            "(§11.4.201(6)), never a measurement",
            file=sys.stderr,
        )
        return 2

    unlinked = [n for n in names if n not in linked]

    # The generated block. `rows` and `existing` are assigned on their own lines
    # so a mutant can target them by name (§1.1 paired mutation).
    rows = []
    for name in unlinked:
        desc = first_sentence(overview_of(os.path.join(guides_dir, name)))
        if not desc:
            desc = "_no `## Overview` heading in this guide_"
        rows.append(f"| [`{name[:-3]}`]({name}) | {cell(desc)} |")

    if rows:
        block = "\n".join(
            [
                BEGIN
                + " — generated by scripts/testing/gen_scripts_docs_index.py --write; "
                "do not edit by hand -->",
                BLOCK_TITLE,
                "",
                f"These {len(rows)} guide(s) are not linked by the curated area sections above.",
                "They are listed here so that no guide under `docs/scripts/` is an orphan (§11.4.212).",
                "Each row is this directory's own file listing, and each description is the first",
                "sentence of that guide's own `## Overview`. To change a row, change its guide, or add",
                "it to a curated section — never edit this block.",
                "",
                "| Guide | Overview — first sentence of the guide's own `## Overview` |",
                "| --- | --- |",
            ]
            + rows
            + ["", END]
        )
        rendered = curated.rstrip("\n") + "\n\n" + block + "\n"
    else:
        rendered = curated.rstrip("\n") + "\n"

    # A gap line means "this guide is NOT indexed and a write would add it". It
    # must therefore appear ONLY when the index is actually stale. Emitting it on
    # a PASS reported every already-generated row as a gap — measured 2026-12-07:
    # 197 gap lines beside `PASS 0 1554`, i.e. a diagnostic contradicting the
    # verdict it accompanies (§11.4.201: an instrument must not report a
    # condition it can see to be absent).
    def dump_gaps():
        if args.quiet:
            return
        for name in unlinked:
            print(f"GEN-INDEX-GAP\t{name}")

    if rendered == current:
        print(f"GEN-INDEX-VERDICT\tPASS\t0\t{len(names)}")
        if not args.quiet:
            print(
                f"gen_scripts_docs_index: PASS — all {len(names)} guide(s) are linked from "
                f"{args.index}"
            )
        return 0

    if args.write:
        tmp = index_path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as fh:
            fh.write(rendered)
        os.replace(tmp, index_path)
        dump_gaps()
        print(f"GEN-INDEX-VERDICT\tPASS\t{len(unlinked)}\t{len(names)}")
        if not args.quiet:
            print(
                f"gen_scripts_docs_index: wrote {len(unlinked)} row(s) into {args.index} "
                f"({len(names)} guide(s) total)"
            )
        return 0

    dump_gaps()
    print(f"GEN-INDEX-VERDICT\tFAIL\t{len(unlinked)}\t{len(names)}")
    print(
        f"gen_scripts_docs_index: FAIL — {len(unlinked)} of {len(names)} guide(s) are not "
        f"linked from {args.index}; run with --write to regenerate the block (§11.4.212)",
        file=sys.stderr,
    )
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
