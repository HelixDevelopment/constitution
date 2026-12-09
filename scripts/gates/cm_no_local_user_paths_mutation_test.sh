#!/usr/bin/env bash
# cm_no_local_user_paths_mutation_test.sh — paired §1.1 test of CM-NO-LOCAL-USER-PATHS.
#
# ── Purpose ───────────────────────────────────────────────────────────────
# Drives scripts/gates/cm_no_local_user_paths.sh against scratch git
# repositories built in a mktemp directory, with a SYNTHETIC account name
# (HELIX_LOCAL_USER=fixtureacct), so the real account name is never written
# anywhere. Part 1 checks the gate's behaviour case by case (one case per
# form and per container, the exclusion rules, golden-FALSE text, an
# unreadable container). Part 2 runs the same cases against mutated copies
# of the scanner and of the gate; every mutant must change at least one
# case's outcome (killed). A mutant that survives makes this test fail.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_no_local_user_paths_mutation_test.sh
#
# ── Outputs / exit codes ──────────────────────────────────────────────────
#   ok/FAIL line per case, KILLED/SURVIVED per mutant, a RESULT line.
#   0 all cases pass and every mutant is killed · 1 otherwise.
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   Writes only under a mktemp directory, removed on exit. No network.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, git, python3, sed. pdftotext is not needed (no PDF in the cases).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
GATE="$ROOT/scripts/gates/cm_no_local_user_paths.sh"
SCAN="$ROOT/scripts/security/local_user_path_scan.py"
export HELIX_LOCAL_USER=fixtureacct
U=fixtureacct
P5=fixtu

W="$(mktemp -d "${TMPDIR:-/tmp}/cm_nlup_mt.XXXXXX")" || exit 1
cleanup() { [ -d "${W:?}" ] && rm -rf -- "${W:?}"; }
trap cleanup EXIT
export TMPDIR="$W"

mkrepo() { # mkrepo <dir>: a clean repository with an exclusions file
  local d="$1"
  mkdir -p "$d/docs/security" "$d/docs/qa/ev"
  printf '# guide\npath /home/USER/Projects/x\n' >"$d/README.md"
  printf '# glob\treason\titem\n' >"$d/docs/security/local_path_mask_exclusions.tsv"
  git -C "$d" init -q && git -C "$d" add -A && git -C "$d" -c user.name=t -c user.email=t@t commit -qm init
}
addfile() { printf '%b' "$3" >"$1/$2"; git -C "$1" add -A; }
runcase() { # runcase <gate> <scanner> <dir> -> echoes rc
  CM_NO_LOCAL_USER_PATHS_SCANNER="$2" bash "$1" --root "$3" >"$3.out" 2>&1
  echo $?
}

# case table: name | expected rc | setup function
declare -a NAMES EXP
case_setup() { # case_setup <name> <dir>
  local n="$1" d="$2"
  case "$n" in
    clean) : ;;
    exact) addfile "$d" a.md "see /home/$U/Projects/x\n" ;;
    prefix) addfile "$d" a.md "host /home/$P5/Factory/x\n" ;;
    encoded) addfile "$d" a.txt "-home-$U-Projects-c\n" ;;
    run_media) addfile "$d" a.txt "/run/media/$U/DISK\n" ;;
    enc_run_media) addfile "$d" a.tsv "x\t-run-media-$U-DISK\n" ;;
    macos) addfile "$d" a.md "/Users/$U/Library\n" ;;
    json_escaped) addfile "$d" a.json '{"p":"\\/home\\/'"$U"'\\/a"}\n' ;;
    url_encoded) addfile "$d" a.txt "f=%2Fhome%2F$U%2Fa\n" ;;
    tilde) addfile "$d" a.sh "# cd ~$U/w\n" ;;
    user_at) addfile "$d" a.txt "ssh $U@host.example\n" ;;
    utf16) python3 -c "import sys;open(sys.argv[1],'wb').write('x /home/$U/y'.encode('utf-16-le'))" "$d/a.bin"; git -C "$d" add -A ;;
    docx) python3 -c "import zipfile,sys;z=zipfile.ZipFile(sys.argv[1],'w');z.writestr('word/document.xml','<w:t>/home/$U/a</w:t>');z.close()" "$d/a.docx"; git -C "$d" add -A ;;
    gz) python3 -c "import gzip,sys;open(sys.argv[1],'wb').write(gzip.compress(b'/home/$U/b'))" "$d/a.gz"; git -C "$d" add -A ;;
    sqlite) python3 -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute('create table t(v)');c.execute('insert into t values(?)',('/home/$U/c',));c.commit()" "$d/a.db"; git -C "$d" add -A ;;
    mixedcase) addfile "$d" a.md "/home/FixtureAcct/x\n" ;;
    golden_false) addfile "$d" a.md "/home/USER/x -home-USER-P ~USER/x USER@h $U/vasic net.$U.factory user:$U /home/${U}x/y\n" ;;
    excluded_ok) addfile "$d" docs/qa/ev/log.txt "/home/$U/x\n"
      printf 'docs/qa/ev/*\thash-recorded evidence\tCON-584\n' >>"$d/docs/security/local_path_mask_exclusions.tsv"; git -C "$d" add -A ;;
    excluded_no_reason) addfile "$d" docs/qa/ev/log.txt "/home/$U/x\n"
      printf 'docs/qa/ev/*\t\tCON-584\n' >>"$d/docs/security/local_path_mask_exclusions.tsv"; git -C "$d" add -A ;;
    excluded_bad_id) addfile "$d" docs/qa/ev/log.txt "/home/$U/x\n"
      printf 'docs/qa/ev/*\tevidence\tsee later\n' >>"$d/docs/security/local_path_mask_exclusions.tsv"; git -C "$d" add -A ;;
    stale_row) printf 'docs/nowhere/*\tgone\tCON-584\n' >>"$d/docs/security/local_path_mask_exclusions.tsv"; git -C "$d" add -A ;;
    excluded_other_leak) addfile "$d" docs/qa/ev/log.txt "/home/$U/x\n"; addfile "$d" b.md "/home/$U/y\n"
      printf 'docs/qa/ev/*\thash-recorded evidence\tCON-584\n' >>"$d/docs/security/local_path_mask_exclusions.tsv"; git -C "$d" add -A ;;
    bad_zip) printf 'PK\003\004garbage' >"$d/a.docx"; git -C "$d" add -A ;;
  esac
}
CASES="clean:0 exact:1 prefix:1 encoded:1 run_media:1 enc_run_media:1 macos:1 json_escaped:1 url_encoded:1 tilde:1 user_at:1 utf16:1 docx:1 gz:1 sqlite:1 mixedcase:1 golden_false:0 excluded_ok:0 excluded_no_reason:2 excluded_bad_id:2 stale_row:1 excluded_other_leak:1 bad_zip:2"

run_suite() { # run_suite <gate> <scanner> <tag> -> prints outcome vector; returns #mismatches
  local gate="$1" scan="$2" tag="$3" bad=0 vec="" c n e d rc
  for c in $CASES; do
    n="${c%%:*}"; e="${c##*:}"; d="$W/$tag.$n"
    mkrepo "$d" >/dev/null 2>&1
    case_setup "$n" "$d"
    rc="$(runcase "$gate" "$scan" "$d")"
    vec="$vec $n=$rc"
    [ "$rc" = "$e" ] || bad=$((bad + 1))
    [ "$tag" = base ] && { [ "$rc" = "$e" ] && echo "ok   $n rc=$rc" || echo "FAIL $n rc=$rc expected=$e"; }
  done
  echo "$vec" >"$W/$tag.vec"
  return "$bad"
}

echo "== part 1: gate behaviour (synthetic account name)"
run_suite "$GATE" "$SCAN" base; base_bad=$?

echo "== part 2: mutants"
mut() { # mut <id> <file:scanner|gate> <python replace old> <new>
  local id="$1" which="$2" old="$3" new="$4" g="$GATE" s="$SCAN"
  cp "$SCAN" "$W/$id.scan.py"; cp "$GATE" "$W/$id.gate.sh"
  local tgt="$W/$id.scan.py"; [ "$which" = gate ] && tgt="$W/$id.gate.sh"
  python3 - "$tgt" "$old" "$new" <<'PYEOF' || { echo "MUTANT-APPLY-FAILED $id"; return 1; }
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if old not in s:
    sys.exit(1)
open(p, "w").write(s.replace(old, new, 1))
PYEOF
  run_suite "$W/$id.gate.sh" "$W/$id.scan.py" "$id" >/dev/null
  if [ "$(cat "$W/$id.vec")" != "$(cat "$W/base.vec")" ]; then echo "KILLED   $id"; return 0; fi
  echo "SURVIVED $id"; return 1
}
surv=0
mut M1_drop_prefix_form scanner '    ("prefix", r"(?<![" + WORDCH + r"])home/(?P<u>{P})(?![" + WORDCH + r"])"),' '' || surv=$((surv+1))
mut M2_no_sqlite_layer scanner 'if buf.startswith(b"SQLite format 3\x00"):' 'if False:' || surv=$((surv+1))
mut M3_exclude_everything scanner '    return any(fnmatch.fnmatchcase(rel, g) for g in globs)' '    return True' || surv=$((surv+1))
mut M4_no_stale_check scanner '    return 1 if (hits or stale) else 0' '    return 1 if hits else 0' || surv=$((surv+1))
mut M5_mask_noop scanner '            text = text[:s] + PLACEHOLDER + text[e:]' '            pass' || surv=$((surv+1))
mut M6_no_utf16_layer scanner '        if self.u16 in low:' '        if False:' || surv=$((surv+1))
mut M7_reason_optional scanner 'if len(parts) < 3 or not all(p.strip() for p in parts[:3]):' 'if len(parts) < 3:' || surv=$((surv+1))
mut M8_gate_blind_is_pass gate '  *) blind "scanner rc=$src' '  *) echo "VERDICT: PASS"; exit 0; blind "scanner rc=$src' || surv=$((surv+1))
mut M11_no_pdf_text_layer scanner '        if buf.startswith(b"%PDF"):' '        if False:' || surv=$((surv+1))
mut M12_no_zip_layer scanner '        if buf[:4] == b"PK\x03\x04":' '        if False:' || surv=$((surv+1))
mut M9_case_sensitive scanner '        out.append((name, re.compile(rx, re.I)))' '        out.append((name, re.compile(rx)))' || surv=$((surv+1))
mut M10_gate_ignores_exclusions gate ' --exclusions "$EXCL" --files-from "$TMPD/files.list"' ' --files-from "$TMPD/files.list"' || surv=$((surv+1))

echo "RESULT base_mismatches=$base_bad survived_mutants=$surv"
[ "$base_bad" -eq 0 ] && [ "$surv" -eq 0 ]
