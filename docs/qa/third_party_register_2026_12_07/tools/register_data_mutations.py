#!/usr/bin/env python3
"""register_data_mutations.py -- fabricated-data mutants of the REAL register, run through a given checker.

Purpose
  The hermetic test proves the checker on fixtures; this tool proves it on the real register. It copies
  the tracked files of this repository (their work-tree content) into a scratch git repository, then
  for each data mutant: applies one fabrication to the copy (a fabricated row, a fabricated prose
  citation or link, a look-alike host, a fabricated TSV fork URL, a lenient SHA256SUMS name, ...),
  stages it, runs the given checker (copied into the repo copy at its own path) offline with the given anchor file, records whether the checker
  CAUGHT it (exit != 3) or let it SURVIVE (exit 3 PASS-OFFLINE), and restores the copy with
  `git reset --hard` + `git clean -fdq` (checked: the copy is clean again). A control run on the
  unmutated copy must give exit 3 first and again at the end.
  The mutants P1-P14 are the reviewer's round-4 data mutants (r4_mutants.py, part "data"), copied with
  their needles; A1-A6 are this round's own fail-closed recognition mutants.
Usage
  register_data_mutations.py [--checker <checker.py>] [--anchor <Constitution.md holding section 11.4.305>]
  Defaults: this repository's checker and Constitution.md. When the anchor file has no section 11.4.305
  heading the real register cannot reach PASS-OFFLINE, so the run SKIPs (last line
  "SKIP reason=artifact_not_yet_built", exit 77), the same closed section 11.4.69 code the full-suite
  row uses. The scratch copy is made under $TMPDIR (default /tmp) and removed on exit. No network.
Outputs
  the checker sha256, the anchor sha256, one line per mutant, a RESULT line.
Exit
  0 every mutant CAUGHT and both controls gave exit 3; 1 a mutant SURVIVED (or a needle is STALE);
  2 a control did not give exit 3 (BLIND); 77 SKIP (anchor heading absent); 64 usage.
Evidence class
  gate-logic (section 11.4.289(C)(2)): it proves the checker refuses these fabrications of the real
  register; it proves nothing about any upstream repository.
"""
import argparse
import hashlib
import os
import shutil
import subprocess
import sys
import tempfile

for _v in ("GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY "
           "GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE").split():
    os.environ.pop(_v, None)

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, "..", "..", "..", ".."))
REG = "docs/third_party/upstream_fork_register.md"
MAN = "docs/third_party/upstream_fork_register.sha256"
TSV = "docs/dependencies/upstream_forks.tsv"
EVD = "docs/qa/third_party_register_2026_12_07"
ENV = dict(os.environ, GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1",
           GIT_AUTHOR_NAME="fixture", GIT_AUTHOR_EMAIL="fixture@invalid",
           GIT_COMMITTER_NAME="fixture", GIT_COMMITTER_EMAIL="fixture@invalid")
FAB_ROW = ("| {id} | CON-424242 | reproduced-live | root-cause-found-with-evidence | zz fabricated component | "
           "github.com/zz-fab/zz-fabricated | fabricated finding with no evidence | "
           "docs/findings/msub-identity-defect.md | fabricated disposition | GPL-3.0 |")


def sh(args, cwd):
    return subprocess.run(args, cwd=cwd, env=ENV, capture_output=True, text=True)


class Stale(Exception):
    pass


def sub(path, old, new):
    s = open(path, encoding="utf-8").read()
    if s.count(old) != 1:
        raise Stale("needle found %d times: %r" % (s.count(old), old[:50]))
    open(path, "w", encoding="utf-8").write(s.replace(old, new, 1))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--checker", default=os.path.join(REPO, "scripts", "upstream_forks",
                                                      "check_upstream_fork_register.py"))
    ap.add_argument("--anchor", default=os.path.join(REPO, "Constitution.md"))
    try:
        a = ap.parse_args()
    except SystemExit as exc:
        return 0 if exc.code == 0 else 64
    checker, anchor = os.path.abspath(a.checker), os.path.abspath(a.anchor)  # checker: copied into the repo copy
    if not os.path.isfile(anchor) or not any(
            l.startswith("### \u00a711.4.305 \u2014") for l in open(anchor, encoding="utf-8")):
        print("anchor %s has no section 11.4.305 heading; the real register cannot pass offline" % os.path.relpath(anchor, REPO))
        print("SKIP reason=artifact_not_yet_built")
        return 77
    print("checker sha256=%s" % hashlib.sha256(open(checker, "rb").read()).hexdigest())
    print("anchor  sha256=%s" % hashlib.sha256(open(anchor, "rb").read()).hexdigest())
    files = [f for f in sh(["git", "ls-files", "-z"], REPO).stdout.split("\0") if f]
    with tempfile.TemporaryDirectory(prefix="tp_data_mut_") as d:
        for f in files:
            src = os.path.join(REPO, f)
            if os.path.isfile(src) and not os.path.islink(src):
                os.makedirs(os.path.dirname(os.path.join(d, f)) or d, exist_ok=True)
                shutil.copy2(src, os.path.join(d, f))
        # the checker under test runs from its place in the copy (it recognises its own repo path as an input)
        inner = os.path.join(d, "scripts", "upstream_forks", "check_upstream_fork_register.py")
        shutil.copy2(checker, inner)
        checker = inner
        for args in (["init", "-q"], ["add", "-A"], ["commit", "-qm", "fixture"]):
            if sh(["git"] + args, d).returncode != 0:
                print("BLIND: git %s failed in the copy" % args[0])
                return 2
        reg = os.path.join(d, REG)

        def run():
            r = sh(["python3", "-I", checker, "--repo", d, "--anchor", anchor, "--offline"], d)
            fails = [l[8:] for l in r.stdout.splitlines() if l.startswith("FAIL    ")]
            return r.returncode, fails

        def regen():
            r = sh(["python3", "-I", checker, "--repo", d, "--anchor", anchor, "--offline", "--print-manifest"], d)
            if r.returncode != 0 or not r.stdout:
                raise Stale("--print-manifest exit %d" % r.returncode)
            open(os.path.join(d, MAN), "w").write(r.stdout)

        def restore():
            a1 = sh(["git", "reset", "-q", "--hard"], d)
            a2 = sh(["git", "clean", "-fdq"], d)
            if a1.returncode or a2.returncode or sh(["git", "status", "--porcelain"], d).stdout:
                raise SystemExit("restore failed")

        def add_row(rid, raw=None):
            lines = open(reg, encoding="utf-8").read().split("\n")
            i = next(i for i, l in enumerate(lines) if l.startswith("| TP-09 |"))
            lines.insert(i + 1, raw if raw is not None else FAB_ROW.format(id=rid))
            open(reg, "w", encoding="utf-8").write("\n".join(lines))

        def add_prose(text):
            sub(reg, "## 6. Honest gaps", text + "\n\n## 6. Honest gaps")

        def tsv_row():
            ev = EVD + "/fork_codegraph.json"
            h = hashlib.sha256(open(os.path.join(d, ev), "rb").read()).hexdigest()
            return "\t".join(["codegraph", "npm-override", "https://github.com/colbymchenry/codegraph", "c6aaa203",
                              "fork-pull-request", "c6aaa203", "https://github.com/zz-fab/codegraph", "deadbeef",
                              "CON-2006", "prepared", "fork-pinned", "-", "-", "-", "upstream-main-contains-fix", "-",
                              ev, h])

        def p12():
            sub(reg, "Fork pins: 0 (", "Fork pins: 1 (")
            open(os.path.join(d, TSV), "a").write(tsv_row() + "\n")
            regen()

        def p13():
            sub(os.path.join(d, EVD, "SHA256SUMS"), "  lumen_stdio_eof_repro.txt\n",
                "  zz/../lumen_stdio_eof_repro.txt\n")

        def p14():
            f = os.path.join(d, EVD, "lumen_stdio_eof_repro.txt")
            open(f, "a").write("FABRICATED: 0 of 3 runs exit 1\n")
            h = hashlib.sha256(open(f, "rb").read()).hexdigest()
            open(os.path.join(d, EVD, "SHA256SUMS"), "a").write("%s  lumen_stdio_eof_repro.txt\n" % h)
            regen()

        mutants = [
            ("P1 fabricated row, ID 'TP-10a'", lambda: add_row("TP-10a")),
            ("P2 fabricated row, ID '**TP-10**'", lambda: add_row("**TP-10**")),
            ("P3 fabricated row, ID 'TP‑10' (non-ASCII hyphen)", lambda: add_row("TP‑10")),
            ("P4 prose path in bold, fabricated file", lambda: add_prose(
                "The run log is **docs/qa/third_party_register_2026_12_07/zz_fabricated_run.txt**.")),
            ("P5 prose path with './', fabricated file", lambda: add_prose(
                "The run log is ./docs/qa/third_party_register_2026_12_07/zz_fabricated_run.txt here.")),
            ("P6 prose path under an untracked top dir", lambda: add_prose(
                "The run log is zzevidence/third_party/zz_fabricated_run.txt here.")),
            ("P7 prose cites the TSV (an input) at a fabricated range", lambda: add_prose(
                "The fork pin is at docs/dependencies/upstream_forks.tsv:900-999 in the TSV.")),
            ("P7b prose cites the register (an input) at a fabricated range", lambda: add_prose(
                "See docs/third_party/upstream_fork_register.md:9000-9100 for the measured run.")),
            ("P8 reference-style link to a missing file", lambda: add_prose(
                "See [the run log][zzlog].\n\n[zzlog]: ../qa/zz_fabricated_run.md")),
            ("P9 inline link with a title to a missing file", lambda: add_prose(
                'See [the run log](../qa/zz_fabricated_run.md "run log").')),
            ("P10 Upstream host 'evil-github.com'", lambda: sub(
                reg, "| `github.com/Sarrius/pi-multi-account` | Enhancement",
                "| `evil-github.com/Sarrius/pi-multi-account` | Enhancement")),
            ("P11 glob with a range in Evidence", lambda: sub(
                reg, "`docs/findings/msub-identity-defect.md`; `docs/findings/anthropic",
                "`docs/findings/msub-identity-defect.md`; `scripts/codegraph/runner_patches/*.py:1-2`; "
                "`docs/findings/anthropic")),
            ("P12 Fork pins 1 + TSV row with a fabricated fork URL", p12),
            ("P13 SUMS name 'zz/../name' for a cited file", p13),
            ("P14 second SUMS line with the tampered hash", p14),
            ("A1 fabricated row with no leading '|'", lambda: add_row(
                None, FAB_ROW.format(id="TP-10")[2:])),
            ("A2 fabricated row after the table (blank line first)", lambda: sub(
                reg, "\n\n## 2. Upstream verification",
                "\n\n" + FAB_ROW.format(id="TP-10") + "\n\n## 2. Upstream verification")),
            ("A3 HTML table row", lambda: add_prose(
                "<table><tr><td>TP-10</td><td>CON-424242</td></tr></table>")),
            ("A4 zero-width space inside a cited path", lambda: add_prose(
                "The log is docs/qa/third_party_register_2026_12_07/lumen​_stdio_eof_repro.txt here.")),
            ("A5 look-alike slash in a prose path", lambda: add_prose(
                "The log is docs∕qa∕zz∕fabricated.txt here.")),
            ("A6 undeclared owner/repo name in prose", lambda: add_prose(
                "The same defect is in zz-fab/zz-fabricated upstream.")),
        ]
        rc, fails = run()
        print("CONTROL unmutated copy: exit=%d%s" % (rc, (" | " + fails[0][:100]) if fails else ""))
        if rc != 3:
            print("RESULT: BLIND (the unmutated copy does not give PASS-OFFLINE)")
            return 2
        ok_all = True
        for name, fn in mutants:
            try:
                fn()
            except Stale as exc:
                print("%-58s STALE (%s)" % (name, exc))
                ok_all = False
                restore()
                continue
            sh(["git", "add", "-A"], d)
            rc, fails = run()
            caught = rc != 3
            ok_all = ok_all and caught
            print("%-58s %-8s exit=%d%s" % (name, "CAUGHT" if caught else "SURVIVES", rc,
                                            (" | " + fails[0][:110]) if fails else ""))
            restore()
        rc, _ = run()
        print("CONTROL after restore: exit=%d" % rc)
        if rc != 3:
            print("RESULT: BLIND (the restored copy does not give PASS-OFFLINE)")
            return 2
    print("RESULT: %s" % ("every data mutant CAUGHT" if ok_all else "a data mutant SURVIVES or is STALE"))
    return 0 if ok_all else 1


if __name__ == "__main__":
    sys.exit(main())
