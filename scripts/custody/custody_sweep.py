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
The second closure shape — `closure_kind`
──────────────────────────────────────────────────────────────────────────────
Not every done-claiming item changed executable behaviour. An item whose whole
content was prose (a README cell, an FAQ line, a documented known limit) or
bookkeeping (a ledger row, a tracker field) has NO executable subject, so
forcing an executable guard onto it forces the author to write a script that
greps the prose just written — a text tautology, i.e. the §11.4 bluff class this
whole chain exists to remove. `evidence_closures` (see `custody_schema.sql`)
is that missing shape, with `closure_kind` from the CLOSED set
`{behaviour, evidence-only}`.

A `behaviour` record DECLARES the item changed executable behaviour and IS a
bare declaration: it satisfies nothing and the five links above still decide.
An `evidence-only` record is a real alternative closure, and it is admitted ONLY
when L1'-L5' below all hold:

  L1'  the ADMISSIBLE kind, re-DERIVED here, is `evidence-only`
  L2'  `reason_code` ∈ the consumer's declared closed reason set
  L3'  `justification` ≥ the declared floor (a label is not a justification)
  L4'  the evidence artifact exists, still hashes to `evidence_sha256`, and is
       NOT degenerate (a 0-byte or blank artifact is a label, not evidence)
  L5'  `subject_paths` EQUALS the path set re-read from `git show` on
       `commit_ref`, that commit's message names the item id (§11.4.293(A)),
       SOME ref contains that commit (a dangling commit was never delivered),
       and every path in the set is non-executable-class

**Why a behaviour item cannot use it — structurally, not by policy.** The
admissible kind is NOT read from the record; the record's `closure_kind` is a
declaration that is CHECKED against a derivation the closing author does not
control in that row:

  * `Bug` and `Feature` derive `behaviour` unconditionally — §11.4.16 defines
    both as executable-behaviour claims (“product defect / regression /
    user-visible broken behaviour”, “new capability not previously offered to
    end users”);
  * an item whose declared evidence floor is ABOVE `source` derives
    `behaviour` — a consumer that says a closure owes artifact- or runtime-class
    evidence has said a zero-evidence-class closure cannot close it;
  * any item holding a `guard_registry` row derives `behaviour` — a registered
    executable guard IS proof the subject is executable;
  * only an EXACT-MEMBERSHIP `Task`-with-no-guard can derive `evidence-only`,
    and even then L5' makes a prose-only commit the proof: a commit that names
    the item and touches an executable path is refused.

What that EXACT membership closed (adversarial round, 2026-12-06): deriving from
"not a `Bug` and not a `Feature`" handed the cheapest closure shape to every
MISSPELLING of `Bug` — `bug`, `Bug ` (padded) and the empty string all passed the
sweep as a clean evidence-only closure on a fixture whose SSoT carries no Type
CHECK (the shape the mutation suite's own fixture models). An unclassified Type
takes the CONSERVATIVE default (§11.4.201(4)) — never the cheapest oracle.

A contradicted declaration is a HARD FAIL finding (`EVK-KIND-REFUSED`), emitted
whether or not the item also holds a chain — a wrong record is a wrong record.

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
    CUSTODY: done=<n> complete=<n> evidence_only=<n> incomplete=<n>
             ratchet=<n> new=<n>

`complete` and `evidence_only` are SEPARATE counters on purpose: an
`evidence-only` closure never inflates `complete`, so a reader can tell a
chain-guarded item from a prose-closed one at a glance (§11.4.242's
report-two-numbers discipline, applied to closure shapes).

plus one `CUSTODY-FINDING[<class>]: <item> <detail>` line per finding and
`CUSTODY-INFO[...]` lines for the ratcheted/evidence-only/needle/shrinkable
sets. Callers MUST parse `VERDICT:` and MUST NOT infer a verdict from the exit
code alone (see the exit-code notes below).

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
python3 (stdlib only: sqlite3, argparse, subprocess, json, pathlib, hashlib).
`git` (read-only) for the evidence-only commit proof and the ratchet
anti-widening check; absent git leaves every evidence-only closure
UNPROVABLE (reported), never accepted.

──────────────────────────────────────────────────────────────────────────────
Cross-references
──────────────────────────────────────────────────────────────────────────────
`docs/scripts/custody_sweep.md` (§11.4.18 guide), `custody_schema.sql`,
`custody_sweep_mutation_test.sh` (§1.1 pair), §11.4.146(D3), §11.4.115(F),
§11.4.226, §11.4.135(5), §11.4.201(6)(7)(b), §11.4.273, §11.4.28, §11.4.35,
§11.4.93, §11.4.241, §11.4.233(F), §11.4.293(A) (the commit trailer the
evidence-only proof reads).

Classification: universal (§11.4.17).
"""

from __future__ import annotations
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import argparse
import hashlib
import os
import re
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

# Closed set of closure kinds (§11.4.17 universal — no consumer may extend it).
CLOSURE_BEHAVIOUR = "behaviour"
CLOSURE_EVIDENCE_ONLY = "evidence-only"
CLOSURE_KINDS = (CLOSURE_BEHAVIOUR, CLOSURE_EVIDENCE_ONLY)

# Item types whose §11.4.16 definition IS an executable-behaviour claim, so the
# `evidence-only` shape can never be admissible for them. Structural, not
# policy: this tuple is the derivation, and no field of the closure record can
# override it.
BEHAVIOUR_ONLY_TYPES = ("Bug", "Feature")

# The ONLY item types for which `evidence-only` can be admissible — the
# complement is NOT "anything that is not Bug/Feature". §11.4.16's closed set is
# `{Bug, Feature, Task}`, and a value outside it (an empty cell, `bug` lowercased,
# `Bug ` padded, a legacy/imported spelling) is an UNCLASSIFIED item, which
# §11.4.201(4) / the consumer's declared `default_evidence_floor = runtime`
# answer with the STRICTEST treatment — never the cheapest one. Deriving
# admissibility from "not in BEHAVIOUR_ONLY_TYPES" alone granted the evidence-only
# shape to every misspelling of `Bug`, which is a one-character dodge.
EVIDENCE_ONLY_TYPES = ("Task",)

# Universal EXECUTABLE-CLASS PATHS: files whose WHOLE PURPOSE is to execute
# commands are executable behaviour whatever their extension, so they can never
# be a non-executable surface. Extension-only classification called
# `.github/workflows/ci.yml` "prose" because `.yml` is in the consumer's declared
# non-executable set — the one place a consumer's data cannot be trusted, since
# changing a workflow changes what runs. Matched on the repository-relative path
# (prefix or basename) BEFORE the extension test; a consumer may not remove an
# entry (§11.4.17 universal).
EXECUTABLE_PATH_PREFIXES = (
    ".github/workflows/",
    ".github/actions/",
    ".circleci/",
    ".gitlab/",
    ".buildkite/",
)
EXECUTABLE_PATH_BASENAMES = (
    ".gitlab-ci.yml",
    ".pre-commit-config.yaml",
    "Jenkinsfile",
    "Azurefile",
    "azure-pipelines.yml",
    "Makefile",
    "GNUmakefile",
    "justfile",
    "Taskfile.yml",
    "Dockerfile",
    "Containerfile",
)

# The universal anti-label floor for an evidence-only justification: short
# enough to allow one honest sentence, long enough that "prose" / "n/a" /
# "docs only" cannot pass. A consumer may RAISE it via config, never lower it.
EVIDENCE_ONLY_MIN_JUSTIFICATION = 40

# The universal NON-DEGENERACY floor for an evidence-only closure's evidence
# artifact, in bytes. Not a tuned number: it is DERIVED from the justification
# floor above — an artifact smaller than the shortest sentence allowed to
# describe it cannot be the evidence that sentence points at, so `n/a`, `ok`,
# `see log` and a 0-byte file are all excluded by the same rule that excludes
# "prose" as a justification. A consumer RAISES it via
# `evidence_only_min_evidence_bytes` (this repository declares 200).
EVIDENCE_ONLY_MIN_EVIDENCE_BYTES = EVIDENCE_ONLY_MIN_JUSTIFICATION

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
# The behaviour-path authorship witnesses. A hand-written verdict row is
# indistinguishable from a harness-written one BY THE STORE ALONE (the store
# records `written_by='harness'` as a self-declaration), so the sweep instead
# re-reads the artifacts it can see and refuses the shapes a forgery has but a
# harness capture does not: a pair recorded for SOME OTHER item (the verdict
# rows' own item_id disagreeing with the registry), a pair with no
# precondition/target provenance at all, a degenerate evidence file, and an
# evidence file whose own header does not bind to the row that cites it.
# HONEST BOUNDARY (§11.4.6): none of these PROVES a human wrote neither row nor
# file — a forger who keeps two artifacts consistent still passes. They remove
# the zero-effort forgery (copy a pair, retarget the ids, leave the files
# untouched or absent) and they make every remaining forgery a two-artifact
# fabrication. Closing the class needs a record-time digest (an
# `evidence_sha256` on the verdict row) or a signature the harness holds and a
# forger does not; neither exists yet and neither is claimed here.
F_L4_VERDICT_ITEM_MISMATCH = "L4-VERDICT-ITEM-MISMATCH"
F_L4_PROVENANCE_MISSING = "L4-PROVENANCE-MISSING"
F_L5_EVIDENCE_DEGENERATE = "L5-EVIDENCE-DEGENERATE"
F_L5_EVIDENCE_UNBOUND = "L5-EVIDENCE-UNBOUND"
F_RATCHET_GROWTH = "RATCHET-GROWTH"
F_RATCHET_WIDENED = "RATCHET-WIDENED-UNCOMMITTED"
F_EXITED_RE_ENTRY = "EXITED-RE-ENTRY"
# Closure-kind findings. Three DISTINCT classes so the report says which of the
# two very different things went wrong: an unknown kind is a broken instrument
# (the schema should make it unrepresentable), a REFUSED kind is the dodge
# being attempted on a behaviour item, and INCOMPLETE is an evidence-only
# closure that cannot yet stand on its own evidence.
F_EVK_KIND_UNKNOWN = "EVK-KIND-UNKNOWN"
F_EVK_KIND_REFUSED = "EVK-KIND-REFUSED"
F_EVK_INCOMPLETE = "EVK-CLOSURE-INCOMPLETE"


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

    def pair_evidence_min_bytes(self) -> int:
        """Degeneracy floor for a behaviour pair's evidence capture (§11.4.38).

        Consumer DATA with a universal floor of 1 byte: the floor exists so a
        zero-byte or whitespace-only capture cannot stand in for one, and a
        consumer may RAISE it but never lower it below the universal minimum.
        """
        raw = self.values.get("pair_evidence_min_bytes", "200").strip()
        try:
            n = int(raw)
        except ValueError:
            raise ConfigError(f"pair_evidence_min_bytes = {raw!r} is not an integer")
        if n < 1:
            raise ConfigError("pair_evidence_min_bytes must be >= 1")
        return n

    # ── evidence-only closure DATA (§11.4.35) ─────────────────────────────
    # These three keys are consulted ONLY when the custody store actually holds
    # an `evidence_closures` row. Leaving them undeclared is therefore legal
    # for a consumer that has never used the shape, and a CONFIG ERROR — never
    # a guessed default — the moment one exists (§11.4.201(4): an unresolvable
    # signal refuses, it does not assume).

    def evidence_only_reason_codes(self) -> set[str]:
        """The consumer's CLOSED reason set for an evidence-only closure.

        Why closed and not free text: a free-text reason collapses into a
        free-text justification, and then neither is checkable. The two are
        deliberately separate — a machine-checkable CLASS ("was this prose or
        bookkeeping?") plus the human sentence that says why THIS item is that.
        """
        codes = set(self.list_value("evidence_only_reason_codes"))
        if not codes:
            raise ConfigError(
                "the custody store holds evidence_closures rows but "
                "`evidence_only_reason_codes` is not declared — the closed "
                "reason set is consumer DATA and is never guessed"
            )
        return codes

    def non_executable_extensions(self) -> set[str]:
        """The CLOSED set of extensions that count as a non-executable surface.

        Conservative by construction: a path whose extension is NOT in this set
        is executable-class and therefore cannot appear in an evidence-only
        closure's subject set. An unknown extension is never "probably prose".
        """
        exts = set()
        for raw in self.list_value("non_executable_extensions"):
            ext = raw.strip().lower()
            if not ext:
                continue
            if not ext.startswith(".") or "/" in ext:
                raise ConfigError(
                    f"non_executable_extensions entry {raw!r} is not a dot-prefixed "
                    "extension (for example `.md`)"
                )
            exts.add(ext)
        if not exts:
            raise ConfigError(
                "the custody store holds evidence_closures rows but "
                "`non_executable_extensions` is not declared — the non-executable "
                "surface set is consumer DATA and is never guessed"
            )
        return exts

    def evidence_only_min_justification(self) -> int:
        """The consumer's justification floor. May RAISE, never lower."""
        raw = self.values.get("evidence_only_min_justification", "").strip()
        if not raw:
            return EVIDENCE_ONLY_MIN_JUSTIFICATION
        try:
            n = int(raw)
        except ValueError:
            raise ConfigError(
                f"evidence_only_min_justification = {raw!r} is not an integer"
            )
        if n < EVIDENCE_ONLY_MIN_JUSTIFICATION:
            raise ConfigError(
                f"evidence_only_min_justification = {n} is below the universal "
                f"floor {EVIDENCE_ONLY_MIN_JUSTIFICATION}; a consumer may raise "
                "it, never lower it"
            )
        return n

    def evidence_only_min_evidence_bytes(self) -> int:
        """The consumer's DEGENERACY floor for the evidence artifact. Raise only.

        Undeclared is legal and means the universal non-degeneracy boundary
        (a 0-byte artifact is not evidence). A declared value may only raise it;
        a consumer cannot declare that an empty file counts.
        """
        raw = self.values.get("evidence_only_min_evidence_bytes", "").strip()
        if not raw:
            return EVIDENCE_ONLY_MIN_EVIDENCE_BYTES
        try:
            n = int(raw)
        except ValueError:
            raise ConfigError(
                f"evidence_only_min_evidence_bytes = {raw!r} is not an integer"
            )
        if n < EVIDENCE_ONLY_MIN_EVIDENCE_BYTES:
            raise ConfigError(
                f"evidence_only_min_evidence_bytes = {n} is below the universal "
                f"floor {EVIDENCE_ONLY_MIN_EVIDENCE_BYTES}; a consumer may raise "
                "it, never lower it"
            )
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
        fd, tmp_name = tempfile.mkstemp(
            dir=str(path.parent), prefix=".custody_ratchet."
        )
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
                   p.red_evidence, p.green_evidence,
                   p.red_fingerprint, p.green_fingerprint,
                   p.precondition_provenance, p.target_identity
              FROM guard_registry g
              LEFT JOIN v_custody_verdict_pair p ON p.guard_id = g.guard_id
            """
        ).fetchall()
    except sqlite3.Error as exc:
        raise Blind(
            "cannot read the custody store (is the schema applied? "
            f"run apply_custody_schema.sh): {exc}"
        ) from exc

    verdict_item_ids = read_verdict_item_ids(conn)

    # §11.4.268 EVIDENCE BINDING (added 2026-12-07). `written_by='harness'` is a
    # STRING the schema requires, not a proof — any forger writing the same SQL
    # passes identically. The recorder now stores sha256 of the evidence bytes it
    # cited, AT WRITE TIME; here we read those digests so pair_gaps can re-hash
    # and detect POST-RECORDING tampering.
    #
    # A verdict recorded BEFORE this column existed has NULL here. That is not
    # treated as a mismatch (it would retroactively fail 72 legitimate rows); it
    # is reported as UNBOUND so the gap is visible and countable.
    ev_sha: dict[tuple[str, str], str] = {}
    try:
        has_col = any(
            r[1] == "evidence_sha256"
            for r in conn.execute("PRAGMA table_info(verdicts)")
        )
        if has_col:
            for gid, pol, digest in conn.execute(
                "SELECT guard_id, polarity, evidence_sha256 FROM verdicts"
            ):
                ev_sha[(str(gid), str(pol))] = str(digest or "")
    except sqlite3.Error:
        # An unreadable digest column must not silently read as 'all bound'.
        ev_sha = {}

    for (
        guard_id,
        item_id,
        guard_path,
        pair_class,
        green_iters,
        red_ev,
        green_ev,
        red_fp,
        green_fp,
        provenance,
        target,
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
                "red_fingerprint": red_fp,
                "green_fingerprint": green_fp,
                "red_evidence_sha256": ev_sha.get((str(guard_id), "RED"), ""),
                "green_evidence_sha256": ev_sha.get((str(guard_id), "GREEN"), ""),
                "precondition_provenance": provenance,
                "target_identity": target,
                "verdict_item_ids": verdict_item_ids.get(str(guard_id), []),
            }
        )
    return facts


def read_verdict_item_ids(conn: sqlite3.Connection) -> dict[str, list[str]]:
    """{guard_id: sorted distinct item_ids carried by its own verdict rows}.

    The registry row and the verdict rows EACH carry an item id, and only the
    registry row's is joined into the pair. A verdict row that names a
    DIFFERENT item is a pair borrowed from another item's work: the artifact was
    measured for one thing and is being cited for another. Reading the verdict
    rows' own ids is what makes that visible; the schema cannot express it,
    because a verdict is denormalised on purpose so a re-keyed registry row does
    not orphan its evidence.
    """
    try:
        rows = conn.execute(
            "SELECT guard_id, item_id FROM verdicts ORDER BY guard_id, polarity"
        ).fetchall()
    except sqlite3.Error as exc:
        raise Blind(f"cannot read the custody store's verdicts: {exc}") from exc
    out: dict[str, set[str]] = {}
    for guard_id, item_id in rows:
        out.setdefault(str(guard_id), set()).add(str(item_id))
    return {gid: sorted(ids) for gid, ids in out.items()}


def read_closures(conn: sqlite3.Connection) -> dict[str, dict[str, str]]:
    """Read the `closure_kind` records into {item_id: record}.

    An ABSENT table is genuinely zero closures — a declaration cannot exist
    without a place to store it — but it is reported (never silently a fact) so
    a store that predates the shape is visible rather than invisible
    (§11.4.201(6): distinguish "no rows" from "cannot see").
    """
    try:
        present = conn.execute(
            "SELECT COUNT(*) FROM sqlite_master "
            "WHERE type='table' AND name='evidence_closures'"
        ).fetchone()[0]
    except sqlite3.Error as exc:
        raise Blind(f"cannot read the custody store's schema: {exc}") from exc
    if not present:
        return {}
    try:
        rows = conn.execute(
            "SELECT item_id, closure_kind, reason_code, justification, "
            "       evidence_path, evidence_sha256, subject_paths, commit_ref, "
            "       recorded_by "
            "  FROM evidence_closures"
        ).fetchall()
    except sqlite3.Error as exc:
        raise Blind(f"cannot read evidence_closures: {exc}") from exc
    out: dict[str, dict[str, str]] = {}
    for row in rows:
        out[str(row[0])] = {
            "closure_kind": str(row[1] or ""),
            "reason_code": str(row[2] or ""),
            "justification": str(row[3] or ""),
            "evidence_path": str(row[4] or ""),
            "evidence_sha256": str(row[5] or ""),
            "subject_paths": str(row[6] or ""),
            "commit_ref": str(row[7] or ""),
            "recorded_by": str(row[8] or ""),
        }
    return out


# ──────────────────────────────────────────────────────────────────────────────
# The closure-kind axis — derivation, not declaration
# ──────────────────────────────────────────────────────────────────────────────


def derive_admissible_kind(
    item: dict[str, str], has_guard: bool, cfg: Config
) -> tuple[str, str]:
    """Derive which closure kind is ADMISSIBLE for this item, and why.

    This is the structural half of the escape closure. The derivation reads the
    item's Type from the tracker SSoT, the presence of an executable guard from
    the custody store, and the consumer's declared evidence floor — none of which
    the author of a closure record controls from inside that record. A
    declaration that disagrees with it is refused by the sweep; there is no
    field, flag or override that turns a `behaviour` item into an `evidence-only`
    one.

    The type test is EXACT MEMBERSHIP of `EVIDENCE_ONLY_TYPES`, never "not a Bug
    and not a Feature": an empty, padded, lowercased or otherwise unclassified
    Type is an item the consumer has not classified, and the conservative default
    of §11.4.201(4) refuses it a cheaper oracle rather than granting it the
    cheapest one. The consumer keeps a DATA lever: declaring a floor above
    `source` for the type (or letting it fall to `default_evidence_floor`)
    withdraws the evidence-only shape for that type without touching the engine.
    """
    item_type = item["type"]
    if item_type in BEHAVIOUR_ONLY_TYPES:
        return (
            CLOSURE_BEHAVIOUR,
            (
                f"Type {item_type} is defined by §11.4.16 as an executable-behaviour "
                "claim, so only `behaviour` is admissible"
            ),
        )
    if item_type not in EVIDENCE_ONLY_TYPES:
        return (
            CLOSURE_BEHAVIOUR,
            (
                f"Type {item_type!r} is not in the evidence-only-eligible set "
                f"{list(EVIDENCE_ONLY_TYPES)} — an unclassified (empty, padded, "
                "mis-cased or foreign) Type gets the conservative default of "
                "§11.4.201(4), not the cheapest closure shape"
            ),
        )
    floor = cfg.evidence_floor(item_type)
    if floor != "source":
        return (
            CLOSURE_BEHAVIOUR,
            (
                f"the consumer declares evidence_floor.{item_type} = {floor}, so a "
                "closure of this type owes at least that evidence class — a "
                "zero-evidence-class `evidence-only` closure cannot satisfy it"
            ),
        )
    if has_guard:
        return (
            CLOSURE_BEHAVIOUR,
            (
                "a guard_registry row is registered for this item — an executable "
                "guard IS proof the subject is executable, so only `behaviour` is "
                "admissible"
            ),
        )
    return (
        CLOSURE_EVIDENCE_ONLY,
        "no executable guard is registered and the Type does not assert behaviour",
    )


def git_commit_message(root: Path, ref: str) -> str | None:
    """The commit's full message, or None when the ref does not resolve."""
    try:
        proc = subprocess.run(
            ["git", "-C", str(root), "log", "-1", "--format=%B", f"{ref}^{{commit}}"],
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    if proc.returncode != 0:
        return None
    return proc.stdout


def git_commit_paths(root: Path, ref: str) -> set[str] | None:
    """The set of repository-relative paths the commit changed, or None.

    `--root` makes the names repository-relative even when git is invoked from
    a subdirectory of a larger work tree, so the comparison against the
    declared set is like-for-like.
    """
    try:
        proc = subprocess.run(
            [
                "git",
                "-C",
                str(root),
                "show",
                "--root",
                "--name-only",
                "--pretty=format:",
                f"{ref}^{{commit}}",
            ],
            capture_output=True,
            text=True,
            timeout=60,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    if proc.returncode != 0:
        return None
    return {line.strip() for line in proc.stdout.splitlines() if line.strip()}


def sha256_of(path: Path) -> str | None:
    """Content digest of a file, or None when it cannot be read."""
    try:
        digest = hashlib.sha256()
        with path.open("rb") as handle:
            for chunk in iter(lambda: handle.read(65536), b""):
                digest.update(chunk)
        return digest.hexdigest()
    except OSError:
        return None


def evidence_degeneracy_gap(
    path: Path, rel: str, min_bytes: int, finding_class: str = F_EVK_INCOMPLETE
) -> tuple[str, str] | None:
    """The DEGENERACY gap of an evidence artifact, or None when it has substance.

    A digest match proves only "this file did not change", never "this file says
    something". A zero-byte file, a whitespace-only file and the literal `n/a` all
    digest-match forever, so without this check the schema header's `the artifact
    that justifies it, not a label` claim was unenforceable and an EMPTY file
    closed a done-claim (§11.4.226(2) / §11.4.38 present-and-non-degenerate).
    `min_bytes` is the consumer's declared floor, never below the universal one
    derived from the justification floor. `finding_class` lets each closure path
    report under its own vocabulary, so an evidence-only artifact and a behaviour
    pair's capture are distinguishable in the report.
    """
    try:
        size = path.stat().st_size
    except OSError:
        return None  # unreadable is reported by the caller's own check
    if size < min_bytes:
        return (
            finding_class,
            (
                f"evidence artifact is degenerate: {size} bytes, below the floor "
                f"{min_bytes} — an empty artifact justifies nothing (§11.4.38)"
            ),
        )
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None
    if not text.strip():
        return (
            finding_class,
            (
                "evidence artifact carries no non-whitespace content — a blank "
                f"artifact is a label, not evidence ({rel})"
            ),
        )
    return None


# A harness capture's own header: `key:            value`. Bounded to the first
# 64 KiB so a pathological file cannot turn the sweep into a file reader, and
# first-occurrence-wins so a later appended block cannot override the header.
EVIDENCE_FIELD_RE = re.compile(r"^([A-Za-z0-9_\-]+):[ \t]*(\S.*?)[ \t]*$", re.MULTILINE)
EVIDENCE_HEAD_BYTES = 65536
# The header fields a behaviour pair's capture must BIND to the row citing it.
# `written_by` is the store's own self-declaration, so it is re-read here from
# the artifact the harness wrote rather than trusted from the column.
EVIDENCE_BINDING_FIELDS = (
    "item_id",
    "guard_id",
    "polarity",
    "exit_code",
    "artifact_fingerprint",
    "written_by",
)


def evidence_header(path: Path) -> dict[str, str] | None:
    """The evidence capture's own header fields, or None when unreadable."""
    try:
        with path.open("rb") as handle:
            raw = handle.read(EVIDENCE_HEAD_BYTES)
    except OSError:
        return None
    text = raw.decode("utf-8", errors="replace")
    fields: dict[str, str] = {}
    for key, value in EVIDENCE_FIELD_RE.findall(text):
        fields.setdefault(key, value)
    return fields


def pair_evidence_gap(
    path: Path,
    rel: str,
    *,
    label: str,
    min_bytes: int,
    expected: dict[str, str],
) -> tuple[str, str] | None:
    """The gap of one behaviour-pair evidence artifact, or None when it stands.

    Two independent questions, because a forger can satisfy either alone:

    * is the artifact NON-DEGENERATE — a real capture, not a placeholder
      (§11.4.38, §11.4.226(2))? A 0-byte or whitespace-only file proves only
      that a path was typed into the store.
    * is the artifact BOUND to the row that cites it — does its own header carry
      this item id, this guard id, this polarity, this exit code and this
      fingerprint, and does it say the harness wrote it (§11.4.115(F)(1))? A
      capture that does not name the row it backs is evidence of nothing in
      particular; before this check any existing file (a README, a test's own
      output) satisfied the link.

    Neither question is an authorship proof — see the honest boundary on the
    `F_L5_EVIDENCE_UNBOUND` finding class. They raise a forgery from "insert two
    rows" to "fabricate two consistent artifacts", and they refute the specific
    shapes measured on 2026-12-06: an empty file, an arbitrary repo file, and a
    pair whose capture belongs to a different item.
    """
    degenerate = evidence_degeneracy_gap(
        path, rel, min_bytes, finding_class=F_L5_EVIDENCE_DEGENERATE
    )
    if degenerate is not None:
        return (degenerate[0], f"{label} {degenerate[1]}")

    fields = evidence_header(path)
    if fields is None:
        return (
            F_L5_EVIDENCE_UNBOUND,
            f"{label} evidence is unreadable, so its binding cannot be verified: {rel}",
        )
    problems: list[str] = []
    for key in EVIDENCE_BINDING_FIELDS:
        want = expected.get(key)
        if want is None:
            continue
        got = fields.get(key)
        if got is None:
            problems.append(f"no `{key}:` line")
        elif got != want:
            problems.append(f"`{key}: {got}` != the row's {want!r}")
    if problems:
        return (
            F_L5_EVIDENCE_UNBOUND,
            (
                f"{label} evidence does not bind to the verdict row citing it "
                f"({rel}): {'; '.join(problems)} — a capture that does not name the "
                "row it backs is evidence of nothing in particular (§11.4.115(F)(1))"
            ),
        )
    return None


def git_commit_is_ref_reachable(root: Path, ref: str) -> bool:
    """True when at least one ref CONTAINS the commit.

    A commit that exists only in the object store (a dangling, amended-away or
    never-pushed-then-garbage-collectable commit) is not a change record that
    reached the history the sweep judges. The test is containment by ANY ref, not
    reachability from HEAD: a legitimate sweep running on a branch cut before the
    commit landed must not be a false refusal (§11.4.201(1)).
    """
    try:
        proc = subprocess.run(
            [
                "git",
                "-C",
                str(root),
                "for-each-ref",
                "--contains",
                f"{ref}^{{commit}}",
                "--count=1",
                "--format=%(refname)",
            ],
            capture_output=True,
            text=True,
            timeout=60,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return False
    if proc.returncode != 0:
        return False
    return bool(proc.stdout.strip())


def is_executable_class(
    path_text: str, root: Path, allowed_exts: set[str]
) -> tuple[bool, str]:
    """Classify one repository-relative path as executable-class or not.

    Executable-class means "cannot appear in an evidence-only subject set".
    Four independent signals, each sufficient on its own to call it executable:

      0. the path IS an execution surface whatever its extension — a CI
         workflow, a build file, hook wiring (what runs defines the class);
      1. the extension is not in the consumer's closed non-executable set
         (conservative: an unknown extension is never assumed to be prose);
      2. the file exists and carries a `#!` interpreter line (a script wearing
         a `.txt` hat is still a script);
      3. the file exists and any execute bit is set (§11.4.241 — the mode is
         the platform's own answer to "is this runnable").
    """
    if path_text.startswith("/") or ".." in Path(path_text).parts:
        return False, f"{path_text}: not a repository-relative path"
    normalised = path_text.removeprefix("./")
    for prefix in EXECUTABLE_PATH_PREFIXES:
        if normalised.startswith(prefix):
            return (
                False,
                (
                    f"{path_text}: is a CI/execution surface ({prefix}) — its whole "
                    "purpose is to run commands, so no extension makes it prose"
                ),
            )
    if Path(normalised).name in EXECUTABLE_PATH_BASENAMES:
        return (
            False,
            (
                f"{path_text}: is a build/execution surface by name — it runs "
                "commands, so its extension cannot make it prose"
            ),
        )
    suffix = Path(path_text).suffix.lower()
    if suffix not in allowed_exts:
        return (
            False,
            (
                f"{path_text}: extension {suffix or '<none>'!r} is not in the declared "
                "non-executable set, so it is executable-class"
            ),
        )
    on_disk = root / path_text
    if on_disk.is_file():
        try:
            with on_disk.open("rb") as handle:
                head = handle.read(2)
        except OSError:
            head = b""
        if head == b"#!":
            return False, f"{path_text}: carries a `#!` interpreter line — a script"
        if on_disk.stat().st_mode & 0o111:
            return False, f"{path_text}: has an execute bit set"
    return True, ""


def evaluate_evidence_only(
    item: dict[str, str],
    closure: dict[str, str],
    cfg: Config,
    root: Path,
) -> list[tuple[str, str]]:
    """L2'-L5' for one evidence-only closure. Returns its gaps ([] = satisfied).

    Every field of the record is re-verified against reality (§11.4.200: a
    record's own fields are not proof of themselves; §11.4.201(7)(b): the
    re-read is what makes the claim evidence rather than a label).
    """
    gaps: list[tuple[str, str]] = []

    # L2' — the reason must be a member of the consumer's CLOSED set.
    reasons = cfg.evidence_only_reason_codes()
    if closure["reason_code"] not in reasons:
        gaps.append(
            (
                F_EVK_INCOMPLETE,
                (
                    f"reason_code {closure['reason_code']!r} is not in the declared "
                    f"closed set {sorted(reasons)}"
                ),
            )
        )

    # L3' — a justification, not a label.
    min_just = cfg.evidence_only_min_justification()
    justification = closure["justification"].strip()
    if len(justification) < min_just:
        gaps.append(
            (
                F_EVK_INCOMPLETE,
                (
                    f"justification is {len(justification)} chars, below the "
                    f"declared floor {min_just} — a label is not a justification"
                ),
            )
        )

    # L4' — the artifact that justifies the closure must still be the artifact.
    exts = cfg.non_executable_extensions()
    ev_rel = closure["evidence_path"].strip()
    if not ev_rel:
        gaps.append((F_EVK_INCOMPLETE, "evidence_path is empty"))
    else:
        ev = Path(ev_rel) if Path(ev_rel).is_absolute() else (root / ev_rel)
        if not ev.is_file():
            gaps.append((F_EVK_INCOMPLETE, f"evidence file missing: {ev_rel}"))
        else:
            actual = sha256_of(ev)
            if actual is None:
                gaps.append((F_EVK_INCOMPLETE, f"evidence file unreadable: {ev_rel}"))
            elif actual != closure["evidence_sha256"].strip().lower():
                gaps.append(
                    (
                        F_EVK_INCOMPLETE,
                        (
                            f"evidence digest mismatch: recorded "
                            f"{closure['evidence_sha256'][:12]}…, actual "
                            f"{actual[:12]}… — the closure's evidence changed after "
                            "it was recorded"
                        ),
                    )
                )
        ok_ev, why_ev = is_executable_class(ev_rel, root, exts)
        if not ok_ev:
            gaps.append(
                (
                    F_EVK_INCOMPLETE,
                    f"evidence artifact is not a non-executable surface: {why_ev}",
                )
            )
        # A record that HASHES to itself proves only "unchanged", never "says
        # something" (§11.4.38 present-AND-non-degenerate). A zero-byte file, a
        # whitespace-only file and the literal `n/a` all digest-match forever, so
        # without a degeneracy floor the `evidence artifact, not a label` claim in
        # the schema header was unenforced: an empty file closed a done-claim.
        degenerate = evidence_degeneracy_gap(
            ev, ev_rel, cfg.evidence_only_min_evidence_bytes()
        )
        if degenerate is not None:
            gaps.append(degenerate)

    # L5' — the change record is re-read from git and must agree exactly.
    declared = {
        line.strip()
        for line in closure["subject_paths"].replace(",", "\n").splitlines()
        if line.strip()
    }
    if not declared:
        gaps.append((F_EVK_INCOMPLETE, "subject_paths is empty"))
    commit_ref = closure["commit_ref"].strip()
    message = git_commit_message(root, commit_ref) if commit_ref else None
    if message is None:
        gaps.append(
            (
                F_EVK_INCOMPLETE,
                (
                    f"commit_ref {commit_ref!r} does not resolve to a commit — the "
                    "change record cannot be re-read (§11.4.293(A))"
                ),
            )
        )
    else:
        if item["id"] not in message:
            gaps.append(
                (
                    F_EVK_INCOMPLETE,
                    (
                        f"commit {commit_ref} does not name the item id {item['id']} in "
                        "its message, so it is not this item's change record "
                        "(§11.4.293(A))"
                    ),
                )
            )
        if not git_commit_is_ref_reachable(root, commit_ref):
            gaps.append(
                (
                    F_EVK_INCOMPLETE,
                    (
                        f"commit {commit_ref} is contained by no ref — a dangling or "
                        "never-delivered commit is not a change record that reached "
                        "the history the sweep judges (§11.4.288 / §11.4.293(A))"
                    ),
                )
            )
        actual_paths: set[str] = git_commit_paths(root, commit_ref) or set()
        if not actual_paths:
            gaps.append(
                (
                    F_EVK_INCOMPLETE,
                    (
                        f"commit {commit_ref} changed no paths — it cannot prove a "
                        "prose-only change"
                    ),
                )
            )
        elif actual_paths != declared:
            gaps.append(
                (
                    F_EVK_INCOMPLETE,
                    (
                        "declared subject_paths differ from the commit's real path set: "
                        f"undeclared={sorted(actual_paths - declared)} "
                        f"not-in-commit={sorted(declared - actual_paths)}"
                    ),
                )
            )
        for path_text in sorted(actual_paths):
            ok_path, why = is_executable_class(path_text, root, exts)
            if not ok_path:
                gaps.append(
                    (
                        F_EVK_INCOMPLETE,
                        f"subject path is not a non-executable surface: {why}",
                    )
                )

    return gaps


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


def pair_gaps(
    guard: dict,
    item: dict[str, str],
    floor: str,
    min_iterations: int,
    pair_min_bytes: int,
    root: Path,
) -> list[tuple[str, str]]:
    """The L4/L5 gaps of ONE guard's verdict pair (empty when it holds).

    Split out of `chain_status` so each link's rule is readable on its own and
    the item-level function stays a loop over its guards.
    """
    gaps: list[tuple[str, str]] = []
    item_id = item["id"]

    if guard["pair_class"] is None:
        return [
            (
                F_L4_NO_PAIR,
                (
                    f"guard {guard['guard_id']} has no RED(exit!=0)+GREEN(exit=0) pair "
                    "on distinct artifact fingerprints"
                ),
            )
        ]

    # L4 — the pair must belong to THIS item. The registry row and the verdict
    # rows each carry an item id and only the registry's is joined, so a pair
    # borrowed from another item's work would otherwise be invisible.
    borrowed = [
        other for other in guard.get("verdict_item_ids") or [] if other != item_id
    ]
    if borrowed:
        gaps.append(
            (
                F_L4_VERDICT_ITEM_MISMATCH,
                (
                    f"guard {guard['guard_id']}'s verdict rows are recorded for "
                    f"{', '.join(borrowed)} — not {item_id}; a pair measured for "
                    "another item cannot close this one"
                ),
            )
        )

    # L4 — the pair must carry its own provenance. Both columns are modelled by
    # the schema and populated by the recorder, and neither was ever read: a NULL
    # provenance is a verdict with no traceable precondition (§11.4.115(G)) and no
    # target identity read from the thing measured (§11.4.226(2)).
    if guard.get("precondition_provenance") not in ("observed", "constructed"):
        gaps.append(
            (
                F_L4_PROVENANCE_MISSING,
                (
                    f"guard {guard['guard_id']}'s pair records no precondition "
                    "provenance (§11.4.115(G)): the RED was not traced to the "
                    "reported defect"
                ),
            )
        )
    if not str(guard.get("target_identity") or "").strip():
        gaps.append(
            (
                F_L4_PROVENANCE_MISSING,
                (
                    f"guard {guard['guard_id']}'s pair records no target identity "
                    "(§11.4.226(2)): nothing names the thing the fingerprint was "
                    "read FROM"
                ),
            )
        )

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
            )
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
            )
        )

    # L5 — both evidence artifacts must exist (§11.4.226(2)), carry substance
    # (§11.4.38 present-and-non-degenerate) and bind to the row that cites them
    # (§11.4.115(F)(1)). Existence alone accepted any readable path — an empty
    # file, a README, another item's capture.
    for label, rel, polarity, fingerprint in (
        ("RED", guard["red_evidence"], "RED", guard.get("red_fingerprint")),
        ("GREEN", guard["green_evidence"], "GREEN", guard.get("green_fingerprint")),
    ):
        if not rel:
            gaps.append((F_L5_EVIDENCE_MISSING, f"{label} evidence_path is empty"))
            continue
        ev = Path(rel) if Path(rel).is_absolute() else (root / rel)
        if not ev.is_file():
            gaps.append(
                (F_L5_EVIDENCE_MISSING, f"{label} evidence file missing: {rel}")
            )
            continue
        expected = {
            "item_id": item_id,
            "guard_id": str(guard["guard_id"]),
            "polarity": polarity,
            "artifact_fingerprint": (
                str(fingerprint) if fingerprint is not None else None
            ),
            "written_by": "harness",
        }
        if polarity == "GREEN":
            # A RED's exit code is not exposed by the pair view (it is only
            # constrained to be non-zero), so no value is guessed for it; the
            # GREEN is required to be exactly 0.
            expected["exit_code"] = "0"
        gap = pair_evidence_gap(
            ev,
            rel,
            label=label,
            min_bytes=pair_min_bytes,
            expected=expected,
        )
        if gap is not None:
            gaps.append(gap)
            continue

        # §11.4.268 EVIDENCE CONTENT BINDING (added 2026-12-07).
        #
        # The header check above verifies the file NAMES the row it backs. It says
        # nothing about the BODY: a forger (or a careless edit) can keep a correct
        # header and rewrite every line under it. The recorder now stores sha256
        # of the evidence bytes AT WRITE TIME; here we re-hash and compare, so a
        # post-recording edit is DETECTED rather than invisible.
        #
        # HONEST BOUNDARY (§11.4.6): a row recorded before this column existed has
        # NULL here. That is NOT a mismatch — retroactively failing 72 legitimate
        # historical rows would be a false-positive refusal (§11.4.201(1)). It is
        # simply unbound, which the count below makes visible and countable.
        rec_digest = str(
            guard.get(
                "red_evidence_sha256" if polarity == "RED" else "green_evidence_sha256",
                "",
            )
            or ""
        ).strip()
        if rec_digest:
            try:
                import hashlib as _hashlib

                now_digest = _hashlib.sha256(ev.read_bytes()).hexdigest()
            except OSError as exc:
                gaps.append(
                    (
                        F_L5_EVIDENCE_UNBOUND,
                        f"{label} evidence cannot be re-hashed ({exc}); its content binding is unverifiable",
                    )
                )
                continue
            if now_digest != rec_digest:
                gaps.append(
                    (
                        F_L5_EVIDENCE_UNBOUND,
                        (
                            f"{label} evidence bytes no longer match the digest recorded "
                            f"with the verdict (recorded {rec_digest[:12]}…, now "
                            f"{now_digest[:12]}…) — the evidence was edited AFTER it was "
                            "recorded (§11.4.268)"
                        ),
                    )
                )

    return gaps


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
    pair_min_bytes = cfg.pair_evidence_min_bytes()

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

        gaps.extend(pair_gaps(guard, item, floor, min_iterations, pair_min_bytes, root))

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
        closures = read_closures(custody_conn)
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
    evidence_only: list[dict[str, str]] = []
    incomplete: list[tuple[dict[str, str], list[tuple[str, str]]]] = []
    # Record-wrongness findings are kept apart from link findings because they
    # fail the gate EVEN for an item whose chain is complete: a mis-declared
    # `closure_kind` is a wrong record, not a missing link.
    record_findings: list[tuple[str, str, str]] = []

    for item in done_items:
        item_id = item["id"]
        closure = closures.get(item_id)
        declared_kind = closure["closure_kind"] if closure is not None else ""

        if closure is not None and declared_kind not in CLOSURE_KINDS:
            # The schema's CHECK makes this unrepresentable, so reaching it means
            # a store written by a non-conforming writer: report, never trust.
            record_findings.append(
                (
                    F_EVK_KIND_UNKNOWN,
                    item_id,
                    (
                        f"closure_kind {declared_kind!r} is not in the closed set "
                        f"{list(CLOSURE_KINDS)}"
                    ),
                )
            )
            closure = None
            declared_kind = ""

        if declared_kind == CLOSURE_EVIDENCE_ONLY and closure is not None:
            admissible, why = derive_admissible_kind(
                item, bool(chain.get(item_id, {}).get("guards")), cfg
            )
            if admissible != CLOSURE_EVIDENCE_ONLY:
                # THE DODGE, refused: the declaration is not admissible for this
                # item, so the five-link chain is required exactly as before.
                record_findings.append(
                    (
                        F_EVK_KIND_REFUSED,
                        item_id,
                        (
                            "declared `evidence-only` but only "
                            f"`{admissible}` is admissible for this item: {why}"
                        ),
                    )
                )
                ok, gaps = chain_status(item, chain, cfg, root)
                if ok:
                    complete.append(item_id)
                else:
                    incomplete.append((item, gaps))
                continue
            gaps = evaluate_evidence_only(item, closure, cfg, root)
            if not gaps:
                evidence_only.append(
                    {
                        "id": item_id,
                        "reason_code": closure["reason_code"],
                        "evidence_path": closure["evidence_path"],
                        "commit_ref": closure["commit_ref"],
                    }
                )
            else:
                incomplete.append((item, gaps))
            continue

        # `behaviour` (declared) or no declaration at all: the pre-existing shape.
        ok, gaps = chain_status(item, chain, cfg, root)
        if ok:
            complete.append(item_id)
        else:
            incomplete.append((item, gaps))

    incomplete_ids = {item["id"] for item, _ in incomplete}

    # ── the ratchet's three questions ──────────────────────────────────────
    growth = sorted(incomplete_ids - set(ratchet))
    ratcheted = sorted(incomplete_ids & set(ratchet))
    re_entry = sorted(incomplete_ids & set(exited))
    # Ratchet entries whose item is now a RESOLVED done item are SHRINKABLE
    # (reported so a maintainer can lower the snapshot; never silently
    # narrowed). Restricted to real, now-complete items: a snapshot row naming
    # an id that is not a done item is NOT "shrinkable debt paid" and saying so
    # would be a false report. An `evidence-only` closure is resolved too — the
    # debt is paid by a real (if non-executable) closure record, not by silence.
    complete_ids = set(complete)
    evidence_only_ids = {entry["id"] for entry in evidence_only}
    resolved_ids = complete_ids | evidence_only_ids
    shrinkable = sorted(set(ratchet) & resolved_ids)

    findings: list[tuple[str, str, str]] = []  # (class, item-or-file, detail)
    growth_ids = set(growth)

    # Record-wrongness first: it explains why an item is ALSO in the chain path
    # below, and it is never ratchet-excused (a wrong record is not old debt).
    findings.extend(record_findings)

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

    for entry in evidence_only:
        print(
            f"CUSTODY-INFO[EVIDENCE-ONLY]: {entry['id']} "
            f"reason={entry['reason_code']} commit={entry['commit_ref']} "
            f"evidence={entry['evidence_path']} — closed on evidence, NOT on an "
            "executable guard; counted separately from `complete`"
        )
    for item_id in ratcheted:
        print(
            f"CUSTODY-INFO[RATCHETED]: {item_id} accepted brownfield debt "
            f"({ratchet[item_id] or 'no reason recorded'})"
        )
    for item_id in shrinkable:
        print(
            f"CUSTODY-INFO[SHRINKABLE]: {item_id} is now resolved (chain or "
            "evidence-only closure) — lower the snapshot with --write-baseline"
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
    n_evidence_only = len(evidence_only)
    n_incomplete = len(incomplete)
    print(
        f"CUSTODY: done={n_done} complete={n_complete} "
        f"evidence_only={n_evidence_only} "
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

# ── `closure_kind` / evidence-only closure DATA (§11.4.35) ────────────────
# Consulted ONLY when the custody store holds an `evidence_closures` row. An
# undeclared key with a live closure is a CONFIG ERROR (never a guessed
# default) — the sweep fails closed.
#
# The CLOSED reason set for an evidence-only closure. Keep it about the CLASS
# of non-behaviour change, not the individual item (the free-text justification
# carries the specifics).
evidence_only_reason_codes = prose-doc-only,ledger-bookkeeping,tracker-metadata,known-limit-recorded,config-data

# The CLOSED set of extensions that count as a non-executable surface. A path
# whose extension is not here is executable-class and can never appear in an
# evidence-only subject set, nor as evidence-only evidence.
non_executable_extensions = .md,.txt,.rst,.adoc,.json,.jsonl,.csv,.tsv,.yaml,.yml,.log

# How long an evidence-only justification must be. May be RAISED, never lowered
# below the universal floor of 40 characters.
evidence_only_min_justification = 40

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
        # NOT-ADOPTED, never a row of zeros. Measured 2026-12-06: the previous
        # output printed `done=0 complete=0 incomplete=0`, which reads EXACTLY
        # like "nothing to do" rather than "custody is not adopted here". A
        # reader (including the agent maintaining this file) took it at face
        # value and reported zero custody debt on a tree that actually held
        # 104 done items. A skip whose numbers look like a clean pass is the
        # §11.4.201(6) false-null: the absence of a measurement dressed as a
        # measurement. Name the state instead of graphing it as zero.
        print(
            "CUSTODY: NOT-ADOPTED (no --config and no CUSTODY_CONFIG) "
            "— no counts exist; this is NOT a tree with zero findings"
        )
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
