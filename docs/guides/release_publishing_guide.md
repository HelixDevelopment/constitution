# Release publishing guide

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-10-31 |
| Last modified | 2026-12-24T13:00:00Z |
| Status | draft |
| Status summary | How a tagged release is published to GitHub, GitLab and the private Gitea. Built from the header of `scripts/release_publish_gitea.sh` and its `--help`; no live publish was made for this document. |
| Authority | Tool documentation; no new anchor. §11.4.113 (no force-push), §11.4.10 (credentials), §11.4.201 (a skip is never a success), §11.4.18, §11.4.257 govern. |
| Scope | Operators who cut a `helixconstitution-vN` release. |
| Issues | none |

## Table of contents

- [Tag rules](#tag-rules)
- [GitHub and GitLab](#github-and-gitlab)
- [Gitea (git.m3w.org)](#gitea-gitm3worg)
- [Exit codes](#exit-codes)


## Tag rules

- Release tags are named `helixconstitution-vN` or `helixconstitution-vN.M` (the installer and updater pick the newest of these: `HI_RELEASE_TAG_RE` in `scripts/install_constitution.sh` and `scripts/update_constitution.sh` admits only `vN(.N)*`).
- A pre-release of the candidate `vN` is tagged `helixconstitution-vN-pre-K` (K = 1, 2, ...; it orders before `vN`, see [version_grammar.md](../scripts/version_grammar.md)). The release engine (`scripts/release/release_all.sh`) reads and derives these ids; the installer and updater never choose a `-pre-K` tag by default (pin one with `--ref`). That K restarts at 1 for each release is INTERPRETATION awaiting operator confirmation (CON-PENDING-PRE-N-RESTART), and so is the next id after `vN-pre-K` being `vN` (CON-PENDING-PRE-N-TO-FINAL). `Constitution.md` §11.4.230(F.1) does not yet define the `-pre-K` form (only `-dev-GROUP`): the operator's 2026-12-09 order needs a canon amendment (CON-PENDING-PRE-N-CANON-AMENDMENT, not done here). There are no `-rc` tags: the engine does not use `-rc` suffixes, and a prefixed tag such as `helixconstitution-v74-rc1` is outside the version grammar and refused as an explicit `--tag`.
- Use an annotated tag (`git tag -a`). Never retag an existing tag and never force-push (§11.4.113); a mistake is fixed by a new tag.
- Push the tag to every upstream first; the release is created for an existing tag.
- Until the tag is pushed, the installer's default `--ref` and the raw-URL snippets in the [README](../../README.md) have nothing to serve.

- **Regenerate the CHANGELOG twins as the last step of the release entry.** `CHANGELOG.html` and `CHANGELOG.pdf` must not be older than `CHANGELOG.md` in git commit time, or the README Twins badge reads 6/7 (red) and the landing check `badges` fails. After the last `CHANGELOG.md` commit run `DOCS=CHANGELOG bash scripts/render/render-governance-twins.sh` and commit the two twins (the `.docx` is untracked). Every later `CHANGELOG.md` commit needs the same step. The twins use the governance template (the PDF is about 2.2 MB, up from 0.9 MB with pandoc's default template); the HTML footer names pandoc 3.10 because the script hard-codes it.

## GitHub and GitLab

Use the forge CLIs: `gh release create <TAG> --notes-file <FILE>` for GitHub and `glab release create <TAG> --notes-file <FILE>` for GitLab. These two commands are standard CLI usage and were not run for this guide.

## Gitea (git.m3w.org)

The private `m3w` Gitea has no CLI on our hosts, so `scripts/release_publish_gitea.sh` calls its REST API. It is safe to re-run (last write wins for title, notes and the draft / prerelease flags).

```bash
M3W_GITEA_TOKEN=... scripts/release_publish_gitea.sh --token-var M3W_GITEA_TOKEN --tag helixconstitution-v73 --dry-run
M3W_GITEA_TOKEN=... scripts/release_publish_gitea.sh --token-var M3W_GITEA_TOKEN --tag helixconstitution-v73
```

Options: `--notes-file FILE` or `--generic-notes`, `--title TITLE` (default: the tag), `--base-url URL` (default `https://git.m3w.org`), `--repo OWNER/REPO` (default `Helix/constitution`), `--token-var NAME` (REQUIRED since revision 2, B-M2 of the v73.4 dry run: the NAME of the environment variable that holds the token; there is no default any more, and the pair (base URL, NAME) must be bound in `config/forge/hosts.tsv`, a `gitea` row whose `api_base` is `BASE_URL/api/v1` listing NAME, or the script refuses with exit 2 before any network call; a loopback test URL takes `GITEA_LOOPBACK_TEST_TOKEN` only), `--prerelease`, `--draft`, `--dry-run`.

- Notes default to the `CHANGELOG.md` section whose heading is exactly `## TAG` or `## [TAG]`. With no such section the script refuses (exit 3) unless `--notes-file` or `--generic-notes` is given; it never publishes an `[Unreleased]` or `[vNEXT]` section under a tag.
- The token is read from the environment only (never argv, never printed), validated against a strict charset, kept out of child environments and sent through a 0600 curl config; curl runs with `-q`, no redirects and a protocol allow-list. Put the token in the environment by variable name; do not write its value in files or docs.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | published or updated |
| 2 | usage |
| 3 | precondition missing or refused: token variable unset (reported as `SKIPPED-NO-TOKEN`), bad token charset, tag not in local git, `jq` or `curl` missing, no matching changelog section |
| 4 | API or network failure |

`SKIPPED-NO-TOKEN` is never success: a release that was skipped for a missing token is not published (§11.4.201). Honest limit: this guide was written from the script's header and `--help`; a live publish is UNCONFIRMED.

Related: [installer manual](../manuals/installer_manual.md), [troubleshooting](troubleshooting_guide.md).

Multi-forge release tool (`scripts/forge/forge.sh`, all six forges, REST, PROVISIONAL): [guide](multiforge_release_guide.md), [manual](../manuals/forge_tool_manual.md), [FAQ](../faq/forge_tool_faq.md), [P4 wiring proposal](../release/multiforge_p4_patch_proposal.md), [live read-only evidence](../qa/multiforge_2026_11_12/).
