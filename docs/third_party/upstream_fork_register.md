# Third-party defect candidates and upstream fork register

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T19:30:00Z |
| Status | active |
| Status summary | Candidate third-party defects TP-01..TP-09 from read-only research, plus read-only upstream verification of TP-01 (pi-multi-account) and TP-03 (ory/lumen). No fork exists, no upstream issue or PR has been posted. |
| Authority | Constitution §11.4.305 (fork-fix-contribute-return), §11.4.302(A), §11.4.270 (existence verdicts), §11.4.288(A). Where this document and the constitution differ, the constitution wins. |
| Scope | Project-local DATA (§11.4.35). The machine-readable fork-pin register is `docs/dependencies/upstream_forks.tsv` (header-only today). |
| Issues | none |
| Issues summary | no fork pin exists, so no register row is owed yet |
| Fixed | none |
| Fixed summary | n/a |
| Continuation | Next step: operator decision on the first real fork-fix (see Recommendation). All upstream facts below were read 2026-12-07 with read-only `gh` calls (token unset in the environment of every call, never printed). |

## Table of contents

- [1. Candidate register TP-01..TP-09](#1-candidate-register-tp-01tp-09)
- [2. Upstream verification: TP-01 pi-multi-account](#2-upstream-verification-tp-01-pi-multi-account)
- [3. Upstream verification: TP-03 ory/lumen](#3-upstream-verification-tp-03-orylumen)
- [4. Honest gaps (UNKNOWN / UNCONFIRMED)](#4-honest-gaps-unknown--unconfirmed)
- [5. Recommendation: first fork-fix PR](#5-recommendation-first-fork-fix-pr)

## 1. Candidate register TP-01..TP-09

Lifecycle state is the §11.4.305(F) vocabulary; every row below is `detected` (none is forked). Licence column is from the upstream LICENSE file or npm field where read; otherwise UNKNOWN. Excluded as not third-party defects: the Pi phantom model `claude-sonnet-4-5` in models.json, and Kimi/Claude 429s (account quota, not code defects). Third-party submodules (`third_party: true`, e.g. nexu-io/open-design, WangX0111/superspec, ArcBlock/agent-skills): no defect recorded in scanned sources; ownership of any defect found there is UNKNOWN until surveyed.

| ID | Component / version | Upstream | Defect | Evidence (our side) | Our workaround | Licence / contribution | Fix sketch | Prio | State |
|---|---|---|---|---|---|---|---|---|---|
| TP-01 | pi-multi-account 1.29.0 | github.com/Sarrius/pi-multi-account (main) | `KIMI_BASE_URL` hardcoded to `https://api.kimi.com/coding`; no env or config override; a wrong-region 401 is indistinguishable from an expired token | docs/findings/kimi-region-hardcoded-wrong.md; matrix_kimi.md | provider `kimi-coding-global` in `~/.pi` models.json (api.kimi.ai). Later finding: region was NOT the cause of the current 429 (weekly quota); the hardcode is still a real defect | MIT (verified, section 2) | add `PI_MULTI_ACCOUNT_KIMI_BASE_URL` env and config key, default unchanged | P2 | detected |
| TP-02 | pi-multi-account 1.29.0 | same | `rejectDuplicateLogin` uses `tok:hash(access)` for Anthropic/Kimi, so the same subscription logged in twice passes; identity derived from a secret | docs/findings/msub-identity-defect.md; anthropic-identity-impossible.md | own extension pi-msub uses a stable claim (Kimi user_id); Anthropic = operator-declared label | same | Kimi: derive identity from the user_id claim; Anthropic: document impossibility, add a declared label | P3 | detected |
| TP-03 | ory/lumen plugin 0.0.42 (binary `dev`; 1.x unknown) | github.com/ory/lumen (main) | `lumen stdio` exits 1 ("server is closing: EOF") when stdin reaches EOF, so Claude shows "lumen exited with status 1"; MCP CONNECTION_CLOSED also seen this session (cause UNCONFIRMED) | docs/jev/troubleshooting.md:~185-211; scratchpad lumen_eof.err; startup_bugs.md | none in code (docs only); proposal: constitution-owned wrapper mapping exit 1 to 0 on EOF | Apache-2.0 (verified, section 3) | treat stdin EOF in the stdio server as clean shutdown, exit 0, with a test | P2 | detected |
| TP-04 | lumen-pi-extension 0.3.0 | github.com/jnsahaj/lumen (npm repo field) | spawns `lumen diff`; collides with the ory/lumen binary name (no `diff`) | docs/jev/troubleshooting.md:151-170 | extension removed from `~/.pi` settings.json | MIT OR Apache-2.0 | low value; optional upstream issue: verify binary identity before spawning | P4 | detected |
| TP-05 | CodeGraph (colbymchenry/codegraph) 1.6.4 installed; our patches target 1.6.0/1.6.2 | github.com/colbymchenry/codegraph (main) | (a) bulk index drops FK child indexes; (b) FileLock stale by mtime>2min regardless of live PID; (c) data-fragment .h / binary .ts parsed with 20 s timeouts; (d) resolve getAllFiles ~350 ms/call, 93% of resolve time; (e) swift-objc getNodesByKind materialises 3.4M nodes, heap OOM; (f) `serve --mcp` is not read-only | scripts/codegraph/runner_patches/*.py; docs/scripts/codegraph_guard.md | version-keyed runner patcher (fkidx1, resolve1, resolve2 default; lockfix1, datafrag1 untested opt-in; mcpro1 opt-in) | licence UNKNOWN; CONTRIBUTING: small focused PRs, issue with version and repro | one upstream PR per patch (6), each with minimal repro and test; first re-verify against 1.6.4 (applicability UNCONFIRMED) | P2 (a,b,d,e,f) / P3 (c) | detected |
| TP-06 | opencode v2.3.2 | github.com/anomalyco/opencode (branch dev) | MCP `cloudflare-docs` fails 410 on a stale /sse URL | agent_opencode.md; docs/qa/stack_conflict_audit_2026_12_05/AUDIT.md:321 | none | licence UNKNOWN | UNKNOWN whether the URL is in our config (likely) or an upstream default; fix locally first | P4 | detected (likely OUR config) |
| TP-07 | Pi 1.8.0 (@earendil-works/pi-coding-agent) | github.com/earendil-works/pi | working spinner redraws the whole transcript 12x/s (~40% of a core) | §11.4.304; pi_required_packages.tsv:103 | npm:@pi-plugins/no-spinner (MIT) | upstream says core stays minimal, extension route, discuss first | upstream issue to throttle or diff-render (needs discussion) | P3 | detected |
| TP-08 | Pi 1.8.0 default model / fable-5 listed | earendil-works/pi | our config, not upstream | agent_pi.md | n/a | n/a | n/a | n/a | not third-party |
| TP-09 | Kimi CLI (MoonshotAI/kimi-cli) | github.com/MoonshotAI/kimi-cli (ARCHIVED) | region file "mainland-cn" vs base_url kimi.ai mismatch | agent_kimi.md | region set global by operator | archived: cannot PR | likely our config; if the CLI default is the cause, a fork is the only route | P4 | detected |

## 2. Upstream verification: TP-01 pi-multi-account

- §11.4.270 existence verdict: **VERIFIED.** Evidence: `gh repo view Sarrius/pi-multi-account` returns the repo (not archived, not a fork, issues enabled, security policy enabled); the npm-named code matches (`const VERSION = "1.29.0"`).
- Default branch `main`; latest release `v1.29.0` (2026-11-24); last push 2026-12-07 (active).
- Licence: MIT (GitHub licence API `mit`).
- Defect re-confirmed on current `main`: `const KIMI_BASE_URL = "https://api.kimi.com/coding"` at index.ts:3102 (register had 3099; the line moved), used at :3120 and :4160; the strings `PI_MULTI_ACCOUNT_KIMI` and any env override are absent. Instrument check: the same grep finds the known-present `const VERSION` (1 hit) and a fabricated needle returns 0.
- Duplicate check (issues and PRs, all states): searches for "region" return nothing; "kimi" and "baseUrl" return only closed, unrelated issues (#123, #68) and merged PR #124 ("Fix Kimi alias catalogs ..."), none about a configurable base URL. Control: unfiltered listing returns known PRs #129-131. No duplicate found. UNCONFIRMED: a duplicate worded without these terms.
- Contribution guide (CONTRIBUTING.md): issues and PRs welcome, maintainer reviews every PR, one concern per PR, discuss large changes in an issue first, never include secrets, Node >= 22, run `npm run check` and `npm run pack:check`, update CHANGELOG.md, match the single-file `index.ts` style. No CLA mentioned in the text read.
- Maintainer responsiveness: recent issues are closed quickly and a Kimi-related PR (#124) merged, so a focused upstream PR looks viable.

## 3. Upstream verification: TP-03 ory/lumen

- §11.4.270 existence verdict: **VERIFIED.** Evidence: `gh repo view ory/lumen` (not archived, not a fork, issues enabled); `cmd/stdio.go` present.
- Default branch `main`; latest release `v0.0.42` (2026-08-11).
- Licence: Apache-2.0. GitHub's API reports `other/NOASSERTION`, but the LICENSE file (179 lines) is the Apache License 2.0 text with the standard appendix and source headers say Apache 2.0; the register's earlier "licence UNKNOWN" is resolved.
- Defect, source-level: `runStdio` ends with `return server.Run(context.Background(), &mcp.StdioTransport{})` (cmd/stdio.go:1561) and `Execute()` calls `os.Exit(1)` on any returned error (cmd/root.go:31-33); no `EOF` string occurs in stdio.go (positive control: 41 `func` hits; negative control: 0). So any error from `Run`, including a stdin-EOF close, yields exit 1. That `Run` returns an error specifically on EOF with go-sdk v1.3.1 is NOT read from source here; it rests on our captured stderr ("server is closing: EOF") and is UNCONFIRMED at source level.
- Duplicate check: issues for "EOF", "exited with status 1", "CONNECTION_CLOSED", "server is closing" return none; "stdio"/"exit" return only #125 (closed, first-install download race) and unrelated ones; open #136 "Lumen MCP does not connect" (no comments) is possibly related, cause unknown. Open PRs touching stdio (#199, #202, etc.) address other things. No duplicate found.
- Contribution guide: no CONTRIBUTING.md in the repo and no ory-org `.github` CONTRIBUTING found (404). AGENTS.md lists build/test/lint commands (`make build-local`, `make test`, `make lint`). Issue templates: none found. CLA: none seen, UNCONFIRMED.
- **Maintenance risk:** last commit and last merged PR 2026-08-11 (about 4 months ago); open issue #189 "Is this project still maintained?" (2026-10-08, no replies); about 10 open PRs unmerged (#199-#202, #190, #188, #171, ...). An upstream PR may sit unmerged; §11.4.305(E) stale-PR escalation to an operator decision is likely to apply.

## 4. Honest gaps (UNKNOWN / UNCONFIRMED)

- Licences for CodeGraph, opencode, Pi: UNKNOWN (not read in this pass). CLA text for any upstream: not read in full; none seen for TP-01 and TP-03.
- Whether `Run` returns an error on EOF in go-sdk v1.3.1: UNCONFIRMED at source level (see section 3).
- Whether CodeGraph 1.6.4 still needs the patches written for 1.6.0/1.6.2: UNCONFIRMED.
- Contribution account, fork organisation, expiry window, stale-PR window N and read-back cadence are not declared as project DATA; per §11.4.305(C)(2) and (E) no PR can be opened and no fork pin created until they are. The TSV register stays header-only until then.
- TP-06, TP-08 and TP-09 are probably our own configuration, not upstream defects.

## 5. Recommendation: first fork-fix PR

**TP-01 (pi-multi-account, Kimi base-URL override) first.** It is VERIFIED upstream, still present on `main`, small and testable (one constant, env plus config key, default unchanged), has a clear contribution guide, no duplicate, an active responsive maintainer, and MIT licence. It is not urgent for us (workaround in place), so no fork pin is needed: open the PR from a fork contribution branch and keep using the workaround until it ships, avoiding an expiring pin. TP-03 (lumen EOF) is the higher-value fix but upstream looks unmaintained, so expect clause (E) escalation; prepare it second, and first confirm at source or by a live repro that `Run` errors on EOF. Before either, the operator must declare the contribution account and fork organisation (§11.4.305(C)(2)).
