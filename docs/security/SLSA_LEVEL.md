# SLSA level of this repository — current level, evidence, target

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-20T18:00:00Z |
| Status | active |
| Anchor | §11.4.246 (reproducible + hermetic builds + supply-chain integrity at SLSA Build Level 2 as the fleet-wide minimum) |
| Measured on | commit `2cf6ae35776c`, fresh worktree, host tools probed at `2026-12-05T09:23:34+01:00` |
| Measured by | `CON-670` (agent session), every claim below carries the command or file:line that produced it |
| Tracked items | `CON-641` (reach L2), `CON-649` (renderer versions unpinned), `CON-650` (install-time unpinned fetch), `CON-642` (no retest evidence for this tree) |

## Table of contents

- [1. Verdict](#1-verdict)
- [2. Clause-by-clause, against the published requirements](#2-clause-by-clause-against-the-published-requirements)
- [3. What is actually hermetic, and what is not](#3-what-is-actually-hermetic-and-what-is-not)
  - [3.1 Source is byte-pinned — `\[VERIFIED\]`](#31-source-is-byte-pinned-verified)
  - [3.2 Go dependency inputs — partly pinned, and the unpinned half fails loudly](#32-go-dependency-inputs-partly-pinned-and-the-unpinned-half-fails-loudly)
  - [3.3 Rendered documents are NOT reproducible across hosts — `CON-649`](#33-rendered-documents-are-not-reproducible-across-hosts-con-649)
  - [3.4 Install-time network reach with no digest pin — `CON-650`](#34-install-time-network-reach-with-no-digest-pin-con-650)
- [4. Supply-chain extension (§11.4.246) — dependency provenance](#4-supply-chain-extension-114246-dependency-provenance)
- [5. What would move this to L2 (the CON-641 remediation)](#5-what-would-move-this-to-l2-the-con-641-remediation)
- [6. Provenance of this document](#6-provenance-of-this-document)


## 1. Verdict

**CURRENT LEVEL: SLSA Build L0 — below L1, and therefore below the L2 minimum this anchor mandates.** `[VERIFIED]`

The gap is not a weak control; it is an absent one. There is **no build platform at all**: no CI
configuration of any kind exists in this repository, so there is no hosted builder to generate, let
alone sign, provenance.

```
$ for p in .github .gitlab-ci.yml .gitlab .circleci .travis.yml Jenkinsfile .woodpecker* azure-pipelines.yml .forgejo; do ls -d $p; done
# (no output: none of these paths exists)
```

What does exist is an **automated, scripted release** that a human runs on a workstation
(`scripts/release/release_all.sh`, reached through the `scripts/release.sh` shim). That is automation
without provenance: the SLSA Build L1 requirement is *provenance showing how the package was built*
with the `buildDefinition` and `runDetails` fields
(<https://slsa.dev/spec/v1.0/levels>, <https://slsa.dev/spec/v1.0/provenance>), and this repository
publishes no such document for any release. `[VERIFIED]` — no provenance or attestation file exists:

```
$ grep -rlE 'buildDefinition|runDetails|slsa' --include=*.json --include=*.md --include=*.sh . | grep -vE '^\./(Constitution|CLAUDE|AGENTS|GEMINI|QWEN)\.md$'
# only anchor text and mirror prose; no artifact
$ find . -maxdepth 3 \( -iname '*provenance*' -o -iname '*attestation*' -o -iname '*cosign*' -o -iname '*sbom*' \) -not -path './.git/*'
./tests/extensions/test_provenance.sh      # tests an unrelated provenance MARKER feature
./tests/pi-constitution/test_provenance.sh  # ditto
```

**TARGET LEVEL: SLSA Build L2**, as §11.4.246 mandates for the whole fleet. Remediation is tracked as
`CON-641`; two sub-gaps have their own items (`CON-649`, `CON-650`).

## 2. Clause-by-clause, against the published requirements

Requirement text is quoted from the SLSA v1.0 specification (levels + provenance pages cited above);
the *status* column is measured on this tree.

| Level | Requirement (SLSA v1.0 Build track) | Status here | Evidence |
| --- | --- | --- | --- |
| L0 | No requirements | — | — |
| L1 | "Provenance showing how the package was built" — a machine-readable provenance with `buildDefinition` and `runDetails` | **NOT MET** | No provenance document is produced by any script. `scripts/release/release_all.sh` writes a changelog entry, a tag and platform releases; it writes no provenance record. `[VERIFIED]` by the grep above |
| L1 | The build is scripted/automated rather than hand-performed | **MET (in substance)** | `scripts/release/release_all.sh` (91 KB, subcommands `--release`, `--production`, `--with-retest`, `--record-retest-evidence`) and `scripts/run_full_suite.sh`; both are tracked and executable `[VERIFIED]` |
| L2 | "The build runs on a hosted build service that generates and signs the provenance itself" | **NOT MET** | No build service is configured anywhere in the tree (see §1). Not satisfiable by a workstation run: a builder the author controls cannot produce non-falsifiable provenance |
| L2 | Downstream verification validates provenance authenticity | **NOT MET** | There is nothing to verify. `scripts/sync/verify_upstream_parity.sh` and `scripts/sync/verify_constitution_latest.sh` verify git ancestry, which is source control integrity, not provenance |
| L3 | Hardened build platform | **NOT MET** | Follows from L2 |

**Honest boundary on the subject of the clause.** This repository ships **no compiled,
user-distributable binary**: its release artifact is a tagged commit plus the rendered documentation
twins (`.html` / `.pdf` of the seven governance documents and the tracker set — `[VERIFIED]`,
`scripts/badges/compute_badges.sh --facts` prints `TWIN_DOCS=7` and `FORMATS_EXPORT=1`). L2's
"artifact" therefore has an unusual subject here. That is recorded, not used as an excuse: the tag a
consumer pulls is still an artifact whose construction nobody can independently verify, and the derived
documents are still artifacts whose bytes vary by host (§3.3).

## 3. What is actually hermetic, and what is not

### 3.1 Source is byte-pinned — `[VERIFIED]`

All 27 declared submodules are pinned by gitlink, and the pinned commit is what a clone checks out:

```
$ git ls-files -s | awk '$1=="160000"' | wc -l
27
$ git submodule status | head -3
-2e62cca0fb399e2aeef67fcfac19e98d9a05f953 submodules/MVT
...
```

The leading `-` means **uninitialised** on this worktree (see `docs/services/CAPABILITY_MATRIX.md` §4
and `CON-644`); the *pin* is deterministic regardless, so a consumer that initialises gets exactly the
recorded commits. Hermetic at the source layer. `[VERIFIED]`

### 3.2 Go dependency inputs — partly pinned, and the unpinned half fails loudly

Five Go modules are in the tree; four carry a `go.sum` lockfile and one is stdlib-only:

| Module | Lockfile | Notable third-party requirement |
| --- | --- | --- |
| `scripts/workable-items` | `go.sum` present | `github.com/mattn/go-sqlite3 v1.14.48` (cgo) |
| `scripts/doc_integrity` | `go.sum` present | module-internal only |
| `scripts/scheduled-work-engine` | `go.sum` present | `gin`, `brotli`, `uuid`, `quic-go`, `yaml.v3` |
| `scripts/llm-alias-health` | `go.sum` present | `gopkg.in/yaml.v3 v3.0.1` |
| `scripts/label-sync` | `go.mod`, **no `go.sum`** | none (stdlib only, so nothing to lock) |

There is **no `vendor/` directory anywhere** (`find . -maxdepth 4 -type d -name vendor` returns
nothing), so a build needs a populated Go module cache or network access to a proxy. `[VERIFIED]`

What protects the unpinned half is design, not declaration: the gates and the MCP launchers run Go
with `GOPROXY=off`, so a cold cache is an explicit failure rather than a silent fetch —

```
scripts/label-sync/mcp/prove_mcp_mutations.sh:44:  export GOPROXY=off GOFLAGS=-buildvcs=false
scripts/gates/cm_label_sync_core.sh:103:  if ( cd "$ls_dir" && GOPROXY=off GOFLAGS=-buildvcs=false nice -n 10 go test ...
scripts/run_full_suite.sh:67-68:  # the runner's GOPROXY=off + GOFLAGS=-mod=readonly ... "needs network" grammar
```

The exception is `scripts/doc_integrity/wire/*.gate.sh`, which runs `GOFLAGS=-mod=mod go build ./...`
without `GOPROXY=off` — that leg *can* reach the network and would do so silently on a cold cache.
`[VERIFIED]` by the grep, recorded as a hermeticity leak in `CON-641`'s remediation.

### 3.3 Rendered documents are NOT reproducible across hosts — `CON-649`

The export path normalises Markdown to `.html`/`.pdf` through `scripts/formats_export_lib.sh` (switch
resolved to `policy` — `docs/context/doc_export.policy` carries `enabled=1`) and asserts no renderer
version. The host at measurement carried **pandoc 3.11** and **WeasyPrint 69.0**. A different pandoc
renders different HTML from the same source, and the README badge row embeds remote images
(`config/static_badges.list`, hosts allowed by `config/badge_image_hosts.list`), so a rendered
`README.html` also depends on a third party's uptime and bytes at render time. `[VERIFIED]`
(absence of a version assertion; presence of the remote-image configs).

### 3.4 Install-time network reach with no digest pin — `CON-650`

`scripts/install.sh` implements the `curl -fsSL …/<TAG>/scripts/install.sh | bash` entry point: it
downloads `setup.sh` from a raw URL (function `hi_forward_main`: `curl --retry 2 --connect-timeout 15`,
`wget` fallback, exit 66 when no downloader exists) and, since the CON-650 change (the commit that adds `tests/install/test_con650_setup_pin.sh`),
runs it only when its sha256 equals a pin (`HELIX_SETUP_SHA256`, else the built-in `HI_SETUP_SHA256`, which is
`UNPINNED` on `main`; no usable pin, no sha256 tool or a mismatch exits 68 and runs nothing). The structural
checks (entry sentinel, end marker, `bash -n`) still run first. No digest is published with any release yet,
no existing tag carries the check (older tags run `main`'s `setup.sh` unverified), and the pin is only as strong
as the channel `install.sh` arrives by (the same raw host). `[VERIFIED]` 2026-12-20: `scripts/install.sh` and `tests/install/test_con650_setup_pin.sh` (98 pass / 0 fail, 20 paired mutants) at the commit that adds that test (`git log --diff-filter=A -- tests/install/test_con650_setup_pin.sh`).

Until the release engine publishes the digest at tag time (follow-up CON-PENDING-INSTALLSH-RELEASE-PIN) this
remains the single highest-severity supply-chain gap found in this assessment, tracked as `CON-650`.

## 4. Supply-chain extension (§11.4.246) — dependency provenance

| Dependency class | State | Evidence |
| --- | --- | --- |
| Own-org submodules (27, all pinned) | Provenance = our own repositories; pin recorded in `.gitmodules` + gitlink; manifest in `helix-deps.yaml` (§11.4.31) | `[VERIFIED]` `git ls-files -s`, `helix-deps.yaml` |
| Third-party submodules nested inside own-org engines | `submodules/llmctl` nests only `llama.cpp` + `colibri`; `submodules/claude_toolkit` nests only `submodules/go` | `[VERIFIED]` per `helix-deps.yaml`'s own measured note, 2026-10-22 |
| Go modules | Lockfiles present for 4 of 5 modules; no `vendor/`; no provenance attestation of the module zip | §3.2 |
| Host toolchain (`go`, `node`, `pandoc`, `weasyprint`, `jq`, `sqlite3`, `flock`) | Version unpinned and unrecorded per run | `CON-649` |
| Release credentials | 8 forge targets, token **names** only in `config/release.conf`, values read by name from `~/api_keys.sh` (§11.4.10) | `[VERIFIED]` `config/release.conf` |

**No SBOM of any kind exists** for any release. `[VERIFIED]`

## 5. What would move this to L2 (the CON-641 remediation)

1. A hosted build service that a consumer can verify independently of the authoring host.
2. Provenance (`buildDefinition` + `runDetails`, SLSA v1 predicate) generated **and signed** by that
   service, not by the workstation that also holds the push credentials.
3. Publication of the provenance alongside every release, on every declared upstream
   (`config/release.conf` `PUSH_REMOTES`, eight repositories).
4. A gate that refuses a release whose provenance is absent — a seam, not prose (§11.4.205/§11.4.226).
5. An SBOM per release (§11.4.246's supply-chain extension), and the renderer-version assertion of
   `CON-649`.

**What this document does not claim.** It does not claim any level is certified: the assessment above
is this project's own reading of the published requirements against measured facts, not a verdict by
an external SLSA verifier. A formal assessment is `[OPEN: CON-641]`.

## 6. Provenance of this document

Every fact in §1–§4 was produced by a command run in this worktree at
`2026-12-05T09:23:34+01:00` on `2cf6ae35776c`, and each carries either the command, the file:line, or
both. Where a fact could not be established it is marked `[OPEN]` with the item that will establish
it, never filled in. `[VERIFIED]`
