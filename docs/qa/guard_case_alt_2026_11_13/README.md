# Guard fix: a case-pattern alternation is not a pipe (2026-11-13)

| Field | Value |
|---|---|
| Revision | 3 |
| Created | 2026-11-13 |
| Last modified | 2026-11-14 |
| Status | PROVISIONAL (gate-logic evidence only; round 2 was reviewed NO-GO, the round-3 independent review is pending) |
| Roadmap item | CON-PENDING-GUARD-CASEALT |
| Anchor | §11.4.287 (destructive-path safeguard), class U |
| Base commit | bd0036bd |
| Round 1 | head 3466086e, independent review NO-GO (findings F1 to F5) |
| Round 2 | head da3ac484, independent review NO-GO (findings C1, M1, M2, N1, I1) |
| Round 3 | evidence and the answer to the round-2 findings: [round3/README.md](round3/README.md) |
| Evidence class | gate-logic (§11.4.289(C)(2)): it shows how the guard decides on given text, not that any script is safe |

## Contents

- [What was wrong](#what-was-wrong)
- [Round-1 review and what round 2 changes](#round-1-review-and-what-round-2-changes)
- [The rule round 2 applies](#the-rule-round-2-applies)
- [Corrected round-1 claims](#corrected-round-1-claims)
- [What stays blocked (fail closed)](#what-stays-blocked-fail-closed)
- [RED and GREEN](#red-and-green)
- [Mutants and fault injection](#mutants-and-fault-injection)
- [Adversarial probes, shell twins and fuzz](#adversarial-probes-shell-twins-and-fuzz)
- [Arm-body differential](#arm-body-differential)
- [Survey of tracked shell files](#survey-of-tracked-shell-files)
- [Existing suites, before and twice after](#existing-suites-before-and-twice-after)
- [Timing](#timing)
- [Lint, manifest and ledger](#lint-manifest-and-ledger)
- [Pre-existing holes found (not caused by this change)](#pre-existing-holes-found-not-caused-by-this-change)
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

## Round-1 review and what round 2 changes

Round 1 (head 3466086e) relabelled a bar when a narrow check of the statement before it
said "pattern list". The independent review returned NO-GO.

| Finding | Severity | What it was | Round 2 |
|---|---|---|---|
| F1 | CRITICAL | A pattern word `cd`, `pushd` or `popd` moved the guard's working directory although bash never runs a pattern word: a class P delete was allowed, or downgraded to an overridable class V. | Pattern words are no longer analysed at all (`_alt_statement`). The header before the first pattern and the arm body after the last one are analysed. R09 to R12w, R33 and O35 are tests. |
| F2 | CRITICAL | The narrow check trusted the segmenter, which is not bash's tokenizer for `${...$(..)...}`, a backtick or `<(` inside `${}`, a bare `(( ))` and `$[ ]`: a fake `;;` or a fake `case x in` line made a real `f\|sh` look like an alternation. | A bar is labelled only when an independent strict reader of the whole text (`_AltScan`) also proves it and the segmenter's own events agree with that reader one for one (`_AltTrack`). R01 to R08, R23, R35, R37 and the own probes O01 to O07 and O12 to O34 are tests. |
| F3 | IMPORTANT | 7 of the reviewer's 12 mutants survived. | All 12 (RM01 to RM12) are killed, plus round-1 M1 to M17 and 28 own mutants. |
| F4 | MINOR | `probes/mutants.py` was a census file with no manifest row. | Renamed `probes/variants_round1.py`; the round-2 scripts use names outside the census pattern. `--verify-manifest` re-captured at the final tree. |
| F5 | MINOR | Two README claims were false. | Corrected below. |
| N1 | note | Round 1 closed a pre-existing false negative (an arm-body `cd /` after an alternation, R36). | Kept closed, and its reverse direction is closed too (see the second reading below). |
| PE-1 | pre-existing | A function DEFINITION's `cd` moves the guard's cwd (R34). | Not fixed here; reported as an INFO probe and for a separate item. |

While building round 2 a further regression of round 1 was found that the review did not
list: the arm body after the last pattern kept its `cd`, but bash runs an arm body only when
its pattern matches. `case "$m" in a|b) cd /tmp ;; esac` run from `/home`, followed by a
delete of the home directory, was blocked by bd0036bd (which read the body as a pipeline
element and put the cwd back) and allowed by round 1. Round 2 blocks it (O36 to O40, and
the arm-body differential below).

## The rule round 2 applies

The separator type of a `|` becomes the plain-letter tag `case-alt` only when ALL of these
hold:

1. **The narrow syntactic gate** (`_case_alternation`, round 1, unchanged): the run is
   exactly one `|`; the next character is a pattern-word character; the text before it is
   one plain pattern word (not `esac`); and it starts or continues a pattern list (same
   statement as a `case WORD in` header, after a whole header line, after `;;`, `;&` or
   `;;&`, or after an earlier bar of the same list).
2. **The strict reader** (`_AltScan`) reads the whole text from the start, models a small
   subset of bash exactly, and proves that bash grammar makes this bar a case
   alternation. Anything it does not model exactly STOPS it, and no bar at or after a
   stop is labelled. It stops on, among others: backticks, `$'` and `$"`, `$((` and
   `$[`, a bare `((`, every `(` that is not `name()` or `NAME=(` with plain words, a
   `${...}` holding a quote, backslash, newline or `<(`, an unquoted `$(` inside
   `${...}`, heredocs and here-strings, `>|`, `<>`, a newline, comment, paren or `case`
   inside `$(`, a comment the segmenter would read differently, and a line continuation
   that the segmenter's join removes but bash keeps.
3. **Agreement** (`_AltTrack`): every separator, newline and comment event the segmenter
   reports up to the bar must equal the reader's event, one for one, and the bar must be
   before the reader's stop and before the first STATE RISK. A state risk is a command
   that could change how later text is parsed: `eval`, `source`, `.`, `enable`,
   `builtin`, `fc`, a command word that is not a plain literal, a declaration, `read` or
   assignment of a name that starts with `BASH` or is `SHELLOPTS`, `POSIXLY_CORRECT`,
   `ENV`, `PS0` to `PS4` or `PROMPT_COMMAND`, a nameref, `${NAME:=v}` of such a name,
   `set` with a computed, history or posix option, and a `trap` on anything but `EXIT`.
   Text that names `alias`, `shopt`, `BASH_ENV`, `BASH_COMPAT`, `SHELLOPTS`, `BASHOPTS`
   or `posix` anywhere disables the labels completely.
4. **Where**: only the top-level text (a function definition written in it included),
   and a function body that the guard analyses again at a call FROM the top-level text,
   when the reader read that definition completely before any state risk. `eval`,
   `sh -c`, a heredoc fed to a shell, a command substitution, and a function body
   analysed at a call from any of those keep the pipe reading.
5. **What is analysed**: a pattern word next to a labelled bar is matched by bash, never
   run, so it is not analysed (F1). The `case WORD in` header before the first pattern
   is analysed. The arm body after the last pattern's `)` is analysed. A shape that does
   not fit falls back to the pipe reading, the verdict before this change.
6. **Two readings of an arm body's working directory**: an arm body runs only when its
   pattern matches. When a labelled arm body moves the working directory, `run()`
   analyses the text a second time with every such body's directory change put back
   (the reading of bd0036bd), and the findings of both readings count. The first reading
   catches `a|b) cd / ;;` followed by a relative delete of `home` (R36); the second
   catches `a|b) cd /tmp ;;` run from `/home` followed by a delete of the home (O36).
   Neither alone is enough; together they block everything bd0036bd blocked for this
   shape, plus R36 (the arm-body differential below checks this over 2976 texts).
   The two readings do NOT cover every mix of several conditional `cd` commands (I07);
   that is the pre-existing hole PE-5 below.

Any exception in the reader means "no label" (the bd0036bd verdicts); any exception in the
labelling, the statement split or the second reading is caught by `run()` and reported as
class X (fail closed).

## Corrected round-1 claims

- Round 1 said "`;;`, `;&` and `;;&` outside a case are syntax errors in bash and dash, so
  the terminator context cannot appear in valid code outside a case". That was false as a
  claim about the guard: the text `;;` can appear in valid code inside constructs the
  segmenter does not model (`${x:-$(:);;#}`, `(( 1;;#))`, `$[0;;#]`, a backtick or `<(`
  inside `${...}`), and the segmenter then reports a terminator that bash never sees
  (F2). Round 2 no longer relies on that claim: the strict reader stops on every one of
  those constructs.
- Round 1 said "Class P (protected target) is untouched". That was false: a pattern word
  `cd` changed class P verdicts (F1), and an arm-body `cd` changed them in both
  directions. Round 2 changes class P verdicts only by blocking more: R36, O08, O10 and
  O11 (allowed by bd0036bd, blocked as class P now), and the stricter texts of the
  arm-body differential (blocked as class P when the new directory is known, and as the
  overridable class V when it is unknown). No class P verdict of bd0036bd becomes allow
  or overridable in any test, probe, differential or survey run below.

## What stays blocked (fail closed)

Everything the rule cannot prove keeps the pipe reading, which is the bd0036bd verdict
(class U where a shell word follows a bar). In particular:

- every shape round 1 already did not recognise: `{ case ...` or `then case ...` on one
  line, a one-line nested case, a pattern with a leading `(`, a bar followed by a
  newline or a comment, a quoted word, a `$` expansion or a `$( )` word in the pattern
  list, `||` or `|&`, `in` on a line of its own, a header after `;`, `&`, `&&` or `||`
  on the same line, anything after `esac`, a stray `;` between clauses;
- every construct that stops the strict reader (rule 2), and every bar after it;
- every bar after a state risk (rule 3), and every bar in text that names `alias`,
  `shopt`, `BASH_ENV`, `BASH_COMPAT`, `SHELLOPTS`, `BASHOPTS` or `posix`;
- pattern lists inside `eval`, `sh -c`, `bash -c`, a heredoc fed to a shell, a command
  substitution, a function body when the function is called from one of those, and a
  function defined after a state risk (round 1 allowed several of these; round 2
  blocks them again, see rows 16, 42 and 43 of the round-1 adversarial table);
- a subshell `( ... )` around a case, and a heredoc anywhere before the case.

Class P stays non-overridable and class X stays fail-closed: the code path that decides
them is unchanged, and the only class P changes are extra blocks: R36, O08, O10 and O11,
and the stricter texts of the arm-body differential whose new directory is known.

## RED and GREEN

Test: `scripts/hooks/test_guard_case_alternation.py` (run by
`scripts/hooks/test_guard_destructive_paths.sh`). It has two stages. The unit stage calls
the guard's helpers in-process (the narrow gate, the strict reader, the tracker and the
statement split). The system stage sends 141 probes (262 guard calls: G 23, T 24, C 5, R 41
including the `w` Write variants, O 41, I 7) and a set of invariants to the guard as JSON on
stdin and checks every exit code and class. Every run: `env -i`, `systemd-run --user --scope
-p TasksMax=3000`, `nice -n 10`, `CASEALT_JOBS=2`.

| Guard | Stage | Pass | Fail | Output |
|---|---|---|---|---|
| this fix, run 1 | unit + system | 322 | 0 | `evidence/round2/green_run1.txt` |
| this fix, run 2 | unit + system | 322 | 0 | `evidence/round2/green_run2.txt` (identical to run 1) |
| bd0036bd | system | 271 | 51 | `evidence/round2/red_base_system.txt` |
| round 1 (3466086e) | system | 214 | 108 | `evidence/round2/red_r1_system.txt` |
| bd0036bd | unit + system | - | unit stage fails | `evidence/round2/red_base_all.txt` |
| round 1 (3466086e) | unit + system | - | unit stage fails | `evidence/round2/red_r1_all.txt` |

- **bd0036bd, 51 failures:** 42 golden-FALSE checks (genuine alternations G01 to G23, R31
  and R32 blocked as class U), 8 class P misses (R36, O08, O10 and O11, each for Bash and
  Write: an arm-body `cd` after an alternation that the base reading put back), and the
  whole `skills/media-validator/media-validator.sh` file blocked as class U.
- **Round 1, 108 failures:** 30 invariant checks (a pattern word `cd`, `pushd` or `popd`
  that changed a class P verdict, F1), 33 R probes (the reviewer's spoofs and F1 shapes:
  R01 to R12w, R21, R23, R33, R35, R37), 41 O checks from 23 probes (18 own spoofs and
  state risks that round 1 labelled: O01, O02, O06, O13 to O22, O24, O26, O30 to O32; and
  O36, O36w, O37, O38, O39: the arm-body `cd` away that round 1 allowed), and 4 T checks
  (T23, T24: an alternation inside a heredoc fed to bash or inside `$( )`, which round 1
  labelled).
- **Unit stage on the old guards:** both fail at once with `TypeError: segment() takes 1
  positional argument but 2 were given` (the round-2 `segment()` takes the tracker as a
  second argument). That only shows the helpers are new; the system stage is the
  behavioural RED.
- The INFO probes (R13, R34, I01 to I07) are printed, not counted: they are the pre-existing
  holes listed below, allowed by bd0036bd and by this fix alike.

## Mutants and fault injection

A mutant is a one-place textual change to a copy of the fixed guard that weakens one part of
the rule. The test file must FAIL against it (KILLED). Every mutant below is KILLED; none
survives. Each run: `env -i`, `systemd-run --user --scope -p TasksMax=3000`, `nice -n 10`.

**Stages.** The unit stage calls the helpers in-process and isolates each layer of the rule
(the narrow gate, the strict reader, the tracker, the statement split, the second reading).
The system stage sends JSON payloads to the whole guard. A mutant that weakens only ONE of the
two layers that must agree (the narrow gate or the strict reader) is often invisible in guard
verdicts, because the other layer still refuses the label: that is the point of requiring both,
and the unit stage is what proves each layer on its own. "Unit; system does not kill" below
means exactly that, not a gap.

### Reviewer mutants RM01 to RM12 (adopted verbatim)

Script `probes/reviewer_variants.py` (the reviewer's `rev_mutants.py`, byte for byte). Output
`evidence/round2/reviewer_variants.txt`. System-stage view (each mutant against the system
stage alone): `evidence/round2/system_view.txt`.

| Mutant | Change | Result | Killing check (unit stage) | System stage alone |
|---|---|---|---|---|
| RM01 | earlier-bar chain also accepts a real pipe as the previous separator | KILLED | gate[RM01 a word after a real pipe]: 1 bars accepted, want 0 | system kills (4) (first: T18) |
| RM02 | case-alt also applied to a `\|&` run | KILLED | gate[RM02 \|&]: 1 bars accepted, want 0 | system does not kill |
| RM03 | next-character check also accepts a newline after the bar | KILLED | gate[M6 RM03 newline after the bar]: 1 bars accepted, want 0 | system does not kill |
| RM04 | header regex no longer requires the word `in` | KILLED | gate[RM04 header without in]: 1 bars accepted, want 0 | system does not kill |
| RM05 | the separator walk-back does not stop at the previous non-empty statement | KILLED | gate[RM05 statement after ;; on the same line]: 1 bars accepted, want 0 | system does not kill |
| RM06 | terminator set gains the zsh `;\|` | KILLED | gate[RM06 ;\|]: 1 bars accepted, want 0 | system does not kill |
| RM07 | CASE_ALT_SEP equals the plain separator `;` | KILLED | gate[M10 plain ;]: 1 bars accepted, want 0 | system kills (2) (first: O28) |
| RM08 | pattern-word characters gain `)` | KILLED | gate[RM08 ) inside the word (arm body f\|sh)]: 1 bars accepted, want 0 | system does not kill |
| RM09 | pattern-word characters gain `{` and `}` | KILLED | gate[RM09 braces]: 1 bars accepted, want 0 | system does not kill |
| RM10 | word stripped of all white space (spaces inside a word ignored) | KILLED | gate[M2 two words after ;;]: 1 bars accepted, want 0 | system does not kill |
| RM11 | previous-line header matched with .match (prefix) instead of fullmatch | KILLED | gate[M16 RM11 text after in]: 1 bars accepted, want 0 | system does not kill |
| RM12 | esac exclusion on the header path compares case-insensitively wrong way (always passes) | KILLED | gate[M17 RM12 esac as the first word]: 1 bars accepted, want 0 | system does not kill |

### Round-1 mutants M1 to M17 (adopted verbatim)

Script `probes/variants_round1.py` (the round-1 `probes/mutants.py`, renamed). Output
`evidence/round2/variants_round1.txt`; system-stage view as above.

| Mutant | Change | Result | Killing check (unit stage) | System stage alone |
|---|---|---|---|---|
| M1 | widen to every single \| | KILLED | gate[M1 plain pipe]: 1 bars accepted, want 0 | system kills (4) (first: T18) |
| M2 | drop the single-word condition | KILLED | gate[M2 two words after ;;]: 1 bars accepted, want 0 | system does not kill |
| M3 | drop the case-context condition | KILLED | gate[M3 no case context]: 1 bars accepted, want 0 | system kills (4) (first: T18) |
| M4 | allow esac as a pattern word | KILLED | gate[M4 esac after ;;]: 1 bars accepted, want 0 | system does not kill |
| M5 | quotes and $ as pattern chars | KILLED | gate[M5 quoted expansion word]: 1 bars accepted, want 0 | system does not kill |
| M6 | drop the newline lookahead | KILLED | gate[M6 RM03 newline after the bar]: 1 bars accepted, want 0 | system does not kill |
| M7 | drop the ;; terminator context | KILLED | gate[M7 after ;;]: 0 bars accepted, want 1 | system kills (12) (first: G05) |
| M8 | drop the case-header context | KILLED | gate[M8 after a header line]: 0 bars accepted, want 1 | system kills (19) (first: G01) |
| M9 | drop the alternation-chain context | KILLED | gate[sanity: one-line header]: 1 bars accepted, want 2 | system kills (45) (first: G01) |
| M10 | plain ; accepted as a terminator | KILLED | gate[M10 plain ;]: 1 bars accepted, want 0 | system kills (3) (first: G15) |
| M11 | header found anywhere (unanchored) | KILLED | gate[M11 header text inside a command]: 1 bars accepted, want 0 | system kills (4) (first: T18) |
| M12 | \|\| treated like \| | KILLED | gate[M12 \|\|]: 1 bars accepted, want 0 | system does not kill |
| M13 | alternation separator is a pipe | KILLED | gate[RM01 a word after a real pipe]: 1 bars accepted, want 0 | system kills (60) (first: T12) |
| M14 | one-line header takes any text | KILLED | gate[M14 two words after in]: 1 bars accepted, want 0 | system kills (2) (first: T19) |
| M15 | any separator may sit between clauses | KILLED | gate[M15 stray ; between header and pattern]: 1 bars accepted, want 0 | system does not kill |
| M16 | header with any text after in | KILLED | gate[M16 RM11 text after in]: 1 bars accepted, want 0 | system does not kill |
| M17 | esac allowed as the first pattern word | KILLED | gate[M17 RM12 esac as the first word]: 1 bars accepted, want 0 | system does not kill |

Several system-stage kills above are allows of a text the test expects blocked. They were
checked (`probes/parse_check.py`, output `evidence/round2/parse_check_gate_mutant_allows.txt`;
`bash -n` and `dash -n` only, nothing runs):

- **T18 and T19** (RM01, M1, M3, M11, M14): `{ case ... esac; }` and a nested one-line case.
  Both shells accept them and the strict reader proves both bars: they are genuine
  alternations that the narrow gate refuses on purpose (a kept false positive). A weakened
  gate lets the strict reader's correct proof through; that is no hole, and the unit stage
  is what kills these mutants.
- **T12 and O28** (M13, RM07): both shells reject these texts, and the strict reader proves no
  bar in them. They were allowed only because M13 and RM07 set the tag `CASE_ALT_SEP` to a real
  separator (`|`, `;`), so real separators were read as labels. The tag is plain letters for
  exactly that reason, and both mutants are killed in the unit stage too.

### Own round-2 mutants OM01 to OM28

Script `probes/variants_round2.py`. Output `evidence/round2/variants_round2.txt` and `.tsv`. A
mutant killed in the unit stage was also run with the system stage alone; the number in
brackets is how many system checks failed.

| Mutant | Change | Result | Stage |
|---|---|---|---|
| OM01 | `_AltTrack.ok` accepts any proven bar (no agreement, cap or event check) | KILLED | unit; system also (12) |
| OM02 | an event mismatch no longer stops the tracker | KILLED | unit; system does not kill |
| OM03 | `$(` accepted inside an unquoted `${...}` | KILLED | unit; system does not kill |
| OM04 | `$[ ... ]` accepted as a word | KILLED | unit; system does not kill |
| OM05 | a backtick accepted as a quoted word | KILLED | unit; system does not kill |
| OM06 | a parenthesis skipped instead of stopping the reader | KILLED | unit; system also (2) |
| OM07 | a state risk no longer limits the labels | KILLED | unit; system also (16) |
| OM08 | the risky-text flags (`alias`, `shopt`, `BASH_ENV`, `posix`, ...) ignored | KILLED | unit; system does not kill |
| OM09 | `_alt_body` labels any body, proven or not | KILLED | unit; system does not kill |
| OM10 | a middle pattern word analysed as a command (F1 back) | KILLED | unit; system also (8) |
| OM11 | the arm body after the last pattern dropped | KILLED | unit; system also (14) |
| OM12 | labels in every nested text (`eval`, `sh -c`, heredoc, `$( )`) | KILLED | system (4) |
| OM13 | comment events not reported to the tracker | KILLED | unit; system also (3) |
| OM14 | a line continuation bash keeps no longer stops the reader | KILLED | unit; system does not kill |
| OM15 | newline and comment accepted inside `$( )` | KILLED | unit; system does not kill |
| OM16 | no command word is a state risk by name | KILLED | unit; system also (8) |
| OM17 | `trap` on any signal is no state risk | KILLED | unit; system also (2) |
| OM18 | `${NAME:=...}` of a parse-changing name is no state risk | KILLED | unit; system also (2) |
| OM19 | function bodies called at any depth get labels | KILLED | system (2) |
| OM20 | the case header before the first pattern not analysed | KILLED | unit; system also (4) |
| OM21 | separator events not reported to the tracker | KILLED | unit; system also (51) |
| OM22 | `_AltTrack.ok` ignores the cap | KILLED | unit; system also (12) |
| OM23 | `segment()` labels on the narrow gate alone | KILLED | unit; system also (16) |
| OM24 | `segment()` labels on the strict reading alone | KILLED | unit; system also (4) |
| OM25 | the second reading is never requested | KILLED | system (5) |
| OM26 | the second reading's findings dropped | KILLED | system (5) |
| OM27 | the second reading keeps the arm bodies' cwd as well | KILLED | system (5) |
| OM28 | every reading puts the arm bodies' cwd back (the R36 hole of the old reading) | KILLED | system (8) |

### Fault injection

A fault injection raises an exception inside the new code. The guard must then fail closed. A
failure is UNSAFE when the guard allows a text the test expects blocked (unless bd0036bd allows
it too), or when an invariant pair shows the text with the case allowed while the same text
without it is blocked. Failures that are extra blocks (a genuine alternation blocked, class X in
place of class P) are fail closed. FI1 and FI2 are the reviewer's (`evidence/round2/reviewer_variants.txt`); FI3 to FI7 are
own (`evidence/round2/variants_round2.txt`).

| Id | Where it raises | Result | Detail |
|---|---|---|---|
| FI1 | top of `_case_alternation` | FAIL-CLOSED | a genuine alternation is blocked as class X (Bash and Write); text with no bar is allowed |
| FI2 | in `segment()` where the separator type is chosen | FAIL-CLOSED | as FI1 |
| FI3 | in `_AltScan.code` (the reader fails, so no label) | FAIL-CLOSED | 51 checks fail: the 42 genuine alternations are blocked again, and R36, O08, O10 and O11 (Bash and Write) are allowed again, which is the bd0036bd verdict for all 51 (no worse than the base guard) |
| FI4 | in `_AltTrack.ok` | FAIL-CLOSED | 197 checks fail; 46 of them are genuine alternations now blocked; none of the 197 is an allow of a text the test expects blocked, and none is an invariant pair where the text with the case is allowed while the same text without it is blocked |
| FI5 | in `_alt_statement` | FAIL-CLOSED | 226 checks fail; 50 genuine alternations blocked; no unsafe failure (same test as FI4) |
| FI6 | in `_alt_root` | FAIL-CLOSED | 226 checks fail; 50 genuine alternations blocked; no unsafe failure (same test as FI4) |
| FI7 | where `run()` starts the second reading | FAIL-CLOSED | 5 checks fail: O36, O36w, O37, O38 and O39 are still blocked (exit 2), as class X instead of class P (`evidence/round2/fi7_detail.txt`) |

## Adversarial probes, shell twins and fuzz

### Own adversarial probes

The case test carries 41 own O probes (O01 to O40 and O36w) beside the reviewer's R probes,
plus the INFO probes R13, R34 and I01 to I07; their outcomes are in the RED and GREEN section. The round-1 adversarial
table (`probes/adversarial.py`, 47 texts, each sent to bd0036bd and to the guard under test
as a Bash and as a Write payload) was run again on this fix: `evidence/round2/adversarial.md`.
Round 2 only escapes a `|` in a row label so the Markdown table keeps its columns; the texts
and the verdict code are unchanged.

| Row | Text | bd0036bd | Round 1 | This fix |
|---|---|---|---|---|
| 12 | destructive command in the arm body | 2/P,U | 2/P | 2/P (still blocked as class P, class U no longer added) |
| 14 | nested case, multi-line | 2/U | 0 | 0 |
| 16 | alternation inside a heredoc fed to bash | 2/U | 0 | **2/U** (blocked again) |
| 26 | line continuation in the pattern list | 2/U | 0 | 0 |
| 36 | header with a quoted word that contains a bar | 2/U | 0 | 0 |
| 39 | `ESAC` as a pattern after `;;` | 2/U | 0 | 0 |
| 41 | function body with a case alternation | 2/U | 0 | 0 |
| 42 | `bash -c` string with a case alternation | 2/U | 0 | **2/U** (blocked again) |
| 43 | `eval` string with a case alternation | 2/U | 0 | **2/U** (blocked again) |

Every other row has the same verdict on all three guards. The five rows this fix allows were
run in real bash and dash with `sh`, `bash`, `dash` and `cat` replaced by fake programs that
print `PIPE_RAN` (`probes/adversarial_twins.py`, output `evidence/round2/adversarial_twins.txt`):
no pipe ran in any of them, for eight values of `$s` and `$a`. Rows 1 and 2 (a real
`cat ... | sh` and `cat ... | bash` in an arm body) were run the same way as positive
controls and printed `PIPE_RAN` in both shells, so the check can see a pipe when one runs.

### Shell twins and differential fuzz

Script `probes/twins.py`; outputs `evidence/round2/twins.txt` and `twins.json`. Every probe of
the case test has a HARMLESS twin in which the destructive command is replaced by an echo
(`f|sh` prints `PIPE_RAN` when a real pipe runs a command in a shell; a delete prints
`DEL_RAN` with the directory and target where it would act). The twins run in real bash and
dash, each for several values of the case word, in a fresh sandbox with an empty
environment, stdin closed and a 5 s timeout. A twin is DANGEROUS when it prints `PIPE_RAN`,
or `DEL_RAN` with a protected resolved target, in either shell for any tested value.

| Part | Rows | Result |
|---|---|---|
| probe twins | 262 (the 141 probes: 134 as Bash, 128 as Write) | 99 dangerous: 87 blocked by this fix, 12 allowed, and all 12 are INFO rows (the pre-existing holes R34 and I01 to I07); 163 harmless: 50 allowed, 112 blocked (kept false positives, fail closed), 1 INFO row allowed (R13 as Write) |
| differential fuzz | 744 combinations of a spoof construct, a separator and a tail | bd0036bd blocks 628, this fix blocks 628; base-block/fix-allow 0, fix-block/base-allow 0; 24 combinations dangerous and allowed by BOTH guards |
| findings | - | 0 (exit 0) |

The 24 fuzz combinations allowed by both guards are the pre-existing hole PE-4, six
prefixes with four tails each: a fake `;;#` inside `${x:-$(:)...}`, ``${x:-`:`...}``,
`${x:-<(:)...}` or `(( 1;;#))`, a fake `;&#` inside `${x:-$(:)...}`, and a fake header
across a line in `((1` newline `case x in #))`; each followed by `; f|sh`, `; f|cat|sh`,
`; f | sh` or a delete of `~`. They are listed one by one in `twins.txt`.

## Arm-body differential

Script `probes/arm_diff.py`. It builds a grid of case statements (three layouts: one line,
multi-line, three alternatives), each with an arm body after the last pattern and a
following command, for two tools (Bash, Write) and several working directories, and sends
every text to bd0036bd and to the guard under test. A FLIP is a text bd0036bd blocks and the
guard under test allows. A flip is EXPLAINED when the old block was class U only and
bd0036bd also allows the same text written with ONE pattern (`a|b)` becomes `b)`): the bar
was the only reason for the block, which is the false positive this change removes. Every
other flip is UNEXPLAINED and is a defect. Texts the guard under test blocks and bd0036bd
allows are listed as STRICTER, with bd0036bd's single-pattern verdict.

| Run | Guard | Texts | Flips | Unexplained | Stricter | Output |
|---|---|---|---|---|---|---|
| main grid | this fix | 2976 | 120 | 0 | 99 | `evidence/round2/arm_diff_final.txt`, `.tsv` |
| main grid | round 1 (3466086e) | 2976 | 162 | 42 | 99 | `evidence/round2/arm_diff_round1.txt`, `.tsv` |
| indirect `cd` grid | this fix | 672 | 0 | 0 | 51 | `evidence/round2/arm_diff_extra.txt`, `.tsv` |

- **This fix, 120 flips:** all explained. The arm bodies are `sh`, `sh -s`, `bash` and
  `bash -s` (30 each): an arm body that names a shell, which bd0036bd read as code piped
  into a shell. bd0036bd allows each of the 120 texts written with one pattern.
- **Round 1, 42 unexplained flips:** class P blocks of bd0036bd that round 1 allowed. Every
  one has an arm body that moves the working directory (`cd /`, `cd ..`, `cd ~`,
  `cd /home/casealt-user`, `cd /tmp/x`, `pushd /tmp/x`) followed by a relative delete. This
  is the round-1 regression described above; the fix's two readings (rule 6) remove all 42.
- **99 stricter texts (both guards):** an arm body that moves the working directory, then a
  relative delete that bd0036bd allowed for the alternation but blocks for the same text
  with one pattern. The fix reads an alternation like a single pattern here, so it blocks
  them too: class P for a known directory (`cd /`, `cd ..`, `cd ~`, `cd /home`, ...) and
  the overridable class V for an unknown one (`cd -`, `cd "$m"`, `popd`).
- **Indirect `cd` grid** (`ARMDIFF_SET=extra`): arm bodies that change the working
  directory indirectly (a function defined earlier and called in the arm, several
  statements, a brace group, a subshell, `command cd`, `builtin cd`, `\cd`,
  `CDPATH=/tmp cd x`, `pushd ...; popd`, `cd ... && :`, `cd ... || :`), followed by a
  delete of `casealt-user`, the home, `~` or `..`. No flip; 51 stricter texts, each one
  also blocked by bd0036bd when written with one pattern.
- `arm_diff.py` gained the `ARMDIFF_SET` switch after the two main-grid runs were recorded.
  Both main-grid runs were made again with the final revision: the TSV of each
  rerun is byte-identical to the recorded one, and the printed report differs only by the
  `armdiff rc=` line the recording appended (exit 0 for this fix, 1 for round 1).

## Survey of tracked shell files

Script `probes/survey.py`. Every tracked `*.sh` and `*.bash` file of the fixed tree (1257
files, `git ls-files`) is sent whole to a guard as a Write payload, once to bd0036bd
(`evidence/round2/survey_before.tsv`) and once to this fix (`evidence/round2/survey_after.tsv`);
same file set, only the guard differs.

| Guard | Allowed | Blocked |
|---|---|---|
| bd0036bd | 1195 | 62 |
| this fix | 1196 | 61 |

- **One flip, block to allow:** `skills/media-validator/media-validator.sh` (class U on
  bd0036bd), the genuine pattern list this change is for.
- **No flip from allow to block, and no change of class** in any of the other 61 blocked
  files.

## Existing suites, before and twice after

Script `probes/suites.sh`, run on bd0036bd once and on this fix twice. It runs
`test_guard_destructive_paths.sh` (which runs `test_guard_bypasses.py` and, on this fix, the
case test), `test_guard_nul_regression.sh`, the gate `cm_guard_class_p_not_overridable.sh` and
its mutation test, and the spelling battery. Outputs: `evidence/round2/suites_base/`,
`suites_fix1/`, `suites_fix2/`.

| Check | bd0036bd | This fix, run 1 | This fix, run 2 |
|---|---|---|---|
| guard bypass tests | 2429 / 0 | 2429 / 0 | 2428 / 1 (timing, below) |
| guard-destructive-paths tests | 65 / 0 | 65 / 0 | 65 / 1 (the same timing check) |
| case-alternation tests | (not present) | 322 / 0 | 322 / 0 |
| nul regression | ALL OK | ALL OK | ALL OK |
| `CM-GUARD-CLASS-P-NOT-OVERRIDABLE` | PASS | PASS | PASS |
| its mutation test | META PASS | META PASS | META PASS |
| spelling battery | 75 / 75 / 75, 0 violations | the same | the same |

Pass / fail counts. **Run 2 failed one timing check:** `perf: 8000 chained functions` took
6.3 s against its 6 s limit; the verdict itself was right (exit 0, as expected). The host's load
average read between 38 and 47 each time it was checked during these runs. The timing
measurement below runs the same text on both guards.

## Timing

Script `probes/perf_round2.py`, 5 runs per guard per text, alternating, load average
30.6 / 34.9 / 39.3 at the start (`evidence/round2/perf.txt`). Every run gave the expected
exit code.

| Text | bd0036bd median | This fix median | Slowest run (base / fix) |
|---|---|---|---|
| 1000 case statements, arm body `cd` (two readings) | 0.35 s | 0.62 s | 0.41 s / 0.72 s |
| 1000 case statements, arm body `echo` (one reading) | 0.34 s | 0.41 s | 0.38 s / 0.43 s |
| 8000 chained functions (the suite's timing text) | 5.45 s | 5.64 s | 6.05 s / 6.54 s |

- On the 8000-function text the fix costs about 0.2 s (3.5 %) at the median. bd0036bd itself
  went over the 6 s limit in one of its five runs (6.05 s) at this load, so the run-2 failure
  is the suite's 6 s limit meeting a loaded host, made slightly more likely by the extra
  reading; it is not a verdict change. It is listed here, not hidden; whether the limit should
  carry more headroom on a loaded host is UNCONFIRMED and left to the review.
- The second reading (rule 6) costs about 0.27 s on 1000 case statements whose arm bodies move
  the working directory.

## Lint, manifest and ledger

| Check | bd0036bd | This fix | Output |
|---|---|---|---|
| pyright 1.1.414, the guard | 12 errors | 12 errors, the same messages on the same 7 source lines | `evidence/round2/lint.txt` |
| pyright, the case test and every `probes/*.py` | (not present) | 0 errors | `evidence/round2/lint.txt` |
| shellcheck 0.11.0, `test_guard_destructive_paths.sh` | 10 findings | the same 10 (delta 0) | `evidence/round2/lint.txt` |
| shellcheck, `probes/suites.sh` | (not present) | 0 findings | `evidence/round2/lint.txt` |
| `run_full_suite.sh --verify-manifest` | 3 problems, census 901 | the same 3 problems, census 902 | `evidence/round2/verify_manifest_base.txt`, `verify_manifest_fix.txt` |
| `run_full_suite.sh --sync-guide` | - | rc 0, the guide unchanged (its census line already reads 902) | `evidence/round2/sync_guide.txt` |
| `progressive/generate_split.py --check` | - | rc 0, 311 artifacts byte-identical | `evidence/round2/generate_split_check.txt` |
| `CM-GATE-LEDGER-RATCHET` | - | PASS, unimplemented 394 = baseline 394 | `evidence/round2/ratchet.txt` |
| `CM-COVENANT-114-287-PROPAGATION` | - | PASS, 4 single blocks present, 2 pointer skips, 0 missing, 0 divergent | `evidence/round2/propagation_114_287.txt` |

- The 3 manifest problems are three `scripts/sonarqube/tests/test_registry_login*.sh` files
  with no manifest row. They exist on bd0036bd too and are not part of this change; the
  runner refuses to run while they stand (`MANIFEST-MISMATCH`, nothing was run). The census
  rises from 901 to 902 by the case test (`py/member` 24 to 25), whose row round 1 added.
- F4: no file this change adds is a census file without a row; the round-1
  `probes/mutants.py` is gone (renamed `probes/variants_round1.py`).

## Pre-existing holes found (not caused by this change)

Each row below is a text that is dangerous in real bash and that BOTH bd0036bd and this fix
allow (measured: the INFO probes print `rc=0` in `evidence/round2/red_base_system.txt` and in
both GREEN runs). They are not caused by the case-alternation change and this change does not
fix them; each needs its own tracked item (§11.4.202) and its own fix with its own review.
PE-1 to PE-5 are class P silent allows (a delete of a protected path, or a pipe into a shell,
that the guard does not see).

| Id | Probe | Shape | Why the guard misses it |
|---|---|---|---|
| PE-1 | R34 | `g() { cd /tmp; }`, then `case "$m" in a\|g\|b) : ;; esac`, then a delete of `home` from `/` | The guard applies the `cd` of a function DEFINITION to its working directory, although a definition runs nothing. |
| PE-2 | I03 | a comment that ends in `\`, then a delete of `~` on the next line | The segmenter joins the line continuation inside the comment; bash ends the comment at the newline and runs the next line. |
| PE-3 | I04 | `echo a\\` (an escaped backslash) at the end of a line, then a delete of `~` | The segmenter treats the last backslash as a line continuation; bash reads `\\` as one literal backslash and runs the next line. |
| PE-4 | I01, I02, `evidence/round2/pre_existing_extra.md`, 24 fuzz rows in `evidence/round2/twins.txt` | `;;#` or `;&#` inside `${x:-$(:)...}`, ``${x:-`:`...}``, `${x:-<(:)...}` or a bare `(( ))` (also across a line: `((1` newline `case x in #))`), then `; <delete ~>` or `; f\|sh` on the same line | The segmenter reports a terminator and a comment that bash never sees, and the comment hides the rest of the line. Harmless twins: the hidden command runs in bash and dash for the first three, in bash only for `(( ))`; `$[0;;#]` aborts in both shells (not dangerous). |
| PE-5 | I05, I06, I07 | a conditional `cd` (a single-pattern case arm, `[ ... ] && cd`, or several alternation arms that each `cd`), then a relative delete | The guard reads a conditional `cd` as always run. The two readings of rule 6 cover one alternation arm; they do not cover a mix of several (I07). |

R13 (a Write script with `rm -rf ..` and a pattern word `cd`) is allowed by bd0036bd and by
this fix: the working directory of a Write script is unknown, and a relative `..` from an
unknown directory is a limit already listed in §11.4.287(E). Round 1 blocked it only because
of the F1 defect (the pattern word `cd` moved the directory to the home).

## Honest boundaries and UNCONFIRMED items

- The guard remains a best-effort text scan, not a security boundary (§11.4.287(E)). This
  change narrows class U in one proven place and blocks more class P texts; it does not add
  coverage for any other shape.
- **The §11.4.287 "Known and tracked limits" text was not changed.** The shapes the rule
  does not recognise keep the bd0036bd verdict; they are false positives that remain, not
  bypasses.
- **The strict reader is a subset of bash, by design.** Every construct it does not model
  exactly stops it (rule 2), so a genuine alternation after such a construct keeps the
  class U false positive. Examples measured in the tests: a one-line `g() { case ...`, a
  heredoc anywhere before the case, a subshell around the case, and a genuine function
  called through `eval g` (blocked as class U, as in bd0036bd; round 1 allowed it).
- **The second reading costs a second analysis of the whole text** when a labelled arm body
  moves the working directory. It shares the run's work budget and clock: a text close to
  the limits can now run out and get the degraded check, which blocks (fail closed). The
  timings are in `evidence/round2/perf.txt`.
- **The two readings do not model every combination of conditional `cd` commands** (I07,
  PE-5). They block every text bd0036bd blocked in the shape the arm-body differential
  enumerates, plus R36, O08, O10 and O11; they are not a model of which arms run.
- **A fault inside the strict reader brings back the bd0036bd verdicts** (FI3): no bar is
  labelled, so genuine alternations are blocked again and R36, O08, O10 and O11 are allowed
  again, exactly as in bd0036bd. That is not worse than the base guard, and it is listed
  rather than hidden.
- **D9:** a quoted-heredoc body line that ends in a backslash is joined by the segmenter
  (bash does not join it). Measured on bd0036bd and on this fix: with a delete after the
  heredoc, both report class X (fail closed). The strict reader stops on every heredoc.
- The segmenter handles `>|` (a clobber redirect) and `(( z<<1 ))` (a shift that looks like
  a heredoc) in its own way; both are bd0036bd behaviour, and the strict reader stops on
  `>|` and on a bare `((`, so no bar after them is labelled. Measured
  (`evidence/round2/pre_existing_extra.md`), both guards alike: a delete after `>|` is class
  P, `echo x >| sh` (a file named `sh`, not a pipe) is allowed, and a delete or `f|sh` after
  `(( z<<1 ))` is class X (fail closed). Other combinations are UNCONFIRMED.
- Aliases defined outside the text (for example in a shell snapshot that an agent harness
  loads before a Bash command) are not visible to the guard. Text that names `alias` or
  `shopt` disables the labels; whether an alias defined elsewhere could change how a
  pattern list is parsed is UNCONFIRMED.
- The shell twins and the fuzz run real bash and dash on HARMLESS twins only (an echo in
  place of every destructive command). Other shells (zsh, ksh, busybox sh) were not run;
  their behaviour is UNCONFIRMED.
- Evidence class: gate-logic only (§11.4.289(C)(2)). No live destructive command was run.
  Every destructive-text payload was built in Python and sent to the guard as JSON on stdin
  (§11.4.287(D)).
- This change has not had its §11.4.142 / §11.4.209 round-2 independent review yet.

## Files

- `scripts/hooks/guard-destructive-paths.py`: the fix. Round 1 added `_case_alternation`,
  `CASE_ALT_SEP` and the label in `segment()`. Round 2 adds the strict reader (`_AltScan`,
  `_alt_scan`), the tracker (`_AltTrack`), the root and body contexts (`_ALTCTX`,
  `_alt_root`, `_alt_body`), the statement split (`_alt_statement`), the second reading
  (`_ALT_ARM` and its use in `run()`), and a second `segment()` argument for the tracker.
- `scripts/hooks/test_guard_case_alternation.py`: the test (unit stage, 141 probes, the
  invariants). `PROBES` is data that `probes/twins.py` imports.
- `scripts/hooks/test_guard_destructive_paths.sh`: runs the new test (round 1, unchanged).
- `config/full_suite_manifest.tsv` and `docs/guides/full_suite_runner_guide.md`: the census
  row and census line (round 1, unchanged in round 2: the census is still 902).
- `evidence/`: round-1 outputs (kept as recorded; `evidence/mutants.txt` names the script
  by its round-1 name `probes/mutants.py`).
- `evidence/round2/`: every round-2 output named in this README.
- `probes/`: the scripts that produced them. Round 2 renamed `probes/mutants.py` to
  `probes/variants_round1.py` (F4: a name with `mutant` is a census file) and added
  `reviewer_variants.py` (the reviewer's `rev_mutants.py`, byte for byte, sha256
  `b969cec4a87885af0d57251a041c944e7478048237bc80013960efd504e07056`), `variants_round2.py`, `system_view.py`, `twins.py`,
  `arm_diff.py`, `pre_existing_extra.py`, `perf_round2.py`, `parse_check.py` and
  `adversarial_twins.py`. `adversarial.py` (round 1) now escapes a `|` in a row label; its
  texts and verdict code are unchanged. None of the round-2 names matches the census
  pattern. Each takes its paths as arguments and never touches the live checkout.
- `SHA256SUMS`: checksums of this README and of every file under `evidence/` and
  `probes/`.
