# Revert evidence — CON-423, CON-425, CON-453 (secret scanners)

**Revision:** 1
**Last modified:** 2026-12-07T15:50:00Z

Captured evidence for closing three high-severity secret-scanner items. Each item's fix was
already landed (PROVISIONAL) with its own test and mutation suite; what was missing is the
canonical paired §1.1 mutation for a landed fix — **the fix commit's revert, run end to end**.
`tests/security/test_secret_scanner_fix_reverts.sh` (added with this evidence) materialises the
parent revision of each fix commit with `git show <pre-rev>:scripts/security/history_secret_scan.sh`,
runs the PRE-FIX script and the CURRENT script on the SAME fixture with the SAME arguments, and
asserts both halves.

## Runs

| file | command | result |
| --- | --- | --- |
| `run1.txt` | `bash tests/security/test_secret_scanner_fix_reverts.sh` | 13/13 passed, exit 0 |
| `run2.txt` | same | 13/13 passed, exit 0 |

The two transcripts are byte-identical (`sha256 4d2f7a49…94142`), which is the §11.4.50
determinism check for this suite.

## The before/after on the same input, per item

**CON-423 — exact-match pass deadlocked** (fix `5fed41df`, pre-fix revision `bbdf4ac1`).
2500-blob fixture, same keys file, same 45 s bound:

```text
PRE-FIX : exit=124 (timed out; no keys.tsv written — the pass never returned)
CURRENT : exit=1, exact-match: 1 variables searched, 1 found in a blob
          out.tsv.keys.tsv -> KEY_A	2
```

**CON-425 — a `refs/replace` entry hid the secret** (fix `778debdb`, pre-fix revision `cc51c320`).
One repository, one blob replaced by a clean blob, `--exact-only --keys-file`:

```text
PRE-FIX : exit=0  exact-match: 1 variables searched, 0 found in a blob   -> KEY_A	0   (false PASS)
CURRENT : exit=1  exact-match: 1 variables searched, 1 found in a blob   -> KEY_A	1
          out.tsv.replace.tsv: refs/replace/6395c545…	f530df80…	blob
```

**CON-453 — a caller attribute source hid the secret from the scanner** (fix `4989c322`,
pre-fix revision `3e5e7e7d`). Token added then removed (history only), caller
`$XDG_CONFIG_HOME/git/attributes` holds `s.env -diff`, fake gitleaks (honest mode):

```text
PRE-FIX : findings=0 -> exit=0
          argv: gitleaks git --redact --no-banner --log-opts=--all -m         (false PASS)
CURRENT : findings=1  github-pat	s.env:1	6dceb3783767	4.5  -> exit=1
          argv: gitleaks git --redact --no-banner --log-opts=--all -m --text --no-textconv
          needles: history=1 merge=2 negative=0 attr=1 textconv=1 (control OK)
```

## Polarity

The three pre-fix legs are the polarity proof: the assertions that the CURRENT script passes
(cases 3, 7, 12 of the transcript) are the same assertions the PRE-FIX script fails (cases 2, 6,
11). Reverting any of the three fixes, or dropping one of their preconditions (the
`GIT_NO_REPLACE_OBJECTS=1` export, the trailing `--text --no-textconv`, the ids-from-a-file
matcher), makes this suite FAIL — measured: the pre-fix revision of each script is byte-different
from the current one and the suite refuses to run if it is not.

## Honest boundary (§11.4.6 / §11.4.289)

The gitleaks leg uses `tests/security/fixtures/bin/gitleaks` (the honest fake that runs
`git log -p -U0 <log-opts>` and greps added lines), so this evidence is **gate-logic class**: it
proves the scanner's options and the attribute source are what make the difference, and it is not
evidence about gitleaks 8.30.1's own behaviour. The real-binary runs already recorded on the items
(`docs/qa/gitleaks_attributes_2026_11_16/`, `docs/qa/secscan_deadlock_2026_11_16/`,
`docs/qa/secscan_replace_2026_11_16/`) stay the LIVE-class evidence, and the real gitleaks binary
is not installed on the host this run executed on.
