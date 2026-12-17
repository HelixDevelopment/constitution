#!/usr/bin/env python3
"""Purpose:  The decoupled engine behind the "Ask DeepWiki" README badge — a VERIFIED indexing oracle plus an
           idempotent, byte-conservative README writer. It answers one question ("is this project, or one of its
           declared upstreams, genuinely indexed on DeepWiki?") and, only on a VERIFIED POSITIVE, puts this
           Markdown badge in the project's README:

               [![Ask DeepWiki](https://img.shields.io/badge/Ask-DeepWiki-6E4AFF)](https://deepwiki.com/<owner>/<repo>)

           The IMAGE is shields.io and the LINK is the project's own DeepWiki URL. The image is deliberately NOT
           `https://deepwiki.com/badge.svg`: that URL is not an image endpoint (measured 2026-12-04 — HTTP 429
           text/html, a bot-protection page) and using it is the exact defect that produced a broken picture on
           this repository's own README and that `scripts/testing/verify_readme_badge_images.sh` exists to catch.

           THE ORACLE, and why it is the MCP endpoint. The DeepWiki web UI cannot answer this question: measured
           2026-12-04, `https://deepwiki.com/<owner>/<repo>` answers HTTP 429 `Vercel Security Checkpoint` for an
           indexed repository, an unindexed one and a fabricated one alike, and two requests for the SAME url
           return different bytes (per-request challenge-script randomisation, not repository state). It is blind.
           The MCP endpoint `https://mcp.deepwiki.com/mcp` is the real oracle: one JSON-RPC `tools/call` of
           `read_wiki_structure` with `{"repoName": "<owner>/<repo>"}`, unauthenticated and stateless.

           THE CONTRACT WAS MEASURED, NOT INVENTED (serverInfo DeepWiki 4.0.2, 2026-12-04). Its shape:
             * The response is Server-Sent Events: `event: message` then `data: <one line of JSON>`, HTTP 200.
             * `Accept` MUST list BOTH `application/json` and `text/event-stream`; anything else answers 406.
             * INDEXED     -> result.isError == false AND result.structuredContent present AND the prose starts
                              `Available pages for <repo>:`.
             * NOT INDEXED -> result.isError == true AND structuredContent ABSENT AND the prose starts
                              `Error fetching wiki for <repo>: Repository not found.`
             * Everything else is CANNOT_DETERMINE.

           WHERE THIS CONTRACT IS WEAK, STATED HONESTLY (§11.4.6). The INDEXED-versus-anything discriminator is
           STRUCTURAL (`isError` plus `structuredContent` presence) and is solid. The NOT-INDEXED-versus-MALFORMED
           discriminator is PROSE ONLY — both are `isError: true` with no `structuredContent`; the only difference
           is the message text. Therefore unknown prose is classified CANNOT_DETERMINE, never NOT_INDEXED: a
           wording change on the far side degrades to "withhold the badge and say so", never to a silently wrong
           negative. This is the §11.4.201/§11.4.273 rule that a null needs a control before it means "absent".

           TWO CONSEQUENCES OF THE MEASUREMENT THAT SHAPE THE CODE:
             1. A three-segment identifier such as `a/b/c` is accepted by the server as a host-qualified
                custom-domain form and answers the NOT-INDEXED prose. It is therefore rejected LOCALLY by a
                strict `owner/repo` pattern so it can never become a false negative; a malformed identifier
                never reaches the network at all.
             2. `Repository not found` conflates "not indexed", "not visible to DeepWiki" and "misspelled".
                The engine records the VERBATIM tool message as evidence and never asserts which of those it was.

Usage:    python3 deepwiki.py detect <owner/repo> [--mcp-url URL] [--timeout S] [--control OWNER/REPO]
                                     [--no-control] [--json]
          python3 deepwiki.py sync   [--root DIR] [--readme PATH] [--repo OWNER/REPO] [--offline] [--dry-run]
                                     [--timeout S] [--mcp-url URL] [--control OWNER/REPO] [--no-control]
                                     [--max-probes N] [--lock-wait S] [--strict] [--quiet]
          python3 deepwiki.py candidates [--root DIR]
          python3 deepwiki.py badge <owner/repo>
          (`scripts/deepwiki/deepwiki.sh` is the thin shell front end; prefer it in wiring.)

          detect EXIT CODES (the detection contract):
             0 INDEXED             index present — safe to render the badge
             1 NOT_INDEXED         DeepWiki answered "Repository not found" — withhold the badge
             2 CANNOT_DETERMINE    transport/protocol/unknown shape OR a blind control needle — withhold the
                                   badge and flag it; NEVER treated as 1
             3 INVALID_IDENTIFIER  local precondition failed; no call was made
            64 usage error

          sync EXIT CODES (a DIFFERENT contract — sync must never break a caller):
             0 the verdict was reached and emitted (PASS, SKIP, CANNOT-DETERMINE, DEFERRED, DRY-RUN)
             1 only with `--strict`, when the verdict was not PASS (opt-in; never used by hook wiring)
            64 usage error
          A transient DeepWiki outage therefore NEVER fails a build, and NEVER removes an existing badge.

Inputs:   `<root>/README.md`; `<root>/.git/config` (remote URLs); `<root>/upstreams/*.sh` and
          `<root>/Upstreams/*.sh` (`UPSTREAMABLE_REPOSITORY`, `UPSTREAMABLE_PRIMARY`); the OPTIONAL consumer DATA
          file `<root>/config/deepwiki_badge.conf` (`repo`, `extra_repos`, `control_repo`, `mcp_url`, `timeout`,
          `max_probes`); environment fallbacks `DEEPWIKI_MCP_URL`, `DEEPWIKI_CONTROL_REPO`, `DEEPWIKI_TIMEOUT`
Outputs:  one machine-readable verdict line per run, key=value with values containing whitespace quoted:
              DEEPWIKI_SYNC verdict=PASS repo=acme/widget badge=https://deepwiki.com/acme/widget action=noop
              DEEPWIKI_SYNC verdict=SKIP reason=topology_unsupported detail="..." probes=2
              DEEPWIKI_DETECT state=INDEXED repo=acme/widget exit=0 http=200
Side-effects: on a VERIFIED POSITIVE only, one README.md line inserted or corrected (atomic temp-then-rename,
          byte-identical no-op when already correct); a lock file under the system temp directory. No other file
          is created or modified. Network: one bounded HTTPS POST per probed candidate, plus one control probe
          when the outcome would otherwise be a negative.
Dependencies: python3 >= 3.10, standard library only (the `X | None` annotations and builtin generics require it).
Cross-references: docs/scripts/deepwiki_py.md, docs/guides/deepwiki_badge.md, scripts/deepwiki/deepwiki.sh,
          scripts/testing/verify_readme_badge_images.sh, scripts/sync/verify_upstream_parity.sh (whose URL
          normaliser and upstream-union contract this module follows), config/badge_image_hosts.list,
          §11.4.6, §11.4.18, §11.4.28, §11.4.50, §11.4.69, §11.4.177, §11.4.201, §11.4.259, §11.4.273,
          §11.4.289, §1.1
Classification: universal (§11.4.17) — no project literal. The badge image host, the MCP endpoint, the control
          needle and the candidate precedence are documented defaults overridable by consumer DATA.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import argparse
import contextlib
import errno
import fcntl
import hashlib
import json
import os
import re
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass, field

TOOL_SUMMARY = "DeepWiki badge engine: verified indexing oracle plus idempotent README writer"

# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# Constants. Everything here is a DEFAULT over data, never a project literal baked into logic.
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
BADGE_IMAGE = "https://img.shields.io/badge/Ask-DeepWiki-6E4AFF"
BADGE_ALT = "Ask DeepWiki"
BADGE_LINK_TEMPLATE = "https://deepwiki.com/{owner}/{repo}"
DEEPWIKI_HOST = "deepwiki.com"

MARKER_BEGIN = "<!-- deepwiki-badge:begin -->"
MARKER_END = "<!-- deepwiki-badge:end -->"

DEFAULT_MCP_URL = "https://mcp.deepwiki.com/mcp"
# The control needle (§11.4.273): a repository independently known to be indexed. A negative verdict about the
# project's own identity is only believable when the SAME instrument, in the SAME run, sees this one as indexed.
DEFAULT_CONTROL_REPO = "facebook/react"
DEFAULT_TIMEOUT = 30.0
DEFAULT_MAX_PROBES = 5

# Detection contract exit codes.
EXIT_INDEXED = 0
EXIT_NOT_INDEXED = 1
EXIT_CANNOT_DETERMINE = 2
EXIT_INVALID_IDENTIFIER = 3
EXIT_USAGE = 64

# Strict `<owner>/<repo>`: exactly two segments, each starting alphanumeric. This is what stops `a/b/c` (which the
# server would accept as a custom-domain form and answer NOT-INDEXED for) from ever becoming a false negative.
REPO_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]*/[A-Za-z0-9][A-Za-z0-9._-]*$")

# Markdown badge syntax. A linked badge is matched FIRST so its inner image is never mistaken for a bare image.
LINKED_BADGE_RE = re.compile(r"\[!\[(?P<alt>[^\]]*)\]\((?P<img>[^)\s]+)\)\]\((?P<link>[^)\s]+)\)")
BARE_IMAGE_RE = re.compile(r"!\[(?P<alt>[^\]]*)\]\((?P<img>[^)\s]+)\)")

# Only GitHub is probed: DeepWiki indexes GitHub repositories. Other hosts are a named gap, nothing is guessed.
DEEPWIKI_INDEXES_HOSTS = ("github.com",)

# SKIP reason codes are drawn from the §11.4.69 CLOSED set — a code outside that set is rejected by every
# consumer's `ab_skip_with_reason`, so no new member is minted here.
SKIP_NOT_INDEXED = "topology_unsupported"
SKIP_NON_GITHUB = "topology_unsupported"
SKIP_SERVICE_DOWN = "network_unreachable_external"
SKIP_DISABLED = "feature_disabled_by_config"


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# Small data types
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
@dataclass
class Options:
    """Every tunable in one place. All fields are DATA with documented defaults (no hidden project literal)."""

    root: str = "."
    readme: str | None = None
    repo: str | None = None
    extra_repos: tuple[str, ...] = ()
    offline: int = 0
    dry_run: int = 0
    quiet: int = 0
    strict: int = 0
    no_control: int = 0
    timeout: float = DEFAULT_TIMEOUT
    mcp_url: str = DEFAULT_MCP_URL
    control_repo: str = DEFAULT_CONTROL_REPO
    max_probes: int = DEFAULT_MAX_PROBES
    lock_wait: float = 0.0
    config_path: str | None = None
    # Names of fields the caller passed EXPLICITLY, so the config/env layer must not override them.
    provided: set[str] = field(default_factory=set)


@dataclass
class Probe:
    """The outcome of ONE oracle call, with the evidence that decided it."""

    state: str
    exit_code: int
    reason: str = ""
    reason_class: str = "probe-inconclusive"
    verbatim: str = ""
    http_status: int = 0


@dataclass
class Candidate:
    """One `owner/repo` the project might legitimately be badged as, with where it came from."""

    host: str
    owner: str
    repo: str
    url: str
    tier: int
    source: str

    @property
    def name(self) -> str:
        return f"{self.owner}/{self.repo}"

    @property
    def probeable(self) -> bool:
        return self.host in DEEPWIKI_INDEXES_HOSTS


class Result:
    """The verdict of a whole run, rendered as one machine-readable line."""

    def __init__(self, verdict: str, **fields: object) -> None:
        self.verdict = verdict
        self.fields: dict[str, object] = {}
        for key, value in fields.items():
            if value is None:
                continue
            if isinstance(value, (list, tuple)):
                value = ";".join("" if item is None else str(item) for item in value)
            self.fields[key] = value

    def as_line(self, prefix: str = "DEEPWIKI_SYNC") -> str:
        parts = [f"{prefix} verdict={self.verdict}"]
        for key, value in self.fields.items():
            text = str(value)
            if re.search(r"\s", text):
                text = '"' + text.replace('"', "'") + '"'
            parts.append(f"{key}={text}")
        return " ".join(parts)

    def __repr__(self) -> str:
        return f"Result({self.as_line()})"


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# URL / identity resolution. `norm_url` is the same transformation scripts/sync/verify_upstream_parity.sh uses
# (`norm()`), restated here so this engine needs no shell process; a divergence would show up as a duplicate
# candidate, which `_dedupe` tolerates by keeping the first occurrence.
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
def norm_url(url: str | None) -> str:
    """Normalise a git remote URL to `host/path` lower-case, stripping userinfo, scheme, port, `.git`, `/`."""
    s = (url or "").strip()
    s = re.sub(r"^ssh://", "", s)
    s = re.sub(r"^[a-z+]+://", "", s)
    s = re.sub(r"^[^@/]*@", "", s)
    s = re.sub(r":[0-9]+/", "/", s)
    if ":" in s:
        s = s.replace(":", "/", 1)
    s = re.sub(r"\.git$", "", s)
    s = re.sub(r"/+$", "", s)
    return s.lower()


def url_host(url: str | None) -> str:
    """The lower-cased host of a URL, scheme and userinfo stripped."""
    s = (url or "").strip()
    s = re.sub(r"^[a-z+]+://", "", s)
    head = s.split("/", 1)[0]
    if "@" in head:
        head = head.split("@", 1)[1]
    return head.split(":", 1)[0].lower()


def split_repo_url(url: str | None) -> tuple[str, str, str] | None:
    """`(host, owner, repo)` for a GitHub remote URL, else None.

    CASE IS PRESERVED in `owner`/`repo`. That matters: DeepWiki answered `HelixDevelopment/constitution` and
    refused `HelixDevelopment/HelixConstitution` for the same project, so down-casing the identity before asking
    could turn an indexed repository into a false negative (whether the oracle case-folds is UNCONFIRMED).
    """
    s = (url or "").strip()
    s = re.sub(r"^ssh://", "", s)
    s = re.sub(r"^[a-z+]+://", "", s)
    s = re.sub(r"^[^@/]*@", "", s)  # userinfo (never echoed: a credential must not reach the badge)
    head, sep, rest = s.partition("/")
    if ":" in head:  # `host:port` or scp-style `host:owner`
        host, _, tail = head.partition(":")
        if tail and not tail.isdigit():  # scp-style: the tail was really the owner
            rest = tail + sep + rest
        head = host
        sep = "/"
    s = head + sep + rest
    s = re.sub(r"\.git$", "", s)
    s = re.sub(r"/+$", "", s)
    parts = s.split("/")
    if len(parts) != 3:
        return None
    host, owner, repo = parts
    if not host or not owner or not repo:
        return None
    if host.lower() not in DEEPWIKI_INDEXES_HOSTS:
        return None
    return host.lower(), owner, repo


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# Reading declared data: git remotes, upstream recipes, the optional consumer config
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
def git_dir(root: str) -> str | None:
    """The git directory for `root`, honouring the `.git`-as-a-FILE worktree indirection; None when not a repo.

    A linked worktree has `.git` containing `gitdir: <path>` and the real config lives in the COMMON directory
    (`commondir`). Verified against a real worktree of this repository during development.
    """
    dot = os.path.join(root, ".git")
    if os.path.isdir(dot):
        return dot
    if os.path.isfile(dot):
        try:
            with open(dot, encoding="utf-8", errors="replace") as handle:
                first = handle.readline().strip()
        except OSError:
            return None
        if not first.startswith("gitdir:"):
            return None
        target = first[len("gitdir:") :].strip()
        if not target:
            return None
        if not os.path.isabs(target):
            target = os.path.join(root, target)
        return os.path.normpath(target)
    return None


def git_config_files(root: str) -> list[str]:
    """Config files to read for remotes: the shared (common) config first, then a worktree-local override."""
    directory = git_dir(root)
    if not directory:
        return []
    common = directory
    commondir_file = os.path.join(directory, "commondir")
    if os.path.isfile(commondir_file):
        try:
            with open(commondir_file, encoding="utf-8", errors="replace") as handle:
                relative = handle.read().strip()
        except OSError:
            relative = ""
        if relative:
            common = os.path.normpath(os.path.join(directory, relative))
    found: list[str] = []
    for path in (os.path.join(common, "config"), os.path.join(directory, "config")):
        if os.path.isfile(path) and path not in found:
            found.append(path)
    return found


def read_remotes(root: str) -> tuple[dict[str, dict[str, list[str]]], list[str]]:
    """`({remote_name: {"url": [...], "pushurl": [...]}}, declaration_order)`.

    Equivalent to `git remote get-url --all --push` for this engine's purposes (the push list is the `pushurl`
    entries when any exist, else the `url` entries). Deliberately does NOT run git: the engine is inherited by
    reference and must work in a consumer checkout without assuming a git binary, and reading the config keeps
    the whole feature hermetically testable. LIMITATION, stated rather than hidden: git applies
    `url.<base>.insteadOf` rewriting and honours `include.path`, neither of which is modelled here.
    """
    remotes: dict[str, dict[str, list[str]]] = {}
    order: list[str] = []
    for path in git_config_files(root):
        try:
            with open(path, encoding="utf-8", errors="replace") as handle:
                text = handle.read()
        except OSError:
            continue
        current: str | None = None
        for raw in text.splitlines():
            line = raw.strip()
            if not line or line[0] in "#;":
                continue
            if line.startswith("["):
                match = re.match(r'\[\s*remote\s+"([^"]*)"\s*\]', line) or re.match(
                    r"\[\s*remote\.([^\]\s]+)\s*\]", line
                )
                if match:
                    name = match.group(1)
                    if name not in remotes:
                        remotes[name] = {"url": [], "pushurl": []}
                        order.append(name)
                    current = name
                else:
                    current = None
                continue
            if current is None:
                continue
            match = re.match(r"([A-Za-z][A-Za-z0-9-]*)\s*=\s*(.*)$", line)
            if not match:
                continue
            key = match.group(1).lower()
            value = match.group(2).strip()
            if key in ("url", "pushurl") and value:
                remotes[current][key].append(value)
    return remotes, order


def read_recipes(root: str) -> list[dict[str, object]]:
    """Enabled `upstreams/*.sh` recipes: `[{file, dir, url, primary}]`. A `*.sh.disabled` recipe is not enabled."""
    found: list[dict[str, object]] = []
    for sub in ("upstreams", "Upstreams"):
        base = os.path.join(root, sub)
        if not os.path.isdir(base):
            continue
        for name in sorted(os.listdir(base)):
            path = os.path.join(base, name)
            if not name.endswith(".sh") or not os.path.isfile(path):
                continue
            url: str | None = None
            primary = False
            try:
                with open(path, encoding="utf-8", errors="replace") as handle:
                    text = handle.read()
            except OSError:
                continue
            for line in text.splitlines():
                stripped = line.strip()
                match = re.match(r"(?:export\s+)?UPSTREAMABLE_REPOSITORY=\s*[\"']?([^\"'\s#]+)", stripped)
                if match and url is None:
                    url = match.group(1)
                match = re.match(r"(?:export\s+)?UPSTREAMABLE_PRIMARY=\s*[\"']?([A-Za-z0-9]+)", stripped)
                if match and match.group(1) in ("1", "true", "yes"):
                    primary = True
            if url:
                found.append({"file": name, "dir": sub, "url": url, "primary": primary})
    found.sort(key=lambda row: (str(row["dir"]), str(row["file"])))
    return found


def read_config(root: str, config_path: str | None = None) -> tuple[dict[str, str], str]:
    """The OPTIONAL consumer DATA file `<root>/config/deepwiki_badge.conf`: `key = value`, `#` comments."""
    path = config_path or os.path.join(root, "config", "deepwiki_badge.conf")
    conf: dict[str, str] = {}
    if not path or not os.path.isfile(path):
        return conf, path
    try:
        with open(path, encoding="utf-8", errors="replace") as handle:
            text = handle.read()
    except OSError:
        return conf, path
    for raw in text.splitlines():
        line = raw.split("#", 1)[0].strip()
        if not line or "=" not in line:
            continue
        key, _, value = line.partition("=")
        key = key.strip().lower().replace("-", "_")
        value = value.strip().strip('"').strip("'")
        if key and value:
            conf[key] = value
    return conf, path


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# Candidate resolution — the documented, deterministic precedence
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
CANDIDATE_PRECEDENCE = """\
  1  config:repo              the consumer's explicit `repo = owner/name` declaration
  2  remote:origin:url        the origin remote's FETCH url  (the project's own identity)
  3  remote:<name>:url        another remote's fetch url, norm-sorted
  4  remote:<name>:pushurl    a declared mirror push url, norm-sorted
  5  recipe:<file>:primary    a `UPSTREAMABLE_PRIMARY=1` recipe, norm-sorted
  6  recipe:<file>            another enabled recipe, norm-sorted
  7  config:extra_repos       the consumer's `extra_repos` list, in declared order
Only github.com candidates are probed; a non-GitHub-only identity is a named SKIP, never a guess."""


def gather_candidates(opts: Options) -> list[Candidate]:
    """Every identity the project could legitimately be badged as, in the documented order.

    ORDER IS A PURE FUNCTION OF DECLARED DATA (§11.4.111, §11.4.50): every tier but 1 and 7 is norm-sorted, so
    neither git's remote enumeration order nor the filesystem's recipe order can change the winner.
    """
    root = os.path.abspath(opts.root or ".")
    conf, _conf_path = read_config(root, opts.config_path)
    remotes, order = read_remotes(root)
    recipes = read_recipes(root)

    staged: list[tuple[int, str, int, Candidate]] = []
    sequence = 0

    def push(tier: int, sort_key: str, url: str, source: str) -> None:
        nonlocal sequence
        sequence += 1
        parsed = split_repo_url(url)
        if parsed is None:
            host = url_host(url)
            if not host or host in DEEPWIKI_INDEXES_HOSTS:
                return
            owner, _, repo = norm_url(url).partition("/")[2].partition("/")
            if not owner or not repo:
                return
        else:
            host, owner, repo = parsed
        staged.append((tier, sort_key, sequence, Candidate(host, owner, repo, url, tier, source)))

    declared = (opts.repo or "").strip() or (conf.get("repo") or "").strip()
    if declared:
        if REPO_RE.match(declared):
            owner, _, repo = declared.partition("/")
            staged.append((1, "", -1, Candidate("github.com", owner, repo, declared, 1, "config:repo")))
        else:
            staged.append((1, "", -1, Candidate("invalid", "", "", declared, 1, "config:repo")))

    for url in remotes.get("origin", {}).get("url", []):
        push(2, "", url, "remote:origin:url")
    for name in sorted(order):
        if name == "origin":
            continue
        for url in remotes[name]["url"]:
            push(3, norm_url(url), url, f"remote:{name}:url")
    for name in order:
        for url in remotes[name]["pushurl"]:
            push(4, norm_url(url), url, f"remote:{name}:pushurl")
    for want_primary in (True, False):
        tier = 5 if want_primary else 6
        for recipe in recipes:
            if recipe["primary"] is not want_primary:
                continue
            push(tier, norm_url(str(recipe["url"])), str(recipe["url"]), f"recipe:{recipe['file']}")

    extras: list[str] = [token for token in (opts.extra_repos or ()) if token]
    if not extras:
        extras = [token for token in re.split(r"[,\s]+", conf.get("extra_repos") or "") if token]
    for token in extras:
        stripped = token.strip()
        if not stripped:
            continue
        as_url = stripped if ("://" in stripped or "@" in stripped) else f"https://github.com/{stripped}"
        push(7, "", as_url, "config:extra_repos")

    staged.sort(key=lambda row: (row[0], row[1], row[2]))
    return _dedupe([row[3] for row in staged])


def _dedupe(candidates: list[Candidate]) -> list[Candidate]:
    """Keep the first occurrence of each (host, owner, repo), so a mirror is never probed twice."""
    seen: set[tuple[str, str, str]] = set()
    out: list[Candidate] = []
    for cand in candidates:
        key = (cand.host, cand.owner.lower(), cand.repo.lower())
        if key in seen:
            continue
        seen.add(key)
        out.append(cand)
    return out


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# The oracle
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
def parse_frame(raw: str) -> object | None:
    """The single JSON-RPC object from an SSE body, or from a plain JSON body; None when unparseable."""
    for line in (raw or "").splitlines():
        stripped = line.strip()
        if stripped.startswith("data:"):
            payload = stripped[len("data:") :].strip()
            try:
                return json.loads(payload)
            except ValueError:
                continue
    try:
        return json.loads(raw)
    except ValueError:
        return None


def classify(obj: object, repo: str) -> Probe:
    """Map a parsed JSON-RPC object to a `Probe`. This is the whole detection contract in one place."""
    if not isinstance(obj, dict):
        return Probe("CANNOT_DETERMINE", EXIT_CANNOT_DETERMINE, "response was not a parseable JSON-RPC frame")
    if "error" in obj:
        error = obj.get("error")
        return Probe(
            "CANNOT_DETERMINE",
            EXIT_CANNOT_DETERMINE,
            f"JSON-RPC protocol error {error}",
            verbatim=str(error)[:400],
        )
    result = obj.get("result")
    if not isinstance(result, dict):
        return Probe("CANNOT_DETERMINE", EXIT_CANNOT_DETERMINE, "JSON-RPC result is not an object")
    content = result.get("content")
    text = ""
    if isinstance(content, list) and content and isinstance(content[0], dict):
        text = content[0].get("text") or ""
    has_structured = "structuredContent" in result
    is_error = result.get("isError")

    # INDEXED: structural (isError false AND structuredContent present) ANCHORED by the prose header.
    if is_error is False and has_structured and text.startswith("Available pages for "):
        first_line = text.splitlines()[0] if text else ""
        squashed = first_line.replace(" ", "").lower()
        if repo.lower() in squashed or squashed.endswith(f"{repo.lower()}:"):
            return Probe("INDEXED", EXIT_INDEXED, "index present", "index-present", first_line, 200)
        return Probe(
            "CANNOT_DETERMINE",
            EXIT_CANNOT_DETERMINE,
            "positive frame names a different repository than the one asked for",
            verbatim=first_line[:300],
            http_status=200,
        )

    # NOT INDEXED: the prose is the ONLY discriminator here (measured), so it is matched EXACTLY and by prefix.
    # Anything else falls through to CANNOT_DETERMINE below — never to a negative.
    expected = f"Error fetching wiki for {repo}: Repository not found."
    if is_error is True and not has_structured and text.startswith(expected):
        return Probe(
            "NOT_INDEXED",
            EXIT_NOT_INDEXED,
            "DeepWiki reports 'Repository not found' for this identifier",
            "not-indexed",
            text[:400],
            200,
        )

    return Probe(
        "CANNOT_DETERMINE",
        EXIT_CANNOT_DETERMINE,
        "unrecognised response shape (a wording change on the far side must never read as a negative)",
        verbatim=text[:300],
        http_status=200,
    )


def probe(repo: str, mcp_url: str | None = None, timeout: float | None = None) -> Probe:
    """Ask the real oracle about ONE `owner/repo`. Returns a `Probe`; never raises, never guesses."""
    url = mcp_url or DEFAULT_MCP_URL
    budget = DEFAULT_TIMEOUT if timeout is None else timeout
    identifier = (repo or "").strip()

    # LOCAL PRECONDITION FIRST: a malformed identifier is a caller bug, and `a/b/c` would otherwise be answered
    # with the NOT-INDEXED prose. No call is made for a rejected identifier.
    if not REPO_RE.match(identifier):
        return Probe("INVALID_IDENTIFIER", EXIT_INVALID_IDENTIFIER, "identifier is not owner/repo", verbatim=identifier)

    # Only http(s) endpoints are ever opened: a caller-supplied `file:` or custom scheme must never be passed to a
    # URL opener. A non-http(s) endpoint is a configuration error, reported as CANNOT-DETERMINE with its own reason.
    scheme = urllib.parse.urlsplit(url).scheme.lower()
    if scheme not in ("http", "https"):
        return Probe(
            "CANNOT_DETERMINE",
            EXIT_CANNOT_DETERMINE,
            f"refusing a non-http(s) MCP endpoint (scheme={scheme or 'none'})",
            SKIP_SERVICE_DOWN,
        )
    # S310 is suppressed BELOW THIS LINE ONLY because the scheme was just allowlisted to http/https in this scope;
    # the checker cannot follow that guard across the two call sites, so the allowlist decision is recorded here.

    body = json.dumps(
        {
            "jsonrpc": "2.0",
            "id": 1,
            "method": "tools/call",
            "params": {"name": "read_wiki_structure", "arguments": {"repoName": identifier}},
        }
    ).encode("utf-8")
    request = urllib.request.Request(  # noqa: S310 - scheme allowlisted to http/https immediately above
        url,
        data=body,
        method="POST",
        headers={
            "Content-Type": "application/json",
            # BOTH types are mandatory: the endpoint answers 406 to anything else (measured). This is the single
            # most likely integration bug, so the test suite asserts the header.
            "Accept": "application/json, text/event-stream",
            "User-Agent": "helix-constitution-deepwiki-badge/1.0",
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=budget) as response:  # noqa: S310 - same allowlist
            status = response.getcode()
            raw = response.read(1_000_000).decode("utf-8", "replace")
    except urllib.error.HTTPError as exc:
        try:
            detail = exc.read(200_000).decode("utf-8", "replace")
        except OSError:
            detail = ""
        return Probe(
            "CANNOT_DETERMINE",
            EXIT_CANNOT_DETERMINE,
            f"HTTP {exc.code} from the DeepWiki MCP endpoint",
            SKIP_SERVICE_DOWN,
            detail[:300],
            exc.code,
        )
    except urllib.error.URLError as exc:
        reason = getattr(exc, "reason", exc)
        timed_out = isinstance(reason, TimeoutError)
        message = f"transport timeout after {budget}s" if timed_out else f"transport error: {reason}"
        return Probe("CANNOT_DETERMINE", EXIT_CANNOT_DETERMINE, message, SKIP_SERVICE_DOWN)
    except TimeoutError:
        return Probe(
            "CANNOT_DETERMINE", EXIT_CANNOT_DETERMINE, f"transport timeout after {budget}s", SKIP_SERVICE_DOWN
        )
    except OSError as exc:
        return Probe("CANNOT_DETERMINE", EXIT_CANNOT_DETERMINE, f"transport error: {exc}", SKIP_SERVICE_DOWN)

    if status != 200:
        return Probe(
            "CANNOT_DETERMINE",
            EXIT_CANNOT_DETERMINE,
            f"HTTP {status} from the DeepWiki MCP endpoint",
            SKIP_SERVICE_DOWN,
            http_status=status,
        )
    outcome = classify(parse_frame(raw), identifier)
    outcome.http_status = status
    return outcome


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# Badge text and the README writer
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
def badge_markdown(owner: str, repo: str) -> str:
    """The canonical badge line. Image host = shields.io (an actual image endpoint); link = the DeepWiki page."""
    link = BADGE_LINK_TEMPLATE.format(owner=owner, repo=repo)
    return f"[![{BADGE_ALT}]({BADGE_IMAGE})]({link})"


def badge_link(owner: str, repo: str) -> str:
    return BADGE_LINK_TEMPLATE.format(owner=owner, repo=repo)


def line_ending_style(text: str) -> str:
    """`lf`, `crlf`, or `mixed`. A mixed-ending file is never rewritten (line endings are not ours to normalise)."""
    crlf = text.count("\r\n")
    lf = text.count("\n") - crlf
    if crlf and lf:
        return "mixed"
    return "crlf" if crlf else "lf"


def ours_in_line(line: str) -> list[re.Match]:
    """Match objects for every DeepWiki badge on one line, non-overlapping."""
    matches: list[re.Match] = []
    linked_spans: list[tuple[int, int]] = []
    for match in LINKED_BADGE_RE.finditer(line):
        linked_spans.append((match.start(), match.end()))
        if url_host(match.group("link")) == DEEPWIKI_HOST or url_host(match.group("img")) == DEEPWIKI_HOST:
            matches.append(match)
    for match in BARE_IMAGE_RE.finditer(line):
        if any(start <= match.start() < end for start, end in linked_spans):
            continue
        if url_host(match.group("img")) == DEEPWIKI_HOST:
            matches.append(match)
    matches.sort(key=lambda found: found.start())
    return matches


def _remove_matches(line: str, matches: list[re.Match]) -> str:
    pieces: list[str] = []
    cursor = 0
    for match in matches:
        pieces.append(line[cursor : match.start()])
        cursor = match.end()
    pieces.append(line[cursor:])
    return "".join(pieces)


def _apply_badge(line: str, matches: list[re.Match], keep: re.Match | None, badge: str) -> str:
    """Replace `keep` with `badge` and delete every other match; collapse the resulting whitespace runs."""
    pieces: list[str] = []
    cursor = 0
    for match in matches:
        pieces.append(line[cursor : match.start()])
        if keep is not None and match.start() == keep.start():
            pieces.append(badge)
        cursor = match.end()
    pieces.append(line[cursor:])
    return re.sub(r"[ \t]{2,}", " ", "".join(pieces)).strip()


def _is_badge_shaped(line: str) -> bool:
    """True when the line is nothing but badge images (the §11.4.259 badge-row shape)."""
    stripped = BARE_IMAGE_RE.sub("", LINKED_BADGE_RE.sub("", line))
    if stripped.strip():
        return False
    return bool(BARE_IMAGE_RE.search(line))


def _find_line(lines: list[str], needle: str) -> int | None:
    for index, line in enumerate(lines):
        if line.strip() == needle:
            return index
    return None


def _find_h1(lines: list[str]) -> int | None:
    for index, line in enumerate(lines):
        if line.startswith("# "):
            return index
    return None


def _join(lines: list[str], crlf: bool) -> str:
    out = "\n".join(lines)
    return out.replace("\n", "\r\n") if crlf else out


def plan_readme(text: str, badge: str) -> tuple[str, str, str]:
    """Compute the new README text. Pure: same input, same output, no I/O.

    Returns `(new_text, action, detail)` where action is one of:
        `noop`             already correct — byte-identical, the caller must not touch the file
        `slot-updated`     a DeepWiki badge inside the marked slot was corrected
        `corrected`        an existing DeepWiki badge was corrected in place, duplicates removed
        `appended-to-row`  the badge joined the existing top badge row
        `inserted-row`     a new badge line was created immediately below the H1
        `cannot-parse`     nothing was done; `detail` says why
    """
    style = line_ending_style(text)
    if style == "mixed":
        return text, "cannot-parse", "README has mixed line endings; refusing to normalise them"

    crlf = style == "crlf"
    work = text.replace("\r\n", "\n") if crlf else text
    lines = work.split("\n")

    slot_begin = _find_line(lines, MARKER_BEGIN)
    slot_end = _find_line(lines, MARKER_END)
    has_slot = slot_begin is not None and slot_end is not None and slot_end > slot_begin

    if has_slot and slot_begin is not None and slot_end is not None:
        # One badge survives, inside the slot. Every DeepWiki badge OUTSIDE the slot is a duplicate and is dropped.
        kept: list[str] = []
        for index, line in enumerate(lines):
            line_matches = ours_in_line(line)
            if not line_matches or slot_begin < index < slot_end:
                kept.append(line)
                continue
            trimmed = re.sub(r"[ \t]{2,}", " ", _remove_matches(line, line_matches)).strip()
            if trimmed:
                kept.append(trimmed)
        lines = kept
        new_begin = _find_line(lines, MARKER_BEGIN)
        new_end = _find_line(lines, MARKER_END)
        if new_begin is None or new_end is None:
            return text, "cannot-parse", "the badge slot markers could not be re-located after editing"
        lines[new_begin + 1 : new_end] = [badge]
        new_text = _join(lines, crlf)
        if new_text == text:
            return text, "noop", "the marked slot already holds the correct badge"
        return new_text, "slot-updated", ""

    found: list[tuple[int, re.Match]] = []
    for index, line in enumerate(lines):
        for match in ours_in_line(line):
            found.append((index, match))

    if found:
        first_index, first_match = found[0]
        new_lines: list[str] = []
        for index, line in enumerate(lines):
            line_matches = ours_in_line(line)
            if not line_matches:
                new_lines.append(line)
                continue
            keep = first_match if index == first_index else None
            edited = _apply_badge(line, line_matches, keep, badge)
            if not edited:
                continue  # a line that was nothing but duplicate badges
            new_lines.append(edited)
        new_text = _join(new_lines, crlf)
        if new_text == text:
            return text, "noop", "the README already carries the correct badge"
        return new_text, "corrected", ""

    # No DeepWiki badge anywhere: add one without disturbing anything else.
    h1 = _find_h1(lines)
    if h1 is None:
        return text, "cannot-parse", "README has no H1 heading; refusing to guess where a badge row belongs"
    for index in range(h1 + 1, len(lines)):
        if not lines[index].strip():
            continue
        if _is_badge_shaped(lines[index]):
            lines[index] = lines[index].rstrip() + " " + badge
            return _join(lines, crlf), "appended-to-row", ""
        break
    lines.insert(h1 + 1, badge)
    return _join(lines, crlf), "inserted-row", ""


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# Whole-run orchestration
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
def lock_path(root: str) -> str:
    """A deterministic lock file for one project root, under the system temp directory."""
    digest = hashlib.sha256(os.path.abspath(root).encode("utf-8", "replace")).hexdigest()[:16]
    return os.path.join(tempfile.gettempdir(), f"deepwiki-badge-{digest}.lock")


def _acquire_lock(root: str, wait: float):
    """An exclusive advisory lock; returns the open file DESCRIPTOR, or None when another run holds it.

    A descriptor rather than a file object: `flock` works on either, and holding a bare descriptor keeps the
    lifetime explicit (`os.close` in the caller's finally) with no buffered writer to flush.
    """
    path = lock_path(root)
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        descriptor = os.open(path, os.O_CREAT | os.O_RDWR, 0o600)
    except OSError:
        return None
    deadline = None if wait is None or wait <= 0 else time.monotonic() + wait
    while True:
        try:
            fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return descriptor
        except OSError as exc:
            if exc.errno not in (errno.EACCES, errno.EAGAIN):
                os.close(descriptor)
                return None
        if deadline is None or time.monotonic() >= deadline:
            os.close(descriptor)
            return None
        time.sleep(0.05)


def _effective_options(opts: Options) -> tuple[dict[str, str], str]:
    """Apply the consumer config file, then the environment, WITHOUT overriding an explicit caller value."""
    root = os.path.abspath(opts.root or ".")
    conf, conf_path = read_config(root, opts.config_path)

    def take(field_name: str, conf_key: str, env_key: str | None, caster=None) -> None:
        if field_name in opts.provided:
            return
        raw = conf.get(conf_key)
        if raw is None and env_key:
            raw = os.environ.get(env_key)
        if raw is None:
            return
        try:
            setattr(opts, field_name, caster(raw) if caster else raw)
        except (TypeError, ValueError):
            return

    take("repo", "repo", None)
    take("control_repo", "control_repo", "DEEPWIKI_CONTROL_REPO")
    take("mcp_url", "mcp_url", "DEEPWIKI_MCP_URL")
    take("timeout", "timeout", "DEEPWIKI_TIMEOUT", float)
    take("max_probes", "max_probes", None, int)
    if not opts.extra_repos:
        raw_extras = conf.get("extra_repos")
        if raw_extras:
            opts.extra_repos = tuple(token for token in re.split(r"[,\s]+", raw_extras) if token)
    return conf, conf_path


def resolve(opts: Options) -> Result:
    """Decide the winning identity: PASS with the verified repo, or SKIP / CANNOT-DETERMINE with a reason."""
    candidates = gather_candidates(opts)
    invalid = [cand for cand in candidates if cand.host == "invalid"]
    if invalid:
        return Result(
            "CANNOT-DETERMINE",
            reason="invalid-identifier",
            detail="the declared repo is not owner/repo: " + ", ".join(cand.url for cand in invalid),
        )
    probeable = [cand for cand in candidates if cand.probeable]
    blocked = [cand for cand in candidates if not cand.probeable]

    if not probeable:
        if blocked:
            hosts = ", ".join(sorted({cand.host for cand in blocked}))
            return Result(
                "SKIP",
                reason=SKIP_NON_GITHUB,
                detail="no GitHub identity among the resolved upstreams; DeepWiki indexes GitHub only "
                f"(hosts seen: {hosts})",
                candidates=len(candidates),
            )
        return Result(
            "CANNOT-DETERMINE",
            reason="no-repository-identity",
            detail="no remote URL, no enabled upstream recipe and no `repo =` declaration resolved to a GitHub "
            "owner/name; nothing is guessed",
        )

    log: list[str] = []
    last_verbatim = ""
    not_probed = 0
    for index, cand in enumerate(probeable):
        if index >= opts.max_probes:
            not_probed = len(probeable) - index
            break
        outcome = probe(cand.name, opts.mcp_url, opts.timeout)
        log.append(f"{cand.name}:{outcome.state}")
        if outcome.state == "INDEXED":
            return Result(
                "PASS",
                repo=cand.name,
                url=badge_link(cand.owner, cand.repo),
                source=cand.source,
                http=outcome.http_status,
                probes=len(log),
                probe_log=log,
            )
        if outcome.state in ("NOT_INDEXED", "INVALID_IDENTIFIER"):
            last_verbatim = outcome.verbatim
            continue
        # CANNOT_DETERMINE aborts the sweep: a blind instrument cannot be trusted for the candidates it has not
        # reached yet, so the honest outcome for the WHOLE run is "cannot determine" (§11.4.273).
        return Result(
            "CANNOT-DETERMINE",
            reason=outcome.reason_class,
            detail=f"{outcome.reason} (while probing {cand.name})",
            probes=len(log),
            probe_log=log,
            verbatim=outcome.verbatim,
        )

    # Nothing answered INDEXED. A negative is only believable alongside a positive CONTROL nearby (§11.4.273).
    if not opts.no_control:
        control = (opts.control_repo or "").strip()
        if control and REPO_RE.match(control):
            control_outcome = probe(control, opts.mcp_url, opts.timeout)
            log.append(f"{control}:{control_outcome.state}")
            if control_outcome.state != "INDEXED":
                return Result(
                    "CANNOT-DETERMINE",
                    reason="probe-inconclusive",
                    detail=f"the control needle {control} was NOT seen as indexed by the same instrument "
                    f"({control_outcome.state}), so a negative verdict about this project cannot be trusted — "
                    "the instrument is blind, not the repository absent",
                    probes=len(log),
                    probe_log=log,
                )

    fields: dict[str, object] = {
        "reason": SKIP_NOT_INDEXED,
        "detail": "DeepWiki reports no wiki for any resolved identity; the badge is withheld",
        "probes": len(log),
        "probe_log": log,
        "verbatim": last_verbatim,
    }
    if not_probed:
        fields["not_probed"] = not_probed
    return Result("SKIP", **fields)


def _write_atomic(path: str, text: str) -> bool:
    """temp-in-same-directory then rename: an interrupted run can never leave a half-written README."""
    directory = os.path.dirname(path) or "."
    handle = None
    tmp_path = None
    try:
        descriptor, tmp_path = tempfile.mkstemp(prefix=".deepwiki-badge-", dir=directory)
        handle = os.fdopen(descriptor, "wb")
        handle.write(text.encode("utf-8", "surrogateescape"))
        handle.flush()
        os.fsync(handle.fileno())
        handle.close()
        handle = None
        os.replace(tmp_path, path)
        tmp_path = None
        return True
    except OSError:
        return False
    finally:
        if handle is not None:
            with contextlib.suppress(OSError):
                handle.close()
        if tmp_path:
            with contextlib.suppress(OSError):
                os.unlink(tmp_path)


def run_sync(opts: Options) -> Result:
    """The full sync: config, safety checks, lock, resolve, plan, write. Never raises; never fails the caller."""
    _effective_options(opts)
    root = os.path.abspath(opts.root or ".")

    if not os.path.isdir(root):
        return Result("SKIP", reason=SKIP_DISABLED, detail=f"project root does not exist: {root}")

    # 1. A git working tree is required to resolve an identity. CANNOT-DETERMINE matches the
    #    verify_upstream_parity.sh precedent for the same case — not a SKIP, because nothing was disabled.
    if git_dir(root) is None:
        return Result(
            "CANNOT-DETERMINE",
            reason="not-a-git-worktree",
            detail=f"{root} is not a git working tree (no .git); the repository identity cannot be resolved",
        )

    # 2. The README must exist, be safely writable and be parseable — all BEFORE any network work.
    readme = opts.readme or os.path.join(root, "README.md")
    if not os.path.isfile(readme):
        return Result("SKIP", reason=SKIP_DISABLED, detail=f"no README.md at {readme}; nothing to badge")
    real_readme = os.path.realpath(readme)
    real_root = os.path.realpath(root)
    if real_readme != real_root and not real_readme.startswith(real_root + os.sep):
        return Result(
            "SKIP",
            reason=SKIP_DISABLED,
            detail=f"README.md is a symlink to {real_readme} which escapes the repository root; refusing to write",
        )
    try:
        with open(real_readme, "rb") as handle:
            original_bytes = handle.read()
    except OSError as exc:
        return Result("SKIP", reason=SKIP_DISABLED, detail=f"cannot read {real_readme}: {exc}")
    if not os.access(real_readme, os.W_OK):
        return Result("SKIP", reason=SKIP_DISABLED, detail=f"{real_readme} is not writable; nothing was changed")
    original_text = original_bytes.decode("utf-8", "surrogateescape")
    if _find_h1(original_text.replace("\r\n", "\n").split("\n")) is None:
        return Result(
            "SKIP",
            reason=SKIP_DISABLED,
            detail="README.md has no H1 heading; refusing to guess where a badge row belongs",
        )
    if line_ending_style(original_text) == "mixed":
        return Result(
            "SKIP", reason=SKIP_DISABLED, detail="README.md has mixed line endings; refusing to normalise them"
        )

    # 3. An explicit opt-out must not touch the network at all.
    if opts.offline:
        return Result(
            "SKIP",
            reason=SKIP_DISABLED,
            detail="--offline requested: the index probe was deliberately disabled, so no badge may be asserted",
        )

    # 4. Serialise against another run of this same project.
    lock = _acquire_lock(root, opts.lock_wait)
    if lock is None:
        return Result(
            "DEFERRED",
            reason="concurrent-run",
            detail="another badge run holds the lock for this root; it will produce the verdict",
        )
    try:
        decision = resolve(opts)
        if decision.verdict != "PASS":
            return decision

        owner, _, repo = str(decision.fields["repo"]).partition("/")
        badge = badge_markdown(owner, repo)
        new_text, action, detail = plan_readme(original_text, badge)
        if action == "cannot-parse":
            return Result("SKIP", reason=SKIP_DISABLED, detail=detail, repo=decision.fields.get("repo"))
        fields: dict[str, object] = {
            "repo": decision.fields.get("repo"),
            "url": decision.fields.get("url"),
            "badge": badge,
            "action": action,
            "source": decision.fields.get("source"),
            "readme": os.path.relpath(real_readme, root),
            "probes": decision.fields.get("probes"),
        }
        if action == "noop":
            return Result("PASS", **fields)
        if opts.dry_run:
            fields["detail"] = "dry run: the README would have been updated"
            return Result("DRY-RUN", **fields)
        if not _write_atomic(real_readme, new_text):
            return Result(
                "SKIP",
                reason=SKIP_DISABLED,
                detail=f"could not write {real_readme} atomically; nothing was changed",
                repo=decision.fields.get("repo"),
            )
        return Result("PASS", **fields)
    finally:
        with contextlib.suppress(OSError):
            fcntl.flock(lock, fcntl.LOCK_UN)
            os.close(lock)


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# CLI
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
PROVIDED_FLAGS = {
    "--repo": "repo",
    "--mcp-url": "mcp_url",
    "--control": "control_repo",
    "--timeout": "timeout",
    "--max-probes": "max_probes",
}


def _flag_provided(argv: list[str]) -> set[str]:
    """Which option fields the caller set on the command line, so config/env must not override them."""
    provided: set[str] = set()
    for token in argv:
        for flag, field_name in PROVIDED_FLAGS.items():
            if token == flag or token.startswith(flag + "="):
                provided.add(field_name)
    return provided


def _cmd_detect(args: argparse.Namespace) -> int:
    mcp_url = args.mcp_url or os.environ.get("DEEPWIKI_MCP_URL") or DEFAULT_MCP_URL
    budget = args.timeout if args.timeout is not None else DEFAULT_TIMEOUT
    control = (
        args.control if args.control is not None else os.environ.get("DEEPWIKI_CONTROL_REPO", DEFAULT_CONTROL_REPO)
    )
    outcome = probe(args.repo, mcp_url, budget)
    if outcome.state == "NOT_INDEXED" and not args.no_control and REPO_RE.match(control or ""):
        control_outcome = probe(control, mcp_url, budget)
        if control_outcome.state != "INDEXED":
            outcome = Probe(
                "CANNOT_DETERMINE",
                EXIT_CANNOT_DETERMINE,
                f"control needle {control} not indexed ({control_outcome.state}) — negative verdict withheld",
                verbatim=outcome.verbatim,
                http_status=outcome.http_status,
            )
    if args.json:
        print(
            json.dumps(
                {
                    "state": outcome.state,
                    "repo": args.repo,
                    "exit": outcome.exit_code,
                    "http": outcome.http_status,
                    "reason": outcome.reason,
                    "verbatim": outcome.verbatim,
                },
                sort_keys=True,
            )
        )
        return outcome.exit_code
    line = (
        f"DEEPWIKI_DETECT state={outcome.state} repo={args.repo} "
        f"exit={outcome.exit_code} http={outcome.http_status}"
    )
    if outcome.reason:
        line += ' reason="' + outcome.reason.replace('"', "'") + '"'
    print(line)
    if outcome.verbatim:
        print(f"  evidence: {outcome.verbatim.splitlines()[0][:200]}")
    return outcome.exit_code


def _cmd_sync(args: argparse.Namespace, argv: list[str]) -> int:
    opts = Options()
    opts.root = args.root
    opts.readme = args.readme
    opts.offline = 1 if args.offline else 0
    opts.dry_run = 1 if args.dry_run else 0
    opts.quiet = 1 if args.quiet else 0
    opts.strict = 1 if args.strict else 0
    opts.no_control = 1 if args.no_control else 0
    if args.timeout is not None:
        opts.timeout = args.timeout
    if args.mcp_url:
        opts.mcp_url = args.mcp_url
    if args.control is not None:
        opts.control_repo = args.control
    if args.max_probes is not None:
        opts.max_probes = args.max_probes
    if args.lock_wait is not None:
        opts.lock_wait = args.lock_wait
    if args.repo:
        opts.repo = args.repo
    opts.provided = _flag_provided(argv)
    result = run_sync(opts)
    if not opts.quiet:
        print(result.as_line("DEEPWIKI_SYNC"))
    if opts.strict and result.verdict != "PASS":
        return 1
    return 0


def _cmd_candidates(args: argparse.Namespace) -> int:
    opts = Options()
    opts.root = args.root
    _effective_options(opts)
    candidates = gather_candidates(opts)
    if not candidates:
        print('DEEPWIKI_CANDIDATES count=0 detail="no identity could be resolved"')
        return 0
    for cand in candidates:
        probeable = "yes" if cand.probeable else "no"
        print(
            f"candidate={cand.name} tier={cand.tier} host={cand.host} owner={cand.owner} repo={cand.repo} "
            f"probeable={probeable} source={cand.source}"
        )
    print(f"DEEPWIKI_CANDIDATES count={len(candidates)}")
    return 0


def _cmd_badge(args: argparse.Namespace) -> int:
    if not REPO_RE.match(args.repo or ""):
        print(f"deepwiki: not owner/repo: {args.repo}", file=sys.stderr)
        return EXIT_USAGE
    owner, _, repo = args.repo.partition("/")
    print(badge_markdown(owner, repo))
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="deepwiki", add_help=True, description=TOOL_SUMMARY)
    sub = parser.add_subparsers(dest="command")

    detect = sub.add_parser("detect", help="ask the DeepWiki oracle about one owner/repo")
    detect.add_argument("repo")
    detect.add_argument("--mcp-url", default=None)
    detect.add_argument("--timeout", type=float, default=None)
    detect.add_argument("--control", default=None)
    detect.add_argument("--no-control", action="store_true")
    detect.add_argument("--json", action="store_true")

    sync = sub.add_parser("sync", help="write the badge into a README when, and only when, it is verified")
    sync.add_argument("--root", default=".")
    sync.add_argument("--readme", default=None)
    sync.add_argument("--repo", default=None)
    sync.add_argument("--offline", action="store_true")
    sync.add_argument("--dry-run", action="store_true")
    sync.add_argument("--timeout", type=float, default=None)
    sync.add_argument("--mcp-url", default=None)
    sync.add_argument("--control", default=None)
    sync.add_argument("--no-control", action="store_true")
    sync.add_argument("--max-probes", type=int, default=None)
    sync.add_argument("--lock-wait", type=float, default=None)
    sync.add_argument("--strict", action="store_true")
    sync.add_argument("--quiet", action="store_true")

    cands = sub.add_parser("candidates", help="print the resolved identity candidates in probe order")
    cands.add_argument("--root", default=".")

    badge = sub.add_parser("badge", help="print the canonical badge line for one owner/repo")
    badge.add_argument("repo")

    return parser


def main(argv: list[str] | None = None) -> int:
    arguments = list(sys.argv[1:] if argv is None else argv)
    parser = build_parser()
    try:
        args = parser.parse_args(arguments)
    except SystemExit as exc:
        # argparse exits 2 for every usage problem and 0 for --help. This CLI's documented contract is 64
        # (EX_USAGE) for a usage error, so the two are separated here rather than leaking argparse's convention.
        code = int(exc.code or 0)
        return code if code == 0 else EXIT_USAGE
    command = getattr(args, "command", None)
    if command == "detect":
        return _cmd_detect(args)
    if command == "sync":
        return _cmd_sync(args, arguments)
    if command == "candidates":
        return _cmd_candidates(args)
    if command == "badge":
        return _cmd_badge(args)
    parser.print_help(sys.stderr)
    return EXIT_USAGE


if __name__ == "__main__":
    sys.exit(main())
