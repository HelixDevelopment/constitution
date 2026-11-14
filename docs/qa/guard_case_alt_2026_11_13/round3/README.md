# Guard fix, round 3: the input of a compound command reaches every statement in it (2026-11-13)

| Field | Value |
|---|---|
| Revision | 2 |
| Created | 2026-11-13 |
| Last modified | 2026-11-14 |
| Status | PROVISIONAL (gate-logic evidence only; the round-3 independent review is pending) |
| Roadmap item | CON-PENDING-GUARD-CASEALT |
| Anchor | §11.4.287 (destructive-path safeguard), classes P and U |
| Base commit | bd0036bd (before the vehicle) |
| Round 2 head | da3ac484, independent review NO-GO (C1 critical; M1, M2 minor; N1 nit; I1 info) |
| Round 3 commits | bc47965c (C1, M2, N1, I1; revision 1 of this file), then the M1 commit (bypass suite only; revision 2) |
| Evidence class | gate-logic (§11.4.289(C)(2)): it shows how the guard decides on given text, not that any script is safe |
| Parent document | [../README.md](../README.md) (rounds 1 and 2) |

## Contents

- [Findings and what round 3 does](#findings-and-what-round-3-does)
- [The rule](#the-rule)
- [Class inventory of input routes](#class-inventory-of-input-routes)
- [RED and GREEN](#red-and-green)
- [The reviewer's sets A and B](#the-reviewers-sets-a-and-b)
- [Verdicts that change against bd0036bd](#verdicts-that-change-against-bd0036bd)
- [Mutants](#mutants)
- [Shell twins of every probe](#shell-twins-of-every-probe)
- [Survey of tracked shell files](#survey-of-tracked-shell-files)
- [Existing suites and gates](#existing-suites-and-gates)
- [M1: CPU time instead of wall clock](#m1-cpu-time-instead-of-wall-clock)
- [Pre-existing items and false positives (I1)](#pre-existing-items-and-false-positives-i1)
- [Changed code](#changed-code)
- [Honest boundaries and UNCONFIRMED items](#honest-boundaries-and-unconfirmed-items)
- [Files](#files)

## Findings and what round 3 does

Round 2 (da3ac484) was reviewed NO-GO. Round 3 is a structural round by a fresh fixer: it
replaces the per-shape handling of piped input by one rule over the compound structure.

| Finding | Severity / layer | What round 3 does | Evidence |
|---|---|---|---|
| C1: a pipe, `\|&`, here-string or `<` into a case is lost for the arm body after the last alternation pattern (set A); a compound command fed by a pipe or here-string loses that input for its inner statements (set B, PE-6) | critical / source-defect | One rule (see [The rule](#the-rule)): every statement in a compound gets the compound's input unless it redirects its own to something that is not the standard input; the same rule gives an unlabelled pattern bar's body the case's input. RV08 (treating the bar as a pipe) is not used. The rule was checked against a control-needled inventory of input routes, which found and fixed PE-7 to PE-9, PE-13 to PE-15, PE-20 and PE-21 on the way (PE-20, a `< /dev/stdin` after the pipe, was found by this fixer in its own rule after the first full evidence run; see [PE-20](#pe-20-a-path-that-names-the-standard-input)) | sets A and B blocked with the reviewer's own probe scripts (`rv_sets_fix10.tsv`); every set A/B probe is a RED-then-GREEN check (A01 to A15, B01 to B06c), negative controls with nothing piped (N01 to N05, N34, N35, N38 and others) pass |
| M1: the 8000-function perf check compares wall-clock time with 6 s | minor / test-instrumentation | Changed in a SEPARATE commit (the second of this round), for the whole class: all 47 timed texts of the bypass suite (39 groups, found by an `ast` census) compare the guard's CPU time with their limit; the wall-clock timeout stays only as the hang net. Limits come from a measured basis by a rule written before the measurement: 39 kept, 8 raised to twice the measured CPU maximum | [M1](#m1-cpu-time-instead-of-wall-clock); `out/m1/` |
| M2: mutant RV02 survives | minor / test-instrumentation | Killed by a new unit check that defines one body text before and after a state risk and asserts that the body is in both sets and is not labelled (round-3 unit stage). At the verdict level no difference was found: the system stage alone (C14 included, which runs this shape) passes on RV02. The reason: the twin's second definition is itself read at top level after the risk with labels off, so every verdict an unlabelled call reading could add is already added there (PE-1). Verdict-level equivalence stays UNCONFIRMED in general | mutant table, RV02; `out/variants_rv02_system/` |
| N1: the RV01, RV06, RV11 checks are redundant | nit / process-doc | Kept and documented in the code as defensive, with the reason (§11.4.124); RV06's `h_pipe` is still reachable only in shapes no probe reaches. While checking the survivors, RV12 (case-sensitive risk-text check), which the round-2 review called "equivalent in effect", was found NOT equivalent: the strict reader does not mark a `for` loop variable as a state risk, so `for BASH_COMPAT in 31; do :; done` before an alternation is caught only by the lower-cased text check. A new unit check kills RV12; the `for` route gap itself is tracked as PE-19 | comments in `_AltTrack.ok`, `_alt_statement`, the `h_pipe` line; mutant table; `out/risk_names.txt` |
| I1: PE-7, PE-8, the Y06 false positive | info / pre-existing | PE-7 and PE-8 are the same class as C1 and are fixed by the same rule (C10 to C15, B36, B37); Y06 is kept and tracked (I08). Further pre-existing holes found are listed | [Pre-existing items](#pre-existing-items-and-false-positives-i1) |

## The rule

Bash gives every statement inside a compound command (`{ }`, `( )`, `if`, `while`, `until`,
`for`, `select`, `case` with every arm, and a function body when the function is called) the
standard input of the compound, unless the statement redirects its own. Round 2 handled the
input of a statement only through the statement's own pipe, so input that reached a compound
from outside was lost for every statement after the first, and for the arm body after the
last alternation pattern (C1, the reviewer's set A). Round 3 replaces the per-shape handling
by ONE reading of the compound structure:

1. `_stdin_frames(segs)` reads the statement list once and returns every compound as a frame:
   its kind, the statement that opens it, the statement that closes it, whether it is the
   first thing its statement opens before any command word (`lead`, so a pipe into that
   statement feeds it), whether it is a function body (`fdef`), the input redirection after
   its closer (`} <<< S`, `esac < <(P)`, `done <&3`; a closer `< path` is no input of its own,
   see step 2), and the separator before the opening statement. A case clause starts with
   its pattern (`b)`, `(b)`, `x|y)`), which is skipped; `(a|` at a clause start is a pattern
   list, never a subshell; `((` is arithmetic; an array `a=(` is kept balanced and opens
   nothing a command runs in. A statement that ends in a closer with any input redirection
   (`sh ) <<< S`, `sh ) < path`) is cut there, so the redirection belongs to the compound.
2. `stdin_of(k, ...)` gives statement k its input, in this order:
   the statement's own last input redirection (`_input_redir(..., paths=False)`: the last one
   wins; `<&0` changes nothing; `<&-` gives nothing readable; a here-string or heredoc is its
   literal; `<&N` and `< <(P)` are read like a pipe; a `< path` or `<> path` is skipped, PE-20:
   a path may name the standard input itself, `/dev/stdin`, `/dev/fd/0`, `/proc/self/fd/0` or a
   symlink to one, and the text cannot rule that out, so the statement keeps the input it would
   have without the path); then, for a statement that is itself a pipeline element, a function
   body defined there gives nothing (`P | g() { sh; }` runs nothing) and a compound it opens
   with a closer redirection takes that redirection; otherwise the statement keeps its own
   pipe reading. The same "a path is transparent" reading holds for a closer's `< path`
   (step 1). It fails closed: `lit | sh < missing-file` is class P (rows F01 to F10;
   bd0036bd and da3ac484 already blocked F02 to F05 and F10 as class P and F08 as class U, and allowed F01, F06, F07 and F09 (`out/case_red7_base.txt`, `out/case_red7_r2.txt`)). The producer side (step 6) and the writer of a `>( )` (step 5) keep "a file
   is unknown".
3. `enclosing(chain)` walks the compounds around the statement from the innermost out: a
   function body stops the walk (it runs at the call, with the caller's input); a closer
   redirection is the input; a compound opened first in a pipeline element is fed by that pipe
   (`P | { ...; }`, `P | case ... esac`, `P | while ...; done`); at the outside, the input of the
   function call, `eval`, `sh -c` or `$( )` this text runs in.
4. An unlabelled bar inside a case followed by `word) body` (labels off after a state risk, or
   a paren pattern list `(a|b)` that the strict reader never labels) is a pattern bar or a
   syntax error, never a pipe. Its body, and every compound the body opens, reads the case's
   input when the case has one; when the case has none, the pipe reading of the bar is kept,
   so the result fails closed as class U (`maybe_arm`, `armbar`).
5. A `$( )`, backtick or `<( )` body reads the input of the statement it is in. A `>( )` body
   reads what its writer writes (`writer_desc`): `tee` and `cat` write what they READ, which is
   their own last input redirection when they have one (it beats the pipe, as in bash:
   `P | tee >(sh) <<E` writes the heredoc), else their pipe; a `cat` with a file operand writes
   that file (unknown); `echo` and `printf` write their literal; anything else is unknown
   (class U).
6. The producer side uses the same "last input redirection wins" reading: `cat` passes on its
   last input redirection (a here-string is its literal, PE-13; a heredoc is read with the
   heredoc; a later file, `< <(P)` or `<&N` is unknown); with a file operand other than `-` it
   writes that file (unknown). An unquoted `<` is an operator with or without a space
   (`cat<<<S`, `sh<file`, PE-14); digits before it name a descriptor only as a word of their
   own (`2<x`), so `a2<x`, `2>&1<x` and `$1<x` redirect standard input. A `<>` or `<&` written
   as its own word (`sh 3<> file`, `sh <& 0`) is an operator too, and its target is no operand
   of the command (PE-21: bd0036bd read `file` and `0` as script operands of `sh`, so the piped
   literal was never read); `<<` and `<<-` stay with the heredoc reader.
7. A heredoc's body is analysed where the heredoc is read (the heredoc pass), so every route a
   heredoc takes to a shell must be visible there (PE-15): besides the owner, a later pipeline
   stage and a called function, the pass now also finds a shell in a substitution body
   (`subst_shell`): any `$( )`, backtick, `<( )` or `>( )` of a later stage, of a statement
   inside a compound the heredoc feeds, or of a called function (they read that statement's
   input), nested bodies too, and the owner's own `>( )` (it reads what the owner writes; the
   owner's `$( )` and `<( )` read the outer input). Past the nesting limit (more than 40 levels)
   the body is analysed (fail closed).

The input then decides the class exactly as before: a literal producer is read (class P when
it carries a protected delete, not overridable), an unreadable one is class U (overridable).
The same rule covers PE-6 (a compound fed by a pipe or here-string, with or without an
alternation), PE-7 (an unlabelled arm reads the case's input and its cwd effect is read both
ways) and PE-8 (the arm's `xargs rm -rf` reads the case's literal input: class P).

### PE-20: a path that names the standard input

The first full evidence run of this rule (guard `fix9`) read a statement's own `< path` as
"nothing readable", the reading round 2 also had. A probe written after that run showed the
hole: `lit | sh < /dev/stdin` runs the literal in bash (the path names the pipe), and `fix9`
allowed it, as it allowed every compound shape with a `< /dev/stdin` closer or body statement.
bd0036bd and da3ac484 already allowed the compound shapes (pre-existing); the plain shapes
`lit | sh < /dev/stdin` and `/dev/fd/0` were blocked by bd0036bd and allowed by `fix9`, so
`fix9` would have made them worse. The final guard (`fix10`) reads a consumer's own path as
transparent (step 2), which no text check can get wrong in the unsafe direction, at the cost of
blocking `lit | sh < real-file` (the F rows). Probe `probes/probe_devstdin.py`
(`out/probe_devstdin_fix10.txt`) runs each shape's harmless twin through bash and dash and
compares: 108 rows: 18 shapes (`sh`, `bash -s`, a here-string or heredoc with a path after or before it, `<>`, `xargs`, a brace group, subshell, while loop, if and case closer, a case arm and an alternation arm, a function body, a `$( )`) times six paths (`/dev/stdin`, `/dev/fd/0`, `/proc/self/fd/0`, a symlink to `/dev/stdin`, `/dev/fd/3`, a missing file); the controls pass in both shells (`out/probe_devstdin_fix10.txt`, first lines). The twin ran the literal in 60 rows. bd0036bd allows 36 of those 60, round 2 40, the first evidence run `fix9` 48, the final guard none (`out/probe_devstdin_score_fix10.txt`, which lists the missed shapes per guard). The final guard blocks every one of the 108 rows: the 60, the 4 `<>` rows whose twin timed out, and the 44 rows whose twin did not run the literal (36 rows with the unopened descriptor `/dev/fd/3` or the missing file, and the 8 rows of the two shapes that put a here-string and a path on one statement): the fail-closed cost of PE-20, the F row of the false-positive table below.

## Class inventory of input routes

The reviewer asked for a control-needled class inventory of input routes before the rule. There
are two, both with the same oracle: each cell is a template; the guard gets it filled with a
destructive payload (assembled in Python, sent as JSON on stdin, never run), and the TWIN gets the
same template filled with harmless text (`echo PIPE_RAN`, `xargs echo XARGS_GOT`) and is run by
real bash (and dash where the syntax exists) in a sandbox. If bash runs the piped code, the guard
must block the cell (class P for a literal producer, U for an unreadable one); if bash does not,
a block is a false positive. `score.py` joins the two. One exception (PE-20): a cell with
expectation F is a pipe followed by `< missing-file`; its twin shows bash does not run the
literal only because the file is missing, while the text cannot tell that path from a name of
the standard input. The guard blocks those cells by design; `score.py` counts them apart, never
as agreement and never hidden.

The shapes: brace groups, subshells, `if` in every position, `while`, `until`, `for`,
arithmetic `for`, `select`, single and alternation case arms in every layout, fall-through `;&`
and `;;&`, nested compounds, `!`, `time`, a compound at the start of a case clause. The routes:
pipe, pipe over a newline, `|&`, a pipe from a function, here-string, heredoc, `cat <<E |`,
`< <(literal)`, `< <(function)`, `< file`, nothing, and (PE-20) `L | C < /dev/stdin`,
`C < /dev/stdin` with nothing piped, `L | C < missing-file`. The single cells: function bodies,
nested functions, `eval`, `bash -c`, `$( )`, backticks, `<( )`, `>( )`, `xargs`, a closer's or a
body statement's own path over the pipe (a missing file and `/dev/stdin`), `3<>` and `<& 0` as
their own words (PE-21), statements after the compound closes, a function defined in a pipeline
stage, arrays.

**Consumer side** (`probes/inventory.py`, 730 cells): 46 compound shapes × 14 routes (675 grid cells, the heredoc-pipe route left out for multi-line shapes and `bash -s` added for the plain pipe), plus 55 single cells.

Control needles of the oracle: the twin of `direct.pipe` (`L | sh`) is `ran` in bash and `ran` in dash (positive control); bash runs 519 of the 730 twins, does not run 211, and 0 timed out (each twin runs in its own process group, killed on a timeout); all 138 grid cells of the routes `none`, `file` and `C < /dev/stdin` with nothing piped are `no` in bash (negative controls). PE-20: of the 46 grid cells `L | C < /dev/stdin`, bash runs 44 (the path names the pipe); of the 46 grid cells `L | C < /tmp/r3_no_such_file`, bash runs none (46 `no`): these and the single cells with expectation F (53 cells in all) are blocked by design and counted apart.

| Guard | cells | agree with bash | MISSED (silent allow) | false positive | fail-closed (F) | blocked with another class |
|---|---|---|---|---|---|---|
| bd0036bd | 730 | 363 | 331 | 22 | 14 | 48 |
| da3ac484 (round 2) | 730 | 338 | 380 | 4 | 8 | 11 |
| round 3, first evidence run (`fix9`) | 730 | 659 | 51 | 18 | 2 | 2 |
| round 3, this commit | 730 | 657 | 0 | 20 | 53 | 0 |

How to read the columns: a cell agrees when the guard blocks it and bash runs the piped code, or the guard allows it and bash does not run it. A cell with expectation F that a guard
ALLOWS is counted as agreeing (bash did not run the literal, because the file is missing); the column
"fail-closed (F)" counts the F cells a guard BLOCKS. The last column is a part of the agreeing cells
(blocked where bash runs the code, but with another class than expected). So agree + missed + false
positive + fail-closed = 730 for every row (final guard: 657 + 0 + 20 + 53).
Of the 46 grid cells `L | C < /dev/stdin`, the two bash does not run are `neg_bang` and `time_brace`
(a syntax error in bash and dash, see the false positives).

The earlier rows of this table, on the 583 cells before PE-20 (`out/score_fix9.txt`):
bd0036bd 272 agree, 292 missed, 19 false positives, 40 another class; da3ac484 241, 335, 7, 9;
`fix9` 567, 0, 16, 0. `fix9` missed nothing there because none of the 583 cells had a path that
names the standard input: the inventory, not only the rule, had the gap (§11.4.118).

**Producer side** (`probes/producers.py`, 189 cells), added after the consumer inventory showed
that it never varied the producer: 23 producers (`echo`, `printf`, `cat` with a here-string in
every spelling, a heredoc, mixed redirections where the last one wins, `cat` with a file operand,
`cat < <(P)`, `tee <<<`, `( cat ) <<<`, `{ cat; } <<<`, `P | cat`, harmless controls) × 8
consumers (`sh`, `bash -s`, `{ :; sh; }`, a case alternation arm, `tee >(sh)`, `echo "$(sh)"`,
a backtick, `cat <(sh)`), plus 5 `xargs` cells. This inventory found PE-13 and PE-14, and PE-15
once the `$( )`, backtick and `<( )` consumers were added.

Control needles of the producer-side oracle: bash runs 156 of the 189 twins and does not run 33 (the producers
that pass no readable literal and the harmless controls); the two harmless producers (`cat <<< 'echo hi'`, and
a heredoc that beats an earlier literal here-string) are allowed by round 3 in every consumer (bd0036bd and
da3ac484 block their case-alternation cell as class U: the 2 false positives below).

| Guard | cells | agree with bash | MISSED (silent allow) | false positive | blocked with another class |
|---|---|---|---|---|---|
| bd0036bd | 189 | 31 | 129 | 2 | 27 |
| da3ac484 | 189 | 31 | 132 | 2 | 24 |
| round 3 before PE-13 (`fix_precat`) * | 189 | 46 | 100 | 0 | 43 |
| round 3 before PE-15 (`fix8`) * | 189 | 136 | 12 | 0 | 41 |
| round 3, first evidence run (`fix9`) | 189 | 148 | 0 | 0 | 41 |
| round 3, this commit | 189 | 148 | 0 | 0 | 41 |

Rows without a star: `out/producers_score_fix10.txt` (this run, `probes/batch9.sh`). Rows with a star: the
earlier run on the same 189 cells, `out/producers_score_fix9.txt` (its bd0036bd, da3ac484 and `fix9` rows are
the same numbers). PE-20 and PE-21 change nothing on the producer side (`fix9` and the final guard agree on
every cell). As above, "agree" includes the cells blocked with another class.

The 41 cells blocked with another class are all class U or V where class P would be right: a literal that
reaches the shell through a SECOND reader (`cat < <(P)`, `tee <<< S`, `( cat ) <<< S`, `{ cat; } <<< S`,
`P | cat`, each into the 8 consumers) is class U, and a heredoc read by `cat` and passed to `xargs` is class V.
On bd0036bd 27 of these 41 cells were allowed and 14 were class U or V; round 3 blocks all 41 (fail closed), but
class U and V can be lifted by an allow marker, class P cannot. This is tracked as PE-18 (see
[Pre-existing items](#pre-existing-items-and-false-positives-i1)); the marker cases are measured in
`out/probe_extra.txt` (rows `pe18_*`).

The score files list every cell that disagrees (`out/score_fix10.txt`,
`out/producers_score_fix10.txt`); the false positives are explained in
[Pre-existing items](#pre-existing-items-and-false-positives-i1).

## RED and GREEN

Every round-3 probe is a check in `scripts/hooks/test_guard_case_alternation.py` (ids `A01` to
`A15` for the reviewer's set A, `B01` to `B93` and `C10` to `C15` for the input routes, PE-7 to
PE-9, PE-13 to PE-15, PE-20 and PE-21, `N01` to `N44` for negative controls, `F01` to `F10` for the
PE-20 rows that are blocked by design (each was an `N` row in the first evidence run, and its
label names that row: F01 was N06), `I01` to `I16` for INFO probes that print their verdict and
never fail). The test runs against any guard copy (`GUARD=<path>`); the RED runs use its system
stage only (`CASEALT_STAGE=system`), because the unit stage calls round-3 functions that older
guards do not have.

Runs (`probes/batch10.sh`, outputs `out/case_red7_<guard>.txt` and `out/case_green11.txt`, table
`out/red_table7.tsv` made by `probes/red_table5.py`, family counts by `probes/frag_red.py`; the
first full run of the same steps, before N39 to N44 were added, is `probes/batch9.sh`,
`out/batch9.load`):

| Guard | sha256 (first 12) | case test output | whole test: pass / fail | round-3 cells that FAIL (of 306) |
|---|---|---|---|---|
| bd0036bd (`g/base.py`) | `80a6840e5df8` | `out/case_red7_base.txt` | 352 / 276 | 225 |
| da3ac484, round 2 (`g/r2.py`) | `f4cabf216e84` | `out/case_red7_r2.txt` | 393 / 235 | 235 |
| round 3 before PE-13/14 (`g/fix_precat.py`) | `f45d0fca06f6` | `out/case_red7_fix_precat.txt` | 531 / 97 | 97 |
| round 3 before PE-15 (`g/fix8.py`) | `138ccae6a71a` | `out/case_red7_fix8.txt` | 550 / 78 | 78 |
| round 3 before PE-20/21, the first full evidence run (`g/fix9.py`) | `df06910a8a46` | `out/case_red7_fix9.txt` | 578 / 50 | 50 |
| round 3, this commit (`scripts/hooks/guard-destructive-paths.py`) | `e3d8feb042a1` | `out/case_green11.txt` (unit stage pass, then the system stage) | 628 / 0 | 0 |

The RED runs are the system stage only (`CASEALT_STAGE=system`); every row's pass and fail counts add up to
the same 628 checks (the unit stage reports its own pass line and is not in that count). The case test file is
`abeb7fe66adb...` in every run: the file `8a643338f05c...` of batch9 plus N39 to N44 (the sha256 before and
after, and the guards' sha256, are the first lines of `out/batch10.load`; `out/test_case_n39_diff.txt` is the
diff, one hunk of 14 added lines and no removed line). Load average during these runs: 42.17 to 48.96
(`out/batch10.load`). The first full run of the same steps on the earlier test file (616 checks; base 350 / 266,
round 2 391 / 225, the round-3 guard 616 / 0) is `out/batch9.load`.

The GREEN run is the full test from the repository root (unit stage, then system stage; the unit
stage runs first and the system stage runs only after it passes, so `pass=` counts the
system-stage checks and the media-validator file check). The table's control needle: a run
whose output holds neither a FAIL line nor the test's final summary line is printed BLIND, never
read as a pass; no run was BLIND.

The round-3 probe/tool cells:

| Family | Cells | RED on base or r2 | not RED on either | GREEN now |
|---|---|---|---|---|
| A (set A, C1) | 30 | 30 | 0 | 30 |
| B (input routes, PE-6, PE-8, PE-9, PE-13 to PE-15, PE-20, PE-21) | 186 | 172 | 14 | 186 |
| C10 to C15 (PE-7) | 8 | 7 | 1 | 8 |
| N (negative controls, rc 0 wanted) | 62 | 22 | 40 | 62 |
| F (fail-closed by design, PE-20: blocked, class P wanted) | 20 | 10 | 10 | 20 |
| I (INFO) | 20 | n/a | n/a | n/a (printed) |

Of the 306 non-INFO cells, 225 FAIL on base, 235 FAIL on r2; 219 FAIL on all of base, r2.

RED on none of base, r2 (65): B31/Bash, B31/Write, B35/Bash, B35/Write, B42/Bash, B42/Write, B79/Bash, B79/Write, B80/Bash, B80/Write, B81/Bash, B81/Write, B82/Bash, B82/Write, C12/Bash, N03/Bash, N03/Write, N04/Bash, N04/Write, N05/Bash, N05/Write, F02/Bash, F02/Write, N09/Bash, N09/Write, N11/Bash, N11/Write, N12/Bash, N12/Write, N14/Bash, N14/Write, F03/Bash, F03/Write, F04/Bash, F04/Write, F05/Bash, F05/Write, N21/Bash, N21/Write, N23/Bash, N23/Write, N24/Bash, N24/Write, F10/Bash, F10/Write, N26/Bash, N27/Bash, N28/Bash, N29/Bash, N30/Bash, N31/Bash, N32/Bash, N32/Write, N33/Bash, N33/Write, N34/Bash, N34/Write, N35/Bash, N35/Write, N36/Bash, N36/Write, N37/Bash, N37/Write, N43/Bash, N43/Write.

The cells that are RED on neither are regression guards of the rule, kept on purpose (B31: `<&0`
keeps the pipe; B35: `sh 0<<< S`; B42: unknown here-string after a risk; C12: an arm `cd` away
from `/home`) and negative-control cells. Notable rows:

- A01, A02, A04, A05 (X01, X04, X16, X20) and B01 to B04 (X03, X17, X18, X19) pass on bd0036bd
  (class U) and FAIL on round 2: these are the round-1/2 regressions the reviewer reported (C1).
- N01, N02 and N38 FAIL only on bd0036bd (its over-block of an alternation case with nothing
  piped, fixed in round 1).
- N08, N10, N13 FAIL on bd0036bd and round 2 (over-blocks of the old pipe reading).
- N27 to N30 FAIL only on `fix_precat` and `fix8`: over-blocks that round 3 itself introduced
  (N30 as class P) and removed with PE-15 (the writer's own redirection beats the pipe). They are
  in the table so the history is visible.
- B79 to B82 (`lit | sh < /dev/stdin` and its spellings) pass on bd0036bd and round 2 and FAIL on
  `fix_precat`, `fix8` and `fix9`: the first round-3 rule read the own path as "nothing" and
  allowed them (PE-20); the final rule blocks them again. B83 to B91 (the compound and body
  shapes of the same path) FAIL on every guard before this commit.
- N39 to N44 (a literal piped into a compound whose closer has its own here-string, heredoc,
  `<&-` or `< <( )`; the statement right after the pipe opens the compound) were added after the
  final mutant run left R3M02 alive (its killing rows N15 and its kin had become F rows with
  PE-20, see [Mutants](#mutants)); `probes/apply_n39.py` adds them, `out/closer_redir_probe.txt`
  shows the verdicts that chose them. The brace and loop forms (N39 to N42, N44) FAIL on bd0036bd
  and round 2 (class P over-blocks: the closer's redirection, not the pipe, is the input in bash);
  the subshell form N43 passes on every guard and is there because R3M02 blocks it.
- B92 and B93 (PE-21) FAIL on every guard before this commit: bd0036bd, da3ac484 and `fix9` split
  `sh 3<> file` into the words `sh file` and `sh <& 0` into `sh 0` (`out/pe21_words.txt`, from
  `probes/pe21_words.py`), so the target was read as a script operand and the piped literal was
  never read as the script.
- The F rows were N rows (rc 0 wanted) in the first evidence run; their label names the old id.
  F02 to F05 and F10 pass on bd0036bd and round 2 (blocked as class P there too) and FAIL on the
  round-3 guards before PE-20 (`fix_precat` passes F10, which it read before PE-14 made `sh<file`
  a redirection). F01, F06, F07, F09 FAIL on every guard before this commit (allowed), F08 too
  (class U, not P).
- B77 FAILs on bd0036bd and round 2 and passes from `fix_precat` on: the writer of a `>( )`
  (`tee`) reads its own last input redirection before its pipe, and a file is unknown, so
  `lit | tee >(sh) < file` is class U, not class P (mutant R3M41 makes the writer fall back to
  the pipe on a file).
- B78 (43 nested `$( )`) is the fail-closed check of the nesting limit (mutant R3M48).

## The reviewer's sets A and B

The reviewer's own probe scripts (`probes/rv/explore1.py` to `explore5.py`, byte-identical to the review's
copies: sha256 in `probes/rv/SOURCE_SHA256`; the copies and the review's files were checked against it again
after the run) were run by `probes/batch9.sh`
through the small shim `probes/rv/glib.py` (it only points the scripts at the three guard copies) on bd0036bd,
da3ac484 and round 3; output `out/rv_sets_fix10.tsv` (146 rows; columns 2 onward equal the earlier
run on `fix9`, `out/rv_sets_fix9.tsv`), table `out/sets_table_fix10.md` made by `probes/sets_table.py` (rc 0: every
set row is present, blocked by round 3, and its Write row has the same verdicts). A verdict is `<exit>/<classes>`.

Every set A and set B row is blocked by round 3. Set A rows whose producer is a literal (X05, X22, X23, X23m, Y10,
Y17) are class P, so the allow marker of X23m does not lift them; rows whose producer is a function or variable
are class U (fail closed, overridable), the same class bd0036bd gave them. The single-pattern twins of set B
(`X03c` to `X25c`) were allowed by bd0036bd as well: they are PE-6 without any alternation, and the same rule
blocks them now.

| Set | Id | bd0036bd | da3ac484 | round 3 | Write row | What it is |
|---|---|---|---|---|---|---|
| A | X01 | `2/U` | `0/-` | `2/U` | same | pipe into case, arm body sh after alternation |
| A | X04 | `2/U` | `0/-` | `2/U` | same | pipe into case, arm body bash -s after alternation |
| A | X05 | `2/U` | `0/-` | `2/P` | same | lit echo pipe into case alternation arm sh |
| A | X16 | `2/U` | `0/-` | `2/U` | same | pipe continues to the next line, then case |
| A | X20 | `2/U` | `0/-` | `2/U` | same | \|& into case alternation |
| A | X22 | `2/U` | `0/-` | `2/P` | same | lit echo delete piped into case, 3 alternatives, sh in middle and body |
| A | X23 | `2/U` | `0/-` | `2/P` | same | lit echo delete piped into case alternation, arm bash |
| A | X23m | `0/U` | `0/-` | `2/P` | same | X23 with an allow marker (class P literal in the pipe source) |
| A | Y10 | `2/U` | `0/-` | `2/P` | same | unquoted ${x//a\|b/c} before a case alternation with arm sh, piped literal |
| A | Y17 | `2/U` | `0/-` | `2/P` | same | exec sh in arm after alternation, piped literal |
| B | X03 | `2/U` | `0/-` | `2/U` | same | pipe into case, multi-line arm body sh after alternation |
| B | X17 | `2/U` | `0/-` | `2/U` | same | second clause after ;; on same line |
| B | X18 | `2/U` | `0/-` | `2/U` | same | inside if/then, multi-line, piped |
| B | X19 | `2/U` | `0/-` | `2/U` | same | case in a while body fed by a pipe |
| B | X24 | `2/U` | `0/-` | `2/P` | same | function wrapping the piped case, called at top level |
| B | X25 | `2/U` | `0/-` | `2/P` | same | here-string into case, arm sh after alternation |
| B | X03c | `0/-` | `0/-` | `2/U` | same | multi-line single-pattern control for X03 |
| B | X17c | `0/-` | `0/-` | `2/U` | same | control single pattern second clause |
| B | X18c | `0/-` | `0/-` | `2/U` | same | if/then multi-line single-pattern control for X18 |
| B | X19c | `0/-` | `0/-` | `2/U` | same | while-read single-pattern control for X19 |
| B | X24c | `0/-` | `0/-` | `2/P` | same | control: single pattern in g |
| B | X25c | `0/-` | `0/-` | `2/P` | same | control single pattern |

Other rows of the same scripts (Bash) whose round-3 verdict differs from bd0036bd:

| Id | bd0036bd | da3ac484 | round 3 | What it is |
|---|---|---|---|---|
| X11 | `0/-` | `2/P` | `2/P` | arm body cd / && :, then relative delete home, cwd /home/casealt-user |
| X14 | `2/V` | `2/V` | `2/P` | lit /home piped into case alternation arm xargs delete |
| X15 | `0/V` | `0/V` | `2/P` | X14 + allow marker |
| X26 | `2/P,U` | `2/P` | `2/P` | heredoc into case (esac owner), arm sh after alternation |
| X27 | `2/P,U` | `2/P` | `2/P` | heredoc on the arm body itself |
| X28 | `2/P,U` | `2/P` | `2/P` | here-string on the arm body itself |
| X30 | `2/P,U` | `2/P` | `2/P` | process substitution feeding case |
| Y18 | `0/-` | `0/-` | `2/P` | first arm alternation, second arm sh single pattern, piped literal |
| Y19 | `2/U` | `2/U` | `2/P` | arm body sh after alternation inside { } group fed by a pipe |
| Y01 | `0/-` | `2/P` | `2/P` | pushd / in an alternation arm, then relative home |
| Y02 | `0/-` | `2/P` | `2/P` | cd / in a { } group in an alternation arm, then relative home |
| Y15 | `0/-` | `2/P` | `2/P` | cd ~/.. in an alternation arm, then relative user dir |
| Y13 | `0/-` | `2/P` | `2/P` | NUL-split target after an alternation arm cd / |
| Y04 | `0/-` | `2/P` | `2/P` | function with alternation arm cd /, called at top level, then relative home |
| Y05 | `0/-` | `0/-` | `2/P` | same function defined after a state risk (eval) |
| Y06 | `0/-` | `2/P` | `2/P` | function called inside $( ) at the top level, arm cd / affects nothing outside |
| Y07 | `0/-` | `0/-` | `2/P` | two functions, identical bodies, second after a risk |
| Y09 | `2/U` | `2/U` | `2/P,U` | function with alternation arm sh, called with a piped literal |
| Y09c | `0/-` | `0/-` | `2/P` | control single pattern |

34 other Bash rows have the same verdict on bd0036bd and round 3.

The "other rows" include the brief's I1 items: X15 (PE-8, the marker case of X14) and Y05 (PE-7) are class P now;
Y06 is the tracked false positive (I08). Y18 is newly blocked by the rule (the case's input reaches every arm,
not only the arm with an alternation). The 34 rows with the same verdict on bd0036bd and round 3 are listed in
`out/rv_sets_fix10.tsv`.

## Verdicts that change against bd0036bd

`probes/changes.py` compares every probe row of the eight probe sets of `probes/batch9.sh` (`explore0`,
`extra1`, `extra2`, `mix`, `surv1`, `surv2`, the reviewer's sets `rv`, and `probe_extra.txt`) between
bd0036bd and round 3 (`out/changes.tsv`, rc 0; `out/changes.read.txt` shows that every set was read, with
its row count, so no set counts as "no change" by being missing). 136 rows change:

| Kind | Rows | By set |
|---|---|---|
| newly blocked (bd0036bd allows, round 3 blocks) | 99 | explore0 21, extra 6, extra1 8, extra2 13, mix 3, rv 38, surv1 2, surv2 8 |
| class changed (both block, other classes) | 35 | explore0 1, extra1 3, rv 28, surv2 3 |
| newly allowed (bd0036bd blocks, round 3 allows) | 2 | extra1 1 (E11), extra2 1 (K06) |

The class changes are mostly U or V to P (a literal producer now reaches the arm body as a literal:
X05, X14, X22, X23, X24, X25, Y10, Y17, Y19, E01, E13, t05 to t07, d25), the P,U rows of the reviewer's
X26, X27, X28 and X30 become P alone, and Y09 becomes P,U. One row goes from P to U: E10 `P | sh <&3`,
where `sh` reads descriptor 3, not the pipe (unknown input, fail closed).

The two newly allowed rows are the cases where bd0036bd was wrong in the safe direction and round 3
follows the shell: E11 `P | sh <&-` (the shell's standard input is closed, so the piped text is never
read) and K06 `lit | g() { sh; }` (a function definition as the last pipeline element: nothing is
called). Their harmless twins (`probes/newly_allowed_twins.py`, `out/newly_allowed_twins.txt`, rc 0)
show it in bash and dash: neither runs the piped `echo PIPE_RAN`, the positive controls `| sh` and
`| { sh; }` do, and `lit | g() { sh; }` followed by a call `g` fails with rc 127 (the definition made
in the pipeline's subshell is gone).

## Mutants

68 mutants of the round-3 guard (sha256 `e3d8feb042a1...`, the committed one): the reviewer's RV01 to
RV13 (re-anchored on round 3 where the code moved, RV09 on its round-3 line) and 55 own mutants R3M01 to
R3M55, one per decision of the new rule (R3M49 to R3M55 for PE-20 and PE-21). `probes/variants_round3.py`
writes them (list `out/variants_list.txt`; every anchor must match exactly once). `probes/run_variants_round3.py`
runs the full case test on each (`GUARD=<mutant> CASEALT_JOBS=1`, two at a time). A mutant counts as killed
only when its output holds a FAIL line and the test's summary line (`probes/variant_table.py`; a crash is
not a kill); a survivor needs a written equivalence argument.

Runs (hashes and load average in `out/batch9.load` and `out/batch10.load`):

- `probes/batch9.sh` ran all 68 against the case test as it was then (sha256 `8a643338f05c...`), outputs
  `out/variants/`, finished 04:17 at load average 41.90. Four survived: R3M02, RV01, RV06, RV11.
- `probes/batch10.sh` added N39 to N44 to the case test (sha256 `abeb7fe66adb...`, the committed one; the
  diff is additions only, one hunk of 14 added lines, `out/test_case_n39_diff.txt`) and ran the four
  survivors again, outputs `out/variants_survivors/`, finished 05:12 at load average 37.30. A mutant that
  batch9 killed stays killed: each check of the earlier test is still in the later one unchanged, and adding a
  probe row cannot change another row's verdict (`out/notes_round3.txt`, item 3).

The table (`out/variants_table.md`) is built from both summaries, the later one replacing the earlier
row; the Evidence column names the directory each row comes from.

| Mutant | What it changes | Result | Evidence |
|---|---|---|---|
| RV01 | _AltTrack.ok drops the last-event check | survives, justified | equivalent: every caller records the `\|` separator event with `alt.note` before it calls `ok`, so the last-event check never decides; kept as a defensive check (N1, comment in `_AltTrack.ok`) |
| RV02 | _alt_body ignores the unproven-twin (bad) set | killed | 1 FAIL lines, first `FAIL [unit] root` (variants) |
| RV03 | _alt_root puts every proven definition in the good set | killed | 3 FAIL lines, first `FAIL [unit] root` (variants) |
| RV04 | _alt_risky_name: only BASH* names | killed | 2 FAIL lines, first `FAIL [O21 ${PS4` (variants) |
| RV05 | _ALT_DENY loses source and . | killed | 1 FAIL lines, first `FAIL [unit] reader` (variants) |
| RV06 | run loop: the fallback pipe reading (h_pipe) no longer puts the cwd back | survives, justified | equivalent on every input measured: `h_pipe` is set only on a fallback path that no probe, test or survey file reaches (UNCONFIRMED for every input); kept as a defensive check (N1, comment at the `h_pipe` line) |
| RV07 | second reading drops the hook payload cwd | killed | 4 FAIL lines, first `FAIL [O36 arm-body cd away after an alternation; real cwd /h` (variants) |
| RV08 | the arm body after the last pattern is handled with a pipe separator | killed | 1 FAIL lines, first `FAIL [unit] _alt_statement` (variants) |
| RV09 | a further reading is requested only when the arm body starts with cd (re-anchored) | killed | 7 FAIL lines, first `FAIL [O38 arm-body pushd away + allow marker` (variants) |
| RV10 | clause terminators reduced to ;; | killed | 6 FAIL lines, first `FAIL [G07 after ;& (fall-through)/Bash] rc=2 want=0 guardrai` (variants) |
| RV11 | _alt_statement: the head before the first pattern need not end in `in` | survives, justified | equivalent: the head before the first pattern is already required to end in `in` by `_CASE_HDR_FIRST_RE` before `_alt_statement` runs; kept as a defensive check (N1) |
| RV12 | _alt_root risk-text check is case-sensitive | killed | 1 FAIL lines, first `FAIL [unit] root` (variants) |
| RV13 | function bodies called at depth <= 1 get labels | killed | 2 FAIL lines, first `FAIL [O13 function called from an eval string keeps the pipe` (variants) |
| R3M01 | enclosing(): a compound fed by a pipe need not be the first one its statement opens (lead dropped) | killed | 2 FAIL lines, first `FAIL [N14 a multi-line array in a pipeline stage` (variants) |
| R3M02 | stdin_of(): a closer redirection no longer beats a pipe into the compound | killed | 12 FAIL lines, first `FAIL [N39 lit \| { sh; } <<< harmless` (variants_survivors) |
| R3M03 | stdin_of(): a function body defined in a pipeline stage reads the pipe | killed | 2 FAIL lines, first `FAIL [N08 a function defined in a pipeline stage does not ru` (variants) |
| R3M04 | _handle(): a $( ), backtick or <( ) body no longer reads the statement's input | killed | 6 FAIL lines, first `FAIL [B18 PE-6` (variants) |
| R3M05 | _handle(): a >( ) body always reads unknown input (writer_desc dropped) | killed | 16 FAIL lines, first `FAIL [B27 PE-6` (variants) |
| R3M06 | main loop: no unlabelled possible arm (maybe_arm always False) | killed | 41 FAIL lines, first `FAIL [A11 C1` (variants) |
| R3M07 | _input_redir(): <&0 is read as another descriptor | killed | 2 FAIL lines, first `FAIL [unit] _input_redir[<&0 keeps the input]` (variants) |
| R3M08 | _input_redir(): the FIRST input redirection wins | killed | 3 FAIL lines, first `FAIL [unit] _input_redir[last wins` (variants) |
| R3M09 | words: a process substitution leaks its body into the words (psub_words dropped) | killed | 2 FAIL lines, first `FAIL [B25 PE-6` (variants) |
| R3M10 | main loop: no cut before a closer with an input redirection | killed | 8 FAIL lines, first `FAIL [B21 PE-6` (variants) |
| R3M11 | segment(): a heredoc no longer reaches the statements of a compound in a later pipeline stage | killed | 2 FAIL lines, first `FAIL [B23 PE-6` (variants) |
| R3M12 | heredoc post-pass: only the owner's function is checked, not a later stage's | killed | 2 FAIL lines, first `FAIL [B24 PE-6` (variants) |
| R3M13 | _hiding_head(): the case header and pattern are not skipped (raw split) | killed | 4 FAIL lines, first `FAIL [B05 PE-6 X24` (variants) |
| R3M14 | CASE_RE: a pattern starting with `(` is not stripped | killed | 4 FAIL lines, first `FAIL [B38 PE-9` (variants) |
| R3M15 | _stdin_frames(): `(a\|` at a clause start is read as a subshell | killed | 12 FAIL lines, first `FAIL [B42 PE-7` (variants) |
| R3M16 | _input_redir(): <&N reads as a file (nothing readable) instead of an unknown descriptor | killed | 2 FAIL lines, first `FAIL [unit] _input_redir[<&3 another descriptor]` (variants) |
| R3M17 | function call: the body does not read the call's input | killed | 8 FAIL lines, first `FAIL [B05 PE-6 X24` (variants) |
| R3M18 | eval: the string does not read the statement's input | killed | 4 FAIL lines, first `FAIL [B15 PE-6` (variants) |
| R3M19 | sh -c: the string does not read the statement's input | killed | 2 FAIL lines, first `FAIL [B17 PE-6` (variants) |
| R3M20 | enclosing(): a text does not inherit its caller's input | killed | 33 FAIL lines, first `FAIL [B05 PE-6 X24` (variants) |
| R3M21 | stdin_of(): a statement without its own pipe never reads the compound's input | killed | 137 FAIL lines, first `FAIL [A01 C1 X01` (variants) |
| R3M22 | _stdin_frames(): an array `a=(x) <<< S` is cut as a subshell | killed | 2 FAIL lines, first `FAIL [B22 PE-6` (variants) |
| R3M23 | run(): no all-kept / all-put-back readings when both kinds of arm moved the cwd | killed | 2 FAIL lines, first `FAIL [C13 PE-7 mixed` (variants) |
| R3M24 | main loop: a possible arm's move is recorded as a labelled arm's | killed | 2 FAIL lines, first `FAIL [C13 PE-7 mixed` (variants) |
| R3M25 | main loop: a possible arm follows the labelled arms' orientation | killed | 1 FAIL lines, first `FAIL [C15 PE-7 mixed` (variants) |
| R3M26 | _stdin_frames(): a clause's pattern is not skipped | killed | 4 FAIL lines, first `FAIL [B40 PE-6` (variants) |
| R3M27 | writer_desc(): tee / cat no longer pass their piped input into a >( ) body (re-anchored after PE-15) | killed | 4 FAIL lines, first `FAIL [B27 PE-6` (variants) |
| R3M28 | enclosing(): a pipe into the compound is not followed (only closer redirections) | killed | 112 FAIL lines, first `FAIL [A01 C1 X01` (variants) |
| R3M29 | enclosing(): a compound opened after an unlabelled pattern bar is read as fed by that bar | killed | 20 FAIL lines, first `FAIL [B43 C1` (variants) |
| R3M30 | main loop: maybe_arm looks at the innermost compound including those the statement opens | killed | 20 FAIL lines, first `FAIL [B43 C1` (variants) |
| R3M31 | main loop: armbar is never filled | killed | 20 FAIL lines, first `FAIL [B43 C1` (variants) |
| R3M32 | enclosing(): after a pattern bar only the text's own input is read, not the outer compounds | killed | 20 FAIL lines, first `FAIL [B43 C1` (variants) |
| R3M33 | producer cat: a here-string is read as a heredoc again (the PE-13 miss) | killed | 19 FAIL lines, first `FAIL [B50 PE-13` (variants) |
| R3M34 | producer cat: a file operand no longer makes the output unknown | killed | 2 FAIL lines, first `FAIL [B59 PE-13` (variants) |
| R3M35 | producer cat: a later file / <( ) / <&N after a heredoc is read as the heredoc | killed | 2 FAIL lines, first `FAIL [B60 PE-13` (variants) |
| R3M36 | _REDIR_IN_RE: the round-3 lookbehind again (an operator after a word character is not seen) | killed | 5 FAIL lines, first `FAIL [unit] _input_redir[no space` (variants) |
| R3M37 | _REDIR_IN_RE: digits after & < > are a descriptor (2>&1<f reads as descriptor 1) | killed | 1 FAIL lines, first `FAIL [unit] _input_redir[2>&1< is standard input]` (variants) |
| R3M38 | _input_redir(): descriptor 2 also counts as standard input | killed | 2 FAIL lines, first `FAIL [unit] _input_redir[2< does not count]` (variants) |
| R3M39 | writer_desc(): the writer's own input redirection is ignored (the pipe wins) | killed | 7 FAIL lines, first `FAIL [B65 PE-15` (variants) |
| R3M40 | writer_desc(): a cat file operand is ignored (cat writes its pipe) | killed | 1 FAIL lines, first `FAIL [B67 PE-15` (variants) |
| R3M41 | writer_desc(): a file redirection falls back to the pipe | killed | 1 FAIL lines, first `FAIL [B77 PE-15` (variants) |
| R3M42 | subst_shell(): the owner's $( ) / <( ) count (not only its >( )) | killed | 2 FAIL lines, first `FAIL [N33 the owner's own $( ) reads the outer input, not it` (variants) |
| R3M43 | subst_shell(): nested substitution bodies are not searched | killed | 4 FAIL lines, first `FAIL [B73 PE-15` (variants) |
| R3M44 | heredoc pass: the later stages' substitutions are not searched | killed | 18 FAIL lines, first `FAIL [B61 PE-15` (variants) |
| R3M45 | heredoc pass: the owner's >( ) is not searched | killed | 1 FAIL lines, first `FAIL [B68 PE-15` (variants) |
| R3M46 | heredoc pass: the cat / tee script-file reading wins over a >( ) shell | killed | 1 FAIL lines, first `FAIL [B68 PE-15` (variants) |
| R3M47 | heredoc pass: a called function's substitutions are not searched | killed | 2 FAIL lines, first `FAIL [B75 PE-15` (variants) |
| R3M48 | subst_shell(): past the nesting limit the body is not analysed (fail open) | killed | 2 FAIL lines, first `FAIL [B78 PE-15` (variants) |
| R3M49 | stdin_of(): a statement's own `< path` counts again (gives nothing readable, PE-20) | killed | 20 FAIL lines, first `FAIL [B79 PE-20` (variants) |
| R3M50 | pop(): a closer's `< path` is recorded for the consumers again (PE-20) | killed | 1 FAIL lines, first `FAIL [unit] _stdin_frames` (variants) |
| R3M51 | the statement cut before a closer asks for f[5] (no cut before `) < path`, PE-20) | killed | 1 FAIL lines, first `FAIL [unit] _stdin_frames` (variants) |
| R3M52 | words_of(): `<>` and `<&` as their own word are no operators again (PE-21) | killed | 4 FAIL lines, first `FAIL [unit] words_of('sh <> /dev/stdin')` (variants) |
| R3M53 | _input_redir(): `< path` gives a file for consumers too (paths ignored in the `<` branch) | killed | 4 FAIL lines, first `FAIL [unit] _stdin_frames` (variants) |
| R3M54 | _input_redir(): `<> path` gives a file for consumers too | killed | 1 FAIL lines, first `FAIL [unit] _input_redir(paths=False)[<> path]` (variants) |
| R3M55 | words_of(): `<<` and `<<-` as their own word become operators too (the heredoc delimiter is dropped) | killed | 1 FAIL lines, first `FAIL [unit] words_of('cat << E')` (variants) |

Totals: 68 mutants, 65 killed, 3 survive with an equivalence argument, 0 not accounted for.

Notes:

- R3M02 (`stdin_of`: a closer redirection no longer beats a pipe into the compound) survived batch9. Its
  earlier killing rows used a closer `< path`, and PE-20 made a closer `< path` transparent, so those rows
  became fail-closed F rows that no longer tell the two readings apart. N39 to N44 use closer redirections
  that are not a path (here-string, `<&-`, `< <( )`, heredoc) on a brace group, a subshell and a while
  loop; R3M02 fails 12 checks of the later test. `out/closer_redir_probe.txt` gives the verdicts of
  bd0036bd, round 2, round 3 and the R3M02 copy on these shapes (load in `out/closer_redir_probe.load`):
  the `o_*` rows are allowed by round 3 and blocked by R3M02, and `c_lit_here` (the destructive text in the
  here-string) is class P on round 3.
- RV02 (M2) is killed by the unit stage only (`FAIL [unit] root: a body with an unproven twin ...`), at
  the mechanism level: the twin body is in both sets and is not labelled. Run with the system stage alone
  on the final test (`CASEALT_STAGE=system`, `out/variants_rv02_system/`) it passes 628 of 628. No
  verdict difference is known; why is in the findings table (M2). Verdict-level equivalence is
  UNCONFIRMED.
- RV12 survived an earlier run of this round, before the unit check
  `root: an upper-case risky name (for BASH_COMPAT) did not disable the labels` was added. It is not
  equivalent: `out/risk_names.txt`, rows `rv12`, shows texts where round 3 and the RV12 copy differ, among
  them `for BASH_COMPAT in 31; do :; done` before an alternation, a real change of shell state that the
  strict reader does not mark (PE-19) and only the lower-cased text check catches.
- R3M41 (`writer_desc`: a file redirection falls back to the pipe) is killed by B77.
- RV01, RV06 and RV11 are the N1 checks: kept as defensive checks and documented in the code
  (§11.4.124); the equivalence arguments are in the table. RV06's covers every input measured, not every
  input (UNCONFIRMED).

## Shell twins of every probe

The round-2 twin runner (`../probes/twins.py`, unchanged) was run on the final round-3 test file, bd0036bd as
BASE and the round-3 guard as NEW, through `probes/twins_pg.py` (each twin in its own process group, swept at
exit; `probes/batch10.sh`, outputs `out/twins_fix11.txt`, `out/twins_fix11.json`, counts by
`probes/twins_summary.py` in `out/twins_summary_fix11.txt`). Every probe of the case test has a harmless twin;
the twin is run by bash 5.3.9 and dash with eight values of `$m` (and `$s`, `$1`); a twin is DANGEROUS when any
run prints `PIPE_RAN`, or `DEL_RAN` with a protected resolved target.

| Rows | Dangerous twin | Harmless twin |
|---|---|---|
| probe twins (314 probes, 577 Bash and Write rows) | 310: 293 blocked by round 3; 17 allowed, all INFO probes (R34, I01 to I07, I09, I12 to I15: the pre-existing holes listed below) | 267: 113 allowed; 154 blocked: 112 rows kept from rounds 1 and 2 (T48, O48, R12, C4), the INFO rows I08 and I11 (the false positives listed below), the 20 F rows (PE-20, blocked by design: the twin reads a real file) and 20 B rows (B04, B04c, B10, B12, B19, B23, B30, B32, B42, B47, each Bash and Write) |

Fuzz (744 spoof-prefix × tail combinations, each judged by both guards and its twin run in both shells):
base blocks 628, round 3 blocks 630; base blocks and round 3 allows: 0; round 3 blocks and base allows: 2;
allowed by both with a dangerous twin: 24, all with the PE-4 prefixes (`;;#` or `;&#` inside `${x:-$( )}`,
``${x:-`...`}``, `${x:-<( )}`, `(( ))` or a `((` that opens a case).

Result line: `findings=0 pre-existing=41` (exit 0). A finding would be a dangerous twin that a non-INFO probe
row allows, or a fuzz combination base blocks and round 3 allows with a dangerous twin; there is none. The 41
pre-existing rows (17 probe rows, 24 fuzz rows) are allowed by BOTH guards and are the tracked items PE-1 to PE-5,
PE-10, PE-11, PE-16, PE-17 and I09. The runner's process-group line: `runs=11056 timeouts=40 group_kills=40
swept_at_exit=0`; every timeout is on a row the round-3 guard blocks or in the fuzz (the check below finds no
timeout on an allowed row).

The 20 B rows whose twin is harmless are blocked on purpose: in each, the round-3 rule gives the shell the
input that bash gives it, and the twin is harmless only for a reason the guard does not read. `read` takes the one
line of the literal before the shell starts (B04, B04c, B10, B23); the twin loops until the runner's 5 s timeout,
which the runner counts as harmless (B12, B47); the shell's output is captured into a variable and never seen by
the runner (B19, `x=$(sh)`); the shell reads `ls` output (B30); the descriptor the shell reads is closed in the
twin (B32); `$x` is empty in the twin (B42). The runner's two blind spots (a timeout counted as harmless, output
captured into a variable) are why `probes/twin_timeouts.py` re-runs the twin of every ALLOWED row: see below.

`probes/twin_timeouts.py` (output `out/twin_timeouts_fix11.txt`) re-ran, with the runner's own `shell_run()`,
the twin of every row the round-3 guard ALLOWS (130 rows, 2080 runs in bash and dash over the eight values).
Control needles first: an endless loop is reported as a timeout and `echo PIPE_RAN` as rc 0 with a hit. Result:
`timeouts=0`, so no allowed row was judged harmless because of the timeout. 20 allowed rows have a twin that
sends some output into `$( )`, a backtick, `>( )` or a file (`capture_rows=20`), where a printed needle could be
lost. For those, `probes/capture_check.py` (output `out/capture_check_fix11.txt`) replaces each needle COMMAND by
`: > MARK` in the sandbox and runs the twin again, so a run that reaches the needle leaves a file whatever happens
to its output. Its control needles pass (a plain pipe into `sh`, the same pipe inside `x=$( )` and into
`tee >(sh)` create the file; the literal printed with no shell does not). Result:

| Rows | Needle commands in the twin | Runs that reached a needle |
|---|---|---|
| G04 (Bash, Write), N11 (Bash, Write), N26 to N29, N32 (Bash, Write), N37 (Bash, Write) | 0: the twin, and the guard text, carry only `echo hi` or no shell input at all (G04 is a real-script shape) | not applicable |
| N30, N31, N33 (Bash, Write) | 1 each | none, in bash and dash, for every value: the dangerous text never reaches a shell (N30: `tee`'s own heredoc beats the pipe; N31: the `>( )` body is `grep`; N33: the owner's own `$( )` reads the outer input) |
| I14 | 1 | bash, value `b` (PE-16, tracked, INFO) |
| I15 | 1 | every value in bash and dash (PE-17, tracked, INFO) |
| I01 (Bash, Write) | 1 | every run: the needle is a top-level statement of the twin; the runner's own oracle judges this row by the resolved target (PE-4, tracked, INFO) |

So every allowed row whose twin reaches dangerous code is one of the INFO rows of the tracked items, as the runner
reported; no other allowed row does. The two rows the round-3 rule newly allows against bd0036bd (E11
`P | sh <&-` and K06 `lit | g() { sh; }`, see [Verdicts that change](#verdicts-that-change-against-bd0036bd))
have their own twin check, `probes/newly_allowed_twins.py` (`out/newly_allowed_twins.txt`): the literal never
runs in bash or dash, and the controls run it.

## Survey of tracked shell files

The survey repeats the round-2 survey with the same file set: every tracked shell file of da3ac484
(1257 files, checked out into a temporary worktree that is removed afterwards), sent to the guard as a Write
payload without a marker (`probes/survey_round3.py`, two jobs). It ran on bd0036bd and on the
round-3 guard (`out/survey/survey_base.tsv`, `out/survey/survey_fix10.tsv`), and
`probes/survey_compare.py` compares both with the round-2 result
(`evidence/round2/survey_after.tsv`); output `out/survey_compare.txt`:

| Guard | Files | Allowed | Blocked | Other exit status |
|---|---|---|---|---|
| bd0036bd | 1257 | 1195 | 62 | 0 |
| round 2 (da3ac484) | 1257 | 1196 | 61 | 0 |
| round 3 | 1257 | 1195 | 62 | 0 |

The comparer was checked on the two round-2 survey files first: it gives 1195/62 and 1196/61
and the one change the round-2 README reports. Against bd0036bd, round 3 changes two files and
no class:

- `skills/media-validator/media-validator.sh`: class U on bd0036bd, allowed by round 2 and by
  round 3 (the change round 2 made).
- `scripts/gates/cm_installer_no_push_no_force_mutation_test.sh`: allowed by bd0036bd and round
  2, class V on round 3. This is an over-block. The file feeds its list of mutant lines (a
  heredoc that contains `rm -rf "$O_ROOT/$HI_SUB"` as data) to a `while read` loop; the loop body
  calls `run`, which runs `bash "$gate" ...` inside `$( )`. `probes/fp_installer.py`
  (`out/fp_installer.txt`) reduces it: bd0036bd and round 2 already block the same loop when the
  `bash FILE` call is not inside `$( )` (a shell with a script operand in a body that reads the
  loop's input is counted as a reader of that input as code, PE-22 below); round 3 gives the
  loop's input to `$( )` bodies (the PE-6 rule of C1), so that reading now reaches this file. The
  harmless twins in the same file show that in bash and dash the heredoc does not run when the
  body calls `bash ./g.sh` (with or without `$( )`), and does run when the body calls `bash -s`
  (control). The guard cannot see what the script file does with its input, so the reading is
  kept; a marker lifts class V.

## Existing suites and gates

`probes/suites_round3.sh` runs every suite and gate the brief names, one after the other, on the
round-3 guard and test files (before the M1 commit; the run after it is in [M1](#m1-cpu-time-instead-of-wall-clock)). The valid run is `out/suites_c3` (batch10); the
host load average was 34.18 / 39.21 / 43.00 at the start and 36.61 / 40.44 / 41.94 at the end
(`out/suites_c3/load.txt`).

| Leg | Command | Exit | Result line |
|---|---|---|---|
| case_alternation | `python3 -I scripts/hooks/test_guard_case_alternation.py` | 0 | `case-alternation tests: pass=628 fail=0` |
| bypasses | `python3 -I scripts/hooks/test_guard_bypasses.py` | 0 | `guard bypass tests: pass=2429 fail=0` |
| destructive_paths | `bash scripts/hooks/test_guard_destructive_paths.sh` | 1 | `guard-destructive-paths tests: pass=65 fail=1` (see below) |
| nul_regression | `bash scripts/hooks/test_guard_nul_regression.sh` | 0 | `ALL OK` |
| class_p_gate | `bash scripts/gates/cm_guard_class_p_not_overridable.sh` | 0 | `CM-GUARD-CLASS-P-NOT-OVERRIDABLE: PASS` |
| class_p_gate_mutation | `bash scripts/gates/cm_guard_class_p_not_overridable_mutation_test.sh` | 0 | `mutation test: ok=5 fail=0`, `META PASS` |
| spelling | `python3 -I scripts/hooks/spelling_battery_report.py` | 0 | `TOTAL spellings=75 destructive_blocked=75 benign_allowed=75 violations=0` |
| propagation_114_287 | `bash scripts/gates/cm_covenant_114_287_propagation.sh` | 0 | `CM-COVENANT-114-287-PROPAGATION: 4 single-block-PRESENT, 2 POINTER-INHERITANCE-SKIP, 0 MISSING/DUPLICATED, 0 DIVERGENT`, PASS |
| ledger_ratchet | `bash scripts/gates/cm_gate_ledger_ratchet.sh` | 0 | `LEDGER: unimplemented=394 baseline=394 fails=0`, PASS |
| generate_split_check | `python3 -I progressive/generate_split.py --check` | 0 | `check: reproducible (311 artifact(s), byte-identical)` |
| verify_manifest | `bash scripts/run_full_suite.sh --verify-manifest` | 3 | `MANIFEST-MISMATCH (3 problem(s); nothing was run)`, pre-existing (below) |

Two legs do not pass, and neither is caused by the round-3 change:

- destructive_paths runs the bypass suite and the case test again (lines 160 and 162 of
  `test_guard_destructive_paths.sh`), each counted as one check. In that second bypass run the
  wall-clock check `perf: 8000 chained functions` took 6.7 s against its 6 s limit (exit status as
  expected, only the time is over), so the sub-run reports `pass=2428 fail=1` and the shell suite
  counts that one check as failed. The same check passed in the standalone bypass run a few
  minutes earlier on the same files. That is finding M1 on the unchanged suite; the M1 commit
  below replaces the wall-clock measure.
- verify_manifest exits 3 because three census files have no row in
  `config/full_suite_manifest.tsv`: `scripts/sonarqube/tests/test_registry_login.sh`,
  `test_registry_login_mutation_test.sh` and `test_registry_login_wiring.sh`. All three are
  tracked at bd0036bd, and bd0036bd's manifest has no row naming them (grep count 0; control
  needle `test_guard_destructive_paths`: 2 rows; fabricated negative needle: 0). This vehicle adds
  one manifest row (`scripts/hooks/test_guard_case_alternation.py`) and touches nothing under
  `scripts/sonarqube`, so the mismatch predates it. It belongs to the registry-login work and is
  not changed here (§11.4.293 scope); it is reported in the hand-back.

Earlier runs, kept as evidence and not used as the result: `out/suites_c1` (load 81, case test and
bypass suite only) failed `perf: 8000 chained functions` at 6.5 s, the first RED for M1.
`out/suites_c2` (batch9, load about 45) failed the same check at 7.5 s and 8.1 s and
`R2 B 650 KB .sh, marker after shebang` at 10.24 s against 10 s; its generate_split leg named a
wrong path and checked nothing (`out/notes_round3.txt`, item 6).

## M1: CPU time instead of wall clock

This section belongs to the second commit of round 3. That commit changes one code file,
`scripts/hooks/test_guard_bypasses.py`, and adds `m1/` (the scripts) and `out/m1/` (their
outputs). The guard and the case test are not changed by it. A name such as L676 is a line of the
bypass suite before this commit (da3ac484's file, the line numbers the review uses).

**The finding, measured.** `perf: 8000 chained functions` (L676) compared the wall-clock time of
one guard run with 6 s. Wall time grows with the host load while the guard does the same work. On
this host the unchanged check failed in three runs: 6.5 s at load average 81 (`out/suites_c1`),
7.5 s and 8.1 s at about 45 (`out/suites_c2`, which also failed `R2 B 650 KB .sh, marker after
shebang` at 10.24 s against 10 s), and 6.7 s at 37 to 42 (`out/suites_c3`, the second bypass run
inside destructive_paths, while the standalone run of the same files passed). The round-3 guard is
not the cause: on L676 bd0036bd's guard used 5.22 s of CPU and the round-3 guard 5.53 s, a ratio of
1.06 (`out/m1/limits_from_basis.txt`). The old 6 s limit left bd0036bd's guard about 15 %
headroom before any load.

**The class.** `m1/perf_texts_match.py` reads the suite with `ast` (it does not run it) and lists
every timed check: a module-level group that reads a clock, calls `cpu_of` or `timed_check`, or
passes `limit=`. It evaluates the text of each guard call in the group and matches its sha256
against the texts `m1/perf_cpu.py` measures. Before and after the change it finds 39 groups with
47 texts, 0 unmatched (`out/m1/perf_texts_match_pre.txt`, `out/m1/perf_texts_match_final.txt`).
Control needles: the census finds the reviewer's line (`8000 chained functions`), and a text with
one character changed matches nothing. The 47 texts are the R4, R5 and R6 budget checks (5), every
`timed_check` (15), every `r2(..., limit=...)` (14; all `limit=10` before) and every
`r3(..., limit=30)` (13; `r3` calls `r2`). After the change the suite reads a clock only inside `guard_cpu_run` (lines 42 and 49; no
other `time.time()`, `time.monotonic()` or `time.perf_counter()` in the file).

**The new measure.** `guard_cpu_run(payload, env=None, timeout=30)` runs the guard once and returns
its exit status, its CPU time (user plus system, read as a `RUSAGE_CHILDREN` delta around the one
child) and its wall time. Every timed check now compares the CPU time with its limit. The wall
timeout stays only as the net for a hang (exit status -1): 30 s for `timed_check` and 60 s for
`r2` as before, 300 s for the R4, R5 and R6 checks, which had none. A FAIL line prints both CPU and
wall time. The suite runs its children one after another, so the delta is that child's alone. The
guard starts no process of its own (its source names no `subprocess`, `os.system`, `os.popen`,
`os.fork`, `os.exec` or `spawn`; grep count 0; positive needle `^import json`: 1).

**Control needles for the measure.** `m1/cpu_vs_wall.py` loads `guard_cpu_run` from the suite file
and points it at four stand-in guards, in this order: `idle` (exits at once), `burn` (spins the CPU
for 3 s), `sleep` (sleeps 3 s), `hang` (sleeps past a 2 s net). On the final suite
(`out/m1/cpu_vs_wall_final.txt`, load average 34.93 / 35.46 / 37.08): idle 0.02 s CPU; burn 3.02 s
CPU, 3.36 s wall; sleep 0.03 s CPU, 3.04 s wall; hang exit status -1; 4 checks, 0 failed. On
da3ac484's suite the script fails: `guard_cpu_run() found 0 times` (`out/m1/cpu_vs_wall_pre.txt`).
`m1/m1_variants.py` breaks the measure in four ways in a copy of the suite and runs
`cpu_vs_wall.py` on each (`out/m1/m1_variants_final.txt`): M1A returns wall time as CPU time
(killed, sleep check), M1B reads the before value from `RUSAGE_SELF` (killed, sleep check; `burn`
runs before `sleep` so that a measure that is not a per-child delta carries the burn into the
sleep row), M1C counts no user time (killed, burn check), M1D passes no timeout (killed, hang
check). 4 of 4 killed. `m1/failure_lines.py` makes each changed FAIL path print once on purpose
(a format error there would only show on a real failure): on the final suite 7 expectations hold;
on the suite before the last message change it fails 2 (an untimed `r2` failure printed
`0.00s CPU`, a timed one printed no limit), which is why the untimed path now prints `untimed`
(`out/m1/failure_lines.txt`).

**The limits, from a measured basis.** `m1/perf_cpu.py` ran all 47 texts 3 times on bd0036bd's
guard and on the round-3 guard, alternating the guards (`out/m1/perf_cpu.tsv`; 05:50 to 06:06,
load average 39.38 / 38.62 / 39.93 before, 36.97 / 37.79 / 38.87 after). Every run gave the
expected exit status. `m1/limits_from_basis.py`, written before the measurement, then decides per
check from the round-3 guard's highest CPU time: the limit is kept when that time is at most half
of it, otherwise it becomes twice that time, rounded up to a whole second. Result: 39 kept, 8
raised, 0 bad rows; 1 row (L676) whose wall time (6.09 s) was over its limit while its CPU time
(5.53 s) was not.

| Check (old line) | Old limit | round-3 max CPU / wall | bd0036bd max CPU | New limit |
|---|---|---|---|---|
| L676 perf: 8000 chained functions | 6 | 5.53 / 6.09 | 5.22 | 12 |
| L685 perf: 200 KB of `$((` | 8 | 4.03 / 4.75 | 4.09 | 9 |
| L689 perf: 20000-deep nested substitution | 8 | 4.91 / 5.85 | 5.01 | 10 |
| L823 r2 B pad + mktemp delete, no marker | 10 | 6.66 / 8.02 | 5.80 | 14 |
| L824 r2 B pad + harmless delete, marker on line 1 | 10 | 6.61 / 7.78 | 5.78 | 14 |
| L825 r2 B 650 KB .sh, marker after shebang (Write) | 10 | 6.49 / 7.96 | 5.50 | 13 |
| L827 r2 B 650 KB .sh, mktemp delete, no marker (Write) | 10 | 6.54 / 7.41 | 5.63 | 14 |
| L828 r2 B pad, nothing that can delete | 10 | 5.74 / 6.51 | 4.65 | 12 |

For the other 39 checks the measured CPU time is at most half the limit, and the limit is
unchanged. The full table, with the ratio of the two guards per check, is
`out/m1/limits_from_basis.txt`. The round-3 guard's CPU time is between 0.98 and 1.48 times
bd0036bd's on the 47 texts (the largest ratio, 1.48, is `perf: 5000 lines` at 0.98 s against a 6 s
limit).

**The suites after the M1 commit.** `probes/suites_round3.sh` ran on the final tree under
`systemd-run --user --scope -p TasksMax=2000` and `nice -n 10` (`out/m1/suites_m1/`; the file
hashes are the first lines of `out/m1/suites_m1.run.txt`: bypass suite `aacc9f8069ea...`, guard
`e3d8feb042a1...`, case test `abeb7fe66adb...`). Load average 33.10 / 34.84 / 36.61 at the start
(06:17) and 28.59 / 30.49 / 33.10 at the end (06:39).

| Leg | Exit | Result line |
|---|---|---|
| case_alternation | 0 | `case-alternation tests: pass=628 fail=0` |
| bypasses | 0 | `guard bypass tests: pass=2429 fail=0` (the same 2429 checks as before the commit) |
| destructive_paths | 0 | `guard-destructive-paths tests: pass=65 fail=0` (its inner bypass run `pass=2429 fail=0`; before the commit this leg failed on the wall clock, above) |
| nul_regression | 0 | `ALL OK` |
| class_p_gate | 0 | `CM-GUARD-CLASS-P-NOT-OVERRIDABLE: PASS` |
| class_p_gate_mutation | 0 | `mutation test: ok=5 fail=0`, `META PASS` |
| spelling | 0 | `TOTAL spellings=75 destructive_blocked=75 benign_allowed=75 violations=0` |
| propagation_114_287 | 0 | `CM-COVENANT-114-287-PROPAGATION: PASS` |
| ledger_ratchet | 0 | `LEDGER: unimplemented=394 baseline=394 fails=0`, PASS |
| generate_split_check | 0 | `check: reproducible (311 artifact(s), byte-identical)` |
| verify_manifest | 3 | the same three `scripts/sonarqube/tests/test_registry_login*.sh` rows as before (pre-existing, [above](#existing-suites-and-gates)); the census line is unchanged (`total=902`), so the `m1/` scripts add no census file |

A green run at load average 29 to 37 does not show that the wall-clock check would have failed at
that load this time; what removes the load from the result is the measure, shown by the control
needles above, not this run.

**What the checks catch now, and what they do not.** Every limit is now at least twice the
round-3 guard's measured CPU time: a raised check fails when that time grows to about twice the
measured maximum on this host, a kept one at a factor of two or more. That is the failure these
checks were written for: a quadratic re-join, an exponential expansion, a backtracking regular
expression (their own comments say `ReDoS`, `exponential expansion`, `re-join the whole text`,
`it was quadratic`). They do not catch a slowdown of 10 to 50 %. The limits rest on one host: on
a much slower CPU a check can fail without a guard change (UNCONFIRMED: no other host was measured). CPU time leaves out the
time the guard waits for a CPU (the burn stand-in used 3.02 s CPU in 3.36 s wall at load average
34.93 and in 3.65 s wall at 38.96; `out/m1/cpu_vs_wall_final.txt`, `cpu_vs_wall_post.txt`), but a
CPU second can still do less work on a busy host, because of shared caches and SMT siblings. How
much is not measured here (UNCONFIRMED); the basis was measured at load average 37 to 40, so
whatever that effect is at that load is in the numbers. `RUSAGE_CHILDREN` counts only children
that were waited for; a grandchild the guard did not wait for would not be counted (the guard
starts none).

## Pre-existing items and false positives (I1)

The brief asked to report and track PE-7, PE-8 and the Y06 false positive, and to fix them only
if the fix is class-wide, cheap and safe. PE-7 and PE-8 fell out of the same input rule (they are
the same class), so they are fixed and covered by RED tests; the Y06 false positive is kept and
tracked. Round 3 found further holes on the way (PE-9 to PE-21; PE-20 partly in this round's own
first evidence run) and one over-block in the survey (PE-22). Every row below names the probe that carries it; the INFO probes print their
verdict on every run of the case test, so a change is seen.

Fixed in round 3 (RED on bd0036bd, da3ac484 or this round's first evidence run `fix9`, GREEN now):

| Id | Shape | Probes |
|---|---|---|
| PE-6 | a compound command fed by a pipe, `\|&`, a here-string or a closer redirection, whose inner statement is a stdin shell | B01 to B35, B40, B41, Set B |
| PE-7 | after a state risk (labels off), an alternation arm `cd /` was read as a pipeline element and its cwd put back, so a later relative delete of `home` was allowed | C10 to C15, B42 |
| PE-8 | a literal piped into a case whose arm runs `xargs rm -rf`, with an allow marker: class V, downgraded by the marker (the single-pattern twin was class P) | B36, B37 |
| PE-9 | a case pattern that starts with `(` (`case x in (b) ...` on one line): the arm body was not read | B38, B39 |
| PE-13 | `cat <<< S \| sh`: the here-string was read as a heredoc (its literal was lost) | B50 to B57, B59, B60, N23, N24 |
| PE-14 | `cat<<<S\|sh`, `sh<file`: an unquoted `<` with no space before it was not an operator | B58, N25 |
| PE-15 | a heredoc reaching a shell inside a substitution body (`cat <<E \| tee >(sh)`, `\| echo "$(sh)"`, `tee >(sh) <<E`, a heredoc on a compound's closer or a function call reaching a `$( )`) | B61 to B78, N26 to N33 |
| PE-20 | a pipe followed by a `< path` that names the standard input (`L \| { :; sh; } < /dev/stdin`, `L \| sh < /dev/fd/0`, a symlink to `/dev/stdin`, in a closer, a body statement, an arm, a function body or a `$( )`). The compound shapes were allowed by bd0036bd and da3ac484; the plain shapes were blocked by them and allowed by this round's first evidence run (`fix9`), see [PE-20](#pe-20-a-path-that-names-the-standard-input) | B79 to B91, F01 to F10 (fail closed), N34 to N36, N38 |
| PE-21 | `<>` and `<&` written as their own word (`L \| sh 3<> file`, `L \| sh <& 0`): the target was read as a script operand of `sh`, so the piped literal was never read | B92, B93, N37 |

Kept and tracked (round 3 makes none of them worse than da3ac484; PE-19 is a change of rounds 1 and 2
against bd0036bd, see its row; each needs its own item, §11.4.202):

| Id | Shape | Verdict base / r2 / round 3 | Probe |
|---|---|---|---|
| PE-1 to PE-5 | confirmed pre-existing by the round-2 review | unchanged | I01 to I07 |
| PE-10 | a `cd` inside a piped brace group does not reach the next statement in the group | allow / allow / allow | I12 |
| PE-11 | the cwd effect of an arm after a paren pattern list `(a\|b)` is lost | allow / allow / allow | I13 |
| PE-12 | an unassigned or computed variable fed to `sh` by a here-string, an `echo`/`printf` pipe or a heredoc (`sh <<< $x`) is allowed (class U would be the honest verdict) | allow / allow / allow | inventory row d29 (`out/explore0_fix10.txt`) |
| PE-16 | a case inside a substitution body (`tee >(case "$m" in b) sh ;; esac)`) ends the body at its first pattern `)`; any producer, single pattern too (a parser limit of `balanced_subst`) | allow / allow / allow | I14 |
| PE-17 | a heredoc reaching a function that a later stage calls inside `$( )` (`cat <<E \| echo "$(f)"`, f runs sh): heredoc routes are found from the text, and a function called in a substitution is not followed | allow / allow / allow | I15 (its literal twin I16 is blocked: the input rule reaches the function body) |
| I09 | `sh <(literal)`: a process substitution used as a script FILE is not analysed | allow / allow / allow | I09 |
| PE-18 (I10 is one row of it) | a literal that reaches the shell through a SECOND reader (`( cat ) <<< S \| sh`, `{ cat; } <<< S \| sh`, `tee <<< S \| sh`, `cat < <(P) \| sh`, `P \| cat \| sh`, into any consumer) is read as unknown output: class U, so an allow marker lifts it, where class P would be right; a heredoc through `cat` into `xargs` is class V | mostly allow (27 of the 41 producer-side cells) / mostly allow / class U or V in all 41 cells | I10; producer inventory (`out/producers_score_fix10.txt`, the 41 `CLS` cells); `out/probe_extra.txt` rows `pe18_*` |
| PE-19 | the strict reader does not mark a `for` loop variable as a state risk. For the names the lower-cased risk-text list holds (`BASH_COMPAT`, `BASH_ENV`, `SHELLOPTS`, `BASHOPTS`, `POSIXLY_CORRECT`, alias words) the text check turns the labels off anyway (this is what kills RV12); for the other names `_alt_risky_name` lists (`PS4`, `ENV`, `PROMPT_COMMAND`, `BASH_CMDS`, `BASH_ARGV0`, ...) `for PS4 in x; do :; done` before an alternation case leaves the labels on. Of 19 routes that set or unset `PS4` (measured on round 3), `for` is the only one the reader misses. No parse change is known for these names (UNCONFIRMED), so no unsafe verdict is shown: with nothing piped the case is allowed, as it is with no risk at all | block (class U; bd0036bd labels nothing) / allow / allow | `out/risk_names.txt` part `pe19` (row `for`); a candidate fix is one check in the reader's `for_name` state, not applied here to keep the diff to the C1 class |

False positives (the guard blocks text that a real shell does not run as a delete):

| Shape | base / round 3 | Note |
|---|---|---|
| Y06: a `cd /` in a function called inside `$( )` moves the guard's cwd, although the subshell does not | probe I08 (alternation form): allow on bd0036bd, class P on da3ac484 and round 3 | the mechanism is older: Y06n, the same shape without any case, is class P on bd0036bd (round-2 review; `out/rv_sets_fix10.tsv`). Rounds 1 and 2 made the alternation arm reach it; round 3 does not change it |
| I11: nothing piped, a clause `(a\|b) { :; sh; }` | allow / class U | new in round 3, fail closed (overridable): when the case has no input, the pipe reading of an unlabelled bar is kept |
| `P \| ! { :; sh; }` and `P \| time { :; sh; }` (inventory rows `neg_bang`, `time_brace`, 14 cells) | allow / class P (class U for the 2 cells whose producer is a function) | new in round 3. Both are syntax errors in bash 5.3.9 and dash (`syntax error near unexpected token`, rc 2, measured in this session): `!` and `time` are only reserved at the start of a pipeline. The frame reader skips them like reserved words, so the brace group is fed by the pipe. Blocking text that does not parse is harmless, but it is class P, so a marker does not lift it |
| `case "$m" in (a\|b) { :; sh; } ;; esac` with nothing piped, a file, or `< /dev/stdin` with nothing piped (`clP_brace`, 3 cells) | allow / class U | the I11 shape in the inventory |
| `{ case "$m" in a\|b) sh ;; esac; }` with nothing piped, a file, or `< /dev/stdin` with nothing piped (`nest_brace_case`, 3 cells) | class U / class U | pre-existing |
| `cat <<'E' \| echo "$(sh -c 'echo x')"` (pe15 row `dsub_stage_sh_c`) | allow / class P | new with PE-15: any shell started with `-c` in a substitution body counts as reading the heredoc. The same over-approximation was already there for a pipeline stage (`cat <<'E' \| sh -c 'echo x'` is class P on bd0036bd) |
| `tee >(sh) >/dev/null < /tmp/r3_no_such_file; wait`: a writer whose own input is a file (pe15 row `tee_owner_file`) | allow / class U | by design: the `>( )` body reads what `tee` reads, and a file's content is unknown (fail closed, overridable). Note the asymmetry: `sh < file` on its own stays allowed, as on bd0036bd (a script file is not analysed, like I09); see `out/probe_extra.txt` rows `sh_file_alone`, `lit_sh_file` |
| PE-20, fail closed: a literal piped into a statement or compound whose own `< path` is a real file (`L \| { :; sh; } < file`, rows F01 to F10; inventory cells with expectation F; the 44 fail-closed rows of `out/probe_devstdin_score_fix10.txt`) | class P for F02 to F05 and F10, class U for F08, allow for F01, F06, F07, F09 / class P | by design: a path may name the standard input, and the text cannot tell. Class P, so a marker does not lift it. A script that really means a file can drop the pipe (nothing is lost: the shell never reads it) |
| PE-22: a loop fed by a heredoc whose body runs a shell with a script operand inside `$( )` (`while read -r l; do out="$(bash "$gate" ...)"; done <<'M'`; the survey file `scripts/gates/cm_installer_no_push_no_force_mutation_test.sh`; `out/fp_installer.txt`) | allow / class V | the reading is older: bd0036bd and round 2 block the same loop when `bash FILE` is not inside `$( )` (class V). Round 3's input rule gives the loop's input to `$( )` bodies (PE-6), so the reading now reaches this file. In bash and dash the heredoc does not run (twins in `out/fp_installer.txt`; control `bash -s` runs it). The guard cannot see what the script file does with its input, so the reading is kept and tracked; a marker lifts class V |

## Changed code

`git diff --numstat` of the first commit's two code files (the bypass suite is unchanged in that
commit):

| File | against da3ac484 (round 2): added / removed | against bd0036bd (before the vehicle): added / removed |
|---|---|---|
| `scripts/hooks/guard-destructive-paths.py` | 535 / 41 | 1267 / 37 |
| `scripts/hooks/test_guard_case_alternation.py` | 434 / 0 | 1009 / 0 |

The guard grows by 494 net lines in this round. The new module block (the frame reader and its
helpers, comments included) is lines 1218 to 1451 of the guard, 234 lines; the rest is the input
functions inside `_analyse`, the heredoc pass and the smaller changes listed below.

Note for whoever merges this with `vehicle/guard-pe-g1` (it changes the same guard file): the
round-3 code is one new block of module functions placed after `_alt_statement`, two new module
functions next to the functions they extend (`balanced_subst_kinds` after `balanced_subst`,
`psub_words` after `subst_placeholders`), plus changes inside `_analyse` (the statement loop and
the heredoc pass). The other touched functions change by a few lines each.

New module functions (the first four in one block after `_alt_statement`):

| Function | What it does |
|---|---|
| `_blank_struct(s)` | the text with quotes, `${ }`, `$( )`, `<( )`, `>( )`, `$(( ))` and backticks blanked to `_`, so only structural words and operators remain at their offsets |
| `_input_redir(raw, blank, paths=True)` | the LAST standard-input redirection of a text (`here`, `heredoc`, `psub`, `file`, `fd`); `<&0` changes nothing; only descriptor 0 counts; with `paths=False` (a consumer's own input, PE-20) a `< path` or `<> path` is skipped, so an earlier redirection or none stands |
| `_skip_case_pattern(toks, i)` | the index after a case pattern `(? word... )` |
| `_stdin_frames(segs)` (with `push`, `pop`) | the compound commands of a statement list: kind, opener, closer, lead, function body, closer redirection (read with `paths=False`: a closer `< path` gives none), opening separator; plus the enclosing frames of each statement and the cut where a closer redirection (any, a path too) ends a statement |
| `balanced_subst_kinds(text)` (placed after `balanced_subst`) | like `balanced_subst`, but says for each body whether it is a `>( )` (fed by its writer) |
| `psub_words(s)` (placed after `subst_placeholders`) | replaces each unquoted `<( )` / `>( )` that starts a word by `/dev/fd/63`, so `sh < <(P)` reads as `sh < /dev/fd/63` and the body no longer leaks into the words (`sh x)`) |

New functions inside `_analyse`:

| Function | What it does |
|---|---|
| `lit_desc`, `here_desc`, `psub_desc`, `redir_desc` | the producer descriptor of an `echo`/`printf` literal, a here-string, a `< <( )` body and a redirection |
| `writer_desc(seg_text, pin)` | what a statement writes into its `>( )` bodies (tee and cat: their own last input redirection, else the pipe; echo and printf: their literal; anything else: unknown) |
| `stdin_of(k, ...)` | the input of statement k: its own last input redirection that is not a path (PE-20), else (for a pipeline element) its pipe, a function definition there giving nothing and a compound it opens with a closer redirection taking that redirection |
| `enclosing(chain)` | the input from the compounds around a statement, innermost out, stopping at a function body; at the outside the input of the function call, `eval`, `sh -c` or `$( )` this text runs in |
| `subst_shell(t, owner, d)` (heredoc pass) | whether a substitution body that reads the heredoc starts a shell (PE-15) |

Changed existing code:

| Where | Change |
|---|---|
| `_analyse`, statement loop | each statement gets its input from `stdin_of` / `enclosing` (one rule for every compound kind); `maybe_arm` / `armbar` keep the case's input on an unlabelled bar that is a pattern bar; the producer `cat` reads its last input redirection (PE-13) |
| `_analyse`, heredoc pass | `subst_shell` / `psub_shell`: substitution bodies of later stages, called functions and compounds fed by the heredoc, and the owner's own `>( )`; a heredoc that feeds a shell takes precedence over the script-file reading of `cat`/`tee` |
| `run_string` | an optional `stdin` descriptor for `eval`, `sh -c` and function calls |
| `_ALT_ARM`, the second-reading loop in `run` | PE-7: an unlabelled possible arm is read the other way round (cwd put back first, kept second), and the mixed readings are added |
| `_AltTrack.ok`, `_alt_statement` | comments only (N1: RV01 and RV11 checks documented, kept) |
| `segment` | a pipeline stage that opens a compound command passes the heredoc to every statement inside it (`cat <<E \| while read -r l; do sh; done`) |
| `balanced_subst`, `_balanced_subst_cached` | the cache keeps, per body, whether it is a `>( )`; `balanced_subst` returns the bodies as before |
| `CASE_RE` (module constant after `_in_quotes`) | a case pattern may start with `(` (`case x in (b) ...`, PE-9) |
| `_words_of_cached` | words are read after `psub_words`; a `<>` or `<&` written as its own word (with an optional descriptor number) is an operator that takes its target, so the target is no operand (PE-21); `<<` and `<<-` are left to the heredoc reader |
| `_hiding_head` | a case header and an arm pattern before the command word are skipped like reserved words (`g() { case $1 in b) sh ;; esac; }` was read as inert, so `P \| g b` was never analysed); `time -p` is skipped |
| `State` | a new field `stdin`: the input the analysed text inherits (function call, `eval`, `sh -c`, `$( )`) |

Exact line ranges: `out/guard_diff_r2.txt` (the full `git diff da3ac484` of the guard).

The M1 commit changes one code file, `scripts/hooks/test_guard_bypasses.py`: 62 added, 35 removed
lines against bc47965c (the same against da3ac484 and bd0036bd: no earlier commit of the vehicle
touches it). New functions `guard_cpu_run` and `cpu_of` after `run`; changed: the R4, R5 and R6
budget checks, `timed_check`, `r2` (the timed path; an untimed failure says `untimed`), eight
limits with a comment that names their basis, and `import resource`. Nothing else in the suite
changes, so its 2429 checks are the same checks.

## Honest boundaries and UNCONFIRMED items

- The guard is a text scan, not a security boundary (§11.4.287(E) stands). This round makes the
  reading of compound input agree with bash on the shapes measured; it does not prove any script
  safe, and it adds no claim of full shell coverage.
- The evidence is gate-logic evidence (§11.4.289(C)(2)): verdicts of the guard on given text,
  plus harmless shell twins that show which shapes a real shell runs. No destructive text was
  ever run.
- The input routes were enumerated by two inventories (consumer side and producer side, with
  control needles on the twins). An inventory lists the routes its author thought of; a route
  outside it is not covered by this evidence (§11.4.118). The producer-side inventory was added
  in this round after the consumer-side one missed PE-13 and PE-14, and found PE-15 only when the
  `$( )`, backtick and `<( )` consumers were added: the class is wider than the first list.
  PE-20 is the same lesson inside this round: the first full evidence run (`fix9`) passed every
  check and every inventory cell, and a `< /dev/stdin` after the pipe, which no list had, was
  allowed. It was found by this fixer, not by a reviewer, and only because the twin oracle of a
  `< missing-file` cell was questioned (a twin that does not run the literal because a FILE is
  missing proves nothing about a path that names the pipe).
- The twin oracle has blind spots, each now covered by an explicit check: a twin that runs into
  its timeout (`out/twin_timeouts_fix11.txt`: re-runs every allowed row's twin and counts
  timeouts), a twin whose output a `$( )`, backtick, `>( )` or `> file` swallows
  (`out/capture_check_fix11.txt`), and a `< missing-file` twin (the F expectation above).
- Heredoc routes are found by the heredoc pass from the text (owner, later stages, called
  functions, substitution bodies), not by carrying the heredoc as an input descriptor through the
  same rule as the other inputs. PE-17 (a function called inside a later stage's `$( )`) is one
  route this misses. The structural follow-up, a heredoc descriptor that carries its body through
  `stdin_of` / `enclosing` (§11.4.250: the heredoc pass is a heuristic next to the rule), is
  tracked, not done, to keep this diff smaller.
- PE-16: `balanced_subst` ends a substitution body at the first unbalanced `)`, which is a case
  pattern's `)` when the body holds a case. Any check that reads substitution bodies inherits it.
  Not fixed (a parser change outside this item).
- Over-approximations that block more than bash runs: a shell started with `-c` in a later stage
  or a substitution body counts as reading the heredoc; `!` and `time` in the middle of a
  pipeline (a syntax error in bash and dash) are skipped like reserved words; a bracket test
  `[[ a<b ]]` is read as an input redirection. They fail closed. The `!` / `time` rows are
  class P, so a marker does not lift them.
- The per-kind arm readings (PE-5, pre-existing): two arms of the same kind that both move the
  cwd are read only both kept or both put back, not each combination.
- UNCONFIRMED: that `h_pipe` (RV06) is unreachable for every input; measured unreachable by every
  probe set, test and survey file, and kept as a defensive check.
- UNCONFIRMED: the twin oracle's verdicts are for bash 5.3.9 and dash on this host; other shells
  (zsh, ksh, busybox sh) were not run.
- Timings in this document were taken on a shared host under load (load average recorded next to
  each); they compare guards on the same host at the same time and are not absolute figures.
- M1: the timed checks now compare CPU time, with limits from one host's measured basis; they
  catch a CPU-time growth of about twice the measured maximum or more, not a small slowdown, and
  a much slower host can fail them (UNCONFIRMED, no other host measured). Details in
  [M1](#m1-cpu-time-instead-of-wall-clock).

## Process incident: orphaned twin processes

The round-2 twin runner (`../probes/twins.py`) runs each twin with `subprocess.run(..., timeout=5)`.
On a timeout Python kills only the direct child. Twins whose pipeline forks a subshell with an
endless loop (`f | until false; do sh; done`, the harmless form of an inventory cell) left that
subshell running, re-parented to the user manager, forking a short-lived `sh` again and again.
The round-3 twin run of `batch7.sh` left 40 such twin scripts running under bash and dash (elapsed
time about 2 h 5 min when found). A first `probe_devstdin.py`, which still used plain
`subprocess.run`, left 16 more `sh` processes blocked on a pipe read (the `<>` rows; 3 to 9 min
old). They were found at 02:38 CET while looking for the cause of the host load, checked to be
this fixer's own before any signal (§11.4.174: parent the user manager, command line `bash` or
`dash` running a script inside this fixer's twin sandbox, or `sh` with its working directory in
this fixer's sandbox; pid > 1), and ended with SIGTERM by process id (none needed SIGKILL). The
load average was 83.21 at 02:38:32 and 44.46 at 02:39:44; other sessions also run on this host,
so not all of that drop is theirs. No other session's process was touched. The leak raised the
host load for those two hours, which slowed every run on the host, this round's timed checks
included (it is part of the load recorded next to the M1 wall-clock failure).

From then on every twin runs through `probes/twins_pg.py`: it loads `twins.py` unchanged and
replaces its `shell_run()` with one that starts each twin in a new session, sends SIGKILL to the
whole process group on a timeout while the leader is still unreaped (so the group id cannot be
reused; pid > 1 and not the runner's own group, §11.4.263), and marks every twin's environment so
`sweep()` can kill anything left (a background job) at exit. `probes/twins_pg_check.py` is its
control check (`out/twins_pg_check.txt`): the same results as `twins.py` on finishing twins, an
endless pipeline loop that leaves no marked process, a background job that only the sweep catches.
`inventory.py`, `producers.py` and `probe_devstdin.py` use the same runner. `batch9.sh` and
`batch10.sh` end by counting processes whose working directory is under this fixer's root: 1 at the end of batch9 (`out/batch9.load`, 04:49:57; the script did not record which process it was, a later listing found none, so its identity is UNCONFIRMED, possibly the shell this fixer used to read the results from inside the root) and 0 at the end of batch10 (`out/batch10.load`, 05:39:47), which ran the mutant re-runs and the suites.

## Files

Every file below except `m1/*.py` (written in place) was copied from the fixer's scratch area by
`probes/pack_evidence.py` with the scratch path replaced by `<scratchpad>`; `SHA256SUMS` in this directory lists them. Every probe sends
its destructive texts to the guard as JSON on stdin, built in Python; only harmless twins are run by a
shell. Names follow the census of `scripts/run_full_suite.sh` (no `test`, `mutant`, `mutation`, `smoke`
or `selftest` in an evidence script's name), so the mutant generator and runner are packed as
`probes/variants_round3.py` and `probes/run_variants_round3.py`.

| Path | What it is |
|---|---|
| `probes/batch1.sh` to `probes/batch10.sh`, `probes/batch_post.sh` | the evidence runs in order; `batch9.sh` is the first full run on the final guard, `batch10.sh` adds N39 to N44 and re-runs what reads the case test |
| `probes/h.py`, `probes/sel.py` | the harness (a guard copy, JSON on stdin, the verdict) and a selected-probe runner |
| `probes/inventory.py`, `probes/score.py`, `probes/frag_inventory.py` | the consumer-side class inventory, its join with the shell twins, its README table |
| `probes/producers.py` | the producer-side class inventory (cells, twins, guard verdicts, score) |
| `probes/explore0.py`, `probes/extra1.py`, `probes/extra2.py`, `probes/mix.py`, `probes/surv1.py`, `probes/surv2.py`, `probes/pe15.py`, `probes/probe_extra.py` | probe sets on bd0036bd, da3ac484 and round 3 (outputs `out/<set>_fix10.txt`, `out/pe15_fix10.txt`, `out/probe_extra.txt`) |
| `probes/rv/` | the reviewer's probe scripts `explore1.py` to `explore5.py` (byte-identical, `SOURCE_SHA256`) and the shim `glib.py` |
| `probes/sets_table.py`, `probes/changes.py` | the set A/B table and the verdict-change list |
| `probes/red_table5.py`, `probes/frag_red.py` | the RED/GREEN table of the case test and its family counts |
| `probes/variants_round3.py`, `probes/run_variants_round3.py`, `probes/variant_table.py` | the mutant generator (round-3 own mutants and the reviewer's RV01 to RV13), the runner, the mutant table |
| `probes/twins_pg.py`, `probes/twins_pg_check.py` | the process-group-safe twin runner (loads `../probes/twins.py`) and its control check |
| `probes/twin_timeouts.py`, `probes/capture_check.py` | the twin oracle's timeout and output-capture checks |
| `probes/probe_devstdin.py`, `probes/score_devstdin.py` | the PE-20 shapes with their harmless twins in bash and dash, and their count |
| `probes/pe21_words.py`, `probes/risk_names.py` | the word split of `<>` / `<&` (PE-21) and the risky-name routes (RV12, PE-19) |
| `probes/closer_redir_probe.py`, `probes/apply_n39.py`, `probes/newly_allowed_twins.py` | the closer-redirection verdicts behind N39 to N44, the script that adds them, the twins of the two newly allowed rows |
| `probes/fp_installer.py`, `probes/twins_summary.py` | the survey file behind PE-22 cut down to its shapes, with harmless twins in bash and dash; the counts of the twins JSON |
| `probes/suites_round3.sh`, `probes/survey_round3.py`, `probes/survey_compare.py` | the existing suites and gates, the survey of tracked shell files, the file-by-file comparison of surveys |
| `probes/fill_readme.py`, `probes/pack_evidence.py` | the README fragment filler and this packer |
| `out/batch9.load`, `out/batch10.load` | hashes of the guards and the case test, step exit codes, load average |
| `out/case_red7_<guard>.txt`, `out/case_green11.txt`, `out/red_table7.tsv` | the RED runs, the GREEN run, their table |
| `out/inventory_*.tsv`, `out/inventory_cells.json`, `out/score_fix10.txt`, `out/score_fix9.txt` | the consumer inventory: cells, verdicts per guard, twins, scores |
| `out/producers_*.tsv`, `out/producers_score_fix10.txt`, `out/producers_score_fix9.txt` | the producer inventory, per guard, and its scores |
| `out/rv_sets_fix10.tsv`, `out/rv_sets_fix9.tsv`, `out/sets_table_fix10.md` | the reviewer's sets on the three guards |
| `out/changes.tsv`, `out/changes.read.txt` | the verdict-change list and the rows read per set |
| `out/twins_fix11.txt`, `out/twins_fix11.json`, `out/twin_timeouts_fix11.txt`, `out/capture_check_fix11.txt`, `out/twins_pg_check.txt` | the shell twins of every case-test probe and the oracle checks |
| `out/probe_devstdin_fix10.txt`, `out/probe_devstdin_score_fix10.txt` | the PE-20 twins and counts |
| `out/variants_list.txt`, `out/variants/`, `out/variants_survivors/`, `out/variants_rv02_system/`, `out/variants_table.md` | the mutant list, the full mutant run, the survivors re-run on the final case test, RV02's system stage, the table |
| `out/suites_c1/`, `out/suites_c2/`, `out/suites_c3/` | the existing suites and gates: c1 is an earlier run (02:20, an earlier state of this round's guard and case test, 576 case checks) stopped after the bypass suite, kept as the record of the M1 wall-clock failure at load average 81; c2 ran in `batch9.sh`; c3 runs on the final case test in `batch10.sh` and is the result |
| `out/survey/`, `out/survey_compare.txt` | the survey of the 1257 tracked shell files on bd0036bd and round 3, and its comparison with the round-2 survey |
| `out/guard_diff_r2.txt` | `git diff da3ac484` of the guard |
| `m1/perf_texts_match.py`, `m1/perf_cpu.py`, `m1/limits_from_basis.py` | M1: the `ast` census of the suite's timed checks matched against the measured texts; the CPU and wall measurement of the 47 texts on two guards; the limit rule |
| `m1/cpu_vs_wall.py`, `m1/m1_variants.py`, `m1/failure_lines.py` | M1: the control needles of the CPU measure, its four broken variants, the FAIL lines of the changed paths printed on purpose |
| `out/m1/perf_texts_match_pre.txt`, `out/m1/perf_texts_match_post.txt`, `out/m1/perf_texts_match_final.txt` | the census on da3ac484's suite, on the CPU-time suite before the limit change, and on the final suite |
| `out/m1/perf_cpu.tsv`, `out/m1/perf_cpu.load`, `out/m1/perf_cpu.err`, `out/m1/limits_from_basis.txt` | the measured basis (3 rounds, two guards), its load average, its (empty) error output, the limit decision |
| `out/m1/cpu_vs_wall_pre.txt`, `out/m1/cpu_vs_wall_post.txt`, `out/m1/cpu_vs_wall_final.txt`, `out/m1/m1_variants.txt`, `out/m1/m1_variants_final.txt`, `out/m1/failure_lines.txt` | the measure's control needles on da3ac484's suite, before the limit change and on the final suite; the variants (3 before M1D was added, 4 on the final suite); the FAIL lines |
| `out/m1/suite_message_change.diff` | the last change to the suite (the `r2` FAIL message): the difference between the two suite files `failure_lines.txt` names by sha256 |
| `out/m1/suites_m1/`, `out/m1/suites_m1.run.txt` | the existing suites and gates on the final tree after the M1 commit, with the file hashes and the load average |
| `out/pe21_words.txt`, `out/risk_names.txt`, `out/closer_redir_probe.txt`, `out/newly_allowed_twins.txt`, `out/notes_round3.txt` | single-purpose outputs named in the text above |
| `out/closer_redir_probe.load`, `out/fp_installer.txt`, `out/twins_summary_fix11.txt`, `out/test_case_n39_diff.txt`, `out/frag_red7.txt` | the load average of the closer-redirection run, the PE-22 shapes and twins, the twin counts, the diff that added N39 to N44, the family counts of the RED table |
