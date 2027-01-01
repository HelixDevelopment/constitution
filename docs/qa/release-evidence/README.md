# `docs/qa/release-evidence/` — what the FULL release gate reads

**Revision:** 2
**Last modified:** 2027-01-01T13:10:00Z

This directory holds the two records that `scripts/release/release_all.sh` requires before it will
label a release **FULL** (`--production`). The reader is `require_full_release_evidence()`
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
| `manual-qa-latest.confirmed` | §11.4.185 — a human confirmed a build of that same code end-to-end | **A human only.** The engine must never write it |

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
   The diff is `git diff --name-only --no-renames`: a pure rename lists BOTH the source and the destination, so
   code moved into a generated path (`scripts/gate.sh` to `docs/gate.sh`, or to `README.html`) is still caught by
   its source path. Rename detection used to hide the source (measured: after `git mv scripts/gate.sh docs/gate.sh`
   nothing was reported stale).
   A second list, `git diff --raw --no-renames`, adds any path whose mode changed to something other than a plain
   `100644` file (made executable, turned into a symlink or a gitlink), even inside a generated path. A file that
   was already executable and is only edited is not flagged (its mode did not change).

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
