#!/usr/bin/env python3
"""Read-only live probe of repo existence, visibility and Issues-enabled per host (evidence for anchor 11.4.300(G); never writes).
Usage: python3 -m issue_sync.live_probe HOST/OWNER/REPO [...]   Output: one line per target
tokens read by NAME, never printed.
Exit: 0 every target probed, 2 a target could not be determined.

Read-only live probe of repo existence, visibility and Issues-enabled, per host.

Purpose:
  Supplies the evidence anchor 11.4.300(G) asks for before a host is trusted: it asks
  the provider what it actually answers about a repository, and prints it. It never
  writes, and `writes=` in its output says PROVEN or UNCONFIRMED from the recorded
  write proof, not from a guess.

Usage:
  `python3 -m issue_sync.live_probe HOST/OWNER/REPO [...]`. No options. Tokens are
  resolved by variable NAME and are never printed
  only `token:<NAME>` appears.

Inputs:
  One or more `HOST/OWNER/REPO` targets, the `config/forge/hosts.tsv` map, the token
  variables it names, and `config/forge/issue_sync_proven.tsv`.

Outputs:
  One line per target: `<spec> exists=.. private=.. issues_enabled=.. auth=..
  caps=.. writes=..`, or `<spec> UNKNOWN host_not_in_hosts_tsv`, or `<spec>
  UNDETERMINED <code> (auth=<state>)`.

Side-effects:
  Read-only HTTP. Nothing is written anywhere, on any host or on disk.

Dependencies:
  `credentials`, `registry`, `adapters.base` (`HttpTransport`, `AdapterError`).

Cross-references:
  docs/scripts/live_probe.md
  docs/scripts/issue_sync.md
  Constitution.md
  11.4.300(G), 11.4.289 and 11.4.10.
"""
import sys

from . import credentials, registry
from .adapters.base import AdapterError, HttpTransport


def probe(spec):
    host, owner, repo = spec.split("/", 2)
    hosts = registry.load_hosts()
    if host not in hosts:
        return f"{spec} UNKNOWN host_not_in_hosts_tsv"
    st, name, tok = credentials.resolve(hosts[host]["token_vars"])
    tr = HttpTransport(tok if st == "found" else None, min_interval=0.5, auth_header=registry.transport_auth(host))
    ad = registry.CLASSES[hosts[host]["provider"]](tr, hosts[host]["api_base"], proven=host in registry.load_proven())
    try:
        info = ad.repo_info(owner, repo)
    except AdapterError as e:
        return f"{spec} UNDETERMINED {e.code} (auth={st})"
    return f"{spec} exists={info['exists']} private={info['private']} issues_enabled={info['issues_enabled']} auth={str(st)} caps={info.get('probe')} writes={ad.writes}"  # noqa: E501 -- one report line"private"], info["issues_enabled"], st if st != "found" else "token:" + name, ",".join(k for k, v in ad.capabilities.items() if v) or "none-verified", "PROVEN" if ad.capabilities.get("can_create") else "UNCONFIRMED")


def main(argv):
    rc = 0
    for s in argv:
        line = probe(s)
        print(line)
        if "UNDETERMINED" in line or "UNKNOWN" in line:
            rc = 2
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
