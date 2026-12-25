#!/usr/bin/env python3
"""footprint.py — measure the generated context layers of the delivery layers and judge it (WP2).

Purpose
    Context-efficiency plan, WP2 and gate CM-CONTEXT-FOOTPRINT-BUDGET. Measures, per layer and per
    carrier form, the bytes and a token proxy (ceil(bytes / 4); NOT a tokenizer count, and said so in
    the output), writes the measurement as a machine-written JSON file, and judges it:
      FAIL   L0 core over its budget; core form (L0 + L1) over its limit; cards form over its limit;
             L1 over its limit; a core anchor named in config/context/core_required.json missing from
             core.md or no longer saying its required phrases; a date, host path or project-specific path in core.md; a layer stale versus canon
             (scripts/context/build_layers.py --check reports drift: one implementation, no second one).
      BLIND  the measurement cannot be taken: a layer file missing or empty, the limits or the core data
             unreadable, the builder missing or crashed, or either control needle fails. BLIND is
             never a pass.
Usage
    footprint.py [--root DIR] [--out FILE] [--builder FILE]
    --root     repository root (default: the checkout holding this script)
    --out      write the measurement JSON here (sorted keys, no clock, no host path)
    --builder  the build_layers.py to run for the staleness check (default: <root>/scripts/context/build_layers.py)
Exit codes
    0 PASS   1 FAIL   2 BLIND
Controls (section 11.4.273)
    positive: a scratch file of exactly 4,000 bytes measured through the same function must give
    4,000 bytes and 1,000 estimated tokens; negative: a path that does not exist must be reported
    absent, never zero bytes. A failing control makes the whole measurement BLIND.
Side-effects: writes only --out; the staleness check writes only to a temporary directory it removes.
See also: docs/scripts/footprint.md, scripts/gates/cm_context_footprint_budget.sh,
    docs/superpowers/plans/2026-12-24-context-efficiency.md (WP2)
"""
from __future__ import annotations
import os as _ge_os  # git-env-hermetic
for _v in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_PREFIX", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY",
           "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_NAMESPACE", "GIT_SHALLOW_FILE", "GIT_GRAFT_FILE",
           "GIT_REPLACE_REF_BASE", "GIT_NO_REPLACE_OBJECTS", "GIT_QUARANTINE_PATH", "GIT_INTERNAL_SUPER_PREFIX"):
    _ge_os.environ.pop(_v, None)
import argparse
import hashlib
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
DEFAULT_ROOT = HERE.parent.parent
DATE_RE = re.compile(r"\d{4}[-/.]\d{1,2}[-/.]\d{1,2}|\b\d{1,2}(?:st|nd|rd|th)? (?:(?:January|February|March|April|May|June|July|August|September|October|November|December|Jan|Feb|Mar|Apr|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec))\b,? \d{4}|\b(?:(?:January|February|March|April|May|June|July|August|September|October|November|December|Jan|Feb|Mar|Apr|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec))\.? \d{1,2}(?:st|nd|rd|th)?,? \d{4}|\b(?:January|February|March|April|May|June|July|August|September|October|November|December|Jan|Feb|Mar|Apr|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)\.?,? \d{4}\b|\b\d{1,2}[/.-]\d{1,2}[/.-]\d{4}\b|\b(?:19|20)\d{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])\b", re.I)
HOST_PATH_RE = re.compile(r"(?<![\w.])(?:/(?:home|mnt|Users|tmp|root|var|opt|srv)/|~/)")
CARRIERS = ("CLAUDE.md", "AGENTS.md", "GEMINI.md", "QWEN.md")


def est_tokens(n: int) -> int:
    return -(-n // 4)


def measure_file(p: Path):
    """Return a measurement dict; an absent or unreadable file is status 'absent', never zero bytes."""
    try:
        b = p.read_bytes()
    except OSError:
        return {"status": "absent"}
    return {"status": "present", "bytes": len(b), "est_tokens": est_tokens(len(b)),
            "sha256": hashlib.sha256(b).hexdigest()}


def controls():
    ok = True
    with tempfile.TemporaryDirectory() as td:
        f = Path(td) / "needle.bin"
        f.write_bytes(b"x" * 4000)
        pos = measure_file(f)
        pos_ok = pos.get("status") == "present" and pos.get("bytes") == 4000 and pos.get("est_tokens") == 1000
        neg = measure_file(Path(td) / "does-not-exist")
        neg_ok = neg.get("status") == "absent"
    return {"positive": {"expect_bytes": 4000, "expect_est_tokens": 1000, "ok": pos_ok},
            "negative": {"expect_status": "absent", "ok": neg_ok}}, pos_ok and neg_ok


def carrier_rows(root: Path):
    rows = []
    cfg = root / "config" / "carrier_forms.tsv"
    declared = {}
    if cfg.is_file():
        for ln in cfg.read_text(encoding="utf-8").splitlines():
            if not ln.strip() or ln.lstrip().startswith("#"):
                continue
            c = ln.split("\t")
            if len(c) >= 3:
                declared[c[0]] = (c[1], c[2])
    for name in CARRIERS:
        form, full = declared.get(name, ("undeclared", None))
        row = {"name": name, "declared_form": form, "as_shipped": measure_file(root / name)}
        if full:
            row["full_text"] = measure_file(root / full)
        rows.append(row)
    return rows


def rule_segment(text: str, anchor: str):
    """The whitespace-collapsed text of the core.md rule line for `anchor`, or None when there is none."""
    m = re.search(r"^- \*\*[^\n]*?\*\* \(" + re.escape(anchor) + r"\): ", text, re.M)
    if not m:
        return None
    rest = text[m.end():]
    e = re.search(r"\n(?:- \*\*|## )", rest)
    return " ".join((rest[:e.start()] if e else rest).split())


def run_builder(builder: Path, root: Path):
    """Run build_layers.py --check; returns (rc, stderr tail). rc outside 0/1 is BLIND."""
    try:
        r = subprocess.run(
            [sys.executable, "-I", str(builder), "--check", "--source", str(root / "Constitution.md"),
             "--out", str(root / "progressive"), "--config", str(root / "config" / "context")],
            capture_output=True, text=True, timeout=600)
    except (OSError, subprocess.SubprocessError) as e:
        return 2, f"builder could not run: {type(e).__name__}"
    if "Traceback (most recent call last)" in (r.stderr or ""):
        return 2, "builder crashed with a traceback"
    return r.returncode, (r.stderr or "").strip()[-600:]


def _main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--root", default=str(DEFAULT_ROOT))
    ap.add_argument("--out")
    ap.add_argument("--builder")
    a = ap.parse_args(argv)
    root = Path(a.root)
    builder = Path(a.builder) if a.builder else root / "scripts" / "context" / "build_layers.py"
    blind, fail = [], []
    ctl, ctl_ok = controls()
    if not ctl_ok:
        blind.append("a control needle failed: the instrument cannot see")
    prog = root / "progressive"
    layers = {"l0": measure_file(prog / "core.md"), "l1": measure_file(prog / "index.md"),
              "l2": measure_file(prog / "cards.json")}
    for k, f in (("l0", "core.md"), ("l1", "index.md"), ("l2", "cards.json")):
        m = layers[k]
        if m["status"] != "present":
            blind.append(f"{k}: progressive/{f} is missing or unreadable")
        elif m["bytes"] == 0:
            blind.append(f"{k}: progressive/{f} is empty")
    limits = None
    try:
        limits = json.loads((root / "config" / "context" / "layer_limits.json").read_text(encoding="utf-8"))
        for k in ("l0_budget_bytes", "l1_max_bytes", "core_form_limit_bytes", "cards_form_limit_bytes"):
            if not isinstance(limits.get(k), int):
                raise ValueError(k)
    except (OSError, ValueError, AttributeError, TypeError) as e:
        blind.append(f"config/context/layer_limits.json unreadable or incomplete ({type(e).__name__})")
        limits = None
    req = None
    try:
        req = json.loads((root / "config" / "context" / "core_required.json").read_text(encoding="utf-8"))
        if not isinstance(req, dict) or not isinstance(req.get("rules"), dict) or not req["rules"] \
                or not isinstance(req.get("status_phrases"), list) or not req["status_phrases"] \
                or not all(isinstance(v, list) and v and all(isinstance(x, str) and x for x in v) for v in req["rules"].values()):
            raise ValueError("shape")
    except (OSError, ValueError) as e:
        blind.append(f"config/context/core_required.json unreadable or malformed ({type(e).__name__})")
        req = None
    if not (root / "Constitution.md").is_file():
        blind.append("Constitution.md unreadable: staleness cannot be judged")
    if not builder.is_file():
        blind.append(f"builder not readable: {builder.name}")
    rc = None
    if not blind:
        rc, tail = run_builder(builder, root)
        if rc == 1:
            fail.append("a layer is stale versus canon or drifted (build_layers.py --check): " + tail.replace("\n", " | ")[:300])
        elif rc != 0:
            blind.append(f"build_layers.py --check could not complete (exit {rc})")
    forms = {}
    if layers["l0"]["status"] == "present" and layers["l1"]["status"] == "present":
        b0, b1 = layers["l0"]["bytes"], layers["l1"]["bytes"]
        b2 = layers["l2"].get("bytes", 0)
        forms["core"] = {"bytes": b0 + b1, "est_tokens": est_tokens(b0 + b1)}
        forms["cards"] = {"bytes": b0 + b1 + b2, "est_tokens": est_tokens(b0 + b1 + b2)}
    if limits and not blind:
        b0, b1 = layers["l0"]["bytes"], layers["l1"]["bytes"]
        if b0 > limits["l0_budget_bytes"]:
            fail.append(f"L0 core is {b0} B, over its budget of {limits['l0_budget_bytes']} B")
        if b1 > limits["l1_max_bytes"]:
            fail.append(f"L1 index is {b1} B, over its limit of {limits['l1_max_bytes']} B")
        if forms["core"]["bytes"] > limits["core_form_limit_bytes"]:
            fail.append(f"core form (L0 + L1) is {forms['core']['bytes']} B, over its limit of {limits['core_form_limit_bytes']} B")
        if forms["cards"]["bytes"] > limits["cards_form_limit_bytes"]:
            fail.append(f"cards form is {forms['cards']['bytes']} B, over its limit of {limits['cards_form_limit_bytes']} B")
    if req and layers["l0"]["status"] == "present" and layers["l0"].get("bytes"):
        text = (prog / "core.md").read_text(encoding="utf-8", errors="replace")
        flat = " ".join(text.split())
        for cid, phrases in req["rules"].items():
            seg = rule_segment(text, cid)
            if seg is None:
                fail.append(f"core anchor {cid} has no rule line in core.md")
                continue
            for ph in phrases:
                if " ".join(ph.split()) not in seg:
                    fail.append(f"core rule {cid} no longer says {ph!r}")
        for need in req["status_phrases"]:
            if " ".join(need.split()) not in flat:
                fail.append(f"core.md lacks the required text {need!r}")
        if DATE_RE.search(text):
            fail.append("core.md holds a date (the always-loaded prefix must be byte-stable)")
        if HOST_PATH_RE.search(text) or "docs/accesses" in text:
            fail.append("core.md holds a host path or a project-specific path")
    verdict = "BLIND" if blind else ("FAIL" if fail else "PASS")
    result = {"schema": "helix.context.footprint/1", "token_proxy": "ceil(bytes/4); not a tokenizer count",
              "verdict": verdict, "layers": layers, "forms": forms, "limits": limits,
              "carriers": carrier_rows(root), "controls": ctl, "blind": blind, "fail": fail}
    if a.out:
        Path(a.out).parent.mkdir(parents=True, exist_ok=True)
        Path(a.out).write_text(json.dumps(result, indent=1, sort_keys=True, ensure_ascii=False) + "\n", encoding="utf-8")
    for k in ("l0", "l1", "l2"):
        m = layers[k]
        print(f"{k.upper():3} : " + (f"{m['bytes']} B, est {m['est_tokens']} tokens" if m["status"] == "present" else "absent"))
    for k, v in forms.items():
        print(f"form {k:5}: {v['bytes']} B, est {v['est_tokens']} tokens (bytes/4, not a tokenizer)")
    for c in result["carriers"]:
        s = c["as_shipped"]
        print(f"carrier {c['name']:10}: " + (f"{s['bytes']} B, est {s['est_tokens']} tokens, declared {c['declared_form']}" if s["status"] == "present" else "absent"))
    for m in blind:
        print("BLIND: " + m, file=sys.stderr)
    for m in fail:
        print("FAIL: " + m, file=sys.stderr)
    print(f"verdict: {verdict}")
    return {"PASS": 0, "FAIL": 1, "BLIND": 2}[verdict]


def main(argv=None):
    """Any crash of the instrument is BLIND (exit 2), never a traceback that reads as FAIL or PASS."""
    try:
        return _main(argv)
    except SystemExit:
        raise
    except Exception as e:  # noqa: BLE001 - the instrument must report blindness, whatever broke
        print(f"BLIND: the footprint instrument crashed ({type(e).__name__}); nothing was judged", file=sys.stderr)
        print("verdict: BLIND")
        return 2


if __name__ == "__main__":
    sys.exit(main())
