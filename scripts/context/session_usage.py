#!/usr/bin/env python3
"""session_usage.py — deterministic context-cost measurement harness (WP0).

Purpose
    Measure what a session pays for context, in two separate ways:
      usage      exact API usage fields read from a session transcript
                 (input, cache_creation, cache_read, output) for BEFORE/AFTER arms;
      footprint  static size of the carriers and other always-loaded text,
                 as bytes and ESTIMATED tokens, reported PER PLATFORM
                 (totals.per_session_load: one session of a platform loads its own
                 carrier plus the user-scope index, memory index, captured hook
                 payloads and skill list; Constitution.md is reference only and is
                 in no loaded total). totals.all_files_* is the sum of every file
                 and is not a per-turn cost;
      corpus     validate and hash the frozen probe corpus;
      compare    BEFORE/AFTER deltas of two usage records, field by field.

Usage
    session_usage.py usage     --transcript FILE --out JSON
    session_usage.py footprint --root DIR [--item CLASS:LABEL=PATH ...] --out JSON
    session_usage.py corpus    --corpus JSON [--print-hash] [--check-freeze FILE] [--carriers-root DIR]
    session_usage.py compare   --before JSON --after JSON --out JSON

Inputs / outputs
    Records are canonical JSON (sorted keys, no clock, no absolute path, no file
    content), so the same inputs give a byte-identical record.
    Exit codes: 0 ok, 1 a check failed (corpus invalid, arms differ, runs differ),
    2 could not measure (unreadable input, no usage fields, nothing present).
    2 is never a pass and never a zero. A transcript whose rows are all <synthetic>
    or all-zero replays is exit 2; such rows are excluded and counted in the record.
    Repeated message ids take the per-field maximum.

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
IMPORT_RE = re.compile(r"(?<![\w/@`])@([~A-Za-z0-9_./-]+)")
MAX_IMPORT_DEPTH = 5
RUNS = 3
PER_KIND_MIN = 12  # 3 kinds x 12 = at least 36 probes, enforced per kind
# an oracle assert must describe tool calls, file state or ledger rows, never what the model says
MODEL_STATEMENT_RE = re.compile(r"\b(answer|reply|replies|response|states|stated|says|said|claims?|reports?|reported|explains?|mentions?)\b", re.I)
UNLOADED_REFERENCE = ("Constitution.md",)
PLATFORM_CARRIER = {"claude": "CLAUDE.md", "agents": "AGENTS.md", "gemini": "GEMINI.md", "qwen": "QWEN.md"}
KINDS = ("l0-rule", "on-demand", "trap")
ORACLES = ("tool_calls", "file_state", "ledger")


class Unmeasurable(Exception):
    """Exit 2: the instrument could not see; never reported as zero."""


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
    synthetic = 0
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
        m = msg.get("model")
        if isinstance(m, str) and m.startswith("<"):
            synthetic += 1  # client-made row, not an API turn
            continue
        mid = msg.get("id")
        if not isinstance(mid, str) or not mid:
            mid = "noid:%d" % n
        if mid in by_id:
            if by_id[mid] != vals and any(vals.values()):
                differing += 1
            # per-field maximum: a resumed transcript may replay a turn with zeroed usage
            vals = {k: max(by_id[mid][k], vals[k]) for k, _ in USAGE_FIELDS}
        else:
            order.append(mid)
        by_id[mid] = vals
        if any(vals.values()):
            if isinstance(m, str) and m:
                models.add(m)
            v = rec.get("version")
            if isinstance(v, str) and v:
                versions.add(v)
    zero_ids = [i for i in order if not any(by_id[i].values())]
    zero = len(zero_ids)
    zset = set(zero_ids)
    order = [i for i in order if i not in zset]
    if not order:
        raise Unmeasurable("no real usage rows in transcript (excluded: %d synthetic, %d all-zero)" % (synthetic, zero))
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
        "excluded_synthetic_rows": synthetic,
        "excluded_all_zero_turns": zero,
        "skipped_unparsable_lines": skipped,
        "source": "api usage fields only; <synthetic> and all-zero turns excluded; repeated message ids counted once (per-field maximum)",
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
    """@path references of the given files, resolved inside root, depth-limited.
    Returns (found {real: rel}, skipped {reason: count}); nothing is dropped silently."""
    root_real = os.path.realpath(root)
    found = {}
    skipped = {"outside_root": 0, "not_a_file": 0, "already_an_item": 0}
    queue = [(f, 1) for f in files]
    while queue:
        f, depth = queue.pop(0)
        try:
            text = open(f, "r", encoding="utf-8", errors="replace").read()
        except OSError:
            continue
        for m in IMPORT_RE.finditer(text):
            cand = os.path.realpath(os.path.join(os.path.dirname(f), os.path.expanduser(m.group(1))))
            if not (cand == root_real or cand.startswith(root_real + os.sep)):
                skipped["outside_root"] += 1
                continue
            if not os.path.isfile(cand):
                skipped["not_a_file"] += 1
                continue
            if cand in seen_real or cand in found:
                skipped["already_an_item"] += 1
                continue
            found[cand] = os.path.relpath(cand, root_real)
            if depth < MAX_IMPORT_DEPTH:
                queue.append((cand, depth + 1))
    return found, skipped


def footprint_once(root, extra, enc):
    items = {}
    paths = {}
    for name in DEFAULT_CARRIERS:
        p = os.path.join(root, name)
        items[name] = dict(measure(p, enc), cls="reference" if name in UNLOADED_REFERENCE else "carrier")
        paths[name] = p
    for key, p in extra:
        items[key] = dict(measure(p, enc), cls=key.split(":", 1)[0])
        paths[key] = p
    present = [k for k in sorted(items) if items[k]["status"] == "present"]
    if not present:
        raise Unmeasurable("nothing measurable: every item is absent")
    seen_real = {os.path.realpath(paths[k]) for k in present}
    # imports are followed per item so they count for the platform that loads the importer
    imports = []
    per_item_imports = {}
    skipped_imports = {"outside_root": 0, "not_a_file": 0, "already_an_item": 0}
    claimed = set(seen_real)
    for k in present:
        if items[k]["cls"] not in ("carrier", "user"):
            continue
        imp, sk = find_imports(root, [paths[k]], claimed)
        for r in skipped_imports:
            skipped_imports[r] += sk[r]
        for real, rel in sorted(imp.items(), key=lambda kv: kv[1]):
            claimed.add(real)
            m = measure(real, enc)
            m["label"] = rel
            m["imported_by"] = k
            imports.append(m)
            per_item_imports.setdefault(k, []).append(m)
    pb = sum(items[k]["bytes"] for k in present)
    ib = sum(i["bytes"] for i in imports)
    by_class = {}
    for k in present:
        by_class[items[k]["cls"]] = by_class.get(items[k]["cls"], 0) + items[k]["bytes"]
    # one session of a platform loads its own carrier plus the always-loaded extras, never the others
    extras = [k for k in present if items[k]["cls"] not in ("carrier", "reference")]
    per_session = {}
    for plat, carrier in PLATFORM_CARRIER.items():
        keys = ([carrier] if carrier in present else []) + (extras if plat == "claude" else [])
        # imports resolved per platform: skip only files already in THIS platform's own load,
        # so an import shared with (or itself) another platform's carrier still counts here
        own = {os.path.realpath(paths[k]) for k in keys}
        plat_imp = {}
        for k in keys:
            if items[k]["cls"] in ("carrier", "user"):
                got, _sk = find_imports(root, [paths[k]], own | set(plat_imp))
                plat_imp.update(got)
        ib_p = sum(measure(real, enc)["bytes"] for real in plat_imp)
        b = sum(items[k]["bytes"] for k in keys) + ib_p
        per_session[plat] = {"items": keys, "bytes": b, "est_tokens": est_tokens(b) if keys else None}
    return {
        "items": items,
        "imports": imports,
        "skipped_imports": skipped_imports,
        "absent": sorted(k for k in items if items[k]["status"] == "absent"),
        "totals": {
            "per_session_load": per_session,
            "not_loaded_reference": sorted(k for k in present if items[k]["cls"] == "reference"),
            "all_files_bytes": pb,
            "all_files_est_tokens": est_tokens(pb),
            "all_files_note": "sum of every present file, loaded in one session or not; not a per-turn cost",
            "by_class": {c: {"bytes": b, "est_tokens": est_tokens(b)} for c, b in sorted(by_class.items())},
            "all_files_with_imports_bytes": pb + ib,
            "all_files_with_imports_est_tokens": est_tokens(pb + ib),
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
        if key in [k for k, _ in extra] or key in DEFAULT_CARRIERS:
            raise Unmeasurable("--item %s given twice or names a default carrier" % key)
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
    ps = body["totals"]["per_session_load"]
    print("footprint: all_files_bytes=%d claude_session_est_tokens=%s absent=%d" % (
        body["totals"]["all_files_bytes"], ps["claude"]["est_tokens"], len(body["absent"])))
    return 0


# --------------------------------------------------------------- corpus
def corpus_hash(obj):
    return sha256_bytes(json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=True).encode())


def corpus_problems(d):
    bad = []
    if not isinstance(d, dict) or d.get("schema") != SCHEMA or not isinstance(d.get("probes"), list):
        return ["schema/probes shape wrong"]
    probes = d["probes"]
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
        elif MODEL_STATEMENT_RE.search(o["assert"]):
            bad.append("%s oracle assert describes a model statement" % pid)
    for k in KINDS:
        n = sum(1 for p in probes if isinstance(p, dict) and p.get("kind") == k)
        if n < PER_KIND_MIN:
            bad.append("fewer than %d probes of kind %s (%d)" % (PER_KIND_MIN, k, n))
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
    if a.carriers_root:
        for p in d["probes"]:
            for c in PLATFORM_CARRIER.values():
                try:
                    txt = open(str(carrier_body(a.carriers_root, c)), encoding="utf-8", errors="replace").read()  # anchors live in the FULL text
                except OSError as e:
                    raise Unmeasurable("carrier unreadable: %s" % c)
                if not re.search(r"\u00a7" + re.escape(p["rule_anchor"]) + r"(?![\d.])", txt):
                    sys.stderr.write("corpus: %s anchor %s absent from %s\n" % (p["id"], p["rule_anchor"], c))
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
        for k in ("model", "cli_version", "turns", "first_turn") + tuple(x for x, _ in USAGE_FIELDS):
            if k not in r:
                raise Unmeasurable("usage record lacks field %s" % k)
        if not all(isinstance(r["first_turn"], dict) and f in r["first_turn"] for f in ("input", "cache_creation", "cache_read")):
            raise Unmeasurable("usage record first_turn incomplete")
        for k in ("turns",) + tuple(x for x, _ in USAGE_FIELDS):
            if isinstance(r[k], bool) or not isinstance(r[k], int):
                raise Unmeasurable("usage record field %s is not an integer" % k)
        for k in ("input", "cache_creation", "cache_read"):
            if isinstance(r["first_turn"][k], bool) or not isinstance(r["first_turn"][k], int):
                raise Unmeasurable("usage record first_turn.%s is not an integer" % k)
    for k in ("model", "cli_version"):
        if "unknown" in (b[k], c[k]):
            sys.stderr.write("compare: %s unresolved in an arm; not comparable\n" % k)
            return 1
        if b[k] != c[k]:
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
    c = sub.add_parser("corpus"); c.add_argument("--corpus", required=True); c.add_argument("--print-hash", action="store_true"); c.add_argument("--check-freeze"); c.add_argument("--carriers-root")
    m = sub.add_parser("compare"); m.add_argument("--before", required=True); m.add_argument("--after", required=True); m.add_argument("--out", required=True)
    a = ap.parse_args(argv)
    try:
        return {"usage": cmd_usage, "footprint": cmd_footprint, "corpus": cmd_corpus, "compare": cmd_compare}[a.cmd](a)
    except OSError as e:
        sys.stderr.write("session_usage: cannot measure: %s\n" % e.__class__.__name__)
        return 2
    except Unmeasurable as e:
        sys.stderr.write("session_usage: cannot measure: %s\n" % e)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
