#!/usr/bin/env python3
"""anchor_block_scan.py — the ONE anchor-link-block extractor (§11.4.227(B)).

── Purpose ──────────────────────────────────────────────────────────────────
§11.4.227(B) forbids the presence-greps idiom ("the anchor literal occurs at
least once") and replaces it with BLOCK-START counting: an anchor is *defined*
by a line-anchored heading, never by a mid-body mention, which is a CARRIER and
never counts. Three separate §11.4.227(B) obligations all need the same
extraction, so it lives here ONCE and both gates call it by reference
(§11.4.227 "no second implementation exists", §11.4.251):

  * `CM-ANCHOR-BLOCK-INTEGRITY`   — exactly ONE block-start per anchor per file
                                    (0 = absence, >1 = DUPLICATION).
  * `CM-GEMINI-MD-LOCKSTEP`       — the per-agent carrier mirrors restate the
                                    same anchor ids and do not lag in depth.

── The two block forms (§11.4.35 context carriers) ─────────────────────────
The canonical `Constitution.md` defines an anchor with a markdown heading:

    ### §11.4.30 — .gitignore + No-Versioned-Build-Artifacts Mandate …

The per-agent carriers (`AGENTS.md` / `CLAUDE.md` / `GEMINI.md` / `QWEN.md`)
are compact summaries and define an anchor with a bold-led paragraph:

    **§11.4.30 — .gitignore + No-Versioned-Build-Artifacts Mandate …**

Both are recognised; a file declares which form it uses (DATA, not a guess).

── FULL DOTTED IDS (§11.4.227(B), the measured prefix-match defect) ─────────
The id is captured WHOLE: `§11.4.10.A` is `§11.4.10.A` and is NOT counted as a
second `§11.4.10`. A prefix-matching extractor reported the sub-anchor
`### §11.4.10.A — Pre-store credential leak audit` as a DUPLICATE of its parent
`### §11.4.10 — Credentials-handling mandate` on this corpus (measured
2026-12-06: 5 phantom duplicates, 0 real). That is a §11.4.201(1)
false-positive refusal, and the reason this file exists rather than an inline
regex in each gate.

── A mid-body citation is never a block ────────────────────────────────────
The pattern is anchored at column 1 of the line. `See **§11.4.10 — …** for …`
is a citation carrier and is not extracted; the gate's control needle asserts
this negative case explicitly (§11.4.201(7)(b)).

── Usage ───────────────────────────────────────────────────────────────────
  anchor_block_scan.py --file PATH --form heading|bold
  anchor_block_scan.py --help

── Inputs ──────────────────────────────────────────────────────────────────
  --file PATH        the governance file to scan.
  --form heading     `^#{1,6} <space> §11.4.N[.X]` block starts.
  --form bold        `^**§11.4.N[.X]` block starts.

── Outputs ─────────────────────────────────────────────────────────────────
  One `id<TAB>line<TAB>title` row per block-start, in file order, on stdout.
  Zero rows is a legitimate result (the CALLER decides whether that is BLIND —
  §11.4.201(6): an empty result and a blind instrument are different facts).

── Side-effects ────────────────────────────────────────────────────────────
  None. Read-only.

── Dependencies ────────────────────────────────────────────────────────────
  python3 (3.6+). No third-party module, no network.

── Cross-references ────────────────────────────────────────────────────────
  §11.4.227(B) (block-start integrity), §11.4.157 (carrier lockstep),
  §11.4.201(6)/(7) (false-null / control needle), §11.4.6, §1.1.
  Callers: scripts/gates/cm_anchor_block_integrity.sh,
           scripts/gates/cm_gemini_md_lockstep.sh.
  Guide: docs/scripts/anchor_block_scan.md.

── Exit codes ──────────────────────────────────────────────────────────────
  0 extracted (including zero rows) · 2 usage error or unreadable file.

Classification: universal (§11.4.17).
"""

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
import re
import sys

for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the `.split()` call IS the canonical form git_env_class_census.py detects via AST (py_top_scrub requires a Call to .split() on a str constant); a list literal silently reads as an ineffective scrub
    _ge_os.environ.pop(_ge_v, None)

# The id must be followed by a non-id character (or end of line) so a
# sub-anchor never prefix-matches its parent, and a bare number never swallows
# a longer one (§11.4.227(B) full-dotted capture).
ID = r"§11\.4\.\d+(?:\.[A-Za-z0-9]+)*"
_END = r"(?=[\s—:-]|$)"

FORMS = {
    "heading": re.compile(r"^#{1,6}[ \t]+(" + ID + r")" + _END),
    "bold": re.compile(r"^\*\*(" + ID + r")" + _END),
}

def usage(rc=2):
    sys.stderr.write("usage: anchor_block_scan.py --file PATH --form heading|bold\n")
    sys.exit(rc)

def main(argv):
    path = form = None
    i = 1
    while i < len(argv):
        a = argv[i]
        if a in ("-h", "--help"):
            sys.stdout.write(__doc__ or "")
            return 0
        if a in ("--file", "--form"):
            if i + 1 >= len(argv):
                usage()
            if a == "--file":
                path = argv[i + 1]
            else:
                form = argv[i + 1]
            i += 2
            continue
        sys.stderr.write(f"anchor_block_scan.py: unknown arg {a!r}\n")
        usage()
    if not path or form not in FORMS:
        usage()

    pat = FORMS[form]
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as fh:
            lines = fh.read().split("\n")
    except OSError as exc:
        sys.stderr.write(f"anchor_block_scan.py: cannot read {path}: {exc}\n")
        return 2

    out = []
    for n, line in enumerate(lines, 1):
        m = pat.match(line)
        if not m:
            continue
        title = line[m.end() :].strip().strip("*").strip()
        out.append(f"{m.group(1)}\t{n}\t{title}")
    if out:
        try:
            sys.stdout.write("\n".join(out) + "\n")
        except BrokenPipeError:  # a pager/head closed the pipe; not an error
            return 0
    return 0

if __name__ == "__main__":
    sys.exit(main(sys.argv))
