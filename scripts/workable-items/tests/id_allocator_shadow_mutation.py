#!/usr/bin/env python3
"""Paired mutation proof (section 1.1) for the table-driven scan in SHADOW (slice 4a) of scripts/workable-items/id_allocator.py.

Each mutant is (name, find, replace): the find text must occur exactly once in the tool; copies of the tool, the places module and the
exclusion file go into a TemporaryDirectory, ONE textual change is applied to the tool and test_id_allocator_shadow.py runs against the
copy (ID_ALLOCATOR). KILLED only when that run printed 'Ran N tests' with N > 0 and ended in FAIL/ERROR. The unmutated copy must pass first.
Exit 0: baseline green and every mutant killed; 1: a survivor or a no-run; 2: setup error. Use a scratch HOME and TMPDIR.
Run: python3 scripts/workable-items/tests/id_allocator_shadow_mutation.py [--only NAME ...] [--shard I/N]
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
TEST = os.path.join(HERE, "test_id_allocator_shadow.py")
MUTANTS = [
    ("order-sorted-not-table", "        for h in P.SOURCE_ORDER:\n            for c in ctx", "        for h in sorted(P.SOURCE_ORDER):\n            for c in ctx"),
    ("order-never-trace-r-order", "            if h == \"R_ORDER\":\n                if _shadow_trace is not None:\n                    _shadow_trace.append(h)\n", "            if h == \"R_ORDER\":\n"),
    ("empty-notes-merge-is-blind", 'if rel == "NOTES_MERGE_WORKTREE" and isdir and not os.listdir(full) and not _notes_partial(top, d, fmt):', "if False:"),
    ("full-notes-merge-is-fine", 'if rel == "NOTES_MERGE_WORKTREE" and isdir and not os.listdir(full) and not _notes_partial(top, d, fmt):', 'if rel == "NOTES_MERGE_WORKTREE" and isdir and not _notes_partial(top, d, fmt):'),
    ("in-progress-not-blind", '                if place == "P9":', "                if False:"),
    ("unclassified-not-read", 'plan["generic"].append(rel)', "pass"),
    ("text-places-not-read", 'elif readers & _TEXT_READERS:\n                    plan["text"].append(rel)', "elif readers & _TEXT_READERS:\n                    pass"),
    ("root-files-not-read", 'plan["root"].append(ent.name)', "pass"),
    ("objects-not-pruned", '_PRUNE_PLACES = frozenset({"P12", "P8", "P14c"})', '_PRUNE_PLACES = frozenset({"P8", "P14c"})'),
    ("other-repositories-read", '_PRUNE_PLACES = frozenset({"P12", "P8", "P14c"})', '_PRUNE_PLACES = frozenset({"P12", "P14c"})'),
    ("own-cache-read", '_PRUNE_PLACES = frozenset({"P12", "P8", "P14c"})', '_PRUNE_PLACES = frozenset({"P12", "P8"})'),
    ("refs-read-as-text", '_READ_ELSEWHERE = frozenset({"P3f", "P3r", "P5", "P6"})', '_READ_ELSEWHERE = frozenset({"P5", "P6"})'),
    ("reftable-dir-read-as-text", '_READ_ELSEWHERE = frozenset({"P3f", "P3r", "P5", "P6"})', '_READ_ELSEWHERE = frozenset({"P3f", "P3r", "P5"})'),
    ("packed-refs-not-text", '_TEXT_READERS = frozenset({"R_TEXT", "R_PACKED"})', '_TEXT_READERS = frozenset({"R_TEXT"})'),
    ("root-capital-files-are-text", 'elif not relb and ROOT_REF_NAME.fullmatch(ent.name) and ent.name != "HEAD":', "elif False:"),
    ("root-listing-skipped", 'if c["supported"] and not c["plan"].get("listed"):', "if False:"),
    ("git-reflog-skipped", 'c["cand"].update(_git_reflog_names(c["top"], c["d"]))', "pass"),
    ("reflog-files-skipped", 'if c["fmt"] == b"files\\n":\n        c["cand"] |=', 'if False:\n        c["cand"] |='),
    ("non-first-parents-skipped", "                tips |= _non_first_parents(top, tips)\n        # the readers ran", "        # the readers ran"),
    ("names-not-filtered-by-objects", 'tips |= c["acc"] & _have_objects(top, c["acc"]) if c["acc"] else set()', 'tips |= c["acc"]'),
    ("pruned-reflog-not-counted", 'scan.count("reflog_pruned", len(cand - have))\n            return tips', "pass\n            return tips"),
    ("unclassified-not-counted", 'scan.count("gitdir_unclassified", len(c["plan"]["generic"]))', "pass"),
    ("out-of-scope-not-counted", 'scan.count("gitdir_out_of_scope", c["plan"]["oos"])', "pass"),
    ("registration-prefix-lost", 'pre = "worktrees/_/" if is_reg else ""', 'pre = ""'),
    ("registration-never-detected", "is_reg = os.path.realpath(os.path.dirname(d)) == reg_root", "is_reg = False"),
    ("root-names-not-collected", 'plan["names"].append(ent.name)', "pass"),
    ("link-text-not-read", "                found |= _object_tokens(os.fsencode(os.readlink(full)))\n            else:\n                with _open_regular(full) as fh:\n                    found |= _stream_tokens(fh)\n        except _NotRegular:", "                pass\n            else:\n                with _open_regular(full) as fh:\n                    found |= _stream_tokens(fh)\n        except _NotRegular:"),
    ("fifo-not-blind", "        except _NotRegular:\n            raise Blind(f\"{show(full)} is not a regular file: what it holds cannot be told\") from None\n        except _VANISHED:\n            rec.lost.append(rel)   # a planned file that is gone holds nothing now; it is not a re-walk of this reader, but another pass (git_state_tips_table)\n        except OSError as e:\n            raise Blind(f\"{show(full)} cannot be read ({e.strerror})\") from e\n    return found\n\n\ndef _h_strict", "        except _NotRegular:\n            continue\n        except _VANISHED:\n            rec.lost.append(rel)   # a planned file that is gone holds nothing now; it is not a re-walk of this reader, but another pass (git_state_tips_table)\n        except OSError as e:\n            raise Blind(f\"{show(full)} cannot be read ({e.strerror})\") from e\n    return found\n\n\ndef _h_strict"),
    ("socket-read-as-file", "            rec.add(full, st)\n            if stat.S_ISSOCK(st.st_mode):\n                continue\n            if stat.S_ISLNK(st.st_mode):\n                found |= _object_tokens(os.fsencode(os.readlink(full)))\n            else:\n                with _open_regular(full) as fh:\n                    found |= _stream_tokens(fh)\n        except _NotRegular:", "            rec.add(full, st)\n            if stat.S_ISLNK(st.st_mode):\n                found |= _object_tokens(os.fsencode(os.readlink(full)))\n            else:\n                with _open_regular(full) as fh:\n                    found |= _stream_tokens(fh)\n        except _NotRegular:"),
    ("walk-entries-not-listed", "                rec.add(full, st)\n                if isdir:", "                if isdir:"),
    ("walk-not-repeated", "        _stable_walk(lambda rec: _table_walk(d, fmt.decode().strip(), is_reg, P, plan, rec, top), d, last=last)", "        _r = _Rec(d)\n        _table_walk(d, fmt.decode().strip(), is_reg, P, plan, _r, top)\n        last[:] = [_r.listing()]"),
    ("p13-text-not-read", 'elif place == "P13" and (relb or ent.name != "index"):', "elif False:"),
    ("index-itself-read-as-text", 'elif place == "P13" and (relb or ent.name != "index"):', 'elif place == "P13":'),
    ("vanished-planned-file-is-unsettled", "            rec.lost.append(rel)   # a planned file that is gone holds nothing now; it is not a re-walk of this reader, but another pass (git_state_tips_table)\n        except OSError as e:\n            raise Blind(f\"{show(full)} cannot be read ({e.strerror})\") from e\n    return found\n\n\ndef _h_strict", "            rec.vanished(full)\n        except OSError as e:\n            raise Blind(f\"{show(full)} cannot be read ({e.strerror})\") from e\n    return found\n\n\ndef _h_strict"),
    ("plan-not-rechecked", "        if not why:\n            if scan is not None:", "        if True:\n            if scan is not None:"),
    ("dummy-child-tests-as-git-dir", "lambda r: r != probe[len(pre):] and is_git_dir(r)", "is_git_dir"),
    ("notes-partial-ignored", "and not _notes_partial(top, d, fmt):", ":"),
    ("notes-partial-reftable-not-listed", 'return any(name == "NOTES_MERGE_PARTIAL" for _, name in _root_ref_listing(top, d)) if top else True', "return False"),
    ("tips-reset-per-pass", '"lost": []})\n        cand: set = set()', '"lost": []})\n        tips = set()\n        cand: set = set()'),
    ("replan-ignores-text-class", 'for k in ("root", "text", "generic", "names"):', 'for k in ("root", "generic", "names"):'),
    ("replan-compares-counts", "if sorted(a[k]) != sorted(b[k]):", "if len(a[k]) != len(b[k]):"),
    ("replan-first-git-dir-only", 'for c in ctx:\n            if c["lost"]:', 'for c in ctx[:1]:\n            if c["lost"]:'),
    ("replan-only-for-added-names", "if sorted(a[k]) != sorted(b[k]):", "if sorted(a[k]) != sorted(b[k]) and (set(b[k]) - set(a[k])):"),   # reviewer R3M1
    ("root-lstat-vanish-not-lost", "rec.lost.append(name)   # ROOT-LSTAT", "pass   #"),
    ("root-lost-not-propagated", "lost.extend(rec.lost)   # ROOT-PROPAGATE", "pass   #"),
    ("read-time-vanish-not-recorded", 'c["lost"].extend(getattr(rec, "lost", ()))', "pass"),
    # round 5 (review R4-1): the aggregation of `lost`, one mutant per enumerated site (see test_lost_collection_sites_are_the_enumerated_ones)
    ("root-lost-overwritten-per-walk", "lost.extend(rec.lost)   # ROOT-PROPAGATE", "lost[:] = rec.lost   #"),   # reviewer R4M3
    ("lost-checked-last-git-dir-only", 'for c in ctx:\n            if c["lost"]:', 'for c in ctx:\n            if c["lost"] and c is ctx[-1]:'),   # reviewer R4M9
    ("lost-never-checked", 'for c in ctx:\n            if c["lost"]:', 'for c in ctx:\n            if False:'),
    ("lost-kept-across-passes", '"lost": []})\n        cand: set = set()', '"lost": globals().setdefault("_LK", {}).setdefault(d, [])})\n        cand: set = set()'),
    ("strict-handler-lost-not-passed", 'name, c["lost"])[0]', 'name)[0]'),
    ("text-handler-lost-overwritten", 'c["lost"].extend(getattr(rec, "lost", ()))', 'c["lost"][:] = getattr(rec, "lost", ())'),
    ("text-reader-vanish-not-lost", "rec.lost.append(rel)   # a planned file", "pass   # a planned file"),
    ("root-lost-guard-disabled", "if lost is not None:\n            lost.extend", "if False:\n            lost.extend"),
    ("root-open-vanish-silent", "    except _VANISHED:\n        rec.vanished(path)\n        return set(), False\n    except OSError as e:\n        raise Blind(f\"{show(path)} cannot be read", "    except _VANISHED:\n        return set(), False\n    except OSError as e:\n        raise Blind(f\"{show(path)} cannot be read"),   # reviewer R4M2
    # round 6 (review R5-1): the remaining dimensions of the aggregation of `lost` (reviewer mutants RA, RB, RC, RE of round 5)
    ("root-lost-last-walk-only", "lost.extend(rec.lost)   # ROOT-PROPAGATE", "[lost.remove(n) for n in getattr(one, 'mine', [])]; one.mine = list(rec.lost); lost.extend(rec.lost)   #"),   # reviewer RA
    ("lost-checked-first-git-dir-only", 'for c in ctx:\n            if c["lost"]:', 'for c in ctx:\n            if c["lost"] and c is ctx[0]:'),   # reviewer RB
    ("generic-lost-not-propagated", 'c["lost"].extend(getattr(rec, "lost", ()))', 'c["lost"].extend(getattr(rec, "lost", ()) if key == "text" else ())'),   # reviewer RC
    ("lost-ignored-on-last-pass", 'for c in ctx:\n            if c["lost"]:', 'for c in ctx:\n            if c["lost"] and _attempt < 3:'),   # reviewer RE
    # round 7 (review R6-1): the lost check composed with "the file is absent / present at the check, present / absent later"
    ("lost-counts-only-if-present-at-check", 'for c in ctx:\n            if c["lost"]:', 'for c in ctx:\n            if [n for n in c["lost"] if os.path.lexists(os.path.join(c["d"], n))]:'),   # reviewer N19
    ("lost-counts-only-if-absent-at-check", 'for c in ctx:\n            if c["lost"]:', 'for c in ctx:\n            if [n for n in c["lost"] if not os.path.lexists(os.path.join(c["d"], n))]:'),   # class: complement of N19
    ("lost-counts-only-if-in-start-plan-names", 'for c in ctx:\n            if c["lost"]:', 'for c in ctx:\n            if [n for n in c["lost"] if n in c["plan"]["names"]]:'),   # class: present at plan time
    ("lost-counts-only-if-in-replan-names", 'for c in ctx:\n            if c["lost"]:', 'for c in ctx:\n            if [n for n in c["lost"] if n in plan_of(c["d"])[0]["names"]]:'),   # class: present at re-plan time
    ("lost-counts-only-if-first-name-present", 'for c in ctx:\n            if c["lost"]:', 'for c in ctx:\n            if c["lost"] and os.path.lexists(os.path.join(c["d"], sorted(set(c["lost"]))[0])):'),   # class: first vanished name present
    ("lost-counts-only-if-last-name-present", 'for c in ctx:\n            if c["lost"]:', 'for c in ctx:\n            if c["lost"] and os.path.lexists(os.path.join(c["d"], c["lost"][-1])):'),   # class: last vanished name present
    ("lost-counts-only-if-all-present", 'for c in ctx:\n            if c["lost"]:', 'for c in ctx:\n            if c["lost"] and all(os.path.lexists(os.path.join(c["d"], n)) for n in c["lost"]):'),   # class: every vanished name present
    # round 8 (review R7-1, R7-2): the text/generic reader's own aggregation and its stable walk
    ("text-lost-propagated-only-if-walk-read-nothing", 'c["lost"].extend(getattr(rec, "lost", ()))', 'c["lost"].extend(getattr(rec, "lost", ()) if not got else ())'),   # reviewer Q
    ("text-walk-unwrapped", 'c["acc"] |= _stable_walk(one, c["d"])', 'c["acc"] |= one(_Rec(c["d"]))'),   # reviewer N
    # round 8 siblings of R7-1/R7-2: how the names of several files / several handlers / several git directories of ONE walk or pass are combined
    ("text-reader-keeps-last-file-only", "                with _open_regular(full) as fh:\n                    found |= _stream_tokens(fh)\n        except _NotRegular:", "                with _open_regular(full) as fh:\n                    found = _stream_tokens(fh)\n        except _NotRegular:"),
    ("text-reader-link-text-overwrites", "                found |= _object_tokens(os.fsencode(os.readlink(full)))\n            else:", "                found = _object_tokens(os.fsencode(os.readlink(full)))\n            else:"),
    ("strict-handler-keeps-last-root-file-only", 'c["acc"] |= _root_file(c["top"], c["d"], name, c["lost"])[0]', 'c["acc"] = _root_file(c["top"], c["d"], name, c["lost"])[0]'),
    ("tips-overwritten-per-handler", 'tips |= c["acc"] & _have_objects(top, c["acc"]) if c["acc"] else set()', 'tips = c["acc"] & _have_objects(top, c["acc"]) if c["acc"] else set()'),
    ("reflog-candidates-overwritten-per-git-dir", 'cand |= c["cand"]', 'cand = c["cand"]'),
    ("git-dirs-main-only", "dirs = [gitdir] + _other_worktree_dirs(common, gitdir)\n\n    def plan_of(d):", "dirs = [gitdir]\n\n    def plan_of(d):"),
    ("non-first-parents-dropped", "                tips |= _non_first_parents(top, tips)", "                pass"),
    ("candidates-not-filtered-by-object-presence", "                have = _have_objects(top, cand)\n                tips |= have", "                have = cand\n                tips |= have"),
    # round 9 (R8-1, R8-2, R8-3)
    ("text-reader-stops-at-first-vanish", "rec.lost.append(rel)   # a planned file that is gone holds nothing now; it is not a re-walk of this reader, but another pass (git_state_tips_table)", "rec.lost.append(rel)\n            break"),   # reviewer BRK: pinned by the read itself (the result is equal once the pass-level check exists)
    ("text-reader-rows-not-listed", "            st = os.lstat(full)\n            rec.add(full, st)\n            if stat.S_ISSOCK(st.st_mode):\n                continue\n            if stat.S_ISLNK(st.st_mode):\n                found |= _object_tokens(os.fsencode(os.readlink(full)))", "            st = os.lstat(full)\n            if stat.S_ISSOCK(st.st_mode):\n                continue\n            if stat.S_ISLNK(st.st_mode):\n                found |= _object_tokens(os.fsencode(os.readlink(full)))"),   # reviewer TEXT-REC-ADD-DROPPED
    # R10: the pass listing compare (below) covers what the walk listing covers for most files, so the walk compare alone is defence in depth
    # for the files the pass listing leaves out (modules/, refs/, index); this mutant switches OFF both compares at once
    ("pass-listing-not-compared", '            moved = _listing_diff(c["listing"], listing_now)\n            if not moved:\n                pl_now = _pass_listing(c["d"])', '            moved = ""\n            if False:\n                pl_now = _pass_listing(c["d"])'),
    ("pass-listing-compares-names-only", "    if a == b:\n        return \"\"\n    ra, rb", "    if [r[0] for r in a] == [r[0] for r in b]:\n        return \"\"\n    ra, rb"),
    ("production-pass-listing-not-compared", "        if None not in before and before == after:", "        if True:"),
    ("production-unlistable-counts-as-equal", "        if None not in before and before == after:", "        if before == after:"),
    ("production-after-listing-is-the-before", "        after = _pass_listings(_dirs_now(common, gitdir))", "        after = before"),
    ("production-names-of-earlier-pass-dropped", "        tips |= pass_tips\n", "        tips = pass_tips\n"),
    # round 10 (review R9-1 R9M2..R9M5, R9-2, R9-3)
    ("pass-listing-not-recursive", "                    rows.append((rel, stat.S_IFMT(st.st_mode)))\n                    stack.append(full)", "                    rows.append((rel, stat.S_IFMT(st.st_mode)))"),
    ("pass-listing-skips-reftable", '"index", "refs", "packed-refs", CACHE_DIR})', '"index", "refs", "packed-refs", "reftable", CACHE_DIR})'),
    ("production-listings-first-git-dir-only", "    return [_pass_listing(d) for d in dirs]", "    return [_pass_listing(d) for d in dirs[:1]] + [()] * (len(dirs) - 1)"),
    ("shadow-moved-check-first-git-dir-only", '            moved = _listing_diff(c["listing"], listing_now)\n            if not moved:', '            moved = _listing_diff(c["listing"], listing_now) if c is ctx[0] else ""\n            if not moved and c is ctx[0]:'),
    ("shadow-pass-listing-not-taken", "        pass_before = [_pass_listing(d) for d in dirs]", "        pass_before = [()] * len(dirs)"),
    ("shadow-pass-listing-not-compared", '                moved = "a directory could not be listed" if pl_now is None or pl_then is None else _listing_diff(pl_then, pl_now)', '                moved = "a directory could not be listed" if pl_now is None or pl_then is None else ""'),
    ("pass-listing-lists-the-index", '{"objects", "modules", "worktrees", "lfs", "index", "refs",', '{"objects", "modules", "worktrees", "lfs", "refs",'),
    ("pass-listing-lists-refs", '"lfs", "index", "refs", "packed-refs", CACHE_DIR})', '"lfs", "index", "packed-refs", CACHE_DIR})'),
    ("pass-listing-lists-packed-refs", '"lfs", "index", "refs", "packed-refs", CACHE_DIR})', '"lfs", "index", "refs", CACHE_DIR})'),
    ("pass-listing-lists-the-cache", '"lfs", "index", "refs", "packed-refs", CACHE_DIR})', '"lfs", "index", "refs", "packed-refs"})'),
    ("pass-listing-compares-identity-not-content", "elif stat.S_ISREG(st.st_mode) and st.st_size <= PASS_HASH_LIMIT:", "elif False:"),
    ("pass-listing-content-ignored", "rows.append((rel, stat.S_IFMT(st.st_mode), st.st_size, _digest_regular(full)))", "rows.append((rel, stat.S_IFMT(st.st_mode), st.st_size, \"\"))"),
    ("production-no-pause-between-passes", "            _stable_sleep(LOCK_DELAYS[min(_attempt - 1, len(LOCK_DELAYS) - 1)])   # R9-3: a writer", "            pass   # R9-3: a writer"),
    ("shadow-no-pause-between-passes", "            _stable_sleep(LOCK_DELAYS[min(_attempt - 1, len(LOCK_DELAYS) - 1)])   # R9-3\n", "            pass   # R9-3\n"),
    ("production-single-pass", "    for _attempt in range(PASS_LIMIT):\n        if _attempt:\n            _stable_sleep(LOCK_DELAYS[min(_attempt - 1, len(LOCK_DELAYS) - 1)])   # R9-3: a writer", "    for _attempt in range(1):\n        if _attempt:\n            _stable_sleep(LOCK_DELAYS[min(_attempt - 1, len(LOCK_DELAYS) - 1)])   # R9-3: a writer"),
    ("outer-blind-names-nothing", 'f"{why}): retry when no git command is running")', '"?): retry when no git command is running")'),
]


def run(tool: str, extra=()):
    """IDALLOC_MUTATION_RUN=1: the text census test is skipped, so a kill is behavioural (R5-2: the census killed every mutant that edited a `lost` line by text alone)."""
    env = dict(os.environ, ID_ALLOCATOR=tool, PYTHONDONTWRITEBYTECODE="1", IDALLOC_MUTATION_RUN="1", IDALLOC_MUTATION_RUNNER=str(os.getpid()))   # R7-N2: the runner's own pid, which the test compares with its parent pid
    p = subprocess.run([sys.executable, TEST, *extra], env=env, capture_output=True, text=True)
    out = p.stdout + p.stderr
    m = re.search(r"Ran (\d+) tests?", out)
    return p.returncode, int(m.group(1)) if m else 0, out


def main() -> int:
    only = sys.argv[sys.argv.index("--only") + 1:] if "--only" in sys.argv else None
    shard = None
    if "--shard" in sys.argv:
        i, n = sys.argv[sys.argv.index("--shard") + 1].split("/")
        shard = (int(i), int(n))
    src = open(SRC, encoding="utf-8").read()
    names = [m[0] for m in MUTANTS]
    if len(set(names)) != len(names):
        print("duplicate mutant names"); return 2
    with tempfile.TemporaryDirectory(prefix="idalloc-shadow-mut.") as box:
        for f in ("id_allocator_places.py", "id_allocator_exclusions.tsv"):
            shutil.copy(os.path.join(WI, f), box)
        path = os.path.join(box, "id_allocator.py")
        shutil.copy(SRC, path)
        if not only and (shard is None or shard[0] == 0):
            rc, n, out = run(path)
            if rc != 0 or n == 0:
                print("baseline not green:\n" + out[-800:]); return 1
            print(f"baseline OK ({n} tests)", flush=True)
        bad = total = 0
        for idx, (name, find, repl) in enumerate(MUTANTS):
            if only and name not in only:
                continue
            if shard and idx % shard[1] != shard[0]:
                continue
            total += 1
            if src.count(find) != 1:
                print(f"SETUP-ERROR {name}: find text occurs {src.count(find)} times"); return 2
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(src.replace(find, repl))
            rc, n, out = run(path, ("-f",))   # fail fast: a kill needs one failing test, not the whole suite
            killed = n > 0 and rc != 0 and ("FAIL:" in out or "ERROR:" in out)
            print(("KILLED   " if killed else "SURVIVED ") + name + ("  (NO-RUN)" if n == 0 else ""), flush=True)
            bad += 0 if killed else 1
    print(f"{total - bad}/{total} killed")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
