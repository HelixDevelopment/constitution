#!/usr/bin/env python3
"""scripts/review/mutation_plan.py -- enumerated mutation smoke set, runner and verdict record (WP-S9, tooling part only).

Purpose    Given the paths a change touches, ENUMERATE the paired mutation units that cover them,
           split them into a SMOKE set (units that fit the default per-unit timer) and a LONG set
           (units with a raised timer in config/full_suite_unit_timeouts.tsv), run the smoke set
           and write a verdict record. Nothing is sampled: every selected unit runs whole, every
           unit not run is listed with the reason.
Usage      mutation_plan.py plan  --repo R (--base REF [--head REF] | --changed-file F) [--manifest M] [--timeouts T]
           mutation_plan.py run   --plan FILE --repo R --out-dir D [--set smoke|long|all] [--unit-timeout S]
           mutation_plan.py check RECORD
Inputs     the repository checked out at the change head; config/full_suite_manifest.tsv and
           config/full_suite_unit_timeouts.tsv (or the --manifest / --timeouts overrides).
Outputs    plan: canonical JSON on stdout, bound to the code it was made for (resolved base and head
           commit ids, head tree id, dirty flag). run: D/record.json (written atomically after every unit,
           status "running" until the last unit ends) and D/NN.log per unit. check: a one-line verdict
           that prints the RECORDED coverage, unmapped and not_run counts and landing_claim.
Side effects  run executes the selected units with bash in the repository root; the units create
           and remove their own scratch. The runner writes only inside D. It removes an old D/record.json
           before every refusal the tool raises itself (plan, identity, option checks), so a refused rerun
           never leaves a stale record that check could pass; an option error rejected by argparse (bad --set,
           non-integer --unit-timeout) happens before the tool runs and KEEPS the old record (check of that
           old record is still correct for the run that wrote it). Every unit's process group (the group the
           runner started the unit in) is killed when the unit ends (PASS, FAIL or timeout) and on TERM/INT/HUP
           (record stays "running" -> check exit 4). A HUP that was inherited as IGNORED (the run was started under nohup
           or with trap '' HUP) is caught by a no-op handler: the run then survives a closing terminal and completes,
           and the units still see the default HUP (exec resets a caught signal; an ignored one would be inherited); TERM and INT
           are always handled. A descendant that leaves that group (setsid, or timeout(1)
           started in the background, which makes its own group) can survive: this is NOT a whole-tree kill.
           All git calls run with every GIT_* variable removed.
Dependencies  python3 (stdlib only), git (plan --base only), bash.
Related    docs/scripts/mutation_plan.md, docs/guides/mutation_smoke_set_guide.md.

Mapping rules (a changed path P gives a candidate unit; the candidate must exist as a file):
  M1 P is itself a mutation unit (a .sh whose name contains "mutation")  -> P
  M2 scripts/gates/<s>.sh                -> scripts/gates/<s>_mutation_test.sh
  M3 scripts/<area>/<s>.(py|sh)          -> tests/<area>/test_<s>_mutation.sh
  M4 tests/<area>/test_<s>.sh            -> tests/<area>/test_<s>_mutation.sh
  M5 <dir>/<s>.(py|sh)                   -> <dir>/test_<s>_mutation.sh
A path with no existing candidate is listed under "unmapped" (the record then claims partial
coverage, never full). A candidate without a manifest row is "unclassified": run refuses (BLIND).

Code identity: the plan carries code = {base, head, head_tree, dirty} (resolved commit ids). run refuses
(exit 2) when the plan itself was made on a dirty tree (code.dirty true), when HEAD is not the plan's head, the
HEAD tree differs, or the working tree is dirty. The same identity is re-checked after EVERY unit; a unit that
moved HEAD, changed the tree or dirtied it makes the record BLIND (exit 2) and stops the run. The record carries
and hashes the same code, so a verdict can only be read as "these units passed at THAT commit". The dirty test is
`git status --porcelain --untracked-files=normal`: it sees staged, modified and untracked files but NOT
gitignored files and NOT files marked assume-unchanged / skip-worktree (a unit that reads such a file can give a
result the commit does not determine). A unit that leaves an untracked file in the repository makes the run BLIND.

Hash scope: deterministic_sha256 covers schema, plan_sha256, code, set, results (path, verdict, rc),
not_run, unmapped, coverage, landing_claim, status and verdict. seconds and out_sha256 (the unit log hash)
are deliberately OUTSIDE it: they vary between identical runs. check re-derives coverage and the verdict
from the results and refuses anything inconsistent or edited (the hash is unkeyed, so a recomputed hash on
an edited record is caught by the re-derivation, not by the hash).

Reach gap (measured, see the guide): the rules map a source path to its unit; an entry-class mutation unit
no rule reaches from any source path is only selected when the unit file itself changes (M1). A changed
.sh file whose name contains "mutation" but which has no manifest entry row is "unclassified" and run
refuses the whole plan (BLIND) until it is classified.

Honest scope: a SMOKE verdict says the smoke units passed. It is never a landing decision, a
release decision, or a claim about the long units; the record carries landing_claim "none".

Exit codes  plan: 0 ok, 2 BLIND (unreadable or malformed input, git failure).
            run:  0 every selected unit PASS, 1 a unit FAILed or timed out, 2 BLIND (bad plan, plan
                  hash mismatch, stale head, dirty tree or plan, identity changed during a unit,
                  unclassified unit, bad option, unwritable out-dir), 3 nothing selected (never a pass),
                  129/130/143 interrupted (HUP/INT/TERM).
            check: 0 complete, consistent and all PASS, 1 complete with a failure, 2 BLIND (unreadable,
                  malformed, edited, inconsistent, unknown verdict, recorded BLIND), 3 recorded EMPTY
                  (nothing ran), 4 INCOMPLETE (runner never finished: overdue, never a pass).
            Any unexpected internal error is exit 2 BLIND, never a traceback with exit 1.
Known limit    A signal that arrives while the final record is being computed and written (after the last unit) is
            raised outside the interrupt handler: the run ends exit 2 (internal error) instead of 129/130/143. The
            record is never torn (atomic write): it is either the previous "running" record (check says INCOMPLETE) or
            the finished record, which check reads as written (a finished SMOKE-PASS record is a truthful record of a
            run that completed; only the runner's exit code differs). Fail closed, not tested (the window is a few
            milliseconds). The first save() IS inside the handler.
"""
import argparse, hashlib, json, os, re, signal, subprocess, sys, time

MANIFEST_REL = "config/full_suite_manifest.tsv"
TIMEOUTS_REL = "config/full_suite_unit_timeouts.tsv"
DEFAULT_UNIT_TIMEOUT = 900
SETS = ("smoke", "long", "all")
VERDICTS = ("SMOKE-PASS", "PASS", "FAIL", "BLIND", "EMPTY")
COVERAGES = ("partial", "all-listed-units")
SHA_RE = re.compile(r"[0-9a-f]{40}([0-9a-f]{24})?")


def die(msg, code=2):
    print("mutation_plan: " + msg, file=sys.stderr)
    sys.exit(code)


def canon(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=True)


def sha(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def git_env():
    """Environment for every git call and every unit: no GIT_* variable of the caller (a GIT_DIR that points
    at another repository must never redirect the tool's git calls or the units' own git use)."""
    return {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}


def git(repo, *args):
    try:
        r = subprocess.run(["git", "-C", repo] + list(args), capture_output=True, env=git_env(), start_new_session=True)
    except OSError as e:
        die("cannot run git: %s" % e)
    if r.returncode != 0:
        die("git %s failed: %s" % (args[0], r.stderr.decode("utf-8", "replace").strip() or "exit %d" % r.returncode))
    try:
        return r.stdout.decode("utf-8")
    except UnicodeDecodeError:
        die("git %s output is not UTF-8" % args[0])


def read_tsv(path, ncols_min):
    try:
        with open(path, encoding="utf-8") as f:
            lines = f.read().split("\n")
    except (OSError, UnicodeDecodeError) as e:
        die("cannot read %s: %s" % (path, e))
    rows = []
    for i, ln in enumerate(lines, 1):
        if not ln.strip() or ln.startswith("#"):
            continue
        cols = ln.split("\t")
        if len(cols) < ncols_min or not cols[0].strip():
            die("malformed row %s:%d (need >= %d tab-separated columns)" % (path, i, ncols_min))
        rows.append(cols)
    if not rows:
        die("no rows in %s (empty table is BLIND, not an empty answer)" % path)
    return rows


def load_tables(manifest, timeouts):
    mrows = read_tsv(manifest, 4)
    man = {}
    for c in mrows:
        if c[0] in man:
            die("duplicate manifest row for %s" % c[0])
        man[c[0]] = c
    trows = read_tsv(timeouts, 2)
    tmo = {}
    for c in trows:
        if c[0] in tmo:
            die("duplicate timeout row for %s" % c[0])
        if not re.fullmatch(r"[0-9]+", c[1]) or int(c[1]) <= 0:
            die("bad timeout seconds for %s: %r" % (c[0], c[1]))
        tmo[c[0]] = int(c[1])
    return man, tmo


def is_unit(p):
    b = os.path.basename(p)
    return b.endswith(".sh") and "mutation" in b


def candidates(p):
    d, b = os.path.split(p)
    m = re.fullmatch(r"(.+)\.(py|sh)", b)
    out = []
    if is_unit(p):
        out.append(p)  # M1
    if m:
        s = m.group(1)
        if d == "scripts/gates":
            out.append("scripts/gates/%s_mutation_test.sh" % s)  # M2
        pm = re.fullmatch(r"scripts/([^/]+)", d)
        if pm:
            out.append("tests/%s/test_%s_mutation.sh" % (pm.group(1), s))  # M3
        if d.startswith("tests/") and re.fullmatch(r"test_.+", s) and m.group(2) == "sh":
            out.append("%s/%s_mutation.sh" % (d, s))  # M4
        out.append("%s/test_%s_mutation.sh" % (d, s) if d else "test_%s_mutation.sh" % s)  # M5
    seen, res = set(), []
    for c in out:
        if c not in seen:
            seen.add(c)
            res.append(c)
    return res


def resolve(repo, ref):
    out = git(repo, "rev-parse", "--verify", "--quiet", ref + "^{commit}").strip()
    if not SHA_RE.fullmatch(out):
        die("cannot resolve ref %r to a commit" % ref)
    return out


def tree_dirty(repo):
    return bool(git(repo, "status", "--porcelain", "--untracked-files=normal").strip())


def code_shape_ok(code):
    return (isinstance(code, dict) and isinstance(code.get("head"), str) and bool(SHA_RE.fullmatch(code["head"]))
            and isinstance(code.get("head_tree"), str) and bool(SHA_RE.fullmatch(code["head_tree"]))
            and isinstance(code.get("dirty"), bool)
            and (code.get("base") is None or (isinstance(code["base"], str) and bool(SHA_RE.fullmatch(code["base"])))))


def identity_problem(repo, code):
    """None when HEAD, its tree and the clean flag still match the plan's code identity, else the reason."""
    cur = resolve(repo, "HEAD")
    if cur != code["head"]:
        return "HEAD %s is not the plan's head %s (stale plan or HEAD moved: make a new plan)" % (cur, code["head"])
    if git(repo, "rev-parse", "HEAD^{tree}").strip() != code["head_tree"]:
        return "HEAD tree differs from the plan's head tree"
    if tree_dirty(repo):
        return "working tree is dirty (the verdict could not be tied to a commit)"
    return None


def check_toplevel(repo):
    top = os.path.realpath(git(repo, "rev-parse", "--show-toplevel").strip())
    if top != repo:
        die("--repo %s is not the top level of its git work tree (%s)" % (repo, top))


def changed_paths(a, repo, base_sha, head_sha):
    if a.changed_file:
        try:
            with open(a.changed_file, encoding="utf-8") as f:
                ps = [x for x in f.read().split("\n") if x.strip()]
        except (OSError, UnicodeDecodeError) as e:
            die("cannot read %s: %s" % (a.changed_file, e))
    else:
        out = git(repo, "diff", "--name-only", "-z", "--no-renames", base_sha + "..." + head_sha)
        ps = [x for x in out.split("\0") if x]
    if not ps:
        die("no changed paths (an empty change set is BLIND, not an empty plan)")
    for x in ps:
        try:
            x.encode("utf-8")
        except UnicodeEncodeError:
            die("changed path is not valid UTF-8")
    return sorted(set(ps))


def cmd_plan(a):
    repo = os.path.realpath(a.repo)
    if not os.path.isdir(repo):
        die("repo is not a directory: %s" % a.repo)
    if not a.changed_file and not a.base:
        die("plan needs --base REF or --changed-file F")
    check_toplevel(repo)
    man, tmo = load_tables(a.manifest or os.path.join(repo, MANIFEST_REL),
                           a.timeouts or os.path.join(repo, TIMEOUTS_REL))
    if a.changed_file:
        base_sha, head_sha = None, resolve(repo, "HEAD")
    else:
        base_sha, head_sha = resolve(repo, a.base), resolve(repo, a.head)
    code = {"base": base_sha, "head": head_sha,
            "head_tree": git(repo, "rev-parse", head_sha + "^{tree}").strip(), "dirty": tree_dirty(repo)}
    units, unmapped, unclassified = {}, [], []
    for p in changed_paths(a, repo, base_sha, head_sha):
        hit = [c for c in candidates(p) if os.path.isfile(os.path.join(repo, c))]
        if not hit:
            unmapped.append(p)
            continue
        for c in hit:
            units.setdefault(c, []).append(p)
    smoke, long_ = [], []
    for u in sorted(units):
        row = man.get(u)
        if row is None or row[2] != "entry":
            unclassified.append(u)
            continue
        ent = {"path": u, "covers": sorted(set(units[u])), "tier": row[3]}
        if u in tmo:
            ent["timer_s"] = tmo[u]
            long_.append(ent)
        else:
            smoke.append(ent)
    body = {"schema": 1, "code": code, "smoke": smoke, "long": long_, "unmapped": sorted(unmapped),
            "unclassified": unclassified,
            "rules": "M1..M5 (see script header); smoke = no raised timer row; long = raised timer row"}
    body["plan_sha256"] = sha(canon(body))
    print(json.dumps(body, sort_keys=True, indent=1))
    return 0


def write_atomic(path, text):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)


def det_hash(rec):
    d = {"schema": rec["schema"], "plan_sha256": rec["plan_sha256"], "code": rec["code"], "set": rec["set"],
         "results": [{"path": r["path"], "verdict": r["verdict"], "rc": r["rc"]} for r in rec["results"]],
         "not_run": rec["not_run"], "unmapped": rec["unmapped"], "coverage": rec["coverage"],
         "landing_claim": rec["landing_claim"], "status": rec["status"], "verdict": rec["verdict"]}
    return sha(canon(d))


def safe_pgid(pid):
    """Section 11.4.263: a process-group signal is only ever sent to an integer pgid greater than 1."""
    return isinstance(pid, int) and not isinstance(pid, bool) and pid > 1


def kill_group(pid):
    if not safe_pgid(pid):
        return
    try:
        os.killpg(pid, signal.SIGKILL)
    except (ProcessLookupError, PermissionError):
        pass


class Interrupted(Exception):
    def __init__(self, code):
        Exception.__init__(self, code)
        self.code = code


def on_signal(signum, _frame):
    raise Interrupted(128 + signum)


def run_unit(repo, path, timeout, log):
    t0 = time.time()
    with open(log, "wb") as lf:
        p = subprocess.Popen(["bash", path], cwd=repo, stdout=lf, stderr=subprocess.STDOUT,
                             env=git_env(), start_new_session=True)
        try:
            try:
                rc = p.wait(timeout=timeout)
                verdict = "PASS" if rc == 0 else "FAIL"
            except subprocess.TimeoutExpired:
                kill_group(p.pid)
                p.wait()
                rc, verdict = -9, "TIMEOUT"
        finally:
            kill_group(p.pid)  # the unit's whole group, on every exit path (also after PASS, and on TERM/INT)
            if p.poll() is None:
                try:
                    p.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    pass
    with open(log, "rb") as lf:
        h = hashlib.sha256(lf.read()).hexdigest()
    return {"rc": rc, "verdict": verdict, "seconds": round(time.time() - t0, 2), "out_sha256": h}


def invalidate(out_dir):
    """Remove an old record BEFORE any refusal: a refused rerun must not leave a stale record behind."""
    for n in ("record.json", "record.json.tmp"):
        try:
            os.remove(os.path.join(out_dir, n))
        except FileNotFoundError:
            pass
        except OSError as e:
            die("cannot remove old %s: %s" % (n, e))


def valid_entries(plan, k):
    for e in plan[k]:
        if not isinstance(e, dict) or not isinstance(e.get("path"), str) or not e["path"]:
            die("plan field %s has a malformed entry" % k)
        if "timer_s" in e and (not isinstance(e["timer_s"], int) or isinstance(e["timer_s"], bool)
                               or e["timer_s"] <= 0):
            die("plan field %s has a bad timer_s" % k)


def cmd_run(a):
    repo = os.path.realpath(a.repo)
    invalidate(a.out_dir)
    try:
        with open(a.plan, encoding="utf-8") as f:
            plan = json.load(f)
    except (OSError, ValueError) as e:
        die("cannot read plan %s: %s" % (a.plan, e))
    if not isinstance(plan, dict) or "plan_sha256" not in plan:
        die("plan has no plan_sha256")
    body = {k: v for k, v in plan.items() if k != "plan_sha256"}
    try:
        good = sha(canon(body)) == plan["plan_sha256"]
    except (TypeError, ValueError):
        good = False
    if not good:
        die("plan hash mismatch (plan edited after it was made)")
    for k in ("smoke", "long", "unmapped", "unclassified"):
        if not isinstance(plan.get(k), list):
            die("plan field %s missing or not a list" % k)
    for k in ("unmapped", "unclassified"):
        if not all(isinstance(x, str) for x in plan[k]):
            die("plan field %s has a non-string entry" % k)
    valid_entries(plan, "smoke")
    valid_entries(plan, "long")
    code = plan.get("code")
    if not code_shape_ok(code):
        die("plan has no valid code identity (head, head_tree, dirty, base)")
    if code["dirty"]:
        die("plan was made on a dirty work tree (code.dirty is true): commit or discard, then make a new plan")
    if plan["unclassified"]:
        die("plan has unclassified units (no manifest entry row): %s" % ",".join(plan["unclassified"]))
    if a.unit_timeout <= 0:
        die("--unit-timeout must be positive")
    check_toplevel(repo)
    prob = identity_problem(repo, code)
    if prob:
        die(prob)
    sel = (plan["smoke"] if a.set == "smoke" else plan["long"] if a.set == "long"
           else plan["smoke"] + plan["long"])
    timers = {e["path"]: e.get("timer_s", 0) for e in plan["long"]}
    sel = [e["path"] for e in sel]
    not_run = []
    if a.set != "all":
        other = plan["long"] if a.set == "smoke" else plan["smoke"]
        not_run = [{"path": e["path"], "reason": "outside --set %s" % a.set} for e in other]
    try:
        os.makedirs(a.out_dir, exist_ok=True)
    except OSError as e:
        die("cannot create out-dir %s: %s" % (a.out_dir, e))
    recp = os.path.join(a.out_dir, "record.json")
    rec = {"schema": 1, "plan_sha256": plan["plan_sha256"], "code": code, "set": a.set, "status": "running",
           "verdict": "RUNNING", "landing_claim": "none", "results": [], "not_run": not_run,
           "unmapped": plan["unmapped"],
           "coverage": "partial" if (plan["unmapped"] or not_run) else "all-listed-units"}

    def save():
        rec["deterministic_sha256"] = det_hash(rec)
        try:
            write_atomic(recp, json.dumps(rec, sort_keys=True, indent=1) + "\n")
        except OSError as e:
            die("cannot write record: %s" % e)

    if not sel:
        rec["status"], rec["verdict"] = "complete", "EMPTY"
        save()
        print("EMPTY: no unit selected (never a pass)")
        return 3
    for sg in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        if sg == signal.SIGHUP and signal.getsignal(sg) == signal.SIG_IGN:
            # HUP inherited as ignored (nohup): the run must survive a closing terminal. A no-op handler (not SIG_IGN)
            # does that for the runner, and exec resets a caught signal to default, so the units see the default HUP
            # (an ignored disposition would be inherited by every unit through exec).
            signal.signal(sg, lambda *_: None)
            continue
        signal.signal(sg, on_signal)
    try:
        save()
        for i, u in enumerate(sel, 1):
            if not os.path.isfile(os.path.join(repo, u)):
                rec["status"], rec["verdict"] = "complete", "BLIND"
                save()
                die("planned unit missing from repo: %s" % u)
            timer = max(a.unit_timeout, timers.get(u, 0))
            r = run_unit(repo, u, timer, os.path.join(a.out_dir, "%02d.log" % i))
            r["path"] = u
            rec["results"].append(r)
            try:
                prob = identity_problem(repo, code)
            except SystemExit:
                prob = "identity re-check failed (git error)"
            if prob:  # a unit moved HEAD, changed the tree or dirtied it: the verdict is tied to no commit
                rec["status"], rec["verdict"] = "complete", "BLIND"
                save()
                die("after unit %s: %s" % (u, prob))
            save()
    except Interrupted as e:
        save()  # status stays "running": check reports INCOMPLETE (exit 4), never a pass
        print("INTERRUPTED (signal %d): record left INCOMPLETE" % (e.code - 128), file=sys.stderr)
        return e.code
    bad = [r for r in rec["results"] if r["verdict"] != "PASS"]
    rec["status"] = "complete"
    rec["verdict"] = "FAIL" if bad else ("SMOKE-PASS" if a.set == "smoke" else "PASS")
    save()
    print("%s: %d unit(s), %d failed; coverage %s; landing_claim none" %
          (rec["verdict"], len(rec["results"]), len(bad), rec["coverage"]))
    return 1 if bad else 0


def load_record(path):
    try:
        with open(path, encoding="utf-8") as f:
            rec = json.load(f)
    except (OSError, ValueError) as e:
        die("record unreadable or malformed: %s" % e)
    keys = ("schema", "plan_sha256", "code", "set", "results", "not_run", "unmapped", "coverage",
            "landing_claim", "status", "verdict", "deterministic_sha256")
    if not isinstance(rec, dict) or any(k not in rec for k in keys):
        die("record unreadable or malformed: missing field")
    ok = (isinstance(rec["code"], dict) and rec["set"] in SETS and isinstance(rec["results"], list)
          and isinstance(rec["not_run"], list) and isinstance(rec["unmapped"], list)
          and all(isinstance(x, str) for x in rec["unmapped"]) and isinstance(rec["status"], str)
          and isinstance(rec["verdict"], str) and isinstance(rec["coverage"], str)
          and isinstance(rec["landing_claim"], str) and isinstance(rec["plan_sha256"], str)
          and all(isinstance(r, dict) and isinstance(r.get("path"), str) and isinstance(r.get("verdict"), str)
                  and isinstance(r.get("rc"), int) and not isinstance(r.get("rc"), bool) for r in rec["results"])
          and all(isinstance(x, dict) for x in rec["not_run"]))
    if not ok:
        die("record unreadable or malformed: bad field type")
    return rec


def cmd_check(a):
    rec = load_record(a.record)
    try:
        h = det_hash(rec)
    except (KeyError, TypeError, ValueError) as e:
        die("record unreadable or malformed: %s" % e)
    if h != rec["deterministic_sha256"]:
        die("record hash mismatch (edited)")
    if rec["schema"] != 1 or isinstance(rec["schema"], bool):
        die("record schema %r unknown" % (rec["schema"],))
    if not re.fullmatch(r"[0-9a-f]{64}", rec["plan_sha256"]):
        die("record plan_sha256 is empty or malformed")
    if not code_shape_ok(rec["code"]) or rec["code"]["dirty"]:
        die("record has no valid, clean code identity (head, head_tree, dirty, base)")
    if rec["landing_claim"] != "none":
        die("record claims landing_claim %r (this tool only ever records none)" % rec["landing_claim"])
    derived = "partial" if (rec["unmapped"] or rec["not_run"]) else "all-listed-units"
    if rec["coverage"] not in COVERAGES or rec["coverage"] != derived:
        die("record coverage %r does not match its unmapped/not_run lists (derived %s)" % (rec["coverage"], derived))
    if rec["status"] not in ("running", "complete"):
        die("record status %r unknown" % rec["status"])
    info = "coverage=%s unmapped=%d not_run=%d landing_claim=%s head=%s" % (
        rec["coverage"], len(rec["unmapped"]), len(rec["not_run"]), rec["landing_claim"], rec["code"]["head"])
    if rec["status"] != "complete":
        print("INCOMPLETE: runner did not finish (overdue, never a pass) %s" % info)
        return 4
    v, res = rec["verdict"], rec["results"]
    if v not in VERDICTS:
        die("record verdict %r is not one of %s" % (v, ",".join(VERDICTS)))
    if v == "BLIND":
        print("BLIND %s" % info)
        return 2
    if v == "EMPTY":
        if res:
            die("record says EMPTY but has results")
        print("EMPTY %s" % info)
        return 3
    allpass = bool(res) and all(r["verdict"] == "PASS" and r["rc"] == 0 for r in res)
    if v == "FAIL":
        if not res or allpass:
            die("record says FAIL but no result failed")
        print("FAIL %s" % info)
        return 1
    if not allpass:
        die("record says %s but its results are empty or contain a non-PASS row" % v)
    if (v == "SMOKE-PASS") != (rec["set"] == "smoke"):
        die("record verdict %s does not match set %s" % (v, rec["set"]))
    print("%s %s" % (v, info))
    return 0


def main():
    ap = argparse.ArgumentParser(description=(__doc__ or "").split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("plan")
    p.add_argument("--repo", required=True)
    p.add_argument("--base")
    p.add_argument("--head", default="HEAD")
    p.add_argument("--changed-file")
    p.add_argument("--manifest")
    p.add_argument("--timeouts")
    r = sub.add_parser("run")
    r.add_argument("--plan", required=True)
    r.add_argument("--repo", required=True)
    r.add_argument("--out-dir", required=True)
    r.add_argument("--set", choices=SETS, default="smoke")
    r.add_argument("--unit-timeout", type=int, default=DEFAULT_UNIT_TIMEOUT)
    c = sub.add_parser("check")
    c.add_argument("record")
    a = ap.parse_args()
    try:
        rc = {"plan": cmd_plan, "run": cmd_run, "check": cmd_check}[a.cmd](a)
    except SystemExit:
        raise
    except Exception as e:  # fail closed: an unexpected error is BLIND (2), never a traceback with exit 1
        die("internal error (%s): %s" % (type(e).__name__, e))
    sys.exit(rc)


if __name__ == "__main__":
    main()
