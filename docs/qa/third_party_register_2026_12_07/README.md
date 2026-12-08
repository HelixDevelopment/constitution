# Evidence: third-party upstream fork register (CON-689, rounds 1 and 2)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T05:53:45Z |
| Status | active |

## Table of contents

- [What this directory holds](#what-this-directory-holds)
- [How each file was made](#how-each-file-was-made)
- [Files](#files)
- [Integrity](#integrity)
- [Limits](#limits)

## What this directory holds

The captured outputs behind every claim of the candidate register
[`docs/third_party/upstream_fork_register.md`](../../third_party/upstream_fork_register.md) (rows TP-01 to
TP-09, items CON-679 to CON-687), the round-1 RED of the reviewer's fabricated-row check, and the round-2
GREEN runs of `scripts/upstream_forks/check_upstream_fork_register.py` and its test. Every upstream read
was read-only (`gh api`, `git ls-remote`, `npm view`); no fork, issue, pull request or comment was created
on any platform. The account that ran `gh` appears only as `<viewer>`.

## How each file was made

[`commands.txt`](commands.txt) holds, for each file, the shell command that last wrote it, recovered from
the producing session's transcript and redacted (viewer login, home directory, worktree and scratch
paths). The scripts under [`tools/`](tools/) are the probes those commands ran.

## Files

| File | What it shows |
| --- | --- |
| `started_at.txt` | start time of the round-1 investigation |
| `checker_red_old_register_reviewer_check.txt` | RED: the reviewer's check run on the round-1 register (VERDICT FAIL, 6 unresolved tokens) |
| `checker_test_mutations.txt` | paired mutation run: each of 7 checker mutants caught by the test, unmutated test 21/21 |
| `cloudflare_docs_probe.txt`, `cloudflare_docs_probe_rerun.txt` | HTTP status of the Cloudflare docs MCP endpoints (TP-06) |
| `opencode_cloudflare_docs_entry.txt`, `opencode_mcp_list.txt`, `opencode_upstream.txt` | opencode configuration entry (keys only), MCP list from an empty directory, installed and latest release (TP-06) |
| `codegraph_patch_probe_1.6.4.txt`, `codegraph_patch_probe_1.6.7.txt`, `codegraph_anchor_counts.txt` | per-patch applicability of the runner patches on CodeGraph 1.6.4 and 1.6.7 (TP-05) |
| `codegraph_prior_report_search.txt` | upstream issue search for prior reports of the TP-05 defects |
| `fork_codegraph.json`, `fork_codegraph_branches.txt`, `fork_codegraph_compare.txt` | the existing fork of the CodeGraph repository under the account `gh` is logged in as (`<viewer>`): metadata, branches, distance from upstream |
| `issue_1567.json`, `issue_1567_comments.json`, `pr_1568.json` | upstream issue 1567 and pull request 1568 (TP-05) |
| `upstream_codegraph_releases.json`, `upstream_codegraph_repo.json` | upstream CodeGraph releases and repository metadata |
| `lumen_stdio_eof_repro.txt`, `lumen_stdio_eof_repro_rerun.txt` | live reproduction of the Lumen stdio EOF exit (TP-03) |
| `ory_lumen_upstream.txt`, `ory_lumen_source_lines.txt` | upstream ory/lumen state (19 open pull requests) and the source lines cited for TP-03 |
| `pi_multi_account_upstream.txt`, `upstream_dup_search_and_contributing.txt` | upstream pi-multi-account source lines, duplicate search and CONTRIBUTING lines (TP-01, TP-02) |
| `pi_default_model.txt` | Pi default model check with controls (TP-08, refuted) |
| `kimi_code_upstream.txt` | Kimi CLI and Kimi Code repository state (TP-09) |
| `npm_package_meta.txt` | npm version, licence and repository of four packages (TP-04, TP-07) |
| `upstream_licences.tsv` | licences read from each upstream's LICENSE file |
| `commands.txt` | the producing command of each file (see above) |
| `runs/` | round-2 outputs: the checker against two anchor versions (`anchors_used.txt` names them), offline and without the anchor (BLIND), its test, the reviewer's check, the binary-export account scan, and the outputs of three repository gates (account names: BLIND on pdf/docx; `--verify-manifest`: the 4 pre-existing problems of CON-690; README entry point); with their own `SHA256SUMS` |

## Integrity

[`SHA256SUMS`](SHA256SUMS) lists the sha256 of every file of this directory and of `tools/`, except
`SHA256SUMS` itself and `runs/`. `runs/SHA256SUMS` covers `runs/`. The checker compares every evidence path
the register cites with these sums, so a changed file fails the check. Verify with
`sha256sum -c SHA256SUMS` from this directory.

## Limits

- The probes show what the upstream repositories and the installed tools answered at the recorded times;
  a later read can differ.
- `commands.txt` is a recovery from the transcript, not a replay; where a file was written more than once
  the last write is the one kept.
- Evidence class: the TP-03 reproduction is a live run on this host; every other file is a read of an
  upstream or a local configuration, not a test of a fix.
- `runs/binary_account_scan.txt` is an independent raw scan of the pdf and docx exports, which
  CM-PR-DELIVERY-ACCOUNT-NAME-FREE cannot read (it ends BLIND on files holding NUL bytes). Its one hit
  in `docs/Issues.pdf` and `docs/Issues.docx` is the text of item CON-574, present at the base commit
  bdc162a4 too; it is tracked as CON-693 and was not edited by this change.
- `runs/gate_verify_manifest.txt` and `runs/gate_readme_doc_entrypoint.txt` end in a failure that exists
  without this change: the 4 census files without manifest rows (CON-690) and 51 documents not reachable
  from `README.md` against an accepted baseline of 18 (CON-694). None of the 51 is added or changed here;
  this change's own documents are reachable (the register from `README.md`, this file from the register).
