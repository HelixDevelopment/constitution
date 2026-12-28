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
                    ctx.put(full_rel(n), spec[n]["full"], rec["carriers"][n]["root_mode"], known[full_rel(n)])' 'if False:
                    pass'
mut M02-declaration-not-restored        'ctx.put("config/carrier_forms.tsv", cb, 0o644, known["config/carrier_forms.tsv"])' 'pass'
mut M03-index-dropped                   'body = head + core.rstrip("\n") + "\n\n" + index.rstrip("\n") + "\n"' 'body = head + core.rstrip("\n") + "\n"'
mut M04-qwen-body-differs               'return body.encode("utf-8")

' 'if name == "QWEN.md":
        body = body.replace("Do not edit", "Do not hand-edit")
    return body.encode("utf-8")

'
mut M05-mode-lost                       'ctx.put(n, spec[n]["root"], rec["carriers"][n]["root_mode"], known[n])' 'ctx.put(n, spec[n]["root"], 0o644, known[n])'
mut M06-check-ignores-content           'if form != "full" and read_bytes(os.path.join(root, n)) != thin_text(root, n, form):' 'if False:'
mut M07-cards-limit-ignored             'if len(thin) > lim:' 'if len(thin) > lim and form != "cards":'
mut M08-index-inside-a-comment          '"\n\n" + index.rstrip("\n") + "\n"' '"\n\n<!--\n" + index.rstrip("\n") + "\n-->\n"'
mut M09-core-truncated                  'body = head + core.rstrip("\n") + ' 'body = head + core.rstrip("\n")[:2000] + '
mut M10-cards-truncated                 '+ cards.rstrip("\n") + "\n"
    return' '+ cards.rstrip("\n")[:5000] + "\n"
    return'
mut M11-failing-carrier-not-restored    '        rb, fb = copies[n]
        try:' '        if n == "QWEN.md":
            continue
        rb, fb = copies[n]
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
mut M29-link-not-restored-on-full       'ctx.put_link(full_rel(n), "../../" + n, known[full_rel(n)])' 'pass'
mut M30-recovery-not-run                'if recover(ctx):' 'if False:'
# review round 3: the five reviewer mutants that survived round 2 (RA, RB, RC, RD, RG) and the D1..D3 shapes
mut M31-fixed-temp-name-no-excl         'tmp = tmp_name(path)
    keep = []
    try:
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)' 'tmp = path + ".tmp-cg"
    keep = []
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
mut M37-emit-overwrites-foreign-file    'if cur not in (thin_text(root, n, "core"), thin_text(root, n, "cards")):' 'if False:'
mut M38-journal-json-dropped-last       'key=lambda f: f != "journal.json"' 'key=lambda f: f == "journal.json"'
mut M39-stale-journal-dir-kept          'if rec is None:
        # copies were' 'if False:
        # copies were'
mut M40-declaration-state-not-checked   'if "sha:" + sha(cfg_old) != ctx.snap.get("cfg"):' 'if False:'
mut M41-rollback-backup-not-kept        'backup_current(ctx, rec, bdest)' 'pass'
mut M42-unrecorded-note-removed         'def note_unrecorded(name):' 'def note_unrecorded(name):
    return'
mut M43-write-no-state-check-at-roots   '            require_known_state(ctx, rec, "write")
            ctx.put(n, spec[n]["root"]' '            ctx.put(n, spec[n]["root"]'
# review round 4 (PR #151 round 3, N1..N7): the seven reviewer mutants R3A..R3G and the structural shapes of the
# compare-and-swap write path (own mutants N01..N22)
mut R3A-fulltext-file-state-unchecked   'fb = read_bytes(fp)
                if "sha:" + sha(fb) != snap["full"]:' 'fb = read_bytes(fp)
                if False:'
mut R3B-link-target-unchecked           'if "link:" + os.readlink(fp) != snap["full"]:' 'if False:'
mut R3C-pruning-keeps-none              'for d in mine[:-KEEP_BACKUPS]:' 'for d in mine:'
mut R3D-abandon-deletes-copies          'os.rename(ctx.jdir, dest)
    print("carrier_generate: the journal was moved to' 'os.rename(ctx.jdir, dest)
    drop_journal(dest)
    print("carrier_generate: the journal was moved to'
mut R3E-no-check-before-links           'pause_point("before-links")
        require_known_state(ctx, rec, "write")' 'pause_point("before-links")'
mut R3E2-no-check-before-declaration    'pause_point("before-declaration")
        require_known_state(ctx, rec, "write")' 'pause_point("before-declaration")'
mut R3F-abandon-without-lock            'ctx.lock(shared=False)
            abandon_journal(ctx)' 'abandon_journal(ctx)'
mut R3G-retire-drops-journal-first      'os.rename(jd, dest)
    except OSError as exc:
        if exc.errno != errno.EXDEV:
            raise
        part' 'drop_journal(jd)
        os.rename(jd, dest)
    except OSError as exc:
        if exc.errno != errno.EXDEV:
            raise
        part'
mut N01-root-snapshot-unchecked         'if snap is None or "sha:" + sha(rb) != snap["root"]:' 'if False:'
mut N02-swap-precheck-removed           'if cur not in expect:
        raise Changed(unknown_msg(path, cur.split(":")[0]))' 'if False:
        pass'
mut N03-displaced-file-unchecked        '        if displaced in expect:
            keep.remove(tmp)' '        if True:
            keep.remove(tmp)'
mut N04-exchange-not-undone             '        try:
            _renameat2(tmp, path, RENAME_EXCHANGE)
        except (OSError, AttributeError) as exc:' '        try:
            pass
        except (OSError, AttributeError) as exc:'
mut N05-put-without-expect              'atomic_write(os.path.join(self.root, rel), data, mode, self.root, expect,' 'atomic_write(os.path.join(self.root, rel), data, mode, self.root, None,'
mut N06-put-link-without-expect         'atomic_link(os.path.join(self.root, rel), target, self.root, expect,' 'atomic_link(os.path.join(self.root, rel), target, self.root, None,'
mut N07-rollback-dir-per-attempt        'rec.get("pid", 0))
    return bd' 'rec.get("pid", 0)) + "-" + str(time.time_ns())
    return bd'
mut N08-temps-not-cleaned-by-recover    'clean_temps(ctx, rec)
    if not journal_present(ctx):' 'if not journal_present(ctx):'
mut N09-temp-deleted-without-copy       'keep_copy(p, read_bytes(p))' 'pass'
mut N10-emit-into-other-checkout        'if os.path.isdir(od) and is_other_checkout(od):' 'if False:'
mut N11-changed-tail-always-nothing     'if not ctx.changed:
        return "Nothing was overwritten by this run."' 'if True:
        return "Nothing was overwritten by this run."'
mut N12-abandoned-hint-empty            'if not ab:
        return ""' 'if True:
        return ""'
mut N13-exdev-fallback-removed          'if exc.errno != errno.EXDEV:
            raise' 'if True:
            raise'
mut N14-known-states-miss-fulltext-sha  'fk = {"sha:" + ent["fulltext_sha"], "link:../../" + n}' 'fk = {"link:../../" + n}'
mut N15-fingerprint-follows-links       'if os.path.islink(path):
            return "link:" + os.readlink(path)' 'if False:
            return "link:" + os.readlink(path)'
mut N16-emit-without-expect             'thin_text(root, n, form), 0o644, expect=expect[n])' 'thin_text(root, n, form), 0o644)'
mut N17-leftover-keeps-temp-name        '.replace("/", "__").lstrip(".").replace(".cg-", ".leftover-")' '.replace("/", "__")'
# N18 (the state check at the start of the write) is EQUIVALENT and removed: every replace of the write is preceded by its
# own full require_known_state() call (the full-text loop, each root, the links, the declaration), so the start check
# never changes an outcome; C53 pins the observable behaviour (nothing replaced when the declaration was edited).
mut N19-abandoned-is-prunable           'PRUNABLE = ("done", "undone", "rollback")' 'PRUNABLE = ("done", "undone", "rollback", "abandoned", "leftover")'
mut N20-plan-without-snapshot-of-roots  'snap[name] = {"root": "sha:" + sha(rb), "full": fpf}' 'snap[name] = {"root": "sha:" + sha(b"x"), "full": fpf}'
mut N21-cfg-snapshot-not-recorded       'snap["cfg"] = "sha:" + sha(raw)' 'snap["cfg"] = "sha:" + sha(b"")'
mut N22-wait-state-ignored-after-swap   '        if cur == "absent":
            return
        keep.append(tmp)' '        if True:
            return
        keep.append(tmp)'
mut N23-backup-dir-temps-kept           'if TEMP_RE.match(f) and fingerprint(os.path.join(sd, f)).startswith("sha:"):' 'if False:'
# ---- round 2: the twelve mutants of the independent review of round 1 (RV1..RV12), and mutants of the round-2 code
mut RV1-rollback-fulltext-copy-unverified   'if sha(ft) != ent["fulltext_sha"] or len(ft) != ent["fulltext_bytes"]:' 'if False:'
mut RV2-rollback-fullfile-copy-unverified   'if sha(fb) != ent["full_sha"] or len(fb) != ent["full_bytes"]:' 'if False:'
mut RV3-rollback-loses-root-mode            'ctx.put(n, rb, ent["root_mode"], known[n])
                ctx.put_link' 'ctx.put(n, rb, 0o600, known[n])
                ctx.put_link'
mut RV4-signals-live-during-rollback        'signal.signal(s, signal.SIG_IGN) for s in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)}' 'signal.getsignal(s) for s in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)}'
mut RV5-no-fallback-on-EINVAL-ENOSYS       'if exc.errno in (errno.ENOSYS, errno.EINVAL, errno.EOPNOTSUPP):' 'if False:'
mut RV6-fallback-silent                     'if not getattr(swap_in, "noted", False):' 'if False:'
mut RV7-write-through-outside-root          'if root is not None and not inside(root, d):
        raise Broken("%s resolves outside %s: refused" % (d, root))
    tmp = tmp_name(path)
    keep = []
    try:
        fd' 'if False:
        pass
    tmp = tmp_name(path)
    keep = []
    try:
        fd'
mut RV8-free-space-check-off                'if space_free(d) < need:' 'if False:'
mut RV9-journal-of-another-tree-accepted    'if real(rec.get("root", "")) != real(ctx.root):' 'if False:'
mut RV10-no-fsync-of-file-data              '            os.fsync(fd)
            os.fchmod' '            os.fchmod'
mut RV11-undo-failure-drops-displaced-file  'except (OSError, AttributeError) as exc:
            raise Broken(' 'except (OSError, AttributeError) as exc:
            keep.remove(tmp)
            raise Broken('
mut RV12-no-NOREPLACE-for-absent-target     'RENAME_NOREPLACE if cur == "absent" else RENAME_EXCHANGE' '0 if cur == "absent" else RENAME_EXCHANGE'
mut R2-F1-thin-root-check-off               'if sha(rb) in known:
        return' 'if True:
        return'
mut R2-F1-accept-root-flag-ignored          'if not accept_root:
        raise Refused(' 'if False:
        raise Refused('
mut R2-F1-copy-of-root-not-kept             'atomic_write(os.path.join(keep_dir, n + ".root"), data, 0o600)' 'pass'
mut R2-F1-replaced-dir-prunable             'PRUNABLE = ("done", "undone", "rollback")' 'PRUNABLE = ("done", "undone", "rollback", "replaced")'
mut R2-F1-last-root-not-recorded            'carriers[n]["root_sha256"] = rec["carriers"][n]["new_root_sha"]' 'pass'
mut R2-F2-signals-not-held-back             'held = signal.pthread_sigmask(signal.SIG_BLOCK, _SIGS)' 'held = signal.pthread_sigmask(signal.SIG_BLOCK, [])'
mut R2-F2-displaced-not-kept                'keep.append(tmp)
        displaced = fingerprint(tmp)' 'displaced = fingerprint(tmp)'
mut R2-F2-undo-result-not-checked           'if back == own:' 'if True:'
mut R2-F6-replace-not-reported              'if on_swap:
            on_swap()
        if cur == "absent":' 'if False:
            on_swap()
        if cur == "absent":'
mut R2-F6-undo-not-reported                 'if on_undo:
            on_undo()' 'if False:
            on_undo()'
mut R2-F7-retention-over-all-kinds          'and m.group(1) == kind]' 'and m.group(1) in PRUNABLE]'
mut R2-F8-journal-dir-entry-not-fsynced     'fsync_dir(ctx.gitdir)   # the directory entry of the journal is durable before any root file is replaced' 'pass'
mut R3-Q1-link-drops-kept-displaced-file '"link:" + os.path.basename(path), keep, on_swap, on_undo)
        fsync_dir(d)
    except BaseException as exc:
        note_kept(exc, keep)
        raise
    finally:
        if not keep:' '"link:" + os.path.basename(path), keep, on_swap, on_undo)
        fsync_dir(d)
    except BaseException as exc:
        note_kept(exc, keep)
        raise
    finally:
        if True:'
mut R3-Q2-write-drops-kept-displaced-file '"replace:" + os.path.basename(path), keep, on_swap, on_undo)
        fsync_dir(d)
    except BaseException as exc:
        note_kept(exc, keep)
        raise
    finally:
        if not keep:' '"replace:" + os.path.basename(path), keep, on_swap, on_undo)
        fsync_dir(d)
    except BaseException as exc:
        note_kept(exc, keep)
        raise
    finally:
        if True:'
mut R3-Q3-sighup-not-held '_SIGS = (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)' '_SIGS = (signal.SIGINT, signal.SIGTERM)'
mut R3-Q4-signal-mask-never-restored '        signal.pthread_sigmask(signal.SIG_SETMASK, held)' '        pass'
mut R3-Q5-recorded-root-not-accepted '    if rec:
        known.add(rec)' '    if False:
        known.add(rec)'
mut R3-Q6-only-last-noted-root-kept 'ctx.unknown_root[name] = rb' 'ctx.unknown_root = {name: rb}'
mut R3-Q7-emit-without-expect 'expect=expect[n])' 'expect=None)'
mut R3-Q8-fallback-replace-not-reported '            os.replace(tmp, path)
            if on_swap:
                on_swap()' '            os.replace(tmp, path)'
mut R3-N1-write-does-not-note-kept-files '    except BaseException as exc:
        note_kept(exc, keep)
        raise
    finally:
        if not keep:
            try:
                os.unlink(tmp)
            except OSError:
                pass
    back = read_bytes(path)' '    except BaseException as exc:
        pass
        raise
    finally:
        if not keep:
            try:
                os.unlink(tmp)
            except OSError:
                pass
    back = read_bytes(path)'
mut R3-N1-final-message-omits-kept-files '        if kept:
            msg +=' '        if False:
            msg +='
mut R3-N1-check-wording-says-removes 'copies each one whose bytes the journal does not know to a never-pruned leftover directory and then removes it' 'removes them'
mut R3-N5-contradicting-tail 'no other file was touched "
            "by this run.' 'the file(s) named above were "
            "not touched.'
echo "RESULT: $((n-fails)) of $n mutations killed"
[ "$fails" -eq 0 ]
