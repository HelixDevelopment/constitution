# Step 7 — `update_constitution.sh --check` in the consumer

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T15:30:01Z |
| Status | active |

## Table of contents

- [Output](#output)
- [Reading](#reading)
- [Verdict](#verdict)

Raw capture: `raw/07_update_check.log`. Run from the consumer root.

## Output

```text
[update-constitution] project: /mnt/DATA1TB/projects/llm_catalog
[update-constitution] submodule: submodules/constitution
[update-constitution] before: 52248269f22dced252c1168f282201f6fec7ce93
[update-constitution] target: helixconstitution-v73.8 = 7fa68731e2bf9263973011f8c4a044c8d8c83518
UPDATE_AVAILABLE=no
[update-constitution] already up to date: current 52248269f22dced252c1168f282201f6fec7ce93 is ahead of helixconstitution-v73.8
exit: 0
```

## Reading

It resolves the right things and explains itself: the project root, the submodule path, the current
gitlink, the newest tag it knows (`helixconstitution-v73.8`), a machine-readable
`UPDATE_AVAILABLE=no`, and a reason — the checked-out commit is **ahead of** the newest tag, which
is true (`52248269` is a post-v73.8 commit, and the consumer's staged `M submodules/constitution`
records it). Exit `0`, no mutation, nothing to do.

This is sensible output for a consumer: no git operation was attempted, no network fetch was needed
to answer, and the verdict is machine-parseable.

## Verdict

| Check | Command | Exit | Verdict |
| --- | --- | --- | --- |
| consumer update check | `bash submodules/constitution/scripts/update_constitution.sh --check` | 0 | PASS — `UPDATE_AVAILABLE=no`, reason given |
