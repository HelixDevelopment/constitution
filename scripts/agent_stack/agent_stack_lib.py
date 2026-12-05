#!/usr/bin/env python3
"""scripts/agent_stack/agent_stack_lib.py

Purpose : The ONE implementation behind the agent-stack posture tooling. It reads
          scripts/agent_stack/policy.tsv (the declared posture) and the actual
          configuration files the CLI agents load, and reports findings from a
          CLOSED vocabulary. verify_agent_stack_policy.py (read-only), the gate
          cm_agent_stack_no_fail_open.sh and the tests all call THIS code, so a
          verdict can never disagree with itself (§11.4.249: one producer, one
          oracle, one gate).
Inputs  : policy.tsv (override HELIX_AGENT_STACK_POLICY); a `home` dir and a
          `root` (project) dir. Nothing else: no ambient $HOME, no cwd guessing.
Outputs : lists of Finding objects (see the Finding docstring).
Exit    : n/a (library). Rule identifiers are the contract.
Deps    : python3 >= 3.8 (stdlib only).
Cross-refs: §11.4.252 fail-closed · §11.4.201(6)(7) control needles ·
          §11.4.287 blast radius · §11.4.232 bounded hooks · §11.4.280 honest gaps,
          docs/manuals/agent_stack_policy_manual.md
Classification: universal (§11.4.17) — carries no project literal; every path,
          key and tolerated value comes from the policy DATA file.

── THE THREE DEFECT CLASSES, and why each is a class and not an instance ──────
A gate that only knew "enableAllProjectMcpServers must be false" would go green
the moment the next permissive switch appears. The audit's six findings are three
CLASSES:

  1. FAIL-OPEN DEFAULT      a switch whose permissive value silently converts an
                            approval prompt into an approval (§11.4.252).
  2. DUPLICATE AUTHORITY    two places declaring the same fact, where at most one
                            can win and the loser drops a capability silently
                            (§11.4.106, §11.4.227).
  3. UNBOUNDED HOOK         a hook with no timeout, i.e. a hook that can stall
                            every tool call with no bound (§11.4.232).

Every row of policy.tsv is one instance of one of those classes; the analyzer
implements the class, so a NEW instance of a known class fails the same gate the
moment it is declared (§11.4.224: the gate is authored against the class).

── THE CONTROL NEEDLE (§11.4.201(7)(b)) ───────────────────────────────────────
The dangerous direction here is a FALSE NULL: "no dangerous key found" is what a
clean config and an unreadable config both look like. So this library refuses to
report a rule as satisfied unless it first certified that its own rule evaluator
FIRES on a known-dangerous artifact through the SAME code path
(`rule_fires_on_needle`). A file that is absent is reported `absent` (not clean,
not a pass — the caller decides); a file that exists but cannot be parsed is
BLIND, never clean.
"""

import json
import os
import re
import sys

POLICY_ENV = "HELIX_AGENT_STACK_POLICY"
DEFAULT_POLICY_REL = os.path.join("scripts", "agent_stack", "policy.tsv")

# The closed severity vocabulary. There is deliberately no "WARN" a caller could
# read as success: a finding is a finding.
FAIL = "FAIL"
BLIND = "BLIND"
SKIP = "SKIP"
OK_STATUS = "PASS"
PASS = OK_STATUS  # alias: the vocabulary is read as PASS throughout the tooling
ABSENT = "absent"

KIND_FAIL_OPEN = "fail_open"
KIND_HOOK_REQUIRED = "hook_required"
KIND_AUTHORITY = "authority"
KIND_PLUGIN_DIR = "plugin_dir"
KIND_GRANT = "grant"
KIND_HOOK_EMITTER = "hook_emitter"

DANGER_HOME_ROOT = "@HOME_ROOT"
DANGER_ABSENT = "@ABSENT"
DANGER_UNDECLARED_MCP = "@UNDECLARED_MCP"

REPO_PREFIX = "REPO:"
POLICY_CELLS = 9


class Finding:
    """One verdict about one (platform, file, key).

    status  : PASS | FAIL | BLIND | SKIP | absent
    rule    : a stable identifier a gate or test may assert BY NAME, e.g.
              'FAILOPEN-CLAUDE-ENABLEALLPROJECTMCPSERVERS' / 'AUTH-OPENCODE-MCP'
    path    : the file the verdict is about (absolute)
    detail  : the measured evidence string (values, never secrets)
    fix     : the concrete corrective action (and, where one exists, the command)
    """

    __slots__ = ("status", "rule", "platform", "path", "key", "detail", "fix", "kind")

    def __init__(self, status, rule, platform, path, key, detail, fix="", kind=""):
        self.status = status
        self.rule = rule
        self.platform = platform
        self.path = path
        self.key = key
        self.detail = detail
        self.fix = fix
        self.kind = kind

    def as_dict(self):
        return {
            "status": self.status,
            "rule": self.rule,
            "platform": self.platform,
            "path": self.path,
            "key": self.key,
            "detail": self.detail,
            "fix": self.fix,
            "kind": self.kind,
        }

    def __repr__(self):
        return f"Finding({self.status} {self.rule} {self.path})"


class PolicyError(Exception):
    """The policy DATA file itself is unusable. Never silently defaulted."""


# ── policy parsing ──────────────────────────────────────────────────────────
class Row(dict):
    """A policy row: kind, platform, file, key, safe, danger, min, max, note."""

    @property
    def kind(self):
        return self["kind"]

    @property
    def platform(self):
        return self["platform"]


def policy_path(root):
    override = os.environ.get(POLICY_ENV, "").strip()
    return override or os.path.join(root, DEFAULT_POLICY_REL)


def load_policy(path):
    """Parse policy.tsv into rows. `#` starts a comment; a blank line is allowed.

    A malformed line is a PolicyError, never skipped: a policy file whose rows
    silently disappear is exactly the blind instrument §11.4.201(6) forbids.
    """
    try:
        with open(path, encoding="utf-8") as fh:
            lines = fh.readlines()
    except OSError as exc:
        raise PolicyError(f"cannot read the policy file {path}: {exc}") from exc
    rows = []
    for lineno, raw in enumerate(lines, 1):
        line = raw.rstrip("\n")
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        cells = line.split("\t")
        if len(cells) != POLICY_CELLS:
            raise PolicyError(
                f"policy line {lineno} has {len(cells)} Tab-separated cells, expected "
                f"{POLICY_CELLS} (kind, platform, file, key, safe, danger, min, max, note): "
                f"{line[:120]!r}"
            )
        rows.append(
            Row(
                kind=cells[0].strip(),
                platform=cells[1].strip(),
                file=cells[2].strip(),
                key=cells[3].strip(),
                safe=cells[4].strip(),
                danger=cells[5].strip(),
                min_secs=cells[6].strip(),
                max_secs=cells[7].strip(),
                note=cells[8].strip(),
                line=lineno,
            )
        )
    if not rows:
        raise PolicyError(f"policy file {path} declares no rows — an empty policy certifies nothing")
    known = {
        KIND_FAIL_OPEN,
        KIND_HOOK_REQUIRED,
        KIND_AUTHORITY,
        KIND_PLUGIN_DIR,
        KIND_GRANT,
        KIND_HOOK_EMITTER,
    }
    for row in rows:
        if row.kind not in known:
            raise PolicyError(
                f"policy line {row['line']} has unknown kind {row.kind!r} "
                f"(closed set: {', '.join(sorted(known))})"
            )
    return rows


def resolve(cell, home, root):
    """Resolve a policy path cell: `REPO:`-prefixed => against root, else home."""
    cell = cell.strip()
    if cell.startswith(REPO_PREFIX):
        return os.path.normpath(os.path.join(root, cell[len(REPO_PREFIX):]))
    return os.path.normpath(os.path.join(home, cell))


# ── config loading ──────────────────────────────────────────────────────────
_BLOCK_COMMENT_RE = re.compile(r"/\*.*?\*/", re.S)
_TRAILING_COMMA_RE = re.compile(r",(\s*[}\]])")


def _strip_jsonc(text):
    """Strip // and /* */ comments plus trailing commas (JSONC, opencode .jsonc).

    String-literal aware for `//`: a URL inside a string is not a comment. This is
    deliberately conservative — an unparseable result becomes BLIND, never a PASS.
    """
    out = []
    for line in text.splitlines():
        in_string = False
        escaped = False
        cut = len(line)
        for i, ch in enumerate(line):
            if escaped:
                escaped = False
                continue
            if ch == "\\":
                escaped = True
                continue
            if ch == '"':
                in_string = not in_string
                continue
            if not in_string and ch == "/" and i + 1 < len(line) and line[i + 1] == "/":
                cut = i
                break
        out.append(line[:cut])
    joined = _BLOCK_COMMENT_RE.sub("", "\n".join(out))
    return _TRAILING_COMMA_RE.sub(r"\1", joined)


class LoadedFile:
    """The result of trying to read one configuration file.

    state : 'absent' | 'ok' | 'unparseable' | 'not-object'
    data  : the parsed object (only when state == 'ok')
    """

    __slots__ = ("path", "state", "data", "detail")

    def __init__(self, path, state, data=None, detail=""):
        self.path = path
        self.state = state
        self.data = data
        self.detail = detail


def load_config(path):
    """Read a JSON/JSONC object. Absence is data; unreadability is BLIND."""
    if not path or not os.path.exists(path):
        return LoadedFile(path, "absent")
    try:
        with open(path, encoding="utf-8") as fh:
            text = fh.read()
    except OSError as exc:
        return LoadedFile(path, "unparseable", None, f"unreadable: {exc}")
    if not text.strip():
        # An empty file is not an object, and it is not evidence of safety either:
        # the caller reports it BLIND so an empty override cannot license a pass.
        return LoadedFile(path, "unparseable", None, "file is empty")
    candidates = [text]
    if path.endswith(".jsonc"):
        candidates.insert(0, _strip_jsonc(text))
    last = ""
    for candidate in candidates:
        try:
            data = json.loads(candidate)
        except json.JSONDecodeError as exc:
            last = f"{exc.msg} at line {exc.lineno}"
            continue
        if not isinstance(data, dict):
            return LoadedFile(
                path, "not-object", None, f"top level is {type(data).__name__}, not an object"
            )
        return LoadedFile(path, "ok", data)
    return LoadedFile(path, "unparseable", None, f"invalid JSON: {last}")


def dig(obj, dotted):
    """Fetch a dotted key path (`permissions.trustDirectories`). None when absent."""
    cur = obj
    for part in dotted.split("."):
        if not isinstance(cur, dict) or part not in cur:
            return None
        cur = cur[part]
    return cur


def set_dig(obj, dotted, value):
    """Set a dotted key path in place, creating intermediate objects."""
    parts = dotted.split(".")
    cur = obj
    for part in parts[:-1]:
        nxt = cur.get(part)
        if not isinstance(nxt, dict):
            nxt = {}
            cur[part] = nxt
        cur = nxt
    cur[parts[-1]] = value


def has_dig(obj, dotted):
    cur = obj
    for part in dotted.split("."):
        if not isinstance(cur, dict) or part not in cur:
            return False
        cur = cur[part]
    return True


# ── home-root detection (§11.4.287 blast-radius class) ──────────────────────
def _norm(p):
    return os.path.normpath(os.path.abspath(os.path.expanduser(p))) if p else ""


def home_roots(home):
    """The directories whose trust is equivalent to trusting the whole machine.

    $HOME itself, every ancestor of $HOME (so /home and / are each covered by
    their own route), and the filesystem roots. Deliberately lexical: a config
    value is a string, not a resolved inode, and resolving it would let a symlink
    launder the answer.
    """
    home = _norm(home)
    roots = {"/", "~", "$HOME", "${HOME}", "~/"}
    if home:
        roots.add(home)
        parts = home.split(os.sep)
        for i in range(1, len(parts)):
            roots.add(os.sep.join(parts[:i]) or os.sep)
    return roots


def is_home_root(value, home):
    """True when `value` names a home root, an ancestor of one, or a broad glob."""
    if not isinstance(value, str):
        return False
    raw = value.strip()
    if raw in ("/", "~", "$HOME", "${HOME}", "~/", ""):
        return True
    norm = _norm(raw.rstrip("/*") or os.sep)
    roots = home_roots(home)
    if raw.rstrip("/") in roots or norm in roots:
        return True
    home_norm = _norm(home)
    # `norm` being an ANCESTOR of $HOME means trusting it trusts every home under it.
    return bool(home_norm) and home_norm.startswith(norm + os.sep)


# ── rule evaluation (the classes) ───────────────────────────────────────────
def _danger_set(cell):
    return {p.strip() for p in cell.split("|") if p.strip()}


def evaluate_fail_open(row, loaded, home):
    """Evaluate one fail_open row against one loaded file. Returns (status, detail).

    The rule shape is declared by the `danger` cell (boolean / enum / home-root);
    an unrecognised shape is a PolicyError, never a silent PASS.
    """
    danger = row["danger"]
    if not has_dig(loaded.data, row["key"]):
        # An OPTIONAL switch that is absent cannot fail open. A genuine PASS for
        # this row, stated as such (the per-file verdict is assembled by the
        # caller from every row that names that file).
        return PASS, "key absent (an unset switch cannot fail open)"
    value = dig(loaded.data, row["key"])
    if danger == DANGER_HOME_ROOT:
        if not isinstance(value, list):
            return FAIL, (
                f"expected a list of explicitly trusted roots, found "
                f"{type(value).__name__} {value!r} — the safe form is a list naming only the "
                f"project roots actually worked in"
            )
        offenders = [v for v in value if is_home_root(v, home)]
        if offenders:
            joined = ", ".join(sorted(str(o) for o in offenders))
            return FAIL, (
                f"trust list contains a home root or an ancestor of one ({joined}): every "
                f"checkout under it inherits trust, and every tool in those checkouts is "
                f"auto-approved"
            )
        return PASS, f"trust list names only specific roots ({len(value)} entries)"
    if danger in ("true", "false"):
        want_danger = danger == "true"
        as_bool = value if isinstance(value, bool) else str(value).strip().lower() == "true"
        if as_bool == want_danger:
            return FAIL, f"value is {value!r} — the permissive setting is in force"
        return PASS, f"value is {value!r}"
    dangers = _danger_set(danger)
    if isinstance(value, str) and value in dangers:
        return FAIL, f"value is {value!r} (dangerous set: {danger})"
    if not isinstance(value, (str, int, bool)):
        return SKIP, f"value is a {type(value).__name__}, which this rule cannot judge"
    return PASS, f"value is {value!r}"


def rule_fires_on_needle(row, home):
    """CONTROL NEEDLE (§11.4.201(7)(b)): prove the rule FIRES on a dangerous artifact.

    Builds the dangerous value the row declares and pushes it through the SAME
    evaluator the real file goes through. If the rule cannot fire here, every PASS
    it produces on a real file is an unvalidated instrument (§11.4.115(F)) and the
    caller must report BLIND instead of PASS.
    """
    danger = row["danger"]
    if danger == DANGER_HOME_ROOT:
        needle_value = [home or "/home/someone"]
    elif danger in ("true", "false"):
        needle_value = danger == "true"
    else:
        members = sorted(_danger_set(danger))
        if not members:
            return False, "the row declares no dangerous value to needle"
        needle_value = members[0]
    probe = {}
    set_dig(probe, row["key"], needle_value)
    fake = LoadedFile("<needle>", "ok", probe)
    try:
        status, detail = evaluate_fail_open(row, fake, home)
    except PolicyError as exc:
        return False, f"the rule raised on its own needle: {exc}"
    if status == FAIL:
        return True, f"rule fires on the declared dangerous value {needle_value!r} ({detail})"
    return False, (
        f"the rule did NOT fire on its own declared dangerous value {needle_value!r} "
        f"(got {status}: {detail})"
    )


def walk_hook_commands(hooks):
    """Yield (event, index, command, entry) for every command hook in a `hooks` map.

    Handles the three live shapes seen on the audit host:
      {"Event": [{"matcher": "*", "hooks": [{"type":"command","command":"...", "timeout":5}]}]}
      {"Event": [{"type":"command","command":"..."}]}                (flat, older)
      {"Event": {"type":"command","command":"..."}}                  (single object)
    An unreadable shape is yielded with command=None so the caller reports it
    rather than silently walking past a hook it could not read.
    """
    if not isinstance(hooks, dict):
        return
    for event, container in hooks.items():
        if isinstance(container, list):
            entries = container
        elif isinstance(container, dict):
            entries = [container]
        elif container is None:
            continue
        else:
            yield (event, -1, None, container)
            continue
        for idx, entry in enumerate(entries):
            if not isinstance(entry, dict):
                yield (event, idx, None, entry)
                continue
            inner = entry.get("hooks")
            if isinstance(inner, list):
                for sub in inner:
                    if not isinstance(sub, dict):
                        yield (event, idx, None, sub)
                    elif (sub.get("type") or "command") == "command":
                        yield (event, idx, sub.get("command"), sub)
                continue
            if (entry.get("type") or "command") == "command":
                yield (event, idx, entry.get("command"), entry)


def _int_or(value, fallback):
    try:
        return int(value) if value not in ("", "-", None) else fallback
    except (TypeError, ValueError):
        return fallback


def evaluate_hook_row(row, loaded):
    """Evaluate one hook_required row: every command hook must carry the key.

    Returns (status, detail, offenders); offenders is the list the applier uses to
    write the missing key, so the applier never re-implements the detection.
    """
    hooks = dig(loaded.data, "hooks")
    if hooks is None:
        return PASS, "no hooks block (nothing can stall here)", []
    if not isinstance(hooks, dict):
        return FAIL, f"hooks is a {type(hooks).__name__}, not an object", []
    key = row["key"]
    min_secs = _int_or(row["min_secs"], 1)
    max_secs = _int_or(row["max_secs"], 0)
    offenders = []
    seen = 0
    for event, idx, _command, entry in walk_hook_commands(hooks):
        seen += 1
        if not isinstance(entry, dict):
            offenders.append({"event": event, "idx": idx, "entry": None, "reason": "unreadable entry"})
            continue
        value = entry.get(key)
        if value is None:
            offenders.append({"event": event, "idx": idx, "entry": entry, "reason": f"no {key}"})
            continue
        if not isinstance(value, int) or isinstance(value, bool) or value < min_secs:
            offenders.append(
                {
                    "event": event,
                    "idx": idx,
                    "entry": entry,
                    "reason": f"{key} is {value!r} (must be an integer >= {min_secs})",
                }
            )
            continue
        if max_secs and value > max_secs:
            offenders.append(
                {
                    "event": event,
                    "idx": idx,
                    "entry": entry,
                    "reason": f"{key} is {value}, above the declared ceiling {max_secs}",
                }
            )
    if offenders:
        names = ", ".join(sorted({str(o["event"]) for o in offenders}))
        return (
            FAIL,
            f"{len(offenders)} of {seen} hook command(s) carry no usable {key} "
            f"(events: {names}): an unbounded hook stalls EVERY tool call when the thing "
            f"it calls hangs",
            offenders,
        )
    if seen == 0:
        return PASS, "hooks block present but declares no command hook", []
    ceiling = str(max_secs) if max_secs else "inf"
    return PASS, f"all {seen} hook command(s) carry a {key} between {min_secs} and {ceiling} s", []


def _child_shape(value):
    """A cheap, stable description of a JSON subtree's shape (for twin detection)."""
    if isinstance(value, dict):
        return "object{" + ",".join(sorted(str(k) for k in value)[:12]) + "}"
    if isinstance(value, list):
        return "array"
    return type(value).__name__


def evaluate_authority(row, primary, twin):
    """Evaluate one authority row: at most ONE file may declare the governing key.

    Returns (status, detail). Absence of the primary is `absent` ONLY when the
    twin is absent too; a primary that is absent while a twin declares the key is
    the SC-12 shape (the fact lives only in a file the consumer never sees) and
    FAILs.
    """
    key = row["key"]
    if key in ("", "-"):
        return BLIND, "the authority row declares no governing key"
    twin_cell = row["danger"]
    twin_absent = twin_cell in ("", "-")
    if (
        not twin_absent
        and twin.state == "ok"
        and has_dig(twin.data, key)
        and primary.state == "absent"
    ):
        return FAIL, (
            f"the declared authority {primary.path} is ABSENT while {twin.path} declares "
            f"`{key}` — the fact is declared only in a file a consuming project never "
            f"sees, so what an agent can actually reach is decided outside the repository"
        )
    if primary.state == "absent":
        return ABSENT, "primary absent (and the twin declares no copy: nothing is declared here)"
    if primary.state != "ok":
        return BLIND, (
            f"primary {primary.path} is {primary.state} ({primary.detail}) — cannot certify "
            f"one authority from an unreadable file"
        )
    prim_note = "primary declares " + (key if has_dig(primary.data, key) else "no " + key)
    if twin_absent:
        if has_dig(primary.data, key):
            return PASS, prim_note
        return FAIL, (
            f"the declared authority {primary.path} does not declare `{key}` — the fact is "
            f"declared nowhere, or declared only in a file this table does not govern"
        )
    if twin.state == "absent":
        return PASS, f"{prim_note} (twin absent: one authority)"
    if os.path.islink(twin.path):
        try:
            same = os.path.realpath(twin.path) == os.path.realpath(primary.path)
        except OSError:
            same = False
        if same:
            return PASS, f"{prim_note} (twin is a thin include — a symlink to the primary)"
        return FAIL, f"twin {twin.path} is a symlink but does not resolve to the primary {primary.path}"
    if twin.state != "ok":
        return BLIND, (
            f"twin {twin.path} is {twin.state} ({twin.detail}) — two files are present and one "
            f"cannot be read"
        )
    twin_has = has_dig(twin.data, key)
    prim_has = primary.state == "ok" and has_dig(primary.data, key)
    problems = []
    if twin_has and prim_has:
        problems.append(
            f"BOTH {primary.path} and {twin.path} declare `{key}` (shapes: "
            f"{_child_shape(dig(primary.data, key))} vs {_child_shape(dig(twin.data, key))})"
        )
    elif twin_has:
        problems.append(f"{twin.path} declares `{key}` and the primary {primary.path} does not")
    if problems:
        return FAIL, "; ".join(problems) + (
            " — at most one file may declare this key; whichever loses silently drops a "
            "capability. Remove the twin, or make it a symlink to the primary."
        )
    return PASS, f"{prim_note} (twin declares no `{key}`: one authority)"


def evaluate_plugin_dir(first, second):
    """Two directories implementing the same plugin: at most one may exist."""
    a_exists = os.path.isdir(first)
    b_exists = os.path.isdir(second)
    if a_exists and b_exists:
        return FAIL, (
            f"two implementations exist ({first} and {second}): the loader prefers one and the "
            f"other is dead weight a reviewer reads as active — remove one"
        )
    which = first if a_exists else (second if b_exists else "")
    if which:
        return PASS, f"one implementation only: {which}"
    return PASS, "neither directory exists (no duplicate plugin)"


# ── permission grants vs declared MCP servers (SC-12) ─────────────────────
_SERVER_MAP_PATHS = ("mcpServers", "mcp", "mcp.servers")


def declared_servers(authority_findings_and_loads):
    """The set of MCP server names ANY authority file declares.

    Deliberately a UNION across the authority rows: the defect is a grant naming a
    server that is declared NOWHERE, not a grant naming a server declared in a
    different scope. Which scope wins is the authority/twin question, judged
    separately — collapsing the two would make every cross-scope grant a false
    positive (§11.4.201(1)).
    """
    names = set()
    for loaded in authority_findings_and_loads:
        if loaded is None or loaded.state != "ok":
            continue
        for dotted in _SERVER_MAP_PATHS:
            block = dig(loaded.data, dotted)
            if isinstance(block, dict):
                names.update(str(k) for k in block)
    return names


def grant_server(entry):
    """The server name a Claude-style permission entry refers to, or None.

    `mcp__codegraph__*` / `mcp__codegraph__query` name server `codegraph`; any
    entry not in that shape is not an MCP grant and is not judged here.
    """
    if not isinstance(entry, str):
        return None
    parts = entry.split("__")
    if len(parts) >= 3 and parts[0] == "mcp" and parts[1]:
        return parts[1]
    return None


def evaluate_hook_emitter(loaded_path, token):
    """A repository file that writes hook entries must carry the budget token.

    Presence test on the EMITTER, with a control needle: the same read must see the
    file's shebang (a construct guaranteed present in a shell emitter). If it cannot,
    the file is BLIND — a zero from an instrument that could not read is not evidence
    (§11.4.201(7)(b)).
    """
    try:
        with open(loaded_path, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
    except OSError as exc:
        return BLIND, f"cannot read the emitter ({exc}) — its hook budgets are undecided"
    if "#!" not in text:
        return BLIND, (
            "control needle: no shebang found in the emitter, so the instrument cannot "
            "certify that it read the file; any absence it reports says nothing"
        )
    hits = text.count(token)
    if hits == 0:
        return FAIL, (
            f"the emitter writes hook entries but never mentions `{token}` — every hook it "
            f"writes is unbounded, so a hang in what it calls stalls every tool call"
        )
    return PASS, f"the emitter carries `{token}` ({hits} occurrence(s)); needle saw the file"


def evaluate_grant(loaded, key, servers):
    """Every MCP permission grant must name a server some authority declares."""
    grants = dig(loaded.data, key)
    if grants is None:
        return PASS, "no MCP grants at all (nothing can be granted behind the stack's back)", []
    if not isinstance(grants, list):
        return FAIL, f"{key} is a {type(grants).__name__}, not a list — cannot certify it", []
    dangling = [g for g in grants if (grant_server(g) or "") and grant_server(g) not in servers]
    if dangling:
        named = ", ".join(sorted({s for g in dangling if (s := grant_server(g))}))
        declared = ", ".join(sorted(servers)) or "none"
        return (
            FAIL,
            f"{len(dangling)} MCP grant(s) name a server no authority declares ({named}; declared: "
            f"{declared}) — a permission for something the stack does not define",
            dangling,
        )
    mcp_grants = [g for g in grants if grant_server(g)]
    return PASS, (
        f"all {len(mcp_grants)} MCP grant(s) resolve to a declared server "
        f"({', '.join(sorted(servers)) or 'none declared, none granted'})"
    ), []


def grant_needle_fires(key):
    """CONTROL NEEDLE for the grant rule: an undeclared grant MUST be detected."""
    probe = {"permissions": {"allow": ["mcp__needle_undeclared__*"]}}
    fake = LoadedFile("<needle>", "ok", probe)
    status, detail, offs = evaluate_grant(fake, key, set())
    if status == FAIL and offs:
        return True, f"rule fires on an undeclared grant ({detail})"
    return False, f"the rule did NOT fire on an undeclared grant (got {status}: {detail})"


# ── the analyzer ────────────────────────────────────────────────────────────
def rule_id(row):
    """A stable rule identifier, assertable by name from a gate or a test."""
    key = re.sub(r"[^A-Za-z0-9]+", "", row["key"]).upper()
    plat = re.sub(r"[^A-Za-z0-9]+", "", row["platform"]).upper()
    if row.kind == KIND_FAIL_OPEN:
        return f"FAILOPEN-{plat}-{key}"
    if row.kind == KIND_HOOK_REQUIRED:
        return f"HOOK-{plat}-{key}"
    if row.kind == KIND_AUTHORITY:
        return f"AUTH-{plat}-{key}"
    if row.kind == KIND_GRANT:
        return f"GRANT-{plat}-{key}"
    if row.kind == KIND_HOOK_EMITTER:
        return f"EMITTER-{plat}-{key.upper()}"
    return f"PLUGINDIR-{plat}"


def _paths_for(row, home, root, projects):
    cell = row["file"]
    if cell.startswith(REPO_PREFIX):
        return [os.path.join(p, cell[len(REPO_PREFIX):]) for p in projects]
    return [resolve(cell, home, root)]


def analyze(policy_rows, home, root, projects=None, constitution_root=None):
    """Run every rule. Returns (findings, offenders_by_rule).

    `offenders_by_rule` carries the hook entries the applier must repair, keyed by
    rule id, so the applier never re-implements the detection (one producer).
    """
    findings = []
    offenders = {}
    projects = projects if projects is not None else [root]
    # A hook EMITTER is repository code, not project configuration: it ships with
    # the constitution that owns this policy, so it resolves against the
    # constitution root and NOT against the project being checked (a consumer that
    # vendors the constitution would otherwise report every emitter as BLIND).
    constitution_root = constitution_root or root
    loaded = {}

    def get(path):
        if path not in loaded:
            loaded[path] = load_config(path)
        return loaded[path]

    for row in policy_rows:
        rid = rule_id(row)
        if row.kind == KIND_FAIL_OPEN:
            needle_ok, needle_detail = rule_fires_on_needle(row, home)
            for path in _paths_for(row, home, root, projects):
                lf = get(path)
                if not needle_ok:
                    findings.append(
                        Finding(
                            BLIND,
                            rid,
                            row.platform,
                            path,
                            row["key"],
                            f"the rule could not be certified by its own control needle: {needle_detail}",
                            "fix the rule in scripts/agent_stack/policy.tsv — an unvalidated "
                            "rule cannot report a pass",
                            row.kind,
                        )
                    )
                    continue
                if lf.state == "absent":
                    findings.append(
                        Finding(
                            ABSENT,
                            rid,
                            row.platform,
                            path,
                            row["key"],
                            "file absent — this platform is not configured here (honest absence, "
                            "not a pass)",
                            "nothing to do unless this platform IS in use; the applier can create "
                            "the safe default",
                            row.kind,
                        )
                    )
                    continue
                if lf.state != "ok":
                    findings.append(
                        Finding(
                            BLIND,
                            rid,
                            row.platform,
                            path,
                            row["key"],
                            f"file is {lf.state} ({lf.detail}) — undecided is never reported as safe",
                            "fix or move the file, then re-run (the applier refuses to touch an "
                            "unparseable file)",
                            row.kind,
                        )
                    )
                    continue
                status, detail = evaluate_fail_open(row, lf, home)
                findings.append(
                    Finding(
                        status,
                        rid,
                        row.platform,
                        path,
                        row["key"],
                        detail,
                        f"scripts/agent_stack/apply_agent_stack_policy.py --apply "
                        f"(sets {row['key']} = {row['safe']} in {path})",
                        row.kind,
                    )
                )
            continue

        if row.kind == KIND_HOOK_REQUIRED:
            for path in _paths_for(row, home, root, projects):
                lf = get(path)
                if lf.state == "absent":
                    findings.append(
                        Finding(
                            ABSENT,
                            rid,
                            row.platform,
                            path,
                            row["key"],
                            "file absent — no hooks are wired here",
                            "nothing to do",
                            row.kind,
                        )
                    )
                    continue
                if lf.state != "ok":
                    findings.append(
                        Finding(
                            BLIND,
                            rid,
                            row.platform,
                            path,
                            row["key"],
                            f"file is {lf.state} ({lf.detail}) — the hook budgets cannot be judged",
                            "fix or move the file, then re-run",
                            row.kind,
                        )
                    )
                    continue
                status, detail, offs = evaluate_hook_row(row, lf)
                offenders.setdefault(rid, []).extend(dict(o, path=path) for o in offs)
                findings.append(
                    Finding(
                        status,
                        rid,
                        row.platform,
                        path,
                        row["key"],
                        detail,
                        f"scripts/agent_stack/apply_agent_stack_policy.py --apply "
                        f"(adds {row['key']} to every hook in {path})",
                        row.kind,
                    )
                )
            continue

        if row.kind == KIND_AUTHORITY:
            twin_cell = row["danger"]
            for path in _paths_for(row, home, root, projects):
                twin = (
                    get(resolve(twin_cell, home, root))
                    if twin_cell not in ("", "-")
                    else LoadedFile("", "absent")
                )
                primary = get(path)
                # A REPOSITORY-scope authority is a tracked artefact: its ABSENCE is
                # a defect in the repository, not an honest "platform not
                # configured" state (§11.4.215: a binding declaration that is not
                # in the repo is a rumour with an imperative mood).
                if primary.state == "absent" and row["file"].startswith(REPO_PREFIX):
                    findings.append(
                        Finding(
                            FAIL,
                            rid,
                            row.platform,
                            path,
                            row["key"],
                            "the repository declares no project-scope MCP authority — what an "
                            "agent can reach in this project is then decided entirely outside "
                            "the repository",
                            f"land {path} as the project-scope authority (an explicit empty "
                            f"`{row['key']}` map is a valid declaration of 'none')",
                            row.kind,
                        )
                    )
                    continue
                status, detail = evaluate_authority(row, primary, twin)
                findings.append(
                    Finding(
                        status,
                        rid,
                        row.platform,
                        path,
                        row["key"],
                        detail,
                        f"keep exactly ONE declaration of `{row['key']}`: land the project-scope "
                        f"authority, or make the twin a symlink to it",
                        row.kind,
                    )
                )
            continue

        if row.kind == KIND_GRANT:
            needle_ok, needle_detail = grant_needle_fires(row["key"])
            servers = set()
            for arow in policy_rows:
                if arow.kind != KIND_AUTHORITY:
                    continue
                for apath in _paths_for(arow, home, root, projects):
                    servers |= declared_servers([get(apath)])
                    twin_cell = arow["danger"]
                    if twin_cell not in ("", "-"):
                        servers |= declared_servers([get(resolve(twin_cell, home, root))])
            for path in _paths_for(row, home, root, projects):
                lf = get(path)
                if not needle_ok:
                    findings.append(
                        Finding(
                            BLIND,
                            rid,
                            row.platform,
                            path,
                            row["key"],
                            f"the grant rule could not be certified by its own control needle: {needle_detail}",
                            "fix the rule — an unvalidated rule cannot report a pass",
                            row.kind,
                        )
                    )
                    continue
                if lf.state == "absent":
                    findings.append(
                        Finding(
                            ABSENT,
                            rid,
                            row.platform,
                            path,
                            row["key"],
                            "file absent — no permission grants to judge",
                            "nothing to do",
                            row.kind,
                        )
                    )
                    continue
                if lf.state != "ok":
                    findings.append(
                        Finding(
                            BLIND,
                            rid,
                            row.platform,
                            path,
                            row["key"],
                            f"file is {lf.state} ({lf.detail}) — grants cannot be judged",
                            "fix or move the file, then re-run",
                            row.kind,
                        )
                    )
                    continue
                status, detail, offs = evaluate_grant(lf, row["key"], servers)
                offenders.setdefault(rid, []).extend({"grant": g, "path": path} for g in offs)
                findings.append(
                    Finding(
                        status,
                        rid,
                        row.platform,
                        path,
                        row["key"],
                        detail,
                        f"either declare the server in an authority file, or remove the grant from "
                        f"{path} (the applier MOVES the pruned grant into a backup, so nothing is "
                        f"lost — §11.4.101)",
                        row.kind,
                    )
                )
            continue

        if row.kind == KIND_HOOK_EMITTER:
            emitter = row["file"][len(REPO_PREFIX):] if row["file"].startswith(REPO_PREFIX) else row["file"]
            for path in [os.path.join(constitution_root, emitter)]:
                status, detail = evaluate_hook_emitter(path, row["key"])
                findings.append(
                    Finding(
                        status,
                        rid,
                        row.platform,
                        path,
                        row["key"],
                        detail,
                        f"add an explicit `{row['key']}` to every hook entry {path} writes "
                        f"(§11.4.232: a hook with no budget stalls every tool call)",
                        row.kind,
                    )
                )
            continue

        if row.kind == KIND_PLUGIN_DIR:
            first = resolve(row["file"], home, root)
            second = resolve(row["danger"], home, root)
            status, detail = evaluate_plugin_dir(first, second)
            findings.append(
                Finding(
                    status,
                    rid,
                    row.platform,
                    first,
                    row["safe"],
                    detail,
                    "remove the duplicate plugin implementation (the applier MOVES it to "
                    "<path>.superseded.<UTC> rather than deleting it — reversible, §11.4.101)",
                    row.kind,
                )
            )

    return findings, offenders


def summarize(findings):
    """Counts by status, and the single verdict the callers gate on."""
    counts = {}
    for f in findings:
        counts[f.status] = counts.get(f.status, 0) + 1
    if counts.get(FAIL):
        worst = FAIL
    elif counts.get(BLIND):
        worst = BLIND
    elif counts.get(SKIP):
        worst = SKIP
    else:
        worst = PASS
    return worst, counts


def exit_code_for(status):
    """Shared exit contract: 0 PASS · 1 FAIL · 2 BLIND · 3 SKIP-only · 4 usage."""
    return {PASS: 0, FAIL: 1, BLIND: 2, SKIP: 3}.get(status, 4)


def emit(findings, out=None, as_json=False):
    out = out or sys.stdout
    if as_json:
        out.write(json.dumps([f.as_dict() for f in findings], indent=2) + "\n")
        return
    for f in findings:
        out.write(f"{f.status}\t{f.rule}\t{f.path}\t{f.key}\n")
        out.write(f"    {f.detail}\n")
        if f.status in (FAIL, BLIND) and f.fix:
            out.write(f"    fix: {f.fix}\n")
    status, counts = summarize(findings)
    rendered = " ".join(f"{k}={counts[k]}" for k in sorted(counts))
    out.write(f"SUMMARY\t{status}\t{rendered}\n")
