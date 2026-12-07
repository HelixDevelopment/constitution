# Release Engine FAQ

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:59:48Z |
| Status | active |
| Status summary | Short answers to the questions operators and agents actually ask about `scripts/release/`, each tied to the script, the flag or the measured run that settles it. |
| Authority | The scripts govern. §11.4.151, §11.4.230(F), §11.4.290, §11.4.299, §11.4.10, §11.4.30, §11.4.41, §11.4.201, §11.4.18, §11.4.257. |
| Scope | Universal (§11.4.17). |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

## Table of contents

- [Modes and safety](#modes-and-safety)
- [Phases and refusals](#phases-and-refusals)
- [Publishing](#publishing)
- [Versions and changelog](#versions-and-changelog)
- [Credentials and configuration](#credentials-and-configuration)
- [Evidence and recovery](#evidence-and-recovery)
- [Honest limits](#honest-limits)


Related: [release engine manual](../manuals/release_engine_manual.md) · [release runbook](../qa/release-runbook.md) · [release publishing guide](../guides/release_publishing_guide.md) · [multi-forge release guide](../guides/multiforge_release_guide.md)

## Modes and safety

**Will it release by accident if I just run it?**

No. The do-it flag starts at `0`, so `bash scripts/release.sh` with no arguments is a **dry run**: it
prints every action, reaches no publishing endpoint, and exits 0 with
`DRY RUN — nothing was committed, tagged or published`. Only `--yes`/`-y`, or `--release` followed by a
`y` at the prompt, sets it.

**What exactly does `--release` do that `--yes` does not?**

`--release` requests a real run *and asks*: it prints every platform and repository it will publish to
and reads a `[y/N]` answer from the terminal. `--yes` is the same consent, granted in advance, which is
why it implies `--release` and never prompts.

**I ran `--release` from a script and it exited 2. Why?**

There was no terminal to confirm on, and the engine refuses to guess your consent:
`no terminal to confirm on — re-run with --yes (or -y) to release without a prompt`. That is a
deliberate exit 2, not a crash: nothing was changed.

**I answered the prompt with something other than `y`. What happened?**

`aborted by the operator — nothing was changed`, exit 1. An empty answer is exit 2 and also changes
nothing.

**What does a dry run actually touch?**

Nothing outside one private temp directory, which is removed on exit. It reads tags, remotes, the config
and `~/api_keys.sh`; it does not commit, tag, push or publish. Phase 7 then prints the request it *would*
make, with `***` where the token goes.

**Is `--quiet` safe for automation?**

It suppresses per-step detail only. Phase headers, every error and the final summary still print, so the
verdict line you would parse is still there.

## Phases and refusals

**Which phase stopped my run?**

Look for the last `=== N/8 <NAME>` line. Phase 4 failing is a validation failure, phase 5 is the push,
phase 6 is the tag, phase 7 is publishing.

**A preparation step printed `WARNING`. Is the release broken?**

Not necessarily. Phase 3 warnings are non-fatal by design: it prints the last line of that step's log and
continues. The fatal gate is phase 4, and for the changelog specifically it is the tagger in phase 6 —
`tag_and_release.sh` refuses to tag when the changelog's first `## ` heading is not the tag.

**Why did it refuse to commit my pending work?**

A staged path matched the forbidden-artefact pattern (`.env*`, `id_rsa*`, `*.pem|key|p12|keystore`,
`__pycache__/`, `node_modules/`, `*.log|pyc|class|so|exe`). The engine names each path and exits 1
(§11.4.30): unstage it, add it to `.gitignore`, re-run. This check exists because whatever is committed
here is **pushed and published**, not merely stored.

**Validation failed. What do I fix first?**

The failing step prints its own output; phase 4 also prints the tail of its log. Fix that, then re-run.
Reaching for `--allow-dirty` does not skip validation — it only relaxes the clean-tree check at tag time.

**Why must the tree be clean to tag?**

Phase 5 commits the prepared work and pushes it, so the tag names exactly the pushed commit. A dirty
tree at that moment would mean the tag does not describe what was released. `--allow-dirty` exists only
for files a hook or generator writes after that commit, not for protecting uncommitted work.

**The push failed. Is the release published?**

No. A release whose commits are not on every upstream is not released (§11.4.299); the engine exits 1
with `RELEASE PARTIAL … NOT on every upstream`. Repair parity with
`bash scripts/sync/push_all_upstreams.sh --repo . --branch main --apply` (fast-forward only) and read it
back with `scripts/sync/verify_upstream_parity.sh`.

**What if a `PUSH_REMOTES` name does not exist?**

Exit 2: `config PUSH_REMOTES names '<name>', which is not a configured remote`. It is data, and it is
validated as data.

## Publishing

**How do I release on only one platform?**

`--platforms <name>` filters the configured targets, for example
`bash scripts/release.sh --publish-only --platforms gitflic --tag <tag>`. It cannot create a target the
project does not configure. An unknown name is exit 2, and the error lists the known set.

**A platform reported SKIP. Is that a failure?**

No. `SKIP` means the credential or the tooling was absent: nothing was attempted and nothing failed
(§11.4.201 — an honest SKIP is a result, not a success claim either). If **every** target is skipped the
run still exits 0, and the summary says `NOTHING PUBLISHED`, with the tag confirmed pushed.

**A platform reported FAIL. Does the whole release fail?**

The tag is already public by then, so the run continues and the summary reports
`RELEASE PARTIAL — <tag> is tagged and pushed; <n> platform(s) failed`, exit 1. Re-publish that one with
`--publish-only --platforms <name> --tag <tag>`; never cut a second tag to retry a publication.

**Is "release published on Bitbucket / Azure DevOps / CodeCommit" a true statement?**

For those three, no release **object** exists at all, and the engine says so in the result line:
`PASS tag present (… has no release objects; tag verified)`. On Bitbucket the notes are additionally
uploaded as a download; on Azure DevOps and CodeCommit only the tag ref is verified. Never report those
three as having a release page.

**Why does GitVerse return 415?**

The service requires `Accept: application/vnd.gitverse.object+json;version=1` on **every** request.
Without it the answer is HTTP 415 (or a `400 VALIDATION_ERROR` on some paths), which is a
content-negotiation failure — not a network block and not a token problem. The publisher always sends it.

**GitVerse returned 422 "Request body must not be empty". My body is not empty.**

That message is GitVerse's **duplicate-tag signature**: it is what the service answers when a release for
that tag already exists. The publisher therefore probes `GET .../releases/tags/<tag>` before posting, and
on a 422 it re-probes and reports `SKIP already exists` only when the tag really is there. If the tag is
*not* there, the 422 is reported as a real payload rejection.

**GitFlic rejected the title / returned 500 instead of 400.**

GitFlic caps the release title (`422 error.release.title.length` at 48 characters), so the engine uses the
tag as the title. A missing required field comes back as `500 NotReadablePropertyException`, not a 400.
Its auth header is `Authorization: token <t>` — `Bearer` is rejected with 403.

**The release body looks truncated.**

That is deliberate and honest: an oversized body is refused by the platform (GitHub answers 422 "body is
too long"), so the engine caps the notes — 100 000 bytes overall, 8 000 for GitFlic, 60 000 for Gitee —
and appends a line saying the full entry is in the changelog. The per-release log in
`docs/changelogs/<tag>.md` is never truncated.

**Nothing was published and the run still said COMPLETE. Is that a lie?**

No: it said `RELEASE COMPLETE — <tag> (tagged and pushed)` followed by `NOTHING PUBLISHED — <n>
configured target(s) were skipped`. The tag **is** the release; the platform objects are a convenience.

**Can I re-publish a release that already exists?**

Yes — `--publish-only --tag <tag>`. Every publisher is idempotent: GitHub `422/409 already_exists`,
GitLab `409`, Gitea `409`, GitVerse tag probe `200`, Gitee/FitFlic body match — each reported as
`SKIP already exists`, not as a failure. No commit, no new tag, no handover.

## Versions and changelog

**How is the next version computed?**

Decimal carry on the owned part (§11.4.151): every position right of the first is a single digit, and
`9` carries left. `helixconstitution-v73.8` → `v73.9`; `0.0.9 → 0.1.0`. A `-dev-` group is the owned part
when one is present (`73.5-dev-0.0.3 → 73.5-dev-0.0.4`), and anything that is not dotted digits is
refused rather than guessed.

**The handover opened a version I did not expect.**

The handover target is the version **after** the released one: releasing `v73.9` opens `v74.0`. Using the
released version there was a real bug (the next cycle heading named the version just released, and the
handover phase then found the heading and did nothing).

**Can I release an explicit tag?**

Yes, `--tag TAG`. If that tag already exists locally the engine refuses (`refusing to reuse a version`),
exit 1 — versions are never reused and never skipped.

**My changelog heading is not the first `## ` section. Will the tagger refuse?**

It would, which is why phase 3 runs `changelog_edit.py promote`, which collapses the tag/`Unreleased`
bodies into one release section placed **first** and puts the new `## Unreleased` heading right after it.
If you ever do it by hand, edit the heading in the **same commit that is tagged** — that is the constraint
the tagger enforces, not any particular text.

**Is the release log really exhaustive, or a summary?**

It is generated from the commit range and carries a `## Full commit list` appendix with every commit in
range (subject, short hash, date) plus a `## Verification` section whose commands reproduce every figure,
including a `diff` against the committed file. It exists because one release shipped a 49-byte "log".

**Nothing appears in `docs/changelogs/<tag>.md` for the tag I just generated. Why?**

Because the tag does not exist yet: generation happens in phase 3, before phase 6 creates the tag. That is
why the engine calls it with `--rev HEAD` — naming the tag in the document while describing `HEAD` — and
why the document records `Generated from | HEAD (the tag did not exist yet at generation time)`. Run
without `--rev` after the tag exists and the same command produces a diff-clean document.

**`release_changelog.py` exited 1.**

`1` is "nothing to do": the tag is absent and no `--rev` was given. `2` is usage or a git error (it also
refuses an `--out-dir` containing `..`).

**Provisional or full release?**

The default is provisional (`CLASS=prerelease`): the changelog heading says `PROVISIONAL pre-release`, the
notes line says `(prerelease)`, and the providers that have a pre-release flag receive it. `--production`
switches all of those to a full release. GitLab is the exception — its release payload has no pre-release
flag, so a provisional GitLab release looks final.

## Credentials and configuration

**Where do the tokens come from, and are they printed?**

`~/api_keys.sh` (sourced by the engine) or the environment. The engine prints `present`/`absent` per
variable **name** only, and the dry-run requests show `***` in place of the value (§11.4.10). The config
file holds names, never values.

**Which variable does each platform need?**

`GITHUB_TOKEN_PR_WRITE` (or `GITHUB_TOKEN` for the default name only), `GITLAB_TOKEN`,
`CODEBERG_GITEA_TOKEN`, `M3W_GITEA_TOKEN`, `GITFLIC_TOKEN`, `GITVERSE_TOKEN`, `BITBUCKET_TOKEN`,
`AZURE_DEVOPS_TOKEN`, `GITEE_TOKEN`, and `AWS_PROFILE` for CodeCommit (which needs the `aws` CLI, not an
HTTP token).

**Do I need a config file?**

No. Without `config/release.conf` the targets are derived from the push URLs of your remotes and the tag
prefix from your newest version tag. A host with no platform mapping is reported by name
(`remote not a release platform: …`) and skipped — never silently dropped.

**Which keys does the config understand?**

Four: `TAG_PREFIX`, `CHANGELOG`, `PUSH_REMOTES`, `TARGET`. Anything else is exit 2 with the known set
named. A `TARGET` row is `platform|api-base|owner/repo|token-var` (the token-var may be omitted for the
provider default).

**Why is there a separate `PUSH_REMOTES` list?**

Because several remote names can reach the same repository (an old name GitHub still answers to), and the
tagger refuses to push the same atomic pair twice. URL comparison cannot detect a rename, so the set is
declared as data.

## Evidence and recovery

**Where is the evidence for the release?**

`docs/qa/releases/<tag>.md`: project, class, timestamp, commit, a row per attempted platform with its
result and detail, and the next candidate. It is written **before** the handover commit so that it is
part of what gets committed and pushed.

**The release went sideways halfway. Do I cut a new tag?**

No. Fix the cause and re-publish the existing tag with `--publish-only`. A second tag either fails
(`already exists`) or creates a version nobody tested.

**How do I install the `scripts/release.sh` shim in a project?**

`scripts/release/ensure_release_shim.sh <project-root>` (idempotent, never clobbers a real file),
`--check` to verify without writing (exit 1 when missing or wrong), `--force` to replace one. It computes
a **relative** link so a moved checkout still works, then proves the link resolves.

**Does the engine work in a project that is not the Constitution?**

Yes — that is the design. It releases *that* checkout: its own tags, its own changelog, its own targets.
Steps whose scripts the project does not have are skipped (§11.4.96 latent binding).

## Honest limits

**Does a green release prove the release works?**

No. The engine proves process: the project's own checks passed at that tree (phase 4), the commits are on
every upstream (phase 5), the tag is real and pushed (phase 6), and each target answered as reported
(phase 7). Product correctness stays §11.4.108 and §11.4.185.

**Does `publishable targets: 8 of 8` mean all eight will succeed?**

It means eight configured targets have a credential (or, for CodeCommit, the `aws` CLI). A credential can
still be under-scoped; the dry run never tests it.

**`UNCONFIRMED:` anything?**

Three things at this revision: whether Azure DevOps' `refs?filter=tags/<tag>` paginates past a large tag
list; whether any provider accepts a body beyond the caps the engine imposes; and whether GitVerse
rejects a request body ending in a newline in every case (the engine sends the notes file verbatim,
newline included, and no such rejection has been recorded since the tag-probe was added — the documented
422 is the duplicate-tag one).
