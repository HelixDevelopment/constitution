s#out=$(PRC_U="$u" PRC_H="$HOME_VAL" awk -F'\\t' '#out=$(PRC_U="$u" PRC_H="$HOME_VAL" LC_ALL=C.UTF-8 awk -F'\\t' '#
s#if(bc(pre,"\[A-Za-z0-9\]") \&\& bc(post,"\[A-Za-z0-9\]")) return 1#if(bc(pre,"[[:alnum:]]") \&\& bc(post,"[[:alnum:]]")) return 1#
