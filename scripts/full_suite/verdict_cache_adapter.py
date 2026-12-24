#!/usr/bin/env python3
"""scripts/full_suite/verdict_cache_adapter.py -- SHADOW / VERIFY adapter between the full-suite engine and the existing
verdict-cache key formula (scripts/fastcycle/gates/verdict_cache.py, VC-001).  CON-PENDING-CACHE-ADAPTER.

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-24 |
| Last modified | 2026-12-24T00:00:00Z |
| Status | draft; independent review owed (section 11.4.142) |
| Guide | docs/guides/full_suite_verdict_cache_adapter.md |
| Tests | tests/test_verdict_cache_adapter.py, tests/test_verdict_cache_adapter_mutation.sh, tests/test_run_full_suite_cache_adapter.sh |

WHAT IT IS.  For every unit the engine runs, the adapter computes an input-hash KEY, looks it up in an append-only,
hash-chained store, and records next to the REAL result whether the unit WOULD HAVE been a cache hit.  It NEVER supplies a
result: section 11.4.40 requires a complete, fresh retest of the release candidate, so no verdict is ever reused here.
  --cache off     (default) the adapter does nothing and writes nothing.
  --cache shadow  compute keys, record would-hit / would-miss and the cached verdict beside the fresh one.  It never changes
                  a unit's result, the RESULT line or the exit status, whatever it finds or however it fails.
  --cache verify  as shadow; on a would-hit it also compares the fresh verdict with the cached one and the RUN FAILS (exit 1)
                  on a disagreement, on a tampered store or on an adapter error.
  There is no `use` mode and no CACHED verdict class in this change (section 11.4.6: not built, not claimed).

KEY (VC-001 via verdict_cache.compute_key): unit script bytes, unit id and args, the declared inputs (path, sha256; a
directory is hashed as its recursive listing, so a NEW file changes the key), tool versions, the mutant set.  Where the inputs
come from, in order:
  1. config/gate_inputs_map.json  {"schema":1,"units":{"<unit path>":{"inputs":[...],"mutants":[...]}}}  -- declared inputs.
  2. A unit with NO map entry: the conservative WHOLE-REPOSITORY fallback (any change anywhere moves the key).
  3. A map entry with `"inputs": null`, an `"uncacheable"` reason, an input that escapes the root, an unreadable map, an
     unresolvable tool version or a missing unit script: UNKNOWN -- always a miss (fail-safe).  A guess is never a key.

STORE: <cache dir>/chain.jsonl, one JSON entry per line, entry.hash = sha256(prev_hash + canonical body); <cache dir>/chain.head
holds the last "<seq> <hash>".  Deletion, reordering, modification, a forged line and tail truncation are all detected
(verify_chain).  Only PASS and FAIL are stored (VC-003).  Honest limit: the head file sits beside the chain, so an actor who
rewrites BOTH consistently is not caught by this layer (section 11.4.268 anchors that to a separate append-only location; owed).

HOOK: the engine loads this module by path (it runs with `python3 -I`, so no sys.path import) and calls make_adapter(),
before_unit(), after_unit(), finish() and fail_rc().  Every call is guarded: in shadow mode an adapter fault is recorded and
never propagates.
"""
import hashlib
import importlib.util
import json
import os
import subprocess
import sys
import threading

try:
    import fcntl
except ImportError:  # not on this platform's Python: single-process use only
    fcntl = None

GENESIS = "0" * 64
STORED = ("PASS", "FAIL")
MODES = ("off", "shadow", "verify")
HERE = os.path.dirname(os.path.abspath(__file__))


def _load_verdict_cache():
    p = os.path.join(HERE, "..", "fastcycle", "gates", "verdict_cache.py")
    spec = importlib.util.spec_from_file_location("fc_verdict_cache", p)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def _sha_file(p):
    h = hashlib.sha256()
    with open(p, "rb") as fh:
        for b in iter(lambda: fh.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def _sha_path(p):
    """Digest of a file, a symlink (its target text) or a directory (recursive, names included)."""
    if os.path.islink(p):
        return "L:" + hashlib.sha256(os.readlink(p).encode("utf-8", "surrogateescape")).hexdigest()
    if os.path.isdir(p):
        h = hashlib.sha256()
        for dp, dns, fns in os.walk(p):
            dns[:] = sorted(d for d in dns if d != ".git")
            for n in sorted(fns):
                fp = os.path.join(dp, n)
                h.update(os.path.relpath(fp, p).encode("utf-8", "surrogateescape") + b"\0")
                h.update(_sha_path(fp).encode() + b"\0")
        return "D:" + h.hexdigest()
    if os.path.isfile(p):
        return "F:" + _sha_file(p)
    return "MISSING"


def _canon(body):
    return json.dumps(body, sort_keys=True, separators=(",", ":"), ensure_ascii=True)


def _entry_hash(prev, body):
    return hashlib.sha256((prev + _canon(body)).encode()).hexdigest()


# ----------------------------------------------------------------------------------------------------- store
def _read_chain(cache_dir):
    """-> (entries, ok, why).  entries are only trustworthy when ok."""
    p = os.path.join(cache_dir, "chain.jsonl")
    hp = os.path.join(cache_dir, "chain.head")
    entries, prev = [], GENESIS
    if os.path.exists(p):
        with open(p, "r", encoding="utf-8", errors="surrogateescape") as fh:
            lines = fh.read().splitlines()
        for i, line in enumerate(lines, 1):
            try:
                e = json.loads(line)
                h = e.pop("hash")
                if e.get("prev") != prev or e.get("seq") != i or _entry_hash(prev, e) != h:
                    return entries, False, f"entry {i}: chain break (modified, deleted, reordered or forged)"
            except Exception as ex:  # noqa: BLE001 -- any parse fault is tamper evidence
                return entries, False, f"entry {i}: unreadable ({type(ex).__name__})"
            e["hash"] = h
            entries.append(e)
            prev = h
    if os.path.exists(hp):
        try:
            with open(hp) as hf:
                seq, h = hf.read().split()
            if int(seq) != len(entries) or h != prev:
                return entries, False, f"head says {seq} entries, chain holds {len(entries)} (tail truncated or head forged)"
        except Exception as ex:  # noqa: BLE001
            return entries, False, f"chain.head unreadable ({type(ex).__name__})"
    elif entries:
        return entries, False, "chain.head missing while the chain is not empty"
    return entries, True, "ok"


def verify_chain(cache_dir):
    _, ok, why = _read_chain(cache_dir)
    return ok, why


class Store:
    def __init__(self, cache_dir):
        self.dir = cache_dir
        self.lock = threading.Lock()
        self.entries, self.ok, self.why = _read_chain(cache_dir)
        self.latest = {e["key"]: e for e in self.entries}  # lookup() answers only while self.ok

    def lookup(self, key):
        return self.latest.get(key) if self.ok else None

    def append(self, key, unit, verdict, log_sha, run_id):
        if not self.ok:
            return False
        with self.lock:
            os.makedirs(self.dir, exist_ok=True)
            lk = os.open(os.path.join(self.dir, "chain.lock"), os.O_RDWR | os.O_CREAT, 0o600)
            try:
                if fcntl:
                    fcntl.flock(lk, fcntl.LOCK_EX)
                entries, ok, why = _read_chain(self.dir)  # another process may have appended
                if not ok:
                    self.ok, self.why = False, why
                    return False
                prev = entries[-1]["hash"] if entries else GENESIS
                body = {"seq": len(entries) + 1, "prev": prev, "key": key, "unit": unit, "verdict": verdict,
                        "log_sha256": log_sha, "run_id": run_id}
                body["hash"] = _entry_hash(prev, {k: v for k, v in body.items() if k != "hash"})
                with open(os.path.join(self.dir, "chain.jsonl"), "a", encoding="utf-8") as fh:
                    fh.write(json.dumps(body, sort_keys=True) + "\n")
                    fh.flush()
                    os.fsync(fh.fileno())
                tmp = os.path.join(self.dir, "chain.head.tmp")
                with open(tmp, "w") as fh:
                    fh.write(f"{body['seq']} {body['hash']}\n")
                    fh.flush()
                    os.fsync(fh.fileno())
                os.replace(tmp, os.path.join(self.dir, "chain.head"))
                self.latest[key] = body
                return True
            finally:
                os.close(lk)


# ------------------------------------------------------------------------------------------------- key logic
def default_tool_version(runner):
    """Tool identity = the resolved executable's real path and content hash (not `--version`: dash has none, and a version
    string can stay equal across a rebuilt binary). None when the tool cannot be resolved (the unit is then UNKNOWN)."""
    import shutil

    tool = "go" if runner == "go-test" else runner
    try:
        p = shutil.which(tool, path=os.environ.get("PATH") or "/usr/bin:/bin")
        if not p:
            return None
        rp = os.path.realpath(p)
        return rp + ":" + _sha_file(rp)
    except Exception:  # noqa: BLE001
        return None


def load_map(root):
    """-> (map dict | None if unreadable).  An absent file is an empty map (every unit falls back to whole-repo)."""
    p = os.path.join(root, "config", "gate_inputs_map.json")
    if not os.path.exists(p):
        return {"schema": 1, "units": {}}
    try:
        with open(p) as mf:
            d = json.load(mf)
        if d.get("schema") != 1 or not isinstance(d.get("units"), dict):
            return None
        return d
    except Exception:  # noqa: BLE001
        return None


def repo_digest(root):
    """Conservative whole-repository digest: every file's content and name (git's view when root is a git repo)."""
    h = hashlib.sha256()
    names = None
    if os.path.exists(os.path.join(root, ".git")):
        try:
            r = subprocess.run(["git", "-C", root, "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
                               capture_output=True, timeout=120)
            if r.returncode == 0:
                names = sorted(n.decode("utf-8", "surrogateescape") for n in r.stdout.split(b"\0") if n)
        except Exception:  # noqa: BLE001
            names = None
    if names is None:
        names = []
        for dp, dns, fns in os.walk(root):
            dns[:] = sorted(d for d in dns if d != ".git")
            names += [os.path.relpath(os.path.join(dp, f), root) for f in fns]
        names.sort()
    for n in names:
        h.update(n.encode("utf-8", "surrogateescape") + b"\0")
        h.update(_sha_path(os.path.join(root, n)).encode() + b"\0")
    return h.hexdigest()


class CacheAdapter:
    enabled = True

    def __init__(self, mode, root, cache_dir, out_dir, imap, tool_version_fn=None, run_id=""):
        if mode not in ("shadow", "verify"):
            raise ValueError(f"bad cache mode {mode!r}")
        self.mode, self.root, self.out_dir = mode, os.path.realpath(root), out_dir
        self.imap = imap  # None = unreadable map
        self.tvfn = tool_version_fn or default_tool_version
        self.store = Store(cache_dir)
        self.run_id = run_id or str(os.getpid())
        self.vc = _load_verdict_cache()
        self._tv, self._repo = {}, None
        self._lock = threading.Lock()
        self._pending = {}
        self.records = []
        self.errors = 0
        self.disagree = 0
        os.makedirs(out_dir, exist_ok=True)
        self._report = os.path.join(out_dir, "cache_adapter.jsonl")

    # -- key
    def _tool(self, runner):
        with self._lock:
            if runner not in self._tv:
                self._tv[runner] = self.tvfn(runner)
            return self._tv[runner]

    def _whole_repo(self):
        with self._lock:
            if self._repo is None:
                self._repo = repo_digest(self.root)
            return self._repo

    def _inside(self, rel):
        if not isinstance(rel, str) or not rel or os.path.isabs(rel):
            return None
        n = os.path.normpath(rel)
        if n == ".." or n.startswith(".." + os.sep):
            return None
        full = os.path.join(self.root, n)
        if os.path.commonpath([os.path.realpath(full), self.root]) != self.root:
            return None
        return full

    def compute_key(self, u):
        """-> (key | None, basis).  None means UNKNOWN inputs: always a miss."""
        if self.imap is None:
            return None, "unknown:map-unreadable"
        script = self._inside(u["path"])
        if script is None or not os.path.exists(script):
            return None, "unknown:unit-script-missing"
        runner = u.get("runner", "")
        ver = self._tool(runner)
        if not ver:
            return None, "unknown:tool-version-unresolved"
        script_digest = _sha_path(script).encode()
        ent = self.imap.get("units", {}).get(u["path"])
        mutants = []
        if ent is None:
            basis = "fallback-whole-repo"
            obs = [{"path": "<whole-repo>", "sha256": self._whole_repo()}]
        else:
            if ent.get("uncacheable"):
                return None, "unknown:uncacheable"
            ins = ent.get("inputs")
            if not isinstance(ins, list):
                return None, "unknown:inputs-undeclared"
            basis, obs = "declared", []
            for rel in ins:
                full = self._inside(rel)
                if full is None:
                    return None, "unknown:input-escapes-root"
                obs.append({"path": os.path.normpath(rel), "sha256": _sha_path(full)})
            for rel in ent.get("mutants") or []:
                full = self._inside(rel)
                if full is None:
                    return None, "unknown:mutant-escapes-root"
                mutants.append(os.path.normpath(rel) + "=" + _sha_path(full))
        env = {
            "gate_id": u["id"] + "\x1e" + "\x1e".join(u.get("args") or []),
            "observed_inputs": obs,
            "tool_versions": {runner: ver, "keyschema": "1"},
            "env_allowlist": {},
            "target_fingerprint": "",
            "mutation_id": hashlib.sha256("\x1e".join(sorted(mutants)).encode()).hexdigest() if mutants else "none",
        }
        return self.vc.compute_key(env, script_digest), basis

    # -- hooks (all guarded)
    def _guard(self, what, fn):
        try:
            return fn()
        except Exception as ex:  # noqa: BLE001 -- shadow must never change a result
            with self._lock:
                self.errors += 1
            self._write({"adapter_error": what, "type": type(ex).__name__, "detail": str(ex)[:200]})
            return None

    def _write(self, rec):
        with self._lock:
            with open(self._report, "a", encoding="utf-8") as fh:
                fh.write(json.dumps(rec, sort_keys=True) + "\n")

    def before_unit(self, u):
        def go():
            key, basis = self.compute_key(u)
            hit = self.store.lookup(key) if key else None
            with self._lock:
                self._pending[u["id"]] = (key, basis, hit)
        self._guard("before_unit", go)

    def after_unit(self, u, verdict, reason, log_sha):
        def go():
            with self._lock:
                key, basis, hit = self._pending.pop(u["id"], (None, "unknown:before-unit-not-called", None))
            rec = {"unit": u["id"], "key": key, "basis": basis, "fresh_verdict": verdict,
                   "prediction": "would-hit" if hit else "would-miss", "cached_verdict": hit["verdict"] if hit else None,
                   "agree": None}
            if not self.store.ok:
                rec["note"] = "store_tampered: " + self.store.why
            elif key is None:
                rec["note"] = basis
            if hit and verdict in STORED:
                rec["agree"] = hit["verdict"] == verdict
                if not rec["agree"]:
                    with self._lock:
                        self.disagree += 1
            if key and verdict in STORED and not (hit and rec["agree"] is False):
                if not self.store.append(key, u["id"], verdict, log_sha, self.run_id) and not self.store.ok:
                    rec["note"] = "store_tampered: " + self.store.why
            with self._lock:
                self.records.append(rec)
            self._write(rec)
        self._guard("after_unit", go)

    def finish(self, out):
        n = len(self.records)
        hits = sum(1 for r in self.records if r["prediction"] == "would-hit")
        unk = sum(1 for r in self.records if str(r["basis"]).startswith("unknown"))
        line = (f"cache[{self.mode}]: units={n} would-hit={hits} would-miss={n - hits} (unknown inputs={unk}) "
                f"disagreements={self.disagree} adapter-errors={self.errors} store={'ok' if self.store.ok else 'TAMPERED: ' + self.store.why}"
                f" -- no verdict was reused; the results above are all fresh (section 11.4.40)")
        self._write({"summary": line})
        out(line)

    def fail_rc(self, rc):
        if self.mode == "verify" and (self.disagree or self.errors or not self.store.ok):
            return 1
        return rc


class NullAdapter:
    enabled = False

    def before_unit(self, u):
        pass

    def after_unit(self, u, verdict, reason, log_sha):
        pass

    def finish(self, out):
        return None

    def fail_rc(self, rc):
        return rc


def make_adapter(mode, root, cache_dir, out_dir, tool_version_fn=None, run_id=""):
    if mode == "off":
        return NullAdapter()
    if mode not in MODES:
        raise ValueError(f"cache mode {mode!r} is not available (off, shadow, verify)")
    return CacheAdapter(mode, root, cache_dir, out_dir, load_map(root), tool_version_fn, run_id)
