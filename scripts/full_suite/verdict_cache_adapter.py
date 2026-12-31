#!/usr/bin/env python3
"""scripts/full_suite/verdict_cache_adapter.py -- SHADOW / VERIFY adapter between the full-suite engine and the existing
verdict-cache key formula (scripts/fastcycle/gates/verdict_cache.py, VC-001).  CON-PENDING-CACHE-ADAPTER.

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-24 |
| Last modified | 2026-12-31T20:35:00Z (revision 4: round-2 follow-ups R2-1..R2-5, symlink hops, unit script covered, absent or empty inputs would-run) |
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
holds the last "<seq> <hash>".  Deletion, reordering, modification, a malformed or edited line and tail truncation are all detected
(verify_chain); a stop between the chain append and the head replace is a recoverable partial write (a valid linked prefix of ONE batch past
the head), not tampering.  Only PASS and FAIL are stored (VC-003).  Honest limits: (1) the hash has no secret, so anyone who can append to chain.jsonl can write a well-formed batch (or a prefix of one) without touching
chain.head and it is accepted and served as a would-hit, a PASS over a committed FAIL included (review r1 R4; today it is a wrong measurement, never a
result, and it is a precondition of any future `use` mode); (2) the head file sits beside the chain, so an actor who
rewrites BOTH consistently (or deletes both files: an empty store) is not caught by this layer (section 11.4.268 anchors that to a separate append-only location; owed).

HOOK: the engine loads this module by path (it runs with `python3 -I`, so no sys.path import) and calls make_adapter(),
before_unit(), after_unit(), finish() and verify_failure() (decided before the RESULT line).  Every call is guarded: in shadow mode an adapter fault is recorded and
never propagates.
"""
import hashlib
import importlib.util
import json
import math
import os
import subprocess
import sys
import threading
import time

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


class Unknown(Exception):
    """An input whose content cannot be fully and safely read: the unit's key is UNKNOWN (always a miss)."""


def _sha_file(p):
    h = hashlib.sha256()
    with open(p, "rb") as fh:
        for b in iter(lambda: fh.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def _inside_root(real, root):
    try:
        return os.path.commonpath([real, root]) == root
    except ValueError:
        return False


def digest(p, root, follow=True, _seen=None):
    """Digest of a file (content + exec bit), a directory (recursive: names, kinds, modes, contents; an empty directory is
    visible) or a symlink (its text AND, when follow, the content of its target, which must lie inside root).
    Raises Unknown for anything unreadable, dangling, escaping root, cyclic or not a plain file/dir/link."""
    try:
        st = os.lstat(p)
    except OSError as ex:
        raise Unknown(f"missing or unreadable: {type(ex).__name__}")
    import stat as _st

    if _st.S_ISLNK(st.st_mode):
        txt = os.readlink(p)
        if not follow:
            return "L:" + hashlib.sha256(txt.encode("utf-8", "surrogateescape")).hexdigest()
        real = os.path.realpath(p)
        if not _inside_root(real, root):
            raise Unknown("symlink target outside the root")
        seen = set(_seen or ())
        if real in seen:
            raise Unknown("symlink cycle")
        seen.add(real)
        return "L:" + hashlib.sha256(txt.encode("utf-8", "surrogateescape")).hexdigest() + ">" + digest(real, root, follow, seen)
    if _st.S_ISDIR(st.st_mode):
        try:
            names = sorted(os.listdir(p))
        except OSError as ex:
            raise Unknown(f"unreadable directory: {type(ex).__name__}")
        h = hashlib.sha256()
        for n in names:
            if n == ".git":
                continue
            h.update(n.encode("utf-8", "surrogateescape") + b"\0" + digest(os.path.join(p, n), root, follow, _seen).encode() + b"\0")
        return "D:" + h.hexdigest()
    if _st.S_ISREG(st.st_mode):
        try:
            return "F%o:" % (st.st_mode & 0o111) + _sha_file(p)
        except OSError as ex:
            raise Unknown(f"unreadable file: {type(ex).__name__}")
    raise Unknown("not a regular file, directory or symlink")


def _canon(body):
    return json.dumps(body, sort_keys=True, separators=(",", ":"), ensure_ascii=True)


def _entry_hash(prev, body):
    return hashlib.sha256((prev + _canon(body)).encode()).hexdigest()


# ----------------------------------------------------------------------------------------------------- store
def _is_batch_prefix(tail):
    """Q1 (review r4): every entry carries "batch" = [batch id, index from 1, batch size]. The entries past the head are an
    INTERRUPTED APPEND only when they are the first k entries of ONE batch (same id and size, indices 1..k, k <= size); a stray
    entry, entries of two batches, a tail that starts mid-batch (a rolled-back head) or a tail longer than its batch is not."""
    try:
        bid, _, size = tail[0]["batch"]
        for i, e in enumerate(tail, 1):
            if e["batch"] != [bid, i, size] or not isinstance(size, int):
                return False
        return len(tail) <= size
    except Exception:  # noqa: BLE001 -- no/odd batch field = not a recognised partial append
        return False


def _read_chain(cache_dir):
    """-> (entries, ok, why, partial, size).  Read the head FIRST, then the chain: a writer appends the chain before it replaces
    the head, so head <= chain always holds for an untampered store and an unlocked reader never sees a false break.
    A valid, correctly linked tail past the head that is a prefix of ONE batch (_is_batch_prefix) is an INTERRUPTED APPEND
    (partial): ok, repaired by the next writer; anything else past the head is tampering.
    A final line without its newline is a write in flight (or torn by a crash): ignored."""
    p = os.path.join(cache_dir, "chain.jsonl")
    hp = os.path.join(cache_dir, "chain.head")
    head = None
    if os.path.exists(hp):
        try:
            with open(hp) as hf:
                seq, hh = hf.read().split()
            head = (int(seq), hh)
        except Exception as ex:  # noqa: BLE001
            return [], False, f"chain.head unreadable ({type(ex).__name__})", False, 0
    entries, prev, size = [], GENESIS, 0
    if os.path.exists(p):
        try:
            with open(p, "rb") as fh:
                raw = fh.read()
        except OSError as ex:
            return [], False, f"chain.jsonl unreadable ({type(ex).__name__})", False, 0
        cut = raw.rfind(b"\n") + 1  # bytes up to the last complete line
        size = cut
        lines = raw[:cut].decode("utf-8", "surrogateescape").splitlines()
        for i, line in enumerate(lines, 1):
            try:
                e = json.loads(line)
                h = e.pop("hash")
                if e.get("prev") != prev or e.get("seq") != i or _entry_hash(prev, e) != h:
                    return entries, False, f"entry {i}: chain break (modified, deleted, reordered or forged)", False, size
            except Exception as ex:  # noqa: BLE001 -- any parse fault is tamper evidence
                return entries, False, f"entry {i}: unreadable ({type(ex).__name__})", False, size
            e["hash"] = h
            entries.append(e)
            prev = h
    n = len(entries)
    hseq, hh = head if head is not None else (0, GENESIS)  # no head yet = an empty store (the first append may be in flight)
    if hseq == n and hh == prev:
        return entries, True, "ok", False, size
    if n > hseq and (entries[hseq - 1]["hash"] if hseq else GENESIS) == hh and _is_batch_prefix(entries[hseq:]):
        return entries, True, "ok (interrupted append, repaired by the next writer)", True, size
    return entries, False, f"head says {hseq} entries, chain holds {n} (tail truncated, head forged or entries removed)", False, size


def _read_chain_stable(cache_dir):
    """Unlocked read for a reader that may overlap writers: a head/chain mismatch can be a writer that moved on between our two
    reads, so it is re-read a few times; a chain-internal break is definitive at once. Only a PERSISTENT mismatch is tampering."""
    for i in range(40):
        r = _read_chain(cache_dir)
        if r[1] or not r[2].startswith("head says") or i == 39:
            return r
        time.sleep(0.025)
    return r


def verify_chain(cache_dir):
    try:
        _, ok, why, _p, _s = _read_chain_stable(cache_dir)
    except Exception as ex:  # noqa: BLE001
        return False, f"unreadable ({type(ex).__name__})"
    return ok, why


def sane_timeout(v, default=10.0):
    """R5: a lock timeout is a finite number >= 0; nan, inf, negative or non-numeric values give the default (never an unbounded wait)."""
    try:
        f = float(v)
    except (TypeError, ValueError):
        return default
    return f if math.isfinite(f) and f >= 0 else default


_fsync = os.fsync  # indirection so the unit test can count calls and skip the disk wait (P2); production always uses os.fsync


class Store:
    def __init__(self, cache_dir, lock_timeout_s=10.0):
        self.dir = cache_dir
        self.lock_timeout_s = sane_timeout(lock_timeout_s)
        self.lock = threading.Lock()
        self.fault = None  # a write-side fault (lock timeout, disk): recorded, never raised
        try:
            self.entries, self.ok, self.why, self._partial, self._size = _read_chain_stable(cache_dir)
        except Exception as ex:  # noqa: BLE001
            self.entries, self.ok, self.why, self._partial, self._size = [], False, f"unreadable ({type(ex).__name__})", False, 0
        self.latest = {e["key"]: e for e in self.entries}  # lookup() answers only while self.ok
        self.tail = (len(self.entries), self.entries[-1]["hash"] if self.entries else GENESIS)

    def lookup(self, key):
        return self.latest.get(key) if self.ok else None

    def _flock(self, fd):
        if not fcntl:
            return True
        end = time.time() + self.lock_timeout_s
        while True:
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                return True
            except OSError:
                if time.time() >= end:
                    return False
                time.sleep(0.05)

    def append(self, key, unit, verdict, log_sha, run_id):
        """One entry (a batch of one). True when it was written. Never raises (an interrupt excepted): see append_many."""
        return self.append_many([(key, unit, verdict, log_sha)], run_id) == 1

    def append_many(self, batch, run_id):
        """Append a BATCH of (key, unit, verdict, log_sha) under ONE chain.lock acquisition, with ONE fsync of the chain and ONE
        head write (review r3 P1: the per-entry lock and two fsyncs made 300 new entries take minutes). Returns how many entries
        were written. Never raises on a fault (kept in self.fault); KeyboardInterrupt/SystemExit propagate, and an interrupt
        between the chain write and the head write is the already recoverable partial append. A key whose latest entry (or an
        earlier entry of the same batch) already holds the same verdict is NOT appended again (bounded growth)."""
        if not self.ok or not batch:
            return 0
        try:
            with self.lock:
                os.makedirs(self.dir, exist_ok=True)
                lk = os.open(os.path.join(self.dir, "chain.lock"), os.O_RDWR | os.O_CREAT, 0o600)
                try:
                    if not self._flock(lk):
                        self.fault = f"lock timeout after {self.lock_timeout_s}s (another process holds chain.lock)"
                        return 0
                    cp, hp = os.path.join(self.dir, "chain.jsonl"), os.path.join(self.dir, "chain.head")
                    fast = False
                    if not self._partial:
                        try:  # O(1) path: nothing but us has touched the store since we read it
                            if os.path.exists(hp) and os.path.exists(cp):
                                with open(hp) as hf:
                                    hs = hf.read().split()
                                fast = (int(hs[0]), hs[1]) == self.tail and os.path.getsize(cp) == self._size
                            elif not os.path.exists(hp) and not os.path.exists(cp):
                                fast = self.tail[0] == 0
                        except Exception:  # noqa: BLE001
                            fast = False
                    if not fast:
                        entries, ok, why, partial, size = _read_chain(self.dir)
                        if not ok:
                            self.ok, self.why = False, why
                            return 0
                        if os.path.exists(cp) and os.path.getsize(cp) != size:  # a torn final line of a crashed writer: we hold the lock
                            with open(cp, "r+b") as fh:
                                fh.truncate(size)
                        self.entries = entries
                        self.latest = {e["key"]: e for e in entries}
                        self.tail = (len(entries), entries[-1]["hash"] if entries else GENESIS)
                        self._size, self._partial = size, False
                        if partial:  # finish the interrupted append: the head catches up with the chain
                            self._write_head(*self.tail)
                    seq, prev = self.tail
                    seen, new, lines, kept = {}, [], [], []
                    for key, unit, verdict, log_sha in batch:  # dedup first: the batch marker needs the final size
                        cur = seen.get(key) or self.latest.get(key)
                        if cur is not None and cur["verdict"] == verdict:
                            continue
                        seen[key] = {"verdict": verdict}
                        kept.append((key, unit, verdict, log_sha))
                    seen, bid = {}, os.urandom(6).hex()
                    for i, (key, unit, verdict, log_sha) in enumerate(kept, 1):
                        seq += 1
                        body = {"seq": seq, "prev": prev, "key": key, "unit": unit, "verdict": verdict,
                                "log_sha256": log_sha, "run_id": run_id, "batch": [bid, i, len(kept)]}
                        body["hash"] = _entry_hash(prev, {k: v for k, v in body.items() if k != "hash"})
                        prev = body["hash"]
                        seen[key] = body
                        new.append(body)
                        lines.append((json.dumps(body, sort_keys=True) + "\n").encode())
                    if not new:
                        return 0
                    data = b"".join(lines)
                    with open(cp, "ab") as fh:
                        fh.write(data)
                        fh.flush()
                        _fsync(fh.fileno())
                    # R3: _size and tail move together and only AFTER the head is durable. If the head write fails or is stopped,
                    # both stay old, the file is longer than _size, so the next append on this Store takes the slow path and finishes the batch.
                    self._write_head(new[-1]["seq"], new[-1]["hash"])  # a stop between the chain write and this is a recoverable partial append
                    self._size += len(data)
                    self.tail = (new[-1]["seq"], new[-1]["hash"])
                    self.latest.update(seen)
                    return len(new)
                finally:
                    os.close(lk)
        except Exception as ex:  # noqa: BLE001
            self.fault = f"{type(ex).__name__}: {str(ex)[:120]}"
            return 0

    def _write_head(self, seq, h):
        tmp = os.path.join(self.dir, "chain.head.tmp")
        with open(tmp, "w") as fh:
            fh.write(f"{seq} {h}\n")
            fh.flush()
            _fsync(fh.fileno())
        os.replace(tmp, os.path.join(self.dir, "chain.head"))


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
    """Conservative whole-repository digest: every file's name, exec bit and content (git's view when root is a git repo, tracked
    and untracked-not-ignored; symlinks by their text, not followed)."""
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
        try:
            d = digest(os.path.join(root, n), root, follow=False)
        except Unknown as ex:
            d = "U:" + str(ex)  # a file git lists but that is gone or unreadable: part of the key, not a crash
        h.update(n.encode("utf-8", "surrogateescape") + b"\0" + d.encode() + b"\0")
    return h.hexdigest()


class CacheAdapter:
    enabled = True

    def __init__(self, mode, root, cache_dir, out_dir, imap, tool_version_fn=None, run_id="", lock_timeout_s=None):
        if mode not in ("shadow", "verify"):
            raise ValueError(f"bad cache mode {mode!r}")
        self.mode, self.root, self.out_dir = mode, os.path.realpath(root), out_dir
        self.imap = imap  # None = unreadable map
        self.tvfn = tool_version_fn or default_tool_version
        if lock_timeout_s is None:
            lock_timeout_s = sane_timeout(os.environ.get("HELIX_CACHE_LOCK_TIMEOUT_S", "10"))
        self.store = Store(cache_dir, lock_timeout_s)
        self.run_id = run_id or str(os.getpid())
        self.vc = _load_verdict_cache()
        self._tv, self._repo = {}, None
        self._lock = threading.Lock()
        self._pending = {}
        self._buffer = []  # N1: appends wait here until seal(True); nothing reaches the cross-run store before the end-of-run verdict
        self.stored = 0
        self.discarded = 0
        self.seal_interrupted = False
        self.records = []
        self.errors = 0
        self.disagree = 0
        self.changed = None  # S12: root-relative changed paths (frozenset) or None = no base, every unit would run
        self.affected_disagree = 0
        self.write_faults = 0
        self._report = os.path.join(out_dir, "cache_adapter.jsonl")
        try:
            os.makedirs(out_dir, exist_ok=True)
        except OSError:
            self.write_faults += 1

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
        """The path under root for a root-relative `rel` (no absolute path, no `..` escape), else None."""
        if not isinstance(rel, str) or not rel or os.path.isabs(rel):
            return None
        n = os.path.normpath(rel)
        if n == ".." or n.startswith(".." + os.sep):
            return None
        return os.path.join(self.root, n)

    def compute_key(self, u):
        """-> (key | None, basis).  None means UNKNOWN inputs: always a miss."""
        try:
            return self._compute_key(u)
        except Unknown as ex:
            return None, "unknown:" + str(ex)

    def _compute_key(self, u):
        if self.imap is None:
            return None, "unknown:map-unreadable"
        script = self._inside(u["path"])
        if script is None:
            return None, "unknown:unit-script-missing"
        try:
            script_digest = digest(script, self.root).encode()
        except Unknown:
            return None, "unknown:unit-script-missing"
        runner = u.get("runner", "")
        ver = self._tool(runner)
        if not ver:
            return None, "unknown:tool-version-unresolved"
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
                try:
                    obs.append({"path": os.path.normpath(rel), "sha256": digest(full, self.root)})
                except Unknown as ex:
                    return None, "unknown:input " + str(ex)
            ms = ent.get("mutants") or []
            if not isinstance(ms, list):
                return None, "unknown:mutants-not-a-list"
            for rel in ms:
                full = self._inside(rel)
                if full is None:
                    return None, "unknown:mutant-escapes-root"
                try:
                    mutants.append(os.path.normpath(rel) + "=" + digest(full, self.root))
                except Unknown as ex:
                    return None, "unknown:mutant " + str(ex)
        env = {
            "gate_id": u["id"] + "\x1e" + "\x1e".join(u.get("args") or []),
            "observed_inputs": obs,
            "tool_versions": {runner: ver, "keyschema": "2"},
            "env_allowlist": {},
            "target_fingerprint": "",
            "mutation_id": hashlib.sha256("\x1e".join(sorted(mutants)).encode()).hexdigest() if mutants else "none",
        }
        return self.vc.compute_key(env, script_digest), basis

    # -- S12 affected-set prediction (observation only: no unit is ever skipped)
    def set_changed(self, paths):
        """paths: root-relative changed paths (git diff --name-only BASE plus untracked), or None for 'no base'."""
        self.changed = None if paths is None else frozenset(os.path.normpath(p) for p in paths if p)

    @staticmethod
    def _covers(inp, changed):
        """True when a changed path affects a declared input: equal, inside it, or an ANCESTOR of it (a submodule pointer bump
        changes `submodules/x` while the declared input is `submodules/x/lib`). The whole repository (`.`, `./`) is affected by any change."""
        n = os.path.normpath(inp)
        if n == ".":
            return True
        return changed == n or changed.startswith(n + os.sep) or n.startswith(changed + os.sep)

    @staticmethod
    def _inside_root(rel):
        n = os.path.normpath(rel)
        return not (os.path.isabs(rel) or n == ".." or n.startswith(".." + os.sep))

    def _touch_set(self, rel):
        """-> frozenset of root-relative paths whose change affects `rel`: its own normalised path plus every symlink hop on the way
        to its real target (a changed link target, a changed link, a changed file inside a linked directory). None (= cannot tell:
        absent, dangling, unreadable, or a link that leaves the root) is would-run for the caller. Existence uses a following stat, so
        an absent or wrongly-cased path is None, never a silent would-skip (review R2-1, R2-4)."""
        try:
            if not isinstance(rel, str) or not rel or not self._inside_root(rel):
                return None
            lex = os.path.normpath(rel)
            if not os.path.exists(os.path.join(self.root, lex)):
                return None
            rroot = os.path.realpath(self.root)
            out, seen, stack = set(), set(), [lex]
            while stack:
                p = stack.pop()
                if p in seen:
                    continue
                if len(seen) > 64:
                    return None
                seen.add(p)
                out.add(p)
                parts = [x for x in p.split(os.sep) if x and x != "."]
                cur = ""
                for i, part in enumerate(parts):
                    cur = os.path.join(cur, part) if cur else part
                    full = os.path.join(self.root, cur)
                    if os.path.islink(full):
                        tgt = os.readlink(full)
                        if os.path.isabs(tgt):
                            new = os.path.relpath(os.path.normpath(tgt), rroot)
                        else:
                            new = os.path.normpath(os.path.join(os.path.dirname(cur), tgt))
                        stack.append(os.path.normpath(os.path.join(new, *parts[i + 1:])))
                        break
            real = os.path.realpath(os.path.join(self.root, lex))
            if real != rroot and not real.startswith(rroot + os.sep):
                return None
            return frozenset(out)
        except OSError:
            return None

    def affected_prediction(self, u):
        """-> (prediction, basis). Would-skip ONLY for a unit with a non-empty declared input list of root-relative string paths that
        all exist, a list-typed mutants value, whose own script and declared inputs/mutants (each with its symlink hops) are all
        untouched by the changed paths (equal, inside, or an ancestor of one counts as touched; the unit script is checked the same
        way, so a submodule pointer bump over it counts). Anything this function cannot classify is would-run. Limits: the changed
        set omits git-ignored files, so an ignored file inside a declared input is invisible; a file created inside a symlinked
        directory that git does not track is only seen through the link target's own path; the traced input map is owed
        (CON-PENDING-SPEED-S12-INPUTMAP), so with the shipped empty map every unit would run."""
        if self.changed is None:
            return "would-run", "no-base"
        if self.imap is None:
            return "would-run", "map-unreadable"
        script = self._touch_set(u["path"])
        if script is None:
            return "would-run", "inputs-unknown"
        if any(self._covers(i, c) for i in script for c in self.changed):
            return "would-run", "self-change"
        ent = self.imap.get("units", {}).get(u["path"])
        if not isinstance(ent, dict) or ent.get("uncacheable") or not isinstance(ent.get("inputs"), list):
            return "would-run", "inputs-unknown"
        muts = ent.get("mutants") or []
        if not isinstance(muts, list):
            return "would-run", "inputs-unknown"
        paths = list(ent["inputs"]) + muts
        if not all(isinstance(x, str) and x and self._inside_root(x) for x in paths):
            return "would-run", "inputs-unknown"
        if not ent["inputs"]:
            return "would-run", "inputs-empty"
        touch = set()
        for x in paths:
            t = self._touch_set(x)
            if t is None:
                return "would-run", "input-missing"
            touch |= t
        if any(self._covers(i, c) for i in touch for c in self.changed):
            return "would-run", "input-changed"
        return "would-skip", "declared-inputs-unchanged"

    def _guard(self, what, fn):
        try:
            return fn()
        except Exception as ex:  # noqa: BLE001 -- shadow must never change a result
            with self._lock:
                self.errors += 1
            self._write({"adapter_error": what, "type": type(ex).__name__, "detail": str(ex)[:200]})
            return None

    def _write(self, rec):
        try:
            with self._lock:
                with open(self._report, "a", encoding="utf-8") as fh:
                    fh.write(json.dumps(rec, sort_keys=True) + "\n")
        except Exception:  # noqa: BLE001 -- an unwritable report is counted (verify fails on it), never raised
            self.write_faults += 1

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
            if self.changed is not None:
                try:
                    pred, why = self.affected_prediction(u)
                except Exception:  # noqa: BLE001 -- a prediction fault must never drop the unit's record
                    pred, why = "would-run", "prediction-fault"
                rec["affected"], rec["affected_basis"], rec["affected_agree"] = pred, why, None
                if pred == "would-skip" and verdict in STORED:
                    rec["affected_agree"] = verdict == "PASS"  # a skipped unit is presumed PASS; a fresh FAIL is the finding
                    if not rec["affected_agree"]:
                        with self._lock:
                            self.affected_disagree += 1
            if key and verdict in STORED and not (hit and rec["agree"] is False):
                with self._lock:
                    self._buffer.append((key, u["id"], verdict, log_sha))  # N1: appended by seal(True), never here
                if not self.store.ok:
                    rec["note"] = "store_tampered: " + self.store.why
            with self._lock:
                self.records.append(rec)
            self._write(rec)
        self._guard("after_unit", go)

    def abandon(self, u):
        """A unit whose window was tainted (the tree moved while it ran): nothing is stored, nothing is recorded."""
        with self._lock:
            self._pending.pop(u["id"], None)

    def seal(self, clean):
        """N1: the ONE place the cross-run store is written. Called by the engine AFTER the end-of-run identity comparison with
        clean = (run not interrupted, identity unchanged, tree unchanged). Not clean: every buffered verdict is discarded (it may
        come from a tree that moved), and that is recorded. A lock timeout is latched (N3): the rest of the buffer is not retried,
        so a held chain.lock costs one timeout per run, not one per unit."""
        def go():
            with self._lock:
                buf, self._buffer = self._buffer, []
            if not clean:
                self.discarded += len(buf)
                self._write({"seal": "discarded", "entries": len(buf), "why": "run interrupted, identity or tree changed"})
                return
            try:
                written = self.store.append_many(buf, self.run_id)  # one lock, one fsync (P1)
                self.stored += written
            except KeyboardInterrupt:
                # P1: a SIGTERM/interrupt while the store is written stops the seal here and the run goes on to its RESULT line.
                # Anything not yet durable is dropped; the chain stays valid (a stop between its two writes is a recoverable partial append).
                self.discarded += len(buf)
                self._write({"seal": "interrupted", "entries": len(buf), "why": "interrupt while the store was written; entries not "
                             "confirmed stored (any already in chain.jsonl are completed by the next writer)"})
                self.seal_interrupted = True
                return
            if len(buf) > written and (not self.store.ok or self.store.fault):  # Q3: any write fault, not only a lock timeout
                self.discarded += len(buf) - written  # not confirmed stored; the fault is recorded (entries already in chain.jsonl are completed by the next writer)
        self._guard("seal", go)
        return "interrupted" if self.seal_interrupted else None  # the engine then ends as an interrupted run (PARTIAL-NOT-RUN, exit 4)

    def finish(self, out):
        try:
            n = len(self.records)
            hits = sum(1 for r in self.records if r["prediction"] == "would-hit")
            unk = sum(1 for r in self.records if str(r["basis"]).startswith("unknown"))
            line = (f"cache[{self.mode}]: units={n} would-hit={hits} would-miss={n - hits} (unknown inputs={unk}) "
                    f"disagreements={self.disagree} adapter-errors={self.errors} report-write-faults={self.write_faults} "
                    f"store={'ok' if self.store.ok else 'TAMPERED: ' + self.store.why} stored={self.stored} discarded={self.discarded}"
                    + (f" store-write-fault={self.store.fault}" if self.store.fault else "")
                    + " -- no verdict was reused; the results above are all fresh (section 11.4.40)")
            self._write({"summary": line})
            out(line)
            if self.changed is not None:
                run = sum(1 for r in self.records if r.get("affected") == "would-run")
                skp = sum(1 for r in self.records if r.get("affected") == "would-skip")
                aline = (f"affected[{self.mode}]: units={n} would-run={run} would-skip={skp} "
                         f"affected-disagreements={self.affected_disagree} -- nothing was skipped; every unit above ran and its result is fresh")
                self._write({"summary": aline})
                out(aline)
        except Exception as ex:  # noqa: BLE001
            self.errors += 1
            try:
                out(f"cache[{self.mode}]: summary unavailable ({type(ex).__name__})")
            except Exception:  # noqa: BLE001
                pass

    def verify_failure(self):
        """Why a `verify` run must FAIL (decided BEFORE the RESULT line is printed), or None. Always None in shadow mode."""
        if self.mode != "verify":
            return None
        why = []
        if self.disagree:
            why.append(f"{self.disagree} cached result(s) differ from the fresh result")
        if self.affected_disagree:
            why.append(f"{self.affected_disagree} unit(s) the affected-set would have skipped FAILED fresh")
        if not self.store.ok:
            why.append("store tampered or unreadable: " + self.store.why)
        if self.errors or self.write_faults or self.store.fault:
            why.append(f"adapter fault(s): errors={self.errors} report-write-faults={self.write_faults}"
                       + (f" store={self.store.fault}" if self.store.fault else ""))
        return "; ".join(why) or None

    def fail_rc(self, rc):
        return 1 if self.verify_failure() else rc


class NullAdapter:
    enabled = False

    def __init__(self, why=None, strict=False):
        self.why, self.strict = why, strict

    def set_changed(self, paths):
        pass

    def before_unit(self, u):
        pass

    def after_unit(self, u, verdict, reason, log_sha):
        pass

    def abandon(self, u):
        pass

    def seal(self, clean):
        pass

    def finish(self, out):
        if self.why:
            out(f"cache: adapter unavailable ({self.why}); no cache record was made")

    def verify_failure(self):
        return f"adapter unavailable: {self.why}" if self.why and self.strict else None

    def fail_rc(self, rc):
        return 1 if self.verify_failure() else rc


def make_adapter(mode, root, cache_dir, out_dir, tool_version_fn=None, run_id=""):
    """off -> NullAdapter. shadow/verify -> CacheAdapter; a fault while building it gives a NullAdapter that says why (and, in
    verify mode, fails the run) instead of an exception."""
    if mode == "off":
        return NullAdapter()
    if mode not in MODES:
        raise ValueError(f"cache mode {mode!r} is not available (off, shadow, verify)")
    try:
        return CacheAdapter(mode, root, cache_dir, out_dir, load_map(root), tool_version_fn, run_id)
    except Exception as ex:  # noqa: BLE001
        return NullAdapter(f"{type(ex).__name__}: {str(ex)[:120]}", strict=(mode == "verify"))
