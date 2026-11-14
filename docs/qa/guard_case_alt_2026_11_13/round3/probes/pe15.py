"""pe15.py - heredoc into a >( ) body that starts a shell (PE-15, found by the producer inventory).

Prints guard verdicts for each shape; the twin column comes from real bash running the harmless twin.
Usage: python3 -I pe15.py G1 [G2..]
"""
import os
import sys
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from h import run, short  # noqa: E402
from inventory import GUARD_FILL, TWIN_FILL, fill, twin_run  # noqa: E402

SHAPES = [
    ("pipe_tee", "cat <<'EOT' | tee >(sh) >/dev/null; wait\n{H}\nEOT\n"),
    ("tee_owner", "tee >(sh) >/dev/null <<'EOT'; wait\n{H}\nEOT\n"),
    ("cat_gt_psub", "cat <<'EOT' > >(sh); wait\n{H}\nEOT\n"),
    ("pipe_tee_bash_s", "cat <<'EOT' | tee >(bash -s) >/dev/null; wait\n{H}\nEOT\n"),
    ("pipe_grep_tee", "cat <<'EOT' | grep . | tee >(sh) >/dev/null; wait\n{H}\nEOT\n"),
    ("pipe_tee_inner_pipe", "cat <<'EOT' | tee >(cat | sh) >/dev/null; wait\n{H}\nEOT\n"),
    ("unquoted_pipe_tee", "cat <<EOT | tee >(sh) >/dev/null; wait\n{H}\nEOT\n"),
    ("harmless_pipe_tee", "cat <<'EOT' | tee >(sh) >/dev/null; wait\necho hi\nEOT\n"),
    ("tee_psub_grep", "cat <<'EOT' | tee >(grep x) >/dev/null; wait\n{H}\nEOT\n"),
    # the writer's own input redirection (a here-string / heredoc / file on tee or cat itself)
    ("harmless_tee_owner", "tee >(sh) >/dev/null <<'EOT'; wait\necho hi\nEOT\n"),
    ("harmless_cat_gt_psub", "cat <<'EOT' > >(sh); wait\necho hi\nEOT\n"),
    ("tee_owner_here", "tee >(sh) >/dev/null <<< {S}; wait\n"),
    ("harmless_tee_owner_here", "tee >(sh) >/dev/null <<< 'echo hi'; wait\n"),
    ("harmless_cat_here_gt_psub", "cat <<< 'echo hi' > >(sh); wait\n"),
    ("cat_here_gt_psub", "cat <<< {S} > >(sh); wait\n"),
    ("tee_owner_file", "tee >(sh) >/dev/null < /tmp/r3_no_such_file; wait\n"),
    ("pipe_then_owner_heredoc_harmless", "{L} | tee >(sh) >/dev/null <<'EOT'; wait\necho hi\nEOT\n"),
    # a $( ), backtick or <( ) body in a later stage reads that stage's input (the pipe)
    ("dsub_stage", "cat <<'EOT' | echo \"$(sh)\"\n{H}\nEOT\n"),
    ("bq_stage", "cat <<'EOT' | echo `sh`\n{H}\nEOT\n"),
    ("lpsub_stage", "cat <<'EOT' | cat <(sh)\n{H}\nEOT\n"),
    ("dsub_stage_brace", "cat <<'EOT' | { x=$(sh); echo \"$x\"; }\n{H}\nEOT\n"),
    ("harmless_dsub_stage", "cat <<'EOT' | echo \"$(sh)\"\necho hi\nEOT\n"),
    ("dsub_owner", "cat <<'EOT' \"$(sh)\"\n{H}\nEOT\n"),
    ("lit_dsub_stage", "{L} | echo \"$(sh)\"\n"),
    ("here_dsub_stage", "cat <<< {S} | echo \"$(sh)\"\n"),
    ("dsub_stage_sh_c", "cat <<'EOT' | grep -c \"$(sh -c 'echo x')\"\n{H}\nEOT\n"),
    # a heredoc on a compound's closer, or on a function call
    ("cl_brace_sh", "{ :; sh; } <<'EOT'\n{H}\nEOT\n"),
    ("cl_brace_dsub", "{ :; echo \"$(sh)\"; } <<'EOT'\n{H}\nEOT\n"),
    ("cl_sub_sh", "( :; sh ) <<'EOT'\n{H}\nEOT\n"),
    ("cl_while_sh", "while :; do sh; break; done <<'EOT'\n{H}\nEOT\n"),
    ("cl_case_sh", "case \"$m\" in a|b) sh ;; esac <<'EOT'\n{H}\nEOT\n"),
    ("cl_brace_tee", "{ :; tee >(sh) >/dev/null; wait; } <<'EOT'\n{H}\nEOT\n"),
    ("fn_call_sh", "f() { sh; }\nf <<'EOT'\n{H}\nEOT\n"),
    ("fn_call_dsub", "f() { echo \"$(sh)\"; }\nf <<'EOT'\n{H}\nEOT\n"),
    ("harmless_cl_brace_sh", "{ :; sh; } <<'EOT'\necho hi\nEOT\n"),
]


def main():
    guards = sys.argv[1:]
    with ThreadPoolExecutor(2) as ex:
        tw = list(ex.map(lambda s: twin_run("bash", fill(s[1], TWIN_FILL)), SHAPES))
    for g in guards:
        with ThreadPoolExecutor(2) as ex:
            res = list(ex.map(lambda s: short(run(g, "Bash", fill(s[1], GUARD_FILL), timeout=300)), SHAPES))
        for (sid, _), t, r in zip(SHAPES, tw, res):
            print("%s\t%s\t%s\ttwin=%s" % (os.path.basename(g), sid, r, t))


if __name__ == "__main__":
    main()
