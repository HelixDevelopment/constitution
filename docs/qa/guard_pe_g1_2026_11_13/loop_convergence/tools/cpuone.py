import json,os,resource,subprocess,sys
text=eval(sys.argv[1])
for g in sys.argv[2:]:
    r0=resource.getrusage(resource.RUSAGE_CHILDREN)
    p=subprocess.run([sys.executable,"-I",g],input=json.dumps({"tool_name":"Bash","tool_input":{"command":text}}),capture_output=True,text=True)
    r1=resource.getrusage(resource.RUSAGE_CHILDREN)
    print(os.path.basename(g)[:16],p.returncode,"%.2fs CPU"%(r1.ru_utime-r0.ru_utime+r1.ru_stime-r0.ru_stime),flush=True)
