# Feature Research Engine Guide — task by task

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:39:28Z |
| Status | active |
| Audience | A first-time user. No prior reading assumed. |
| Reference | [`../manuals/feature_research_engine_manual.md`](../manuals/feature_research_engine_manual.md) — config schema, exit codes, outputs. |

## Table of contents

- [What this engine is for, in one paragraph](#what-this-engine-is-for-in-one-paragraph)
- [Task: schedule a feature for the first time](#task-schedule-a-feature-for-the-first-time)
- [Task: schedule from a long or quote-heavy description](#task-schedule-from-a-long-or-quote-heavy-description)
- [Task: check what a run would do without creating anything](#task-check-what-a-run-would-do-without-creating-anything)
- [Task: find out why scheduling refused](#task-find-out-why-scheduling-refused)
- [Task: attach an external tracker](#task-attach-an-external-tracker)
- [Task: keep a scheduled request from being forgotten](#task-keep-a-scheduled-request-from-being-forgotten)
- [Task: turn off the sync or the tracker for one run](#task-turn-off-the-sync-or-the-tracker-for-one-run)
- [Task: recover when the research was never done](#task-recover-when-the-research-was-never-done)


Every task ends with **how to know it worked**. If you cannot check it, it did not happen.

---

## What this engine is for, in one paragraph

You have an idea for a feature. You do **not** want to start building it now, and you do not want a
chat message that quietly evaporates. You want it written down as a tracked piece of work with a
full research-and-planning brief attached, sitting in the project's single source of truth, so the
autonomous loop picks it up and drives it to a finished, wired, verified state. That is exactly what
this engine does — and nothing more. It schedules; it never executes the research.

---

## Task: schedule a feature for the first time

**You need:** a workable-items SQLite DB that already exists, and a config file.

1. Set up the config (once per project):
   ```bash
   mkdir -p .helix
   cp constitution/scripts/feature/feature.example.yaml .helix/feature.yaml
   ```
   Then edit `.helix/feature.yaml` and set at least:
   - `db:` — path to your workable-items database (it must already exist)
   - `id_prefix:` — your ticket prefix
   - `sync_command:` — your doc-sync command, or leave it empty to skip the sync honestly

2. Prove the config is readable before scheduling anything:
   ```bash
   bash constitution/scripts/feature/schedule_feature_research.sh \
       --description "probe: verify the config resolves" --dry-run
   ```

3. Schedule the real request:
   ```bash
   bash constitution/scripts/feature/schedule_feature_research.sh \
       --description "Add per-tenant rate limiting to the public API, with a documented quota model" \
       --title "Per-tenant API rate limiting"
   ```

4. Read the output. You should see the created item id and the queue path.

**It worked when** all three of these hold:

```bash
# 1. the command exited 0
echo "$?"
# 2. a row appeared in the queue
grep -c '| Queued |' docs/requests/feature_queue.md
# 3. the item exists in the DB via the tracker tool you normally use
```

An exit of `5` is a special case worth recognising: the item **was** created, the doc-sync failed.
Do not re-run the scheduler — that would create a second item. See the manual's exit-code table.

---

## Task: schedule from a long or quote-heavy description

Do not fight shell quoting. Put the text in a file.

1. Write the description to a file, e.g. `/tmp/feature-notes.md`.
2. Schedule from it:
   ```bash
   bash constitution/scripts/feature/schedule_feature_research.sh \
       --description-file /tmp/feature-notes.md
   ```
3. Or pipe it — with neither flag, the description is read from stdin:
   ```bash
   some-tool --emit-spec | bash constitution/scripts/feature/schedule_feature_research.sh
   ```

**It worked when** the command exits 0 and the queue gains exactly one row.

Piping nothing at all is exit **64** with a message telling you to pass a description. That is a
usage error, not a silent no-op.

---

## Task: check what a run would do without creating anything

```bash
bash constitution/scripts/feature/schedule_feature_research.sh \
    --description "dry run: nothing should be created" --dry-run --json
```

`--dry-run` computes and reports; it creates no item and appends no queue row. `--json` gives the
same facts as an object, which is what a script should parse.

**It worked when** the queue file's row count is unchanged afterwards and `--json` produced a
parseable object.

---

## Task: find out why scheduling refused

Work down this list; each step narrows the cause rather than guessing.

| Exit | First thing to check |
| --- | --- |
| `64` | you passed no description; supply `--description`, `--description-file`, or stdin |
| `2` | the config: is it at one of the searched paths, or passed with `--config`? Is `db:` pointing at a file that exists? |
| `3` | the delegated engine: does `constitution/scripts/reporting/report_item.sh` exist next to this engine? |
| `4` | the **delegate** refused to create the item — its own message is on stderr and is the real cause |
| `5` | the item was created; the sync command failed — fix the sync, do not re-run the scheduler |

**It worked when** you can name the exact cause from the message rather than from the exit code
alone. The exit code tells you *which layer* refused; the message tells you why.

---

## Task: attach an external tracker

Trackers push **after** the DB and docs are in sync, by the delegated engine.

1. In `.helix/feature.yaml`, add an entry:
   ```yaml
   trackers:
     - name: clickup
       command: bash tools/task_bridge/scripts/task_bridge_sync.sh --apply
       required_env: [CLICKUP_API_KEY, CLICKUP_LIST_ID]
       env_passthrough:
         TASK_BRIDGE_DB: "{db}"
   ```
2. Schedule a request (not a dry run, not `--no-tracker`).
3. Read the tracker verdict in the output.

**It worked when** the tracker's verdict says it pushed. The three honest non-pushes are distinct
and all correct:

- `tracker_client_absent` — `command` is empty; the client is not built yet
- `credentials_absent: unset env: NAME …` — an env var in `required_env` is empty
- a push failure — the command ran and failed

None of these is a PASS, and none is a fake. If you see a faked push, that is a defect worth
reporting: the engine tests env vars by presence only and never logs their values.

---

## Task: keep a scheduled request from being forgotten

You do not have to do anything — that is the point. But you can verify the guarantee:

1. Confirm the item is in the DB (your normal tracker view).
2. Confirm the queue row exists:
   ```bash
   grep 'YOUR-ITEM-ID' docs/requests/feature_queue.md
   ```
3. Confirm the item's description carries the research-doc destination path
   (`<research_doc_root>/<slug>_<timestamp>/`), which is where the loop will build the research tree.

**It worked when** the item, the queue row and the destination path all exist. A scheduled request
missing any of the three is a defect: §11.4.197 forbids a started effort evaporating.

---

## Task: turn off the sync or the tracker for one run

```bash
bash constitution/scripts/feature/schedule_feature_research.sh \
    --description "…" --no-sync --no-tracker
```

**It worked when** the item is created and the output records an honest SKIP for the steps you
turned off, rather than silence. A skip that reports nothing is indistinguishable from a failure
that reports nothing.

Leaving `sync_command` empty in the config achieves the same skip permanently, and is the correct
setting when the project has no export pipeline yet.

---

## Task: recover when the research was never done

This engine cannot tell you the research happened — it only guarantees the request was recorded.

1. Find the item in the DB.
2. Read its description: it contains the full research-and-planning work program that defines
   "done".
3. Check whether a research tree exists at the recorded destination.
4. If the tree is absent and the item is not closed, the item is **owed work**, not lost work — put
   it in front of the loop that claims items, or work it directly.

**It worked when** you can state, from the DB and the tree, whether the effort is completed, in
progress, or still queued. "Probably done" is not a state the Constitution accepts.
