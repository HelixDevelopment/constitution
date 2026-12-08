#!/usr/bin/env python3
"""checker_mutations.py -- paired mutation run (section 1.1) for the structural register checker and its suite.

Purpose
  For each mutant: copies check_upstream_fork_register.py, render_register.py and the suite's test entry
  point into a fresh directory, applies one source mutation to the checker or the renderer copy, and
  runs the hermetic suite (scripts/upstream_forks/tests/test_check_upstream_fork_register.py) against
  the copy (CHECKER_UNDER_TEST). The suite catches a mutant when it exits non-zero. The unmutated copy
  is run last as the control and must pass. A mutation whose text does not occur exactly once is STALE
  and fails the run. The files in the repository are never written; their sha256 is compared before and
  after the run.
  The mutant list follows section 10.2 of the structural design (comparison, character set, tables, TP
  rule, citations, SHA256SUMS, sink, GitHub parser) plus bindings, manifest, verdict and read-error
  mutants. It was written by the author of the code and the suite, after both: it is the author's set,
  NECESSARY but not sufficient (section 11.4.194(6)(d)); the independent reviewer adds its own.
Usage
  checker_mutations.py [-j JOBS] [-k SUBSTRING]
Outputs
  the file sha256s, one line per mutant (CAUGHT with the failing cases, SURVIVED or STALE), the
  control's summary line, then "RESULT: caught N of M".
Exit
  0 every mutant was caught and the control passed; 1 otherwise; 64 usage error.
Side-effects
  one temporary directory, removed on exit; the suite's own scratch directories are made inside it.
Evidence class
  gate-logic only (section 11.4.289(C)(2)): it proves the suite detects these defects of the checker.
"""
import argparse
import concurrent.futures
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
SD = os.path.join(REPO, "scripts", "upstream_forks")
FILES = {"C": os.path.join(SD, "check_upstream_fork_register.py"), "R": os.path.join(SD, "render_register.py")}
SUITE = os.path.join(SD, "tests", "test_check_upstream_fork_register.py")
ENTRY = os.path.join(SD, "tests", "checker_test_entry.py")

MUTANTS = [
    # comparison of the generated blocks
    ("cmp_skip", "C", "        if got == want:", "        if True:"),
    ("cmp_whitespace_blind", "C", "        got, want = content[b], rendered[b]",
     '        got, want = b"".join(content[b].split()), b"".join(rendered[b].split())'),
    ("cmp_first_200_bytes", "C", "        if got == want:", "        if got[:200] == want[:200]:"),
    ("missing_block_ok", "C", '            report(False, "block %s is missing" % b)', "            pass"),
    ("duplicate_block_ok", "C", "                if name in content:", "                if False:"),
    # character set
    ("allow_cyrillic_te", "R", "return 0x20 <= ord(c) <= 0x7E or c == SECTION",
     'return 0x20 <= ord(c) <= 0x7E or c == SECTION or c == "\\u0422"'),
    ("allow_minus_sign", "R", "return 0x20 <= ord(c) <= 0x7E or c == SECTION",
     'return 0x20 <= ord(c) <= 0x7E or c == SECTION or c == "\\u2212"'),
    ("allow_nbsp", "R", "return 0x20 <= ord(c) <= 0x7E or c == SECTION",
     'return 0x20 <= ord(c) <= 0x7E or c == SECTION or c == "\\u00a0"'),
    ("allow_cr", "C", "            if not rr.char_ok(c):", '            if not rr.char_ok(c) and c != "\\r":'),
    ("skip_headings", "C", "        for c in line:", '        for c in ("" if line.startswith("#") else line):'),
    # tables and markup
    ("second_table_ok", "C", "        if i not in inside and i not in meta and TABLE_LINE.match(line):",
     "        if False:"),
    ("blockquote_table_ok", "C", 'TABLE_LINE = re.compile(r"^\\s*(?:>\\s*)?\\|")', 'TABLE_LINE = re.compile(r"^\\s*\\|")'),
    ("pipe_in_prose_ok", "C", '        if i not in inside and i not in meta and "|" in masked:', "        if False:"),
    ("lt_allowed", "C", '        for ch in "<\\\\":', '        for ch in "\\\\":'),
    ("bad_link_ok", "C", "        if BAD_LINK.search(masked):", "        if False:"),
    ("unmatched_backtick_ok", "C", "            raise ValueError(\"unmatched backtick run", "            break\n            raise ValueError(\"unmatched backtick run"),
    ("metadata_any_order", "C", "    ok = keys == METADATA_KEYS", "    ok = sorted(keys) == sorted(METADATA_KEYS)"),
    # TP rule and item ids
    ("tp_no_lookahead", "C", 'TP_CANON = re.compile(r"TP-[0-9]{2,}(?![A-Za-z0-9])")',
     'TP_CANON = re.compile(r"TP-[0-9]{2,}")'),
    # (an earlier mutant made TP_CANON case-insensitive; it is equivalent, because the matched text is
    # then compared case-sensitively with the ids of candidates.tsv, so it was replaced by this one)
    ("tp_no_existence", "C", "            ok = canon is not None and canon.group(0) in tps",
     "            ok = canon is not None"),
    ("tp_trigger_digits_only", "C", "[^A-Za-z0-9\\n]*[0-9OoIl|]\")", "[^A-Za-z0-9\\n]*[0-9]\")"),
    ("item_no_existence", "C", "            ok = item_exists(tok) or tok in olds", "            ok = True"),
    # citations
    ("unresolved_path_ok", "C", 'report(bool(units), "%s citation %s%s"', 'report(True, "%s citation %s%s"'),
    ("spans_are_literals", "C",
     '                if "/" in tok or "://" in tok or "github.com" in tok.lower() or EXT.search(base):\n'
     "                    cite(tok, where)", "                if False:\n                    cite(tok, where)"),
    ("undeclared_url_ok", "C", '            ok = names.get(c) == "url"\n            if ok:', "            ok = True\n            if ok:"),
    ("unused_external_name_ok", "C", 'report(n in used, "external name %s is %s"', 'report(True, "external name %s is %s"'),
    ("word_outside_span_ok", "C", '                report(False, "%s word %s is a citation outside a code span" % (where, w))',
     "                pass"),
    ("dotdot_segment_ok", "C", '        if any(s in ("", ".", "..") for s in segs):', "        if False:"),
    # SHA256SUMS
    ("sums_lax", "C", '[exe, "--check", "--strict", "--quiet", SUMS]', '[exe, "--check", "--quiet", SUMS]'),
    ("sums_exit_ignored", "C", 'report(rc == 0, "%s verified by sha256sum', 'report(True, "%s verified by sha256sum'),
    ("sums_lexical_names", "C", "            real = os.path.realpath(os.path.join(sdir, name))",
     "            real = os.path.normpath(os.path.join(sdir, name))"),
    ("sums_tool_absent_pass", "C", '        raise Blind("sha256sum is not on PATH")', '        return None, "absent"'),
    ("sums_unlisted_ok", "C", "        ok = any(real in listed.get(s, ()) for s in sums)", "        ok = True"),
    ("sums_grammar_ok", "C", "            if m is None:\n                report(False, \"%s line %d is not",
     "            if m is None:\n                continue\n                report(False, \"%s line %d is not"),
    # output sink
    ("sink_passthrough", "R", "    text = str(text)\n    if repo:", "    return str(text)\n    if repo:"),
    ("sink_drop_rule3", "R", '    return ABS_PATH.sub(lambda m: "<abs>/" + m.group(0).rstrip("/").rsplit("/", 1)[-1], text)',
     "    return text"),
    ("sink_drop_excepthook", "C", "    sys.excepthook = excepthook", "    pass"),
    # GitHub parser
    ("gh_dot_names_ok", "R", '    if repo in ("", ".", "..") or repo.endswith(".git") or ".." in repo:',
     '    if repo.endswith(".git"):'),
    ("gh_host_suffix_ok", "R", 'GH_BARE = re.compile(r"^github\\.com/', 'GH_BARE = re.compile(r"^[\\w.-]*github\\.com/'),
    # bindings, manifest, verdicts, read errors
    ("binding_not_once", "C", "        ok = got == [line]", "        ok = line in got"),
    ("unbound_item_ok", "C", '        report(False, "item %s names a row of this register', '        report(True, "item %s names a row of this register'),
    ("manifest_hash_ignored", "C", 'report(got == entries[key], "%s sha256 %s the citation manifest"',
     'report(True, "%s sha256 %s the citation manifest"'),
    ("manifest_unused_ok", "C", "    for key in sorted(set(entries) - set(cited)):", "    for key in []:"),
    ("unreadable_as_fail", "C", '        except rr.Unreadable as exc:\n            raise Blind("a register source cannot be read: %s" % exc)\n', ""),
    ("offline_as_pass", "C", "        return 3\n    OUT.line(\"VERDICT: PASS (%s)\"", "        return 0\n    OUT.line(\"VERDICT: PASS (%s)\""),
    ("anchor_blind_as_pass", "C", "    if anchor_blind is not None:", "    if False:"),
    ("timeout_as_not_found", "C", "    except subprocess.TimeoutExpired:\n        return None\n    return r.returncode == 0",
     "    except subprocess.TimeoutExpired:\n        return False\n    return r.returncode == 0"),
    ("controls_ignored", "C", "            blind = blind or not ok", "            blind = False"),
]


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def run_suite(tdir, parent, k):
    env = dict(os.environ, TMPDIR=parent, CHECKER_UNDER_TEST=os.path.join(tdir, "check_upstream_fork_register.py"),
               SOURCE_REPO=REPO)
    r = subprocess.run([sys.executable, "-I", SUITE] + (["-k", k] if k else []), capture_output=True, text=True, env=env)
    fails = [l[8:].split(":")[0] for l in r.stdout.splitlines() if l.startswith("FAIL    ")]
    summary = (r.stdout.strip().splitlines() or [""])[-1]
    return r.returncode, fails, summary


def prepare(parent, prefix):
    tdir = tempfile.mkdtemp(prefix=prefix, dir=parent)
    for p in FILES.values():
        shutil.copy(p, tdir)
    shutil.copy(ENTRY, tdir)
    return tdir


def one(parent, name, which, old, new):
    tdir = prepare(parent, "mut_%s_" % name)
    p = os.path.join(tdir, os.path.basename(FILES[which]))
    text = open(p).read()
    if text.count(old) != 1:
        return name, "STALE", "mutation text found %d times" % text.count(old)
    open(p, "w").write(text.replace(old, new))
    rc, fails, summary = run_suite(tdir, parent, "")
    shutil.rmtree(tdir, ignore_errors=True)
    if rc != 0:
        return name, "CAUGHT", "exit %d; %s; failing: %s" % (rc, summary, "; ".join(fails[:6]) +
                                                          (" (+%d more)" % (len(fails) - 6) if len(fails) > 6 else ""))
    return name, "SURVIVED", summary


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("-j", type=int, default=4)
    ap.add_argument("-k", default="")
    try:
        a = ap.parse_args()
    except SystemExit:
        return 64
    for p in list(FILES.values()) + [SUITE, ENTRY]:
        if not os.path.isfile(p):
            print("BLIND: %s not found" % os.path.relpath(p, REPO))
            return 1
    before = {p: sha(p) for p in list(FILES.values()) + [SUITE]}
    for p, h in before.items():
        print("%s sha256=%s" % (os.path.relpath(p, REPO), h))
    todo = [m for m in MUTANTS if a.k in m[0]]
    with tempfile.TemporaryDirectory(prefix="tp_register_mutations_") as parent:
        with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, a.j)) as ex:
            results = list(ex.map(lambda m: one(parent, *m), todo))
        for name, status, detail in results:
            print("mutant %-26s %-8s %s" % (name, status, detail))
        rc, _, summary = run_suite(prepare(parent, "unmutated_"), parent, "")
        print("unmutated: suite exit=%d %s" % (rc, summary))
    after = {p: sha(p) for p in before}
    untouched = after == before
    print("repository files unchanged by the run: %s" % ("yes" if untouched else "NO"))
    caught = sum(1 for _, s, _ in results if s == "CAUGHT")
    print("RESULT: caught %d of %d (control exit %d)" % (caught, len(results), rc))
    return 0 if caught == len(results) and rc == 0 and untouched else 1


if __name__ == "__main__":
    sys.exit(main())
