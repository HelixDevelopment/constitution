"""GitFlic issues adapter (anchor 11.4.300(C),(G)). Endpoints are from the GitFlic REST docs (docs.gitflic.ru/latest/api/issue/):
GET /project/{o}/{p}/issue (HAL page: page/size params, `_embedded.issueModelList`), POST .../issue, PUT .../issue/{localId}/edit.
There is NO separate close verb: closing is the same PUT /edit with `status.id` CLOSED (cancelled) or COMPLETED, reopening is OPEN.
Auth is `Authorization: token <t>` (a Bearer header answers 403). Create and edit need `assignedUsers: []` in the body (422 without it).
Labels are addressed by id on this host, so label writes are NOT used (can_label stays False). Every write verb stays UNCONFIRMED until a
recorded live create + read-back lists the host in config/forge/issue_sync_proven.tsv
`proven=True` is passed only by a caller holding it."""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
from typing import ClassVar

from .base import Adapter, AdapterError

_OPEN = ("OPEN", "IN_PROGRESS")


class GitFlic(Adapter):
    provider = "gitflic"
    api_base = "https://api.gitflic.ru"
    default_headers: ClassVar[dict] = {"Accept": "application/json", "Content-Type": "application/json"}
    transport_auth = staticmethod(lambda t: {"Authorization": "token " + t})
    capabilities = dict(Adapter.capabilities, can_list=True)       # noqa: RUF012 — copy-on-init template, never mutated in place
    write_capabilities: ClassVar[dict] = {"can_create": True, "can_update": True, "can_close": True, "can_reopen": True}   # not_planned stays False: CLOSED is not live-proven

    @staticmethod
    def norm(j, owner, repo):
        sid = (j.get("status") or {}).get("id")
        return {"number": int(j["localId"]), "url": f"https://gitflic.ru/project/{owner}/{repo}/issue/{j['localId']}",
                "title": j["title"], "body": j.get("description") or "", "state": "open" if sid in _OPEN else "closed",
                "labels": sorted((lbl.get("title") or "") for lbl in j.get("labels") or [])}

    def repo_info(self, owner, repo):
        st, _, js = self.t("GET", f"{self.api_base}/project/{owner}/{repo}", self.default_headers, None)
        if st == 404:
            return {"exists": False, "private": None, "issues_enabled": None}
        if st != 200 or not isinstance(js, dict) or not isinstance(js.get("private"), bool):
            raise AdapterError(f"unexpected_status_{st}", st)
        return {"exists": True, "private": js["private"], "issues_enabled": None}   # no issues-enabled flag is exposed: unknown, not False

    def list_issues(self, owner, repo):
        out, page = [], 0
        while True:
            js, _ = self._call("GET", f"/project/{owner}/{repo}/issue?page={page}&size=100")
            if not isinstance(js, dict):
                raise AdapterError("malformed_body")
            out += [self.norm(i, owner, repo) for i in (js.get("_embedded") or {}).get("issueModelList", [])]
            pg = js.get("page") or {}
            if page + 1 >= int(pg.get("totalPages") or 0):
                return out
            page += 1

    def _need(self, cap):
        if not self.capabilities[cap]:
            raise AdapterError("capability_unverified:" + cap)

    def create_issue(self, owner, repo, title, body, labels):
        self._need("can_create")
        js, _ = self._call("POST", f"/project/{owner}/{repo}/issue",
                           {"title": title, "description": body, "assignedUsers": [], "status": {"id": "OPEN"}})
        return self.norm(js, owner, repo)

    def _edit(self, owner, repo, number, title, body, status):
        js, _ = self._call("PUT", f"/project/{owner}/{repo}/issue/{number}/edit",
                           {"title": title, "description": body, "assignedUsers": [], "status": {"id": status}})
        return self.norm(js, owner, repo)

    def _current(self, owner, repo, number):
        js, _ = self._call("GET", f"/project/{owner}/{repo}/issue/{number}")
        if not isinstance(js, dict) or "localId" not in js:
            raise AdapterError("malformed_body")
        return js

    def update_issue(self, owner, repo, number, title, body, labels):
        self._need("can_update")
        cur = self._current(owner, repo, number)          # an edit must carry a status: keep the issue's own
        return self._edit(owner, repo, number, title, body, (cur.get("status") or {}).get("id") or "OPEN")

    def set_state(self, owner, repo, number, state, not_planned=False):
        self._need("can_close" if state == "closed" else "can_reopen")
        cur = self._current(owner, repo, number)          # the PUT replaces title and description: re-send the current ones
        status = "OPEN" if state == "open" else ("CLOSED" if not_planned else "COMPLETED")
        return self._edit(owner, repo, number, cur["title"], cur.get("description") or "", status)
