#!/usr/bin/env bash
# tests/context/test_carrier_generate_mutation.sh — paired §1.1 mutations for scripts/context/carrier_generate.py.
#
# Purpose : prove tests/context/test_carrier_generate.sh is load-bearing: first the real tool passes it (control),
#           then each planted defect in a COPY of the tool must make it FAIL. A mutation that still passes is a
#           failure of this test. A missing tool must also fail it (the RED of the test-first order).
# Usage   : bash tests/context/test_carrier_generate_mutation.sh   (env MUT_ONLY=REGEX runs only the matching mutants,
#           MUT_SKIP_CONTROL=1 skips the control and RED runs: for re-running single mutants)
# Exit    : 0 every mutation killed | 1 a mutation survived or the control failed | 2 setup failed
# Side-effects: scratch copies under ${TMPDIR:-/tmp}, removed on exit. Never touches the checkout.
# Deps    : bash, python3, sed.
# Cross-refs: tests/context/test_carrier_generate.sh, docs/scripts/carrier_generate.md.
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAL="$(cd "$HERE/../.." && pwd)"
SRC="$REAL/scripts/context/carrier_generate.py"
W="$(mktemp -d "${TMPDIR:-/tmp}/cgmut.XXXXXX")" || exit 2
trap 'rm -rf "${W:?}"' EXIT
fails=0; n=0
runtest() { CG_FAILFAST=1 CG="$1" bash "$HERE/test_carrier_generate.sh" >"$W/out.txt" 2>&1; }
runfull_control() { CG="$1" bash "$HERE/test_carrier_generate.sh" >"$W/out.txt" 2>&1; }
[ -n "${MUT_SKIP_CONTROL:-}" ] || runfull_control "$SRC" || { echo "FAIL control: the real tool does not pass the test"; tail -5 "$W/out.txt"; exit 1; }
[ -n "${MUT_SKIP_CONTROL:-}" ] && echo "skip control and RED (MUT_SKIP_CONTROL set: a single-mutant re-run)" || {
echo "ok   control: the real tool passes the test"
runtest "$W/does-not-exist.py" && { echo "FAIL RED: a missing tool passed the test"; exit 1; }
echo "ok   RED: a missing tool fails the test"; }
mut() { # mut NAME PATTERN REPLACEMENT : replace the first PATTERN (python str.replace, once) and require a failing test
  local name="$1" pat="$2" rep="$3"
  if [ -n "${MUT_ONLY:-}" ] && [[ ! "$name" =~ $MUT_ONLY ]]; then return; fi
  n=$((n+1))
  python3 - "$SRC" "$W/m.py" "$pat" "$rep" <<'PY'
import sys
s=open(sys.argv[1]).read()
if sys.argv[3] not in s:
    sys.exit(3)
open(sys.argv[2],"w").write(s.replace(sys.argv[3],sys.argv[4],1))
PY
  [ $? -eq 0 ] || { echo "FAIL $name: the pattern is not in the tool (stale mutation)"; fails=$((fails+1)); return; }
  if runtest "$W/m.py"; then echo "FAIL $name: SURVIVED (the test passed with the defect)"; fails=$((fails+1)); else echo "ok   $name: killed by: $(grep -m1 '^FAIL' "$W/out.txt" | cut -c1-110)"; fi
}
# Each mutation plants ONE defect in a copy of the tool. Lines: name, python str pattern, replacement. The first block
# are the review-round-2 shapes (15 reviewer mutants: root before full text, index dropped, QWEN body differs, mode
# lost, check ignores content, cards limit ignored, index inside a comment, core and cards truncated, a failing
# carrier not restored, extra-row guard off, ...), then the data-safety shapes of the journal.
mut M01-root-written-before-full-text   'if forms[n] == "full":
                    require_known_state(ctx, rec, "write")
                    atomic_write(fp, spec[n]["full"], os.stat(os.path.join(root, n)).st_mode & 0o7777, root)' 'if False:
                    pass'
mut M02-declaration-not-restored        'atomic_write(os.path.join(root, "config", "carrier_forms.tsv"), cb, 0o644, root)' 'pass'
mut M03-index-dropped                   'body = head + core.rstrip("\n") + "\n\n" + index.rstrip("\n") + "\n"' 'body = head + core.rstrip("\n") + "\n"'
mut M04-qwen-body-differs               'return body.encode("utf-8")

' 'if name == "QWEN.md":
        body = body.replace("Do not edit", "Do not hand-edit")
    return body.encode("utf-8")

'
mut M05-mode-lost                       'rec["carriers"][n]["root_mode"], root)
            if i == 0' '0o644, root)
            if i == 0'
mut M06-check-ignores-content           'if form != "full" and read_bytes(os.path.join(root, n)) != thin_text(root, n, form):' 'if False:'
mut M07-cards-limit-ignored             'if len(thin) > lim:' 'if len(thin) > lim and form != "cards":'
mut M08-index-inside-a-comment          '"\n\n" + index.rstrip("\n") + "\n"' '"\n\n<!--\n" + index.rstrip("\n") + "\n-->\n"'
mut M09-core-truncated                  'body = head + core.rstrip("\n") + ' 'body = head + core.rstrip("\n")[:2000] + '
mut M10-cards-truncated                 '+ cards.rstrip("\n") + "\n"
    return' '+ cards.rstrip("\n")[:5000] + "\n"
    return'
mut M11-failing-carrier-not-restored    '        rb, fb = copies[n]
        fp = os.path.join(root, full_rel(n))
        try:' '        if n == "QWEN.md":
            continue
        rb, fb = copies[n]
        fp = os.path.join(root, full_rel(n))
        try:'
mut M12-extra-row-guard-off             'if extra:' 'if False:'
mut M13-wrong-full-pointer              '% (name, form, full_rel(name))' '% (name, form, full_rel("CLAUDE.md"))'
mut M14-journal-copy-not-verified       'if sha(rb) != ent["root_sha"] or len(rb) != ent["root_bytes"]:' 'if False:'
mut M15-check-ignores-recorded-sha      'if rec is not None and not accept and rec.get("sha256") != sha(data):' 'if False:'
# M16 (emit into the root: `if od == rr`) removed: equivalent mutant, the per-carrier protect check refuses the same emit
mut M17-thin-root-taken-as-full-text    'if looks_thin(data):
            raise Refused("%s is declared `full`' 'if False:
            raise Refused("%s is declared `full`'
mut M18-journal-root-copy-skipped       'atomic_write(os.path.join(jd, n + ".root"), rb, 0o600)' 'pass'
mut M19-lock-removed                    'ctx.lock(shared=(mode == "check"))' 'pass'
mut M20-symlink-root-accepted           'if not regular(rp):' 'if False:'
mut M21-sigterm-handler-removed         'signal.signal(s, _on_signal)' 'pass'
# M22 (emit through a symlink: `if os.path.islink(target)`) removed in round 3: equivalent mutant. The same planted
# links are refused by the regular-file check and the generated-marker check of the emit target (C22d, C22k still
# pass them), and atomic_write replaces a link, it never writes through it (M31 guards that).
mut M23-post-check-removed              'if post.returncode != 0:' 'if False:'
mut M24-check-ignores-journal           'if journal_present(ctx):
                raise Broken("an interrupted' 'if False:
                raise Broken("an interrupted'
mut M25-two-modes-allowed               'if len(modes) != 1:' 'if len(modes) > 2:'
mut M26-timestamp-in-thin-text          'return body.encode("utf-8")

' 'import time; return (body + str(time.time())).encode("utf-8")

'
mut M27-lockstep-removed                'sorted(names) != sorted(CARRIERS)' 'False'
mut M28-partly-full-allowed             'if 0 < nfull < 4:' 'if False:'
mut M29-link-not-restored-on-full       'atomic_link(os.path.join(root, full_rel(n)), "../../" + n, root)' 'pass'
mut M30-recovery-not-run                'if recover(ctx):' 'if False:'
# review round 3: the five reviewer mutants that survived round 2 (RA, RB, RC, RD, RG) and the D1..D3 shapes
mut M31-fixed-temp-name-no-excl         'tmp = tmp_name(path)
    try:
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)' 'tmp = path + ".tmp-cg"
    try:
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)'
mut M32-write-ignores-recorded-sha      'if rec is None or accept:
        return' 'if True:
        return'
mut M33-journal-deleted-after-failed-rb 'if errs:
        raise Broken("rollback incomplete' 'if errs:
        retire_journal(ctx, "undone")
        raise Broken("rollback incomplete'
mut M34-sighup-unhandled                'for s in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(s, _on_signal)' 'for s in (signal.SIGINT, signal.SIGTERM):
        signal.signal(s, _on_signal)'
mut M35-rollback-result-not-verified    'if errs:
        raise Broken("rollback incomplete' 'if False:
        raise Broken("rollback incomplete'
mut M36-state-check-removed             'bad = state_problems(ctx, rec)
    if bad:' 'bad = []
    if bad:'
mut M37-emit-overwrites-foreign-file    'if not looks_thin(head):' 'if False:'
mut M38-journal-json-dropped-last       'key=lambda f: f != "journal.json"' 'key=lambda f: f == "journal.json"'
mut M39-stale-journal-dir-kept          'if rec is None:
        # copies were' 'if False:
        # copies were'
mut M40-declaration-state-not-checked   'if sha(read_bytes(cfg)) not in (rec["cfg_sha"], rec.get("new_cfg_sha")):' 'if False:'
mut M41-rollback-backup-not-kept        'backup_current(ctx, rec, bdest)' 'pass'
mut M42-unrecorded-note-removed         'def note_unrecorded(name):' 'def note_unrecorded(name):
    return'
mut M43-write-no-state-check-at-roots   '            require_known_state(ctx, rec, "write")
            atomic_write(os.path.join(root, n), spec[n]["root"]' '            atomic_write(os.path.join(root, n), spec[n]["root"]'
echo "RESULT: $((n-fails)) of $n mutations killed"
[ "$fails" -eq 0 ]
