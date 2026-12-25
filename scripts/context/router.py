#!/usr/bin/env python3
"""router.py - deterministic task-aware context router, SHADOW mode only (context-efficiency plan, WP3).

Purpose : given a hook event (SessionStart, UserPromptSubmit, PreToolUse) and its payload, decide which L3 full
          anchors (`must`: the anchors of the action class, needed at level full before a high-risk action) and
          which L2 cards (`should`: anchors selected for the task) apply, and print the plan as canonical JSON:
          {action_class, action_classes, must, should, pending, reasons, unresolved, budget_chars, catalog_sha256,
           fallback, layers, blocked, blocked_reason, truncated, mode, event, agent, window}.
          It makes no model call and no network call, imports only the standard library and is a pure function of
          its inputs and of the tables under config/context and the generated layers under progressive/.
          SHADOW: it records what it would select (hashes only, never prompt or command text) to a log and changes
          nothing that is loaded.  No hook calls it yet (WP4/WP10).
Usage   : router.py --event NAME --payload FILE|- [--agent KEY] [--window N|unknown] [--root DIR]
                    [--shadow-log FILE] [--declare FILE] [--mode shadow]
          router.py --check-data [--root DIR]
Exit    : 0 selected; 2 unreadable input (payload, event, data table, declaration): a bounded fail-closed JSON is
          still printed.  --check-data: 0 ok, 1 a table breaks a limit or names a missing anchor, 2 unreadable.
Fail-closed: when the prompt cannot be resolved the output says so (`unresolved`, `fallback: "bounded"`, layer L1);
          the action class table still applies because it does not read the prompt; an unparseable command that
          contains a high-risk token is `blocked`; an unreadable catalog blocks a high-risk command.  The router
          never lists more than `max_listed_ids` ids (the corpus has 332 cards).
Ceiling : prompt text is cut at `max_prompt_chars` (20,000) and `truncated` is reported; `should` holds at most
          `max_should` ids and the card bytes of `should` stay within `budget_chars`, the rest is `pending`.
Side-effects: appends one JSON line to the shadow log (default $HOME/.local/state/helix-context/router_shadow.jsonl,
          or $HELIX_CONTEXT_SHADOW_LOG); a log that cannot be written never changes the result.
See also: docs/scripts/router.md, tests/context/test_router.sh, scripts/gates/cm_context_router.sh
"""
import argparse
import datetime
import fnmatch
import hashlib
import json
import os
import re
import shlex
import sys
import unicodedata

EVENTS = ("SessionStart", "UserPromptSubmit", "PreToolUse")
SEPARATORS = set(";&|()")
WRAPPERS = {"sudo", "doas", "nohup", "time", "command", "exec", "setsid", "builtin"}
SHELLS = {"bash", "sh", "zsh", "dash", "ksh"}
# used only when the action class table cannot be read: a command that holds one of these is blocked
BUILTIN_HIGH_RISK = re.compile(
    r"(?<![\w-])(?:rm|shred|chmod|chown|find|rsync|dd|mkfs)(?![\w-])"
    r"|git\s+(?:-C\s+\S+\s+)?(?:push|merge|tag|rm)\b|gh\s+(?:pr\s+merge|release)\b")
STOP = frozenset("that this with from have will your what when where which should would could about into than "
                 "then them they their there these those been being were does done make made just also only "
                 "more most some such very like need want please using used use able".split())


class DataError(Exception):
    pass


def jload(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, ValueError) as exc:
        raise DataError("%s: %s" % (os.path.basename(path), exc))


def id_key(i):
    return tuple((0, int(p)) if p.isdigit() else (1, p) for p in re.findall(r"\d+|[A-Za-z_]+", i))


def load_data(root):
    cfg = os.path.join(root, "config", "context")
    prog = os.path.join(root, "progressive")
    d = {}
    try:
        with open(os.path.join(prog, "cards.json"), "rb") as fh:
            raw = fh.read()
    except OSError as exc:
        raise DataError("cards.json: %s" % exc)
    d["catalog_sha256"] = hashlib.sha256(raw).hexdigest()
    try:
        cards = json.loads(raw.decode("utf-8"))["cards"]
        d["cards"] = {c["id"].lstrip("\u00a7"): c for c in cards}
    except (ValueError, KeyError, TypeError) as exc:
        raise DataError("cards.json: %s" % exc)
    groups, cur = {}, None
    try:
        with open(os.path.join(prog, "index.md"), encoding="utf-8") as fh:
            for line in fh:
                if line.startswith("## "):
                    cur = line[3:].strip()
                    groups[cur] = []
                elif line.startswith("ids: ") and cur:
                    groups[cur] = [x for x in line[5:].strip().split(",") if x]
    except OSError as exc:
        raise DataError("index.md: %s" % exc)
    d["groups"] = groups
    try:
        d["triggers"] = jload(os.path.join(cfg, "group_triggers.json"))["groups"]
        d["classes"] = jload(os.path.join(cfg, "action_classes.json"))
        d["budgets"] = jload(os.path.join(cfg, "budgets.json"))
        d["paths"] = jload(os.path.join(cfg, "path_classes.json"))["classes"]
        d["rules"] = jload(os.path.join(cfg, "governance_rules.json"))
        for c in d["classes"]["classes"]:
            c["_cmd"] = [re.compile(x) for x in c.get("commands", [])]
            c["_pcmd"] = re.compile(c["path_commands"]) if c.get("path_commands") else None
        d["budgets"]["tiers"][-1]["budget_chars"]
        d["rules"]["limits"]["max_should"]
    except (re.error, KeyError, TypeError, IndexError) as exc:
        raise DataError("table shape: %s" % exc)
    return d


_TERM = {}


def term_re(term):
    r = _TERM.get(term)
    if r is None:
        body = re.escape(term).replace("\\ ", r"\s+").replace("\\-", r"[-\s]")
        suffix = r"(?:s|es|d|ed|ing)?" if re.fullmatch(r"[a-z]+", term) else ""
        r = re.compile(r"(?<!\w)" + body + suffix + r"(?!\w)")
        _TERM[term] = r
    return r


def normalize(text):
    t = unicodedata.normalize("NFKC", text)
    t = "".join(ch for ch in t if unicodedata.category(ch) != "Cf")
    return re.sub(r"\s+", " ", t.casefold()).strip()


def non_latin(text):
    letters = [ch for ch in text if unicodedata.category(ch).startswith("L")]
    if len(letters) < 3:
        return False
    latin = sum(1 for ch in letters if unicodedata.name(ch, "").startswith("LATIN"))
    return latin / len(letters) < 0.5


# ---------------------------------------------------------------- command analysis
def strip_prefix(tokens):
    i = 0
    while i < len(tokens):
        t = tokens[i]
        if re.match(r"^[A-Za-z_]\w*=", t) or t in WRAPPERS or t == "env":
            i += 1
        elif t in ("nice", "ionice"):
            i += 1
            while i < len(tokens) and tokens[i].startswith("-"):
                i += 2 if tokens[i] in ("-n", "-c") else 1
        elif t == "timeout":
            i += 1
            while i < len(tokens) and tokens[i].startswith("-"):
                i += 2 if tokens[i] in ("-s", "-k") else 1
            if i < len(tokens) and re.match(r"^\d", tokens[i]):
                i += 1
        else:
            break
    return tokens[i:]


def split_segments(cmd):
    """Token lists of the simple commands of cmd. Raises ValueError when cmd cannot be parsed."""
    lex = shlex.shlex(cmd, posix=True, punctuation_chars=True)
    lex.whitespace_split = True
    lex.commenters = ""
    segs, cur = [], []
    for t in list(lex):
        if t and set(t) <= SEPARATORS:
            if cur:
                segs.append(cur)
            cur = []
        else:
            cur.append(t)
    if cur:
        segs.append(cur)
    return segs


def command_segments(cmd, depth=0):
    """Every simple command of cmd as a string, following `bash -c`, command substitution and backticks."""
    out, indirect = [], False
    for seg in split_segments(cmd):
        seg = strip_prefix(seg)
        if not seg:
            continue
        if seg[0] in SHELLS and "-c" in seg[1:] and depth < 3:
            k = seg.index("-c", 1)
            if k + 1 < len(seg):
                o, ind = command_segments(seg[k + 1], depth + 1)
                out += o
                indirect = indirect or ind
                continue
        if seg[0] in ("eval", "xargs"):
            indirect = True
        out.append(" ".join(seg))
    if depth < 3:
        for m in re.finditer(r"\$\(([^()]*)\)|`([^`]*)`", cmd):
            inner = m.group(1) or m.group(2) or ""
            if inner.strip():
                try:
                    o, ind = command_segments(inner, depth + 1)
                except ValueError:
                    o, ind = [inner.strip()], True
                out += o
                indirect = indirect or ind
    return out, indirect


def classes_for_segments(classes, segs):
    hit = []
    for c in classes:
        for s in segs:
            first = s.split(" ", 1)[0]
            if any(r.search(s) for r in c["_cmd"]) or (
                    c["_pcmd"] is not None and first in c.get("path_command_verbs", []) and c["_pcmd"].search(s)):
                hit.append(c["name"])
                break
    return hit


def classes_for_path(classes, path):
    return [c["name"] for c in classes if any(fnmatch.fnmatchcase(path, g) for g in c.get("paths", []))]


# ---------------------------------------------------------------- selection
def window_tier(budgets, window):
    for t in budgets["tiers"]:
        if isinstance(window, int) and window >= t["min_window"]:
            return t
    return budgets["tiers"][-1]


def select_text(d, text, reasons, with_rank):
    """Pins first (table order), then ranked cards of the matched groups. Returns the ordered ids."""
    ordered, seen = [], set()

    def add(i, why):
        if i in d["cards"] and i not in seen:
            seen.add(i)
            ordered.append(i)
            reasons.append(why + "->" + i)

    for pin in d["rules"]["pins"]:
        hit = [p for p in pin["any"] if term_re(p).search(text)]
        if hit:
            for i in pin["should"]:
                add(i, "pin:%s:%s" % (pin["id"], hit[0]))
    matched = {}
    for g in sorted(d["triggers"]):
        hit = [t for t in d["triggers"][g] if term_re(t).search(text)]
        if hit:
            matched[g] = hit
            reasons.append("trigger:%s:%s" % (g, ",".join(sorted(hit))))
    if with_rank and matched:
        ptoks = {w for w in re.findall(r"\w+", text) if len(w) >= 4 and w not in STOP}
        lim = d["rules"]["limits"]
        scored = []
        for g, hits in matched.items():
            hw = {w for h in hits for w in re.findall(r"\w+", h)}
            per = []
            for i in d["groups"].get(g, []):
                c = d["cards"].get(i)
                if not c:
                    continue
                ctoks = {w for w in re.findall(r"\w+", normalize(c["text"])) if len(w) >= 4}
                sc = len(ptoks & ctoks) + 2 * len(hw & ctoks)
                if sc > 0:
                    per.append((-sc, id_key(i), i, g))
            per.sort()
            scored += per[: lim["per_group"]]
        scored.sort()
        for _, _, i, g in scored[: lim["total_ranked"]]:
            add(i, "rank:%s" % g)
    return ordered


def build(d, event, payload, window, declare):
    out = {"action_class": "none", "action_classes": [], "must": [], "should": [], "pending": [], "reasons": [],
           "unresolved": [], "fallback": None, "layers": [], "blocked": False, "blocked_reason": "",
           "truncated": False}
    tier = window_tier(d["budgets"], window)
    out["budget_chars"] = tier["budget_chars"]
    if window == "invalid":
        out["unresolved"].append("window:invalid")
    cls_names, should, reasons = [], [], out["reasons"]
    classes = d["classes"]["classes"]
    cls_by_name = {c["name"]: c for c in classes}
    fallback = False
    if event == "UserPromptSubmit":
        prompt = payload.get("prompt") if isinstance(payload, dict) else None
        if not isinstance(prompt, str):
            prompt = ""
            out["unresolved"].append("prompt:missing")
        if len(prompt) > d["budgets"]["max_prompt_chars"]:
            prompt = prompt[: d["budgets"]["max_prompt_chars"]]
            out["truncated"] = True
        text = normalize(prompt)
        if not text:
            out["unresolved"].append("prompt:empty")
            fallback = True
        elif non_latin(text):
            out["unresolved"].append("prompt:non-latin-script")
            fallback = True
        ordered = select_text(d, text, reasons, True)
        should += ordered
        if not ordered and not fallback:
            out["unresolved"].append("prompt:no-group-matched")
            fallback = True
    elif event == "PreToolUse":
        tool = payload.get("tool_name") if isinstance(payload, dict) else None
        tin = payload.get("tool_input") if isinstance(payload, dict) else None
        tin = tin if isinstance(tin, dict) else {}
        if tool == "Bash":
            cmd = tin.get("command")
            if not isinstance(cmd, str) or not cmd.strip():
                out["unresolved"].append("command:missing")
                fallback = True
            else:
                try:
                    segs, indirect = command_segments(cmd)
                    cls_names += classes_for_segments(classes, segs)
                    if indirect:
                        out["unresolved"].append("command:indirect")
                    should += select_text(d, normalize(" ".join(segs)), reasons, False)
                except ValueError:
                    out["unresolved"].append("command:unparseable")
                    fallback = True
                    lenient = [p.strip() for p in re.split(r"[;&|\n]+", cmd) if p.strip()]
                    cls_names += classes_for_segments(classes, lenient)
                    risky = BUILTIN_HIGH_RISK.search(cmd) or any(
                        re.search(r"(?<![\w-])%s(?![\w-])" % re.escape(t), cmd)
                        for t in d["classes"]["high_risk_tokens"])
                    if cls_names or risky:
                        out["blocked"] = True
                        out["blocked_reason"] = "unparseable command holds a high-risk token"
        path = tin.get("file_path") or tin.get("notebook_path") or tin.get("path")
        if tool in d["classes"]["path_tools"] and isinstance(path, str) and path:
            cls_names += classes_for_path(classes, path)
            for pc in d["paths"]:
                if any(fnmatch.fnmatchcase(path, g) for g in pc["globs"]):
                    for i in pc.get("should", []):
                        if i in d["cards"] and i not in should:
                            should.append(i)
                            reasons.append("path:%s->%s" % (pc["name"], i))
    # a declaration only adds, it never removes
    for n in declare.get("class_names", []):
        if n in cls_by_name:
            cls_names.append(n)
            reasons.append("declare:class:%s" % n)
        else:
            out["unresolved"].append("declare:unknown-class:%s" % n)
    for i in declare.get("add", []):
        if i in d["cards"]:
            if i not in should:
                should.append(i)
                reasons.append("declare:add->%s" % i)
        else:
            out["unresolved"].append("declare:unknown-id:%s" % i)
    order = [c["name"] for c in classes]
    cls_names = [n for n in order if n in set(cls_names)]
    out["action_classes"] = cls_names
    out["action_class"] = cls_names[0] if cls_names else "none"
    must = []
    for n in cls_names:
        for i in cls_by_name[n]["must"]:
            if i not in must:
                must.append(i)
        reasons.append("class:%s" % n)
    out["must"] = must
    should = [i for i in should if i not in must]
    mx = d["rules"]["limits"]["max_should"]
    pending, should = should[mx:], should[:mx]
    used, keep = 0, []
    for k, i in enumerate(should):
        size = len(d["cards"][i]["text"].encode("utf-8")) + 24
        if used + size > tier["budget_chars"]:
            pending = should[k:] + pending
            break
        used += size
        keep.append(i)
    out["should"], out["pending"] = keep, pending
    if fallback:
        out["fallback"] = "bounded"
        out["layers"] = ["L1"]
        out["fallback_classes"] = [c["name"] for c in classes]
    out["unresolved"] = sorted(set(out["unresolved"]))
    out["reasons"] = list(dict.fromkeys(reasons))
    return out


def fail_closed(event, payload_text, why):
    out = {"mode": "shadow", "event": event, "error": why, "fallback": "bounded", "layers": ["L1"], "must": [],
           "should": [], "pending": [], "action_class": "none", "action_classes": [], "blocked": False,
           "blocked_reason": "", "unresolved": ["input:unreadable"], "reasons": [], "truncated": False,
           "budget_chars": 3000, "catalog_sha256": ""}
    if event == "PreToolUse" and payload_text and BUILTIN_HIGH_RISK.search(payload_text):
        out["blocked"] = True
        out["blocked_reason"] = "input unreadable and holds a high-risk token"
    return out


def dumps(o):
    return json.dumps(o, sort_keys=True, ensure_ascii=True, separators=(",", ":")) + "\n"


def shadow_log(path, rec):
    try:
        os.makedirs(os.path.dirname(path) or ".", mode=0o700, exist_ok=True)
        with open(path, "a", encoding="utf-8") as fh:
            fh.write(json.dumps(rec, sort_keys=True, separators=(",", ":")) + "\n")
    except OSError as exc:
        sys.stderr.write("router: shadow log not written: %s\n" % exc)


# ---------------------------------------------------------------- data check
def check_data(root):
    try:
        d = load_data(root)
    except DataError as exc:
        print("BLIND: %s" % exc)
        return 2
    errs = []
    cards = d["cards"]
    lim = d["classes"]["limits"]
    for c in d["classes"]["classes"]:
        if len(c["must"]) > lim["max_must"]:
            errs.append("class %s has %d must ids (max %d)" % (c["name"], len(c["must"]), lim["max_must"]))
        size = 0
        for i in c["must"]:
            if i not in cards:
                errs.append("class %s: must id %s is not an anchor" % (c["name"], i))
                continue
            try:
                size += os.path.getsize(os.path.join(root, cards[i]["rule"]))
            except OSError:
                errs.append("class %s: rule file of %s unreadable" % (c["name"], i))
        if size > lim["max_bytes"]:
            errs.append("class %s: %d B of rule text over %d" % (c["name"], size, lim["max_bytes"]))
        elif size > lim["warn_bytes"]:
            print("warn: class %s is %d B (warn at %d)" % (c["name"], size, lim["warn_bytes"]))
        if not c["must"]:
            errs.append("class %s has no must ids" % c["name"])
    for p in d["rules"]["pins"]:
        for i in p["should"]:
            if i not in cards:
                errs.append("pin %s: %s is not an anchor" % (p["id"], i))
        for ph in p["any"]:
            if len(ph) < 2 or ph != ph.casefold():
                errs.append("pin %s: phrase %r is too short or not lowercase" % (p["id"], ph))
    for pc in d["paths"]:
        for i in pc.get("should", []):
            if i not in cards:
                errs.append("path class %s: %s is not an anchor" % (pc["name"], i))
        for g in pc.get("groups", []):
            if g not in d["groups"]:
                errs.append("path class %s: group %s unknown" % (pc["name"], g))
    for g in d["triggers"]:
        if g not in d["groups"]:
            errs.append("trigger group %s is not in the L1 index" % g)
    for g, ids in d["groups"].items():
        for i in ids:
            if i not in cards:
                errs.append("L1 index lists %s which has no card" % i)
    tiers = d["budgets"]["tiers"]
    mins = [t["min_window"] for t in tiers]
    if not tiers or mins[-1] != 0 or mins != sorted(mins, reverse=True):
        errs.append("budget tiers must descend and end at min_window 0")
    for t in tiers:
        if not 0 < t["budget_chars"] <= 9000:
            errs.append("budget_chars %s outside 1..9000 (platform limit 10000)" % t["budget_chars"])
    for e in errs:
        print("FAIL: " + e)
    print("check-data: %d error(s)" % len(errs))
    return 1 if errs else 0


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--root", default=os.path.abspath(
        os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")))
    ap.add_argument("--event")
    ap.add_argument("--payload")
    ap.add_argument("--agent", default="unknown")
    ap.add_argument("--window", default="unknown")
    ap.add_argument("--shadow-log", default=None)
    ap.add_argument("--declare", default=None)
    ap.add_argument("--mode", default="shadow", choices=["shadow"])
    ap.add_argument("--check-data", action="store_true")
    a = ap.parse_args(argv)
    if a.check_data:
        return check_data(a.root)
    if a.event not in EVENTS or not a.payload:
        sys.stdout.write(dumps(fail_closed(a.event, "", "unknown event or no payload")))
        sys.stderr.write("router: --event must be one of %s and --payload is required\n" % ", ".join(EVENTS))
        return 2
    try:
        raw = sys.stdin.read() if a.payload == "-" else open(a.payload, encoding="utf-8", errors="replace").read()
    except OSError as exc:
        sys.stdout.write(dumps(fail_closed(a.event, "", "payload unreadable: %s" % exc)))
        return 2
    window = "unknown"
    if a.window != "unknown":
        window = int(a.window) if re.fullmatch(r"\d{1,12}", a.window) else "invalid"
    try:
        payload = json.loads(raw)
    except ValueError as exc:
        sys.stdout.write(dumps(fail_closed(a.event, raw, "payload is not json: %s" % exc)))
        return 2
    declare = {}
    if a.declare:
        try:
            dj = jload(a.declare)
            declare = {"class_names": [dj["class"]] if isinstance(dj.get("class"), str) else [],
                       "add": [x for x in dj.get("add", []) if isinstance(x, str)]}
        except (DataError, AttributeError, TypeError) as exc:
            sys.stdout.write(dumps(fail_closed(a.event, raw, "declaration unreadable: %s" % exc)))
            return 2
    try:
        d = load_data(a.root)
    except DataError as exc:
        sys.stdout.write(dumps(fail_closed(a.event, raw, "data unreadable: %s" % exc)))
        return 2
    out = build(d, a.event, payload, window, declare)
    out.update({"mode": "shadow", "event": a.event, "agent": a.agent, "catalog_sha256": d["catalog_sha256"],
                "window": window})
    text = dumps(out)
    sys.stdout.write(text)
    path = a.shadow_log or os.environ.get("HELIX_CONTEXT_SHADOW_LOG") or os.path.join(
        os.environ.get("HOME", "."), ".local", "state", "helix-context", "router_shadow.jsonl")
    subject = ""
    if isinstance(payload, dict):
        tin = payload.get("tool_input") if isinstance(payload.get("tool_input"), dict) else {}
        subject = str(payload.get("prompt") or tin.get("command") or tin.get("file_path") or "")
    shadow_log(path, {"v": 1, "ts": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                      "event": a.event, "agent": a.agent, "window": window,
                      "subject_sha256": hashlib.sha256(subject.encode("utf-8", "replace")).hexdigest(),
                      "subject_chars": len(subject), "action_class": out["action_class"], "must": out["must"],
                      "should": out["should"], "pending": out["pending"], "fallback": out["fallback"],
                      "blocked": out["blocked"], "unresolved": out["unresolved"],
                      "output_sha256": hashlib.sha256(text.encode()).hexdigest(),
                      "catalog_sha256": d["catalog_sha256"]})
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
