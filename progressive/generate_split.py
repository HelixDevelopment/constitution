#!/usr/bin/env python3
"""Deterministic Constitution splitter (02_quality_optimization.md §3.1/§3.2).

Reads ``Constitution.md`` and writes, byte-for-byte reproducibly:

  progressive/core.md        hand-authored lean core (NOT generated; only checked)
  progressive/catalog.json        SLIM layer-2 index: id, title, one-line description,
                                  tags, rule path (no digests, no line ranges)
  progressive/rules_manifest.json integrity layer: per-rule sha256 + source line range,
                                  consumed only by verify/validate, never loaded by
                                  an agent to find a rule
  progressive/rules/<id>.md       one file per clause

Guarantees:
  * PURE FUNCTION of Constitution.md — no timestamps, no host paths, sorted keys,
    '\n' line endings, stable ordering. Running twice yields identical bytes.
  * REJECTS an unknown/malformed anchor rather than silently emitting a file.
  * ``--check`` regenerates into a temp dir and compares hashes against the
    committed artifacts; exits 1 on any drift.

Usage:
  python3 progressive/generate_split.py            # write catalog.json + rules/
  python3 progressive/generate_split.py --check    # verify committed artifacts
"""
from __future__ import annotations
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)

import argparse
import hashlib
import json
import re
import shutil
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "Constitution.md"
OUT = ROOT / "progressive"
CATALOG = OUT / "catalog.json"
MANIFEST = OUT / "rules_manifest.json"
RULES = OUT / "rules"

# A clause heading: '### §11.4.141 — Title' / '## §8. Title' / '### §7.1 ...'
# Two definition styles are used by the source:
#   heading   '### §11.4.141 — Title'
#   bold-prose '**§11.4.182 — Title ...**' (a full clause on one line)
# WP1 (context-efficiency plan) widened the grammar to the same three extra shapes
# scripts/anchors/anchor_lib.py already accepts, so the split and the index agree:
#   '### §11.4.10.A — Title'     a lettered heading         (id suffix '.A')
#   '**§11.4.184(I) — Title**'   a lettered bold clause     (id suffix '(I)')
#   '### 1.1 Title'              a bare numbered heading    (no '§')
CLAUSE_RE = re.compile(r"^(#{2,6})\s+§(\d+(?:\.\d+)*(?:\.[A-Z])?)\.?(?:\s|—|-|$)(.*)$")
BARE_RE = re.compile(r"^(#{3})\s+(\d+\.\d+)(?![\d.])\s+(\S.*)$")
BOLD_RE = re.compile(r"^\*\*§(\d+(?:\.\d+)*(?:\([A-Z]\))?)\s*(?:—|-)\s*(.*?)\*\*")
# WP1 round 2 (review F1): the numbered canon sections '## 1. Title' .. '## 7. Title' and the three
# appendices '## Appendix A — Title' are canon sections with MUST text; they are clauses too.
#   '## 3. Submodule changes ...'      id '3'          (rule file 3.md)
#   '## Appendix B — Recursive ...'    id 'Appendix.B' (rule file Appendix.B.md)
SECTION_RE = re.compile(r"^(##)\s+(\d+)\.\s+(\S.*)$")
APPENDIX_RE = re.compile(r"^(##)\s+Appendix\s+([A-Z])\s*(?:—|-)\s*(\S.*)$")
ID_RE = re.compile(r"\d+(?:\.\d+)*(?:\.[A-Z]|\([A-Z]\))?|Appendix\.[A-Z]")


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def parse(src: Path):
    """Return [(level, id, title, line_start, line_end, text)] in file order."""
    lines = src.read_text(encoding="utf-8").splitlines()
    heads = []
    for i, line in enumerate(lines):
        m = CLAUSE_RE.match(line)
        if m:
            level = len(m.group(1))
            cid = m.group(2)
            title = m.group(3).strip().lstrip("—-").strip()
            heads.append((i, level, cid, title))
            continue
        sec = SECTION_RE.match(line)
        if sec:
            heads.append((i, 2, sec.group(2), sec.group(3).strip()))
            continue
        app = APPENDIX_RE.match(line)
        if app:
            heads.append((i, 2, "Appendix." + app.group(2), app.group(3).strip()))
            continue
        bare = BARE_RE.match(line)
        if bare:
            heads.append((i, 3, bare.group(2), bare.group(3).strip()))
            continue
        b = BOLD_RE.match(line)
        if b:
            # a single-line bold definition: level 3 so any following heading
            # closes it, and it never swallows a nested clause
            heads.append((i, 3, b.group(1), b.group(2).strip()))
    clauses = []
    seen = set()
    for idx, (i, level, cid, title) in enumerate(heads):
        # A rule file carries the clause's OWN text only: it stops at the next
        # clause heading of ANY level, so children are loaded separately instead
        # of being duplicated inside the parent (that is the whole point of
        # progressive disclosure — §11 must not ship every §11.4.x body).
        end = len(lines)
        if idx + 1 < len(heads):
            end = heads[idx + 1][0]
        body = "\n".join(lines[i:end]).rstrip("\n") + "\n"
        if cid in seen:
            raise SystemExit(f"FATAL: duplicate clause id §{cid} at line {i + 1}")
        seen.add(cid)
        if not ID_RE.fullmatch(cid):
            raise SystemExit(f"FATAL: malformed anchor id §{cid} at line {i + 1}")
        clauses.append({
            "id": f"§{cid}",
            "level": level,
            "title": title,
            "line_start": i + 1,
            "line_end": end,
            "text": body,
        })
    if not clauses:
        raise SystemExit("FATAL: no clause headings found")
    return clauses


def rule_file_name(anchor_id: str) -> str:
    """'§11.4.184(I)' -> '11.4.184_I.md'; every other id keeps its text ('§11.4.10.A' -> '11.4.10.A.md')."""
    return re.sub(r"\(([A-Z])\)", r"_\1", anchor_id.lstrip("§")) + ".md"


def one_liner(title: str, text: str, limit: int = 64) -> str:
    """First sentence of the title, else the first prose sentence of the body."""
    candidate = title.strip()
    if not candidate:
        for line in text.splitlines()[1:]:
            s = line.strip()
            if s and not s.startswith(("#", "|", "-", "*", ">")):
                candidate = s
                break
    candidate = re.sub(r"\s+", " ", candidate).strip()
    if len(candidate) > limit:
        candidate = candidate[: limit - 1].rstrip() + "…"
    return candidate


TAG_RULES = [
    ("token-efficiency", ("token", "efficien", "cache", "context")),
    ("testing", ("test", "mutation", "evidence", "gate", "verif")),
    ("anti-bluff", ("bluff", "evidence", "pass", "fail")),
    ("host-safety", ("host", "session", "oom", "suspend", "memory")),
    ("credentials", ("credential", "secret", "key", "password")),
    ("review", ("review", "round", "reviewer")),
    ("git", ("git", "commit", "push", "branch", "submodule")),
    ("build", ("build", "soong", "make", "image")),
    ("governance", ("governance", "constitution", "anchor", "covenant")),
]


def tags_for(text: str) -> list[str]:
    low = text.lower()
    out = [name for name, needles in TAG_RULES if any(n in low for n in needles)]
    return out[:3]


def render_catalog(cat: dict) -> str:
    """Valid JSON, one compact anchor per line: sorted keys, no padding. The
    layer-2 file is read by agents, so whitespace is paid for in tokens."""
    head = {k: v for k, v in cat.items() if k != "anchors"}
    lines = [json.dumps(a, sort_keys=True, ensure_ascii=False, separators=(",", ":"))
             for a in cat["anchors"]]
    top = json.dumps(head, sort_keys=True, ensure_ascii=False, separators=(",", ":"))
    # splice the anchors array in (keys stay sorted: "anchors" sorts first)
    return '{"anchors":[\n' + ",\n".join(lines) + "\n]," + top[1:] + "\n"


def build(src: Path, out_dir: Path) -> dict:
    clauses = parse(src)
    rules_dir = out_dir / "rules"
    rules_dir.mkdir(parents=True, exist_ok=True)
    entries = []
    for c in clauses:
        fname = rule_file_name(c["id"])
        data = c["text"].encode("utf-8")
        (rules_dir / fname).write_bytes(data)
        t = re.sub(r"\s+", " ", c["title"]).strip()
        if len(t) > 80:
            t = t[:79].rstrip() + "…"
        entries.append({
            "id": c["id"],
            "title": t,
            "one_line_description": one_liner(c["title"], c["text"]),
            "tags": tags_for(c["text"]),
            "file": f"progressive/rules/{fname}",
            "line_start": c["line_start"],
            "line_end": c["line_end"],
            "hash": "sha256:" + sha256_bytes(data),
        })
    src_hash = sha256_bytes(src.read_bytes())
    catalog = {
        "schema_version": 2,
        "source": "Constitution.md",
        "source_sha256": src_hash,
        "anchor_count": len(entries),
        "rules_manifest": "progressive/rules_manifest.json",
        "anchors": [{k: e[k] for k in ("id", "title", "one_line_description", "tags", "file")}
                    for e in entries],
    }
    manifest = {
        "schema_version": 1,
        "source": "Constitution.md",
        "source_sha256": src_hash,
        "anchor_count": len(entries),
        "rules": {e["id"]: {"file": e["file"], "hash": e["hash"],
                            "line_start": e["line_start"], "line_end": e["line_end"]}
                  for e in entries},
    }
    (out_dir / "catalog.json").write_text(render_catalog(catalog), encoding="utf-8")
    (out_dir / "rules_manifest.json").write_text(
        json.dumps(manifest, indent=1, sort_keys=True, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    return catalog


def file_hashes(d: Path) -> dict:
    out = {}
    for p in sorted(d.rglob("*")):
        if p.is_file():
            out[str(p.relative_to(d))] = sha256_bytes(p.read_bytes())
    return out


def rules_tree(out: Path) -> dict:
    """Every entry under out/rules/ at any depth, keyed 'rules/<relative path>': files by sha256, anything
    else (a subdirectory, a symlink, a special file) as 'NOT-A-REGULAR-FILE' so it is reported as extra.
    WP1 round 2 (review F5): the old check read only rules/*.md and missed a stray non-.md file or a subdirectory."""
    have = {}
    base = out / "rules"
    if base.is_dir():
        for p in sorted(base.rglob("*")):
            rel = "rules/" + str(p.relative_to(base))
            if p.is_symlink() or not (p.is_file() or p.is_dir()):
                have[rel] = "NOT-A-REGULAR-FILE"
            elif p.is_dir():
                have[rel + "/"] = "DIRECTORY"
            else:
                have[rel] = sha256_bytes(p.read_bytes())
    return have


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--source", default=str(SOURCE))
    ap.add_argument("--out", default=str(OUT))
    a = ap.parse_args()
    src = Path(a.source)
    out = Path(a.out)
    if not src.is_file():
        print(f"FATAL: source missing: {src}", file=sys.stderr)
        return 2

    if a.check:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            build(src, tmp)
            want = file_hashes(tmp)
            have = {}
            for rel in ("catalog.json", "rules_manifest.json"):
                p = out / rel
                if p.is_file():
                    have[rel] = sha256_bytes(p.read_bytes())
            have.update(rules_tree(out))
            missing = sorted(set(want) - set(have))
            extra = sorted(set(have) - set(want))
            drift = sorted(k for k in set(want) & set(have) if want[k] != have[k])
            if missing or extra or drift:
                print("check: DRIFT", file=sys.stderr)
                for k in missing[:10]:
                    print(f"  missing: {k}", file=sys.stderr)
                for k in extra[:10]:
                    print(f"  extra:   {k}", file=sys.stderr)
                for k in drift[:10]:
                    print(f"  differs: {k}", file=sys.stderr)
                return 1
            print(f"check: reproducible ({len(want)} artifact(s), byte-identical)")
            return 0

    cat = build(src, out)
    print(f"generated: {cat['anchor_count']} anchors -> catalog.json + rules_manifest.json + rules/")
    return 0


if __name__ == "__main__":
    sys.exit(main())
