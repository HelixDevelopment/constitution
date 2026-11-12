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
    ("A", "committer unchecked", GUARD, [('        who = ("author", "committer")\n        if sub == "tag":', '        who = ("author",)\n        if sub == "tag":', None)]),
    ("A", "author override ignored", GUARD, [('ident = None\n            if who == "author" and author:', 'ident = None\n            if False:', None)]),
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
    ("R", "R3 bare assignment not persisted", GUARD, [('                if k in FORWARD or k in CFG_VARS:\n                    st.overlay[k] = v\n', '                if k in FORWARD or k in CFG_VARS:\n                    pass\n', None)]),
    ("R", "R4 deny-name off", GUARD, [('if k == "deny-name" and fnmatch', 'if False and fnmatch', None)]),
    ("R", "R5 whitespace-in-email rule off", GUARD, [('re.search(r"[\\s<>]", e)', 're.search(r"[<>]", e)', None)]),
    ("R", "R6 COMMIT_SUBS only commit", GUARD, [('COMMIT_SUBS = {"commit", "merge", "cherry-pick", "revert", "am", "rebase", "pull", "commit-tree", "tag",\n               "stash", "notes"}', 'COMMIT_SUBS = {"commit"}', None)]),
    ("R", "R7 -c precedence inverted", GUARD, [('"cfg": cfg + gcfg,', '"cfg": gcfg + cfg,', None)]),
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
    ("C", "C3 config reads inherit the hook environment", GUARD, [('cwd=rundir, gitdir=rgd, env=safe_env(home=home))', 'cwd=rundir, gitdir=rgd, env=dict(os.environ, HOME=home or NOHOME))', None)]),
    ("C", "C4 GIT_DIR in the environment", GUARD, [('    if gitdir:\n        cmd += ["--git-dir=" + gitdir]\n', '    if gitdir:\n        env = dict(env or safe_env(), GIT_DIR=gitdir)\n', None)]),
    ("C", "C5 HOME of the hook for object reads", GUARD, [('"HOME": home or NOHOME,', '"HOME": home or os.environ.get("HOME", NOHOME),', None)]),
    ("C", "C6 HEAD read with git log", GUARD, [('rc, out, err = git_safe(["cat-file", "commit", rev], cwd=cwd, gitdir=gitdir)', 'rc, out, err = subprocess.run([GITBIN] + (["-C", cwd] if cwd else []) + (["--git-dir=" + gitdir] if gitdir else []) + ["log", "-1", "--format=author %an <%ae> 0 +0000", rev], capture_output=True, text=True).returncode, "", ""', None)]),
    # --- O: own mutants (round 2, re-expressed, and round 3)
    ("O", "O1 host-label rule off", GUARD, [('elif any(not LABEL.fullmatch(l) or l[0] == "-" or l[-1] == "-" for l in labels):', 'elif False:', None)]),
    ("O", "O2 TLD rule off", GUARD, [('elif not TLD.fullmatch(labels[-1]):', 'elif False:', None)]),
    ("O", "O3 name length rule off", GUARD, [('    if len(n) < 2:', '    if False:', None)]),
    ("O", "O4 name <> rule off", GUARD, [('    if "<" in n or ">" in n:', '    if False:', None)]),
    ("O", "O5 reftx checks no ref", GUARD, [('if ref != "HEAD" and not ref.startswith("refs/heads/"):', 'if True:', None)]),
    ("O", "O5b reftx shell fast path checks no ref", GUARD, [('case "${rt_ref:-}" in HEAD|refs/heads/*) ;; *) continue ;; esac', 'case "${rt_ref:-}" in NONE) ;; *) continue ;; esac', None)]),
    ("O", "O6 reftx walks whole history", GUARD, [('scan_commits(news + ["--not", "--all"], rl)', 'scan_commits(news, rl)', None)]),
    ("O", "O7 reftx state inverted", GUARD, [('    if state != "prepared":', '    if state == "prepared":', None)]),
    ("O", "O7b reftx shell state inverted", GUARD, [('  if [ "$2" != "prepared" ]; then', '  if [ "$2" = "prepared" ]; then', None)]),
    ("O", "O8 cd not followed", GUARD, [('                self.set_cwd(st, join_cwd(st.cwd, resolve_value(args[0], st), st))', '                pass', None)]),
    ("O", "O9 wrappers not stripped", GUARD, [('            w = m.strip_wrappers(words, collect, cwd_eff)', '            w = words', None)]),
    ("O", "O10 heredoc to a shell not analysed", GUARD, [('                    self.analyse(hbody, st.copy(), depth + 1)\n', '                    pass\n', None)]),
    ("O", "O11 $(...) bodies not analysed", GUARD, [('self.analyse(m._SUBST[int(k)], st.copy(), depth + 1)', 'pass', None)]),
    ("O", "O12 alias resolution off", GUARD, [('alias = self.alias(sub, ctx)', 'alias = None', None)]),
    ("O", "O13 --config-env ignored", GUARD, [
        ('gcfg += self.config_env(a, st, local)', 'pass', None),
        ('gcfg += self.config_env(o.split("=", 1)[1], st, local)', 'pass', None)]),
    ("O", "O14 GIT_CONFIG_COUNT/PARAMETERS ignored", GUARD, [('    cfg = config_env_kvs(get)', '    cfg = []', None)]),
    ("O", "O15 EMAIL not modelled", GUARD, [('"GIT_COMMITTER_EMAIL", "EMAIL")', '"GIT_COMMITTER_EMAIL")', None)]),
    ("O", "O16 config-location variables not modelled", GUARD, [('LOC_VARS = ("HOME", "XDG_CONFIG_HOME", "GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM", "GIT_CONFIG_NOSYSTEM",\n            "GIT_DIR", "GIT_COMMON_DIR")', 'LOC_VARS = ("GIT_DIR", "GIT_COMMON_DIR")', None)]),
    ("O", "O17 --amend keeps no author", GUARD, [('                elif x == "--amend":\n                    amend = True', '                elif x == "--amend":\n                    pass', None)]),
    ("O", "O18 recovery flags ignored", GUARD, [('if flags & NO_COMMIT_FLAGS.get(sub, set()):', 'if False:', None)]),
    ("O", "O19 rules loaded for every Bash call", GUARD, [('    if not isinstance(cmd, str) or not PREFILTER.search(cmd):\n        return 0\n', '    if rules() is None:\n        return 2\n    if not isinstance(cmd, str) or not PREFILTER.search(cmd):\n        return 0\n', None)]),
    ("O", "O20 range malformed records silent", GUARD, [('    return 3 if malformed else 0', '    return 0', None)]),
    ("O", "O21 unparseable text not checked", GUARD, [('        if problems_:\n            self.conservative(text, st)\n            return', '        if problems_:\n            return', None)]),
    ("O", "O22 lost cwd fails open", GUARD, [('        return refuse_unresolved("the working directory or repository', '        return []\n        return refuse_unresolved("the working directory or repository', None)]),
    ("O", "O23 unresolvable value fails open", GUARD, [('    except Unresolvable as exc:\n        return refuse_unresolved(str(exc), ctx, rl, author)', '    except Unresolvable as exc:\n        return []', None)]),
    ("O", "O23b refusal drops the stated identity check", GUARD, [('    for kind, src, v in stated_parts(ctx["overlay"], ctx["cfg"], author):\n', '    for kind, src, v in []:\n', None)]),
    ("O", "O24 printf | bash not analysed", GUARD, [('self.analyse(" ".join(prev_words[1:]).replace("\\\\n", "\\n"), st, depth + 1)', 'pass', None)]),
    ("O", "O25 eval not analysed", GUARD, [('        if base == "eval":\n            self.analyse(" ".join(w[1:]), st, depth + 1)', '        if base == "eval":\n            pass', None)]),
    ("O", "O26 xargs/find not followed", GUARD, [('if base in ("xargs", "find", "parallel", "watch"):', 'if base in ():', None)]),
    ("O", "O27 shell -c not analysed", GUARD, [('                    self.analyse(ww[k + 1], st.copy(), depth + 1)\n', '                    pass\n', None)]),
    ("O", "O28 dashed git-<sub> not recognised", GUARD, [('if base and DASHED.match(base):', 'if False:', None)]),
    ("O", "O29 subcommand from an expansion not checked", GUARD, [('        if sub is None:\n            # subcommand', '        if sub is None:\n            return\n            # subcommand', None)]),
    ("O", "O30 unresolvable command word not checked", GUARD, [('if rv is None and any(x in COMMIT_SUBS for x in w[1:]):', 'if False:', None)]),
    ("O", "O31 include.path not read", GUARD, [('if k == "include.path" or (k.startswith("includeif.") and k.endswith(".path")):', 'if False:', None)]),
    ("O", "O32 GIT_DIR not modelled", GUARD, [('            "GIT_DIR", "GIT_COMMON_DIR")', '            "GIT_COMMON_DIR")', None)]),
    ("O", "O33 --git-dir not passed to git", GUARD, [('        cmd += ["--git-dir=" + gitdir]', '        pass', None)]),
    ("O", "O34 env -i not modelled", GUARD, [('local = {k: CLEARED for k in FORWARD + CFG_VARS}', 'pass', None)]),
    ("O", "O35 bare variables not resolved", GUARD, [('    if name in st.vars:\n        return st.vars[name]', '    if False:\n        return st.vars[name]', None)]),
    ("O", "O36 prefilter only lowercase git", GUARD, [('if not isinstance(cmd, str) or not PREFILTER.search(cmd):', 'if not isinstance(cmd, str) or "git" not in cmd:', None)]),
    ("O", "O37 here-string not analysed", GUARD, [('                for h in here:\n                    self.analyse(h, st.copy(), depth + 1)', '                for h in here:\n                    pass', None)]),
    ("O", "O38 pipe into sh -s not analysed", GUARD, [('if sep.strip() in ("|", "|&") and prev_words and stdin_shell(core):', 'if False:', None)]),
    ("O", "O39 shell aliases not expanded", GUARD, [('        while w and w[0] in st.aliases and w[0] not in seen:', '        while False:', None)]),
    ("O", "O40 $PWD not resolved", GUARD, [('    if name == "PWD":\n        return st.cwd if isinstance(st.cwd, str) else None', '    if name == "PWD":\n        return None', None)]),
    ("O", "O41 $(git rev-parse --show-toplevel) not resolved", GUARD, [('        if TOPLEVEL.match(body):\n            return toplevel_of(st.cwd)', '        if TOPLEVEL.match(body):\n            return None', None)]),
    ("O", "O42 cd - not modelled", GUARD, [('self.set_cwd(st, st.oldpwd if st.oldpwd is not None else LOST)', 'self.set_cwd(st, st.cwd)', None)]),
    ("O", "O43 popd not modelled", GUARD, [('                self.set_cwd(st, st.stack.pop())', '                st.stack.pop()', None)]),
    ("O", "O44 useConfigOnly ignored", GUARD, [('    useonly = useonly_g and gitbool(useonly_v)', '    useonly = False', None)]),
    ("O", "O45 EMAIL used although config gives an email", GUARD, [('        if mail_given:', '        if False:', None)]),
    ("O", "O46 author.email not consulted", GUARD, [('        v = last(entries, "%s.email" % who)[0]', '        v = None', None)]),
    ("O", "O47 worktree config not read", GUARD, [('if any(k == "extensions.worktreeconfig" and gitbool(v) for k, v in le):', 'if False:', None)]),
    ("O", "O48 system config never read", GUARD, [('    if nosys is None or not gitbool(nosys):', '    if False:', None)]),
    ("O", "O49 staged git config writes ignored", GUARD, [('            st.ops.append((write, scope, key, v))', '            pass', None)]),
    ("O", "O50 unreadable HEAD on --amend passes", GUARD, [('raise Unresolvable("the author of HEAD, which --amend keeps, could not be read")', 'continue', None)]),
    ("O", "O52 config read without the repository", GUARD, [('if repo else ("/", None)', 'if repo else ("/", None)\n    rgd = None', None)]),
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
    ("N", "N5 notes always skipped", GUARD, [('if sub == "notes" and (not rest or rest[0] in ("list", "show", "get-ref")):', 'if sub == "notes":', None)]),
    ("N", "N6 git config --unset not modelled", GUARD, [('            if x in ("--unset", "--unset-all"):\n                write = "unset"\n', '            if x in ("--unset", "--unset-all"):\n                pass\n', None)]),
    ("N", "N7 printf|bash drops printf", GUARD, [('in ("echo", "printf"):', 'in ("echo",):', None)]),
    ("N", "N8 label trailing hyphen allowed", GUARD, [(' or l[-1] == "-" for l in labels)', ' for l in labels)', None)]),
    ("N", "N9 $VAR from hook env not resolved", GUARD, [('    if name in os.environ:\n        return os.environ[name]\n', '', None)]),
    ("N", "N10 githook git var failure passes", GUARD, [('            return 3\n        p = problems(ident[0], ident[1], rl)', '            return 0\n        p = problems(ident[0], ident[1], rl)', None)]),
    ("N", "N11 reftx bad commit returns 0", GUARD, [('        sys.stderr.write("\\n".join(bad) + "\\n" + FIX + "\\n")\n        return 1\n    if malformed:\n        sys.stderr.write("git identity guard: %d commit record', '        sys.stderr.write("\\n".join(bad) + "\\n" + FIX + "\\n")\n        return 0\n    if malformed:\n        sys.stderr.write("git identity guard: %d commit record', None)]),
    ("N", "N12 reftx malformed passes", GUARD, [('        return 3\n    return 0\n\ndef check_range', '        return 0\n    return 0\n\ndef check_range', None)]),
    ("N", "N13 --reset-author ignored", GUARD, [('            if "--reset-author" in rest:\n                amend = False\n', '', None)]),
    ("N", "N14 tag -d not excluded", GUARD, [('if any(x in ("-d", "--delete", "-l", "--list", "-v", "--verify") for x in rest):', 'if any(x in ("-l", "--list", "-v", "--verify") for x in rest):', None)]),
    ("N", "N15 tilde cwd lost", GUARD, [('        d = home + d[1:]\n', '        return LOST\n', None)]),
    ("N", "N16 redirection and heredoc targets kept as words", GUARD, [('            skip = t  # the next word is a target, a heredoc delimiter or a here-string', '            pass', None)]),
    ("N", "N17 reftx HEAD not checked", GUARD, [('if ref != "HEAD" and not ref.startswith("refs/heads/"):', 'if not ref.startswith("refs/heads/"):', None)]),
    ("N", "N18 safety options before the other options", GUARD, [('cmd += list(pre) + SAFE_TAIL + list(args)', 'cmd += SAFE_TAIL + list(pre) + list(args)', None)]),
    # --- L: data mutants of the list
    ("L", "L1 *.test dropped", LIST, [('deny-email *.test\n', '', None)]),
    ("L", "L2 'your name' dropped", LIST, [('deny-name your name\n', '', None)]),
    ("L", "L3 *@example.com dropped", LIST, [('deny-email *@example.com\n', '', None)]),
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
        for g in "ARCONL":
            k = counts.get((g, "killed"), 0)
            t = sum(v for (gg, _), v in counts.items() if gg == g)
            print("group %s: %d/%d killed" % (g, k, t))
    finally:
        shutil.rmtree(root, ignore_errors=True)
    return failed


if __name__ == "__main__":
    sys.exit(main())
