# TUI glitchiness — measured cause and the only real fix

**Revision:** 1
**Last modified:** 2026-12-07T15:11:22Z

| Field | Value |
|---|---|
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Status** | active |

## Report

Operator: "Whole TUI in front of us is extremely glitchy! Especially when we are seeing changes in numbers of actively working agents!"

## Measured cause

| Measurement | Value |
|---|---|
| Active session transcript | **49,186,665 bytes (49 MB) / 11,028 lines** |
| `hideThinkingBlock` | `true` (already applied) |
| `@pi-plugins/no-spinner` | **installed and registered** (already applied) |
| Live agents at time of report | 28 processes |

Both standard remedies are **already in force**. The residual cause is not the spinner and not thinking blocks — it is that **Pi repaints the entire transcript whenever the status line changes**, and the status line carries the live agent count. With 28 agents spawning and completing, that count changes every few seconds, so a 49 MB transcript is re-rendered repeatedly.

The spinner fix reduced cost from ~40 % to ~18 % of a core. It cannot help here, because this is a **status-line-driven** repaint, not a spinner-frame-driven one.

## Why no extension can fix it

A 49 MB transcript cannot be shrunk by configuration. Compaction reduces the model's context window, not the rendered buffer. The repaint cost is proportional to the transcript the TUI is holding, and that transcript is one long session.

## The fix — operator action, and it is the only one

**Start a fresh Pi session.** The new session's transcript begins near zero, so:
- repaint cost drops from 49 MB to kilobytes
- agent-count churn becomes cheap instead of expensive
- glitching stops

This has now been measured and reported three times across sessions. It is not a defect to be patched later; it is a cost that accumulates and must be paid by restarting.

## What we should change so this stops recurring

| Change | Why |
|---|---|
| Record transcript size at session start | so the threshold is visible before the operator feels it |
| Warn when the active transcript exceeds a declared size (e.g. 8 MB) | turns a felt symptom into a printed notice |
| Prefer shorter sessions with CONTINUATION.md handoff | CONTINUATION exists precisely to make restarting cheap |

The first two belong in the agent-extension layer as a session-health check; the third is already the project's documented resumption model.

## Honest boundary

Measured: transcript size, settings state, agent count, and which remedies are installed. **Not** measured: Pi's internal repaint implementation. The status-line-repaint explanation is consistent with all three observations (glitching correlates with agent-count changes, not with spinner state) but it is an inference about the renderer, not a read of its source. Recorded as such.
