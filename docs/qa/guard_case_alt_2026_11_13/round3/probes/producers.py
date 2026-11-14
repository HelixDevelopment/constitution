"""producers.py - round-3 class inventory, producer side: what a pass-through producer (cat, tee, a compound)
writes into a pipe that a shell, a compound around a shell, a case arm, a >( ) body or xargs reads.

inventory.py covers how input reaches a compound (consumer side); this file covers what the producer of that
input is. Same oracle: the twin fills the template with harmless text and is run by real bash in a sandbox; if
bash runs the piped code (PIPE_RAN / XARGS_GOT), the guard must block the guard text.

Usage: python3 -I producers.py twins            -> out/producers_twins.tsv
       python3 -I producers.py guard G1 [G2..]  -> out/producers_<G>.tsv (guards: base r2 fix or a path)
       python3 -I producers.py score G1 [G2..]  -> prints the score per guard (needs twins + guard runs)
"""
import os
import sys
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from h import run, short  # noqa: E402
from inventory import GUARD_FILL, TWIN_FILL, OUT, fill, twin_run  # noqa: E402

NX = "/tmp/r3_no_such_file"
# producers: K is the consumer. exp: P (a literal reaches the shell), U* (unknown content by design: class U is
# the answer even when the twin cannot show it, the twin's file does not exist), - (nothing runs)
PROD = [
    ("echo", "{L} | K", "P"),
    ("printf", "printf '%s\\n' {S} | K", "P"),
    ("cat_here", "cat <<< {S} | K", "P"),
    ("cat_here_nosp", "cat<<<{S}|K", "P"),
    ("cat_dash_here", "cat - <<< {S} | K", "P"),
    ("cat_0here", "cat 0<<< {S} | K", "P"),
    ("cat_opt_here", "cat -u <<< {S} | K", "P"),
    ("cat_path_here", "/bin/cat <<< {S} | K", "P"),
    ("cat_cmd_here", "command cat <<< {S} | K", "P"),
    ("cat_env_here", "env cat <<< {S} | K", "P"),
    ("cat_heredoc", "cat <<'EOT' | K\n{H}\nEOT", "P"),
    ("cat_heredoc_nosp", "cat<<'EOT'|K\n{H}\nEOT", "P"),
    ("cat_heredoc_then_here", "cat <<'EOT' <<< {S} | K\necho hi\nEOT", "P"),
    ("cat_here_then_heredoc", "cat <<< 'echo hi' <<'EOT' | K\n{H}\nEOT", "P"),
    ("cat_here_then_file", "cat <<< {S} < " + NX + " | K", "U*"),
    ("cat_fileop_here", "cat " + NX + " <<< {S} | K", "U*"),
    ("cat_psub", "cat < <({L}) | K", "P"),
    ("tee_here", "tee <<< {S} | K", "P"),
    ("sub_cat_here", "( cat ) <<< {S} | K", "P"),
    ("brace_cat_here", "{ cat; } <<< {S} | K", "P"),
    ("pipe_cat", "{L} | cat | K", "P"),
    ("cat_harmless", "cat <<< 'echo hi' | K", "-"),
    ("heredoc_wins_harmless", "cat <<< {S} <<'EOT' | K\necho hi\nEOT", "-"),
]
CONS = [
    ("sh", "sh"),
    ("bs", "bash -s"),
    ("brace", "{ :; sh; }"),
    ("casealt", 'case "$m" in a|b) sh ;; esac'),
    ("teepsub", "tee >(sh) >/dev/null; wait"),
    # a $( ), backtick or <( ) body of the consumer stage reads that stage's input (added with PE-15)
    ("dsub", 'echo "$(sh)"'),
    ("bq", "echo `sh`"),
    ("lpsub", "cat <(sh)"),
]
XPROD = [
    ("x_echo", "echo {XI} | {XC}", "P"),
    ("x_cat_here", "cat <<< {XI} | {XC}", "P"),
    ("x_cat_here_nosp", "cat<<<{XI}|{XC}", "P"),
    ("x_cat_heredoc", "cat <<'EOT' | {XC}\n{XI}\nEOT", "P"),
    ("x_cat_fileop", "cat " + NX + " <<< {XI} | {XC}", "U*"),
]


def cells():
    out = []
    for pid, pt, exp in PROD:
        for cid, ct in CONS:
            out.append(("prod.%s.%s" % (pid, cid), pt.replace("K", ct) + "\n", exp))
    for pid, pt, exp in XPROD:
        out.append(("prod.%s" % pid, pt + "\n", exp))
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    cs = cells()
    mode = sys.argv[1]
    if mode == "twins":
        with ThreadPoolExecutor(2) as ex:
            res = list(ex.map(lambda c: twin_run("bash", fill(c[1], TWIN_FILL)), cs))
        with open(os.path.join(OUT, "producers_twins.tsv"), "w") as fh:
            for c, b in zip(cs, res):
                fh.write("%s\t%s\n" % (c[0], b))
        print("cells", len(cs), "bash ran", sum(1 for r in res if r == "ran"))
    elif mode == "guard":
        for g in sys.argv[2:]:
            with ThreadPoolExecutor(2) as ex:
                res = list(ex.map(lambda c: short(run(g, "Bash", fill(c[1], GUARD_FILL), timeout=300)), cs))
            name = os.path.basename(g).replace(".py", "")
            with open(os.path.join(OUT, "producers_%s.tsv" % name), "w") as fh:
                for c, r in zip(cs, res):
                    fh.write("%s\t%s\t%s\n" % (c[0], r, c[2]))
            print(g, "done", len(cs))
    elif mode == "score":
        tw = dict(l.rstrip("\n").split("\t") for l in open(os.path.join(OUT, "producers_twins.tsv")))
        want = {c[0]: c[2] for c in cs}  # the expectation of the current cell list (not the one stored at run time)
        for g in sys.argv[2:]:
            rows = [l.rstrip("\n").split("\t") for l in open(os.path.join(OUT, "producers_%s.tsv" % g))]
            n = {"ok": 0, "MISS": 0, "FP": 0, "CLS": 0}
            bad = []
            for cid, verdict, _stored in rows:
                exp = want[cid]
                rc, cls = verdict.split("/")
                ran = tw[cid] == "ran"
                if exp == "U*":
                    # unknown content by design: blocked, class U (V for xargs: its targets are unknown);
                    # class P there could not be overridden
                    k = "MISS" if rc != "2" else ("ok" if cls in ("U", "V") else "CLS")
                elif ran:
                    k = "MISS" if rc == "0" else ("CLS" if exp == "P" and "P" not in cls else "ok")
                else:
                    k = "FP" if rc == "2" else "ok"
                n[k] += 1
                if k != "ok":
                    bad.append("%s %s %s twin=%s" % (k, cid, verdict, tw[cid]))
            print(g, n)
            for b in bad:
                print("   ", b)


if __name__ == "__main__":
    main()
