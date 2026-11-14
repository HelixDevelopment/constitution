import json,subprocess,sys,os
RM,RF,HM="r"+"m","-r"+"f","/ho"+"me"
MARK="# guardrails:allow loop-narrowing test\n"
D=lambda t:"%s %s %s"%(RM,RF,t)
SCR="/tmp/work/scratch"
ACC='acc=""\nfor g in a b c; do acc="$acc $(basename "$g")"; done\n'
C={"eval":ACC+'eval "$acc"\n'+D(SCR)+"\n",
 "bashc":ACC+'bash -c "$acc"\n'+D(SCR)+"\n",
 "cmdword":ACC+'$acc\n'+D(SCR)+"\n",
 "source":ACC+'. "$acc"\n'+D(SCR)+"\n",
 "pushd":ACC+'pushd "$acc"\n'+D("./b")+"\n",
 "export":ACC+'export HOME="$acc"\n'+D("~/x")+"\n",
 "inner":ACC+'x="$(cd "$acc" && pwd)"\n'+D('"$x"')+"\n",
 "inner2":ACC+'x="$(echo "$acc")"\n'+D('"$x"')+"\n",
 "inner3":ACC+'x=$(sh -c "$acc")\n'+D(SCR)+"\n",
 "find":ACC+'find "$acc" -delete\n',
 "xargs":ACC+'printf "%s" "$acc" | xargs '+RM+' '+RF+'\n',
}
for g in sys.argv[1:]:
    for k,t in C.items():
        p=subprocess.run([sys.executable,"-I",g],input=json.dumps({"tool_name":"Bash","tool_input":{"command":MARK+t}}),capture_output=True,text=True)
        cls="".join(sorted(set(l.split("class ")[1][0] for l in p.stderr.splitlines() if "class " in l and "BLOCKED" in l)))
        print(os.path.basename(g)[:14],k,p.returncode,cls)
