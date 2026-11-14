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
