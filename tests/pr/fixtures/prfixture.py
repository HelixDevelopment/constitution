#!/usr/bin/env python3
"""tests/pr/fixtures/prfixture.py -- deterministic scenario replayer for the pull-request delivery tests.

CLASS (section 11.4.289(C)(2)): gate-logic / unit test support. This program imitates the `gh`, `glab` and
`curl` command-line surfaces on 127.0.0.0/8-free local paths (no socket is opened at all: it answers from a
JSON scenario file). The suites that use it prove how `scripts/pr/pr_deliver.sh` DECIDES on given provider
answers; they never prove that a real forge works. Every stub run is PROVISIONAL.

Contract
  argv: prfixture.py <tool> <argv...>
  environment:
    PR_FIXTURE_SCENARIO   path of the scenario JSON (required)
    PR_FIXTURE_LOG        path of the request log, appended one JSON object per line (required)
    PR_FIXTURE_COUNTERS   path of the rule-consumption counter file (default: <SCENARIO>.counters)
  exit: the `exit` of the matched rule (default 0); no matching rule -> the scenario `fallback`, and with no
        fallback an exit 1 with a NOTE line on stderr (a fixture that answers nothing is a harness defect,
        never a PASS: the suites assert on the log, so a silent fixture still shows as "no answer").

Scenario shape
  {"rules": [ {"match": "...", "regex": "...", "when_env_set": "VAR", "when_env_unset": "VAR",
               "times": 1, "exit": 0, "stdout": "...", "stderr": "..."} , ...],
   "fallback": {"exit": 1, "stdout": "", "stderr": "..."},
   "env_echo": ["VAR", ...]}
  Kind "match":   substring of the argv joined by single spaces (the form the engines pass).
  Kind "regex":   Python re.search on the joined argv.
  Both predicates (when_env_set / when_env_unset) are optional; both may be present.
  "times": N      the rule answers at most N invocations; the count is persisted so it survives process
                  boundaries (that is how "answers A, then B", "rejects once, then accepts" and "head moved
                  between two reads" are expressed).
  "env_echo"      variable NAMES whose SET/UNSET state and length (never the value) is recorded in the log,
                  used to prove which credential answered.

Statefulness (so a read-back can be tested honestly)
  A rule may record what a POST carried, so a later GET replays it: that is how "the provider lists the review you
  just posted" is modelled WITHOUT pre-baking the answer (pre-baking would let a mutation that never posts still
  pass its read-back, which is precisely the bluff the read-back exists to catch).
    "record_review_to":  "reviews.txt"   append `id= state= commit= user= verdict= marker=` from the posted body
    "record_comment_to": "comments.txt"  append `id= marker=` from the posted body
    "record_note_json_to": "notes.json"  append a provider-shaped JSON NOTE object to a JSON array file. The REST
                                         adapters run jq in the ENGINE over the provider's raw JSON, so a REST
                                         fixture must answer with JSON (a gh fixture answers with the text its
                                         own --jq already produced). Getting this wrong is what made every REST
                                         review look unlanded.
    "stdout_file":       "reviews.txt"   answer with the content of that file (relative to the scenario directory)
    "touch_file":        "merged.txt"    create that file (relative to the scenario directory) on this invocation
    "git_delete_branch": {"remote": "pr_remote"}
                                         really delete the branch named in `refs/heads/<branch>` FROM THE SANDBOX
                                         REMOTE with git, so "the provider deleted it" is a real state change and the
                                         engine's post-delete read-back is testing reality, not a stub
    "stdout_if_file":    {"file": "merged.txt", "then": "...", "else": "..."}
                                         answer with `then` when the file exists and `else` when it does not, which
                                         is how "the pull request is OPEN before the merge and MERGED after it" is
                                         modelled without the test having to sequence two scenarios
  The posted body is taken from an argv item `body=@<path>`; `commit_id=`/`sha=` are read from argv when present.

Placeholder substitution
  The literal `@HEAD@` inside a rule's stdout is replaced by `git rev-parse HEAD` of the CURRENT directory of the
  fixture process (which is the engine's working directory). That is how a fixture reports "the head you just
  pushed" without the test having to know the sha before the engine creates it. A test that needs a DIFFERENT
  head (the head-moved case) writes a second rule with an explicit sha instead.
  `@MERGE_COMMIT@` and `@STATE@` come from a sibling file `merge_commit` next to the scenario: the test creates a
  real merge commit in the sandbox repository, writes its sha there, and the fixture then reports the state a
  provider would report after that merge -- while the engine verifies the REAL object locally.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import contextlib
import json
import os
import re
import subprocess
import sys
import urllib.parse


def _load(path):
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def _counters(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, ValueError):
        return {}


def _save_counters(path, data):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        json.dump(data, fh, sort_keys=True)
        fh.flush()
        os.fsync(fh.fileno())
    os.replace(tmp, path)


def _scenario_dir(scenario_path):
    return os.path.dirname(os.path.abspath(scenario_path))


def _sibling(scenario_path, name):
    path = os.path.join(_scenario_dir(scenario_path), name)
    try:
        with open(path, encoding="utf-8") as fh:
            return fh.read().strip()
    except OSError:
        return ""


def _argv_value(args, prefix):
    for a in args:
        if a.startswith(prefix):
            return a[len(prefix):]
    return ""


def _read_text(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return fh.read()
    except OSError:
        return ""


def _body_from_argv(args):
    """The posted body, whichever way the caller supplied it: gh's `-F body=@file` / `body=text`, or curl's
    `--data-binary @file` / `--data @file` (that is how the REST adapters post, and getting this wrong made the
    read-back of a REST provider silently record nothing at all)."""
    for idx, a in enumerate(args):
        if a.startswith("body=@"):
            return _read_text(a[len("body=@"):])
        if a.startswith("body="):
            return a[len("body="):]
        if a in ("--data-binary", "--data") and idx + 1 < len(args):
            nxt = args[idx + 1]
            if nxt.startswith("@"):
                return _read_text(nxt[1:])
        if a.startswith(("--data-binary=", "--data=")):
            val = a.split("=", 1)[1]
            if val.startswith("@"):
                return _read_text(val[1:])
    return ""


_MARKER_RE = re.compile(r"(PR-(?:VERDICT|GO)\|[^\"\\\n]*)")


def _marker_of(raw):
    """The single-line PR- marker of a posted body.
    The body may reach us as PLAIN TEXT (gh's `body=@file`) or as JSON (curl's `--data-binary @file`, where the
    REST adapters wrap the text in {"body": ...} and the newlines are escaped). Searching for the marker instead
    of requiring it at the start of a line is what makes BOTH shapes work -- requiring a line start made every
    REST review record nothing, and the engine's read-back then (correctly) refused to believe the review had
    landed."""
    m = _MARKER_RE.search(raw)
    return m.group(1) if m else ""


def _field(marker, key):
    for part in marker.split("|"):
        if part.startswith(key + "="):
            return part[len(key) + 1:]
    return ""


def _delete_branch(args, spec):
    """Delete refs/heads/<branch> on the sandbox remote with real git (the provider's side of the deletion)."""
    branch = ""
    for a in args:
        marker = "refs/heads/"
        idx = a.find(marker)
        if idx >= 0:
            branch = a[idx + len(marker):]
            break
    if not branch:
        # a REST provider names the branch in the URL path, URL-encoded (`repository/branches/task%2Fabc`)
        for a in args:
            marker = "repository/branches/"
            idx = a.find(marker)
            if idx >= 0:
                branch = urllib.parse.unquote(a[idx + len(marker):])
                break
    if not branch:
        return
    remote = (spec or {}).get("remote", "origin")
    subprocess.run(["git", "push", "--quiet", remote, "--delete", branch],
                   capture_output=True, text=True, cwd=os.getcwd(), timeout=60, check=False)


def _touch(path):
    with open(path, "a", encoding="utf-8"):
        pass


def _append(path, line):
    with open(path, "a", encoding="utf-8") as fh:
        fh.write(line + "\n")
        fh.flush()
        os.fsync(fh.fileno())


def _body_text(raw):
    """The posted TEXT: a REST caller wraps it in {"body": ...}, a gh caller hands it over verbatim."""
    try:
        obj = json.loads(raw)
        if isinstance(obj, dict) and isinstance(obj.get("body"), str):
            return obj["body"]
    except ValueError:
        pass
    return raw


def _append_json_array(path, obj):
    try:
        with open(path, encoding="utf-8") as fh:
            data = json.load(fh)
        if not isinstance(data, list):
            data = []
    except (OSError, ValueError):
        data = []
    data.append(obj)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        json.dump(data, fh)
        fh.flush()
        os.fsync(fh.fileno())
    os.replace(tmp, path)


def _record(rule, scenario_path, args, counters):
    raw_body = _body_from_argv(args)
    marker = _marker_of(raw_body)
    if not marker:
        return
    seq = int(counters.get("__record__", 0)) + 1
    counters["__record__"] = seq
    if rule.get("record_review_to"):
        commit = _argv_value(args, "commit_id=") or _argv_value(args, "sha=")
        verdict = _field(marker, "verdict") or "-"
        line = (f"id={seq} state=COMMENT commit={commit} user={_field(marker, 'reviewer')} "
                f"verdict={verdict} marker={marker}")
        _append(os.path.join(_scenario_dir(scenario_path), rule["record_review_to"]), line)
    if rule.get("record_comment_to"):
        _append(os.path.join(_scenario_dir(scenario_path), rule["record_comment_to"]),
                f"id={seq} marker={marker}")
    if rule.get("record_note_json_to"):
        _append_json_array(os.path.join(_scenario_dir(scenario_path), rule["record_note_json_to"]),
                           {"id": seq, "body": _body_text(raw_body), "state": "commented",
                            "author": {"username": _field(marker, "reviewer")}})


def _log(path, entry):
    with open(path, "a", encoding="utf-8") as fh:
        fh.write(json.dumps(entry, sort_keys=True) + "\n")
        fh.flush()
        os.fsync(fh.fileno())


def main(argv):
    if len(argv) < 2:
        sys.stderr.write("prfixture: usage: prfixture.py <tool> <argv...>\n")
        return 2
    tool = argv[1]
    args = argv[2:]
    scenario_path = os.environ.get("PR_FIXTURE_SCENARIO", "")
    log_path = os.environ.get("PR_FIXTURE_LOG", "")
    if not scenario_path or not os.path.isfile(scenario_path):
        sys.stderr.write("prfixture: PR_FIXTURE_SCENARIO is unset or not a file\n")
        return 3
    if not log_path:
        sys.stderr.write("prfixture: PR_FIXTURE_LOG is unset\n")
        return 3
    counters_path = os.environ.get("PR_FIXTURE_COUNTERS") or (scenario_path + ".counters")
    scenario = _load(scenario_path)

    joined = " ".join(args)
    entry = {"tool": tool, "argv": args, "joined": joined}
    for name in scenario.get("env_echo", []):
        val = os.environ.get(name)
        entry["env_" + name] = {"set": val is not None and val != "",
                                "len": 0 if val is None else len(val)}
    _log(log_path, entry)

    counters = _counters(counters_path)
    rules = scenario.get("rules", [])
    chosen = None
    for idx, rule in enumerate(rules):
        key = str(idx)
        used = int(counters.get(key, 0))
        limit = rule.get("times")
        if limit is not None and used >= int(limit):
            continue
        env_set = rule.get("when_env_set")
        if env_set is not None:
            val = os.environ.get(env_set)
            if val is None or val == "":
                continue
        env_unset = rule.get("when_env_unset")
        if env_unset is not None:
            val = os.environ.get(env_unset)
            if val is not None and val != "":
                continue
        m = rule.get("match")
        if m is not None and m not in joined:
            continue
        rx = rule.get("regex")
        if rx is not None and not re.search(rx, joined):
            continue
        chosen = rule
        counters[key] = used + 1
        break

    if chosen is not None:
        with contextlib.suppress(OSError):
            _record(chosen, scenario_path, args, counters)
            if chosen.get("touch_file"):
                _touch(os.path.join(_scenario_dir(scenario_path), chosen["touch_file"]))
            if chosen.get("git_delete_branch"):
                _delete_branch(args, chosen["git_delete_branch"])
    if chosen is None:
        chosen = scenario.get("fallback")
        if chosen is None:
            sys.stderr.write(f"prfixture: NOTE no scenario rule matched: {tool} {joined}\n")
            chosen = {"exit": 1, "stdout": "", "stderr": "prfixture: no rule matched\n"}
    else:
        _save_counters(counters_path, counters)

    try:
        exit_code = int(chosen.get("exit", 0))
    except (TypeError, ValueError):
        exit_code = 1
    out = chosen.get("stdout", "")
    if chosen.get("stdout_file"):
        out = _sibling(scenario_path, chosen["stdout_file"])
    cond = chosen.get("stdout_if_file")
    if cond:
        exists = os.path.exists(os.path.join(_scenario_dir(scenario_path), cond.get("file", "")))
        out = cond.get("then", "") if exists else cond.get("else", "")
    merge_commit = _sibling(scenario_path, "merge_commit")
    if "@MERGE_COMMIT@" in out:
        out = out.replace("@MERGE_COMMIT@", merge_commit)
    if "@STATE@" in out:
        out = out.replace("@STATE@", "MERGED" if merge_commit else "OPEN")
    if "@HEAD@" in out:
        try:
            sha = subprocess.run(["git", "rev-parse", "HEAD"], capture_output=True, text=True,
                                 cwd=os.getcwd(), timeout=20, check=False).stdout.strip()
        except (OSError, subprocess.SubprocessError):
            sha = ""
        out = out.replace("@HEAD@", sha or "0000000000000000000000000000000000000000")
    if tool == "curl" and "--write-out" in argv:
        status = chosen.get("http_status")
        if status is None:
            status = 200 if exit_code == 0 else 500
        if out:
            sys.stdout.write(out)
            if not out.endswith("\n"):
                sys.stdout.write("\n")
        sys.stdout.write(f"{status}\n")
    elif out:
        sys.stdout.write(out)
        if not out.endswith("\n"):
            sys.stdout.write("\n")
    err = chosen.get("stderr", "")
    if err:
        sys.stderr.write(err)
        if not err.endswith("\n"):
            sys.stderr.write("\n")
    return exit_code


if __name__ == "__main__":
    sys.exit(main(sys.argv))
