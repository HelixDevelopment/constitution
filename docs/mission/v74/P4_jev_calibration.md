# v74 P4 #2 — Jev calibration: shadow → evidence-based enforcement

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:38:00Z |
| Status | active |

## Table of contents

- [Verdict](#verdict)
- [What was run (exact commands and their real output)](#what-was-run-exact-commands-and-their-real-output)
- [Per-type agreement](#per-type-agreement)
- [Why nothing is calibratable — root cause chain](#why-nothing-is-calibratable-root-cause-chain)
  - [Link 1 — the decision log is hashed-only **by design** (correct, and not the defect)](#link-1-the-decision-log-is-hashed-only-by-design-correct-and-not-the-defect)
  - [Link 2 — the designed material is `calibration-samples.jsonl`, and it has never existed](#link-2-the-designed-material-is-calibration-samplesjsonl-and-it-has-never-existed)
  - [Link 3 — the code that actually runs has **no** sampling feature](#link-3-the-code-that-actually-runs-has-no-sampling-feature)
  - [Link 4 — the labeller is NOT the blocker](#link-4-the-labeller-is-not-the-blocker)
- [Which types qualify for enforcement](#which-types-qualify-for-enforcement)
- [Can enforce mode be safely enabled? — no, for two independent reasons](#can-enforce-mode-be-safely-enabled-no-for-two-independent-reasons)
- [Exact path to making calibration possible](#exact-path-to-making-calibration-possible)
- [Side findings surfaced while measuring (not fixed here)](#side-findings-surfaced-while-measuring-not-fixed-here)
- [What this report does not claim](#what-this-report-does-not-claim)

## Verdict

**Zero question types reached the floor. Enforce mode cannot be enabled, and enabling it today would be a §11.4.285(C) violation.**

The decision layer has never been calibrated. `jev-thresholds.json` does not exist at either candidate path, and no
calibration status file existed before this run. The calibrator was run and it **refused correctly**: it produced
`result: nothing-calibratable`, `per_type: {}`, wrote **no** thresholds file, and exited 1. The reason is not a
missing provider and not a missing labeller — it is that **`decisions.jsonl` contains no row the calibrator is allowed
to label**, and the file that is supposed to supply such rows (`calibration-samples.jsonl`) has never been written.

| Metric | Value |
| --- | --- |
| Question types present in traffic | **1** (`gate`) |
| Question types with any calibratable row | **0** |
| Question types meeting floor 0.90 with ≥30 samples | **0** |
| Thresholds earned | **0** (`jev-thresholds.json` absent) |
| Enforce mode safely enableable | **NO** — two independent blockers, below |

Anti-bluff statement: no threshold was invented, no agreement figure was estimated. `per_type` is the empty object the
producer itself wrote, not a placeholder.

## What was run (exact commands and their real output)

```
$ bash scripts/jev/jev-calibrate.sh --dry-run
jev-calibrate: 223469 of 223469 decision/sample row(s) lack question/criteria/state_text;
               nothing calibratable (see header)
exit=1

$ bash scripts/jev/jev-calibrate.sh
jev-calibrate: 223475 of 223475 decision/sample row(s) lack question/criteria/state_text;
               nothing calibratable (see header)
exit=1
```

Artifacts after the run — the status file is the honest record; no thresholds file was created:

```
$ jq . ~/.local/state/jev/jev-calibration-status.json        # mode 0600
{
  "version": 1,
  "last_run_ts": 1796510057,
  "result": "nothing-calibratable",
  "floor": 0.90,
  "min_sample": 30,
  "rows": { "total": 223475, "calibratable": 0, "skipped_uncalibratable": 223475 },
  "per_type": {},
  "demoted": [],
  "samples_watermark_ts": 0,
  "next_due_ts": 1796596457,
  "trigger_n": 200,
  "inputs_fingerprint": "constitution=ee17deea8741;decision_model=decide-nli"
}

$ ls ~/.config/jev/jev-thresholds.json ~/.local/state/jev/evidence/jev-thresholds.json
  (both absent — correct: the calibrator refused)
```

The consumers report the refusal honestly rather than a silent `n/a`:

```
$ bash scripts/jev/jev-status.sh --json | jq .calibration_summary
{ "schema_ok": true, "result": "nothing-calibratable", "last_run_ts": 1796510057,
  "last_run": "2026-12-05T22:34:17Z", "promoted": [], "demoted": [],
  "agreement": null, "types": 0 }

$ bash scripts/gates/cm_jev_wiring.sh
CM-JEV-WIRING ok: clause 6: skipped (mode=shadow, enforce not active)
CM-JEV-WIRING: GREEN
```

## Per-type agreement

The calibrator keys a question type on `question_type`, else the criteria shape (`allow/ask/deny` → `gate`,
`true/false` → `risky`, otherwise `crit_<keys>`), falling back to the question text. Because **no row passes the
gate that would let the type be derived from criteria**, the only type name available is the recorded question string.
Exactly one survived.

| Question type | Calibratable rows | Labelled (n) | Agreement | Floor | Min sample | Promoted | Mode | Reason |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `gate` | 0 | 0 | not measured | 0.90 | 30 | no | shadow | no row carries question+criteria+state material, so nothing is labellable |
| `risky` | 0 | — | — | 0.90 | 30 | no | shadow | **absent from traffic**: only the `gate` question is asked; the `risky` sub-question is embedded in the same request |
| *(no other type)* | — | — | — | — | — | — | — | the corpus contains no other question type |

`risky` is listed because the request body asks both questions (`{gate: {...}, risky: {...}}`); no decision row records
a `risky` question answer of its own. It is therefore not a measurable type, only an addressable one.

**Agreement is `not measured`, not `0.00` and not `null-agreement-but-close`.** There is no labelled sample, so no
agreement statistic exists at any confidence bin for any type. Reporting a number here would be fabrication.

## Why nothing is calibratable — root cause chain

Each link is measured, not inferred. The control needle (§11.4.273) is applied to every zero below.

### Link 1 — the decision log is hashed-only **by design** (correct, and not the defect)

Single consistent snapshot, `sha256(first16)=90cef83443198b01`, 59,756,317 bytes:

| Literal searched | Hits |
| --- | --- |
| `"question":"gate"` | 223,640 (100% of 223,640 lines) |
| `"state_hash"` | 223,641 |
| `"criteria"` | **0** |
| `"state_text"` | **0** |
| `"label_hint"` | **0** |
| calibratable rows (the calibrator's own selector) | **0** |
| `ZZZ_fabricated_needle_not_present` (negative control) | 0 |

The instrument can see into these lines — it finds `state_hash` on every one — so the three zeros are a real absence,
not a blind measurement. A representative row:

```json
{"ts":1796510015422,"agent":"pi","tool":"bash","state_hash":"08a464762920586f","question":"gate",
 "class":"gate","answer":"allow","risky_p":0,"confidence":0.91,"latency_ms":174,
 "endpoint":"jev-typesafe","mode":"shadow","enforced":false,"http_status":200,"fallback":null}
```

`decisions.jsonl` is hashed-only **on purpose** (privacy: it never stores raw tool input). §11.4.285(A) requires exactly
this ("state hash only, never raw state — secrets hygiene"). So link 1 is compliance, and it means the calibration
material must come from somewhere else.

### Link 2 — the designed material is `calibration-samples.jsonl`, and it has never existed

`jev-calibrate.sh` reads **two** sources: `decisions.jsonl` **and** `$JEV_STATE_DIR/calibration-samples.jsonl`, both
under the same row contract. That second file is written by the gate's `_calibration_sample()` — 1-in-N
(`JEV_CALIBRATION_SAMPLE_N`, default 10, 0 = off), 0600, structural skeleton (allowlist tokenizer, never a redacted
copy of the input), 7-day prune, ~2 MiB cap — and it stores precisely what the calibrator needs:
`question`, `criteria`, `state_text`, `answer`, `confidence`, `endpoint`.

```
$ ls -la ~/.local/state/jev/calibration-samples.jsonl
  NO calibration-samples.jsonl
```

`jev-calibration-status.json.samples_watermark_ts` is `0`, which is the producer's own evidence that it has never seen
a single sample row.

### Link 3 — the code that actually runs has **no** sampling feature

The gate on the production path is the one registered in `~/.claude/settings.json`:

```
JEV_BASE_URL=https://api.typesafe.ai JEV_KEY_VAR=TYPESAFE_API_KEY JEV_MODE=shadow JEV_MODEL=jev-latest
JEV_AGENT=claude bash /home/milosvasic/Projects/claude_toolkit/scripts/jev-gate.sh
```

| Property | LIVE gate (`~/Projects/claude_toolkit`, sha256 `b2c6b253…`, HEAD `ac258e3`) | Vendored gate (`constitution/submodules/claude_toolkit`, sha256 `5fd60880…`) |
| --- | --- | --- |
| `_calibration_sample()` | **absent** | present (line ~927) |
| `JEV_CALIBRATION_SAMPLE_N` | **absent** | present (line 32, default 10) |
| writes `calibration-samples.jsonl` | **never** | yes, 0600, pruned |
| records `criteria` in the decision row | no (only `state_hash`) | no (only `state_hash`) — same privacy model |

So the remedy exists in the vendored copy and is **not in the code that decides today's traffic**. The vendored copy's
own header records this exact measurement from 2026-12-01 ("203041/203041 skipped") and `J-03` built `_calibration_sample`
in response; that remedy is undeployed on the claude platform.

Honest caveat: `submodules/claude_toolkit` is an **uninitialised** submodule (`git submodule status` shows the `-`
prefix and there is no `.git`), so the file I read there cannot be pinned to the recorded gitlink `9a9b494f…`. I can
prove what that file *says*, not that it is the pinned revision.

### Link 4 — the labeller is NOT the blocker

The other candidate blocker was ruled out. The toolkit alias file resolves and exists
(`~/.local/share/claude-multi-account/aliases.sh`, 141,765 bytes), and the calibrator's default alias `claude` selects
the native Sonnet labelling path per §11.4.231. The labelling step was therefore **never reached** — it is not broken,
just unexercised, because there is nothing to label.

## Which types qualify for enforcement

**None.** Under §11.4.285(C) a type enters enforce only when calibrated agreement ≥ the declared floor (0.90) **and**
the labelled sample ≥ the declared minimum (30). With `n = 0` and agreement unmeasured, no type can qualify — the first
clause fails on total absence, not on a marginal score.

## Can enforce mode be safely enabled? — no, for two independent reasons

**Blocker A — nothing is earned.** With no `jev-thresholds.json`, `lib_decide.sh` already degrades safely:
`jev_effective_mode` returns `shadow` with reason `no-promoted-threshold` (`lib_decide.sh:534`). Enforcement on the
constitution decide path is therefore gated by construction, and the gate agrees: `CM-JEV-WIRING` clause 6 shows
`skipped (mode=shadow)`, and its paired mutation D asserts that `JEV_MODE=enforce` with no thresholds is rejected.

**Blocker B — the live platform gate does not consult earned thresholds at all.** This is the one that makes a naive
flip dangerous. The gate on the production path (`~/Projects/claude_toolkit/scripts/jev-gate.sh`) contains **no**
reference to `jev-thresholds.json` and **no** per-type promotion concept:

```
$ grep -n 'threshold' scripts/jev-gate.sh        # (live checkout)
56:# only when the operator hasn't already pinned a threshold via env.
60:  _jev_lock_ask=$(jq -r '.ask_threshold // empty' "$_jev_lock_file" ...)
61:  _jev_lock_deny=$(jq -r '.deny_threshold // empty' "$_jev_lock_file" ...)
```

`JEV_MODE=enforce` there enforces straight from the model's answer plus an optional operator-pinned
`ask_threshold`/`deny_threshold`. So flipping `JEV_MODE=enforce` today would enforce **un-calibrated** decision-model
answers on the claude platform — the exact thing §11.4.285(C) forbids ("enforcement without calibration is
non-compliance"). The safe state is the current one: `JEV_MODE=shadow`.

## Exact path to making calibration possible

The loop, the labeller, the scheduler, the status contract and the gate are all present and working. One artefact is
missing. In dependency order:

1. **Deploy the sampling producer to the code that runs.** The gate on the production path must be the revision that
   contains `_calibration_sample()` — either point the hook at an updated `claude_toolkit` checkout, or update the
   live checkout from the vendored revision, or set `JEV_CALIBRATION_SAMPLE_N` on a gate that supports it. Until the
   running gate can write `calibration-samples.jsonl`, calibration is structurally impossible regardless of how often
   the timers fire.
2. **Let samples accumulate**, then run `jev-calibrate.sh --now`. Sample volume will not be the constraint: the last
   7 days hold 40,315 decisions, so 1-in-10 retention yields thousands of rows against a per-type minimum of 30.
   Agreement remains genuinely unknown until then, and must not be predicted.
3. **Only then** may a type promote, and only if a confidence bin reaches 0.90. Promotion is per type **and** per
   `(endpoint, model)` group, so the endpoint that answered matters: recent traffic is `jev-typesafe` (99.70% ok) and
   `api.typesafe.ai` (100%); `jev-openrouter`'s 176,234 historical `endpoint_error` rows are no longer selected and
   carry no recent weight.
4. **Only then** consider enforce mode — and only on a path that reads the earned thresholds.

## Side findings surfaced while measuring (not fixed here)

Recorded per §11.4.302 (every spotted issue becomes a tracked item and is not left behind). None was repaired by this
report, and none is claimed repaired.

**F1 — 27.8% of recent pi decisions never reached the decision model.** `fallback: endpoint_origin_not_approved`,
`http_status: null`, `confidence: 0`, `answer: allow` (548) / `ask` (7) in the last 2,000 rows; 6,352 occurrences
spanning 2026-12-05T11:45:57Z → 22:35:06Z, **38 of them in the final 30 minutes**, all `agent: pi`. The answer in those
rows is the gate's own default, not a model decision.

The condition is largely cured but not eliminated: refusals per 30-minute bucket ran 92–1,166 before the `CON-705` fix
(`plugins/pi-jev-gate/pi-jev-gate.ts`, mtime 2026-12-05 19:12Z) and fell to 3–74 after ~19:30Z. The residual cause is
**UNCONFIRMED**. Two candidates were examined and neither is proven: a long-lived pi session still holding the pre-fix
module in memory, and the symlink-loaded extension deriving its shipped-pin path from `import.meta.url` — measured
reproducible arithmetic, the candidate would be
`~/.pi/submodules/claude_toolkit/scripts/providers/jev.json` (`exists=false`) versus the real pin
`~/Projects/constitution/submodules/claude_toolkit/scripts/providers/jev.json` (`exists=true`). Why: the installed
extension `~/.pi/agent/extensions/pi-jev-gate.ts` is a **symlink** into the repo (same sha256 `b8ad7428…`), and
`CLAUDE_TOOLKIT_DIR` is unset, so whether the pin is found depends on which path pi's loader reports. I did not
establish that, so I do not assert the mechanism.

This matters for calibration beyond hygiene: rows with no model answer are worthless as agreement evidence, and 28% of
one platform's traffic being unanswered means any calibration sample drawn from that window understates nothing but
mismeasures representativeness.

**F2 — the standing calibration loop reports success while calibrating nothing.** All four timers are installed and
firing (`jev-calibrate`, `-weekly`, `-trigger`, `-stale`; last runs 2026-12-05T23:34 CET, `Result=success`). The
scheduler maps the calibrator's `rc=1` ("nothing calibratable") to exit 0
(`jev-calibrate-schedule.sh:100: [ "$rc" -eq 1 ] && exit 0`). That is defensible — an empty run is not a scheduler
failure — but it means a green timer is **not** evidence of calibration progress. The truth is still available and
honest: `jev-calibration-status.json.result = nothing-calibratable` and `jev-status --json` surfaces `types: 0`. Anyone
reading only the timer result would conclude the wrong thing.

**F3 — the live gate cannot honour an earned threshold even if one existed.** See Blocker B. This is the conformance
gap that must be closed before enforce mode is enabled on the claude platform, independently of whether calibration
ever succeeds.

## What this report does not claim

- It does not claim the decision model agrees with anything — agreement is unmeasured.
- It does not claim the corpus is unusable forever: 40,315 decisions in the last 7 days show a live, working layer; what
  is missing is the *calibratable* projection of it, and that is one deployable artefact away.
- It does not claim the residual pi refusals are fixed, nor that F1's mechanism is the symlink path — that is
  explicitly UNCONFIRMED.
- It does not claim `submodules/claude_toolkit` is at the pinned revision; it is uninitialised and unverifiable by me.
