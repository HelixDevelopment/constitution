s#nxt=\${L\[\$((ridx+1))\]}; nxt=\${nxt,,}#nxt=${L[$((ridx+1))]}#
s#\[\[ \$nxt =~ \^co-authored-by\[\[:space:\]\]\*: \]\]#[[ $nxt =~ ^(co-authored-by|Co-Authored-By)[[:space:]]*: ]]#
