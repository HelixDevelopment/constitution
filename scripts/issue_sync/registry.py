"""Host map -> adapter (reads config/forge/hosts.tsv, the DATA that decides which origin receives which token variable).

Host map to adapter: reads config/forge/hosts.tsv, the DATA that decides which origin receives which token variable.

Purpose:
  Turns a host name into a constructed adapter, and decides whether that host may
  WRITE. Two data files carry the decisions -- `config/forge/hosts.tsv` (provider
  class, `api_base`, token variable names) and `config/forge/issue_sync_proven.tsv`
  (which hosts have a recorded live create plus read-back) -- so a provider is never
  hard-coded as trusted. An unknown host yields `None`: nothing is guessed.

Usage:
  Library
  no CLI. `load_hosts(path)`, `load_proven(path, root)`, `make(host,
  transport_factory, hosts=None, proven=())`, `transport_auth(host, hosts=None)`.

Inputs:
  The two TSV files
  a `transport_factory(token_vars, host) -> transport`
  an optional
  pre-loaded host map and provenance set.

Outputs:
  `make` -> an adapter instance, or `None` for an unknown host. `load_proven` -> the
  set of hosts whose write verbs are proven
  a missing file, a row without evidence, or
  an evidence path outside the root proves nothing. `transport_auth` -> the adapter
  class's own auth-header builder, or `None` for the default Bearer.

Side-effects:
  Reads two TSV files. No network, no writes.

Dependencies:
  `adapters.github`, `.gitlab`, `.gitea`, `.gitverse`, `.gitflic`
  the two TSVs.

Cross-references:
  docs/scripts/registry.md
  docs/scripts/base.md
  docs/scripts/issue_sync.md
  Constitution.md 11.4.300(C), 11.4.300(G), 11.4.296.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import os

from .adapters.gitea import Gitea
from .adapters.gitflic import GitFlic
from .adapters.github import GitHub
from .adapters.gitlab import GitLab
from .adapters.gitverse import GitVerse

CLASSES = {"github": GitHub, "gitlab": GitLab, "gitea": Gitea, "gitverse": GitVerse, "gitflic": GitFlic}
HOSTS_TSV = os.path.join(os.path.dirname(__file__), "..", "..", "config", "forge", "hosts.tsv")


def load_hosts(path=HOSTS_TSV):
    hosts = {}
    with open(path) as f:
        for line in f:
            if line.startswith("#") or not line.strip():
                continue
            c = line.rstrip("\n").split("\t")
            if len(c) >= 4 and c[1] in CLASSES and c[2].startswith("https://"):
                hosts[c[0]] = {"provider": c[1], "api_base": c[2], "token_vars": [n for n in c[3].split(",") if n]}
    return hosts


PROVEN_TSV = os.path.join(os.path.dirname(__file__), "..", "..", "config", "forge", "issue_sync_proven.tsv")


EVIDENCE_MARKER = "LIVE-CREATE-READBACK-RECORDED"


def _has_readback(path, host):
    """The evidence file must say, in a line of its own that starts with the marker and NAMES the host, that a live create AND a read-back were
    recorded for that host (a read-only probe does not
    a marker for another host does not)."""
    try:
        with open(path, errors="replace") as f:
            return any(line.startswith(EVIDENCE_MARKER) and host in line.split()[1:]
               for line in (x.strip() for x in f))
    except OSError:
        return False


def load_proven(path=PROVEN_TSV, root=None):
    """Hosts whose WRITE verbs are proven: rows `host<TAB>evidence-path` where the evidence file (a recorded live create + read-back) EXISTS
    under the constitution root. A missing file, a row without evidence, or an evidence path that does not exist proves nothing."""
    root = root or os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
    proven = set()
    try:
        with open(path) as f:
            for line in f:
                if line.startswith("#") or not line.strip():
                    continue
                c = line.rstrip("\n").split("\t")
                ev = os.path.realpath(os.path.join(root, c[1])) if len(c) >= 2 and c[1] else None
                if ev and ev.startswith(os.path.realpath(root) + os.sep) and os.path.isfile(ev) and c[0] in load_hosts() and _has_readback(ev, c[0]):
                    proven.add(c[0])
    except OSError:
        pass
    return proven


def transport_auth(host, hosts=None):
    """The auth-header builder a host's adapter class declares as `transport_auth` (GitFlic wants `Authorization: token ...`), else None (Bearer)."""
    h = (hosts or load_hosts()).get(host)
    return getattr(CLASSES[h["provider"]], "transport_auth", None) if h else None


def make(host, transport_factory, hosts=None, proven=()):
    """-> adapter or None (unknown host: nothing is guessed). transport_factory(token_vars, host) -> transport.
    Write verbs are enabled only for hosts in `proven`."""
    hosts = hosts or load_hosts()
    h = hosts.get(host)
    if not h:
        return None
    return CLASSES[h["provider"]](transport_factory(h["token_vars"], host), h["api_base"], proven=host in proven)
