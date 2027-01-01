#!/usr/bin/env python3
"""live_artifact_target.py — a LIVE deployment target for custody runtime probes.

Purpose
    The CON-020 target (con020_live_target.py) proved the pattern: a real,
    long-lived process owns a deployment root, INSTALLS an artifact into it on
    request, and answers a query about what it currently has installed. This file
    is that SAME pattern, generalised so more than one item can be recorded at the
    `runtime` evidence class without a parallel mechanism: same wire protocol, same
    three answer fields, same deployment-root semantics. What differs per item is
    data passed on the command line (where to install, which support tree to
    mirror, what command runs the guard), never the mechanism (§11.4.17).

    It answers exactly the three key=value lines the custody harness reads
    (scripts/custody/record_custody_pairs.sh, `--runtime-probe`):
        target=<this process's identity, read at answer time>
        fingerprint=<sha256 of the artifact installed in the deployment root>
        guard_cmd=<command that runs the guard against that installed artifact>

    The identity is built from facts the process can read about itself at answer
    time (pid, its own executable path and content hash, host and boot id from
    /proc, the deployment root it owns) plus, when declared, the identity of the
    real interpreter/shell whose behaviour the defect lives in (`shell=`,
    `shell_sha256=`) and the live soft process limit it has capped itself to
    (`nproc_soft=`, read from its own /proc/self/limits). §11.4.289(D) requires
    exactly this: the identity of what actually answered.

    `--nproc-soft N` is what makes the target substantive for a defect whose
    signal is a live resource limit: the target lowers its OWN soft RLIMIT_NPROC
    to N, so every shell it forks inherits a REAL, capped process tree. The guard
    then reads a genuine kernel value, not a fixture.

Usage
    live_artifact_target.py --root <deploy-root> --repo <repo-root>
                            --artifact-rel <repo-relative install path>
                            [--socket <path>] [--idle-timeout <seconds>]
                            [--mirror <repo-relative-dir>[:<root-relative-dir>]]…
                            [--guard-template "<cmd with {artifact}>"]
                            [--nproc-soft <N>] [--shell <path>]
    Then, from a client on that socket, one line per request:
        deploy git:<rev>:<repo-relative-path>
        deploy file:<absolute-or-repo-relative-path>
    Either spec may name a DIRECTORY (CON-252's image directory): the whole tree
    is deployed and its fingerprint is scripts/custody/tree_fingerprint.py's
    content hash (sorted paths + file contents; never mtimes or modes).
        identity                     (report without redeploying)
        stop                         (shut down, removing the socket)
    `--stop` on the command line asks the target at --socket to stop.

Outputs
    on the socket   `target=`, `fingerprint=`, `guard_cmd=` (and `status=` on a
                    refused request)
    target.identity the same fields, persisted for audit (identity also carries
                    script_sha256, the content hash of this very file)
    target.log      the target's own log lines

Exit
    0 clean stop | 2 usage/environment error

Side-effects
    writes only inside --root; removes its socket on exit. It never deletes the
    deployment root (§11.4.287: no unguarded recursive delete lives here).
    Containment is judged on RESOLVED paths. Every write, rename and delete of a
    deploy goes through one of three helpers: _within_root (the parent of the
    path is passed through realpath and must sit strictly under realpath(--root),
    the last component is not followed), _remove_inside_root (delete) and
    _write_file (unlink any existing entry at the name, then create it
    O_EXCL|O_NOFOLLOW, so a planted symlink or hard link is replaced, never
    written through). A refused path answers status=deploy-refused and leaves the
    outside tree untouched. target.identity is written to a temp file and moved
    into place with os.replace, so a planted link there is replaced, not
    followed. An install path that is empty, `.`, absolute or holds `..` is
    refused with its own reason. The deployment root itself is the one directory
    that may be created by a --mirror deploy (a missing --root is made, nothing
    above it is touched); a mirrored file keeps its source mode, and a mirror
    source entry that is not a regular file (a FIFO, a device) is refused at once.
    Residual risk (honest): the check and the operation are separate system
    calls, so a symlink swapped in by another process with write access to the
    root between them is not excluded (only the final file create is atomic via
    O_EXCL|O_NOFOLLOW). The socket path is an operator-supplied argument and is
    not contained by --root. Loading tree_fingerprint.py writes no __pycache__
    (bytecode is disabled for that import).

Honest boundary (§11.4.6)
    This target proves that a live process was ASKED, at run time, what it had
    deployed, what interpreter/shell identity it carries and what live limit it
    runs under, and that the fingerprint the pair records is the one that process
    read from its own deployment. It does NOT prove the artifact correct — the
    guard does that — and a target that lied would be a forged instrument
    (§11.4.273), which no harness can distinguish from a lying guard.

Classification: universal (§11.4.17) — the install path, the mirrored support
tree, the guard command and the limit are parameters, not literals baked in.
"""

from __future__ import annotations
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import argparse
import hashlib
import importlib.util
import os
import shutil
import socket
import stat
import subprocess
import sys

DEFAULT_GUARD_TEMPLATE = "sh {artifact}"


def _load_tree_fingerprint():
    """The ONE directory fingerprint, loaded by path (this file runs under -I)."""
    path = os.path.join(
        os.path.dirname(os.path.abspath(__file__)), os.pardir, "tree_fingerprint.py"
    )
    spec = importlib.util.spec_from_file_location("custody_tree_fingerprint", path)
    if spec is None or spec.loader is None:
        raise ImportError("cannot load tree_fingerprint.py from %s" % path)
    module = importlib.util.module_from_spec(spec)
    # never write a __pycache__ next to the module (the Side-effects promise)
    previous = sys.dont_write_bytecode
    sys.dont_write_bytecode = True
    try:
        spec.loader.exec_module(module)
    finally:
        sys.dont_write_bytecode = previous
    return module


def sha256_file(path: str) -> str:
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def read_first(path: str) -> str:
    try:
        with open(path, encoding="utf-8") as handle:
            return handle.readline().strip()
    except OSError:
        return ""


def live_nproc_soft() -> str:
    """The soft 'Max processes' value THIS process is actually capped at."""
    try:
        with open("/proc/self/limits", encoding="utf-8") as handle:
            for line in handle:
                if line.startswith("Max processes"):
                    fields = line.split()
                    if len(fields) >= 4:
                        return fields[2]
    except OSError:
        pass
    return "unreadable"


def check_artifact_rel(rel: str) -> None:
    """An install path that names the root itself (empty, `.`), leaves it
    (`..`, absolute) or carries a `..` component is refused up front with its
    own reason, never left to a rename errno."""
    norm = os.path.normpath(rel) if rel else ""
    if not rel or norm == "." or os.path.isabs(rel) or ".." in rel.split("/"):
        raise ValueError(
            f"refusing artifact path {rel!r}: it must be a path strictly below --root"
        )


class Target:
    def __init__(
        self,
        root: str,
        repo: str,
        artifact_rel: str,
        guard_template: str,
        mirrors: list[tuple[str, str]],
        shell: str,
        socket_path: str,
    ) -> None:
        self.root = os.path.abspath(root)
        # the resolved root: every containment check compares RESOLVED paths, so
        # a symlinked parent inside the root cannot point a write or a delete out
        self.real_root = os.path.realpath(self.root)
        self.repo = os.path.abspath(repo) if repo else ""
        self.artifact_rel = artifact_rel
        self.guard_template = guard_template
        self.mirrors = mirrors
        self.shell = os.path.abspath(shell) if shell else ""
        self.socket_path = socket_path
        self.artifact = os.path.join(self.root, artifact_rel)

    # ── the deployment ─────────────────────────────────────────────────────
    def _git_tree_files(self, rev: str, rel: str) -> dict[str, bytes]:
        """The regular files of the git tree `rev:rel`, read blob by blob."""
        listing = subprocess.run(
            ["git", "-C", self.repo, "ls-tree", "-r", "-z", f"{rev}:{rel}"],
            capture_output=True,
            check=False,
        )
        if listing.returncode != 0:
            stderr = listing.stderr.decode("utf-8", "replace").strip()
            raise ValueError(f"git ls-tree {rev}:{rel} failed (rc {listing.returncode}): {stderr}")
        files: dict[str, bytes] = {}
        for record in listing.stdout.split(b"\0"):
            if not record:
                continue
            meta, _, path = record.partition(b"\t")
            mode, kind, sha = meta.decode("ascii").split(" ")
            if kind != "blob" or mode not in ("100644", "100755"):
                raise ValueError(f"{rev}:{rel} holds a non-regular entry ({mode} {kind}): {path!r}")
            blob = subprocess.run(
                ["git", "-C", self.repo, "cat-file", "blob", sha],
                capture_output=True,
                check=False,
            )
            if blob.returncode != 0:
                raise ValueError(f"git cat-file blob {sha} failed (rc {blob.returncode})")
            files[path.decode("utf-8")] = blob.stdout
        if not files:
            raise ValueError(f"{rev}:{rel} is an empty tree")
        return files

    def _dir_files(self, path: str) -> dict[str, bytes]:
        files: dict[str, bytes] = {}

        def walk_failed(exc: OSError) -> None:
            raise ValueError(f"unreadable directory {exc.filename}: {exc}") from exc

        for dirpath, dirnames, filenames in os.walk(path, followlinks=False, onerror=walk_failed):
            for name in list(dirnames) + list(filenames):
                if os.path.islink(os.path.join(dirpath, name)):
                    raise ValueError(f"symlink inside {path}: {name}")
            for name in filenames:
                full = os.path.join(dirpath, name)
                if not stat.S_ISREG(os.lstat(full).st_mode):
                    raise ValueError(f"not a regular file inside {path}: {name}")
                with open(full, "rb") as handle:
                    files[os.path.relpath(full, path).replace(os.sep, "/")] = handle.read()
        if not files:
            raise ValueError(f"{path} is an empty directory")
        return files

    def _resolve_source(self, spec: str) -> tuple[bytes | dict[str, bytes], str]:
        if spec.startswith("git:"):
            rest = spec[len("git:") :]
            rev, _, rel = rest.partition(":")
            if not rev or not rel:
                raise ValueError(f"git: spec needs git:<rev>:<path>, got {spec!r}")
            kind = subprocess.run(
                ["git", "-C", self.repo, "cat-file", "-t", f"{rev}:{rel}"],
                capture_output=True,
                check=False,
            )
            if kind.returncode == 0 and kind.stdout.strip() == b"tree":
                return self._git_tree_files(rev, rel), f"git:{rev}:{rel}"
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
            if os.path.isdir(path):
                return self._dir_files(path), f"file:{path}"
            if not os.path.isfile(path):
                raise ValueError(f"not a regular file or directory: {path}")
            with open(path, "rb") as handle:
                return handle.read(), f"file:{path}"
        raise ValueError(
            f"unknown deploy spec {spec!r} (want git:<rev>:<path> or file:<path>)"
        )

    def _mirror_support_tree(self) -> None:
        """Copy the declared support trees so the artifact runs as it does in place.

        A deployed script resolves its library through its own location, so the
        support tree must travel with it. This copies (never symlinks) so the
        target owns a self-contained deployment root. Every destination
        directory is created or checked by _make_real_dirs (a symlink or a
        file sitting where a directory goes is REFUSED; the parent is resolved
        and must be inside --root); every file goes through the one write
        helper (unlink first, then an exclusive no-follow create), so neither a
        planted symlink nor a hard link in the destination can redirect a write
        outside --root.
        """
        for src_rel, dst_rel in self.mirrors:
            src = os.path.join(self.repo, src_rel)
            dst = os.path.join(self.root, dst_rel)
            if not os.path.isdir(src):
                raise ValueError(f"mirror source is not a directory: {src}")
            self._make_real_dirs(dst)
            for dirpath, dirnames, filenames in os.walk(src, followlinks=True):
                rel = os.path.relpath(dirpath, src)
                out_dir = dst if rel == "." else os.path.join(dst, rel)
                self._make_real_dirs(out_dir)
                for name in filenames:
                    source_file = os.path.join(dirpath, name)
                    if not stat.S_ISREG(os.stat(source_file).st_mode):
                        raise ValueError(f"mirror source is not a regular file: {source_file}")
                    with open(source_file, "rb") as handle:
                        data = handle.read()
                    self._write_file(
                        os.path.join(out_dir, name),
                        data,
                        exact_mode=stat.S_IMODE(os.stat(source_file).st_mode),
                    )

    def _is_inside(self, real: str) -> bool:
        """True when the RESOLVED path `real` lies strictly under the resolved
        deployment root. The separator is part of the test, so a sibling such as
        `<root>-evil` never counts as inside."""
        return real.startswith(self.real_root + os.sep)

    def _make_real_dirs(self, path: str) -> None:
        """Create `path` (and missing parents) as real directories, each one
        containment-checked and lstat-checked; an existing non-directory is refused."""
        if os.path.join(os.path.realpath(os.path.dirname(path)), os.path.basename(path)) == self.real_root:
            # the deployment root itself (reached by recursing up from a mirror
            # destination, or as a mirror destination): it is the one directory
            # that is not "strictly inside" itself. It is the operator's own
            # --root, already resolved once in __init__; creating it is safe and
            # nothing above it is ever created or touched.
            os.makedirs(self.real_root, exist_ok=True)
            return
        real = self._within_root(path)
        if os.path.lexists(real):
            if os.path.islink(real) or not os.path.isdir(real):
                raise ValueError(f"refusing a non-directory where a directory goes: {real}")
            return
        self._make_real_dirs(os.path.dirname(real))
        os.mkdir(real)

    def _write_file(
        self,
        path: str,
        data: bytes,
        exact_mode: int | None = None,
        add_mode: int = 0,
    ) -> None:
        """THE one way this target writes a file. The parent is resolved and must
        sit under the resolved root; an existing entry at the name (a regular
        file, a hard link, a symlink) is UNLINKED first, so a link is never
        written through; the new file is created O_EXCL|O_NOFOLLOW, so a name
        that reappears as a symlink between the unlink and the create makes the
        create fail instead of following it."""
        real = self._within_root(path)
        if os.path.lexists(real):
            if os.path.isdir(real) and not os.path.islink(real):
                raise ValueError(f"refusing to write a file over a directory: {real}")
            os.unlink(real)
        flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0)
        fd = os.open(real, flags, 0o666)
        try:
            if exact_mode is not None:
                os.fchmod(fd, exact_mode)
            elif add_mode:
                os.fchmod(fd, stat.S_IMODE(os.fstat(fd).st_mode) | add_mode)
            with os.fdopen(fd, "wb", closefd=False) as handle:
                handle.write(data)
                handle.flush()
                os.fsync(fd)
        finally:
            os.close(fd)

    def _within_root(self, path: str) -> str:
        """Return `path` with its PARENT resolved (symlinks followed), after
        refusing any path that is not strictly inside the RESOLVED deployment
        root. The last component is not followed: a symlink leaf is removed as
        a link, never through. Every caller uses the RETURNED path."""
        real = os.path.join(os.path.realpath(os.path.dirname(path)), os.path.basename(path))
        if not self._is_inside(real):
            raise ValueError(f"refusing to touch a path outside the deployment root: {real}")
        return real

    def _remove_inside_root(self, path: str) -> None:
        """Delete `path` (a directory tree, a file or a link) only after
        re-resolving it against the deployment root at the moment of the delete."""
        real = self._within_root(path)
        if os.path.isdir(real) and not os.path.islink(real):
            shutil.rmtree(real)
        elif os.path.lexists(real):
            os.unlink(real)

    def _deploy_tree(self, files: dict[str, bytes]) -> None:
        target = self._within_root(self.artifact)
        incoming = self._within_root(target + ".incoming")
        retired = self._within_root(target + ".retired")
        for stale in (incoming, retired):
            self._remove_inside_root(stale)
        os.makedirs(os.path.dirname(incoming), exist_ok=True)
        os.mkdir(incoming)
        for rel, data in files.items():
            dest = os.path.normpath(os.path.join(incoming, rel))
            if not dest.startswith(incoming + os.sep):
                raise ValueError(f"tree entry escapes the deployment: {rel!r}")
            self._make_real_dirs(os.path.dirname(dest))
            self._write_file(dest, data)
        # the incoming tree must itself be fingerprintable before it goes live
        _load_tree_fingerprint().tree_fingerprint(incoming)
        if os.path.lexists(target):
            os.rename(self._within_root(target), retired)
        os.rename(self._within_root(incoming), self._within_root(target))
        self._remove_inside_root(retired)

    def deploy(self, spec: str) -> str:
        check_artifact_rel(self.artifact_rel)
        blob, described = self._resolve_source(spec)
        self._mirror_support_tree()
        if isinstance(blob, dict):
            self._deploy_tree(blob)
            return described
        artifact = self._within_root(self.artifact)
        incoming = self._within_root(artifact + ".incoming")
        os.makedirs(os.path.dirname(artifact), exist_ok=True)
        self._remove_inside_root(incoming)  # a planted symlink / hard link / directory goes first
        try:
            self._write_file(incoming, blob, add_mode=stat.S_IXUSR | stat.S_IXGRP)
            os.replace(incoming, self._within_root(artifact))
        except (OSError, ValueError):
            # a refused swap (for example a directory sitting where the file goes)
            # must not leave its half-written sibling behind
            self._remove_inside_root(incoming)
            raise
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
        try:
            script_sha = sha256_file(os.path.abspath(__file__))
        except OSError:
            script_sha = "unreadable"
        host = read_first("/proc/sys/kernel/hostname") or os.uname().nodename
        boot = read_first("/proc/sys/kernel/random/boot_id") or "unknown"
        fields = [
            f"host={host}",
            f"boot={boot}",
            f"pid={os.getpid()}",
            f"exe={exe_path}",
            f"exe_sha256={exe_sha}",
            f"script_sha256={script_sha}",
            f"deploy_root={self.root}",
            f"artifact={self.artifact}",
            f"nproc_soft={live_nproc_soft()}",
        ]
        if self.shell:
            resolved = os.path.realpath(self.shell)
            try:
                shell_sha = sha256_file(resolved)
            except OSError:
                shell_sha = "unreadable"
            fields.append(f"shell={resolved}")
            fields.append(f"shell_sha256={shell_sha}")
        return " ".join(fields)

    def report(self) -> str:
        if os.path.isdir(self.artifact) and not os.path.islink(self.artifact):
            try:
                fingerprint = _load_tree_fingerprint().tree_fingerprint(self.artifact)
            except ValueError as exc:
                reason = str(exc).replace("\n", " ")
                return f"target={self.identity()}\nstatus=tree-unfingerprintable reason={reason}\n"
        elif os.path.isfile(self.artifact):
            fingerprint = sha256_file(self.artifact)
        else:
            return f"target={self.identity()}\nstatus=no-artifact-deployed\n"
        guard_cmd = self.guard_template.format(artifact=self.artifact)
        lines = [
            f"target={self.identity()}",
            f"fingerprint={fingerprint}",
            f"guard_cmd={guard_cmd}",
        ]
        body = "\n".join(lines) + "\n"
        identity_path = os.path.join(self.root, "target.identity")
        temp_path = identity_path + ".tmp"
        try:
            self._write_file(temp_path, body.encode("utf-8"))
            os.replace(temp_path, self._within_root(identity_path))
        except (OSError, ValueError) as exc:
            self._remove_inside_root(temp_path)
            reason = str(exc).replace("\n", " ")
            return f"target={self.identity()}\nstatus=identity-write-refused reason={reason}\n"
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


def request(socket_path: str, line: str, timeout: float = 600.0) -> str:
    client = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    client.settimeout(timeout)
    client.connect(socket_path)
    try:
        client.sendall((line + "\n").encode())
        chunks = []
        while True:
            chunk = client.recv(65536)
            if not chunk:
                break
            chunks.append(chunk)
    finally:
        client.close()
    return b"".join(chunks).decode("utf-8", "replace")


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(add_help=True)
    parser.add_argument("--root", required=True)
    parser.add_argument("--repo", default="")
    parser.add_argument("--artifact-rel", required=True)
    parser.add_argument("--socket", default="")
    parser.add_argument("--idle-timeout", type=float, default=300.0)
    parser.add_argument("--mirror", action="append", default=[])
    parser.add_argument("--guard", default="")
    parser.add_argument("--guard-template", default="")
    parser.add_argument("--nproc-soft", type=int, default=0)
    parser.add_argument("--shell", default="")
    parser.add_argument("--stop", action="store_true")
    args = parser.parse_args(argv)

    if args.guard:
        guard_template = f"bash {os.path.abspath(args.guard)} --artifact {{artifact}}"
    elif args.guard_template:
        guard_template = args.guard_template
    else:
        guard_template = DEFAULT_GUARD_TEMPLATE

    try:
        check_artifact_rel(args.artifact_rel)
    except ValueError as exc:
        print(f"target: {exc}", file=sys.stderr)
        return 2

    socket_path = args.socket or os.path.join(os.path.abspath(args.root), "target.sock")

    if args.stop:
        try:
            print(request(socket_path, "stop", timeout=30.0), end="")
        except OSError as exc:
            print(f"target: cannot reach {socket_path}: {exc}", file=sys.stderr)
            return 2
        return 0

    mirrors: list[tuple[str, str]] = []
    for spec in args.mirror:
        src, _, dst = spec.partition(":")
        if not dst:
            dst = src
        mirrors.append((src, dst))

    if args.nproc_soft > 0:
        import resource

        try:
            _soft, hard = resource.getrlimit(resource.RLIMIT_NPROC)
            wanted = args.nproc_soft
            if hard != resource.RLIM_INFINITY:
                wanted = min(wanted, hard)
            resource.setrlimit(resource.RLIMIT_NPROC, (wanted, hard))
        except (ValueError, OSError) as exc:
            print(f"target: cannot set RLIMIT_NPROC: {exc}", file=sys.stderr)
            return 2

    target = Target(
        root=args.root,
        repo=args.repo,
        artifact_rel=args.artifact_rel,
        guard_template=guard_template,
        mirrors=mirrors,
        shell=args.shell,
        socket_path=socket_path,
    )
    return serve(target, args.idle_timeout)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
