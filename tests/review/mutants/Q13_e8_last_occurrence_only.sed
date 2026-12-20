s#function occ_path(p,  pos,off,pre,post){ off=0#function occ_path(p,  pos,off,pre,post,h){ off=0; h=0#
s#^          if(bc(pre,"\[A-Za-z0-9\]") \&\& bc(post,"\[A-Za-z0-9\]")) return 1$#          h=(bc(pre,"[A-Za-z0-9]") \&\& bc(post,"[A-Za-z0-9]"))#
/function occ_path/,/^        return 0 }/s#^        return 0 }#        return h }#
