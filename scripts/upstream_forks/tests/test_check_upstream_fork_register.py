#!/usr/bin/env python3
"""test_check_upstream_fork_register.py -- hermetic suite for scripts/upstream_forks/check_upstream_fork_register.py.

Purpose
  Builds a throw-away git repository in the real layout from the real tracked inputs of this checkout
  (docs/third_party/*, the fork TSV, the item database, the citation manifest, every cited file and the
  evidence directory of the register), replaces Constitution.md by a fixture anchor whose clause (F)
  has the grammar of the real one, and runs the checker on the golden copy and on one mutant per
  behaviour. Every mutant must give the expected exit code and, where given, print the needle on a
  line that is not an 'ok' line. The golden copy must give PASS-OFFLINE (3) offline and PASS (0)
  online through the git double.
  Doubles (they stand in for the network and for broken tools only; the checker, the renderer, git
  ls-files, sqlite and sha256sum are real):
    * a git wrapper first on PATH that answers `git ls-remote` from TP_FAKE_REPOS (owner/name list),
      sleeps on TP_FAKE_SLEEP, and refuses fetch, pull, clone and push (exit 97, logged);
    * fake sha256sum tools (absent, slow, always-zero) for the BLIND cases.
  Cases are grouped by design task: T3 blocks, T4 charset, T5 tables and markup, T6 metadata, T7 TP
  tokens and item ids, T8 GitHub names, T9 citations, T10 online, T11 SHA256SUMS, T12 output sink,
  T13 bindings and database, plus usage. N1-N14 are the round-5 reviewer's data mutants, rebuilt
  from their recorded descriptions.

Usage
  python3 -I scripts/upstream_forks/tests/test_check_upstream_fork_register.py [--keep] [-k SUBSTRING]
  CHECKER_UNDER_TEST=<path> selects the checker (default: ../check_upstream_fork_register.py).
  SOURCE_REPO=<dir> selects the checkout the inputs are copied from (default: the git top level of
  this file).

Outputs
  one "ok"/"FAIL"/"SKIP" line per case, then "SUMMARY: passed N failed M skipped S".

Exit
  0 every case passed; 1 at least one failed; 2 setup failed.

Side-effects
  a scratch directory under $TMPDIR (default /tmp), removed on exit unless --keep; no network.

Dependencies
  python3 (standard library), git, sha256sum
"""
import argparse
import hashlib
import os
import shutil
import sqlite3
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CHECKER = os.path.abspath(os.environ.get("CHECKER_UNDER_TEST") or os.path.join(HERE, "..", "check_upstream_fork_register.py"))
ENTRY = os.path.join(HERE, "checker_test_entry.py")
REG = "docs/third_party/upstream_fork_register.md"
MAN = "docs/third_party/upstream_fork_register.sha256"
CAND = "docs/third_party/candidates.tsv"
EXTN = "docs/third_party/external_names.tsv"
FORKS = "docs/dependencies/upstream_forks.tsv"
DB = "docs/workable_items.db"
# files the register names as inputs or links to (resolved, never hashed): copied so the golden copy resolves them
INPUTS = ("scripts/upstream_forks/check_upstream_fork_register.py", "scripts/upstream_forks/render_register.py",
          "docs/scripts/check_upstream_fork_register.md")
EV = "docs/qa/third_party_register_2026_12_07"
ACCT = "zzacct9q"  # fabricated account segment; never a real name
ANCHOR_F = (
    "**(F) Vocabularies.** Lifecycle state of a fork-register row: `forked` / `fork-pinned` / `upstream-pr-open` "
    "/ `returned-to-mainstream` / `security-private`; every state is reachable; the terminal state is "
    "`returned-to-mainstream` (an `operator-*` note). Contribution channel: `fork-pull-request` (a pull request) / "
    "`review-ref`. Contribution state, as read back: `open` / `merged` / `unreadable` (`unreadable` is never `merged`). "
    "Return trigger: `upstream-main-contains-fix` / `mainstream-release-contains-fix`. Return basis: "
    "`our-change-merged` / `fixed-upstream-differently`. Fork-register row fields, at minimum: dependency name, "
    "pin mechanism, upstream URL, upstream base commit, contribution channel, contribution base commit, fork URL, "
    "pinned fork commit, tracked item id, upstream issue, pull-request, review or patch URL "
    "(or `prepared`), lifecycle state, contribution state with its read-back time, expiry, return trigger, return basis, "
    "and the evidence path with its sha256 for clauses (B)(7) and (D)(3).")
ANCHOR = ("# Fixture constitution\n\n### §11.4.304 — previous anchor\n\ntext\n\n### §11.4.305 — fixture anchor\n\n"
          "**(A) Rule.** text\n\n" + ANCHOR_F + "\n\n**(G) Next.** text\n\n### §11.4.306 — next\n")
FORBIDDEN_GIT = ("fetch", "pull", "clone", "push")


def sh(*cmd, cwd=None, env=None, check=True):
    r = subprocess.run(list(cmd), cwd=cwd, env=env, capture_output=True, text=True)
    if check and r.returncode != 0:
        raise SystemExit("setup command failed: %s: %s" % (" ".join(cmd), r.stderr.strip()))
    return r


def copy_slice(source, dest):
    """Copy the real tracked inputs of the register from the checkout `source` into `dest` (real layout):
    docs/third_party/*, the evidence directory, the fork TSV, the database, the named input files and
    every file the citation manifest names. Also used by test_real_row_judged.sh."""
    os.makedirs(dest, exist_ok=True)
    files = set(sh("git", "-C", source, "ls-files", "docs/third_party", EV, FORKS, DB, *INPUTS).stdout.split("\n"))
    for line in open(os.path.join(source, MAN)).read().splitlines():
        token = line.split("  ", 1)[1]
        files.add(token.rsplit(":", 1)[0] if ":" in token else token)
    for rel in sorted(f for f in files if f):
        src, dst = os.path.join(source, rel), os.path.join(dest, rel)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copy2(src, dst)


class Suite:
    def __init__(self, work, source, keep):
        self.work, self.source, self.keep = work, source, keep
        self.passed = self.failed = self.skipped = 0
        self.golden = os.path.join(work, ACCT, "golden")
        self.bin = os.path.join(work, "bin")
        self.gitlog = os.path.join(work, "git_calls.log")
        self.real_git = shutil.which("git")
        self.real_sums = shutil.which("sha256sum")

    # ---- setup -------------------------------------------------------------------------------------
    def build(self):
        copy_slice(self.source, self.golden)
        with open(os.path.join(self.golden, "Constitution.md"), "w") as fh:
            fh.write(ANCHOR)
        sh("git", "init", "-q", cwd=self.golden)
        sh("git", "add", "-A", cwd=self.golden)
        os.makedirs(self.bin)
        with open(os.path.join(self.bin, "git"), "w") as fh:
            fh.write("#!/bin/sh\n"
                     "echo \"$*\" >> '%s'\n"
                     "for a in \"$@\"; do case \"$a\" in fetch|pull|clone|push) echo 'git double: %s refused' >&2;"
                     " exit 97;; esac; done\n"
                     "if [ \"$1\" = ls-remote ]; then\n"
                     "  url=\"$3\"; slug=${url#https://github.com/}\n"
                     "  [ -n \"${TP_FAKE_SLEEP:-}\" ] && [ \"$slug\" = \"${TP_FAKE_SLOW:-}\" ] && sleep \"$TP_FAKE_SLEEP\"\n"
                     "  for r in $TP_FAKE_REPOS; do [ \"$r\" = \"$slug\" ] && { echo \"0000 refs/heads/main\"; exit 0; }; done\n"
                     "  exit 2\nfi\nexec '%s' \"$@\"\n" % (self.gitlog, "fetch/pull/clone/push", self.real_git))
        os.chmod(os.path.join(self.bin, "git"), 0o755)
        for name, body in (("slow", "sleep 5\nexit 0\n"), ("zero", "echo 'sha256sum (fake) 0'\nexit 0\n")):
            d = os.path.join(self.work, "sums_" + name)
            os.makedirs(d)
            os.symlink(os.path.join(self.bin, "git"), os.path.join(d, "git"))
            with open(os.path.join(d, "sha256sum"), "w") as fh:
                fh.write("#!/bin/sh\n" + body)
            os.chmod(os.path.join(d, "sha256sum"), 0o755)
        d = os.path.join(self.work, "sums_absent")
        os.makedirs(d)
        os.symlink(os.path.join(self.bin, "git"), os.path.join(d, "git"))

    def env(self, path_first=None, **extra):
        e = {k: v for k, v in os.environ.items() if not k.startswith("TP_")}
        e["PATH"] = (path_first or self.bin) + ":" + "/usr/bin:/bin" if path_first is None else path_first
        e["GIT_CONFIG_GLOBAL"], e["GIT_CONFIG_NOSYSTEM"] = "/dev/null", "1"
        e["TP_FAKE_REPOS"] = ""
        e.update(extra)
        return e

    # ---- mutation helpers --------------------------------------------------------------------------
    def copy(self, name):
        d = os.path.join(self.work, ACCT, "m_" + name)
        shutil.copytree(self.golden, d, symlinks=True)
        return d

    @staticmethod
    def edit(d, rel, old, new, count=1):
        p = os.path.join(d, rel)
        s = open(p, encoding="utf-8", newline="").read()
        if old not in s:
            raise AssertionError("mutant needle absent in %s: %r" % (rel, old))
        open(p, "w", encoding="utf-8", newline="").write(s.replace(old, new, count))

    @staticmethod
    def append(d, rel, text):
        with open(os.path.join(d, rel), "a", encoding="utf-8", newline="") as fh:
            fh.write(text)

    def prose(self, d, text):
        """Insert a paragraph into section 5 (prose, outside every generated block)."""
        self.edit(d, REG, "\n## 6. ", "\n" + text + "\n\n## 6. ")

    def remanifest(self, d):
        r = self.checker(d, "--offline", "--print-manifest")
        if r[0] != 0:
            raise AssertionError("--print-manifest failed (%d): %s" % r)
        open(os.path.join(d, MAN), "w").write(r[1] if r[1].endswith("\n") else r[1] + "\n")

    def db(self, d, sql, *params):
        c = sqlite3.connect(os.path.join(d, DB))
        c.execute(sql, params)
        c.commit()
        c.close()

    # ---- running -----------------------------------------------------------------------------------
    def checker(self, d, *args, env=None, entry=False):
        cmd = [sys.executable, "-I", ENTRY if entry else CHECKER] + (["--repo", d] if d else []) + list(args)
        e = env or self.env()
        if entry:
            e["CHECKER_UNDER_TEST"] = CHECKER
        r = subprocess.run(cmd, capture_output=True, text=True, env=e, cwd=self.work)
        return r.returncode, r.stdout + r.stderr

    def result(self, name, ok, detail=""):
        if ok:
            self.passed += 1
            print("ok      %s" % name)
        else:
            self.failed += 1
            print("FAIL    %s%s" % (name, (": " + detail) if detail else ""))

    def case(self, name, mutate, want, needle=None, args=("--offline",), env=None, entry=False, absent=None,
             git_add=True):
        if self.filter and self.filter not in name:
            return
        d = None
        try:
            d = self.copy(name.split()[0])
            if mutate:
                mutate(d)
            if git_add:
                sh("git", "add", "-A", cwd=d)
            rc, out = self.checker(d, *args, env=env, entry=entry)
        except Exception as exc:  # a mutant that cannot be built never passes
            self.result(name, False, "mutant setup failed: %s" % exc)
            return
        finally:
            pass
        lines = [l for l in out.splitlines() if not l.startswith("ok      ")]
        ok = rc == want and (needle is None or any(needle in l for l in lines))
        ok = ok and (absent is None or absent not in out)
        self.result(name, ok, "" if ok else "exit %d want %d%s\n%s" % (
            rc, want, ", needle %r" % needle if needle else "",
            "\n".join("        | " + l for l in out.splitlines()[-25:])))
        if d and not self.keep:
            shutil.rmtree(d, ignore_errors=True)


def cases(s):
    P = lambda text: (lambda d: s.prose(d, text))
    R = lambda old, new: (lambda d: s.edit(d, REG, old, new))

    # golden
    s.case("G0 golden offline is PASS-OFFLINE", None, 3, "VERDICT: PASS-OFFLINE")
    s.case("G1 anchor section absent (the real pre-landing state) is BLIND, never a pass",
           lambda d: open(os.path.join(d, "Constitution.md"), "w").write("# Fixture constitution\n\nno anchor\n"), 2,
           "anchor unavailable")
    s.case("G1b --anchor naming a missing file is BLIND", None, 2, "anchor unavailable",
           args=("--offline", "--anchor", "zz_missing_anchor.md"))
    s.case("G2 golden-FALSE: a new real citation with a regenerated manifest passes",
           lambda d: (P("Also see `%s/README.md`." % EV)(d), sh("git", "add", "-A", cwd=d), s.remanifest(d)), 3,
           "VERDICT: PASS-OFFLINE")
    s.case("G3 a new real citation without a manifest line fails",
           P("Also see `%s/README.md`." % EV), 1, "has no citation manifest entry")

    # T3 blocks
    s.case("T3a edited cell inside the register-table block", R("| TP-01 |", "| TP-01  |"), 1, "register-table")
    s.case("T3b END marker deleted", R("<!-- END GENERATED bindings -->\n", ""), 1, "bindings")
    s.case("T3c a block present twice",
           lambda d: s.append(d, REG, "\n<!-- BEGIN GENERATED id-mapping; source: scripts/upstream_forks/"
                                       "render_register.py; do not edit -->\n<!-- END GENERATED id-mapping -->\n"),
           1, "id-mapping")
    s.case("T3d a line appended inside a block", R("<!-- END GENERATED tp05-patches -->",
                                                   "extra\n<!-- END GENERATED tp05-patches -->"), 1, "tp05-patches")

    def drop_block(d):
        text = open(os.path.join(d, REG)).read()
        a = text.index("<!-- BEGIN GENERATED id-mapping")
        end = "<!-- END GENERATED id-mapping -->\n"
        b = text.index(end) + len(end)
        open(os.path.join(d, REG), "w").write(text[:a] + text[b:])
    s.case("T3e a whole block removed (BEGIN, body and END)", drop_block, 1, "block id-mapping is missing")

    # T4 charset
    s.case("T4a no-break space in prose", P("a b"), 1, "U+00A0")
    s.case("T4b CR in prose", P("a\rb"), 1, "U+000D")
    s.case("T4c tab in prose", P("a\tb"), 1, "U+0009")
    s.case("T4d zero-width space in prose", P("a​b"), 1, "U+200B")
    s.case("T4e no-break space in a heading line", P("## zz heading"), 1, "U+00A0")
    s.case("N1 TP row with Cyrillic homoglyph id, second table",
           P("| ТР-10 | CON-424242 |\n|---|---|"), 1)
    s.case("N2 TP row with U+2212 minus id, second table", P("| TP−10 | CON-424242 |\n|---|---|"), 1)
    s.case("N13 Cyrillic homoglyph id inside the register table",
           R("| TP-01 |", "| ТР-01 |"), 1)

    # T5 tables and markup
    s.case("N3 TP id in the second column of a second table", P("| x | TP-01 |\n|---|---|"), 1, "table")
    s.case("N4 TP row in a blockquoted table", P("> | TP-01 | x |\n> |---|---|"), 1, "table")
    s.case("N14 TP row after the table, past a blank line",
           R("<!-- END GENERATED register-table -->\n", "<!-- END GENERATED register-table -->\n\n| TP-10 | x |\n"),
           1)
    s.case("T5a pipe outside a code span", P("a | b"), 1, "|")
    s.case("T5b HTML tag", P("<details>x</details>"), 1, "<")
    s.case("T5c backslash", P("a \\ b"), 1, "\\")
    s.case("T5d image", P("![a](../../README.md)"), 1)
    s.case("T5e reference definition", P("[x]: https://example.com"), 1)
    s.case("T5f reference use", P("[x][y]"), 1)
    s.case("T5g link to an absent heading", P("[x](#zz-no-such-heading)"), 1)
    s.case("T5h link to an untracked path", P("[x](../zz_absent_q9.md)"), 1)
    s.case("T5i unmatched backtick run", P("a `b"), 1)
    s.case("T5j '<' with no '/' on the line", P("a < b"), 1, "holds '<'")

    # T6 metadata
    s.case("T6a unknown metadata key", R("| Revision |", "| Fork pins | 1 |\n| Revision |"), 1, "Fork pins")
    s.case("T6b metadata key removed", lambda d: s.edit(d, REG, "\n| Status summary |", "\n| zzremoved |"), 1)

    def swap_meta(d):
        lines = open(os.path.join(d, REG)).read().split("\n")
        lines[4], lines[5] = lines[5], lines[4]
        open(os.path.join(d, REG), "w").write("\n".join(lines))
    s.case("T6c two metadata rows swapped (keys all present, order wrong)", swap_meta, 1, "closed ordered list")

    # T7 TP tokens and item ids
    s.case("T7a spaced TP token", P("see TP 01 here"), 1)
    s.case("T7b lowercase tp token", P("see tp-01 here"), 1)
    s.case("T7c TP token with letter O", P("see TP-O1 here"), 1)
    s.case("T7g TP id with a trailing letter", P("see TP-01x here"), 1, "TP token")
    s.case("T7d TP id not in candidates.tsv", P("see TP-99 here"), 1, "TP-99")
    s.case("T7e golden-FALSE: canonical existing TP id in prose", P("see TP-01 here"), 3, "VERDICT: PASS-OFFLINE")
    s.case("N6 fabricated item id in prose", P("Related fixed item CON-424242."), 1, "CON-424242")
    s.case("T7f golden-FALSE: real database item id in prose",
           lambda d: P("Related item %s." % open(os.path.join(d, CAND)).read().split("\n")[1].split("\t")[1])(d), 3)

    # T8 GitHub names
    s.case("N8 fabricated github.com/owner/repo path in prose", P("`github.com/zz-fab/zzrepo`"), 1, "zz-fab")
    s.case("N7 fabricated https GitHub issue URL in prose", P("`https://github.com/zz-fab/zz/issues/1`"), 1)
    s.case("T8a bare github path outside a code span", P("github.com/Sarrius/pi-multi-account"), 1)
    s.case("T8b malformed upstream cell in candidates.tsv",
           lambda d: s.edit(d, CAND, "github.com/Sarrius/pi-multi-account", "github.com/Sarrius"), 1)
    s.case("T8c golden-FALSE: known repository cited in prose", P("`github.com/Sarrius/pi-multi-account`"), 3)

    # T9 citations
    s.case("N5 fabricated bare evidence file name in prose", P("see zz_fabricated_probe.txt"), 1)
    s.case("T9a fabricated path in a code span", P("`docs/zz_fabricated_q9.md`"), 1)
    s.case("T9b line range beyond the file", P("`%s/kimi_code_upstream.txt:1-999999`" % EV), 1, "beyond")
    s.case("T9c line range start after end", P("`%s/kimi_code_upstream.txt:3-2`" % EV), 1)
    s.case("T9d line range on a directory", P("`%s/:1-2`" % EV), 1)
    s.case("T9e glob that matches nothing", P("`%s/zz*.qq`" % EV), 1)
    s.case("T9f unused external name",
           lambda d: s.append(d, EXTN, "zzunused/thing.go\tupstream-path\tgithub.com/Sarrius/pi-multi-account\n"), 1,
           "zzunused")
    s.case("T9g external name with a bad kind", lambda d: s.append(d, EXTN, "x.go\tzz-kind\t-\n"), 1)
    s.case("T9h '..' segment in a citation", P("`docs/../README.md`"), 1, "segment")
    s.case("T9l '.' segment in a citation", P("`docs/./README.md`"), 1, "segment")
    s.case("T9m empty segment in a citation", P("`docs//README.md`"), 1, "is not a path")
    s.case("T9i manifest hash changed",
           lambda d: s.edit(d, MAN, open(os.path.join(d, MAN)).read()[:8], "00000000"), 1, "differs")
    s.case("T9j manifest entry not cited", lambda d: s.append(d, MAN, "0" * 64 + "  docs/zz.md\n"), 1, "not cited")
    s.case("T9k cited file edited, manifest not", lambda d: s.append(d, EV + "/kimi_code_upstream.txt", "x\n"), 1)

    # T10 online (git double)
    probes = sh(sys.executable, "-I", CHECKER, "--repo", s.golden, "--offline", env=s.env(), check=False).stdout
    repos = sorted({l.split()[1][len("github.com/"):] for l in probes.splitlines() if l.startswith("skip    github.com/")})
    allr = " ".join(repos + ["git/git"])
    s.case("T10a golden online with every repository present is PASS", None, 0, "VERDICT: PASS (",
           args=(), env=s.env(TP_FAKE_REPOS=allr))
    s.case("T10b one repository NOT-FOUND online", None, 1, "NOT-FOUND", args=(),
           env=s.env(TP_FAKE_REPOS=" ".join(repos[1:] + ["git/git"])))
    s.case("T10c probe timeout is BLIND", None, 2, "TIMEOUT", args=("--timeout", "1"),
           env=s.env(TP_FAKE_REPOS=allr, TP_FAKE_SLEEP="3", TP_FAKE_SLOW=(repos or ["zz/none"])[0]))
    s.case("T10d positive repo control missing online is BLIND", None, 2, "repo-positive", args=(),
           env=s.env(TP_FAKE_REPOS=" ".join(repos)))

    # T11 SHA256SUMS
    sums = EV + "/SHA256SUMS"
    victim = "kimi_code_upstream.txt"
    bad = "0" * 64
    s.case("N11 ancestor SUMS, wrong hash, plain name",
           lambda d: open(os.path.join(d, "docs/qa/SHA256SUMS"), "w").write(
               "%s  third_party_register_2026_12_07/%s\n" % (bad, victim)), 1, "docs/qa/SHA256SUMS")
    s.case("N9 ancestor SUMS, wrong hash, name with a '.' segment",
           lambda d: open(os.path.join(d, "docs/qa/SHA256SUMS"), "w").write(
               "%s  ./third_party_register_2026_12_07/%s\n" % (bad, victim)), 1, "docs/qa/SHA256SUMS")
    s.case("N10 ancestor SUMS, wrong hash, name with '//'",
           lambda d: open(os.path.join(d, "docs/qa/SHA256SUMS"), "w").write(
               "%s  third_party_register_2026_12_07//%s\n" % (bad, victim)), 1, "docs/qa/SHA256SUMS")
    s.case("N12 local SUMS: extra wrong-hash line for a cited file",
           lambda d: s.append(d, sums, "%s  %s\n" % (bad, victim)), 1, sums)
    s.case("T11a BSD tag line", lambda d: s.append(d, sums, "SHA256 (%s) = %s\n" % (victim, bad)), 1)
    s.case("T11b escaped name", lambda d: s.append(d, sums, "\\%s  zz\\nname\n" % bad), 1)
    s.case("T11c absolute name", lambda d: s.append(d, sums, "%s  /etc/hostname\n" % bad), 1)
    s.case("T11d name outside the directory", lambda d: s.append(d, sums, "%s  ../zz.txt\n" % bad), 1)
    s.case("T11e cited file not listed by its SUMS",
           lambda d: s.edit(d, sums, [l for l in open(os.path.join(d, sums)).read().splitlines(True)
                                      if l.rstrip().endswith("  " + victim)][0], ""), 1, "not listed")
    s.case("T11f golden-FALSE: CRLF SUMS line accepted",
           lambda d: s.edit(d, sums, "  %s\n" % victim, "  %s\r\n" % victim), 3)
    s.case("T11g sha256sum absent is BLIND", None, 2, "sha256sum is not on PATH",
           env=s.env(path_first=os.path.join(s.work, "sums_absent")))
    s.case("T11h sha256sum timeout is BLIND", None, 2, "timed out", args=("--offline", "--timeout", "1"),
           env=s.env(path_first=os.path.join(s.work, "sums_slow") + ":/usr/bin:/bin"))
    s.case("T11i sha256sum that accepts everything fails its control: BLIND", None, 2, "sums-wrong",
           env=s.env(path_first=os.path.join(s.work, "sums_zero") + ":/usr/bin:/bin"))

    def bsd_ok(d):
        good = hashlib.sha256(open(os.path.join(d, EV, victim), "rb").read()).hexdigest()
        s.append(d, sums, "SHA256 (%s) = %s\n" % (victim, good))
    s.case("T11j BSD tag line with the correct hash (sha256sum accepts it; the grammar refuses it)", bsd_ok, 1,
           "BSD tag")

    def link_out(d):
        open(os.path.join(d, "zz_outside.txt"), "w").write("outside\n")
        os.symlink("../../../zz_outside.txt", os.path.join(d, EV, "zzlink"))
        s.append(d, sums, "%s  zzlink\n" % hashlib.sha256(b"outside\n").hexdigest())
    s.case("T11k SUMS name that is a symlink resolving outside its directory", link_out, 1, "resolves outside")

    # T12 output sink: the fabricated account segment must never appear; positive controls prove it would
    outside = os.path.join(s.work, ACCT, "outside")
    os.makedirs(outside, exist_ok=True)
    s.case("T12a absolute --db outside the repo is redacted", None, 2, "<abs>/zz.db",
           args=("--offline", "--db", os.path.join(outside, "zz.db")), absent=ACCT)
    s.case("T12b absolute --anchor outside the repo is redacted", None, 2, "<abs>/zz.md",
           args=("--offline", "--anchor", os.path.join(outside, "zz.md")), absent=ACCT)
    s.case("T12c unreadable cited file message is redacted",
           lambda d: os.chmod(os.path.join(d, EV, victim), 0), 2, "cannot be read", absent=ACCT, git_add=False)
    s.case("T12d forced exception: traceback through the sink, BLIND", None, 2, "internal error",
           env=s.env(TP_TEST_FORCE_EXC="1", TP_TEST_NEEDLE_PATH=os.path.join(outside, "boom.txt")), entry=True,
           absent=ACCT)
    s.case("T12e block diff output is redacted", R("| TP-01 |", "| TP-01  |"), 1, "register-table", absent=ACCT)
    s.case("T12f checkout root is printed as '.'", None, 2, "INPUT", args=("--offline", "--db", "zz_none.db"),
           absent=ACCT)
    s.case("T12g positive control: sink bypassed shows the needle", None, 2, ACCT,
           args=("--offline", "--db", os.path.join(outside, "zz.db")),
           env=s.env(TP_TEST_NO_REDACT="1"), entry=True)
    s.case("T12h positive control: forced exception with sink bypassed shows the needle", None, 2, ACCT,
           env=s.env(TP_TEST_FORCE_EXC="1", TP_TEST_NO_REDACT="1",
                     TP_TEST_NEEDLE_PATH=os.path.join(outside, "boom.txt")), entry=True)

    # T13 bindings and database
    first = open(os.path.join(s.golden, CAND)).read().split("\n")[1].split("\t")
    tp, item = first[0], first[1]

    def unbind(d):
        c = sqlite3.connect(os.path.join(d, DB))
        desc = c.execute("select description from items where atm_id=?", (item,)).fetchone()[0]
        lines = [l for l in desc.split("\n") if tp not in l or "egister row" not in l]
        c.execute("update items set description=? where atm_id=?", ("\n".join(lines), item))
        c.commit()
        c.close()
    s.case("T13a binding line removed from the item", unbind, 1, item)
    s.case("T13b binding line duplicated",
           lambda d: s.db(d, "update items set description = description || char(10) || "
                             "(select description from items where atm_id=?) where atm_id=?", item, item), 1, item)
    s.case("T13c a register-row line in an unbound item",
           lambda d: s.db(d, "update items set description = description || ? where atm_id = "
                             "(select atm_id from items where description not like '%egister row%' limit 1)",
                          "\n**Register row:** TP-01 in `%s`" % REG), 1)
    s.case("T13d item state changed in the database (block differs)",
           lambda d: s.db(d, "update items set investigation_state='in-progress' where atm_id=?", item), 1)
    s.case("T13e database absent is BLIND", lambda d: os.remove(os.path.join(d, DB)), 2, "database")
    s.case("T13f database without the items table is BLIND",
           lambda d: s.db(d, "alter table items rename to zz_items"), 2, "database unreadable")

    # usage
    s.case("U1 unknown option is a usage error", None, 64, args=("--zz-unknown",))
    s.case("U2 removed option --register is a usage error", None, 64, args=("--register", REG))

    # the git double was never asked to fetch, pull, clone or push (whole-suite runs only)
    if s.filter:
        return
    calls = open(s.gitlog).read().split("\n") if os.path.exists(s.gitlog) else []
    s.result("X1 no git fetch/pull/clone/push was attempted",
             not any(c.split()[:1] and c.split()[0] in FORBIDDEN_GIT for c in calls))
    s.result("X2 the git double was really used (ls-remote seen online)", any(c.startswith("ls-remote") for c in calls))


def charset_property(s):
    """T4 property: check_charset accepts exactly LF, printable ASCII and U+00A7 over U+0000..U+FFFF."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("cut", CHECKER)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    wrong = []
    for cp in range(0x10000):
        if 0xD800 <= cp <= 0xDFFF:
            continue
        ch = chr(cp)
        got = []
        mod.check_charset("a" + ch + "b\n", lambda ok, text: got.append(ok))
        accepted = all(got)
        want = ch == "\n" or 0x20 <= cp <= 0x7E or cp == 0xA7
        if accepted != want:
            wrong.append(cp)
    s.result("T4p charset property over U+0000..U+FFFF (no surrogates)", not wrong,
             "wrong for %s" % ", ".join("U+%04X" % c for c in wrong[:10]))


def redact_units(s):
    """T12 unit cases on the real render_register.redact (the one sink rule set)."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("rr_ut", os.path.join(os.path.dirname(CHECKER), "render_register.py"))
    rr = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(rr)
    repo = "/r/%s/repo" % ACCT
    table = [  # (input, must not contain, must equal or None)
        ("db=/x/%s/zz.db" % ACCT, ACCT, "db=<abs>/zz.db"),
        ("anchor:/x/%s/zz.md" % ACCT, ACCT, "anchor:<abs>/zz.md"),
        ("(/x/%s/zz.txt)" % ACCT, ACCT, "(<abs>/zz.txt)"),
        ("'/x/%s/zz.txt'" % ACCT, ACCT, "'<abs>/zz.txt'"),
        ("%s/docs/a.md" % repo, ACCT, "docs/a.md"),
        ("root %s here" % repo, ACCT, "root . here"),
        ("https://github.com/o/r", None, "https://github.com/o/r"),
        ("docs/third_party/x.tsv", None, "docs/third_party/x.tsv"),
        ("<abs>/zz.txt", None, "<abs>/zz.txt"),
    ]
    for text, absent, want in table:
        got = rr.redact(text, repo)
        ok = (absent is None or absent not in got) and (want is None or got == want)
        s.result("T12u redact %r -> %r" % (text.replace(ACCT, "<acct>"), want), ok, "got %r" % got.replace(ACCT, "<acct>"))


def github_units(s):
    """T8 unit cases on the real render_register.parse_github_repo (the single GitHub parser)."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("rr_gh", os.path.join(os.path.dirname(CHECKER), "render_register.py"))
    rr = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(rr)
    table = [  # (text, form, expected (owner, repo) or None for a refusal)
        ("github.com/o/r", "bare", ("o", "r")),
        ("https://github.com/o/r.git", "tsv", ("o", "r")),
        ("github.com/o/..", "bare", None),
        ("github.com/o/.", "bare", None),
        ("github.com/o/a..b", "bare", None),
        ("github.com/o/r.git", "bare", None),
        ("xgithub.com/o/r", "bare", None),
        ("evil.github.com/o/r", "bare", None),
        ("https://evil.github.com/o/r", "tsv", None),
    ]
    for text, form, want in table:
        try:
            got = rr.parse_github_repo(text, form)
        except rr.Refusal:
            got = None
        s.result("T8u parse_github_repo(%r, %r) -> %r" % (text, form, want), got == want, "got %r" % (got,))


def sums_units(s):
    """T11 unit cases on the checker's run_sums with the real sha256sum: --strict must make an
    improperly formatted line a failure even when every other line verifies."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("cut_sums", CHECKER)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    exe = shutil.which("sha256sum")
    d = tempfile.mkdtemp(prefix="sums_unit_", dir=s.work)
    open(os.path.join(d, "a.txt"), "w").write("a\n")
    good = "%s  a.txt\n" % hashlib.sha256(b"a\n").hexdigest()
    open(os.path.join(d, mod.SUMS), "w").write(good)
    rc0, _ = mod.run_sums(exe, d, 20)
    s.result("T11u control: a valid SHA256SUMS verifies (exit 0)", rc0 == 0, "exit %d" % rc0)
    open(os.path.join(d, mod.SUMS), "w").write(good + "zz this is not a checksum line\n")
    rc1, _ = mod.run_sums(exe, d, 20)
    s.result("T11u an improperly formatted line fails under --strict", rc1 != 0, "exit %d" % rc1)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--keep", action="store_true")
    ap.add_argument("-k", default="")
    a = ap.parse_args()
    if not os.path.isfile(CHECKER):
        print("checker not found: %s" % CHECKER, file=sys.stderr)
        return 2
    source = os.environ.get("SOURCE_REPO") or sh("git", "-C", HERE, "rev-parse", "--show-toplevel").stdout.strip()
    work = tempfile.mkdtemp(prefix="tp_register_suite_")
    s = Suite(work, source, a.keep)
    s.filter = a.k
    try:
        s.build()
        print("CHECKER %s" % hashlib.sha256(open(CHECKER, "rb").read()).hexdigest())
        for key, fn in (("T4p", charset_property), ("T12u", redact_units), ("T8u", github_units),
                        ("T11u", sums_units)):
            if not s.filter or key in s.filter:
                try:
                    fn(s)
                except Exception as exc:  # a checker without the unit under test fails, never crashes the suite
                    s.result("%s unit cases could not run" % key, False, "%s: %s" % (type(exc).__name__, exc))
        cases(s)
    finally:
        if not a.keep:
            for root, dirs, _ in os.walk(work):
                for x in dirs:
                    try:
                        os.chmod(os.path.join(root, x), 0o755)
                    except OSError:
                        pass
            subprocess.run(["chmod", "-R", "u+rwX", work], capture_output=True)
            shutil.rmtree(work, ignore_errors=True)
        else:
            print("kept: %s" % work)
    print("SUMMARY: passed %d failed %d skipped %d" % (s.passed, s.failed, s.skipped))
    return 0 if s.failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
