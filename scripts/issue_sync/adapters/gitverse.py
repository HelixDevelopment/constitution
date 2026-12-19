"""GitVerse issues adapter. Docs list GET/POST /repos/{o}/{r}/issues and PATCH .../issues/{n}; no `state` field is documented, so closing is UNKNOWN
and every write capability stays False until a live create + read-back proves it. Requires header Accept: application/vnd.gitverse.object+json
version=1.

GitVerse issues adapter (a Gitea subclass).

Purpose:
  Reuses the Gitea request shapes on GitVerse's `api_base` and overrides the two
  points where GitVerse differs: pagination in `list_issues`, and the fact that
  closing and reopening are UNDOCUMENTED, so `can_close` and `can_reopen` are forced
  False even when the host is proven.

Usage:
  Library, no CLI. Constructed by `registry.make(...)` from the `hosts.tsv` row.

Inputs:
  A transport callable, `api_base`, `owner`, `repo`
  writes take a title, body, label
  list or target state.

Outputs:
  The normalised issue dict, `repo_info`'s `{exists, private, issues_enabled}`, or an
  `AdapterError` -- including `capability_unverified:can_close` / `:can_reopen`, which
  is the honest answer when a close is requested on this provider.

Side-effects:
  HTTP only, through the supplied transport.

Dependencies:
  `issue_sync.adapters.gitea` and `issue_sync.adapters.base`.

Cross-references:
  docs/scripts/issue_sync.md
  docs/scripts/base.md
  Constitution.md 11.4.300(C) and
  11.4.300(G).
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
from typing import ClassVar

from .base import AdapterError
from .gitea import Gitea


class GitVerse(Gitea):
    provider = "gitverse"
    api_base = "https://api.gitverse.ru"
    default_headers: ClassVar[dict] = {"Accept": "application/vnd.gitverse.object+json;version=1", "Content-Type": "application/json"}

    def __init__(self, transport, api_base=None, proven=False):
        super().__init__(transport, api_base, proven=False)   # the Gitea base is never told `proven`: GitVerse closing is undocumented
        self.capabilities = dict(self.capabilities, can_close=False, can_reopen=False)
        if proven:
            self.capabilities.update(can_create=True, can_update=True)

    def list_issues(self, owner, repo):
        """GitVerse rejects the Gitea query (`limit` is a VALIDATION_ERROR 400, `type=issues` answers 403); it takes `per_page` and `page`, and the list
        holds issues and pull requests together, so entries carrying `pull_request` are dropped."""
        out, page = [], 1
        while True:
            js, _ = self._call("GET", f"/repos/{owner}/{repo}/issues?state=all&per_page=50&page={page}")
            if not isinstance(js, list):
                raise AdapterError("malformed_body")
            out += [self.norm(i) for i in js if "pull_request" not in i]
            if len(js) < 50:
                return out
            page += 1
