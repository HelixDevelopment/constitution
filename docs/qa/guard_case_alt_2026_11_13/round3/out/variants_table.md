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
