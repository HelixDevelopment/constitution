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
| 12 | destructive command in the arm body | 0 | 2/P,U | 2/P | 2/P,U | 2/P | ALLOW-FLIP |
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
