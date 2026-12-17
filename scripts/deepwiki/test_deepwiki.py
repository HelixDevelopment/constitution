#!/usr/bin/env python3
"""Purpose:  Deterministic, HERMETIC test suite for the DeepWiki "Ask DeepWiki" badge engine
           (scripts/deepwiki/deepwiki.py). No external network: the DeepWiki MCP endpoint is replaced by an
           in-process loopback HTTP responder (a real HTTP server on 127.0.0.1 with an ephemeral port), which
           exercises the REAL transport code — status codes, the mandatory dual Accept header, SSE framing,
           JSON-RPC shapes — while touching nothing outside the machine. "Unreachable" is a port bound and then
           closed; "timeout" is a responder that sleeps past the client budget.

           WHAT THESE TESTS PROVE, AND WHAT THEY DO NOT (§11.4.289 honest boundary): they prove the CLASSIFIER and
           the README writer decide correctly for a given MCP response. They do NOT prove that DeepWiki is
           reachable, that a named repository is indexed, or that the service behaves as measured. Those are live
           claims and need a live run (`deepwiki.sh detect <owner/repo>`); see docs/guides/deepwiki_badge.md.

Usage:    python3 test_deepwiki.py [--only REGEX] [--list] [--lib-dir DIR] [--verbose]
             --only REGEX   run only cases whose name matches REGEX
             --list         print every case name and exit 0
             --lib-dir DIR  import deepwiki.py from DIR instead of this directory (used by the paired mutation
                            harness to run a MUTATED library through the same assertions)
             --verbose      print each case result, not only failures
           exit 0 every selected case passed · 1 at least one case FAILED · 64 usage error

Inputs:   no external input; every fixture is created under a per-run temporary directory
Outputs:  one result line per case (verbose) or only failures, then a totals line:
              test_deepwiki: PASS <n>/<n> cases 0 failed
          or  test_deepwiki: FAIL <n>/<total> cases <k> failed
Side-effects: writes only inside a private temporary directory, removed on exit; no network egress; no git call
Dependencies: python3 >= 3.10 (stdlib only); bash and scripts/testing/verify_readme_badge_images.sh for the one
           cross-check case that proves the emitted badge shape satisfies the repository's image-host rule
Cross-references: docs/scripts/test_deepwiki.md, docs/guides/deepwiki_badge.md, §11.4.69, §11.4.201, §11.4.224,
           §11.4.273, §11.4.289, §11.4.18, §1.1
Classification: universal (§11.4.17) — no project literal; the badge host and the control needle are DATA.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import argparse
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(os.path.dirname(HERE))

CASES = []


def case(name):
    def deco(fn):
        CASES.append((name, fn))
        return fn

    return deco


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# Fake DeepWiki MCP responder. Response shapes are copies of the MEASURED contract recorded in the detection
# research report (serverInfo DeepWiki 4.0.2, 2026-12-04): SSE framing `event: message` / `data: <json>`,
# `result.isError`, `result.structuredContent` presence, and the verbatim prose prefixes for both outcomes.
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
def sse(obj):
    return "event: message\ndata: " + json.dumps(obj) + "\n\n"


def indexed_payload(repo):
    text = f"Available pages for {repo}:\n\n- 1 Overview\n  - 1.1 Getting Started\n- 2 Canon\n"
    return {
        "jsonrpc": "2.0",
        "id": 1,
        "result": {
            "_meta": {"fastmcp": {"wrap_result": True}},
            "content": [{"text": text, "type": "text"}],
            "isError": False,
            "structuredContent": {"result": text},
        },
    }


def notindexed_payload(repo):
    text = f"Error fetching wiki for {repo}: Repository not found. Visit https://deepwiki.com/{repo} to index it."
    return {"jsonrpc": "2.0", "id": 1, "result": {"content": [{"text": text, "type": "text"}], "isError": True}}


class FakeMCP:
    """A loopback HTTP responder that imitates the measured mcp.deepwiki.com/mcp contract."""

    def __init__(self):
        self.mode = "indexed"
        self.per_repo = {}
        self.delay = 0.0
        self.seen = []
        self.accepts = []
        outer = self

        class Handler(BaseHTTPRequestHandler):
            protocol_version = "HTTP/1.1"

            def log_message(self, format, *args):  # noqa: A002 - base signature; silence access logging
                pass

            def do_GET(self):  # the real endpoint answers 405 to GET
                self.send_response(405)
                self.send_header("Allow", "POST, DELETE")
                self.send_header("Content-Length", "3")
                self.end_headers()
                self.wfile.write(b"no\n")

            def do_POST(self):
                length = int(self.headers.get("Content-Length") or 0)
                body = self.rfile.read(length).decode("utf-8", "replace")
                outer.accepts.append(self.headers.get("Accept") or "")
                try:
                    request = json.loads(body)
                    repo = ((request.get("params") or {}).get("arguments") or {}).get("repoName") or ""
                except ValueError:
                    repo = ""
                outer.seen.append(repo)
                mode = outer.per_repo.get(repo, outer.mode)
                if outer.delay:
                    time.sleep(outer.delay)
                status, ctype, payload = outer.render(mode, repo)
                raw = payload.encode("utf-8")
                try:
                    self.send_response(status)
                    self.send_header("Content-Type", ctype)
                    self.send_header("Content-Length", str(len(raw)))
                    self.end_headers()
                    self.wfile.write(raw)
                except (BrokenPipeError, ConnectionResetError):
                    pass  # the client timed out on purpose; a dead socket is the expected outcome

        self.httpd = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.port = self.httpd.server_address[1]
        self.thread = threading.Thread(target=self.httpd.serve_forever, daemon=True)
        self.thread.start()

    def url(self):
        return f"http://127.0.0.1:{self.port}/mcp"

    def render(self, mode, repo):
        if mode == "indexed":
            return 200, "text/event-stream", sse(indexed_payload(repo))
        if mode == "notindexed":
            return 200, "text/event-stream", sse(notindexed_payload(repo))
        if mode == "plainjson":  # tolerated: some proxies re-encode the frame as application/json
            return 200, "application/json", json.dumps(indexed_payload(repo))
        if mode == "malformed":
            return 200, "text/event-stream", "event: message\ndata: {not json at all\n\n"
        if mode == "empty":
            return 200, "text/event-stream", "event: message\n\n"
        if mode == "jsonrpc_error":
            return (
                200,
                "text/event-stream",
                sse({"jsonrpc": "2.0", "id": 1, "error": {"code": -32601, "message": "Method not found", "data": "x"}}),
            )
        if mode == "invalid_format":  # the verbatim 'malformed identifier' prose
            text = f'Invalid repoName format: "{repo}". Expected format is "owner/repo", e.g. "facebook/react".'
            return 200, "text/event-stream", sse(
                {"jsonrpc": "2.0", "id": 1, "result": {"content": [{"text": text, "type": "text"}], "isError": True}}
            )
        if mode == "no_structured":  # positive prose, structure missing: conservative -> cannot determine
            obj = indexed_payload(repo)
            del obj["result"]["structuredContent"]
            return 200, "text/event-stream", sse(obj)
        if mode == "wrong_repo":  # structural positivity for a DIFFERENT repo than the one asked for
            return 200, "text/event-stream", sse(indexed_payload("someone/else"))
        if mode == "http406":
            return 406, "application/json", json.dumps(
                {"jsonrpc": "2.0", "id": None, "error": {"code": -32600, "message": "Not Acceptable"}}
            )
        if mode == "http500":
            return 500, "text/plain", "upstream exploded"
        raise AssertionError(f"unknown fake mode: {mode}")

    def close(self):
        self.httpd.shutdown()
        self.httpd.server_close()


def closed_port():
    """A port that is bound and immediately released: connecting to it is refused (unreachable, deterministically)."""
    sock = socket.socket()
    sock.bind(("127.0.0.1", 0))
    port = sock.getsockname()[1]
    sock.close()
    return port


def unreachable_url():
    return f"http://127.0.0.1:{closed_port()}/mcp"


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# Fixture builders
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
BADGE_IMG = "https://img.shields.io/badge/Ask-DeepWiki-6E4AFF"
VERIFIER = os.path.join(REPO_ROOT, "scripts", "testing", "verify_readme_badge_images.sh")


def write_file(path, text):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "w", newline="") as handle:
        handle.write(text)


def read_bytes(path):
    with open(path, "rb") as handle:
        return handle.read()


def mkroot(tmp, name="proj"):
    root = os.path.join(tmp, name)
    os.makedirs(root, exist_ok=True)
    return root


def set_remotes_file(root, body):
    write_file(os.path.join(root, ".git", "config"), body)


def set_worktree_remotes(root, body):
    """A checkout whose .git is a FILE 'gitdir: <dir>' and whose real config lives in the COMMON dir."""
    dotgit = os.path.join(root, ".git")
    if os.path.isdir(dotgit):
        shutil.rmtree(dotgit)
    common = os.path.join(root, "mainrepo", ".git")
    worktree_dir = os.path.join(common, "worktrees", "wt")
    os.makedirs(worktree_dir, exist_ok=True)
    write_file(os.path.join(common, "config"), body)
    write_file(os.path.join(worktree_dir, "commondir"), "../..\n")
    write_file(os.path.join(worktree_dir, "HEAD"), "ref: refs/heads/main\n")
    write_file(dotgit, f"gitdir: {worktree_dir}\n")
    return root


def set_upstreams(root, recipes):
    """`recipes` = {filename: (url or None, primary_bool)}"""
    base = os.path.join(root, "upstreams")
    os.makedirs(base, exist_ok=True)
    for name, (url, primary) in recipes.items():
        body = "#!/usr/bin/env bash\n"
        if url is not None:
            body += f'export UPSTREAMABLE_REPOSITORY="{url}"\n'
        if primary:
            body += "export UPSTREAMABLE_PRIMARY=1\n"
        write_file(os.path.join(base, name), body)
    return root


def base_readme(badges=None, intro="Intro paragraph.\n"):
    row = " ".join(badges) if badges else ""
    out = "# Project\n\n"
    if row:
        out += row + "\n\n"
    return out + intro


DEFAULT_REMOTES = (
    "[core]\n\trepositoryformatversion = 0\n"
    '[remote "origin"]\n\turl = git@github.com:acme/widget.git\n'
    "\tfetch = +refs/heads/*:refs/remotes/origin/*\n"
)


def std_proj(tmp, name="proj", readme=None, remotes=None, recipes=None):
    root = mkroot(tmp, name)
    set_remotes_file(root, DEFAULT_REMOTES if remotes is None else remotes)
    if recipes:
        set_upstreams(root, recipes)
    write_file(os.path.join(root, "README.md"), base_readme() if readme is None else readme)
    return root


def make_opts(root, **kw):
    import deepwiki

    opts = deepwiki.Options()
    opts.root = root
    for key, value in kw.items():
        setattr(opts, key, value)
    return opts


def sync(root, **kw):
    import deepwiki

    return deepwiki.run_sync(make_opts(root, **kw))


def probe_with(url, repo, timeout=3.0):
    import deepwiki

    return deepwiki.probe(repo, url, timeout)


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# Detection contract: 0 INDEXED · 1 NOT_INDEXED · 2 CANNOT_DETERMINE · 3 INVALID_IDENTIFIER
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
@case("detect_indexed_exit0")
def _():
    srv = FakeMCP()
    try:
        result = probe_with(srv.url(), "acme/widget")
        assert result.state == "INDEXED", result
        assert result.exit_code == 0, result
        assert "acme/widget" in result.verbatim, result
    finally:
        srv.close()


@case("detect_notindexed_exit1")
def _():
    srv = FakeMCP()
    srv.mode = "notindexed"
    try:
        result = probe_with(srv.url(), "acme/widget")
        assert result.state == "NOT_INDEXED", result
        assert result.exit_code == 1, result
        assert "Repository not found" in result.verbatim, result
    finally:
        srv.close()


@case("detect_invalid_identifier_exit3_no_call")
def _():
    srv = FakeMCP()
    try:
        for bad in ("justareponame", "", "a/b/c", "foo/bar/../../etc/passwd", "owner/", "/repo", "own er/repo"):
            result = probe_with(srv.url(), bad)
            assert result.state == "INVALID_IDENTIFIER", (bad, result)
            assert result.exit_code == 3, (bad, result)
        assert srv.seen == [], f"a malformed identifier must never reach the network: {srv.seen}"
    finally:
        srv.close()


@case("detect_three_segment_id_rejected_locally")
def _():
    # The measured trap: a 3-segment id is accepted by the server as a custom-domain form and answers the
    # NOT-INDEXED prose. Local validation must stop it before the call so it can never become a false negative.
    srv = FakeMCP()
    try:
        result = probe_with(srv.url(), "a/b/c")
        assert result.state == "INVALID_IDENTIFIER", result
        assert result.exit_code == 3, result
        assert srv.seen == [], srv.seen
    finally:
        srv.close()


@case("detect_non_http_endpoint_refused")
def _():
    for endpoint in ("file:///etc/passwd", "ftp://example.com/x", "gopher://example.com/1"):
        result = probe_with(endpoint, "acme/widget", 2.0)
        assert result.state == "CANNOT_DETERMINE", (endpoint, result)
        assert "non-http" in result.reason, result


@case("detect_unknown_prose_is_cannot_determine_not_notindexed")
def _():
    # The ONLY not-indexed-vs-malformed discriminator is prose (measured). Unknown prose must degrade to
    # CANNOT_DETERMINE, never to a negative verdict (§11.4.201/§11.4.273).
    srv = FakeMCP()
    srv.mode = "invalid_format"
    try:
        result = probe_with(srv.url(), "acme/widget")
        assert result.state == "CANNOT_DETERMINE", result
        assert result.exit_code == 2, result
        assert "Invalid repoName format" in result.verbatim, result
    finally:
        srv.close()


@case("detect_positive_without_structured_content_is_cannot_determine")
def _():
    srv = FakeMCP()
    srv.mode = "no_structured"
    try:
        result = probe_with(srv.url(), "acme/widget")
        assert result.state == "CANNOT_DETERMINE", result
        assert result.exit_code == 2, result
    finally:
        srv.close()


@case("detect_positive_for_a_different_repo_is_cannot_determine")
def _():
    srv = FakeMCP()
    srv.mode = "wrong_repo"
    try:
        result = probe_with(srv.url(), "acme/widget")
        assert result.state == "CANNOT_DETERMINE", result
    finally:
        srv.close()


@case("detect_malformed_frame_is_cannot_determine")
def _():
    srv = FakeMCP()
    srv.mode = "malformed"
    try:
        result = probe_with(srv.url(), "acme/widget")
        assert result.state == "CANNOT_DETERMINE", result
        assert result.exit_code == 2, result
    finally:
        srv.close()


@case("detect_empty_frame_is_cannot_determine")
def _():
    srv = FakeMCP()
    srv.mode = "empty"
    try:
        result = probe_with(srv.url(), "acme/widget")
        assert result.state == "CANNOT_DETERMINE", result
    finally:
        srv.close()


@case("detect_jsonrpc_error_is_cannot_determine")
def _():
    srv = FakeMCP()
    srv.mode = "jsonrpc_error"
    try:
        result = probe_with(srv.url(), "acme/widget")
        assert result.state == "CANNOT_DETERMINE", result
        assert "Method not found" in result.verbatim or "protocol error" in result.reason.lower(), result
    finally:
        srv.close()


@case("detect_http_406_is_cannot_determine")
def _():
    srv = FakeMCP()
    srv.mode = "http406"
    try:
        result = probe_with(srv.url(), "acme/widget")
        assert result.state == "CANNOT_DETERMINE", result
        assert "406" in result.reason, result
    finally:
        srv.close()


@case("detect_http_500_is_cannot_determine")
def _():
    srv = FakeMCP()
    srv.mode = "http500"
    try:
        result = probe_with(srv.url(), "acme/widget")
        assert result.state == "CANNOT_DETERMINE", result
        assert "500" in result.reason, result
    finally:
        srv.close()


@case("detect_unreachable_is_cannot_determine")
def _():
    result = probe_with(unreachable_url(), "acme/widget", 2.0)
    assert result.state == "CANNOT_DETERMINE", result
    assert result.exit_code == 2, result


@case("detect_timeout_is_bounded_and_cannot_determine")
def _():
    srv = FakeMCP()
    srv.delay = 6.0
    try:
        started = time.time()
        result = probe_with(srv.url(), "acme/widget", 1.0)
        elapsed = time.time() - started
        assert result.state == "CANNOT_DETERMINE", result
        assert elapsed < 4.0, f"timeout must bound the call; took {elapsed:.1f}s"
    finally:
        srv.close()


@case("detect_sends_both_accept_types")
def _():
    srv = FakeMCP()
    try:
        probe_with(srv.url(), "acme/widget")
        assert srv.accepts, "no request was made"
        sent = srv.accepts[-1]
        assert "application/json" in sent and "text/event-stream" in sent, (
            f"the endpoint answers 406 unless BOTH types are listed; sent {sent!r}"
        )
    finally:
        srv.close()


@case("detect_plain_json_body_tolerated")
def _():
    srv = FakeMCP()
    srv.mode = "plainjson"
    try:
        result = probe_with(srv.url(), "acme/widget")
        assert result.state == "INDEXED", result
    finally:
        srv.close()


@case("detect_control_needle_blind_blocks_a_negative")
def _():
    # §11.4.273: a null needs a control before it means "absent". If the known-indexed control is NOT seen
    # indexed by the SAME instrument, the instrument is blind and the negative must not be reported.
    import deepwiki

    srv = FakeMCP()
    srv.mode = "notindexed"
    try:
        root = std_proj(tempdir_scratch())
        opts = make_opts(root, mcp_url=srv.url(), control_repo="facebook/react")
        result = deepwiki.resolve(opts)
        assert result.verdict == "CANNOT-DETERMINE", result
        assert "control" in str(result.fields.get("detail", "")).lower(), result.fields
    finally:
        srv.close()


@case("detect_control_needle_visible_allows_a_negative")
def _():
    import deepwiki

    srv = FakeMCP()
    srv.mode = "notindexed"
    srv.per_repo["facebook/react"] = "indexed"  # the published control is what proves the instrument can see
    try:
        root = std_proj(tempdir_scratch())
        opts = make_opts(root, mcp_url=srv.url(), control_repo="facebook/react")
        result = deepwiki.resolve(opts)
        assert result.verdict == "SKIP", result
        assert result.fields.get("reason") == "topology_unsupported", result.fields
    finally:
        srv.close()


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# Identity resolution + candidate ordering (deterministic, pure function of declared data)
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
@case("identity_from_origin_fetch_url")
def _():
    import deepwiki

    root = std_proj(tempdir_scratch())
    candidates = deepwiki.gather_candidates(deepwiki.Options(root=root))
    assert candidates, "no candidates from a github origin"
    assert candidates[0].owner == "acme" and candidates[0].repo == "widget", candidates[0]


@case("identity_url_forms_normalise")
def _():
    import deepwiki

    cases = (
        ("git@github.com:acme/widget.git", ("github.com", "acme", "widget")),
        ("ssh://git@github.com/acme/widget.git", ("github.com", "acme", "widget")),
        ("https://github.com/acme/widget", ("github.com", "acme", "widget")),
        ("https://user:tok@github.com/acme/widget.git", ("github.com", "acme", "widget")),
        ("git@github.com:2222/acme/widget.git", ("github.com", "acme", "widget")),
        ("https://github.com/acme/widget/", ("github.com", "acme", "widget")),
    )
    for url, want in cases:
        got = deepwiki.split_repo_url(url)
        assert got == want, (url, got, want)


@case("identity_non_github_host_yields_no_repo")
def _():
    import deepwiki

    for url in (
        "git@gitlab.com:acme/widget.git",
        "ssh://git@codeberg.org/acme/widget.git",
        "https://git.example.com/acme/widget",
    ):
        assert deepwiki.split_repo_url(url) is None, url


@case("identity_worktree_gitdir_indirection")
def _():
    import deepwiki

    root = mkroot(tempdir_scratch(), "wt")
    set_worktree_remotes(
        root,
        '[remote "origin"]\n\turl = git@github.com:acme/widget.git\n\tfetch = +refs/heads/*:refs/remotes/origin/*\n',
    )
    candidates = deepwiki.gather_candidates(deepwiki.Options(root=root))
    assert candidates and candidates[0].owner == "acme", candidates


@case("identity_upstream_recipes_primary_then_sorted")
def _():
    import deepwiki

    root = std_proj(
        tempdir_scratch(),
        remotes='[remote "origin"]\n\turl = git@gitlab.com:acme/widget.git\n',
        recipes={
            "z_second.sh": ("git@github.com:zeta/widget.git", False),
            "a_first.sh": ("git@github.com:alpha/widget.git", False),
            "primary.sh": ("git@github.com:prim/widget.git", True),
            "disabled.sh": ("git@github.com:disabled/widget.git", False),
        },
    )
    os.rename(
        os.path.join(root, "upstreams", "disabled.sh"), os.path.join(root, "upstreams", "disabled.sh.disabled")
    )
    candidates = deepwiki.gather_candidates(deepwiki.Options(root=root))
    github = [cand for cand in candidates if cand.host == "github.com"]
    owners = [cand.owner for cand in github]
    assert owners == ["prim", "alpha", "zeta"], owners


@case("identity_declared_repo_outranks_remotes")
def _():
    import deepwiki

    root = std_proj(tempdir_scratch())
    write_file(os.path.join(root, "config", "deepwiki_badge.conf"), "repo = declared/name\n")
    candidates = deepwiki.gather_candidates(deepwiki.Options(root=root))
    assert (candidates[0].owner, candidates[0].repo) == ("declared", "name"), candidates[0]


@case("identity_dedup_keeps_one_candidate")
def _():
    import deepwiki

    root = std_proj(
        tempdir_scratch(),
        remotes=(
            '[remote "origin"]\n\turl = git@github.com:acme/widget.git\n'
            "\tpushurl = git@github.com:acme/widget.git\n"
            '[remote "mirror"]\n\turl = git@github.com:acme/widget.git\n'
        ),
    )
    candidates = deepwiki.gather_candidates(deepwiki.Options(root=root))
    keys = [(cand.host, cand.owner.lower(), cand.repo.lower()) for cand in candidates]
    assert len(keys) == len(set(keys)), keys


@case("identity_no_remotes_no_upstreams_yields_none")
def _():
    import deepwiki

    root = mkroot(tempdir_scratch(), "bare")
    set_remotes_file(root, "[core]\n\trepositoryformatversion = 0\n")
    write_file(os.path.join(root, "README.md"), base_readme())
    candidates = deepwiki.gather_candidates(deepwiki.Options(root=root))
    assert candidates == [], candidates


@case("identity_not_a_git_tree_is_cannot_determine")
def _():
    root = mkroot(tempdir_scratch(), "nongit")
    write_file(os.path.join(root, "README.md"), base_readme())
    before = read_bytes(os.path.join(root, "README.md"))
    result = sync(root, offline=1)
    assert result.verdict == "CANNOT-DETERMINE", result
    assert read_bytes(os.path.join(root, "README.md")) == before


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# Badge shape (must satisfy scripts/testing/verify_readme_badge_images.sh)
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
@case("badge_markdown_shape")
def _():
    import deepwiki

    got = deepwiki.badge_markdown("acme", "widget")
    assert got == f"[![Ask DeepWiki]({BADGE_IMG})](https://deepwiki.com/acme/widget)", got
    assert "deepwiki.com/badge.svg" not in got


@case("badge_passes_declared_image_host_rule")
def _():
    # The emitted badge must satisfy the repository's own image-host rule. Run the REAL verifier, offline.
    import deepwiki

    root = std_proj(
        tempdir_scratch(), readme=base_readme([deepwiki.badge_markdown("acme", "widget")])
    )
    assert os.path.isfile(VERIFIER), VERIFIER
    proc = subprocess.run(["bash", VERIFIER, "--root", root, "--offline"], capture_output=True, text=True)
    assert proc.returncode == 0, f"the emitted badge must pass the image-host verifier:\n{proc.stdout}\n{proc.stderr}"


@case("badge_with_deepwiki_image_is_refused_by_verifier")
def _():
    # Golden-BAD control: the historical defect must still be caught, proving the verifier is not vacuous.
    bad = "[![Ask DeepWiki](https://deepwiki.com/badge.svg)](https://deepwiki.com/acme/widget)"
    root = std_proj(tempdir_scratch(), readme=base_readme([bad]))
    proc = subprocess.run(["bash", VERIFIER, "--root", root, "--offline"], capture_output=True, text=True)
    assert proc.returncode == 1, f"the deepwiki.com/badge.svg defect must FAIL the verifier:\n{proc.stdout}"
    assert "deepwiki.com" in proc.stderr, proc.stderr


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# README writer: the report's edge-case matrix
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
@case("writer_inserts_row_when_absent")
def _():
    root = std_proj(tempdir_scratch(), readme="# Project\n\nIntro paragraph.\n")
    srv = FakeMCP()
    try:
        result = sync(root, mcp_url=srv.url(), control_repo="facebook/react")
        assert result.verdict == "PASS", result
        text = read_bytes(os.path.join(root, "README.md")).decode()
        lines = text.split("\n")
        assert lines[0] == "# Project", lines[:3]
        assert lines[1].startswith("[![Ask DeepWiki]("), lines[:3]
        assert "Intro paragraph." in text
    finally:
        srv.close()


@case("writer_appends_to_existing_top_badge_row")
def _():
    other = "![Version](https://img.shields.io/badge/version-1-green)"
    root = std_proj(tempdir_scratch(), readme=base_readme([other]))
    srv = FakeMCP()
    try:
        result = sync(root, mcp_url=srv.url(), control_repo="facebook/react")
        assert result.verdict == "PASS", result
        text = read_bytes(os.path.join(root, "README.md")).decode()
        assert text.count("Ask DeepWiki") == 1
        row = [line for line in text.split("\n") if "Ask DeepWiki" in line][0]
        assert other in row, f"the new badge joins the existing row rather than replacing it: {row!r}"
    finally:
        srv.close()


@case("writer_noop_when_already_correct")
def _():
    import deepwiki

    root = std_proj(
        tempdir_scratch(), readme=base_readme([deepwiki.badge_markdown("acme", "widget")])
    )
    path = os.path.join(root, "README.md")
    before = read_bytes(path)
    srv = FakeMCP()
    try:
        result = sync(root, mcp_url=srv.url(), control_repo="facebook/react")
        assert result.verdict == "PASS", result
        assert result.fields.get("action") == "noop", result.fields
        assert read_bytes(path) == before, "an already-correct badge must be a byte-identical no-op"
    finally:
        srv.close()


@case("writer_corrects_wrong_url_in_place")
def _():
    wrong = f"[![Ask DeepWiki]({BADGE_IMG})](https://deepwiki.com/acme/OTHERNAME)"
    root = std_proj(tempdir_scratch(), readme=base_readme([wrong]))
    srv = FakeMCP()
    try:
        result = sync(root, mcp_url=srv.url(), control_repo="facebook/react")
        assert result.verdict == "PASS", result
        text = read_bytes(os.path.join(root, "README.md")).decode()
        assert text.count("deepwiki.com") == 1, text
        assert "deepwiki.com/acme/widget" in text
        assert "OTHERNAME" not in text
    finally:
        srv.close()


@case("writer_normalises_hand_added_alt_text")
def _():
    hand = f"[![DeepWiki]({BADGE_IMG})](https://deepwiki.com/acme/widget)"
    root = std_proj(tempdir_scratch(), readme=base_readme([hand]))
    srv = FakeMCP()
    try:
        result = sync(root, mcp_url=srv.url(), control_repo="facebook/react")
        assert result.verdict == "PASS", result
        text = read_bytes(os.path.join(root, "README.md")).decode()
        assert text.count("Ask DeepWiki") == 1
        assert "![DeepWiki]" not in text
    finally:
        srv.close()


@case("writer_collapses_duplicate_badges")
def _():
    import deepwiki

    badge = deepwiki.badge_markdown("acme", "widget")
    readme = f"# Project\n\n{badge} {badge}\n\nIntro.\n\nMid-document {badge} here.\n"
    root = std_proj(tempdir_scratch(), readme=readme)
    srv = FakeMCP()
    try:
        result = sync(root, mcp_url=srv.url(), control_repo="facebook/react")
        assert result.verdict == "PASS", result
        text = read_bytes(os.path.join(root, "README.md")).decode()
        assert text.count("deepwiki.com/acme/widget") == 1, text
        assert "Intro." in text and "Mid-document" in text, f"unrelated content must survive: {text!r}"
    finally:
        srv.close()


@case("writer_markers_confine_the_edit")
def _():
    readme = (
        "# Project\n\n![Version](https://img.shields.io/badge/version-1-green)\n\n"
        "<!-- deepwiki-badge:begin -->\n"
        f"[![Ask DeepWiki]({BADGE_IMG})](https://deepwiki.com/acme/STALE)\n"
        "<!-- deepwiki-badge:end -->\n\nIntro stays.\n"
    )
    root = std_proj(tempdir_scratch(), readme=readme)
    srv = FakeMCP()
    try:
        result = sync(root, mcp_url=srv.url(), control_repo="facebook/react")
        assert result.verdict == "PASS", result
        text = read_bytes(os.path.join(root, "README.md")).decode()
        assert "deepwiki.com/acme/widget" in text and "STALE" not in text
        assert "version-1-green" in text and "Intro stays." in text
        assert text.count("deepwiki-badge:begin") == 1
    finally:
        srv.close()


@case("writer_never_badges_when_not_indexed")
def _():
    root = std_proj(tempdir_scratch(), readme=base_readme())
    path = os.path.join(root, "README.md")
    before = read_bytes(path)
    srv = FakeMCP()
    srv.mode = "notindexed"
    srv.per_repo["facebook/react"] = "indexed"
    try:
        result = sync(root, mcp_url=srv.url(), control_repo="facebook/react")
        assert result.verdict == "SKIP", result
        assert result.fields.get("reason") == "topology_unsupported", result.fields
        assert read_bytes(path) == before, "README must be byte-identical when the repo is not indexed"
    finally:
        srv.close()


@case("writer_preserves_existing_badge_when_service_unreachable")
def _():
    import deepwiki

    root = std_proj(
        tempdir_scratch(), readme=base_readme([deepwiki.badge_markdown("acme", "widget")])
    )
    path = os.path.join(root, "README.md")
    before = read_bytes(path)
    result = sync(root, mcp_url=unreachable_url(), timeout=2.0, control_repo="facebook/react")
    assert result.verdict == "CANNOT-DETERMINE", result
    assert result.fields.get("reason") == "network_unreachable_external", result.fields
    assert read_bytes(path) == before, "a transient failure must never remove an existing badge"


@case("writer_offline_makes_no_call_and_skips")
def _():
    root = std_proj(tempdir_scratch(), readme=base_readme())
    path = os.path.join(root, "README.md")
    before = read_bytes(path)
    srv = FakeMCP()
    try:
        result = sync(root, offline=1, mcp_url=srv.url())
        assert result.verdict == "SKIP", result
        assert result.fields.get("reason") == "feature_disabled_by_config", result.fields
        assert srv.seen == [], f"offline must not touch the network: {srv.seen}"
        assert read_bytes(path) == before
    finally:
        srv.close()


@case("writer_non_github_host_only_skips_with_host_named")
def _():
    root = std_proj(
        tempdir_scratch(),
        readme=base_readme(),
        remotes='[remote "origin"]\n\turl = git@gitlab.com:acme/widget.git\n',
    )
    result = sync(root, mcp_url=unreachable_url(), timeout=2.0)
    assert result.verdict == "SKIP", result
    assert result.fields.get("reason") == "topology_unsupported", result.fields
    assert "gitlab.com" in str(result.fields.get("detail", "")), result.fields


@case("writer_crlf_preserved")
def _():
    root = std_proj(tempdir_scratch(), readme="")
    path = os.path.join(root, "README.md")
    write_file(path, "# Project\r\n\r\nIntro.\r\n")
    srv = FakeMCP()
    try:
        result = sync(root, mcp_url=srv.url(), control_repo="facebook/react")
        assert result.verdict == "PASS", result
        raw = read_bytes(path).decode()
        assert "Ask DeepWiki" in raw
        for line in raw.split("\n"):
            if line:
                assert line.endswith("\r"), f"every non-empty line must keep CRLF: {line!r}"
    finally:
        srv.close()


@case("writer_no_trailing_newline_preserved")
def _():
    import deepwiki

    badge = deepwiki.badge_markdown("acme", "widget")
    root = std_proj(tempdir_scratch(), readme=f"# Project\n\n{badge}\n\nIntro.")  # no final newline
    path = os.path.join(root, "README.md")
    assert not read_bytes(path).endswith(b"\n")
    srv = FakeMCP()
    try:
        sync(root, mcp_url=srv.url(), control_repo="facebook/react")
        assert not read_bytes(path).endswith(b"\n"), "the absence of a final newline must be preserved"
    finally:
        srv.close()


@case("writer_mixed_line_endings_refused")
def _():
    root = std_proj(tempdir_scratch(), readme="# Project\r\n\nIntro.\n")
    path = os.path.join(root, "README.md")
    before = read_bytes(path)
    srv = FakeMCP()
    try:
        result = sync(root, mcp_url=srv.url(), control_repo="facebook/react")
        assert result.verdict == "SKIP", result
        assert "mixed line endings" in str(result.fields.get("detail", "")), result.fields
        assert read_bytes(path) == before
    finally:
        srv.close()


@case("writer_symlink_readme_written_through")
def _():
    root = mkroot(tempdir_scratch(), "link")
    set_remotes_file(root, DEFAULT_REMOTES)
    write_file(os.path.join(root, "docs", "README.md"), "# Project\n\nIntro.\n")
    os.symlink(os.path.join("docs", "README.md"), os.path.join(root, "README.md"))
    srv = FakeMCP()
    try:
        result = sync(root, mcp_url=srv.url(), control_repo="facebook/react")
        assert result.verdict == "PASS", result
        assert os.path.islink(os.path.join(root, "README.md")), "the symlink must survive, not be replaced"
        assert "Ask DeepWiki" in read_bytes(os.path.join(root, "docs", "README.md")).decode()
    finally:
        srv.close()


@case("writer_symlink_escaping_root_refused")
def _():
    parent = tempdir_scratch()
    root = mkroot(parent, "escape")
    set_remotes_file(root, DEFAULT_REMOTES)
    outside = os.path.join(parent, "outside.md")
    write_file(outside, "# Outside\n\nIntro.\n")
    os.symlink(outside, os.path.join(root, "README.md"))
    before = read_bytes(outside)
    srv = FakeMCP()
    try:
        result = sync(root, mcp_url=srv.url(), control_repo="facebook/react")
        assert result.verdict == "SKIP", result
        assert result.fields.get("reason") == "feature_disabled_by_config", result.fields
        assert read_bytes(outside) == before, "a symlink out of the repository must never be written"
    finally:
        srv.close()


@case("writer_readonly_readme_skips")
def _():
    if os.geteuid() == 0:
        print("      SKIP reason=operator_attended (running as root: chmod cannot deny write)")
        return
    root = std_proj(tempdir_scratch(), readme=base_readme())
    path = os.path.join(root, "README.md")
    os.chmod(path, 0o444)
    before = read_bytes(path)
    srv = FakeMCP()
    try:
        result = sync(root, mcp_url=srv.url(), control_repo="facebook/react")
        assert result.verdict == "SKIP", result
        assert result.fields.get("reason") == "feature_disabled_by_config", result.fields
        assert read_bytes(path) == before
    finally:
        os.chmod(path, 0o644)
        srv.close()


@case("writer_unparseable_readme_untouched")
def _():
    root = std_proj(tempdir_scratch(), readme="No heading here.\n\nJust prose.\n")
    path = os.path.join(root, "README.md")
    before = read_bytes(path)
    srv = FakeMCP()
    try:
        result = sync(root, mcp_url=srv.url(), control_repo="facebook/react")
        assert result.verdict == "SKIP", result
        assert result.fields.get("reason") == "feature_disabled_by_config", result.fields
        assert read_bytes(path) == before
    finally:
        srv.close()


@case("writer_missing_readme_skips")
def _():
    root = mkroot(tempdir_scratch(), "noreadme")
    set_remotes_file(root, DEFAULT_REMOTES)
    result = sync(root, mcp_url=unreachable_url(), timeout=2.0)
    assert result.verdict == "SKIP", result
    assert result.fields.get("reason") == "feature_disabled_by_config", result.fields


@case("writer_large_readme_only_badge_line_changes")
def _():
    import deepwiki

    filler = "".join(f"Paragraph {index} with some ordinary words.\n\n" for index in range(20000))
    root = std_proj(tempdir_scratch(), readme="# Project\n\n" + filler)
    path = os.path.join(root, "README.md")
    assert os.path.getsize(path) > 700 * 1024, os.path.getsize(path)
    srv = FakeMCP()
    try:
        result = sync(root, mcp_url=srv.url(), control_repo="facebook/react")
        assert result.verdict == "PASS", result
        after = read_bytes(path).decode()
        assert after.count("Ask DeepWiki") == 1
        assert after.replace(deepwiki.badge_markdown("acme", "widget") + "\n", "", 1) == "# Project\n\n" + filler
    finally:
        srv.close()


@case("writer_creates_no_files_outside_readme")
def _():
    root = std_proj(tempdir_scratch(), readme=base_readme())

    def snapshot():
        found = set()
        for dirpath, _dirnames, filenames in os.walk(root):
            for name in filenames:
                found.add(os.path.relpath(os.path.join(dirpath, name), root))
        return found

    before = snapshot()
    srv = FakeMCP()
    try:
        result = sync(root, mcp_url=srv.url(), control_repo="facebook/react")
        assert result.verdict == "PASS", result
    finally:
        srv.close()
    assert snapshot() == before, f"no file may be created: {snapshot() - before}"


@case("writer_dry_run_never_writes")
def _():
    root = std_proj(tempdir_scratch(), readme=base_readme())
    path = os.path.join(root, "README.md")
    before = read_bytes(path)
    srv = FakeMCP()
    try:
        result = sync(root, mcp_url=srv.url(), control_repo="facebook/react", dry_run=1)
        assert result.verdict == "DRY-RUN", result
        assert read_bytes(path) == before
    finally:
        srv.close()


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# Determinism + concurrency
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
@case("determinism_three_runs_identical")
def _():
    import deepwiki

    root = std_proj(
        tempdir_scratch(),
        readme=base_readme(),
        remotes=(
            '[remote "origin"]\n\turl = git@gitlab.com:acme/widget.git\n'
            '[remote "ghb"]\n\turl = git@github.com:bravo/widget.git\n'
            '[remote "gha"]\n\turl = git@github.com:alpha/widget.git\n'
        ),
    )
    srv = FakeMCP()
    srv.mode = "notindexed"
    srv.per_repo["alpha/widget"] = "indexed"
    srv.per_repo["bravo/widget"] = "indexed"
    srv.per_repo["facebook/react"] = "indexed"
    try:
        # the deterministic order is norm-sorted inside a tier: alpha wins over bravo, every run
        winners = []
        for _iteration in range(3):
            result = deepwiki.resolve(make_opts(root, mcp_url=srv.url(), control_repo="facebook/react"))
            winners.append(result.fields.get("repo"))
        assert winners == ["alpha/widget"] * 3, winners
    finally:
        srv.close()


@case("determinism_declaration_order_does_not_matter")
def _():
    import deepwiki

    srv = FakeMCP()
    srv.mode = "notindexed"
    srv.per_repo["alpha/widget"] = "indexed"
    srv.per_repo["bravo/widget"] = "indexed"
    srv.per_repo["facebook/react"] = "indexed"
    try:
        winners = []
        for order in (("gha", "ghb"), ("ghb", "gha")):
            remotes = '[remote "origin"]\n\turl = git@gitlab.com:acme/widget.git\n'
            for name in order:
                owner = "alpha" if name == "gha" else "bravo"
                remotes += f'[remote "{name}"]\n\turl = git@github.com:{owner}/widget.git\n'
            root = std_proj(tempdir_scratch(), remotes=remotes)
            result = deepwiki.resolve(make_opts(root, mcp_url=srv.url(), control_repo="facebook/react"))
            winners.append(result.fields.get("repo"))
        assert winners[0] == winners[1] == "alpha/widget", winners
    finally:
        srv.close()


@case("concurrency_lock_makes_a_second_run_defer")
def _():
    import fcntl

    import deepwiki

    root = std_proj(tempdir_scratch(), readme=base_readme())
    srv = FakeMCP()
    try:
        lock = deepwiki.lock_path(root)
        os.makedirs(os.path.dirname(lock), exist_ok=True)
        handle = open(lock, "w")  # noqa: SIM115 - a lock file must outlive the with-block; closed in finally
        fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        try:
            result = sync(root, mcp_url=srv.url(), control_repo="facebook/react")
            assert result.verdict == "DEFERRED", result
            assert result.fields.get("reason") == "concurrent-run", result.fields
        finally:
            fcntl.flock(handle, fcntl.LOCK_UN)
            handle.close()
    finally:
        srv.close()


@case("cli_two_processes_never_corrupt_readme")
def _():
    root = std_proj(tempdir_scratch(), readme=base_readme())
    srv = FakeMCP()
    srv.delay = 0.4
    try:
        cli = os.path.join(HERE, "deepwiki.sh")
        env = dict(os.environ)
        env["DEEPWIKI_MCP_URL"] = srv.url()
        env["DEEPWIKI_CONTROL_REPO"] = "facebook/react"
        procs = [
            subprocess.Popen(
                ["bash", cli, "sync", "--root", root],
                env=env,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
            )
            for _index in range(3)
        ]
        for proc in procs:
            stdout, stderr = proc.communicate(timeout=120)
            assert proc.returncode == 0, (proc.returncode, stdout, stderr)
        text = read_bytes(os.path.join(root, "README.md")).decode()
        assert text.count("Ask DeepWiki") == 1, text
        assert text.startswith("# Project"), text[:40]
    finally:
        srv.close()


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# CLI surface
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
@case("cli_detect_exit_codes")
def _():
    srv = FakeMCP()
    try:
        cli = os.path.join(HERE, "deepwiki.sh")
        env = dict(os.environ)
        env["DEEPWIKI_MCP_URL"] = srv.url()
        proc = subprocess.run(["bash", cli, "detect", "acme/widget"], env=env, capture_output=True, text=True)
        assert proc.returncode == 0, (proc.returncode, proc.stdout, proc.stderr)
        assert "state=INDEXED" in proc.stdout + proc.stderr, proc.stdout + proc.stderr
        srv.mode = "notindexed"
        env["DEEPWIKI_CONTROL_REPO"] = "facebook/react"
        srv.per_repo["facebook/react"] = "indexed"
        proc = subprocess.run(["bash", cli, "detect", "acme/widget"], env=env, capture_output=True, text=True)
        assert proc.returncode == 1, (proc.returncode, proc.stdout, proc.stderr)
        proc = subprocess.run(["bash", cli, "detect", "not-an-id"], env=env, capture_output=True, text=True)
        assert proc.returncode == 3, (proc.returncode, proc.stdout, proc.stderr)
    finally:
        srv.close()


@case("cli_never_returns_an_error_for_a_service_outage")
def _():
    root = std_proj(tempdir_scratch(), readme=base_readme())
    cli = os.path.join(HERE, "deepwiki.sh")
    env = dict(os.environ)
    env["DEEPWIKI_MCP_URL"] = unreachable_url()
    proc = subprocess.run(
        ["bash", cli, "sync", "--root", root, "--timeout", "2"], env=env, capture_output=True, text=True
    )
    assert proc.returncode == 0, f"a service outage must never fail the caller: {proc.returncode} {proc.stderr}"
    assert "verdict=CANNOT-DETERMINE" in proc.stdout + proc.stderr, proc.stdout + proc.stderr


@case("cli_usage_error_exit_64")
def _():
    cli = os.path.join(HERE, "deepwiki.sh")
    proc = subprocess.run(["bash", cli, "bogus-subcommand"], capture_output=True, text=True)
    assert proc.returncode == 64, (proc.returncode, proc.stdout, proc.stderr)


@case("cli_candidates_lists_declared_order")
def _():
    root = std_proj(
        tempdir_scratch(),
        remotes='[remote "origin"]\n\turl = git@gitlab.com:acme/widget.git\n',
        recipes={
            "a.sh": ("git@github.com:zeta/widget.git", False),
            "b.sh": ("git@github.com:alpha/widget.git", True),
        },
    )
    cli = os.path.join(HERE, "deepwiki.sh")
    proc = subprocess.run(["bash", cli, "candidates", "--root", root], capture_output=True, text=True)
    assert proc.returncode == 0, (proc.returncode, proc.stderr)
    lines = [line for line in proc.stdout.splitlines() if line.startswith("candidate=")]
    assert lines, proc.stdout
    owners = [line.split("owner=")[1].split()[0] for line in lines]
    assert owners.index("alpha") < owners.index("zeta"), owners


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# Shell hygiene: every shell file parses
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
@case("shell_files_parse")
def _():
    for name in ("deepwiki.sh", "test_deepwiki.sh", "mutation_test_deepwiki.sh"):
        path = os.path.join(HERE, name)
        assert os.path.isfile(path), path
        proc = subprocess.run(["bash", "-n", path], capture_output=True, text=True)
        assert proc.returncode == 0, f"bash -n {name}: {proc.stderr}"


# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
# Driver
# ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
_SCRATCH = None


def tempdir_scratch():
    return tempfile.mkdtemp(prefix="deepwiki-test-", dir=_SCRATCH)


def main(argv):
    global _SCRATCH
    parser = argparse.ArgumentParser(add_help=True)
    parser.add_argument("--only", default=None)
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--lib-dir", default=None)
    parser.add_argument("--verbose", action="store_true")
    args = parser.parse_args(argv)

    # HERMETIC: an ambient DEEPWIKI_* variable would silently redirect the engine at a different endpoint and make
    # a run non-reproducible, so the suite scrubs them before any case runs (cases that need one set it explicitly).
    for key in ("DEEPWIKI_MCP_URL", "DEEPWIKI_CONTROL_REPO", "DEEPWIKI_TIMEOUT"):
        os.environ.pop(key, None)

    if args.list:
        for name, _fn in CASES:
            print(name)
        return 0

    lib_dir = os.path.abspath(args.lib_dir) if args.lib_dir else HERE
    sys.path.insert(0, lib_dir)
    sys.modules.pop("deepwiki", None)  # a MUTATED copy must win over any cached module

    selected = [(name, fn) for name, fn in CASES if not args.only or re.search(args.only, name)]
    if not selected:
        print(f"test_deepwiki: no case matches {args.only!r}", file=sys.stderr)
        return 64

    _SCRATCH = tempfile.mkdtemp(prefix="deepwiki-suite-")
    failed = []
    try:
        for name, fn in selected:
            started = time.time()
            try:
                fn()
                if args.verbose:
                    print(f"  PASS  {name:<56} {time.time() - started:5.2f}s")
            except AssertionError as exc:
                failed.append((name, str(exc)))
                print(f"  FAIL  {name:<56} {exc}")
            except Exception as exc:  # noqa: BLE001 - a crash is a failure, never a silent pass
                failed.append((name, f"{type(exc).__name__}: {exc}"))
                print(f"  ERROR {name:<56} {type(exc).__name__}: {exc}")
    finally:
        shutil.rmtree(_SCRATCH, ignore_errors=True)

    total = len(selected)
    if failed:
        print(f"test_deepwiki: FAIL {total - len(failed)}/{total} cases {len(failed)} failed")
        return 1
    print(f"test_deepwiki: PASS {total}/{total} cases 0 failed")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
