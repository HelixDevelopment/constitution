#!/usr/bin/env python3
"""precheck_run.py -- mechanical pre-review check and its receipt (WP-S3, speed plan v3).

Purpose
  Decide, from git alone and before any reviewer is paid for, whether a head is fit to be reviewed:
  commit trailers, revision headers, stated counts, README reachability of new docs, shared rows,
  size against a target, the class-inventory and scope-manifest files (protocol v3 only) and the
  existing shellcheck pack (scripts/fastcycle/review/precheck_pack_build.sh).  The result is a
  RECEIPT bound to one head.  A receipt is NOT a review (11.4.240); it only says "the mechanical
  part was green for exactly this head".

Subcommands
  run     --repo R --base B [--head H] [--protocol old|v3] [--class-inventory P] [--scope-manifest P]
          [--size-target N] [--pack auto|off|require] [--out-dir D] [--config F]
          exit 0 GREEN / 1 RED / 2 usage or BLIND (an instrument that cannot see is never green)
  verify  --receipt F --head H     exit 0 receipt valid, green and for H / 1 refused / 2 unreadable

Receipt (JSON): schema, head, base, protocol, checks[{name,result,detail}], result, sha256.
  sha256 is over the canonical JSON of every other field; it detects accidental edits and a receipt
  copied to another head.  It is NOT a signature (a producer able to recompute it can forge one);
  the engine seam documents that residual (11.4.6).

Check results: PASS / FAIL / SKIP (with a reason, never counted as PASS) / BLIND.
Overall: any BLIND -> BLIND, else any FAIL -> RED, else GREEN.  Only GREEN is accepted by the engine.

Classification: universal (11.4.17).  Stdlib only.
"""
import argparse
import fnmatch
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys

SCHEMA = 1
TWIN_EXT = (".html", ".pdf", ".docx")
DEFAULT_SIZE_TARGET = 1500


def git(repo, *args, check=True):
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    p = subprocess.run(["git", "-C", repo] + list(args), capture_output=True, env=env)
    if check and p.returncode != 0:
        raise RuntimeError("git %s failed: %s" % (" ".join(args), p.stderr.decode("utf-8", "replace").strip()))
    return p.stdout.decode("utf-8", "replace")


def canon(payload):
    return json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=True)


def seal(receipt):
    body = {k: v for k, v in receipt.items() if k != "sha256"}
    receipt["sha256"] = hashlib.sha256(canon(body).encode()).hexdigest()
    return receipt


def read_conf(path):
    """key=value lines, '#' comments; returns dict.  Unreadable -> None (caller reports BLIND)."""
    out = {}
    try:
        with open(path, encoding="utf-8") as fh:
            for line in fh:
                s = line.strip()
                if not s or s.startswith("#") or "=" not in s:
                    continue
                k, v = s.split("=", 1)
                out[k.strip()] = v.strip()
    except OSError:
        return None
    return out


def res(name, result, detail):
    return {"name": name, "result": result, "detail": detail}


# ---- checks --------------------------------------------------------------------------------------
def commits(repo, base, head):
    out = git(repo, "rev-list", "--reverse", "--parents", "%s..%s" % (base, head))
    rows = []
    for line in out.splitlines():
        parts = line.split()
        if parts:
            rows.append((parts[0], len(parts) - 1))
    return rows


def check_trailers(repo, base, head):
    bad, n = [], 0
    for sha, nparents in commits(repo, base, head):
        if nparents > 1:
            continue  # merge commits carry no authored trailers
        n += 1
        msg = git(repo, "show", "-s", "--format=%B", sha).rstrip("\n").split("\n")
        idx = [i for i, l in enumerate(msg) if re.match(r"^Roadmap-Item: \S", l)]
        if not idx:
            bad.append("%s: no Roadmap-Item trailer" % sha[:10])
            continue
        i = idx[-1]
        if i + 1 >= len(msg) or not msg[i + 1].startswith("Co-Authored-By: "):
            bad.append("%s: Roadmap-Item is not directly above Co-Authored-By" % sha[:10])
    if n == 0:
        return res("trailers", "SKIP", "no_non_merge_commits_in_range")
    return res("trailers", "FAIL" if bad else "PASS", "; ".join(bad) if bad else "%d commits" % n)


REV_RE = re.compile(r"^\|\s*Revision\s*\|\s*([^|]*?)\s*\|", re.M)


def blob(repo, rev, path):
    p = subprocess.run(["git", "-C", repo, "show", "%s:%s" % (rev, path)], capture_output=True)
    return p.stdout.decode("utf-8", "replace") if p.returncode == 0 else None


def check_revision_headers(repo, base, head):
    names = git(repo, "diff", "--name-status", "--no-renames", base, head).splitlines()
    bad, seen = [], 0
    for row in names:
        st, _, path = row.partition("\t")
        if st != "M" or not path.endswith(".md"):
            continue
        old, new = blob(repo, base, path), blob(repo, head, path)
        if old is None or new is None:
            continue
        mo, mn = REV_RE.search(old), REV_RE.search(new)
        if not mo or not mn:
            continue
        seen += 1
        if mo.group(1) == mn.group(1):
            bad.append("%s: Revision unchanged (%s)" % (path, mn.group(1)))
    if seen == 0:
        return res("revision_headers", "SKIP", "no_modified_doc_with_revision_row")
    return res("revision_headers", "FAIL" if bad else "PASS", "; ".join(bad) if bad else "%d docs" % seen)


def check_stated_counts(repo, base, head):
    files = len([l for l in git(repo, "diff", "--name-only", base, head).splitlines() if l])
    ncommits = len([1 for _, np in commits(repo, base, head) if np <= 1])
    stated, bad = 0, []
    for sha, _ in commits(repo, base, head):
        msg = git(repo, "show", "-s", "--format=%B", sha)
        for key, real in (("Stated-Files", files), ("Stated-Commits", ncommits)):
            for m in re.finditer(r"^%s: (\d+)\s*$" % key, msg, re.M):
                stated += 1
                if int(m.group(1)) != real:
                    bad.append("%s stated %s real %d (in %s)" % (key, m.group(1), real, sha[:10]))
    if stated == 0:
        return res("stated_counts", "SKIP", "no_stated_counts_in_range")
    return res("stated_counts", "FAIL" if bad else "PASS", "; ".join(bad) if bad else "%d stated counts match" % stated)


LINK_RE = re.compile(r"\]\(([^)#\s]+)(?:#[^)]*)?\)")


def reachable_docs(repo, head, entry="README.md"):
    tree = set(git(repo, "ls-tree", "-r", "--name-only", head).splitlines())
    seen, todo = set(), [entry]
    while todo:
        cur = todo.pop()
        if cur in seen or cur not in tree:
            continue
        seen.add(cur)
        if not cur.endswith(".md"):
            continue
        text = blob(repo, head, cur) or ""
        for m in LINK_RE.finditer(text):
            tgt = m.group(1)
            if re.match(r"^[a-z]+:", tgt) or tgt.startswith("/"):
                continue
            todo.append(os.path.normpath(os.path.join(os.path.dirname(cur), tgt)))
    return seen


def check_reachability(repo, base, head, exempt_file):
    added = [r.split("\t", 1)[1] for r in git(repo, "diff", "--name-status", "--no-renames", base, head).splitlines()
             if r.startswith("A\t")]
    docs = [p for p in added if p.endswith(".md") and p.startswith("docs/")]
    exempt = []
    try:
        with open(exempt_file, encoding="utf-8") as fh:
            for l in fh:
                if l.strip() and not l.startswith("#"):
                    exempt.append(l.split("\t")[0].strip())
    except OSError:
        return res("readme_reachability", "BLIND", "exempt_list_unreadable:%s" % exempt_file)
    docs = [p for p in docs if not any(p.startswith(e) for e in exempt)]
    if not docs:
        return res("readme_reachability", "SKIP", "no_new_in_scope_doc")
    reach = reachable_docs(repo, head)
    if "README.md" not in reach:
        return res("readme_reachability", "BLIND", "README.md_absent_at_head")
    orph = [p for p in docs if p not in reach]
    return res("readme_reachability", "FAIL" if orph else "PASS",
               ("orphans: " + ", ".join(orph)) if orph else "%d new docs reachable" % len(docs))


def check_shared_rows(repo, base, head, rows_file):
    rules = []
    try:
        with open(rows_file, encoding="utf-8") as fh:
            for l in fh:
                if l.strip() and not l.startswith("#"):
                    c = l.rstrip("\n").split("\t")
                    if len(c) >= 3 and c[0] and c[1] and c[2]:
                        rules.append((c[0], c[1]))
    except OSError:
        return res("shared_rows", "BLIND", "rows_file_unreadable:%s" % rows_file)
    added = [r.split("\t", 1)[1] for r in git(repo, "diff", "--name-status", "--no-renames", base, head).splitlines()
             if r.startswith("A\t")]
    bad, hit = [], 0
    for p in added:
        for glob, rowfile in rules:
            if fnmatch.fnmatchcase(p, glob):
                hit += 1
                text = blob(repo, head, rowfile)
                if text is None:
                    bad.append("%s: row file %s absent" % (p, rowfile))
                elif not any(line.split("\t", 1)[0] == p for line in text.splitlines()):
                    bad.append("%s: no row in %s" % (p, rowfile))
                break
    if hit == 0:
        return res("shared_rows", "SKIP", "no_added_path_needs_a_shared_row")
    return res("shared_rows", "FAIL" if bad else "PASS", "; ".join(bad) if bad else "%d added paths have rows" % hit)


def check_size(repo, base, head, target):
    total = 0
    for row in git(repo, "diff", "--numstat", "--no-renames", base, head).splitlines():
        a, d, path = row.split("\t", 2)
        if path.lower().endswith(TWIN_EXT) or a == "-":
            continue
        total += int(a) + int(d)
    return res("size", "FAIL" if total > target else "PASS", "%d changed lines (target %d, twins and binaries excluded)" % (total, target))


def check_protocol_files(repo, head, protocol, ci, sm, workdir):
    out = []
    for name, path in (("class_inventory", ci), ("scope_manifest", sm)):
        if protocol != "v3":
            out.append(res(name, "SKIP", "protocol_old"))
        elif not path:
            out.append(res(name, "FAIL", "path_not_given"))
        elif blob(repo, head, path) is not None or os.path.isfile(os.path.join(workdir, path)):
            out.append(res(name, "PASS", path))
        else:
            out.append(res(name, "FAIL", "absent:%s" % path))
    return out


def check_pack(repo, base, head, mode, builder):
    if mode == "off":
        return res("shellcheck_pack", "SKIP", "pack_off")
    shell = [l for l in git(repo, "diff", "--name-only", "--diff-filter=AM", base, head).splitlines()
             if l.endswith((".sh", ".bash"))]
    if not shell and mode == "auto":
        return res("shellcheck_pack", "SKIP", "no_shell_script_touched")
    if shutil.which("shellcheck") is None:
        return res("shellcheck_pack", "BLIND", "shellcheck_not_found")
    if not os.access(builder, os.X_OK):
        return res("shellcheck_pack", "BLIND", "pack_builder_not_executable:%s" % builder)
    p = subprocess.run([builder, "--commit", "%s..%s" % (base, head), "--repo-root", repo],
                       capture_output=True, text=True)
    tail = (p.stdout + p.stderr).strip().splitlines()[-3:]
    if p.returncode == 0:
        return res("shellcheck_pack", "PASS", "pack all_pass")
    if p.returncode == 1:
        return res("shellcheck_pack", "FAIL", " | ".join(tail)[:300])
    return res("shellcheck_pack", "BLIND", "pack_exit_%d: %s" % (p.returncode, " | ".join(tail)[:200]))


# ---- receipt -------------------------------------------------------------------------------------
def overall(checks):
    rs = [c["result"] for c in checks]
    if "BLIND" in rs:
        return "BLIND"
    return "RED" if "FAIL" in rs else "GREEN"


def default_out_dir(repo):
    d = git(repo, "rev-parse", "--git-common-dir").strip()
    if not os.path.isabs(d):
        d = os.path.join(repo, d)
    return os.path.join(d, "precheck-receipts")


def cmd_run(a):
    repo = os.path.realpath(a.repo)
    try:
        head = git(repo, "rev-parse", "--verify", (a.head or "HEAD") + "^{commit}").strip()
        base = git(repo, "rev-parse", "--verify", a.base + "^{commit}").strip()
    except RuntimeError as e:
        print("REASON: usage_unresolvable_rev: %s" % e, file=sys.stderr)
        return 2
    conf = read_conf(a.config) if a.config and os.path.exists(a.config) else {}
    if conf is None:
        print("REASON: config_unreadable", file=sys.stderr)
        return 2
    target = a.size_target or int(conf.get("size_target", DEFAULT_SIZE_TARGET))
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.realpath(os.path.join(here, "..", "..", ".."))
    exempt = os.path.join(root, "config", "doc_entrypoint_exempt.tsv")
    rows = os.path.join(root, "config", "precheck_shared_rows.tsv")
    builder = os.path.join(root, "scripts", "fastcycle", "review", "precheck_pack_build.sh")
    checks = [check_trailers(repo, base, head), check_revision_headers(repo, base, head),
              check_stated_counts(repo, base, head), check_reachability(repo, base, head, exempt),
              check_shared_rows(repo, base, head, rows), check_size(repo, base, head, target)]
    checks += check_protocol_files(repo, head, a.protocol, a.class_inventory, a.scope_manifest, repo)
    checks.append(check_pack(repo, base, head, a.pack, builder))
    rec = seal({"schema": SCHEMA, "head": head, "base": base, "protocol": a.protocol,
                "checks": checks, "result": overall(checks)})
    out_dir = a.out_dir or default_out_dir(repo)
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, head + ".json")
    tmp = path + ".partial"
    with open(tmp, "w", encoding="utf-8") as fh:
        json.dump(rec, fh, indent=1, sort_keys=True)
        fh.write("\n")
    os.replace(tmp, path)
    for c in checks:
        print("%-5s %-20s %s" % (c["result"], c["name"], c["detail"]))
    print("RESULT: %s" % rec["result"])
    print("RECEIPT: %s" % path)
    return {"GREEN": 0, "RED": 1}.get(rec["result"], 2)


def cmd_verify(a):
    try:
        with open(a.receipt, encoding="utf-8") as fh:
            rec = json.load(fh)
    except (OSError, ValueError):
        print("REASON: receipt_unreadable")
        return 2
    if not isinstance(rec, dict) or rec.get("schema") != SCHEMA or not isinstance(rec.get("checks"), list):
        print("REASON: receipt_invalid:schema")
        return 1
    want = hashlib.sha256(canon({k: v for k, v in rec.items() if k != "sha256"}).encode()).hexdigest()
    if rec.get("sha256") != want:
        print("REASON: receipt_invalid:sha256")
        return 1
    if rec.get("head") != a.head:
        print("REASON: receipt_head_mismatch:%s_vs_%s" % (str(rec.get("head"))[:12], a.head[:12]))
        return 1
    if not rec.get("base"):
        print("REASON: receipt_invalid:base")
        return 1
    if overall(rec["checks"]) != rec.get("result"):
        print("REASON: receipt_invalid:result_not_derived_from_checks")
        return 1
    if rec["result"] != "GREEN":
        print("REASON: precheck_red:%s" % rec["result"])
        return 1
    print("RECEIPT-OK: head=%s" % a.head)
    return 0


def main(argv):
    ap = argparse.ArgumentParser(prog="precheck_run.py")
    sp = ap.add_subparsers(dest="cmd", required=True)
    r = sp.add_parser("run")
    r.add_argument("--repo", default=".")
    r.add_argument("--base", required=True)
    r.add_argument("--head")
    r.add_argument("--protocol", choices=("old", "v3"), default="old")
    r.add_argument("--class-inventory")
    r.add_argument("--scope-manifest")
    r.add_argument("--size-target", type=int)
    r.add_argument("--pack", choices=("auto", "off", "require"), default="auto")
    r.add_argument("--out-dir")
    r.add_argument("--config")
    v = sp.add_parser("verify")
    v.add_argument("--receipt", required=True)
    v.add_argument("--head", required=True)
    try:
        a = ap.parse_args(argv)
    except SystemExit as e:
        return 2 if e.code else 0
    return cmd_run(a) if a.cmd == "run" else cmd_verify(a)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
