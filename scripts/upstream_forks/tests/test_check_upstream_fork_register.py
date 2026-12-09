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
  from their recorded descriptions. Round 2 added the B, Y, TS, U and F7 groups; round 3 (cases_r3)
  added: C code-terms (allow-list, repository names, quoting), Z50-Z58 code-term and citation attacks,
  E item and TP ids in code spans, W bindings through docs/third_party/tp_mentions.tsv, D and Z30-Z42b
  free-text claims (detached :N, #N, section numbers, id ranges, IPv4, id look-alikes), F01-F19 the
  false refusals measured by the round-2 reviewer (each a golden-FALSE), and L1-L5b the named limits.
  Round 3 of the structural replacement (cases_r8, r8_units) adds R8c (every list connector between
  clause groups, inside a group and between section numbers, in prose and in code spans, plus the
  fail-closed marks), R8d (dotted clause labels), R8r (positive controls on the REAL anchor of the
  source checkout), R8f (glued and runs-into numbers), R8a (labels written apart), R8b (by-design id
  continuations), R8m (the review-round-2 mutants RV2, RV3, RV4, RV5 and RV11, one witness each) and
  R8s1-R8s15 (the members of the class inventory that still passed: a one-word gap, upper-case connector
  words, sentence marks in code spans and after a blank, stray brackets, a glued mark before digits) and
  R8g1-R8g27 (golden-FALSE: plain-English numbers, titles, dotted labels, list items, sentence ends).
  T11d identifies each sha256sum on PATH as GNU or uutils by behaviour (an unknown option's message),
  never by name, and runs the differential only when both implementations are present.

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
import re
import shutil
import sqlite3
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CHECKER = os.path.abspath(os.environ.get("CHECKER_UNDER_TEST") or os.path.join(HERE, "..", "check_upstream_fork_register.py"))
ENTRY = os.path.join(HERE, "fixtures", "checker_test_entry.py")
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
    "pinned fork commit, fix commits, tracked item id, upstream issue, pull-request, review or patch URL "
    "(or `prepared`), lifecycle state, contribution state with its read-back time, expiry, return trigger, return basis, "
    "and the evidence path with its sha256 for clauses (B)(7) and (D)(3).")
# headings of the other sections the register names (the checker resolves every section number it reads)
# each body carries clause (B), which the register names for 11.4.292 and 11.4.302 (the checker reads every
# '(X)' after a section number in that section's text)
OTHER_HEADS = "".join("### §11.4.%s — fixture heading\n\ntext (B)\n\n" % n for n in ("35", "66", "270", "292", "294", "302"))
# clause (A) of the fixture anchor names the clauses (2), (3), (B) and (E) the register cites for 11.4.305
RULE_A = "**(A) Rule.** text (2) (3); (B) text; (E) text"
ANCHOR = ("# Fixture constitution\n\n" + OTHER_HEADS + "### §11.4.304 — previous anchor\n\ntext\n\n"
          "### §11.4.305 — fixture anchor\n\n"
          + RULE_A + "\n\n" + ANCHOR_F + "\n\n**(G) Next.** text\n\n### §11.4.306 — next\n")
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

    def rerender(self, d):
        r = subprocess.run([sys.executable, "-I", RENDERER, "--repo", d, "--write"], capture_output=True, text=True,
                           env=self.env())
        if r.returncode != 0:
            raise AssertionError("render --write failed (%d): %s" % (r.returncode, (r.stdout + r.stderr)[-300:]))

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
           lambda d: open(os.path.join(d, "Constitution.md"), "w").write("# Fixture constitution\n\n" + OTHER_HEADS +
                                                                          "### §11.4.304 — previous\n\nno anchor\n"), 2,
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
    # the prose word grammar refuses the stray backtick too, so the case pins the unmatched-run report itself
    s.case("T5i unmatched backtick run", P("a `b"), 1, "unmatched backtick run")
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
    s.case("T9m empty segment in a citation", P("`docs//README.md`"), 1, "not a normalised path")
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

    cases_r2(s, P, R)
    cases_r3(s, P)
    cases_r5(s, P)
    cases_r6(s, P)
    cases_r7(s, P)
    cases_r8(s, P)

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


# ---- review round 1 of the structural vehicle (F1-F13): reviewer inputs adopted as killing rows -----------

RENDERER = os.path.join(os.path.dirname(CHECKER), "render_register.py")
# one fork-TSV data row the checker accepts (the reviewer's E0 control row, r1_reg2_equiv.py)
TSV_ROW = dict(dependency="pi-multi-account", pin_mechanism="git-submodule",
               upstream_url="https://github.com/Sarrius/pi-multi-account", upstream_base_commit="abc",
               contribution_channel="fork-pull-request", contribution_base_commit="abc", fork_url="-",
               pinned_fork_commit="abc", fix_commits="abc", item_id="CON-2002", upstream_ref="prepared", lifecycle_state="forked",
               contribution_state="open", contribution_state_readback_at="2026-12-08", expiry="-", return_trigger="-",
               return_basis="-", evidence_path="-", evidence_sha256="-")


def cases_r2(s, P, R):
    victim = EV + "/kimi_code_upstream.txt"
    vdata = open(os.path.join(s.golden, victim), "rb").read()
    nlines = vdata.count(b"\n")

    def range_sha(lo, hi):  # the checker's own content_sha formula, so a mutant that accepts the range passes
        return hashlib.sha256(b"".join(vdata.splitlines(True)[lo - 1:hi])).hexdigest()

    def cite_range(lo, hi):
        def f(d):
            s.prose(d, "See `%s:%d-%d`." % (victim, lo, hi))
            s.append(d, MAN, "%s  %s:%d-%d\n" % (range_sha(lo, hi), victim, lo, hi))
        return f

    # F4 boundaries (MC1, MC3): last line, one past it, line 0, line 1
    s.case("B1 range ending on the last line passes", cite_range(1, nlines), 3, "VERDICT: PASS-OFFLINE")
    s.case("B2 range ending one past the last line fails (kills MC1)", cite_range(1, nlines + 1), 1, "beyond")
    s.case("B3 range starting at line 0 fails (kills MC3)", cite_range(0, 2), 1, "starts before line 1")
    s.case("B4 one-line range at line 1 passes", cite_range(1, 1), 3, "VERDICT: PASS-OFFLINE")

    def sibling(d):  # F4 MC2: a symlink into a sibling directory whose name has the SUMS directory as prefix
        sib = os.path.join(d, EV + "x")
        os.makedirs(sib)
        open(os.path.join(sib, "zz.txt"), "w").write("sibling\n")
        os.symlink("../third_party_register_2026_12_07x/zz.txt", os.path.join(d, EV, "zzlink"))
        s.append(d, EV + "/SHA256SUMS", "%s  zzlink\n" % hashlib.sha256(b"sibling\n").hexdigest())
    s.case("B5 SUMS name resolving into a prefix-sibling directory fails (kills MC2)", sibling, 1,
           "resolves outside")

    # F1 character references and F13 lower-case ids (reviewer Y1-Y4b, Y7, Y10): '&' outside a code span fails
    for name, text in (("Y1 '&#84;&#80;-10'", "see &#84;&#80;-10 here"),
                       ("Y1b 'TP&#45;10'", "see TP&#45;10 here"),
                       ("Y1c 'TP&#x2D;10'", "see TP&#x2D;10 here"),
                       ("Y1d 'TP&minus;10'", "see TP&minus;10 here"),
                       ("Y1e '&#1058;&#1056;-10'", "see &#1058;&#1056;-10 here"),
                       ("Y2 'CON&#45;424242'", "Related fixed item CON&#45;424242."),
                       ("Y3 'rerun2&#46;txt'", "see lumen_stdio_eof_repro_rerun2&#46;txt"),
                       ("Y4 'github&#46;com&#47;zz-fab&#47;zzrepo'", "see github&#46;com&#47;zz-fab&#47;zzrepo"),
                       ("Y4b link text with references", "[docs&#47;qa&#47;zz_fake&#46;txt](#5-recommendation)"),
                       ("Y4c bare ampersand", "this & that")):
        s.case(name + " is refused ('&' outside a code span)", P(text), 1, "'&' outside a code span")
    s.case("Y10 metadata value with 'CON&#45;424242' is refused",
           lambda d: s.edit(d, REG, "| Fixed | none |", "| Fixed | CON&#45;424242 |"), 1, "'&' outside a code span")
    s.case("Y7 lower-case item id 'con-424242' is refused", P("Related item con-424242."), 1, "lower-case")
    s.case("Y7b mixed-case item id 'Con-424242' is refused", P("Related item Con-424242."), 1, "lower-case")
    s.case("Y7c lower-case TP id 'tp-01' is refused", P("see tp-01 here"), 1)
    s.case("Y0g golden-FALSE: 'round-1', 'v1.6.7', 'Apache-2.0' and a section mark pass",
           P("In round-1, v1.6.7 under Apache-2.0 (see §11.4.305(A)(3)) held."), 3, "VERDICT: PASS-OFFLINE")
    s.case("Y0h golden-FALSE: '&' inside a code span passes", P("The shell form `a&b` is not prose."), 3,
           "VERDICT: PASS-OFFLINE")

    # F2 citation, autolink and email shapes (reviewer Y5-Y6b): the prose word grammar admits none of them
    for name, text in (("Y5 bare 'x.txt#L4'", "see lumen_stdio_eof_repro_rerun2.txt#L4 for it"),
                       ("Y5b bare 'x.txt:L4'", "see lumen_stdio_eof_repro_rerun2.txt:L4 for it"),
                       ("Y5c bare 'x.log'", "see lumen_stdio_eof_repro_rerun2.log for it"),
                       ("Y5d bare 'x.txt}'", "see lumen_stdio_eof_repro_rerun2.txt} for it"),
                       ("Y5f bare 'x.jsonl'", "see zz_run.jsonl for it"),
                       ("Y5g bare dotted name 'e.g.x'", "see zz.example for it"),
                       ("Y6 GFM www autolink", "see www.zz-fab.example for the fix")):
        s.case(name + " is refused (prose word grammar)", P(text), 1, "prose word grammar")
    s.case("Y6b GFM email autolink is refused", P("mail zz@zz-fab.example for the fix"), 1, "'@' outside a code span")
    s.case("Y5e code span 'x.log' must resolve and does not", P("see `lumen_stdio_eof_repro_rerun2.log` for it"), 1,
           "rerun2.log")
    s.case("Y5h code span dotted code term must be declared", P("see `zz_obj.zz_field` for it"), 1, "zz_obj.zz_field")
    s.case("Y5i code span '@scope/name' that is not declared", P("see `@zz-fab/zz` for it"), 1, "@zz-fab/zz")

    # F10 binding recogniser: any binding-shaped line in an unbound item fails (reviewer Y8, Y8b)
    def bind_other(line):
        def f(d):
            c = sqlite3.connect(os.path.join(d, DB))
            other = c.execute("select atm_id from items where description not like '%egister%row%' "
                              "order by atm_id limit 1").fetchone()[0]
            c.execute("update items set description = description || ? where atm_id=?", ("\n" + line, other))
            c.commit()
            c.close()
        return f
    s.case("Y8 'Register-row:' (hyphen) in an unbound item is refused",
           bind_other("**Register-row:** TP-01 in `%s`" % REG), 1, "names a row of this register")
    s.case("Y8b binding without the file name in an unbound item is refused",
           bind_other("**Register row:** TP-01 in the third-party register"), 1, "names a row of this register")
    s.case("Y8c 'register_row TP 01' in an unbound item is refused",
           bind_other("register_row TP 01"), 1, "names a row of this register")
    # R2-3 replaced the binding recogniser by default deny: a file list naming the rows is now refused in an
    # item that is not listed in tp_mentions.tsv (the golden-FALSE of this shape is B9 in cases_r3)
    s.case("Y8d a file list naming the register's rows in an unlisted item is refused (R2-3)",
           bind_other("Scope: %s (rows TP-01..TP-09) and its checker." % REG), 1, "names a row of this register")

    def bound_variant(d):  # a bound item's binding written in the hyphen form: its exact line is then absent
        c = sqlite3.connect(os.path.join(d, DB))
        desc = c.execute("select description from items where atm_id='CON-2002'").fetchone()[0]
        c.execute("update items set description=? where atm_id='CON-2002'",
                  (desc.replace("**Register row:**", "**Register-row:**"),))
        c.commit()
        c.close()
    s.case("Y8e a bound item's binding in the hyphen form fails", bound_variant, 1, "CON-2002")

    # F3 TSV-row checks: one row appended, the register re-rendered (fork-pin count), each check paired
    def tsv(**over):
        def f(d):
            p = os.path.join(d, FORKS)
            header = [l for l in open(p).read().splitlines() if l and not l.startswith("#")][0].split("\t")
            r = dict(TSV_ROW, **over)
            s.append(d, FORKS, "\t".join(r[c] for c in header) + "\n")
            subprocess.run([sys.executable, "-I", RENDERER, "--repo", d, "--write"], capture_output=True,
                           env=s.env())
            if r["evidence_path"] != "-":
                s.remanifest(d)
        return f
    pi_ev = EV + "/npm_package_meta.txt"  # it names github.com/Sarrius/pi-multi-account
    pi_sha = hashlib.sha256(open(os.path.join(s.golden, pi_ev), "rb").read()).hexdigest()
    s.case("TS0 golden-FALSE: one valid TSV row passes", tsv(), 3, "1 TSV rows")
    s.case("TS1 enum value outside its clause (F) set fails (kills MC5)", tsv(contribution_channel="zz-channel"),
           1, "contribution_channel='zz-channel' in clause (F) set")
    s.case("TS2 empty lifecycle_state fails", tsv(lifecycle_state="-"), 1, "lifecycle_state='-' in clause (F) set")
    s.case("TS3 security-private lifecycle fails (kills MC4)", tsv(lifecycle_state="security-private"), 1,
           "is security-private in a public register")
    s.case("TS3b security-private in a free cell fails (kills MC4)", tsv(upstream_ref="security-private"), 1,
           "is security-private in a public register")
    s.case("TS4 item not in the database fails", tsv(item_id="CON-999999"), 1, "item CON-999999 in database")
    s.case("TS5 item that is no register row's item fails (kills MC6)", tsv(item_id="CON-2011"), 1,
           "item CON-2011 is an item of a register row")
    s.case("TS6 a row with a missing cell fails",
           lambda d: (s.append(d, FORKS, "zz\tzz\n"),
                      subprocess.run([sys.executable, "-I", RENDERER, "--repo", d, "--write"], capture_output=True,
                                     env=s.env())), 1, "cells, header has")
    s.case("TS7 upstream_url that differs from the register row's upstream fails",
           tsv(upstream_url="https://github.com/MoonshotAI/kimi-cli"), 1, "== register row upstream")
    s.case("TS8 upstream_url on a host that is not github.com fails",
           tsv(upstream_url="https://evil-github.com/Sarrius/pi-multi-account"), 1, "is not an https://github.com")
    s.case("TS9 fork_url with no evidence file cannot be bound",
           tsv(fork_url="https://github.com/Sarrius/pi-multi-account"), 1, "cannot be bound")
    s.case("TS10 fork_url not named by its evidence file fails (reviewer P12)",
           tsv(fork_url="https://github.com/zz-fab/zz-fabricated", evidence_path=pi_ev, evidence_sha256=pi_sha), 1,
           "not found in its evidence file")
    s.case("TS11 golden-FALSE: fork_url named by its evidence file, matching sha256",
           tsv(fork_url="https://github.com/Sarrius/pi-multi-account", evidence_path=pi_ev, evidence_sha256=pi_sha),
           3, "1 TSV rows")
    plain_ev = EV + "/checker_red_old_register_reviewer_check.txt"  # names github.com/Sarrius/pi-multi-account
    s.case("TS11b golden-FALSE: fork_url named in the plain form by its evidence file",
           tsv(fork_url="https://github.com/Sarrius/pi-multi-account", evidence_path=plain_ev,
               evidence_sha256=hashlib.sha256(open(os.path.join(s.golden, plain_ev), "rb").read()).hexdigest()),
           3, "1 TSV rows")
    s.case("TS12 evidence glob fails", tsv(evidence_path=EV + "/*.txt"), 1, "UNRESOLVED")
    s.case("TS13 evidence with a line range fails", tsv(evidence_path=pi_ev + ":1-2"), 1, "UNRESOLVED")
    s.case("TS14 evidence sha256 that does not match the file fails",
           tsv(evidence_path=pi_ev, evidence_sha256="0" * 64), 1, "evidence sha256 matches the file")
    s.case("TS15 evidence path that is not tracked fails", tsv(evidence_path=EV + "/zz_absent_q9.txt"), 1,
           "UNRESOLVED")
    s.case("TS16 duplicate field line fails",
           lambda d: s.edit(d, FORKS, "# field dependency = dependency name\n",
                            "# field dependency = dependency name\n# field dependency = dependency name\n"), 1,
           "TSV field line for dependency is unique")

    # F6 argparse output goes through the sink; F7 a database path with URI-special characters
    outside = os.path.join(s.work, ACCT, "outside")
    s.case("U3 unknown option carrying an absolute path is redacted", None, 64,
           args=("--zz=%s/q" % outside,), absent=ACCT)
    s.case("U4 bad --timeout value carrying an absolute path is redacted", None, 64,
           args=("--offline", "--timeout", outside), absent=ACCT)
    for ch, label in (("#", "hash"), ("?", "question mark"), ("%41", "percent")):
        def db_special(d, ch=ch):
            sub = os.path.join(d, "h%s1" % ch)
            os.makedirs(sub)
            shutil.copy2(os.path.join(d, DB), os.path.join(sub, "workable_items.db"))
        name = "F7 --db path with a %s is opened as that file (no stray file)" % label
        if s.filter and s.filter not in name:
            continue
        d = s.copy("F7" + label.replace(" ", ""))
        db_special(d)
        sh("git", "add", "-A", cwd=d)
        before = set(os.listdir(d))
        rc, out = s.checker(d, "--offline", "--db", os.path.join(d, "h%s1" % ch, "workable_items.db"))
        stray = sorted(set(os.listdir(d)) - before)
        s.result(name, rc == 3 and not stray, "exit %d, stray %r\n%s" % (rc, stray, out[-600:]))
        if not s.keep:
            shutil.rmtree(d, ignore_errors=True)


# ---- review round 2 of the structural vehicle (R2-1..R2-6): reviewer inputs adopted as killing rows ---------

MENTIONS = "docs/third_party/tp_mentions.tsv"
PROBE = "docs/third_party/zz_probe.txt"
LUMEN = "github.com/ory/lumen"


def cases_r3(s, P):
    def declare(*rows):
        return lambda d: s.append(d, EXTN, "".join("\t".join(r) + "\n" for r in rows))

    def both(*fs):
        def f(d):
            for g in fs:
                g(d)
        return f

    def probe(text):  # a cited evidence file quoting the given names; tracked and in the manifest
        def f(d):
            open(os.path.join(d, PROBE), "w").write(text)
            s.prose(d, "Probe evidence: `%s`." % PROBE)
            sh("git", "add", "-A", cwd=d)
            s.remanifest(d)
        return f

    def track(rel, text="zz\n"):
        def f(d):
            os.makedirs(os.path.dirname(os.path.join(d, rel)), exist_ok=True)
            open(os.path.join(d, rel), "w").write(text)
        return f

    def cand(old, new):
        def f(d):
            s.edit(d, CAND, old, new)
            s.rerender(d)
        return f

    def desc_add(item, line):
        return lambda d: s.db(d, "update items set description = description || ? where atm_id=?", "\n" + line, item)

    def unbound_add(line):  # the first item that is neither bound nor listed in tp_mentions.tsv
        def f(d):
            c = sqlite3.connect(os.path.join(d, DB))
            other = c.execute("select atm_id from items where description not like '%egister%row%' "
                              "order by atm_id limit 1").fetchone()[0]
            c.close()
            desc_add(other, line)(d)
        return f

    # R2-1: a code-term is an identifier path (allow-list), never a name of this repository (MD6, MD7, MD10)
    s.case("C1 code-term holding '/' is refused (kills MD7 and its port)", declare(("zz/obj.field", "code-term", LUMEN)),
           1, "not a code term")
    s.case("C2 code-term without a dot is refused (Z55, kills MD6 and its port)",
           declare(("zzNoDot", "code-term", LUMEN)), 1, "not a code term")
    s.case("C3 code-term equal to a nested tracked directory name is refused (kills MD10 and its port)",
           both(track("docs/zz.dir/a.txt"), declare(("zz.dir", "code-term", LUMEN)), P("It reads `zz.dir`.")), 1,
           "names a file or directory of this repository")
    s.case("C4 code-term equal to a tracked file base name is refused",
           both(declare(("candidates.tsv", "code-term", LUMEN)), P("It reads `candidates.tsv`.")), 1,
           "names a file or directory of this repository")
    s.case("C5 code-term whose upstream is not a known repository is refused",
           declare(("zz.obj", "code-term", "github.com/zz-fab/zz")), 1, "is not a known repository")
    s.case("Z50 code-term `Constitution.md:99999` (a root file with a range) is refused",
           both(declare(("Constitution.md:99999", "code-term", LUMEN)), P("See `Constitution.md:99999`.")), 1,
           "not a code term")
    s.case("Z50c the citation `Constitution.md:99999` is judged as the repository file",
           P("See `Constitution.md:99999`."), 1, "carries a range")
    s.case("Z50d a declared upstream-path never hides a repository file with a range",
           both(declare(("Constitution.md", "upstream-path", LUMEN)), P("See `Constitution.md:99999`.")), 1,
           "carries a range")
    s.case("Z50e the citation `Constitution.md#L5` (a '#' part on a repository file) is refused",
           P("See `Constitution.md#L5`."), 1, "with a '#' part")
    s.case("Z51 code-term shaped as a fabricated evidence file name is refused (not quoted in any cited file)",
           both(declare(("lumen_stdio_eof_repro_rerun2.txt", "code-term", LUMEN)),
                P("See `lumen_stdio_eof_repro_rerun2.txt`.")), 1, "not quoted in any file the register cites")
    s.case("Z52 code-term shaped as a host name is refused",
           both(declare(("api.zz-fab.example", "code-term", LUMEN)), P("It calls `api.zz-fab.example`.")), 1,
           "not a code term")
    s.case("Z53 code-term holding a TP id `TP-99.x` is refused",
           both(declare(("TP-99.x", "code-term", LUMEN)), P("It reads `TP-99.x`.")), 1, "not a code term")
    s.case("Z54 code-term holding '://' is refused", declare(("zz://a.b", "code-term", LUMEN)), 1, "not a code term")
    s.case("Z58 code-term with a range-shaped suffix `os.Exit:99` is refused",
           both(declare(("os.Exit:99", "code-term", LUMEN)), P("See `os.Exit:99`.")), 1, "not a code term")
    s.case("Z56 an upstream-path equal to a root file, used bare, is unused (the bare name is the repository file)",
           both(declare(("Constitution.md", "upstream-path", LUMEN)), P("Upstream `Constitution.md` says so.")), 1,
           "cite it as github.com/OWNER/REPO/Constitution.md")
    s.case("Z56b golden-FALSE: the qualified form github.com/OWNER/REPO/<upstream-path> passes (R2-6)",
           both(declare(("Constitution.md", "upstream-path", LUMEN)),
                P("Upstream `github.com/ory/lumen/Constitution.md` says so."),
                probe("ory/lumen file Constitution.md\n")), 3, "VERDICT: PASS-OFFLINE")
    s.case("Z56c the qualified form under another repository fails",
           both(declare(("Constitution.md", "upstream-path", LUMEN)),
                P("Upstream `github.com/Sarrius/pi-multi-account/Constitution.md` says so.")), 1,
           "an upstream-path declared for OWNER/REPO")
    s.case("Z56d the qualified form of an undeclared upstream file fails",
           P("Upstream `github.com/ory/lumen/zz_absent.go` says so."), 1, "an upstream-path declared for OWNER/REPO")
    s.case("C6 golden-FALSE: declared code-terms `tp.x1` and `tpl.Execute`, quoted in a cited file, pass (R2-6)",
           both(declare(("tp.x1", "code-term", LUMEN), ("tpl.Execute", "code-term", LUMEN)),
                P("The fields `tp.x1` and `tpl.Execute` are code."), probe("tp.x1 and tpl.Execute\n")), 3,
           "VERDICT: PASS-OFFLINE")
    s.case("C7 a declared code-term quoted only inside a longer name is not quoted (token boundaries)",
           both(declare(("tpl.Exec", "code-term", LUMEN)), P("It calls `tpl.Exec`."), probe("tpl.Execute\n")), 1,
           "not quoted in any file the register cites")
    s.case("C8 a declared npm-package not quoted in any cited file fails",
           both(declare(("@zz-fab/zzpkg", "npm-package", "-")), P("The package `@zz-fab/zzpkg` is unrelated.")), 1,
           "not quoted in any file the register cites")
    s.case("C8b golden-FALSE: the same npm-package quoted in a cited file passes",
           both(declare(("@zz-fab/zzpkg", "npm-package", "-")), P("The package `@zz-fab/zzpkg` is unrelated."),
                probe("npm view @zz-fab/zzpkg\n")), 3, "VERDICT: PASS-OFFLINE")
    s.case("C9 a declared url not quoted in any cited file fails",
           both(declare(("https://zz-fab.example/a", "url", "-")), P("See `https://zz-fab.example/a`.")), 1,
           "not quoted in any file the register cites")

    # R2-2: item ids and TP ids in code spans are checked (MD8, MD9)
    s.case("E8 item id in a code span `CON-424242` fails (kills MD8)", P("Related item `CON-424242`."), 1,
           "item id CON-424242 is not in the database")
    s.case("E9 TP id in a code span `TP-10` fails (kills MD9 and its port)", P("see `TP-10` here"), 1, "TP token")
    s.case("E9b TP look-alike in a code span `TP.10` fails", P("see `TP.10` here"), 1, "TP token")
    s.case("E9c lower-case TP id with '-' in a code span `tp-10` fails", P("see `tp-10` here"), 1, "TP token")
    s.case("Z43 lower-case item id in a code span `con-424242` fails", P("Related item `con-424242`."), 1, "lower-case")
    s.case("Z62 lower-case item id in a code span in a generated block fails",
           cand("measured byte-identical HTTP 429 bodies", "measured byte-identical HTTP 429 bodies (`con-424242`)"),
           1, "lower-case")
    s.case("F19 golden-FALSE: `tp1` in a code span passes (R2-6)", P("The field `tp1` is unrelated."), 3,
           "VERDICT: PASS-OFFLINE")
    s.case("E10 golden-FALSE: an existing item id in a code span passes", P("Related item `CON-2011`."), 3,
           "VERDICT: PASS-OFFLINE")

    # R2-3: default deny for TP ids in item descriptions (replaces the order-dependent binding recogniser)
    for name, line in (("W1 Z70 'Row TP-01 of the register'", "Row TP-01 of the register."),
                       ("W2 Z71 \"the register's row TP-01\"", "Bound to the register's row TP-01."),
                       ("W3 Z72 'Register entry: TP-01'", "**Register entry:** TP-01 in `%s`" % REG),
                       ("W4 Z73 'register row number TP-01'", "register row number TP-01"),
                       ("W4b Z74 'REGISTER ROW: tp-01'", "REGISTER ROW: tp-01"),
                       ("W4c a bare 'see TP-01'", "see TP-01")):
        s.case(name + " in an unlisted item fails", unbound_add(line), 1, "names a row of this register")
    s.case("W5 a bound item naming another row fails", desc_add("CON-2002", "See also TP-02."), 1,
           "other than its own")
    s.case("W5b a bound item naming its own row in a non-canonical form fails", desc_add("CON-2002", "Candidate TP 01."),
           1, "other than its own")
    s.case("W5c golden-FALSE: a bound item naming its own row again passes", desc_add("CON-2002", "Again TP-01."), 3,
           "VERDICT: PASS-OFFLINE")
    s.case("W6 a listed item naming a row in a non-canonical form fails", desc_add("CON-2012", "row TP 05"), 1,
           "is not exactly TP-<digits> naming a row")
    s.case("W6b a listed item naming a row that does not exist fails", desc_add("CON-2012", "row TP-10"), 1,
           "is not exactly TP-<digits> naming a row")
    s.case("W7 a listed item holding a binding line fails",
           desc_add("CON-2012", "**Register row:** TP-01 in `%s`" % REG), 1, "holds a binding line")
    s.case("W8 a tp_mentions.tsv entry for a missing item fails", lambda d: s.append(d, MENTIONS, "CON-999999\tzz\n"),
           1, "is not an item of the database")
    s.case("W8b a tp_mentions.tsv entry for a register row's item fails",
           lambda d: s.append(d, MENTIONS, "CON-2002\tzz\n"), 1, "is a register row's item")
    s.case("W8c a tp_mentions.tsv entry listed twice fails", lambda d: s.append(d, MENTIONS, "CON-2012\tzz\n"), 1,
           "listed twice")
    s.case("W9 golden-FALSE: a listed item naming rows in the canonical form passes",
           desc_add("CON-2012", "Scope: rows TP-01..TP-09."), 3, "VERDICT: PASS-OFFLINE")
    s.case("W10 CON-2012 removed from tp_mentions.tsv: its row mentions fail",
           lambda d: open(os.path.join(d, MENTIONS), "w").write("item\treason\n"), 1, "CON-2012 names a row")
    s.case("W11 tp_mentions.tsv absent is BLIND", lambda d: os.remove(os.path.join(d, MENTIONS)), 2,
           "tp_mentions.tsv cannot be read")
    s.case("W11b tp_mentions.tsv with a wrong header fails",
           lambda d: s.edit(d, MENTIONS, "item\treason\n", "item\twhy\n"), 1, "tp mentions:")

    def untrack(d):
        sh("git", "add", "-A", cwd=d)
        sh("git", "rm", "-q", "--cached", MENTIONS, cwd=d)
    s.case("W12 tp_mentions.tsv untracked fails", untrack, 1, "tp_mentions.tsv is tracked", git_add=False)

    # R2-4/R2-5: free-text numbers, ranges and look-alikes in a closed grammar
    victim = EV + "/kimi_code_upstream.txt"  # cited as a whole file by the register; 7 lines
    s.case("Z30 detached ':99999' with no citation before it on the line fails", P("Also used at :99999 in the file."),
           1, "detached :99999 does not follow a file citation")
    s.case("D1 detached ':99999' after a repository file citation fails (beyond its lines)",
           P("See `%s` (also :99999)." % victim), 1, "is not a range 1 <= a <= b")
    s.case("D1b detached ':3-2' after a repository file citation fails", P("See `%s` (also :3-2)." % victim), 1,
           "is not a range 1 <= a <= b")
    s.case("D1c golden-FALSE: detached ':2' after a repository file citation passes",
           P("See `%s` (also :2)." % victim), 3, "VERDICT: PASS-OFFLINE")
    s.case("D1d detached ':3' after a URL fails", P("See `https://api.kimi.ai` and :3."), 1,
           "detached :3 does not follow a file citation")
    s.case("D1e detached ':3' after a code-term fails", P("See `os.Exit` and :3."), 1,
           "detached :3 does not follow a file citation")
    s.case("Z31 issue number '#999999' not quoted in any cited file fails", P("Fixed upstream by #999999."), 1,
           "#999999 is not quoted")
    s.case("D2 golden-FALSE: issue number '#1567', quoted in a cited file, passes", P("Upstream issue #1567 is related."),
           3, "VERDICT: PASS-OFFLINE")
    s.case("D2b '#15' (a prefix of a quoted '#1567') fails", P("Upstream issue #15 is related."), 1, "#15 is not quoted")
    s.case("Z32 section number with no heading in the anchor file fails", P("This is required by §11.4.999."), 1,
           "section 11.4.999 names no heading")
    s.case("D3 golden-FALSE: a section number with a heading passes", P("See §11.4.35 for this."), 3,
           "VERDICT: PASS-OFFLINE")
    s.case("D3b a section number with a heading only as a prefix fails", P("See §11.4.3 for this."), 1,
           "section 11.4.3 names no heading")
    s.case("Z33 range whose second half is bare 'TP-01..99' fails", P("Rows TP-01..99 are open."), 1,
           "prose word grammar")
    s.case("Z34 range 'TP-01..TP-99' naming rows that do not exist fails", P("Rows TP-01..TP-99 are open."), 1,
           "range TP-01..TP-99")
    s.case("D4 range across two prefixes fails", P("Rows TP-01..CON-2002 are open."), 1, "range TP-01..CON-2002")
    s.case("D4b descending range fails", P("Items CON-2010..CON-2002 are open."), 1, "range CON-2010..CON-2002")
    s.case("D4c range of more than 200 ids fails", P("Items CON-290..CON-491 exist."), 1, "range CON-290..CON-491")
    s.case("D4d golden-FALSE: a range of exactly 200 existing ids passes", P("Items CON-290..CON-490 exist."), 3,
           "VERDICT: PASS-OFFLINE")
    s.case("D5 golden-FALSE: ranges of existing ids pass", P("Rows TP-02..TP-04 and CON-2003..CON-2005 hold."), 3,
           "VERDICT: PASS-OFFLINE")
    s.case("Z22 IPv4 address '10.9.8.7' fails", P("The host 10.9.8.7 answered."), 1, "prose word grammar")
    s.case("D6 golden-FALSE: a three-part version '1.29.0' passes", P("Version 1.29.0 was installed."), 3,
           "VERDICT: PASS-OFFLINE")
    s.case("Z25 tilde word '~zz' fails ('~' is no longer stripped)", P("see ~zz for it"), 1, "prose word grammar")
    s.case("D7 golden-FALSE: '~40%' passes", P("It cost ~40% of a core."), 3, "VERDICT: PASS-OFFLINE")
    for name, text in (("Z40 'CON-424242a'", "Related item CON-424242a."),
                       ("Z41 'CON_424242'", "Related item CON_424242."),
                       ("Z42 'CON 424242'", "Related item CON 424242."),
                       ("Z42b 'tp_01'", "Related row tp_01.")):
        s.case(name + " (an id look-alike) fails", P(text), 1, "looks like an item or TP id")
    s.case("D8 golden-FALSE: possessive 'CON-2002's' passes (F12)", P("The CON-2002's binding is exact."), 3,
           "VERDICT: PASS-OFFLINE")
    s.case("D9 a prose word that names a tracked file fails", both(track("docs/zz.1"), P("see zz.1 here")), 1,
           "names a file or directory of this repository")

    # R2-6: false refusals measured by the reviewer (r2_falserefuse.py F01-F18), each a golden-FALSE
    for name, text in (("F01 'e.g.'", "Several runs, e.g. the second, failed."),
                       ("F02 'i.e.'", "The base, i.e. the merge base, is unchanged."),
                       ("F03 'and/or'", "Archive and/or delete the fork."),
                       ("F04 '1,231'", "The fork is 1,231 commits behind."),
                       ("F05 'Node.js'", "The extension runs on Node.js only."),
                       ("F06 'v1.6.7-rc1'", "The candidate v1.6.7-rc1 was not tested."),
                       ("F07 '12:30'", "The run started at 12:30 UTC."),
                       ("F08 'v1.6.7's'", "The v1.6.7's notes are silent."),
                       ("F09 'C++'", "The parser is written in C++ upstream."),
                       ("F10 '3.5x'", "It was 3.5x slower."),
                       ("F11 'a -- b'", "The probe -- a read-only one -- passed."),
                       ("F13 '1/2'", "Half (1/2) of the runs failed."),
                       ("F14 'ASP.NET'", "Unrelated to ASP.NET entirely."),
                       ("F14b 'HTTP/2'", "The probe used HTTP/2 only."),
                       ("F17 'TCP 1'", "The TCP 1 connection was reused."),
                       ("F18 'top 3'", "The top 3 hits were read.")):
        s.case(name + " golden-FALSE passes in prose", P(text), 3, "VERDICT: PASS-OFFLINE")

    # named limits, each pinned by a test so a change of behaviour is seen
    s.case("L1 named limit: an upstream-path line range is not checked (Z57)", P("See `cmd/root.go:99999`."), 3,
           "VERDICT: PASS-OFFLINE")
    s.case("L1b named limit: a detached ':N' after an upstream-path is not checked",
           P("See `cmd/root.go` and :99999."), 3, "VERDICT: PASS-OFFLINE")
    s.case("L2 named limit: an id with an unknown lower-case prefix passes (Z45b)", P("Related item zzq-424242."), 3,
           "VERDICT: PASS-OFFLINE")
    s.case("L3 named limit: a row number spelled out passes (Z4b)", P("See row ten of the register."), 3,
           "VERDICT: PASS-OFFLINE")
    s.case("L4 by design: a TP look-alike inside a code span is refused (Z17)",
           P("The text `TP&#45;10x` is literal."), 1, "TP token")
    s.case("L5 by design: 'e.g.' in a code span must resolve (F15; the prose spelling passes)",
           P("Several runs (`e.g.` the second) failed."), 1, "e.g.")
    s.case("L5b by design: 'HTTP/2' in a code span must resolve (F16; the prose spelling passes)",
           P("The probe used `HTTP/2` only."), 1, "HTTP/2")


def sums_impl(tool):
    """Identify a sha256sum implementation by behaviour, not by name: an unknown option is reported by GNU
    getopt as "unrecognized option '--zz-badflag'" and by uutils (clap) as "unexpected argument '--zz-badflag'"."""
    try:
        r = subprocess.run([tool, "--zz-badflag"], capture_output=True, text=True, timeout=20)
    except (OSError, subprocess.TimeoutExpired):
        return "unknown"
    if r.returncode == 0:
        return "unknown"
    if "unrecognized option" in r.stderr:
        return "GNU"
    if "unexpected argument" in r.stderr:
        return "uutils"
    return "unknown"


def sums_differential_units(s):
    """D7: two sha256sum implementations must agree (exit 0 or not) on every SUMS shape the grammar meets. The
    implementations are identified by behaviour (sums_impl); the same implementation twice is no differential."""
    fakes = os.path.join(s.work, "sums_impl_fakes")
    os.makedirs(fakes, exist_ok=True)
    for name, body in (("getopt", "echo \"$0: unrecognized option '$1'\" >&2; exit 1"),
                       ("clap", "echo \"error: unexpected argument '$1' found\" >&2; exit 2"),
                       ("silent", "exit 0")):
        open(os.path.join(fakes, name), "w").write("#!/bin/sh\n%s\n" % body)
        os.chmod(os.path.join(fakes, name), 0o755)
    got = [sums_impl(os.path.join(fakes, n)) for n in ("getopt", "clap", "silent")]
    s.result("T11d behaviour probe classifies getopt, clap and a silent tool as GNU, uutils, unknown (%s)"
             % ", ".join(got), got == ["GNU", "uutils", "unknown"])
    found = [t for t in (shutil.which("sha256sum"), shutil.which("gnusha256sum")) if t]
    impls = {}
    for t in found:
        impls.setdefault(sums_impl(t), t)
    for t in found:
        print("INFO    T11d %s is %s by behaviour" % (os.path.basename(t), sums_impl(t)))
    if "GNU" not in impls or "uutils" not in impls:
        s.skipped += 1
        print("SKIP    T11d differential: GNU and uutils sha256sum are not both present (by behaviour: %s)"
              % (", ".join(sorted(impls)) or "none"))
        return
    tools = [impls["uutils"], impls["GNU"]]
    good = hashlib.sha256(b"a\n").hexdigest()
    shapes = [("plain", "%s  a.txt\n" % good), ("binary marker", "%s *a.txt\n" % good),
              ("./ prefix", "%s  ./a.txt\n" % good), ("// inside", "%s  d//a.txt\n" % good),
              ("/./ inside", "%s  d/./a.txt\n" % good), ("zz/.. inside", "%s  zz/../a.txt\n" % good),
              ("CRLF line", "%s  a.txt\r\n" % good), ("trailing blank line", "%s  a.txt\n\n" % good),
              ("BSD tag", "SHA256 (a.txt) = %s\n" % good), ("wrong hash", "%s  a.txt\n" % ("0" * 64)),
              ("improper line", "%s  a.txt\nzz not a line\n" % good)]
    for label, sums in shapes:
        d = tempfile.mkdtemp(prefix="sums_diff_", dir=s.work)
        os.makedirs(os.path.join(d, "d"))
        os.makedirs(os.path.join(d, "zz"))
        for p in ("a.txt", "d/a.txt"):
            open(os.path.join(d, p), "w").write("a\n")
        open(os.path.join(d, "SHA256SUMS"), "w", newline="").write(sums)
        rcs = [subprocess.run([t, "--check", "--strict", "--quiet", "SHA256SUMS"], cwd=d, capture_output=True,
                              timeout=20).returncode for t in tools]
        s.result("T11d differential %s: uutils exit %d, GNU exit %d" % (label, rcs[0], rcs[1]),
                 (rcs[0] == 0) == (rcs[1] == 0))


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




# ---- review round 4 of the structural vehicle: the reviewer's surviving code mutants (RM2-RM14), its attack
# inputs (A1-A20), its golden-FALSE inputs (G5, G8) and the round-5 structural tokenizer ----------------------
# Each RM case is the witness input of the reviewer's r4_equiv.py (tip FAIL, mutant PASS), adopted verbatim.
CONFUSABLE_CASES = (  # (code point, role): the character stands in for that letter of a TP token
    ("Т", "T"), ("т", "t"), ("Τ", "T"), ("τ", "t"),
    ("Р", "P"), ("р", "p"), ("Ρ", "P"), ("ρ", "p"),
    ("О", "O"), ("о", "O"), ("Ο", "O"), ("ο", "O"),
    ("І", "O"), ("Ι", "O"), ("Ӏ", "O"), ("ӏ", "O"),
)


def cases_r5(s, P):
    def declare(*rows):
        return lambda d: s.append(d, EXTN, "".join("\t".join(r) + "\n" for r in rows))

    def both(*fs):
        def f(d):
            for g in fs:
                g(d)
        return f

    def probe(text):
        def f(d):
            open(os.path.join(d, PROBE), "w").write(text)
            s.prose(d, "Probe evidence: `%s`." % PROBE)
            sh("git", "add", "-A", cwd=d)
            s.remanifest(d)
        return f

    def desc_add(item, line):
        return lambda d: s.db(d, "update items set description = description || ? where atm_id=?", "\n" + line, item)

    big = EV + "/pi_multi_account_upstream.txt"

    def embed_binding(d):  # the reviewer's RM7 input: the binding line kept, but after 'Note: ' on its line
        c = sqlite3.connect(os.path.join(d, DB))
        want = "**Register row:** TP-01 in `%s`" % REG
        desc = c.execute("select description from items where atm_id='CON-2002'").fetchone()[0]
        c.execute("update items set description=? where atm_id='CON-2002'", (desc.replace(want, "Note: " + want),))
        c.commit()
        c.close()

    # RM survivors of review round 4, each with its witness input
    s.case("RM2 detached ':0' after a repository file citation fails", P("See `%s` (also :0)." % big), 1,
           "is not a range 1 <= a <= b")
    s.case("RM3 a code-term quoted only as the prefix of a dotted name is not quoted",
           both(declare(("tpl.Exec", "code-term", LUMEN)), P("It calls `tpl.Exec`."), probe("tpl.Exec.Run\n")), 1,
           "not quoted in any file the register cites")
    s.case("RM4 section '§11.4.3050' (the anchor's own number as a prefix) fails", P("Required by §11.4.3050 here."),
           1, "section 11.4.3050 names no heading")
    s.case("RM5 look-alike with two spaces 'CON  424242' fails", P("Related item CON  424242 here."), 1,
           "looks like an item or TP id")
    s.case("RM7 a binding line that is not a whole line of the description fails", embed_binding, 1,
           "holds its binding line exactly once (found it 0 times)")
    s.case("RM9 an npm-package with a line range `@pi-plugins/no-spinner:5` fails",
           P("See `@pi-plugins/no-spinner:5` here."), 1, "is not a tracked path, a known repository")
    s.case("RM10 a known repository with a line range `github.com/ory/lumen:5` fails",
           P("See `github.com/ory/lumen:5` here."), 1, "is not a known github.com/OWNER/REPO")
    s.case("RM12 look-alike inside a code span `CON 424242` fails", P("Related item `CON 424242` here."), 1,
           "looks like an item or TP id")
    s.case("RM13 '#999999' quoted only inside a character reference '&#999999;' is not quoted",
           both(P("Fixed upstream by #999999 here."), probe("entity &#999999; only\n")), 1, "#999999 is not quoted")
    s.case("RM14 look-alike with an underscore suffix 'CON-2002_x' fails", P("Related item CON-2002_x here."), 1,
           "looks like an item or TP id")

    # the reviewer's attack inputs (r4_attack.py), each a refusal now; one claim tokenizer for prose and spans
    for name, text, needle in (
            ("A1 'CON.424242'", "Related item CON.424242 here.", "looks like an item or TP id"),
            ("A2 \"CON'424242\"", "Related item CON'424242 here.", "looks like an item or TP id"),
            ("A3 `§11.4.999` in a code span", "Required by `§11.4.999` here.", "section 11.4.999 names no heading"),
            ("A4 `#999999` in a code span", "Fixed upstream by `#999999` here.", "#999999 is not quoted"),
            ("A5 `10.9.8.7` in a code span", "The host `10.9.8.7` answered.", "is an IPv4 address"),
            ("A6 detached `:99999` as its own code span", "See `%s` `:99999` here." % big, "is not a range 1 <= a <= b"),
            ("A7 detached ':99999' inside the citation's code span", "See `%s :99999` here." % big,
             "is not a range 1 <= a <= b"),
            ("A8 clause §11.4.305(Z) of the anchor", "Required by §11.4.305(Z) here.", "clause (Z)"),
            ("A9 clause §11.4.66(ZZ) of another section", "Required by §11.4.66(ZZ) here.", "clause (ZZ)"),
            ("A10 `TP-01..99` in a code span", "Rows `TP-01..99` are open.", "bare second half"),
            ("A11 'CON-2002.1'", "See item CON-2002.1 here.", "looks like an item or TP id"),
            ("A12 'TP-01.5'", "See row TP-01.5 here.", "looks like an item or TP id"),
            ("A19 'CON - 424242'", "Related item CON - 424242 here.", "looks like an item or TP id"),
            ("A20 'con.424242'", "Related item con.424242 here.", "looks like an item or TP id"),
            ("A22 range `CON-2002..CON-999999` in a code span", "Items `CON-2002..CON-2099` are open.",
             "range CON-2002..CON-2099"),
            ("A23 lower-case range in a code span", "Items `con-2002..con-2005` are open.", "range con-2002..con-2005"),
            ("A24 detached ':0' in a code span", "See `%s` `:0` here." % big, "is not a range 1 <= a <= b"),
            ("A26 'CON-2002abc' (letter suffix)", "See item CON-2002abc here.", "looks like an item or TP id"),
            ("A27 'CON_424242' (underscore separator)", "Related item CON_424242 here.", "looks like an item or TP id"),
            ("A25 '#999999' in link text", "See [#999999](#5-recommendation) here.", "#999999 is not quoted")):
        s.case(name + " fails", P(text), 1, needle)
    for name, line in (("A14 Cyrillic 'ТР-01'", "Row ТР-01 of the register."),
                       ("A15 fullwidth 'ＴＰ-01'", "Row ＴＰ-01 of the register.")):
        s.case(name + " in an unlisted item fails", desc_add("CON-2013", line), 1, "names a row of this register")
    # one case per confusable entry of the checker: the character alone makes the token a TP token
    for cp, role in CONFUSABLE_CASES:
        token = {"T": cp + "P-01", "t": cp + "p-01", "P": "T" + cp + "-01", "p": "t" + cp + "-01",
                 "O": "TP" + cp + "x"}[role]
        s.case("H%04X confusable U+%04X in an unlisted item fails" % (ord(cp), ord(cp)),
               desc_add("CON-2013", "Row %s of the register." % token), 1, "names a row of this register")
    s.case("H0 golden-FALSE: an unlisted item with a non-confusable non-ASCII word passes",
           desc_add("CON-2013", "Row ЖЖ-01 of the register."), 3, "VERDICT: PASS-OFFLINE")

    # golden-FALSE: every prose alternative and every closed word, in one paragraph (each alternative's
    # removal by the generated mutants makes this case fail)
    s.case("GA golden-FALSE: one word of every prose alternative passes",
           P("Words v1.6.7's, ## --, ranges TP-02..TP-04, issue #1567, after `%s` at :2, ~40%%, 12.5%%, "
             "2026-12-08T22:30:00Z, §11.4.35, --offline, 2 + 2 - 1, e.g. this, 1/2, HTTP/2, 1,231, 3.5x, 12:30, "
             "v1.6.7-rc1, and/or, TCP/IP, I/O, read/write, input/output, client/server, Node.js, ASP.NET, "
             "C++, F#, .NET and C# all pass." % big), 3, "VERDICT: PASS-OFFLINE")
    s.case("G5 golden-FALSE: 'C#' in prose passes", P("The C# client is unrelated."), 3, "VERDICT: PASS-OFFLINE")
    s.case("G8 golden-FALSE: 'TCP/IP' in prose passes", P("The TCP/IP stack is fine."), 3, "VERDICT: PASS-OFFLINE")
    s.case("G9 golden-FALSE: clauses §11.4.305(A)(3) and §11.4.66(B) that exist pass",
           P("See §11.4.305(A)(3) and §11.4.66(B) here."), 3, "VERDICT: PASS-OFFLINE")
    s.case("G10 golden-FALSE: an existing range and section in code spans pass",
           P("Rows `TP-02..TP-04` under `§11.4.35` hold."), 3, "VERDICT: PASS-OFFLINE")
    s.case("G11 golden-FALSE: `CON-2002's` and 'CON-2002.' at a sentence end pass",
           P("The `CON-2002` item is CON-2002."), 3, "VERDICT: PASS-OFFLINE")
    s.case("Y20 a slash pair outside the closed list fails ('docs/zz' in prose)", P("See docs/zz here."), 1,
           "prose word grammar")


# ---- the structural replacement item (review round 5 of the first vehicle, R5-1 to R5-5) --------------------
# Q1-Q16: the round-5 reviewer's surviving code mutants CM1-CM12, CM15 and CM16, each killed by the witness
# input of its r5_equiv.py (tip FAIL, mutant PASS-OFFLINE), adopted verbatim. Q20-Q27: the members of the
# look-alike and free-text-claim classes R5-2 to R5-4 still accepted at 8e09c468, now refused by one
# separator class (any run of non-alphanumeric characters), a '-' sub-id suffix, a section-sign rule, the
# 'section N.N' word form and dotless tracked files. Q30-Q33: R5-5 false refusals (golden-FALSE). Q40-Q41:
# the limits L9 and L10, pinned in the direction the docstring states.
def cases_r6(s, P):
    big = EV + "/pi_multi_account_upstream.txt"

    def desc_add(item, line):
        return lambda d: s.db(d, "update items set description = description || ? where atm_id=?", "\n" + line, item)

    def tsv_double_map(d):  # CM16 witness: a second column mapped to the phrase 'fix commits'
        p = os.path.join(d, FORKS)
        out = []
        for l in open(p, encoding="utf-8").read().split("\n"):
            out.append(l)
            if l == "# field fix_commits = fix commits":
                out.append("# field fix_commits2 = fix commits")
        for i, l in enumerate(out):
            if l and not l.startswith("#"):
                out[i] = l + "\tfix_commits2"
                break
        open(p, "w", encoding="utf-8").write("\n".join(out))

    def dotless(text, cite, remanifest=False):  # a tracked file whose name has no '.' or '/'
        def f(d):
            open(os.path.join(d, "ZZNOTICE"), "w").write(text)
            s.prose(d, cite)
            if remanifest:
                sh("git", "add", "-A", cwd=d)
                s.remanifest(d)
        return f

    look = "looks like an item or TP id"
    for name, text, needle in (
            ("Q1 CM1/CM12 second clause '§11.4.305(A)(9)'", "Required by §11.4.305(A)(9) here.", "clause (9)"),
            ("Q2 CM2 clause of another section '§11.4.66(E)'", "Required by §11.4.66(E) here.", "clause (E)"),
            ("Q3 CM3 clause letter present only bare '§11.4.305(R)'", "Required by §11.4.305(R) here.", "clause (R)"),
            ("Q4 CM4 lower-case clause `§11.4.305(zz)`", "Required by `§11.4.305(zz)` here.", "clause (zz)"),
            ("Q5 CM5 upper-case letter suffix 'CON-2002X'", "See item CON-2002X here.", look),
            ("Q6 CM6 detached '(:99999)' in parentheses", "See `%s` (:99999) here." % big,
             "is not a range 1 <= a <= b"),
            ("Q7 CM7 look-alike after '-' `-CON.424242`", "Related item `-CON.424242` here.", look),
            ("Q8 CM8 dotless section '§12'", "Required by §12 here.", "section 12 names no heading"),
            ("Q9 CM9 look-alike of an existing id 'CON.2002'", "See item CON.2002 here.", look),
            ("Q10 CM10 ':5' before the citation in one span", "See `:5 %s` here." % big,
             "does not follow a file citation"),
            ("Q11 CM11 IPv4 with a trailing dot `10.9.8.7.`", "The host `10.9.8.7.` answered.", "is an IPv4 address"),
            # R5-2 and R5-3: one separator class, repeated and mixed marks included
            ("Q20 R5-2 repeated mark `CON__424242`", "Related item `CON__424242` here.", look),
            ("Q21a `CON--424242`", "Related item `CON--424242` here.", look),
            ("Q21b `CON..424242`", "Related item `CON..424242` here.", look),
            ("Q21c `CON:424242`", "Related item `CON:424242` here.", look),
            ("Q21d `CON#424242`", "Related item `CON#424242` here.", look),
            ("Q21e `CON+424242`", "Related item `CON+424242` here.", look),
            ("Q21f `CON~424242`", "Related item `CON~424242` here.", look),
            ("Q21g `CON,424242`", "Related item `CON,424242` here.", look),
            ("Q21h `CON=424242`", "Related item `CON=424242` here.", look),
            ("Q21i mixed marks `CON_-424242`", "Related item `CON_-424242` here.", look),
            ("Q22a '-' sub-id `CON-2002-1`", "See item `CON-2002-1` here.", look),
            ("Q22b '-' sub-id 'TP-01-5' in prose", "See row TP-01-5 here.", look),
            ("Q22c hyphen range `CON-2002-2099`", "Items `CON-2002-2099` are open.", look),
            ("Q23 section running into a letter '§11.4.66Z'", "Required by §11.4.66Z here.", "runs into"),
            ("Q24 section sign apart from its number `§ 11.4.999`", "Required by `§ 11.4.999` here.",
             "section sign"),
            ("Q25 clause apart from its section '§11.4.66 (Z)'", "Required by §11.4.66 (Z) here.",
             "apart from its section number"),
            ("Q26 'section 11.4.999' without the sign", "Required by section 11.4.999 here.",
             "section 11.4.999 names no heading"),
            ("Q26b 'Section 11.4.999' without the sign", "Section 11.4.999 says so.",
             "section 11.4.999 names no heading")):
        s.case(name + " fails", P(text), 1, needle)
    s.case("Q15 CM15 two-step homoglyph (NFKC then confusable) in an unlisted item fails",
           desc_add("CON-2013", "Row \U0001D6BBP-01 of the register."), 1, "names a row of this register")
    s.case("Q16 CM16 a second TSV column mapped to an already consumed phrase fails", tsv_double_map, 1,
           "TSV column fix_commits2 maps to clause (F) phrase 'fix commits'")
    # R5-4: a tracked dotless file is judged as that path, with or without a line range
    s.case("Q27 R5-4 `ZZNOTICE:99999` (a tracked dotless file) fails", dotless("a\nb\n", "See `ZZNOTICE:99999` here."),
           1, "is beyond the file's 2 lines")
    s.case("Q27b golden-FALSE: `ZZNOTICE:2` with its manifest line passes",
           dotless("a\nb\n", "See `ZZNOTICE:2` here.", remanifest=True), 3, "VERDICT: PASS-OFFLINE")
    # R5-5: false refusals measured by the round-5 reviewer (each a golden-FALSE)
    for name, text in (("Q30 '.NET' in prose", "The .NET client is unrelated."),
                       ("Q31 `.NET` in a code span", "The `.NET` client is unrelated."),
                       ("Q32 'F#' in prose", "The F# client is unrelated."),
                       ("Q33 closed words in code spans", "The `Node.js`, `TCP/IP` and `F#` names are unrelated."),
                       ("Q34 separator class leaves canonical lists alone", "Items CON-2002, CON-2003, TP-01 and TP-02."),
                       ("Q35 a clock and a dotted version in spans", "At `12:30` with `v1.2.3.4` it ran.")):
        s.case(name + " passes (golden-FALSE)", P(text), 3, "VERDICT: PASS-OFFLINE")
    # declared limits, pinned in the stated direction (accepted, so a change of behaviour is seen)
    s.case("Q40 (was limit L9, closed in round 2) a clause list continuation '§11.4.66(B) and (Z)' is read",
           P("Required by §11.4.66(B) and (Z) here."), 1, "clause (Z) does not occur")
    s.case("Q41 limit L10: a detached ':N' glued to '.' or ':' is not read",
           P("See `%s` and `.:99999` or `::99999` here." % big), 3, "VERDICT: PASS-OFFLINE")


# ---- round 2 of the structural replacement (review r6, findings R6-1 to R6-9) ------------------------------
# R7m*: the reviewer's eleven code mutants M1-M11 (harness r6_witness.py), each witness adopted verbatim, plus a
# port witness (R7p*) for the mutants whose code was replaced. R7s* / R7i* / R7d* / R7w* / R7x* / R7v* / R7l* /
# R7c*: the reviewer's probe forms (r6_probe.py, r6_witness.py --probes2 and --probes3), verbatim, with the
# verdict this round's rules give. R7g*: golden-FALSE (R6-6 false refusals and the new rules' carriers).
# R7k*: the declared limits, pinned in the stated direction.
def cases_r7(s, P):
    big = EV + "/pi_multi_account_upstream.txt"
    F = big

    def TRACKED(name, text, remanifest=False):  # verbatim from the reviewer's harness, manifest optional
        def f(d):
            with open(os.path.join(d, name), "w") as fh:
                fh.write("one\ntwo\nthree\n")
            sh("git", "add", name, cwd=d)
            s.prose(d, text)
            if remanifest:
                sh("git", "add", "-A", cwd=d)
                s.remanifest(d)
        return f

    look = "looks like an item or TP id"
    nohead = "names no heading"
    fail = [  # (name, mutation, needle or None)
        # the reviewer's eleven mutants: witnesses verbatim
        ("R7m1 M1 two blanks 'section  11.4.999'", P("Required by section  11.4.999 here."), nohead),
        ("R7m2 M2 'section 12.99'", P("Required by section 12.99 here."), "section 12.99 names no heading"),
        ("R7m4 M4 'section 11.4.999.' at sentence end", P("Required by section 11.4.999."), nohead),
        ("R7m5 M5 '§11.4.66  (Z)' two blanks", P("Required by §11.4.66  (Z) here."), "apart from its section"),
        ("R7m6 M6 '§11.4.66(B)9'", P("Required by §11.4.66(B)9 here."), "runs into"),
        ("R7m11 M11 span `§11.4.66 (z)`", P("Required by `§11.4.66 (z)` here."), "apart from its section"),
        ("R7m7 M7 span `NOTICE:2-99999` (tracked dotless)", TRACKED("NOTICE", "See `NOTICE:2-99999` here."),
         "UNRESOLVED"),
        ("R7m8 M8 span `NOTICE` (tracked dotless, no manifest line)", TRACKED("NOTICE", "See `NOTICE` here."),
         "has no citation manifest entry"),
        ("R7m9 M9 span `CON___424242`", P("Related item `CON___424242` here."), look),
        ("R7m10 M10 span `CON-2002-1a`", P("Related item `CON-2002-1a` here."), look),
        ("R7x1 prose 'con:424242' (lower case, a separator with no blank)", P("Related item con:424242 here."), look),
        ("R7x2 prose 'tp(1)' (lower case, a separator with no blank)", P("See row tp(1) here."), look),
        ("R7x3 span `con-424242` (lower case, '-' in a code span)", P("Related item `con-424242` here."), look),
        ("R7x4 span `con_424242` (lower case, '_' in a code span)", P("Related item `con_424242` here."), look),
        # port witnesses: the same defects on numbers outside the anchor's heading families (so only the word
        # form makes them a claim)
        ("R7p1 two blanks 'section  4.9'", P("Required by section  4.9 here."), "section 4.9 names no heading"),
        ("R7p3 'subsection 4.9'", P("Required by subsection 4.9 here."), "section 4.9 names no heading"),
        ("R7p4 'section 4.9.' at sentence end", P("Required by section 4.9."), "section 4.9 names no heading"),
        ("R7p7 span `NOTICE:99999-99999`", TRACKED("NOTICE", "See `NOTICE:99999-99999` here."), "UNRESOLVED"),
        # probes (r6_probe.py), verbatim
        ("R7s3 prose plural 'sections 11.4.999 and 11.4.66'", P("Required by sections 11.4.999 and 11.4.66 here."),
         nohead),
        ("R7s4 prose 'Sections 11.4.999'", P("Required by Sections 11.4.999 here."), nohead),
        ("R7s5 prose 'section' wrapped before 11.4.999", P("Required by section\n11.4.999 here."), nohead),
        ("R7s5b prose 'section' wrapped before 4.9", P("Required by section\n4.9 here."), "section 4.9 names no"),
        ("R7s8 prose 'section 11.4.66(9)' (clause 9 absent)", P("Required by section 11.4.66(9) here."),
         "clause (9) does not occur"),
        ("R7s8b prose 'section 11.4.305(9)' (clause 9 absent)", P("Required by section 11.4.305(9) here."),
         "clause (9) does not occur"),
        ("R7s9 span `section 11.4.66(Z)`", P("Required by `section 11.4.66(Z)` here."), "clause (Z) does not occur"),
        ("R7s10 prose §11.4.66(B, Z) (comma list in one paren)", P("Required by §11.4.66(B, Z) here."),
         "clause (Z) does not occur"),
        ("R7s10b prose §11.4.305(A, Z)", P("Required by §11.4.305(A, Z) here."), "clause (Z) does not occur"),
        ("R7s11 span `§11.4.66(B)-(Z)`", P("Required by `§11.4.66(B)-(Z)` here."), "clause (Z) does not occur"),
        ("R7s11b prose §11.4.66(B)-(Z)", P("Required by §11.4.66(B)-(Z) here."), "clause (Z) does not occur"),
        ("R7s11c span `§11.4.66(B),(Z)`", P("Required by `§11.4.66(B),(Z)` here."), "clause (Z) does not occur"),
        ("R7s13 prose §11.4.66(B) and (Z) (was limit L9)", P("Required by §11.4.66(B) and (Z) here."),
         "clause (Z) does not occur"),
        ("R7s16 prose 'anchor 11.4.999' (a number of the anchor's heading family)",
         P("Required by anchor 11.4.999 here."), nohead),
        ("R7s18 prose 'subsection 11.4.999'", P("Required by subsection 11.4.999 here."), nohead),
        ("R7s21 prose 'section 11.4.66 (9)' word form, clause apart", P("Required by section 11.4.66 (9) here."),
         "apart from its section"),
        ("R7s23 prose 'section 11.4.66, (Z)'", P("Required by §11.4.66, (Z) here."), "apart from its section"),
        ("R7i4 span `CON-2002:1` (sub-id ':')", P("Related item `CON-2002:1` here."), look),
        ("R7i5 span `CON-2002#1` (sub-id '#')", P("Related item `CON-2002#1` here."), look),
        ("R7i6 span `CON-2002+1` (sub-id '+')", P("Related item `CON-2002+1` here."), look),
        ("R7i7 span `CON-2002~1` (sub-id '~')", P("Related item `CON-2002~1` here."), look),
        ("R7i8 span `CON-2002=1` (sub-id '=')", P("Related item `CON-2002=1` here."), look),
        ("R7i8b span `CON-2002--1` (sub-id '--')", P("Related item `CON-2002--1` here."), look),
        ("R7i8c span `CON-2002_-1`", P("Related item `CON-2002_-1` here."), look),
        ("R7i9 span `CON-2002,2099` (bare second id)", P("Related items `CON-2002,2099` here."), look),
        ("R7i13 prose CON wrapped before 424242", P("See item CON\n424242 here."), look),
        ("R7i14 prose 'TP-01 to 99' (range in words, bare end)", P("See rows TP-01 to 99 here."),
         "a bare number continues"),
        ("R7i16 prose 'CON-2002 through 2099'", P("See items CON-2002 through 2099 here."),
         "a bare number continues"),
        ("R7i19 prose CON-2002-x (letter after '-')", P("See item CON-2002-x here."), look),
        ("R7l5 span `NOTICE#L99999`", TRACKED("NOTICE", "See `NOTICE#L99999` here."), "with a '#' part"),
        ("R7l12 span `NOTICE:99999:1`", TRACKED("NOTICE", "See `NOTICE:99999:1` here."), "NOTICE:99999:1"),
        # probes2, verbatim
        ("R7d3 span `NOTICE#L99999` (dotless, '#' part)", TRACKED("NOTICE", "See `NOTICE#L99999` here."),
         "with a '#' part"),
        ("R7d4 span `NOTICE:99999:1` (dotless, line:column)", TRACKED("NOTICE", "See `NOTICE:99999:1` here."),
         "NOTICE:99999:1"),
        ("R7d5 span `NOTICE:99999.` (single token, trailing dot)", TRACKED("NOTICE", "See `NOTICE:99999.` here."),
         "NOTICE:99999."),
        ("R7w3 prose 'section 11.4.66(B)(Z)' word form two clauses", P("Required by section 11.4.66(B)(Z) here."),
         "clause (Z) does not occur"),
        ("R7w4 prose 'sec. 11.4.999'", P("Required by sec. 11.4.999 here."), nohead),
        ("R7w4b prose 'sec. 4.9'", P("Required by sec. 4.9 here."), "section 4.9 names no"),
        ("R7w5 prose '§§ 11.4.999' (plural sign)", P("Required by §§ 11.4.999 here."), nohead),
        ("R7w6 prose '§§11.4.999'", P("Required by §§11.4.999 here."), nohead),
        ("R7w7 prose '§11.4.66(B/Z)'", P("Required by §11.4.66(B/Z) here."), "clause (Z) does not occur"),
        ("R7w8 prose '§11.4.66(B;Z)'", P("Required by §11.4.66(B;Z) here."), "clause (Z) does not occur"),
        ("R7w9 prose '§11.4.66(B-Z)'", P("Required by §11.4.66(B-Z) here."), "clause (Z) does not occur"),
        ("R7w10 prose '§11.4.66((Z))'", P("Required by §11.4.66((Z)) here."), "cannot be read"),
        ("R7w11 prose '§11.4.66[Z]'", P("Required by §11.4.66[Z] here."), "clause (Z) does not occur"),
        ("R7w13 prose 'section 11.4.66, clause (Z)'", P("Required by section 11.4.66, clause (Z) here."),
         "apart from its section"),
        ("R7w14 prose 'clause (Z) of §11.4.66'", P("Required by clause (Z) of §11.4.66 here."),
         "a clause must be written attached"),
        ("R7x7 prose 'items CON-2002 and 2099'", P("Related items CON-2002 and 2099 here."),
         "a bare number continues"),
        ("R7x8 span `TP-01:2`", P("Row `TP-01:2` here."), look),
        ("R7x9 prose 'TP-01 and 99'", P("Rows TP-01 and 99 here."), "a bare number continues"),
        # probes3, verbatim
        ("R7v1 span `section 11.4.66Z` (word form runs into a letter)", P("Required by `section 11.4.66Z` here."),
         "runs into"),
        ("R7v3 span `Section 11.4.66 (Z)` (word form, clause apart)", P("Required by `Section 11.4.66 (Z)` here."),
         "apart from its section"),
        ("R7v9 span `sec.11.4.999`", P("Required by `sec.11.4.999` here."), nohead),
        ("R7v11 prose '§11.4.66-11.4.999' (section range)", P("Required by §11.4.66-11.4.999 here."), nohead),
        ("R7v12 span `§11.4.66-11.4.999` (section range)", P("Required by `§11.4.66-11.4.999` here."), nohead),
        ("R7v13 span `§11.4.66,11.4.999`", P("Required by `§11.4.66,11.4.999` here."), nohead),
        ("R7v14 prose '§11.4.66 and 11.4.999' (bare second section)", P("Required by §11.4.66 and 11.4.999 here."),
         nohead),
        ("R7v14b prose '§11.4.66 and 4.9' (second section outside the families)",
         P("Required by §11.4.66 and 4.9 here."), "section 4.9 names no"),
        ("R7v15 prose '§11.4.66 or 11.4.999.'", P("Required by §11.4.66 or 11.4.999."), nohead),
        ("R7v16 prose 'sections 11.4.66 and 11.4.999'", P("Required by sections 11.4.66 and 11.4.999 here."), nohead),
        ("R7v16b prose 'sections 11.4.66 to 4.9'", P("Required by sections 11.4.66 to 4.9 here."),
         "section 4.9 names no"),
        ("R7v16c prose 'sections 11.4.66 through 4.9'", P("Required by sections 11.4.66 through 4.9 here."),
         "section 4.9 names no"),
        ("R7v16d prose 'sections 11.4.66, 4.9'", P("Required by sections 11.4.66, 4.9 here."), "section 4.9 names no"),
        ("R7v16e prose 'sections 11.4.66 or 4.9'", P("Required by sections 11.4.66 or 4.9 here."),
         "section 4.9 names no"),
        ("R7v16f prose 'sections 11.4.66 - 4.9'", P("Required by sections 11.4.66 - 4.9 here."),
         "section 4.9 names no"),
        ("R7v16g prose 'secs 4.9'", P("Required by secs 4.9 here."), "section 4.9 names no"),
        ("R7v16h prose 'SECS. 4.9'", P("Required by SECS. 4.9 here."), "section 4.9 names no"),
        ("R7v16i prose 'subsections 4.9'", P("Required by subsections 4.9 here."), "section 4.9 names no"),
        ("R7v16j bare family number with an absent clause '11.4.66(Z)'", P("Required by 11.4.66(Z) here."),
         "clause (Z) does not occur"),
        ("R7v16k bare family number running into a clause digit '11.4.66(B)9'", P("Required by 11.4.66(B)9 here."),
         "runs into"),
        ("R7v16l 'clauses (B, Z)' of nothing", P("Required by clauses (B, Z) here."), "a clause must be written"),
        ("R7v16m clause apart with a tab", P("Required by §11.4.66\t(Z) here."), "apart from its section"),
        ("R7v16n clause apart in brackets", P("Required by §11.4.66 [Z] here."), "apart from its section"),
        ("R7v16o clause apart after ', clauses'", P("Required by §11.4.66, clauses (Z, Y) here."),
         "apart from its section"),
        ("R7v16p clause list '(B and Z)'", P("Required by §11.4.66(B and Z) here."), "clause (Z) does not occur"),
        ("R7v16q clause list '(B or Z)'", P("Required by §11.4.66(B or Z) here."), "clause (Z) does not occur"),
        ("R7v16r clause list '(B) or (Z)'", P("Required by §11.4.66(B) or (Z) here."), "clause (Z) does not occur"),
        ("R7v16s clause in brackets after a group '(B)[Z]'", P("Required by §11.4.66(B)[Z] here."),
         "clause (Z) does not occur"),
        ("R7v16t multi-character clause '(Bz9)'", P("Required by §11.4.66(Bz9) here."), "clause (Bz9) does not"),
        ("R7v16u a clause list with a blank inside '( Z)'", P("Required by §11.4.66( Z) here."), "cannot be read"),
        ("R7v16v §§ with two blanks", P("Required by §§  11.4.999 here."), nohead),
        ("R7v16w id continuation '-'", P("See items CON-2002 - 2099 here."), "a bare number continues"),
        ("R7v16x id continuation ','", P("See items CON-2002, 2099 here."), "a bare number continues"),
        ("R7v16y id continuation 'or'", P("See items CON-2002 or 2099 here."), "a bare number continues"),
        ("R7v16z id continuation '/'", P("See items CON-2002 / 2099 here."), "a bare number continues"),
        ("R7v17a id trailer \"CON-2002's\" then letters", P("See item CON-2002'sx here."), look),
        ("R7v17b lower-case id with '_' `con_424242`", P("Related item `con_424242` here."), "lower-case"),
        ("R7v17c lower-case id with '-_'", P("Related item con-_424242 here."), "lower-case"),
        ("R7v17d span `NOTICE-2` (tracked dotless, '-' after)", TRACKED("NOTICE", "See `NOTICE-2` here."),
         "NOTICE-2"),
        ("R7v17e span `NOTICE.` (tracked dotless, trailing dot)", TRACKED("NOTICE", "See `NOTICE.` here."),
         "NOTICE."),
    ]
    for name, mut, needle in fail:
        s.case(name + " fails", mut, 1, needle)
    passing = [
        # R6-6: false refusals measured by the reviewer (golden-FALSE)
        ("R7g1 FR5 prose 'pros and con: 2 votes'", P("Pros and con: 2 votes here.")),
        ("R7g2 FR6 prose 'pros and con, 2 votes'", P("Pros and con, 2 votes were counted.")),
        ("R7g3 FR8 span `con.2` (a code identifier)", P("The `con.2` field is unrelated.")),
        ("R7g4 V17 span `tp[0]` (code)", P("The `tp[0]` value is unrelated.")),
        ("R7g5 V18 span `con = 2` (code)", P("The `con = 2` line is unrelated.")),
        ("R7g6 V19 span `tp(1)` (code)", P("The `tp(1)` call is unrelated.")),
        ("R7g7 FR7 span `icon-2`", P("The `icon-2` file is unrelated.")),
        ("R7g8 FR9 span `TP_TIMEOUT=30`", P("The `TP_TIMEOUT=30` value is unrelated.")),
        ("R7g9 V4 prose 'section 11.4.66(B)' (B exists)", P("Required by section 11.4.66(B) here.")),
        ("R7g10 C7 prose ASP.NET's (possessive)", P("The ASP.NET's runtime is used here.")),
        # carriers of the new rules that must stay accepted
        ("R7g11 'intersection 4.9' is not a section claim (M3 port)", P("At the intersection 4.9 meters away.")),
        ("R7g12 'anchor 4.9' outside the heading families", P("Required by anchor 4.9 here.")),
        ("R7g13 versions are not section claims", P("Versions 1.29.0, v11.4.999 and Apache-2.0 are used.")),
        ("R7g14 '§11.4.66(B), and more' (a comma after the run)", P("Required by §11.4.66(B), and more here.")),
        ("R7g15 '§11.4.66 (the fixture heading)' (a parenthesis that is no clause)",
         P("Required by §11.4.66 (the fixture heading) here.")),
        ("R7g16 '§11.4.66(B) and (B)' (a clause list, every clause present)", P("Required by §11.4.66(B) and (B).")),
        ("R7g17 'sections 11.4.66 and 11.4.35'", P("Required by sections 11.4.66 and 11.4.35 here.")),
        ("R7g18 'section 4 and 5' (no dotted number)", P("Required by section 4 and 5 here.")),
        ("R7g19 'CON-2002 and 2026-12-09' (a date, not a bare id number)", P("See item CON-2002 and 2026-12-09 here.")),
        ("R7g20 'CON-2002).' closing punctuation", P("See (item CON-2002).")),
        ("R7g21 `NOTICE:2` with its manifest line (M7 port)",
         TRACKED("NOTICE", "See `NOTICE:2` here.", remanifest=True)),
        ("R7g22 `NOTICE` with its manifest line (M8 port)", TRACKED("NOTICE", "See `NOTICE` here.", remanifest=True)),
        ("R7g23 a prefix word at a line end before a word", P("Rows of the TP\nregister are listed.")),
        ("R7g24 '12.5%' and '3.5x' are not section claims", P("It grew 12.5% and 3.5x here.")),
        ("R7g25 '§11.4.66 (fork-fix-contribute-return)' (a title in parentheses, as in the real register)",
         P("Required by §11.4.66 (fork-fix-contribute-return) here.")),
        ("R7g26 \"CON-2002's\" (an id with a possessive trailer)", P("See item CON-2002's notes here.")),
        ("R7g27 A21 reversed by R6-6 FR8: `con.424242` in a code span is code", P("The `con.424242` field is unrelated.")),
        ("R7g28 prose 'con :  2' (a separator holding blanks on both sides is words)", P("Pros and con :  2 votes here.")),
    ]
    for name, mut in passing:
        s.case(name + " passes (golden-FALSE)", mut, 3, "VERDICT: PASS-OFFLINE")
    # declared limits, pinned in the stated direction (accepted, so a change of behaviour is seen)
    s.case("R7k1 limit L11: 'line N' written in words after a citation is not read",
           P("See `%s` line 99999 here." % F), 3, "VERDICT: PASS-OFFLINE")
    s.case("R7k2 limit L12: an id spelled with separators inside its prefix `C-O-N-424242` is not read",
           P("Related item `C-O-N-424242` here."), 3, "VERDICT: PASS-OFFLINE")


# round 3 of the structural replacement (review round 2 of that item, NO-GO): the anchor extended with a dotted
# clause label (F2) and the 12.N heading family, and the real anchor (F3)
FAMILY_HEADS = "### §11.4.230 — fixture heading\n\ntext (E) (E.4) (4)\n\n### §12.11 — fixture heading\n\ntext (B)\n\n"
ANCHOR_305 = ("### §11.4.305 — fixture anchor\n\n" + RULE_A + "\n\n" + ANCHOR_F + "\n\n**(G) Next.** text\n\n"
              "### §11.4.306 — next\n")


def cases_r8(s, P):
    """R8: one connector set for every clause list (F1), dotted clause labels (F2), two-part numbers are no bare
    section claim (F3), glued family numbers are read (F4), a clause written apart holding a digit (F5), plain
    English around section numbers and line carries (F6), and the reviewer's surviving mutants RV2-RV5 and RV11
    (F7), each witness verbatim from review_tp_register_r2.md."""
    clause_z = "clause (Z) does not occur"
    nohead = "names no heading"
    look = "looks like an item or TP id"
    unread = "cannot be read"

    def FAM(text):  # the fixture anchor plus §11.4.230 (with (E.4)) and §12.11
        def f(d):
            s.append(d, "Constitution.md", "\n" + FAMILY_HEADS)
            s.prose(d, text)
        return f

    def REAL(text):  # the real anchor of this checkout; §11.4.305 appended when the checkout's text lacks it
        def f(d):
            real = open(os.path.join(s.source, "Constitution.md"), encoding="utf-8").read()
            if "\n### §11.4.305 —" not in real:
                real += "\n" + ANCHOR_305
            open(os.path.join(d, "Constitution.md"), "w", encoding="utf-8").write(real)
            if text is not None:
                s.prose(d, text)
        return f

    fail = [
        # F1: a clause after every connector of the set is read, in prose and in code spans (reviewer probes)
        ("R8c1 prose '(B) to (Z)'", P("Required by §11.4.66(B) to (Z) here."), clause_z),
        ("R8c2 prose '(B) through (Z)'", P("Required by §11.4.66(B) through (Z) here."), clause_z),
        ("R8c3 prose '(B) plus (Z)'", P("Required by §11.4.66(B) plus (Z) here."), clause_z),
        ("R8c4 prose '(B); (Z)'", P("Required by §11.4.66(B); (Z) here."), clause_z),
        ("R8c5 prose '§11.4.66: (Z)' (no attached group, a connector then a clause)", P("Required by §11.4.66: (Z) here."),
         unread),
        ("R8c6 prose '(B) and(Z)' (a word connector glued to the group)", P("Required by §11.4.66(B) and(Z) here."),
         clause_z),
        ("R8c7 span `(B)|(Z)`", P("Required by `§11.4.66(B)|(Z)` here."), clause_z),
        ("R8c8 span `(B)..(Z)`", P("Required by `§11.4.66(B)..(Z)` here."), clause_z),
        ("R8c9 span `(B)&(Z)`", P("Required by `§11.4.66(B)&(Z)` here."), clause_z),
        ("R8c10 span `(B):(Z)`", P("Required by `§11.4.66(B):(Z)` here."), clause_z),
        ("R8c11 span `(B)/(Z)`", P("Required by `§11.4.66(B)/(Z)` here."), clause_z),
        ("R8c12 span `(B)+(Z)`", P("Required by `§11.4.66(B)+(Z)` here."), clause_z),
        ("R8c13 span `(B)...(Z)`", P("Required by `§11.4.66(B)...(Z)` here."), clause_z),
        ("R8c14 prose '(B) to [Z]'", P("Required by §11.4.66(B) to [Z] here."), clause_z),
        ("R8c15 prose '(B to Z)' inside one group", P("Required by §11.4.66(B to Z) here."), clause_z),
        ("R8c16 prose '(B through Z)' inside one group", P("Required by §11.4.66(B through Z) here."), clause_z),
        ("R8c17 prose '(B plus Z)' inside one group", P("Required by §11.4.66(B plus Z) here."), clause_z),
        ("R8c18 prose '(B; Z)' inside one group", P("Required by §11.4.66(B; Z) here."), clause_z),
        ("R8c19 prose '(B/Z)' inside one group", P("Required by §11.4.66(B/Z) here."), clause_z),
        ("R8c20 span `(B|Z)` inside one group", P("Required by `§11.4.66(B|Z)` here."), clause_z),
        ("R8c21 span `(B..Z)` inside one group", P("Required by `§11.4.66(B..Z)` here."), clause_z),
        ("R8c22 span `(B&Z)` inside one group", P("Required by `§11.4.66(B&Z)` here."), clause_z),
        ("R8c23 span `(B:Z)` inside one group", P("Required by `§11.4.66(B:Z)` here."), clause_z),
        ("R8c24 span `(B+Z)` inside one group", P("Required by `§11.4.66(B+Z)` here."), clause_z),
        ("R8c25 prose '(B) or (Z)' with two blanks", P("Required by §11.4.66(B)  or  (Z) here."), clause_z),
        # F1, fail closed: a clause group behind a mark that is no connector is not read and fails
        ("R8c26 span `(B)~(Z)` (no connector)", P("Required by `§11.4.66(B)~(Z)` here."), unread),
        ("R8c27 span `(B)=(Z)` (no connector)", P("Required by `§11.4.66(B)=(Z)` here."), unread),
        ("R8c28 span `(B).(Z)` (a glued dot)", P("Required by `§11.4.66(B).(Z)` here."), unread),
        ("R8c29 prose '(B) to (Z ~ Y)' (a clause list after a connector that cannot be read)",
         P("Required by §11.4.66(B) to (Z ~ Y) here."), unread),
        ("R8c30 prose '§11.4.66 and (Z)' (a connector, then a clause)", P("Required by §11.4.66 and (Z) here."), unread),
        # F1: section lists with the same connectors
        ("R8c31 prose '§11.4.66; 11.4.999'", P("Required by §11.4.66; 11.4.999 here."), nohead),
        ("R8c32 prose '§11.4.66 plus 11.4.999'", P("Required by §11.4.66 plus 11.4.999 here."), nohead),
        ("R8c33 span `§11.4.66|11.4.999`", P("Required by `§11.4.66|11.4.999` here."), nohead),
        ("R8c34 span `§11.4.66..11.4.999`", P("Required by `§11.4.66..11.4.999` here."), nohead),
        # F2: a dotted clause label is one label and must occur
        ("R8d1 '§11.4.230(E.9)' (dotted label absent)", FAM("Required by §11.4.230(E.9) here."),
         "clause (E.9) does not occur"),
        ("R8d2 span `§11.4.230(E.4, E.9)`", FAM("Required by `§11.4.230(E.4, E.9)` here."), "clause (E.9) does not"),
        ("R8d3 '§11.4.230(E.4) to (E.9)'", FAM("Required by §11.4.230(E.4) to (E.9) here."), "clause (E.9) does not"),
        # F3 positive controls under the real anchor: the 12.N family is live where a section word or sign says so
        ("R8r1 real anchor '§12.99' (sign form)", REAL("Required by §12.99 here."), "section 12.99 names no heading"),
        ("R8r2 real anchor 'section 12.99' (word form)", REAL("Required by section 12.99 here."),
         "section 12.99 names no heading"),
        ("R8r3 real anchor bare '11.4.999' (three-part family number)", REAL("Required by 11.4.999 here."), nohead),
        # F4: a family number glued to text is read and fails
        ("R8f1 prose 'section-11.4.999'", P("Required by section-11.4.999 here."), nohead),
        ("R8f2 span `section:11.4.999`", P("Required by `section:11.4.999` here."), nohead),
        ("R8f3 span `11.4.999b` (runs into a letter)", P("Required by `11.4.999b` here."), "runs into"),
        ("R8f4 span `11.4.999%` (runs into '%')", P("Required by `11.4.999%` here."), "runs into"),
        ("R8f5 span `11.4.999_x` (runs into '_')", P("Required by `11.4.999_x` here."), "runs into"),
        ("R8f6 span `§11.4.66 and 11.4.999x` (a continued number running into a letter)",
         P("Required by `§11.4.66 and 11.4.999x` here."), "runs into"),
        # F5: a clause written apart that holds a digit is a clause, whatever its length
        ("R8a1 '§11.4.66 (Z1Z9)' written apart", P("Required by §11.4.66 (Z1Z9) here."), "apart from its section"),
        ("R8a2 '§11.4.66 (2026)' written apart", P("Required by §11.4.66 (2026) here."), "apart from its section"),
        ("R8a3 '§11.4.230 (E.4)' written apart (dotted)", FAM("Required by §11.4.230 (E.4) here."),
         "apart from its section"),
        # F6: by-design refusals pinned (a bare number joined to an id by a connector); write 'CON-2002; 3 findings'
        ("R8b1 'CON-2002, 3 findings remain' (by design)", P("Tracked as CON-2002, 3 findings remain here."),
         "a bare number continues"),
        ("R8b2 'CON-2002 and 2 others' (by design)", P("Items CON-2002 and 2 others remain."), "a bare number continues"),
        # F7: the reviewer's surviving mutants RV3, RV4 and RV5, witnesses verbatim, and RV2 and RV11 pinned
        ("R8m3 RV3 'CON:' then '424242' on the next line", P("See item CON:\n424242 here."), look),
        ("R8m4 RV4 'CON' then '(424242)' on the next line", P("See item CON\n(424242) here."), look),
        ("R8m5 RV5 '§11.4.66[Z here' (an unclosed bracket)", P("Required by §11.4.66[Z here."), unread),
        ("R8m2 RV2 'section' then '> 9.9' on the next line", P("Required by section\n> 9.9 here."),
         "section 9.9 names no heading"),
        ("R8m11 RV11 '§§' then '9.9' on the next line", P("Required by §§\n9.9 here."), "section 9.9 names no heading"),
        # round 3 class inventory (every printable ASCII mark and a word list between two groups, prose and span,
        # docs/qa/third_party_register_2026_12_07/runs_structural4/r8_class_probes_*.txt): the members that still
        # passed before this fix, one case each
        ("R8s1 prose '(B) thru (Z)' (one word that is no connector)", P("Required by §11.4.66(B) thru (Z) here."), unread),
        ("R8s2 prose '(B) versus (Z)'", P("Required by §11.4.66(B) versus (Z) here."), unread),
        ("R8s3 prose '(B) AND (Z)' (a connector word in upper case)", P("Required by §11.4.66(B) AND (Z) here."), clause_z),
        ("R8s4 prose '(B) To (Z)'", P("Required by §11.4.66(B) To (Z) here."), clause_z),
        ("R8s5 span `(B)!(Z)` (no sentence end in a code span)", P("Required by `§11.4.66(B)!(Z)` here."), unread),
        ("R8s6 span `(B)?(Z)`", P("Required by `§11.4.66(B)?(Z)` here."), unread),
        ("R8s7 prose '(B) ! (Z)' (a mark after a blank is no sentence end)", P("Required by §11.4.66(B) ! (Z) here."),
         unread),
        ("R8s8 prose '(B) . (Z)'", P("Required by §11.4.66(B) . (Z) here."), unread),
        ("R8s9 prose '(B) ( (Z)' (a stray bracket)", P("Required by §11.4.66(B) ( (Z) here."), unread),
        ("R8s10 prose '(B) [ (Z)'", P("Required by §11.4.66(B) [ (Z) here."), unread),
        ("R8s11 span `(B) . (Z)`", P("Required by `§11.4.66(B) . (Z)` here."), unread),
        ("R8s12 prose '§11.4.66'11.4.999' (a glued mark, then digits)", P("Required by §11.4.66'11.4.999 here."),
         "runs into"),
        ("R8s13 prose '§11.4.66 until (Z)'", P("Required by §11.4.66 until (Z) here."), unread),
        ("R8s14 span `(B)! (Z)` (a code span has no sentence end)", P("Required by `§11.4.66(B)! (Z)` here."), unread),
        ("R8s15 span `(B). (Z)`", P("Required by `§11.4.66(B). (Z)` here."), unread),
    ]
    for name, mut, needle in fail:
        s.case(name + " fails", mut, 1, needle)
    passing = [
        ("R8g1 '§11.4.66(B) to (B)' (a range, both clauses present)", P("Required by §11.4.66(B) to (B) here.")),
        ("R8g2 span `§11.4.66(B)|(B)`", P("Required by `§11.4.66(B)|(B)` here.")),
        ("R8g3 '§11.4.66(B). (Z) is the next point' (a sentence boundary ends the run)",
         P("Required by §11.4.66(B). (Z) is the next point.")),
        ("R8g4 '§11.4.66(B), (see above)' (a title after a connector)", P("Required by §11.4.66(B), (see above) here.")),
        ("R8g5 '§11.4.66 and (as stated) more' (a title after a word connector)",
         P("Required by §11.4.66 and (as stated) more here.")),
        ("R8g6 '§11.4.230(E.4)' (dotted label present)", FAM("Required by §11.4.230(E.4) here.")),
        ("R8g7 span `§11.4.230(E.4)` (dotted label present)", FAM("Required by `§11.4.230(E.4)` here.")),
        ("R8g8 '§11.4.230(E)(4)'", FAM("Required by §11.4.230(E)(4) here.")),
        ("R8g9 real anchor: golden register", REAL(None)),
        ("R8g10 real anchor '12.5 GB'", REAL("It used 12.5 GB here.")),
        ("R8g11 real anchor 'At 12.30'", REAL("At 12.30 the run started.")),
        ("R8g12 real anchor span `node>=12.22`", REAL("It needs `node>=12.22` here.")),
        ("R8g13 real anchor R7g24 '12.5%' and '3.5x'", REAL("It grew 12.5% and 3.5x here.")),
        ("R8g14 real anchor '§12.11' (sign form, a real heading)", REAL("Required by §12.11 here.")),
        ("R8g15 '§11.4.66 and 3.5x more' (a factor is no continued section)", P("Required by §11.4.66 and 3.5x more.")),
        ("R8g16 'A cross-section 4.9 here.'", P("A cross-section 4.9 here.")),
        ("R8g17 a list item '- 3' after a line ending with TP", P("The rows of TP\n- 3 more rows follow.")),
        ("R8g18 '§11.4.66 (Zzzz)' a long letters-only parenthesis is a title (stated limit)",
         P("Required by §11.4.66 (Zzzz) here.")),
        ("R8g19 '§11.4.66(B), and more (Z1) later' (two words end the run, stated limit L16)",
         P("Required by §11.4.66(B), and more (Z1) later.")),
        ("R8g20 prose '§11.4.66(B)! (Z) is next' (a sentence end)", P("Required by §11.4.66(B)! (Z) is next.")),
        ("R8g21 prose '§11.4.66(B)? (Z) is next' (a sentence end)", P("Required by §11.4.66(B)? (Z) is next.")),
        ("R8g22 prose '§11.4.66(B) and then (Z) later' (two words, stated limit L16)",
         P("Required by §11.4.66(B) and then (Z) later.")),
        ("R8g23 prose 'the rule of §11.4.66's text' (a possessive is no glued number)",
         P("It is the rule of §11.4.66's text here.")),
        ("R8g24 prose '§11.4.66(B) AND (B)' (an upper-case connector, both clauses present)",
         P("Required by §11.4.66(B) AND (B) here.")),
        ("R8g25 prose '§11.4.66 versus (the old text)' (one word, then a title)",
         P("Required by §11.4.66 versus (the old text) here.")),
        ("R8g26 prose '§11.4.66 Terms, (B)' (a heading's name with a capital ends the run, as in the real register)",
         P("Required by §11.4.66 Terms, (B) here.")),
        ("R8g27 prose '§11.4.66 Terms (Z)' (a capitalised word ends the run: stated limit L16)",
         P("Required by §11.4.66 Terms (Z) here.")),
    ]
    for name, mut in passing:
        s.case(name + " passes (golden-FALSE)", mut, 3, "VERDICT: PASS-OFFLINE")


def r7_units(s):
    """R7u boundary cases on the tokenizer pieces, one per quantifier and character class of the round-2 rules:
    shape_regex (section sign, word form, bare family number, look-alike separator), read_section (clause run,
    list continuation, runs-into, unparsable, apart), id_trailer and id_continuation, tracked_prefix."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("cut7", CHECKER)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    shapes = mod.shape_regex({"TP", "CON"})

    def first(text):
        for m in shapes.finditer(text):
            k = next(g[2:] for g, v in m.groupdict().items() if g.startswith("k_") and v is not None)
            num = next((m.group(g) for g in ("sec", "swn", "sbn") if m.groupdict().get(g)), None)
            return k, num
        return None, None

    shape_table = [
        ("§1", ("section", "1")), ("§11.4.66", ("section", "11.4.66")), ("§§11.4.66", ("section", "11.4.66")),
        ("§§ 11.4.66", ("section", "11.4.66")), ("§§  11.4.66", ("section", "11.4.66")),
        ("§§\t11.4.66", ("section", "11.4.66")), ("§ 11", ("section_sign_bare", None)),
        ("section 4.9", ("section_word", "4.9")), ("section\t4.9", ("section_word", "4.9")),
        ("section  4.9", ("section_word", "4.9")), ("sections 4.9", ("section_word", "4.9")),
        ("subsection 4.9", ("section_word", "4.9")), ("subsections 4.9", ("section_word", "4.9")),
        ("Section 4.9", ("section_word", "4.9")), ("SECTION 4.9", ("section_word", "4.9")),
        ("sec 4.9", ("section_word", "4.9")), ("secs 4.9", ("section_word", "4.9")),
        ("sec. 4.9", ("section_word", "4.9")), ("sec.4.9", ("section_word", "4.9")),
        ("secs.4.9", ("section_word", "4.9")), ("sec.  4.9", ("section_word", "4.9")),
        ("section 4.9.1", ("section_word", "4.9.1")), ("section 4.95", ("section_word", "4.95")),
        ("section 4", (None, None)), ("section4.9", (None, None)), ("intersection 4.9", ("section_bare", "4.9")),
        ("_section 4.9", ("section_bare", "4.9")), ("$section 4.9", ("section_bare", "4.9")), ("9section 4.9", ("section_bare", "4.9")),
        ("11.4.66", ("section_bare", "11.4.66")), ("1.2 ", ("section_bare", "1.2")),
        ("1.2.", ("section_bare", "1.2")), ("1.2(B)", ("section_bare", "1.2")),
        ("v11.4.66", (None, None)), ("-2.0", (None, None)), ("_1.6.4", (None, None)), ("@1.2.3", (None, None)),
        ("/1.2", (None, None)), (":1.2", ("line", None)), ("'1.2", (None, None)), ("#1.2", ("hash", None)),
        # round 3 of the structural item (F4): the bare number is read and read_section judges what it runs into
        ("12.5%", ("section_bare", "12.5")), ("3.5x", ("section_bare", "3.5")), ("1.2_", ("section_bare", "1.2")),
        ("1.2a", ("section_bare", "1.2")),
        ("x1.2", (None, None)), ("$1.2", (None, None)),
        ("clause (Z)", ("clause_word", None)), ("clauses (Z)", ("clause_word", None)),
        ("Clause(Z)", ("clause_word", None)), ("clause [Z]", ("clause_word", None)),
        ("clause  (Z)", ("clause_word", None)), ("clause (the x)", ("clause_word", None)),
        ("subclause (Z)", (None, None)), ("clause Z", (None, None)), ("clause ()", (None, None)),
        ("CON-1", ("idlike", None)), ("CON_1", ("idlike", None)), ("CON___1", ("idlike", None)),
        ("CON: 1", ("idlike", None)), ("con.2", ("idlike", None)), ("CON\t1", ("idlike", None)),
        ("ICON-1", (None, None)), ("CON1", (None, None)),
    ]
    for text, want in shape_table:
        got = first(mod.fold(text))
        s.result("R7u shape %r -> %r" % (text, want), got == want, "got %r" % (got,))

    def rs(text):
        m = re.match(r"§?([0-9]+(?:\.[0-9]+)*)", text)
        claims, stop, problem = mod.read_section(text, m.end(), m.group(1))
        return claims, problem

    sec_table = [
        ("§1(B)", [("1", ["B"])], None), ("§1[B]", [("1", ["B"])], None), ("§1(B)(C)", [("1", ["B", "C"])], None),
        ("§1(B)[C]", [("1", ["B", "C"])], None), ("§1(B, C)", [("1", ["B", "C"])], None),
        ("§1(B,C)", [("1", ["B", "C"])], None), ("§1(B ,  C)", [("1", ["B", "C"])], None),
        ("§1(B-C)", [("1", ["B", "C"])], None), ("§1(B - C)", [("1", ["B", "C"])], None),
        ("§1(B and C)", [("1", ["B", "C"])], None), ("§1(B or C)", [("1", ["B", "C"])], None),
        ("§1(B)-(C)", [("1", ["B", "C"])], None), ("§1(B), (C)", [("1", ["B", "C"])], None),
        ("§1(B),(C)", [("1", ["B", "C"])], None), ("§1(B) and (C)", [("1", ["B", "C"])], None),
        ("§1(B) or (C)", [("1", ["B", "C"])], None), ("§1(Bc9)", [("1", ["Bc9"])], None),
        ("§1(b)", [("1", ["b"])], None), ("§1(9)", [("1", ["9"])], None), ("§1(B)(C)(D)", [("1", ["B", "C", "D"])], None),
        ("§1(B), and more", [("1", ["B"])], None), ("§1 (the x)", [("1", [])], None),
        ("§1(B/C)", [("1", ["B", "C"])], None), ("§1((B))", [("1", [])], "unparsable"),
        ("§1(B;C)", [("1", ["B", "C"])], None), ("§1( B)", [("1", [])], "unparsable"),
        ("§1(B andC)", [("1", [])], "unparsable"), ("§1(B)(C/D)", [("1", ["B", "C", "D"])], None),
        ("§1Z", [("1", [])], "runs-into"), ("§1(B)9", [("1", ["B"])], "runs-into"), ("§1(B)z", [("1", ["B"])], "runs-into"),
        ("§1 (Z)", [("1", [])], "apart"), ("§1  (Z)", [("1", [])], "apart"), ("§1\t(Z)", [("1", [])], "apart"),
        ("§1, (Z)", [("1", [])], "apart"), ("§1,(Z)", [("1", [])], "apart"), ("§1 clause (Z)", [("1", [])], "apart"),
        ("§1, clause (Z)", [("1", [])], "apart"), ("§1 clauses (Z, Y)", [("1", [])], "apart"),
        ("§1 [Z]", [("1", [])], "apart"), ("§1 (z)", [("1", [])], "apart"), ("§1 (9)", [("1", [])], "apart"),
        ("§1 Clause (Z)", [("1", [])], "apart"), ("§1 (Zzz)", [("1", [])], "apart"),
        ("§1 (Zzzz)", [("1", [])], None), ("§1 (B, Z)", [("1", [])], "apart"), ("§1 ( Z )", [("1", [])], "apart"),
        ("§1 (fork-fix-contribute-return)", [("1", [])], None), ("§1 (item states)", [("1", [])], None),
        ("§1 (Z", [("1", [])], None),
        ("§1-2.3", [("1", []), ("2.3", [])], None), ("§1 - 2.3", [("1", []), ("2.3", [])], None),
        ("§1, 2.3", [("1", []), ("2.3", [])], None), ("§1,2.3", [("1", []), ("2.3", [])], None),
        ("§1 and 2.3", [("1", []), ("2.3", [])], None), ("§1 or 2.3", [("1", []), ("2.3", [])], None),
        ("§1 to 2.3", [("1", []), ("2.3", [])], None), ("§1 through 2.3", [("1", []), ("2.3", [])], None),
        ("§1  and  2.3", [("1", []), ("2.3", [])], None), ("§1(B) and 2.3(C)", [("1", ["B"]), ("2.3", ["C"])], None),
        ("§1 and 2.3 and 4.5", [("1", []), ("2.3", []), ("4.5", [])], None),
        ("§1 and 2", [("1", [])], None), ("§1 and 2.3x", [("1", [])], None),
    ]
    for text, want_claims, want_problem in sec_table:
        got = rs(text)
        s.result("R7u read_section %r -> %r %r" % (text, want_claims, want_problem), got == (want_claims, want_problem),
                 "got %r" % (got,))
    trailer_table = [("CON-1", None), ("CON-1.", None), ("CON-1).", None), ("CON-1's", None), ("CON-1'", None),
                     ("CON-1,", None), ("CON-1;", None), ("CON-1:", None), ("CON-1!", None), ("CON-1?", None),
                     ("CON-1]", None), ("CON-1}", None), ('CON-1"', None), ("CON-1*", None), ("CON-1_", None),
                     ("CON-1~", None), ("CON-1's.", None), ("CON-1 x", None),
                     ("CON-1x", "x"), ("CON-1-2", "-2"), ("CON-1:2", ":2"), ("CON-1/2", "/2"), ("CON-1.2", ".2"),
                     ("CON-1,2", ",2"), ("CON-1'sx", "'sx"), ("CON-1#2", "#2"), ("CON-1=2", "=2"),
                     ("CON-1--1", "--1"), ("CON-1.x.", ".x")]
    for text, want in trailer_table:
        got = mod.id_trailer(text, 5)
        s.result("R7u id_trailer %r -> %r" % (text, want), got == want, "got %r" % (got,))
    cont_table = [("CON-1 and 2", True), ("CON-1, 2", True), ("CON-1 to 2", True), ("CON-1 through 2", True),
                  ("CON-1 - 2", True), ("CON-1 or 2", True), ("CON-1 / 2", True), ("CON-1  and  2", True),
                  ("CON-1\tand 2", True), ("CON-1 and 2.", True), ("CON-1 and 22", True),
                  ("CON-1 and 2026-12-09", False), ("CON-1 and CON-2", False), ("CON-1 and 2x", False),
                  ("CON-1 and 2.5", False), ("CON-1 and 2:30", False), ("CON-1 and 2/3", False),
                  ("CON-1 andx 2", False), ("CON-1 band 2", False), ("CON-1 rows", False)]
    for text, want in cont_table:
        got = mod.id_continuation(text, 5) is not None
        s.result("R7u id_continuation %r -> %r" % (text, want), got == want, "got %r" % (got,))
    files = {"NOTICE", "docs/a.md"}
    tp_table = [("NOTICE", "NOTICE"), ("NOTICE:2", "NOTICE"), ("NOTICE:2-3", "NOTICE"), ("NOTICE#L2", "NOTICE"),
                ("NOTICE:2:1", "NOTICE"), ("NOTICE.", "NOTICE"), ("NOTICE-2", "NOTICE"), ("NOTICE)", "NOTICE"),
                ("docs/a.md:3", "docs/a.md"), ("docs/a.md#x", "docs/a.md"),
                ("NOTICEX", None), ("NOTICE_x", None), ("NOTICE9", None), ("xNOTICE", None), ("docs/a.mdx", None),
                ("NOTIC", None), ("", None)]
    for tok, want in tp_table:
        got = mod.tracked_prefix(tok, files)
        s.result("R7u tracked_prefix %r -> %r" % (tok, want), got == want, "got %r" % (got,))


def r8_units(s):
    """R8u boundary cases of round 3 of the structural replacement: the one connector set (each entry between
    groups and inside a group), the fail-closed gap, dotted labels, the strict test after a connector, the
    continued number's end and the glued family number."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("cut8", CHECKER)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)

    def rs(text):
        m = re.match(r"§?([0-9]+(?:\.[0-9]+)*)", text)
        claims, stop, problem = mod.read_section(text, m.end(), m.group(1))
        return claims, problem

    bc = [("1", ["B", "C"])]
    table = [("§1(B) to (C)", bc, None), ("§1(B) through (C)", bc, None), ("§1(B) plus (C)", bc, None),
             ("§1(B); (C)", bc, None), ("§1(B);(C)", bc, None), ("§1(B): (C)", bc, None), ("§1(B)|(C)", bc, None),
             ("§1(B) | (C)", bc, None), ("§1(B)..(C)", bc, None), ("§1(B)...(C)", bc, None), ("§1(B)&(C)", bc, None),
             ("§1(B)+(C)", bc, None), ("§1(B)/(C)", bc, None), ("§1(B) and(C)", bc, None), ("§1(B)and(C)", bc, None),
             ("§1(B)to(C)", bc, None), ("§1(B) to [C]", bc, None),
             ("§1(B to C)", bc, None), ("§1(B through C)", bc, None), ("§1(B plus C)", bc, None),
             ("§1(B;C)", bc, None), ("§1(B: C)", bc, None), ("§1(B|C)", bc, None), ("§1(B..C)", bc, None),
             ("§1(B&C)", bc, None), ("§1(B+C)", bc, None), ("§1(B/C)", bc, None),
             ("§1(E.4)", [("1", ["E.4"])], None), ("§1(E.4, F.2)", [("1", ["E.4", "F.2"])], None),
             ("§1(E.4)(b)", [("1", ["E.4", "b"])], None), ("§1(E.)", [("1", [])], "unparsable"),
             ("§1(B)~(C)", [("1", ["B"])], "unparsable"), ("§1(B)=(C)", [("1", ["B"])], "unparsable"),
             ("§1(B).(C)", [("1", ["B"])], "unparsable"), ("§1(B)) (C)", [("1", ["B"])], "unparsable"),
             ("§1(B) to (C ~ D)", [("1", ["B"])], "unparsable"), ("§1: (Z)", [("1", [])], "unparsable"),
             ("§1 and (Z)", [("1", [])], "unparsable"), ("§1 ~ (Z)", [("1", [])], "unparsable"),
             ("§1 (Z1Z9)", [("1", [])], "apart"), ("§1 (2026)", [("1", [])], "apart"), ("§1 (E.4)", [("1", [])], "apart"),
             ("§1(B). (C)", [("1", ["B"])], None), ("§1(B)! (C)", [("1", ["B"])], None),
             ("§1(B), (see above)", [("1", ["B"])], None), ("§1 and (as stated) more", [("1", [])], None),
             ("§1(B) to (the x)", [("1", ["B"])], None), ("§1(B), and more (Z1)", [("1", ["B"])], None),
             ("§1(B) versus (C)", [("1", ["B"])], "unparsable"), ("§1(B) andC", [("1", ["B"])], None),
             ("§1(B) thru (C)", [("1", ["B"])], "unparsable"), ("§1(B) AND (C)", bc, None), ("§1(B) To [C]", bc, None),
             ("§1(B) OR (C)", bc, None), ("§1 Through 2.3", [("1", []), ("2.3", [])], None),
             ("§1(B) ! (C)", [("1", ["B"])], "unparsable"), ("§1(B)! (C)", [("1", ["B"])], None),
             ("§1(B)!(C)", [("1", ["B"])], "unparsable"), ("§1(B) ? (C)", [("1", ["B"])], "unparsable"),
             ("§1(B) . (C)", [("1", ["B"])], "unparsable"), ("§1(B) ( (C)", [("1", ["B"])], "unparsable"),
             ("§1(B) [ (C)", [("1", ["B"])], "unparsable"), ("§1(B) ( see", [("1", ["B"])], None),
             ("§1(B) and then (C)", [("1", ["B"])], None), ("§1 versus (the x)", [("1", [])], None),
             ("§1'2.3", [("1", [])], "runs-into"), ("§1's", [("1", [])], None), ("§1#2", [("1", [])], "runs-into"),
             ("§1, 2", [("1", [])], None), ("§1,2", [("1", [])], None), ("§1-2", [("1", [])], None),
             ("§1:5", [("1", [])], None), ("§1(B) and clause (C)", [("1", ["B"])], "unparsable"),
             ("§11.4.305 Terms, (C)(2)", [("11.4.305", [])], None), ("§1 Terms (Z)", [("1", [])], None),
             ("§1(B) Versus (C)", [("1", ["B"])], None), ("§1 until (Z)", [("1", [])], "unparsable"),
             ("§1; 2.3", [("1", []), ("2.3", [])], None), ("§1 plus 2.3", [("1", []), ("2.3", [])], None),
             ("§1|2.3", [("1", []), ("2.3", [])], None), ("§1..2.3", [("1", []), ("2.3", [])], None),
             ("§1 and 3.5x", [("1", [])], None), ("§1 and 2.3%", [("1", [])], None), ("§1 and 2.3_", [("1", [])], None),
             ("§1 and 2.3.4x", [("1", [])], None), ("§1%", [("1", [])], "runs-into"), ("§1_x", [("1", [])], "runs-into")]
    for text, want_claims, want_problem in table:
        got = rs(text)
        s.result("R8u read_section %r -> %r %r" % (text, want_claims, want_problem), got == (want_claims, want_problem),
                 "got %r" % (got,))

    def rs_span(text):  # a code span has no sentence end: '.', '!' and '?' are marks there
        m = re.match(r"§?([0-9]+(?:\.[0-9]+)*)", text)
        claims, stop, problem = mod.read_section(text, m.end(), m.group(1), span=True)
        return claims, problem

    for text, want_claims, want_problem in (("§1(B)! (C)", [("1", ["B"])], "unparsable"),
                                            ("§1(B)? (C)", [("1", ["B"])], "unparsable"),
                                            ("§1(B). (C)", [("1", ["B"])], "unparsable"),
                                            ("§1(B) to (C)", bc, None), ("§1(B)", [("1", ["B"])], None)):
        got = rs_span(text)
        s.result("R8u read_section span %r -> %r %r" % (text, want_claims, want_problem),
                 got == (want_claims, want_problem), "got %r" % (got,))
    shapes = mod.shape_regex({"TP", "CON"})

    def first(text):
        for m in shapes.finditer(text):
            k = next(g[2:] for g, v in m.groupdict().items() if g.startswith("k_") and v is not None)
            num = next((m.group(g) for g in ("sec", "swn", "sbn") if m.groupdict().get(g)), None)
            return k, num
        return None, None

    shape_table = [("section-11.4.999", ("section_word", "11.4.999")), ("section:11.4.999", ("section_word", "11.4.999")),
                   ("section_4.9", ("section_word", "4.9")), ("section - 4.9", ("section_word", "4.9")),
                   ("cross-section 4.9", ("section_bare", "4.9")), ("11.4.999b", ("section_bare", "11.4.999")),
                   ("11.4.999%", ("section_bare", "11.4.999")), ("11.4.999_", ("section_bare", "11.4.999")),
                   ("sectionx-4.9", (None, None))]
    for text, want in shape_table:
        got = first(mod.fold(text))
        s.result("R8u shape %r -> %r" % (text, want), got == want, "got %r" % (got,))
    conn = re.compile(mod.CONN)
    for text, want in ((",", True), (" - ", True), (";", True), (":", True), ("/", True), ("|", True), ("&", True),
                       ("+", True), ("..", True), ("...", True), (" and ", True), ("or", True), (" to", True),
                       (" through ", True), (" plus ", True), (" AND ", True), (" To ", True), (" OR ", True),
                       ("~", False), ("=", False), (".", False), (" ", False),
                       (" versus ", False), ("andx", False)):
        got = conn.fullmatch(text) is not None
        s.result("R8u connector %r -> %r" % (text, want), got == want, "got %r" % (got,))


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
                        ("T11u", sums_units), ("T11d", sums_differential_units), ("R7u", r7_units), ("R8u", r8_units)):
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
