#!/usr/bin/env bash
# tests/test_run_full_suite_mutations.sh -- paired section 1.1 mutations for the full-suite runner.
# Copies the runner (wrapper, engine, safe_rm helper) into a mktemp tree, applies ONE mutation at a
# time to the engine (an exact string replacement that must occur exactly once), and runs
# tests/test_run_full_suite.sh against the mutated copy (FSR_RUNNER). Each mutant MUST make the
# self-test fail; the unmutated copy MUST pass first (baseline), otherwise nothing is concluded.
# M1-M6 are the reviewer-authored mutants of review round 1 (rc 137 as PASS, resume ignores sha,
# TIMEOUT dropped from the failing set, exit-0 SKIP word undetected, --rerun-nonpass ignored);
# R1-R6 are the reviewer-authored mutants of review round 2 (resume ignores the runner hash, tree
# change not failing, census needle skipped, any dict accepted as a record, rm_tree containment off,
# R5 timer firing not recorded); X1-X9 are the reviewer-authored mutants of review round 3 (any verdict
# string accepted, window 8->2, KNOWN without the log sha256 check, untracked content not hashed, pgid<=1
# refusal dropped); V*, E*, S*, K*, T*, C* guard the round-4 parser, excluded audit, status consumption,
# PASS-FULL-WITH-KNOWN, topology preflight and census additions; O2 O5 O7 O9 are the reviewer-authored
# mutants of review round 4 that survived; D*, S5-S8, Y*, W* guard the round-5 fixes (drift / dirty tree /
# identity, status read but not decided, crash words / CR residue / TAP TODO, operator roster + chained
# acceptance lines); I1-I3 L1 L2 Z4 Z7 guard the round-6 fixes of review r5 (identity verified before
# every unit and at the end, symlinked roster / lock refused, and the reviewer's surviving M4 / M7 pinned:
# dirty tree + KNOWN is exit 10, a failing git status reads dirty=unknown); G1-G4 guard the WIT-C02 per-unit
# fingerprint of the generated command sets (ownership wave 2 review r2: gen field, inode, mtime, after-unit check;
# RMb = the reviewer's mutant of review r2, the vendored constitution/ prefix; I1/I2 re-pinned by section 39 in
# round 3; re-anchored in CON-030 round 5 to the structured QuickIdent.gen field); M7+ are the author's own; M30a-M30n guard CON-030 (submodule paths read whole: the
# sub_paths / topology parser, the known-path set from `git ls-files -s -z`, the newline-joined quick identity; they
# are unrelated to the lock mutant M30, the ids are selected by exact token) and RA RB RF are the reviewer-authored
# mutants of CON-030 review r1 (section 11.4.276(D)). CON-030 round 3 (review r2, structural round): the quick
# identity became a structure (QuickIdent), so M30b (identity fields joined by a space), M30m (partition instead of
# rpartition of `<path>=<value>`) and M30n (`?` searched in the whole text) are removed with the text they mutated;
# G3D (the round-2 dict check, whose root `status` key a submodule `status` overwrote) and G3R (unknown checked on
# the root only) take their place; M32 X4 X5 M30a M30i M30l RB are re-anchored to the round-3 code with the same
# change; RV1-RV8 are the reviewer-authored mutants of review r2 (RV3 RV7 RV8 re-anchored to the structural code:
# unknown never detected, a path label without repr(), unknown-at-both-ends not reported); Q1-Q13 guard the class
# members fixed in round 3 (the `?` Go-module marker, unframed tree hash, `#` and non-UTF-8 census names, CR-safe
# table readers, the newline-path and doubly-named gaps, bytes symlink targets, the old `<absent>` marker, path
# display and surrogateescape decoding). CON-030 round 4 (review r3, structural round again): Q5 Q5k Q5x Q5c are
# re-anchored to the ONE governance reader gov_lines (universal-newline split, refusal dropped, read_roster reading
# its file by itself with splitlines() = the H2 mutant, CRLF tolerance dropped); M2 is re-anchored to the structured
# key; H1a-H1d guard the structured unit key (joined id compared again = the H1 mutant, the display and key
# refusals of plan(), args dropped from the key); H2a H2b the reader (manifest read with splitlines(), C1 and the
# Unicode separators dropped from the class); H3a-H3d the output escaping (raw stdout = the H3 mutant, raw
# summary.txt, CR names listed again, the escape itself dropped); RW1-RW6 are the reviewer-authored mutants of
# review r3, adopted verbatim (RW6 re-anchored: the joined uid it mutated is display-only now, so it drops the
# args from the structured key instead). F47a-F47c guard CON-047 F047-1/F047-2
# (`+tracked` accepts a foreign tracked token; a closed item read as open; an empty DB read as clean). A mutant counts as KILLED only when the self-test
# exits non-zero AND prints at least one `FAIL ` check line (a crash with no failing check is not a
# kill). Usage: bash tests/test_run_full_suite_mutations.sh [MUTANT_ID...]
# CON-030 round 7 (review r6): RV6a RV6b RV6f are the reviewer-authored mutants of review r6. RV6b is verbatim;
# RV6a and RV6f are ADAPTED, not verbatim (correction of the round-7 commit message eef7a3a3, review r7 H5): their
# r6 anchors (marker_lead, startswith((GUIDE_BEGIN, GUIDE_END))) no longer exist, so each row re-expresses the same
# change on the round-7 code (Cf narrowed to U+200B/U+FEFF; the end near-marker read only when exactly equal).
# R7a-R7f are the author's own for the round-7 class rule. CON-030 round 8 (review r7 H1): RV7c is the reviewer-
# authored mutant of review r7, adopted verbatim (marker_ignorable ignores the last DEFAULT_IGNORABLE range,
# E0000-E0FFF, while the table constant is unchanged); it survived round 7 and is killed by section 2e of the
# self-test (marker_ignorable compared with an oracle on every code point).
# CON-030 round 6 (review r5, structural round for the guide-marker class): MX3 MX4 MX7 MX10 MX5 are the reviewer-
# authored mutants of review r5, adopted verbatim (MX7 and MX10 survived round 5 and are killed by the guide matrix
# cases block:end_only and block:extra_after / extra_before; MX5 by the F8 unit probe); N6a-N6d are the author's own
# for the round-6 code (the U+200B/U+FEFF part of the near-marker lead, a near-marker read as `in` instead of a
# prefix, the symlink refusal, the kept file mode). Reasoned EQUIVALENT, not a row: the reviewer's MX2 (verify asks
# plan() in the default mode only). In full mode every unit has args (), so two units share a key only when the
# manifest repeats a path, and read_manifest refuses a repeated path before plan() runs ("duplicate path", rc 3,
# measured by the reviewer and by the r6 duplicate-path check of the self-test); the full-mode plan() call can
# therefore refuse nothing the default-mode call and read_manifest have not already refused.
# CON-030 round 5 (review r4, R_max passed by operator decision): RX1-RX8 are the reviewer-authored mutants of
# review r4, adopted verbatim (RX1 RX2 RX5 RX6 survived round 4; RX8 re-anchored to the decode-first esc_out, H3d
# likewise); GU GN GC guard the merged generated-set fingerprint (unreadable entry kept unknown, file-system bytes
# for names, the content record); K1a-K1e the whole-line census markers and the byte-exact guide rewrite; K2n the
# failing --sync-guide; K12m the refused --generate-manifest; K9m plan() asked by --verify-manifest. Reasoned
# EQUIVALENT, not in the table: K2m (drop the re-check after the rewrite: guide_check(fix=True) already returns
# every problem it cannot fix, and a rewrite always produces the current block).
# L3 guards CON-235 (--accept-excluded-change refuses a symlinked lock).
# A MUTANTS table whose ids are not unique is refused with exit 2 before anything runs (CON-236;
# guarded by tests/test_run_full_suite_mutations_table.sh).
# Removed with the round-3 parser they targeted (round 4 replaced the parser, section 11.4.276(E)):
#   M5 M8 M9b M23 M36 (their anchors no longer exist; V1-V11 take their place).
# Removed as EQUIVALENT (measured surviving in round 3, reasoned equivalent, not claimed killed):
#   M13 drop the `*_test.sh` name pattern: the broader rule (a .sh whose name contains `test`)
#       still lists every such file.
#   (round 5, not added) drop the recursive `submodule foreach` status in tree_ident: the root
#       `git status --ignore-submodules=none` already reports a dirty submodule as ` M <path>`
#       (measured 2026-11-04), so the foreach only adds detail; reasoned equivalent for detection.
# Exit 0 = baseline passes and every selected mutant is killed.
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
W=$(mktemp -d "${TMPDIR:-/tmp}/rfs_mut.XXXXXX") || exit 2
: "${W:?}"
. "$HERE/scripts/lib/safe_rm.sh" || exit 2
trap 'TMPDIR="$(dirname "$W")" safe_rm_rf "${W:?}" >/dev/null 2>&1' EXIT

# id <TAB> old <TAB> new   (python string escapes \n \t are decoded)
MUTANTS=$(cat <<'EOF'
M1	        return "ERROR", f"rc_{rc}_without_runner_timeout", "exit-code", None	        return "PASS", "", "exit-code", None
M2	        rec_key(o) == u["key"]\n        and o["sha"] == sha	        rec_key(o) == u["key"]
M3	BAD = ("FAIL", "TIMEOUT", "ERROR")	BAD = ("FAIL", "ERROR")
M6	if prior and not (rerun and prior[-1]["verdict"] != "PASS"):	if prior and not (rerun and True):
M7	        and o["tree"] == tree\n        and o["runner_hash"] == rhash	        and o["runner_hash"] == rhash
M10	        if p != path:	        if p not in path:
M11	    env = {k: os.environ[k] for k in ENV_BASE + ENV_WORK if k in os.environ}	    env = dict(os.environ)
M12	    leaked = reap_token(token)	    leaked = 0
M14	    for f in sorted(set(by) - want):	    for f in []:
M15	                    add(\n                        path,\n                        "-",\n                        [],\n                        tier,\n                        False,\n                        f"heavy_excluded (member of {cover})",\n                    )	                    add(path, "bash", [], tier, True)
M16	[] if heavy_mode else ["--quick"]	[]
M17	        run = heavy_mode or not eff_heavy(r)\n        add(path, runner, [], tier, run,	        run = True\n        add(path, runner, [], tier, run,
M18	        return 4\n    if cats	        return 0\n    if cats
M19	        return 5\n    topo_gaps = bool(cats["SKIP"])	        return 0\n    topo_gaps = bool(cats["SKIP"])
M20	        return "ERROR", f"killed_by_signal_{-rc}", "exit-code", None	        return "TIMEOUT", f"killed_by_signal_{-rc}", "exit-code", None
M21	            raise Fatal(2, "--out %s is inside the repository root; suites	            pass  # raise Fatal(2, "--out %s is inside the repository root; suites
M22	if not re.match(r"^[1-9][0-9]{0,5}$", v):	if not re.match(r"^[0-9]{1,6}$", v):
M24	            if needle in env.split(b"\\0"):	            if False:
M25	        if HEAVY_NAME.search(b) and tier != "heavy" and not o:	        if False:
M26	                if r[3] == "default" and r[0] not in q:	                if False:
M27	        if sig.startswith("reason:"):\n            code = sig[len("reason:"):]\n            need_tracked = code.endswith("+tracked")\n            if need_tracked:\n                code = code[:-len("+tracked")]\n            if reason != code:\n                continue\n            if need_tracked:\n                ids = set(TRACKED_RE.findall(logtext))\n                if ids != {tid}:\n                    continue\n            return tid\n        elif sig in logtext:	        if True:
M28	        return 6\n	        return 0\n
M29	        if overflow and not timed_out:	        if False:
M30	        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)	        pass
M31	            if o["seq"] != n or o["prev"] != want_prev:	            if False:
M32	        hrec(h, b"D", file_digest(os.path.join(os.fsencode(root), f)))\n    return h.hexdigest()	        pass\n    return h.hexdigest()
M33	"git status --porcelain=v1 -z --untracked-files=all; git diff HEAD	"true; git status --porcelain=v1 -z --untracked-files=all >/dev/null; git diff HEAD >/dev/null
M34	        flip = len({r["verdict"] for r in mine}) > 1	        flip = False
M35	        if o["log"] in logs:	        if False:
J1	    if fin is False:\n        return "ERROR", "unparsed_fail_signal", "summary", None	    if False:\n        pass
J2	and not any(_CRASH_I.search(e) or _CRASH_K.search(e) or _CRASH_T.search(e) for e in win[:-1])	and True
J4	        return int(m.group(1)) > 0 and int(m.group(2)) > 0	        return True
J5	    if _FINAL_BAD.search(line) or _FINAL_TAIL_BAD.search(line):\n        return False	    if False:\n        return False
J6	|broken|blind"	|broken"
J7	    if fin and not rw and not any(	    if fin and not any(
J8	    fin = final_success(win[-1]) if win else None	    fin = final_success(win[0]) if win else None
J10	    if _FINAL_BAD.search(line) or _FINAL_TAIL_BAD.search(line):	    if _FINAL_BAD.search(line):
J11	        if km.group(1) != km.group(2) or int(km.group(1)) == 0:	        if False:
J12	 or _CRASH_K.search(e) or _CRASH_T.search(e) for e in win[:-1])	 or _CRASH_K.search(e) for e in win[:-1])
J13	        return m.group(1) == m.group(2) and int(m.group(1)) > 0\n    m = _FINAL_SUBSUITE	        return int(m.group(1)) > 0\n    m = _FINAL_SUBSUITE
J14	RESULT: caught\\b|(?:	(?:
J15	stale 0 \\(control exit 0, renderer	stale 0 \\(control exit [0-9]+, renderer
J16	renderer control exit 0\\)$",	renderer control exit 0\\)",
J17	needle-absent [0-9]+ \\(every one ported: yes\\); "\n    r"stale 0 \\(control exit 0, renderer control exit 0\\)$",\n    re.ASCII,\n)	needle-absent \\d+ \\(every one ported: yes\\); "\n    r"stale 0 \\(control exit 0, renderer control exit 0\\)$",\n)
J18	    if win and final_success(win[-1]) and _FINAL_CAUGHT.match(win[-1].strip()) and any(	    if False and any(
J19	(?:SURVIVED|STALE|TIMEOUT)(?![\\w-])	(?:STALE|TIMEOUT)(?![\\w-])
J20	(?:SURVIVED|STALE|TIMEOUT)(?![\\w-])	(?:SURVIVED|TIMEOUT)(?![\\w-])
J21	(?:SURVIVED|STALE|TIMEOUT)(?![\\w-])	(?:SURVIVED|STALE)(?![\\w-])
J22	|^repository files unchanged by the run: NO(?![\\w-])"	|^repository files unchanged by the run: XX(?![\\w-])"
J30	    if win and final_success(win[-1]) and _FINAL_CAUGHT.match(win[-1].strip()) and any(	    if not sums and win and final_success(win[-1]) and _FINAL_CAUGHT.match(win[-1].strip()) and any(
J31	_CAUGHT_WIN_BAD.match(e.strip()) for e in win[:-1]\n    ):	_CAUGHT_WIN_BAD.match(e) for e in win[:-1]\n    ):
J32	^mutant\\s+\\S+\\s+\\S+\\s+(?:SURVIVED	^mutant\\s+.*(?:SURVIVED
J23	|^RESULT: caught [0-9]+ of [0-9]+",	|^RESULT: XX [0-9]+ of [0-9]+",
R1	 and o["runner_hash"] == rhash	
R2	    if tree_end != tree:\n        out(f"RESULT: FAIL (repository tree changed during the run; {tail})")	    if False:\n        out(f"RESULT: FAIL (repository tree changed during the run; {tail})")
R3	    census_needle(scratch)\n	    pass\n
R4	    if not isinstance(o, dict) or o.get("schema") != SCHEMA:\n        return False\n	    if not isinstance(o, dict):\n        return False\n    return True\n
R5	                    timed_out, term_at = True, now	                    term_at = now
R6	    if not real.startswith(sreal + os.sep) or not os.path.basename(real).startswith(\n        "fsr_"\n    ):	    if False:
X1	    return o["verdict"] in VERDICTS	    return True
X3	WIN = 12	WIN = 2
X4	            if body is not None and hashlib.sha256(body).hexdigest() == o["log_sha256"]:	            if True:
X5	        hrec(h, b"U", f)\n        hrec(h, b"D", file_digest(os.path.join(os.fsencode(root), f)))	        hrec(h, b"U", f)
X9	    if not isinstance(pgid, int) or pgid <= 1 or pgid == os.getpgrp():	    if not isinstance(pgid, int):
V1	        entry = CTRL.sub("", ESC.sub("", entry)).rstrip()	        entry = entry.rstrip()
V2	        if "\\r" in entry:\n            over, entry = entry.rsplit("\\r", 1)	        if False:\n            pass
V3	    if any(k == "tapfail" for k, _ in cls):\n        return "FAIL", "tap_not_ok", "summary", None	    if False:\n        pass
V4	    if any(k == "headfail" for k, _ in cls):\n        return "FAIL", "summary_word_FAIL", "summary", None	    if False:\n        pass
V5	        if any(v == "FAIL" for _i, _inf, (v, _r) in sums[:-1]):	        if False:
V6	        if any(i > li or i in rw for i in fails):	        if False:
V7	    if fails:\n        return "ERROR", "unparsed_fail_signal", "summary", None	    if False:\n        pass
V8	    if (\n        (p or 0) == 0\n        and (t is None or t == 0 or (s or 0) >= (t or 0))\n        and skipish\n        and "p" not in st\n    ):	    if False:
V9	    if left:\n        return None	    if False:\n        return None
V10	            if not BOUNDFAIL.search(bare):\n                return "other", None	            if True:\n                return "other", None
V11	        li, linfo, (lv, lr) = sums[-1]	        li, linfo, (lv, lr) = sums[0]
E1	    if added or removed or changed:	    if False:
E2	        if ex:\n            return [\n                f"excluded set ({len(ex)} row(s)) is not accepted	        if False:\n            return [\n                f"excluded set ({len(ex)} row(s)) is not accepted
E3	                if m.group(1) not in EXCL_CATS:	                if False:
E4	                if (name_test(b) or GO_PATTERN.match(b)) and not o:	                if False:
E5	        summ.append(f"EXCLUDED  {p_}  ({note})")	        pass
S1	        if table is self.invoked and not self.consumed:	        if False:
S2	            elif path in alone:	            elif False:
S3	    return lit_text(cmds[0][1][0]) in ABSORB	    return False
S4	                    c = self.errexit or _reads_status(nxt)	                    c = _reads_status(nxt)
K1	        return 7	        return 0
T1	    if gaps and not allow_topo:	    if False:
T2	        if flag == "-":	        if False:
T3	        return 8	        return 0
C1	        if JS_EXT.search(b):\n            scripts[f] = "js"\n            continue	        if False:\n            pass
C2	                elif u["runner"] in ("node", "bats") and shutil.which(u["runner"], path=unit_env_path()) is None:	                elif False:
C3	    return "." not in b and (in_tdir or TEST_KEYWORD.search(b) is not None)	    return "." not in b and in_tdir
O2	    if "f" in st or info["c_fail"]:	    if "f" in st:
O5	    if last is None or last != excl_set_hash(sorted((p_, h) for p_, h in body.items())):	    if last is None:
O7	        if kid and not flip:\n            known_n += 1	        if kid:\n            known_n += 1
O9	    if p.returncode != 0:\n        msg = p.stderr	    if False:\n        msg = p.stderr
D1	        if flag == "+":	        if False:
D2	    if dirty:\n        out(\n            f"RESULT: PARTIAL-DIRTY-TREE	    if False:\n        out(\n            f"RESULT: PARTIAL-DIRTY-TREE
D3	    elif dirty:\n        h = hashlib.sha256	    elif False:\n        h = hashlib.sha256
D4	{len(ex)} excluded (listed in summary.txt); {ident}"	{len(ex)} excluded (listed in summary.txt); "
S5	        if neg and cons != "cond":	        if False:
S6	                False\n                if all(_trivial(b) for _c, b in c[1]) and _trivial(c[2])	                "cond"\n                if all(_trivial(b) for _c, b in c[1]) and _trivial(c[2])
S7	                    if (\n                        c is True\n                        and not self.errexit\n                        and not _status_decides(items, i + 1)\n                    ):	                    if False:
S8	                    c = "all" if _status_decides(items, i + 1) else self.errexit	                    c = "all"
Y1	FAILTOK = _AnyRe(_FAILWORD, _CRASH_I, _CRASH_K)	FAILTOK = _AnyRe(_FAILWORD)
Y2	    rw = {i - off for i in resid if i >= off}	    rw = set()
Y3	    if TAPTODO.match(line.strip()):\n        return "other", None	    if False:\n        return "other", None
W1	    if prob or who not in ids:\n        raise Fatal(	    if False:\n        raise Fatal(
W2	    if who not in ids:\n        return f"excluded set last accepted by {who!r}, who	    if False:\n        return f"excluded set last accepted by {who!r}, who
W3	    if t.returncode != 0 or d.returncode != 0:	    if False:
W4	        if ch != acc_chain(prev, ts, who, seth, rows):	        if False:
W5	    if excl_who:\n        out(f"RESULT: PARTIAL-EXCLUSIONS-UNACCEPTED	    if False:\n        out(f"RESULT: PARTIAL-EXCLUSIONS-UNACCEPTED
I1	            if q == qc0 and not ident_unknown(q):\n                return True	            if True:\n                return True
I2	    if not id_changed:\n        qid = quick_ident(root, subs0)	    if False:\n        qid = quick_ident(root, subs0)
I3	    if id_changed:\n        out(\n            "RESULT: FAIL ({}identity changed during the run	    if False:\n        out(\n            "RESULT: FAIL ({}identity changed during the run
L1	    if os.path.islink(path):\n        return (\n            set(),\n            f"operator roster {path} is a symlink	    if False:\n        return (\n            set(),\n            f"operator roster {path} is a symlink
L2	    if os.path.islink(lock_path):\n        return [\n            f"{lock_path} is a symlink (its edits would leave no trace in git history); commit it	    if False:\n        return [\n            f"{lock_path} is a symlink (its edits would leave no trace in git history); commit it
L3	    if os.path.islink(lock_path):\n        # CON-235	    if False:\n        # CON-235
Z4	    if dirty:\n        out(\n            f"RESULT: PARTIAL-DIRTY-TREE	    if dirty and not known_n:\n        out(\n            f"RESULT: PARTIAL-DIRTY-TREE
Z7	        dirty.append(\n            f"git status failed (rc {st.returncode} / {fe.returncode}): the tree state is unknown"\n        )	        pass
M30a	        parsed = parse_sub_status(line, known)\n        if parsed is not None and parsed[0] != "-" and parsed[2] not in out_:\n            out_.append(parsed[2])	        f = line[1:].split()\n        if line[:1] != "-" and len(f) >= 2:\n            out_.append(f[1])
M30c	        flag, sha, path = parsed\n	        flag, rest = line[0], line[1:].split()\n        sha, path = rest[0], rest[1]\n
M30d	                f"[ (<describe>)]): {line!r}"\n            )\n            continue	                f"[ (<describe>)]): {line!r}"\n            )\n            gaps.pop()\n            continue
M30e	            if d and " " not in d and rest[:i] in known:	            if d and " " not in d and "(" not in d and ")" not in d and rest[:i] in known:
M30f	        if rest in known:\n            cands.add	        if True:\n            cands.add
M30g	    return cands.pop() if len(cands) == 1 else None	    return cands.pop() if cands else None
M30h	        if flag in (" ", "+") and i >= 0	        if i >= 0
M30i	    return [entry for entry in os.fsdecode(stdout).split("\\n") if entry]	    return [entry for entry in os.fsdecode(stdout).splitlines() if entry]
M30j	                    todo.append(full)	                    pass
M30k	            "--null",\n            "--get-regexp",	            "--get-regexp",
M30l	    for rec in os.fsdecode(git(root, "ls-files", "-s", "-z", binary=True)).split("\\0"):	    for rec in git(root, "ls-files", "-s").split("\\n"):
RA	    for w in (40, 64):	    for w in (40,):
RB	        if parsed is not None and parsed[0] != "-" and parsed[2] not in out_:\n            out_.append(parsed[2])	        if parsed is not None and parsed[2] not in out_:\n            out_.append(parsed[2])
RF	            out_.append(parsed[2])	            out_.append(parsed[2].strip())
G3D	    return q.status is None or any(v is None for _p, v in q.heads)	    return None in dict([(p or ".", v) for p, v in q.heads] + [("status", q.status)]).values()
G3R	    return q.status is None or any(v is None for _p, v in q.heads)	    return q.status is None or q.heads[0][1] is None
RV1	        if flag in (" ", "+") and i >= 0 and rest.endswith(")"):	        if flag in (" ", "+") and i >= 0:
RV2	            if d and " " not in d and rest[:i] in known:	            if " " not in d and rest[:i] in known:
RV3	    return q.status is None or any(v is None for _p, v in q.heads)	    return False
RV4	                if os.path.lexists(os.path.join(root, full, ".git")):	                if True:
RV5	        i = rest.rfind(" (")	        i = rest.find(" (")
RV6	        if nl and val.rstrip("/"):\n            paths.append(val.rstrip("/"))	        if nl and val.rstrip("/"):\n            paths.append(val.strip().rstrip("/"))
RV7	    return "root HEAD" if field[1] is None else f"submodule {field[1]!r}"	    return "root HEAD" if field[1] is None else f"submodule {field[1]}"
RV8	        if va != vb or vb is None	        if va != vb
Q1	        {mm for mm in (go_module(root, g) for g in gofiles) if mm is not None}	        {mm for mm in (go_module(root, g) for g in gofiles) if mm is not None and not mm.startswith("?")}
Q2	        h.update(tag + b"%d:" % len(data))	        h.update(tag)
Q3	        if f.startswith("#"):	        if False:
Q4	        if f != os.fsencode(f).decode("utf-8", "replace"):	        if False:
Q5	    for n, line in enumerate(text.split("\\n"), 1):	    for n, line in enumerate(text.splitlines(), 1):
Q5k	        if mm:\n            raise GovLineError(path, n, mm.group(0))	        if False:\n            raise GovLineError(path, n, mm.group(0))
Q5x	    try:\n        lines = gov_lines(path)\n    except GovLineError as e:\n        # review r3 H2	    try:\n        lines = list(enumerate(open(path, errors="replace").read().splitlines(), 1))\n    except GovLineError as e:\n        # review r3 H2
Q5c	        line = line.removesuffix("\\r")	        pass
Q6	    for path in sorted(x for x in known if "\\n" in x):	    for path in []:
Q7	        if path in seen:	        if False:
Q8	            return b"L" + os.readlink(p)	            return b"L" + os.readlink(os.fsdecode(p)).encode()
Q9	        return None\n\n\ndef hrec	        return b"<absent>"\n\n\ndef hrec
Q10	    return os.fsencode(path).decode("utf-8", "backslashreplace")	    return path
Q11	        for rec in os.fsdecode(p.stdout).split("\\0"):\n            meta, tab, path = rec.partition("\\t")\n            if not tab or not meta.startswith("160000 "):	        for rec in p.stdout.decode(errors="replace").split("\\0"):\n            meta, tab, path = rec.partition("\\t")\n            if not tab or not meta.startswith("160000 "):
Q12	    raw = os.fsdecode(\n        git(root, "ls-files", "-co", "--exclude-standard", "-z", binary=True)\n    )	    raw = git(root, "ls-files", "-co", "--exclude-standard", "-z", binary=True).decode(errors="replace")
Q13	        if parsed is not None and parsed[0] != "-" and parsed[2] not in out_:	        if parsed is not None and parsed[0] != "-":
H1a	        rec_key(o) == u["key"]\n        and o["sha"] == sha	        o["unit"] == u["id"]\n        and o["sha"] == sha
H1b	        if u["id"] in ids:	        if False:
H1c	        if u["key"] in keys:	        if False:
H1d	                "key": (path, tuple(args)),	                "key": (path, ()),
H2a	        lines = gov_lines(path)\n    except GovLineError as e:\n        raise Fatal(3, f"manifest: {e}")	        lines = list(enumerate(open(path).read().splitlines(), 1))\n    except GovLineError as e:\n        raise Fatal(3, f"manifest: {e}")
H2b	LINE_BREAKERS = re.compile("[\\x00-\\x08\\x0a-\\x1f\\x7f-\\x9f\\u2028\\u2029]")	LINE_BREAKERS = re.compile("[\\x00-\\x08\\x0a-\\x1f\\x7f]")
H3a	    sys.stdout.write(esc_out(msg) + "\\n")	    sys.stdout.write(msg + "\\n")
H3b	        fh.write("".join(esc_out(entry) + "\\n" for entry in summ))	        fh.write("".join(entry + "\\n" for entry in summ))
H3c	        bad = LINE_BREAKERS.search(f) or ("\\t" if "\\t" in f else None)	        bad = re.search("[\\n\\t]", f)
H3d	    return LINE_BREAKERS.sub(one, s)	    return s
RW1	    return q.status is None or any(v is None for _p, v in q.heads)	    return any(v is None for _p, v in q.heads)
RW2	    status = hashlib.sha256(st.stdout).hexdigest()[:16] if st.returncode == 0 else None\n    return QuickIdent(tuple(heads), status, gen_fingerprint(root))	    status = "s"\n    return QuickIdent(tuple(heads), status, gen_fingerprint(root))
RW3	    status = hashlib.sha256(st.stdout).hexdigest()[:16] if st.returncode == 0 else None\n    return QuickIdent(tuple(heads), status, gen_fingerprint(root))	    status = hashlib.sha256(st.stdout).hexdigest()[:16] \n    return QuickIdent(tuple(heads), status, gen_fingerprint(root))
RW4	        h.update(tag + b"-;")	        h.update(tag + b"0:")
RW5	        if path in seen:	        if path in seen and flag == " ":
RW6	        rec_key(o) == u["key"]	        rec_key(o)[0] == u["key"][0]
G1	    return QuickIdent(tuple(heads), status, gen_fingerprint(root))	    return QuickIdent(tuple(heads), status, "g")
G2	                hrec(h, b"i", b"%d" % st.st_ino)	                hrec(h, b"i", b"%d" % 0)
G3	                hrec(h, b"m", b"%d" % st.st_mtime_ns)	                hrec(h, b"m", b"%d" % 0)
G4	            if qid != qid0 or ident_unknown(qid):  # review r4 K5	            if False:  # review r4 K5
RMb	    for pre in ("", "constitution"):	    for pre in ("",):
F47a	            if ids != {tid}:	            if tid not in ids:
F47b	        elif r[1] != "Issues":	        elif False:
F47c	    if not total:	    if False:
F47d	        if r is None:\n            stale += 1	        if r is None:\n            pass
F47e	        elif r[1] != "Issues":	        elif r[1] == "Fixed":
RX1	    sys.stderr.write(esc_out(msg) + "\\n")	    sys.stderr.write(msg + "\\n")
RX2	    except GovLineError as e:\n        return str(e)	    except GovLineError as e:\n        return None
RX3	        return set(), f"operator roster {e}"	        return set(), None
RX4	        uid = path + ("" if not args else " " + " ".join(args))	        uid = path
RX5	    for entry in summ:\n        out(entry)	    out("\\n".join(summ))
RX6	        bad = LINE_BREAKERS.search(f) or ("\\t" if "\\t" in f else None)	        bad = re.search("[\\x00-\\x1f\\x7f]", f) or ("\\t" if "\\t" in f else None)
RX7	        rec_key(o) == u["key"]	        (rec_key(o) == u["key"] or o["unit"] == u["id"])
RX8	        s = s.encode("utf-8", "surrogateescape").decode("utf-8", "backslashreplace")	        pass
GU	                except OSError:\n                    return None\n                hrec(	                except OSError:\n                    continue\n                hrec(
GN	                    h, b"p", os.fsencode(os.path.relpath(p, root))	                    h, b"p", os.path.relpath(p, root).encode()
GC	                hrec(h, b"c", dig)	                hrec(h, b"c", b"")
K1a	    begins = [n for n, entry in lines if entry == GUIDE_BEGIN]	    begins = [n for n, entry in lines if GUIDE_BEGIN in entry]
K1b	    if near:	    if False:
K1c	    if len(begins) != 1 or len(ends) != 1 or ends[0] < begins[0]:	    if not begins or not ends:
K1d	    eol = b"\\r" if raw[a - 1].endswith(b"\\r") else b""	    eol = b""
K1e	    data = b"\\n".join(raw[:a] + 	    data = b"\\n".join([l.encode("utf-8") for n, l in lines if n <= a] + 
K2n	            return 3\n        lines, a, _b, _prob = guide_parse(root)	            return 0\n        lines, a, _b, _prob = guide_parse(root)
K12m	        if cprobs:\n	        if False:\n
K9m	    if verify_only and not probs:\n	    if False:\n
MX3	        if cprobs:\n	        if cprobs and write:\n
MX4	    if len(begins) != 1 or len(ends) != 1 or ends[0] < begins[0]:	    if len(begins) != 1 or len(ends) != 1:
MX7	    if not begins and not ends:\n        return lines, None, None, None	    if not begins:\n        return lines, None, None, None
MX10	    if [entry for n, entry in lines if a < n < b] == want:	    if [entry for n, entry in lines if a < n < b][:1] == want:
MX5	        s = s.encode("utf-8", "backslashreplace").decode("utf-8")\n    return LINE	        pass\n    return LINE
N6a	unicodedata.category(c) in ("Cf", "Zs")	unicodedata.category(c) in ("Zs",)
N6b	marker_norm(entry).startswith(GUIDE_MARK_NORM)	marker_norm(entry) in GUIDE_MARK_NORM
N6c	        if os.path.islink(gp):	        if False:
N6d	    os.chmod(tmp, mode)\n	    pass\n
RV6a	unicodedata.category(c) in ("Cf", "Zs")	unicodedata.category(c) == "Zs" or c in "\\u200b\\ufeff"
RV6b	    mode = stat.S_IMODE(os.lstat(p).st_mode)	    mode = 0o600
RV6f	        and marker_norm(entry).startswith(GUIDE_MARK_NORM)	        and (marker_norm(entry).startswith(GUIDE_MARK_NORM[0]) or entry.strip() == GUIDE_END)
R7a	        or any(lo <= o <= hi for lo, hi in DEFAULT_IGNORABLE)	        or False
R7c	        or c == "\\ufffd"\n	
R7d	    (0x034F, 0x034F),\n	
R7e	    return "".join(c for c in entry if not marker_ignorable(c))	    return entry.lstrip("".join(c for c in entry if marker_ignorable(c)))
R7f	        c.isspace()\n        or c == "\\ufffd"	        False\n        or c == "\\ufffd"
RV7c	        or any(lo <= o <= hi for lo, hi in DEFAULT_IGNORABLE)	        or any(lo <= o <= hi for lo, hi in DEFAULT_IGNORABLE[:-1])
UT1	                    if rest[1:2] == ["unittest"]:	                    if False:
UT2	        if base == "bwrap":	        if base == "bwrap-off":
UT3	            self.cwd = self.absp(chdir)	            pass
EOF
)

# CON-236: every mutant id occurs once; a repeated id is refused before the baseline or any mutant runs.
dup_ids=$(printf '%s\n' "$MUTANTS" | cut -f1 | grep -v '^$' | sort | uniq -d | tr '\n' ' ' | sed 's/ $//')
if [ -n "$dup_ids" ]; then echo "FAIL mutant table: duplicate mutant id(s): $dup_ids (each id must occur once; nothing was run)"; exit 2; fi

prep() { # $1 dir: fresh copy of the runner
  mkdir -p "$1/scripts/full_suite" "$1/scripts/lib"
  cp "$HERE/scripts/run_full_suite.sh" "$1/scripts/"
  cp "$HERE/scripts/full_suite/run_full_suite.py" "$1/scripts/full_suite/"
  cp "$HERE/scripts/lib/safe_rm.sh" "$HERE/scripts/lib/protected_paths.list" "$1/scripts/lib/"
}
selftest() { # $1 dir -> rc of the self-test against that copy
  FSR_RUNNER="$1/scripts/run_full_suite.sh" bash "$HERE/tests/test_run_full_suite.sh" >"$1.log" 2>&1
}

prep "$W/base"
if selftest "$W/base"; then echo "ok   baseline: unmutated copy passes the self-test"
else echo "FAIL baseline: unmutated copy fails ($(tail -1 "$W/base.log")); nothing concluded"; exit 1; fi

killed=0; survived=0; bad=0
while IFS=$'\t' read -r id old new; do
  [ -n "$id" ] || continue
  if [ $# -gt 0 ]; then case " $* " in *" $id "*) ;; *) continue;; esac; fi
  d="$W/$id"; prep "$d"
  if ! python3 -I - "$d/scripts/full_suite/run_full_suite.py" "$old" "$new" <<'PY'
import sys
p, old, new = sys.argv[1], sys.argv[2], sys.argv[3]
dec = lambda s: s.encode().decode("unicode_escape")
old, new = dec(old), dec(new)
s = open(p).read()
if s.count(old) != 1:
    sys.exit("mutation anchor occurs %d times" % s.count(old))
open(p, "w").write(s.replace(old, new))
PY
  then echo "BAD  $id: mutation not applicable"; bad=$((bad+1)); continue; fi
  if selftest "$d"; then echo "SURVIVED $id"; survived=$((survived+1))
  else
    nfail=$(grep -c '^FAIL ' "$d.log")
    if [ "$nfail" -gt 0 ]; then echo "killed $id ($nfail failing check(s))"; killed=$((killed+1))
    else echo "SURVIVED $id (self-test exited non-zero with no FAIL line: $(tail -1 "$d.log"))"; survived=$((survived+1)); fi
  fi
done <<< "$MUTANTS"
echo "SUMMARY mutants=$((killed+survived+bad)) killed=$killed survivors=$survived not_applicable=$bad"
[ "$survived" -eq 0 ] && [ "$bad" -eq 0 ]
