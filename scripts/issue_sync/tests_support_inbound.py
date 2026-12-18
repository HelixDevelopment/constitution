"""Test double for the inbound/pipeline tests (tool logic only, anchor 11.4.289: it proves THIS tool's logic, never any host's behaviour).
FakeGH2 is the FakeGitHub transport plus the two read shapes inbound needs: issue comments and assignees.

Test double for the inbound and pipeline tests (tool logic only, anchor 11.4.289).

Purpose:
  `FakeGH2` is `FakeGitHub` plus the two read shapes inbound needs -- issue comments and
  assignees -- so the intake path can be exercised without a host. It proves THIS
  tool's logic and never any host's behaviour.

Usage:
  Library, imported by `tests_pipeline/test_pipeline.py` and `prove_pipeline`
  no CLI.
  `FakeGH2(*args, **kwargs)` takes `FakeGitHub`'s arguments, and
  `add_human(title, body="", labels=(), assignees=(), comments=(), state="open")`
  plants a human-authored issue and returns its number.

Inputs:
  The fixture arguments and the planted issues.

Outputs:
  The `FakeGitHub` transport shape, extended: a comments listing per issue and
  `assignees` in the normalised issue.

Side-effects:
  In-memory only.

Dependencies:
  `issue_sync.tests_support.FakeGitHub`
  Python standard library (`re`).

Cross-references:
  docs/scripts/tests_support_inbound.md
  docs/scripts/tests_support.md
  docs/scripts/inbound.md
  Constitution.md 11.4.289 and 11.4.296.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import re

from .tests_support import FakeGitHub


class FakeGH2(FakeGitHub):
    def __init__(self, *a, **k):
        super().__init__(*a, **k)
        self.comment_calls = 0

    def add_human(self, title, body="", labels=(), assignees=(), comments=(), state="open"):
        self.n += 1
        self.issues.append({"number": self.n, "title": title, "body": body, "state": state, "labels": list(labels),
                            "assignees": list(assignees), "comments": list(comments)})
        return self.n

    def __call__(self, m, url, h, body):
        path = url.split("api.github.com")[1]
        mm = re.fullmatch(r"/repos/[^/]+/[^/]+/issues/(\d+)/comments\?per_page=100&page=(\d+)", path)
        if m == "GET" and mm:
            self.calls.append((m, url))
            self.comment_calls += 1
            i = next(x for x in self.issues if x["number"] == int(mm.group(1)))
            cs = [{"id": 1000 * i["number"] + k, "body": c, "user": {"login": "someone"}} for k, c in enumerate(i.get("comments", []))]
            return 200, {}, cs if mm.group(2) == "1" else []
        return super().__call__(m, url, h, body)

    @staticmethod
    def _j(i):
        d = FakeGitHub._j(i)
        d["comments"] = len(i.get("comments", []))
        d["assignees"] = [{"login": a} for a in i.get("assignees", [])]
        return d
