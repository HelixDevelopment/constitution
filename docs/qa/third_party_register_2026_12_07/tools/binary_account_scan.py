#!/usr/bin/env python3
"""binary_account_scan.py -- raw whole-word scan of the README and tracker pdf/docx exports for the delivery
accounts (config/delivery.conf pr_reviewers, pr_assignees, pr_approvers) and the gh viewer login (env V).
Run from the repository root: V=<login> python3 -I <this file>. Names are never printed. Controls: CON-nnn
or "Constitution" must be found (positive), a fabricated needle must not (negative).
Exit: 0 PASS, 1 FAIL (a hit or a failed control), 2 BLIND (no account name to scan for).
"""
import os, re, subprocess, datetime
print(datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"))
print("independent scan of the 9 binary files CM-PR-DELIVERY-ACCOUNT-NAME-FREE reports BLIND on (it cannot read NUL-holding files)")
print("accounts: values of pr_reviewers, pr_assignees, pr_approvers in config/delivery.conf plus the gh viewer login; names are never printed")
accts = set()
for line in open("config/delivery.conf"):
    line = line.split("#", 1)[0].strip()
    if "=" in line:
        k, v = line.split("=", 1)
        if k.strip() in ("pr_reviewers", "pr_assignees", "pr_approvers"):
            accts.update(x for x in re.split(r"[,\s]+", v.strip().strip('"')) if x)
if os.environ.get("V"): accts.add(os.environ["V"])
accts = sorted(accts)
print("account count=%d" % len(accts))
if not accts:
    print("VERDICT: BLIND (no account name to scan for)")
    raise SystemExit(2)
files = ["README.pdf"] + ["docs/%s.%s" % (b, e) for b in ("Issues", "Issues_Summary", "Fixed", "Fixed_Summary") for e in ("pdf", "docx")]
def text(f):
    if f.endswith(".pdf"):
        return subprocess.run(["pdftotext", "-q", f, "-"], capture_output=True, text=True).stdout
    x = subprocess.run(["unzip", "-p", f, "word/document.xml"], capture_output=True).stdout.decode("utf-8", "replace")
    return re.sub(r"<[^>]+>", " ", x)
def item_of_hits(t, pats):
    cur, out = None, set()
    for line in t.splitlines():
        m = re.search(r"\b(CON-\d+)\s+[—-]", line)
        if m: cur = m.group(1)
        if any(p.search(line) for p in pats): out.add(cur)
    return sorted(x or "?" for x in out)
pats = [re.compile(r"(?<![A-Za-z0-9_-])%s(?![A-Za-z0-9_-])" % re.escape(a), re.I) for a in accts]
bad = 0
for f in files:
    t = text(f)
    pos = len(re.findall(r"CON-\d+", t)) if f.startswith("docs/") else t.count("Constitution")
    neg = t.count("zz-fabricated-needle-q9")
    hits = sum(len(p.findall(t)) for p in pats)
    ok = pos > 0 and neg == 0
    bad += (hits > 0) or (not ok)
    where = (" near item heading(s) %s" % ",".join(item_of_hits(t, pats))) if hits else ""
    print("%-26s chars=%-7d positive_control=%-4d negative_control=%d account_hits=%d %s%s" % (f, len(t), pos, neg, hits, "ok" if ok and hits == 0 else ("BLIND" if not ok else "HIT"), where))
print("VERDICT: %s" % ("PASS" if bad == 0 else "FAIL") + " (raw whole-word scan only; the gate's normalised and skeleton forms are not applied)")
raise SystemExit(0 if bad == 0 else 1)
