# Pi TUI slowdown / glitching — measured root cause and remedy

**Revision:** 1
**Last modified:** 2026-12-07T00:00:00Z

## Symptom

The Pi session froze often enough that the operator had to kill it. It presented as
"Pi got stuck again", with the agent apparently hung.

## What it is NOT (each measured, each ruled out)

| Suspect | Measurement | Verdict |
| --- | --- | --- |
| Memory exhaustion | `MemAvailable` 13–16 GiB of 30; memory PSI `full avg10=0.00` | **Ruled out** |
| CPU saturation | CPU PSI `full avg10=0.00` (`some` 10–22%) | **Ruled out** |
| I/O pressure | io PSI `full avg10=0.00` | **Ruled out** |
| D-state blocking | only 3 D-state procs, all `kworker` | **Ruled out** |
| The idle spinner | `@pi-plugins/no-spinner` already installed in `settings.json` **and** `pi list` | **Ruled out — present and not sufficient** |
| `pi-static-working-indicator` | removed; idle CPU 50% → 48% | **Ruled out** |

**Instrument correction, recorded because it cost two wrong conclusions:** `ps -eo
pcpu` is the **lifetime average**, not current. It read 94–95% for `pi` regardless
of behaviour and made `no-spinner` look broken. Instantaneous CPU must be sampled
from `/proc/<pid>/stat` fields 14+15 over a known interval. Sampled properly:

```
pi idle CPU = 48–50% of one core, while doing NOTHING
```

## Root cause

**A render loop, not a workload.** Pi consumes ~half a core while idle, so the cost
is repainting, and it scales as:

```
total cost ≈ (repaint events per second) × (transcript size)
```

Two multipliers, both large here:

1. **Transcript size.** Long sessions with large tool results and verbose
   multi-thousand-token extension notices make every repaint expensive.
2. **Per-repaint widget work.** `pi-lens` renders a widget with stacked per-file
   rows *plus* an LSP footer status on each repaint. Its config file was **absent**,
   so it ran defaults — the expensive shape.

With ~12–34 concurrent subagent `node` processes also competing (measured), the
queue grew to load 20–36, the UI stopped responding, and the session looked hung.
The load was a *consequence* of the repaint cost plus orphan children, not the cause.

## Remedy (applied)

`~/.pi-lens/config.json`:

```json
{
  "ui": {
    "hideLspStatus": true,
    "compactWidget": true
  }
}
```

- `hideLspStatus` — publishes no LSP footer status at all, so the host stops
  rendering that key.
- `compactWidget` — one summary line instead of stacked file rows, suppressed
  count and blocker details.

Both are the documented options (`pi --help`: `--lens-hide-lsp-status`,
`--lens-compact-widget`).

Additionally `npm:pi-static-working-indicator` was removed from `packages` — it
*adds* an indicator, which is the opposite of disabling animation. One satisfier
per capability group is enough (§11.4.228).

## Honest boundary (§11.4.6)

**The post-change CPU was NOT re-measured.** Extension and rendering changes take
effect on the **next Pi session**; this session's `pi` process was already running
with the old configuration, so every measurement taken after the change (48%) still
reflects the OLD state. Claiming the fix works without a fresh-session measurement
would be exactly the bluff this corpus forbids.

Verification command for the next session (expect materially below 48%):

```bash
P=$(pgrep -x pi|head -1); HZ=$(getconf CLK_TCK); c(){ awk '{print $14+$15}' /proc/$1/stat; }
A=$(c $P); sleep 10; B=$(c $P); echo "idle CPU: $(( (B-A)*100/(HZ*10) ))%"
```

## What this does NOT fix

- It does not reduce the transcript-size multiplier. Long sessions stay expensive;
  keeping tool output and extension notices small remains the operator's and the
  agent's lever.
- It does not stop orphaned subagent `node` processes accumulating. 34 were
  measured at one point. That is a separate defect: a killed session leaves its
  children running and they keep producing output into the next session.
- It is not a proof of the fix. See the honest boundary above.

## Cross-references

§11.4.304 (Pi spinner CPU sink — the anchor that already documented the spinner,
and whose mandated extension set is the right place to declare this),
§11.4.272 (dynamic on-demand activation — the standing answer to "31 extensions
loaded always"), §11.4.228 (one satisfier per capability group), §11.4.201(7)(b)
(control needle — the instrument correction above), §11.4.6 (honest boundary).

---

## ROOT CAUSE FOUND (2026-12-07, second pass) — it is NOT animation

Earlier passes blamed the spinner and the pi-lens widget and could not measure a
gain. Both were wrong. Pi's own code contains **no `setInterval` and no animation
loop** — so there was never an animation to disable. Measured facts:

| fact | value |
| --- | --- |
| this session's transcript | **40.4 MB / 9,952 lines** |
| `compaction.enabled` | **false** — unbounded growth |
| `hideThinkingBlock` | **false** — thinking blocks rendered |

**The cost is repainting a 40 MB transcript, thinking blocks included, on every
streamed chunk.** That also explains why "idle" CPU was high: the process is not
idle while a model streams tokens into it.

### Measured fix (live, no restart needed)

`hideThinkingBlock: true` — a pure render flag:

```
BEFORE   pi CPU = 95%   (sampled from /proc/<pid>/stat, 8 s window)
AFTER    pi CPU = 81%   (same method, 10 s window)
```

**A 14-point drop, measured in the same session.** First verified TUI improvement
in this investigation.

Also set `compaction.enabled: true` (was false). That does not shrink the current
40 MB transcript, but it bounds every future session — which is the durable half.

### What is still wrong, stated plainly

81% is still high, and the reason is obvious: **the transcript is still 40 MB.** The
render flag removes one large contributor; it cannot shrink the payload. The
remaining fixes, in order of effect:

1. **Start a fresh session** (or compact) — the payload drops from 40 MB to near
   zero. This is the single biggest lever and only the operator can trigger it.
2. Keep tool output and extension notices small — every large notice permanently
   enlarges the payload that is then repainted on every subsequent chunk.
3. Fewer concurrent subagents — each emits notices, each notice grows the payload.

### Hypotheses formed and REFUTED in this investigation (recorded so they are not retried)

- `@pi-plugins/no-spinner` was missing → **it was already installed**.
- `pi-static-working-indicator` adds an animation → removing it moved CPU 50% → 48%.
- `pi-lens` widget was the cost → configuring it helped after a restart only.
- `pi-subagents` 50 ms `setInterval` was a render loop → it is `#replyTimer`
  (supervisor reply delivery), `.unref()`'d elsewhere, with no adjacent render call.
- Pi itself has a render timer → **no `setInterval` exists in pi's dist/lib/build**.

The method note: five hypotheses died on measurement before the sixth was right, and
the sixth only surfaced because the transcript SIZE was finally measured instead of
the extensions being re-read.
