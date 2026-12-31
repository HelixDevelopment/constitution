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
Outputs    plan: canonical JSON on stdout. run: D/record.json (written atomically after every unit,
           status "running" until the last unit ends) and D/NN.log per unit. check: a one-line verdict.
Side effects  run executes the selected units with bash in the repository root; the units create
           and remove their own scratch. The runner writes only inside D.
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

Honest scope: a SMOKE verdict says the smoke units passed. It is never a landing decision, a
release decision, or a claim about the long units; the record carries landing_claim "none".

Exit codes  plan: 0 ok, 2 BLIND (unreadable or malformed input, git failure).
            run:  0 every selected unit PASS, 1 a unit FAILed or timed out, 2 BLIND (bad plan, plan
                  hash mismatch, unclassified unit), 3 nothing selected (never a pass).
            check: 0 complete and all PASS, 1 complete with a failure, 2 BLIND (unreadable, malformed,
                  hash mismatch, recorded BLIND), 3 recorded EMPTY (nothing ran), 4 INCOMPLETE (runner never finished: overdue, never a pass).
"""
import argparse, hashlib, json, os, re, signal, subprocess, sys, time

MANIFEST_REL = "config/full_suite_manifest.tsv"
TIMEOUTS_REL = "config/full_suite_unit_timeouts.tsv"
DEFAULT_UNIT_TIMEOUT = 900
SETS = ("smoke", "long", "all")


def die(msg, code=2):
    print("mutation_plan: " + msg, file=sys.stderr)
    sys.exit(code)


def canon(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=True)


def sha(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def read_tsv(path, ncols_min):
    try:
        with open(path, encoding="utf-8") as f:
            lines = f.read().split("\n")
    except OSError as e:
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


def changed_paths(a):
    if a.changed_file:
        try:
            with open(a.changed_file, encoding="utf-8") as f:
                ps = [x for x in f.read().split("\n") if x.strip()]
        except OSError as e:
            die("cannot read %s: %s" % (a.changed_file, e))
    else:
        if not a.base:
            die("plan needs --base REF or --changed-file F")
        r = subprocess.run(["git", "-C", a.repo, "diff", "--name-only", "-z", "--no-renames",
                            a.base + "..." + a.head], capture_output=True)
        if r.returncode != 0:
            die("git diff failed: %s" % r.stderr.decode("utf-8", "replace").strip())
        ps = [x for x in r.stdout.decode("utf-8").split("\0") if x]
    if not ps:
        die("no changed paths (an empty change set is BLIND, not an empty plan)")
    return sorted(set(ps))


def cmd_plan(a):
    repo = os.path.realpath(a.repo)
    if not os.path.isdir(repo):
        die("repo is not a directory: %s" % a.repo)
    man, tmo = load_tables(a.manifest or os.path.join(repo, MANIFEST_REL),
                           a.timeouts or os.path.join(repo, TIMEOUTS_REL))
    units, unmapped, unclassified = {}, [], []
    for p in changed_paths(a):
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
    body = {"schema": 1, "smoke": smoke, "long": long_, "unmapped": sorted(unmapped),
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
    d = {"plan_sha256": rec["plan_sha256"], "set": rec["set"],
         "results": [{"path": r["path"], "verdict": r["verdict"], "rc": r["rc"]} for r in rec["results"]],
         "not_run": rec["not_run"], "unmapped": rec["unmapped"], "status": rec["status"],
         "verdict": rec["verdict"]}
    return sha(canon(d))


def run_unit(repo, path, timeout, log):
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    t0 = time.time()
    with open(log, "wb") as lf:
        p = subprocess.Popen(["bash", path], cwd=repo, stdout=lf, stderr=subprocess.STDOUT,
                             env=env, start_new_session=True)
        try:
            rc = p.wait(timeout=timeout)
            verdict = "PASS" if rc == 0 else "FAIL"
        except subprocess.TimeoutExpired:
            if isinstance(p.pid, int) and p.pid > 1:  # section 11.4.263: never signal pgid <= 1
                try:
                    os.killpg(p.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
            p.wait()
            rc, verdict = -9, "TIMEOUT"
    with open(log, "rb") as lf:
        h = hashlib.sha256(lf.read()).hexdigest()
    return {"rc": rc, "verdict": verdict, "seconds": round(time.time() - t0, 2), "out_sha256": h}


def cmd_run(a):
    repo = os.path.realpath(a.repo)
    try:
        with open(a.plan, encoding="utf-8") as f:
            plan = json.load(f)
    except (OSError, ValueError) as e:
        die("cannot read plan %s: %s" % (a.plan, e))
    if not isinstance(plan, dict) or "plan_sha256" not in plan:
        die("plan has no plan_sha256")
    body = {k: v for k, v in plan.items() if k != "plan_sha256"}
    if sha(canon(body)) != plan["plan_sha256"]:
        die("plan hash mismatch (plan edited after it was made)")
    for k in ("smoke", "long", "unmapped", "unclassified"):
        if not isinstance(plan.get(k), list):
            die("plan field %s missing or not a list" % k)
    if plan["unclassified"]:
        die("plan has unclassified units (no manifest entry row): %s" % ",".join(plan["unclassified"]))
    if a.unit_timeout <= 0:
        die("--unit-timeout must be positive")
    sel = (plan["smoke"] if a.set == "smoke" else plan["long"] if a.set == "long"
           else plan["smoke"] + plan["long"])
    timers = {e["path"]: e.get("timer_s", 0) for e in plan["long"]}
    sel = [e["path"] for e in sel]
    not_run = []
    if a.set != "all":
        other = plan["long"] if a.set == "smoke" else plan["smoke"]
        not_run = [{"path": e["path"], "reason": "outside --set %s" % a.set} for e in other]
    os.makedirs(a.out_dir, exist_ok=True)
    recp = os.path.join(a.out_dir, "record.json")
    rec = {"schema": 1, "plan_sha256": plan["plan_sha256"], "set": a.set, "status": "running",
           "verdict": "RUNNING", "landing_claim": "none", "results": [], "not_run": not_run,
           "unmapped": plan["unmapped"],
           "coverage": "partial" if (plan["unmapped"] or not_run) else "all-listed-units"}

    def save():
        rec["deterministic_sha256"] = det_hash(rec)
        write_atomic(recp, json.dumps(rec, sort_keys=True, indent=1) + "\n")

    if not sel:
        rec["status"], rec["verdict"] = "complete", "EMPTY"
        save()
        print("EMPTY: no unit selected (never a pass)")
        return 3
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
        save()
    bad = [r for r in rec["results"] if r["verdict"] != "PASS"]
    rec["status"] = "complete"
    rec["verdict"] = "FAIL" if bad else ("SMOKE-PASS" if a.set == "smoke" else "PASS")
    save()
    print("%s: %d unit(s), %d failed; coverage %s; landing_claim none" %
          (rec["verdict"], len(rec["results"]), len(bad), rec["coverage"]))
    return 1 if bad else 0


def cmd_check(a):
    try:
        with open(a.record, encoding="utf-8") as f:
            rec = json.load(f)
        keys = ("plan_sha256", "set", "results", "not_run", "unmapped", "status", "verdict",
                "deterministic_sha256")
        if not isinstance(rec, dict) or any(k not in rec for k in keys):
            raise ValueError("missing field")
        if rec["status"] not in ("running", "complete"):
            raise ValueError("bad status")
        h = det_hash(rec)
    except (OSError, ValueError, KeyError, TypeError) as e:
        die("record unreadable or malformed: %s" % e)
    if h != rec["deterministic_sha256"]:
        die("record hash mismatch (edited)")
    if rec["status"] != "complete":
        print("INCOMPLETE: runner did not finish (overdue, never a pass)")
        return 4
    if rec["verdict"] in ("FAIL", "BLIND", "EMPTY"):
        print("%s" % rec["verdict"])
        return {"FAIL": 1, "BLIND": 2, "EMPTY": 3}[rec["verdict"]]
    print("%s landing_claim none" % rec["verdict"])
    return 0


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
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
    sys.exit({"plan": cmd_plan, "run": cmd_run, "check": cmd_check}[a.cmd](a))


if __name__ == "__main__":
    main()
