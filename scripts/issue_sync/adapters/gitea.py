"""Gitea / Forgejo (m3w, Codeberg) issues adapter. Create and edit are documented; the `state` field on edit and `has_issues` are standard Gitea
but NOT proven here, so every write capability stays False (leg UNCONFIRMED) until a live create + read-back proves it (anchor 11.4.300(G));
`proven=True` is passed only by a caller holding that live evidence.

Gitea / Forgejo (m3w, Codeberg) issues adapter.

Purpose:
  Builds Gitea's REST requests and normalises its answers. Reads (`can_list`) are
  proven
  every write verb is declared in `write_capabilities` but stays disabled
  unless the host is `proven`, so an unproven Gitea leg is reported UNCONFIRMED
  instead of being called in sync.

Usage:
  Library, no CLI. `registry.make(host, transport_factory)` constructs it from the row
  in `config/forge/hosts.tsv`
  the class is not meant to be instantiated directly by a
  caller. `repo_info`, `list_issues`, `create_issue`, `update_issue` and `set_state`
  follow the contract in `adapters/base.py`
  `_need(cap)` raises
  `capability_unverified:<cap>` before a disabled verb can be attempted.

Inputs:
  A transport callable, `api_base` from `hosts.tsv`, `owner`, `repo`, and for writes a
  title, body, label list or target state.

Outputs:
  The normalised issue dict, `repo_info`'s `{exists, private, issues_enabled}`, or an
  `AdapterError`.

Side-effects:
  HTTP only, and only through the transport it was given.

Dependencies:
  `issue_sync.adapters.base`
  provider documented at the `api_base` in `hosts.tsv`.

Cross-references:
  docs/scripts/issue_sync.md
  docs/scripts/base.md
  Constitution.md 11.4.300(C).
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
from .base import Adapter, AdapterError


class Gitea(Adapter):
    provider = "gitea"
    api_base = "https://codeberg.org/api/v1"
    auth_header = staticmethod(lambda t: {"Authorization": "token " + t})

    def __init__(self, transport, api_base=None, proven=False):
        super().__init__(transport, api_base)
        self.capabilities = dict(Adapter.capabilities, can_list=True)   # reads proven by the probe; writes only through `proven`
        if proven:
            self.capabilities.update(can_create=True, can_update=True, can_close=True, can_reopen=True, can_label=True)

    @staticmethod
    def norm(j):
        return {"number": j["number"], "url": j["html_url"], "title": j["title"], "body": j.get("body") or "", "state": j["state"],
                "labels": sorted(lbl["name"] for lbl in j.get("labels", []))}

    def repo_info(self, owner, repo):
        st, _, js = self.t("GET", f"{self.api_base}/repos/{owner}/{repo}", self.default_headers, None)
        if st == 404:
            return {"exists": False, "private": None, "issues_enabled": None}
        if st != 200 or not isinstance(js, dict):
            raise AdapterError(f"unexpected_status_{st}", st)
        return {"exists": True, "private": None if js.get("internal") else js.get("private"), "issues_enabled": js.get("has_issues")}

    def list_issues(self, owner, repo):
        out, page = [], 1
        while True:
            js, _ = self._call("GET", f"/repos/{owner}/{repo}/issues?state=all&type=issues&limit=50&page={page}")
            out += [self.norm(i) for i in js]
            if len(js) < 50:
                return out
            page += 1

    def _need(self, cap):
        if not self.capabilities[cap]:
            raise AdapterError("capability_unverified:" + cap)

    def create_issue(self, owner, repo, title, body, labels):
        self._need("can_create")
        js, _ = self._call("POST", f"/repos/{owner}/{repo}/issues", {"title": title, "body": body})
        return self.norm(js)

    def update_issue(self, owner, repo, number, title, body, labels):
        self._need("can_update")
        js, _ = self._call("PATCH", f"/repos/{owner}/{repo}/issues/{number}", {"title": title, "body": body})
        return self.norm(js)

    def set_state(self, owner, repo, number, state, not_planned=False):
        self._need("can_close")
        js, _ = self._call("PATCH", f"/repos/{owner}/{repo}/issues/{number}", {"state": state})
        return self.norm(js)
