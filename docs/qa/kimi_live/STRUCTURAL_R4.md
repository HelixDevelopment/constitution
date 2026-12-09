# Kimi Code live matrix: structural round 4

| Field | Value |
| --- | --- |
| Vehicle | `wt-kimi-matrix2`, branch `vehicle/kimi-live-matrix2`, new commit on `782b5058` (round 3) |
| Review answered | Independent review round 3, NO-GO (findings F-A to F-I, D-1, reviewer mutants R3M1 to R3M7) |
| Round | 4 of 5, STRUCTURAL (§11.4.276(E)) |
| Status | PROVISIONAL. Not reviewed. No GO is claimed by the author. |
| Roadmap item | UNFILED, owed (§11.4.302 / §11.4.293(A)) |
| Evidence | committed: this file; measured runs are in scratch only (paths in the hand-back), not in `docs/qa` |

## Structural changes (one per finding class, not one per instance)

| Finding | Class | What changed |
| --- | --- | --- |
| F-A | source-defect | The resolver has closed classes `lit`, `flag`, `bare`, `exp`, `no`, `rel`. A bare argument (no `/`) is `bare` and is UNRESOLVED, so K7 is BLIND for it; the old `arg` class, which counted every bare argument as resolved, is gone. A slashless first token resolves only when `command -v` finds it as an absolute path that is executable (`-x`) on the child PATH, so a shell builtin (`cd`, `exit`) is `no`. *Corrected in round 5 (F4-G): an ABSOLUTE token, first or not, is `lit` when it merely exists there (`[ -e ]`); its executability is not checked. The earlier wording here said every first token had to be an executable on the child PATH, which the resolver does not do.* K7 is BLIND for any class outside the closed set. The tier-B test that expected `["lit","arg","arg"]` for `python3 -m jev_mod` is reversed: it now expects `["lit","flag","bare"]`. A tier-A test runs the real resolver script under `/bin/sh` against 17 token shapes. |
| F-B | source-defect | Every number kimi can choose reaches evidence only as a closed value: exit status as `none`/`zero`/`nonzero`/`signal`, counts as `0`/`1`/`2+`, the ACP protocol version as the boolean `protocol_version_is_requested`, K4 HTTP status as a named class. `oracles.evidence_violations()` walks a record against a closed schema (unknown key, any number, a value outside its field's set, a reason with 3 or more digits) and returns paths only, never values. The CLI replaces any K0/K1/K2/K6/K7/K8 record that violates it with BLIND (`closed_set_violation`) before writing evidence. A failed probe no longer copies the probe dict into each check; the summary keeps it. |
| F-C | process-doc | The residuals list names every host identifier the sandbox can still read (`/etc/hostname`, `/etc/machine-id`, `boot_id`, uptime and boot clocks, the root field of `/proc/self/mountinfo`, `/etc/passwd`), each with its decision owner. The claim "no exfiltration path" is removed; what holds is narrower: these values cannot reach the evidence verbatim because the evidence is closed (F-B). |
| F-D | source-defect (host safety) | Every failure to open a sandbox-written path is an `Unsafe` refusal: symlink, `not_a_regular_file` (socket, fifo, device), `not_a_directory_or_file`, or the new `unreadable` (mode 000, any other errno). `read_beneath` and `_subdirs` map any `OSError` to `unreadable`. `remove_tree` first gives the owner rwx on every real directory of the tree (opened `O_PATH|O_NOFOLLOW`, chmod through the fd, symlinks never followed), then deletes, so a mode-000 tree no longer leaks scratch. |
| F-E | source-defect | One top-level handler in `main()` covers every path, `relabel-k4` included: an unexpected error is exit 2 with "no verdict is claimed", never exit 1 (FAIL). |
| F-F | test-instrumentation | The runner skips tier B after a tier-A failure. The mutation sweep sends SIGTERM to the runner's process group (pgid checked `> 1`, §11.4.263), waits 30 s so the EXIT trap removes the scratch roots, then SIGKILL. STRUCTURAL_R3.md's C18 statement is corrected. |
| F-G | test-instrumentation | R3M1 to R3M7 are adopted verbatim, except R3M1, retargeted: the clamped integer it removed no longer exists, so it now puts kimi's raw `protocolVersion` back into the evidence. Killing tests: R3M2 (`..` path args), R3M4 (userns errno set), R3M6 (`/usrx`, `/etcetera`), R3M1 (closed-evidence walker and hostile records). |
| F-H | process-doc | Residue stated, not fixed: low-entropy free text in typed allowlist fields (a lowercase word in a `base_url` path segment, a `display_name` sentence, the value after a short flag, a positional lowercase word) is kept by the snapshot allowlist, which cannot tell it from a legitimate value. Decision owner: operator. |
| F-I | process-doc | STRUCTURAL_R3.md reworded: `Run.kimi()` marks its fixture tainted; only `Run.plan()` refuses a tainted fixture. |
| D-1 | test-instrumentation | The ADDKEY needle uses the thread keyring (-1), so a failed run leaves no key in the caller's session keyring. `USERNS_DENIED` is narrowed to `ENOSPC`, `EPERM`. |

## New own mutants (round 4)

O41, O45, C49, C50 (F-A); O42, O43, O44, O46, L24, L25 (F-B); C51, C52, C53, C54 (F-D); C55, C56 (D-1).
O26 is retargeted to the closed status class (`"unauthorized"` instead of `401`); its intent is unchanged.

## Measured (this round, scratch evidence, paths in the hand-back)

| Run | Result |
| --- | --- |
| tier A, twice (outer sandbox, trap kimi) | 240 tests, OK (13 skipped: tier-B only), trap invocations 0, both runs |
| tier A + tier B (real bwrap, fake kimi, TMPDIR scratch and `/tmp`) | tier A as above; tier B 13 + 13 tests OK; 0 scratch entries left |
| full mutation sweep (136 mutants) | 135/136 KILLED, 0 invalid, 0 nonzero trap counts; C51 survived |
| C51 after one more test (`_open_dir` called directly) | KILLED 1/1 |

C51 was equivalent through the public readers (`_refusing` maps the raw `OSError` to `unreadable` anyway); the
added test proves the inner primitive refuses on its own. The sweep was not re-run in full after that test; the
tier runs above were.

## Honest limits

- The closed evidence schema covers the checks whose evidence kimi can influence (K0, K1, K2, K6, K7, K8). K3 and
  K10 are derived from host-written files and directory names and are outside it. K4 and K5 are not run.
- `relabel-k4` is an offline operator tool on a kimi home the operator names; its output is not closed by this
  schema.
- Six directories left by earlier runs (listed in the hand-back) were NOT removed: deletion needs operator approval.
