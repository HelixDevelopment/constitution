# `docs/qa/release-evidence/` — what the FULL release gate reads

**Revision:** 8
**Last modified:** 2027-01-01T17:00:00Z (revision 8: the validator's staleness check in `evidence.sh` now applies the engine's exact rule, a parity suite runs both); 2027-01-01T15:30:00Z (revision 7: the staleness diff is `--no-renames`, reads NUL-separated paths and has an exact mode rule); 2027-01-01T13:11:00Z (revision 6: the generated-path list now names CHANGELOG.(md|html|pdf|docx)); 2026-12-23T17:55:00Z (revision 5: `huge_blockers.tsv` now exists, header only, carrying the operator statement of 2026-12-23 that no huge blocker is open); 2026-12-20T21:00:00Z

This directory holds the records that `scripts/release/release_all.sh` reads before it will
label a release **FULL** (`--production`): the two below (retest and manual QA), plus the register and the
per-tag confirmations used only by `--qa-after-tag`. The reader is `require_full_release_evidence()`
in `scripts/release/release_all.sh` (called from phase 4), and **only** when `CLASS=release` and the run is not a dry
run. (Round 3 removed the line numbers this file used to quote: they went stale with every edit. Find a function by name.)

A FULL label asserts two things. Absence of either record blocks exactly as a FAIL does
(§11.4.236: absence blocks as FAIL).

## The two required paths (quoted from `release_all.sh`)

```sh
RELEASE_EVIDENCE_DIR="$PROJECT_ROOT/docs/qa/release-evidence"
RETEST_EVIDENCE="$RELEASE_EVIDENCE_DIR/retest-latest.json"
QA_EVIDENCE="$RELEASE_EVIDENCE_DIR/manual-qa-latest.confirmed"
```

| Path | Claim it backs | Who may write it |
| --- | --- | --- |
| `retest-latest.json` | §11.4.40 — the complete suite passed on a commit we still carry | The engine, on a real PASS (`record_retest_pass`), or `--record-retest-evidence` fed a real PASS log |
| `manual-qa-latest.confirmed` | §11.4.185 — a human confirmed a build of that same code end-to-end | **A human**, by hand. The one engine writer is `--confirm-manual-qa` (below); its record says `engine-written: yes` and is **NOT accepted** by the plain FULL gate or by the `--qa-after-tag` chain check until the tracked file `engine-written-qa-approval.txt` exists (fields `approved-by:` and `decision:`, both real values). No such file ships: the operator's approval decision (§11.4.66) is **PENDING** |
| `engine-written-qa-approval.txt` | the operator's approval of engine-written §11.4.185 records (§11.4.66) | The operator only. Absent today; its presence is the only thing that makes an engine-written record count. Template `engine-written-qa-approval.txt.TEMPLATE` (never read) |
| `huge_blockers.tsv` | §11.4.129 — no open huge blocker (read only by `--qa-after-tag`) | A human maintains it; template `huge_blockers.tsv.TEMPLATE`. Present since 2026-12-23: header only (0 rows) plus comment lines recording the operator's statement that no huge blocker is open; add a row the moment one is found |

## Half 1 — `retest-latest.json`

Accepted when the file exists, is readable and non-empty, **and** contains `"rc":0` followed by `,` or `}`
(`evidence_half_retest`; each failure has its own message: absent, unreadable or empty, no rc 0).
The commit is parsed by `evidence_commit()`:

```sh
sed -n "s/.*\"\?${key}\"[[:space:]]*[:=][[:space:]]*\"\?\([0-9a-f]\{7,40\}\)\"\?.*/\1/p" "$f" | head -1
```

so the key `commit` must be followed by `:` or `=` and a **bare hex sha of 7–40 chars**.
The writer emits exactly this shape (`record_retest_pass`):

```sh
printf '{"commit":"%s","rc":0,"at":"%s","suite":"run_full_suite.sh --include-heavy"}\n' \
    "$(head_commit)" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >"$RETEST_EVIDENCE"
```

Validation applied on top of the fields:

1. the recorded commit must be an **ancestor of HEAD** (`git merge-base --is-ancestor`);
2. no **non-generated** path may have changed since it (`non_generated_changes`).
   Generated paths, by `GENERATED_PATH_RE`, are:
   `docs/`, `CHANGELOG.(md|html|pdf|docx)`, `README.(md|html|pdf)`, `VERSION`, `Stats.(md|html|pdf)`, `LICENSE`.
   Any other changed path makes the evidence **STALE**.
   The diff is `git diff --raw -z --no-renames --ignore-submodules=none` (`non_generated_changes` in
   `release_all.sh`; the validator's own staleness check in `scripts/release/lib/evidence.sh` applies the SAME diff and
   the SAME mode rules; `tests/release/test_evidence_validator.sh` extracts the engine function and
   compares both on every case). `--no-renames` makes a pure rename list BOTH the source and the
   destination, so code moved into a generated path (`scripts/gate.sh` to `docs/gate.sh`, or to `README.html`) is
   still caught by its source path (measured: after `git mv scripts/gate.sh docs/gate.sh` the default diff reported
   nothing stale). `-z` keeps a non-ASCII path from being quoted into a false STALE. Besides the path test, a path
   inside a generated path counts as a code change when (a) its NEW mode is `120000` (a symlink) or `160000`
   (a gitlink), which includes a NEW symlink or gitlink and an existing one that was edited or retargeted, or
   (b) an EXISTING file (old and new mode both present) changed its mode to something other than `100644`
   (made executable, or turned into a symlink or gitlink). NOT changes: a newly ADDED file with mode `100644` or
   `100755` (so a new executable docs file, or an executable docs file moved within `docs/`, stays valid), a deleted
   file, an edit of a file that was already executable, and a file made non-executable. If `git diff` itself fails,
   the evidence is treated as STALE (refused), never as "nothing changed".

Template: `retest-latest.json.TEMPLATE` (not read by the gate — see *Why the templates are safe*).

## Half 2 — `manual-qa-latest.confirmed`

Read by `evidence_half_qa` and the shared `qa_record_check` (one copy; the `--qa-after-tag` chain check uses it too).
A record is accepted only when **all** hold, each refusal with its own message:

1. the file exists, is readable and is **not empty** (zero bytes is refused);
2. it holds a `commit:` line with a bare hex sha of 7-40 chars (a copy of the TEMPLATE has none and is refused);
3. for a per-tag record, that commit is **the tagged commit** (the plain gate only requires an ancestor of HEAD);
4. the `reviewer:` and `what:` fields are real values: empty, `UNCONFIRMED...`, `TBD`, `todo`, `unknown`, `none`, `n/a`,
   `-` and `<angle bracket>` guidance text are refused;
5. if the file carries an `engine-written:` line, `engine-written-qa-approval.txt` must exist, be non-empty and hold
   non-placeholder `approved-by:` and `decision:` fields. **Otherwise the record is refused.** This is the conservative
   default while the operator's approval decision (§11.4.66) is **PENDING**; this README does not decide it;
6. the commit is an ancestor of HEAD and no non-generated path changed since it (staleness, as for Half 1).

The guidance for a human (replace every placeholder; an unedited copy is refused by rule 4):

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

From the gate's own refusal text (`require_full_release_evidence`):

1. **prove it** — `bash scripts/release/release_all.sh --with-retest --yes` records
   `retest-latest.json` (the human half is still required); or
2. **do not claim it** — `bash scripts/release/release_all.sh --prerelease ...`. A PROVISIONAL label
   is truthful.

A human records the manual-QA half by hand, after actually running the flows. A record written by `--confirm-manual-qa` is not accepted until the operator approval file exists (rule 5 above).

## Tag first, human QA after (`--production --qa-after-tag`) — operator decision 2026-12-20

Decision (§11.4.288 decision (1), §11.4.290): the production tag is cut **before** the human manual-QA
record, and that record becomes a post-tag confirmation. This is an explicit opt-in flag; plain `--production`
is unchanged and still demands both halves above.

With `--qa-after-tag` the engine still **requires** (absence blocks as FAIL, §11.4.236):

| Seam | Where | What refuses |
| --- | --- | --- |
| §11.4.40 retest record | `retest-latest.json`, Half 1 above | absent, `rc` not 0, not an ancestor of HEAD, or stale |
| §11.4.236 readiness | phase 4, the in-run badge, suite-manifest and independent-review-digest checks | a check that cannot run is a FAIL, never a skip |
| §11.4.129 no open huge blocker | `huge_blockers.tsv` (header `id<TAB>status<TAB>summary`, status `open`/`closed`) | absent, **unreadable** (the read produced no `ROWS` count), malformed (a row whose id starts with `#` and has an `open`/`closed` status is refused as ambiguous with a comment), or any `open` row |
| §11.4.299 upstream parity | `scripts/sync/verify_upstream_parity.sh`, after the push and before the tag | BEHIND, DIVERGED, unreachable, the verifier missing, or exit 0 with **no `RESULT:` line** (nothing was read back) |

and it does **not** require `manual-qa-latest.confirmed`. Instead the changelog heading, the tag message,
the release notes and `docs/qa/releases/<tag>.md` all say **`manual QA: PENDING (post-tag confirmation)`**,
and a pre-existing QA record is ignored (the release is still labelled PENDING).

Additional refusals of `--qa-after-tag` (all exit non-zero and write nothing):

- `huge_blockers.tsv` that is **zero bytes** (an empty file is not a statement; a register needs its header line);
- `--qa-after-tag` together with `--publish-only` (a publish-only run runs no evidence gate, so it would skip every seam above).
  A plain `--production --publish-only` of an existing PENDING tag is allowed; it re-reads the tag object and its per-tag
  record, keeps the PENDING label while no valid record exists, and carries the cut's readiness, parity and owed-item
  lines over from the previous report (or says they were NOT RUN). It still runs no evidence gate (a pre-existing limit);
- a tag name that cannot be a file name (`/`, whitespace, leading `.`) — a usage error, exit 2, before anything is written;
- an **earlier** annotated production tag reachable from HEAD whose message says PENDING and whose
  `manual-qa-<tag>.confirmed` is absent, empty, for another commit, a placeholder, or engine-written without approval;
  and any `manual-qa-owed-<tag>.md` in the tree whose tag is not in this checkout (fetch the tags). The relaxation is
  bounded to one unconfirmed tag at a time. Known limit: the owed file of the tag being cut now is skipped, so a retry of
  the same tag name is not blocked by its own leftover file;
- a changelog entry that lacks the PENDING label, a tagger that dropped the tag message (read back after tagging).

Every `--qa-after-tag` release also opens the **owed confirmation item** as a file,
`docs/qa/release-evidence/manual-qa-owed-<tag>.md`, with the placeholder id
`CON-PENDING-MANUAL-QA-<tag>` (a placeholder: it is **not** registered in the workable-items tracker,
§11.4.202; no id is minted by the engine). It lands in the release commit, so the tagged tree carries it.

The release report states what actually ran: the readiness line names the checks, the commit the tree they ran on was prepared from (the parent of the release commit; the release commit is made after the checks), the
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
| 2 | usage error: no terminal, no answer, an unknown tag, a tag not an ancestor of HEAD, a tag that cannot be a file name (contains `/` or whitespace, empty, or starts with `.`), a reviewer or `--what` that is a placeholder (empty, `UNCONFIRMED`, `TBD`, `<id>`, `-`, ...) or spans several lines |

The record's `commit:` line (always the first line) names the **tagged** commit and is read back after the write. `--findings` defaults to
`not stated`. The record also carries two honest fields:

- `independence: unverified — no independence tier of the closed set instance|model|capability is established`: the engine
  proved only that a terminal answered the prompt, not who sat at it. (Round 2 cited §11.4.240(F) here; that clause
  defines the tier vocabulary and this record meets none of it, so the cite was wrong and is removed);
- `engine-written: yes — NOT accepted by the release gates until an operator approval exists`.

It then stops: it never commits, pushes or tags. **Consequence, stated plainly:** after `--confirm-manual-qa` the next
`--qa-after-tag` release is refused (the chain check rejects the engine-written record) until the operator either writes
the record by hand or creates `engine-written-qa-approval.txt`. Whether the engine-written record should count is the
operator's decision (§11.4.66) and is **PENDING**.

Honest limit: the interactive yes guards against an unattended agent run, nothing more. It cannot prove that a
human, rather than a process holding a pseudo-terminal, answered.
