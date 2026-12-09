#!/usr/bin/env python3
"""opencode_live_matrix.py - deterministic LIVE OpenCode evidence matrix OC-01..OC-12 (§11.4.50/.201/.262/.273/.289).

Every test drives the REAL opencode binary / REAL endpoints / REAL engine. No mocks as evidence.
Model-bearing tests (OC-03..06, OC-09) are SKIP(needs_operator_approval): this harness NEVER calls a model.
Verdicts (closed): PASS / FAIL / BLOCKED_QUOTA / SKIP / BLIND.
Each test runs N_ITER (>=3, floor enforced) times; PASS needs identical verdict AND identical observation hash.
Each oracle is control-needled by CALLING THE SAME FUNCTION the test uses (golden-good must pass, golden-bad must
fail); flow-based tests (OC-08, OC-10) also run a live negative control per iteration. A failing needle => BLIND.
Records carry §11.4.289(D) identity: realpath + sha256 of the binary, version output, the pid + /proc exe
realpath/sha256 of the answering process, AND the producing command + every OC_* override + resolved paths
(identity.run_context). live_evidence is DERIVED FROM THE RESOLVED TARGET (class A): the child environment is BUILT from an
allowlist (PATH, LANG, LC_*, TERM, COLORTERM, NO_COLOR, TZ, USER, LOGNAME, SHELL, TMPDIR, the four XDG_*_HOME, XDG_RUNTIME_DIR);
every other ambient name (OPENCODE_*, LD_*, NODE_*, BUN_*, proxies, SSL_*, XDG_CONFIG_DIRS, XDG_DATA_DIRS, ...) is DROPPED and
recorded by name. HOME is always set (passwd home, or the fixture under OC_HOME, which also pins every XDG_*_HOME and drops
XDG_RUNTIME_DIR). live_evidence is false when ANY of these holds: an OC_* target knob is
present (an empty value too; the five knobs without a default fallback refuse an empty value), the child HOME is not the passwd
home, an XDG_*_HOME or XDG_RUNTIME_DIR is not the account default (an EMPTY value counts as not default: fail-closed, how the
binary reads an empty value is UNCONFIRMED), an OPENCODE_* reached the child env, a driver-side input is present (LD_*, OPENSSL_*,
SSL_CERT_FILE/DIR, SSLKEYLOGFILE, HOSTALIASES, RES_OPTIONS, LOCALDOMAIN, GCONV_PATH, PYTHON* unless -I), or OC-02C's host is a
static /etc/hosts entry (that record only). PATH passes and is recorded as a sha256 + entry count. A project config
(opencode.json / opencode.jsonc / .opencode) in the private child working directory or any ancestor REFUSES the run (exit 4);
the same check runs again after every iteration, and a config that appeared makes that record BLIND (project_config_appeared).
Evidence: <OC_EVID_DIR | docs/qa/opencode_live/<UTC>>/<id>.json, <id>.iterN.raw, SHA256SUMS, summary.json ({verdicts, run})

Env, TARGET-redirecting (recorded, live_evidence=false): OC_BIN OC_EXPECT_VERSION OC_HOME OC_API_PATH OC_ROOT OC_SKILLS_SRC
     OC_SKILLS_WIRED OC_EXT_FIXTURE OC_CTL_PATH OC_T10_FORCE_NEG_ENABLE OC_FORCE_NEEDLE_FAIL OC_PROC_ROOT OC_ENDPOINT_SERVER
     (and any unknown OC_*)
Env, SCOPE/BOUND (recorded): OC_ONLY OC_EVID_DIR OC_N_ITER(>=3) OC_TIMEOUT(>0) OC_DAEMON_GAP(>=0) OC_MCP_BOUND(>0) OC_DAEMON_OBSERVE

OC-02 starts a PRIVATE `opencode serve` (random port, random password in the child env only, never logged) and polls
`mcp list --server` until the MCP registry is non-empty, has no pending entry and two consecutive reads agree, or the bound
expires (BLIND). The registry fills ASYNCHRONOUSLY ~2-10 s after launch (measured by the round-3 reviewer); `--standalone`
lists once before it fills, so it is not used.
Process lifetime (class C): every child gets a fresh per-iteration token in its environment (OCMATRIX_RUN_TOKEN) and its own
process group; after each iteration the driver kills its own groups, then sweeps every same-uid process whose environ carries
the token (a double-forked/detached child included), re-checking start time before each signal, never pid <= 1 or itself.
The startup child (bin_ident) is swept the same way; a failed startup sweep makes every executed test BLIND. The record carries cleanup.found / reaped / remaining; remaining > 0 makes the verdict BLIND (cleanup_failed). Before the
sweep, a canary the driver starts carrying the same token must be seen by the scan (positive control, independent of whether
the test's own children are still alive); not seen makes the verdict BLIND (cleanup_instrument_blind). The canary is reaped
before the sweep, so cleanup.found counts only the test's processes. Not found (honest boundary): a child that clears or
filters its environment, re-execs under env -i / sudo / systemd-run, or a D-Bus / systemd activated service.
OC-02C (class B) reads the response as JSON or as an SSE event stream EVENT BY EVENT until the initialize response (id 1)
or the deadline; it parses JSON, never substring-matches, and ends a session it opened (DELETE with Mcp-Session-Id).
OC-02F observes the operator's background DAEMON and is OPT-IN (OC_DAEMON_OBSERVE=1) because a plain `mcp list` can START
the daemon's MCP fleet; it records descendant counts before/after and is BLIND on a cold start.
Exit: 4 refused (unknown id / N_ITER<3 / non-numeric or out-of-range knob / empty no-default knob / project config); 1 any FAIL; 2 any BLIND; 3 nothing executed (all SKIP); else 0.
Read-only on the host opencode config.
"""
from __future__ import annotations
import datetime, hashlib, http.client, json, math, os, pathlib, pwd, re, secrets, select, shutil, signal, socket, subprocess, sys, tempfile, time, urllib.error, urllib.parse, urllib.request

ROOT = pathlib.Path(os.environ.get("OC_ROOT") or pathlib.Path(__file__).resolve().parents[2])

TARGET_KNOBS = ("OC_BIN", "OC_EXPECT_VERSION", "OC_HOME", "OC_API_PATH", "OC_ROOT", "OC_SKILLS_SRC", "OC_SKILLS_WIRED", "OC_EXT_FIXTURE",
                "OC_CTL_PATH", "OC_T10_FORCE_NEG_ENABLE", "OC_FORCE_NEEDLE_FAIL", "OC_PROC_ROOT", "OC_ENDPOINT_SERVER")
SCOPE_KNOBS = ("OC_ONLY", "OC_EVID_DIR", "OC_N_ITER", "OC_TIMEOUT", "OC_DAEMON_GAP", "OC_MCP_BOUND", "OC_DAEMON_OBSERVE")


def _int(name, default):
    try:
        return int(os.environ.get(name, default))
    except ValueError:
        return None


def _flt(name, default, lo_exclusive=False):
    """finite float >= 0 (> 0 when lo_exclusive); None = refused."""
    try:
        v = float(os.environ.get(name, default) or default)
    except ValueError:
        return None
    if not math.isfinite(v) or v < 0 or (lo_exclusive and v == 0):
        return None
    return v


N_ITER = _int("OC_N_ITER", "3")
TIMEOUT = _int("OC_TIMEOUT", "40")
DAEMON_GAP = _flt("OC_DAEMON_GAP", "5")
MCP_BOUND = _flt("OC_MCP_BOUND", "90", lo_exclusive=True)
DAEMON_OBSERVE = os.environ.get("OC_DAEMON_OBSERVE", "") not in ("", "0")
REAL_HOME = pwd.getpwuid(os.getuid()).pw_dir         # the ACCOUNT default (passwd), never the ambient $HOME
OC_BIN = os.environ.get("OC_BIN", str(pathlib.Path(REAL_HOME) / ".opencode/bin/opencode"))
EXPECT_VER = os.environ.get("OC_EXPECT_VERSION", "2.3.2")
HOME = pathlib.Path(os.environ.get("OC_HOME") or REAL_HOME)
XDG_DEFAULTS = {"XDG_CONFIG_HOME": ".config", "XDG_DATA_HOME": ".local/share", "XDG_CACHE_HOME": ".cache", "XDG_STATE_HOME": ".local/state"}
# Class A, decided input table (F2). The child environment is BUILT from this allowlist; every other ambient name is DROPPED
# (recorded by name only). Allowlisted names either cannot move the target (ENV_PASS, LC_*) or are target inputs checked against
# the account default (the four XDG_*_HOME and XDG_RUNTIME_DIR: redirect when not default; every other XDG_* name, e.g.
# XDG_CONFIG_DIRS / XDG_DATA_DIRS, is dropped). HOME is always set by the driver. Nothing named OPENCODE_* passes.
ENV_PASS = frozenset({"PATH", "LANG", "LANGUAGE", "TERM", "COLORTERM", "NO_COLOR", "TZ", "USER", "LOGNAME", "SHELL", "TMPDIR"})
ENV_PASS_PREFIXES = ("LC_",)
ENV_XDG = tuple(XDG_DEFAULTS) + ("XDG_RUNTIME_DIR",)
# Driver-side inputs (they act on THIS process: its loader, TLS trust, resolver, interpreter). Present => named redirect
# DRIVER_ENV:<name> => live_evidence=false. A live run is started without them (env -u ...).
DRIVER_ENV_NAMES = frozenset({"SSL_CERT_FILE", "SSL_CERT_DIR", "SSLKEYLOGFILE", "HOSTALIASES", "RES_OPTIONS", "LOCALDOMAIN", "GCONV_PATH"})
DRIVER_ENV_PREFIXES = ("LD_", "OPENSSL_")
_OC_HOME_SET = "OC_HOME" in os.environ


def child_env_base(environ=None) -> dict:
    """The allowlisted part of the child environment (no token, no extras). With OC_HOME every XDG_*_HOME is pinned to the
    fixture HOME's defaults (F11) and the ambient XDG_RUNTIME_DIR is DROPPED (G6: the operator's /run/user/<uid> is never
    shared with a fixture run; it is then listed in dropped_names), so no ambient XDG value reaches a fixture run."""
    src = os.environ if environ is None else environ
    env = {k: v for k, v in src.items() if k in ENV_PASS or k.startswith(ENV_PASS_PREFIXES) or k in ENV_XDG}
    env["HOME"] = str(HOME)
    if _OC_HOME_SET:
        for k, d in XDG_DEFAULTS.items():
            env[k] = str(HOME / d)
        env.pop("XDG_RUNTIME_DIR", None)
    return env


def _xdg_dir(name) -> pathlib.Path:
    v = child_env_base().get(name)
    return pathlib.Path(v) if v else HOME / XDG_DEFAULTS[name]


CFG = _xdg_dir("XDG_CONFIG_HOME") / "opencode/opencode.json"       # the config file the CHILD resolves (F11)
CACHE = _xdg_dir("XDG_CACHE_HOME") / "opencode/npm"
API_PATH = os.environ.get("OC_API_PATH", "/api/health")
SKILLS_SRC = pathlib.Path(os.environ.get("OC_SKILLS_SRC") or ROOT / "skills")
SKILLS_WIRED = pathlib.Path(os.environ.get("OC_SKILLS_WIRED") or ROOT / ".opencode/skills")
EXT_FIXTURE = pathlib.Path(os.environ.get("OC_EXT_FIXTURE") or ROOT / "tests/extensions/fixtures/hello-fixture")
PROC = pathlib.Path(os.environ.get("OC_PROC_ROOT") or "/proc")
REAL_PROC = pathlib.Path("/proc")
CWD = None                # set by main() to a private, freshly created directory (make_private_cwd); never a shared dir
ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")
# F4: ONE credential-shape table. clean() redacts every match; has_credential() (the MCP command-line detector) is True when
# ANY shape matches. Both read this table, so nothing the detector flags can pass clean() unredacted (and vice versa).
# Each entry: (name, regex). Group 1, when present, is the kept prefix; the rest of the match is replaced.
# G1 (round 3): every rule of the previous redactor (5e4c41c2 / 3b639a65: `password\s+\S+`, `bearer\s+\S+`,
# `(api-key|token|secret|authorization)[=:]\S+`, URL userinfo, sk-/ghp_/xox and 40-char tokens) is a SUBSET of a row here; the units
# check it with that redactor embedded verbatim (characterization corpus, §11.4.243).
# Round 4 (structural): that corpus is generated PER OLD RULE with a pinned count per rule (URL userinfo and the token rules
# included), and every row of this table has cases generated per value form (bare, quoted with a space, repeated whitespace)
# and near-miss negatives; the units pin this table's row names and KEY_WORDS, so a new row or word needs new cases.
# H6 (round 4): the credential KEY WORDS are one literal table; every key regex below is BUILT from it and the units generate their
# cases from it (one positive per word and value form, one near-miss negative per word), so a word added here is covered by
# construction. SPACE_KEY_EXCLUDED: words that are NOT redacted in the `word value` form (each with its reason).
KEY_WORDS = ("password", "passwd", "passphrase", "pass", "pwd", "secret", "token", "apikey", "api_key", "api-key", "accesskey",
             "access_key", "access-key", "privatekey", "private_key", "private-key", "credential", "credentials", "auth", "authorization")
BOUNDARYLESS_KEY_WORDS = ("password", "passwd")      # matched anywhere in a word (`mypassword X`), the old `password\s+\S+` rule
SPACE_KEY_EXCLUDED = {"auth": "too common as a prose word before a non-secret (`auth failed`, `auth required`); `--auth V`, `auth=V`, "
                              "`<auth>V</auth>` and `x-auth-token V` are still redacted"}
SPACE_KEY_WORDS = tuple(w for w in KEY_WORDS if w not in SPACE_KEY_EXCLUDED)


def _alt(words) -> str:
    return "(?:" + "|".join(re.escape(w) for w in sorted(set(words), key=len, reverse=True)) + ")"


_KEYS = _alt(KEY_WORDS)
# the value after a kept prefix: up to the closing quote when the prefix ended with a quote, else every non-space character
# (the old `\S+`, so a value holding `,` `}` `'` is removed whole)
_VAL = r"(?:(?<=\")[^\"\r\n]+|(?<=')[^'\r\n]+|[^\s\"']\S*)"
# key word, whitespace (and an optional `is` / `was`), value (no `=`/`:`, no leading dash): `password X` anywhere in a word (the old
# rule had no boundary); the other words only at a word start, after optional `xx_` / `xx-` / `xx.` segments (DB_PASS, client_secret,
# x-auth-token) or a camelCase head (clientSecret, myApiKey: a lowercase run followed by an uppercase letter, case-sensitive)
_SPACE_KEYS = ("(?:" + _alt(BOUNDARYLESS_KEY_WORDS) + r"|(?<![A-Za-z0-9])(?:[A-Za-z0-9]+[_.-]|(?-i:[a-z0-9]+(?=[A-Z])))*"
               + _alt(SPACE_KEY_WORDS) + ")")
CRED_SHAPES = (
    ("pem_private_key", r"-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?(?:-----END [A-Z ]*PRIVATE KEY-----|$)"),
    ("url_userinfo", r"(://[^/\s:@]*:)[^@\s]+(?=@)"),
    ("auth_scheme", r"((?:authorization|proxy-authorization)\s*[=:]\s*[\"']?\s*(?:basic|bearer|digest|token|negotiate)?\s*)[^\s\"',}]+"),
    ("cookie_header", r"(\b(?:set-)?cookie\s*:\s*)[^\r\n]+"),           # the whole header value (every cookie of the line)
    ("scheme_value", r"(\b(?:basic|digest|negotiate)\s+)[A-Za-z0-9._~+/=-]{4,}"),
    ("bearer_value", r"(bearer\s+[\"']?)" + _VAL),
    ("key_space_value", r"(" + _SPACE_KEYS + r"(?:\s+(?:is|was))?\s+[\"']?)(?![=:])" + _VAL),     # `secret = x` is key_assign's
    ("identified_by", r"(\bidentified\s+by\s+[\"']?)" + _VAL),
    ("xml_key_element", r"(<[A-Za-z0-9_.:-]*" + _KEYS + r">)[^<\r\n]+"),
    ("key_assign", r"([A-Za-z0-9_.-]*" + _KEYS + r"[\"']?\s*[=:]\s*[\"']?)" + _VAL),
    ("key_flag_value", r"((?<![A-Za-z0-9])--?[A-Za-z0-9_-]*" + _KEYS + r"\s+[\"']?)(?:(?<=[\"'])[^\"'\r\n]+|(?!-)[^\s\"',}]+)"),
    ("userinfo_bare", r"((?<![\w/:.@%+-])[A-Za-z0-9._%+-]+:)[^@\s/]+(?=@)"),     # scheme-less `user:V@host` (no `/` in V: paths)
    ("short_p_attached", r"((?<!\S)-p)(?=[^\s-])\S+"),
    ("known_token", r"\b(?:sk-|ghp_|gho_|ghs_|ghu_|github_pat_|glpat-|xox[a-z]-|AIza)[A-Za-z0-9_-]{16,}"),
    ("aws_key_id", r"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b"),
    ("jwt", r"\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}"),
    ("long_token", r"\b[A-Za-z0-9_-]{40,}\b"),
)
CRED_RES = tuple((n, re.compile(p, re.I)) for n, p in CRED_SHAPES)
PASS, FAIL, BLOCKED, SKIP, BLIND = "PASS", "FAIL", "BLOCKED_QUOTA", "SKIP", "BLIND"
EXTRA: dict = {}
RAW: list = []          # per-iteration full raw text (outside the hash)
CTL_PATH = os.environ.get("OC_CTL_PATH", "/zz-no-such-route-ctl")
ENDPOINT_SERVER = os.environ.get("OC_ENDPOINT_SERVER", "cloudflare-docs")
# F3: these knobs have NO empty-means-default fallback; an empty value is REFUSED (exit 4), never silently used
REFUSE_EMPTY = ("OC_BIN", "OC_EXPECT_VERSION", "OC_API_PATH", "OC_CTL_PATH", "OC_ENDPOINT_SERVER")
# knobs where an empty value is the documented OFF/none state (flag compared with ("", "0") or with a test id)
EMPTY_IS_OFF = ("OC_DAEMON_OBSERVE", "OC_T10_FORCE_NEG_ENABLE", "OC_FORCE_NEEDLE_FAIL", "OC_ONLY", "OC_EVID_DIR")
TOKEN_VAR = "OCMATRIX_RUN_TOKEN"
_TOKEN = [secrets.token_hex(12)]
PROJECT_CONFIG_NAMES = ("opencode.json", "opencode.jsonc", ".opencode")
FORCE_NEG = os.environ.get("OC_T10_FORCE_NEG_ENABLE", "") not in ("", "0")
FORCE_NEEDLE_FAIL = os.environ.get("OC_FORCE_NEEDLE_FAIL", "")


def _redact_one(rx, s):
    return rx.sub(lambda m: (m.group(1) if rx.groups >= 1 and m.group(1) is not None else "") + "[REDACTED]", s)


def clean(s: str) -> str:
    s = ANSI.sub("", s)
    for _, rx in CRED_RES:
        s = _redact_one(rx, s)
    return s


def has_credential(s: str) -> bool:
    """True when ANY shape of CRED_SHAPES matches (the same table clean() redacts)."""
    return any(rx.search(s) for _, rx in CRED_RES)


def sha_file(p) -> str:
    try:
        return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
    except OSError:
        return ""


def new_run_token() -> str:
    """Fresh per-iteration token: every child started after this call carries it (class C)."""
    _TOKEN[0] = secrets.token_hex(12)
    return _TOKEN[0]


def current_token() -> str:
    return _TOKEN[0]


def child_env(extra: dict | None = None) -> dict:
    """The environment EVERY child gets: the allowlisted ambient names (child_env_base: HOME always set, XDG pinned under
    OC_HOME) + the run token + driver extras. Every other ambient name is dropped (class A, F2)."""
    env = child_env_base()
    env[TOKEN_VAR] = _TOKEN[0]
    env.update(extra or {})
    return env


def child_cwd() -> str:
    """The private child working directory; refuses (raises) when main() has not created it, so no child ever inherits the
    driver's own working directory (F6 R6/R17)."""
    if not CWD:
        raise RuntimeError("private child cwd not set (make_private_cwd)")
    return CWD


def make_private_cwd() -> str:
    """A fresh, empty, private (0700) working directory for every child: never the shared TMPDIR itself."""
    return tempfile.mkdtemp(prefix="ocm-cwd.", dir=tempfile.gettempdir())


def run(cmd, timeout=TIMEOUT, env=None):
    """Bounded child in its OWN process group; on timeout the WHOLE group is killed (not only the direct child)."""
    try:
        p = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, cwd=child_cwd(),
                             env=env if env is not None else child_env(), start_new_session=True)
    except FileNotFoundError as e:
        return None, "", f"NOEXEC {e}"
    except (OSError, subprocess.SubprocessError) as e:
        return None, "", f"ERR {type(e).__name__}"
    try:
        out, err = p.communicate(timeout=timeout)
        return p.returncode, out, err
    except subprocess.TimeoutExpired:
        kill_own(p)
        try:
            p.communicate(timeout=5)
        except (subprocess.TimeoutExpired, OSError, ValueError):
            pass
        return None, "", "ERR TimeoutExpired"


def kill_own(p: subprocess.Popen):
    """TERM then KILL our own process group; the group is killed even when the leader has already exited."""
    pg = p.pid
    if not (isinstance(pg, int) and pg > 1):     # §11.4.263: never signal pgid <= 1
        return
    for sig in (signal.SIGTERM, signal.SIGKILL):
        try:
            os.killpg(pg, sig)
        except (ProcessLookupError, PermissionError):
            break
        try:
            p.wait(timeout=5)
        except subprocess.TimeoutExpired:
            pass
        time.sleep(0.2)


def _environ_has(pid_dir: pathlib.Path, needle: bytes) -> bool:
    try:
        return needle in (pid_dir / "environ").read_bytes().split(b"\0")
    except OSError:
        return False


def starttime_of(pid: int, root=None):
    try:
        s = ((root or REAL_PROC) / str(pid) / "stat").read_text()
        return s[s.rindex(")") + 2:].split()[19]
    except (OSError, ValueError, IndexError):
        return None


def token_procs(token: str, root=None, uid=None) -> dict:
    """pid -> starttime of every SAME-UID process (not us) whose environ carries TOKEN_VAR=token as an EXACT element.
    uid defaults to ours (a parameter only so the owner filter can be tested without a second account)."""
    root = root or REAL_PROC
    needle, me, out = f"{TOKEN_VAR}={token}".encode(), os.getpid(), {}
    uid = os.getuid() if uid is None else uid
    for d in root.glob("[0-9]*"):
        try:
            if int(d.name) == me or d.stat().st_uid != uid:
                continue
        except (OSError, ValueError):
            continue
        if _environ_has(d, needle):
            st = starttime_of(int(d.name), root)
            if st is not None:
                out[int(d.name)] = st
    return out


def sweep(token: str, scan=None, starttime=None, kill=None, settle=0.5, rounds=3) -> dict:
    """Signal every process carrying the token (TERM, then KILL), re-checking start time right before each signal;
    never pid <= 1 nor ourselves (§11.4.263). Returns {found, reaped, remaining, skipped_reused, skipped_guard}."""
    scan = scan or token_procs
    starttime = starttime or starttime_of
    kill = kill or os.kill
    first = scan(token)
    res = {"found": len(first), "reaped": 0, "remaining": 0, "skipped_reused": 0, "skipped_guard": 0}
    signalled, guard, reused = set(), set(), set()
    for r in range(rounds):
        cand = first if r == 0 else scan(token)
        if not cand:
            break
        sig = signal.SIGTERM if r == 0 else signal.SIGKILL
        for pid, st in cand.items():
            if not isinstance(pid, int) or pid <= 1 or pid == os.getpid():
                guard.add(pid)
                continue
            if starttime(pid) != st:                 # the pid now belongs to another process: never signal it
                reused.add(pid)
                continue
            try:
                kill(pid, sig); signalled.add(pid)
            except (ProcessLookupError, PermissionError):
                pass
        if settle:
            time.sleep(settle)
    left = {p: s for p, s in scan(token).items() if isinstance(p, int) and p > 1 and p != os.getpid() and starttime(p) == s}
    res["remaining"], res["skipped_guard"], res["skipped_reused"] = len(left), len(guard), len(reused)
    res["reaped"] = len(signalled - set(left))
    return res


def cleanup_control_seen(wait_s: float = 3.0) -> bool:
    """Positive control of the token scan (class C): start a canary that carries the CURRENT token, require the scan to see it
    within wait_s, then kill and reap the canary (own group) so the following sweep counts only the test's processes."""
    tok = current_token()
    try:
        c = subprocess.Popen([sys.executable, "-I", "-c", "import time; time.sleep(60)"], stdin=subprocess.DEVNULL,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, cwd=child_cwd(), env=child_env(), start_new_session=True)
    except OSError:
        return False                                 # the control could not run: never read as "seen"
    seen, t0 = False, time.time()
    try:
        while time.time() - t0 < wait_s:
            if c.pid in token_procs(tok):
                seen = True
                break
            time.sleep(0.05)
    finally:
        kill_own(c)
    return seen


def startup_cleanup() -> dict:
    """F7: the startup child (bin_ident) is swept with the SAME positive control as every iteration; ok is False when the
    canary was not seen or a token-carrying process survived. execute() makes every executed test BLIND when not ok."""
    control = cleanup_control_seen()
    res = sweep(current_token())
    res["control_seen"] = control
    res["ok"] = bool(control) and res["remaining"] == 0
    return res


def proc_table(root=None) -> dict:
    """pid -> (ppid, starttime) from <root>/<pid>/stat (comm may contain spaces/parens: split after the LAST ')')."""
    t = {}
    for d in (root or PROC).glob("[0-9]*"):
        try:
            s = (d / "stat").read_text()
            rest = s[s.rindex(")") + 2:].split()
            t[int(d.name)] = (int(rest[1]), rest[19])
        except (OSError, ValueError, IndexError):
            continue
    return t


def descendants(pid: int, root=None) -> dict:
    """pid -> starttime of every transitive child of pid (ancestry from the process table)."""
    t = proc_table(root)
    kids = {}
    for c, (pp, _) in t.items():
        kids.setdefault(pp, []).append(c)
    out, todo = {}, [pid]
    while todo:
        for c in kids.get(todo.pop(), []):
            if c not in out:
                out[c] = t[c][1]
                todo.append(c)
    return out


def proc_ident(pid: int) -> dict:
    try:
        exe = os.path.realpath(f"/proc/{pid}/exe")
        return {"pid": pid, "exe_realpath": exe, "exe_sha256": sha_file(exe)}
    except OSError:
        return {"pid": pid}


def bin_ident() -> dict:
    real = shutil.which(OC_BIN) or OC_BIN
    real = os.path.realpath(real) if os.path.exists(real) else ""
    rc, out, err = run([OC_BIN, "--version"], 15)
    return {"bin_realpath": real, "bin_sha256": sha_file(real) if real else "", "version_out": clean((out or err).strip())[:80]}


def target_redirects_env(environ: dict, real_home: str) -> list:
    """Class A: names (never values) of inputs in the CHILD environment that make the binary resolve a target other than the
    account default: HOME != the passwd home, a non-default XDG_*_HOME / XDG_RUNTIME_DIR, and ANY OPENCODE_* name (the
    allowlist never passes one, so presence means the allowlist was bypassed: fail-closed, plugin namespace included)."""
    out = []
    if os.path.realpath(environ.get("HOME") or "/nonexistent-home") != os.path.realpath(real_home):
        out.append("HOME")
    for k, d in XDG_DEFAULTS.items():
        if k in environ and os.path.realpath(environ[k]) != os.path.realpath(os.path.join(real_home, d)):
            out.append(k)
    if "XDG_RUNTIME_DIR" in environ and os.path.realpath(environ["XDG_RUNTIME_DIR"]) != f"/run/user/{os.getuid()}":
        out.append("XDG_RUNTIME_DIR")
    out += sorted(k for k in environ if k.startswith("OPENCODE_"))
    return out


def driver_env_inputs(environ: dict, ignore_env: bool | None = None) -> list:
    """Class A, driver side: names of inputs that act on THIS process (loader, TLS trust, resolver, interpreter)."""
    ignore_env = sys.flags.ignore_environment if ignore_env is None else ignore_env
    out = [k for k in environ if k in DRIVER_ENV_NAMES or k.startswith(DRIVER_ENV_PREFIXES)]
    if not ignore_env:
        out += [k for k in environ if k.startswith("PYTHON")]
    return sorted(out)


def cwd_project_configs(work_dir) -> list:
    """Project config opencode may pick up from the child working directory: the dir itself and EVERY ancestor (fail-closed:
    whether opencode stops at a git root is not relied on)."""
    found, d = [], pathlib.Path(work_dir).resolve()
    for a in [d] + list(d.parents):
        for n in PROJECT_CONFIG_NAMES:
            if (a / n).exists():
                found.append(str(a / n))
    return found


def cmdline_credential_servers(cfg: dict) -> list:
    """Names (never values) of declared local MCP servers whose COMMAND LINE carries a credential shape from CRED_SHAPES:
    visible in /proc/<pid>/cmdline while it runs. Environment-held secrets are not flagged."""
    out = []
    m = cfg.get("mcp", {}) if isinstance(cfg, dict) else {}
    m = m.get("servers", m) if isinstance(m.get("servers"), dict) else m
    for name, spec in (m.items() if isinstance(m, dict) else []):
        cmd = spec.get("command") if isinstance(spec, dict) else None
        if not isinstance(cmd, list):
            continue
        if has_credential(" ".join(str(a) for a in cmd)):        # the SAME table clean() redacts (F4)
            out.append(name)
    return sorted(out)


def run_context(work_dir=None, environ=None, cfg=None, project_configs=None, child=None) -> dict:
    """§11.4.289(D): the producing command + every override + resolved paths. live_evidence is derived from the RESOLVED TARGET
    (class A). Every I/O input is injectable (F1): environ (default os.environ), cfg (config file to scan; default CFG),
    project_configs (function; default cwd_project_configs), child (the child env; default child_env_base(environ))."""
    environ = dict(os.environ if environ is None else environ)
    cfg = CFG if cfg is None else pathlib.Path(cfg)
    child = child_env_base(environ) if child is None else dict(child)
    setv = {k: clean(v) for k, v in environ.items() if k.startswith("OC_")}      # PRESENT knob = recorded, empty included (F3)
    known = set(TARGET_KNOBS) | set(SCOPE_KNOBS)
    unknown = sorted(k for k in setv if k not in known)
    redirects = sorted(k for k in setv if k in TARGET_KNOBS or k in unknown)
    env_redirects = target_redirects_env(child, REAL_HOME)
    env_redirects += [f"DRIVER_ENV:{k}" for k in driver_env_inputs(environ)]
    projcfg = (project_configs or cwd_project_configs)(work_dir or CWD or tempfile.gettempdir())
    if projcfg:
        env_redirects.append("CWD_PROJECT_CONFIG")
    redirects = sorted(set(redirects) | set(env_redirects))
    try:
        cred = cmdline_credential_servers(load_jsonc(cfg)) if cfg.exists() else []
    except (OSError, ValueError, AttributeError):
        cred = ["<config unparseable>"]
    passed = sorted(k for k in child if k in environ and k != "HOME")
    dropped = sorted(k for k in environ if k not in child and not k.startswith("OC_"))
    path = child.get("PATH", "")
    return {"argv": [clean(a) for a in sys.argv], "cwd": os.getcwd(), "child_cwd": str(work_dir or CWD), "overrides": dict(sorted(setv.items())),
            "unknown_overrides": unknown, "target_redirects": redirects, "live_evidence": not redirects,
            "real_home": REAL_HOME, "cwd_project_configs": projcfg,
            "child_env": {"passed_names": passed, "dropped_names": dropped, "home": clean(child.get("HOME", "")),
                          "xdg": {k: clean(child[k]) for k in ENV_XDG if k in child},
                          "path_sha256": hashlib.sha256(path.encode()).hexdigest(), "path_entries": len([x for x in path.split(":") if x])},
            "driver_env_inputs": driver_env_inputs(environ),
            "config_findings": {"cmdline_credential_servers": cred},
            "paths": {"driver": str(pathlib.Path(__file__).resolve()), "root": str(ROOT), "home": str(HOME), "config": str(cfg), "plugin_cache": str(CACHE),
                      "skills_src": str(SKILLS_SRC), "skills_wired": str(SKILLS_WIRED), "ext_fixture": str(EXT_FIXTURE), "proc_root": str(PROC),
                      "opencode_bin": OC_BIN}, "expect_version": EXPECT_VER}


# ---------------- JSONC (opencode accepts comments + trailing commas) ----------------
def load_jsonc(path):
    """Parse JSON with // and /* */ comments and trailing commas (string-aware). Raises OSError / ValueError."""
    t = pathlib.Path(path).read_text()
    out, i, n, instr = [], 0, len(t), False

    def skip_ws_comments(j):
        while j < n:
            if t[j].isspace():
                j += 1
            elif t.startswith("//", j):
                j = t.find("\n", j); j = n if j < 0 else j
            elif t.startswith("/*", j):
                k = t.find("*/", j + 2); j = n if k < 0 else k + 2
            else:
                break
        return j
    while i < n:
        c = t[i]
        if instr:
            out.append(c)
            if c == "\\" and i + 1 < n:
                out.append(t[i + 1]); i += 2; continue
            if c == '"':
                instr = False
            i += 1
        elif c == '"':
            instr = True; out.append(c); i += 1
        elif t.startswith("//", i) or t.startswith("/*", i):
            i = skip_ws_comments(i)
        elif c == ",":
            j = skip_ws_comments(i + 1)
            if j < n and t[j] in "}]":
                i += 1                                   # trailing comma: drop
            else:
                out.append(c); i += 1
        else:
            out.append(c); i += 1
    return json.loads("".join(out))


# ---------------- oracles / classifiers (pure; called by tests AND by needles) ----------------
def o_version(text, expect=None):
    return re.fullmatch(r"opencode v" + re.escape(expect or EXPECT_VER), text.strip()) is not None


def jev_line(text):
    m = re.search(r"^([✓✗]) jev\s+(\S+)", text, re.M)
    return f"{m.group(1)} jev {m.group(2)}" if m else ""


def listed(text):
    return {n: ok == "✓" for ok, n in re.findall(r"^([✓✗]) (\S+)", text, re.M)}


def pending(text):
    return sorted(re.findall(r"^○ (\S+)", text, re.M))


def state_key(text):
    """name->symbol for every marker line (reasons excluded): the registry-stability key."""
    return tuple(sorted(re.findall(r"^([✓✗○]) (\S+)", text, re.M)))


def reasons(text):
    """name -> first 160 chars of the failure text (same line + continuation lines), for diagnosis; not hashed."""
    out, cur = {}, None
    for line in text.splitlines():
        m = re.match(r"^([✓✗]) (\S+)\s*(.*)$", line)
        if m:
            cur = m.group(2) if m.group(1) == "✗" else None
            if cur:
                out[cur] = m.group(3)
        elif cur and line.strip():
            out[cur] += " " + line.strip()
    return {k: v[:160] for k, v in out.items()}


def classify_mcp(text):
    """-> (verdict, obs) for OC-02: jev must be listed connected. Empty/markerless list is BLIND."""
    if not listed(text):
        return BLIND, "no MCP status markers in output"
    return (PASS if jev_line(text) == "✓ jev connected" else FAIL), jev_line(text) or "jev not listed"


def classify_mcp_all(declared, text):
    """-> (verdict, obs) for OC-02F: every declared server must be listed AND connected."""
    L = listed(text)
    if not L:
        return BLIND, "no MCP status markers in output"
    missing = sorted(set(declared) - set(L))
    failed = sorted(n for n, ok in L.items() if not ok)
    return (PASS if not missing and not failed else FAIL), f"declared_missing_from_list={missing} failed={failed}"


def media_type(ctype) -> str:
    """Parsed media type of a Content-Type header: lower-case type/subtype, parameters dropped."""
    return (ctype or "").split(";")[0].strip().lower()


def is_json_media(ctype) -> bool:
    m = media_type(ctype)
    return m == "application/json" or (m.startswith("application/") and m.endswith("+json"))


def classify_sse(status, ctype, message=None):
    return (PASS if status == 200 and media_type(ctype) == "text/event-stream" else FAIL), f"http={status} ctype={media_type(ctype) or '-'}"


def _init_result(msg):
    """True when msg is a JSON-RPC response to id 1 whose result carries a non-empty string protocolVersion."""
    return isinstance(msg, dict) and msg.get("id") == 1 and isinstance(msg.get("result"), dict) \
        and isinstance(msg["result"].get("protocolVersion"), str) and bool(msg["result"]["protocolVersion"])


def _messages(obj):
    return obj if isinstance(obj, list) else [obj]


def initialize_message(ctype, stream, deadline, max_bytes=1 << 20, max_events=200):
    """Class B: read a streamable-HTTP initialize response. application/json: parse the body. text/event-stream: read EVENT BY
    EVENT (priming events, notifications and requests before the response are skipped) until the id-1 response, the deadline,
    max_events or max_bytes. A read that times out AFTER the headers ends the read (st["read_timeout"] = True): the server
    answered, so the caller reports a missing initialize result, never an unreachable endpoint.
    Returns (the id-1 result message or None, stats dict)."""
    st = {"events": 0, "bytes": 0, "read_timeout": False}
    if is_json_media(ctype):
        try:
            raw = stream.read(max_bytes)
        except (TimeoutError, socket.timeout):
            st["read_timeout"] = True
            return None, st
        st["bytes"] = len(raw or b"")
        try:
            obj = json.loads(raw)
        except (ValueError, TypeError):
            return None, st
        hit = [m for m in _messages(obj) if isinstance(m, dict) and m.get("id") == 1]
        return (hit[0] if hit and _init_result(hit[0]) else None), st
    if media_type(ctype) != "text/event-stream":
        return None, st
    data: list = []
    while time.time() < deadline and st["bytes"] < max_bytes and st["events"] < max_events:
        try:
            line = stream.readline(max_bytes - st["bytes"] + 1)      # F5: a single line can never exceed the byte bound
        except (TimeoutError, socket.timeout):
            st["read_timeout"] = True
            break
        if not line:
            break
        st["bytes"] += len(line)
        line = line.decode("utf-8", "replace").rstrip("\r\n")
        if line == "":                                       # dispatch one event
            if data:
                st["events"] += 1
                try:
                    obj = json.loads("\n".join(data))
                except ValueError:
                    obj = None
                data = []
                for m in _messages(obj) if obj is not None else []:
                    if isinstance(m, dict) and m.get("id") == 1:
                        return (m if _init_result(m) else None), st
            continue
        if line.startswith(":"):
            continue
        field, _, val = line.partition(":")
        if field == "data":
            data.append(val[1:] if val.startswith(" ") else val)
    return None, st


def classify_streamable(status, ctype, message=None):
    """Streamable-HTTP MCP: a POSTed initialize must answer 200 (JSON or event-stream) carrying a parsed id-1 result with protocolVersion."""
    okc = is_json_media(ctype) or media_type(ctype) == "text/event-stream"
    good = _init_result(message)
    return (PASS if status == 200 and okc and good else FAIL), f"http={status} ctype={media_type(ctype) or '-'} initialize_result={'yes' if good else 'no'}"


def transport_of(path):
    return "sse" if (path or "").rstrip("/").endswith("/sse") else "streamable-http"


def classify_endpoint(transport, status, ctype, message=None):
    return (classify_sse if transport == "sse" else classify_streamable)(status, ctype, message)


def parse_acp(text, version=None):
    for line in text.splitlines():
        try:
            j = json.loads(line)
        except json.JSONDecodeError:
            continue
        if not (isinstance(j, dict) and j.get("id") == 1 and isinstance(j.get("result"), dict)):
            continue
        r = j["result"]
        ai = r.get("agentInfo") if isinstance(r.get("agentInfo"), dict) else {}
        if isinstance(r.get("protocolVersion"), int) and not isinstance(r.get("protocolVersion"), bool) and ai.get("name") == "OpenCode" \
                and (version is None or ai.get("version") == version):
            return True
    return False


def classify_api(code, ctype, body, ctl=None):
    """API layer answered (401, JSON media type, body PARSES to an object with a string _tag) AND differs from the control route."""
    if ctl is not None and (ctl[0], media_type(ctl[1])) == (code, media_type(ctype)):
        return False
    if code != 401 or not is_json_media(ctype):
        return False
    try:
        j = json.loads(body)
    except (ValueError, TypeError):
        return False
    return isinstance(j, dict) and isinstance(j.get("_tag"), str) and bool(j["_tag"])


def skill_ok(f: pathlib.Path) -> bool:
    try:
        t = f.read_text()
    except OSError:
        return False
    return bool(t.strip()) and t.startswith("---")


def skill_sets(src: pathlib.Path, wired: pathlib.Path):
    avail = {p.parent.name for p in src.glob("*/SKILL.md") if skill_ok(p)} if src.is_dir() else set()
    good, bad = set(), set()
    if wired.is_dir():
        for l in wired.iterdir():
            ok = l.is_symlink() and l.resolve() == (src / l.name).resolve() and skill_ok(l.resolve() / "SKILL.md")
            (good if ok else bad).add(l.name)
    return avail, good, bad


def classify_skills(avail, good, bad):
    missing, extra = sorted(avail - good), sorted((good | bad) - avail)
    return (PASS if avail and not missing and not extra and not bad else FAIL), \
        f"wired_ok={len(good)} available={len(avail)} missing={missing} extra_or_bad={sorted(set(extra) | bad)}"


def check_plugin(cache: pathlib.Path, pin: str):
    """pin 'name@ver' -> (verdict, obs). Requires non-empty package.json whose name/version match the pin."""
    name, _, ver = pin.rpartition("@")
    hits = sorted(cache.glob(f"{name}@{ver}/*/node_modules/{name}/package.json")) if cache.is_dir() else []
    for h in hits:
        try:
            j = json.loads(h.read_text())
        except (OSError, json.JSONDecodeError):
            continue
        if j.get("name") == name and j.get("version") == ver:
            return PASS, f"cache package {name}@{ver} package.json valid (name+version match pin)"
    return FAIL, f"no valid {name}@{ver} package.json in plugin cache (candidates={len(hits)})"


def check_wire(files, rc_wire, rc_verify, wire_out, verify_out, ext="hello-fixture", marker=True):
    ok = (rc_wire == 0 and rc_verify == 0 and f"{ext}.md" in files and "wired 1 shim" in wire_out and f"OK   {ext}" in verify_out and marker)
    return PASS if ok else FAIL


def _knobs_cover():
    """Class needle: every OC_* name the driver source mentions is registered as TARGET or SCOPE (so run_context records it)."""
    names = set(re.findall(r"\bOC_[A-Z0-9_]+\b", pathlib.Path(__file__).read_text()))
    return names <= (set(TARGET_KNOBS) | set(SCOPE_KNOBS))


def _jsonc_ok():
    import tempfile as _t
    with _t.TemporaryDirectory(prefix="oc_j.") as d:
        f = pathlib.Path(d) / "x.jsonc"
        f.write_text('{\n // c\n "a": [1, 2,], /* b */ "u": "http://x//y", "t": {"k": 1,},\n}\n')
        ok = load_jsonc(f) == {"a": [1, 2], "u": "http://x//y", "t": {"k": 1}}
        f.write_text('{"mcp":')
        try:
            load_jsonc(f); bad = False
        except ValueError:
            bad = True
        return ok and bad


NEEDLES = {
    "OC-01": lambda: o_version("opencode v2.3.2", "2.3.2") and not o_version("opencode v2.3.2 build-1", "2.3.2") and not o_version("", "2.3.2"),
    "OC-02": lambda: classify_mcp("✓ jev   connected\n✗ x failed")[0] == PASS and classify_mcp("✗ jev failed: x")[0] == FAIL
    and classify_mcp("No MCP servers configured")[0] == BLIND and classify_mcp("✓ a connected")[0] == FAIL
    and state_key("○ a pending") != state_key("✓ a connected") and pending("○ a pending\n✓ b c") == ["a"],
    "OC-02F": lambda: classify_mcp_all(["a", "b"], "✓ a c\n✓ b c")[0] == PASS and classify_mcp_all(["a", "b"], "✓ a c")[0] == FAIL
    and classify_mcp_all(["a"], "✗ a failed")[0] == FAIL and classify_mcp_all(["a"], "")[0] == BLIND and _jsonc_ok(),
    "OC-02C": lambda: classify_endpoint("sse", 200, "text/event-stream")[0] == PASS and classify_endpoint("sse", 200, "text/html")[0] == FAIL
    and classify_endpoint("sse", 410, "application/problem+json")[0] == FAIL
    and classify_endpoint("streamable-http", 200, "application/json", _needle_msg("application/json", '{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2025-06-18"}}'))[0] == PASS
    and classify_endpoint("streamable-http", 200, "text/event-stream", _needle_msg("text/event-stream", 'id: 0\ndata:\n\ndata: {"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"x"}}\n\n'))[0] == PASS
    and classify_endpoint("streamable-http", 405, "application/json", None)[0] == FAIL
    and classify_endpoint("streamable-http", 200, "application/json", _needle_msg("application/json", '{"jsonrpc":"2.0","id":1,"error":{"message":"\\"result\\" \\"protocolVersion\\""}}'))[0] == FAIL
    and classify_endpoint("streamable-http", 200, "application/json", _needle_msg("application/json", "{}"))[0] == FAIL
    and classify_endpoint("streamable-http", 200, "text/html", {"id": 1, "result": {"protocolVersion": "x"}})[0] == FAIL
    and transport_of("/sse") == "sse" and transport_of("/mcp") == "streamable-http",
    "OC-07": lambda: parse_acp('{"id":1,"result":{"protocolVersion":1,"agentInfo":{"name":"OpenCode"}}}') and not parse_acp("garbage")
    and not parse_acp('{"id":1,"result":{}}') and not parse_acp('{"id":1,"result":{"protocolVersion":"1","agentInfo":{"name":"OpenCode"}}}')
    and not parse_acp('{"id":1,"result":{"agentInfo":{"name":"OpenCode"}}}'),
    "OC-08": lambda: classify_api(401, "application/json", '{"_tag":"UnauthorizedError"}') and not classify_api(200, "text/html", "<html>")
    and not classify_api(401, "text/html", "x") and not classify_api(401, "application/json", '{"_tag":"U"}', (401, "application/json")),
    "OC-10": lambda: check_wire(["hello-fixture.md"], 0, 0, "wired 1 shim(s)", "OK   hello-fixture") == PASS
    and check_wire([], 0, 0, "wired 0 shim(s)", "nothing to verify") == FAIL
    and check_wire(["hello-fixture.md"], 0, 0, "wired 1 shim(s)", "OK   hello-fixture", marker=False) == FAIL,
    "OC-11": lambda: _n11(),
    "OC-12": lambda: _n12(),
    "KNOBS": lambda: _knobs_cover(),
}


def _needle_msg(ctype, text):
    import io as _io
    return initialize_message(ctype, _io.BytesIO(text.encode()), time.time() + 5)[0]


def _n11():
    with tempfile.TemporaryDirectory(prefix="oc11n.") as d:
        d = pathlib.Path(d); (d / "s/a").mkdir(parents=True); (d / "s/b").mkdir(); (d / "s/a/SKILL.md").write_text("---\nx\n"); (d / "s/b/SKILL.md").write_text("---\ny\n")
        (d / "w").mkdir(); (d / "w/a").symlink_to(d / "s/a"); (d / "w/b").symlink_to(d / "s/b")
        good = classify_skills(*skill_sets(d / "s", d / "w"))[0] == PASS
        (d / "w/b").unlink(); (d / "w/b2").symlink_to(d / "s/b")
        renamed = classify_skills(*skill_sets(d / "s", d / "w"))[0] == FAIL
        (d / "w/b2").unlink(); (d / "w/b").symlink_to(d / "s/a")              # cross-wired
        cross = classify_skills(*skill_sets(d / "s", d / "w"))[0] == FAIL
        return good and renamed and cross


def _n12():
    with tempfile.TemporaryDirectory(prefix="oc12n.") as d:
        d = pathlib.Path(d); p = d / "x@1.0.0/1/node_modules/x"; p.mkdir(parents=True)
        (p / "package.json").write_text("")
        bad = check_plugin(d, "x@1.0.0")[0] == FAIL
        (p / "package.json").write_text('{"name":"x","version":"1.0.0"}')
        return bad and check_plugin(d, "x@1.0.0")[0] == PASS and check_plugin(d, "x@2.0.0")[0] == FAIL


# ---------------- tests: each returns (verdict, observation, detail); may fill EXTRA ----------------
def t01():
    rc, out, err = run([OC_BIN, "--version"])
    if rc is None:
        return BLIND, err, "binary not executable"
    return (PASS if o_version(out) else FAIL), clean(out.strip()), f"expect v{EXPECT_VER} rc={rc}"


def declared_mcp():
    """-> (NAMES from opencode.json + opencode.jsonc (mcp.<name> or mcp.servers.<name>) | None, [config files that exist but do not parse])."""
    names, seen, bad = set(), False, []
    for fn in (CFG, CFG.with_suffix(".jsonc")):
        if not fn.exists():
            continue
        try:
            m = load_jsonc(fn).get("mcp", {})
        except (OSError, ValueError, AttributeError):
            bad.append(fn.name)
            continue
        seen = seen or isinstance(m, dict)
        if isinstance(m, dict):
            names |= set(m["servers"]) if isinstance(m.get("servers"), dict) else set(m)
    return (sorted(names) if seen else None), bad


def mcp_list(server=None, env=None, timeout=None):
    rc, out, err = run([OC_BIN, "mcp", "list"] + (["--server", server] if server else []), timeout or TIMEOUT, env)
    return rc, ANSI.sub("", (out or "") + (err or ""))


def daemon_ident():
    """Read-only look (same uid, no signal) at the operator's `serve --service` daemon that a plain `mcp list` talks to.
    Justification (§11.4.174): we did NOT start it; we only read <proc>/<pid>/{cmdline,exe} to RECORD who answers."""
    found = []
    for d in PROC.glob("[0-9]*"):
        try:
            if d.stat().st_uid != os.getuid():
                continue
            argv = (d / "cmdline").read_bytes().split(b"\0")
            if b"serve" in argv and b"--service" in argv and os.path.basename(argv[0].decode()) == "opencode":
                found.append({"pid": int(d.name), "exe_realpath": os.path.realpath(d / "exe"), "exe_sha256": sha_file(d / "exe")})
        except (OSError, ValueError):
            continue
    return found[:3]


def t02():
    port = free_port()
    env = child_env({"OPENCODE_PASSWORD": secrets.token_hex(16)})            # password lives in the CHILD env only: never printed/recorded
    url = f"http://127.0.0.1:{port}"
    p = subprocess.Popen([OC_BIN, "serve", "--hostname", "127.0.0.1", "--port", str(port)], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, cwd=child_cwd(), env=env, start_new_session=True)
    ident = proc_ident(p.pid)
    EXTRA.update({"serve_pid": ident.get("pid"), "serve_exe_realpath": ident.get("exe_realpath"), "serve_exe_sha256": ident.get("exe_sha256")})
    t0, prev, stable, last, rc = time.time(), None, None, "", 0
    try:
        time.sleep(0.2)
        EXTRA["token_scan_sees_serve"] = p.pid in token_procs(current_token())   # information only (a serve that already exited is not seen)
        while time.time() - t0 < MCP_BOUND:
            rc, out = mcp_list(url, env, max(1, min(TIMEOUT, int(MCP_BOUND - (time.time() - t0)) + 1)))
            if rc is None and out.startswith("NOEXEC"):
                return BLIND, clean(out), "binary not executable"
            if rc is None:                                  # per-call timeout (serve still starting): not ready yet, keep polling until the bound
                last, prev = "", None
                continue
            last, key = out, state_key(out)
            if key and not pending(out) and key == prev:
                stable = out; EXTRA["registry_stable_after_s"] = round(time.time() - t0, 1); break
            prev = key or None
            time.sleep(0.5)
        EXTRA["serve_descendants_seen"] = len(descendants(p.pid, REAL_PROC))   # information only; cleanup is by token (execute)
    finally:
        kill_own(p)
    RAW.append(stable if stable is not None else last)
    if stable is None:
        why = "servers still pending at bound" if pending(last) else "no MCP status markers within bound"
        return BLIND, why, f"private serve; registry not stable within OC_MCP_BOUND={MCP_BOUND}s (last answer in full.txt); jev not judged"
    EXTRA["listed"] = {n: ("ok" if ok else "failed") for n, ok in listed(stable).items()}
    EXTRA["failure_reasons"] = {k: clean(r) for k, r in reasons(stable).items()}
    v, obs = classify_mcp(stable)
    return v, obs, ("private `opencode serve` (own process group) polled with `mcp list --server` until the MCP registry was non-empty, had no pending entry "
                    "and two consecutive reads agreed (registry fills asynchronously ~2-10 s after launch; `--standalone` lists once before it fills and is NOT used); "
                    "jev line only is hashed")


def t02f():
    ident = daemon_ident()
    EXTRA["daemon"] = ident
    if len(ident) != 1:
        return BLIND, "no single daemon process identified", f"found {len(ident)} candidate `serve --service` processes; answerer cannot be attributed"
    dpid = ident[0]["pid"]
    before = len(descendants(dpid))
    rc, out = mcp_list()
    after = len(descendants(dpid))
    RAW.append(out)
    EXTRA["daemon_descendants_before"], EXTRA["daemon_descendants_after"] = before, after
    if rc is None:
        return BLIND, out, "binary not executable"
    if after > before:
        return BLIND, "cold start triggered by this call", f"this call made the daemon start instances (descendants {before}->{after}); result is a cold-start artefact, not stable state"
    names, bad = declared_mcp()
    if bad:
        return BLIND, "config unparseable", f"config file(s) exist but do not parse: {bad}"
    if names is None:
        return BLIND, "config unreadable", "declared MCP names not readable"
    v, obs = classify_mcp_all(names, out)
    EXTRA["failure_reasons"] = {k: clean(r) for k, r in reasons(out).items()}
    return v, obs, (f"DAEMON-STATE observation of the operator's background service, NOT the binary under test; opt-in because a plain `mcp list` can start the daemon's MCP fleet "
                    f"(descendants before/after recorded); {len(names)} declared (opencode.json + opencode.jsonc) vs listed; per-server reasons in identity.failure_reasons; "
                    "answerer attributed by cmdline pattern (exactly one match required), not by TCP peer (UNCONFIRMED)")


def declared_server(name):
    """-> (spec dict | None, reason) for MCP server `name` from opencode.json and opencode.jsonc (mcp.<n> or mcp.servers.<n>)."""
    seen_any, bad = False, []
    for fn in (CFG, CFG.with_suffix(".jsonc")):
        if not fn.exists():
            continue
        try:
            m = load_jsonc(fn).get("mcp", {})
        except (OSError, ValueError, AttributeError):
            bad.append(fn.name); continue
        seen_any = True
        if isinstance(m, dict) and isinstance(m.get("servers"), dict):
            m = m["servers"]
        if isinstance(m, dict) and isinstance(m.get(name), dict):
            return m[name], f"declared in {fn.name}"
    if bad:
        return None, f"config unparseable: {bad}"
    return None, ("not declared" if seen_any else "no config file")


def _end_session(u, sid):
    """Spec SHOULD: a client that no longer needs a session sends DELETE with Mcp-Session-Id. Returns the status or an error class."""
    try:
        C = http.client.HTTPSConnection if u.scheme == "https" else http.client.HTTPConnection
        c = C(u.hostname, u.port, timeout=10)
        c.request("DELETE", (u.path or "/") + (f"?{u.query}" if u.query else ""), headers={"Mcp-Session-Id": sid})
        st = c.getresponse().status; c.close(); return st
    except (OSError, http.client.HTTPException) as e:
        return f"error:{type(e).__name__}"


def hosts_file_names(host, path="/etc/hosts") -> bool:
    """True when `host` is a name token on a non-comment line of the hosts file (parsed, never a substring match)."""
    try:
        lines = pathlib.Path(path).read_text().splitlines()
    except OSError:
        return False
    h = (host or "").lower().rstrip(".")
    return any(h in [t.lower().rstrip(".") for t in ln.split("#", 1)[0].split()[1:]] for ln in lines)


def t02c():
    spec, why = declared_server(ENDPOINT_SERVER)
    if spec is None:
        return BLIND, f"{ENDPOINT_SERVER}: {why}", "endpoint not judged"
    url = spec.get("url")
    if not isinstance(url, str) or not url:
        return BLIND, f"{ENDPOINT_SERVER}: no url (not a remote server)", "endpoint not judged"
    u = urllib.parse.urlsplit(url)
    transport = transport_of(u.path)
    target = (u.path or "/") + (f"?{u.query}" if u.query else "")
    msg, stats, sid = None, {}, None
    try:
        C = http.client.HTTPSConnection if u.scheme == "https" else http.client.HTTPConnection
        conn = C(u.hostname, u.port, timeout=max(1.0, min(15.0, float(TIMEOUT))))   # a blocked line cannot outlive the deadline by much
        if transport == "sse":
            conn.request("GET", target, headers={"Accept": "text/event-stream"})
        else:                                           # streamable HTTP: the protocol's own handshake (what the operator's client sends at every launch)
            conn.request("POST", target, headers={"Accept": "application/json, text/event-stream", "Content-Type": "application/json"},
                         body=json.dumps({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-06-18", "capabilities": {},
                                                                                                          "clientInfo": {"name": "oc-matrix", "version": "1"}}}))
        ip = conn.sock.getpeername()[0] if conn.sock else ""      # before getresponse: http.client may drop the socket
        peer = conn.sock.getpeercert(binary_form=True) if conn.sock is not None and hasattr(conn.sock, "getpeercert") else None
        resp = conn.getresponse()                      # SSE leg: headers only (a healthy stream stays open, its body is never read)
        status, ctype = resp.status, resp.getheader("content-type", "")
        if transport != "sse":                         # streamable: JSON body, or SSE events read one by one until the id-1 response (class B)
            sid = resp.getheader("mcp-session-id")
            msg, stats = initialize_message(ctype, resp, time.time() + TIMEOUT)
        conn.close()
    except (socket.gaierror, OSError):
        return BLIND, "no http response (dns/connect/timeout)", "cannot reach endpoint"
    except http.client.HTTPException:
        return BLIND, "malformed http response", "cannot parse endpoint response"
    EXTRA["endpoint_host"], EXTRA["endpoint_ip"], EXTRA["transport"], EXTRA["endpoint_server"] = u.hostname, ip, transport, ENDPOINT_SERVER
    EXTRA["tls_peer_cert_sha256"] = hashlib.sha256(peer).hexdigest() if peer else ("none (plain http)" if u.scheme != "https" else "unavailable")
    if hosts_file_names(u.hostname):                 # resolver input (class A, A-m6): a static /etc/hosts entry decides the answerer
        EXTRA.setdefault("test_redirects", []).append("RESOLVER:/etc/hosts")
    EXTRA["etc_hosts_sha256"] = sha_file("/etc/hosts")
    EXTRA["read_stats"] = stats
    if sid:
        EXTRA["session_end_status"] = _end_session(u, sid)
    v, obs = classify_endpoint(transport, status, ctype, msg)
    return v, f"{transport} {obs}", (f"transport chosen from the declared URL path ({transport}): sse = header-only GET, streamable-http = POST initialize, "
                                      "response parsed (JSON body or SSE events until the id-1 response), session ended with DELETE when one was opened; "
                                      "config NOT modified; removal needs operator decision §11.4.122")


def t07():
    rcv, vout, verr = run([OC_BIN, "--version"], 15)
    mv = re.search(r"v(\S+)", vout or verr or "")
    if rcv is None or not mv:
        return BLIND, "cannot read --version", "version for comparison unavailable"
    ver = mv.group(1)
    p = subprocess.Popen([OC_BIN, "acp"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                         cwd=child_cwd(), env=child_env(), start_new_session=True)
    EXTRA.update(proc_ident(p.pid)); buf = b""; ok = False
    try:
        p.stdin.write((json.dumps({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": 1, "clientCapabilities": {}}}) + "\n").encode())
        p.stdin.flush()
        fd, end = p.stdout.fileno(), time.time() + TIMEOUT
        while time.time() < end and not ok:                     # byte-level, overall deadline: a partial line cannot hold us
            r, _, _ = select.select([fd], [], [], min(0.5, max(0.0, end - time.time())))
            if r:
                chunk = os.read(fd, 65536)
                if not chunk:
                    break
                buf += chunk
                ok = parse_acp(buf.decode("utf-8", "replace"), ver)
    except (OSError, ValueError):
        pass
    finally:
        kill_own(p)
    RAW.append(buf.decode("utf-8", "replace"))
    return (PASS if ok else FAIL), (clean(buf.decode("utf-8", "replace").strip()) if ok else "no valid initialize response (incl. version==--version) within timeout"), \
        f"ACP initialize over stdio; agentInfo.version must equal --version ({ver}); bounded by OC_TIMEOUT"


def free_port():
    s = socket.socket(); s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]; s.close(); return port


_NO_PROXY = urllib.request.build_opener(urllib.request.ProxyHandler({}))


def http_get(port, path):
    try:
        with _NO_PROXY.open(f"http://127.0.0.1:{port}{path}", timeout=4) as r:     # loopback target: never through an ambient proxy
            return r.status, r.headers.get("content-type", ""), r.read(65536).decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return e.code, e.headers.get("content-type", ""), e.read(65536).decode("utf-8", "replace")
    except (urllib.error.URLError, OSError):
        return None, "", ""


def t08():
    port = free_port()
    p = subprocess.Popen([OC_BIN, "serve", "--hostname", "127.0.0.1", "--port", str(port)], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, cwd=child_cwd(), env=child_env(), start_new_session=True)
    ident = proc_ident(p.pid)
    EXTRA.update({"serve_pid": ident.get("pid"), "serve_exe_realpath": ident.get("exe_realpath"), "serve_exe_sha256": ident.get("exe_sha256")})
    try:
        up = False
        for _ in range(40):
            time.sleep(0.5)
            if http_get(port, "/health")[0] == 200:
                up = True; break
        if not up:
            return BLIND, "server never became ready", "serve did not start within 20s"
        ctl = http_get(port, CTL_PATH)             # live negative control: unknown non-API route = HTML shell
        code, ctype, body = http_get(port, API_PATH)
        if code is None:
            return BLIND, f"GET {API_PATH} no response", "no response"
        if ctl[0] is None:
            return BLIND, "control route no response", "negative control unavailable"
        if is_json_media(ctl[1]):
            return BLIND, "control route returned JSON; cannot tell shell from API", "negative control failed"
        try:
            tj = json.loads(body)
        except (ValueError, TypeError):
            tj = None
        tag = tj["_tag"] if isinstance(tj, dict) and isinstance(tj.get("_tag"), str) else "-"
        obs = f"GET {API_PATH} -> {code} ctype={media_type(ctype)} tag={tag} | control({CTL_PATH})->{ctl[0]} {media_type(ctl[1])}"
        return (PASS if classify_api(code, ctype, body, ctl[:2]) else FAIL), obs, "API layer answers (401 JSON _tag), distinct from the HTML shell; port randomised, not hashed"
    finally:
        kill_own(p)


def wire_flow(enable: bool):
    base = pathlib.Path(tempfile.mkdtemp(prefix="oc10.", dir=child_cwd()))
    try:
        r, proj = base / "root", base / "proj"
        (r / "scripts").mkdir(parents=True); (r / "extensions").mkdir()
        shutil.copytree(ROOT / "scripts/constitution_ext", r / "scripts/constitution_ext")
        shutil.copytree(ROOT / "scripts/lib", r / "scripts/lib")
        shutil.copytree(EXT_FIXTURE, r / "extensions" / EXT_FIXTURE.name)
        shutil.copy(ROOT / "Constitution.md", r / "Constitution.md")
        run(["git", "init", "-q", str(proj)], 30)
        eng = ["bash", str(r / "scripts/constitution_ext/constitution_ext.sh"), "--root", str(r), "--project-root", str(proj)]
        if enable:
            run(eng + ["enable", EXT_FIXTURE.name, "--yes"], 120)
        rcw, ow, ew = run(eng + ["wire", "--agent", "opencode", "--target", str(proj)], 120)
        rcv, ov, ev = run(eng + ["verify"], 120)
        d = proj / ".opencode/commands"
        files = sorted(x.name for x in d.glob("*")) if d.is_dir() else []
        marker = bool(files) and "managed-by: constitution_ext" in (d / files[0]).read_text()
        n = lambda s: s.replace(str(base), "<scratch>")
        return rcw, rcv, files, n(ow + ew), n(ov + ev), marker
    finally:
        if base.is_dir() and base.name.startswith("oc10.") and len(base.parts) >= 3:
            shutil.rmtree(base, ignore_errors=True)


def t10():
    if not EXT_FIXTURE.is_dir() or not (ROOT / "Constitution.md").is_file():
        return BLIND, "fixture extension or Constitution.md missing", f"fixture={EXT_FIXTURE}"
    neg = wire_flow(FORCE_NEG)                                     # live negative control: nothing enabled => nothing wired
    if neg[2]:
        return BLIND, "negative control wired something with no enabled extension", "engine behaves unexpectedly"
    rcw, rcv, files, ow, ov, marker = wire_flow(True)
    v = check_wire(files, rcw, rcv, ow, ov, EXT_FIXTURE.name, marker)
    return v, f"enabled fixture -> wire rc={rcw} out={ow.strip()} | verify rc={rcv} out={ov.strip()} | files={files} marker={marker} | control(no enable) files={neg[2]}", \
        "engine-only test (opencode binary not involved): wire --agent opencode with an ENABLED fixture extension in a scratch root"


def t11():
    v, obs = classify_skills(*skill_sets(SKILLS_SRC, SKILLS_WIRED))
    return v, obs, "static repo-tree check (opencode not involved): wired set == available set, each link resolves to same-named dir with SKILL.md"


def t12():
    try:
        plug = load_jsonc(CFG).get("plugin", [])
    except (OSError, ValueError, AttributeError):
        return BLIND, "config unreadable", "no config"
    pins = [x for x in plug if isinstance(x, str) and x.startswith("opencode-agent-skills@")]
    if not pins:
        return BLIND, "no opencode-agent-skills pin in config plugin list", "pin missing"
    v, obs = check_plugin(CACHE, pins[0])
    return v, obs, "package presence in opencode's npm cache ONLY; that opencode LOADS the plugin is NOT proven (needs a run, OC-05 SKIP)"


MODEL = "needs_operator_approval"
UNSTABLE_BLIND = {"OC-02F"}
OPT_IN = {"OC-02F": ("daemon_observation_opt_in", lambda: DAEMON_OBSERVE)}     # side effects on the operator's daemon: off unless OC_DAEMON_OBSERVE=1
TESTS = {
    "OC-01": ("opencode --version", t01),
    "OC-02": ("opencode mcp list via a private serve (polled until the registry is stable) shows jev connected (binary under test)", t02),
    "OC-02F": ("daemon-state (OPT-IN): every declared MCP server listed and connected (NOT binary under test)", t02f),
    "OC-02C": ("cloudflare-docs MCP endpoint answers its transport (sse GET / streamable-http initialize)", t02c),
    "OC-03": ("skills via run", None), "OC-04": ("jev_models tool call via run", None), "OC-05": ("plugin load log via run", None),
    "OC-06": ("destructive-command gate probe via run", None), "OC-07": ("ACP initialize", t07), "OC-08": ("serve + API layer answers", t08),
    "OC-09": ("determinism of OC-03", None), "OC-10": ("constitution_ext wire opencode (enabled fixture)", t10),
    "OC-11": ("constitution skills wired == available", t11), "OC-12": ("opencode-agent-skills in plugin cache", t12),
}


def execute(tid, evid, ident, ctx):
    title, fn = TESTS[tid]
    skip_reason = MODEL
    detail_skip = "model-bearing; harness never calls a model without operator approval"
    if tid in OPT_IN and not OPT_IN[tid][1]():
        fn, skip_reason = None, OPT_IN[tid][0]
        detail_skip = "opt-in: a plain `mcp list` can start the operator's daemon MCP fleet; set OC_DAEMON_OBSERVE=1 to run"
    rec = {"id": tid, "title": title, "n_iter": N_ITER, "ts": datetime.datetime.now(datetime.UTC).isoformat(), "identity": dict(ident),
           "live_evidence": ctx["live_evidence"]}
    rec["identity"]["run_context"] = ctx
    start = ctx["startup_cleanup"]
    if fn is not None and not start["ok"]:
        fn, why = None, ("startup_cleanup_failed" if start["remaining"] else "startup_cleanup_instrument_blind")
        rec.update(verdict=BLIND, reason=why, detail="the startup child sweep was not proven clean; nothing was run", iterations=[])
    elif fn is None:
        rec.update(verdict=SKIP, reason=skip_reason, detail=detail_skip, iterations=[])
    else:
        needle = NEEDLES.get(tid)
        try:
            needle_ok = (needle() if needle else True) and FORCE_NEEDLE_FAIL != tid
        except Exception as e:                                   # a crashing needle is a failed needle
            needle_ok = False
        if not needle_ok:
            rec.update(verdict=BLIND, reason="control_needle_failed", iterations=[])
        else:
            its, verdicts, hashes, detail = [], [], [], ""
            for i in range(1, N_ITER + 1):
                EXTRA.clear(); RAW.clear()
                if i > 1 and tid in UNSTABLE_BLIND:
                    time.sleep(DAEMON_GAP)                       # spread iterations over a longer window
                tok = new_run_token()                            # class C: every child of this iteration carries it
                try:
                    v, obs, detail = fn()
                except Exception as e:                           # always write evidence
                    v, obs, detail = BLIND, f"exception {type(e).__name__}", "test crashed"
                finally:
                    control = cleanup_control_seen()             # positive control: a canary carrying the token must be seen
                    EXTRA["cleanup"] = sweep(tok)                # survivors found by token (detached children included), measured after
                    EXTRA["cleanup"]["control_seen"] = control
                if EXTRA["cleanup"]["remaining"]:
                    v, obs, detail = BLIND, "cleanup_failed", f"{EXTRA['cleanup']['remaining']} process(es) carrying this iteration's token survived TERM+KILL: " + detail
                elif not control:
                    v, obs, detail = BLIND, "cleanup_instrument_blind", "the token scan did not see the control canary carrying this iteration's token: " + detail
                appeared = cwd_project_configs(CWD) if CWD else []     # N5: the F9 ancestor check, re-run after EVERY iteration
                if appeared:
                    EXTRA["project_configs_appeared"] = appeared
                    v, obs, detail = BLIND, "project_config_appeared", "a project config became reachable from the child cwd during this iteration: " + detail
                obs = clean(obs)
                raw = evid / f"{tid}.iter{i}.raw"; raw.write_text(obs + "\n")
                h = hashlib.sha256(obs.encode()).hexdigest()
                if RAW:
                    (evid / f"{tid}.iter{i}.full.txt").write_text(clean("\n".join(RAW)) + "\n")
                its.append({"iter": i, "verdict": v, "obs_sha256": h, "raw": raw.name, "extra": json.loads(json.dumps(EXTRA, default=str))}); verdicts.append(v); hashes.append(h)
                for k, val in EXTRA.items():
                    rec["identity"][k] = val
            if len(set(verdicts)) > 1 or len(set(hashes)) > 1:
                if tid in UNSTABLE_BLIND:
                    v = BLIND; rec["reason"] = "daemon_state_unstable"; detail = "daemon answer changed within the run; observation is not stable evidence: " + detail
                else:
                    v = FAIL; rec["reason"] = "nondeterministic"; detail = "NONDETERMINISTIC across iterations: " + detail
            else:
                v = verdicts[0]
            test_redirects = sorted({r for it in its for r in it["extra"].get("test_redirects", [])})
            if test_redirects:
                rec["live_evidence"] = False
                rec["test_redirects"] = test_redirects
            rec.update(verdict=v, detail=detail, iterations=its, control_needle="passed" if needle else "n/a")
    (evid / f"{tid}.json").write_text(json.dumps(rec, indent=2) + "\n")
    return rec


def selftest():
    bad = []
    for k, f in NEEDLES.items():
        try:
            if not f():
                bad.append(k)
        except Exception:
            bad.append(k)
    print("selftest:", "OK" if not bad else f"FAILED {bad}")
    return 1 if bad else 0


def main():
    if "--selftest" in sys.argv:
        return selftest()
    only = list(dict.fromkeys([x for x in os.environ.get("OC_ONLY", "").split(",") if x] or list(TESTS)))
    unknown = [x for x in only if x not in TESTS]
    badknob = [n for n, v in (("OC_N_ITER", N_ITER), ("OC_TIMEOUT", TIMEOUT if TIMEOUT is not None and TIMEOUT > 0 else None),
                              ("OC_DAEMON_GAP", DAEMON_GAP), ("OC_MCP_BOUND", MCP_BOUND)) if v is None]
    if badknob:
        print(f"REFUSED: non-numeric or out-of-range {badknob} (OC_TIMEOUT>0, OC_DAEMON_GAP finite>=0, OC_MCP_BOUND finite>0)", file=sys.stderr)
        return 4
    empty = [k for k in REFUSE_EMPTY if os.environ.get(k) == ""]
    if empty:
        print(f"REFUSED: empty value for {empty} (no default fallback; unset the knob to use the default)", file=sys.stderr)
        return 4
    if unknown or N_ITER < 3:
        print(f"REFUSED: unknown ids {unknown}" if unknown else f"REFUSED: OC_N_ITER={N_ITER} < 3 (§11.4.50 floor)", file=sys.stderr)
        return 4
    evid = pathlib.Path(os.environ.get("OC_EVID_DIR") or ROOT / "docs/qa/opencode_live" / datetime.datetime.now(datetime.UTC).strftime("%Y%m%dT%H%M%SZ"))
    global CWD
    CWD = make_private_cwd()                         # private, empty working dir for every child (class A: no project config)
    try:
        projcfg = cwd_project_configs(CWD)
        if projcfg:                                   # F9: refuse, never execute a binary that may load an ancestor project config
            print(f"REFUSED: project config reachable from the child working directory: {projcfg}", file=sys.stderr)
            return 4
        evid.mkdir(parents=True, exist_ok=True)
        return _main(only, evid)
    finally:
        if pathlib.Path(CWD).name.startswith("ocm-cwd.") and len(pathlib.Path(CWD).parts) >= 3:
            shutil.rmtree(CWD, ignore_errors=True)


def _main(only, evid):
    new_run_token()
    ident, ctx = bin_ident(), run_context(work_dir=CWD)
    ctx["startup_cleanup"] = startup_cleanup()
    recs = [execute(t, evid, dict(ident), ctx) for t in only]
    (evid / "summary.json").write_text(json.dumps({"verdicts": {r["id"]: r["verdict"] for r in recs}, "run": ctx}, indent=2) + "\n")
    with open(evid / "SHA256SUMS", "w") as f:
        for p in sorted(evid.iterdir()):
            if p.name != "SHA256SUMS":
                f.write(f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n")
    if not ctx["live_evidence"]:
        print(f"NOTE: target-redirecting overrides {ctx['target_redirects']} => live_evidence=false (not live evidence)")
    for r in recs:
        print(f"{r['id']:7} {r['verdict']:14} {r.get('reason') or r.get('detail', '')[:90]}")
    vs = {r["verdict"] for r in recs}
    return 1 if FAIL in vs else 2 if BLIND in vs else 3 if not vs - {SKIP} else 0


if __name__ == "__main__":
    sys.exit(main())
