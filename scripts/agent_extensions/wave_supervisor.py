#!/usr/bin/env python3
"""wave_supervisor.py — durable task queue + concurrency keep-alive (§11.4.232/§11.4.233).

WHY THIS EXISTS (measured, not theorised)
-----------------------------------------
An instability census over 296 subagent runs found 77 TIMEOUTs, and the important finding was not the
count but the SHAPE:

    launch a hand-written wave -> some agents die at the 1800s wall -> NOTHING re-launches them
    -> the conductor notices later -> the operator prods -> a new hand-written wave -> repeat

Every symptom of "extreme instability" this project reported reduces to ONE missing component: nothing
owned the loop except the conductor's attention. A died agent was simply gone; a finished wave left
zero running and looked like a stop; each wave re-derived its task list from scratch, so two waves
drifted from each other.

This tool makes the QUEUE the source of truth and the conductor a reader of it.

    a timeout is an ATTEMPT, not a loss
    a finished wave is a QUEUE position, not a stop
    "what runs next" is a query, not a decision

Subcommands
-----------
  seed     build the queue from specs/002-*/tasks.md
  next -n  print the next N pending task ids + briefs (what to launch)
  start ID mark running and increment attempts
  done ID  mark done
  fail ID  mark failed (retries while attempts < max)
  status   census: pending / running / done / failed / exhausted
  reap     return RUNNING rows older than --stale-min to pending (a dead agent's work is not lost)

Exit codes: 0 ok, 1 nothing pending (queue drained), 2 BLIND (queue unreadable/absent).

State file: docs/mission/v77/wave_queue.tsv  (durable, tracked, §11.4.95 authoritative-source)

Classification: universal (§11.4.17). Consumer data: queue path and max attempts.
"""

from __future__ import annotations

import argparse
import csv
import os
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
QUEUE = ROOT / "docs/mission/v77/wave_queue.tsv"
FIELDS = [
    "id",
    "phase",
    "brief",
    "state",
    "attempts",
    "max_attempts",
    "started_at",
    "note",
]
MAX_ATTEMPTS = 3


def die(msg: str, code: int = 2) -> None:
    print(f"WAVE-SUPERVISOR: BLIND — {msg}", file=sys.stderr)
    raise SystemExit(code)


def _int(value, default: int = 0) -> int:
    """Parse an int from TSV cell data, never raising.

    The queue is a hand-editable tracked file, so `attempts` / `max_attempts` can be blank, corrupt or
    a stray word. A bare `int(...)` here would crash the ONE component that drives every other task —
    a supervisor brought down by a malformed cell it was supposed to supervise. Unparseable means
    default, and the caller keeps running.
    """
    try:
        return int(str(value).strip())
    except (TypeError, ValueError):
        return default


def load() -> list[dict]:
    if not QUEUE.exists():
        die(f"queue absent at {QUEUE}; run `seed` first")
    with QUEUE.open(newline="", encoding="utf-8") as fh:
        rows = list(csv.DictReader(fh, delimiter="\t"))
    if not rows:
        die("queue file exists but has no data rows")
    for r in rows:
        r.setdefault("attempts", "0")
        r.setdefault("max_attempts", str(MAX_ATTEMPTS))
        r.setdefault("note", "")
    return rows


def save(rows: list[dict]) -> None:
    tmp = QUEUE.with_suffix(".tsv.tmp")
    with tmp.open("w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=FIELDS, delimiter="\t", extrasaction="ignore")
        w.writeheader()
        w.writerows(rows)
    os.replace(tmp, QUEUE)  # atomic


def seed() -> int:
    tasks = ROOT / "specs/002-v77-efficiency-closure/tasks.md"
    if not tasks.exists():
        die(f"{tasks} absent — cannot seed")
    rows, phase = [], "P0"
    for line in tasks.read_text(encoding="utf-8").splitlines():
        s = line.strip()
        if s.startswith("## Phase"):
            phase = s.split("Phase", 1)[1].strip().split("—")[0].strip()
            continue
        if s.startswith("- [ ] T"):
            # "- [ ] T001 Close ..." splits to ['-','[',']','T001',...] —
            # the id is at index 3, NOT 2. Taking [2] yielded ']' for every row,
            # so the whole queue was keyed on a single bogus id. Find it by shape.
            parts = s.split()
            tid = next((p for p in parts if p.startswith("T") and p[1:].isdigit()), "")
            if not tid:
                continue
            brief = s.split(tid, 1)[1].strip(" —-")
            rows.append(
                {
                    "id": tid,
                    "phase": phase,
                    "brief": brief,
                    "state": "pending",
                    "attempts": "0",
                    "max_attempts": str(MAX_ATTEMPTS),
                    "started_at": "",
                    "note": "",
                }
            )
    if not rows:
        die("no '- [ ] T###' lines found in tasks.md")
    QUEUE.parent.mkdir(parents=True, exist_ok=True)
    save(rows)
    print(f"seeded {len(rows)} task(s) into {QUEUE.relative_to(ROOT)}")
    return 0


def editable(rows: list[dict]) -> list[dict]:
    return [
        r
        for r in rows
        if r["state"] == "pending"
        or (r["state"] == "failed" and _int(r["attempts"]) < _int(r["max_attempts"]))
    ]


def main() -> int:
    ap = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    ap.add_argument(
        "cmd", choices=["seed", "next", "start", "done", "fail", "status", "reap"]
    )
    ap.add_argument("id", nargs="?")
    ap.add_argument("-n", type=int, default=3)
    ap.add_argument("--stale-min", type=int, default=35)
    ap.add_argument("--note", default="")
    a = ap.parse_args()

    if a.cmd == "seed":
        return seed()

    rows = load()

    if a.cmd == "status":
        from collections import Counter

        c = Counter(r["state"] for r in rows)
        print(f"  total   {len(rows)}")
        for k in ("pending", "running", "failed", "done"):
            print(f"  {k:8s}{c.get(k, 0)}")
        ex = sum(
            1
            for r in rows
            if r["state"] == "failed" and _int(r["attempts"]) >= _int(r["max_attempts"])
        )
        if ex:
            print(
                f"  EXHAUSTED {ex}  (attempts >= max — needs a human decision, not another retry)"
            )
        return 0 if editable(rows) else 1

    if a.cmd == "next":
        todo = editable(rows)[: a.n]
        if not todo:
            print("QUEUE-DRAINED: nothing pending", file=sys.stderr)
            return 1
        for r in todo:
            att = _int(r["attempts"])
            tag = f" [retry {att}/{r['max_attempts']}]" if att else ""
            print(f"{r['id']}\t{r['phase']}\t{r['brief']}{tag}")
        return 0

    if a.cmd == "reap":
        cutoff = time.time() - a.stale_min * 60
        n = 0
        for r in rows:
            if r["state"] != "running":
                continue
            try:
                started = float(r["started_at"] or 0)
            except ValueError:
                started = 0.0
            if started and started < cutoff:
                r["state"] = "pending"
                r["note"] = (
                    f"reaped after {a.stale_min}m (dead agent; attempt preserved)"
                )
                n += 1
        save(rows)
        print(f"reaped {n} stale RUNNING row(s) back to pending")
        return 0

    if not a.id:
        die(f"{a.cmd} requires a task id")
    hit = next((r for r in rows if r["id"] == a.id), None)
    if hit is None:
        die(f"unknown task id {a.id}")

    if a.cmd == "start":
        # SINGLE-OWNER-PER-PURPOSE (§11.4.232(B)). Starting a task that is ALREADY running would
        # launch a second agent for the same brief while the first is still working — two writers on
        # one scope. Observed in practice: `next` skipped a running task as intended, but a manual
        # `start` on it still succeeded and silently doubled the attempt count and the workload.
        if hit["state"] == "running":
            print(f"{a.id} is ALREADY running (attempts {hit['attempts']}/{hit['max_attempts']}) — "
                  f"refusing to start a second owner. Reap it first if the owner is dead.", file=sys.stderr)
            return 1
        if hit["state"] == "done":
            print(f"{a.id} is already DONE — refusing to re-run", file=sys.stderr)
            return 1
        hit["state"] = "running"
        hit["attempts"] = str(_int(hit["attempts"]) + 1)
        hit["started_at"] = str(int(time.time()))
        hit["note"] = a.note
    elif a.cmd == "done":
        hit["state"] = "done"
        hit["note"] = a.note or hit["note"]
    elif a.cmd == "fail":
        hit["state"] = "failed"
        hit["note"] = a.note or "failed"
    save(rows)
    print(
        f"{a.id} -> {hit['state']} (attempts {hit['attempts']}/{hit['max_attempts']})"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
