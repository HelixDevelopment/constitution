#!/usr/bin/env python3
"""Generate an EXHAUSTIVE change log for one release tag from git history.

Why this exists: the v73.7 release shipped with a 49-byte "log" — a heading and nothing else — and
`docs/changelogs/` (the directory §11.4.41 names for `<tag>.md`) was empty. A release log written by hand
from memory is a §11.4.6 bluff risk; one derived from the commit range is verifiable, complete and can be
re-derived by anyone. So the log is GENERATED, never typed.

Usage:
    release_changelog.py <repo> <tag> [--out-dir DIR] [--print]
        --out-dir DIR   write <DIR>/<tag>.md (created if absent)
        --print         write to stdout (default when --out-dir is absent)

What is emitted (all of it derived from git, none of it invented):
    * the tag, its commit, its date and the previous tag in the same version line (the tag's text before
      its first digit, matched with `git describe --match`; a tag with no digit is not scoped);
    * totals: commits in the range, files changed, insertions, deletions;
    * commits grouped by conventional-commit type, each with its short hash and subject;
    * an EXHAUSTIVE appendix listing every commit in range (subject + short hash + author date);
    * a Verification section naming the exact commands used, so the document can be re-checked.

Exit: 0 written, 1 nothing to do (tag absent), 2 usage/git error.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import os
import re
import subprocess
import sys

GROUPS = [
    ("feat", "Features"),
    ("fix", "Fixes"),
    ("perf", "Performance"),
    ("refactor", "Refactoring"),
    ("docs", "Documentation"),
    ("test", "Tests"),
    ("build", "Build"),
    ("ci", "CI"),
    ("chore", "Chores and maintenance"),
    ("style", "Style"),
    ("revert", "Reverts"),
]
FALLBACK = "Other changes"

CONVENTIONAL = re.compile(r"^(?P<type>[a-zA-Z]+)(?:\((?P<scope>[^)]*)\))?!?:\s*(?P<rest>.*)$")


def git(repo, *args, check=True):
    proc = subprocess.run(["git", "-C", repo, *args], capture_output=True, text=True)
    if check and proc.returncode != 0:
        raise RuntimeError(f"git {' '.join(args)} failed: {proc.stderr.strip()}")
    return proc.stdout


def tag_exists(repo, tag):
    return git(repo, "rev-parse", "-q", "--verify", f"refs/tags/{tag}", check=False).strip() != ""


def _glob_escape(text):
    """Escape the wildmatch metacharacters of git's --match pattern."""
    return re.sub(r"([\\*?\[])", r"\\\1", text)


def _line_match(tag):
    """`--match` arguments restricting `describe` to the tag's own release line.

    The line is the text of the tag before its first digit (`helixconstitution-v` for
    `helixconstitution-v74-pre-2`). Without it any nearer ancestor tag (a `backup/*` snapshot, another
    project's prefix) was named the previous release (review O-3, CON-PENDING-V74-PRE-N). A tag with no digit has no
    version line and keeps the unscoped lookup.
    """
    m = re.match(r"^([^0-9]*)[0-9]", tag)
    if not m:
        return []
    return ["--match", _glob_escape(m.group(1)) + "[0-9]*"]


def previous_tag(repo, end, tag):
    """The nearest ancestor tag of the same release line that is not the tag being documented.

    When documenting a tag from HEAD *after* the tag was created, `describe <end>^` resolves to that very
    tag, which yields a one-commit "release". Step back past it (measured 2026-12-04: v73.8's log claimed
    "previous release: v73.8" and a range of 1 commit).
    """
    match = _line_match(tag)
    out = git(repo, "describe", "--abbrev=0", "--tags", *match, f"{end}^", check=False).strip()
    if out and out == tag:
        out = git(repo, "describe", "--abbrev=0", "--tags", *match, f"{out}^", check=False).strip()
    return out or None


def parse_commits(repo, rng):
    """[(hash, subject, body, iso_date)] for the range, newest first."""
    fmt = "%H%x1f%s%x1f%b%x1f%aI%x1e"
    raw = git(repo, "log", f"--format={fmt}", rng, check=False)
    out = []
    for rec in raw.split("\x1e"):
        rec = rec.strip("\n")
        if not rec.strip():
            continue
        parts = rec.split("\x1f")
        if len(parts) < 4:
            continue
        out.append((parts[0].strip(), parts[1].strip(), parts[2].strip(), parts[3].strip()))
    return out


def classify(subject):
    m = CONVENTIONAL.match(subject)
    if not m:
        return FALLBACK, subject
    kind = m.group("type").lower()
    scope = m.group("scope")
    rest = m.group("rest").strip() or subject
    for key, _ in GROUPS:
        if kind == key:
            return key, (f"**{scope}**: {rest}" if scope else rest)
    return FALLBACK, subject


def build(repo, tag, rev=None):
    end = rev or tag
    commit = git(repo, "rev-parse", f"{end}^{{commit}}").strip()
    date = git(repo, "log", "-1", "--format=%aI", end).strip()
    prev = previous_tag(repo, end, tag)
    rng = f"{prev}..{end}" if prev else end
    commits = parse_commits(repo, rng)
    stat = git(repo, "diff", "--shortstat", f"{prev}..{tag}" if prev else f"{tag}^!", check=False).strip()

    grouped = {}
    for sha, subject, _body, when in commits:
        key, text = classify(subject)
        grouped.setdefault(key, []).append((sha, text, subject, when))

    tag_clean = tag.replace("/", "_")
    lines = []
    lines.append(f"# Release log — {tag}")
    lines.append("")
    lines.append("**Revision:** 1")
    lines.append(f"**Last modified:** {date}")
    lines.append("")
    lines.append("> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.")
    lines.append("")
    lines.append("| Field | Value |")
    lines.append("| --- | --- |")
    lines.append(f"| Version | `{tag}` |")
    lines.append(f"| Commit | `{commit}` |")
    lines.append(f"| Date | {date} |")
    lines.append(f"| Previous release | {'`' + prev + '`' if prev else 'none (first release in this line)'} |")
    lines.append(f"| Commits in range | {len(commits)} |")
    if stat:
        lines.append(f"| Footprint | {stat} |")
    if rev and rev != tag:
        lines.append(f"| Generated from | `{rev}` (the tag did not exist yet at generation time) |")
    lines.append("")

    if not commits:
        lines.append("_No commits between the previous release and this tag._")
        lines.append("")
    else:
        lines.append("## Changes by type")
        lines.append("")
        for key, title in GROUPS:
            if key not in grouped:
                continue
            lines.append(f"### {title} ({len(grouped[key])})")
            lines.append("")
            for sha, text, _subj, _when in grouped[key]:
                lines.append(f"- {text} (`{sha[:10]}`)")
            lines.append("")
        if FALLBACK in grouped:
            lines.append(f"### {FALLBACK} ({len(grouped[FALLBACK])})")
            lines.append("")
            for sha, text, _subj, _when in grouped[FALLBACK]:
                lines.append(f"- {text} (`{sha[:10]}`)")
            lines.append("")

        lines.append(f"## Full commit list ({len(commits)} commits, newest first)")
        lines.append("")
        lines.append("| Commit | Date | Subject |")
        lines.append("| --- | --- | --- |")
        for sha, subject, _body, when in commits:
            safe = subject.replace("|", "\\|")
            lines.append(f"| `{sha[:10]}` | {when[:10]} | {safe} |")
        lines.append("")

    lines.append("## Verification")
    lines.append("")
    lines.append("Every figure above is reproducible with:")
    lines.append("")
    lines.append("```bash")
    lines.append(f"git rev-parse {tag}^{{commit}}")
    if prev:
        lines.append(f"git log --oneline {prev}..{tag} | wc -l")
        lines.append(f"git diff --shortstat {prev}..{tag}")
    else:
        lines.append(f"git log --oneline {tag}")
        lines.append(f"git diff --shortstat {tag}^!")
    lines.append(f"python3 scripts/release/release_changelog.py . {tag} --print | diff - docs/changelogs/{tag_clean}.md")
    lines.append("```")
    lines.append("")
    return "\n".join(lines)


def main(argv):
    if len(argv) < 3:
        print(__doc__, file=sys.stderr)
        return 2
    repo, tag = argv[1], argv[2]
    out_dir = None
    to_stdout = False
    rev = None
    i = 3
    while i < len(argv):
        if argv[i] == "--out-dir" and i + 1 < len(argv):
            out_dir = argv[i + 1]
            i += 2
        elif argv[i] == "--rev" and i + 1 < len(argv):
            rev = argv[i + 1]
            i += 2
        elif argv[i] == "--print":
            to_stdout = True
            i += 1
        else:
            print(f"release_changelog: unknown argument {argv[i]!r}", file=sys.stderr)
            return 2
    if not os.path.isdir(repo):
        print(f"release_changelog: not a directory: {repo}", file=sys.stderr)
        return 2
    try:
        if not tag_exists(repo, tag) and not rev:
            print(f"release_changelog: no such tag: {tag} (pass --rev to document a commit before the tag exists)", file=sys.stderr)
            return 1
        body = build(repo, tag, rev)
    except RuntimeError as exc:
        print(f"release_changelog: {exc}", file=sys.stderr)
        return 2

    if out_dir:
        if ".." in out_dir.split(os.sep):
            print(f"release_changelog: refusing an out-dir containing '..': {out_dir}", file=sys.stderr)
            return 2
        path = os.path.join(out_dir, tag.replace("/", "_") + ".md")
        try:
            os.makedirs(out_dir, exist_ok=True)
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(body)
        except OSError as exc:
            print(f"release_changelog: cannot write {path}: {exc}", file=sys.stderr)
            return 2
        if not to_stdout:
            print(path)
            return 0
    sys.stdout.write(body)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
