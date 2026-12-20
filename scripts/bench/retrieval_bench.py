#!/usr/bin/env python3
"""retrieval_bench.py — measure the three code-retrieval routes on THIS repository.

Purpose
  Produce the evidence that justifies (or refutes) the tiered retrieval policy
  (docs/guides/TIERED_CODE_RETRIEVAL_POLICY.md, §11.4.78/§11.4.275): for a fixed set of
  representative questions, record tool CALLS, BYTES returned, estimated TOKENS and whether
  the known-gold answer was found, for three routes:
    (a) grep+read  — one `rg` call plus ONE full read of the best-ranked hit (the shape an
                     agent actually performs when it falls back to Tier 3);
    (b) codegraph  — one `codegraph query --json` call (the same index the MCP
                     `codegraph_search` tool serves);
    (c) lumen      — one `lumen search --summary` call (the MCP `semantic_search` tool path).
  Byte counts are the real bytes on the wire from each call: an agent pays for what the tool
  RETURNS, not for what it reads internally. Estimated tokens are bytes/4 (a documented
  heuristic, §11.4.207 honest boundary — never a tokenizer count).

Usage
  retrieval_bench.py --project DIR --golden FILE --out DIR [--n 3]
                     [--lumen-project DIR] [--lumen-timeout S] [--codegraph-bin PATH]
                     [--lumen-bin PATH] [--no-read]
  --project           repository under test (grep + codegraph run here)
  --lumen-project     the path Lumen has INDEXED (defaults to --project); kept separate because
                      a Lumen index is keyed to the absolute root it was built for
  --n                 determinism repeats (§11.4.50): every repeat must produce an identical
                      canonical result set, or the run FAILS (exit 1) — timing is excluded from
                      the canonical form and reported separately (see DETERMINISM below)
  --no-read           skip the full-file read leg of route (a) (measures grep alone)
  --lumen-timeout     per-query Lumen timeout in seconds (default 120)

Inputs (golden JSON) — one object per question:
  { "id": "S1", "kind": "structural|semantic", "class": "py|sh|go|...",
    "q": "<the question, verbatim>",
    "grep": "<one regex an experienced developer would type for this question>",
    "cg": "<symbol terms for codegraph>",
    "gold": ["path", ...] }
  "q" is what Lumen receives; "grep" is what route (a) receives; "cg" is what CodeGraph
  receives. All three are declared by the person who authored the question, BEFORE any route
  runs, so no route gets a better prompt than another (§11.4.6).

Outputs  <out>/results.tsv        deterministic, sorted by (id, route), no timestamps
         <out>/summary.txt        one-line verdict summary + per-route aggregates + the
                                  volume report (see DETERMINISM)
         <out>/canonical.sha256   sha256 of the STABLE projection (the determinism evidence)
         <out>/raw/<id>.<route>.out the exact bytes each route returned (the raw evidence)
         <out>/raw/<id>.<route>.meta TSV: calls, bytes, wall seconds, exit/latency note

DETERMINISM (§11.4.50) — which columns are asserted, and why not all of them
  The canonical hash covers the STABLE projection only: id, kind, class, route, VERDICT and
  CALLS. Those are the semantic outcome of a measurement and are reproducible by construction.
  The volume columns (bytes, est_tokens) are NOT in the hash and are REPORTED per repeat instead.
  Reason (measured 2026-12-06, §11.4.102 root cause, not a tolerance): the routes measure a LIVE,
  MUTABLE tree. `bytes` for route (a) is len(rg output + one file read) over ./ — 89 files of this
  repository changed while a default run was in flight, so the same query returned 190346 B,
  191417 B and 192586 B in three consecutive repeats. A quantity whose INPUT changes during the
  measurement is not a deterministic quantity, so asserting equality on it makes the verdict a
  property of tree churn rather than of the instrument (§11.4.50 says nothing about tolerating a
  flake; §11.4.248 says such a test is the defect). Pinning the input instead of dropping the
  column is not available: routes (b) and (c) answer from a CodeGraph/Lumen index keyed to the
  real project root, so a snapshot would have to be re-indexed (minutes) before it could be
  measured. The exclusion is bounded, not silent: the volume columns stay in every evidence file,
  their per-repeat totals are printed, and a run in which NO route reports a byte is rejected
  (exit 1, `volume instrument blind`) so the excluded metric cannot rot into a constant zero.

Exit codes  0 every repeat identical (the measurement is trustworthy) AND the volume columns are
              live (at least one route returned bytes)
            1 the repeats DIVERGED (non-deterministic measurement — the numbers are not evidence),
              or the volume measurement is blind (every route reported 0 B)
            2 usage / missing input / no route could run at all

Side effects  read-only: runs rg/codegraph/lumen queries. Route (c) uses `lumen search`, whose
              EnsureFresh may incrementally index the given project — point --lumen-project at an
              already-indexed root and expect that behaviour (documented, §11.4.275).
Dependencies  python3, rg, the codegraph binary, the lumen binary (missing routes are recorded
              BLOCKED with the reason, never silently dropped).
Classification: universal (§11.4.17). Implements §11.4.274 (mechanical work in a script).
"""

import argparse
import contextlib
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time

ROUTES = ("grep", "codegraph", "lumen")

# Result-row columns: id, kind, class, route, verdict, calls, bytes, est_tokens, note.
# STABLE is the projection the determinism assertion hashes (§11.4.50): a semantic outcome that is
# reproducible by construction. VOLUME is measured over a live, mutable working tree, so it is
# reported per repeat and never asserted equal (see the DETERMINISM block in the module docstring
# for the measured root cause and for why pinning the input is not available here).
STABLE = (0, 1, 2, 3, 4, 5)
VOLUME = (6, 7)


def fingerprint(rows, cols):
    """sha256 over one projection of the result rows, columns in the given order."""
    text = "\n".join("\t".join(str(row[i]) for i in cols) for row in rows)
    return hashlib.sha256(text.encode()).hexdigest()


def run(cmd, cwd, timeout):
    """Run one command in ITS OWN PROCESS GROUP and kill the whole group on timeout.

    MEASURED (§11.4.201(12) footgun): a plain subprocess.run(timeout=...) HANGS after the timeout
    when the child leaves a grandchild holding the inherited stdout/stderr pipes — communicate()
    waits for EOF, not for the child. `lumen search` does exactly that on a loaded host. Killing the
    process group and reading through files instead of pipes makes the timeout a real bound.
    """
    import tempfile

    t0 = time.time()
    with tempfile.TemporaryFile() as fo, tempfile.TemporaryFile() as fe:
        try:
            p = subprocess.Popen(
                cmd, cwd=cwd, stdout=fo, stderr=fe, start_new_session=True
            )
        except FileNotFoundError:
            return -2, b"", f"missing binary: {cmd[0]}".encode(), time.time() - t0
        # Read the group id NOW, while the child is unreaped (a zombie still has its pgid and its pid
        # cannot be reused). Read after wait(), the child is gone, getpgid raises and a grandchild left in
        # the group is never killed (review r2 of vehicle/gates-main F11).
        # For our own unreaped child this read cannot fail on Linux. If it does, nothing is tolerated
        # (review r3 N2): going on without the group id would skip the group kill below silently and leak a
        # grandchild. Fail closed (§11.4.252): start_new_session=True made the child a session leader, whose
        # group id is its own pid and cannot change, so that group is killed, the child is reaped, and the
        # error is raised.
        try:
            pgid = os.getpgid(p.pid)
        except OSError:
            lead = p.pid
            try:
                if isinstance(lead, int) and lead > 1 and lead != os.getpgrp():
                    with contextlib.suppress(ProcessLookupError):  # guardrails:allow the group already exited; nothing left to signal
                        os.killpg(lead, 9)
            finally:
                p.kill()
                p.wait()
            raise
        # Wait for the child WITHOUT reaping it (WNOWAIT), so that its pid, which is the group id, stays ours until
        # the group has been signalled: once a child is reaped its pid can be reused, and an unrelated process that
        # took it and made itself a group leader would receive the kill below (review r3 of vehicle/gates-main, nit;
        # fixed in round 4). Popen.wait() reaps, so it is called only after the signal.
        if not hasattr(os, "waitid"):
            # Every platform this bench runs on (Linux) has os.waitid; on one without it the pid-reuse window
            # cannot be closed here, and run() refuses rather than signal a group it can no longer prove is ours.
            p.kill()
            p.wait()
            raise RuntimeError("os.waitid is not available: run() cannot signal the child's group safely")
        deadline = time.monotonic() + timeout
        timed_out = False
        while os.waitid(os.P_PID, p.pid, os.WEXITED | os.WNOHANG | os.WNOWAIT) is None:
            if time.monotonic() >= deadline:
                timed_out = True
                break
            time.sleep(0.05)
        # Reap the whole group: a surviving grandchild holds the pipes.
        # §11.4.263: never signal pgid <= 1 (killpg(1, sig) == kill(-1, sig)),
        # and never our own group.
        # A group that has already exited is the normal case (nothing left to signal). Any other failure,
        # PermissionError included, is not tolerated: it raises (fail closed, §11.4.252), after the direct
        # child is killed and reaped so no running child is left behind the error (review r3).
        # A group id that fails the guard cannot be our session-leader child's (its group id is its own pid, > 1
        # and not ours). That is never skipped silently (review r4): the child is killed by pid, reaped, and an
        # error is raised, because a grandchild may be left that this function can no longer reach.
        if isinstance(pgid, int) and pgid > 1 and pgid != os.getpgrp():
            try:
                with contextlib.suppress(ProcessLookupError):  # guardrails:allow the group already exited; nothing left to signal
                    os.killpg(pgid, 9)
            except OSError:
                p.kill()
                p.wait()
                raise
        else:
            p.kill()
            p.wait()
            raise RuntimeError("refusing to signal process group %r: not the child's own group (§11.4.263)" % (pgid,))
        rc = p.wait()
        if timed_out:
            rc = -9
        fo.seek(0)
        out = fo.read()
        fe.seek(0)
        err = fe.read()
    secs = time.time() - t0
    if timed_out:
        return -9, out, f"timeout after {timeout}s".encode(), secs
    return rc, out, err, secs


def hit(paths, gold):
    for f in paths:
        for g in gold:
            if f == g or (g.endswith("/") and f.startswith(g)):
                return True
    return False


def route_grep(q, project, do_read, timeout=120, read_cap=65536, out_dir=None):
    """One rg call, then ONE read of the top-ranked hit (what an agent really does).

    DETERMINISM (§11.4.50): rg runs single-threaded with --sort path, because parallel traversal
    returns match order that varies run to run (measured: the same query's top-ranked file changed
    between repeats, which made the whole measurement non-reproducible).
    The read leg is capped at --read-cap bytes (default 64 KiB): reading a 2 MB governance document
    because a generic pattern matched it is not what an agent does, and an uncapped read would let
    one accidental documentation hit dominate the aggregate.
    """
    cmd = ["rg", "-n", "--no-heading", "-m", "40", "-j", "1", "--sort", "path"]
    if out_dir:
        # OBSERVER DECONTAMINATION (§11.4.201(10)): the bench writes its own results INSIDE the
        # project it measures, so an unfiltered rg matches them on the next repeat and the run
        # diverges by exactly the size of its own earlier output (measured: 1.43M -> 1.52M -> 1.60M
        # across three repeats). The instrument must exclude its own footprint.
        rel = os.path.relpath(out_dir, project)
        if not rel.startswith(".."):
            cmd += ["-g", f"!{rel}/**"]
    cmd += ["-e", q["grep"], "."]
    rc, out, err, secs = run(cmd, project, timeout)
    if rc not in (0, 1):
        return {
            "verdict": "ERROR",
            "calls": 1,
            "bytes": len(out),
            "secs": secs,
            "note": f"rg rc={rc} {err.decode('utf-8', 'replace')[:120]}",
            "raw": out,
            "files": [],
        }
    files = []
    for line in out.decode("utf-8", "replace").splitlines():
        f = line.split(":", 1)[0].removeprefix("./")
        if f and f not in files:
            files.append(f)
    if not files:
        return {
            "verdict": "EMPTY",
            "calls": 1,
            "bytes": len(out),
            "secs": secs,
            "note": "no match (an empty result is 'could not look', never 'absent')",
            "raw": out,
            "files": [],
        }
    payload = out
    calls, extra, truncated = 1, 0.0, "no"
    if do_read:
        top = os.path.join(project, files[0])
        try:
            with open(top, "rb") as fh:
                body = fh.read(read_cap + 1)
            if len(body) > read_cap:
                body, truncated = body[:read_cap], "yes"
            payload += body
            calls += 1
        except OSError as exc:
            payload += f"\n<read failed: {exc}>".encode()
    verdict = "HIT" if hit(files, q["gold"]) else "MISS"
    return {
        "verdict": verdict,
        "calls": calls,
        "bytes": len(payload),
        "secs": secs + extra,
        "note": f"top={files[0]}(+read={'capped' if truncated == 'yes' else 'full' if do_read else 'none'})",
        "raw": payload,
        "files": files,
    }


def route_codegraph(q, project, bin_):
    rc, out, err, secs = run(
        [bin_, "query", q["cg"], "--json", "--limit", "10"], project, 120
    )
    if rc != 0:
        return {
            "verdict": "ERROR",
            "calls": 1,
            "bytes": len(out),
            "secs": secs,
            "note": f"codegraph rc={rc} {err.decode('utf-8', 'replace')[:120]}",
            "raw": out,
            "files": [],
        }
    files = []
    try:
        parsed = json.loads(out or b"[]")
    except ValueError:
        parsed = []
        # an unparseable payload is reported through "files == []" -> EMPTY below, never guessed at
    for rec in parsed:
        fp = (rec.get("node") or {}).get("filePath")
        if fp and fp not in files:
            files.append(fp)
    if not files:
        return {
            "verdict": "EMPTY",
            "calls": 1,
            "bytes": len(out),
            "secs": secs,
            "note": "index returned no symbol",
            "raw": out,
            "files": [],
        }
    return {
        "verdict": "HIT" if hit(files, q["gold"]) else "MISS",
        "calls": 1,
        "bytes": len(out),
        "secs": secs,
        "note": f"top={files[0]}",
        "raw": out,
        "files": files,
    }


def route_lumen(q, lumen_project, bin_, timeout):
    if not bin_:
        return {
            "verdict": "BLOCKED",
            "calls": 0,
            "bytes": 0,
            "secs": 0.0,
            "note": "no lumen binary",
            "raw": b"",
            "files": [],
        }
    rc, out, err, secs = run(
        [bin_, "search", "-n", "5", "--summary", "-p", lumen_project, q["q"]],
        "/",
        timeout,
    )
    if rc == -9:
        # A timed-out probe produced NO answer, so it has NO byte metric: a partial read that happens
        # to arrive before the kill is not "how much context this route costs". Counting it made the
        # repeats non-deterministic (0 bytes cold, several KB once warmer) — measured, then fixed.
        return {
            "verdict": "BLOCKED",
            "calls": 1,
            "bytes": 0,
            "secs": secs,
            "note": f"timeout after {timeout}s (query embedding + freshness pass); "
            f"partial={len(out)}B discarded",
            "raw": b"",
            "files": [],
        }
    if rc != 0:
        return {
            "verdict": "ERROR",
            "calls": 1,
            "bytes": len(out),
            "secs": secs,
            "note": f"lumen rc={rc} {err.decode('utf-8', 'replace')[:140]}",
            "raw": out,
            "files": [],
        }
    files = []
    for m in re.finditer(
        r'<result:file filename="([^"]+)">', out.decode("utf-8", "replace")
    ):
        if m.group(1) not in files:
            files.append(m.group(1))
    if not files:
        return {
            "verdict": "EMPTY",
            "calls": 1,
            "bytes": len(out),
            "secs": secs,
            "note": "no results (an empty result is 'could not look', never 'absent')",
            "raw": out,
            "files": [],
        }
    return {
        "verdict": "HIT" if hit(files, q["gold"]) else "MISS",
        "calls": 1,
        "bytes": len(out),
        "secs": secs,
        "note": f"top={files[0]}",
        "raw": out,
        "files": files,
    }


def main():
    ap = argparse.ArgumentParser(
        description="Measure the three code-retrieval routes on this repository."
    )
    ap.add_argument("--project", required=True)
    ap.add_argument("--golden", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--n", type=int, default=3)
    ap.add_argument("--lumen-project")
    ap.add_argument("--lumen-timeout", type=int, default=120)
    ap.add_argument("--codegraph-bin", default=shutil.which("codegraph") or "codegraph")
    ap.add_argument("--lumen-bin", default=shutil.which("lumen") or "")
    ap.add_argument("--no-read", action="store_true")
    ap.add_argument(
        "--read-cap",
        type=int,
        default=65536,
        help="bytes the read leg may add (default 64 KiB)",
    )
    a = ap.parse_args()
    project = os.path.abspath(a.project)
    lumen_project = os.path.abspath(a.lumen_project or project)
    if not os.path.isdir(project) or not os.path.isfile(a.golden):
        print("usage: --project DIR and --golden FILE must exist", file=sys.stderr)
        return 2
    with open(a.golden) as fh:
        questions = json.load(fh)
    os.makedirs(os.path.join(a.out, "raw"), exist_ok=True)

    canon_runs = []
    volume_runs = []
    for rep in range(1, a.n + 1):
        rows = []
        for q in sorted(questions, key=lambda x: x["id"]):
            results = {
                "grep": route_grep(
                    q, project, not a.no_read, read_cap=a.read_cap, out_dir=a.out
                ),
                "codegraph": route_codegraph(q, project, a.codegraph_bin),
                "lumen": route_lumen(q, lumen_project, a.lumen_bin, a.lumen_timeout),
            }
            for route, r in results.items():
                stem = os.path.join(a.out, "raw", f"{q['id']}.{route}")
                with open(stem + ".out", "wb") as fh:
                    fh.write(r["raw"])
                with open(stem + ".meta", "w") as fh:
                    fh.write(
                        f"calls\t{r['calls']}\nbytes\t{r['bytes']}\nsecs\t{r['secs']:.3f}\n"
                        f"verdict\t{r['verdict']}\nnote\t{r['note']}\n"
                    )
                rows.append(
                    (
                        q["id"],
                        q["kind"],
                        q.get("class", "-"),
                        route,
                        r["verdict"],
                        r["calls"],
                        r["bytes"],
                        round(r["bytes"] / 4.0),
                        r["note"],
                    )
                )
        canon = fingerprint(rows, STABLE)
        with open(os.path.join(a.out, f"results.rep{rep}.tsv"), "w") as fh:
            fh.writelines(
                ["id\tkind\tclass\troute\tverdict\tcalls\tbytes\test_tokens\tnote\n"]
                + ["\t".join(str(c) for c in row) + "\n" for row in rows]
            )
        canon_runs.append((rep, canon, rows))
        volume_runs.append(
            (
                rep,
                fingerprint(rows, VOLUME),
                {
                    route: sum(row[6] for row in rows if row[3] == route)
                    for route in ROUTES
                },
            )
        )
        print(f"repeat {rep}/{a.n} canonical={canon[:16]}")

    same = len({c for _, c, _ in canon_runs}) == 1
    volume_same = len({v for _, v, _ in volume_runs}) == 1
    # Control needle (§11.4.201(7)(b)) for the REPORTED-only metric: an excluded column that silently
    # rotted into a constant zero would make "not asserted" indistinguishable from "not measured".
    volume_blind = all(t == 0 for _, _, tots in volume_runs for t in tots.values())
    rows = canon_runs[0][2]
    with open(os.path.join(a.out, "results.tsv"), "w") as fh:
        fh.writelines(
            ["id\tkind\tclass\troute\tverdict\tcalls\tbytes\test_tokens\tnote\n"]
            + ["\t".join(str(c) for c in row) + "\n" for row in rows]
        )
    with open(os.path.join(a.out, "canonical.sha256"), "w") as fh:
        fh.write(f"{canon_runs[0][1]}\n")

    agg = {}
    for row in rows:
        b = agg.setdefault(
            row[3],
            {
                "calls": 0,
                "bytes": 0,
                "HIT": 0,
                "MISS": 0,
                "EMPTY": 0,
                "ERROR": 0,
                "BLOCKED": 0,
                "n": 0,
            },
        )
        b["calls"] += row[5]
        b["bytes"] += row[6]
        b[row[4]] += 1
        b["n"] += 1
    lines = [
        (
            f"determinism: {'IDENTICAL' if same else 'DIVERGED'} "
            f"(n={a.n}, canonical={canon_runs[0][1][:16]}, columns=id,kind,class,route,verdict,calls)"
        )
    ]
    for route in ROUTES:
        b = agg.get(route)
        if not b:
            continue
        lines.append(
            f"{route:<10} questions={b['n']} calls={b['calls']} bytes={b['bytes']} "
            f"est_tokens={b['bytes'] // 4} hit={b['HIT']} miss={b['MISS']} empty={b['EMPTY']} "
            f"error={b['ERROR']} blocked={b['BLOCKED']}"
        )
    timeline = []
    for row in rows:
        stem = os.path.join(a.out, "raw", f"{row[0]}.{row[3]}.meta")
        try:
            with open(stem) as mf:
                secs = next(
                    ln.split("\t")[1].strip() for ln in mf if ln.startswith("secs\t")
                )
        except (OSError, IndexError, StopIteration):
            secs = "?"
        timeline.append(f"{row[0]}/{row[3]}={secs}s")
    lines.append(
        "wall_seconds (excluded from the canonical hash): " + " ".join(timeline)
    )
    # The volume columns are evidence, not an assertion: reported every repeat so a human (or a later
    # gate) can SEE the tree move, and never turned into a flake by comparing them across repeats.
    per_route = " ".join(
        f"{route}=" + "/".join(str(tots[route]) for _, _, tots in volume_runs)
        for route in ROUTES
    )
    lines.append(
        "volume: "
        + ("STABLE" if volume_same else "VOLATILE")
        + " (live tree; bytes/est_tokens are REPORTED, never asserted — see DETERMINISM) bytes-per-repeat "
        + per_route
    )
    if volume_blind:
        lines.append(
            "volume: BLIND — every route reported 0 B on every repeat; the reported metric "
            "measures nothing, so this run is not evidence"
        )
    with open(os.path.join(a.out, "summary.txt"), "w") as fh:
        fh.write("\n".join(lines) + "\n")
    print("\n".join(lines))
    return 0 if (same and not volume_blind) else 1


if __name__ == "__main__":
    sys.exit(main())
