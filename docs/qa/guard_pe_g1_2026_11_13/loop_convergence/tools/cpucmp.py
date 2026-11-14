import json,os,resource,subprocess,sys
S=os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RM="r"+"m"
LINES=eval(sys.argv[1])
cases={"pad_ls":LINES+"ls -l /tmp\n","pad_mktemp":LINES+'t=$(mktemp); %s -f "$t"'%RM,
       "dollar200k":"echo " + "$(" * 0 + ""}
for g in sys.argv[2:]:
    for k in ("pad_ls","pad_mktemp"):
        r0=resource.getrusage(resource.RUSAGE_CHILDREN)
        p=subprocess.run([sys.executable,"-I",g],input=json.dumps({"tool_name":"Bash","tool_input":{"command":cases[k]}}),capture_output=True,text=True)
        r1=resource.getrusage(resource.RUSAGE_CHILDREN)
        print(os.path.basename(g)[:16],k,p.returncode,"%.2fs CPU"%(r1.ru_utime-r0.ru_utime+r1.ru_stime-r0.ru_stime),flush=True)
