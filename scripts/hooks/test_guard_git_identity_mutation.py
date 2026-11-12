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
  C  reverts of the guard-time code-execution fixes (round-2 C1, round-3 C2)
  O  the fixer's own mutants of rounds 2 and 3
  N  the round-2 reviewer's mutants N1-N18, re-expressed against round 3
  S  the stated-identity model of round 4 (the structural replacement)
  V  the reference-transaction hook of round 4 (reviewer V5 and the new-commit rule)
  L  data mutants of the rules list
There is no "expected equivalent" group: every mutant must be killed.

Usage: python3 scripts/hooks/test_guard_git_identity_mutation.py [-j N]
       (or bash scripts/hooks/test_guard_git_identity_mutation.sh)
Exit 0 = control passes and every mutant is killed.
The default is one mutant at a time (-j 1): the suite is heavy and the host is shared.
"""
import argparse
import re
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
    ("A", "pretool exit 0", GUARD, [('        return 2\n    return 0\n\ndef githook', '        return 0\n    return 0\n\ndef githook', None)]),
    ("A", "githook exit 0", GUARD, [('        return 1\n    return 0\n\nZERO', '        return 0\n    return 0\n\nZERO', None)]),
    ("A", "rules missing fails open", GUARD, [('    if an.rules_failed:\n', '    if False:\n', None)]),
    ("A", "range rc inverted", GUARD, [('    if bad:\n        return 1\n    return 3 if malformed else 0', '    if bad:\n        return 0\n    return 3 if malformed else 0', None)]),
    ("A", "commit subs empty", GUARD, [('        if sub not in COMMIT_SUBS:\n            return', '        if True:\n            return', None)]),
    # --- R: reviewer's round-1 surviving mutants, re-expressed
    ("R", "R2 --author <sep> form ignored", GUARD, [('elif x == "--author" and k + 1 < len(rest):', 'elif False:', None)]),
    ("R", "R4 deny-name off", GUARD, [('if k == "deny-name" and fnmatch', 'if False and fnmatch', None)]),
    ("R", "R5 whitespace-in-email rule off", GUARD, [('re.search(r"[\\s<>]", e)', 're.search(r"[<>]", e)', None)]),
    ("R", "R8 range committer unchecked", GUARD, [('for who, n, e in (("author", f[1], f[2]), ("committer", f[3], f[4])):', 'for who, n, e in (("author", f[1], f[2]),):', None)]),
    ("R", "R9 --check fails open on missing rules", GUARD, [('        return 4\n    if a[0] == "--git-hook":', '        return 0\n    if a[0] == "--git-hook":', None)]),
    ("R", "R10 allow-email also skips deny-name", GUARD, [('return name_problems(name, rl) + email_problems(email, rl)', 'return ([] if any(k == "allow-email" and fnmatch.fnmatchcase(email.strip().lower(), g) for k, g in rl) else name_problems(name, rl)) + email_problems(email, rl)', None)]),
    # --- C: reverts of the guard-time code-execution fixes (round-2 C1, round-3 C2)
    ("C", "C1a hook environment forwarded to git", GUARD, [('    if GITBIN:\n        env["PATH"] = os.path.dirname(GITBIN)', '    env.update({k: v for k, v in os.environ.items() if k.startswith(("GIT_", "LD_"))})\n    if GITBIN:\n        env["PATH"] = os.path.dirname(GITBIN)', None)]),
    ("C", "C1b git by name", GUARD, [('    cmd = [GITBIN]\n', '    cmd = ["git"]\n', None)]),
    ("C", "C1c relative PATH entries accepted", GUARD, [('        if not os.path.isabs(d):\n            continue', '        if False:\n            continue', None)]),
    ("C", "C2a lazy fetch allowed by env", GUARD, [('"GIT_NO_LAZY_FETCH": "1", "GIT_TERMINAL_PROMPT": "0", "GIT_PAGER"', '"GIT_TERMINAL_PROMPT": "0", "GIT_PAGER"', None)]),
    ("C", "C2b protocol.allow dropped", GUARD, [('"-c", "protocol.allow=never",\n', '\n', None)]),
    ("C", "C2c log.showSignature dropped", GUARD, [('"-c", "log.showSignature=false", ', '', None)]),
    ("C", "C4 GIT_DIR in the environment", GUARD, [('    if gitdir:\n        cmd += ["--git-dir=" + gitdir]\n', '    if gitdir:\n        env = dict(env or safe_env(), GIT_DIR=gitdir)\n', None)]),
    ("C", "C5 HOME of the hook for object reads", GUARD, [('"HOME": home or NOHOME,', '"HOME": home or os.environ.get("HOME", NOHOME),', None)]),
    # --- O: own mutants (round 2, re-expressed, and round 3)
    ("O", "O1 host-label rule off", GUARD, [('elif any(not LABEL.fullmatch(l) or l[0] == "-" or l[-1] == "-" for l in labels):', 'elif False:', None)]),
    ("O", "O2 TLD rule off", GUARD, [('elif not TLD.fullmatch(labels[-1]):', 'elif False:', None)]),
    ("O", "O3 name length rule off", GUARD, [('    if len(n) < 2:', '    if False:', None)]),
    ("O", "O4 name <> rule off", GUARD, [('    if "<" in n or ">" in n:', '    if False:', None)]),
    ("O", "O7 reftx state inverted", GUARD, [('    if state != "prepared":', '    if state == "prepared":', None)]),
    ("O", "O7b reftx shell state inverted", GUARD, [('  if [ "$2" != "prepared" ]; then', '  if [ "$2" = "prepared" ]; then', None)]),
    ("O", "O10 heredoc to a shell not analysed", GUARD, [('                    self.analyse(hbody, st.copy(), depth + 1)\n', '                    pass\n', None)]),
    ("O", "O11 $(...) bodies not analysed", GUARD, [('self.analyse(m._SUBST[int(k)], st.copy(), depth + 1)', 'pass', None)]),
    ("O", "O19 rules loaded for every Bash call", GUARD, [('    if not isinstance(cmd, str) or not PREFILTER.search(cmd):\n        return 0\n', '    if rules() is None:\n        return 2\n    if not isinstance(cmd, str) or not PREFILTER.search(cmd):\n        return 0\n', None)]),
    ("O", "O20 range malformed records silent", GUARD, [('    return 3 if malformed else 0', '    return 0', None)]),
    ("O", "O27 shell -c not analysed", GUARD, [('                    self.analyse(ww[k + 1], st.copy(), depth + 1)\n', '                    pass\n', None)]),
    ("O", "O33 --git-dir not passed to git", GUARD, [('        cmd += ["--git-dir=" + gitdir]', '        pass', None)]),
    ("O", "O35 bare variables not resolved", GUARD, [('    if name in st.vars:\n        return st.vars[name]', '    if False:\n        return st.vars[name]', None)]),
    ("O", "O36 prefilter only lowercase git", GUARD, [('if not isinstance(cmd, str) or not PREFILTER.search(cmd):', 'if not isinstance(cmd, str) or "git" not in cmd:', None)]),
    ("O", "O38 pipe into sh -s not analysed", GUARD, [('if sep.strip() in ("|", "|&") and prev_words and stdin_shell(core):', 'if False:', None)]),
    ("O", "O39 shell aliases not expanded", GUARD, [('        while w and w[0] in st.aliases and w[0] not in seen:', '        while False:', None)]),
    ("O", "O51 reftx shell: existing commits not skipped", GUARD, [('     && [ -z "$RT_NEW" ]; then', '     && [ -z "$RT_NEW" ] && false; then', None)]),
    # --- N: the round-2 reviewer's mutants N1-N18, re-expressed against round 3
    ("N", "N1 safety options never passed", GUARD, [('cmd += list(pre) + SAFE_TAIL + list(args)', 'cmd += list(pre) + list(args)', None)]),
    ("N", "N2 reftx deletion skip removed", GUARD, [
        ('if new.startswith("ref:") or ZERO.match(new) or new == old:', 'if new.startswith("ref:") or new == old:', None),
        ('    case "$rt_new" in *[!0]*) ;; *) continue ;; esac\n', '', None)]),
    ("N", "N3 tag -m not annotated", GUARD, [
        ('"-u", "--local-user", "-m", "--message",', '"-u", "--local-user",', None),
        ('set(x[1:]) & set("asumF")', 'set(x[1:]) & set("asuF")', None),
        ('x.startswith(("--message=", "--file=", "--local-user="))', 'x.startswith(("--file=", "--local-user="))', None)]),
    ("N", "N4 stash push not commit-class", GUARD, [('rest[0] in ("list", "show", "drop", "pop", "apply", "clear", "branch")', 'rest[0] in ("list", "show", "drop", "pop", "apply", "clear", "branch", "push", "save")', None)]),
    ("N", "N7 printf|bash drops printf", GUARD, [('in ("echo", "printf"):', 'in ("echo",):', None)]),
    ("N", "N8 label trailing hyphen allowed", GUARD, [(' or l[-1] == "-" for l in labels)', ' for l in labels)', None)]),
    ("N", "N9 $VAR from hook env not resolved", GUARD, [('    if name in os.environ:\n        return os.environ[name]\n', '', None)]),
    ("N", "N10 githook git var failure passes", GUARD, [('            return 3\n        p = problems(ident[0], ident[1], rl)', '            return 0\n        p = problems(ident[0], ident[1], rl)', None)]),
    ("N", "N11 reftx bad commit returns 0", GUARD, [('        sys.stderr.write("\\n".join(bad) + "\\n" + FIX + "\\n")\n        return 1\n    if malformed:\n        sys.stderr.write("git identity guard: %d commit record', '        sys.stderr.write("\\n".join(bad) + "\\n" + FIX + "\\n")\n        return 0\n    if malformed:\n        sys.stderr.write("git identity guard: %d commit record', None)]),
    ("N", "N12 reftx malformed passes", GUARD, [('        return 3\n    return 0\n\ndef check_range', '        return 0\n    return 0\n\ndef check_range', None)]),
    ("N", "N14 tag -d not excluded", GUARD, [('if any(x in ("-d", "--delete", "-l", "--list", "-v", "--verify") for x in rest):', 'if any(x in ("-l", "--list", "-v", "--verify") for x in rest):', None)]),
    ("N", "N16 redirection and heredoc targets kept as words", GUARD, [('            skip = t  # the next word is a target, a heredoc delimiter or a here-string', '            pass', None)]),
    ("N", "N18 safety options before the other options", GUARD, [('cmd += list(pre) + SAFE_TAIL + list(args)', 'cmd += SAFE_TAIL + list(pre) + list(args)', None)]),
    # --- L: data mutants of the list
    ("L", "L1 *.test dropped", LIST, [('deny-email *.test\n', '', None)]),
    ("L", "L2 'your name' dropped", LIST, [('deny-name your name\n', '', None)]),
    ("L", "L3 *@example.com dropped", LIST, [('deny-email *@example.com\n', '', None)]),
    # --- S: the stated-identity model of round 4 (structural replacement)
    ("S", "S1 unstated part not refused", GUARD, [('''                else:
                    msgs.append("git identity guard: the %s %s of this commit''', '''                elif False:
                    msgs.append("git identity guard: the %s %s of this commit''', None)]),
    ("S", "S2 hook environment counted as stated", GUARD, [('if kind == "hook":', 'if kind == "hookX":', None)]),
    ("S", "S3 unresolved env counted as unset", GUARD, [('if kind == "unknown":', 'if False:', None)]),
    ("S", "S4 committer not checked", GUARD, [('        who = ROLES\n        if sub == "tag":', '        who = ("author",)\n        if sub == "tag":', None)]),
    ("S", "S5 --author ignored", GUARD, [('inv["author"] = (mm.group(1), mm.group(2))', 'pass', None)]),
    ("S", "S6 file author.* not consulted", GUARD, [('if "%s.%s" % (role, part) in filecfg[0]:', 'if False:', None)]),
    ("S", "S7 taint ignored", GUARD, [('        if self.taint:\n            cfgblock.append', '        if False:\n            cfgblock.append', None)]),
    ("S", "S8 (V8) unreadable config read as empty", GUARD, [('    if rc != 0:\n        raise Unresolvable("the git config of', '    if False:\n        raise Unresolvable("the git config of', None)]),
    ("S", "S9 (V17) lost directory not refused", GUARD, [('        if gdir is LOST:\n            refuse.append', '        if False:\n            refuse.append', None)]),
    ("S", "S10 cd in a compound tracked", GUARD, [('if piped or not self.flat[-1]:', 'if piped:', None)]),
    ("S", "S11 cd in a pipe tracked", GUARD, [('if piped or not self.flat[-1]:', 'if not self.flat[-1]:', None)]),
    ("S", "S12 CDPATH ignored", GUARD, [('("CDPATH" in os.environ or "CDPATH" in st.vars or "CDPATH" in st.env)', 'False', None)]),
    ("S", "S13 missing directory accepted", GUARD, [('return d if os.path.isdir(d) else LOST', 'return d', None)]),
    ("S", "S14 (V11) directory from a variable resolved", GUARD, [('    d = literal(d)\n    if d is None or d == "":', '    d = resolve_value(d, st)\n    if d is None or d == "":', None)]),
    ("S", "S15 pushd tracked as no-op", GUARD, [('        if base in ("pushd", "popd"):\n            st.cwd = LOST', '        if base in ("pushd", "popd"):\n            st.cwd = st.cwd', None)]),
    ("S", "S16 unresolved command word allowed", GUARD, [('''                self.refuse("the command word '%s' cannot be resolved" % PH.sub("$(...)", head))''', '                pass', None)]),
    ("S", "S17 identity-changing wrappers ignored", GUARD, [('if b in IDWRAP:', 'if b in ():', None)]),
    ("S", "S18 env options ignored", GUARD, [('flags.append("env %s changes the environment in a way the guard does not model" % y)', 'pass', None)]),
    ("S", "S19 xargs/find commit allowed", GUARD, [('self.refuse("%s runs a commit-class git command the guard cannot check" % base)', 'pass', None)]),
    ("S", "S20 git shell function ignored", GUARD, [('if GITFUNC.search(strip_noise(m, text)):', 'if False:', None)]),
    ("S", "S21 sourced file ignored", GUARD, [('st.sourced = True', 'st.sourced = False', None)]),
    ("S", "S22 GIT_CONFIG_* variables ignored", GUARD, [('if cfgenv_var(k) and', 'if False and cfgenv_var(k) and', None)]),
    ("S", "S23 -c include allowed", GUARD, [('if k.startswith(("include.", "includeif.")):', 'if False:', None)]),
    ("S", "S24 shell alias body allowed", GUARD, [('        if body.startswith("!"):', '        if False:', None)]),
    ("S", "S25 -c alias not expanded", GUARD, [('            self.git(["git"] + opts + aw + rest, st, local, cleared, cwd, flags, depth + 1)', '            pass', None)]),
    ("S", "S26 config alias not looked up", GUARD, [('body = file_config(inv).get("alias." + sub.lower())', 'body = None', None)]),
    ("S", "S27 subcommand from an expansion allowed", GUARD, [('''            self.refuse("the git subcommand '%s' comes from an expansion" % PH.sub("$(...)", w[j]))''', '            pass', None)]),
    ("S", "S28 repository variables ignored", GUARD, [('for k in REPO_VARS:', 'for k in ():', None)]),
    ("S", "S29 --git-dir/--work-tree allowed", GUARD, [('refuse.append("%s changes the repository" % o)', 'pass', None)]),
    ("S", "S30 env -i not modelled", GUARD, [('                cleared = True\n                continue', '                continue', None)]),
    ("S", "S31 bare assignment counted as exported", GUARD, [('if st.allexport or k in st.env or k in os.environ:', 'if True:', None)]),
    ("S", "S32 loop pass off", GUARD, [('if m is not None and LOOPS.search(', 'if False and m is not None and LOOPS.search(', None)]),
    ("S", "S33 compound text treated as flat", GUARD, [('self.flat.append(not COMPOUND.search(strip_noise(m, text)))', 'self.flat.append(True)', None)]),
    ("S", "S34 redirection into config ignored", GUARD, [('self.set_taint("a redirection writes %s" % tgt)', 'pass', None)]),
    ("S", "S35 unknown command does not taint", GUARD, [('''        self.set_taint("'%s' runs" % base)''', '        pass', None)]),
    ("S", "S36 git config write does not taint", GUARD, [('self.set_taint("git config writes")', 'pass', None)]),
    ("S", "S37 checkout/switch do not taint", GUARD, [('            self.set_taint("git %s runs" % sub)\n        if sub not in COMMIT_SUBS:', '            pass\n        if sub not in COMMIT_SUBS:', None)]),
    ("S", "S38 --amend author not treated as carried", GUARD, [('            elif carried:\n                who = ("committer",)', '            elif False:\n                who = ("committer",)', None)]),
    ("S", "S39 --author search form treated as absent", GUARD, [('                if mm is None:\n                    self.refuse("--author', '                if mm is None:\n                    pass\n                elif False:\n                    self.refuse("--author', None),
                                                              ('inv["author"] = (mm.group(1), mm.group(2))', 'inv["author"] = (mm.group(1), mm.group(2)) if mm else None', None)]),
    ("S", "S40 trap body not analysed", GUARD, [('if base == "trap":', 'if base == "trapX":', None)]),
    ("S", "S41 rebase --exec body not analysed", GUARD, [('if x in ("-x", "--exec") and k + 1 < len(rest):', 'if False:', None)]),
    ("S", "S42 splitter missing allows a commit", GUARD, [('self.conservative(text, "the statement splitter could not be loaded")', 'pass', None)]),
    ("S", "S43 unparseable commit allowed", GUARD, [('        if problems_:\n            self.conservative(', '        if problems_:\n            return\n            self.conservative(', None)]),
    ("S", "S44 fast-import allowed", GUARD, [('            self.refuse("git fast-import takes', '            return\n            self.refuse("git fast-import takes', None)]),
    ("S", "S45 refusal reasons dropped", GUARD, [('    if inv["refuse"]:\n        return [', '    if False:\n        return [', None)]),
    ("S", "S46 -c user wins over file author.* without reading", GUARD, [('''                elif "user.%s" % part in cmdcfg:
                    try:''', '''                elif "user.%s" % part in cmdcfg and False:
                    try:''', None)]),
    ("S", "S47 cd target checked against payload cwd only", GUARD, [('        st.cwd = literal_dir(st.cwd, d, st)\n', '        pass\n', None)]),
    ("S", "S48 hook PATH git-<sub> with changed PATH allowed", GUARD, [('self.refuse("git-%s may come from a PATH or exec-path the command changed" % sub)', 'pass', None)]),
    # --- V: the reference-transaction hook (reviewer V5 and the round-4 new-commit rule)
    ("V", "V5 shell fast path: failing rev-list exits 0", GUARD, [('     && [ -z "$RT_NEW" ]; then', '     || [ -z "$RT_NEW" ]; then', None)]),
    ("V", "V5b python: failing rev-list passes", GUARD, [('    if rc != 0:\n        sys.stderr.write("git identity guard: could not list the new commits', '    if False:\n        sys.stderr.write("git identity guard: could not list the new commits', None)]),
    ("V", "V20 shell: tags count as known", GUARD, [('rev-list -n 1 $RT_CANDS --not --branches --remotes $RT_OLDS $RT_HEAD', 'rev-list -n 1 $RT_CANDS --not --all', None)]),
    ("V", "V21 python: tags count as known", GUARD, [('excl = ["--not", "--branches", "--remotes"] + olds', 'excl = ["--not", "--all"] + olds', None)]),
    ("V", "V22 shell: refs/stash not checked", GUARD, [('HEAD|refs/heads/*|refs/stash|refs/notes/*) ;;', 'HEAD|refs/heads/*|refs/notes/*) ;;', None)]),
    ("V", "V23 python: refs/stash not checked", GUARD, [('return ref in ("HEAD", "refs/stash") or', 'return ref in ("HEAD",) or', None)]),
    ("V", "V24 shell: refs/notes not checked", GUARD, [('HEAD|refs/heads/*|refs/stash|refs/notes/*) ;;', 'HEAD|refs/heads/*|refs/stash) ;;', None)]),
    ("V", "V25 python: refs/notes not checked", GUARD, [('ref.startswith(("refs/heads/", "refs/notes/"))', 'ref.startswith(("refs/heads/",))', None)]),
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
    ap.add_argument("-j", type=int, default=1)
    ap.add_argument("--only", default=None, help="regex; run only the mutants whose name matches")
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
            for group, name, verdict, first in ex.map(lambda m: one(root, m), [m for m in MUTANTS if a.only is None or re.search(a.only, m[1])]):
                counts[(group, verdict)] = counts.get((group, verdict), 0) + 1
                print("%-10s [%s] %s%s" % (verdict, group, name, ("  <- " + first) if verdict == "killed" and first else ""))
                if verdict != "killed":
                    failed = 1
        for g in "ARCONSVL":
            k = counts.get((g, "killed"), 0)
            t = sum(v for (gg, _), v in counts.items() if gg == g)
            print("group %s: %d/%d killed" % (g, k, t))
    finally:
        shutil.rmtree(root, ignore_errors=True)
    return failed


if __name__ == "__main__":
    sys.exit(main())
