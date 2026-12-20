# `docs/qa/release-evidence/` — what the FULL release gate reads

**Revision:** 3
**Last modified:** 2026-12-20T00:00:00Z

This directory holds the records that `scripts/release/release_all.sh` reads before it will
label a release **FULL** (`--production`): the two below (retest and manual QA), plus the register and the
per-tag confirmations used only by `--qa-after-tag`. The reader is `require_full_release_evidence()`
(`scripts/release/release_all.sh:367`), called from phase 4 at `scripts/release/release_all.sh:1478`,
and **only** when `CLASS=release` and the run is not a dry run.

A FULL label asserts two things. Absence of either record blocks exactly as a FAIL does
(§11.4.236: absence blocks as FAIL).

## The two required paths (quoted from `release_all.sh:332-334`)

```sh
RELEASE_EVIDENCE_DIR="$PROJECT_ROOT/docs/qa/release-evidence"
RETEST_EVIDENCE="$RELEASE_EVIDENCE_DIR/retest-latest.json"
QA_EVIDENCE="$RELEASE_EVIDENCE_DIR/manual-qa-latest.confirmed"
```

| Path | Claim it backs | Who may write it |
| --- | --- | --- |
| `retest-latest.json` | §11.4.40 — the complete suite passed on a commit we still carry | The engine, on a real PASS (`record_retest_pass`, `release_all.sh:359`), or `--record-retest-evidence` fed a real PASS log |
| `manual-qa-latest.confirmed` | §11.4.185 — a human confirmed a build of that same code end-to-end | **A human.** The engine never writes it on its own: the one sanctioned writer is `--confirm-manual-qa` (below), which refuses unless a yes is read from a terminal. A terminal proves a pty existed, **not who answered**: an engine-written record needs operator approval (§11.4.66), which is **PENDING** |
| `huge_blockers.tsv` | §11.4.129 — no open huge blocker (read only by `--qa-after-tag`) | A human maintains it; template `huge_blockers.tsv.TEMPLATE` |

## Half 1 — `retest-latest.json`

Accepted when the file exists **and** contains the literal `"rc":0` — `release_all.sh:370`:
`if [ ! -f "$RETEST_EVIDENCE" ] || ! grep -q '"rc":0' "$RETEST_EVIDENCE" 2>/dev/null; then`.
The commit is parsed by `evidence_commit()` (`release_all.sh:353`):

```sh
sed -n "s/.*\"\?${key}\"[[:space:]]*[:=][[:space:]]*\"\?\([0-9a-f]\{7,40\}\)\"\?.*/\1/p" "$f" | head -1
```

so the key `commit` must be followed by `:` or `=` and a **bare hex sha of 7–40 chars**.
The writer emits exactly this shape (`record_retest_pass`, `release_all.sh:359`):

```sh
printf '{"commit":"%s","rc":0,"at":"%s","suite":"run_full_suite.sh --include-heavy"}\n' \
    "$(head_commit)" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >"$RETEST_EVIDENCE"
```

Validation applied on top of the fields:

1. the recorded commit must be an **ancestor of HEAD** (`git merge-base --is-ancestor`);
2. no **non-generated** path may have changed since it (`non_generated_changes`, `release_all.sh:346`).
   Generated paths, by `GENERATED_PATH_RE` (`release_all.sh:342`), are:
   `docs/`, `CHANGELOG.md`, `README.(md|html|pdf)`, `VERSION`, `Stats.(md|html|pdf)`, `LICENSE`.
   Any other changed path makes the evidence **STALE**.

Template: `retest-latest.json.TEMPLATE` (not read by the gate — see *Why the templates are safe*).

## Half 2 — `manual-qa-latest.confirmed`

The existence check is `release_all.sh:389` (`if [ ! -f "$QA_EVIDENCE" ]; then`); past it the same
`evidence_commit()` parse must find a `commit` ancestor of HEAD, with the same
no-non-generated-change staleness rule. The engine's own guidance for a human
(`release_all.sh:426-429`):

```
   mkdir -p docs/qa/release-evidence
   printf 'reviewer: <id>\ncommit: %s\ndate: %s\nwhat: <build + flows tested>\n' \
       "$(git rev-parse HEAD)" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
       > docs/qa/release-evidence/manual-qa-latest.confirmed
```

Template: `manual-qa-latest.confirmed.TEMPLATE` (not read by the gate).

## Why the templates are safe (and deliberately cannot be used as evidence)

The gate tests the two **exact** filenames above. The templates carry a `.TEMPLATE` suffix, so
neither is ever opened. Beyond that, both templates keep their `commit:` field un-parsable (the
literal `UNCONFIRMED`, not a hex sha) **on purpose**: copying a template into place without doing
the work leaves the gate refusing rather than satisfied. A template must never be a way to obtain a
FULL label. If you find yourself renaming a template instead of running the retest or the manual QA,
stop — that is the bluff this directory exists to prevent.

## The honest alternatives if a record is missing

From the gate's own refusal text (`release_all.sh:408` onward):

1. **prove it** — `bash scripts/release/release_all.sh --with-retest --yes` records
   `retest-latest.json` (the human half is still required); or
2. **do not claim it** — `bash scripts/release/release_all.sh --prerelease ...`. A PROVISIONAL label
   is truthful.

A human records the manual-QA half by hand, after actually running the flows.

## Tag first, human QA after (`--production --qa-after-tag`) — operator decision 2026-12-20

Decision (§11.4.288 decision (1), §11.4.290): the production tag is cut **before** the human manual-QA
record, and that record becomes a post-tag confirmation. This is an explicit opt-in flag; plain `--production`
is unchanged and still demands both halves above.

With `--qa-after-tag` the engine still **requires** (absence blocks as FAIL, §11.4.236):

| Seam | Where | What refuses |
| --- | --- | --- |
| §11.4.40 retest record | `retest-latest.json`, Half 1 above | absent, `rc` not 0, not an ancestor of HEAD, or stale |
| §11.4.236 readiness | phase 4, the in-run badge, suite-manifest and independent-review-digest checks | a check that cannot run is a FAIL, never a skip |
| §11.4.129 no open huge blocker | `huge_blockers.tsv` (header `id<TAB>status<TAB>summary`, status `open`/`closed`) | absent, malformed, or any `open` row |
| §11.4.299 upstream parity | `scripts/sync/verify_upstream_parity.sh`, after the push and before the tag | BEHIND, DIVERGED, unreachable, or the verifier missing |

and it does **not** require `manual-qa-latest.confirmed`. Instead the changelog heading, the tag message,
the release notes and `docs/qa/releases/<tag>.md` all say **`manual QA: PENDING (post-tag confirmation)`**,
and a pre-existing QA record is ignored (the release is still labelled PENDING).

Additional refusals of `--qa-after-tag` (all exit non-zero and write nothing):

- `huge_blockers.tsv` that is **zero bytes** (an empty file is not a statement; a register needs its header line);
- `--publish-only` (it runs no evidence gate at all, so it would skip every seam above);
- an **earlier** production tag reachable from HEAD whose message says PENDING and for which no
  `manual-qa-<tag>.confirmed` exists: the relaxation is bounded to one unconfirmed tag at a time.

Every `--qa-after-tag` release also opens the **owed confirmation item** as a file,
`docs/qa/release-evidence/manual-qa-owed-<tag>.md`, with the placeholder id
`CON-PENDING-MANUAL-QA-<tag>` (a placeholder: it is **not** registered in the workable-items tracker,
§11.4.202; no id is minted by the engine). It lands in the release commit, so the tagged tree carries it.

The release report states what actually ran: the readiness line names the checks, the commit they ran at, the
**tagged** commit, "not applicable" where a check does not apply to a consumer root (no digest pack), and, for the
huge-blocker register, its row count, that it is hand-maintained and the commit that last changed it.

### Recording the confirmation after the tag

```sh
bash scripts/release/release_all.sh --confirm-manual-qa <tag> --reviewer <id> --what "<build + flows tested>" [--findings "<text>"]
```

Run by the human, on a terminal. The engine asks for a yes on the terminal.

| Exit | Meaning (nothing is written unless 0) |
| --- | --- |
| 0 | recorded: `manual-qa-<tag>.confirmed` and `manual-qa-latest.confirmed` written |
| 1 | the answer was not `y`/`yes`, or a record for that tag already exists (never overwritten) |
| 2 | usage error: no terminal, no answer, an unknown tag, a tag not an ancestor of HEAD, a tag that cannot be a file name (contains `/` or whitespace, empty, or starts with `.`), a reviewer or `--what` that is empty or starts with `UNCONFIRMED` |

The record's `commit:` line (always the first line) names the **tagged** commit. `--findings` defaults to
`not stated`. The record also carries two honest fields:

- `independence: unverified` — the engine proved only that a terminal answered the prompt, not who sat at it
  (an operator attestation, not proof that a human was present; §11.4.240(F));
- `engine-written: yes — operator approval of an engine-written §11.4.185 record (§11.4.66) is PENDING`.

It then stops: it never commits, pushes or tags. Commit the record through the normal pull-request path.

Honest limit: the interactive yes guards against an unattended agent run, nothing more. It cannot prove that a
human, rather than a process holding a pseudo-terminal, answered, so an engine-written record is not accepted as
the operator's own §11.4.185 confirmation until the operator approves it (§11.4.66); that approval is **PENDING**.
