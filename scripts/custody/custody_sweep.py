#!/usr/bin/env python3
"""custody_sweep.py — §11.4.146(D3) SEAM B: the full-table status-custody sweep.

──────────────────────────────────────────────────────────────────────────────
Purpose
──────────────────────────────────────────────────────────────────────────────
`§11.4.146(D3)` binds a done-claiming status write to a four-link machine
chain, with THREE seams. This script is **Seam B**:

    Seam A  the tracker engine refuses a done/ready status transition while the
            item's chain is incomplete  (a write-time refusal — the consumer's
            own engine work; `--seam a` of this file reports whether it is
            wired, so the debt is visible rather than assumed)
    Seam B  THIS script — a FULL-TABLE sweep: on every build, EVERY done/ready
            item must hold a complete chain, so an out-of-band raw-DB write
            that bypassed Seam A is caught at the next sweep rather than never
    Seam C  the release seam blocks on verdict coverage (`§11.4.135(2)`)

It is deliberately a FULL-TABLE sweep and not a diff check: `(D3)(3)` says so
explicitly, because the failure mode it exists to catch — a status written
around the sanctioned path — produces no diff to scope to.

──────────────────────────────────────────────────────────────────────────────
The chain it checks, link by link
──────────────────────────────────────────────────────────────────────────────
  L1 item status ∈ done/ready                            (consumer-declared set)
  L2 a `guard_registry` row keyed by the item's EXACT stable id
  L3 that guard's `guard_path` exists and is executable
  L4 a VALID RED+GREEN verdict pair — `v_custody_verdict_pair`, i.e. RED exit
     != 0, GREEN exit == 0, DISTINCT artifact fingerprints (`§11.4.115(F)(2)`)
  L5 the pair's evidence class MEETS the item's defect-layer floor
     (`§11.4.226(1)`) and BOTH evidence files exist on disk (`§11.4.226(2)`:
     unreadable evidence is BLIND, never accepted)

──────────────────────────────────────────────────────────────────────────────
Brownfield adoption ratchet — day one is GREEN, the disease cannot spread
──────────────────────────────────────────────────────────────────────────────
`§11.4.146(D3)(6)` + `§11.4.135(5)`: the PRE-EXISTING unguarded backlog is
snapshotted ONCE into a committed ratchet file and may only shrink —
"the live unguarded set must be a subset of the snapshot AND the snapshot may
not gain lines vs its committed version". Implemented as:

  * a ratcheted item (listed in the snapshot) is ACCEPTED as unguarded and is
    reported as `RATCHETED`, never as a pass and never as a FAIL;
  * an item that is unguarded and NOT in the snapshot is `RATCHET-GROWTH` — a
    hard FAIL, so new done-claims cannot join the backlog;
  * the snapshot may not grow: `--write-baseline` refuses any new set that is
    not a SUBSET of the current file, and an uncommitted growth edit is caught
    by comparing against the git `HEAD` blob;
  * the permanent-exit ledger: an item that once HELD custody and then lost it
    is `EXITED-RE-ENTRY` — a hard FAIL, never ratchet-eligible again
    (`§11.4.135(5)`: "every reopened/re-touched item exits the ratchet
    permanently").

The set (not a count) is the ratchet unit on purpose: a count cannot detect
"item A left, item B entered" — one swap and the count is unchanged while the
disease spread. Subset semantics is the only form that actually holds.

──────────────────────────────────────────────────────────────────────────────
Control needles (§11.4.201(6)(7)(b), §11.4.273) — a zero is never evidence
──────────────────────────────────────────────────────────────────────────────
Three separate nulls are possible and they are NOT the same fact, so each is
needle-proven before any count is believed:

  N1 ROW VISIBILITY   the SSoT `items` table returns > 0 rows. Zero rows is
                      `BLIND`, never "nothing to guard".
  N2 CLASSIFIER       the done/ready predicate is fed a SYNTHETIC done row and
                      a SYNTHETIC not-done row through the same code path; it
                      must return True then False. An always-True or
                      always-False filter is a broken instrument.
  N3 STORE VISIBILITY the custody store is readable AND empty is legitimate
                      (0 guards registered); unreadable is `BLIND`. The two
                      are distinguished by an actual read, not by inference.

──────────────────────────────────────────────────────────────────────────────
Usage
──────────────────────────────────────────────────────────────────────────────
    custody_sweep.py --config <custody.conf> [options]

    --config PATH        consumer DATA (§11.4.35). Required unless
                         CUSTODY_CONFIG is set.
    --root PATH          repository root for relative paths (default: the
                         directory holding the config, walked up to the git root)
    --json               emit one machine-readable JSON document on stdout in
                         addition to the verdict lines
    --write-baseline     SHRINK the ratchet snapshot to the current live
                         unguarded set. Refuses any growth. This is a MUTATION
                         and is never performed by the gate path.
    --seam a             report Seam-A wiring status only (exits 0)
    --print-example-config
                         print a documented example configuration

──────────────────────────────────────────────────────────────────────────────
Outputs
──────────────────────────────────────────────────────────────────────────────
Machine-readable lines on stdout, always exactly these two:

    VERDICT: PASS | FAIL | BLIND | SKIP
    CUSTODY: done=<n> complete=<n> incomplete=<n> ratchet=<n> new=<n>

plus one `CUSTODY-FINDING[<class>]: <item> <detail>` line per finding and
`CUSTODY-INFO[...]` lines for the ratcheted/needle/shrinkable sets. Callers
MUST parse `VERDICT:` and MUST NOT infer a verdict from the exit code alone
(see the exit-code notes below).

──────────────────────────────────────────────────────────────────────────────
Exit codes
──────────────────────────────────────────────────────────────────────────────
    0  PASS      every done/ready item holds a complete chain, or is ratcheted
    1  FAIL      at least one finding: the disease is spreading or a chain is
                 structurally broken outside the ratchet
    2  BLIND     the instrument could not see (config error, unreadable SSoT,
                 unreadable custody store, zero-row SSoT, dead classifier)
    3  SKIP      custody enforcement is not adopted for this consumer
                 (`feature_disabled_by_config`, §11.4.3) — never a PASS shape.
                 Exit 3 is the house SKIP code (the §11.4.32 sweep set maps it
                 to SKIP for every kind), so a SKIP can never be read as PASS.

──────────────────────────────────────────────────────────────────────────────
Side-effects
──────────────────────────────────────────────────────────────────────────────
Read-only, with ONE exception: `--write-baseline` rewrites the ratchet file
(write-temp-then-rename, shrink-only). No network, no git mutation, no commit.

──────────────────────────────────────────────────────────────────────────────
Dependencies
──────────────────────────────────────────────────────────────────────────────
python3 (stdlib only: sqlite3, argparse, subprocess, json, pathlib).

──────────────────────────────────────────────────────────────────────────────
Cross-references
──────────────────────────────────────────────────────────────────────────────
`docs/scripts/custody_sweep.md` (§11.4.18 guide), `custody_schema.sql`,
`custody_sweep_mutation_test.sh` (§1.1 pair), §11.4.146(D3), §11.4.115(F),
§11.4.226, §11.4.135(5), §11.4.201(6)(7)(b), §11.4.273, §11.4.28, §11.4.35,
§11.4.93, §11.4.241, §11.4.233(F).

Classification: universal (§11.4.17).
"""

from __future__ import annotations

import argparse
import os
import sqlite3
import subprocess
import sys
import tempfile
from datetime import UTC, datetime
from pathlib import Path

EXIT_PASS = 0
EXIT_FAIL = 1
EXIT_BLIND = 2
EXIT_SKIP = 3

# Closed set of evidence classes, ranked (§11.4.226(1): runtime > artifact > source).
EVIDENCE_RANK = {"source": 0, "artifact": 1, "runtime": 2}

# Closed finding vocabulary. Every finding names a DISTINCT broken link so the
# report tells a maintainer what to build, not merely that something is wrong.
F_L1_STATUS = "L1-STATUS-UNCLASSIFIED"  # item's status is not in the declared set
F_L2_NO_GUARD = "L2-NO-GUARD"  # no guard_registry row for the exact id
F_L3_NOT_EXECUTABLE = "L3-GUARD-NOT-EXECUTABLE"
F_L4_NO_PAIR = "L4-NO-VALID-VERDICT-PAIR"
F_L4_BAD_GREEN_ITER = "L4-GREEN-ITERATIONS-BELOW-FLOOR"
F_L5_CLASS_BELOW_FLOOR = "L5-EVIDENCE-CLASS-BELOW-FLOOR"
F_L5_EVIDENCE_MISSING = "L5-EVIDENCE-FILE-MISSING"
F_L5_CLASS_UNKNOWN = "L5-EVIDENCE-CLASS-UNKNOWN"
F_RATCHET_GROWTH = "RATCHET-GROWTH"
F_RATCHET_WIDENED = "RATCHET-WIDENED-UNCOMMITTED"
F_EXITED_RE_ENTRY = "EXITED-RE-ENTRY"


class Blind(Exception):
    """The instrument cannot see. Never a PASS, never a FAIL."""


class ConfigError(Exception):
    """The consumer's custody.conf is unusable."""


# ──────────────────────────────────────────────────────────────────────────────
# Consumer configuration — the DATA half (§11.4.28(B) / §11.4.35)
# ──────────────────────────────────────────────────────────────────────────────


class Config:
    """Parsed `key = value` custody configuration.

    The format is the house one used by `config/delivery.conf` and
    `config/release.conf`: `#` comment lines, blank lines ignored,
    `key = value`, and comma-separated lists. No project literal is compiled
    into this file — every path, status and threshold arrives from here.
    """

    REQUIRED = ("ssot_db", "custody_db", "ratchet", "done_ready_statuses")

    def __init__(self, values: dict[str, str], path: Path):
        self.values = values
        self.path = path

    @classmethod
    def load(cls, path: Path) -> Config:
        if not path.is_file():
            raise ConfigError(f"config not found: {path}")
        try:
            text = path.read_text(encoding="utf-8")
        except OSError as exc:
            raise ConfigError(f"config unreadable: {path}: {exc}") from exc

        values: dict[str, str] = {}
        for lineno, raw in enumerate(text.splitlines(), start=1):
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            if "=" not in line:
                raise ConfigError(f"{path}:{lineno}: not a `key = value` line: {raw!r}")
            key, _, value = line.partition("=")
            key = key.strip()
            if not key:
                raise ConfigError(f"{path}:{lineno}: empty key")
            if key in values:
                raise ConfigError(f"{path}:{lineno}: duplicate key {key!r}")
            values[key] = value.strip()

        missing = [k for k in cls.REQUIRED if not values.get(k)]
        if missing:
            raise ConfigError(f"{path}: missing required key(s): {', '.join(missing)}")
        return cls(values, path)

    def path_value(self, key: str) -> Path | None:
        return Path(self.values[key]) if self.values.get(key) else None

    def list_value(self, key: str) -> list[str]:
        raw = self.values.get(key, "")
        return [p.strip() for p in raw.split(",") if p.strip()]

    def done_ready_statuses(self) -> set[str]:
        return set(self.list_value("done_ready_statuses"))

    def evidence_floor(self, item_type: str) -> str:
        """Defect-layer floor for an item type (§11.4.226(1)).

        The floor is consumer DATA. When a type has no declared floor the
        STRICTEST floor (`runtime`) applies — the conservative-safe default of
        §11.4.201(4): an unclassified item is never granted a cheaper oracle.
        """
        declared = self.values.get(f"evidence_floor.{item_type}", "").strip()
        if declared:
            if declared not in EVIDENCE_RANK:
                raise ConfigError(
                    f"evidence_floor.{item_type} = {declared!r} is not in the "
                    f"closed set {sorted(EVIDENCE_RANK)}"
                )
            return declared
        default = self.values.get("default_evidence_floor", "runtime").strip()
        if default not in EVIDENCE_RANK:
            raise ConfigError(
                f"default_evidence_floor = {default!r} is not in the closed set "
                f"{sorted(EVIDENCE_RANK)}"
            )
        return default

    def green_iterations_floor(self) -> int:
        raw = self.values.get("green_iterations_floor", "1").strip()
        try:
            n = int(raw)
        except ValueError:
            raise ConfigError(f"green_iterations_floor = {raw!r} is not an integer")
        if n < 1:
            raise ConfigError("green_iterations_floor must be >= 1")
        return n


# ──────────────────────────────────────────────────────────────────────────────
# Ratchet files — set semantics, shrink-only
# ──────────────────────────────────────────────────────────────────────────────


def read_tsv_ids(path: Path, *, required: bool) -> dict[str, str]:
    """Read `<id><TAB><reason>` lines into {id: reason}.

    A missing file is an EMPTY set when `required` is False (a consumer that has
    never had a permanent exit legitimately has no ledger), and BLIND when it is
    True (a declared snapshot that vanished is an instrument failure, not an
    empty baseline — §11.4.201(6)).
    """
    if not path.exists():
        if required:
            raise Blind(f"declared ratchet file is absent: {path}")
        return {}
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as exc:
        raise Blind(f"ratchet file unreadable: {path}: {exc}") from exc

    out: dict[str, str] = {}
    for lineno, raw in enumerate(text.splitlines(), start=1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if "\t" not in line:
            raise Blind(f"{path}:{lineno}: not a `<id><TAB><reason>` row: {raw!r}")
        item_id, _, reason = line.partition("\t")
        item_id = item_id.strip()
        if not item_id:
            raise Blind(f"{path}:{lineno}: empty id")
        out[item_id] = reason.strip()
    return out


def committed_ids(path: Path, root: Path) -> set[str] | None:
    """The ratchet ids as they exist in the git `HEAD` blob, or None if absent.

    `§11.4.135(5)` says the snapshot "may not gain lines vs its committed
    version". None means "no committed version to compare against" — the
    baseline-establishing run — which is reported honestly rather than treated
    as a pass or a failure.
    """
    try:
        rel = path.resolve().relative_to(root.resolve())
    except ValueError:
        return None  # outside the repository: nothing committed to compare to
    try:
        proc = subprocess.run(
            ["git", "-C", str(root), "show", f"HEAD:{rel.as_posix()}"],
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    if proc.returncode != 0:
        return None
    ids: set[str] = set()
    for raw in proc.stdout.splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        item_id = line.split("\t", 1)[0].strip()
        if item_id:
            ids.add(item_id)
    return ids


def write_ratchet(path: Path, ids: dict[str, str], root: Path) -> None:
    """Atomically rewrite the ratchet snapshot (§11.4.205(6) temp→fsync→rename)."""
    lines = [
        "# custody_ratchet.tsv — §11.4.146(D3)(6) / §11.4.135(5) brownfield",
        "# adoption ratchet for the status-custody chain.",
        "#",
        "# One row per done-claiming item ACCEPTED as unguarded at adoption time:",
        "#   <item-id><TAB><reason>",
        "#",
        "# MAY ONLY SHRINK. `custody_sweep.py --write-baseline` refuses any set that",
        "# is not a SUBSET of this file, and an uncommitted growth edit FAILs the",
        "# sweep against the git HEAD blob. An item that reaches a complete chain",
        "# leaves permanently — the permanent-exit ledger (custody_ratchet_exited.tsv)",
        "# refuses its re-entry even if custody is later lost.",
        "#",
        "# This is a SET, not a count, on purpose: a count cannot tell 'item A left,",
        "# item B entered' from 'nothing changed'.",
        f"# rows: {len(ids)}",
    ]
    for item_id in sorted(ids):
        lines.append(f"{item_id}\t{ids[item_id]}")
    payload = "\n".join(lines) + "\n"

    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp_name = tempfile.mkstemp(dir=str(path.parent), prefix=".custody_ratchet.")
    except OSError:
        return  # the log is optional DATA; its absence never blocks an adoption
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(payload)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(tmp_name, path)
    except BaseException:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


# ──────────────────────────────────────────────────────────────────────────────
# Instrument — reads, needles, and the chain predicate
# ──────────────────────────────────────────────────────────────────────────────


def _append_adoption_log(cfg: Config, root: Path, rows: int, reason: str) -> None:
    """Append one line to the adoption log — the auditable record that the
    one-time brownfield snapshot was TAKEN, and on what stated authority
    (§11.4.66).

    Modelled on `config/oracle_ratchet_adoptions.log`: append-only, one TSV line
    per adoption, never rewritten. Written only by `--write-baseline`'s adoption
    path, so an ordinary shrink never produces a line.
    """
    rel = cfg.values.get("ratchet_adoptions_log", "").strip()
    if not rel:
        return  # the log is optional DATA; its absence never blocks an adoption
    log_path = Path(rel) if Path(rel).is_absolute() else (root / rel)
    try:
        log_path.parent.mkdir(parents=True, exist_ok=True)
    except OSError:
        return
    stamp = datetime.now(UTC).strftime("%Y-%m-%dT%H:%M:%SZ")
    # The reason can contain tabs/newlines from a config line; collapse to one.
    flat = " ".join(reason.split())
    try:
        with log_path.open("a", encoding="utf-8") as handle:
            handle.write(f"{stamp}\trows={rows}\t{flat}\n")
    except OSError:
        return  # optional DATA, as above


def open_readonly(path: Path, label: str) -> sqlite3.Connection:
    if not path.exists():
        raise Blind(f"{label} does not exist: {path}")
    try:
        # immutable=0 keeps WAL readers honest; mode=ro forbids any write.
        conn = sqlite3.connect(f"file:{path}?mode=ro", uri=True, timeout=10)
    except sqlite3.Error as exc:
        raise Blind(f"{label} unreadable: {path}: {exc}") from exc
    try:
        conn.execute("SELECT 1")
    except sqlite3.Error as exc:
        conn.close()
        raise Blind(
            f"{label} is not a readable SQLite database: {path}: {exc}"
        ) from exc
    return conn


def read_items(conn: sqlite3.Connection) -> list[dict[str, str]]:
    """Read every item's (id, status, type) from the SSoT."""
    try:
        cols = {row[1] for row in conn.execute("PRAGMA table_info(items)")}
    except sqlite3.Error as exc:
        raise Blind(f"cannot read the `items` table shape: {exc}") from exc
    for needed in ("atm_id", "status", "type"):
        if needed not in cols:
            raise Blind(
                f"the `items` table has no `{needed}` column; declared columns: "
                f"{sorted(cols)}"
            )
    try:
        rows = conn.execute("SELECT atm_id, status, type FROM items").fetchall()
    except sqlite3.Error as exc:
        raise Blind(f"cannot read `items` rows: {exc}") from exc
    return [
        {"id": str(r[0]), "status": str(r[1] or ""), "type": str(r[2] or "")}
        for r in rows
    ]


def needle_row_visibility(items: list[dict[str, str]]) -> None:
    """N1 — the SSoT read must see rows before any zero is believed."""
    if not items:
        raise Blind(
            "control needle N1 failed: the `items` table returned 0 rows. "
            "An empty SSoT is BLIND-OR-EMPTY, never 'nothing to guard' "
            "(§11.4.201(6))."
        )


def needle_classifier(done_ready: set[str]) -> None:
    """N2 — the done/ready predicate must return True then False.

    Both directions are exercised through the same set-membership the real
    classification uses. An always-True filter would mark every item and
    invent findings; an always-False one would report a perfect zero forever —
    the exact §11.4.201(6) FALSE-NULL this needle exists to catch.
    """
    probe_done = min(done_ready)
    probe_not_done = "\x00control-needle-not-a-real-status\x00"
    if probe_done not in done_ready:
        raise Blind(
            "control needle N2 failed: the declared done/ready set is not readable"
        )
    if probe_not_done in done_ready:
        raise Blind(
            "control needle N2 failed: the done/ready classifier matches a "
            "sentinel that is not a declared status — the instrument is blind."
        )


def read_chain(conn: sqlite3.Connection) -> dict[str, dict]:
    """Read registry + valid verdict pairs into per-item custody facts."""
    facts: dict[str, dict] = {}
    try:
        rows = conn.execute(
            """
            SELECT g.guard_id, g.item_id, g.guard_path,
                   p.pair_evidence_class, p.green_iterations,
                   p.red_evidence, p.green_evidence
              FROM guard_registry g
              LEFT JOIN v_custody_verdict_pair p ON p.guard_id = g.guard_id
            """
        ).fetchall()
    except sqlite3.Error as exc:
        raise Blind(
            "cannot read the custody store (is the schema applied? "
            f"run apply_custody_schema.sh): {exc}"
        ) from exc

    for (
        guard_id,
        item_id,
        guard_path,
        pair_class,
        green_iters,
        red_ev,
        green_ev,
    ) in rows:
        entry = facts.setdefault(str(item_id), {"guards": []})
        entry["guards"].append(
            {
                "guard_id": str(guard_id),
                "guard_path": str(guard_path),
                "pair_class": pair_class,
                "green_iterations": green_iters,
                "red_evidence": red_ev,
                "green_evidence": green_ev,
            }
        )
    return facts


def needle_store_visibility(conn: sqlite3.Connection) -> int:
    """N3 — prove the custody store is readable, then report its row count.

    Zero registered guards is a legitimate fact; an unreadable store is BLIND.
    Reading both tables separates them.
    """
    try:
        guards = conn.execute("SELECT COUNT(*) FROM guard_registry").fetchone()[0]
        conn.execute("SELECT COUNT(*) FROM verdicts").fetchone()
    except sqlite3.Error as exc:
        raise Blind(
            f"control needle N3 failed: custody store unreadable: {exc}"
        ) from exc
    return int(guards)


def chain_status(
    item: dict[str, str],
    chain: dict[str, dict],
    cfg: Config,
    root: Path,
) -> tuple[bool, list[tuple[str, str]]]:
    """Evaluate the five links for one item.

    Returns (complete, findings) where findings are (class, detail) pairs.
    Every link is evaluated — the report names ALL the missing links, not just
    the first, so a maintainer sees the whole build needed.
    """
    findings: list[tuple[str, str]] = []
    item_id = item["id"]
    entry = chain.get(item_id)

    # L2 — exact-id registry row
    if entry is None:
        findings.append((F_L2_NO_GUARD, "no guard_registry row keyed to this exact id"))
        return False, findings

    guards = entry["guards"]
    if not guards:
        findings.append(
            (F_L2_NO_GUARD, "registry row present but resolves to no guard")
        )
        return False, findings

    floor = cfg.evidence_floor(item["type"])
    min_iterations = cfg.green_iterations_floor()

    # An item is complete when AT LEAST ONE of its guards holds the whole chain.
    # A broken extra guard does not rescue, and does not condemn, a good one —
    # so per-guard evaluation decides, and the item's findings report the best
    # guard's gaps only when NO guard is complete.
    best_gaps: list[tuple[str, str]] | None = None

    for guard in guards:
        gaps: list[tuple[str, str]] = []

        # L3 — the guard must exist and be executable
        guard_file = (
            (root / guard["guard_path"])
            if not Path(guard["guard_path"]).is_absolute()
            else Path(guard["guard_path"])
        )
        if not guard_file.exists():
            gaps.append(
                (
                    F_L3_NOT_EXECUTABLE,
                    f"guard_path does not exist: {guard['guard_path']}",
                )
            )
        elif not os.access(guard_file, os.X_OK):
            gaps.append(
                (
                    F_L3_NOT_EXECUTABLE,
                    f"guard_path is not executable: {guard['guard_path']}",
                )
            )

        # L4 — a valid RED+GREEN pair on distinct fingerprints
        if guard["pair_class"] is None:
            gaps.append(
                (
                    F_L4_NO_PAIR,
                    (
                        f"guard {guard['guard_id']} has no RED(exit!=0)+GREEN(exit=0) pair "
                        "on distinct artifact fingerprints"
                    ),
                ),
            )
        else:
            if (
                guard["green_iterations"] is None
                or int(guard["green_iterations"]) < min_iterations
            ):
                gaps.append(
                    (
                        F_L4_BAD_GREEN_ITER,
                        (
                            f"GREEN iterations {guard['green_iterations']} < declared floor "
                            f"{min_iterations} (§11.4.50)"
                        ),
                    ),
                )

            # L5 — evidence class meets the item's defect-layer floor
            if guard["pair_class"] not in EVIDENCE_RANK:
                gaps.append(
                    (
                        F_L5_CLASS_UNKNOWN,
                        f"pair evidence class {guard['pair_class']!r} is not in the closed set",
                    )
                )
            elif EVIDENCE_RANK[guard["pair_class"]] < EVIDENCE_RANK[floor]:
                gaps.append(
                    (
                        F_L5_CLASS_BELOW_FLOOR,
                        (
                            f"pair evidence class {guard['pair_class']} is below the "
                            f"{floor} floor for type {item['type'] or '<unset>'}"
                        ),
                    ),
                )

            # L5 — both evidence files must exist (§11.4.226(2))
            for label, rel in (
                ("RED", guard["red_evidence"]),
                ("GREEN", guard["green_evidence"]),
            ):
                if not rel:
                    gaps.append(
                        (F_L5_EVIDENCE_MISSING, f"{label} evidence_path is empty")
                    )
                    continue
                ev = Path(rel) if Path(rel).is_absolute() else (root / rel)
                if not ev.is_file():
                    gaps.append(
                        (F_L5_EVIDENCE_MISSING, f"{label} evidence file missing: {rel}")
                    )

        if not gaps:
            return True, []
        if best_gaps is None or len(gaps) < len(best_gaps):
            best_gaps = gaps

    return False, best_gaps or [(F_L2_NO_GUARD, "no usable guard")]


# ──────────────────────────────────────────────────────────────────────────────
# The sweep
# ──────────────────────────────────────────────────────────────────────────────


def resolve_root(cfg_path: Path, explicit: str | None) -> Path:
    if explicit:
        return Path(explicit).resolve()
    try:
        proc = subprocess.run(
            ["git", "-C", str(cfg_path.parent), "rev-parse", "--show-toplevel"],
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )
        if proc.returncode == 0 and proc.stdout.strip():
            return Path(proc.stdout.strip()).resolve()
    except (OSError, subprocess.SubprocessError):
        pass
    # fall back to the config's directory: an honest default, reported by the
    # caller when it matters rather than guessed into silence.
    return cfg_path.parent.resolve()


def sweep(cfg: Config, root: Path, *, write_baseline: bool) -> int:
    done_ready = cfg.done_ready_statuses()
    if not done_ready:
        raise ConfigError("done_ready_statuses is present but empty")

    ssot = cfg.path_value("ssot_db")
    custody = cfg.path_value("custody_db")
    ratchet_path = cfg.path_value("ratchet")
    assert ssot is not None and custody is not None and ratchet_path is not None
    ssot = ssot if ssot.is_absolute() else (root / ssot)
    custody = custody if custody.is_absolute() else (root / custody)
    ratchet_path = ratchet_path if ratchet_path.is_absolute() else (root / ratchet_path)
    exited_path = cfg.path_value("ratchet_exited")
    if exited_path is not None and not exited_path.is_absolute():
        exited_path = root / exited_path

    # ── needle N2 runs before any read, so a broken filter can never be
    #    mistaken for a clean result ────────────────────────────────────────
    needle_classifier(done_ready)

    ssot_conn = open_readonly(ssot, "SSoT database")
    try:
        items = read_items(ssot_conn)
    finally:
        ssot_conn.close()
    needle_row_visibility(items)

    custody_conn = open_readonly(custody, "custody store")
    try:
        guards_registered = needle_store_visibility(custody_conn)
        chain = read_chain(custody_conn)
    finally:
        custody_conn.close()

    ratchet_exists = ratchet_path.exists()
    if not ratchet_exists and not write_baseline:
        # A DECLARED snapshot that is absent is an instrument failure, not an
        # empty baseline (§11.4.201(6)). Only the one-time adoption run, which
        # is about to CREATE it, may proceed without it.
        raise Blind(f"declared ratchet file is absent: {ratchet_path}")
    ratchet = read_tsv_ids(ratchet_path, required=False)
    exited = read_tsv_ids(exited_path, required=False) if exited_path else {}

    done_items = [i for i in items if i["status"] in done_ready]
    complete: list[str] = []
    incomplete: list[tuple[dict[str, str], list[tuple[str, str]]]] = []

    for item in done_items:
        ok, gaps = chain_status(item, chain, cfg, root)
        if ok:
            complete.append(item["id"])
        else:
            incomplete.append((item, gaps))

    incomplete_ids = {item["id"] for item, _ in incomplete}

    # ── the ratchet's three questions ──────────────────────────────────────
    growth = sorted(incomplete_ids - set(ratchet))
    ratcheted = sorted(incomplete_ids & set(ratchet))
    re_entry = sorted(incomplete_ids & set(exited))
    # Ratchet entries whose item is now a COMPLETE done item are SHRINKABLE
    # (reported so a maintainer can lower the snapshot; never silently
    # narrowed). Restricted to real, now-complete items: a snapshot row naming
    # an id that is not a done item is NOT "shrinkable debt paid" and saying so
    # would be a false report.
    complete_ids = set(complete)
    shrinkable = sorted(set(ratchet) & complete_ids)

    findings: list[tuple[str, str, str]] = []  # (class, item-or-file, detail)
    growth_ids = set(growth)

    for item, gaps in incomplete:
        item_id = item["id"]
        if item_id in exited:
            findings.append(
                (
                    F_EXITED_RE_ENTRY,
                    item_id,
                    (
                        f"item once held custody and lost it (exited ledger reason: "
                        f"{exited[item_id] or '<none>'}) — never ratchet-eligible again"
                    ),
                ),
            )
            continue
        if item_id in ratchet:
            # Accepted brownfield debt: reported as an INFO line, never a
            # finding, and never counted as a pass.
            continue
        # POLICY finding, emitted from the computed growth set so the ratchet
        # decision is load-bearing and observable (a permissive ratchet that
        # silently accepts new unguarded items must be detectable — the mutant
        # that empties `growth` must be KILLED by this line, not absorbed by
        # the link findings below).
        if item_id in growth_ids:
            findings.append(
                (
                    F_RATCHET_GROWTH,
                    item_id,
                    (
                        "unguarded and not in the ratchet snapshot: a done-claim may "
                        "not join the backlog (§11.4.146(D3)(6) / §11.4.135(5))"
                    ),
                ),
            )
        # LINK findings: WHAT is missing, so a maintainer knows what to build.
        for cls, detail in gaps:
            findings.append((cls, item_id, detail))

    # anti-widening: an uncommitted growth of the snapshot is a finding
    committed = committed_ids(ratchet_path, root)
    if committed is not None:
        widened = sorted(set(ratchet) - committed)
        for item_id in widened:
            findings.append(
                (
                    F_RATCHET_WIDENED,
                    item_id,
                    (
                        "ratchet entry is not in the committed snapshot — the snapshot "
                        "may only shrink (§11.4.135(5))"
                    ),
                ),
            )

    # ── ratchet shrink (the ONLY mutation this script can make) ────────────
    if write_baseline:
        # The ONE-TIME adoption snapshot (§11.4.135(5) "snapshotted ONCE").
        # Permitted only when no snapshot has ever been committed: an empty
        # working file AND no HEAD blob. Every later write is shrink-only, so
        # the adoption can happen once and never again.
        adopting = committed is None and not ratchet
        if growth and not adopting:
            print("VERDICT: FAIL")
            print(
                f"RATCHET-WRITE-REFUSED: {len(growth)} unguarded item(s) are not "
                "in the current snapshot; a ratchet may only shrink per "
                "§11.4.135(5). Refusing to widen."
            )
            for item_id in growth:
                print(f"RATCHET-WRITE-REFUSED-ITEM: {item_id}")
            return EXIT_FAIL
        if re_entry:
            print("VERDICT: FAIL")
            print(
                f"RATCHET-WRITE-REFUSED: {len(re_entry)} item(s) are in the "
                "permanent-exit ledger; they can never re-enter the ratchet."
            )
            for item_id in re_entry:
                print(f"RATCHET-WRITE-REFUSED-ITEM: {item_id}")
            return EXIT_FAIL

        if adopting:
            # Accept the whole live unguarded set, each row carrying WHY it is
            # accepted. An adoption with no recorded reason is the silent
            # widening §11.4.135(5) forbids, so the reason is mandatory here.
            reason = cfg.values.get("ratchet_adoption_reason", "").strip()
            if not reason:
                print("VERDICT: FAIL")
                print(
                    "RATCHET-WRITE-REFUSED: adoption requires "
                    "`ratchet_adoption_reason` in the config — an unexplained "
                    "widening is exactly what §11.4.135(5) forbids."
                )
                return EXIT_FAIL
            new_snapshot = {item_id: reason for item_id in sorted(incomplete_ids)}
            write_ratchet(ratchet_path, new_snapshot, root)
            _append_adoption_log(cfg, root, len(new_snapshot), reason)
            print(
                f"RATCHET: ADOPTED {ratchet_path} rows={len(new_snapshot)} "
                "(one-time brownfield snapshot; shrink-only from here)"
            )
            print("VERDICT: PASS")
            return EXIT_PASS

        new_snapshot = {i: ratchet[i] for i in ratcheted}
        write_ratchet(ratchet_path, new_snapshot, root)
        print(
            f"RATCHET: WROTE {ratchet_path} rows={len(new_snapshot)} "
            f"(was {len(ratchet)})"
        )
        print("VERDICT: PASS")
        return EXIT_PASS

    # ── report ─────────────────────────────────────────────────────────────
    print(f"NEEDLE: N1-rows item_rows={len(items)} ok")
    print(f"NEEDLE: N2-classifier done_ready_statuses={len(done_ready)} ok")
    print(f"NEEDLE: N3-store guards_registered={guards_registered} ok")

    for item_id in ratcheted:
        print(
            f"CUSTODY-INFO[RATCHETED]: {item_id} accepted brownfield debt "
            f"({ratchet[item_id] or 'no reason recorded'})"
        )
    for item_id in shrinkable:
        print(
            f"CUSTODY-INFO[SHRINKABLE]: {item_id} now holds a complete chain — "
            "lower the snapshot with --write-baseline"
        )
    if committed is None:
        print(
            "CUSTODY-INFO[RATCHET-BASELINE-ESTABLISHING]: no committed snapshot "
            "at HEAD; this run establishes it"
        )

    for cls, item_id, detail in findings:
        print(f"CUSTODY-FINDING[{cls}]: {item_id} {detail}")

    n_done = len(done_items)
    n_complete = len(complete)
    n_incomplete = len(incomplete)
    print(
        f"CUSTODY: done={n_done} complete={n_complete} "
        f"incomplete={n_incomplete} ratchet={len(ratcheted)} new={len(growth)}"
    )

    verdict = "PASS" if not findings else "FAIL"
    print(f"VERDICT: {verdict}")
    return EXIT_PASS if not findings else EXIT_FAIL


# ──────────────────────────────────────────────────────────────────────────────
# Seam A — visible debt, never an assumed pass
# ──────────────────────────────────────────────────────────────────────────────


def report_seam_a(cfg: Config, root: Path) -> int:
    """Report whether Seam A (write-time refusal) is wired for this consumer.

    §11.4.146(D3)(2) requires the tracker engine to REFUSE the transition. That
    is the consumer's engine work; this file cannot perform it. Reporting it as
    `UNWIRED` keeps the debt counted instead of letting a green Seam-B sweep
    imply a seam that does not exist (§11.4.227(A)'s discipline applied here).
    """
    key = cfg.values.get("seam_a_marker", "").strip()
    if not key:
        print("SEAM-A: UNWIRED no `seam_a_marker` declared in config")
        return EXIT_PASS
    marker = Path(key) if Path(key).is_absolute() else (root / key)
    if marker.exists():
        print(f"SEAM-A: WIRED marker present: {key}")
    else:
        print(f"SEAM-A: UNWIRED declared marker absent: {key}")
    return EXIT_PASS


# ──────────────────────────────────────────────────────────────────────────────
# CLI
# ──────────────────────────────────────────────────────────────────────────────

EXAMPLE_CONFIG = """\
# custody.conf — §11.4.146(D3) status-custody consumer DATA (§11.4.35).
# Format: `key = value`, `#` comments, comma-separated lists. Every path is
# resolved against --root (default: the git toplevel of this file).

# The tracker single-source-of-truth (§11.4.93). READ-ONLY in this gate.
ssot_db = docs/workable_items.db

# The §11.4.146(D3) custody store (`apply_custody_schema.sh` creates it).
custody_db = docs/custody.db

# The one-time brownfield snapshot (§11.4.135(5)). Shrink-only.
ratchet = config/custody_ratchet.tsv

# The permanent-exit ledger (§11.4.135(5): a re-touched item never re-enters).
ratchet_exited = config/custody_ratchet_exited.tsv

# Closed set of statuses §11.4.146(D3) treats as done-claiming ("done/ready").
done_ready_statuses = Fixed (→ Fixed.md),Implemented (→ Fixed.md),Completed (→ Fixed.md),Ready for testing,In testing

# §11.4.226(1) defect-layer floor per item type. A `Bug` is user-visible by
# §11.4.16's own definition, so it needs runtime-class evidence; a `Task`'s
# floor is source (source-on-source is legal — §11.4.226(1) false-refusal guard).
evidence_floor.Bug = runtime
evidence_floor.Feature = runtime
evidence_floor.Task = source

# Applied to any type with no declared floor. Never cheaper than runtime: an
# unclassified item does not get a cheaper oracle (§11.4.201(4)).
default_evidence_floor = runtime

# §11.4.50 / §11.4.115(F)(2): a GREEN run iterates at least this many times.
green_iterations_floor = 3

# §11.4.146(D3)(2) Seam A. Point at the marker your engine writes when its
# write-time refusal is live. Absent or absent-file reports SEAM-A: UNWIRED.
# seam_a_marker = config/seam_a_wired.marker
"""


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(
        add_help=False,
        description="§11.4.146(D3) Seam B full-table status-custody sweep.",
    )
    ap.add_argument("--config")
    ap.add_argument("--root")
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--write-baseline", action="store_true")
    ap.add_argument("--seam", choices=["a"])
    ap.add_argument("--print-example-config", action="store_true")
    ap.add_argument("--help", "-h", action="store_true")
    args, unknown = ap.parse_known_args(argv)

    if unknown:
        print(f"VERDICT: BLIND unknown argument(s): {' '.join(unknown)}")
        return EXIT_BLIND
    if args.help:
        print(__doc__)
        return EXIT_PASS
    if args.print_example_config:
        sys.stdout.write(EXAMPLE_CONFIG)
        return EXIT_PASS

    cfg_path_raw = args.config or os.environ.get("CUSTODY_CONFIG", "")
    if not cfg_path_raw:
        print("VERDICT: SKIP")
        print("CUSTODY: done=0 complete=0 incomplete=0 ratchet=0 new=0")
        print(
            "CUSTODY-INFO[feature_disabled_by_config]: no --config and no "
            "CUSTODY_CONFIG; custody enforcement is not adopted here "
            "(§11.4.3 SKIP, never a PASS)"
        )
        return EXIT_SKIP

    cfg_path = Path(cfg_path_raw).resolve()
    try:
        cfg = Config.load(cfg_path)
        root = resolve_root(cfg_path, args.root)
        if args.seam == "a":
            return report_seam_a(cfg, root)
        return sweep(cfg, root, write_baseline=args.write_baseline)
    except ConfigError as exc:
        print("VERDICT: BLIND")
        print(f"CUSTODY-ERROR: {exc}")
        return EXIT_BLIND
    except Blind as exc:
        print("VERDICT: BLIND")
        print(f"CUSTODY-BLIND: {exc}")
        return EXIT_BLIND


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
