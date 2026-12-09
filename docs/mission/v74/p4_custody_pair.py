#!/usr/bin/env python3
"""p4_custody_pair.py — build a real §11.4.115(F) RED+GREEN verdict pair.

──────────────────────────────────────────────────────────────────────────────
Purpose
──────────────────────────────────────────────────────────────────────────────
Mission v74 / P4: turn a done-claiming item from the brownfield ratchet into a
COMPLETE §11.4.146(D3) custody chain by producing the one link that cannot be
manufactured from a schema: the machine-written verdict pair.

For one item it runs the item's REAL guard (an executable test already in the
tree, §11.4.224(A) "the real invocation path") against TWO distinct artifacts
of the SUT:

  GREEN  the tree at the pinned HEAD commit                -> exit 0, N times
  RED    the same tree with the fix undone:                  -> exit != 0
         `--red-mode checkout` restores the pre-fix version of the named
         source paths from `<red-ref>^` (the fix commit's parent), or
         `--red-mode delete` removes the named data paths the fix added

and records both polarities with the target fingerprint READ FROM THE TARGET AT
RUN TIME (§11.4.226(2)), the iteration count (§11.4.50), the observed exit
codes and the artifact identity.

──────────────────────────────────────────────────────────────────────────────
What it deliberately does NOT do
──────────────────────────────────────────────────────────────────────────────
* It never invents a RED. If GREEN is not clean, or the RED run still exits 0,
  it reports the fact and exits non-zero WITHOUT writing a pair. An item whose
  fix is coverage-only (the guard was added BY the fix and no behaviour
  changed) cannot have a §11.4.115(F)(2) RED at all — that is reported as
  `BLOCKED` by the caller, never manufactured here.
* It does not mutate the live checkout. Every run happens in a separate
  `git worktree` (§11.4.119 single-owner: the live tree belongs to whoever is
  writing it).
* It does not register the pair until `--record` is passed, and `--record` only
  writes rows the schema's own CHECK constraints accept.

──────────────────────────────────────────────────────────────────────────────
Usage
──────────────────────────────────────────────────────────────────────────────
    p4_custody_pair.py --item CON-216 \
        --guard scripts/fastcycle/tests/test_host_report_probe_thread_headroom_r2_regression.sh \
        --red-mode checkout --red-ref bf15deeb \
        --source scripts/fastcycle/host/host_report.py \
        --evidence-class source [--record] [--iterations 3]

    # data-shaped fix (the fix ADDED consumer data the gate needs)
    p4_custody_pair.py --item CON-599 --guard scripts/gates/cm_escape_ratchet.sh \
        --red-mode delete --delete docs/requests/discovery_channel.jsonl

    # probe only — run both polarities, write nothing, print the verdict lines
    ... --probe

Options
    --worktree PATH     the disposable worktree (default: the repo sibling
                        `.custody-work/wt`, i.e. OUTSIDE a scratch area, §12.9)
    --iterations N      GREEN iterations (default 3 — the §11.4.50 default)
    --red-iterations N  RED iterations (default 1; a RED is one observation of
                        the defective state, GREEN is the determinism claim)
    --timeout S         per-run timeout (default 900)
    --evidence-class    source | artifact | runtime — the class this pair
                        honestly achieves; written verbatim, never upgraded
    --record            register the guard and both verdicts in the custody
                        store (docs/custody.db, per config/custody.conf)
    --probe             do not write evidence files or rows

──────────────────────────────────────────────────────────────────────────────
Outputs
──────────────────────────────────────────────────────────────────────────────
`docs/qa/custody_v74/<item>/` — `green-<n>.log`, `red.log`, `pair.json`
(`--record`) rows in `guard_registry` + `verdicts`
stdout, always exactly:
    PAIR: <item> GREEN=<0|rc> RED=<0|rc> fingerprints=<equal|distinct> verdict=<PAIR|NO-PAIR>
plus one `PAIR-REASON: …` line when the verdict is NO-PAIR.

Exit codes: 0 PAIR · 4 NO-PAIR · 2 config/environment error.

──────────────────────────────────────────────────────────────────────────────
Dependencies
──────────────────────────────────────────────────────────────────────────────
python3 (stdlib), git, bash. Read-only against the pinned tree.

Cross-references: §11.4.115(F), §11.4.226, §11.4.50, §11.4.146(D3), §11.4.274,
`scripts/custody/custody_sweep.py`, `scripts/custody/custody_schema.sql`.

Classification: universal (§11.4.17) — every project literal arrives as an
argument; the tool carries none.
"""

from __future__ import annotations
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import argparse
import hashlib
import json
import shutil
import socket
import subprocess
import sys
from datetime import UTC, datetime
from pathlib import Path

EXIT_PAIR = 0
EXIT_CONFIG = 2
EXIT_NO_PAIR = 4


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def fingerprint(root: Path, paths: list[str]) -> str:
    """Content-addressed identity of the artifact under test, read from the tree.

    `path\tsha256` for every artifact path, sorted, then hashed. A missing
    artifact is recorded as `-` rather than silently skipped, so a deleted
    artifact cannot masquerade as a present one (§11.4.201(6)).
    """
    lines = []
    for rel in sorted(paths):
        p = root / rel
        lines.append(f"{rel}\t{sha256_file(p) if p.is_file() else '-'}")
    return hashlib.sha256("\n".join(lines).encode()).hexdigest()


def run(cmd: list[str], cwd: Path, timeout: int) -> tuple[int, str]:
    try:
        proc = subprocess.run(
            cmd,
            cwd=str(cwd),
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
    except subprocess.TimeoutExpired:
        return 124, f"TIMEOUT after {timeout}s: {' '.join(cmd)}\n"
    return proc.returncode, (proc.stdout or "") + (proc.stderr or "")


def git(worktree: Path, *args: str) -> tuple[int, str]:
    rc, out = run(["git", "-C", str(worktree), *args], worktree, 180)
    return rc, out


def reset(worktree: Path) -> None:
    git(worktree, "checkout", "--", ".")
    git(worktree, "clean", "-fdxq")


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(add_help=True)
    ap.add_argument("--item", required=True)
    ap.add_argument("--guard", required=True, help="repo-relative guard/test path")
    ap.add_argument("--red-mode", choices=("checkout", "delete"), required=True)
    ap.add_argument(
        "--red-ref", default="", help="the fix commit (RED uses its parent)"
    )
    ap.add_argument("--source", default="", help="comma-separated pre-fix source paths")
    ap.add_argument("--delete", default="", help="comma-separated data paths to remove")
    ap.add_argument(
        "--root", default="", help="repo root holding the GUARD (default: this repo)"
    )
    ap.add_argument("--worktree", default="")
    ap.add_argument("--iterations", type=int, default=3)
    ap.add_argument("--red-iterations", type=int, default=1)
    ap.add_argument("--timeout", type=int, default=900)
    ap.add_argument("--evidence-class", default="source")
    ap.add_argument("--custody-db", default="", help="default: <root>/docs/custody.db")
    ap.add_argument("--record", action="store_true")
    ap.add_argument("--probe", action="store_true")
    args = ap.parse_args(argv)

    root = (
        Path(args.root).resolve() if args.root else Path(__file__).resolve().parents[3]
    )
    worktree = (
        Path(args.worktree).resolve()
        if args.worktree
        else (root.parent / ".custody-work" / "wt")
    )
    guard_rel = args.guard
    sources = [s for s in (args.source or "").split(",") if s]
    deletes = [d for d in (args.delete or "").split(",") if d]

    if not worktree.is_dir():
        print(f"PAIR: {args.item} GREEN=n/a RED=n/a fingerprints=n/a verdict=NO-PAIR")
        print(f"PAIR-REASON: worktree missing: {worktree}")
        return EXIT_CONFIG
    if not (worktree / guard_rel).is_file():
        print(f"PAIR: {args.item} GREEN=n/a RED=n/a fingerprints=n/a verdict=NO-PAIR")
        print(f"PAIR-REASON: guard absent from the pinned tree: {guard_rel}")
        return EXIT_CONFIG
    if args.red_mode == "checkout" and not (args.red_ref and sources):
        print(f"PAIR: {args.item} GREEN=n/a RED=n/a fingerprints=n/a verdict=NO-PAIR")
        print("PAIR-REASON: --red-mode checkout needs --red-ref and --source")
        return EXIT_CONFIG
    if args.red_mode == "delete" and not deletes:
        print(f"PAIR: {args.item} GREEN=n/a RED=n/a fingerprints=n/a verdict=NO-PAIR")
        print("PAIR-REASON: --red-mode delete needs --delete")
        return EXIT_CONFIG

    evidence_dir = root / "docs" / "qa" / "custody_v74" / args.item
    if not args.probe:
        evidence_dir.mkdir(parents=True, exist_ok=True)

    artifact_paths = [guard_rel, *sources, *deletes]
    head_sha = git(worktree, "rev-parse", "HEAD")[1].strip()
    host = socket.gethostname()
    record: dict[str, object] = {
        "item": args.item,
        "guard": guard_rel,
        "head_commit": head_sha,
        "host": host,
        "evidence_class": args.evidence_class,
        "red_mode": args.red_mode,
        "red_ref": args.red_ref or None,
        "source_paths": sources,
        "deleted_paths": deletes,
        "at": datetime.now(UTC).isoformat(timespec="seconds"),
        "green": {},
        "red": {},
    }

    # ── GREEN ────────────────────────────────────────────────────────────────
    reset(worktree)
    green_rcs: list[int] = []
    for i in range(1, args.iterations + 1):
        fp = fingerprint(worktree, artifact_paths)
        rc, out = run(["bash", guard_rel], worktree, args.timeout)
        green_rcs.append(rc)
        header = (
            f"# GREEN run {i}/{args.iterations} {args.item}\n"
            f"# command: bash {guard_rel}\n"
            f"# cwd: {worktree}\n"
            f"# tree commit: {head_sha}\n"
            f"# host: {host}\n"
            f"# artifact fingerprint (sha256 of path+sha256 listing): {fp}\n"
            f"# artifacts: {', '.join(artifact_paths)}\n"
            f"# exit: {rc}\n"
        )
        if not args.probe:
            (evidence_dir / f"green-{i}.log").write_text(header + out)
        record["green"][f"run{i}"] = {"exit": rc, "fingerprint": fp}
    if any(rc != 0 for rc in green_rcs):
        print(
            f"PAIR: {args.item} GREEN={','.join(map(str, green_rcs))} RED=n/a "
            "fingerprints=n/a verdict=NO-PAIR"
        )
        print(
            "PAIR-REASON: the guard is not GREEN at the pinned tree — a RED/GREEN "
            "pair cannot exist for a guard that fails on the fixed artifact"
        )
        return EXIT_NO_PAIR
    green_fp = str(record["green"][f"run{args.iterations}"]["fingerprint"])  # type: ignore[index]

    # ── RED ──────────────────────────────────────────────────────────────────
    reset(worktree)
    applied = ""
    if args.red_mode == "checkout":
        rc, out = git(worktree, "checkout", f"{args.red_ref}^", "--", *sources)
        if rc != 0:
            print(f"PAIR: {args.item} GREEN=0 RED=n/a fingerprints=n/a verdict=NO-PAIR")
            print(f"PAIR-REASON: cannot restore the pre-fix artifact: {out.strip()}")
            return EXIT_CONFIG
        applied = f"git checkout {args.red_ref}^ -- {' '.join(sources)}"
    else:
        for rel in deletes:
            p = worktree / rel
            if p.is_dir():
                shutil.rmtree(p)
            elif p.exists():
                p.unlink()
        applied = f"removed {' '.join(deletes)} (absent in the pre-fix artifact)"

    red_rcs: list[int] = []
    for i in range(1, args.red_iterations + 1):
        fp = fingerprint(worktree, artifact_paths)
        rc, out = run(["bash", guard_rel], worktree, args.timeout)
        red_rcs.append(rc)
        header = (
            f"# RED run {i}/{args.red_iterations} {args.item}\n"
            f"# command: bash {guard_rel}\n"
            f"# cwd: {worktree}\n"
            f"# tree commit: {head_sha} + pre-fix artifact restored ({applied})\n"
            f"# host: {host}\n"
            f"# artifact fingerprint (sha256 of path+sha256 listing): {fp}\n"
            f"# artifacts: {', '.join(artifact_paths)}\n"
            f"# exit: {rc}\n"
        )
        if not args.probe:
            (evidence_dir / f"red-{i}.log").write_text(header + out)
        record["red"][f"run{i}"] = {"exit": rc, "fingerprint": fp, "applied": applied}
    reset(worktree)
    red_fp = str(record["red"][f"run{args.red_iterations}"]["fingerprint"])  # type: ignore[index]

    if any(rc == 0 for rc in red_rcs):
        print(
            f"PAIR: {args.item} GREEN=0 RED={','.join(map(str, red_rcs))} "
            "fingerprints=n/a verdict=NO-PAIR"
        )
        print(
            "PAIR-REASON: the guard still passes on the pre-fix artifact — it does "
            "not detect the defect the item names (§11.4.115(F)(3))"
        )
        return EXIT_NO_PAIR
    if red_fp == green_fp:
        print(
            f"PAIR: {args.item} GREEN=0 RED={red_rcs[0]} fingerprints=equal verdict=NO-PAIR"
        )
        print(
            "PAIR-REASON: identical fingerprints — the fix was never in the artifact "
            "(§11.4.115(F)(2))"
        )
        return EXIT_NO_PAIR

    record["verdict"] = "PAIR"
    record["green_fingerprint"] = green_fp
    record["red_fingerprint"] = red_fp
    if not args.probe:
        (evidence_dir / "pair.json").write_text(json.dumps(record, indent=2) + "\n")

    if args.record:
        custody_db = (
            Path(args.custody_db) if args.custody_db else root / "docs" / "custody.db"
        )
        rc, out = record_rows(custody_db, args.item, record)
        if rc != 0:
            print(
                f"PAIR: {args.item} GREEN=0 RED={red_rcs[0]} fingerprints=distinct "
                "verdict=NO-PAIR"
            )
            print(f"PAIR-REASON: store refused the rows: {out.strip()}")
            return EXIT_CONFIG

    print(
        f"PAIR: {args.item} GREEN=0 RED={red_rcs[0]} fingerprints=distinct verdict=PAIR"
    )
    return EXIT_PAIR


def record_rows(db: Path, item: str, record: dict) -> tuple[int, str]:
    """Register the guard and both verdicts. Idempotent per (item, guard)."""
    import sqlite3

    guard_rel = str(record["guard"])
    guard_id = f"{item}::{guard_rel}"
    cls = str(record["evidence_class"])
    red = record["red"]["run1"]  # type: ignore[index]
    green = record["green"][f"run{max(k[-1] for k in record['green'])}"]  # type: ignore[index]
    rel_ev = f"docs/qa/custody_v74/{item}"
    try:
        conn = sqlite3.connect(str(db), timeout=30)
    except sqlite3.Error as exc:  # pragma: no cover - environment failure
        return 1, str(exc)
    try:
        with conn:
            conn.execute(
                "INSERT OR IGNORE INTO guard_registry "
                "(guard_id, item_id, guard_path, feature_class, registered_by) "
                "VALUES (?,?,?,?,?)",
                (guard_id, item, guard_rel, cls, "p4_custody_pair"),
            )
            existing = conn.execute(
                "SELECT COUNT(*) FROM verdicts WHERE guard_id = ? AND item_id = ?",
                (guard_id, item),
            ).fetchone()[0]
            if existing:
                return 0, "already recorded"
            common = {
                "guard_id": guard_id,
                "item_id": item,
                "evidence_class": cls,
                "target_identity": f"worktree@{record['head_commit']} host={record['host']}",
            }
            conn.execute(
                "INSERT INTO verdicts (guard_id, item_id, polarity, exit_code, "
                "artifact_fingerprint, evidence_class, evidence_path, iterations, "
                "precondition_provenance, target_identity) VALUES (?,?,?,?,?,?,?,?,?,?)",
                (
                    common["guard_id"],
                    common["item_id"],
                    "RED",
                    int(red["exit"]),
                    red["fingerprint"],
                    common["evidence_class"],
                    f"{rel_ev}/red-1.log",
                    1,
                    "constructed",
                    common["target_identity"],
                ),
            )
            conn.execute(
                "INSERT INTO verdicts (guard_id, item_id, polarity, exit_code, "
                "artifact_fingerprint, evidence_class, evidence_path, iterations, "
                "precondition_provenance, target_identity) VALUES (?,?,?,?,?,?,?,?,?,?)",
                (
                    common["guard_id"],
                    common["item_id"],
                    "GREEN",
                    int(green["exit"]),
                    green["fingerprint"],
                    common["evidence_class"],
                    f"{rel_ev}/green-{max(k[-1] for k in record['green'])}.log",
                    int(max(k[-1] for k in record["green"])),
                    "constructed",
                    common["target_identity"],
                ),
            )
    except sqlite3.Error as exc:
        return 1, str(exc)
    finally:
        conn.close()
    return 0, "recorded"


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
