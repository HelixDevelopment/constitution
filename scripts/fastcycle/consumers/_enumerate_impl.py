#!/usr/bin/env python3
"""_enumerate_impl.py - real implementation behind consumers/enumerate.sh
(T-G03/T170; contract consumer-audit-and-migration.md CA-001..CA-005;
guarded by tests/test_consumer_enumerate_red.sh, T166; FR-024, SC-010).

CA-001 sources, implemented as three independent, cross-checked probes:
  Source 1 (authoritative, DEC-24): direct GitHub API probe
    (`gh api repos/<org>/<repo>/contents/constitution`) of every repo in
    every configured `consumers.github_orgs` org, looking for a root-path
    entry whose `type` is `submodule`.
  Source 2: the SAME probe against GitLab via `glab` for every configured
    `consumers.gitlab_orgs` group; a group/namespace that does not exist
    is not an error (most of these orgs are GitHub-only) -- reported
    per-org as no hits, never a crash.
  Source 3: local filesystem scan of `consumers.local_clone_roots` (depth
    1): a `constitution` gitlink at HEAD -> consumer_kind=submodule; a
    CLAUDE.md carrying the literal inheritance-pointer heading with no
    such gitlink -> consumer_kind=text-only-inheritance.

CA-002 union + cross-check: the project set is the union of all three
sources, keyed by canonical project_id (CA-003 redirects applied); each
project records which sources hit it (source_agreement). GitHub code
search is never used as a source here (CA-002); T166's own RED test
records it as the required failed needle independently.

CA-004 needles: `consumers.known_consumer` MUST be present and
`consumers.known_non_consumer` MUST be absent from the final project set,
else exit 3 (fail loud, never a silent wrong answer).

Reachability (§11.4.201(6), T177 Round 1 B1 fix): a `gh`/`glab` call that
fails for ANY reason other than a genuine HTTP 404 (auth failure, rate
limit, network error, malformed response) MUST NOT be silently folded
into "zero hits" -- that is exactly the false-null this constitution
forbids. Every such failure is recorded, per org (and per repo for the
submodule probe), in the output doc's `source_reachability` block, and
the run exits loudly (5) rather than reporting a quietly-undercounted
project set as if it were complete. A REAL HTTP 404 is a normal negative
ONLY where absence is expected: a GitLab group (CA-002) or a repo's
`contents/constitution` path; an empty GitHub repo's HTTP 409 is likewise
a confirmed absence. A 404 on one of this project's OWN configured GitHub
owning orgs is NOT -- it means the configured name is wrong and is
recorded degraded as `repo-list-org-not-found` (T177 Round 3 finding 10).

Exit codes (contract "Exit codes"): 0 ok; 1 --determinism-check mismatch;
2 usage/config error; 3 needle failure (CA-004); 4 all sources
unreachable (no source could be probed at all); 5 one or more probes
degraded (partial enumeration -- the project set is real but incomplete,
and MUST NOT be trusted as the full SC-010 denominator).
"""

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 (canonical git-env hermetic scrub line; git_env_class_census.py matches this exact .split() form)
    _ge_os.environ.pop(_ge_v, None)
import argparse
import concurrent.futures
import hashlib
import json
import os
import re
import subprocess
import sys
import urllib.parse

try:
    import yaml
except ImportError:
    print(
        "_enumerate_impl.py: PyYAML is required (python3 -m pip install pyyaml)",
        file=sys.stderr,
    )
    sys.exit(2)

WORKERS = 12
GH_TIMEOUT_S = 20
# Both layouts: the standard `submodules/constitution` and the legacy
# `constitution` (heading or @import form).
INHERIT_RE = re.compile(
    r"INHERITED FROM (?:submodules/)?constitution/CLAUDE\.md|@(?:submodules/)?constitution/CLAUDE\.md"
)


sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _layout import (  #  (the ONE layout list)
    LAYOUT_RELS,
    git_env,
    local_gitlink,
    scrub_git_env,
)


def canon(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def body_hash_of(doc):
    body = {k: v for k, v in doc.items() if k != "run_meta"}
    return hashlib.sha256(canon(body).encode("utf-8")).hexdigest()


def load_config(path):
    try:
        with open(path, "r", encoding="utf-8") as fh:
            cfg = yaml.safe_load(fh)
    except OSError as exc:
        print(
            f"_enumerate_impl.py: cannot read --config {path}: {exc}", file=sys.stderr
        )
        sys.exit(2)
    consumers = (cfg or {}).get("consumers")
    if not consumers:
        print(
            f"_enumerate_impl.py: --config {path} has no top-level 'consumers' key",
            file=sys.stderr,
        )
        sys.exit(2)
    for key in (
        "github_orgs",
        "known_consumer",
        "known_non_consumer",
        "local_clone_roots",
    ):
        if key not in consumers:
            print(
                f"_enumerate_impl.py: --config {path} missing required key consumers.{key}",
                file=sys.stderr,
            )
            sys.exit(2)
    return consumers


HTTP_404_RE = re.compile(r"HTTP 404\b")
HTTP_409_EMPTY_RE = re.compile(
    r"HTTP 409\b.*[Rr]epository is empty|[Rr]epository is empty.*HTTP 409\b"
)


# (T177 Round 3: the former gh_json() helper is removed -- its only
# caller, gh_repo_list(), now parses `--jq` line output directly.)


def gh_repo_list(org):
    """Returns (repos_or_None, status). status="ok" means repos is a
    real (possibly empty) list that MAY be trusted as complete for this
    org; any other status means the call genuinely failed and repos MUST
    NOT be treated as zero -- the caller records this org as degraded,
    never silently drops it (§11.4.201(6), T177 Round 1 B1).

    T177 Round 3 finding 10: an HTTP 404 on a CONFIGURED GitHub owning
    org's repo list is NOT a normal negative. CA-002's "a missing group is
    fine" reasoning belongs to GitLab GROUPS, where most configured names
    genuinely have no GitLab presence; the `consumers.github_orgs` list is
    this project's OWN declaration of where its consumers live, so a 404
    there means the configured name is wrong (mistyped, renamed, hidden
    from this token, or a USER account rather than an org) and the run
    MUST say so -- status "org-not-found", degraded, exit 5 -- never fold
    it into "zero repos, all fine".

    T177 Round 3 minor m2: the `--jq .[].name` output is newline-delimited
    TEXT, always parsed as lines. The prior code first tried json.loads()
    on it and, when that happened to succeed -- an org whose ONLY repo has
    a numeric name such as `2048` parses as the JSON integer 2048 --
    returned an EMPTY list, silently dropping that repo."""
    try:
        proc = subprocess.run(
            ["gh", "api", f"orgs/{org}/repos", "--paginate", "--jq", ".[].name"],
            capture_output=True,
            text=True,
            timeout=120,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None, "error"
    if proc.returncode != 0:
        if HTTP_404_RE.search(proc.stderr or ""):
            return None, "org-not-found"
        return None, "error"
    return [line.strip() for line in proc.stdout.splitlines() if line.strip()], "ok"


def gh_probe_submodule(org, repo):
    """Return (True/False/None, status). True=submodule present,
    False=confirmed absent (a REAL HTTP 404), None=result unknown (auth
    failure/rate-limit/network error/timeout/malformed JSON) -- an
    unknown probe is NEVER folded into "confirmed absent"
    (§11.4.201(6), T177 Round 1 B1)."""
    # Every layout is probed (standard first); True as soon as one is a
    # submodule, False only when EVERY layout is a confirmed absence, None
    # (degraded) when any probe could not be decided and none was True.
    # An EMPTY repository (HTTP 409) has no path at all, so one 409 answer is
    # a confirmed absence for every layout -- it settles the repo at once.
    unknown = False
    for rel in LAYOUT_RELS:
        found, status = _gh_probe_path(org, repo, rel)
        if found is True:
            return True, "ok"
        if status == "empty-repo":
            return False, "ok"
        if found is None:
            unknown = True
    if unknown:
        return None, "error"
    return False, "ok"


def _gh_probe_path(org, repo, rel):
    try:
        proc = subprocess.run(
            ["gh", "api", f"repos/{org}/{repo}/contents/{rel}"],
            capture_output=True,
            text=True,
            timeout=GH_TIMEOUT_S,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None, "error"
    if proc.returncode != 0:
        if HTTP_404_RE.search(proc.stderr or ""):
            return False, "ok"
        # T177 Round 3 minor m1: GitHub answers the contents API for an
        # EMPTY repository (no commits at all) with HTTP 409 "Git
        # Repository is empty" -- such a repo genuinely has no
        # `constitution` entry (CA-001 probes non-empty repos only), so this
        # is a confirmed absence, never a degraded probe that would make
        # every run exit 5 the day any configured org gains an empty repo.
        if HTTP_409_EMPTY_RE.search(proc.stderr or ""):
            return False, "empty-repo"
        return None, "error"
    try:
        doc = json.loads(proc.stdout)
    except ValueError:
        return None, "error"
    return (isinstance(doc, dict) and doc.get("type") == "submodule"), "ok"


def source1_github(orgs):
    """Returns (hits: {project_id: True}, any_reachable: bool, degraded:
    [{"org", "repo"(optional), "reason"}]). `degraded` records every
    org/repo probe that could not be confirmed one way or the other --
    the caller MUST surface this rather than silently treat it as zero
    hits (§11.4.201(6), T177 Round 1 B1)."""
    hits = {}
    any_reachable = False
    degraded = []
    for org in orgs:
        repos, status = gh_repo_list(org)
        if status != "ok":
            degraded.append({"org": org, "reason": f"repo-list-{status}"})
            continue
        any_reachable = True
        if not repos:
            continue
        with concurrent.futures.ThreadPoolExecutor(max_workers=WORKERS) as pool:
            futs = {pool.submit(gh_probe_submodule, org, repo): repo for repo in repos}
            for fut in concurrent.futures.as_completed(futs):
                repo = futs[fut]
                try:
                    is_sub, pstatus = fut.result()
                except Exception:  # noqa: BLE001 -- deliberate broad catch at a tool boundary that reports rather than raises
                    is_sub, pstatus = None, "error"
                if pstatus != "ok":
                    degraded.append(
                        {"org": org, "repo": repo, "reason": f"probe-{pstatus}"}
                    )
                    continue
                if is_sub:
                    hits[f"{org}/{repo}"] = True
    return hits, any_reachable, degraded


def glab_json(args, timeout=GH_TIMEOUT_S):
    """Returns (parsed_out_or_None, status) -- a genuine HTTP 404 (group/project absent) is a normal
    negative ("ok", empty), any OTHER failure (auth/rate-limit/network)
    is "error" and MUST be surfaced, never silently folded into "no
    hits" (§11.4.201(6), T177 Round 1 B1).

    T177 Round 2 R2-I5 fix: a genuine rc=0 exit with TRUNCATED/malformed
    (non-JSON) stdout previously returned ("ok", None) -- a status
    INDISTINGUISHABLE from a real, successful, empty-body call, so every
    caller's `if not <result>: continue` silently folded a malformed
    response into "zero hits" (reproduced live: `glab` exiting 0 with
    truncated JSON made source2_gitlab's group-list AND tree-list probes
    both silently report zero, the whole run exiting 0 with NO degraded
    entry). A parse failure on rc=0 is now its OWN status, "malformed",
    which is != "ok" and therefore already routes through every existing
    `if status != "ok": degraded.append(...)` call site unchanged."""
    try:
        proc = subprocess.run(
            ["glab"] + args,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None, "error"
    if proc.returncode != 0:
        if HTTP_404_RE.search(proc.stderr or ""):
            return None, "http_404"
        return None, "error"
    try:
        return json.loads(proc.stdout), "ok"
    except ValueError:
        return None, "malformed"


GITLAB_PAGE_SIZE = 100
GITLAB_MAX_PAGES = (
    50  # 5000 projects/group sanity bound -- never loop forever on a misbehaving API
)


def _glab_paginated_group_projects(org):
    """Real pagination over `groups/<org>/projects` -- returns
    (projects_or_None, status), mirroring glab_json()'s own shape.

    T177 Round 2 m-R2-4 fix: `?per_page=100` with no pagination silently
    TRUNCATED any group with MORE than 100 projects to its first page --
    the SAME false-null class R2-I5 already fixed elsewhere, confirmed
    live (not merely theoretical, §11.4.6): this fleet's OWN
    `vasic-digital` GitLab group genuinely returns exactly 100 projects
    on an unpaginated call, the page-size boundary -- silently
    undercounting for as long as this tool has run. Pages are fetched
    until a page returns fewer than GITLAB_PAGE_SIZE entries (the normal
    "last page" signal) or GITLAB_MAX_PAGES is reached (a defensive
    bound, recorded as degraded rather than looping forever)."""
    all_projects = []
    page = 1
    while True:
        body, status = glab_json(
            [
                "api",
                f"groups/{org}/projects?per_page={int(GITLAB_PAGE_SIZE)}&page={int(page)}",
            ]
        )
        if status == "http_404":
            if page == 1:
                return [], "http_404"  # genuinely-absent group -- normal negative
            break  # a later page 404ing after real pages were seen is just "no more pages"
        if status == "ok" and body is not None and not isinstance(body, list):
            status = "malformed-shape"
        if status != "ok":
            return None, status
        if not body:
            break
        all_projects.extend(body)
        if len(body) < GITLAB_PAGE_SIZE:
            break
        page += 1
        if page > GITLAB_MAX_PAGES:
            return None, "pagination-limit-exceeded"
    return all_projects, "ok"


def _glab_tree_has_gitlink(pid, parent, leaf):
    """Paginated probe: does `parent` ("" = repository root) of project `pid`
    hold a gitlink entry NAMED `leaf`? Returns (found, status).

    I4 fix: the tree listing was one unpaginated call (GitLab's default page is
    20 entries), so a constitution gitlink sorted onto page 2+ of a busy
    `submodules/` (or repository root) was reported ABSENT -- the same
    false-null class m-R2-4 fixed for the group list. Pages are walked with
    per_page=GITLAB_PAGE_SIZE until a short page; GITLAB_MAX_PAGES bounds it
    (recorded degraded, never an absent). Matching is by exact entry name,
    for both layouts (the legacy probe used to list the gitlink path itself).
    """
    page = 1
    while True:
        query = f"per_page={int(GITLAB_PAGE_SIZE)}&page={int(page)}"
        if parent:
            query = "path={}&{}".format(urllib.parse.quote(parent, safe=""), query)
        tree, status = glab_json(["api", f"projects/{pid}/repository/tree?{query}"])
        if status == "http_404":
            # page 1: no such directory (normal negative); later page: no more pages
            return False, "ok"
        if status == "ok" and tree is not None and not isinstance(tree, list):
            status = "malformed-shape"
        if status != "ok":
            return False, status
        if not tree:
            return False, "ok"
        for entry in tree:
            if (
                isinstance(entry, dict)
                and entry.get("name") == leaf
                and (entry.get("mode") == "160000" or entry.get("type") == "commit")
            ):
                return True, "ok"
        if len(tree) < GITLAB_PAGE_SIZE:
            return False, "ok"
        page += 1
        if page > GITLAB_MAX_PAGES:
            return False, "pagination-limit-exceeded"


def source2_gitlab(orgs):
    """Returns (hits, any_reachable, degraded) -- see source1_github()
    for the shape of `degraded`.

    T177 Round 2 R2-I5 fix (A3): `glab_json`'s "ok" status guarantees
    valid JSON was parsed, but NOT that it parsed to the SHAPE this
    caller expects (a list of project dicts for the group-list probe, a
    list of tree-entry dicts for the tree-list probe) -- a dict-shaped
    body (reproduced live: glab returning an error-object-as-JSON with
    rc=0) previously crashed `for proj in projects: proj.get("id")` with
    an uncaught AttributeError (iterating a dict yields its STRING keys,
    which have no .get()), exiting 1 -- a code EXACTLY colliding with the
    tool's own documented --determinism-check-mismatch exit 1, and no
    --out was written at all. Both probes now explicitly require a LIST
    before iterating; a wrong-shaped "ok" body is treated as malformed
    (degraded), never crashed on and never silently skipped."""
    hits = {}
    any_reachable = False
    degraded = []
    for org in orgs:
        projects, status = _glab_paginated_group_projects(org)
        if status == "http_404":
            any_reachable = True  # a genuinely-absent group is a normal negative
            continue
        if status != "ok":
            degraded.append({"org": org, "reason": f"group-list-{status}"})
            continue
        any_reachable = True
        if not projects:
            continue
        for proj in projects:
            if not isinstance(proj, dict):
                degraded.append({"org": org, "reason": "group-list-malformed-entry"})
                continue
            pid = proj.get("id")
            path_with_ns = proj.get("path_with_namespace")
            if pid is None or not path_with_ns:
                continue
            # Every layout (standard first): list the PARENT directory (the
            # repository root for the legacy `constitution`), paginated, and
            # look for a gitlink entry NAMED like the layout's leaf.
            # A layout probe that could not be decided is recorded degraded ONLY
            # when no other layout of the SAME repository settles it with a
            # found gitlink (a later layout finding it makes the first probe's
            # failure moot; the result is no longer partial for this repo).
            repo_degraded = []
            repo_found = False
            for rel in LAYOUT_RELS:
                parent, _, leaf = rel.rpartition("/")
                found, tree_status = _glab_tree_has_gitlink(pid, parent, leaf)
                if tree_status != "ok":
                    repo_degraded.append(
                        {
                            "org": org,
                            "repo": path_with_ns,
                            "reason": f"tree-{tree_status}",
                        }
                    )
                    continue
                if found:
                    hits[path_with_ns] = True
                    repo_found = True
                    break
            if not repo_found:
                degraded.extend(repo_degraded)
    return hits, any_reachable, degraded


def source3_local(roots):
    hits = {}  # project_id -> {"kind": ..., "checkouts": [...]}
    any_reachable = False
    import os

    for root in roots:
        if not os.path.isdir(root):
            continue
        any_reachable = True
        try:
            entries = sorted(os.listdir(root))
        except OSError:
            continue
        for name in entries:
            path = os.path.join(root, name)
            gitdir = os.path.join(path, ".git")
            if not (os.path.isdir(gitdir) or os.path.isfile(gitdir)):
                continue
            project_id = _local_project_id(path)
            if project_id is None:
                continue
            kind = _classify_local(path)
            if kind is None:
                continue
            entry = hits.setdefault(project_id, {"kind": kind, "checkouts": []})
            if kind == "submodule":
                entry["kind"] = "submodule"
            path_abs = os.path.abspath(path)
            if path_abs not in entry["checkouts"]:
                entry["checkouts"].append(path_abs)
    return hits, any_reachable


# A genuine git-hosting remote: git@host:org/repo(.git) or
# scheme://host/.../org/repo(.git) or ssh://git@host[:port]/org/repo. A
# bare local filesystem path (e.g. a clone-of-a-clone whose "origin" is a
# sibling checkout's own working directory, confirmed live on this host --
# track2/3/4's helix_ota clones point at /mnt/track1/helix_ota) is NOT a
# canonical project identity and MUST NOT be parsed as one (§11.4.6: a
# wrong project_id is worse than a missing local_checkouts entry for that
# one clone -- CA-003 identity resolution is host-based, never path-based).
REMOTE_URL_RE = re.compile(
    r"^(?:[a-zA-Z][a-zA-Z0-9+.-]*://|[A-Za-z0-9_.-]+@)[^/:]+[:/]([^/:]+)/([^/]+?)(?:\.git)?/?$"
)


def _local_project_id(path):
    try:
        proc = subprocess.run(
            ["git", "-C", path, "remote", "get-url", "origin"],
            capture_output=True,
            text=True,
            timeout=5,
            env=git_env(),
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    if proc.returncode != 0:
        return None
    url = proc.stdout.strip()
    m = REMOTE_URL_RE.match(url)
    if not m:
        return None
    return f"{m.group(1)}/{m.group(2)}"


def _classify_local(path):
    rel, _sha = local_gitlink(path)
    if rel is not None:
        return "submodule"
    claude_md = None
    for candidate in ("CLAUDE.md",):
        p = f"{path}/{candidate}"
        try:
            with open(p, "r", encoding="utf-8", errors="replace") as fh:
                claude_md = fh.read()
        except OSError:
            continue
    if claude_md and INHERIT_RE.search(claude_md):
        return "text-only-inheritance"
    return None


def apply_redirects(project_id, redirects):
    return redirects.get(project_id, project_id)


def build_projects(gh_hits, gl_hits, local_hits, redirects):
    canonical = {}

    def get(pid):
        cpid = apply_redirects(pid, redirects)
        return canonical.setdefault(
            cpid,
            {
                "project_id": cpid,
                "enumeration_sources": [],
                "consumer_kind": "submodule",
                "local_checkouts": [],
            },
        )

    for pid in gh_hits:
        rec = get(pid)
        rec["enumeration_sources"].append(
            {"source": "github-api-root-constitution", "hit": True}
        )
    for pid in gl_hits:
        rec = get(pid)
        rec["enumeration_sources"].append({"source": "gitlab-api", "hit": True})
    for pid, info in local_hits.items():
        rec = get(pid)
        rec["enumeration_sources"].append({"source": "local-clone", "hit": True})
        if info["kind"] == "text-only-inheritance" and not any(
            s["source"] == "github-api-root-constitution"
            for s in rec["enumeration_sources"]
        ):
            rec["consumer_kind"] = "text-only-inheritance"
            rec["enumeration_sources"].append(
                {"source": "text-only-pointer", "hit": True}
            )
        for cp in info["checkouts"]:
            if cp not in rec["local_checkouts"]:
                rec["local_checkouts"].append(cp)

    projects = sorted(canonical.values(), key=lambda p: p["project_id"])
    for p in projects:
        p["enumeration_sources"].sort(key=lambda s: s["source"])
        p["local_checkouts"].sort()
    return projects


def summarize(projects):
    multi = sum(
        1
        for p in projects
        if len({s["source"] for s in p["enumeration_sources"]} - {"text-only-pointer"})
        >= 2
    )
    text_only = sum(
        1 for p in projects if p["consumer_kind"] == "text-only-inheritance"
    )
    single = len(projects) - multi - text_only
    return {
        "multi_source": multi,
        "single_source": max(single, 0),
        "text_only": text_only,
    }


def run_once(cfg):
    gh_hits, gh_reach, gh_degraded = source1_github(cfg["github_orgs"])
    gl_hits, gl_reach, gl_degraded = source2_gitlab(cfg.get("gitlab_orgs") or [])
    local_hits, local_reach = source3_local(cfg["local_clone_roots"])
    if not (gh_reach or gl_reach or local_reach):
        print("_enumerate_impl.py: all sources unreachable", file=sys.stderr)
        sys.exit(4)
    redirects = cfg.get("redirects") or {}
    projects = build_projects(gh_hits, gl_hits, local_hits, redirects)
    degraded = gh_degraded + gl_degraded
    doc = {
        "schema": "consumers/v1",
        "projects": projects,
        "source_agreement": summarize(projects),
        "source_reachability": {
            "github_degraded": gh_degraded,
            "gitlab_degraded": gl_degraded,
        },
        "run_meta": {},
    }
    doc["body_hash"] = body_hash_of(doc)

    known_consumer = apply_redirects(cfg["known_consumer"], redirects)
    known_non_consumer = apply_redirects(cfg["known_non_consumer"], redirects)
    ids = {p["project_id"] for p in projects}
    if known_consumer not in ids:
        print(
            f"_enumerate_impl.py: CA-004 needle failure: known_consumer {known_consumer} is absent from the enumeration",
            file=sys.stderr,
        )
        sys.exit(3)
    if known_non_consumer in ids:
        print(
            f"_enumerate_impl.py: CA-004 needle failure: known_non_consumer {known_non_consumer} was listed as a consumer",
            file=sys.stderr,
        )
        sys.exit(3)
    return doc, degraded


def main():
    scrub_git_env()
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--determinism-check", action="store_true")
    args = ap.parse_args()

    cfg = load_config(args.config)
    doc, degraded = run_once(cfg)

    if args.determinism_check:
        doc2, _degraded2 = run_once(cfg)
        if body_hash_of(doc) != body_hash_of(doc2):
            print(
                "_enumerate_impl.py: determinism check FAILED (body_hash differs between two runs)",
                file=sys.stderr,
            )
            sys.exit(1)

    try:
        with open(args.out, "w", encoding="utf-8") as fh:
            json.dump(
                doc, fh, sort_keys=True, separators=(",", ":"), ensure_ascii=False
            )
    except OSError as exc:
        # A missing directory, a full disk or a permission problem used to escape as a
        # raw traceback. Name the file and the reason instead: the caller needs to know
        # WHICH path it could not write, and a traceback buries that.
        print(
            f"_enumerate_impl.py: cannot write --out {args.out!r}: {exc}",
            file=sys.stderr,
        )
        sys.exit(2)

    if degraded:
        # §11.4.201(6): a partial enumeration is written (every source
        # that DID succeed is still real, useful data) but the run
        # exits loudly so a caller never silently trusts an undercounted
        # project set as complete (T177 Round 1 B1).
        print(
            f"_enumerate_impl.py: {len(degraded)} probe(s) degraded (auth/rate-limit/network -- NOT a confirmed absence); see --out's source_reachability block; the written project set is real but INCOMPLETE:",
            file=sys.stderr,
        )
        for d in degraded:
            print(f"  degraded: {json.dumps(d, sort_keys=True)}", file=sys.stderr)
        sys.exit(5)

    sys.exit(0)


if __name__ == "__main__":
    main()
