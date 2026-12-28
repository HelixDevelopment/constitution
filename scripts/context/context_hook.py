#!/usr/bin/env python3
"""Context delivery hook (context-efficiency plan, WP4): emits the rule cards the router selects, once per agent key.

Purpose : read a Claude Code hook payload on stdin, ask the router (router.py) which rules apply, emit only the cards
          this agent context lacks, record what was delivered in the ledger (delivery_log.py), and at PreToolUse refuse
          a high-risk action whose `must` rules are not at level full for the calling agent (per-class table
          config/context/blocking_table.json). Deterministic: no model call, no network call.
Usage   : context_hook.py <SessionStart|UserPromptSubmit|PreToolUse|PostToolUse|SubagentStart|PostCompact>
              [--root DIR] [--state-dir DIR]          (the hook JSON is read on stdin)
          context_hook.py --check-data [--root DIR]   (blocking table, agent types and limits agree with the router tables)
          context_hook.py --brief --task TEXT [--root DIR]   (the card block for a subagent brief; context_brief wraps it)
Env     : HELIX_CONSTITUTION_MODE progressive (default) | dual | monolith ; HELIX_CONTEXT_STATE_DIR ; HELIX_CONTEXT_WINDOW
Exit    : 0 allow, with optional additionalContext JSON on stdout
          2 block (PreToolUse: the reason is on stderr) or an unusable invocation (never read as success)
Output  : statements of fact. Hook JSON `{"hookSpecificOutput": {"hookEventName": .., "additionalContext": ..}}`.
Side-effects: appends rows to the per-session ledger (hashes and anchor ids only, never prompt, command or path text);
          consumes a pending declaration file written by context_declare. Registers nothing (registration is WP10).
Honest limits: no live session has exercised this hook; Read and load_rule credit rest on the assumed shape of
          tool_response; the child compaction proof rests on the assumed form of the compact_boundary record.
"""
import argparse
import fnmatch
import hashlib
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

EVENTS = ("SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "SubagentStart", "PostCompact")
MODES = ("progressive", "dual", "monolith")
SOURCES = ("startup", "resume", "clear", "compact", "fork")
AGENT_TOOLS = ("Agent", "Task")
BRIEF_MARK = "HELIX-CTX BRIEF"
# used only when router.py itself cannot be imported or the payload is not json: a deliberately coarse, bounded screen.
# It reads the text with the JSON escapes for newline, tab, carriage return and a quote turned into spaces, and it sees a
# verb behind git/gh global options (`git -C r push`), with any run of white space, and `find ... -delete`.
FALLBACK_RISK = re.compile(
    r"(?<![\w.-])(?:rm|shred|chmod|chown|dd|mkfs\w{0,20}|rsync)(?![\w-])"
    r"|(?<![\w-])git\s{1,20}(?:[^|;&\"]{0,200}\s)?(?:push|merge|pull|tag|rm|clean|reset|rebase)(?![\w-])"
    r"|(?<![\w-])gh\s{1,20}(?:[^|;&\"]{0,100}\s)?(?:pr\s{1,20}merge|release|api)(?![\w-])"
    r"|(?<![\w-])find\s[^|;&\"]{0,300}\s-(?:delete|exec(?:dir)?\s+(?:\S*/)?(?:rm|shred))(?![\w-])"
    r"|\.env\b|\.ssh/|api_keys|id_rsa|Constitution\.md|credentials\.")
JSON_WS = re.compile(r'\\(?:[ntr"]|u000[9aAdD])')
FALLBACK_SCAN = 100000


class HookError(Exception):
    pass


def jload(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, ValueError, RecursionError) as exc:
        raise HookError("%s: %s" % (os.path.basename(path), type(exc).__name__))


def sha_file(path, cap):
    try:
        with open(path, "rb") as fh:
            data = fh.read(cap + 1)
    except OSError:
        return None, None
    if len(data) > cap:
        return None, None
    return hashlib.sha256(data).hexdigest()[:16], data


class Ctx:
    """Everything a handler needs: router module, router data, hook tables, ledger location."""

    def __init__(self, root, sdir):
        self.root = root
        self.sdir = sdir
        self.router = None
        self.data = None
        self.table = None
        self.limits = None
        self.types = None
        self.err = ""

    def load(self):
        try:
            import router
            self.router = router
        except Exception as exc:                                     # router unusable: fall back to the coarse screen
            self.err = "router not importable: %s" % type(exc).__name__
            return False
        cfg = os.path.join(self.root, "config", "context")
        try:
            self.limits = jload(os.path.join(cfg, "hook_limits.json"))
            self.table = jload(os.path.join(cfg, "blocking_table.json"))
            self.types = jload(os.path.join(cfg, "agent_types.json"))
            check_tables(self.table, self.limits, self.types)
            self.data = self.router.load_data(self.root)
        except (HookError, self.router.DataError) as exc:
            self.err = "tables unreadable: %s" % exc
            self.data = None
            return False
        return True


def check_tables(table, limits, types):
    def need(ok, msg):
        if not ok:
            raise HookError("table shape: " + msg)
    need(isinstance(table, dict) and isinstance(table.get("classes"), dict), "blocking_table classes")
    need(table.get("min_level") == "full", "min_level must be full")
    need(table.get("unknown_class") == "block", "unknown_class must be block")
    for n, row in table["classes"].items():
        need(isinstance(row, dict) and isinstance(row.get("block"), bool) and isinstance(row.get("clears"), str), "row " + str(n))
    nb = table.get("never_blocked")
    need(isinstance(nb, dict) and all(isinstance(nb.get(k), list) and all(isinstance(x, str) for x in nb[k])
                                      for k in ("tools", "tool_prefixes", "rule_path_globs", "recovery_commands")), "never_blocked")
    need(isinstance(table.get("child"), dict) and table["child"].get("full_credit_requires") == "transcript-proof", "child policy")
    for k in ("max_stdin_bytes", "max_transcript_bytes", "output_cap_chars", "l0_budget_chars", "read_default_limit_lines",
              "response_scan_chars", "max_rule_bytes", "max_agent_id_chars"):
        need(isinstance(limits.get(k), int) and not isinstance(limits.get(k), bool) and limits[k] > 0, "limit " + k)
    need(limits["output_cap_chars"] <= 9000 and limits["l0_budget_chars"] <= 9000, "output caps are at most 9000")
    need(isinstance(types, dict) and isinstance(types.get("types"), dict) and isinstance(types.get("default"), dict), "agent_types")
    for n, row in list(types["types"].items()) + [("default", types["default"])]:
        need(isinstance(row, dict) and isinstance(row.get("l0"), bool) and isinstance(row.get("skip"), bool)
             and isinstance(row.get("anchors"), list) and all(isinstance(x, str) for x in row["anchors"]), "agent type " + str(n))


# ------------------------------------------------------------------------------------------------ small helpers
def status_line(mode, catalog):
    word = {"progressive": "ACTIVE", "dual": "DUAL", "monolith": "MONOLITH"}.get(mode, "ACTIVE")
    return "HELIX-CTX %s | catalog %s" % (word, (catalog or "unavailable")[:12])


def hso(event, text):
    return json.dumps({"hookSpecificOutput": {"hookEventName": event, "additionalContext": text}},
                      ensure_ascii=True, sort_keys=True) + "\n"


def window_of(payload):
    w = os.environ.get("HELIX_CONTEXT_WINDOW", "")
    if not w and isinstance(payload, dict) and isinstance(payload.get("context_window"), int) \
            and not isinstance(payload.get("context_window"), bool):
        w = str(payload["context_window"])
    if not w:
        return "unknown"
    return int(w) if re.fullmatch(r"\d{1,12}", w) else "invalid"


def per_context_cap(budgets, window):
    for t in budgets["tiers"]:
        if isinstance(window, int) and window >= t["min_window"]:
            return t["per_context_chars"]
    return budgets["tiers"][-1]["per_context_chars"]


def card_line(d, i):
    c = d["cards"][i]
    return "%s [card] %s | full rule: %s" % ("\u00a7" + i, c["text"], c["rule"])


def level_of(st, i, key, tnow, sha_of):
    from delivery_log import level
    return level(st, i, key, sha_of(i), tnow)


def rule_path(root, d, i):
    return os.path.join(root, d["cards"][i]["rule"])


def text_strings(obj, cap):
    """All strings inside a tool_response, size bounded; None when over the bound."""
    got = string_list(obj, cap)
    return None if got is None else "\n".join(got)


def string_list(obj, cap):
    """The list of strings inside a tool_response, size bounded; None when over the bound."""
    out, total, stack, seen = [], 0, [obj], 0
    while stack and seen < 20000:
        x = stack.pop()
        seen += 1
        if isinstance(x, str):
            total += len(x)
            if total > cap:
                return None
            out.append(x)
        elif isinstance(x, dict):
            stack.extend(x.values())
        elif isinstance(x, list):
            stack.extend(x)
    return out


def transcript_count(payload, agent_id, cap):
    """Number of compact_boundary records in the child's own transcript, or None when it cannot be read."""
    if not agent_id or not isinstance(agent_id, str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,64}", agent_id):
        return None
    p = payload.get("agent_transcript_path")
    if not isinstance(p, str):
        tp = payload.get("transcript_path")
        if not isinstance(tp, str) or not tp.endswith(".jsonl"):
            return None
        p = os.path.join(tp[:-6], "subagents", "agent-%s.jsonl" % agent_id)
    try:
        if not os.path.isfile(p) or os.path.getsize(p) > cap:
            return None
        n = 0
        with open(p, "rb") as fh:
            for line in fh:
                if b"compact_boundary" not in line:
                    continue
                try:
                    r = json.loads(line)
                except (ValueError, RecursionError):
                    return None
                if isinstance(r, dict) and "compact_boundary" in (r.get("type"), r.get("subtype")):
                    n += 1
        return n
    except OSError:
        return None


def append(ctx, path, **row):
    from delivery_log import append as _a
    row.setdefault("catalog", ctx.data["catalog_sha256"][:16] if ctx.data else "")
    return _a(path, row)


def take_declaration(sdir):
    p = os.path.join(sdir, "declaration.json")
    try:
        with open(p, encoding="utf-8") as fh:
            dj = json.load(fh)
    except FileNotFoundError:
        return {}, ""
    except (OSError, ValueError, RecursionError):
        _drop(p)
        return {}, "a pending declaration was unreadable and was dropped"
    _drop(p)
    if not isinstance(dj, dict):
        return {}, "a pending declaration was not an object and was dropped"
    add = dj.get("add", [])
    return {"class_names": [dj["class"]] if isinstance(dj.get("class"), str) else [],
            "add": [x for x in add if isinstance(x, str)] if isinstance(add, list) else []}, ""


def _drop(p):
    try:
        os.unlink(p)
    except OSError:
        pass


def no_sha(_i):
    return None


# ------------------------------------------------------------------------------------------------ composition
def compose(ctx, d, st, key, out, window, include_status, mode, notes, l0=None):
    """The text of one event: status, notes, missing must ids with paths, then cards, within the budgets.
    Returns (text, delivered_ids, pending_ids)."""
    lim = ctx.limits
    cap = min(out.get("budget_chars", 3000), lim["output_cap_chars"])
    room_ctx = per_context_cap(d["budgets"], window) - st["chars"]
    head = []
    if include_status:
        head.append(status_line(mode, d["catalog_sha256"]))
    head += notes
    if out.get("fallback") and not st.get("noted"):
        head.append("Selection is incomplete (%s). L0 and L1 are in force; run context_declare --class <class> or read L1 "
                    "(progressive/index.md) to widen it." % ", ".join(out.get("unresolved", [])[:6]))
    must_missing = [i for i in out["must"] if level_of(st, i, key, None, no_sha)[0] != "full"]
    if must_missing:
        head.append("Rules the next high-risk action needs in full (action class %s):" % out["action_class"])
        head += ["  \u00a7%s  %s" % (i, d["cards"][i]["rule"]) for i in must_missing]
    text = "\n".join(head)
    delivered, pending = [], []
    want = [i for i in st["pending"] if i in d["cards"]] + [i for i in out["should"] if i not in st["pending"]] \
        + [i for i in out["pending"] if i not in st["pending"] and i not in out["should"]]
    for i in dict.fromkeys(want):
        if level_of(st, i, key, None, no_sha)[0] in ("card", "full") or i in out["must"]:
            continue
        line = card_line(d, i)
        add = len(line) + 1
        if len(text) + add + 1 <= cap and add <= room_ctx:
            text = text + ("\n" if text else "") + line
            room_ctx -= add
            delivered.append(i)
        else:
            pending.append(i)
    if l0:
        text = (text + "\n" if text else "") + l0
    return text, delivered, pending


def record(ctx, path, ev, key, out, delivered, pending, text, started, noted=False):
    append(ctx, path, agent=key, ev=ev, kind="select", must=out["must"], should=out["should"] + out["pending"])
    if not started:
        append(ctx, path, agent=key, ev=ev, kind="start")
    if delivered:
        append(ctx, path, agent=key, ev=ev, kind="card", ids=delivered)
    if out.get("fallback") and not noted:
        append(ctx, path, agent=key, ev=ev, kind="note")           # the incomplete-selection note is sent once per agent key
    if text:                                                      # only cards are charged to the per-context card budget
        append(ctx, path, agent=key, ev=ev, kind="emit", chars=sum(len(card_line(ctx.data, i)) + 1 for i in delivered))
    append(ctx, path, agent=key, ev=ev, kind="pending", ids=pending)


def handle_prompt(ctx, payload, key, path, window, mode, notes):
    d = ctx.data
    from delivery_log import replay, read_rows
    declare, dnote = take_declaration(ctx.sdir)
    if dnote:
        notes.append(dnote)
    out = ctx.router.build(d, "UserPromptSubmit", payload, window, declare)
    st = replay(read_rows(path), key)
    if mode == "dual":
        append(ctx, path, agent=key, ev="UserPromptSubmit", kind="shadow", must=out["must"], should=out["should"])
        if st["started"]:
            return ""
        append(ctx, path, agent=key, ev="UserPromptSubmit", kind="start")
        return status_line(mode, d["catalog_sha256"])
    text, delivered, pending = compose(ctx, d, st, key, out, window, not st["started"], mode, notes)
    record(ctx, path, "UserPromptSubmit", key, out, delivered, pending, text, st["started"], st["noted"])
    return text


def is_recovery(table, tool, tin):
    nb = table["never_blocked"]
    if tool in nb["tools"] or any(tool.startswith(p) for p in nb["tool_prefixes"]):
        return True
    p = tin.get("file_path") or tin.get("notebook_path") or tin.get("path")
    if tool == "Read" and isinstance(p, str):
        n = os.path.normpath(p)
        if any(fnmatch.fnmatchcase(n, g) for g in nb["rule_path_globs"]):
            return True
    cmd = tin.get("command")
    if tool == "Bash" and isinstance(cmd, str) and len(cmd) < 2000:
        names = "|".join(re.escape(x) for x in nb["recovery_commands"])
        # one simple command: no separators, substitutions, redirections, backslashes or newlines
        if re.fullmatch(r"[ \t]*(?:[^\s;&|`$()<>\\]{0,200}/)?(?:%s)(?:[ \t][^;&|`$()<>\n\r\\]{0,500})?[ \t]*" % names, cmd):
            return True
    return False


# a commit message is data, not a command: quoted text without expansions, or a heredoc with a QUOTED tag inside `$(cat ...)`.
# Only the text the router classifies is changed (the command itself is not), so `git commit -m "... git push ..."` is not a push.
_COMMIT_HEAD = (r"(?<![\w-])git(?:\s+-C\s+[^\s;&|]+)?\s+commit(?:\s+(?:--?[A-Za-z][\w-]*|[\w./-]+))*\s+-[A-Za-z]*m\s+")
_COMMIT_MSG = (r"""(?:"[^"$`\\\n]*"|'[^'\n]*'|"\$\(cat\s+<<-?\s*'(?P<tag>\w{1,30})'\n(?:(?!\n(?P=tag)\n).)*\n(?P=tag)\n\)")""")
COMMIT_MESSAGE = re.compile("(?P<head>" + _COMMIT_HEAD + ")" + _COMMIT_MSG, re.S)
SANITIZE_MAX = 20000


def commit_text_for_router(cmd):
    if not isinstance(cmd, str) or len(cmd) > SANITIZE_MAX or "commit" not in cmd:
        return cmd
    return COMMIT_MESSAGE.sub(lambda m: m.group("head") + "x", cmd)


def inert_argv(router, argv):
    """True for a command that cannot write, delete, publish or release whatever its arguments: a search or a listing,
    `git push --dry-run`, `gh release list|view`. Anything else is not inert."""
    if not argv:
        return False
    verb = os.path.basename(argv[0])
    if verb in ("grep", "egrep", "fgrep", "rg"):
        return not any(a.startswith("--pre") for a in argv[1:])
    if verb in ("git", "gh"):
        t = router.drop_globals([verb] + list(argv[1:]))
        if verb == "git" and len(t) > 1 and t[1] == "push":
            return any(a in ("--dry-run", "-n") for a in t[2:]) and not any(
                a.startswith(("--receive-pack", "--exec")) for a in t[2:])
        if verb == "gh" and len(t) > 2 and t[1] == "release":
            return t[2] in ("list", "view")
    return False


def read_only_action(ctx, tool, tin):
    """True when the action cannot change anything: a Read, Grep or Glob, or a Bash command whose every simple command the
    allow-list models as safe or is inert. The class of such an action never blocks, except credential access (a read of a
    secret is the risk). Unparseable or unlisted text is never read-only."""
    if tool in ("Read", "Grep", "Glob"):
        return True
    cmd = tin.get("command")
    if tool != "Bash" or not isinstance(cmd, str) or len(cmd) > SANITIZE_MAX:
        return False
    try:
        sa = ctx.router.load_allow()
        res = sa.analyse(cmd) if sa is not None else None
        if not res or not res["commands"]:
            return False
        for c in res["commands"]:
            if c["allowed"]:
                continue
            if c["redirs"] or not inert_argv(ctx.router, c["argv"]):
                return False
        return True
    except Exception:
        return False


def handle_pretool(ctx, payload, key, path, window, mode, notes):
    """Returns (rc, stdout, stderr)."""
    d = ctx.data
    from delivery_log import replay, read_rows, LedgerError
    tool = payload.get("tool_name")
    tin = payload.get("tool_input") if isinstance(payload.get("tool_input"), dict) else {}
    if tool in AGENT_TOOLS:
        return agent_brief(ctx, tin, window, mode)
    if isinstance(tool, str) and is_recovery(ctx.table, tool, tin):
        return 0, "", ""
    declare, dnote = take_declaration(ctx.sdir)
    if dnote:
        notes.append(dnote)
    rpay = payload
    if tool == "Bash" and isinstance(tin.get("command"), str):
        rpay = dict(payload, tool_input=dict(tin, command=commit_text_for_router(tin["command"])))
    out = ctx.router.build(d, "PreToolUse", rpay, window, declare)
    if read_only_action(ctx, tool, tin) and not out["blocked"]:
        keep = [c for c in out["action_classes"] if c == "credential" or c in declare.get("class_names", [])]
        by = {c["name"]: c["must"] for c in d["classes"]["classes"]}
        out = dict(out, action_classes=keep, action_class=keep[0] if keep else "none",
                   must=list(dict.fromkeys(i for c in keep for i in by[c])))
    ledger_err = ""
    try:
        rows = read_rows(path)
    except LedgerError as exc:
        rows, ledger_err = None, str(exc)
    if mode == "dual":
        if rows is not None:
            append(ctx, path, agent=key, ev="PreToolUse", kind="shadow", must=out["must"], should=out["should"],
                   blocked=bool(out["blocked"] or out["must"]))
        return 0, "", ""
    reason = ""
    if out["blocked"]:
        reason = "HELIX-CTX BLOCKED: %s." % out["blocked_reason"]
    classes = out["action_classes"]
    table_rows = ctx.table["classes"]
    blocking = [c for c in classes if table_rows.get(c, {"block": True})["block"]]     # a class with no row blocks
    if not reason and blocking:
        if rows is None:
            reason = ("HELIX-CTX BLOCKED: action class %s needs its rules read in full, and the delivery ledger cannot be "
                      "read (%s). Fix or remove the ledger file, then repeat." % (", ".join(blocking), ledger_err))
        elif replay(rows, "main")["stale"]:
            reason = ("HELIX-CTX BLOCKED: the rule catalog differs from canon, so high-risk actions are blocked in this "
                      "session. Regenerate the layers, then restart the session.")
        else:
            st = replay(rows, key)
            shas = {}

            def sha_of(i):
                if i not in shas:
                    shas[i] = sha_file(rule_path(ctx.root, d, i), ctx.limits["max_rule_bytes"])[0]
                return shas[i]
            tnow = None
            if key != "main":
                tnow = transcript_count(payload, payload.get("agent_id"), ctx.limits["max_transcript_bytes"])
            miss, child_unproven = [], False
            for i in out["must"]:
                lv, why = level_of(st, i, key, tnow, sha_of)
                if sha_of(i) is None:
                    miss.append((i, "rule file unreadable"))
                elif lv != "full":
                    miss.append((i, lv + (": " + why if why else "")))
                    child_unproven = child_unproven or why == "child compaction state not proven"
            if miss:
                lines = ["  \u00a7%s  %s  (held: %s)" % (i, d["cards"][i]["rule"], h) for i, h in miss]
                clears = " ".join(table_rows.get(c, {"clears": ""})["clears"] for c in blocking).strip() or "Read the listed rule files in full."
                reason = ("HELIX-CTX BLOCKED: action class %s needs these rules read in full first. A card is not enough.\n%s\n%s\n"
                          "Read each file (several reads that together cover every line are fine) or call load_rule. "
                          "Reads of rule files, load_rule, context_declare and context_mode.sh are never blocked."
                          % (", ".join(blocking), "\n".join(lines), clears))
                if child_unproven:
                    reason += "\n" + ctx.table["child"]["handback"]
    if reason:
        if rows is not None:
            append(ctx, path, agent=key, ev="PreToolUse", kind="select", must=out["must"], should=out["should"] + out["pending"])
            append(ctx, path, agent=key, ev="PreToolUse", kind="block", must=out["must"], cls=out["action_class"])
        return 2, "", reason + "\n"
    if rows is None:
        return 0, hso("PreToolUse", status_line(mode, d["catalog_sha256"]) + "\nThe delivery ledger cannot be read; "
                      "cards are not tracked in this session."), ""
    st = replay(rows, key)
    text, delivered, pending = compose(ctx, d, st, key, out, window, False, mode, notes)
    record(ctx, path, "PreToolUse", key, out, delivered, pending, text, True, st["noted"])
    return 0, (hso("PreToolUse", text) if text else ""), ""


def agent_brief(ctx, tin, window, mode):
    """PreToolUse on the Agent tool: add the cards the brief's task selects, returning every other field unchanged.
    The cards are not credited in any ledger: the hook cannot prove which child receives them."""
    d = ctx.data
    prompt = tin.get("prompt")
    if mode == "dual" or not isinstance(prompt, str) or BRIEF_MARK in prompt:
        return 0, "", ""
    out = ctx.router.build(d, "UserPromptSubmit", {"prompt": prompt}, window, {})
    block = brief_block(ctx, d, out)
    if not block:
        return 0, "", ""
    new = dict(tin)
    new["prompt"] = prompt + "\n\n" + block
    # No permissionDecision: an "allow" would skip the user's permission prompt and any other deny rule for the Agent call.
    # Without it the normal permission flow and the deny hooks still decide; this hook only rewrites the prompt.
    return 0, json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse", "updatedInput": new}},
                         ensure_ascii=True, sort_keys=True) + "\n", ""


def brief_block(ctx, d, out):
    cap = min(out.get("budget_chars", 3000), ctx.limits["output_cap_chars"])
    lines = [BRIEF_MARK + " (rules selected for this task; read the full rule file before a high-risk action)"]
    size = len(lines[0])
    for i in out["should"]:
        line = card_line(d, i)
        if size + len(line) + 1 > cap:
            break
        lines.append(line)
        size += len(line) + 1
    return "\n".join(lines) if len(lines) > 1 else ""


def rule_in_text(s, body, anchor):
    """True when the string holds the whole rule. The helix-constitution server returns JSON text {"anchor_id","verified","body"}
    (the body is escaped inside it), so that form is decoded and must say verified for this anchor; any other text must hold
    the rule as written."""
    if s.lstrip().startswith("{"):
        try:
            j = json.loads(s)
        except (ValueError, RecursionError):
            j = None
        if isinstance(j, dict) and "verified" in j:
            return (j.get("verified") is True and isinstance(j.get("body"), str) and body in j["body"]
                    and str(j.get("anchor_id", "")).lstrip("\u00a7") == anchor)
    return body in s


def credit_read(ctx, payload, key, path):
    d = ctx.data
    tool = payload.get("tool_name")
    tin = payload.get("tool_input") if isinstance(payload.get("tool_input"), dict) else {}
    resp = payload.get("tool_response")
    lim = ctx.limits
    tcount = None
    if key != "main":
        tcount = transcript_count(payload, payload.get("agent_id"), lim["max_transcript_bytes"])
    rules_dir = os.path.realpath(os.path.join(ctx.root, "progressive", "rules"))
    if tool == "Read":
        fp = tin.get("file_path")
        if not isinstance(fp, str):
            return
        real = os.path.realpath(fp)
        if os.path.dirname(real) != rules_dir or not real.endswith(".md"):
            return
        anchor = os.path.basename(real)[:-3]
        if anchor not in d["cards"]:
            return
        fsha, data = sha_file(real, lim["max_rule_bytes"])
        if data is None:
            return
        text = data.decode("utf-8", "replace")
        lines = text.split("\n")
        if lines and lines[-1] == "":
            lines.pop()
        total = len(lines)
        off, lm = tin.get("offset", 1), tin.get("limit", lim["read_default_limit_lines"])
        if isinstance(off, bool) or isinstance(lm, bool) or not isinstance(off, int) or not isinstance(lm, int) or off < 1 or lm < 1:
            return
        a, b = off, min(total, off + lm - 1)
        if a > total:
            return
        seen = text_strings(resp, lim["response_scan_chars"]) if resp is not None else None
        shown = [x.strip() for x in lines[a - 1:b] if x.strip()]
        tail = shown[-1][-60:] if shown else ""
        if not seen or not tail or tail not in seen:      # no text came back, or the last line asked for did not arrive
            return
        append(ctx, path, agent=key, ev="PostToolUse", kind="read", ids=[anchor], lines=[[a, b]], total=total, fsha=fsha, tcount=tcount)
    elif isinstance(tool, str) and tool.startswith("mcp__helix-constitution__") and tool.endswith("__load_rule"):
        aid = tin.get("anchor_id")
        if not isinstance(aid, str):
            return
        anchor = aid.lstrip("\u00a7")
        if anchor not in d["cards"]:
            return
        fsha, data = sha_file(rule_path(ctx.root, d, anchor), lim["max_rule_bytes"])
        if data is None:
            return
        full = data.decode("utf-8", "replace")
        body = full.strip()
        strs = string_list(resp, lim["response_scan_chars"]) if resp is not None else None
        if not body or not strs or not any(rule_in_text(s, body, anchor) for s in strs):
            return
        total = len(full.rstrip("\n").split("\n"))
        append(ctx, path, agent=key, ev="PostToolUse", kind="read", ids=[anchor], lines=[[1, total]], total=total, fsha=fsha, tcount=tcount)


def handle_subagent_start(ctx, payload, key, path, mode):
    d = ctx.data
    atype = payload.get("agent_type")
    row = ctx.types["types"].get(atype, ctx.types["default"]) if isinstance(atype, str) else ctx.types["default"]
    if row["skip"]:
        return ""
    parts = [status_line(mode, d["catalog_sha256"])]
    if mode == "dual":
        append(ctx, path, agent=key, ev="SubagentStart", kind="start")
        return parts[0]
    cap = ctx.limits["l0_budget_chars"]
    l0 = ""
    if row["l0"]:
        try:
            with open(os.path.join(ctx.root, "progressive", "core.md"), encoding="utf-8") as fh:
                l0 = fh.read()
        except OSError:
            parts.append("L0 (progressive/core.md) could not be read; read it before any edit.")
    delivered, used = [], len(parts[0]) + len(l0) + 2
    for i in row["anchors"]:
        if i not in d["cards"]:
            continue
        line = card_line(d, i)
        if used + len(line) + 1 <= cap:
            parts.append(line)
            delivered.append(i)
            used += len(line) + 1
    text = "\n".join(parts) + ("\n" + l0 if l0 else "")
    text = text[:cap]
    append(ctx, path, agent=key, ev="SubagentStart", kind="start")
    if delivered:
        append(ctx, path, agent=key, ev="SubagentStart", kind="card", ids=delivered)
    # L0 is outside the per-context budget (plan 2.3); the cards inside the same output are not
    append(ctx, path, agent=key, ev="SubagentStart", kind="emit", chars=sum(len(card_line(d, i)) + 1 for i in delivered))
    return text


def handle_session_start(ctx, payload, path, window, mode):
    d = ctx.data
    from delivery_log import replay, read_rows
    src = payload.get("source")
    src = src if src in SOURCES else "startup"
    notes = []
    prior = sorted(replay(read_rows(path), "main")["card"])
    if src in ("clear", "compact"):
        append(ctx, path, agent="main", ev="SessionStart", kind="compact", src=src)
    st = replay(read_rows(path), "main")
    stale = False
    try:
        cat = jload(os.path.join(ctx.root, "progressive", "catalog.json"))
        _s, data = sha_file(os.path.join(ctx.root, cat["source"]), 64 * 1024 * 1024)
        if data is not None and hashlib.sha256(data).hexdigest() != cat["source_sha256"]:
            stale = True
    except (HookError, KeyError, TypeError):
        stale = True
    if not stale and st["stale"]:
        append(ctx, path, agent="main", ev="SessionStart", kind="fresh")      # canon matches the catalog again: lift the block
    if stale:
        append(ctx, path, agent="main", ev="SessionStart", kind="stale")
        notes.append("The rule catalog differs from canon. High-risk actions are blocked in this session. Regenerate the "
                     "layers (scripts/context/build_layers.py) and restart the session; the full carrier is the fallback.")
    out = {"must": [], "should": [], "pending": [], "action_class": "none", "budget_chars": ctx.limits["output_cap_chars"]}
    if src == "compact" and mode != "dual":
        out["should"] = prior                          # what compaction dropped is delivered again, within the budget
    text, delivered, pending = compose(ctx, d, st, "main", out, window, True, mode, notes)
    if mode == "dual":
        text, delivered, pending = status_line(mode, d["catalog_sha256"]), [], []
    append(ctx, path, agent="main", ev="SessionStart", kind="start", src=src)
    if delivered:
        append(ctx, path, agent="main", ev="SessionStart", kind="card", ids=delivered)
    append(ctx, path, agent="main", ev="SessionStart", kind="emit", chars=len(text))
    append(ctx, path, agent="main", ev="SessionStart", kind="pending", ids=pending)
    return text


def degraded(ev, raw, ctx, why):
    """Router, tables or ledger unusable: say so, and block a high-risk PreToolUse (plan 2.5)."""
    note = "HELIX-CTX DEGRADED: routing is down (%s). L0 and L1 are in force; high-risk actions are blocked until it is fixed." % why
    if ev != "PreToolUse":
        return 0, hso(ev, note), ""
    r = ctx.router if ctx is not None else None
    try:
        if r is not None:
            texts, cut = r.risk_texts(raw)                           # (strings, too-large flag): the router's own fail-closed screen
            risky = bool(cut) or any(r.fail_closed_risky(t) for t in texts)
        else:
            risky = bool(FALLBACK_RISK.search(JSON_WS.sub(" ", raw[:FALLBACK_SCAN])))
    except Exception:
        risky = True
    if risky:
        return 2, "", note + " This action holds a high-risk token and was blocked.\n"
    return 0, hso(ev, note), ""


def run(ev, raw, ctx):
    """(rc, stdout, stderr)."""
    mode = os.environ.get("HELIX_CONSTITUTION_MODE", "progressive") or "progressive"
    notes = []
    if mode not in MODES:
        notes.append("HELIX-CTX ERROR: HELIX_CONSTITUTION_MODE=%r is not one of %s; running as progressive." % (mode[:40], ", ".join(MODES)))
        mode = "progressive"
    if mode == "monolith":
        return 0, "", ""                      # the router is off; the full carrier is loaded
    try:
        payload = json.loads(raw)
    except (ValueError, RecursionError):
        return degraded(ev, raw, None, "payload is not usable json")
    if not isinstance(payload, dict):
        return degraded(ev, raw, None, "payload is not an object")
    if not ctx.load():
        return degraded(ev, raw, ctx, ctx.err)
    from delivery_log import LedgerError, valid_session, ledger_path, agent_key
    window = window_of(payload)
    sid = payload.get("session_id")
    aid = payload.get("agent_id")
    if aid is not None and (not isinstance(aid, str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,%d}" % ctx.limits["max_agent_id_chars"], aid)):
        return degraded(ev, raw, ctx, "agent id is not usable")
    key = agent_key(aid)
    if not valid_session(sid):
        if ev == "PreToolUse":
            tool = payload.get("tool_name")
            tin = payload.get("tool_input") if isinstance(payload.get("tool_input"), dict) else {}
            if isinstance(tool, str) and is_recovery(ctx.table, tool, tin):
                return 0, "", ""
            out = ctx.router.build(ctx.data, "PreToolUse", payload, window, {})
            if out["blocked"] or any(ctx.table["classes"].get(c, {"block": True})["block"] for c in out["action_classes"]):
                return 2, "", "HELIX-CTX BLOCKED: the hook input has no session id, so no rule can be counted as read. High-risk actions are blocked.\n"
        return 0, hso(ev, status_line(mode, ctx.data["catalog_sha256"]) + "\nThe hook input has no session id; the delivery ledger is off."), ""
    path = ledger_path(ctx.sdir, sid)
    try:
        if ev == "SessionStart":
            return 0, hso(ev, handle_session_start(ctx, payload, path, window, mode) + "\n"), ""
        if ev == "UserPromptSubmit":
            text = handle_prompt(ctx, payload, key, path, window, mode, notes)
            return 0, (hso(ev, text) if text else ""), ""
        if ev == "PreToolUse":
            return handle_pretool(ctx, payload, key, path, window, mode, notes)
        if ev == "PostToolUse":
            if mode != "dual":
                credit_read(ctx, payload, key, path)
            return 0, "", ""
        if ev == "SubagentStart":
            text = handle_subagent_start(ctx, payload, key, path, mode)
            return 0, (hso(ev, text) if text else ""), ""
        if ev == "PostCompact":
            append(ctx, path, agent=key, ev=ev, kind="compact", src="PostCompact")
            return 0, "", ""
    except LedgerError as exc:
        return degraded(ev, raw, ctx, "ledger: %s" % exc)
    except Exception as exc:                  # a defect of the hook itself fails closed for PreToolUse, never a traceback
        return degraded(ev, raw, ctx, "internal error: %s" % type(exc).__name__)
    return 2, "", "context_hook: unknown event\n"


def check_data(root):
    ctx = Ctx(root, "")
    if not ctx.load():
        sys.stderr.write("context_hook --check-data: %s\n" % ctx.err)
        return 2
    names = [c["name"] for c in ctx.data["classes"]["classes"]]
    bad = []
    for n in names:
        if n not in ctx.table["classes"]:
            bad.append("class %s has no row in blocking_table.json" % n)
    for n in ctx.table["classes"]:
        if n not in names:
            bad.append("blocking_table.json row %s is not an action class" % n)
        elif not ctx.table["classes"][n]["block"]:
            bad.append("class %s is a risky class and must block" % n)
    for n, row in list(ctx.types["types"].items()) + [("default", ctx.types["default"])]:
        for i in row["anchors"]:
            if i not in ctx.data["cards"]:
                bad.append("agent type %s names unknown anchor %s" % (n, i))
    for c in ctx.data["classes"]["classes"]:
        for i in c["must"]:
            if not os.path.isfile(rule_path(root, ctx.data, i)):
                bad.append("must anchor %s has no rule file" % i)
    for b in bad:
        sys.stderr.write("FAIL " + b + "\n")
    sys.stdout.write("context_hook --check-data: %d classes, %d agent types, %s\n" % (
        len(names), len(ctx.types["types"]), "FAIL" if bad else "ok"))
    return 1 if bad else 0


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("event", nargs="?")
    ap.add_argument("--root", default=os.path.abspath(os.path.join(HERE, "..", "..")))
    ap.add_argument("--state-dir", default=None)
    ap.add_argument("--check-data", action="store_true")
    ap.add_argument("--brief", action="store_true")
    ap.add_argument("--task", default=None)
    try:
        a = ap.parse_args(argv)
    except SystemExit:
        return 2
    if a.check_data:
        return check_data(a.root)
    from delivery_log import LedgerError, state_dir
    if a.brief:
        ctx = Ctx(a.root, "")
        if not a.task or not ctx.load():
            sys.stderr.write("context_brief: %s\n" % (ctx.err or "--task is required"))
            return 2
        out = ctx.router.build(ctx.data, "UserPromptSubmit", {"prompt": a.task}, "unknown", {})
        block = brief_block(ctx, ctx.data, out)
        sys.stdout.write((block + "\n") if block else "no rule cards selected for this task\n")
        return 0
    if a.event not in EVENTS:
        sys.stderr.write("context_hook: event must be one of %s\n" % ", ".join(EVENTS))
        return 2
    cap = 8 * 1024 * 1024
    try:
        cap = jload(os.path.join(a.root, "config", "context", "hook_limits.json"))["max_stdin_bytes"]
    except (HookError, KeyError):
        pass
    data = sys.stdin.buffer.read(cap + 1)
    if len(data) > cap:
        if a.event == "PreToolUse":
            sys.stderr.write("HELIX-CTX BLOCKED: the hook input is larger than %d bytes and cannot be checked.\n" % cap)
            return 2
        return 0
    raw = data.decode("utf-8", "replace")
    try:
        sdir = state_dir(a.state_dir)
    except LedgerError as exc:
        rc, so, se = degraded(a.event, raw, None, str(exc))
    else:
        rc, so, se = run(a.event, raw, Ctx(a.root, sdir))
    sys.stdout.write(so)
    sys.stderr.write(se)
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
