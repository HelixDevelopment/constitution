# Diagrams — index

**Revision:** 3
**Last modified:** 2026-12-05T00:59:18Z

Index of every Markdown document under `docs/diagrams/`. This file exists so that no document below is
an orphan: `README.md` links a directory, and a directory link resolves to its `README.md`
(§11.4.212 — no document may be unreachable from the README). Titles are each document's own
H1, read from the file itself; nothing here is invented.

The §11.4.258 diagram set: architecture, data flow, state-machine lifecycles and per-workflow
sequences, each rendered as an in-repo Mermaid block so it stays diffable (§11.4.220). Every file's H1
names the view it draws; the opening prose, where a file has any, names the source of truth the diagram
is read from.

**15 documents.**

- [Agent selection and headless run](agent_selection_sequence.md)
- [Architecture overview](architecture.md)
- [Data flow](data_flow.md)
- [Decision flow](decision_flow.md)
- [Extension lifecycle](extension_lifecycle.md)
- [Installer flow](installer_flow.md)
- [Layout before and after](layout_before_after.md)
- [Lifecycles and sequences](lifecycles.md)
- [Mode detection (ADD, UPDATE, LEGACY)](mode_detection.md)
- [Setup prompt rotation](prompt_rotation_state.md)
- [Release pipeline — eight phases, the evidence gate, and the publish read-back](release_pipeline.md)
- [Safety and backup model](safety_backup_model.md)
- [Trust model](trust_model.md)
- [Update flow](update_flow.md)
- [Workable-item mirror to external trackers — plan, guard, apply, verify, inbound](tracker_mirror_sequence.md)
