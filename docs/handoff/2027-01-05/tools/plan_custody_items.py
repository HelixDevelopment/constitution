import sqlite3,re,sys
ids="008 009 176 271 399 443 496 624 647 638 046 096 171 252 313 373 423 436 450 453 539 590 591 652 673 674 675 158 402 653 446 516 517 585 586 589".split()
c=sqlite3.connect("file:docs/workable_items.db?mode=ro",uri=True);c.row_factory=sqlite3.Row
for i in ids:
  for r in c.execute("select * from items where atm_id=?",("CON-"+i,)):
    print(f"## CON-{i} {r['type']} | {r['status']} | {r['severity']} | loc={r['current_location']}/{r['representation']} | repro={r['reproduction_state']}/{r['reproduction_surface']} inv={r['investigation_state']} | commit={r['commit_ref']} | mod={r['last_modified']}")
    print("T:",r['title'][:260])
    b=r['body_md'] or ''
    for l in b.splitlines():
      if re.match(r'\*\*(Verification|Reproduction|Fixed|Closure|Resolution|Evidence|Commit|Regression|Guard|Root|Investigation)',l): print("  ",l[:520])
    print("   shas:",sorted(set(re.findall(r'\b[0-9a-f]{8,40}\b',b)))[:8]," tests:",sorted(set(re.findall(r'[\w/\.-]*test[\w/\.-]*\.(?:sh|py|go)',b)))[:8])
