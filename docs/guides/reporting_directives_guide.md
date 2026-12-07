# Reporting Guide — file one report and end up with a tracked, synced, evidenced item

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:06Z |
| Status | active. Task-shaped. Reference: [the manual](../manuals/reporting_directives_manual.md). |

## Table of contents

- [Before you start: three prerequisites](#before-you-start-three-prerequisites)
- [Task 1 — preview the item without writing it](#task-1-preview-the-item-without-writing-it)
- [Task 2 — create the item](#task-2-create-the-item)
- [Task 3 — choose the right `--kind`](#task-3-choose-the-right---kind)
- [Task 4 — report from a plain-language directive instead of a command](#task-4-report-from-a-plain-language-directive-instead-of-a-command)
- [Task 5 — recover when the sync step failed (exit 5)](#task-5-recover-when-the-sync-step-failed-exit-5)
- [Task 6 — run it unattended (CI, an agent, a hook)](#task-6-run-it-unattended-ci-an-agent-a-hook)
- [What "done" looks like](#what-done-looks-like)

"Why was it refused / why is it a SKIP" : [the FAQ](../faq/reporting_directives_faq.md).

This guide takes a report from "someone said something in chat" to "there is an item with an id, the
documents agree with it, and every mirror either has it or says honestly why not".

---

## Before you start: three prerequisites

```bash
# 1. a consumer config (the engine refuses to guess paths)
ls -l .helix/reporting.yaml || {
  mkdir -p .helix
  cp submodules/constitution/scripts/reporting/reporting.example.yaml .helix/reporting.yaml
  echo "EDIT .helix/reporting.yaml: set db:, sync_command:, trackers:"
}

# 2. the DB must already exist — the engine creates an ITEM, never the DB
ls -l "$(grep -E '^db:' .helix/reporting.yaml | sed 's/^db:[[:space:]]*//')"

# 3. the workable-items binary must resolve
ls -l submodules/constitution/scripts/workable-items/bin/workable-items 2>/dev/null \
  || echo "will fall back to \$WORKABLE_ITEMS_BIN or a go build"
```

If any of those is missing the engine fails **before** writing anything (exit 2 or 3), which is the
behaviour you want: a report that half-lands is worse than one that does not land.

## Task 1 — preview the item without writing it

Always do this once with a new config. `--dry-run` builds everything and writes nothing.

```bash
bash submodules/constitution/scripts/reporting/report_item.sh \
  --kind bug \
  --title 'Subtitles render the control-menu label' \
  --report 'The second display shows the chrome label instead of the dialogue cue.' \
  --scope 'presenter: PresenterAccessibilityService.kt' \
  --repro 'Play a RU title, open Audio & Subtitles, press back.' \
  --acceptance 'Only dialogue cues render; the denylist rejects chrome labels.' \
  --severity Critical \
  --dry-run
```

**How to verify the preview is complete before you spend a real id:** the rendered description must
contain your title, your scope, your reproduction and your acceptance text. Any section you omitted
shows as an explicit `UNKNOWN:` line — that is correct behaviour, not a bug, and it tells you exactly
which part of the report is still thin.

## Task 2 — create the item

Drop `--dry-run` and add `--json` if you want to script against the result.

```bash
bash submodules/constitution/scripts/reporting/report_item.sh \
  --kind bug --title '…' --report '…' --severity Critical --json
```

**How to verify all three steps happened**, in this order:

```bash
# (1) CREATE — the item exists with the right Type/Status/id
#     (read the id from the output/JSON, then query the DB)
sqlite3 docs/workable_items.db \
  "select id,type,status,title from items order by id desc limit 1"

# (2) SYNC — the derived documents agree with the DB
grep -n '<the id from step 1>' docs/Issues.md | head

# (3) PUSH — every tracker either PASSed or SKIPped with a named reason
ls -1 qa-results/reporting/*/                                        # newest evidence dir
python3 -c 'import json,glob,sys;
p=sorted(glob.glob("qa-results/reporting/*/result.json"))[-1];
d=json.load(open(p)); print(json.dumps(d, indent=1)[:1500])'
```

In `result.json` you want, for each tracker, either `PASS` or `SKIP` **with a reason**. Anything
labelled `PASS` without a real command behind it would be the faked push §11.4.202 forbids — a
tracker whose client is not built must read `SKIP tracker_client_absent`.

## Task 3 — choose the right `--kind`

| The report is… | Use | Why |
| --- | --- | --- |
| a defect in shipped behaviour | `--kind bug` | Type=Bug, and the closure vocabulary is `Fixed` |
| internal work — refactor, doc, gate, audit | `--kind task` | Type=Task; the lowest-stakes default when ambiguous |
| a new capability the product never offered | `--kind issue --type Feature` | Feature is the only type with the `Implemented` closure |

`--kind issue` requires `--type`. Without it the engine refuses (exit 64) — deliberately, because
inventing a classification is a §11.4.6 guess.

```bash
# a generic report, classified:
bash …/report_item.sh --kind issue --type Feature \
  --title 'Per-display font scale' \
  --report 'The TV needs its own default font size.' 

# running unattended, where asking is impossible: default to Task AND record the default
bash …/report_item.sh --kind issue --autonomous --report '…'
```

With `--autonomous` the item's description records, verbatim, that the classification was defaulted.
That is how a reader later knows to reclassify rather than trusting `Task`.

## Task 4 — report from a plain-language directive instead of a command

The three registered actions are `ISSUE`, `BUG` and `TASK`. All six grammar forms expand:

```
BUG :: the subtitles render the chrome label
BUG: the subtitles render the chrome label
DEFAULT::BUG :: the subtitles render the chrome label
/BUG the subtitles render the chrome label
BUG ---> the subtitles render the chrome label
/DEFAULT::BUG the subtitles render the chrome label
```

The single-colon form is safe to type because only **registered** actions expand: `TODO:` and
`WARNING:` remain ordinary text. If your platform's own `/bug` command collides, the bare slash form
is not honoured — use `/DEFAULT::BUG`, or the `BUG:` / `BUG ::` / `BUG --->` forms, which no host
command can shadow.

**How to verify the directive actually created an item:** the same three checks as Task 2. A
directive that was acknowledged in prose and produced no id is precisely the §11.4.202 failure —
the requirement was accepted and then evaporated.

## Task 5 — recover when the sync step failed (exit 5)

Exit 5 means: the item **was** created, and the documents are stale. Do not re-run the engine — that
would mint a second item for the same report.

```bash
# 1. read the failure
cat qa-results/reporting/*/sync.log | tail -20

# 2. fix the configured command, then re-run ONLY the sync
bash -c "$(python3 - <<'PY'
import yaml,subprocess,os
c=yaml.safe_load(open('.helix/reporting.yaml'))
db=c['db']
print(c['sync_command'].replace('{db}', db))
PY
)"

# 3. confirm the documents now carry the item
grep -c 'docs/Issues.md' /dev/null; grep -n "$ID" docs/Issues.md | head -3
```

If `sync_command` is empty, the engine reports an honest SKIP rather than inventing one — in that
case there is nothing to re-run and the documents are stale by configuration, which is a config
defect to fix in `.helix/reporting.yaml`, not a bug in the engine.

## Task 6 — run it unattended (CI, an agent, a hook)

```bash
export HELIX_REPORTING_CONFIG=/abs/path/.helix/reporting.yaml
bash …/report_item.sh --kind task --report-file /tmp/report.txt --json --no-tracker
echo "rc=$?"
```

Notes for automation:

- `--json` gives one object on stdout; progress and errors stay on stderr.
- `--no-tracker` is the right choice when the mirror is known to be unreachable — it removes a step
  that would only SKIP anyway. Do **not** use it to hide a tracker you were supposed to push to.
- exit 0 does **not** mean "everything passed": it means creation succeeded and every later step
  reported honestly. Parse the per-step verdicts; a run with three SKIPped trackers exits 0 and has
  mirrored nothing.

## What "done" looks like

| Question | Evidence |
| --- | --- |
| Is there exactly one item for this report? | the DB row and its id — not two, after a retry |
| Is the type right? | `type` column ∈ {Bug, Feature, Task}, and a defaulted classification says so in the description |
| Are the documents in sync? | the id appears in `docs/Issues.md` (and the other generated docs) |
| Is every mirror accounted for? | `result.json`: one `PASS` or one reasoned `SKIP` per configured tracker |
| Can you prove it later? | the `<evidence_dir>/<id>_<ts>/` directory with `result.json` and one log per step |

A report that is discussed, acknowledged, answered in prose, or "noted" without landing a tracked
item is a §11.4.202 violation — at the requirements-intake layer, not the code layer.
