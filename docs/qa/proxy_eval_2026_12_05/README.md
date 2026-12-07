# CON-650 — compression-proxy evaluation (Tokan / Tailspin / llmslim)

| Field | Value |
| --- | --- |
| Roadmap item | CON-650 |
| Evaluated | 2026-12-05 |
| Status | Complete — **no tool adopted by default**; one narrow opt-in candidate |
| Verdict | Tokan **rejected**; Tailspin **does not exist as described**; llmslim **narrow opt-in only** |
| Environment | local only; nothing installed system-wide; no provider contacted with a valid key |

The question put to this evaluation: is there ONE compression lever that works
unchanged across Pi, OpenCode, Claude Code and others, and does it demonstrably
pay on **our** traffic? Answer, measured: no single lever, and the only
technically sound candidate pays on build/test noise while costing more than it
saves on the payload classes that dominate our sessions.

---

## 1. Existence and nature — read from the packages, not the marketing

| Claimed tool | Real artifact | Licence | Maturity | What it ACTUALLY is |
| --- | --- | --- | --- | --- |
| **Tokan** — "CDM → Edge Cache → JeV, 24–59% compaction, 100% on repeated turns" | PyPI `tokan` 0.3.1 ([pypi.org/pypi/tokan](https://pypi.org/pypi/tokan/json)), repo `deepusingh2530/Tokan` | MIT | **0 stars, 0 forks, 5 open issues, created 2026-10-22** | A stdlib-HTTP **gateway proxy** for `/v1/chat/completions`, `/v1/messages`, `/v1beta`. "CDM" = ANSI strip + diff compaction + **head-40/tail-20 truncation of every tool output**. "Edge Cache" = sha256 answer replay. "JeV" = regex router that can answer **locally** without a model. |
| **Tailspin** — "compresses 70–95% of boilerplate; `--mode cache`" | **Not found as described.** PyPI `tailspin` = a **2009 tail-recursion library** (Xavid Pretzer, v0.1.2, 2009-03-03). No npm package. GitHub's highest-star `tailspin` (8.1k) is [`bensadeh/tailspin`](https://github.com/bensadeh/tailspin) — a **Rust log-file highlighter** for humans, which *adds* ANSI colour (i.e. more bytes, not fewer). No repo, package or binary implements LLM boilerplate compression or a `--mode cache`. | n/a | n/a | **Nothing to evaluate.** The claim is unsupported; treat as a phantom. |
| **llmslim** — "`wrap claude`; byte-identical resend so prompt cache keeps hitting" | PyPI `llmslim` 0.12.0 ([pypi.org/pypi/llmslim/json](https://pypi.org/pypi/llmslim/json)), repo `Thanatos9404/llmslim` | MIT | **27 stars, 3 forks, active (pushed 2026-12-02)** | A real Anthropic-wire proxy (`proxy/rewrite.py`). The claim is **materially accurate**: it compresses tool output **once, at first sight**, keys it on `(tool_use_id, text)`, and replays the identical bytes on later turns. Compression itself is deterministic, **no model, no network**. |

Two vendor claims did not survive reading:

* Tokan's "100% savings on repeated/deterministic turns" is **answer replay**, not
  compression — verified live: two identical requests produced **1 upstream call**,
  the second answered locally with a synthesised `msg_optimizer_*` id.
* llmslim's `wrap` supports **only `claude`** (`AGENTS = {"claude": "ANTHROPIC_BASE_URL"}`,
  `proxy/cli.py:25`). "Zero agent code changes across Pi/OpenCode/Codex" is not
  what ships; the proxy is wire-compatible, but other agents need manual env wiring.

---

## 2. Measured on our own data (real payloads from this repo)

`cl100k_base` BPE. Every compressed form was produced by the tool's **own code**
(`tools/measure.py`), never a re-implementation. "lossless" = how many
"can the same question still be answered" probes survive; a probe whose
extractor finds nothing is **INVALID**, never a pass (§11.4.201(6)).

> **Wire-format caveat that changes how to read the Tokan column.** These numbers
> are Tokan's CDM applied to `role == "tool"` messages carrying **plain-string**
> content — the OpenAI wire. On the **Anthropic wire**, where `tool_result`
> arrives as a content *block*, Tokan's `normalize_messages` keeps the block
> **verbatim** and compacts nothing (verified: a 5,000-char `tool_result` block
> passes through byte-identical, while the same text as a string shrinks to
> 2,026 chars). So on Claude Code — Tokan's own headline integration — its main
> saving does not fire at all. Measured both ways below.

| # | Payload (real, from this repo) | Produced by | orig tok | Tokan tok | save | lossless | llmslim tok | save | lossless |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| P1 | gate run log, 8 real gates | `Bash` | 2,483 | 1,911 | 23.0% | 4/4 | 1,034 | 58.4% | 3/4 |
| P2 | captured RED test log | `Bash` | 2,065 | 831 | 59.8% | 1/2 | 1,027 | 50.3% | **2/2** |
| P3 | go-test verdict log (961 lines) | `Bash` | 31,244 | 1,839 | 94.1% | 2/2 | 10,994 | 64.8% | 2/2 |
| P4 | zero-findings ledger, 1,311 records | `Read` | 101,883 | 5,262 | 94.8% | **1/2** | 101,883 | **0.0%** | 2/2 |
| P5 | CodeGraph `explore` result | `mcp__codegraph__explore` | 7,181 | 741 | 89.7% | **1/2** | 7,181 | **0.0%** | 2/2 |
| P6 | source file read (`db.go`) | `Read` | 15,535 | 510 | 96.7% | **0/2** | 15,535 | **0.0%** | 2/2 |

What the losses actually are (all reproduced in `evidence/measure_run.txt`):

* **Tokan on P6, the decisive case**: 15,535 → 510 tokens = **96.7% of a source
  file discarded** (59,468 → 1,820 chars; 238 of 1,246 non-blank lines survive).
  An agent told to edit `db.go` receives ~4% of it. This is not an optimisation,
  it is data loss.
* **Tokan on P4**: 60 of 1,311 `finding_id`s survive — the rest are inside the
  elided middle.
* **Tokan on P5**: 8 of 11 CodeGraph file paths survive. Honest correction: the
  *"Blast radius"* heading **is** retained (it sits at line 4, inside head-40);
  only the trailing paths are lost. My first assertion claimed otherwise and was
  wrong; `tools/assert_verdicts.py` now asserts the measured fact.
* **llmslim on P1**: 2 of 6 `### rc=` exit markers dropped (it keeps failures,
  discards success lines).
* **Honest evaluation gap**: the CodeGraph symbol probe extracted **0 symbols**
  (the payload's layout does not match the extractor) and is reported INVALID —
  that dimension of P5 is unmeasured, not passed.

Determinism, N=3: **18/18 configurations byte-identical** (`evidence/determinism.json`).

**Reading the Tokan column correctly.** Tokan is therefore one of two things
depending on the wire: on the **OpenAI wire** it is the lossy truncator measured
above; on the **Anthropic wire (Claude Code, Pi, llmslim's target)** it is a
**no-op for tool results** — it saves 0% of the payload classes it advertises
compressing, while still adding a proxy hop, answer replay and the fabrication
path in section 3. Neither configuration is adoptable.

---

## 3. The cache trap — measured, and it is not where the naive theory says

A proxy that rewrites earlier bytes can invalidate the provider prefix cache,
making cost rise while token counts fall. Measured with a stub upstream that
records the **exact forwarded bytes** (`tools/cache_probe.py`):

| Configuration | Prefix stable across turns? | Evidence |
| --- | --- | --- |
| Control: no proxy | PREFIX-STABLE | `evidence/cache/cache_verdicts.json` |
| **Tokan** | **PREFIX-STABLE** | byte-identical prefix over 3 messages |
| **llmslim** | **PREFIX-STABLE** | byte-identical prefix over 3 messages |

Both tools survive the naive trap because each applies a **pure per-message
function** to history, so turn 2 re-derives turn 1's exact bytes.

**I also probed the block-cache-loss case** (llmslim restarted with a fresh
`--db` on turn 2). Recorded bodies (`evidence/cache/llmslim_fresh_bodies.json`)
show the earlier tool output compressed **identically in both turns**
(10,968 tokens each) with a byte-identical prefix, so the fresh-store case is
**PREFIX-STABLE too**. An earlier scratch reproduction suggested the opposite
(+21,276 tokens when the store was lost); that observation did **not reproduce**
under the checked-in harness and is **WITHDRAWN** — the recorded artefact is
authoritative. Keeping `--db` persistent is still recommended, as a precaution
rather than a measured requirement.

What the probe did establish, with the control needle firing correctly:

| Configuration | Forwarded `tool_result` tokens | Prefix stable |
| --- | --- | --- |
| no proxy (control) | 31,244 (raw) | yes |
| **Tokan, Anthropic wire** | **31,244 (untouched)** | yes |
| **llmslim, persistent store** | **10,968** | yes |
| **llmslim, fresh store** | **10,968** | yes |

**Verdict: no measurable cache regression from either tool.** The cache trap the
brief anticipated did not materialise on these wires, because both transforms are
deterministic functions of message content. llmslim is the one that actually
changes the bytes (3.5x on this payload), and it does so cache-safely.

### Tokan's other disqualifier: it can fabricate an answer

Verified live: a query shaped `line 42 … context:` was routed `local` and
answered `"(deterministic) requested line 42"` **without any model call**. For a
repository whose whole purpose is that no PASS is ever bluffed (§11.4, §11.4.6),
a tool that can hand an agent a canned string dressed as a model answer is
disqualified outright.

### Tokan cannot be pointed at our gateway

`ProxyConfig.anthropic_upstream` is hardcoded `https://api.anthropic.com` with
**no CLI flag and no env override** (`proxy/interceptor.py:135`). During this
evaluation `--upstream` was set, and Tokan still sent `/v1/messages` to
api.anthropic.com, where it was rejected **401** before any processing.
Disclosed for completeness: synthetic test payloads (plus one real go-test log)
were sent to that endpoint without a valid key and rejected at authentication.
Every measurement in this pack was taken **in-process** with
`anthropic_upstream` overridden to a local stub; no valid credential was used.

---

## 4. Interaction with CodeGraph and Lumen (the whitelisting answer)

| Question | Answer |
| --- | --- |
| Can Tokan be configured to skip specific MCP tool results? | **No.** It has no tool-name awareness at all: `normalize_messages` truncates every `role == "tool"` message regardless of which tool produced it. Grep for allow/bypass/whitelist knobs returns nothing. |
| Can llmslim? | **Yes, by construction.** `Policy.tools` defaults to `{Bash, PowerShell, Grep, Glob, WebFetch, WebSearch, Monitor}`; `mcp=False` (every MCP result untouched); `compress_json=False` (JSON untouched); `--never` excludes specific tools; `--tool` opts one in. |

Measured consequence: with defaults llmslim leaves CodeGraph (P5) and source
reads (P6) **completely untouched — 0.0%, lossless**. Opting in with `--mcp` is
exactly what breaks it: P5 drops to 2,564 tokens with the blast-radius section
and 9 of 11 paths gone. **Recommendation: llmslim, if used at all, only with its
default tool list; never `--mcp`, never `--tool` for CodeGraph or Lumen tools.**

---

## 5. Does it pay? Break-even, with the cost term the vendor's own source names

llmslim's own comment (`proxy/cli.py:26-28`) records that pointing Claude Code at
a custom base URL disables deferred tool search, so it sends **every tool
definition on every request — about 7,100 more tokens per request**.

* One large build log kept compressed in history: **+20,250 saved/request** ⇒ net **+13,150**/request.
* A session with **no** Bash-class log: net **−7,100**/request — a **loss**.
* Our heaviest payload classes (source reads via `Read`, retrieval via
  CodeGraph/Lumen MCP) are **untouched** by llmslim's default policy, so they
  contribute savings of exactly zero while still paying the 7,100 overhead.

Our tool surface is large (440 gate scripts, CodeGraph + Lumen MCP). The 7,100
figure is the vendor's measurement on their setup; on ours it can only be
**larger**, which moves the break-even further against adoption.

---

## 6. Recommendation

**Adopted by default: nothing.**

* **Tokan — reject.** On the Anthropic wire it compacts nothing (0% on tool
  results); on the OpenAI wire it is lossy on exactly the payloads we care most
  about (96.7% of a source file, 95% of a ledger). No tool allowlist, answer
  replay that skips the model, a local-answer path that can fabricate, and a
  hardcoded upstream. Immature (0 stars, 5 open issues, ~6 weeks old).
* **Tailspin — reject as nonexistent.** No artifact implements the claim; the
  name resolves to an unrelated 2009 PyPI package and an unrelated log highlighter.
* **llmslim — approved for OPTIONAL, operator-enabled, narrow use only**, and
  **not enabled by default**: Bash-class tool output only, default tool list,
  **never `--mcp`**, persistent `--db`. Useful when a session is dominated by
  build/test logs; a net loss otherwise. Wiring and rollback: `INTEGRATION.md`.

**Deliberately rejected:** routing our traffic through any third-party gateway by
default; any compression of `Read` output or of MCP retrieval results; treating
"tokens down" as success without a lossless probe; and accepting any vendor
percentage without re-measuring it on our payloads — the vendor's 24–59% and
70–95% figures did not reproduce as stated on our data.

---

## Artefacts

```text
docs/qa/proxy_eval_2026_12_05/
├── README.md                  this document
├── INTEGRATION.md             default-OFF wiring per platform + rollback
├── MANIFEST.md                input provenance + sha256
├── commands.sh                exact reproduction commands
├── SHA256SUMS                 checksums for every artefact
├── inputs/                    P1..P6 — the six real payloads (607 KB)
├── outputs/{tokan,llmslim_default,llmslim_mcp_optin}/   exact forwarded bytes
├── evidence/
│   ├── table_final.json       the machine-readable measurement table
│   ├── measure_run.txt        the run that produced it
│   ├── determinism.json       N=3 byte-identical record
│   ├── assert_run.txt         12/12 verdict assertions passing
│   └── cache/                 cache_verdicts.json + captured request bodies
└── tools/
    ├── measure.py             the measurement harness
    ├── dump_outputs.py        forwards + determinism dumper
    ├── assert_verdicts.py     regression assertions on every verdict
    └── cache_probe.py         prefix-stability / block-cache-loss probe
```

Re-run everything: `bash commands.sh` (needs an evaluation-only install; see
`INTEGRATION.md`).
