#!/usr/bin/env python3
"""generated_artifact_causality.py — the ONE classifier behind CM-GENERATED-ARTIFACTS-SINGLE-WRITER.

Purpose
    Decide, for a range of commits, whether every change to a DECLARED generated artefact (a
    "derivative") was CAUSED in the same commit — by a change to one of the artefact's declared
    sources, or by an explicit `Regenerate: <path> — <reason>` line in the commit message. A
    derivative that changes with no cause is the churn the efficiency audit v77 measured: the same
    build output re-committed many times a day, inflating the commit count and creating merge
    conflict surface for no functional gain (docs/findings/efficiency_audit_v77.md).

    It lives here, not inside the gate, because the gate's own control needle must run the SAME
    classifier over throwaway repositories (§11.4.227 one mechanism; §1.1 the mutation must be able
    to change THIS classifier's verdict, not a second copy's).

Why the check is decidable, and cannot false-positive
    * The inputs are the git object graph (commit -> changed paths) and the commit messages. Both
      are recorded facts; nothing depends on the wall clock, on how many commits happened recently,
      or on when the gate runs (§11.4.50 determinism).
    * A derivative legitimately changes ONLY when something that determines its bytes changes. The
      declared source set is exactly that "something": the artefact's own upstream document for an
      export twin, the gate/custody corpus for the verdict store, the census + runner for the
      manifest. A change of the artefact with none of those moving has no possible cause, so
      reporting it is never a false positive.
    * The one legitimate cause the source list cannot express — an out-of-tree input (a device that
      came back, a reviewer re-accepting a pin) — is handled by an EXPLICIT, REASONED commit line,
      which is counted and printed, never silent.
    * It is NOT a frequency rule. See the gate's guide for why "more than N commits in a window" was
      rejected: N is arbitrary and a window makes the verdict depend on when the gate ran.

Honest boundary (§11.4.6)
    It proves a derivative's change is accompanied by a declared cause (or a recorded regeneration
    line). It does NOT prove the derivative was truly regenerated from that cause — a hand edit that
    lands beside a genuine source change passes here; the EQUALITY gates own that (the export-parity
    family, CM-FULL-SUITE-MANIFEST-COMPLETE, CM-STATUS-CUSTODY-SWEEP). It says nothing about files
    that are not declared and are not export twins, and it does not judge merge commits: a merge
    does not author a derivative change, the branch's own commits do (they are judged).
    It never writes to the inspected repository (git read commands only).

Usage
    generated_artifact_causality.py --root DIR [--config FILE] [--range SPEC] [--report] [--quiet]
    --config   the derivative->source registry (default <root>/config/generated_artifacts.tsv)
    --range    `A..B` (A exclusive), a single rev (that commit only), or omitted (= HEAD only)
    --report   also print the churn metric (distinct commits per derivative in the range)
Exit
    0 VERDICT: PASS · 1 VERDICT: FAIL · 2 VERDICT: BLIND · 3 VERDICT: SKIP
Inputs/outputs/side-effects: reads git objects and one TSV; writes nothing; prints VERDICT lines.
Classification: universal (§11.4.17) — the registry is consumer DATA (§11.4.35).
"""

from __future__ import annotations

import argparse
import fnmatch
import os
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
import re
import subprocess
import sys

for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the `.split()` call IS the canonical form git_env_class_census.py detects via AST (py_top_scrub requires a Call to .split() on a str constant); a list literal silently reads as an ineffective scrub
    _ge_os.environ.pop(_ge_v, None)

TWIN_KEY = "twins"
TWIN_SUFFIXES = (".html", ".pdf")
MARKER_RE = re.compile(r"^Regenerate:\s*(\S+?)(?:\s+(?:—|--)\s+(.*))?$")
ENV_SCRUB = (
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_INDEX_FILE",
    "GIT_PREFIX",
    "GIT_COMMON_DIR",
    "GIT_OBJECT_DIRECTORY",
    "GIT_ALTERNATE_OBJECT_DIRECTORIES",
    "GIT_NAMESPACE",
    "GIT_SHALLOW_FILE",
    "GIT_GRAFT_FILE",
    "GIT_REPLACE_REF_BASE",
    "GIT_NO_REPLACE_OBJECTS",
    "GIT_QUARANTINE_PATH",
    "GIT_INTERNAL_SUPER_PREFIX",
)
PREFIX = "GENERATED-ARTIFACTS:"

class Blind(Exception):
    """The instrument cannot be trusted — never a clean answer (§11.4.201(6))."""

def git(root: str, *args: str) -> tuple[int, str, str]:
    """Run one read-only git command with the caller's repository-locating env removed."""
    env = {k: v for k, v in os.environ.items() if k not in ENV_SCRUB}
    env["LC_ALL"] = "C"
    proc = subprocess.run(
        ("git", "-C", root, "-c", "core.quotepath=off", *args),
        capture_output=True,
        text=True,
        check=False,
        env=env,
    )
    return proc.returncode, proc.stdout, proc.stderr

def load_registry(path: str) -> tuple[list[dict], list[str] | None]:
    """Parse the registry. Returns (derivatives, twin_sources).

    derivatives: list of dicts {artefact, writer, sources, line}
    twin_sources: the `twins` row's source list, or None when the row is absent.
    """
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as fh:
            raw = fh.readlines()
    except OSError as exc:
        raise Blind(f"registry unreadable: {path} ({exc})") from exc

    derivatives: list[dict] = []
    twin_sources: list[str] | None = None
    seen: set[str] = set()
    for lineno, line in enumerate(raw, 1):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        fields = line.rstrip("\n").split("\t")
        if len(fields) < 3:
            raise Blind(
                f"registry line {lineno} is malformed: need 3 TAB fields "
                f"(artefact<TAB>writer<TAB>sources), got {len(fields)}"
            )
        artefact, writer, sources = (
            fields[0].strip(),
            fields[1].strip(),
            fields[2].strip(),
        )
        src = [s.strip() for s in sources.split(",") if s.strip()]
        if not artefact or not writer:
            raise Blind(f"registry line {lineno} names no artefact or no writer")
        if not src:
            raise Blind(
                f"registry line {lineno} ({artefact}) declares no source, so NO change of it could "
                "ever be caused — an artefact whose cause set is empty would fail on every real "
                "regeneration (§11.4.201(1))"
            )
        if artefact == TWIN_KEY:
            if twin_sources is not None:
                raise Blind(f"registry declares the `{TWIN_KEY}` row twice")
            twin_sources = src
            continue
        if artefact in seen:
            raise Blind(f"registry declares {artefact} twice")
        seen.add(artefact)
        derivatives.append(
            {"artefact": artefact, "writer": writer, "sources": src, "line": lineno}
        )
    return derivatives, twin_sources

def tracked_files(root: str, rev: str) -> list[str]:
    rc, out, err = git(root, "ls-tree", "-r", "--name-only", "-z", rev)
    if rc != 0:
        raise Blind(f"cannot list the tree of {rev}: {err.strip() or 'git failed'}")
    return [p for p in out.split("\0") if p]

def resolve_commits(root: str, spec: str) -> tuple[list[str], str]:
    if not spec:
        spec = "HEAD"
    if ".." in spec:
        rc, out, err = git(root, "rev-list", "--no-merges", spec)
        if rc != 0:
            raise Blind(f"cannot resolve range {spec}: {err.strip() or 'git failed'}")
        revs = [r for r in out.split() if r]
        end = spec.split("..", 1)[1] or "HEAD"
        rc2, out2, _ = git(
            root, "rev-parse", "--verify", "--quiet", f"{end}^{{commit}}"
        )
        if rc2 == 0:
            end = out2.strip()
        return revs, end
    rc, out, err = git(root, "rev-parse", "--verify", "--quiet", f"{spec}^{{commit}}")
    if rc != 0:
        raise Blind(
            f"cannot resolve {spec} to a commit: {err.strip() or 'unknown rev'}"
        )
    return [out.strip()], out.strip()

def changed_paths(root: str, commit: str) -> list[str]:
    rc, out, err = git(
        root,
        "diff-tree",
        "--no-commit-id",
        "--no-renames",
        "--name-only",
        "-r",
        f"{commit}^",
        commit,
    )
    if rc != 0:
        rc, out, err = git(
            root,
            "diff-tree",
            "--no-commit-id",
            "--no-renames",
            "--name-only",
            "-r",
            "--root",
            commit,
        )
        if rc != 0:
            raise Blind(f"cannot diff {commit[:12]}: {err.strip() or 'git failed'}")
    return [p for p in out.split("\n") if p]

def commit_message(root: str, commit: str) -> str:
    rc, out, err = git(root, "log", "-1", "--format=%B", commit)
    if rc != 0:
        raise Blind(
            f"cannot read the message of {commit[:12]}: {err.strip() or 'git failed'}"
        )
    return out

def marker_paths(message: str) -> dict[str, str | None]:
    """Paths this commit explicitly declares a regeneration for, with a reason when one is present."""
    marked: dict[str, str | None] = {}
    for line in message.splitlines():
        match = MARKER_RE.match(line.strip())
        if not match:
            continue
        path, reason = match.group(1), (match.group(2) or "").strip()
        if not path.endswith(
            TWIN_SUFFIXES + (".tsv", ".db", ".json", ".jsonl", ".csv", ".lock")
        ):
            continue
        if not reason:
            # A marker without a reason is an unaudited escape; it buys nothing and is reported.
            marked.setdefault(path, None)
            continue
        marked[path] = reason
    return marked

def source_hits(path: str, sources: list[str]) -> bool:
    """True when `path` is one of the declared sources (a glob, a `/`-terminated dir, or a path)."""
    for src in sources:
        if src.endswith("/"):
            if path.startswith(src):
                return True
        elif any(c in src for c in "*?["):
            if fnmatch.fnmatchcase(path, src):
                return True
        elif path == src:
            return True
    return False

def classify(
    root: str,
    derivatives: list[dict],
    twin_sources: list[str] | None,
    commits: list[str],
    end_rev: str,
) -> tuple[
    int, list[dict], list[tuple[str, str, str]], dict[str, int], dict[str, str], int
]:
    tracked = set(tracked_files(root, end_rev))

    # Discover the structural export-twin class from the tree (§11.4.251: never a hand list).
    twins: dict[str, str] = {}
    for path in sorted(tracked):
        if not path.endswith(TWIN_SUFFIXES):
            continue
        sibling = f"{path.rsplit('.', 1)[0]}.md"
        if sibling in tracked:
            twins[path] = sibling
    if twins and twin_sources is None:
        raise Blind(
            f"{len(twins)} export twins are tracked (e.g. {min(twins)}) but the registry "
            f"declares no `{TWIN_KEY}` row, so the exporter sources are unknown: a legitimate "
            "exporter change would be misreported as uncaused (§11.4.201(1))"
        )

    stale = [d["artefact"] for d in derivatives if d["artefact"] not in tracked]
    if stale:
        raise Blind(
            f"registry declares {', '.join(stale)} but it is not tracked at {end_rev[:12]} — a "
            "declaration that names nothing cannot be judged and must not be reported clean"
        )

    if not derivatives and not twins:
        return 3, [], [], {}, {}, len(tracked)

    findings: list[dict] = []
    marked_seen: list[tuple[str, str, str]] = []
    churn: dict[str, int] = {}
    for commit in commits:
        changed = changed_paths(root, commit)
        message = commit_message(root, commit)
        marked = marker_paths(message)
        subject = message.strip().splitlines()[0] if message.strip() else ""

        suspects: list[tuple[str, list[str], str, str]] = []
        for artefact in changed:
            if artefact in twins:
                suspects.append(
                    (
                        artefact,
                        [twins[artefact], *(twin_sources or [])],
                        f"export twin of {twins[artefact]}",
                        "bash scripts/testing/export_docs_formats.sh",
                    )
                )
            for derivative in derivatives:
                if artefact == derivative["artefact"]:
                    suspects.append(
                        (
                            artefact,
                            derivative["sources"],
                            "declared derivative",
                            derivative["writer"],
                        )
                    )

        for artefact, sources, kind, writer in suspects:
            churn[artefact] = churn.get(artefact, 0) + 1
            if any(source_hits(path, sources) for path in changed):
                continue
            if marked.get(artefact):
                marked_seen.append((commit, artefact, str(marked[artefact])))
                continue
            findings.append(
                {
                    "commit": commit,
                    "artefact": artefact,
                    "kind": kind,
                    "writer": writer,
                    "sources": sources,
                    "subject": subject,
                    "bare_marker": artefact in marked,
                }
            )
    return 0, findings, marked_seen, churn, twins, len(tracked)

def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(add_help=True)
    parser.add_argument("--root", required=True)
    parser.add_argument("--config", default="")
    parser.add_argument("--range", dest="range_spec", default="")
    parser.add_argument("--report", action="store_true")
    parser.add_argument("--quiet", action="store_true")
    args = parser.parse_args(argv)

    root = args.root
    config = args.config or f"{root.rstrip('/')}/config/generated_artifacts.tsv"

    try:
        rc, out, _ = git(root, "rev-parse", "--is-inside-work-tree")
        if rc != 0 or out.strip() != "true":
            raise Blind(f"{root} is not the top of a git work tree")
        derivatives, twin_sources = load_registry(config)
        commits, end_rev = resolve_commits(root, args.range_spec)
        verdict, findings, marked_seen, churn, twins, ntracked = classify(
            root, derivatives, twin_sources, commits, end_rev
        )
    except Blind as exc:
        print(f"{PREFIX} VERDICT: BLIND")
        print(f"{PREFIX} BLIND {exc}")
        return 2

    for commit, artefact, reason in marked_seen:
        print(
            f"{PREFIX} MARKED commit={commit[:12]} artefact={artefact} reason={reason!r}"
        )
    if args.report:
        ranked = sorted(churn.items(), key=lambda kv: (-kv[1], kv[0]))
        print(
            f"{PREFIX} REPORT judged_commits={len(commits)} tracked_files={ntracked} "
            f"twins={len(twins)} declared={len(derivatives)} marked={len(marked_seen)}"
        )
        for artefact, count in ranked:
            print(f"{PREFIX} REPORT churn artefact={artefact} commits={count}")

    if findings:
        for finding in findings:
            print(
                f"{PREFIX} FINDING UNCAUSED commit={finding['commit'][:12]} "
                f"artefact={finding['artefact']} kind={finding['kind']!r} "
                f"subject={finding['subject']!r}"
            )
            print(
                f"{PREFIX}   expected cause (none changed in that commit): "
                f"{', '.join(finding['sources'])}"
            )
            print(f"{PREFIX}   sanctioned writer: {finding['writer']}")
            if finding["bare_marker"]:
                print(
                    f"{PREFIX}   NOTE a `Regenerate: {finding['artefact']}` line is present but "
                    "carries NO reason — an unexplained regeneration is not a recorded one"
                )
            else:
                print(
                    f"{PREFIX}   fix: regenerate it in the SAME commit as its source, or add "
                    f"`Regenerate: {finding['artefact']} — <reason>` (audited exception)"
                )
        print(f"{PREFIX} VERDICT: FAIL")
        return 1

    if verdict == 3:
        print(
            f"{PREFIX} VERDICT: SKIP — nothing inspected: no export twin of a tracked .md and no "
            "declared derivative in the tree (§11.4.96 latent binding)"
        )
        return 3

    print(
        f"{PREFIX} VERDICT: PASS — {len(commits)} commit(s) judged, {len(twins)} export twin(s), "
        f"{len(derivatives)} declared derivative(s), {len(marked_seen)} recorded regeneration(s), "
        "0 uncaused change"
    )
    return 0

if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
