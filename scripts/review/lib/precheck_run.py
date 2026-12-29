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
  verify  --receipt F --head H [--repo R --base B]
          exit 0 receipt valid, green and for H (and for merge-base(B,H) when given) / 1 refused / 2 unreadable

  Range: the check judges merge-base(BASE, HEAD)..HEAD, the PR's own commits, never the history behind
  its base.  An empty range, an unresolvable base, no merge base, or --pack off over changed shell
  files is BLIND (exit 2, no receipt): an instrument that examined nothing is never green.
  The delivery engine (scripts/pr/lib/steps.sh pr_precheck_gate) runs this itself for the PR's own
  base and head, so a commit the engine made can be GREEN without any prior hand-made receipt.

Receipt (JSON): schema, head, base, merge_base, range_commits, protocol, tool, checks[{name,result,detail}],
  exceptions, result, sha256.  tool = sha256 of this file (a receipt written by another version of the
  tool is refused by verify).  sha256 is over the canonical JSON of every other field; it detects
  accidental edits and a receipt copied to another head.  It is NOT a signature (a producer able to
  recompute it can forge one); because the engine writes its own receipt for the PR's own base, a
  forged file in the receipt directory is overwritten before it is read (11.4.6).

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

SCHEMA = 2
TWIN_EXT = (".html", ".pdf", ".docx")
DEFAULT_SIZE_TARGET = 1500
DEFAULT_ROWS = "config/precheck_shared_rows.tsv"
DEFAULT_EXEMPT = "config/doc_entrypoint_exempt.tsv"
DEFAULT_EXCEPTIONS = "config/precheck_commit_exceptions.tsv"
DEFAULT_SIZE_EXCEPTIONS = "config/precheck_size_exceptions.tsv"
APPLIED = []  # every exception actually applied in this run: {check, commit, reason}; the receipt lists these (raw reasons)
EXCEPTABLE = ("trailers", "stated_counts")  # only checks about immutable history can be excepted
TOOL_PATH = os.path.abspath(__file__)


class Blind(Exception):
    """An instrument that cannot see: exit 2, never green."""


def genv():
    return {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}


def git_raw(repo, *args, check=True):
    p = subprocess.run(["git", "-C", repo, "-c", "core.quotePath=false"] + list(args), capture_output=True, env=genv())
    if check and p.returncode != 0:
        raise RuntimeError("git %s failed: %s" % (" ".join(args), p.stderr.decode("utf-8", "replace").strip()))
    return p.stdout


def git(repo, *args, check=True):
    return git_raw(repo, *args, check=check).decode("utf-8", "replace")


def gitz(repo, *args):
    """NUL-separated git output as a list; paths are never quoted or escaped (F8)."""
    return [t for t in git_raw(repo, *args).decode("utf-8", "replace").split("\0") if t != ""]


def name_status(repo, a, b):
    t = gitz(repo, "diff", "--name-status", "-z", "--no-renames", a, b)
    return list(zip(t[0::2], t[1::2]))


def changed_names(repo, a, b, filt=None):
    args = ["diff", "--name-only", "-z", "--no-renames"] + (["--diff-filter=" + filt] if filt else []) + [a, b]
    return gitz(repo, *args)


def tool_hash():
    with open(TOOL_PATH, "rb") as fh:
        return hashlib.sha256(fh.read()).hexdigest()


def canon(payload):
    return json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=True)


def seal(receipt):
    body = {k: v for k, v in receipt.items() if k != "sha256"}
    receipt["sha256"] = hashlib.sha256(canon(body).encode()).hexdigest()
    return receipt


def new_receipt(head, base, merge_base, range_commits, protocol, checks, exceptions):
    return seal({"schema": SCHEMA, "head": head, "base": base, "merge_base": merge_base,
                 "range_commits": range_commits, "protocol": protocol, "tool": tool_hash(),
                 "checks": checks, "exceptions": exceptions, "result": overall(checks)})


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


def blob(repo, rev, path):
    p = subprocess.run(["git", "-C", repo, "show", "%s:%s" % (rev, path)], capture_output=True, env=genv())
    return p.stdout.decode("utf-8", "replace") if p.returncode == 0 else None


# ---- consumer data (11.4.35): read from the head tree of the repository UNDER REVIEW --------------------
def tsv_rows(repo, head, path, explicit, what, min_cols):
    """None when the file is absent and not explicitly named; Blind when named-but-absent or malformed."""
    text = blob(repo, head, path)
    if text is None:
        if explicit:
            raise Blind("%s_file_named_but_absent:%s" % (what, path))
        return None
    rows = []
    for n, l in enumerate(text.splitlines(), 1):
        if not l.strip() or l.startswith("#"):
            continue
        c = l.split("\t")
        if len([x for x in c[:min_cols] if x.strip()]) < min_cols:
            raise Blind("%s_file_malformed:%s:line_%d" % (what, path, n))
        rows.append(c)
    return rows


def load_exceptions(repo, head, path, explicit):
    rows = tsv_rows(repo, head, path, explicit, "exceptions", 3) or []
    out = []
    for sha, check, reason in [(r[0].strip(), r[1].strip(), r[2].strip()) for r in rows]:
        if not re.match(r"^[0-9a-f]{10,40}$", sha) or check not in EXCEPTABLE:
            raise Blind("exceptions_file_malformed:%s:%s" % (sha[:12], check))
        out.append((sha, check, reason))
    return out


# ---- checks --------------------------------------------------------------------------------------
def commits(repo, mb, head):
    out = git(repo, "rev-list", "--reverse", "--parents", "%s..%s" % (mb, head))
    rows = []
    for line in out.splitlines():
        parts = line.split()
        if parts:
            rows.append((parts[0], len(parts) - 1))
    return rows


def excepted(exc, sha, check):
    for esha, echeck, reason in exc:
        if echeck == check and sha.startswith(esha):
            APPLIED.append({"check": check, "commit": sha[:10], "reason": reason})
            return re.sub(r"[;\]]", ",", reason)  # the shown copy; the receipt keeps the raw reason
    return None


TRAILER_RE = re.compile(r"^[A-Za-z][A-Za-z0-9-]*: \S|^\s+\S")


def trailer_problem(msg):
    """None when fine.  Roadmap-Item must be a trailer line outside the subject.  When a Co-Authored-By line is
    present it must come after the last Roadmap-Item in the same paragraph, trailer lines only between (the
    operator's adjacency convention); other trailers (Out-of-scope, Multi-Task-Reason ...) may sit between.
    A commit with no Co-Authored-By, such as one the delivery engine itself makes, is fine."""
    lines = msg.rstrip("\n").split("\n")
    idx = [i for i, l in enumerate(lines) if i > 0 and re.match(r"^Roadmap-Item: \S", l)]
    if not idx:
        return "no Roadmap-Item trailer"
    last = idx[-1]
    co = [i for i, l in enumerate(lines) if l.startswith("Co-Authored-By: ")]
    if not co:
        return None
    if co[0] < last:
        return "Co-Authored-By is above Roadmap-Item"
    for l in lines[last + 1:co[-1] + 1]:
        if not TRAILER_RE.match(l):
            return "Roadmap-Item is not directly above Co-Authored-By"
    return None


def check_trailers(repo, mb, head, exc):
    bad, n, ex = [], 0, []
    for sha, nparents in commits(repo, mb, head):
        if nparents > 1:
            continue  # merge commits carry no authored trailers
        n += 1
        why = trailer_problem(git(repo, "show", "-s", "--format=%B", sha))
        if why is None:
            continue
        r = excepted(exc, sha, "trailers")
        if r:
            ex.append("%s excepted: %s" % (sha[:10], r))
        else:
            bad.append("%s: %s" % (sha[:10], why))
    if n == 0:
        return res("trailers", "SKIP", "no_non_merge_commits_in_range")
    d = "; ".join(bad) if bad else "%d commits" % n
    if ex:
        d += " [" + "; ".join(ex) + "]"
    return res("trailers", "FAIL" if bad else "PASS", d)


REV_RE = re.compile(r"^\|\s*Revision\s*\|\s*([^|]*?)\s*\|", re.M)


def check_revision_headers(repo, mb, head):
    bad, seen = [], 0
    for st, path in name_status(repo, mb, head):
        if st != "M" or not path.endswith(".md"):
            continue
        old, new = blob(repo, mb, path), blob(repo, head, path)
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


def check_stated_counts(repo, mb, head, exc):
    """A stated count is judged against the range up to and including the commit that states it, so it stays
    true when later commits are added (the commit is immutable, its range is not the final range)."""
    stated, bad, ex = 0, [], []
    seen_commits = 0
    for sha, np in commits(repo, mb, head):
        if np <= 1:
            seen_commits += 1
        msg = git(repo, "show", "-s", "--format=%B", sha)
        files = len(changed_names(repo, (git(repo, "merge-base", mb, sha, check=False).strip() or mb), sha))
        for key, real in (("Stated-Files", files), ("Stated-Commits", seen_commits)):
            for m in re.finditer(r"^%s: (\d+)\s*$" % key, msg, re.M):
                stated += 1
                if int(m.group(1)) != real:
                    r = excepted(exc, sha, "stated_counts")
                    if r:
                        ex.append("%s excepted: %s" % (sha[:10], r))
                    else:
                        bad.append("%s stated %s real %d (in %s)" % (key, m.group(1), real, sha[:10]))
    if stated == 0:
        return res("stated_counts", "SKIP", "no_stated_counts_in_range")
    d = "; ".join(bad) if bad else "%d stated counts match" % stated
    if ex:
        d += " [" + "; ".join(ex) + "]"
    return res("stated_counts", "FAIL" if bad else "PASS", d)


LINK_RE = re.compile(r"\]\(([^)#\s]+)(?:#[^)]*)?\)")


def reachable_docs(repo, head, entry="README.md"):
    tree = set(gitz(repo, "ls-tree", "-r", "-z", "--name-only", head))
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


def check_reachability(repo, mb, head, exempt_path, explicit):
    added = [p for st, p in name_status(repo, mb, head) if st == "A"]
    docs = [p for p in added if p.endswith(".md") and p.startswith("docs/")]
    rows = tsv_rows(repo, head, exempt_path, explicit, "exempt", 1)
    exempt = [r[0].strip() for r in (rows or [])]
    docs = [p for p in docs if not any(p.startswith(e) for e in exempt)]
    if not docs:
        return res("readme_reachability", "SKIP", "no_new_in_scope_doc")
    reach = reachable_docs(repo, head)
    if "README.md" not in reach:
        return res("readme_reachability", "BLIND", "README.md_absent_at_head")
    orph = [p for p in docs if p not in reach]
    return res("readme_reachability", "FAIL" if orph else "PASS",
               ("orphans: " + ", ".join(orph)) if orph else "%d new docs reachable" % len(docs))


def check_shared_rows(repo, mb, head, rows_path, explicit):
    raw = tsv_rows(repo, head, rows_path, explicit, "shared_rows", 3)
    if raw is None:
        return res("shared_rows", "SKIP", "no_shared_rows_file_declared")
    rules = [(c[0], c[1]) for c in raw]
    added = [p for st, p in name_status(repo, mb, head) if st == "A"]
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


def load_size_exceptions(repo, head, path, explicit, rng):
    """Rows: <commit in this PR's range> TAB <allowed changed lines> TAB <reason>.  A row names the PR by one of its
    own commits, so it stays true when commits are added.  Malformed -> BLIND.  A row for a commit outside the range
    excuses nothing."""
    rows = tsv_rows(repo, head, path, explicit, "size_exceptions", 3) or []
    out = []
    for c in rows:
        sha, lim, reason = c[0].strip(), c[1].strip(), c[2].strip()
        if not re.match(r"^[0-9a-f]{10,40}$", sha) or not re.fullmatch(r"[0-9]+", lim) or int(lim) <= 0:
            raise Blind("size_exceptions_file_malformed:%s:%s" % (sha[:12], lim[:12]))
        if any(r.startswith(sha) for r in rng):
            out.append((sha, int(lim), reason))
    return out


def check_size(repo, mb, head, target, sexc=()):
    total = 0
    for row in gitz(repo, "diff", "--numstat", "-z", "--no-renames", mb, head):
        a, d, path = row.split("\t", 2)
        if path.lower().endswith(TWIN_EXT) or a == "-":
            continue
        total += int(a) + int(d)
    d = "%d changed lines (target %d, twins and binaries excluded)" % (total, target)
    if total > target:
        for sha, lim, reason in sexc:
            if total <= lim:
                APPLIED.append({"check": "size", "commit": sha[:10], "reason": reason})
                return res("size", "PASS", d + " [%s excepted: %s (allowed up to %d)]" % (sha[:10], re.sub(r"[;\]]", ",", reason), lim))
        return res("size", "FAIL", d)
    return res("size", "PASS", d)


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


def shell_changed(repo, mb, head):
    return [p for p in changed_names(repo, mb, head, "AMT") if p.endswith((".sh", ".bash"))]


def check_pack(repo, mb, head, mode, builder):
    shell = shell_changed(repo, mb, head)
    if mode == "off":
        if shell:
            return res("shellcheck_pack", "BLIND", "pack_off_with_%d_changed_shell_files" % len(shell))
        return res("shellcheck_pack", "SKIP", "pack_off")
    if not shell and mode == "auto":
        return res("shellcheck_pack", "SKIP", "no_shell_script_touched")
    if shutil.which("shellcheck") is None:
        return res("shellcheck_pack", "BLIND", "shellcheck_not_found")
    if not os.access(builder, os.X_OK):
        return res("shellcheck_pack", "BLIND", "pack_builder_not_executable:%s" % builder)
    p = subprocess.run([builder, "--commit", "%s..%s" % (mb, head), "--repo-root", repo],
                       capture_output=True, text=True)
    lines = (p.stdout + p.stderr).strip().splitlines()
    if p.returncode == 0:
        return res("shellcheck_pack", "PASS", "pack all_pass")
    blind = [l.strip() for l in lines if "BLIND" in l]
    if blind:  # the pack says BLIND inside a non-zero exit: an instrument that could not see (F9)
        return res("shellcheck_pack", "BLIND", ("pack_exit_%d: %s" % (p.returncode, blind[0]))[:300])
    if p.returncode == 1:
        return res("shellcheck_pack", "FAIL", " | ".join(lines[-3:])[:300])
    return res("shellcheck_pack", "BLIND", "pack_exit_%d: %s" % (p.returncode, " | ".join(lines[-3:])[:200]))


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


def usage(reason):
    print("REASON: %s" % reason, file=sys.stderr)
    return 2


def cmd_run(a):
    repo = os.path.realpath(a.repo)
    try:
        head = git(repo, "rev-parse", "--verify", (a.head or "HEAD") + "^{commit}").strip()
        base = git(repo, "rev-parse", "--verify", a.base + "^{commit}").strip()
    except RuntimeError as e:
        return usage("usage_unresolvable_rev: %s" % e)
    mbp = subprocess.run(["git", "-C", repo, "merge-base", base, head], capture_output=True, text=True, env=genv())
    if mbp.returncode != 0 or not mbp.stdout.strip():
        return usage("blind_no_merge_base:%s_%s" % (base[:12], head[:12]))
    mb = mbp.stdout.strip()
    ncommits = int(git(repo, "rev-list", "--count", "%s..%s" % (mb, head)).strip() or "0")
    if ncommits == 0:
        return usage("blind_empty_range:%s_is_not_ahead_of_%s" % (head[:12], base[:12]))
    if a.config and not os.path.exists(a.config):
        return usage("config_unreadable:%s" % a.config)
    conf = read_conf(a.config) if a.config else {}
    if conf is None:
        return usage("config_unreadable:%s" % a.config)
    try:
        target = a.size_target if a.size_target is not None else int(conf.get("size_target", DEFAULT_SIZE_TARGET))
        if target <= 0:
            raise ValueError("size_target")
    except ValueError:
        return usage("config_invalid:size_target")
    here = os.path.dirname(TOOL_PATH)
    root = os.path.realpath(os.path.join(here, "..", "..", ".."))
    builder = os.path.join(root, "scripts", "fastcycle", "review", "precheck_pack_build.sh")
    try:
        exc = load_exceptions(repo, head, conf.get("exceptions_file", DEFAULT_EXCEPTIONS), "exceptions_file" in conf)
        rng = [c[0] for c in commits(repo, mb, head)]
        sexc = load_size_exceptions(repo, head, conf.get("size_exceptions_file", DEFAULT_SIZE_EXCEPTIONS), "size_exceptions_file" in conf, rng)
        checks = [check_trailers(repo, mb, head, exc), check_revision_headers(repo, mb, head),
                  check_stated_counts(repo, mb, head, exc),
                  check_reachability(repo, mb, head, conf.get("exempt_file", DEFAULT_EXEMPT), "exempt_file" in conf),
                  check_shared_rows(repo, mb, head, conf.get("shared_rows_file", DEFAULT_ROWS), "shared_rows_file" in conf),
                  check_size(repo, mb, head, target, sexc)]
    except Blind as e:
        return usage("blind_%s" % e)
    checks += check_protocol_files(repo, head, a.protocol, a.class_inventory, a.scope_manifest, repo)
    checks.append(check_pack(repo, mb, head, a.pack, builder))
    seen, applied = set(), []
    for x in APPLIED:
        k = (x["check"], x["commit"], x["reason"])
        if k not in seen:
            seen.add(k)
            applied.append(x)
    rec = new_receipt(head, base, mb, ncommits, a.protocol, checks, applied)
    try:
        out_dir = a.out_dir or default_out_dir(repo)
        os.makedirs(out_dir, exist_ok=True)
        path = os.path.join(out_dir, head + ".json")
        tmp = path + ".partial"
        with open(tmp, "w", encoding="utf-8") as fh:
            json.dump(rec, fh, indent=1, sort_keys=True)
            fh.write("\n")
        os.replace(tmp, path)
    except OSError as e:
        return usage("receipt_dir_unwritable:%s" % (e.strerror or "oserror"))
    print("RANGE: %s..%s (%d commits)" % (mb[:12], head[:12], ncommits))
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
    if not rec.get("base") or not rec.get("merge_base") or not rec.get("range_commits"):
        print("REASON: receipt_invalid:range")
        return 1
    if rec.get("tool") != tool_hash():
        print("REASON: receipt_invalid:tool_changed")
        return 1
    if overall(rec["checks"]) != rec.get("result"):
        print("REASON: receipt_invalid:result_not_derived_from_checks")
        return 1
    if a.base or a.repo:
        if not (a.base and a.repo):
            print("REASON: usage_verify_needs_repo_and_base_together")
            return 2
        mbp = subprocess.run(["git", "-C", a.repo, "merge-base", a.base, a.head], capture_output=True, text=True, env=genv())
        if mbp.returncode != 0 or mbp.stdout.strip() != rec["merge_base"]:
            print("REASON: receipt_invalid:merge_base_differs_from_the_pull_request_base")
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
    v.add_argument("--repo")
    v.add_argument("--base")
    try:
        a = ap.parse_args(argv)
    except SystemExit as e:
        return 2 if e.code else 0
    return cmd_run(a) if a.cmd == "run" else cmd_verify(a)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
