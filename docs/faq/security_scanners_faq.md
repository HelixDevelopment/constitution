# Security Scanners FAQ

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-21T11:05:00Z (structural replacement note); 2026-12-04T18:26:44Z |
| Status | active |
| Status summary | Short answers to the questions people actually ask about `scripts/gitleaks/`, `scripts/trivy/`, `scripts/zap/` and `scripts/hawkscan/`, each tied to the script or anchor that settles it. |
| Authority | The scripts govern, and §11.4.184(I) sets the mandate. §11.4.69 (sink-side evidence), §11.4.6 (honest boundary), §11.4.10 (credentials), §11.4.161 (rootless). |
| Scope | Universal (§11.4.17). |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

> **Structural replacement (2026-12-21, PROVISIONAL):** `gitleaks_run_scan.sh` and `history_secret_scan.sh` now delegate to `scripts/security/lib/scan_engine.py`. Changes: every object is scanned (replace refs, non-commit refs, tag chains, orphans), own orphan/wrapper/message findings FAIL (D1), `gitleaks:allow` never hides (D3), only a reviewed `-i` is honoured (D4), the default path allowlist and the whole-line `generic-api-key` entries are removed (D14, D15), shallow sources are BLIND. Details: `docs/scripts/scan_engine.md`.

## Table of contents

- [Contents](#contents)
- [Concepts](#concepts)
  - [Which four tools does §11.4.184(I) mandate?](#which-four-tools-does-114184i-mandate)
  - [Why four directories rather than one `scripts/security/`?](#why-four-directories-rather-than-one-scriptssecurity)
  - [Where is the `*_container.sh` and the compose file the anchor mentions?](#where-is-the-_containersh-and-the-compose-file-the-anchor-mentions)
  - [Are these git submodules?](#are-these-git-submodules)
  - [Can an agent "configure" HawkScan?](#can-an-agent-configure-hawkscan)
- [Running the scans](#running-the-scans)
  - [Is there one command that runs all four?](#is-there-one-command-that-runs-all-four)
  - [Do the runners need to run from the repository root?](#do-the-runners-need-to-run-from-the-repository-root)
  - [How do I pass extra flags to the underlying tool?](#how-do-i-pass-extra-flags-to-the-underlying-tool)
  - [Can two scanners run at the same time?](#can-two-scanners-run-at-the-same-time)
  - [Does the ZAP install check change anything?](#does-the-zap-install-check-change-anything)
- [Exit codes](#exit-codes)
  - [What does exit 3 mean, and which tool can produce it?](#what-does-exit-3-mean-and-which-tool-can-produce-it)
  - [Why does the ZAP wrapper return 1 for a WARN when the tool distinguishes WARN from FAIL?](#why-does-the-zap-wrapper-return-1-for-a-warn-when-the-tool-distinguishes-warn-from-fail)
  - [Trivy found nothing but exited 0 with findings earlier. Why?](#trivy-found-nothing-but-exited-0-with-findings-earlier-why)
  - [`hawkscan_run_scan.sh` exited 0. Did it scan?](#hawkscan_run_scansh-exited-0-did-it-scan)
  - [An install check exited 0 for HawkScan. Is HawkScan working?](#an-install-check-exited-0-for-hawkscan-is-hawkscan-working)
- [gitleaks and history reading](#gitleaks-and-history-reading)
  - [Why does the wrapper unset git environment variables before scanning?](#why-does-the-wrapper-unset-git-environment-variables-before-scanning)
  - [What are the "control needles" and why are there four?](#what-are-the-control-needles-and-why-are-there-four)
  - [Why force `--text --no-textconv -m` at all?](#why-force---text---no-textconv--m-at-all)
  - [Why set `GIT_GRAFT_FILE` to a path that cannot exist?](#why-set-git_graft_file-to-a-path-that-cannot-exist)
  - [Can I point it at a different history range?](#can-i-point-it-at-a-different-history-range)
  - [A shallow clone makes it exit 3. Can I just scan anyway?](#a-shallow-clone-makes-it-exit-3-can-i-just-scan-anyway)
- [HawkScan and credentials](#hawkscan-and-credentials)
  - [Where does `HAWK_API_KEY` come from?](#where-does-hawk_api_key-come-from)
  - [What exactly makes the runner skip?](#what-exactly-makes-the-runner-skip)
  - [Why is failing open the correct behaviour here?](#why-is-failing-open-the-correct-behaviour-here)
  - [Where do HawkScan's findings go?](#where-do-hawkscans-findings-go)
- [Evidence](#evidence)
  - [What is in a `qa-results/<tool>/<ts>/` directory?](#what-is-in-a-qa-resultstoolts-directory)
  - [Why does each report carry its own `**Revision:** 1` header?](#why-does-each-report-carry-its-own-revision-1-header)
  - [Should I commit the evidence directory?](#should-i-commit-the-evidence-directory)
  - [Is `jq` required?](#is-jq-required)
- [What these tools do *not* do](#what-these-tools-do-not-do)
  - [Do these wrappers count as gates?](#do-these-wrappers-count-as-gates)
  - [Does a clean run mean the project is secure?](#does-a-clean-run-mean-the-project-is-secure)
  - [Does ZAP actively attack my app?](#does-zap-actively-attack-my-app)
  - [Does Trivy scan my source code for logic bugs?](#does-trivy-scan-my-source-code-for-logic-bugs)
  - [Does the gitleaks wrapper replace `credential_scan_lib.sh`?](#does-the-gitleaks-wrapper-replace-credential_scan_libsh)


Related: [security scanners manual](../manuals/security_scanners_manual.md) · [security scanners guide](../guides/security_scanners_guide.md)

## Contents

- [Concepts](#concepts)
- [Running the scans](#running-the-scans)
- [Exit codes](#exit-codes)
- [gitleaks and history reading](#gitleaks-and-history-reading)
- [HawkScan and credentials](#hawkscan-and-credentials)
- [Evidence](#evidence)
- [What these tools do *not* do](#what-these-tools-do-not-do)

## Concepts

### Which four tools does §11.4.184(I) mandate?

HawkScan, OWASP ZAP, gitleaks and Trivy. Three are open-source and fully local; HawkScan is
SaaS-backed. The clause lists each with its own constraints. See
[manual §1](../manuals/security_scanners_manual.md#1-what-these-four-directories-are).

### Why four directories rather than one `scripts/security/`?

Because `scripts/security/` already exists and holds **different** tools — forge branch protection,
a GitHub Actions inventory, and `history_secret_scan.sh`. §11.4.184(I) specifies the
`scripts/<tool>/` shape so each scanner has its own lib, install check and runner. The two sets are
separate on purpose; see
[task 7](../guides/security_scanners_guide.md#task-7--pick-the-right-secret-scanning-tool-of-the-two).

### Where is the `*_container.sh` and the compose file the anchor mentions?

Not present for any of the four, and that is correct. §11.4.184(I) names that file for tools that
need a local **server** — the shape `scripts/sonarqube/` uses. None of these four needs one: ZAP and
HawkScan are one-shot `--rm` container runs, and `zap_lib.sh` says so explicitly. The only scanner
with a persistent service in this repository is SonarQube, which has its own directory.

### Are these git submodules?

No, and the anchor states why: none of the four is distributed as a clonable source repository that
`helix-deps.yaml` (§11.4.31) could pin. Three ship prebuilt binaries or container images; HawkScan
has no source repository at all. Absence from `helix-deps.yaml` is compliance, not an omission.

### Can an agent "configure" HawkScan?

No. Two steps are irreducibly manual and interactive: creating a StackHawk account (web signup with
email verification) and creating one Application per scanned project (which issues the
`applicationId`). The anchor's compliance bar for HawkScan is therefore "correctly scaffolded with a
fail-open credential guard", never "scanned".

## Running the scans

### Is there one command that runs all four?

No. Each is a separate runner with its own prerequisites — two need no network, one needs a local
target URL, one needs an account. Running them as one batch would hide exactly the per-tool gaps the
honest report has to state. See [task 9](../guides/security_scanners_guide.md#task-9--state-coverage-honestly-in-a-report-or-a-release-note).

### Do the runners need to run from the repository root?

No. The first argument is the project root; with no argument the invocation directory (`$PWD`) is
used. All four `*_project_root` helpers behave the same way, which is the §11.4.177
invocation-directory rule.

### How do I pass extra flags to the underlying tool?

After `--`. Everything after it is forwarded verbatim:

```bash
bash submodules/constitution/scripts/trivy/trivy_run_scan.sh . -- --skip-dirs node_modules
```

Two caveats: only the **first** bare argument is taken as the project root (later bare arguments are
ignored), and for gitleaks the wrapper injects three forced options into your `--log-opts` **before**
its first `--` token, because after that token every word is a pathspec.

### Can two scanners run at the same time?

Nothing in the wrappers prevents it — they share no lock. They do share `podman`, so two container
scans serialise on the runtime rather than on each other's state. Evidence directories are keyed by
UTC timestamp to the second, so two runs of the *same* tool started within the same second would
collide; space them out or accept the second run overwriting files in that directory.

### Does the ZAP install check change anything?

Yes, one thing: with no cached image it pulls `docker.io/zaproxy/zap-stable`, several hundred MB.
The HawkScan check does the same for `docker.io/stackhawk/hawkscan`. Neither writes to your source
tree, but neither is offline. gitleaks and Trivy checks only read `PATH` and run `--version`.

## Exit codes

### What does exit 3 mean, and which tool can produce it?

Only gitleaks, and it means **INCONCLUSIVE**: either a control needle was not seen, or git could not
read the whole history. It is not a pass and it is not a failure — it means the result cannot be
trusted. See
[manual §5.2](../manuals/security_scanners_manual.md#52-two-pre-flight-gates-both-able-to-return-inconclusive).

### Why does the ZAP wrapper return 1 for a WARN when the tool distinguishes WARN from FAIL?

Because the wrapper folds ZAP's `1` (WARN) and `2` (FAIL) into its own `1`. The tool's own code is
still printed — the line reads `FAIL: ZAP baseline scan completed — 3 real alert(s) (rc=1)` — so the
distinction is available to whoever reads it. Treat any non-zero ZAP result as "alerts present" and
look at the count.

### Trivy found nothing but exited 0 with findings earlier. Why?

Because raw Trivy exits `0` even when it finds vulnerabilities, unless you add `--exit-code`. The
wrapper never trusts that: it treats `rc > 1` as a scan error and derives the verdict from the JSON
count. That is why a Trivy `0` from this wrapper really does mean zero findings at your chosen
severity.

### `hawkscan_run_scan.sh` exited 0. Did it scan?

Maybe not. Exit `0` is either "scanned, nothing above policy" or "skipped, fail-open". The boxed
warning on stderr and whether `<eid>/hawkscan.log` contains a real run are what tell them apart.
This is the single most important thing to check before writing "HawkScan passed".

### An install check exited 0 for HawkScan. Is HawkScan working?

It is *scaffolded*. The check's own PASS line says presence "is not proof of validity" — whether the
key and `applicationId` are valid is only known when a real scan reaches StackHawk's backend. And
`hawkscan_install_check.sh` exits `0` even when `HAWK_API_KEY` is unset, by design.

## gitleaks and history reading

### Why does the wrapper unset git environment variables before scanning?

A caller's `GIT_DIR`, `GIT_WORK_TREE`, `GIT_OBJECT_DIRECTORY` and the rest would point the scan at a
different repository than the one named on the command line. The scrub list is
`CL_GIT_SCRUB_VARS` from `scripts/lib/constitution_layout.sh`, so there is one list, not two.

### What are the "control needles" and why are there four?

They are positive and negative controls inside a throwaway repository built under
`${TMPDIR:-/tmp}/glrs_selfcheck.*`, scanned by the **same binary in the same environment** as the
real run. `-diff` proves `--text` works, the textconv needle proves `--no-textconv` works, the merge
needle proves `-m` works, and the plain-text file must **not** be found. Values are random per run
and never printed. Missing needles ⇒ exit `3`.

### Why force `--text --no-textconv -m` at all?

Each closes a measured false-PASS. A path marked `-diff` or `binary` prints as "Binary files
differ", and a textconv driver can print nothing, so gitleaks never sees the added lines and exits
`0`; `--text` and `--no-textconv` defeat both. Without `-m`, `git log -p` prints no diff for merges
at all, so a secret that exists only in an "evil merge" is invisible.

### Why set `GIT_GRAFT_FILE` to a path that cannot exist?

Because **any** existing graft file, `/dev/null` included, makes git print a deprecation hint on
stderr, after which gitleaks stops reading the history and reports zero leaks. A non-existent path
gives git nothing to complain about.

### Can I point it at a different history range?

Yes, via `--log-opts` after `--`. Be aware that supplying `--log-opts` **replaces** gitleaks' own
default (`--full-history --all --diff-filter=tuxdb`), so a narrow range is a deliberate coverage
reduction you should state in any report.

### A shallow clone makes it exit 3. Can I just scan anyway?

You can pass `--no-git` to scan the working tree only — but that skips history entirely and the git
pre-flight is skipped with it. The honest options are `git fetch --unshallow` and re-run, or record
that the scan covered only the current tree.

## HawkScan and credentials

### Where does `HAWK_API_KEY` come from?

An environment variable, at runtime, only (§11.4.10). Never a committed file. The runner passes it
into the container as `-e HAWK_API_KEY=...` and never prints it.

### What exactly makes the runner skip?

Four conditions, each with its own message: `HAWK_API_KEY` unset; no `stackhawk.yml` at the resolved
path; the placeholder `REPLACE_WITH_REAL_STACKHAWK_APPLICATION_ID` still present; no `podman` and no
`docker`. All four exit `0` with a boxed warning.

### Why is failing open the correct behaviour here?

Because §11.4.184(I) says a missing third-party credential is an *operator setup gap*, never a build
or gate failure. Failing closed would block every build on a commercial account an agent cannot
create. The anchor's own honest boundary forbids the opposite error too: a project without the
account must show the warning, "never a fabricated pass".

### Where do HawkScan's findings go?

To the StackHawk dashboard, for the configured `applicationId`. Nothing mirrors them locally;
`hawkscan.log` is the local evidence that the run happened, and `HAWKSCAN_SCAN_REPORT.md` records
the config path, image and exit code.

## Evidence

### What is in a `qa-results/<tool>/<ts>/` directory?

gitleaks: `findings.json`, `GITLEAKS_SCAN_REPORT.md`, `gitleaks.log`, `git_preflight.err`.
Trivy: `findings.json`, `TRIVY_SCAN_REPORT.md`, `trivy.log`.
ZAP: `zap-report.json`, `zap-report.html`, `ZAP_SCAN_REPORT.md`, `zap.log`.
HawkScan: `HAWKSCAN_SCAN_REPORT.md`, `hawkscan.log`.
Full table: [manual §3](../manuals/security_scanners_manual.md#3-where-evidence-lands).

### Why does each report carry its own `**Revision:** 1` header?

Because the generated `*_SCAN_REPORT.md` is itself a tracked Markdown document, so the §11.4.44
header rule applies to it. The wrapper writes that header, not a human.

### Should I commit the evidence directory?

Commit the `*_SCAN_REPORT.md` when the scan backs a claim in a release note or an issue; the raw JSON
is bulky and can normally stay out of the tree. Whatever you choose, do not edit a report to make it
read better — re-run the scan.

### Is `jq` required?

No, but it changes how the count is derived. With `jq` present the count comes from the JSON
structure; without it the wrapper greps a field name (`"VulnerabilityID"`, `"alertRef"`,
`"RuleID"`). The grep fallback is weaker if a tool changes its escaping. Install `jq`.

## What these tools do *not* do

### Do these wrappers count as gates?

No. None of them names a `CM-*` token. The recommended gates in §11.4.184(I) —
`CM-GITLEAKS-INSTALLED`, `CM-TRIVY-INSTALLED`, `CM-ZAP-CONTAINER-AVAILABLE`,
`CM-HAWKSCAN-SCAFFOLDED` — are named but their gate code is a separate work item, and the anchor
says so explicitly. An agent must not claim those gates exist.

### Does a clean run mean the project is secure?

No. A clean run means the tool's rule set did not match. §11.4.184(I) also states the clause does
not claim any project has been scanned and does not claim any finding has been triaged — those are
separate per-project work items.

### Does ZAP actively attack my app?

Not this runner. `zap-baseline.py` is passive: it spiders and inspects responses. Active scanning is
a different mode with a different risk profile and is not wired here.

### Does Trivy scan my source code for logic bugs?

No. Trivy covers dependency vulnerabilities, container images and IaC misconfiguration. Source-level
static analysis is SonarQube's job under this same anchor family, and it lives in
`scripts/sonarqube/`.

### Does the gitleaks wrapper replace `credential_scan_lib.sh`?

No. `gitleaks_lib.sh` says it complements and does not replace the pre-commit-hook-seam detector, and
that no prior anchor declares that detector exclusive — so both run. They look at different seams: a
pre-commit hook sees what is about to be committed, a full-history scan sees what already was.
