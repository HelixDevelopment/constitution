/function occ_path/,/^        return 0 }/s#index(substr(p,off+1),u)#index(tolower(substr(p,off+1)),tolower(u))#
