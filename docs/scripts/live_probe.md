# live_probe.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:15:21Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Outputs](#outputs)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

LIVE, **read-only** proof of `scripts/forge/forge.sh` against the real forges. This is not a unit test and not
a mock: it makes real HTTPS requests to real providers and records what came back, so the tool's read paths
carry captured evidence rather than an assertion.

For every upstream declared in `upstreams/*.sh` it runs `forge.sh probe --url <url>`. With `--tag` it also runs
`forge.sh tag-get` and `forge.sh release-get` for that tag. Every command issues **GET requests only** —
repository, release list, tag list (Gitea/Forgejo also `/version`), and the tag/release of the given tag.
Nothing is created, changed, moved or deleted.

The upstream URL is **parsed, never sourced**: the line `export UPSTREAMABLE_REPOSITORY="<url>"` is extracted
with `sed`, so a recipe file cannot execute code during the probe.

Two guarantees make the evidence trustworthy:

1. **Endpoint identity** — the runs set `FORGE_TRACE_PEER=1`, so every answer carries a `PEER:` line with the
   resolved IP and port, HTTP version, `ssl_verify_result`, the leaf certificate's sha256 and subject, and the
   provider's request id. That is what distinguishes "the real forge answered" from "something on loopback
   answered" (§11.4.289(D)).
2. **A leak check with control needles** — before writing checksums it scans every output file for every token
   value `forge.sh`'s sanitiser knows about, **including any 12-character part of each value**. Each file must
   first be shown to contain a known string (a per-file positive control) and must not contain a known-absent
   one; if the instrument cannot see, it refuses rather than reporting clean.

## Prerequisites

- `bash`, `curl`, `jq`, `timeout`, `sha256sum`, `git`, `sed`, `awk`, `nice`.
- `upstreams/*.sh` under the repository root, each carrying
  `export UPSTREAMABLE_REPOSITORY="<url>"`. A file without that line is skipped with a message; if **no**
  upstream is found the run fails.
- Network reachability to each upstream, and tokens if you want authenticated read paths (unauthenticated reads
  still run and print `AUTH: none`).
- `config/forge/hosts.tsv` (override with **`FORGE_HOSTS_FILE`**) — read directly to collect every token
  variable name for the leak scan.
- A readable keys file if you want the leak scan to be complete; if it cannot be read to its end the run
  refuses rather than scanning a partial value set.

## Usage examples

```bash
# probe every declared upstream; write evidence into a fresh directory
bash scripts/forge/live_probe.sh qa-results/forge-live-2026-12-04

# also exercise the tag and release read paths for a specific tag
bash scripts/forge/live_probe.sh qa-results/forge-live-2026-12-04 --tag v73.4

# against a different hosts map
FORGE_HOSTS_FILE=/path/to/hosts.tsv bash scripts/forge/live_probe.sh /tmp/forge-probe
```

## Outputs

Written into `OUT_DIR` (created if absent, resolved to an absolute path):

| File | Contents |
| --- | --- |
| `<upstream>.txt` | that upstream's full `forge.sh probe` stdout+stderr, ending with `# rc=<n>` |
| `readpaths.txt` | with `--tag`: `forge.sh tag-get` and `release-get` output per upstream |
| `summary.tsv` | `upstream · provider · rc · result · reason` — printed to stdout at the end |
| `tool_fingerprint.txt` | the commit, whether `scripts/forge` was dirty, and the sha256 of every file in `scripts/forge` |
| `leak_check.txt` | the control-needle outcome, how many token values were checked, and the files scanned |
| `SHA256SUMS` | checksums of the evidence files |

`tool_fingerprint.txt` answers "which code produced this evidence" — without it a probe result cannot be tied
to a revision.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | every probe ran, whatever the forges answered |
| `1` | a token value (or a 12-character part of one) was found in the output — the offending files are removed; or the leak check was blind (a control needle was not found, a negative control matched, or the keys file could not be read to its end); or no upstream was found under `upstreams/` |
| `2` | usage error, a bad `--tag`, or `OUT_DIR` could not be created |

Note that exit 0 says the probes **ran**, not that every forge answered well: the forges' own answers are in
`summary.tsv`.

## Edge cases

- **No network** — each `forge.sh` run still ends with `RESULT:`/`REASON:` lines, so the per-file positive
  control (`RESULT:`) still holds and the evidence is honest about `network_<class>`.
- **A tag that does not exist on a forge** — reported as `TAG: absent` / `RESULT: OK`; not a probe failure.
- **A forge that answers 404 for an existing repository** (the GitVerse shape) is reported honestly by
  `forge.sh` as a GAP; the probe does not upgrade it to a pass.
- **A keys file that cannot be read to its end** — the run refuses (`1`): a leak scan over an incomplete value
  set could miss a value, and reporting "clean" would be a false assurance.
- **A leak** — every evidence file is deleted and the run exits 1, so contaminated evidence is never left on
  disk to be mistaken for clean evidence.
- **An `upstreams/` recipe with no `UPSTREAMABLE_REPOSITORY` line** — skipped with a message on stderr, and it
  does not count toward the "at least one upstream" requirement.
- **`OUT_DIR` that exists** — reused; `summary.tsv` is truncated and `SHA256SUMS` is removed and rewritten.

## Internal behaviour

1. `set +x +a`, `set -u`, then clears every repository-locating `GIT_*` variable.
2. Parses `OUT_DIR` (exactly one positional) and optional `--tag`, validating the tag against
   `^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$`. Creates and absolutises `OUT_DIR`. Exports `FORGE_TRACE_PEER=1`.
3. Writes the `summary.tsv` header and, with `--tag`, a header block in `readpaths.txt` recording the tag, the
   UTC timestamp and the exact command — so the evidence states how it was produced.
4. For each `upstreams/*.sh`: extracts the URL with `sed`, then runs `forge.sh probe` under `nice -n 10`,
   redirecting everything into `<upstream>.txt`, and greps `# rc=`, `PROVIDER:`, `RESULT:`, `REASON:` back out
   into the summary row. With `--tag`, appends `tag-get` and `release-get` runs to `readpaths.txt`.
5. Fails if no upstream was found.
6. Writes `tool_fingerprint.txt` from `git rev-parse HEAD`, `git status --porcelain -- scripts/forge`, and a
   sorted `sha256sum` of every file under `scripts/forge`.
7. Sources `lib/common.sh` and `lib/credentials.sh`, sets `FG_REPO_ROOT` / `FG_DIR_PHYS`, derives
   `FG_ALL_TOKEN_VARS` from the hosts map with `awk`, and calls `fg_secrets_load` — refusing if it cannot
   complete.
8. Runs the **per-file** positive control and negative control through the same `grep` path, plus a global
   `PEER` control needle, refusing if any control fails.
9. Scans every file for every value and every 12-character window of it; on a hit, removes the files and exits 1.
   Otherwise writes `leak_check.txt` and `SHA256SUMS`, prints `summary.tsv`, exits 0.

## Related scripts

- `scripts/forge/forge.sh` — the tool under probe; this script only drives its read paths.
- `scripts/forge/lib/credentials.sh` — supplies the same token-value set and the same file checks.
- `scripts/forge/lib/common.sh` — supplies `_fg_windows` / `fg_secret_hit` for the window matching.
- `config/forge/hosts.tsv` — the source of every token variable name scanned for.
- `upstreams/*.sh` — the declaration of which repositories are probed.

## Last verified

2026-12-04 — `bash -n scripts/forge/live_probe.sh` → exit 0. Behaviour check a reader can repeat without a
token:

```bash
bash scripts/forge/live_probe.sh /tmp/forge-probe-check; echo "rc=$?"; ls /tmp/forge-probe-check
```

Expected: `summary.tsv` printed on stdout, `rc=0` when at least one upstream is declared and every probe ran,
and the files listed in the Outputs table present in the directory (or `rc=1` with
`no upstream found under upstreams/` if the checkout declares none).
