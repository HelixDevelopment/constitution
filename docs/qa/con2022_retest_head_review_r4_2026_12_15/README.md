# CON-2022 review round 4 follow-ups — record-mode anchoring, HEAD guards, merge with `main`

**Revision:** 1
**Last modified:** 2026-12-15T13:30:00Z
**Item:** CON-2022 (provisional id: the v74 wrap-up list notes it collides with other vehicles and must be filed
through the id allocator), branch `task/retest-evidence-head-length`.

Evidence for the follow-ups of the independent review round 4 (verdict GO-with-follow-ups; report
`review_s1_r4.md`, held outside the repository). Every number below is read from a log in this directory;
nothing is carried forward from the review. Evidence class: gate-logic and host-only (§11.4.289(C)(2)) —
the suite drives the real engine in throw-away fixture repositories; no network, no live release.

## How every run was made

`run_release_suite.sh` (beside this file) copies the branch HEAD with `git archive` into a scratch
directory, optionally overlays uncommitted working-tree files, and runs `tests/release/test_release_all.sh`
under `nice -n 10 bwrap --dev-bind / / --unshare-net env -i PATH=/usr/bin:/bin TMPDIR=<scratch> LANG=C.UTF-8`
(no network namespace, empty environment). `runs.txt` holds one line per run: label, exit code, HEAD, overlay,
UTC start and end, the suite's `total:` line, the sha256 of the log, and how many entries the suite left in
its TMPDIR (0 in every run). The committed copy reads its scratch base from `SCRATCH_BASE`; the runs used a
scratch volume of this host. "The S1 suite" is sections P, P2 and Q of the same file
(`tests/release/test_release_all.sh`); no separate file exists.

## Results

| Run | Tree | Total | Log |
| --- | --- | --- | --- |
| RED | merge commit `aa8e0b32` + test file with the five new Q mutants and WITHOUT the new cases | PASS 167 / FAIL 5 — the five FAILs are exactly the five new mutants, each `SURVIVED` | `red_mutants_before_cases.log` |
| GREEN | merge commit `aa8e0b32` + test file with mutants AND cases (the file committed in `4f1b441b`: its last write, 12:46:32Z, precedes the run start, 12:46:43Z, and it was unchanged at commit time) | PASS 172 / FAIL 0 | `green_with_cases.log` |
| final 1 | commit `4f1b441b`, no overlay (12:53:00Z to 12:59:39Z) | PASS 172 / FAIL 0 | `final_run1.log` |
| final 2 | commit `4f1b441b`, no overlay (12:59:41Z to 13:04:36Z) | PASS 172 / FAIL 0 | `final_run2.log` |

The GREEN log and both final logs are byte-identical (sha256
`fac446eebf80e28945635db45c2949f03a07114661103fa735a88136a177d325`); the RED log's sha256 is
`379a736757e93d7acce0f25304cefa20693feb388888aa3deb440e9311888957`. The suite prints no times or paths, so
identical output across runs is expected when the result is the same.

The RED overlay file was the merge commit's test file plus the five `q_mutant` lines only; its own hash was not
recorded (the log shows the five survivors, and the new cases print no line of their own).

### Which case kills which reviewer mutant (from `green_with_cases.log`)

| Review mutant | Q mutant name | Killed by |
| --- | --- | --- |
| R1 `grep -E '^RESULT:'` unanchored | `verdict-read-unanchored` | `accept-midline-quotes` (rc 1, want 0) |
| R8 `^full-suite runner ` count unanchored | `header-count-unanchored` | `accept-midline-quotes` (rc 1, want 0) |
| R9 `^identity: ` count unanchored | `identity-count-unanchored` | `accept-midline-quotes` (rc 1, want 0) |
| R2 HEAD non-hex guard removed | `head-hex-guard-removed` | `refuse-head-non-hex-40` (rc 0, want 1) |
| R3 `${#now_head} -ge 40` removed | `head-length-check-removed` | `refuse-head-short-hex-20` (rc 0, want 1) |

On the real engine every new case behaves as expected (the Q battery line and the comment-only control line
are PASS in both final runs). F3 is closed with TESTS, not with a defence-in-depth note: the cases reach the
guards through a test-only `git` that answers only `rev-parse HEAD`; its control case
`accept-fake-git-true-head` (the true head) must accept, so a kill cannot come from the wrapper.

### F5 probe (`record_preconditions_probe.txt`)

`probe_record_preconditions.sh` ran the merged engine's `--record-retest-evidence` in four throw-away
repositories (offline). Record mode stops with exit 2 before it reads the log when no version tag exists, when
no tag matches the configured prefix, and when a tag exists but there is no release target; with a tag and a
supported remote it reaches its own block (exit 1, "the log has no RESULT: line"). The review had named only
the tag condition; the target condition was found by this probe and is in the `release_all.md` line too.

## Merge (review F1)

`github/main` `839ba8a9` was merged into the branch as merge commit `aa8e0b32` (no rebase, no force). The only
conflict was `CHANGELOG.md`; the resolution equals `main`'s file with the branch's 8-line entry inserted after
the title (checked line by line). The only path absent from the union of both sides is
`upstreams/codeberg.sh`, deleted by `main` (`a1580972`) and unchanged on the branch. No conflict markers remain.
