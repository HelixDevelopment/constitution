# Security Scanners Guide — task by task

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-21T11:05:00Z (structural replacement note); 2026-12-04T18:26:44Z |
| Status | active |
| Status summary | The jobs people actually do with the four §11.4.184(I) scanner wrappers: prove a tool is installed, run each scan, read its answer without being fooled, keep the evidence, and say honestly what was and was not covered. |
| Authority | The scripts govern; this guide is organised by task. Read [the manual](../manuals/security_scanners_manual.md) once for the model, then work from here. |
| Scope | Universal (§11.4.17). Commands are written for a project that consumed this submodule; the constitution's own paths are shown as `submodules/constitution/...` where a consumer needs them. |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

> **Structural replacement (2026-12-21, PROVISIONAL):** `gitleaks_run_scan.sh` and `history_secret_scan.sh` now delegate to `scripts/security/lib/scan_engine.py`. Changes: every object is scanned (replace refs, non-commit refs, tag chains, orphans), own orphan/wrapper/message findings FAIL (D1), `gitleaks:allow` never hides (D3), only a reviewed `-i` is honoured (D4), the default path allowlist and the whole-line `generic-api-key` entries are removed (D14, D15), shallow sources are BLIND. Details: `docs/scripts/scan_engine.md`.

## Table of contents

- [Contents](#contents)
- [Task 1 — Prove a scanner is installed before blaming a scan](#task-1-prove-a-scanner-is-installed-before-blaming-a-scan)
- [Task 2 — Scan a repository for secrets across its full history](#task-2-scan-a-repository-for-secrets-across-its-full-history)
- [Task 3 — Read a gitleaks verdict without being fooled](#task-3-read-a-gitleaks-verdict-without-being-fooled)
- [Task 4 — Scan dependencies for vulnerabilities at a severity you chose](#task-4-scan-dependencies-for-vulnerabilities-at-a-severity-you-chose)
- [Task 5 — Scan a locally running web target with ZAP](#task-5-scan-a-locally-running-web-target-with-zap)
- [Task 6 — Decide whether HawkScan applies, and set it up](#task-6-decide-whether-hawkscan-applies-and-set-it-up)
- [Task 7 — Pick the right secret-scanning tool of the two](#task-7-pick-the-right-secret-scanning-tool-of-the-two)
- [Task 8 — Keep and re-read the evidence a month later](#task-8-keep-and-re-read-the-evidence-a-month-later)
- [Task 9 — State coverage honestly in a report or a release note](#task-9-state-coverage-honestly-in-a-report-or-a-release-note)
- [Task 10 — Fix a scan that reports zero findings suspiciously fast](#task-10-fix-a-scan-that-reports-zero-findings-suspiciously-fast)


Related: [security scanners manual](../manuals/security_scanners_manual.md) · [security scanners FAQ](../faq/security_scanners_faq.md) · [security hardening scripts](security_hardening_scripts.md) (the *other* security tools under `scripts/security/`, a different set)

## Contents

- [Task 1 — Prove a scanner is installed before blaming a scan](#task-1--prove-a-scanner-is-installed-before-blaming-a-scan)
- [Task 2 — Scan a repository for secrets across its full history](#task-2--scan-a-repository-for-secrets-across-its-full-history)
- [Task 3 — Read a gitleaks verdict without being fooled](#task-3--read-a-gitleaks-verdict-without-being-fooled)
- [Task 4 — Scan dependencies for vulnerabilities at a severity you chose](#task-4--scan-dependencies-for-vulnerabilities-at-a-severity-you-chose)
- [Task 5 — Scan a locally running web target with ZAP](#task-5--scan-a-locally-running-web-target-with-zap)
- [Task 6 — Decide whether HawkScan applies, and set it up](#task-6--decide-whether-hawkscan-applies-and-set-it-up)
- [Task 7 — Pick the right secret-scanning tool of the two](#task-7--pick-the-right-secret-scanning-tool-of-the-two)
- [Task 8 — Keep and re-read the evidence a month later](#task-8--keep-and-re-read-the-evidence-a-month-later)
- [Task 9 — State coverage honestly in a report or a release note](#task-9--state-coverage-honestly-in-a-report-or-a-release-note)
- [Task 10 — Fix a scan that reports zero findings suspiciously fast](#task-10--fix-a-scan-that-reports-zero-findings-suspiciously-fast)

---

## Task 1 — Prove a scanner is installed before blaming a scan

Each directory has an install check. Run it first; it prints the observed version, which is the
§11.4.108 install/ARTIFACT-layer evidence you will want in the report.

```bash
bash submodules/constitution/scripts/gitleaks/gitleaks_install_check.sh
bash submodules/constitution/scripts/trivy/trivy_install_check.sh
bash submodules/constitution/scripts/zap/zap_install_check.sh
bash submodules/constitution/scripts/hawkscan/hawkscan_install_check.sh
```

What each answers, and its exit codes:

| Check | `0` | `1` | `2` |
| --- | --- | --- | --- |
| `gitleaks` | on PATH, `--version` produced a line | not on PATH, or `--version` was empty | — |
| `trivy` | on PATH, `--version` produced a line | not on PATH, or `--version` was empty | — |
| `zap` | `podman` present and the image cached or pulled | `podman` missing | image pull failed |
| `hawkscan` | container runtime present (always, otherwise) | no `podman` and no `docker` | — |

Two of these have a side effect you should know before running them on a metered link: with no
cached image, `zap_install_check.sh` and `hawkscan_install_check.sh` run `podman pull` /
`docker pull` (hundreds of MB). Neither touches your source tree.

`hawkscan_install_check.sh` has one more property, by mandate: its credential half **never** fails
the run. It exits `0` with a `WARN` line when `HAWK_API_KEY` is unset, when `stackhawk.yml` is
missing, or when the placeholder `applicationId` is still in place. That is §11.4.184(I)'s
fail-open rule, and it is why a HawkScan install check passing tells you *scaffolded*, never
*scanned*.

If you are installing for the first time, each failing check prints its own remedy — a package
manager line for gitleaks/trivy, the upstream release URL, or the podman requirement. No account is
needed for gitleaks, Trivy or ZAP.

## Task 2 — Scan a repository for secrets across its full history

From the repository you want scanned:

```bash
bash submodules/constitution/scripts/gitleaks/gitleaks_run_scan.sh .
```

The wrapper runs `gitleaks detect` against the full history. Everything after `--` is forwarded to
gitleaks, so a narrower or wider history is one flag away:

```bash
# only the last 50 commits, and only the current tree's tracked files
bash submodules/constitution/scripts/gitleaks/gitleaks_run_scan.sh . -- --log-opts="-50"

# a project-local ruleset
GITLEAKS_CONFIG=./.gitleaks.toml bash submodules/constitution/scripts/gitleaks/gitleaks_run_scan.sh .
```

If `GITLEAKS_CONFIG` is unset and `<root>/.gitleaks.toml` exists, that file is used automatically;
otherwise gitleaks runs on its built-in rules.

Before scanning anything, the wrapper performs its own instrument self-test — four control needles
in a throwaway repository under `${TMPDIR:-/tmp}` — and only then runs the git pre-flight. Both are
described in [manual §5.2](../manuals/security_scanners_manual.md#52-two-pre-flight-gates-both-able-to-return-inconclusive).
You do not invoke them; you read their result in the sign-off lines:

```text
[gitleaks] control needles: -diff=1 textconv=1 merge=1 negative=0
```

All three needles found and the negative control absent is the only shape that lets the scan
continue. Anything else stops the run at exit `3`.

## Task 3 — Read a gitleaks verdict without being fooled

Three outcomes, and only two of them are answers:

| Exit | Meaning | What you do |
| --- | --- | --- |
| `0` | The scan ran, the instrument self-test passed, git read the whole history, **zero** leaks matched | Trust it as far as the rule set goes (see task 9) |
| `1` | The same, but one or more leaks matched | Read `findings.json`; each finding names rule, file, commit and line |
| `3` | **INCONCLUSIVE.** Either a control needle was not seen, or git could not read the whole history | Do **not** record a result. Fix the cause and re-run |
| `2` | gitleaks missing, or the scan itself errored | Read the tail of `gitleaks.log`, which the wrapper prints |

Exit `3` is the one that matters. It exists because two measured false-PASS shapes were found in
this tool's history:

- git attributes (`-diff`, `binary`, a textconv that prints nothing) hide added lines from
  `git log -p`, so gitleaks never sees them and exits `0` with zero leaks;
- a shallow clone makes gitleaks' own `git log` fail, and it then scans zero commits and exits `0`.

When the clone really is shallow the wrapper says so and gives the remedy:

```text
[gitleaks] the repository is shallow: fetch the full history (git fetch --unshallow) and scan again
```

Do exactly that, then re-run. Do not "note it and move on" — an INCONCLUSIVE run is not a clean
run, and recording it as clean is the bluff §11.4 forbids.

## Task 4 — Scan dependencies for vulnerabilities at a severity you chose

```bash
# default: CRITICAL,HIGH against the filesystem
bash submodules/constitution/scripts/trivy/trivy_run_scan.sh .

# widen the net, and skip a noisy directory
TRIVY_SEVERITY=CRITICAL,HIGH,MEDIUM \
  bash submodules/constitution/scripts/trivy/trivy_run_scan.sh . -- --skip-dirs node_modules
```

The severity filter is what you are choosing, and it cuts both ways: `TRIVY_SEVERITY` is passed to
`--severity`, so findings below it are **not written at all**. A green run at `CRITICAL,HIGH` is not
a statement about `MEDIUM` and `LOW`.

Read the verdict from the wrapper, which derives it from the JSON rather than from Trivy's exit
status (Trivy exits `0` even with findings unless you add `--exit-code`):

| Exit | Meaning |
| --- | --- |
| `0` | Scan completed, zero findings at or above the chosen severity |
| `1` | Scan completed, one or more findings at or above the chosen severity |
| `2` | Trivy missing, the root is not a directory, or the scan errored (the wrapper prints the log tail) |

The count and the exact filter are printed in the report so a later reader can reproduce the claim:

```text
PASS: Trivy scan completed — 0 real CRITICAL,HIGH-severity finding(s)
      [evidence: <project-root>/qa-results/trivy/<ts>]
```

The vulnerability database is pulled on first use and cached, so the first run of the day is slower
and needs the network; later runs work offline from the cache.

## Task 5 — Scan a locally running web target with ZAP

ZAP needs a target that is reachable from inside the container. The wrapper uses `--network host`,
so a loopback URL on Linux works.

```bash
# 1. start the thing you are scanning, then
ZAP_TARGET=http://127.0.0.1:8080 \
  bash submodules/constitution/scripts/zap/zap_run_scan.sh .
```

Common refinements, all forwarded after `--`:

```bash
# fail on warnings too, with a short scan budget
ZAP_TARGET=http://127.0.0.1:8080 \
  bash submodules/constitution/scripts/zap/zap_run_scan.sh . -- -m 5 -I
```

Exit codes:

| Exit | Meaning |
| --- | --- |
| `0` | `zap-baseline.py` exited `0`: no WARN and no FAIL alerts |
| `1` | `zap-baseline.py` exited `1` (WARN present) or `2` (FAIL present) — this wrapper folds both to `1` |
| `2` | `podman` missing, `ZAP_TARGET` unset, root not a directory, or the scan itself errored (`rc > 2`) |

The printed line keeps the tool's own code so the WARN/FAIL distinction is not lost:

```text
FAIL: ZAP baseline scan completed — 3 real alert(s) (rc=1)
```

Remember what a baseline scan is: `zap-baseline.py` is **passive**. It spiders and inspects
responses; it does not perform active attacks. An empty baseline result is not an "app is secure"
statement.

## Task 6 — Decide whether HawkScan applies, and set it up

HawkScan is the one tool in the set that cannot be made to work by an agent. Decide first, then act:

- **Do you have, or can you get, a StackHawk account?** The free tier requires an interactive web
  signup with email verification. No script here can do it.
- **Do you need a second DAST scanner when you already have ZAP?** HawkScan adds corporate policy
  and dashboard reporting. ZAP covers the local passive case with no account.

If the answer is yes, the two manual steps — API key, then per-project Application — are in
`submodules/constitution/scripts/hawkscan/README.md`, which ships with the tool. Do not duplicate
them by memory; that file is the authority and it is versioned with the code.

Once set up:

```bash
export HAWK_API_KEY="..."            # runtime only, never committed (§11.4.10)
cp submodules/constitution/scripts/hawkscan/stackhawk.yml.example ./stackhawk.yml
# edit stackhawk.yml: real applicationId, real app.host
bash submodules/constitution/scripts/hawkscan/hawkscan_run_scan.sh .
```

If any prerequisite is missing the runner prints a boxed warning and **exits 0** — it never blocks
you. That means:

> **Exit `0` from `hawkscan_run_scan.sh` is ambiguous.** It is either "scanned, clean" or "skipped".
> Check the warning block on stderr, and check that `<eid>/hawkscan.log` holds a real run, before
> writing "HawkScan passed" anywhere.

Findings are not mirrored locally. They live in the StackHawk dashboard for the configured
`applicationId`; the local evidence file says so.

## Task 7 — Pick the right secret-scanning tool of the two

There are two different secret scanners in this constitution, and mixing them up produces wrong
claims:

| | `scripts/gitleaks/gitleaks_run_scan.sh` | `scripts/security/history_secret_scan.sh` |
| --- | --- | --- |
| Scope | The local tree you point it at | One repository across **all** its remotes, via `git clone --mirror` plus a fetch of every other URL |
| Needs the network | No | Yes — it clones and fetches |
| Needs the real gitleaks binary | Yes | No: it has an `--exact-only` mode, and its gitleaks calls are currently exercised only with a fake binary |
| Control needles | 4 (`-diff`, textconv, merge, negative) | 5 (`pos`, `merge`, `neg`, `attr`, `tconv`) |
| Status | Wraps the real tool, real binary required | **PROVISIONAL** — a run with the real gitleaks binary is owed |
| Use it when | You want a scan of the working repository now | You want one object store holding every forge's history, plus an exact-match pass |

The second tool's own documentation is
[security hardening scripts](security_hardening_scripts.md), including its replace-ref (CON-425),
attribute (CON-453) and shallow-mirror handling. Do not describe one tool's coverage as the other's.

## Task 8 — Keep and re-read the evidence a month later

Every run leaves a UTC-timestamped directory under `<project-root>/qa-results/<tool>/`:

```text
qa-results/gitleaks/20261204T181816Z/findings.json
qa-results/trivy/20261204T181816Z/findings.json
qa-results/zap/20261204T181816Z/zap-report.json
qa-results/hawkscan/20261204T181816Z/hawkscan.log
```

Each carries a `*_SCAN_REPORT.md` generated by the wrapper, with its own `**Revision:** 1` header,
the project root, the tool version and the real finding count. To answer "what did we know on that
date":

```bash
# the newest scan of each tool, newest first
ls -1dt qa-results/*/*/ | head

# re-read one report without re-running anything
sed -n '1,30p' qa-results/trivy/20261204T181816Z/TRIVY_SCAN_REPORT.md
```

Two habits worth keeping: commit the report (not just the JSON) when a scan backs a release claim,
and never overwrite an evidence directory by hand — re-running creates a new timestamp, which is the
point.

## Task 9 — State coverage honestly in a report or a release note

§11.4.184(I) is explicit that the clause "does NOT itself run a scan, does NOT claim any project has
been scanned, and does NOT claim any finding from these tools has been triaged". So a coverage
sentence needs all three of: what ran, at what settings, and what it cannot see.

Weak, and forbidden:

> Security: gitleaks, Trivy, ZAP and HawkScan pass.

Defensible:

> `gitleaks` full-history scan at commit `<sha>`: 0 findings, instrument self-test passed
> (4/4 needles, negative control absent) — evidence `qa-results/gitleaks/20261204T181816Z/`.
> `trivy fs` at `CRITICAL,HIGH` only: 0 findings; `MEDIUM`/`LOW` not scanned.
> ZAP baseline (passive, no active attacks) against `http://127.0.0.1:8080`: 3 alerts. HawkScan not
> run — no StackHawk account on this host, which is a §11.4.184(I) operator setup gap, not a
> failure; see `qa-results/hawkscan/<ts>/hawkscan.log`.
> No finding has been triaged yet; triage is a separate tracked item.

That form makes the gaps visible instead of letting a green word imply coverage that does not exist.

## Task 10 — Fix a scan that reports zero findings suspiciously fast

Run these in order; each has a distinct signature, so do not skip to the last one.

1. **Was the instrument proven?** For gitleaks, find the `control needles:` line in the output or in
   the evidence directory. Missing needles on a run that still exited `0` would be a wrapper bug —
   report it, do not work around it.
2. **Did git actually read the history?** `<eid>/git_preflight.err` must be empty, and
   `git -C <root> rev-parse --git-common-dir` should not point at a directory containing `shallow`.
3. **Was the history there to read?** A `--depth 1` CI checkout makes a full-history secret scan
   meaningless. Either fetch the history, or scan the exact truth you have and say so.
4. **Was the severity filter the reason?** For Trivy, re-run with `TRIVY_SEVERITY` widened before
   concluding "no vulnerabilities".
5. **Was the target reachable?** For ZAP, confirm the URL answers from the host first;
   `curl -sS -o /dev/null -w '%{http_code}\n' "$ZAP_TARGET"` is enough. A 000 means nothing was
   scanned.
6. **Was it skipped?** For HawkScan, exit `0` may have been the fail-open skip. Look for the boxed
   `HawkScan SKIPPED` warning.

If all six are clean and the result is still zero, the result is real *for the tool's rule set at
that moment* — which is exactly as far as any of these four tools can take you.
