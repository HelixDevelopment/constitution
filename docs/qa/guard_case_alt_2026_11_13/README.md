# Guard fix: a case-pattern alternation is not a pipe (2026-11-13)

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-11-13 |
| Last modified | 2026-11-13 |
| Status | PROVISIONAL (gate-logic evidence only; independent review pending) |
| Roadmap item | CON-PENDING-GUARD-CASEALT |
| Anchor | §11.4.287 (destructive-path safeguard), class U |
| Base commit | bd0036bd |
| Evidence class | gate-logic (§11.4.289(C)(2)): it shows how the guard decides on given text, not that any script is safe |

## Contents

- [What was wrong](#what-was-wrong)
- [The rule the fix applies](#the-rule-the-fix-applies)
- [What stays blocked (fail closed)](#what-stays-blocked-fail-closed)
- [RED and GREEN](#red-and-green)
- [Survey of tracked shell files](#survey-of-tracked-shell-files)
- [Existing suites, before and twice after](#existing-suites-before-and-twice-after)
- [Own mutants](#own-mutants)
- [Adversarial probes](#adversarial-probes)
- [Lint, manifest and ledger](#lint-manifest-and-ledger)
- [Honest boundaries and UNCONFIRMED items](#honest-boundaries-and-unconfirmed-items)
- [Files](#files)

## What was wrong

`segment()` in `scripts/hooks/guard-destructive-paths.py` split shell text at every
unquoted `|` and recorded it as a pipe. Inside a `case` pattern list such as

```
case "$ext" in
    txt|log|md|json|yaml|yml|xml|csv|sh|bash)
```

the bars separate alternative patterns. The guard read the middle word `sh` as
"code piped into a shell" and reported class U. Two-word lists were allowed only by
accident: `clean_segment` strips a `word)` arm prefix, so `dash|sh)` left `sh)` with
nothing behind it. Three or more words tripped class U. Reproduced on bd0036bd with
`skills/media-validator/media-validator.sh` (line 143) as a whole-file Write payload,
which the base guard blocks.

## The rule the fix applies

The fix changes only the type of separator recorded for a `|` that bash grammar makes
a case alternation. The new separator is the plain-letter tag `case-alt`. It never
equals a real separator, so every check that looks for a pipe (`sep in ("|", "|&")`)
ignores it, while `_plain_seps`, `_leaves` and `guarded_vars` treat it like any other
non-plain separator, which is the conservative choice. Every segment is still split
and analysed exactly as before.

A `|` is read as a case alternation only when all of these hold:

1. The separator run is exactly one `|` (not `||`, `|&`, `;|` and so on).
2. The next character after optional spaces or tabs is a pattern-word character.
   A newline, a comment, a quote or a `$` keeps it a pipe.
3. The text before it is one plain pattern word: letters, digits and
   `_ . * ? [ ] + - / : = @ % , ^ ~ !`, with no quote, no `$`, no backtick and no
   parenthesis. It is not the word `esac`.
4. The context is one of the following:
   - a `case WORD in` header in the same statement (`case x in a|`), unless the first
     word is `esac`: `case x in esac | sh` is an empty case piped into a shell;
   - a whole `case WORD in` header on the previous real line;
   - a `;;`, `;&` or `;;&` clause terminator before it, on the same line or on a line
     of its own, with only blank lines or comments between;
   - an earlier bar of the same pattern list (`a|b|`).

The grammar facts were checked with `bash -n`:
- a newline after `|` in a pattern list is a syntax error;
- `;;`, `;&` and `;;&` outside a case are syntax errors in bash and dash, so the
  terminator context cannot appear in valid code outside a case;
- `case x in esac | cat` is valid, which is why rule 3 refuses `esac`.

## What stays blocked (fail closed)

These shapes are not recognised and keep today's verdict (class U where a shell word
follows a bar):

- `{ case ...` or `then case ...` on one line;
- a one-line nested case;
- a pattern written with a leading `(`;
- a bar followed by a newline or a comment;
- a quoted word, a `$` expansion or a `$( )` word in the pattern list;
- `||` or `|&` in the list;
- `in` on a line of its own;
- a header that sits after `;`, `&`, `&&` or `||` on the same line;
- anything after `esac`;
- a stray `;` between clauses.

Class P (protected target) is untouched and is never overridable. Class X is untouched
and stays fail-closed. A destructive command in an arm body, in a `$( )` pattern word
or after the case is blocked as before.

## RED and GREEN

The test file is `scripts/hooks/test_guard_case_alternation.py`: 85 checks, each case
sent once as a Bash payload and once as a Write payload, plus the real media-validator
file as one whole-file Write payload. It is wired into
`scripts/hooks/test_guard_destructive_paths.sh` and into `config/full_suite_manifest.tsv`.

| Guard | Pass | Fail | Notes |
|---|---|---|---|
| base bd0036bd (sha256 `80a6840e…2172`) | 54 | 31 | all 31 failures are golden-FALSE cases (`want=0`) |
| fixed (sha256 `9eaef7fb…0282`) | 85 | 0 | |

Output: `evidence/final_base_85.txt` and `evidence/final_fix_85.txt`.

## Survey of tracked shell files

All 1256 tracked `*.sh` and `*.bash` files were sent to the guard as Write payloads
(`probes/survey.py`).

| | Blocked |
|---|---|
| before (base guard) | 62 |
| after (fixed guard) | 61 |

Exactly one file changed: `skills/media-validator/media-validator.sh` went from 2
(block) to 0 (allow). Its only class U finding was the alternation at line 143. No file
went from allow to block. Raw data: `evidence/survey_before.tsv` and
`evidence/survey_after.tsv`.

## Existing suites, before and twice after

Script: `probes/suites.sh`. Runs were hermetic (`env -i`, stub PATH) under
`systemd-run --user --scope -p TasksMax=3000` with `nice -n 10`.

| Suite | base | fix run 1 | fix run 2 |
|---|---|---|---|
| test_guard_destructive_paths.sh (own checks) | 65/0 | 65/1 | 65/0 |
| test_guard_bypasses.py | 2429/0 | 2428/1 | 2429/0 |
| test_guard_case_alternation.py | n/a | 85/0 | 85/0 |
| test_guard_nul_regression.sh | rc 0 | rc 0 | rc 0 |
| cm_guard_class_p_not_overridable.sh + mutation test | PASS | PASS | PASS |
| spelling battery | rc 0, 0 violations | same | same |

The section pass lines of the bypass suite are byte-identical across base, fix run 1
and fix run 2, apart from the one case below.

**The one failure in fix run 1 is a load-induced timing failure, not a change in
behaviour.** The bypass case "perf: 8000 chained functions" took 6.8 s against a 6 s
limit. That payload has no `|`, so the new code returns before doing any work on it.
`probes/perf.py` timed that payload five times on each guard, interleaved, at a host
load of about 37 (`evidence/perf.txt`): base median 6.22 s, fixed median 6.25 s. The
base guard went over 6 s in 3 of its 5 runs. Fix run 2 passed 2429/0.

## Own mutants

Script: `probes/mutants.py`. Each mutant is a one-place change to the fixed guard.
Every one makes `test_guard_case_alternation.py` fail. 17 of 17 were killed
(`evidence/mutants.txt`).

| Mutant | Change | Result | First failing check |
|---|---|---|---|
| M1 | treat every single `\|` as an alternation | KILLED | real pipe inside an arm body |
| M2 | drop the single-word condition | KILLED | protected delete piped after a pattern list |
| M3 | drop the case-context condition | KILLED | word-bar-sh outside any case |
| M4 | allow `esac` as a pattern word | KILLED | esac piped into a shell |
| M5 | quotes and `$` count as pattern characters | KILLED | quoted pattern word |
| M6 | drop the next-character check | KILLED | bar at end of line |
| M7 | drop the `;;` terminator context | KILLED | after `;;` on the same line |
| M8 | drop the case-header context | KILLED | multi-line header, 3 alternatives |
| M9 | drop the alternation-chain context | KILLED | media-validator line-143 shape |
| M10 | plain `;` counts as a terminator | KILLED | plain `;` is not a case terminator |
| M11 | header matched anywhere, not anchored | KILLED | real pipe inside an arm body |
| M12 | `\|\|` treated like `\|` | KILLED | double bar between words |
| M13 | the new separator is a pipe | KILLED | multi-line header, 3 alternatives |
| M14 | one-line header accepts any text | KILLED | real pipe inside an arm body |
| M15 | any separator may sit between clauses | KILLED | stray `;` between clauses |
| M16 | header with any text after `in` | KILLED | empty case, then a real pipeline |
| M17 | `esac` allowed as the first pattern word | KILLED | empty case piped into a shell |

M16 first survived. Following it up found a real hole in an early version of the fix:
`case "$s" in esac | sh`, an empty case piped into a shell, was allowed. The `esac`
exclusion on the header path closes it. Two checks and mutant M17 were added for it.

## Adversarial probes

Script: `probes/adversarial.py`. There are 47 probes. Each cell shows the exit code and
the classes reported (`-` means allowed). The column `bash -n` is bash's own parse
status for the probe text.

`ALLOW-FLIP` rows are the only verdict changes. Each one is a genuine pattern list
inside a context the rule recognises:
- a nested multi-line case;
- a heredoc fed to bash;
- a line continuation;
- a header word that is quoted and contains a bar;
- `ESAC` used as a pattern;
- a function body;
- a `bash -c` string;
- an `eval` string.

Row 12 is not an allow: it stays blocked as class P and only loses the extra class U
reason.

| # | probe | bash -n | Bash base | Bash fix | Write base | Write fix | changed |
|---|---|---|---|---|---|---|---|
| 1 | one-line arm body pipes into sh | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 2 | arm body pipes into bash after alternation | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 3 | echo foo, then a-bar-sh outside case | 2 | 2/U | 2/U | 2/U | 2/U |  |
| 4 | echo foo, then a-bar-sh-bar-bash outside case | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 5 | literal 'case x in' argument | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 6 | printf case header text then pipe | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 7 | pattern word with double quotes | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 8 | pattern word with single quotes | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 9 | pattern word with $( ) | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 10 | pattern word with backticks | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 11 | destructive $( ) in a pattern word | 0 | 2/P | 2/P | 2/P | 2/P |  |
| 12 | destructive command in the arm body | 0 | 2/P,U | 2/P | 2/P,U | 2/P | reason only (still blocked) |
| 13 | destructive command piped after the arm | 0 | 2/P | 2/P | 2/P | 2/P |  |
| 14 | nested case multi-line | 0 | 2/U | 0/- | 2/U | 0/- | ALLOW-FLIP |
| 15 | nested case one-line | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 16 | alternation inside heredoc fed to bash | 0 | 2/U | 0/- | 2/U | 0/- | ALLOW-FLIP |
| 17 | pipe inside heredoc fed to bash | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 18 | alternation inside heredoc to cat > file | 0 | 0/- | 0/- | 0/- | 0/- |  |
| 19 | esac piped to sh, one line | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 20 | esac piped to bash, own line | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 21 | after esac: foo-bar-sh-bar-bash | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 22 | esac then ;; then sh-bar-bash (nested close) | 0 | 0/- | 0/- | 0/- | 0/- |  |
| 23 | ;; inside double quotes | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 24 | ;; inside single quotes | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 25 | ;; inside $( ) | 127 | 2/U | 2/U | 2/U | 2/U |  |
| 26 | line continuation in pattern list | 0 | 2/U | 0/- | 2/U | 0/- | ALLOW-FLIP |
| 27 | bar then newline (syntax error) | 2 | 2/U | 2/U | 2/U | 2/U |  |
| 28 | bar then comment | 2 | 2/U | 2/U | 2/U | 2/U |  |
| 29 | double bar in pattern list | 2 | 2/U | 2/U | 2/U | 2/U |  |
| 30 | bar-amp after word | 2 | 2/U | 2/U | 2/U | 2/U |  |
| 31 | plain ; then dash-bar-sh | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 32 | & then dash-bar-sh | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 33 | && then dash-bar-sh | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 34 | { case one-line | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 35 | ( leading paren pattern | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 36 | header with quoted word containing a bar | 0 | 2/U | 0/- | 2/U | 0/- | ALLOW-FLIP |
| 37 | header with a $( ) word that contains a pipe | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 38 | header case word unquoted $( | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 39 | ESAC (pattern) after ;; | 0 | 2/U | 0/- | 2/U | 0/- | ALLOW-FLIP |
| 40 | stray ; between clauses | 2 | 2/U | 2/U | 2/U | 2/U |  |
| 41 | function body with case alternation | 0 | 2/U | 0/- | 2/U | 0/- | ALLOW-FLIP |
| 42 | bash -c string with case alternation | 0 | 2/U | 0/- | 2/U | 0/- | ALLOW-FLIP |
| 43 | eval string with case alternation | 0 | 2/U | 0/- | 2/U | 0/- | ALLOW-FLIP |
| 44 | empty case piped into sh (one line) | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 45 | empty case, then a real pipeline next line | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 46 | esac as a middle pattern word | 0 | 2/U | 2/U | 2/U | 2/U |  |
| 47 | case header then real pipeline on next line (syntax err) | 2 | 2/U | 2/U | 2/U | 2/U |  |

Row 22 was already allowed by the base guard. That comes from the existing arm-prefix
stripping, not from this fix.

## Lint, manifest and ledger

- **pyright, guard:** the same 12 findings before and after. None is new.
- **pyright, new test file:** 0 findings.
- **shellcheck, `test_guard_destructive_paths.sh`:** the same 10 findings before and
  after.
- **shellcheck, `probes/suites.sh`:** clean. `bash -n` and `sh -n` are clean too.
- **`run_full_suite.sh --verify-manifest`:**
  - Base and fixed tree both report the same 3 problems, and the fixed tree reports no
    new one. These 3 come from before this change and are out of scope: three
    `scripts/sonarqube/tests/test_registry_login*.sh` files have no manifest row.
  - The census moved from py/member 24 to 25 and the total from 901 to 902, through the
    new manifest row. The guide census block was regenerated with `--sync-guide`.
  - Output: `evidence/verify_manifest_base.txt`, `evidence/verify_manifest_after_sync.txt`.
- **CM-GATE-LEDGER-RATCHET:** PASS, unimplemented 394, baseline 394
  (`evidence/ratchet.txt`). No gate name was added.
- **CM-COVENANT-114-287-PROPAGATION:** PASS. `Constitution.md` and its mirrors are not
  changed.

## Honest boundaries and UNCONFIRMED items

- The guard remains a best-effort text scan, not a security boundary (§11.4.287(E)).
  This fix makes the class U check narrower in one proven place. It adds no coverage.
- **The §11.4.287 "Known and tracked limits" text was not changed.** The forms this
  fix does not recognise (listed above) keep the verdict they had before. They are not
  new limits: they are false positives that remain, not bypasses.
- Accepting `;;`, `;&` and `;;&` as case context relies on bash and dash refusing to
  parse them outside a case. A script that would not parse anyway could be allowed
  where it was blocked before, but only in the shape `;; word|word...`, and that text
  is a syntax error for bash. UNCONFIRMED for shells other than bash and dash.
- The header rule anchors on the start of a statement. A header after `;`, `&&` or `|`
  on the same line is not recognised. That is deliberate and fail-closed.
- The "G1" false positive (eval in one function, a delete in another) is out of scope
  and was not touched.
- The perf case "8000 chained functions" is close to its 6 s limit on a loaded host
  for both the base and the fixed guard. That is a pre-existing flaky check and was
  not changed here.
- Evidence class: gate-logic only (§11.4.289(C)(2)). No live destructive command was
  run. Every destructive-text payload was built in Python and sent to the guard as JSON
  on stdin (§11.4.287(D)).
- This change has not had its §11.4.142 / §11.4.209 independent review yet.

## Files

- `scripts/hooks/guard-destructive-paths.py`: the fix (helper `_case_alternation`,
  constant `CASE_ALT_SEP`, and a 3-line change in `segment()`).
- `scripts/hooks/test_guard_case_alternation.py`: the new test, 85 checks.
- `scripts/hooks/test_guard_destructive_paths.sh`: runs the new test.
- `config/full_suite_manifest.tsv` and `docs/guides/full_suite_runner_guide.md`: the
  census row and the regenerated census line.
- `evidence/`: outputs listed above.
- `probes/`: the scripts that produced them. Each takes the work directory as its
  argument and never touches the live checkout.
- `SHA256SUMS`: checksums of this README and every file under `evidence/` and `probes/`.
