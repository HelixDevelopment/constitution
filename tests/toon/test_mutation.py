#!/usr/bin/env python3
"""test_mutation.py -- paired-mutation class (§1.1): every guarantee the suite claims must be killable.

Method (the house pattern used by the gate meta-tests): copy `toon_payload.py` into a scratch directory,
apply ONE textual mutation, then run the affected test suites against that copy via TOON_MODULE_DIR.
A mutant that SURVIVES (the suite still passes) means the suite does not actually assert that guarantee,
so the surviving mutant is a defect in the tests, reported as a failure.

Two controls make the result meaningful rather than decorative:
    * GOLDEN-GOOD: an UNMUTATED copy must pass every suite. Without this, a suite that always fails
      would "kill" every mutant for the wrong reason (§11.4.201(1) false-positive refusal).
    * SINGLE-OCCURRENCE: a mutation whose target text is not found exactly once is reported BLIND and
      fails the run, because a mutant that silently changed nothing proves nothing (§11.4.201(6)-(7)).

An EQUIVALENT mutant (no observable behaviour change on the tested shape space) is recorded as
EQUIVALENT with its measured justification instead of being scored as a survivor -- the same convention
the repository's gate meta-tests use.

Run: python3 -B tests/toon/test_mutation.py [--only M1,M2]    Exit 0 all killed | 1 survivor | 2 env
     or 77 with `SKIP reason=artifact_not_yet_built` when the official `toon_format` library is absent
     (the mutant driver is meaningless then: every member suite would SKIP, and a skipping member is
     NOT a kill -- counting it as one would turn a missing prerequisite into 13 false KILLED verdicts,
     the exact §11.4.201(1) trap this driver must not fall into).
"""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path

HERE = Path(__file__).resolve().parent
MODULE_SRC = HERE.parent.parent / "scripts" / "toon" / "toon_payload.py"

sys.path.insert(0, str(HERE))
from toon_testlib import SKIP_EXIT, require_encoder  # noqa: E402 - the path fix above must run first


@dataclass(frozen=True)
class Mutant:
    """One textual mutation of the module under test and the suites that must catch it."""

    ident: str
    what: str
    old: str
    new: str
    suites: tuple[str, ...]


MUTANTS: tuple[Mutant, ...] = (
    Mutant(
        "M1",
        "non-finite guard removed (NaN/Inf would be silently coerced to null by TOON host normalisation)",
        "        if not math.isfinite(value):",
        "        if False and not math.isfinite(value):",
        ("test_unit.py",),
    ),
    Mutant(
        "M2",
        "unpaired-surrogate guard neutered (surrogatepass would let an unencodable string through)",
        '        value.encode("utf-8", "strict")',
        '        value.encode("utf-8", "surrogatepass")',
        ("test_unit.py",),
    ),
    Mutant(
        "M3",
        "non-string-key guard removed (TOON/JSON would silently rename int keys)",
        "            if not isinstance(k, str):",
        "            if False and not isinstance(k, str):",
        ("test_unit.py",),
    ),
    Mutant(
        "M4",
        "unknown-type guard removed (tuples/sets/objects no longer refused by the gate)",
        '    raise ToonUnsupportedError("unsupported_type", path, type(value).__name__)',
        "    return",
        ("test_unit.py",),
    ),
    Mutant(
        "M5",
        "list recursion removed (a bad value nested in an array escapes the gate)",
        '            _guard(item, f"{path}[{i}]")',
        "            pass",
        ("test_unit.py",),
    ),
    Mutant(
        "M6",
        "JSON fallback removed (a refused shape raises instead of degrading the caller's prompt)",
        "        return _degrade(value, _reason_for(exc.code), exc)",
        "        raise",
        ("test_unit.py", "test_integration.py"),
    ),
    Mutant(
        "M7",
        "fallback emits NaN as invalid JSON instead of refusing",
        "ensure_ascii=False, allow_nan=False)",
        "ensure_ascii=False, allow_nan=True)",
        ("test_unit.py",),
    ),
    Mutant(
        "M8",
        "encoder replaced by compact JSON (a relabelled JSON blob must not pass as TOON)",
        "    text = toon.dumps(value, delimiter=_resolve_delimiter(delimiter))",
        "    text = to_json_compact(value)",
        ("test_unit.py",),
    ),
    Mutant(
        "M9",
        "decoder replaced by the identity (round-trip assertions must notice)",
        "    return toon.loads(text)",
        "    return text",
        ("test_unit.py",),
    ),
    Mutant(
        "M10",
        "fallback reason no longer mapped into the closed set (the record contract is enforced)",
        '    "roundtrip_mismatch": "roundtrip_mismatch",\n}',
        '    "roundtrip_mismatch": "roundtrip_mismatch",\n    "unsupported_type": "unsupported_type",\n}',
        ("test_unit.py",),
    ),
    Mutant(
        "M11",
        "delimiter argument ignored (tab/pipe silently encoded as comma)",
        '    if delimiter in DELIMITERS:\n        return DELIMITERS[delimiter]',
        "    if delimiter in DELIMITERS:\n        return ','",
        ("test_unit.py",),
    ),
    Mutant(
        "M12",
        "verification disabled (the runtime decode check no longer runs)",
        "    if verify:",
        "    if False and verify:",
        ("test_unit.py",),
    ),
)

#: Mutants that may legitimately survive because no test can distinguish them -- but only once an
#: EQUIVALENCE PROBE has MEASURED that the mutation changes no observable behaviour. The probe is not a
#: narrative: it runs the mutated module over the fuzz corpus and the real payloads with the check off
#: and requires every value to round-trip. A mutant whose probe finds a mismatch is NOT equivalent; it
#: is a survivor and is reported as a gap in the suites.
EQUIVALENCE_PROBES: dict[str, str] = {
    "M12": "toon_payload",
}

#: The probe. Run with TOON_MODULE_DIR pointing at the mutant: encodes with `verify=False` and compares.
PROBE_SOURCE = '''
import json, random, sys
sys.path.insert(0, sys.argv[1])
import toon_payload as T

sys.path.insert(0, sys.argv[2])
import importlib.util as u
spec = u.spec_from_file_location("probe_gen", sys.argv[2] + "/test_property.py")

rows = [json.loads(l) for l in open(sys.argv[3], encoding="utf-8").read().splitlines() if l.strip()][:100]
cases = [
    ("ledger-100", rows),
    ("keyed-uniform", {f"k{i}": {"a": i, "b": f"v{i}"} for i in range(20)}),
    ("nasty", {"v": ["a,b", "a\\tb", "a|b", "a: 1", "- x", "# c", "l1\\nl2", "", " lead"]}),
    ("deep", {"a": {"b": [1, {"c": None}]}}),
]

# A deterministic fuzz sweep, generated inline so the probe has no dependency on the suites' internals.
ALPHA = list("abz09 _-:#[]{}\\\"\\\\,|\\t\\n") + ["\\u00e9", "\\U0001f680"]
def scalar(rng):
    return rng.choice([None, True, False, rng.randint(-(2**60), 2**60), rng.uniform(-1e6, 1e6),
                       "".join(rng.choice(ALPHA) for _ in range(rng.choice([0,1,3,7])))])
def value(rng, d=0):
    if d >= 3 or rng.random() < 0.4:
        return scalar(rng)
    if rng.random() < 0.5:
        return [scalar(rng) for _ in range(rng.choice([0,1,2,5]))]
    return {("".join(rng.choice(ALPHA) for _ in range(3)) or f"k{i}"): value(rng, d+1)
            for i in range(rng.choice([0,1,2,3]))}
for seed in range(1000, 1200):
    cases.append((f"fuzz-{seed}", value(random.Random(seed))))

bad = 0
for name, val in cases:
    try:
        text = T.to_toon(val, verify=False)
        back = T.from_toon(text)
    except Exception as exc:
        print(f"PROBE-FAIL {name}: {type(exc).__name__}: {exc}")
        bad += 1
        continue
    if back != val:
        print(f"PROBE-MISMATCH {name}")
        bad += 1
print(f"EQUIVALENCE: {'PROVEN' if bad == 0 else 'REFUTED'} over {len(cases)} values ({bad} differences)")
sys.exit(0 if bad == 0 else 1)
'''


def run_suite(suite: str, module_dir: Path | None) -> subprocess.CompletedProcess:
    env = dict(os.environ)
    env.pop("TOON_MODULE_DIR", None)
    if module_dir is not None:
        env["TOON_MODULE_DIR"] = str(module_dir)
    return subprocess.run(
        [sys.executable, "-B", str(HERE / suite)],
        capture_output=True,
        text=True,
        timeout=600,
        env=env,
        cwd=str(HERE),
    check=False, )


def run_probe(module_dir: Path, scratch: Path, ledger: Path) -> subprocess.CompletedProcess:
    """Measure whether the mutation changes observable behaviour (see EQUIVALENCE_PROBES)."""
    probe = scratch / "probe.py"
    probe.write_text(PROBE_SOURCE, encoding="utf-8")
    env = dict(os.environ)
    env["TOON_MODULE_DIR"] = str(module_dir)
    return subprocess.run(
        [sys.executable, "-B", str(probe), str(module_dir), str(HERE), str(ledger)],
        capture_output=True,
        text=True,
        timeout=600,
        env=env,
        cwd=str(HERE),
    check=False, )


def main(argv: list[str]) -> int:
    if not MODULE_SRC.exists():
        print(f"META: module under test missing: {MODULE_SRC}", file=sys.stderr)
        return 2
    require_encoder("mutation")  # absent toon_format => SKIP, never a run of mutants that cannot be judged
    only: set[str] | None = None
    if "--only" in argv:
        only = {m.strip() for m in argv[argv.index("--only") + 1].split(",") if m.strip()}

    source = MODULE_SRC.read_text(encoding="utf-8")
    ledger = HERE.parent.parent / "docs" / "findings" / "zero_findings_ledger.jsonl"
    scratch = Path(tempfile.mkdtemp(prefix="toon_mut."))
    failures: list[str] = []
    survivors: list[str] = []
    try:
        # -- golden-good control: an untouched copy must pass ---------------------------------------
        baseline = scratch / "baseline"
        baseline.mkdir()
        (baseline / "toon_payload.py").write_text(source, encoding="utf-8")
        for suite in sorted({s for m in MUTANTS for s in m.suites}):
            res = run_suite(suite, baseline)
            status = "PASS" if res.returncode == 0 else f"FAIL rc={res.returncode}"
            print(f"GOLDEN-GOOD {suite}: {status}")
            if res.returncode != 0:
                failures.append(f"golden-good:{suite}")
                print((res.stdout + res.stderr)[-800:], file=sys.stderr)

        # -- mutants --------------------------------------------------------------------------------
        for mutant in MUTANTS:
            if only and mutant.ident not in only:
                continue
            occurrences = source.count(mutant.old)
            if occurrences != 1:
                print(f"{mutant.ident}: BLIND -- target text occurs {occurrences}x (want 1)")
                failures.append(f"{mutant.ident}:blind")
                continue
            mdir = scratch / mutant.ident
            mdir.mkdir()
            (mdir / "toon_payload.py").write_text(
                source.replace(mutant.old, mutant.new, 1), encoding="utf-8"
            )
            killed_by: list[str] = []
            for suite in mutant.suites:
                res = run_suite(suite, mdir)
                if res.returncode == SKIP_EXIT:
                    # A member that SKIPPED judged nothing, so it cannot be evidence that the mutant was
                    # caught. Refuse the whole run rather than score a false KILLED (§11.4.201(1)).
                    print(
                        f"META: suite {suite} exited {SKIP_EXIT} (SKIP) against {mutant.ident}; a "
                        "skipping member proves nothing about the mutant -- refusing to score it",
                        file=sys.stderr,
                    )
                    failures.append(f"{mutant.ident}:member-skipped:{suite}")
                    continue
                if res.returncode != 0:
                    killed_by.append(suite)
            if killed_by:
                print(f"{mutant.ident}: KILLED by {', '.join(killed_by)} -- {mutant.what}")
            elif mutant.ident in EQUIVALENCE_PROBES:
                probe = run_probe(mdir, scratch, ledger)
                tail = (probe.stdout + probe.stderr).strip().splitlines()
                detail = tail[-1] if tail else f"probe rc={probe.returncode}"
                if probe.returncode == 0:
                    print(f"{mutant.ident}: EQUIVALENT (measured) -- {mutant.what}\n      {detail}")
                else:
                    print(
                        f"{mutant.ident}: SURVIVED -- {mutant.what}\n      "
                        f"the mutation DOES change behaviour ({detail}); the suites failed to catch it"
                    )
                    survivors.append(mutant.ident)
            else:
                print(f"{mutant.ident}: SURVIVED -- {mutant.what}")
                survivors.append(mutant.ident)
    finally:
        shutil.rmtree(scratch, ignore_errors=True)

    total = len([m for m in MUTANTS if not only or m.ident in only])
    print(
        f"mutation: PASS {total - len(survivors) - len(failures)} FAIL "
        f"{len(survivors) + len(failures)} of {total}"
    )
    for f in failures:
        print(f"FAIL mutation: {f}")
    for s in survivors:
        print(f"FAIL mutation: {s} survived")
    return 0 if not failures and not survivors else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
