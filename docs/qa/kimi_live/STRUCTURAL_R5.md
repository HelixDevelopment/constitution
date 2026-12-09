# Kimi Code live matrix: structural round 5

| Field | Value |
| --- | --- |
| Vehicle | `wt-kimi-matrix2`, branch `vehicle/kimi-live-matrix2`, new commit on `a2860915` (round 4) |
| Review answered | Independent review round 4, NO-GO (findings F4-A to F4-G, observations O-1 and O-2, reviewer mutants RV4M1 to RV4M14) |
| Round | 5 of 5, the last permitted round (§11.4.276(E)(3)) |
| Status | PROVISIONAL. Not reviewed. No GO is claimed by the author. A fresh round-5 independent review is needed. |
| Roadmap item | UNFILED, owed (§11.4.302 / §11.4.293(A)) |
| Evidence | committed: this file; measured runs are in scratch only (paths in the hand-back), not in `docs/qa` |

## Structural changes (one per finding class, not one per instance)

| Finding | Class | What changed |
| --- | --- | --- |
| F4-A | source-defect | Option 1 of the review, the class-wide change. `k7_mcp` returns FAIL only for host configuration it can decide: the dead `[mcp_servers]` key, or a server registered nowhere kimi loads. A server that is in `mcp.json`, copied unchanged, whose tokens resolve inside the sandbox, and that kimi did not list is now BLIND ("not decidable here"): the sandbox need not start the process the host starts. This removes every member of the class at once, whatever the token shape. The in-sandbox resolver is kept, but only as the reason of a BLIND and as the base of the owed differential probe (see "Owed"); it no longer decides any verdict. Tests: one per class member (a: `-m<mod>`, `-Im<mod>`, `-c<code>`; b: a host PATH that finds another interpreter first; c: an import that only the host's environment can see; d: start-time environment and working directory). Each runs a real `/usr/bin/python3` with a host-like and a sandbox-like environment to show the difference, runs the real resolver under `/bin/sh` (which says "resolved"), and then checks that `k7_mcp` answers BLIND. A grid test feeds `k7_mcp` more than 500 combinations (resolutions of length up to 3 over every class, snapshot states, canary resolutions, dead key) and checks that a registered server never gets FAIL. Author mutant A5M1 restores the FAIL. |
| F4-D | source-defect (security) | K3 parses `base_url` with `urllib.parse.urlsplit`. Only an `http` or `https` URL with a host is used; anything else is BLIND. The host that is compared is `hostname` (lower case, without userinfo or port); path, query and fragment are never read. The evidence and the reason carry only `base_url_host_class` from the closed set `expected`, `other_kimi_region`, `not_kimi`; the host text is never recorded. The match is the region host itself or a subdomain of it (suffix after a dot), so `api.evilkimi.ai` is `not_kimi`. K10 records `sibling_count` (a bucket `0`/`1`/`2+`) instead of sibling directory names. The closed schema now also covers K3 and K10 (and K4, K5, K9 as `HOST_CHECKS`), and `close_evidence` walks every check K0 to K10. New closed fields: `effective_region`, `marker`, `source`, `base_url_host_class`, `source_derived`, `sibling_count`, and `env_names` as a non-empty list whose every item is one of the region environment names. Tests use fake needles (`KMNEEDLE...`) in userinfo, query, fragment and `;param` positions and check that none reaches the record; one CLI test runs end to end with a needle in the config's `base_url`. |
| F4-E | source-defect | `relabel-k4` is BLIND unless exactly one wire is found for the session id (zero: "no wire was found"; two or more: "identity ambiguous"). With exactly one wire, the offline rescore decides: if the rescore is not PASS or PROVISIONAL, the record takes the rescore's verdict; otherwise it is PROVISIONAL. The relabel verdict is never above the rescore. `wires_found` is a bucket. Tests: zero wires, two wires, a wire whose turn was cancelled (rescore FAIL gives FAIL). |
| F4-C | process-doc | The residuals list now names the ssh host public keys (`ed25519`, `rsa`, `ecdsa`), `/etc/hosts`, `/etc/fstab`, `/proc/cmdline` and `/proc/self/cgroup`, in addition to the round-3 list. It is stated as what round 4 measured, not as complete. "Not exported" is gone. A new entry `closed_value_channel` states that closed values still carry information through which value kimi chooses: a measured lower bound of 3.46 bits per run for K8 alone (from the round-4 review), about 15 bits per run across checks (estimate, not measured), so a 128-bit identifier would need on the order of ten runs. Decision owner: operator. |
| F4-B | test-instrumentation | The six surviving reviewer mutants are killed by new tests: RV4M3 and RV4M4 by a test that parses the K ids from each kimi invocation's purpose and checks that `KIMI_CHECKS` plus `HOST_CHECKS` equals the set of checks, and by a test that `close_evidence` closes a violating record for every check K0 to K10; RV4M6, RV4M7 and RV4M8 by new golden-bad walker records (an integer in a boolean field, a list in a scalar field, an unknown verdict and a `None` verdict); RV4M14 by a test that puts a needle in the ACP error message and checks that no K0/K1/K2/K6/K7/K8 record contains it. |
| O35 (own mutant, found this round) | test-instrumentation | After F4-A every later K7 branch is BLIND, so the old test that only checked the verdict for a changed snapshot entry no longer showed WHICH guard fired: the first full sweep of this round left O35 (removes the snapshot guard) alive, 163/164. The test now also checks that the reason names the changed entry, never says "copied unchanged", and that `snapshot_status` is recorded. Without that guard the reason would claim an unchanged copy that did not happen. |
| F4-F | test-instrumentation | A test calls `relabel-k4` with a bad session id and checks exit 3 (refusal), so RV4M12 is killed. |
| F4-G | process-doc | STRUCTURAL_R4.md's F-A row is corrected in place, marked as a round-5 correction: an absolute token, first or not, is `lit` when it merely exists there (`[ -e ]`), executability not checked; only a slashless first token goes through `command -v` and `-x`. The resolver's docstring is corrected the same way. |
| O-1 | source-defect (outside the threat boundary) | `stream_events` and `wire_events` catch `RecursionError` with `ValueError`: a deeply nested line is an unparseable line, not the end of the run. Test: a line of 200000 nested brackets. |
| O-2 | not changed | Owed (see below). |

## Mutants

All fourteen reviewer mutants (RV4M1 to RV4M14) are adopted verbatim. New author mutants for this round:

| Id | Guards |
| --- | --- |
| A5M1 | F4-A: registered + resolved + not listed is BLIND (restores the FAIL) |
| A5M2 | F4-D: `hostname`, never `netloc` (userinfo, port) |
| A5M3 | F4-D: `other_kimi_region` is its own class |
| A5M4 | F4-D: suffix-on-a-dot match, not substring |
| A5M5 | F4-D: only `http`/`https` has a host |
| A5M6 | F4-D: K10 counts, never names |
| A5M7 | F4-D: `close_evidence` walks the host checks too |
| A5M8 | F4-D: a closed-list field refuses items outside its set |
| A5M9 | F4-E: two wires relabel nothing |
| A5M10 | F4-E: never above the offline rescore |
| A5M11, A5M12 | O-1: `RecursionError` in stdout and wire parsing |
| A5M13 | F4-C: the ssh host keys are named |
| A5M14 | F4-C: the closed-value channel is stated |

## Measured (this round, scratch evidence, paths and sha256 in the hand-back)

| Run | Result |
| --- | --- |
| RED: tier A on the round-4 source with the new tests | 260 tests, 33 failures and 7 errors (every new test failed for its intended reason), trap invocations 0 |
| RED: reviewer mutants before the new tests | 7 of 14 killed (RV4M3/4/6/7/8/12/14 survived, as the review measured) |
| tier A, twice, official runner (outer sandbox, trap kimi), final tree | 260 tests, OK (13 skipped: tier-B only), trap invocations 0, both runs |
| reviewer + author mutants, targeted (RV4M1 to RV4M14, A5M1 to A5M14) | 28/28 KILLED; the killing test of each former survivor and of A5M1/2/9/10/11/12 recorded by name |
| first full sweep of this round | 163/164 KILLED, O35 survived (see the O35 row) |
| full sweep on the final tree (control: tiers A+B unmutated, rc 0) | 164/164 KILLED (7 of them tier B), 0 invalid, 0 nonzero trap counts; source hashes unchanged from sweep start to end |

## Owed (not done in this round, each with its reason)

- Differential MCP probe (F4-A option 2): start the server's copied command in the same sandbox before kimi,
  send `initialize` and `tools/list`, and FAIL only when the server answers there and kimi still does not list it.
  Not done: it needs a design for starting an operator-named command inside the sandbox, and this is the last
  round. Until then K7 cannot FAIL for a registered server.
- The diagnostic resolver: it now decides no verdict. Remove it, or make it the base of the differential probe.
  Not removed in the last round (§11.4.124: investigate before removing).
- O-2, `_unlock_tree`: it keeps an `O_PATH` fd open for every pending sibling directory and skips a child it cannot
  open without saying so. Fix: chmod and close each child as it is opened, and make an open failure other than
  ENOENT loud. Outside the declared threat boundary; not changed.
- A catalogue of reason templates: reasons are free text built from constants and closed values. The walker
  refuses a run of 3 or more digits in a reason, but kimi-chosen text in a reason is caught only by tests (RV4M14).
  A closed set of reason templates would let the walker check this itself.
- `relabel-k4` exit status: it exits 0 whenever it prints a record; the verdict is inside the record. An exit
  status per verdict is not defined.
- Live K4 fields (request id, model ids) are not in the closed schema. Live K4 is refused today, so no such record
  is written; the schema must be extended before any live K4 run, or the walker will close its record to BLIND.
- The summary's `sandbox_probe` record is not walked by the schema. It is written before kimi runs, from the
  harness's own `/bin/sh` and `python3` probe, so kimi cannot influence it; it does carry host values (environment
  names, mount points, up to 300 characters of the probe's stderr).
- `relabel-k4` output is still not walked by the closed schema (as stated in round 4): it is an offline operator
  tool on a kimi home the operator names, and its record includes the rescore's own evidence fields.
- Operator decisions owed: the residuals and the closed-value channel (accept, or mask before a live run or before
  publishing evidence); filing the Roadmap item.

## Honest limits

- Class members b, c and d of F4-A are shown with two environments of one host process tree (a PATH shim, a
  `PYTHONPATH` root, an environment variable and a working directory), not with a real hidden root inside the
  vehicle's sandbox; placing a file under `/usr` or `/etc` needs root and was not attempted.
- The residuals list is what round 4 measured; it is not claimed complete. The 15 bits per run figure is an
  estimate.
- Two directories `/tmp/kmtbroot.*` dated before this round (00:37 and 00:57 on 2026-12-09) were seen and NOT
  removed: they are not this round's, and deletion needs operator approval.
