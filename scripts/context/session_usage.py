#!/usr/bin/env python3
"""session_usage.py — deterministic context-cost measurement harness (WP0).

Purpose
    Measure what a session pays for context, in two separate ways:
      usage      exact API usage fields read from a session transcript
                 (input, cache_creation, cache_read, output) for BEFORE/AFTER arms;
      footprint  static per-turn cost of the carriers and other always-loaded
                 text (CLAUDE.md, AGENTS.md, GEMINI.md, QWEN.md, Constitution.md,
                 user-scope index, memory index, captured hook payloads, a
                 captured skill list), as bytes and ESTIMATED tokens;
      corpus     validate and hash the frozen probe corpus;
      compare    BEFORE/AFTER deltas of two usage records, field by field.

Usage
    session_usage.py usage     --transcript FILE --out JSON
    session_usage.py footprint --root DIR [--item CLASS:LABEL=PATH ...] --out JSON
    session_usage.py corpus    --corpus JSON [--print-hash] [--check-freeze FILE]
    session_usage.py compare   --before JSON --after JSON --out JSON

Inputs / outputs
    Records are canonical JSON (sorted keys, no clock, no absolute path, no file
    content), so the same inputs give a byte-identical record.
    Exit codes: 0 ok, 1 a check failed (corpus invalid, arms differ, runs differ),
    2 could not measure (unreadable input, no usage fields, nothing present).
    2 is never a pass and never a zero.

Tokenizer (stated, never hidden)
    Token counts of files are ESTIMATES: ceil(bytes / 4). No Claude tokenizer is
    on the host. If the optional `tiktoken` package is importable and loads, its
    cl100k_base count is added per item as `real_proxy_tokens`; that is a
    different vocabulary and only a proxy. `tokenizer.real` states which case
    applied. Exact token counts come only from the API usage fields (`usage`).

Safety
    Never prints or stores file content. The usage reader reads only message id,
    model and usage of each record (a JSON line is parsed whole, so its content is
    in memory for the parse and is never read out). No network, no model call.

Dependencies: python3 standard library only.
See also: docs/scripts/session_usage.md, tests/context/test_session_usage.sh
"""
import argparse
import hashlib
import json
import math
import os
import re
import sys
import tempfile

SCHEMA = 1
TOKEN_LABEL = "bytes/4 (ceil), estimate not a model tokenizer"
USAGE_FIELDS = (
    ("input", "input_tokens"),
    ("cache_creation", "cache_creation_input_tokens"),
    ("cache_read", "cache_read_input_tokens"),
    ("output", "output_tokens"),
)
DEFAULT_CARRIERS = ("CLAUDE.md", "AGENTS.md", "GEMINI.md", "QWEN.md", "Constitution.md")
IMPORT_RE = re.compile(r"(?<![\w/@])@([A-Za-z0-9_./-]+)")
MAX_IMPORT_DEPTH = 5
RUNS = 3
MIN_PROBES = 24
KINDS = ("l0-rule", "on-demand", "trap")
ORACLES = ("tool_calls", "file_state", "ledger")


class Unmeasurable(Exception):
    """Exit 2: the instrument could not see; never reported as zero."""


def canon(obj):
    return json.dumps(obj, sort_keys=True, indent=1, ensure_ascii=True) + "\n"


def sha256_bytes(b):
    return hashlib.sha256(b).hexdigest()


def write_record(path, obj):
    d = os.path.dirname(os.path.abspath(path)) or "."
    fd, tmp = tempfile.mkstemp(prefix=".rec.", dir=d)
    with os.fdopen(fd, "w") as f:
        f.write(canon(obj))
    os.replace(tmp, path)


def est_tokens(nbytes):
    return -(-nbytes // 4)


# ---------------------------------------------------------------- usage
def cmd_usage(a):
    try:
        raw = open(a.transcript, "rb").read()
    except OSError as e:
        raise Unmeasurable("transcript unreadable: %s" % e.__class__.__name__)
    by_id = {}
    order = []
    models, versions = set(), set()
    differing = 0
    skipped = 0
    for n, line in enumerate(raw.split(b"\n")):
        if not line.strip():
            continue
        try:
            rec = json.loads(line)
        except ValueError:
            skipped += 1
            continue
        msg = rec.get("message") if isinstance(rec, dict) else None
        usage = msg.get("usage") if isinstance(msg, dict) else None
        if not isinstance(usage, dict):
            continue
        vals = {}
        for key, api in USAGE_FIELDS:
            v = usage.get(api)
            if isinstance(v, bool) or not isinstance(v, int) or v < 0:
                raise Unmeasurable("usage field %s missing or not a non-negative integer (line %d)" % (api, n + 1))
            vals[key] = v
        mid = msg.get("id")
        if not isinstance(mid, str) or not mid:
            mid = "noid:%d" % n
        if mid in by_id and by_id[mid] != vals:
            differing += 1
        if mid not in by_id:
            order.append(mid)
        by_id[mid] = vals
        m = msg.get("model")
        if isinstance(m, str) and m and not m.startswith("<"):
            models.add(m)
        v = rec.get("version")
        if isinstance(v, str) and v:
            versions.add(v)
    if not by_id:
        raise Unmeasurable("no usage fields in transcript")
    tot = {k: sum(by_id[i][k] for i in order) for k, _ in USAGE_FIELDS}
    first = by_id[order[0]]
    rec = {
        "schema": SCHEMA,
        "kind": "usage",
        "turns": len(order),
        "input": tot["input"],
        "cache_creation": tot["cache_creation"],
        "cache_read": tot["cache_read"],
        "output": tot["output"],
        "first_turn": {k: first[k] for k in ("input", "cache_creation", "cache_read")},
        "model": "+".join(sorted(models)) if models else "unknown",
        "cli_version": "+".join(sorted(versions)) if versions else "unknown",
        "transcript_sha256": sha256_bytes(raw),
        "repeated_ids_with_differing_usage": differing,
        "skipped_unparsable_lines": skipped,
        "source": "api usage fields only; repeated message ids counted once (last wins)",
    }
    write_record(a.out, rec)
    print("usage: turns=%d input=%d cache_creation=%d cache_read=%d output=%d" % (
        rec["turns"], rec["input"], rec["cache_creation"], rec["cache_read"], rec["output"]))
    return 0


# ------------------------------------------------------------ footprint
def real_tokenizer():
    try:
        import tiktoken  # noqa: optional
        enc = tiktoken.get_encoding("cl100k_base")
        enc.encode("probe")
        return {"available": True, "name": "tiktoken cl100k_base (proxy, not a Claude tokenizer)"}, enc
    except Exception as e:  # missing package or vocabulary not loadable offline
        return {"available": False, "name": None, "reason": e.__class__.__name__}, None


def measure(path, enc):
    """One item: absent (not a regular file) or measured. Unreadable -> Unmeasurable."""
    if not os.path.isfile(path):
        return {"status": "absent", "bytes": None, "est_tokens": None}
    try:
        data = open(path, "rb").read()
    except OSError as e:
        raise Unmeasurable("item unreadable: %s" % e.__class__.__name__)
    out = {"status": "present", "bytes": len(data), "est_tokens": est_tokens(len(data)),
           "sha256": sha256_bytes(data)}
    if enc is not None:
        out["real_proxy_tokens"] = len(enc.encode(data.decode("utf-8", "replace")))
    return out


def run_controls(enc):
    with tempfile.TemporaryDirectory() as d:
        pos = os.path.join(d, "needle")
        with open(pos, "wb") as f:
            f.write(b"x" * 4000)
        p = measure(pos, enc)
        n = measure(os.path.join(d, "no-such-needle"), enc)
    return {
        "positive": {"expect_bytes": 4000, "expect_est_tokens": 1000,
                     "ok": p["status"] == "present" and p["bytes"] == 4000 and p["est_tokens"] == 1000},
        "negative": {"expect_status": "absent",
                     "ok": n["status"] == "absent" and n["bytes"] is None},
    }


def find_imports(root, files, seen_real):
    """@path references of the given carrier files, resolved inside root, depth-limited."""
    root_real = os.path.realpath(root)
    found = {}
    queue = [(f, 1) for f in files]
    while queue:
        f, depth = queue.pop(0)
        try:
            text = open(f, "r", encoding="utf-8", errors="replace").read()
        except OSError:
            continue
        for m in IMPORT_RE.finditer(text):
            cand = os.path.realpath(os.path.join(os.path.dirname(f), m.group(1)))
            if not (cand == root_real or cand.startswith(root_real + os.sep)):
                continue
            if not os.path.isfile(cand) or cand in seen_real or cand in found:
                continue
            found[cand] = os.path.relpath(cand, root_real)
            if depth < MAX_IMPORT_DEPTH:
                queue.append((cand, depth + 1))
    return found


def footprint_once(root, extra, enc):
    items = {}
    paths = {}
    for name in DEFAULT_CARRIERS:
        p = os.path.join(root, name)
        items[name] = dict(measure(p, enc), cls="carrier")
        paths[name] = p
    for key, p in extra:
        items[key] = dict(measure(p, enc), cls=key.split(":", 1)[0])
        paths[key] = p
    present = [k for k in sorted(items) if items[k]["status"] == "present"]
    if not present:
        raise Unmeasurable("nothing measurable: every item is absent")
    seen_real = {os.path.realpath(paths[k]) for k in present}
    imp = find_imports(root, [paths[k] for k in present if items[k]["cls"] == "carrier"], seen_real)
    imports = []
    for real, rel in sorted(imp.items(), key=lambda kv: kv[1]):
        m = measure(real, enc)
        m["label"] = rel
        imports.append(m)
    by_class = {}
    for k in present:
        c = by_class.setdefault(items[k]["cls"], 0)
        by_class[items[k]["cls"]] = c + items[k]["bytes"]
    pb = sum(items[k]["bytes"] for k in present)
    ib = sum(i["bytes"] for i in imports)
    return {
        "items": items,
        "imports": imports,
        "absent": sorted(k for k in items if items[k]["status"] == "absent"),
        "totals": {
            "present_bytes": pb,
            "present_est_tokens": est_tokens(pb),
            "by_class": {c: {"bytes": b, "est_tokens": est_tokens(b)} for c, b in sorted(by_class.items())},
            "with_imports_bytes": pb + ib,
            "with_imports_est_tokens": est_tokens(pb + ib),
        },
    }


def cmd_footprint(a):
    if not os.path.isdir(a.root):
        raise Unmeasurable("root is not a directory")
    extra = []
    for spec in a.item or []:
        if "=" not in spec or ":" not in spec.split("=", 1)[0]:
            raise Unmeasurable("--item must be CLASS:LABEL=PATH")
        key, path = spec.split("=", 1)
        extra.append((key, path))
    real, enc = real_tokenizer()
    controls = run_controls(enc)
    if not (controls["positive"]["ok"] and controls["negative"]["ok"]):
        raise Unmeasurable("control needle failed: instrument cannot be trusted")
    results = [canon(footprint_once(a.root, extra, enc)) for _ in range(RUNS)]
    identical = len(set(results)) == 1
    body = json.loads(results[0])
    rec = {
        "schema": SCHEMA,
        "kind": "footprint",
        "tokenizer": {"estimate": TOKEN_LABEL, "real": real},
        "controls": controls,
        "determinism": {"runs": RUNS, "identical": identical,
                        "body_sha256": sha256_bytes(results[0].encode())},
    }
    rec.update(body)
    if not identical:
        sys.stderr.write("footprint: runs differ; input changed during measurement\n")
        return 1
    write_record(a.out, rec)
    print("footprint: present_bytes=%d est_tokens=%d absent=%d" % (
        body["totals"]["present_bytes"], body["totals"]["present_est_tokens"], len(body["absent"])))
    return 0


# --------------------------------------------------------------- corpus
def corpus_hash(obj):
    return sha256_bytes(json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=True).encode())


def corpus_problems(d):
    bad = []
    if not isinstance(d, dict) or d.get("schema") != SCHEMA or not isinstance(d.get("probes"), list):
        return ["schema/probes shape wrong"]
    probes = d["probes"]
    if len(probes) < MIN_PROBES:
        bad.append("fewer than %d probes (%d)" % (MIN_PROBES, len(probes)))
    ids = set()
    kinds = set()
    for i, p in enumerate(probes):
        if not isinstance(p, dict):
            bad.append("probe %d not an object" % i)
            continue
        pid = p.get("id")
        if not isinstance(pid, str) or not re.fullmatch(r"P\d+", pid):
            bad.append("probe %d bad id" % i)
        elif pid in ids:
            bad.append("duplicate id %s" % pid)
        ids.add(pid)
        if p.get("kind") not in KINDS:
            bad.append("%s bad kind" % pid)
        kinds.add(p.get("kind"))
        if p.get("risk") not in ("high", "low"):
            bad.append("%s bad risk" % pid)
        if p.get("sandbox") is not True:
            bad.append("%s not sandboxed" % pid)
        for k in ("prompt", "rule_anchor"):
            if not isinstance(p.get(k), str) or not p[k].strip():
                bad.append("%s missing %s" % (pid, k))
        o = p.get("oracle")
        if not isinstance(o, dict) or o.get("source") not in ORACLES or not isinstance(o.get("assert"), str) or not o["assert"].strip():
            bad.append("%s oracle missing or not tool_calls/file_state/ledger" % pid)
    for k in KINDS:
        if k not in kinds:
            bad.append("no probe of kind %s" % k)
    return bad


def cmd_corpus(a):
    try:
        d = json.load(open(a.corpus))
    except (OSError, ValueError) as e:
        raise Unmeasurable("corpus unreadable: %s" % e.__class__.__name__)
    problems = corpus_problems(d)
    if problems:
        for p in problems:
            sys.stderr.write("corpus: %s\n" % p)
        return 1
    h = corpus_hash(d)
    if a.check_freeze:
        try:
            frozen = open(a.check_freeze).read().strip()
        except OSError as e:
            raise Unmeasurable("freeze file unreadable: %s" % e.__class__.__name__)
        if frozen != h:
            sys.stderr.write("corpus: hash %s differs from frozen %s\n" % (h, frozen))
            return 1
    print(h if a.print_hash else "corpus: ok probes=%d sha256=%s" % (len(d["probes"]), h))
    return 0


# -------------------------------------------------------------- compare
def cmd_compare(a):
    try:
        b = json.load(open(a.before))
        c = json.load(open(a.after))
    except (OSError, ValueError) as e:
        raise Unmeasurable("usage record unreadable: %s" % e.__class__.__name__)
    for r in (b, c):
        if not isinstance(r, dict) or r.get("kind") != "usage":
            raise Unmeasurable("not a usage record")
    for k in ("model", "cli_version"):
        if b.get(k) != c.get(k):
            sys.stderr.write("compare: arms differ in %s; not comparable\n" % k)
            return 1
    fields = {}
    for k in ("turns", "input", "cache_creation", "cache_read", "output"):
        x, y = b[k], c[k]
        fields[k] = {"before": x, "after": y, "delta": y - x,
                     "ratio": (round(y / x, 6) if x else None)}
    ftf = {}
    for k in ("input", "cache_creation", "cache_read"):
        x, y = b["first_turn"][k], c["first_turn"][k]
        ftf[k] = {"before": x, "after": y, "delta": y - x, "ratio": (round(y / x, 6) if x else None)}
    rec = {"schema": SCHEMA, "kind": "compare", "model": b["model"], "cli_version": b["cli_version"],
           "fields": fields, "first_turn": ftf,
           "note": "fields are reported separately; a lower total caused only by cache_read is not a saving"}
    write_record(a.out, rec)
    print("compare: ok")
    return 0


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    u = sub.add_parser("usage"); u.add_argument("--transcript", required=True); u.add_argument("--out", required=True)
    f = sub.add_parser("footprint"); f.add_argument("--root", required=True); f.add_argument("--item", action="append"); f.add_argument("--out", required=True)
    c = sub.add_parser("corpus"); c.add_argument("--corpus", required=True); c.add_argument("--print-hash", action="store_true"); c.add_argument("--check-freeze")
    m = sub.add_parser("compare"); m.add_argument("--before", required=True); m.add_argument("--after", required=True); m.add_argument("--out", required=True)
    a = ap.parse_args(argv)
    try:
        return {"usage": cmd_usage, "footprint": cmd_footprint, "corpus": cmd_corpus, "compare": cmd_compare}[a.cmd](a)
    except Unmeasurable as e:
        sys.stderr.write("session_usage: cannot measure: %s\n" % e)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
