"""Adapter contract (anchor 11.4.300(C),(G)). Normalised issue: {number, url, title, body, state: open|closed, labels: [str]}.
Capability flags are per host; a verb whose behaviour is unverified is False and the leg is reported UNCONFIRMED, never in sync.

Adapter contract and the real HTTPS transport (anchor 11.4.300(C),(G)).

Purpose:
  Defines what an adapter must answer -- the normalised issue
  `{number, url, title, body, state: open|closed, labels: [str]}` -- the per-provider
  capability flags, and `HttpTransport`, the only place in the package that puts a
  token on the wire. A verb whose behaviour has not been proven on a live create plus
  read-back is False, so the leg is reported UNCONFIRMED rather than called in sync.

Usage:
  Library, no CLI and no arguments of its own. Construct an adapter with
  `Adapter(transport, api_base=None, proven=False)`; `proven=True` enables the class's
  `write_capabilities`, so only hosts listed in `config/forge/issue_sync_proven.tsv`
  can write. `HttpTransport(token, min_interval=1.0, max_retries=4, timeout=30,
  auth_header=None)` is a callable `(method, url, headers, body) -> (status, headers,
  json)`.

Inputs:
  A token resolved by variable NAME upstream; an `https://` URL; a JSON-serialisable
  body. `auth_header` lets a provider swap the scheme (GitFlic uses `token`).

Outputs:
  `(status, headers, parsed_json_or_None)`, or an `AdapterError` carrying a short
  `code` (`non_https_refused`, `redirect_refused`, `malformed_body`,
  `network_ambiguous_write`, `rate_limited`, `unexpected_status_<n>`).

Side-effects:
  Network I/O only. A redirect is REFUSED rather than followed, so the auth header can
  only ever reach the origin named in `hosts.tsv`. A POST is never blind-retried when
  the failure could have happened after the bytes left.

Dependencies:
  Python standard library (`urllib`, `socket`, `email.utils`, `json`).

Cross-references:
  docs/scripts/base.md; docs/scripts/issue_sync.md; Constitution.md 11.4.300(C),
  11.4.300(G), 11.4.10 and 11.4.289.
"""
import email.utils
import json
import socket
import time
import urllib.error
import urllib.request

# CON-646: content-coding negotiation for this transport. urllib sends no
# Accept-Encoding and decodes nothing, so before this import every issue list
# arrived as raw identity bytes (measured 2026-12-04: a 123,932 B GitLab project
# list is 14,432 B when br is honoured). The helper advertises a coding ONLY when
# this interpreter can decode it, so an absent brotli module costs compression,
# never correctness (§11.4.291).
#
# Loaded BY FILE PATH, not `from scripts.net.py_encoding import ...`, because
# this package is imported two different ways in this repo and only one of them
# has `scripts` importable as a package:
#   * the tests put `scripts/` on sys.path and import `issue_sync...`,
#     so a `scripts.` prefix raises "No module named 'scripts'" (measured: it
#     broke 26 previously-passing tests in tests/test_adapters.py);
#   * cli.py runs as a script, where the repo root is on sys.path instead.
# A path-based load is correct in both, and it keeps the helper importable
# without adding __init__.py files to a directory the project uses as a script
# tree.
def _load_py_encoding():
    import importlib.util
    import os as _os

    here = _os.path.dirname(_os.path.abspath(__file__))
    target = _os.path.join(here, _os.pardir, _os.pardir, "net", "py_encoding.py")
    target = _os.path.normpath(target)
    spec = importlib.util.spec_from_file_location("_helix_py_encoding", target)
    if spec is None or spec.loader is None:      # pragma: no cover - packaging error
        raise ImportError(f"cannot load content-coding helper at {target}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


_encoding = _load_py_encoding()
CodingError = _encoding.CodingError
accept_encoding = _encoding.accept_encoding
decode_body = _encoding.decode_body

KEY_PREFIX = "["  # titles are '[ID] text'


class AdapterError(Exception):
    def __init__(self, code, status=None):
        super().__init__(code)
        self.code, self.status = code, status


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    """The token must go only to the hosts.tsv origin: a redirect is refused, never followed (it would carry the auth header along)."""
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def retry_after_seconds(value, attempt):
    """Retry-After as delta-seconds or HTTP-date; anything else falls back to exponential backoff; clamped to 0..120."""
    try:
        sec = float(value)
    except (TypeError, ValueError):
        try:
            sec = (email.utils.parsedate_to_datetime(value).timestamp() - time.time())
        except (TypeError, ValueError):
            sec = 2 ** attempt
    return max(0.0, min(sec, 120.0))


def _pre_send(err):
    """True only when the failure provably happened before any request bytes left (so even a POST may be retried)."""
    r = getattr(err, "reason", err)
    return isinstance(r, (ConnectionRefusedError, socket.gaierror))


class HttpTransport:
    """Real transport. The token is placed in a header here only; never logged. Honors Retry-After on 429/403-secondary."""
    def __init__(self, token, min_interval=1.0, max_retries=4, sleep=time.sleep, timeout=30, auth_header=None):
        if auth_header is not None:      # a host whose API wants a different scheme (GitFlic: `token`); default stays Bearer
            self.auth_header = auth_header
        self._token, self.min_interval, self.max_retries, self._sleep, self.timeout = token, min_interval, max_retries, sleep, timeout
        self._last = 0.0
        self._opener = urllib.request.build_opener(_NoRedirect)

    def __call__(self, method, url, headers, body):
        if not url.startswith("https://"):
            raise AdapterError("non_https_refused")
        data = None if body is None else json.dumps(body).encode()
        for attempt in range(self.max_retries + 1):
            wait = self.min_interval - (time.monotonic() - self._last)
            if wait > 0:
                self._sleep(wait)
            h = dict(headers)
            # CON-646: offer only codings we can decode, and only when the caller
            # did not already choose. An empty value means identity, in which case
            # no header is sent at all (an empty Accept-Encoding is invalid).
            if not any(k.lower() == "accept-encoding" for k in h):
                _ae = accept_encoding()
                if _ae:
                    h["Accept-Encoding"] = _ae
            if self._token:
                h.update(self.auth_header(self._token))
            # Re-assert the scheme HERE, not only at the public entry point: this is the single place in
            # the package that puts a token on the wire, and a future internal caller could otherwise hand
            # it a URL built elsewhere. A token must never travel over anything but https (§11.4.10).
            if not url.startswith("https://"):
                raise AdapterError("non_https_refused")
            req = urllib.request.Request(url, data=data, method=method, headers=h)
            self._last = time.monotonic()
            try:
                # noqa: S310 -- the scheme is asserted https:// immediately above, at the ONE place a
                # token is attached; suppressing here would be a bluff, checking it there is the proof.
                with self._opener.open(req, timeout=self.timeout) as r:
                    raw = r.read()
                    try:
                        raw = decode_body(raw, r.headers.get("Content-Encoding"))
                    except CodingError as e:
                        # A body we could not decode proves NOTHING about whether
                        # the server acted, so it must never be reported as a
                        # malformed JSON response (which callers may read as a
                        # completed write). §11.4.253 / §11.4.289.
                        raise AdapterError("undecodable_body:" + str(e)) from None
                    try:
                        return r.status, dict(r.headers), (json.loads(raw) if raw else None)
                    except ValueError:     # a 2xx whose body is not JSON: a write may have happened, so never treat it as success or retry it
                        raise AdapterError("malformed_body", r.status) from None
            except urllib.error.HTTPError as e:
                raw = e.read()
                try:
                    raw = decode_body(raw, e.headers.get("Content-Encoding"))
                except CodingError:
                    raw = b""   # an error body we cannot read adds no information
                if 300 <= e.code < 400:
                    raise AdapterError("redirect_refused", e.code) from e
                if e.code in (429, 403) and attempt < self.max_retries and (e.code == 429 or e.headers.get("Retry-After")):
                    self._sleep(retry_after_seconds(e.headers.get("Retry-After"), attempt))
                    continue
                try:
                    return e.code, dict(e.headers), (json.loads(raw) if raw else None)
                except ValueError:
                    return e.code, dict(e.headers), None
            except (urllib.error.URLError, OSError) as e:
                if method == "POST" and not _pre_send(e):
                    raise AdapterError("network_ambiguous_write") from e   # the issue may already exist: never blind-retry a create
                if attempt < self.max_retries:
                    self._sleep(2 ** attempt)
                    continue
                raise AdapterError("network_" + type(e).__name__) from e
        raise AdapterError("rate_limited", 429)

    auth_header = staticmethod(lambda t: {"Authorization": "Bearer " + t})


class Adapter:
    provider = "base"
    api_base = ""
    default_headers = {"Accept": "application/json", "Content-Type": "application/json"}
    # unverified until proven by a live create + read-back; True only where documented AND proven. Read verbs may be proven by a read-only probe.
    capabilities = {"can_list": False, "can_create": False, "can_update": False, "can_close": False, "can_reopen": False,
                    "can_label": False, "not_planned": False}

    write_capabilities = {}   # declared, UNPROVEN write verbs: enabled only per host through `proven` (recorded live create + read-back)

    def __init__(self, transport, api_base=None, proven=False):
        self.t, self.api_base = transport, (api_base or self.api_base).rstrip("/")
        self.capabilities = dict(type(self).capabilities)
        if proven:
            self.capabilities.update(self.write_capabilities)

    def _call(self, method, path, body=None, ok=(200, 201, 204)):
        st, hdr, js = self.t(method, self.api_base + path, self.default_headers, body)
        if st not in ok:
            raise AdapterError(f"unexpected_status_{st}", st)
        return js, hdr

    # --- to override ---
    def repo_info(self, owner, repo):
        """-> {'exists': bool, 'private': bool|None, 'issues_enabled': bool|None}. Read-only."""
        raise NotImplementedError

    def list_issues(self, owner, repo):
        raise NotImplementedError

    def create_issue(self, owner, repo, title, body, labels):
        raise NotImplementedError

    def update_issue(self, owner, repo, number, title, body, labels):
        raise NotImplementedError

    def set_state(self, owner, repo, number, state, not_planned=False):
        raise NotImplementedError

    def ensure_labels(self, owner, repo, labels):
        return None

    def list_comments(self, owner, repo, number):
        """Read-only inbound verb (C7). None = this adapter cannot read comments (reported as comments-unsupported, never as 'no comments')."""
        return None
