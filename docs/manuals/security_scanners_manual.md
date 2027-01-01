# Security Scanners Manual — `scripts/gitleaks/`, `scripts/trivy/`, `scripts/zap/`, `scripts/hawkscan/`

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-21T11:05:00Z (structural replacement note); 2026-12-04T18:26:44Z |
| Status | active |
| Status summary | Reference for the four §11.4.184(I) scanner wrappers: what each script does, the exact commands and environment variables, the exit-code contract per tool, the evidence directory each writes, and what each wrapper deliberately does not do. |
| Authority | The scripts govern. §11.4.184(I) (the mandate for these four tools), §11.4.69 (sink-side evidence), §11.4.6 (no-guessing / honest boundary), §11.4.10 (credentials), §11.4.161 (rootless containers), §11.4.177 (invocation directory), §11.4.18 (script documentation). Where this document and a script disagree, the script is right and this document is wrong. |
| Scope | Universal (§11.4.17). The wrappers operate on the invocation directory (§11.4.177); every path below is a default, not a hardcoded project. |
| Measured | 2026-12-04, against the four directories at the revision of this document. Reader notices, exit codes and evidence paths are read from the scripts, not recalled. |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

> **Structural replacement (2026-12-21, PROVISIONAL):** `gitleaks_run_scan.sh` and `history_secret_scan.sh` now delegate to `scripts/security/lib/scan_engine.py`. Changes: every object is scanned (replace refs, non-commit refs, tag chains, orphans), own orphan/wrapper/message findings FAIL (D1), `gitleaks:allow` never hides (D3), only a reviewed `-i` is honoured (D4), the default path allowlist and the whole-line `generic-api-key` entries are removed (D14, D15), shallow sources are BLIND. Details: `docs/scripts/scan_engine.md`.

## Table of contents

- [Contents](#contents)
- [1. What these four directories are](#1-what-these-four-directories-are)
- [2. The shared five-file shape](#2-the-shared-five-file-shape)
- [3. Where evidence lands](#3-where-evidence-lands)
- [4. Common argument contract](#4-common-argument-contract)
- [5. `gitleaks` — secrets in the full history](#5-gitleaks-secrets-in-the-full-history)
  - [5.1 The wrapper hardens history reading before the scan](#51-the-wrapper-hardens-history-reading-before-the-scan)
  - [5.2 Two pre-flight gates, both able to return INCONCLUSIVE](#52-two-pre-flight-gates-both-able-to-return-inconclusive)
- [6. `trivy` — dependency / IaC vulnerabilities](#6-trivy-dependency-iac-vulnerabilities)
- [7. `zap` — OWASP ZAP baseline DAST](#7-zap-owasp-zap-baseline-dast)
- [8. `hawkscan` — StackHawk DAST, fail-open](#8-hawkscan-stackhawk-dast-fail-open)
- [9. Exit-code matrix](#9-exit-code-matrix)
- [10. Honest limits](#10-honest-limits)
- [11. Reference tables](#11-reference-tables)
  - [Files per directory (measured 2026-12-04)](#files-per-directory-measured-2026-12-04)
  - [Library functions](#library-functions)
  - [Where the mandate lives](#where-the-mandate-lives)


Related: [security scanners guide](../guides/security_scanners_guide.md) · [security scanners FAQ](../faq/security_scanners_faq.md) · [script companion docs](../scripts/README.md)

## Contents

- [1. What these four directories are](#1-what-these-four-directories-are)
- [2. The shared five-file shape](#2-the-shared-five-file-shape)
- [3. Where evidence lands](#3-where-evidence-lands)
- [4. Common argument contract](#4-common-argument-contract)
- [5. `gitleaks` — secrets in the full history](#5-gitleaks--secrets-in-the-full-history)
- [6. `trivy` — dependency / IaC vulnerabilities](#6-trivy--dependency--iac-vulnerabilities)
- [7. `zap` — OWASP ZAP baseline DAST](#7-zap--owasp-zap-baseline-dast)
- [8. `hawkscan` — StackHawk DAST, fail-open](#8-hawkscan--stackhawk-dast-fail-open)
- [9. Exit-code matrix](#9-exit-code-matrix)
- [10. Honest limits](#10-honest-limits)
- [11. Reference tables](#11-reference-tables)

## 1. What these four directories are

Four independent tool wrappers, mandated together by **§11.4.184(I)**. They are consumed **by
reference** from this constitution submodule (§11.4.28 / §11.4.80-style inheritance) and never
copied per project. Each wrapper is a thin, hermetic driver around a third-party scanner: it does
not implement scanning, it invokes the real tool and then **reads the tool's own output** to decide
pass or fail.

Three of the four tools are fully open-source and run entirely locally:

| Tool | Kind | Account needed | Network needed |
| --- | --- | --- | --- |
| `gitleaks` | secrets scanner | no | no |
| `trivy` | dependency / container / IaC vulnerability scanner | no | only for its vulnerability-DB pull (cacheable) |
| `zap` | OWASP ZAP baseline DAST | no | pulls the container image once; then scans a local target |
| `hawkscan` | StackHawk DAST | **yes** — operator-only | **yes** — always authenticates against StackHawk's backend |

None of the four is declared in `helix-deps.yaml`. That is deliberate and stated by the anchor
itself: the §11.4.31 manifest schema describes git-clonable source dependencies, and none of these
four is distributed that way (three ship prebuilt binaries or container images; HawkScan is
SaaS-backed with no source repository to pin). Presence and configuration are governed by
§11.4.184(I) plus the install-check scripts.

## 2. The shared five-file shape

§11.4.184(I) specifies the same structure that `scripts/sonarqube/` already uses. Every one of the
four directories follows it:

| File | Role | Executed or sourced |
| --- | --- | --- |
| `<tool>_lib.sh` | Project-agnostic helpers in the `<prefix>_*` function namespace | **sourced only**, never executed |
| `<tool>_install_check.sh` | Three-tier presence/version verifier, run before any scan | executed |
| `<tool>_run_scan.sh` | Drives the scan, derives the verdict, writes the report | executed |
| `<tool>_container.sh` | Rootless-podman lifecycle, **only where the tool needs a local server** | — |
| `compose/docker-compose.<tool>.yml` | Compose file, **only for containerized tools** | — |

Measured on this tree, the last two rows are **absent for all four tools**, and that is correct
rather than missing:

- **No `<tool>_container.sh` for any of the four.** None of these scanners needs a long-lived local
  server. ZAP's baseline scan is a **one-shot** container run — `zap_lib.sh` states this explicitly
  ("there is no persistent ZAP service to bring up/down here") and contrasts it with SonarQube's
  singleton server. The same holds for HawkScan and Trivy.
- **No `compose/docker-compose.<tool>.yml`.** The two containerized tools (`zap`, `hawkscan`) are
  driven by a single `podman`/`docker run --rm`, not by compose.

Function prefixes, so a reader can tell which library a call came from:

| Directory | Library prefix | Project-root helper | Evidence helper |
| --- | --- | --- | --- |
| `scripts/gitleaks/` | `gl_` | `gl_project_root` | `gl_evidence_dir` |
| `scripts/trivy/` | `tv_` | `tv_project_root` | `tv_evidence_dir` |
| `scripts/zap/` | `zap_` | `zap_project_root` | `zap_evidence_dir` |
| `scripts/hawkscan/` | `hs_` | `hs_project_root` | `hs_evidence_dir` |

Every library carries the same note: **no `set -e` inside the library** — callers own their own
error policy.

## 3. Where evidence lands

Each scan writes into a UTC-timestamped directory **inside the scanned project's root**, never into
the constitution submodule:

```text
<project-root>/qa-results/gitleaks/<YYYYMMDDTHHMMSSZ>/
<project-root>/qa-results/trivy/<YYYYMMDDTHHMMSSZ>/
<project-root>/qa-results/zap/<YYYYMMDDTHHMMSSZ>/
<project-root>/qa-results/hawkscan/<YYYYMMDDTHHMMSSZ>/
```

That layout is the §11.4.69 "sink-side evidence" requirement made mechanical: the verdict a wrapper
prints must be checkable against a file that the tool itself produced.

| Tool | Files written into the evidence directory |
| --- | --- |
| `gitleaks` | `findings.json` (gitleaks JSON report), `GITLEAKS_SCAN_REPORT.md`, `gitleaks.log`, `git_preflight.err` |
| `trivy` | `findings.json` (Trivy JSON), `TRIVY_SCAN_REPORT.md`, `trivy.log` |
| `zap` | `zap-report.json`, `zap-report.html`, `ZAP_SCAN_REPORT.md`, `zap.log` |
| `hawkscan` | `HAWKSCAN_SCAN_REPORT.md`, `hawkscan.log` — **findings themselves live in the StackHawk dashboard**, not locally |

Each `*_SCAN_REPORT.md` is generated by the wrapper and begins with its own `**Revision:** 1` /
`**Last modified:**` pair, so a report is itself a §11.4.44-shaped artefact.

## 4. Common argument contract

All four run scripts use the same parser:

```bash
bash <tool>_run_scan.sh [project-root] [-- <extra tool args>]
```

- The **first non-`--` argument** is taken as the project root. Additional bare arguments are
  ignored — only the first is used.
- Everything **after `--`** is extra arguments to the underlying tool. `gitleaks_run_scan.sh` checks them
  against an allow-list (`--log-opts --all`, `--redact`, `--verbose`, `-v`, `--no-color`, `--no-git`) and
  refuses the rest with exit 2; the other wrappers forward them verbatim.
- With **no** project-root argument the invocation directory (`$PWD`) is used
  (`<prefix>_project_root` falls back to `PWD`).
- A project root that does not exist is a hard stop: `project root not found: …`, **exit 2**.

Environment variables are read per tool and are listed in each tool's section below. Nothing in
these wrappers reads a credential from a file: HawkScan's key arrives as an environment variable
only (§11.4.10).

## 5. `gitleaks` — secrets in the full history

```bash
bash scripts/gitleaks/gitleaks_run_scan.sh [project-root] [-- <extra gitleaks args>]
```

**Environment:** `GITLEAKS_CONFIG` — optional path to a `.gitleaks.toml`. If unset, the wrapper
falls back to `<project-root>/.gitleaks.toml` **when that file exists**; if neither is present,
gitleaks runs on its own built-in ruleset.

**What it invokes:** `gitleaks detect --source <root> --report-format json --report-path
<eid>/findings.json --no-banner`, run from inside `<root>`, with full history covered by default.

### 5.1 The wrapper hardens history reading before the scan

This is the part of `gitleaks_run_scan.sh` a reader most needs to understand, because each item
below is a measured false-PASS the wrapper closes:

1. **Git environment scrub.** Before anything else the script unsets every repository-locating git
   variable (`GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_OBJECT_DIRECTORY`,
   `GIT_ALTERNATE_OBJECT_DIRECTORIES`, `GIT_NAMESPACE`, … — the list is `CL_GIT_SCRUB_VARS` of
   `scripts/lib/constitution_layout.sh`). A caller's `GIT_DIR` would otherwise point the scan at a
   different repository than the one named on the command line.
2. **`GIT_NO_REPLACE_OBJECTS=1` is exported after the scrub** (CON-435). gitleaks reads history
   through its own `git log -p`, which follows `refs/replace/*` unless this is set, so a replace ref
   can hide a secret commit or blob. The wrapper re-exports it so the scanner, which inherits the
   environment, reads the stored objects.
3. **Grafts and shallow state are neutralised** (CON-453): `GIT_GRAFT_FILE=/dev/null/no-grafts` and
   `GIT_SHALLOW_FILE=/dev/null`. A graft can drop a commit's parent and a shallow entry stops the
   walk, so the commits behind them — and the secrets in them — would never be read. The graft path
   is deliberately one that cannot exist, because **any** existing graft file (including
   `/dev/null`) makes git print a deprecation hint, after which gitleaks stops reading and reports
   zero leaks.
4. **Diff attributes are neutralised** (CON-453 / CON-438 class): the default log options are
   `--full-history --all --diff-filter=tuxdb` plus the forced `-m --text --no-textconv`. A path
   marked `-diff` or `binary` prints as "Binary files differ", and a `textconv` driver can print
   nothing; either way gitleaks never sees the added lines and exits 0 with zero leaks. `--text`
   prints every change as text whatever the attribute source says, `--no-textconv` turns every
   textconv off, and `-m` also diffs a merge against each parent so an "evil merge" secret is read.
   These three options are placed **last** so a caller-supplied `--log-opts` cannot undo them, and
   when the caller supplies `--log-opts` the forced options are injected **before** its first `--`
   token (after that every word is a pathspec).

### 5.2 Two pre-flight gates, both able to return INCONCLUSIVE

- **Attribute control needles.** Before the real scan the *same* binary, in the *same* environment,
  scans a throwaway repository built under `${TMPDIR:-/tmp}/glrs_selfcheck.*` whose needles are
  hidden by attributes: `n.env` is marked `-diff` (found only if `--text` works), `t.env` uses a
  textconv that prints nothing (found only if `--no-textconv` works), `m.env` exists only in a merge
  commit (found only if `-m` works), and `c.txt` is plain text that **must not** be found. The
  needle values are random per run and never printed. A missing needle means this scan cannot see
  what attributes hide → **exit 3, INCONCLUSIVE**, never PASS. The sign-off line printed to stderr
  is `control needles: -diff=<n> textconv=<n> merge=<n> negative=<n>`.
- **Git pre-flight.** The same `git log -p -U0 <logopts>` is run with the same options and
  environment, and must exit 0 **with empty stderr**. Measured behaviour of gitleaks 8.30.1: when
  its own `git log` fails (for example a really shallow clone) it logs "stderr is not empty", scans
  0 commits and exits 0 with no leaks — a false PASS. The pre-flight turns that into
  **exit 3, INCONCLUSIVE**, and when `<git-common-dir>/shallow` exists it additionally prints the
  `git fetch --unshallow` remedy. It is skipped only when the caller passed `--no-git`.

**Cleanup:** the throwaway needle repository is removed with `safe_rm_rf` from
`scripts/lib/safe_rm.sh` (§11.4.287); if that file is missing the self-check refuses (exit 2) rather
than deleting anything unguarded.

**Verdict:** the leak count is `jq 'length'` on `findings.json`, falling back to `grep -c '"RuleID"'`
when `jq` is absent. The wrapper exits with **gitleaks' own** code: `0` = no leaks, `1` = leaks
found. A code greater than 1 is a scan error → the wrapper reports exit 2.

## 6. `trivy` — dependency / IaC vulnerabilities

```bash
bash scripts/trivy/trivy_run_scan.sh [project-root] [-- <extra trivy args>]
```

**Environment:**

| Variable | Default | Meaning |
| --- | --- | --- |
| `TRIVY_SEVERITY` | `CRITICAL,HIGH` | passed as `--severity` |
| `TRIVY_SCAN_TYPE` | `fs` | the trivy subcommand: `fs`, `image` or `repo` |
| `TRIVY_CACHE_DIR` | Trivy's own default (`~/.cache/trivy`) | read by the library; the wrapper does not pass it explicitly |

**What it invokes:** `trivy <TRIVY_SCAN_TYPE> --severity <SEV> --format json --output
<eid>/findings.json <extra args> <root>`.

**Verdict — this is the one place the wrapper deliberately ignores an exit code.** Trivy exits 0
even when it finds vulnerabilities unless the caller adds `--exit-code`, so an exit-status-based
verdict would be meaningless. The wrapper therefore treats `rc > 1` as a genuine scan error
(**exit 2**) and derives the verdict from the captured JSON: the count is
`jq '[.Results[]?.Vulnerabilities[]?] | length'`, falling back to `grep -c '"VulnerabilityID"'`.
**Any** finding at or above `TRIVY_SEVERITY` is exit 1. The script's own comment states the reason:
"a nonstandard exit-code convention is not a substitute for reading the evidence".

Consequence worth stating plainly: Trivy's `--severity` **filters** what is written, not what
exists. A clean PASS at `CRITICAL,HIGH` says nothing about `MEDIUM` or `LOW` findings.

`image` and `repo` scan types need a target; supply it through the extra-arguments channel after
`--`. The wrapper appends the project root last, so a `TRIVY_SCAN_TYPE=image` run should pass its
image reference explicitly and be read from the tool's own log if Trivy objects to the trailing
argument — that combination is **not** exercised by this document.

## 7. `zap` — OWASP ZAP baseline DAST

```bash
ZAP_TARGET=http://127.0.0.1:8080 bash scripts/zap/zap_run_scan.sh [project-root] [-- <extra zap-baseline.py args>]
```

**Environment:**

| Variable | Required | Default |
| --- | --- | --- |
| `ZAP_TARGET` | **yes** | none — unset is exit 2 with a usage hint |
| `ZAP_IMAGE` | no | `docker.io/zaproxy/zap-stable` |

**Preconditions:** `podman` on PATH (the wrapper checks `zap_have_podman` and tells you to run
`zap_install_check.sh` otherwise) and a `ZAP_TARGET` reachable **from the container**. The wrapper
uses `--network host`, so on Linux a loopback target works.

**What it invokes** — one-shot rootless run, no daemon:

```bash
podman run --rm --network host -v "<eid>:/zap/wrk:Z" "$ZAP_IMAGE" \
  zap-baseline.py -t "$ZAP_TARGET" -J zap-report.json -r zap-report.html <extra args>
```

`zap-baseline.py` is a **passive** baseline scan, not an active attack; the wrapper's header states
this explicitly.

**Verdict:** the alert count is `jq '[.site[]?.alerts[]?] | length'`, falling back to
`grep -c '"alertRef"'`. The wrapper maps ZAP's own convention — `0` no WARN/FAIL, `1` WARN present,
`2` FAIL present, `3` scan errored — onto **its own** codes: `rc > 2` becomes exit 2 (scan error);
otherwise exit 0 only when `rc == 0`, and exit 1 for `rc` 1 or 2. So **a WARN-only baseline is a
non-zero result from this wrapper**, unlike the raw tool's distinction between WARN and FAIL; the
report keeps the real count and `rc=` in the printed line so the distinction is not lost.

## 8. `hawkscan` — StackHawk DAST, fail-open

```bash
bash scripts/hawkscan/hawkscan_run_scan.sh [project-root] [-- <extra hawk args>]
```

**Environment:**

| Variable | Required | Default |
| --- | --- | --- |
| `HAWK_API_KEY` | yes for a real scan | none — never committed (§11.4.10) |
| `HAWKSCAN_CONFIG` | no | `<project-root>/stackhawk.yml` |
| `HAWKSCAN_TARGET_OVERRIDE` | no | none — becomes `-e app.host=<value>` |
| `HAWKSCAN_IMAGE` | no | `docker.io/stackhawk/hawkscan` |

**This is the only one of the four that is SaaS-backed.** The scanner image always authenticates
against StackHawk's backend; there is no fully-local, no-account mode. The free-tier account signup
and the per-project "Application" creation are **operator-only, interactive, and cannot be
performed by any agent or script**. Step-by-step instructions live in
`scripts/hawkscan/README.md`, which travels with the tool.

**Fail-open, by mandate.** §11.4.184(I) requires this runner to fail **open**, never closed. Four
conditions produce a loud non-blocking warning and **exit 0**:

1. `HAWK_API_KEY` is not set;
2. no `stackhawk.yml` exists at the resolved config path;
3. the config still contains the placeholder `REPLACE_WITH_REAL_STACKHAWK_APPLICATION_ID`;
4. neither `podman` nor `docker` is available.

**Runtime preference:** `podman` if present, else `docker` (`hs_runtime`).

**Verdict:** `rc > 1` is a scan error (exit 2). Otherwise the wrapper exits with HawkScan's own
code: `0` = no findings above policy threshold, `1` = findings above threshold. Because the runner
`exit`s with `SCAN_RC` at the end, **exit 0 is ambiguous between "scanned clean" and "skipped"** —
the warning block on stderr, and whether `<eid>/hawkscan.log` contains a real run, are what
distinguish them. This is the single most important thing to know when reading HawkScan output.

Findings are **not** mirrored locally: they live in the StackHawk dashboard for the configured
`applicationId`, and `hawkscan.log` is the local evidence that the run happened.

## 9. Exit-code matrix

| Outcome | gitleaks | trivy | zap | hawkscan |
| --- | --- | --- | --- | --- |
| scan ran, clean | `0` | `0` (0 findings ≥ severity) | `0` | `0` |
| scan ran, findings | `1` | `1` (any finding ≥ severity) | `1` (WARN or FAIL) | `1` (above policy) |
| tool missing / config problem | `2` | `2` | `2` (podman, target, root) | `2` (scan error only) |
| scan itself errored | `2` (`rc > 1` mapped) | `2` (`rc > 1` mapped) | `2` (`rc > 2` mapped) | `2` (`rc > 1` mapped) |
| **INCONCLUSIVE — do not trust the result** | `3` | — | — | — |
| **SKIPPED, fail-open** | — | — | — | `0` + stderr warning |
| install check: tool present | `0` | `0` | `0` | `0` (always, unless no runtime) |
| install check: tool missing | `1` | `1` | `1` (no podman) / `2` (pull failed) | `1` (no runtime) |

`gitleaks` is the only one of the four with an INCONCLUSIVE state, and it is the only one whose
"clean" result is gated on a self-test of the instrument (§11.4.201(7)(b) control needles, §11.4.273).

## 10. Honest limits

What these wrappers do **not** do — stated because a scanner's silence is routinely mistaken for
coverage:

1. **They do not scan for you.** §11.4.184(I)'s own honest boundary: the clause "mandates the
   tooling's presence and local runnability; it does NOT itself run a scan, does NOT claim any
   project has been scanned, and does NOT claim any finding from these tools has been triaged."
   Those are separate, per-project work items.
2. **A clean exit is not a clean project.** Each wrapper maximises the chance that its own verdict
   is real, but a rule set that does not contain a pattern cannot report it. Zero gitleaks findings
   means "gitleaks' rules did not match", not "there is no secret".
3. **Trivy's severity filter hides everything below it**, by design (section 6).
4. **ZAP's baseline is passive.** Active scanning is a different tool and a different risk profile;
   nothing here runs it.
5. **HawkScan cannot be verified by an agent.** "Configured" is never claimable from an install
   check alone — the install check's own PASS line says so: "presence here is not proof of validity".
   An install check exiting 0 for HawkScan means *scaffolded with a working fail-open guard*, never
   *an account exists* and never *a scan ran*.
6. **`zap` and `hawkscan` install checks have a network side effect.** With no cached image they run
   `podman pull` / `docker pull` (hundreds of MB). They are read-only against your source tree but
   they are not offline.
7. **Only `gitleaks` proves its own instrument.** The other three trust the tool's output format
   parsing; if a future tool release changed its JSON shape, `jq` would yield count 0 and the
   wrapper would report a clean PASS with no warning. That gap is **UNCONFIRMED** as a defect in
   practice — no such release has been observed here — but it is a real structural difference
   between `gitleaks` and the other three.
8. **`jac` fallback paths are weaker than the `jq` paths.** Without `jq`, findings are counted by
   grepping a field name; a finding whose JSON escapes that field name differently would be
   undercounted.
9. **The wrappers are not gates.** None of them names a `CM-*` token, and the recommended gates
   (`CM-GITLEAKS-INSTALLED`, `CM-TRIVY-INSTALLED`, `CM-ZAP-CONTAINER-AVAILABLE`,
   `CM-HAWKSCAN-SCAFFOLDED`) are named in the anchor but their gate code is a separate work item —
   §11.4.184(I) states that plainly, so an agent must not claim those gates exist.

## 11. Reference tables

### Files per directory (measured 2026-12-04)

| Directory | `*_lib.sh` | `*_install_check.sh` | `*_run_scan.sh` | Other |
| --- | --- | --- | --- | --- |
| `scripts/gitleaks/` | `gitleaks_lib.sh` (40 lines) | `gitleaks_install_check.sh` (42) | `gitleaks_run_scan.sh` (278) | — |
| `scripts/trivy/` | `trivy_lib.sh` (39) | `trivy_install_check.sh` (42) | `trivy_run_scan.sh` (111) | — |
| `scripts/zap/` | `zap_lib.sh` (42) | `zap_install_check.sh` (47) | `zap_run_scan.sh` (113) | — |
| `scripts/hawkscan/` | `hawkscan_lib.sh` (73) | `hawkscan_install_check.sh` (68) | `hawkscan_run_scan.sh` (125) | `README.md`, `stackhawk.yml.example` |

### Library functions

| Library | Functions |
| --- | --- |
| `gitleaks_lib.sh` | `gl_project_root`, `gl_log`, `gl_err`, `gl_have_gitleaks`, `gl_evidence_dir` |
| `trivy_lib.sh` | `tv_project_root`, `tv_log`, `tv_err`, `tv_have_trivy`, `tv_severity`, `tv_evidence_dir` |
| `zap_lib.sh` | `zap_project_root`, `zap_log`, `zap_err`, `zap_have_podman`, `zap_image`, `zap_evidence_dir` |
| `hawkscan_lib.sh` | `hs_project_root`, `hs_log`, `hs_err`, `hs_image`, `hs_have_runtime`, `hs_runtime`, `hs_config_path`, `hs_ready`, `hs_evidence_dir` |

`hawkscan_lib.sh` also carries `hs_ready`, the fail-open predicate (0 = ready to scan, 1 = not
ready; the caller must print the warning and exit 0, never non-zero). `hawkscan_run_scan.sh` does
not currently call `hs_ready` — it inlines the same four checks in sequence so each one can print
its own specific remedy. Both paths exist; they are kept in step by hand.

### Where the mandate lives

| Question | Answer |
| --- | --- |
| Which anchor mandates these four? | §11.4.184(I) |
| Is there a new anchor number? | No — §11.4.184(I) is an extension of §11.4.184 |
| Why are they absent from `helix-deps.yaml`? | None is a git-clonable source dependency (stated in the anchor) |
| Which is the release blocker? | The three open-source tools. HawkScan's bar is "correctly scaffolded with a fail-open credential guard", never "scanned" |
