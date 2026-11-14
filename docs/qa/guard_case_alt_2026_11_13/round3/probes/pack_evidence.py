"""pack_evidence.py - copy the round-3 probes and outputs from the scratch work area into the repository's
round-3 evidence directory, with the scratch path prefix replaced by `<scratchpad>`.

Usage: python3 -I pack_evidence.py W DEST
  W    the scratch work area (it holds probes/, out/, mut/, g/)
  DEST docs/qa/guard_case_alt_2026_11_13/round3 inside the repository
Copies only the files listed below (no debugging scripts, no backups, no caches); a listed file that is
missing is reported and the exit status is 1. Renames: mut/mutants3.py -> probes/variants_round3.py,
mut/run_mut.py -> probes/run_variants_round3.py, mut/mutants10_list.txt -> out/variants_list.txt,
mut/out10/ -> out/variants/, mut/out11/ -> out/variants_survivors/ (the survivors of out10 re-run on the
final case test), mut/out11_rv02_system/ -> out/variants_rv02_system/ (the census of
scripts/run_full_suite.sh counts script names containing test, mutant, mutation, smoke or selftest).
The M1 commit adds out/m1/ (copied whole, caches left out); its scripts are written in DEST/m1/ directly.
"""
import os
import re
import shutil
import sys

W, DEST = sys.argv[1], sys.argv[2]
SCRATCH = os.path.dirname(os.path.abspath(W))

PROBES = ["h.py", "inventory.py", "producers.py", "score.py", "explore0.py", "extra1.py", "extra2.py", "mix.py",
          "surv1.py", "surv2.py", "pe15.py", "sel.py", "red_table5.py", "pack_evidence.py", "probe_extra.py",
          "changes.py", "variant_table.py", "twin_timeouts.py", "sets_table.py", "fill_readme.py", "risk_names.py",
          "twins_pg.py", "twins_pg_check.py", "capture_check.py", "probe_devstdin.py", "score_devstdin.py",
          "frag_red.py", "frag_inventory.py", "pe21_words.py", "newly_allowed_twins.py", "closer_redir_probe.py",
          "apply_n39.py", "survey_compare.py", "fp_installer.py", "twins_summary.py"] + \
         ["batch%d.sh" % i for i in range(1, 11)] + ["batch_post.sh"]
RV = ["explore1.py", "explore2.py", "explore3.py", "explore4.py", "explore5.py", "glib.py", "SOURCE_SHA256"]
OUT_RE = re.compile(r"^(case_red7_\w+\.txt|case_green11\.txt|red_table7\.tsv|twins_fix11\.(txt|json)"
                    r"|producers_(base|r2|fix_precat|fix8|fix9|fix10|twins)\.tsv|producers_score_fix(9|10)\.txt"
                    r"|inventory_(base|r2|fix9|fix10|twins)\.tsv|inventory_cells\.json|score_fix(9|10)\.txt"
                    r"|(explore0|extra1|extra2|mix|surv1|surv2)_fix10\.txt|pe15_fix10\.txt|rv_sets_fix10\.tsv"
                    r"|sets_table_fix10\.md|batch(9|10)\.load|probe_extra\.txt|guard_diff_r2\.txt|risk_names\.txt"
                    r"|twin_timeouts_fix11\.txt|capture_check_fix11\.txt|twins_pg_check\.txt|changes\.tsv"
                    r"|rv_sets_fix9\.tsv|newly_allowed_twins\.txt|closer_redir_probe\.(txt|load)|survey_compare\.txt"
                    r"|changes\.read\.txt|probe_devstdin_fix10\.txt|probe_devstdin_score_fix10\.txt"
                    r"|pe21_words\.txt|variants_table\.md|notes_round3\.txt|fp_installer\.txt|test_case_n39_diff\.txt|twins_summary_fix11\.txt|frag_red7\.txt)$")


def norm(data):
    return data.replace(SCRATCH.encode(), b"<scratchpad>")


def put(src, dst):
    if not os.path.isfile(src):
        print("MISSING", src)
        return False
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    with open(src, "rb") as fh:
        data = fh.read()
    with open(dst, "wb") as fh:
        fh.write(norm(data))
    shutil.copymode(src, dst)
    return True


def main():
    ok = True
    for f in PROBES:
        ok &= put(os.path.join(W, "probes", f), os.path.join(DEST, "probes", f))
    for f in RV:
        ok &= put(os.path.join(W, "probes", "rv", f), os.path.join(DEST, "probes", "rv", f))
    ok &= put(os.path.join(W, "mut", "mutants3.py"), os.path.join(DEST, "probes", "variants_round3.py"))
    ok &= put(os.path.join(W, "mut", "run_mut.py"), os.path.join(DEST, "probes", "run_variants_round3.py"))
    ok &= put(os.path.join(W, "mut", "mutants10_list.txt"), os.path.join(DEST, "out", "variants_list.txt"))
    n = 0
    for f in sorted(os.listdir(os.path.join(W, "out"))):
        if OUT_RE.match(f):
            ok &= put(os.path.join(W, "out", f), os.path.join(DEST, "out", f))
            n += 1
    for src, dst in (("out10", "variants"), ("out11", "variants_survivors"),
                     ("out11_rv02_system", "variants_rv02_system")):
        vdir = os.path.join(W, "mut", src)
        if not os.path.isdir(vdir):
            print("MISSING", vdir)
            ok = False
            continue
        for f in sorted(os.listdir(vdir)):
            ok &= put(os.path.join(vdir, f), os.path.join(DEST, "out", dst, f))
    for d in ("suites_c1", "suites_c2", "suites_c3", "survey"):
        sdir = os.path.join(W, "out", d)
        if os.path.isdir(sdir):
            for f in sorted(os.listdir(sdir)):
                ok &= put(os.path.join(sdir, f), os.path.join(DEST, "out", d, f))
        else:
            print("MISSING", sdir)
            ok = False
    # the M1 commit: every output under out/m1 (the suites run after it included), caches left out
    m1 = os.path.join(W, "out", "m1")
    if not os.path.isdir(m1):
        print("MISSING", m1)
        ok = False
    for root, dirs, files in os.walk(m1):
        dirs[:] = sorted(d for d in dirs if d != "__pycache__")
        for f in sorted(files):
            src = os.path.join(root, f)
            ok &= put(src, os.path.join(DEST, "out", "m1", os.path.relpath(src, m1)))
    print("outputs copied:", n)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
