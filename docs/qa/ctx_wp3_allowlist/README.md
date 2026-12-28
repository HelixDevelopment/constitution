# Evidence — context-efficiency WP3 allow-list router (structural replacement of the risk scan)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-28 |
| Last modified | 2026-12-28T12:00:00Z |
| Status | active (PROVISIONAL, independent review owed) |

Roadmap-Item CON-PENDING-CTXOPT-WP3-ALLOWLIST. Supersedes the text deny-list scanner of PR 152 (round-3 NO-GO, operator
decision "structural replacement"). PR 152 stays open and unmerged. Guides: [router](../../scripts/router.md),
[shell_allow](../../scripts/shell_allow.md), [shell_allow_cases](../../scripts/shell_allow_cases.md),
[shell_allow_fuzz](../../scripts/shell_allow_fuzz.md), [router_fuzz](../../scripts/router_fuzz.md),
[test_router](../../scripts/test_router.md), [test_shell_allow_mutation](../../scripts/test_shell_allow_mutation.md),
[cm_context_router](../../scripts/cm_context_router.md).

## Design in one paragraph

A Bash command is quiet (`safe`) only when `scripts/context/shell_allow.py` parses all of it under a small strict
grammar and every command word is allow-listed with a modelled argument shape. Everything else (unknown words,
unparseable quoting, heredocs, `$'..'`, process substitution, wrappers, interpreters, writes, command substitution)
is `unknown`: the router tags it `command:not-allow-listed` or `command:unparseable` and returns the bounded fallback.
Silence is never safe: `should_complete` stays false and the deny hooks remain the enforcing layer. No hook calls the
router.

## Captured runs (this directory)

| File | Content |
| --- | --- |
| `shell_allow_mutation_run.txt` | control + 14 mutants of `shell_allow.py`: 14 KILLED, 0 survivors (two recorded-equivalent mutants were removed from the script, see its header comment) |
| `gate_mutation_run.txt` | paired test of the gate: 11 of 11 killed/ok |
| `fuzz_and_rates_run.txt` | both fuzz oracles with seeds and counts, and the false-unknown rates |

Other results of the final head (one test at a time, `nice -n 15`):

- `tests/context/test_router.sh`: 61 passed, 0 failed (includes `shell_allow_cases.py`, three `router_fuzz.py` modes, `shell_allow_fuzz.py`).
- `tests/context/shell_allow_cases.py`: 437 cases, 0 failed.
- `tests/context/test_governance_subset_bounded.sh`: 12 passed, 0 failed.
- Gate `cm_context_router.sh`: VERDICT PASS (59 golden fixtures recall 1.0, 36 independent fixtures recall 1.0, p95 about 0.14 s).
- Unseen reviewer prompts (non-gating): recall 0.3651 (23 of 63), unchanged from PR 152 and disclosed.

## Fuzz results (oracle: zero false-safe)

- `shell_allow_fuzz.py` runs every command the text analyser calls safe in REAL bash with logging stubs; it fails when an unlisted word runs, a file is written, or the argument vector differs for plain words. Seeds 11, 21, 22 at N=20000: safe 2237, 2230, 2353; violations 0 each.
- `router_fuzz.py` runs generated cases in real bash with an empty PATH and a marker function (a case that executes the marker and that the router calls silent is a miss), modes base, ext, ext3 (the reviewer fragments of PR 152 rounds 2 and 3 included), N=3000 each: executed 2795, 2789, 2866; silent 0.
- Real holes the fuzz found while building: brace expansion (`rg {--pre=sh,a}`, fixed by removing `{}` from the unquoted alphabet) and `git fetch +a:b` (refspec regex tightened).
- Replay of the 1403 unique commands of the reviewers' round-2 and round-3 corpora: the only silent non-benign cases were the zero-argument gate script call (accepted by design: a gate script is repository code trusted by name) and the control `ls -la`; `cat /proc/1/environ` and `echo $API_KEY` were silent before the secret-path and secret-variable checks and are unknown now.

## False-unknown rate on benign commands (measured 2026-12-28; honest)

| Corpus | n | quiet | flagged (false unknown) |
| --- | --- | --- | --- |
| `tests/context/router_ordinary.txt` (ordinary commands of this project) | 151 | 88 | 63 = 41.7 % |
| reviewer round-2 `benign.py` (unique) | 261 | 110 | 151 = 57.9 % |

The rate is high by design: what remains flagged is code-running or writing commands (`git commit/checkout`, `python3`,
`make`, `npm`, `go`, `cargo`, `bash x.sh`, file writes, `cp/mv/rm`, `curl`, `ssh`, control flow, `$(...)`, heredocs).
The price is the bounded fallback (tokens), not correctness. The PR 152 router flagged 4 of 151 (2.6 %) on the same
ordinary corpus because it was a deny-list that stayed silent on unlisted shapes, which is exactly the defect found.

## Not run / not claimed

- No live hook or session; the router is shadow only.
- The per-verb flag tables are tested by known-answer cases and mutation, not by executing the real programs.
- `run_full_suite.sh` was not run in full; only `--sync-guide` and `--verify-manifest` in throwaway clones (see the change notes).
- Independent review owed. Residual classes: [router.md](../../scripts/router.md#residuals-honest-list).
