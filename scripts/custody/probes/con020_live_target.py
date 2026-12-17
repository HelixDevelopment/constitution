#!/usr/bin/env python3
"""con020_live_target.py — the LIVE deployment target for the CON-020 runtime probe.

Purpose
    A §11.4.289(D) live target: a real, long-lived process that owns a deployment
    root, INSTALLS an artifact into it on request, and answers a query about what
    it currently has installed. The CON-020 custody pair is recorded at the
    `runtime` evidence class by asking THIS process — at run time, from the
    running target — for its own identity and for the fingerprint of the artifact
    it has deployed, and then running the guard through the command the target
    returned. The class is therefore derived from what a live target reported, not
    from a flag a caller passed (§11.4.226(2)).

    It answers exactly the three `key=value` lines the custody harness reads
    (scripts/custody/record_custody_pairs.sh, `--runtime-probe`):
        target=<this process's identity, read at answer time>
        fingerprint=<sha256 of the artifact installed in the deployment root>
        guard_cmd=<command that runs the guard against that installed artifact>

Usage
    con020_live_target.py --root <deploy-root> --repo <repo-root> [--socket <path>]
                          [--idle-timeout <seconds>]
    Then, from a client on that socket, one line per request:
        deploy git:<rev>:<repo-relative-path>
        deploy file:<absolute-or-repo-relative-path>
        identity                     (report without redeploying)
        stop                         (shut down, removing the socket)
    `--stop` on the command line asks the target at --socket to stop.

Inputs
    --root           the deployment root (created if absent); holds
                     adapters/generic/label-agent-run.sh, adapters/lib/adapter_lib.sh,
                     target.sock, target.log and target.identity
    --repo           the repository the `git:` deploy specs read from
    --socket         socket path (default <root>/target.sock)
    --idle-timeout   exit after this many seconds with no request (default 300), so
                     a forgotten target never lingers; 0 disables it
    --guard          the guard the reported guard_cmd runs (default: the repository's
                     scripts/label-sync/adapters/tests/test_pretrap_window_live.sh)

Outputs
    on the socket   `target=`, `fingerprint=`, `guard_cmd=` (and a `status=` line on
                    a refused request)
    target.identity the same fields, persisted for audit
    target.log      the target's own log lines

Exit
    0 clean stop | 2 usage/environment error

Side-effects
    writes only inside --root; removes its socket on exit. It never deletes the
    deployment root (§11.4.287: no unguarded recursive delete lives here).

Honest boundary (§11.4.6)
    This target proves that a live process was ASKED, at run time, what it had
    deployed, and that the fingerprint the pair records was the one that process
    read from its own deployment. It does NOT prove the artifact correct — the
    guard does that — and a target that lied about its deployment would be a
    forged instrument (§11.4.273), which no harness can distinguish from a lying
    guard. The `target` field is deliberately built from facts the process can
    read about itself (pid, its own executable path and content hash, the host and
    the boot id from /proc, and the deployment root it owns).

Classification: universal (§11.4.17) — the deployment layout and the guard path
are parameters, not literals baked into the mechanism.
"""

from __future__ import annotations
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import argparse
import hashlib
import os
import socket
import stat
import subprocess
import sys

ARTIFACT_REL = os.path.join("adapters", "generic", "label-agent-run.sh")
LIB_REL = os.path.join("adapters", "lib", "adapter_lib.sh")
# The stub library holds the wrapper's pre-trap window open so the guard's signal
# lands deterministically before the real dispositions exist. It is a FIXTURE: the
# artifact itself is deployed byte-identically and its hash is what gets reported.
LIB_FIXTURE = "#!/usr/bin/env bash\nsleep 0.6\nal_init() { return 1; }\n"


def sha256_file(path: str) -> str:
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def read_first(path: str) -> str:
    try:
        with open(path, encoding="utf-8") as handle:
            return handle.read().strip()
    except OSError:
        return ""


class Target:
    def __init__(self, root: str, repo: str, guard: str, socket_path: str) -> None:
        self.root = os.path.abspath(root)
        self.repo = os.path.abspath(repo)
        self.guard = os.path.abspath(guard)
        self.socket_path = socket_path
        self.artifact = os.path.join(self.root, ARTIFACT_REL)
        self.lib = os.path.join(self.root, LIB_REL)

    # ── the deployment ─────────────────────────────────────────────────────
    def _resolve_source(self, spec: str) -> tuple[bytes, str]:
        """Return (bytes, human description) for a deploy spec."""
        if spec.startswith("git:"):
            rest = spec[len("git:") :]
            rev, _, rel = rest.partition(":")
            if not rev or not rel:
                raise ValueError(f"git: spec needs git:<rev>:<path>, got {spec!r}")
            completed = subprocess.run(
                ["git", "-C", self.repo, "show", f"{rev}:{rel}"],
                capture_output=True,
                check=False,
            )
            if completed.returncode != 0:
                stderr = completed.stderr.decode("utf-8", "replace").strip()
                raise ValueError(
                    f"git show {rev}:{rel} failed (rc {completed.returncode}): {stderr}"
                )
            return completed.stdout, f"git:{rev}:{rel}"
        if spec.startswith("file:"):
            path = spec[len("file:") :]
            path = path if os.path.isabs(path) else os.path.join(self.repo, path)
            with open(path, "rb") as handle:
                return handle.read(), f"file:{path}"
        raise ValueError(
            f"unknown deploy spec {spec!r} (want git:<rev>:<path> or file:<path>)"
        )

    def deploy(self, spec: str) -> str:
        blob, described = self._resolve_source(spec)
        os.makedirs(os.path.dirname(self.artifact), exist_ok=True)
        os.makedirs(os.path.dirname(self.lib), exist_ok=True)
        incoming = f"{self.artifact}.incoming"
        with open(incoming, "wb") as handle:
            handle.write(blob)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(incoming, self.artifact)
        os.chmod(
            self.artifact,
            os.stat(self.artifact).st_mode | stat.S_IXUSR | stat.S_IXGRP,
        )
        if not os.path.isfile(self.lib):
            with open(self.lib, "w", encoding="utf-8") as handle:
                handle.write(LIB_FIXTURE)
        return described

    # ── the report: every field is read from the live target at answer time ──
    def identity(self) -> str:
        exe_path = sys.executable
        if os.path.exists("/proc/self/exe"):
            exe_path = os.readlink("/proc/self/exe")
        try:
            exe_sha = sha256_file(exe_path)
        except OSError:
            try:
                exe_sha = sha256_file(os.path.abspath(__file__))
            except OSError:
                exe_sha = "unreadable"
        host = read_first("/proc/sys/kernel/hostname") or os.uname().nodename
        boot = read_first("/proc/sys/kernel/random/boot_id") or "unknown"
        return " ".join(
            [
                f"host={host}",
                f"boot={boot}",
                f"pid={os.getpid()}",
                f"exe={exe_path}",
                f"exe_sha256={exe_sha}",
                f"deploy_root={self.root}",
                f"artifact={self.artifact}",
            ]
        )

    def report(self) -> str:
        """The full answer: identity, installed-artifact fingerprint, guard command.

        `identity` reports the target's identity ALONE and never depends on an
        artifact being installed, so a client can ask "are you there?" before the
        first deployment — a liveness check that required a deployment would make
        a freshly started target look dead.
        """
        if not os.path.isfile(self.artifact):
            return f"target={self.identity()}\nstatus=no-artifact-deployed\n"
        fingerprint = sha256_file(self.artifact)
        guard_cmd = f"bash {self.guard} --artifact {self.artifact}"
        lines = [
            f"target={self.identity()}",
            f"fingerprint={fingerprint}",
            f"guard_cmd={guard_cmd}",
        ]
        body = "\n".join(lines) + "\n"
        with open(
            os.path.join(self.root, "target.identity"), "w", encoding="utf-8"
        ) as handle:
            handle.write(body)
        return body

    # ── the wire ───────────────────────────────────────────────────────────
    def handle(self, request: str) -> str:
        request = request.strip()
        if not request:
            return "status=empty-request\n"
        if request == "identity":
            return f"target={self.identity()}\n"
        if request.startswith("deploy "):
            spec = request[len("deploy ") :].strip()
            try:
                described = self.deploy(spec)
            except (ValueError, OSError) as exc:
                reason = str(exc).replace("\n", " ")
                return f"status=deploy-refused reason={reason}\n"
            return f"deployed={described}\n{self.report()}"
        return "status=unknown-request\n"


def serve(target: Target, idle_timeout: float) -> int:
    path = target.socket_path
    parent = os.path.dirname(path)
    if parent:
        os.makedirs(parent, exist_ok=True)
    if os.path.exists(path):
        os.unlink(path)
    server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    server.bind(path)
    os.chmod(path, 0o600)
    server.listen(8)
    server.settimeout(idle_timeout if idle_timeout > 0 else None)
    print(
        f"target: listening on {path} (pid {os.getpid()}, root {target.root})",
        file=sys.stderr,
        flush=True,
    )
    try:
        while True:
            try:
                conn, _ = server.accept()
            except TimeoutError:
                print("target: idle timeout, exiting", file=sys.stderr, flush=True)
                return 0
            with conn:
                payload = b""
                while not payload.endswith(b"\n") and len(payload) < 65536:
                    chunk = conn.recv(4096)
                    if not chunk:
                        break
                    payload += chunk
                request_text = payload.decode("utf-8", "replace").strip()
                if request_text == "stop":
                    conn.sendall(b"status=stopping\n")
                    print("target: stop requested", file=sys.stderr, flush=True)
                    return 0
                conn.sendall(target.handle(request_text).encode())
    finally:
        server.close()
        try:
            os.unlink(path)
        except OSError:
            pass


def request(socket_path: str, line: str, timeout: float = 30.0) -> str:
    client = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    client.settimeout(timeout)
    client.connect(socket_path)
    try:
        client.sendall(f"{line}\n".encode())
        chunks = []
        while True:
            chunk = client.recv(4096)
            if not chunk:
                break
            chunks.append(chunk)
        return b"".join(chunks).decode("utf-8", "replace")
    finally:
        client.close()


def main(argv: list[str]) -> int:
    here = os.path.dirname(os.path.abspath(__file__))
    repo_default = os.path.abspath(os.path.join(here, "..", "..", ".."))
    parser = argparse.ArgumentParser(add_help=True)
    parser.add_argument("--root", required=True)
    parser.add_argument("--repo", default=repo_default)
    parser.add_argument("--socket", default="")
    parser.add_argument("--guard", default="")
    parser.add_argument("--idle-timeout", type=float, default=300.0)
    parser.add_argument("--stop", action="store_true")
    args = parser.parse_args(argv)

    socket_path = args.socket or os.path.join(os.path.abspath(args.root), "target.sock")
    guard = args.guard or os.path.join(
        args.repo,
        "scripts",
        "label-sync",
        "adapters",
        "tests",
        "test_pretrap_window_live.sh",
    )

    if args.stop:
        try:
            print(request(socket_path, "stop"), end="")
        except OSError as exc:
            print(f"status=not-running reason={exc}", end="")
        return 0

    if not os.path.isfile(guard):
        print(
            f"con020_live_target: the guard to report is absent: {guard}",
            file=sys.stderr,
        )
        return 2
    os.makedirs(os.path.abspath(args.root), exist_ok=True)
    target = Target(args.root, args.repo, guard, socket_path)
    return serve(target, args.idle_timeout)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
