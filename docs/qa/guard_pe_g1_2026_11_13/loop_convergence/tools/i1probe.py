import json,os,resource,subprocess,sys
G,ROOT=sys.argv[1],sys.argv[2]
for rel in ["scripts/fastcycle/consumers/migrate.sh","scripts/fastcycle/cycle/baseline_replay.sh","scripts/post_update_hook.sh","scripts/multitrack/multitrack_alias_orchestrator.sh","scripts/badges/compute_badges.sh"]:
    fp=os.path.join(ROOT,rel); body=open(fp,encoding="utf-8",errors="replace").read()
    h,_,r=body.partition("\n"); ti={"file_path":fp,"content":h+"\n# guardrails:allow i1 probe\n"+r}
    r0=resource.getrusage(resource.RUSAGE_CHILDREN)
    p=subprocess.run([sys.executable,"-I",G],input=json.dumps({"tool_name":"Write","tool_input":ti}),capture_output=True,text=True)
    r1=resource.getrusage(resource.RUSAGE_CHILDREN)
    b=[l for l in p.stderr.splitlines() if "BLOCKED" in l]
    print(rel,p.returncode,"%.2fs"%(r1.ru_utime-r0.ru_utime+r1.ru_stime-r0.ru_stime),(b[0][:230] if b else "-"),flush=True)
