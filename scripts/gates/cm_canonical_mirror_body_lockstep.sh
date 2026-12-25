#!/usr/bin/env bash
# cm_canonical_mirror_body_lockstep.sh — CM-CANONICAL-MIRROR-BODY-LOCKSTEP gate
# (§11.4.230 gate family, §11.4.227(B) mirror-integrity, §11.4.157 lockstep set).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.230's own gate contract names this gate AND its two golden-BAD fixtures, and says
# plainly that BOTH "pass every existing gate today":
#
#   (i)  a canonical-only edit to the §11.4.230 body in `Constitution.md`, followed by
#        regeneration of the mirrors;
#   (ii) the same edit applied consistently to every full-block mirror with
#        `Constitution.md` untouched.
#
# A gate that cannot see either one is decoration. Before this file, nothing in this tree
# compared a canonical anchor body with its full-block mirror bodies: the §11.4.227(B)
# block-integrity gate counts block-STARTS (0 / 1 / >1) and the propagation family counts
# literal PRESENCE, so a body could drift in one file, or in every mirror while the
# canonical stayed put, and every gate stayed green. This gate asserts the missing half:
# the BODIES are the same bytes.
#
# ── What it checks (each a CONDITION, not an artefact) ───────────────────────
# The scope is DECLARED, not inferred: `config/canonical_mirror_lockstep.tsv` names, per
# anchor and governance file, whether that file carries the FULL block or a compact /
# pointer form. For every declared `full-block` row:
#
#   C1  the canonical block exists EXACTLY ONCE in `Constitution.md`
#   C2  the mirror block exists EXACTLY ONCE in the mirror file
#   C3  the two normalised bodies are BYTE-EQUAL (sha256)
#
# and for every declared `compact-pointer` row:
#
#   C4  the mirror does NOT carry a full block-start for that anchor (a pointer that
#       silently grows a drifting full copy is the hazard a pointer declaration exists to
#       name) — a compact summary is a legitimate cross-layer variance (§11.4.227(B)) and
#       is never failed for its CONTENT.
#
# Normalisation is the anchor's own: the heading MARKER is normalised (the canonical form
# `### §N — …` and the mirror form `**§N — …**` are the same block), trailing markdown
# emphasis on the heading line is dropped, and every run of whitespace collapses to one
# space. Nothing else is normalised: a single changed word, a reordered clause, a dropped
# sentence and a changed hex value all change the digest, which is the point.
#
# ── The control needle (§11.4.273, §11.4.201(6)-(7)) ────────────────────────
# Before a PASS is reported, the SAME comparison code is run over a throwaway fixture pair
# in `$(mktemp -d)`: one pair identical, one pair differing by a single word inside an
# otherwise identical block. It MUST report MATCH for the first and MISMATCH for the
# second. A comparison that cannot tell those apart cannot be believed when it reports the
# real corpus in lockstep, and a PASS that skipped this step would be the forwarded-blind
# green this gate exists to prevent. The needle runs only on the PASS path.
#
# ── What it reports BLIND (exit 2) on, and why that is not a FAIL ────────────
#   zero declared rows        an empty scope is not a clean corpus (§11.4.201(6))
#   config absent/malformed   nothing was measured
#   canonical file absent     the canonical side of every comparison is missing
#   a declared mirror absent  the scope names a file the tree does not hold
#   normalised body empty     the extractor saw no body, so equality would be vacuous
#   control needle failed     the instrument cannot distinguish drift from lockstep
#   python3 absent            the instrument cannot run
#   --repo is not a directory nothing was measured
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/gates/cm_canonical_mirror_body_lockstep.sh
#   bash scripts/gates/cm_canonical_mirror_body_lockstep.sh --repo /path/to/tree
#   bash scripts/gates/cm_canonical_mirror_body_lockstep.sh --quiet
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   --repo DIR     the tree to MEASURE (default: the tree that owns this gate).
#                  `Constitution.md`, each declared mirror and the config are all resolved
#                  under this root, so a shadow tree can be measured without touching the
#                  real one — which is what the paired mutation suite does.
#   --config FILE  the declared scope (default: <repo>/config/canonical_mirror_lockstep.tsv)
#   --quiet        suppress the per-row detail lines; the verdict line is never suppressed
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout: the measured tree, one `ROW: <anchor> <mirror> <form> <verdict>` line per
#   declared row (unless --quiet), the control-needle result, a human verdict line and a
#   machine line beginning with `PASS` / `FAIL` / `BLIND` (what
#   scripts/verify-all-constitution-rules.sh reads for its detail column).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0  PASS   every declared full-block row is in lockstep and the needle proved the
#             comparison can see a one-word divergence
#   1  FAIL   at least one declared row diverges; every offending anchor + file is named
#   2  BLIND  not compliance and not a pass; the bracketed subclass says which
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   READ-ONLY with respect to the measured tree. The needle writes only inside a
#   `$(mktemp -d)` directory it creates and removes on exit (§11.4.287(C)(3)).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp, sha256sum (via python hashlib).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   config/canonical_mirror_lockstep.tsv            — the declared scope
#   scripts/gates/cm_anchor_block_integrity.sh      — counts block-STARTS (§11.4.227(B)); this
#                                                     gate compares block BODIES, a different
#                                                     condition on the same corpus
#   scripts/gates/cm_canonical_mirror_body_lockstep_mutation_test.sh — the paired §1.1 suite
#   §11.4.230 (E) · §11.4.227(B) · §11.4.157 · §11.4.186 · §11.4.201 · §11.4.273 · §1.1
set -uo pipefail

GATE="CM-CANONICAL-MIRROR-BODY-LOCKSTEP"

verdict_pass() { echo "✅ $GATE: PASS — $*"; echo "PASS $GATE — $*"; exit 0; }
verdict_fail() { echo "❌ $GATE: FAIL — $*"; echo "FAIL $GATE — $*"; exit 1; }
verdict_blind() { echo "⚠ $GATE: BLIND [$1] — $2"; echo "BLIND $GATE [$1] — $2"; exit 2; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate_repo="$(cd "$here/../.." && pwd)"
repo="$gate_repo"
config=""
quiet=0

while [ $# -gt 0 ]; do
    case "$1" in
        --repo)   repo="${2:-}"; shift 2 ;;
        --config) config="${2:-}"; shift 2 ;;
        --quiet)  quiet=1; shift ;;
        -h|--help)
            awk 'NR>1 && /^#/ { sub(/^# ?/, ""); print; seen=1; next }
                 NR>1 && /^$/ { if (seen) exit; next }
                 NR>1 { exit }' "${BASH_SOURCE[0]}"
            exit 0 ;;
        *) verdict_blind USAGE "unknown argument '$1'; nothing was measured." ;;
    esac
done

[ -n "$repo" ] && [ -d "$repo" ] || verdict_blind USAGE "the tree to measure '$repo' is not a directory; nothing was measured."
repo="$(cd "$repo" && pwd)"
[ -n "$config" ] || config="$repo/config/canonical_mirror_lockstep.tsv"
[ -f "$config" ] && [ -r "$config" ] || verdict_blind USAGE "the declared scope '$config' is absent or unreadable; nothing was measured."
command -v python3 >/dev/null 2>&1 || verdict_blind USAGE "python3 is required; nothing was measured."
[ -f "$repo/Constitution.md" ] || verdict_blind USAGE "the canonical file '$repo/Constitution.md' is absent; the canonical side of every comparison is missing."

echo "$GATE: measuring repo=$repo"
echo "$GATE: declared scope=$config"

# ── the ONE implementation, written once and invoked for BOTH the measurement and the
# ── control needle, so the needle certifies the code path the verdict used.
impl="$(mktemp "${TMPDIR:-/tmp}/cmmbl_impl.XXXXXX")" || verdict_blind USAGE "mktemp failed; nothing was measured."
needle_dir=""
cleanup() { [ -n "${impl:-}" ] && rm -f -- "$impl"; [ -n "${needle_dir:-}" ] && [ -d "$needle_dir" ] && rm -rf -- "${needle_dir:?}"; }
trap cleanup EXIT

cat >"$impl" <<'PY'
import hashlib, os, re, sys

START = re.compile(r'^(?:###[ \t]+§|\*\*§)\s*([0-9][0-9.]*[0-9])')
HEAD  = re.compile(r'^(?:###[ \t]+§|\*\*§)')

def blocks(path):
    """Map anchor -> list of normalised bodies, one per block-start occurrence.

    A block ENDS at the next block-start line in the same file. Deeper headings inside a
    block do NOT end it (they are part of the body); only the two declared start forms do.
    """
    out = {}
    with open(path, encoding='utf-8', errors='replace') as fh:
        lines = fh.read().splitlines()
    idx = []
    for i, line in enumerate(lines):
        m = START.match(line)
        if m:
            idx.append((i, m.group(1)))
    for k, (i, anchor) in enumerate(idx):
        end = idx[k + 1][0] if k + 1 < len(idx) else len(lines)
        body = "\n".join(lines[i + 1:end])
        norm = re.sub(r'\s+', ' ', body).strip()
        out.setdefault(anchor, []).append(norm)
    return out

def digest(text):
    return hashlib.sha256(text.encode()).hexdigest()

def compare(canon_bodies, mirror_bodies):
    """The single comparison this gate asserts. Returns (verdict, digest_a, digest_b)."""
    a = canon_bodies[0] if canon_bodies else ""
    b = mirror_bodies[0] if mirror_bodies else ""
    return ("MATCH" if a == b else "MISMATCH"), digest(a), digest(b)

def carrier_path(repo, name):
    """The file holding a mirror's FULL text (WP5a): carrier_body for the four carriers.
    A tree that declares carrier forms (or has carriers/full) and cannot resolve a carrier
    gets a path that does not exist, so the caller reports BLIND; never the root file."""
    import subprocess
    if name not in ("CLAUDE.md", "AGENTS.md", "GEMINI.md", "QWEN.md"):
        return os.path.join(repo, name)
    lib = os.path.join(os.environ.get("CMBL_LIB_DIR", ""), "carrier_body.sh")
    declared = (os.path.exists(os.path.join(repo, "config", "carrier_forms.tsv"))
                or os.path.isdir(os.path.join(repo, "carriers", "full")))
    if not os.path.isfile(lib):
        if declared:
            return os.path.join(repo, "__CARRIER_BODY_ERROR__", name)
        return os.path.join(repo, name)
    r = subprocess.run(["bash", lib, repo, name], capture_output=True, text=True)
    if r.returncode == 0 and r.stdout.strip():
        return r.stdout.strip()
    return os.path.join(repo, "__CARRIER_BODY_ERROR__", name)

def read_rows(config):
    rows = []
    with open(config, encoding='utf-8', errors='replace') as fh:
        for n, line in enumerate(fh, 1):
            line = line.rstrip("\n")
            if not line.strip() or line.lstrip().startswith('#'):
                continue
            f = line.split("\t")
            rows.append((n, f))
    return rows

def cmd_measure(repo, config):
    rows = read_rows(config)
    bad = []
    if not rows:
        print("BLIND empty-scope"); return 2
    for n, f in rows:
        if len(f) != 3:
            print(f"BADCONFIG line={n} fields={len(f)}"); return 2
        anchor, mirror, form = (x.strip() for x in f)
        if not re.match(r'^[0-9]+(\.[0-9]+)+$', anchor):
            print(f"BADCONFIG line={n} anchor={anchor}"); return 2
        if form not in ("full-block", "compact-pointer"):
            print(f"BADCONFIG line={n} form={form}"); return 2
        mpath = carrier_path(repo, mirror)
        if not os.path.isfile(mpath):
            print(f"BLIND mirror-absent {mirror}"); return 2
        canon = blocks(os.path.join(repo, "Constitution.md"))
        mir = blocks(mpath)
        cb, mb = canon.get(anchor, []), mir.get(anchor, [])
        if form == "compact-pointer":
            if mb:
                print(f"ROW {anchor} {mirror} compact-pointer DIVERGED carries-full-block:{len(mb)}")
                bad.append(f"{anchor}/{mirror}: declared compact-pointer but carries {len(mb)} full block-start(s)")
            else:
                print(f"ROW {anchor} {mirror} compact-pointer LOCKSTEP")
            continue
        if len(cb) != 1:
            print(f"ROW {anchor} {mirror} full-block DIVERGED canonical-blocks:{len(cb)}")
            bad.append(f"{anchor}: canonical Constitution.md carries {len(cb)} block-start(s) (want exactly 1)")
            continue
        if len(mb) != 1:
            print(f"ROW {anchor} {mirror} full-block DIVERGED mirror-blocks:{len(mb)}")
            bad.append(f"{anchor}/{mirror}: carries {len(mb)} block-start(s) (want exactly 1)")
            continue
        if not cb[0] or not mb[0]:
            print("BLIND empty-body"); return 2
        verdict, da, db = compare(cb, mb)
        if verdict == "MATCH":
            print(f"ROW {anchor} {mirror} full-block LOCKSTEP sha256={da[:12]}")
        else:
            print(f"ROW {anchor} {mirror} full-block DIVERGED canonical={da[:12]} mirror={db[:12]}")
            bad.append(f"{anchor}/{mirror}: body diverges (canonical sha256 {da[:12]}, mirror {db[:12]})")
    if bad:
        for b in bad:
            print(f"FAIL: {b}")
        print("FAIL diverged"); return 1
    print("PASS all-declared-rows-in-lockstep"); return 0

def cmd_needle(tmp):
    """Same comparison code, over a fixture pair. Proves it can SEE a one-word drift."""
    os.makedirs(tmp, exist_ok=True)
    ident_a = os.path.join(tmp, "ident_canonical.md")
    ident_b = os.path.join(tmp, "ident_mirror.md")
    drift_b = os.path.join(tmp, "drift_mirror.md")
    body = "\nThe seam MUST refuse a null and the detector MUST be observed failing.\n"
    open(ident_a, "w").write("### §9.9.9 — fixture anchor\n" + body)
    open(ident_b, "w").write("**§9.9.9 — fixture anchor**\n" + body)
    open(drift_b, "w").write("**§9.9.9 — fixture anchor**\n" + body.replace("MUST refuse", "SHOULD refuse"))
    canon = blocks(ident_a).get("9.9.9", [])
    ok = True
    v, _, _ = compare(canon, blocks(ident_b).get("9.9.9", []))
    if v != "MATCH":
        print(f"NEEDLE identical-pair expected MATCH got {v}"); ok = False
    v2, _, _ = compare(canon, blocks(drift_b).get("9.9.9", []))
    if v2 != "MISMATCH":
        print(f"NEEDLE drifted-pair expected MISMATCH got {v2}"); ok = False
    print("NEEDLE PASS sees-lockstep-and-sees-drift" if ok else "NEEDLE FAIL blind-comparison")
    return 0 if ok else 1

if __name__ == "__main__":
    mode = sys.argv[1]
    if mode == "measure":
        sys.exit(cmd_measure(sys.argv[2], sys.argv[3]))
    if mode == "needle":
        sys.exit(cmd_needle(sys.argv[2]))
    sys.exit(2)
PY

out="$(CMBL_LIB_DIR="$here/lib" python3 "$impl" measure "$repo" "$config")"
rc=$?
if [ -n "$out" ] && [ "$quiet" -eq 1 ]; then
    printf '%s\n' "$out" | grep -v '^ROW ' || true
elif [ -n "$out" ]; then
    printf '%s\n' "$out"
fi

case "$rc" in
    0) ;;
    1) verdict_fail "the declared mirror scope diverges from the canonical anchor body; see the named anchors above." ;;
    *) verdict_blind UNVERIFIED "the measurement could not be completed (see the line above); nothing is claimed about this tree." ;;
esac

# ── control needle: only the PASS path needs it — on a FAIL the instrument has already
# ── demonstrated it can see drift.
needle_dir="$(mktemp -d "${TMPDIR:-/tmp}/cmmbl_needle.XXXXXX")" || verdict_blind USAGE "mktemp failed, so the control needle cannot run."
n_out="$(python3 "$impl" needle "$needle_dir")"
n_rc=$?
printf '%s\n' "$n_out"
[ "$n_rc" -eq 0 ] || verdict_blind BLIND "the body comparison could NOT distinguish a one-word drift from an identical block, so its 'in lockstep' verdict on the real corpus is a blind instrument talking (§11.4.201(6)/(7)(b))."

rows="$(printf '%s\n' "$out" | grep -c '^ROW ' || true)"
verdict_pass "every one of the ${rows} declared row(s) satisfies its declared form; bodies byte-identical after the anchor's own normalisation, and the comparison was needle-proven able to see drift."
