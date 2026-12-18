"""GitLab REST v4 issues adapter. Project addressed by URL-encoded path; issue identity is iid; close/reopen via state_event.

GitLab REST v4 issues adapter.

Purpose:
  Builds GitLab's requests (the project is addressed by URL-encoded path, the issue
  identity is the `iid`, and list paging is by the `x-next-page` header) and normalises
  the answers. `can_list` is a proven read verb
  writes are declared in
  `write_capabilities` and enabled only for a proven host.

Usage:
  Library, no CLI. Constructed by `registry.make(...)`, never by hand in normal use.

Inputs:
  A transport callable, `api_base`, `owner`, `repo`, and for writes a title, body,
  label list, `iid` or target state.

Outputs:
  The normalised issue dict, `repo_info`'s `{exists, private, issues_enabled}` (the
  `visibility` field decides private/public), or an `AdapterError`.

Side-effects:
  HTTP only, through the supplied transport.

Dependencies:
  `issue_sync.adapters.base`
  the GitLab v4 project and issue endpoints.

Cross-references:
  docs/scripts/issue_sync.md
  docs/scripts/base.md
  docs/scripts/visibility.md
  (GitLab nested-group URLs)
  Constitution.md 11.4.300(C).
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import urllib.parse
from typing import ClassVar

from .base import Adapter, AdapterError


class GitLab(Adapter):
    provider = "gitlab"
    api_base = "https://gitlab.com/api/v4"
    # Reads proven by the read-only probe; writes UNCONFIRMED until proven (see GitHub adapter and issue_sync_proven.tsv).
    capabilities = {"can_list": True, "can_create": False, "can_update": False, "can_close": False, "can_reopen": False, "can_label": False, "not_planned": False}  # noqa: RUF012 — copy-on-init template, never mutated in place
    write_capabilities: ClassVar[dict] = {"can_create": True, "can_update": True, "can_close": True, "can_reopen": True, "can_label": True}
    auth_header = staticmethod(lambda t: {"PRIVATE-TOKEN": t})

    @staticmethod
    def _p(owner, repo):
        return urllib.parse.quote(f"{owner}/{repo}", safe="")

    @staticmethod
    def norm(j):
        return {"number": j["iid"], "url": j["web_url"], "title": j["title"], "body": j.get("description") or "",
                "state": "open" if j["state"] == "opened" else "closed", "labels": sorted(j.get("labels", []))}

    def repo_info(self, owner, repo):
        st, _, js = self.t("GET", f"{self.api_base}/projects/{self._p(owner, repo)}", self.default_headers, None)
        if st == 404:
            return {"exists": False, "private": None, "issues_enabled": None}
        if st != 200 or not isinstance(js, dict):
            raise AdapterError(f"unexpected_status_{st}", st)
        vis = str(js.get("visibility"))   # 'internal' (any signed-in user) and unknown values are undetermined, never private
        return {"exists": True, "private": {"private": True, "public": False}.get(vis), "issues_enabled": js.get("issues_access_level") not in (None, "disabled") if "issues_access_level" in js else None}

    def list_issues(self, owner, repo):
        out, page = [], 1
        while True:
            js, _ = self._call("GET", f"/projects/{self._p(owner, repo)}/issues?state=all&per_page=100&page={page}")
            out += [self.norm(i) for i in js]
            if len(js) < 100:
                return out
            page += 1

    def create_issue(self, owner, repo, title, body, labels):
        js, _ = self._call("POST", f"/projects/{self._p(owner, repo)}/issues", {"title": title, "description": body, "labels": ",".join(labels)})
        return self.norm(js)

    def update_issue(self, owner, repo, number, title, body, labels):
        # NOTE: `labels` REPLACES the issue's whole label set (mirror semantics: the DB is truth).
        js, _ = self._call("PUT", f"/projects/{self._p(owner, repo)}/issues/{number}", {"title": title, "description": body, "labels": ",".join(labels)})
        return self.norm(js)

    def set_state(self, owner, repo, number, state, not_planned=False):
        js, _ = self._call("PUT", f"/projects/{self._p(owner, repo)}/issues/{number}", {"state_event": "reopen" if state == "open" else "close"})
        return self.norm(js)
