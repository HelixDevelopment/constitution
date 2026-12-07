# Feature Research Engine FAQ — real questions about §11.4.213 scheduling

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:17:37Z |
| Status | active |
Questions users actually ask about `scripts/feature/`. Reference detail is in
[`../manuals/feature_research_engine_manual.md`](../manuals/feature_research_engine_manual.md);
walkthroughs in [`../guides/feature_research_engine_guide.md`](../guides/feature_research_engine_guide.md).

---

**I asked for a feature and nothing was built. Is the engine broken?**

No — building is not its job. The `FEATURE` directive **schedules** a deep research and
implementation-planning effort; it does not execute it. The engine creates a tracked workable item
carrying the full work program as its acceptance criteria, syncs it, and appends to a durable queue.
The research itself is performed later by the standing autonomous loop when it claims the item.

The guarantee this engine provides is "the request cannot be lost". The guarantee the loop provides
is "the request gets done". Confusing the two is the mistake; the engine is honest about which one
it owns.

---

**Why does it create a `Task` and not a `Feature`?**

Because the *deliverable of this request* is research and planning work, not the feature itself. The
item tracks the effort of producing a plan; the feature that follows is a separate, later item with
its own type. Filing it as a `Feature` would make the tracker claim a capability exists when what
exists is a plan to consider one.

---

**The command exited 5. Was my feature request lost?**

No — exit 5 means the item **was created** and the doc-sync step failed afterwards. The item is in
the database.

What you must not do is re-run the same command: it would create a second item for the same request.
Fix the sync, or run the sync command directly. If you are unsure whether the first item exists,
look in the DB before running anything again.

---

**Why is exit 3 different from exit 4?**

They name different layers. Exit 3 means the delegated `report_item.sh` engine could not be found at
all — nothing ran. Exit 4 means it was found, ran, and refused to create the item; its own message
is the real cause. Exit 2 means your config was missing or invalid, before either layer started.

The layering matters because the remedy differs: 3 is an installation problem, 4 is a data or
argument problem, 2 is a configuration problem.

---

**Nothing was pushed to my tracker. Is that a failure?**

Not necessarily. There are three distinct, honest non-pushes, and only the third is a failure:

- **`tracker_client_absent`** — the `command` field is empty. This is the *correct* setting for a
  tracker whose client is not built yet.
- **`credentials_absent: unset env: NAME …`** — a variable listed in `required_env` is empty. The
  message names the variable, never its value.
- **a push failure** — the command ran and exited non-zero.

A tracker that silently reports success without running is the one outcome that would be a defect.
The engine refuses to fake a push (§11.4.10, §11.4.6).

---

**Does it print or store my credential values?**

No. It tests `required_env` variables for **presence only** — non-empty or not. It never reads,
prints, logs or stores a value. The verdict names the variable, like `credentials_absent: unset env:
CLICKUP_API_KEY`. If you ever see a value in the output, that is a leak worth reporting immediately.

---

**My config sets `sync_command: ""` and the sync is always skipped. Is that wrong?**

No — that is the documented way to say "this project has no export pipeline yet". The engine reports
an honest SKIP-with-reason rather than inventing a command. Inventing one would be worse: it would
either fail confusingly or, far worse, appear to work while syncing nothing.

Set it when you have a real sync wrapper, and pass `{db}` where the database path belongs.

---

**The queue file has a `|` inside my title and the table looks wrong.**

It should not — a literal `|` in the title is escaped before the row is written, precisely because
the title is the only user-influenced cell in that row and an unescaped pipe would shift the
Destination, Scheduled and Status columns one place right.

If you see a genuinely broken row, the write did not go through this engine (or an older version
did). The header, the table and the escaping are all part of the file the engine creates.

---

**Can two people schedule at once? Will the queue rows interleave badly?**

Each run appends one complete row with a single `printf`-style write. Rows do not interleave
mid-row. Two concurrent runs create two items, which is the honest outcome — they are two requests.
What the engine does **not** do is deduplicate: if both runs are the same request, you get two items,
and merging them is a tracker decision (§11.4.214 same-defect linking is the tracker-side answer).

---

**Why does the config have to be a superset of `reporting.example.yaml`?**

Because the item-creation, sync and tracker machinery is **not reimplemented here** — it is
delegated. The same config file is passed through to `report_item.sh`, so it must carry the keys that
engine reads (`db`, `id_prefix`, `default_severity`, `default_reported_by`, `sync_command`,
`evidence_dir`, `workable_items_bin`, `trackers`).

Only `research_doc_root` is this engine's own addition. A second, divergent tracker-push
implementation would be a bluff surface — two paths that could disagree about whether a push
happened.

---

**The item's description is enormous. Is that intended?**

Yes. §11.4.148 / §11.4.171 require a comprehensive description, and here the description *is* the
work program: the research mandate, the systematic-debug sweep of every gap, the documentation
requirements, the test-type and Challenge planning, the OpenDesign UI planning where applicable, the
CodeGraph integration, and the phased task breakdown. That description is what makes "done"
checkable later rather than a matter of opinion.

---

**Where does the research output go?**

Each request gets its own tree: `<research_doc_root>/<slug-of-title>_<UTC-timestamp>/`, with
`research_doc_root` defaulting to `docs/research`. The destination path is recorded in the created
item's description, so the destination is knowable from the item alone — you do not have to
reconstruct it from a timestamp.

The engine does **not** create the tree. The loop populates it when it works the item.

---

**`--dry-run` still exited non-zero. Why?**

A dry run validates everything up to the point of writing: config resolution, the delegated engine's
presence, the description's presence. A missing config (2), a missing delegate (3) or no description
(64) all fail during a dry run, because they would fail during a real run. A dry run that reported
success while the real run would fail would be useless.

What a dry run does not do is create the item or append the queue row.

---

**Can I change the item's type or prefix afterwards?**

The type is deliberately `Task` for the reason above. The id prefix comes from `id_prefix` in the
config and is monotonic per key — changing the prefix mid-register is a decision that preserves
existing ids, not a setting to flip. Neither is something to work around by hand-editing the
database: the tracker is the source of truth and the documents are regenerated from it.
