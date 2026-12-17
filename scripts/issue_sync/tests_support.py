"""Test doubles shared by the unit tests and prove_failure (tool-logic only, anchor 11.4.289).

Test doubles shared by the unit tests and prove_failure (tool-logic only, anchor 11.4.289).

Purpose:
  One place for the in-memory tracker doubles and the throwaway fixtures, so every test
  file and `prove_failure` share the SAME double rather than each growing its own. These
  doubles prove what this package's own logic does with a given answer; they are not
  evidence that any real host behaves the same way.

Usage:
  Library, imported by the tests and by `prove_failure`
  no CLI. `FakeGitHub(private=
  False, fail_after=None)` and `FakeGitLab(visibility="public",
  fail_visibility=False)` are callables shaped like `HttpTransport`
  `mkdb(rows,
  subs=())` builds a throwaway DB with the real schema
  `cfgfile(text)` writes a
  throwaway config
  `applycfg(extra="")` writes an `apply` config inside a throwaway git
  repository whose `apply_decision` is a real tracked file
  `PROVEN` is the pair of
  hosts the DOUBLES treat as write-proven.

Inputs:
  The fixture arguments only.

Outputs:
  Transport-shaped callables, and paths to the temporary DB and config.

Side-effects:
  Creates temporary directories, SQLite files and one temporary git repository. Never
  touches a real repository, a real DB or a host.

Dependencies:
  Python standard library (`os`, `re`, `sqlite3`, `tempfile`, `subprocess`).

Cross-references:
  docs/scripts/tests_support.md
  docs/scripts/tests_support_inbound.md
  docs/scripts/prove_failure.md
  Constitution.md 11.4.289 and 11.4.27.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import os
import pathlib
import re
import sqlite3
import tempfile
from pathlib import Path


class FakeGitHub:
    """Stateful transport emulating the GitHub REST subset the adapter uses."""
    def __init__(self, private=False, fail_after=None):
        self.issues, self.n, self.calls, self.private, self.fail_after, self.writes = [], 0, [], private, fail_after, 0
    # Deliberately wide: a fake answers 200, 201, 404, 429 and 502, and the payload is a dict on the
    # happy path and None on an error path. Narrowing this to the happy path is what turned every
    # subclass override into an incompatible one.
    def __call__(self, m, url, h, body) -> "tuple[int, dict, object]":
        self.calls.append((m, url))
        path = url.split("api.github.com")[1]
        if m == "GET" and re.fullmatch(r"/repos/[^/]+/[^/]+", path):
            return 200, {}, {"private": self.private, "has_issues": True}
        if m == "GET" and "/issues" in path:
            return 200, {}, [self._j(i) for i in self.issues] if "page=1" in path else []
        self.writes += 1
        if self.fail_after is not None and self.writes > self.fail_after:
            return 502, {}, None
        if m == "POST":
            self.n += 1
            i = {"number": self.n, "title": body["title"], "body": body["body"], "state": "open", "labels": body["labels"]}
            self.issues.append(i)
            return 201, {}, self._j(i)
        if m == "PATCH":
            i = next(x for x in self.issues if x["number"] == int(path.rsplit("/", 1)[1]))
            for k in ("title", "body", "labels"):
                if k in body:
                    i[k] = body[k]
            if "state" in body:
                i["state"] = body["state"]
            return 200, {}, self._j(i)
        return 404, {}, None
    @staticmethod
    def _j(i): return {"number": i["number"], "html_url": f"https://github.com/o/r/issues/{i['number']}", "title": i["title"], "body": i["body"], "state": i["state"], "labels": [{"name": item} for item in i["labels"]]}

def mkdb(rows, subs=()):
    d = tempfile.mkdtemp()
    p = os.path.join(d, "w.db")
    c = sqlite3.connect(p)
    c.execute("CREATE TABLE items (atm_id,type,status,title,severity,description,forensic_anchor,body_md,current_location)")
    c.execute("CREATE TABLE sub_projects (prefix,path,class,ratified,url,note,synced_at)")
    for r in rows:
        c.execute("INSERT INTO items VALUES (?,?,?,?,?,?,?,?,?)", r)
    for s in subs:
        c.execute("INSERT INTO sub_projects VALUES (?,?,?,?,?,?,?)", s)
    c.commit()
    c.close()
    return p

def cfgfile(text="enabled: true\nmode: dry-run\n"):
    p = os.path.join(tempfile.mkdtemp(), "c.yaml")
    Path(p).write_text(text, encoding="utf-8")
    return p


PROVEN = {"github.com", "gitlab.com"}   # hosts treated as write-proven by the TEST DOUBLES only; the shipped issue_sync_proven.tsv is empty

def applycfg(extra=""):
    """A config in a throwaway git repository whose apply_decision (d.md) is a real, non-empty, git-tracked file."""
    import subprocess
    d = tempfile.mkdtemp()
    subprocess.run(["git", "init", "-q", d], check=True)
    pathlib.Path(d, "d.md").write_text("recorded operator decision (test fixture)\n")
    subprocess.run(["git", "-C", d, "add", "d.md"], check=True)
    p = os.path.join(d, ".workable-items-sync.yaml")
    Path(p).write_text("enabled: true\nmode: apply\napply_decision: d.md\n" + extra, encoding="utf-8")
    return p

class FakeGitLab:
    """Minimal GitLab v4 shaped transport: project visibility, empty issue list, records every write."""
    def __init__(self, visibility="public", fail_visibility=False):
        self.visibility, self.writes, self.calls, self.issues, self.fail_visibility = visibility, 0, [], [], fail_visibility
    def __call__(self, m, url, h, body):
        self.calls.append((m, url))
        path = url.split("/api/v4")[1]
        if m == "GET" and re.fullmatch(r"/projects/[^/]+", path):
            d = {"issues_access_level": "enabled"}
            if self.visibility is not None:
                d["visibility"] = self.visibility
            return 200, {}, d
        if m == "GET":
            return 200, {}, [self._j(i) for i in self.issues] if "page=1" in path else []
        self.writes += 1
        if m == "POST":
            i = {"iid": len(self.issues) + 1, "title": body["title"], "description": body["description"], "state": "opened", "labels": body["labels"].split(",")}
            self.issues.append(i)
            return 201, {}, self._j(i)
        return 404, {}, None
    @staticmethod
    def _j(i): return dict(i, web_url=f"https://gitlab.com/o/r/-/issues/{i['iid']}")
