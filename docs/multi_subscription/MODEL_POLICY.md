# Model policy — per-family defaults (operator mandate)

**Revision:** 1
**Last modified:** 2026-12-07T15:24:12Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Status** | active |

## The mandate

> "For Claude Code family we shall use Sonnet as default model, Opus for more complex problems and
> reviews. For Kimi Code, 2.7 (or higher) FLASHING / FAST model !!!"

## The policy, made mechanical

| Family | Default model | Escalation | Never default |
| --- | --- | --- | --- |
| Claude Code (`anthropic`) | **Sonnet** | **Opus** — complex problems and ALL reviews | Opus |
| Kimi Code (`kimi-coding`) | **2.7+ flashing/fast** | (none declared) | any non-fast tier |

This is the concrete instantiation of two existing anchors, not a new principle:
- §11.4.231 — lightest-capable-first, `sonnet` the default working tier, `opus` for every review
- §11.4.301 — pay-as-you-go default-DENY, the cheap tier is the default and an expensive tier needs
  an explicit opt-in

## MEASURED VIOLATIONS on this host (2026-12-08)

| Provider | Default today | Required | Verdict |
| --- | --- | --- | --- |
| `anthropic` | `claude-opus-5` (first in list) | `sonnet` | **VIOLATION** |
| `kimi-coding` | **not provisioned in `models.json` at all** | `2.7+` fast | **MISSING** |

`anthropic`'s model list currently begins `claude-opus-5`, `claude-opus-4-8`, `claude-opus-4-5`. The
first entry is what a session uses by default, so **every automatic turn defaults to Opus** — the most
expensive tier — which is exactly what §11.4.301 forbids for a default.

`kimi-coding` has credentials in `auth.json` but no provider entry in `models.json`, so it cannot serve
any model at all despite the subscription being paid for.

## Why this must be a gate, not a note

A default model that silently resolves to Opus costs real money on every turn while looking correct in
configuration. The violation is invisible until a bill arrives. It therefore needs the same treatment
as every other default-deny rule: a check that FAILs when the default tier is the expensive one.

## Required shape of the fix

1. `anthropic` default must be a Sonnet id; Opus remains *available* for explicit escalation and for
   the §11.4.209 review substrate (which is Opus-xhigh by mandate, so Opus must NOT be removed).
2. `kimi-coding` must be provisioned with a 2.7-or-higher fast model id, verified from the provider's
   own model list, not guessed.
3. A gate `CM-MODEL-DEFAULT-POLICY` asserting the default tier per family, with a paired mutation test
   that flips a default to Opus and requires the gate to FAIL.

## Honest boundary

The `anthropic` list order is measured from `models.json`. Whether Pi selects the first entry as its
default is an inference about Pi's model resolution, consistent with the "first in list" convention but
not read from Pi's source. The `kimi-coding` absence is directly measured. Kimi's real model ids are
NOT asserted here — they must be read from the provider, because a previous guide's model list was
found to be a union of two packages including ids no package declares.
