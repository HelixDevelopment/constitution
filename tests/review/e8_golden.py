#!/usr/bin/env python3
"""Golden check of e8_oracle.py (test-side): hand-written (path, flagged?) pairs from the rule text of the script header,
name N=prcvx; the REAL oracle must match every pair. Then each golden-bad oracle variant (written again below) must
disagree with at least one pair, and a plain reference (negative control) must agree with all. Exit 0 PASS, 1 FAIL."""
import importlib.util, os, sys
N = b"prcvx"
G = [  # (path, expected flagged) written from the rule: both neighbours non-alnum, edges count as non-alnum
    (b"home/prcvx/notes.txt", True), (b"prcvx", True), (b"aprcvxb", False), (b"prcvxb", False),
    (b"prcvx-", True), (b"/x/prcvx", True), (b"q-prcvx-q", True), (b"q_prcvx_q", True),
    (b"Aprcvx.q", False), (b"q.prcvxZ", False), (b"9prcvx/", False), (b"q.prcvx0", False),
    (b"q@prcvx[q", True), (b"q`prcvx{q", True), (b"\xc3\xbcprcvx\xc3\xbc", True),
    (b"prcvxprcvx", False), (b"q/prcvx.prcvx/q", True), (b"aprcvx/prcvxb", False),
    (b"aprcvx-x/prcvx", True), (b"PRCVX", False), (b"Prcvx", False), (b"q/PRCVX/q", False),
    (b"x/aprcvx", False), (b"x/prcvx1", False),
    (b"x/prcvxz", False), (b"x/zprcvx", False), (b"x:prcvx:y", True), (b"q:prcvx", True),
]
spec = importlib.util.spec_from_file_location("oracle", os.path.join(os.path.dirname(__file__), "e8_oracle.py"))
def load():
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m); return m
def isal(b): return b is not None and (0x30 <= b <= 0x39 or 0x41 <= b <= 0x5A or 0x61 <= b <= 0x7A)
def ref(p, n=N):  # minimal reference written again here, for the variants below
    hit = False
    for i in range(len(p) - len(n) + 1):
        if p[i:i+len(n)] == n:
            pre = p[i-1] if i > 0 else None; post = p[i+len(n)] if i+len(n) < len(p) else None
            if not isal(pre) and not isal(post): hit = True
    return hit
def v_drop_upper(p, n=N):
    for i in range(len(p)-len(n)+1):
        if p[i:i+len(n)] == n:
            pre = p[i-1] if i > 0 else None; post = p[i+len(n)] if i+len(n) < len(p) else None
            f = lambda b: b is not None and (0x30 <= b <= 0x39 or 0x61 <= b <= 0x7A)
            if not f(pre) and not f(post): return True
    return False
def v_or(p, n=N):
    for i in range(len(p)-len(n)+1):
        if p[i:i+len(n)] == n:
            pre = p[i-1] if i > 0 else None; post = p[i+len(n)] if i+len(n) < len(p) else None
            if not isal(pre) or not isal(post): return True
    return False
def v_first(p, n=N):
    i = p.find(n)
    if i < 0: return False
    pre = p[i-1] if i > 0 else None; post = p[i+len(n)] if i+len(n) < len(p) else None
    return not isal(pre) and not isal(post)
def v_ci(p, n=N): return ref(p.lower(), n)
def v_slash_alnum(p, n=N):
    for i in range(len(p)-len(n)+1):
        if p[i:i+len(n)] == n:
            pre = p[i-1] if i > 0 else None; post = p[i+len(n)] if i+len(n) < len(p) else None
            g = lambda b: isal(b) or b == 0x2F
            if not g(pre) and not g(post): return True
    return False
def v_drop_digit(p, n=N):
    for i in range(len(p)-len(n)+1):
        if p[i:i+len(n)] == n:
            pre = p[i-1] if i > 0 else None; post = p[i+len(n)] if i+len(n) < len(p) else None
            f = lambda b: b is not None and (0x41 <= b <= 0x5A or 0x61 <= b <= 0x7A)
            if not f(pre) and not f(post): return True
    return False
def v_edge_alnum(p, n=N):
    for i in range(len(p)-len(n)+1):
        if p[i:i+len(n)] == n:
            pre = p[i-1] if i > 0 else 0x61; post = p[i+len(n)] if i+len(n) < len(p) else None
            if not isal(pre) and not isal(post): return True
    return False
o = load()
fails = 0
for p, e in G:
    if o.flagged(p, N) != e:
        print("GOLDEN-FAIL oracle disagrees with the rule text on", p, "expected", e); fails += 1
    if ref(p) != e:
        print("GOLDEN-FAIL negative-control reference disagrees on", p); fails += 1
nflag = sum(e for _, e in G)
if nflag == 0 or nflag == len(G):
    print("GOLDEN-FAIL golden list has only one verdict"); fails += 1
for nm, v in [("drop_upper", v_drop_upper), ("or", v_or), ("first_only", v_first), ("case_insensitive", v_ci),
              ("slash_alnum", v_slash_alnum), ("drop_digit", v_drop_digit), ("start_is_alnum", v_edge_alnum)]:
    if not [p for p, e in G if v(p) != e]:
        print("GOLDEN-FAIL golden-bad variant not detected:", nm); fails += 1
print(f"golden pairs={len(G)} flagged={nflag} good={len(G)-nflag} variants=7 failures={fails}")
sys.exit(1 if fails else 0)
