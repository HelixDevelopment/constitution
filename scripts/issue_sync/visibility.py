"""Visibility resolution and the owning-repo routing rule (anchor 11.4.300(D)). Undetermined visibility BLOCKS; never defaults to public.

Visibility resolution and the owning-repo routing rule (anchor 11.4.300(D)).

Purpose:
  Decides whether an item owned by one repository may be written to a given tracker.
  Only the owning repository's own trackers are allowed -- on any host, matched by
  owner and repository name -- both visibilities must be DETERMINED, and a private item
  never reaches a public tracker. Undetermined visibility BLOCKS
  it never defaults to
  public.

Usage:
  Library
  no CLI. `canonical_repo(url)` -> `(host, owner, repo)` or `None`
  `resolve(probe, repo=None)` -> `public | private | undetermined`;
  `allowed_target(owner_repo, target_repo, owner_vis, target_vis)` -> `(ok, reason)`;
  `owning_repo(atm_id, sub_projects, db_repo=None)`
  `is_third_party(atm_id, prefixes)`.

Inputs:
  Repository URLs in scp-like or URL form (`git@host:org/repo.git`,
  `https://host/org/repo`), GitLab issue web paths (`group/proj/-/issues`), a live
  `probe` callable returning `{"private": bool}`, and the prefix routing map.

Outputs:
  Reasons from a closed set: `ok`, `visibility-undetermined`, `not-owning-repo`,
  `private-to-public`. `canonical_repo` returns `None` for anything that is not a repo
  URL, so a malformed argument blocks rather than matching something by accident.

Side-effects:
  `resolve` calls the caller's `probe` (which may do I/O); nothing else touches the
  network or disk.

Dependencies:
  Python standard library (`re`).

Cross-references:
  docs/scripts/visibility.md
  docs/scripts/issue_sync.md
  docs/scripts/engine.md
  Constitution.md 11.4.300(D), 11.4.300(H).
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import re

_SCP = re.compile(r"^(?:[\w.-]+@)?([\w.-]+):(?!//)/?(.+)$")
_NESTED_HOSTS = {"gitlab.com"}          # hosts with nested groups: the owner keeps the WHOLE group path
_URL = re.compile(r"^(?:https?|ssh|git)://(?:[^@/]+@)?([^/:]+)(?::\d+)?/(.+)$")


def canonical_repo(url):
    """(host, owner, repo) lower-cased, .git stripped; None when the URL is not a repo URL."""
    m = _URL.match(url or "") or _SCP.match(url or "")
    if not m:
        return None
    host, path = m.group(1).lower(), m.group(2).strip("/")
    path = path.removesuffix(".git")
    parts = path.split("/")
    if "-" in parts:                      # GitLab web path 'group/proj/-/issues': only what precedes '/-/' names the project
        parts = parts[:parts.index("-")]
    if len(parts) < 2 or not all(parts):
        return None
    if host not in _NESTED_HOSTS and len(parts) != 2:
        return None                       # flat namespaces: 'org/repo/issues' is NOT a repo named 'issues'
    return (host, "/".join(parts[:-1]).lower(), parts[-1].lower())


def resolve(probe, repo=None):
    """probe(repo) -> {'private': bool} read from the live provider answer, or None. Anything else is undetermined."""
    try:
        ans = probe(repo)
    except Exception:  # noqa: BLE001 — a failing probe is a could-not-determine, never a guess
        return "undetermined"
    if not isinstance(ans, dict) or not isinstance(ans.get("private"), bool):
        return "undetermined"
    return "private" if ans["private"] else "public"


def allowed_target(owner_repo, target_repo, owner_vis, target_vis):
    """May an item owned by owner_repo be written to target_repo? Returns (ok, reason).
    Only the owning repository's own trackers (any host mirror of it: same owner/repo name) are allowed; both
    visibilities must be determined
    a private item never reaches a public tracker."""
    if owner_vis == "undetermined" or target_vis == "undetermined" or owner_vis not in ("public", "private") or target_vis not in ("public", "private"):
        return False, "visibility-undetermined"
    if owner_repo is None or target_repo is None or tuple(owner_repo[1:]) != tuple(target_repo[1:]):
        return False, "not-owning-repo"
    if owner_vis == "private" and target_vis == "public":
        return False, "private-to-public"
    return True, "ok"


def owning_repo(atm_id, sub_projects, db_repo=None):
    """Prefix -> owning repo through the sub_projects map; ids with no mapped prefix belong to the repo whose DB holds them
    (routing is by DB location when the prefix is the repo's own, e.g. CON in the constitution DB). None = unroutable (blocked)."""
    prefix = atm_id.split("-", 1)[0].upper()
    if prefix in sub_projects:
        return sub_projects[prefix]
    return db_repo


def is_third_party(atm_id, third_party_prefixes):
    return atm_id.split("-", 1)[0].upper() in third_party_prefixes
