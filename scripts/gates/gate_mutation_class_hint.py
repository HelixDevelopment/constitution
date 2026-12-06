#!/usr/bin/env python3
"""gate_mutation_class_hint.py — mechanical HINT engine for CM-GATE-MUTATION-CLASS.

Purpose
-------
Given one gate script and its paired `_mutation_test.sh`, report what the
mutation test's WRITE TARGETS are and whether they land on files the gate
NAMES. This is a measurement, deliberately separated from the gate's
classification authority: `cm_gate_mutation_class.sh` reports a gate's class
from its DECLARED coverage table, and uses this engine only to (a) raise a
CONTRADICTION when a `condition` declaration is contradicted by artefact-only
writes, and (b) print a hint so a human can declare more gates. It is never
allowed to author a class on its own.

Why the separation is load-bearing (measured 2026-12-06, on this repository)
---------------------------------------------------------------------------
The first prototype of this parser was asked to classify all 244 gate/mutation
pairs directly. Measured against pairs read by hand, it produced:

  * a FALSE `artefact` for cm_script_docs_ratchet — its artefact vocabulary
    matched the word "ratchet" inside the GATE'S OWN filename
    (`needle_rel="scripts/gates/cm_script_docs_ratchet.sh"`), which the pair
    mutates as a documentation needle, not as the condition;
  * FALSE `condition` hits from `cp -r` SETUP copies in `fresh_tree()` — a
    mutation test that copies the tree to scratch and then edits one file was
    read as "writes every file it copies";
  * `unresolved` for 125 of 244 pairs because the write targets are assembled
    at run time (inline `python3 -c 'open(path,"w")'`, helper functions taking
    the target as `$1`, `sed -i`).

A parser with that error profile must not be the thing that decides whether a
gate's verification is real. So the class comes from a declared, human-read
table and this engine only narrows what a human must read next.

Usage
-----
  gate_mutation_class_hint.py --gate <gate.sh> --mutation <mut.sh>
                             [--vocab <artefact-vocab.txt>]

  Prints exactly three TAB-separated fields on one line:

    <hint>\\t<vocab-state>\\t<detail>

  hint        closed set {no-mutation-test, unresolved, tree, artefact-only}
  vocab-state closed set {ok, degraded}
  detail      human-readable evidence; never parsed as a verdict

Inputs
------
  --gate      the gate script (read for the path literals it names)
  --mutation  the paired mutation test (read for its resolved write targets)
  --vocab     artefact-vocabulary file: one extended regex per line, `#`
              comments and blank lines tolerated. A write target whose
              basename matches ANY line is an artefact-class (proxy-record)
              file. Default: gate_mutation_class_artefact_vocab.txt next to
              this script.

Outputs
-------
  one three-field line on stdout (see above). Exit 0 even when the hint is
  unresolved — an unresolved hint is a MEASUREMENT RESULT, not an error.

Side-effects
------------
  none; read-only.

Dependencies
------------
  python3 (stdlib only: re, os, sys, argparse).

Cross-references
----------------
  §11.4.201(6)-(8) — a measurement must assert the real condition, and a null
  needs a control needle: `unresolved` is this engine's honest null.
  §11.4.201(1) — the false-positive guard: `vocab-degraded` must never be read
  as agreement. §11.4.273 — the census rationale. §11.4.249 — the gate/verifier
  separation this file's own existence depends on (the measurer does not decide).
  §11.4.6 — `unresolved` over a guess. §1.1 — paired mutation test
  `cm_gate_mutation_class_mutation_test.sh`.

Classification: universal (§11.4.17).
"""

import argparse
import os
import re
import sys

# Built-in minimum vocabulary used ONLY to validate that the checked-in
# vocabulary file is not empty. The authoritative vocabulary is the DATA file;
# nothing here contributes a class.
_HINT_SET = ("no-mutation-test", "unresolved", "tree", "artefact-only")


def _read(path):
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as fh:
            return fh.read()
    except OSError:
        return ""


def _strip_comment_lines(text):
    """Drop full-line `#` comments.

    Heredoc bodies are not write targets, so blanket full-line comment removal
    cannot lose a target; it does remove the prose headers that the first
    prototype turned into fake redirect targets (`-> FAILs`, `> the`).
    """
    return "\n".join(
        "" if re.match(r"\s*#", line) else line for line in text.split("\n")
    )


def _pathish(basename):
    return bool(re.search(r"\.[A-Za-z0-9]{2,6}$", basename))


def _basename(value):
    base = os.path.basename(value.rstrip("/"))
    if not base or "$" in base:
        return None
    # Reject purely numeric dotted tokens (`ANCHOR="11.4.261"` is a version
    # literal an assignment regex would otherwise present as a file name).
    if re.match(r"^[0-9.]+$", base):
        return None
    if not _pathish(base):
        return None
    return base


_ASSIGN = re.compile(
    r"^\s*([A-Za-z_][A-Za-z0-9_]*)=(?:\"([^\"]*)\"|'([^']*)'|(\S*))", re.MULTILINE
)
_VAR = re.compile(
    r"\$\{([A-Za-z_][A-Za-z0-9_]*)(?::-|:=)([^}]*)\}|\$\{([A-Za-z_][A-Za-z0-9_]*)\}|\$([A-Za-z_][A-Za-z0-9_]*)"
)


def _assignments(text):
    out = {}
    for match in _ASSIGN.finditer(text):
        value = match.group(2) or match.group(3) or match.group(4) or ""
        out.setdefault(match.group(1), value)
    return out


def _expand(value, assignments, depth=8):
    for _ in range(depth):
        expanded = _VAR.sub(
            lambda m: (
                m.group(2)
                if m.group(2) is not None
                else assignments.get(m.group(1) or m.group(3) or m.group(4), m.group(0))
            ),
            value,
        )
        if expanded == value:
            break
        value = expanded
    return value


def gate_named_files(gate_text):
    """Basenames the GATE names anywhere: §11.4.18 declared inputs included."""
    text = _strip_comment_lines(gate_text)
    names = set()
    for match in _ASSIGN.finditer(text):
        base = _basename(match.group(2) or match.group(3) or match.group(4) or "")
        if base:
            names.add(base)
    for match in re.finditer(
        r"(?<![\w/.-])([A-Za-z0-9_.-]+\.(?:jsonl|tsv|csv|json|md|sh|py|yaml|yml|txt|list|go|kt|kts))",
        text,
    ):
        names.add(match.group(1))
    return names


# A redirect operator, but NOT a comparison (`-gt`/`>=`/`->`/`=>`). The
# first prototype matched the `->` inside prose and comment arrows.
def expanded_is_tmp(raw):
    return raw.startswith("/tmp/") or raw == "/tmp"


_REDIRECT = re.compile(r"(?<![-<=])>>?\s*(?:\"([^\"]+)\"|'([^']+)'|([^\s;&|)]+))")


def mutation_write_targets(mutation_text):
    """Return (resolved_basenames, unresolved_raw_targets).

    `unresolved` is load-bearing, not bookkeeping: `cat > "$1"` (a helper whose
    target is its first argument) hides the real target from any static reader,
    and a hidden target may be the very tree file that makes the mutation real.
    A write set that is not FULLY known can never support an `artefact-only`
    verdict — measured 2026-12-06: ignoring this produced a false CONTRADICTION
    on cm_script_docs_ratchet, whose real mutations are planted by a `$1` helper.
    """
    text = _strip_comment_lines(mutation_text)
    assignments = _assignments(text)
    targets = set()
    unresolved = set()
    for match in _REDIRECT.finditer(text):
        raw = match.group(1) or match.group(2) or match.group(3) or ""
        if raw in ("/dev/null", "&1", "&2") or raw.startswith("&"):
            continue
        # A `/tmp` (or ${TMPDIR}) capture is the harness recording its own
        # output, not a write into the tree under test: counting it as a tree
        # write would make every pair look like a `tree` mutation and would hide
        # the artefact-only signal this engine exists to surface.
        if "TMPDIR" in raw or expanded_is_tmp(raw):
            continue
        expanded = _expand(raw, assignments)
        # Collapse a fully-substituted prefix (`$(mktemp -d)`, `$(pwd)`) to an
        # opaque scratch token so the FINAL path component survives: the scratch
        # root is how a mutation test normally addresses its tree, and dropping
        # it wholesale hid every write in this repository.
        expanded = re.sub(r"\$\([^()]*\)", "SCRATCH", expanded)
        if "(" in expanded or ")" in expanded:
            # a nested substitution remnant: not a path we can name. Recorded as
            # unresolved rather than guessed at.
            unresolved.add(expanded)
            continue
        base = _basename(expanded)
        if base:
            targets.add(base)
        elif "$" in expanded:
            unresolved.add(expanded)
        elif not re.match(r"^[0-9.]+$", os.path.basename(expanded.rstrip("/")) or "x"):
            # a resolvable but non-path target (e.g. a comment-ish token) is
            # ignored rather than guessed at
            continue
    return targets, unresolved


def load_vocabulary(path):
    """Return (compiled_patterns, state) — state is 'ok' or 'degraded'.

    DEGRADED means the vocabulary cannot decide artefact-ness. §11.4.201(1) and
    §11.4.201(6) both bind here: a degraded instrument must say so, and its
    silence must never be read as a passing measurement.
    """
    text = _read(path)
    patterns = []
    for line in text.split("\n"):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        try:
            patterns.append(re.compile(line, re.IGNORECASE))
        except re.error:
            return [], "degraded"
    if not patterns:
        return [], "degraded"
    return patterns, "ok"


def classify_hint(gate_path, mutation_path, vocab_path):
    gate_text = _read(gate_path)
    mutation_text = _read(mutation_path)

    if not mutation_text.strip():
        return (
            "no-mutation-test",
            "ok",
            f"no paired mutation test content at {mutation_path}",
        )

    patterns, vocab_state = load_vocabulary(vocab_path)
    if vocab_state == "degraded":
        return (
            "unresolved",
            "degraded",
            (
                f"artefact vocabulary unusable at {vocab_path} — artefact-ness cannot be "
                "decided, so neither class is claimed"
            ),
        )

    if not gate_text.strip():
        return "unresolved", vocab_state, f"gate unreadable at {gate_path}"

    names = gate_named_files(gate_text)
    writes, unresolved = mutation_write_targets(mutation_text)

    if unresolved:
        joined = ",".join(sorted(unresolved))[:160]
        return (
            "unresolved",
            vocab_state,
            (
                f"write set not fully known — unresolved redirect target(s) {joined} (a "
                "static reader cannot see a target passed as $1); an artefact-only verdict "
                "is not claimable on a partial write set"
            ),
        )
    if not writes:
        return (
            "unresolved",
            vocab_state,
            (
                "no write target resolved from the mutation test (targets assembled at run "
                "time, e.g. inline python or a helper taking $1)"
            ),
        )

    gate_base = os.path.basename(gate_path)
    intersection = {
        base
        for base in (writes & names)
        if base != gate_base and not base.endswith("_mutation_test.sh")
    }
    if not intersection:
        joined = ",".join(sorted(writes))[:200]
        return (
            "unresolved",
            vocab_state,
            f"no write target is a file the gate names (writes={joined})",
        )

    record_writes = sorted(
        base for base in writes if any(p.search(base) for p in patterns)
    )
    other_writes = sorted(set(writes) - set(record_writes))
    if other_writes:
        detail = (
            f"the mutation also writes non-record files: {','.join(other_writes)[:200]}"
        )
        if record_writes:
            detail += f" (records written: {','.join(record_writes)[:120]})"
        return "tree", vocab_state, detail
    return (
        "artefact-only",
        vocab_state,
        f"the ENTIRE write set is proxy records: {','.join(record_writes)[:200]}",
    )


def main(argv):
    here = os.path.dirname(os.path.abspath(__file__))
    parser = argparse.ArgumentParser(add_help=True)
    parser.add_argument("--gate", required=True)
    parser.add_argument("--mutation", required=True)
    parser.add_argument(
        "--vocab",
        default=os.path.join(here, "gate_mutation_class_artefact_vocab.txt"),
    )
    args = parser.parse_args(argv)

    hint, vocab_state, detail = classify_hint(args.gate, args.mutation, args.vocab)
    if hint not in _HINT_SET:  # defensive: the closed set is the contract
        hint = "unresolved"
    flat = " ".join(detail.split())
    sys.stdout.write(f"{hint}\t{vocab_state}\t{flat}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
