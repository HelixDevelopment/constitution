#!/usr/bin/env python3
"""test_guard_git_identity_mutation.py - paired mutation test (section 1.1) for
guard-git-identity.sh and forbidden_git_identities.list.

Each mutant is a textual change to a scratch copy of the guard (or of the list);
the suite test_guard_git_identity.sh MUST FAIL against every mutant. A control
(unmutated copy) MUST pass. A replacement that does not apply exactly is itself a
failure (a mutant that silently does not mutate proves nothing).

Mutant groups:
  A  the author's 17 mutants of round 1, re-expressed against the new code
  R  the reviewer's 10 surviving mutants of round 1 (R1-R10), re-expressed
  C  reverts of the hook-time code execution fix (review C1)
  O  the fixer's own mutants of round 2
  L  data mutants of the rules list
  E  expected equivalent: reported, never counted as killed or survived

Usage: python3 scripts/hooks/test_guard_git_identity_mutation.py [-j N]
       (or bash scripts/hooks/test_guard_git_identity_mutation.sh)
Exit 0 = control passes and every non-E mutant is killed.
"""
import argparse
import concurrent.futures
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
GUARD = "guard-git-identity.sh"
LIST = "forbidden_git_identities.list"
SPLIT = "guard-destructive-paths.py"
SUITE = os.path.join(HERE, "test_guard_git_identity.sh")

# (group, name, file, [(old, new, occurrence_index), ...]); occurrence_index None = must be unique
MUTANTS = [
    # --- A: round-1 author mutants, re-expressed
    ("A", "no-dot rule off", GUARD, [('elif len(labels) < 2:', 'elif False:', None)]),
    ("A", "deny-email off", GUARD, [('if k == "deny-email" and fnmatch', 'if False and fnmatch', None)]),
    ("A", "allow never", GUARD, [('if any(k == "allow-email" and fnmatch', 'if False and any(k == "allow-email" and fnmatch', None)]),
    ("A", "allow everything", GUARD, [('if any(k == "allow-email" and fnmatch', 'if True or any(k == "allow-email" and fnmatch', None)]),
    ("A", "empty name allowed", GUARD, [('if not n:\n        return ["empty name"]', 'if False:\n        return ["empty name"]', None)]),
    ("A", "case sensitive", GUARD, [('e = email.strip().lower()', 'e = email.strip()', None)]),
    ("A", "committer unchecked", GUARD, [('        who = ("author", "committer")\n        if sub == "tag":', '        who = ("author",)\n        if sub == "tag":', None)]),
    ("A", "author override ignored", GUARD, [('if who == "author" and author:', 'if False:', None)]),
    ("A", "pretool exit 0", GUARD, [('        return 2\n    return 0\n\ndef githook', '        return 0\n    return 0\n\ndef githook', None)]),
    ("A", "githook exit 0", GUARD, [('        return 1\n    return 0\n\nZERO', '        return 0\n    return 0\n\nZERO', None)]),
    ("A", "every command treated as git", GUARD, [('        if base == "git":\n            self.git(w, st, local, cwd)', '        if True:\n            self.git(w, st, local, cwd)', None)]),
    ("A", "-c ignored", GUARD, [('gcfg.append(a)', 'pass', None)]),
    ("A", "export ignored", GUARD, [('                        st.overlay[k] = tgt[k]', '                        pass', None)]),
    ("A", "rules missing fails open", GUARD, [('    if an.rules_failed:\n', '    if False:\n', None)]),
    ("A", "range rc inverted", GUARD, [('    if bad:\n        return 1\n    return 3 if malformed else 0', '    if bad:\n        return 0\n    return 3 if malformed else 0', None)]),
    ("A", "-C ignored", GUARD, [('gcwd = join_cwd(gcwd, resolve_value(a, st), st)', 'pass', None)]),
    ("A", "commit subs empty", GUARD, [('        if sub not in COMMIT_SUBS:\n            return', '        if True:\n            return', None)]),
    # --- R: reviewer's round-1 surviving mutants, re-expressed
    ("R", "R1 relative -C not joined", GUARD, [('gcwd = join_cwd(gcwd, resolve_value(a, st), st)', 'gcwd = resolve_value(a, st)', None)]),
    ("R", "R2 --author <sep> form ignored", GUARD, [('elif x == "--author" and k + 1 < len(rest):', 'elif False:', None)]),
    ("R", "R3 bare assignment not persisted", GUARD, [('                if k in FORWARD:\n                    st.overlay[k] = v\n', '                if k in FORWARD:\n                    pass\n', None)]),
    ("R", "R4 deny-name off", GUARD, [('if k == "deny-name" and fnmatch', 'if False and fnmatch', None)]),
    ("R", "R5 whitespace-in-email rule off", GUARD, [('re.search(r"[\\s<>]", e)', 're.search(r"[<>]", e)', None)]),
    ("R", "R6 COMMIT_SUBS only commit", GUARD, [('COMMIT_SUBS = {"commit", "merge", "cherry-pick", "revert", "am", "rebase", "pull", "commit-tree", "tag",\n               "stash", "notes"}', 'COMMIT_SUBS = {"commit"}', None)]),
    ("R", "R7 -c precedence inverted", GUARD, [('"cfg": cfg + gcfg}', '"cfg": gcfg + cfg}', None)]),
    ("R", "R8 range committer unchecked", GUARD, [('for who, n, e in (("author", f[1], f[2]), ("committer", f[3], f[4])):', 'for who, n, e in (("author", f[1], f[2]),):', None)]),
    ("R", "R9 --check fails open on missing rules", GUARD, [('        return 4\n    if a[0] == "--git-hook":', '        return 0\n    if a[0] == "--git-hook":', None)]),
    ("R", "R10 allow-email also skips deny-name", GUARD, [('return name_problems(name, rl) + email_problems(email, rl)', 'return ([] if any(k == "allow-email" and fnmatch.fnmatchcase(email.strip().lower(), g) for k, g in rl) else name_problems(name, rl)) + email_problems(email, rl)', None)]),
    # --- C: reverts of the C1 fix
    ("C", "C1a forward every assignment to git", GUARD, [
        ('        if k in FORWARD:\n            ov[k] = v\n', '        if True:\n            ov[k] = v\n', None),
        ('    for k in FORWARD:\n        if k in overlay:', '    for k in overlay:\n        if True:', None)]),
    ("C", "C1b git by name, PATH forwarded", GUARD, [
        ('    cmd = [GITBIN]\n', '    cmd = ["git"]\n', None),
        ('LOC_VARS = ("HOME",', 'LOC_VARS = ("PATH", "HOME",', None)]),
    ("C", "C1c relative PATH entries accepted", GUARD, [('        if not os.path.isabs(d):\n            continue', '        if False:\n            continue', None)]),
    # --- O: own round-2 mutants
    ("O", "O1 host-label rule off", GUARD, [('elif any(not LABEL.fullmatch(l) or l[0] == "-" or l[-1] == "-" for l in labels):', 'elif False:', None)]),
    ("O", "O2 TLD rule off", GUARD, [('elif not TLD.fullmatch(labels[-1]):', 'elif False:', None)]),
    ("O", "O3 name length rule off", GUARD, [('    if len(n) < 2:', '    if False:', None)]),
    ("O", "O4 name <> rule off", GUARD, [('    if "<" in n or ">" in n:', '    if False:', None)]),
    ("O", "O5 reftx checks no ref", GUARD, [('if ref != "HEAD" and not ref.startswith("refs/heads/"):', 'if True:', None)]),
    ("O", "O6 reftx walks whole history", GUARD, [('scan_commits(news + ["--not", "--all"], rl)', 'scan_commits(news, rl)', None)]),
    ("O", "O7 reftx state inverted", GUARD, [('    if state != "prepared":', '    if state == "prepared":', None)]),
    ("O", "O8 cd not followed", GUARD, [('                st.cwd = join_cwd(st.cwd, resolve_value(args[0], st), st)', '                pass', None)]),
    ("O", "O9 wrappers not stripped", GUARD, [('            w = m.strip_wrappers(words, collect, cwd_eff)', '            w = words', None)]),
    ("O", "O10 heredoc to a shell not analysed", GUARD, [('                    self.analyse(hbody, st.copy(), depth + 1)\n', '                    pass\n', None)]),
    ("O", "O11 $(...) bodies not analysed", GUARD, [('self.analyse(m._SUBST[int(k)], st.copy(), depth + 1)', 'pass', None)]),
    ("O", "O12 alias resolution off", GUARD, [('alias = self.alias(sub, ctx)', 'alias = None', None)]),
    ("O", "O13 --config-env ignored", GUARD, [
        ('gcfg += self.config_env(a, st, local)', 'pass', None),
        ('gcfg += self.config_env(o.split("=", 1)[1], st, local)', 'pass', None)]),
    ("O", "O14 GIT_CONFIG_COUNT/PARAMETERS ignored", GUARD, [('cfg = list(st.cfg) + id_cfg(config_env_kvs(env))', 'cfg = list(st.cfg)', None)]),
    ("O", "O15 EMAIL not forwarded", GUARD, [('"GIT_COMMITTER_EMAIL", "EMAIL")', '"GIT_COMMITTER_EMAIL")', None)]),
    ("O", "O16 config-location variables not forwarded", GUARD, [('LOC_VARS = ("HOME", "XDG_CONFIG_HOME", "GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM", "GIT_CONFIG_NOSYSTEM",\n            "GIT_DIR", "GIT_COMMON_DIR")', 'LOC_VARS = ("GIT_DIR", "GIT_COMMON_DIR")', None)]),
    ("O", "O17 --amend keeps no author", GUARD, [('                elif x == "--amend":\n                    amend = True', '                elif x == "--amend":\n                    pass', None)]),
    ("O", "O18 recovery flags ignored", GUARD, [('if flags & NO_COMMIT_FLAGS.get(sub, set()):', 'if False:', None)]),
    ("O", "O19 rules loaded for every Bash call", GUARD, [('    if not isinstance(cmd, str) or not PREFILTER.search(cmd):\n        return 0\n', '    if rules() is None:\n        return 2\n    if not isinstance(cmd, str) or not PREFILTER.search(cmd):\n        return 0\n', None)]),
    ("O", "O20 range malformed records silent", GUARD, [('    return 3 if malformed else 0', '    return 0', None)]),
    ("O", "O21 unparseable text not checked", GUARD, [('        if problems_:\n            self.conservative(text, st)\n            return', '        if problems_:\n            return', None)]),
    ("O", "O22 lost cwd: stated identity not checked", GUARD, [('was checked")\n        for kind, src, v in stated_parts', 'was checked")\n        return msgs\n        for kind, src, v in stated_parts', None)]),
    ("O", "O23 git failed: stated identity not checked", GUARD, [('        for kind, src, v in stated_parts(ctx["overlay"], ctx["cfg"], author):\n', '        for kind, src, v in []:\n', 1)]),
    ("O", "O24 printf | bash not analysed", GUARD, [('self.analyse(" ".join(prev_words[1:]).replace("\\\\n", "\\n"), st, depth + 1)', 'pass', None)]),
    ("O", "O25 eval not analysed", GUARD, [('        if base == "eval":\n            self.analyse(" ".join(w[1:]), st, depth + 1)', '        if base == "eval":\n            pass', None)]),
    ("O", "O26 xargs/find not followed", GUARD, [('if base in ("xargs", "find", "parallel", "watch"):', 'if base in ():', None)]),
    ("O", "O27 shell -c not analysed", GUARD, [('                    self.analyse(ww[k + 1], st.copy(), depth + 1)\n', '                    pass\n', None)]),
    ("O", "O28 dashed git-<sub> not recognised", GUARD, [('if base and DASHED.match(base):', 'if False:', None)]),
    ("O", "O29 subcommand from an expansion not checked", GUARD, [('        if sub is None:\n            # subcommand', '        if sub is None:\n            return\n            # subcommand', None)]),
    ("O", "O30 unresolvable command word not checked", GUARD, [('if rv is None and any(x in COMMIT_SUBS for x in w[1:]):', 'if False:', None)]),
    ("O", "O31 include.path dropped", GUARD, [('if k in ID_KEYS or (include and is_include(k)):', 'if k in ID_KEYS:', None)]),
    ("O", "O32 GIT_DIR not forwarded", GUARD, [('            "GIT_DIR", "GIT_COMMON_DIR")', '            "GIT_COMMON_DIR")', None)]),
    ("O", "O33 --git-dir not passed to git", GUARD, [('        cmd += ["--git-dir", gitdir]', '        pass', None)]),
    ("O", "O34 env -i not modelled", GUARD, [('local = {k: CLEARED for k in FORWARD}', 'pass', None)]),
    ("O", "O36 prefilter only lowercase git", GUARD, [('if not isinstance(cmd, str) or not PREFILTER.search(cmd):', 'if not isinstance(cmd, str) or "git" not in cmd:', None)]),
    ("O", "O35 bare variables not resolved", GUARD, [('        if name in st.vars:\n            return st.vars[name]', '        if False:\n            return st.vars[name]', None)]),
    # --- L: data mutants of the list
    ("L", "L1 *.test dropped", LIST, [('deny-email *.test\n', '', None)]),
    ("L", "L2 'your name' dropped", LIST, [('deny-name your name\n', '', None)]),
    ("L", "L3 *@example.com dropped", LIST, [('deny-email *@example.com\n', '', None)]),
    # --- E: expected equivalent (git var executes no config); reported only
    ("E", "E1 every -c key passed to git", GUARD, [('if k in ID_KEYS or (include and is_include(k)):', 'if True:', None)]),
]


def apply(text, reps):
    for old, new, idx in reps:
        n = text.count(old)
        if idx is None:
            if n != 1:
                return None
            text = text.replace(old, new, 1)
        else:
            if n <= idx:
                return None
            pos = -1
            for _ in range(idx + 1):
                pos = text.find(old, pos + 1)
            text = text[:pos] + new + text[pos + len(old):]
    return text


def run_suite(guard_path, fail_fast=True):
    env = dict(os.environ, GUARD_UNDER_TEST=guard_path)
    if fail_fast:
        env["GIG_FAIL_FAST"] = "1"
    r = subprocess.run(["bash", SUITE], env=env, capture_output=True, text=True)
    return r.returncode, (r.stderr.strip().splitlines() or [""])[0]


def make_copy(root, name):
    d = tempfile.mkdtemp(prefix=name + ".", dir=root)
    assert d.startswith(root + os.sep)
    for f in (GUARD, LIST, SPLIT):
        shutil.copy2(os.path.join(HERE, f), os.path.join(d, f))
    return d


def one(root, mut):
    group, name, fname, reps = mut
    d = make_copy(root, "m")
    p = os.path.join(d, fname)
    with open(p, encoding="utf-8") as fh:
        orig = fh.read()
    new = apply(orig, reps)
    if new is None:
        return group, name, "NOT-APPLIED", ""
    with open(p, "w", encoding="utf-8") as fh:
        fh.write(new)
    rc, first = run_suite(os.path.join(d, GUARD))
    return group, name, ("killed" if rc != 0 else "SURVIVED"), first


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("-j", type=int, default=3)
    a = ap.parse_args()
    troot = os.environ.get("TMPDIR", "/tmp")
    root = tempfile.mkdtemp(prefix="gig_mut.", dir=troot)
    assert root and root.startswith(troot.rstrip("/") + os.sep)
    failed = 0
    try:
        ctl = make_copy(root, "control")
        rc, first = run_suite(os.path.join(ctl, GUARD), fail_fast=False)
        if rc == 0:
            print("control passes")
        else:
            print("CONTROL FAILED: %s" % first)
            failed = 1
        counts = {}
        with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, a.j)) as ex:
            for group, name, verdict, first in ex.map(lambda m: one(root, m), MUTANTS):
                counts[(group, verdict)] = counts.get((group, verdict), 0) + 1
                tag = verdict if group != "E" else "equivalent-check:" + verdict
                print("%-10s [%s] %s%s" % (tag, group, name, ("  <- " + first) if verdict == "killed" and first else ""))
                if group != "E" and verdict != "killed":
                    failed = 1
        for g in "ARCOLE":
            k = counts.get((g, "killed"), 0)
            t = sum(v for (gg, _), v in counts.items() if gg == g)
            print("group %s: %d/%d killed" % (g, k, t))
    finally:
        shutil.rmtree(root, ignore_errors=True)
    return failed


if __name__ == "__main__":
    sys.exit(main())
