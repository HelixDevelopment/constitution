"""GitHub REST v3 issues adapter. Docs: create POST /repos/{o}/{r}/issues; PATCH state open|closed, state_reason completed|not_planned|reopened.

GitHub REST v3 issues adapter.

Purpose:
  Builds GitHub's issue requests and normalises its answers into the contract shape.
  `can_list` and `list_comments` are read verbs proven by a read-only probe
  every
  write verb is declared in `write_capabilities` and is enabled only for a host listed
  as proven, so an unproven GitHub leg can never be written to.

Usage:
  Library, no CLI and no arguments of its own. Constructed by
  `registry.make(host, transport_factory, proven=...)` from the `hosts.tsv` row, which
  also decides the token variable names.

Inputs:
  A transport callable, `api_base`, `owner`, `repo`, and for writes a title, body,
  label list, issue number or target state.

Outputs:
  The normalised issue dict
  `repo_info`'s `{exists, private, issues_enabled}`;
  `list_comments`'s list of `{id, body}` comment records; or an `AdapterError`.

Side-effects:
  HTTP only, through the supplied transport.

Dependencies:
  `issue_sync.adapters.base`
  the GitHub REST v3 issues endpoints.

Cross-references:
  docs/scripts/issue_sync.md
  docs/scripts/base.md
  Constitution.md 11.4.300(C) and
  11.4.296 (GitHub Issues as a source of workable items).
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
from typing import ClassVar

from .base import Adapter, AdapterError


class GitHub(Adapter):
    provider = "github"
    api_base = "https://api.github.com"
    default_headers: ClassVar[dict] = {"Accept": "application/vnd.github+json", "Content-Type": "application/json", "X-GitHub-Api-Version": "2022-11-28"}
    # Reads are proven by the recorded read-only live probe; every write verb is UNCONFIRMED until a recorded live create + read-back
    # lists this host in config/forge/issue_sync_proven.tsv (then `proven=True` enables write_capabilities).
    capabilities = {"can_list": True, "can_create": False, "can_update": False, "can_close": False, "can_reopen": False, "can_label": False, "not_planned": False}  # noqa: RUF012 — copy-on-init template, never mutated in place
    write_capabilities: ClassVar[dict] = {"can_create": True, "can_update": True, "can_close": True, "can_reopen": True, "can_label": True, "not_planned": True}

    @staticmethod
    def norm(j):
        return {"number": j["number"], "url": j["html_url"], "title": j["title"], "body": j.get("body") or "",
                "state": j["state"], "labels": sorted(lbl["name"] if isinstance(lbl, dict) else lbl for lbl in j.get("labels", [])),
                "comments": j.get("comments", 0), "assignees": sorted(a.get("login", "") for a in (j.get("assignees") or []) if isinstance(a, dict))}

    def repo_info(self, owner, repo):
        st, _, js = self.t("GET", f"{self.api_base}/repos/{owner}/{repo}", self.default_headers, None)
        if st == 404:
            return {"exists": False, "private": None, "issues_enabled": None}
        if st != 200 or not isinstance(js, dict):
            raise AdapterError(f"unexpected_status_{st}", st)
        priv = None if js.get("visibility") == "internal" else js.get("private")   # internal = readable by every org member: not 'private'
        return {"exists": True, "private": priv, "issues_enabled": js.get("has_issues")}

    def list_issues(self, owner, repo):
        out, page = [], 1
        while True:
            js, _ = self._call("GET", f"/repos/{owner}/{repo}/issues?state=all&per_page=100&page={page}")
            out += [self.norm(i) for i in js if "pull_request" not in i]
            if len(js) < 100:
                return out
            page += 1

    def list_comments(self, owner, repo, number):
        """READ-ONLY (inbound intake, C7): -> [{id, author, body}] of one issue's comments. Never writes."""
        out, page = [], 1
        while True:
            js, _ = self._call("GET", f"/repos/{owner}/{repo}/issues/{number}/comments?per_page=100&page={page}")
            out += [{"id": c["id"], "author": (c.get("user") or {}).get("login", ""), "body": c.get("body") or ""} for c in js]
            if len(js) < 100:
                return out
            page += 1

    def create_issue(self, owner, repo, title, body, labels):
        js, _ = self._call("POST", f"/repos/{owner}/{repo}/issues", {"title": title, "body": body, "labels": labels})
        return self.norm(js)

    def update_issue(self, owner, repo, number, title, body, labels):
        # NOTE: `labels` REPLACES the issue's whole label set (mirror semantics: the DB is truth, a hand-added label is removed on the next sync).
        js, _ = self._call("PATCH", f"/repos/{owner}/{repo}/issues/{number}", {"title": title, "body": body, "labels": labels})
        return self.norm(js)

    def set_state(self, owner, repo, number, state, not_planned=False):
        b = {"state": state}
        b["state_reason"] = "reopened" if state == "open" else ("not_planned" if not_planned else "completed")
        js, _ = self._call("PATCH", f"/repos/{owner}/{repo}/issues/{number}", b)
        return self.norm(js)
