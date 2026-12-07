# Token / Speed / Quality Efficiency — Verified Plan (round 2)

**Revision:** 2
**Last modified:** 2026-12-04T23:58:06Z
**Status:** research + plan (no installation performed)
**Roadmap-Item:** CON-647
**Authority:** constitution submodule, universal (§11.4.17). Written under §11.4.6 (no guessing: every external claim carries a source; every project number is measured on this worktree), §11.4.8 (research before implementation), §11.4.280 (honest per-platform coverage gaps), §11.4.272 (dynamic skill surface), §11.4.231 (model tiering), §11.4.141 (token-efficiency measurement harness — this document EXTENDS that lineage, it does not replace it).
**Scope fence:** research, measurement and plan only. Nothing is installed; `~/.pi`, `~/.claude`, `~/.codex` are untouched; `setup.sh` / `install.sh` are unchanged. Items 4 of the brief (workable-item list) is a *proposal*, not a DB write — the conductor owns the tracker.

---

## 0. What this round adds over `RESEARCH.md` (2026-06-09)

The earlier round measured governance bytes and reasoned about *billing levers* on an Anthropic-priced model. It could not see what our agents actually do. This round measures the **real session corpus** (68 sessions / 4,348 turns / 4,780 tool calls for this project; 303 sessions / 26,212 tool calls fleet-wide) and the **real per-turn context**, then judges each new claim against that distribution.

Three findings overturn assumptions in the earlier round:

1. **Prompt caching is already working** — measured cache-hit ratio **99.4%**. Caching is *not* the lever any more; it is the baseline.
2. **The average context re-sent per turn is 342,698 tokens** (median session average). 54% of it is static instruction surface, ~15% is the skill catalogue, the rest is conversation growth. Nothing in the supplied digest's "compress tool output" family touches the 54% that dominates.
3. **Voluntary tools are not used.** Across 303 sessions and 26,212 tool results there are **zero** `codegraph_explore` and **zero** lumen calls, and the previously shipped `scripts/token_efficiency/scoped_read.sh` mechanism is invoked nowhere. Adoption of an optional tool measured **0%**. Any mechanism that is not a hook/default is, in this environment, decoration — that reframes the whole plan toward *enforcement at the seam*.

---

## 1. Measured baseline (this worktree, 2026-12-05)

Method: `~/.pi/agent/sessions/**/*.jsonl` parsed for `usage`/`toolResult` records; `codegraph` CLI run read-only; `.codegraph/codegraph.db` and `~/.local/share/lumen/*/index.db` opened `mode=ro`; repo file sizes by `os.walk`. byte→token divisor 4 (documented heuristic; the authoritative count for Claude is `count_tokens`, which we do not have for the provider actually in use).

### 1.1 Usage totals — 68 sessions, 4,348 turns

| Field | Total | Note |
| --- | --- | --- |
| `cacheRead` | 1,836,674,528 | 99.4% of prompt tokens were served from cache |
| `input` (uncached) | 11,182,357 | |
| `cacheWrite` | 0 | provider bills cache implicitly (DeepSeek disk cache) |
| `output` | 2,937,374 | |
| `reasoning` | 1,218,024 | included in output billing at most providers |
| `totalTokens` | 1,850,794,259 | |

Cost reconstruction at **deepseek-flash public prices** (cache-hit $0.006/M, miss $0.30/M, output $1.20/M, peak):

| Line | Tokens | USD |
| --- | --- | --- |
| cache read (re-sent context) | 1.8367 B | **$11.02** (62%) |
| uncached input | 11.18 M | $3.35 (19%) |
| output (+reasoning) | 2.94 M | $3.53 (20%) |
| **total** | | **≈ $17.90** |

### 1.2 Per-turn context (the dominant line item)

| Statistic | Tokens re-sent per turn |
| --- | --- |
| median session average | **342,698** |
| p90 session average | 381,408 |
| max session average | 519,852 |
| largest single session | 1,872 turns, 973 M cacheRead = **53% of all cacheRead volume** |

### 1.3 Composition of the static surface (what the 342 K is made of)

| Contributor | Measured size | ≈ tokens | Share of per-turn context |
| --- | --- | --- | --- |
| `AGENTS.md` (Pi project instructions; inlines every anchor block) | 748,864 B | ~187,000 | **~54%** |
| Skill catalogue: 1,008 user skills + 62 npm-bundled | names ~70 KB, descriptions ~203 KB | ~18,000 (names) – **~52,000** (desc-eager) | ~5–15% |
| rest of per-turn context (conversation growth, tool results, thinking) | — | ~105,000–155,000 | ~30–45% |

`Constitution.md` (2,294,652 B ≈ 573 K tokens) is *not* in the per-turn prefix — it is read on demand. That is why it does not appear here.

### 1.4 Tool payload distribution (68 sessions, 4,780 calls, 6.20 MB result bytes)

| Tool | Calls | Bytes | Share of result bytes | p50 | p90 | p99 | max |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `read` | 345 | 2.70 MB | **43.5%** | 6.0 KB | 16.1 KB | 41.5 KB | 51.2 KB |
| `bash` | 3,372 | 2.29 MB | **36.9%** | 409 B | 1.8 KB | 3.6 KB | 51.2 KB |
| `ctx_execute` | 540 | 1.04 MB | 16.8% | 1.1 KB | 5.1 KB | 12.9 KB | 15.9 KB |
| all others | 523 | 0.17 MB | 2.8% | — | — | — | — |

Tool **inputs** are comparable to outputs: `bash` command strings 1.91 MB (n=3,373), `write` content 0.98 MB (mean 7.1 KB), `Agent` prompts 0.54 MB.

Fleet-wide (303 sessions, 26,212 results): `bash` 64.7% of calls, `read` 13.7%, `edit` 6.4%, `ctx_execute` 6.2%, `write` 4.3%. **`codegraph_*` 0, `lumen` 0.**

### 1.5 The two indexes we already own

| | CodeGraph (structural) | Lumen (semantic) |
| --- | --- | --- |
| artefact | `.codegraph/codegraph.db`, 72 MB | `~/.local/share/lumen/f843c3ae881b96ba/index.db`, 451 MB |
| coverage | **726 files**, 17,876 nodes, 48,244 edges | 21,237 files, 382,201 chunks |
| unit size | symbol span p50 2 lines / p90 39 / p99 398 | chunk span p50 7 lines / p90 41 |
| measured query cost | `codegraph explore` = **24,542–25,075 B ≈ 6.1–6.3 K tok**; `codegraph query <symbol>` = 46 B ≈ 11 tok | UNVERIFIED locally — `lumen search` exits 7 in this fresh worktree (path not indexed). Derived: `-n 8` default × p50 7 lines × 114 B/line ≈ 6.4 KB ≈ 1.6 K tok; `--summary` returns locations only |
| break-even vs file reads | ≈ 3 file reads (mean read = 8.2 KB ≈ 2 K tok) | ≈ 1–4 file reads depending on `-n` |

Coverage gap worth stating: the repo contains 4,524 code/doc files (68.5 MB) but CodeGraph indexes 726 — the tiered-retrieval policy must not be sold as "CodeGraph answers everything".

### 1.6 Cache stability of the prefix

`AGENTS.md`, `CLAUDE.md` and `Constitution.md` were touched in **200 of the last 200 commits**; 1,119 commits in 30 days. The last two `AGENTS.md` diffs are genuine anchor amendments (§11.4.296/§11.4.300), not timestamp stamps. Consequence: within a session the prefix is stable (hence the 99.4% hit ratio), but every new session almost always starts against a changed prefix and pays a full-price prefill of ~187 K tokens. At deepseek-flash peak that is ≈ $0.056 per cold session versus ≈ $0.0011 per cached turn — a ~50× penalty for one turn per session. It is a second-order cost; it is *not* the 62% cacheRead line.

---

## 2. Claim verification ledger (digest items 1–8)

| # | Claim as supplied | What I verified | Verdict on the claim |
| --- | --- | --- | --- |
| 1 | `pi-cache-keeper` compacts ~19 s before provider cache expiry → 72% less compaction cost | Package exists: npm `pi-cache-keeper@0.12.4`, **MIT**, published 2026-12-04, repo `ngvoicu/pi-cache-keeper`. Mechanism in README matches (writes summary from the live cache, compacts before expiry, footer shows cache warmth, pulls cache lifetimes from providers.dev into Pi `models.json`, supports anthropic/openrouter/deepseek/…). 72% is the **author's** single-session Opus 5.5 measurement. | Existence **VERIFIED**; 72% **UNVERIFIED for us**. Also **largely moot on our corpus**: Pi compacts when `contextTokens > contextWindow − reserveTokens` (`reserveTokens` default 16 384) — with a 1 M window and a 343 K median context, compaction almost never fires (one 1,872-turn session excepted). The author's own README says Pi's own compaction is cheaper "on chats that mostly read big files". |
| 2 | `@complexthings/pi-dynamic-context-pruning` — LLM `compress` tool, dedupe, error purge, nudges | Exists: 1.0.7, last publish **2026-04-14** (8 months stale), **`license` field is absent** in npm metadata. Features in README match the claim. | Features **VERIFIED**; **REJECT as a dependency** on licence ambiguity + staleness (§11.4.30-adjacent hygiene; an unlicensed dependency is not adoptable). Adopt the *features* only through an MIT-licensed or in-house implementation. |
| 3 | `@adeildo/pi-compact` + `decorated-pi`: cheap-model compaction, docs block → skill, >30 K results externalised, alphabetical ordering | Both exist: `@adeildo/pi-compact@7.3.0` MIT 2026-12-04 (README: hides old tool output, keeps user/assistant words and decisions; "cut the cost by about a third" on the author's week of sessions); `decorated-pi@0.12.6` MIT 2026-12-04 (bundle: talk-normal prompt, codegraph integration, cache-friendly design). | Existence **VERIFIED**; percentages **UNVERIFIED for us**. Pi itself already provides the primitives: `compaction.modelOverrides`, a custom-compaction extension example, `session_before_compact`, `tool_result` result rewriting, `setActiveTools`, dynamic tool loading — i.e. every claimed feature is buildable in-tree with no third-party dependency. |
| 4 | Semantic file memory (Semantic Cache MCP / Prism) → "80 %+ file-read token cut" | **Prism is a real peer-reviewed paper** (Findings of EMNLP 2026): 12 dependency-upgrade chains, 9 Python repos, 150 tasks. Reported: **24.9% cost** and 36.9% fewer fresh input tokens on GPT-5 — **not 80%**. Summary-only ablation (NOFACET) = **2.4%**, "within run-to-run variability". Aider-style **repo-map = +13.0% cost** (worse). No-persistence (PRISM-Reset) = +37.2%; 3× longer summary (LongSummary) = +40.9%. No "Semantic Cache MCP" package identifiable on npm by that name. | **Claim REFUTED** (80% → 24.9% on a different model/benchmark; 2.4% for the naive variant). The paper's own counter-evidence (repo-map **+13%**) also weakens naive "index-first" prompt slimming for *code discovery*. |
| 5 | Universal compression proxies: Tokan (CDM → Edge Cache → Jev, 24–59%), Tailspin `--mode cache`, llmslim `wrap claude` byte-identical replay | Tokan exists (`github.com/deepusingh2530/Tokan`, PyPI `Tokan` 0.3.1; three-stage CDM→Edge Cache→JeV gateway, agent-agnostic via base URL, diff-aware CDM eliding unchanged context). "Tailspin" resolves to `headroom` / `tailspin-ai` (PyPI 0.5.28) with `--mode cache` "preserve Anthropic/OpenAI prefix cache stability" and claimed 21–57% fewer input tokens on four scenarios. `llmslim@0.2.0` MIT exists but is a **memory server** (SQLite + Python `llmslim serve`, read-time selection "no LLM in the loop") — **not** a `wrap claude` byte-identical replayer as described. | Existence **VERIFIED** (Tokan, headroom/tailspin, llmslim); **llmslim characterisation REFUTED**; all percentages **UNVERIFIED for us**. Our measured floor for proxy upside is low: only 36.9% of tool bytes are `bash` output and its p50 is **409 B** — repetitive log/JSON arrays, the class these proxies win on, are a small minority of our payload; 43.5% is *dense source code*, where generic compression is lossy or useless. |
| 6 | Model routing (cheap model for housekeeping) | Already constitutional: §11.4.231 (lightest-capable tier + dynamic escalation, `sonnet` default, `opus` for review/merge conflicts). Pi exposes a per-dispatch `model` (and, in this Pi build, `effort`) parameter; the constitution's §11.4.231(F.2) amendment records the harness gap honestly. | **VERIFIED as existing policy** — nothing new to adopt; enforcement/measurement is the open work (§11.4.231 recommended gate). |
| 7 | `herdr-link` lazy two-tier gateway (tiny schema dormant, compact contract on activation) | Exists: `herdr-link@0.9.0`, **MIT**, 2026-11-29, repo `LZHcode1986/herdr-link`; a lazy gateway exposing 4 capabilities with adapters for OpenCode (plugin bundle) and Pi / Claude Code / Codex via one shared stdio MCP server; `herdr-link/1` protocol. | Existence + mechanism **VERIFIED**; benefit **UNVERIFIED for us** (our multi-agent path is pi-subagents + §11.4.187 multitrack). |
| 8 | Prompt slimming / deterministic prefix design; alphabetical ordering for deterministic caching | Alphabetical ordering is **worth ~nothing here**: measured cache-hit ratio is already 99.4%, so the prefix is already stable within a session; volatility comes from genuine governance content change (200/200 commits), not ordering. Prompt slimming is **worth a lot** but for a different reason than caching: 54% of the 343 K per-turn context is `AGENTS.md` and up to 15% is the skill catalogue. | Ordering **REJECT** (no measurable headroom). Slimming **ADOPT** as a size lever, with the Prism/repo-map counter-evidence forcing an A/B before any claim (§11.4.6). |

---

## 3. Verdict table

| Technology | What it actually does | Licence / maturity | Compatible with our stack | Verdict |
| --- | --- | --- | --- | --- |
| **Enforced tiered retrieval** (CodeGraph → Lumen → read), hook-level | Denies/redirects a structural query or a blind whole-file read before it becomes payload | ours (constitution) | Pi (`tool_call` hook), Claude Code (`PreToolUse`) | **ADOPT — first** |
| **Static-surface slimming**: skill surface prune-to-core (§11.4.272) + `AGENTS.md` de-duplication (stop inlining every anchor block that already lives in `Constitution.md`) | Removes ~52 K (skills) + a measured fraction of ~187 K (governance restatement) from every turn | ours | all platforms (it is file layout) | **ADOPT** |
| **Tool-result externalisation + old-output hiding** (pi-compact's mechanism, built in-tree) | >N-char result → file pointer; old tool output hidden but recoverable | build in-tree; `@adeildo/pi-compact` MIT as reference | Pi natively (`tool_result`, `session_before_compact`) | **ADOPT** (A/B required) |
| **Small-model compaction / housekeeping tier** | Summary and mechanical reads on the cheapest tier | in-tree via `compaction.modelOverrides` | Pi native; Claude Code native | **ADOPT** (cheap, low risk) |
| `pi-cache-keeper` | Cache-aligned compaction timing + cache-warmth telemetry | MIT, 0.12.4, active | Pi | **ADOPT-LATER** (only if we move to ≤400 K windows or long-idle workflows; today compaction rarely fires) |
| `decorated-pi` | Bundle: terse-output prompt, cache-friendly defaults, codegraph glue | MIT, 0.12.6 | Pi | **ADOPT-LATER / partially REJECT** (we already own CodeGraph wiring; take only the terse-output prompt idea) |
| `@complexthings/pi-dynamic-context-pruning` | Dedupe identical tool calls, purge failed inputs, compress tool | **no licence field**, 8 months stale | Pi | **REJECT** as dependency; features re-implementable |
| `herdr-link` | Cross-agent lazy gateway (dormant schema, activate on demand) | MIT, 0.9.0 | Pi/Claude/Codex/OpenCode | **ADOPT-LATER** (multi-agent interop; no measured benefit yet) |
| **Prism-style semantic file memory** | Content-hash keyed, facet-accumulating file memory behind `read_summary` | research prototype (paper), no verified OSS release | would duplicate Lumen's retrieval half | **REJECT as dependency; ADOPT as design input** (peer-reviewed 24.9% cost ceiling tells us what to expect, not 80%) |
| **Compression proxies** (Tokan, headroom/tailspin `--mode cache`, llmslim) | Base-URL proxy that rewrites requests, caches, compacts | Tokan 0.3.1 (young); headroom 0.5.x; llmslim 0.2.0 (different product) | any HTTP client, incl. Pi/Claude/Codex | **REJECT now** — low measured redundancy (dense code, p50 bash output 409 B), new SPOF on all traffic, cache-prefix risk, and one claim (llmslim) is mischaracterised |
| **Alphabetical tool/guideline ordering for cache determinism** | Sort lists so the prefix is byte-stable | — | all | **REJECT** (measured hit ratio 99.4%; no headroom) |
| ~~TOON / Jev / HTTP-3 / Brotli / DeepSeek V4 flash~~ | already adopted in earlier rounds | — | — | out of scope this round |

---

## 4. Integration matrix — technology × platform, exact mechanism

Verified mechanisms come from `scripts/agent_extensions/platforms.tsv` (which records *where each agent loads extensions from*, with evidence). "UNSUPPORTED" means no verified mechanism exists on this host — it is an honest gap per §11.4.280, not a guess.

| Technology | Pi | Claude Code | OpenCode | Codex | Gemini/Qwen/Kimi/Cursor |
| --- | --- | --- | --- | --- | --- |
| **Tiered retrieval enforcement** | Project extension `.pi/extensions/<name>.ts`, `pi.on("tool_call", …)` → deny `read` with a reason that names the CodeGraph/Lumen alternative (Pi also supports **overriding built-in tools**, so a `read` wrapper can enforce offset/limit) | `.claude/settings.json` → `hooks.PreToolUse` (already configured with matcher `Bash\|Write\|Edit\|MultiEdit`; add `Read`/`Grep`) → the hook denies with `permissionDecision: deny` + reason | `.opencode/skills/` only (skills-dir). Plugin hook path **UNVERIFIED** | `~/.codex/config.toml`; no verified tool-interception mechanism → **UNSUPPORTED** | skills/extension mechanism `none` in `platforms.tsv` → **UNSUPPORTED**; reach only via `AGENTS.md` instruction (advisory, unenforced) |
| **Static-surface slimming** (§11.4.272 prune-to-core + anchor de-duplication) | `.pi/skills` (project) + `~/.pi/agent/skills` (user, the 1,008 pool); `pi.setActiveTools` / dynamic tool loading available as a second lever | `~/.claude/settings.json`: **`claudeMdExcludes`** already exists (currently excludes `**/node_modules/**/CLAUDE.md`, `**/vendor/**/CLAUDE.md`) — the same key is the mechanism to drop redundant instruction files | `AGENTS.md` (project) + `.opencode/skills` | `AGENTS.md` | `AGENTS.md` / `GEMINI.md` |
| **Tool-result externalisation** | `.pi/extensions/*.ts`, `pi.on("tool_result", …)` rewrites the result to `<file> (N bytes, see path)` | no hook for tool results → **UNSUPPORTED** (can only be approximated by the model's own discipline) | **UNSUPPORTED** | **UNSUPPORTED** | **UNSUPPORTED** |
| **Small-model compaction** | `settings.json` (user `~/.pi/agent/settings.json` or project `.pi/settings.json`) `compaction.modelOverrides`; or a `session_before_compact` extension that summarises with a cheaper model | native `/compact` uses the session model; model is switchable via settings `model` (currently `anthropic/open_router/…`) | **UNVERIFIED** | **UNVERIFIED** | **UNVERIFIED** |
| `pi-cache-keeper` | `pi install npm:pi-cache-keeper` (reads/writes Pi `models.json` cache lifetimes); only if we adopt | n/a | n/a | n/a | n/a |
| `herdr-link` | shared stdio MCP server (`herdr-link/1`) | same shared MCP server | plugin bundle | same MCP server | **UNSUPPORTED** |
| **Proxies** (if ever adopted) | `ANTHROPIC_BASE_URL` / OpenAI-compatible base URL override in provider config | `ANTHROPIC_BASE_URL` env | base-URL in provider config | base-URL in `config.toml` | base-URL per CLI |
| Cache-tuning knobs we already have | `PI_CACHE_RETENTION=long`; provider `promptCache.short` / `promptCache.long`; `cache_warming_decision` extension event (Pi warms the cache while idle) | provider-side by default | — | — | — |

---

## 5. The tiered retrieval policy, as an enforceable rule

**Rule (draft for a §11.4 anchor; enforcement is per-platform as above):**

- **T1 — Structural questions** ("where is X defined", "who calls Y", "what breaks if I change Z", "what does this module contain") **MUST** be answered with CodeGraph (`codegraph_explore`, `codegraph_node`, `codegraph query`, `codegraph callers/callees`). Measured cost 6.1–6.3 K tokens per explore — cheaper than 3+ file reads, and it returns call paths a read cannot.
- **T2 — Intent/semantic questions** ("how does X achieve Y", "where is the code that does Z-ish") **MUST** start with `lumen search -n 5 --summary`, then read only the returned spans with `offset`/`limit`.
- **T3 — Native file read** is permitted only when: (a) T1/T2 returned nothing usable, or (b) the file is < 8 KB, or (c) exact bytes are needed to edit. A read of > 400 lines **MUST** use `offset`/`limit`.
- **T4 — Re-read refusal.** A file already read in this session **MUST NOT** be re-read; the harness tracks file state. (In this corpus `read` accounts for 43.5% of tool-result bytes; a re-read is pure waste.)
- **T5 — Budget.** A turn whose tool-result bytes exceed a declared budget must be followed by a compaction/dedupe check (the `tool_result` hook is the natural seam).
- **Honest limit:** CodeGraph indexes 726 of 4,524 files here — a T1 miss falls through to T2/T3, never to an invented answer (§11.4.6).

**Enforcement** is a hook that *denies with a reason* (Pi `tool_call`, Claude `PreToolUse`). Documentation alone is measured at 0% adoption (26,212 tool calls, zero CodeGraph/lumen), which is why T1–T4 must not ship as prose.

---

## 6. Phased plan — smallest reversible first step per item, ordered by measured benefit / risk

Benefit is expressed against the measured cost model (§1.1): cacheRead $11.02 (62%), input $3.35 (19%), output $3.53 (20%) of ≈ $17.90 per 68-session corpus. Every phase is independently revertible (a file, a settings key, or an extension directory).

| Phase | Change | Expected effect (measured basis) | Blast radius | Revert |
| --- | --- | --- | --- | --- |
| **P1** | **Skill-surface prune-to-core** (§11.4.272): declare a core set always active, keep the rest discoverable-and-activatable | removes up to ~52 K tokens/turn (desc-eager) → ~15% of the 343 K context; ≤ $1.7 of the corpus cost, plus real rate-limit/latency relief | editor/agent UX only; content preserved (moved, not deleted) | restore the active list |
| **P2** | **Tiered-retrieval hook** on Pi (`tool_call`) + Claude (`PreToolUse` matcher add `Read`): deny blind whole-file reads > 400 lines with a reason naming `codegraph_explore`/`lumen search --summary`; refuse re-reads | targets the 43.5% of tool-result bytes that are `read`; each prevented 8 KB read saves 2 K tokens × remaining turns | a wrong denial is visible and re-runnable; scope the deny to prompts with offset/limit absent | disable the hook |
| **P3** | **Tool-result externalisation** in-tree (Pi `tool_result`: results > 30 K chars → file pointer) + cheap-model compaction via `compaction.modelOverrides` | conversation growth is the ~46% share of cacheRead volume; a 1:3 cut of the largest results is the honest ceiling, ≈ $1–3 per corpus | results remain on disk and readable; no rule text touched | remove extension / settings key |
| **P4** | **A/B the `AGENTS.md` de-duplication** (stop inlining anchors already canonical in `Constitution.md`; keep one-line anchor hooks + pointer, literal `11.4.N` preserved so propagation gates stay green) | “static” is 54% of context — the biggest single lever | **highest quality risk**: Prism's REPOMAP result (+13% cost, i.e. worse) is the cautionary case; MUST be gated by the §11.4.141 BEFORE/AFTER harness + a reasoning-path probe | re-inline |
| **P5** | **Measure, then decide** the deferred items: `pi-cache-keeper` (only if the window shrinks or idle-heavy work appears), `herdr-link` (only if multi-agent coordination becomes the bottleneck), proxies (only if measured redundancy rises) | unknown until measured | — | — |

Ordering rationale: P1/P2 are cheap, reversible, and hit the two largest *controllable* shares; P3 addresses conversation growth; P4 is the biggest lever and the only one with peer-reviewed evidence of making things **worse** when done naively, so it goes last and only behind the measurement harness. P5 stays explicitly un-adopted until a measurement justifies it.

Each phase's done-condition is a §11.4.141-style BEFORE/AFTER `verdict.txt` produced by `scripts/token_accounting.sh`, plus the non-regression set (pre-build sweep, meta-test mutations, propagation gates, reasoning-path probe) — never a design estimate (§11.4.6).

---

## 7. What we deliberately will NOT do, and why

1. **Not adopt an unlicensed dependency.** `@complexthings/pi-dynamic-context-pruning` has no `license` field and 8 months of silence. Its features are re-implementable in-tree in an afternoon; a licence question on a dependency that touches every session is not worth the discount.
2. **Not adopt a compression proxy at the base URL.** Our payload is mostly dense source code (`read` = 43.5% of tool bytes) and short shell output (p50 409 B). The proxies' wins come from repetitive logs/JSON arrays, which are a minority here. A proxy also becomes a single point of failure for every agent, and a request rewriter sitting in front of a 99.4%-hit prefix cache is a cache-poisoning risk. Revisit only with measured redundancy.
3. **Not believe the 80% file-memory number.** The peer-reviewed figure is 24.9% cost (GPT-5, SWE-Chain), the naive variant is 2.4% ("within run-to-run variability"), and the Aider-style repo-map is **+13%** (worse than nothing). We record the ceiling honestly and set our expectations at the low end.
4. **Not buy "compaction" as a headline.** On a 1 M window with a 343 K median context and `reserveTokens` 16 384, Pi's compaction almost never fires. Buying cache-aligned compaction today would optimise an event we do not have. (It becomes relevant the moment a smaller window or a much longer session pattern appears.)
5. **Not reorder tool lists or guidelines for "cache determinism".** Measured hit ratio 99.4%: the prefix is already stable; ordering buys nothing. Prefix volatility comes from genuine governance edits, which is a content question, not an ordering one.
6. **Not ship libraries agents must voluntarily call.** Measured adoption of `codegraph_*`, lumen, and `scripts/token_efficiency/scoped_read.sh`: **0 of 26,212**. Voluntary mechanisms are documented, not enforced; this plan's phases are hooks and defaults for that reason.
7. **Not install anything globally in this round.** `~/.pi`, `~/.claude`, `~/.codex`, `setup.sh` and `install.sh` are other streams' surfaces.
8. **Not claim percentages we did not measure on our own corpus.** Every number in §3 is either measured here, or attributed to its source and marked UNVERIFIED.

---

## 8. Tracked-item implications (proposed only — NOT created)

| # | Title | Type | Priority | Why |
| --- | --- | --- | --- | --- |
| 1 | Skill-surface prune-to-core with §11.4.272 budget gate | Task | P1 | Largest cheap win (~52 K tok/turn) |
| 2 | Enforced tiered-retrieval hook (Pi `tool_call` + Claude `PreToolUse`) | Task | P1 | 0% measured adoption of the tools we own; `read` = 43.5% of tool bytes |
| 3 | Tool-result externalisation extension (`tool_result` → file pointer over N chars) | Task | P2 | Conversation growth ≈ 46% of cacheRead volume |
| 4 | Cheap-model compaction wiring (`compaction.modelOverrides` + custom-compaction extension) | Task | P2 | §11.4.231 tiering on the housekeeping path |
| 5 | §11.4.141 A/B harness run for `AGENTS.md` de-duplication (with reasoning-path probe) | Task | P2 | Biggest lever; only one with evidence of harm if naive |
| 6 | CodeGraph coverage gap: 726/4,524 files indexed — scope or document | Bug | P2 | The tiered policy's T1 tier is only 16% covered |
| 7 | Lumen search unverified in fresh worktrees (exit 7) | Bug | P3 | T2 tier cannot be relied on until reproducible |
| 8 | Evaluate `pi-cache-keeper` against a smaller-window model | Task | P3 | Only useful at ≤400 K windows |
| 9 | Evaluate `herdr-link` for multi-agent coordination | Task | P4 | Unmeasured benefit |
| 10 | Measurement: publish per-turn context composition per platform (this doc's §1.3) as a recurring metric | Task | P3 | Keeps the plan honest as governance grows |

---

## Sources

- Measured on this worktree: `~/.pi/agent/sessions/**/*.jsonl` (68 project sessions, 303 fleet sessions), `.codegraph/codegraph.db` (read-only), `~/.local/share/lumen/f843c3ae881b96ba/index.db` (read-only), `codegraph --help` / `codegraph explore` / `codegraph status` (read-only), `git log` counts, `os.walk` file sizes.
- Pi harness docs (installed 1.7.0): `docs/compaction.md` (trigger `contextTokens > contextWindow − reserveTokens`, defaults 16 384 / 20 000, `compaction.modelOverrides`, custom-compaction example, `session_before_compact`), `docs/extensions.md` (`tool_call`, `tool_result`, `context_with_system`, `cache_warming_decision`, overriding built-in tools, dynamic tool loading), `docs/environment-variables.md` (`PI_CACHE_RETENTION=long`), `docs/custom-provider.md` (`promptCache.short`/`.long`).
- DeepSeek pricing & caching: <https://api-docs.deepseek.com/quick_start/pricing/> (deepseek-flash: cache hit $0.003/$0.006, miss $0.15/$0.30, output $0.60/$1.20 per 1 M; 1 M context); <https://api-docs.deepseek.com/guides/kv_cache/> (disk context caching on by default, prefix-overlap hits).
- Prism: <https://aclanthology.org/2026.findings-emnlp.1301.pdf> (Findings of EMNLP 2026) — 24.9% cost / 36.9% fresh input on GPT-5; NOFACET 2.4%; REPOMAP +13.0%; PRISM-Reset +37.2%; LongSummary +40.9%.
- npm registry metadata (read 2026-12-05): `pi-cache-keeper@0.12.4` (MIT), `@adeildo/pi-compact@7.3.0` (MIT), `decorated-pi@0.12.6` (MIT), `@complexthings/pi-dynamic-context-pruning@1.0.7` (no licence), `llmslim@0.2.0` (MIT, memory server), `herdr-link@0.9.0` (MIT).
- Tokan: <https://github.com/deepusingh2530/Tokan>, <https://pypi.org/project/Tokan/> (0.3.1, CDM → Edge Cache → JeV). headroom/tailspin: <https://pypi.org/project/tailspin-ai/0.5.28/> (`--mode cache` preserves prefix cache; 21–57% claimed).
- In-repo precedents extended, not replaced (§11.4.227): `docs/research/token_efficiency/{RESEARCH,MEASUREMENT,DESIGN,RULE_DRAFT,TEST_PLAN}.md`, `scripts/token_accounting.sh`, `scripts/token_efficiency/*.sh`, `scripts/agent_extensions/platforms.tsv`.
