s#if(bc(pre,"\[A-Za-z0-9\]") \&\& bc(post,"\[A-Za-z0-9\]")) return 1#if(bc(pre,"[A-Za-z0-9]") \&\& bc(post,"[A-Za-z0-9\\200-\\377]")) return 1#
