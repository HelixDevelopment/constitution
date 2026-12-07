# Step 4 — the release engine refuses safely

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T15:29:59Z |
| Status | active |

## Table of contents

- [4a — no flags, from the consumer](#4a-no-flags-from-the-consumer)
- [4b — the consent gate, proved live with zero mutation](#4b-the-consent-gate-proved-live-with-zero-mutation)
- [Verdict](#verdict)

Raw captures: `raw/04*.log`. **`--yes` was never passed at any point.**

## 4a — no flags, from the consumer

```text
cwd: /mnt/DATA1TB/projects/llm_catalog
--- bash release_all.sh  (no args) ---
release: no version tag (v<major>.<minor>) exists — cannot derive the next version; create one or pass --tag
---- exit: 2 ----
post: HEAD=c6f9223 tags_at_HEAD=0
```

It refuses before doing anything: the consumer carries no version tag from which to derive the next
version. Safe, but this path does not reach the dry-run/consent logic, so it is not yet proof that
`--yes` is required.

## 4b — the consent gate, proved live with zero mutation

Run in the constitution submodule (which **does** carry version tags), passing `--release` but
**not** `--yes`, with stdin from `/dev/null` so no terminal is available:

```text
publishable targets: 8 of 8 (the rest are skipped, not failures)
DRY RUN — nothing will be committed, tagged or published

  Release helixconstitution-v73.9 (prerelease) from constitution
  Platforms and repositories:
    - github    HelixDevelopment/constitution
    - github    vasic-digital/HelixConstitution
    - gitlab    helixdevelopment1/helixconstitution
    - gitlab    vasic-digital/HelixConstitution
    - codeberg  HelixDevelopment/constitution
    - m3w       Helix/constitution
    - gitflic   helixdevelopment/helixconstitution
    - gitverse  helixdevelopment/HelixConstitution
  This will commit, push to every upstream, tag, and publish.
release: no terminal to confirm on — re-run with --yes (or -y) to release without a prompt
---- exit: 2 ----
post: HEAD=52248269f22d  tags=28
HEAD unchanged: YES
```

This is the required proof, captured end to end:

1. the next tag **is** derived (`helixconstitution-v73.9`) and the eight publish targets **are**
   enumerated — so the engine is genuinely ready to act;
2. it prints the `DRY RUN — nothing will be committed, tagged or published` banner;
3. it **refuses** because consent was not granted: `no terminal to confirm on — re-run with --yes`;
4. it changed nothing: HEAD identical, tag count identical (28 → 28).

The three consent branches in source agree with the measured behaviour: `--yes` sets `DO_IT=1`;
without `--yes` a dry run never prompts; a run that wants to act without a terminal dies `2` naming
the flag. `--yes` was never supplied, and no commit, tag, push or publish occurred.

## Verdict

| Check | Command | Exit | Verdict |
| --- | --- | --- | --- |
| no flags, consumer cwd | `bash release_all.sh </dev/null` | 2 | PASS (refused — no version tag) |
| `--release` without `--yes`, no TTY | `bash release_all.sh --release </dev/null` | 2 | PASS — refuses, names `--yes`, zero mutation |
| repository state unchanged | `git rev-parse HEAD` / `git tag \| wc -l` before & after | — | PASS — `52248269f22d`, 28 tags, both unchanged |
