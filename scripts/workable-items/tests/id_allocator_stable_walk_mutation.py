#!/usr/bin/env python3
"""Paired mutation proof (section 1.1) for the stable walk of scripts/workable-items/id_allocator.py (slice 3).

Each mutant is (name, find, replace): the find text must occur exactly once in the tool; a copy of the tool in a TemporaryDirectory gets
ONE textual change and test_id_allocator_stable_walk.py runs against it (ID_ALLOCATOR). KILLED only when that run printed 'Ran N tests'
with N > 0 and ended in FAIL/ERROR. The unmutated tool must pass first. Exit 0: baseline green and every mutant killed; 1: a survivor or a
no-run; 2: setup error. Use a scratch HOME and TMPDIR.
Run: python3 scripts/workable-items/tests/id_allocator_stable_walk_mutation.py [--only NAME ...]
"""
from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
WI = os.path.dirname(HERE)
SRC = os.path.join(WI, "id_allocator.py")
TEST = os.path.join(HERE, "test_id_allocator_stable_walk.py")
MUTANTS = [
    ("settles-on-first-walk", "if not rec.gone and prev is not None and cur == prev:", "if not rec.gone:"),
    ("vanished-walk-can-settle", "if not rec.gone and prev is not None and cur == prev:", "if prev is not None and cur == prev:"),
    ("vanished-listing-kept", "prev = None if rec.gone else cur", "prev = cur"),
    ("names-not-unioned", "union |= fn(rec)", "union = fn(rec)"),
    ("no-wait-between-walks", "_stable_sleep(LOCK_DELAYS[min(i - 1, len(LOCK_DELAYS) - 1)])", "pass"),
    ("wait-never-grows", "_stable_sleep(LOCK_DELAYS[min(i - 1, len(LOCK_DELAYS) - 1)])", "_stable_sleep(LOCK_DELAYS[0])"),
    ("one-walk-too-many", "for i in range(limit):", "for i in range(limit + 1):"),
    ("exhaustion-returns-names", '    raise Blind(f"the git directory {show(base)} keeps changing (files appear and vanish while it is read): "\n                "retry in a moment, or stop the programs that write to it")', "    return union"),
    ("vanished-file-is-blind", '            except _NotRegular:\n                raise Blind(f"{show(full)} is not a regular file: what it holds cannot be told") from None\n            except _VANISHED:\n                rec.vanished(full)\n            except OSError as e:\n                raise Blind(f"{show(full)} cannot be read', '            except _NotRegular:\n                raise Blind(f"{show(full)} is not a regular file: what it holds cannot be told") from None\n            except OSError as e:\n                raise Blind(f"{show(full)} cannot be read'),
    ("vanished-directory-is-blind", "        except _VANISHED as e:\n            if top_level:", "        except ZeroDivisionError as e:\n            if top_level:"),
    ("every-oserror-is-a-rewalk", '            except _NotRegular:\n                raise Blind(f"{show(full)} is not a regular file: what it holds cannot be told") from None\n            except _VANISHED:\n                rec.vanished(full)\n            except OSError as e:\n                raise Blind(f"{show(full)} cannot be read', '            except OSError:\n                rec.vanished(full)\n            except ZeroDivisionError as e:\n                raise Blind(f"{show(full)} cannot be read'),
    ("cache-dir-listed", 'rel == CACHE_DIR or rel.startswith(CACHE_DIR + "/") or ', ""),
    ("sample-hooks-not-listed", "or rel == self.own_rel)", 'or rel == self.own_rel or (rel.startswith("hooks/") and rel.endswith(".sample") and rel.count("/") == 1))'),
    ("own-reflog-listed", "or rel == self.own_rel", "or False"),
    ("own-reflog-never-named", 'own_rel = ("logs/" + own[0]) if own is not None else None', "own_rel = None"),
    ("listing-without-ctime-inode", "st.st_mtime_ns, st.st_ino, st.st_ctime_ns, st.st_dev))", "st.st_mtime_ns, 0, 0, st.st_dev))"),
    ("listing-without-size", "stat.S_IFMT(st.st_mode), st.st_size,", "stat.S_IFMT(st.st_mode), 0,"),
    ("git-dir-walk-unwrapped", "return _stable_walk(lambda rec: _git_dir_walk(top, gitdir, rec), gitdir)", "return _git_dir_walk(top, gitdir, _Rec(gitdir))"),
    ("root-file-unwrapped", "got = _stable_walk(one, gitdir)\n    return got, is_ref[0]", "got = one(_Rec(gitdir))\n    return got, is_ref[0]"),
    ("reflog-unwrapped", "return _stable_walk(lambda rec: _reflog_walk(gitdir, own, rec), gitdir, own_rel)", "return _reflog_walk(gitdir, own, _Rec(gitdir))"),
    ("root-file-vanish-blind", '    except _VANISHED:\n        rec.vanished(path)\n        return set(), False\n    except OSError as e:\n        raise Blind(f"{show(path)} cannot be read', '    except OSError as e:\n        raise Blind(f"{show(path)} cannot be read'),
    ("root-file-flag-lost", "got, is_ref[0] = _root_file_once(top, gitdir, name, rec)", "got, _ = _root_file_once(top, gitdir, name, rec)"),
    ("reflog-dir-vanish-blind", "        if isinstance(e, _VANISHED):", "        if False:"),
    ("reflog-file-vanish-blind", "            except _VANISHED:\n                rec.vanished(full)\n                continue\n", ""),
    ("root-lstat-not-listed", "rec.add(path, os.lstat(path))", "os.lstat(path)"),
    ("walk-never-lists-entries", "                rec.add(full, st)\n                if stat.S_ISLNK", "                if stat.S_ISLNK"),
]


def run(tool: str):
    env = dict(os.environ, ID_ALLOCATOR=tool, PYTHONDONTWRITEBYTECODE="1")
    p = subprocess.run([sys.executable, TEST], env=env, capture_output=True, text=True)
    out = p.stdout + p.stderr
    m = re.search(r"Ran (\d+) tests?", out)
    return p.returncode, int(m.group(1)) if m else 0, out


def main() -> int:
    only = sys.argv[sys.argv.index("--only") + 1:] if "--only" in sys.argv else None
    src = open(SRC, encoding="utf-8").read()
    names = [m[0] for m in MUTANTS]
    if len(set(names)) != len(names):
        print("duplicate mutant names"); return 2
    with tempfile.TemporaryDirectory(prefix="idalloc-stable-mut.") as box:
        path = os.path.join(box, "id_allocator.py")
        shutil.copy(SRC, path)
        if not only:
            rc, n, out = run(path)
            if rc != 0 or n == 0:
                print("baseline not green:\n" + out[-800:]); return 1
            print(f"baseline OK ({n} tests)")
        bad = total = 0
        for name, find, repl in MUTANTS:
            if only and name not in only:
                continue
            total += 1
            if src.count(find) != 1:
                print(f"SETUP-ERROR {name}: find text occurs {src.count(find)} times"); return 2
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(src.replace(find, repl))
            rc, n, out = run(path)
            killed = n > 0 and rc != 0 and ("FAIL:" in out or "ERROR:" in out)
            print(("KILLED   " if killed else "SURVIVED ") + name + ("  (NO-RUN)" if n == 0 else ""), flush=True)
            bad += 0 if killed else 1
    print(f"{total - bad}/{total} killed")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
