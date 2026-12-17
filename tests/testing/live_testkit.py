"""Shared hermetic test kit for the live-window harness tests (UNIT / GATE-LOGIC evidence only, §11.4.289(C)(2)).

* `window_config()` writes a HERMETIC window config outside the repository: the evidence base (and so the window
  ledger) is a temp directory, provider endpoints are loopback literals, approved ids are fixture ids. It is only
  honoured with --hermetic-test / LM_HERMETIC_TEST=1.
* `PathJail` builds a PATH that contains ONLY a canary under the name of every real agent CLI and of curl, plus
  links to the few system tools the code legitimately needs. If any code path executes a real binary by name
  instead of the fixture it was given, it reaches the canary, which records the call and exits 97 (F14). Every
  test asserts the canary file stays empty.
* `Listener` is a loopback listener the fake agent connects to, so the connection sampler has something real to see.
Nothing here contacts the network, reads a real agent config or credential, or sets HOME.
"""
from __future__ import annotations
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import hashlib
import json
import os
import pathlib
import shutil
import socket
import sys
import threading

REPO = pathlib.Path(__file__).resolve().parents[2]
FIXTURES = REPO / "tests/testing/fixtures"
FAKE_AGENT = FIXTURES / "fake_agent_cli.py"
FAKE_CURL = FIXTURES / "fake_curl.py"
CANARY = FIXTURES / "path_canary.sh"
REAL_NAMES = ("pi", "opencode", "kimi", "claude", "claude1", "claude2", "claude3", "claude4", "claude5", "curl",
              "timedatectl")
SYSTEM_TOOLS = ("git", "sh", "bash", "env", "cat", "grep", "sed", "awk", "tr", "printf", "basename", "dirname")
IN_WINDOW = "2026-12-08T21:00:00Z"
WINDOW_END = "2026-12-08T23:50:00+00:00"


def sha256(path) -> str:
    return hashlib.sha256(pathlib.Path(path).read_bytes()).hexdigest()


def pinned_binaries(pin_agent: bool = True, attest_python: bool = True) -> dict:
    """agent_binaries for a HERMETIC config: the fake agent's sha256 pinned and the interpreter that holds its socket
    (this Python, via the jail's python3 link) attested. In hermetic mode the binary PATH comes from LH_<AGENT>_BIN
    (confined to the fixture root); only the pins and attested executables are taken from here."""
    py = os.path.realpath(sys.executable)
    ent = {"path": None, "sha256": sha256(FAKE_AGENT) if pin_agent else None,
           "attested_exes": [{"path": py, "sha256": sha256(py)}] if attest_python else []}
    return {a: dict(ent) for a in ("pi", "opencode", "kimi", "claude")}


def window_config(td: pathlib.Path, **over) -> pathlib.Path:
    d = {
        "window_id": "hermetic-test-window",
        "start_utc": "2026-12-08T19:50:00+00:00", "end_utc": WINDOW_END,
        "cap_usd": 20.0, "evidence_base": str(td / "evidence"),
        "agent_caps_usd": {"pi": 4.0, "opencode": 4.0, "kimi": 6.0, "claude": 4.0},
        "agent_max_calls": {"pi": 3, "opencode": 3, "kimi": 1, "claude": 3},
        "approved_models": {"pi": ["fake-model-flash"], "opencode": ["fake-model-flash"],
                            "kimi": ["kimi-for-coding-highspeed"], "claude": ["claude-haiku-4-5"]},
        "allowed_providers": {"pi": ["fakeprov"], "opencode": ["fakeprov"], "kimi": ["kimi"], "claude": ["anthropic"]},
        "provider_endpoints": {"fakeprov": ["127.0.0.1"], "kimi": ["127.0.0.1"], "anthropic": ["127.0.0.1"],
                               "elsewhere": ["127.0.0.2"]},
        "registered_proxies_sha256": [],
        "agent_binaries": pinned_binaries(),
        "child_path": [str(td / "jail_bin")],
        "child_credential_env": {"pi": [], "opencode": [], "kimi": [], "claude": []},
        "anchor_dir": str(td / "anchors"),
    }
    for k, v in over.items():
        if isinstance(v, dict) and isinstance(d.get(k), dict):
            d[k] = dict(d[k], **v)
        else:
            d[k] = v
    p = td / "window.json"
    p.write_text(json.dumps(d, indent=1))
    return p


class PathJail:
    def __init__(self, td: pathlib.Path):
        self.dir = td / "jail_bin"
        self.dir.mkdir()
        self.canary_file = td / "canary_calls.txt"
        for n in REAL_NAMES:
            (self.dir / n).symlink_to(CANARY)
        for n in SYSTEM_TOOLS:
            w = shutil.which(n, path="/usr/bin:/bin")
            if w:
                (self.dir / n).symlink_to(w)
        (self.dir / "python3").symlink_to(sys.executable)

    def env(self) -> dict:
        return {"PATH": str(self.dir), "LIVE_CANARY_FILE": str(self.canary_file)}

    def calls(self) -> str:
        return self.canary_file.read_text() if self.canary_file.exists() else ""


class Listener:
    def __init__(self, host="127.0.0.1"):
        self.s = socket.socket()
        self.s.bind((host, 0))
        self.s.listen(16)
        self.port = self.s.getsockname()[1]
        self.conns = []
        threading.Thread(target=self._loop, daemon=True).start()

    def _loop(self):
        while True:
            try:
                self.conns.append(self.s.accept()[0])
            except OSError:
                return

    def close(self):
        """P11: closes the listening socket AND every accepted connection (none is left to leak into a later test)."""
        self.s.close()
        for c in self.conns:
            try:
                c.close()
            except OSError:
                pass
        self.conns = []


def free_port() -> int:
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    p = s.getsockname()[1]
    s.close()
    return p


def base_env(extra: dict) -> dict:
    """A minimal environment: nothing of the caller's agent/credential variables is inherited."""
    keep = ("LANG", "LC_ALL", "TMPDIR", "HOME", "USER", "LOGNAME", "TERM")
    e = {k: os.environ[k] for k in keep if k in os.environ}
    e.update(extra)
    return e
