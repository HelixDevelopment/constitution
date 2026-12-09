#!/usr/bin/env bash
# cm_no_local_user_paths_mutation_test.sh — paired §1.1 test of CM-NO-LOCAL-USER-PATHS.
#
# ── Purpose ───────────────────────────────────────────────────────────────
# Proves that scripts/gates/cm_no_local_user_paths.sh and its scanner
# scripts/security/local_user_path_scan.py decide correctly through their
# real invocation path, and that each guarded behaviour is load-bearing.
# Every case builds a scratch git repository in a mktemp directory and uses a
# SYNTHETIC account name (fixtureacct), passed with --local-user, so the real
# account name is never written anywhere.
#
#   Part 1 — cases, each with a declared expected outcome:
#     gate cases   one per declared form, per byte layer, per container, the
#                  path layer, symlinks (target text holding the name, a
#                  clean link, an excluded link, a tree without .git),
#                  golden-FALSE text, the exclusion rules, an unopenable
#                  container and an unreadable file;
#     ctl cases    fault injection: a copy of the scanner is patched to lie
#                  (wrong exit code, broken or incomplete JSON, a scanner
#                  that ignores the name it is given, a golden-FALSE hit);
#                  every one must turn the gate BLIND, never PASS or FAIL;
#     s cases      the scanner on its own: usage errors, a crash, masking of
#                  two occurrences, mask-db on a plain and on an engine-owned
#                  database, mask-files on a link and through a linked
#                  directory (the file outside the tree must not change).
#     A BLIND or usage outcome must also carry its declared reason (suffix
#     ~why; another reason gives ~other). Any outcome gains +leak if the run
#     printed the synthetic name (the name must never be printed).
#   Part 2 — mutants. Each mutant edits ONE exact source string of a copy of
#     the gate or the scanner; the edit fails loudly unless the string occurs
#     exactly once. A mutant is KILLED when any case's outcome differs from
#     the expected one. The cases a mutant is expected to break (its hint) run
#     first, then the rest, so a killed mutant usually costs one case; the
#     verdict does not depend on that order.
#     Round 4 adds the reviewer's mutants RV2-RV5 and RV7-RV10 (rebuilt from the
#     round-3 review's one-line descriptions; the review did not keep their
#     exact source strings) and the class mutants R4a-R4q.
#     Not run, declared redundant: RV6 (O_NOFOLLOW off on the read in mask-files;
#     the islink check runs first, so only a check-to-use race tells them apart),
#     dropping the fsync calls of write_atomic (a crash is not reproducible in a
#     test), dropping the secure_delete read-back (the pragma is always honoured
#     by SQLite 3.46.1, so the BLIND branch cannot be reached) and dropping the
#     SKIP-NOT-OWNER check (a test cannot create a file owned by another user).
#     Not run, declared equivalent: dropping the URL-safe base64 variant. For
#     a name in [A-Za-z0-9._-] the base64 of "home/<name>" never holds '+' or
#     '/', so both alphabets give the same needles (checked over every 3-byte
#     group of that set plus '/': 0 of 287496 groups encode to '+' or '/').
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_no_local_user_paths_mutation_test.sh [--cases-only] [--jobs N]
#   --cases-only  run part 1 only.
#   --jobs N      parallel jobs (default: a quarter of the CPUs, 2..6; 1 when the host load is at
#                 or above half the CPUs or CPU pressure avg10 is 20 or more).
#   The file can also be sourced (bash): it then defines its functions and
#   runs nothing, so a caller can run the same cases against another gate by
#   redefining gate_cmd.
#
# ── Outputs / exit codes ──────────────────────────────────────────────────
#   ok/FAIL line per case, KILLED/SURVIVED line per mutant, a RESULT line.
#   0 every case as expected and every mutant killed · 1 otherwise ·
#   2 the harness itself could not run (git, python3 or pdftotext missing,
#   or the fixture writer failed) · 64 usage.
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   Writes only under a mktemp directory, removed on exit. No network.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash >= 4.3 (wait -n), git, python3 (>= 3.14), pdftotext (poppler),
#   sha256sum, nproc.
set -uo pipefail

MT_HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MT_ROOT="$(cd "$MT_HERE/../.." && pwd)"
GATE_SRC="$MT_ROOT/scripts/gates/cm_no_local_user_paths.sh"
SCAN_SRC="$MT_ROOT/scripts/security/local_user_path_scan.py"
U=fixtureacct
P5=fixtu
GATE_REL=scripts/gates/cm_no_local_user_paths.sh
SCAN_REL=scripts/security/local_user_path_scan.py

# ── cases: name:expected ──────────────────────────────────────────────────
CASES="clean:0 exact:1 prefix:1 encoded:1 systemd_unit:1 underscore:1 run_media:1
enc_run_media:1 macos:1 windows:1 windows_json:1 tmp_dir:1 mnt_volume:1 mnt_direct:1
shell_var:1 json_escaped:1 url_encoded:1 url_double:1 html_dec:1 html_hex:1 html_sol:1
split_py:1 split_json:1 split_media:1 tilde:1 user_at:1 wrapped:1 path_name:1
utf16:1 utf16be:1 utf32:1 utf32be:1 base64_a0:1 base64_a1:1 base64_a2:1 hex:1 hex_upper:1
docx:1 zipname:1 gz:1 xz:1 bz9:1 bz1:1 zst:1 sqlite:1 pdf_text:1 pdf_inflate:1
mixedcase:1 sevenz:2~why golden_false:0 excluded_ok:0 excluded_no_reason:2~why
excluded_bad_id:2~why stale_row:1 excluded_other_leak:1 excluded_path:1 bad_zip:2~why
unreadable:2~why
ctl_name_ignored:2~why ctl_rc_lie:2~why ctl_posjson_garbage:2~why ctl_pos_missing_form:2~why
ctl_golden_fires:2~why ctl_rc0_lie_leak:2~why ctl_rc1_lie_clean:2~why
s_unreadable:2~why s_missing_value:64~why s_unknown_opt:64~why s_files_from_missing:2~why
s_mask_two:m0s0l0 s_maskdb_engine:2same s_maskdb_plain:0s0 s_help:h0n64
symlink_leak:1 symlink_clean:0 symlink_excluded:0 symlink_nogit:1 ctl_pos_no_symlink:2~why
s_mask_symlink:m0same~why s_mask_parent_link:m0same~why
ctx_two_prefix:1 ctx_edge:1 label_prefix:1 home_dslash:1 home_dot:1 tmp_private_p5:1
tmp_private_full:1 pdf_joined:1 nonascii_name:1 gitlink:0 ambient_env:1 gate_tmp_clean:0e
excluded_clean_row:1 s_scan_empty:2~why s_scan_missing:2~why s_mask_hardlink:m0samel0
s_mask_mode:m0p640 s_mask_excl:m0same~why s_mask_excl_dot:m0same~why s_mask_excl_abs:m0same~why
s_mask_binary:m0same~why s_maskdb_residue:0r0 ctl_pos_no_joined:2~why ctl_pos_no_pdftext:2~why
s_maskdb_hardlink:2same~why
s_maskdb_wal_hardlink:2same~why s_maskdb_shm_hardlink:2same~why s_maskdb_journal_hardlink:2same~why
s_maskdb_wal_symlink:2same~why s_maskdb_wal_broken:0same s_maskdb_symlink:2same~why
s_scan_outside:2~why s_mask_nul:m0same~why tmp_systemd_long:1 ctx_far_form:1 ctx_piece:1
stale_row_name:1 s_maskdb_ident:0 s_mask_fifo:m0~why
gate_blind_excl:2~why gate_blind_scanner:2~why s_usage_name:64
dbl_json:1 dbl_url:1 dbl_html:1 dbl_win:1 dbl_shell:1"

# the reason a BLIND or usage outcome must carry (a substring of the output)
declare -A WHY=(
  [sevenz]="container not opened" [excluded_no_reason]="lacks glob, reason or item id"
  [excluded_bad_id]="item id is not an id" [bad_zip]="zip unreadable"
  [unreadable]="unreadable file" [s_unreadable]="unreadable file"
  [s_files_from_missing]="unexpected FileNotFoundError"
  [s_missing_value]="needs a value" [s_unknown_opt]="unknown option"
  [ctl_name_ignored]="negative control (fabricated name)"
  [ctl_rc_lie]="positive control: scanner rc=0"
  [ctl_posjson_garbage]="positive control: no verdict"
  [ctl_pos_missing_form]="positive control: MISSING tilde"
  [ctl_golden_fires]="golden-FALSE control"
  [ctl_rc0_lie_leak]="contradicts its JSON" [ctl_rc1_lie_clean]="contradicts its JSON"
  [ctl_pos_no_symlink]="positive control: MISSING layer:symlink"
  [s_mask_symlink]="SKIP-SYMLINK a.md" [s_mask_parent_link]="SKIP-OUTSIDE-ROOT sub/a.md"
  [s_scan_empty]="no file scanned" [s_scan_missing]="listed path missing"
  [s_mask_excl]="SKIP-EXCLUDED docs/qa/ev/log.txt" [s_mask_excl_dot]="SKIP-EXCLUDED docs/qa/ev/log.txt"
  [s_mask_excl_abs]="SKIP-EXCLUDED docs/qa/ev/log.txt" [s_mask_binary]="SKIP-BINARY a.pdf"
  [ctl_pos_no_joined]="positive control: MISSING container:joined.pdf"
  [ctl_pos_no_pdftext]="positive control: MISSING container:doc.pdf"
  [s_maskdb_hardlink]="refusing a database with 2 hard links"
  [s_maskdb_wal_hardlink]="sidecar -wal has 2 hard links" [s_maskdb_shm_hardlink]="sidecar -shm has 2 hard links"
  [s_maskdb_journal_hardlink]="sidecar -journal has 2 hard links" [s_maskdb_wal_symlink]="sidecar -wal is a symlink"
  [s_maskdb_symlink]="refusing a database path that is a symlink"
  [s_scan_outside]="listed path outside the root" [s_mask_nul]="SKIP-BINARY a.bin"
  [s_mask_fifo]="SKIP-NOT-REGULAR p.fifo"
  [gate_blind_excl]="exclusions file missing" [gate_blind_scanner]="scanner missing"
)

# ── fault patches for the ctl cases (applied to a copy of the scanner) ─────
CTL_HEAD='def cmd_scan(args, sc):'
ctl_wrapper() { # ctl_wrapper <fault line> -> the replacement text for CTL_HEAD
  printf '%s\n' 'def cmd_scan(args, sc):' \
    '    jo = args[args.index("--json") + 1] if "--json" in args else ""' \
    '    rt = args[args.index("--root") + 1] if "--root" in args else ""' \
    '    ex = "--exclusions" in args' \
    '    rc = _cmd_scan0(args, sc)' \
    "    $1" \
    '    return rc' '' '' 'def _cmd_scan0(args, sc):'
}
ctl_fault() { # ctl_fault <case> -> "old<TAB>new" edit for the scanner copy
  case "$1" in
    ctl_name_ignored)
      printf '%s\t%s' '    u = os.environ.get("HELIX_LOCAL_USER") or ""' "    u = \"$U\"" ;;
    ctl_rc_lie) printf '%s\t%s' "$CTL_HEAD" "$(ctl_wrapper 'rc = 0')" ;;
    ctl_posjson_garbage)
      printf '%s\t%s' "$CTL_HEAD" "$(ctl_wrapper 'if jo.endswith("pos.json"): open(jo, "w").write("{")')" ;;
    ctl_pos_missing_form)
      printf '%s\t%s' "$CTL_HEAD" "$(ctl_wrapper 'if jo.endswith("pos.json"): d = json.load(open(jo)); d["hits"] = [h for h in d["hits"] if h["form"] != "tilde"]; json.dump(d, open(jo, "w"))')" ;;
    ctl_golden_fires) printf '%s\t%s' "$CTL_HEAD" "$(ctl_wrapper 'if rt.endswith("/fx/neg"): rc = 1')" ;;
    ctl_rc0_lie_leak) printf '%s\t%s' "$CTL_HEAD" "$(ctl_wrapper 'if ex: rc = 0')" ;;
    ctl_rc1_lie_clean) printf '%s\t%s' "$CTL_HEAD" "$(ctl_wrapper 'if ex: rc = 1')" ;;
    ctl_pos_no_symlink)
      printf '%s\t%s' "$CTL_HEAD" "$(ctl_wrapper 'if jo.endswith("pos.json"): d = json.load(open(jo)); d["hits"] = [h for h in d["hits"] if "!symlink" not in h["file"]]; json.dump(d, open(jo, "w"))')" ;;
    # the positive control must reach each PDF text layer through its own layer
    ctl_pos_no_joined)
      printf '%s\t%s' "$CTL_HEAD" "$(ctl_wrapper 'if jo.endswith("pos.json"): d = json.load(open(jo)); d["hits"] = [h for h in d["hits"] if h["layer"] != "pdftotext-joined"]; json.dump(d, open(jo, "w"))')" ;;
    ctl_pos_no_pdftext)
      printf '%s\t%s' "$CTL_HEAD" "$(ctl_wrapper 'if jo.endswith("pos.json"): d = json.load(open(jo)); d["hits"] = [h for h in d["hits"] if h["layer"] != "pdftotext"]; json.dump(d, open(jo, "w"))')" ;;
  esac
}

# replace_once <file> <old> <new>: edit exactly one occurrence, else exit 3
replace_once() {
  python3 -I - "$1" "$2" "$3" <<'PYEOF'
import sys
p, old, new = sys.argv[1:4]
s = open(p, encoding="utf-8").read()
if s.count(old) != 1:
    sys.exit(3)
open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))
PYEOF
}

mktools() { # mktools <dir> [<gate-src> <scanner-src>]
  mkdir -p "$1/scripts/gates" "$1/scripts/security"
  cp "${2:-$GATE_SRC}" "$1/$GATE_REL"
  cp "${3:-$SCAN_SRC}" "$1/$SCAN_REL"
}

# gate_cmd <tools> <repo>: the gate's real invocation; a caller may redefine it
gate_cmd() { bash "$1/$GATE_REL" --root "$2" --local-user "$U"; }
scan_cmd() { HELIX_LOCAL_USER="$U" python3 -I "$1/$SCAN_REL" "${@:2}"; }

mkrepo() { # a clean repository with an exclusions file
  mkdir -p "$1/docs/security" "$1/docs/qa/ev"
  printf '# guide\npath /home/USER/Projects/x\n' >"$1/README.md"
  printf '# glob\treason\titem\n' >"$1/docs/security/local_path_mask_exclusions.tsv"
  git -C "$1" init -q
}
wr() { mkdir -p "$(dirname "$1/$2")"; printf '%s\n' "$3" >"$1/$2"; }
# wb DIR REL EXPR: write the bytes of a fixed Python expression from the CASES table of this
# file (eval runs only expressions written here, never input from outside the test).
wb() { python3 -I -c 'import sys, base64; U = sys.argv[3]; open(sys.argv[1], "wb").write(eval(sys.argv[2]))' "$1/$2" "$3" "$U"; }
cpfx() { cp "$MT_W/fx/pos/$1" "$2/$3"; }
excl() { printf '%s\n' "$2" >>"$1/docs/security/local_path_mask_exclusions.tsv"; }

# leak_check FILE -> LEAK or CLEAN. A leak is the synthetic name or any piece of it
# of 5 or more characters (case-insensitive). A line that is a verbatim line of the
# unmutated gate or scanner source (help text, for example) is the tools' own text,
# not data, and is skipped (§11.4.201(7)(a) carrier).
leak_check() {
  python3 -I - "$1" "$U" "$GATE_SRC" "$SCAN_SRC" <<'PYEOF'
import sys
out, u, *srcs = sys.argv[1:]
own = set()
for s in srcs:
    own |= {l.strip() for l in open(s, encoding="utf-8", errors="replace") if l.strip()}
u = u.lower()
pieces = {u[i:j] for i in range(len(u)) for j in range(i + 5, len(u) + 1)}
for line in open(out, encoding="utf-8", errors="replace"):
    if line.strip() in own:
        continue
    low = line.lower()
    if any(p in low for p in pieces):
        print("LEAK"); sys.exit(0)
print("CLEAN")
PYEOF
}

# mkpdf_joined OUT: a PDF whose text layer holds the name only across two lines
mkpdf_joined() {
  python3 -I - "$1" "$U" <<'PYEOF'
import sys
out, u = sys.argv[1], sys.argv[2]
body = ("BT /F1 12 Tf 10 70 Td (/home/%s) Tj 0 -20 Td (%s/joined) Tj ET" % (u[:3], u[3:])).encode()
objs = [b"<< /Type /Catalog /Pages 2 0 R >>", b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 600 100] /Contents 4 0 R "
        b"/Resources << /Font << /F1 5 0 R >> >> >>",
        b"<< /Length %d >>\nstream\n" % len(body) + body + b"\nendstream",
        b"<< /Type /Font /Subtype /Type1 /BaseFont /Courier >>"]
pdf = b"%PDF-1.4\n"
offs = []
for i, o in enumerate(objs, 1):
    offs.append(len(pdf)); pdf += b"%d 0 obj\n" % i + o + b"\nendobj\n"
x = len(pdf)
pdf += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1)
pdf += b"".join(b"%010d 00000 n \n" % o for o in offs)
pdf += b"trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objs) + 1, x)
open(out, "wb").write(pdf)
PYEOF
}

case_setup() { # case_setup <name> <repo>
  local n="$1" d="$2"
  case "$n" in
    clean|ctl_name_ignored|ctl_rc_lie|ctl_posjson_garbage|ctl_pos_missing_form|ctl_golden_fires|ctl_rc1_lie_clean|ctl_pos_no_symlink|ctl_pos_no_joined|ctl_pos_no_pdftext) : ;;
    exact|ctl_rc0_lie_leak) wr "$d" a.md "see /home/$U/Projects/x" ;;
    prefix) wr "$d" a.md "host /home/$P5/Factory/x" ;;
    encoded) wr "$d" a.txt "-home-$U-Projects-c" ;;
    systemd_unit) wr "$d" a.txt "unit home-$U-Projects.mount" ;;
    underscore) wr "$d" a.txt "db home_${U}_Projects.sqlite" ;;
    run_media) wr "$d" a.txt "/run/media/$U/DISK" ;;
    enc_run_media) wr "$d" a.tsv $'x\t-run-media-'"$U"'-DISK' ;;
    macos) wr "$d" a.md "/Users/$U/Library" ;;
    windows) wr "$d" a.txt 'C:\Users\'"$U"'\AppData' ;;
    windows_json) wr "$d" a.json '{"p": "C:\\Users\\'"$U"'\\x"}' ;;
    tmp_dir) wr "$d" a.txt "/tmp/$U/work" ;;
    mnt_volume) wr "$d" a.txt "/mnt/DATA7TB/$U/x" ;;
    mnt_direct) wr "$d" a.txt "/mnt/$U/x" ;;
    shell_var) wr "$d" a.sh 'P="$H/'"$U"'/x"' ;;
    json_escaped) wr "$d" a.json '{"p":"\/home\/'"$U"'\/a"}' ;;
    url_encoded) wr "$d" a.txt "f=%2Fhome%2F$U%2Fa" ;;
    url_double) wr "$d" a.txt "f=%252Fhome%252F$U%252Fa" ;;
    html_dec) wr "$d" a.html "&#47;home&#47;$U&#47;x" ;;
    html_hex) wr "$d" a.html "&#x2F;home&#x2F;$U&#x2F;x" ;;
    html_sol) wr "$d" a.html "&sol;home&sol;$U&sol;x" ;;
    split_py) wr "$d" a.out "(1, ['', 'home', '$U', '.cache'])" ;;
    split_json) wr "$d" a.json "[\"\", \"home\", \"$U\", \"x\"]" ;;
    split_media) wr "$d" a.out "['', 'run', 'media', '$U']" ;;
    tilde) wr "$d" a.sh "cd ~$U/w" ;;
    user_at) wr "$d" a.txt "ssh $U@host.example" ;;
    wrapped) wr "$d" a.txt $'path /home/\n  '"$U"'/Projects/x' ;;
    path_name) wr "$d" "docs/home-$U-Projects/notes.md" "nothing here" ;;
    utf16) wb "$d" a.bin '("x /home/%s/y" % U).encode("utf-16-le")' ;;
    utf16be) wb "$d" a.bin '("x /home/%s/y" % U).encode("utf-16-be")' ;;
    utf32) wb "$d" a.bin '("x /home/%s/y" % U).encode("utf-32-le")' ;;
    utf32be) wb "$d" a.bin '("x /home/%s/y" % U).encode("utf-32-be")' ;;
    base64_a0) wb "$d" a.b64 'b"k=" + base64.b64encode(("home/%s/x" % U).encode())' ;;
    base64_a1) wb "$d" a.b64 'b"k=" + base64.b64encode(("/home/%s/x" % U).encode())' ;;
    base64_a2) wb "$d" a.b64 'b"k=" + base64.b64encode(("q/home/%s/x" % U).encode())' ;;
    hex) wb "$d" a.hex 'b"h " + ("/home/%s/y" % U).encode().hex().encode()' ;;
    hex_upper) wb "$d" a.hex 'b"h " + ("/home/%s/y" % U).encode().hex().upper().encode()' ;;
    docx) cpfx doc.docx "$d" a.docx ;;
    zipname) python3 -I -c 'import sys, zipfile
z = zipfile.ZipFile(sys.argv[1], "w"); u = sys.argv[2]
z.writestr("notes/%s.xml" % u, "<p>/home/%s/a</p>" % u); z.close()' "$d/a.zip" "$U" ;;
    gz) cpfx log.gz "$d" a.gz ;;
    xz) cpfx log.xz "$d" a.xz ;;
    bz9) cpfx log9.bz2 "$d" a.bz2 ;;
    bz1) cpfx log1.bz2 "$d" a.bz2 ;;
    zst) cpfx log.zst "$d" a.zst ;;
    sqlite) cpfx t.db "$d" a.db ;;
    pdf_text) cpfx doc.pdf "$d" a.pdf ;;
    pdf_inflate) cpfx meta.pdf "$d" a.pdf ;;
    mixedcase) wr "$d" a.md "/home/FixtureAcct/x" ;;
    sevenz) wb "$d" a.7z 'b"7z\xbc\xaf\x27\x1c" + bytes(32)' ;;
    golden_false) wr "$d" a.md "/home/USER/x -home-USER-P ~USER/x USER@h
$U/vasic is a forge handle; package net.$U.factory; user:$U, kernel
/home/${U}x/y /homeless/$U build$U@ci x.$U@y ci-$U@z /tmp/${U}x home_${U}x nohome-$U
Accepted publickey for $U from 10.0.0.2 port 22
-rw-r--r-- 1 $U $U 10 Dec 1 x
['', 'opt', '$U'] ~${U}x" ;;
    excluded_ok) wr "$d" docs/qa/ev/log.txt "/home/$U/x"
      excl "$d" $'docs/qa/ev/*\thash-recorded evidence\tCON-584' ;;
    excluded_no_reason) wr "$d" docs/qa/ev/log.txt "/home/$U/x"
      excl "$d" $'docs/qa/ev/*\t\tCON-584' ;;
    excluded_bad_id) wr "$d" docs/qa/ev/log.txt "/home/$U/x"
      excl "$d" $'docs/qa/ev/*\tevidence\tsee later' ;;
    stale_row) excl "$d" $'docs/nowhere/*\tgone\tCON-584' ;;
    excluded_other_leak) wr "$d" docs/qa/ev/log.txt "/home/$U/x"; wr "$d" b.md "/home/$U/y"
      excl "$d" $'docs/qa/ev/*\thash-recorded evidence\tCON-584' ;;
    excluded_path) wr "$d" "docs/qa/ev/home-$U-x.log" "clean"
      excl "$d" $'docs/qa/ev/*\thash-recorded evidence\tCON-584' ;;
    bad_zip) printf 'PK\003\004garbage' >"$d/a.docx" ;;
    unreadable|s_unreadable) # staged first: git cannot index a file it cannot read
      wr "$d" a.md "nothing here"; git -C "$d" add -A >/dev/null 2>&1; chmod 000 "$d/a.md"; return 0 ;;
    s_mask_two) wr "$d" a.md 'a /home/'"$U"'/x and C:\Users\'"$U"'\y' ;;
    s_maskdb_engine|s_maskdb_plain|s_maskdb_hardlink|s_maskdb_symlink|s_maskdb_ident) python3 -I -c 'import sys, sqlite3
c = sqlite3.connect(sys.argv[1]); p = "/home/%s/x" % sys.argv[3]
if sys.argv[2] == "s_maskdb_engine":
    c.execute("create table items (body text)"); c.execute("create table item_history (evidence_path text)")
    c.execute("insert into items values (?)", (p,)); c.execute("insert into item_history values (?)", (p,))
else:
    t = "notes_" + sys.argv[3] if sys.argv[2] == "s_maskdb_ident" else "notes"
    c.execute("create table %s (v text)" % t); c.execute("insert into %s values (?)" % t, (p,))
c.commit(); c.close()' "$d/a.db" "$n" "$U" ;;
    # a database whose sidecars exist: a writer died with its frames still in -wal (shm: after a
    # truncating checkpoint, so -wal is empty but -shm is left); a hot-journal stand-in for -journal
    s_maskdb_wal_hardlink|s_maskdb_wal_symlink|s_maskdb_wal_broken|s_maskdb_shm_hardlink|s_maskdb_journal_hardlink)
      python3 -I -c 'import os, sys, sqlite3
db, n, u = sys.argv[1:4]
c = sqlite3.connect(db)
if n == "s_maskdb_journal_hardlink":
    c.execute("create table notes (v text)"); c.execute("insert into notes values (?)", ("/home/%s/x" % u,))
    c.commit(); c.close(); open(db + "-journal", "wb").write(b"\0" * 512); sys.exit(0)
c.execute("pragma journal_mode=wal"); c.execute("pragma wal_autocheckpoint=0")
c.execute("create table notes (v text)")
for i in range(5): c.execute("insert into notes values (?)", ("/home/%s/x%d" % (u, i),))
c.commit()
if n == "s_maskdb_shm_hardlink": c.execute("pragma wal_checkpoint(TRUNCATE)")
os._exit(0)' "$d/a.db" "$n" "$U" ;;
    # a symlink's blob is its target text: git publishes the text, never the file behind it
    symlink_leak) ln -s "/home/$U/lnk" "$d/link.lnk" ;;
    symlink_clean) ln -s README.md "$d/ok.lnk" ;;
    symlink_excluded) mkdir -p "$d/docs/qa/ev"; ln -s "/home/$U/lnk" "$d/docs/qa/ev/link.lnk"
      excl "$d" $'docs/qa/ev/*\thash-recorded evidence\tCON-584' ;;
    symlink_nogit) ln -s "/home/$U/lnk" "$d/link.lnk"; rm -rf -- "${d:?}/.git"; return 0 ;;
    # mask-files must never write through a link: the leaf (a.md) or a parent directory (sub)
    s_mask_symlink) wr "$d/.." outside.md "/home/$U/x"; ln -s ../outside.md "$d/a.md" ;;
    s_mask_parent_link) wr "$d/.." outdir/a.md "/home/$U/x"; ln -s ../outdir "$d/sub" ;;
    s_missing_value|s_unknown_opt|s_files_from_missing|s_help|s_scan_empty|gate_tmp_clean) : ;;
    # round 4: the ctx window and the HIT label must never print a fragment of the name
    ctx_two_prefix) wr "$d" a.md "/home/$P5/a and /home/$P5/b" ;;
    ctx_edge) wr "$d" a.md "see /home/$U/x and then some words $U trailing" ;;
    label_prefix) wr "$d" "docs/home/$P5/n.md" "nothing here" ;;
    # round 4: one separator normaliser for every path form (R3-5)
    home_dslash) wr "$d" a.md "see /home//$U/x" ;;
    home_dot) wr "$d" a.md "see /home/./$U/x" ;;
    tmp_private_p5) wr "$d" a.txt "dir /tmp/.private/$P5/tmp.Ab12Cd" ;;
    tmp_private_full) wr "$d" a.txt "dir /tmp/.private/$U/w" ;;
    # the name only once the pdftotext lines are joined (two text lines split the name)
    pdf_joined) mkpdf_joined "$d/a.pdf" ;;
    # R3-7: a path git would quote (non-ASCII) must still be scanned
    nonascii_name) wr "$d" "docs/caf"$'\xc3\xa9'".md" "/home/$U/x" ;;
    # a submodule gitlink is not a file and must not make the scan BLIND
    # The gitlink is added AFTER the common `git add -A` (which would stage its
    # removal, since `sub` is not in the worktree) and its presence is asserted,
    # so the case cannot pass vacuously (round 4: R4j first SURVIVED this way).
    gitlink)
      wr "$d" a.md "nothing here"; git -C "$d" add -A >/dev/null 2>&1
      git -C "$d" update-index --add --cacheinfo 160000,1234567890123456789012345678901234567890,sub >/dev/null 2>&1
      git -C "$d" ls-files -s -- sub | grep -q '^160000 ' || return 9
      return 0 ;;
    ambient_env) wr "$d" a.md "see /home/$U/x" ;;
    # an exclusion row whose files hold no hit hides nothing today and a leak tomorrow
    excluded_clean_row) wr "$d" docs/qa/ev/log.txt "clean"
      excl "$d" $'docs/qa/ev/*\thash-recorded evidence\tCON-584' ;;
    s_scan_missing) wr "$d" a.md "nothing here" ;;
    s_scan_outside) wr "$d" a.md "nothing here"; wr "$d/.." outside.md "/home/$U/x" ;;
    s_mask_nul) printf 'BLOB\0see /home/%s/x\n' "$U" >"$d/a.bin"; wr "$d" b.txt "see /home/$U/x" ;;
    s_mask_fifo) wr "$d" b.txt "see /home/$U/x" ;;
    tmp_systemd_long) wr "$d" a.txt "dir /tmp/systemd-private-abc-foo.service-XyZ/$U/x" ;;
    ctx_far_form) wr "$d" a.md "/tmp/$(printf '%60s' '' | tr ' ' s)/$P5/q  see /home/$U/x and more" ;;
    ctx_piece) wr "$d" a.md "see /home/$U/x plus ${U:0:8} stray" ;;
    stale_row_name) excl "$d" $'docs/'"$U"$'x/*\tgone\tCON-584' ;;
    gate_blind_excl|gate_blind_scanner) : ;;
    s_usage_name) : ;;
    dbl_json) wr "$d" a.json '{"p":"\/\/home\/\/'"$U"'\/a"}' ;;
    dbl_url) wr "$d" a.txt "f=%2F%2Fhome%2F%2F$U%2Fa" ;;
    dbl_html) wr "$d" a.html "&#47;&#47;home&#47;&#47;$U&#47;x" ;;
    dbl_win) wr "$d" a.txt 'C:\\Users\\\'"$U"'\x' ;;
    dbl_shell) wr "$d" a.sh 'P="$H//'"$U"'/x"' ;;
    s_mask_hardlink|s_mask_mode) wr "$d" a.md "see /home/$U/x" ;;
    s_mask_excl|s_mask_excl_dot|s_mask_excl_abs) wr "$d" docs/qa/ev/log.txt "/home/$U/x"
      excl "$d" $'docs/qa/ev/*\thash-recorded evidence\tCON-584' ;;
    s_mask_binary) wr "$d" a.pdf $'%PDF-1.4\n1 0 obj << /T (/home/'"$U"$'/x) >> endobj\nstartxref\n9\n%%EOF' ;;
    s_maskdb_residue) python3 -I -c 'import sys, sqlite3
c = sqlite3.connect(sys.argv[1]); c.execute("create table notes (v text)")
for i in range(40):
    c.execute("insert into notes values (?)", ("/home/%s/x%d " % (sys.argv[2], i) + "f" * 300,))
c.commit(); c.close()' "$d/a.db" "$U" ;;
    *) return 9 ;;
  esac
  git -C "$d" add -A >/dev/null 2>&1
}

# run_case <tools> <name> <workdir> -> echoes the outcome
run_case() {
  local tools="$1" n="$2" w="${3:?}" d out rc t f h0 h1
  d="$w/repo"; out="$w/out"
  mkrepo "$d" >/dev/null 2>&1 || { echo setup-failed; return; }
  case_setup "$n" "$d" || { echo setup-failed; return; }
  case "$n" in
    ctl_*)
      t="$w/tools"; mktools "$t" "$tools/$GATE_REL" "$tools/$SCAN_REL"
      f="$(ctl_fault "$n")"
      replace_once "$t/$SCAN_REL" "${f%%$'\t'*}" "${f#*$'\t'}" || { echo fault-not-applied; return; }
      gate_cmd "$t" "$d" >"$out" 2>&1; rc=$? ;;
    s_unreadable) scan_cmd "$tools" scan --root "$d" a.md >"$out" 2>&1; rc=$? ;;
    s_missing_value) scan_cmd "$tools" scan --root >"$out" 2>&1; rc=$? ;;
    s_unknown_opt) scan_cmd "$tools" scan --bogus x >"$out" 2>&1; rc=$? ;;
    s_files_from_missing) scan_cmd "$tools" scan --root "$d" --files-from "$d/none.list" >"$out" 2>&1; rc=$? ;;
    s_help)
      scan_cmd "$tools" --help >"$out" 2>&1; rc="h$?"
      scan_cmd "$tools" >>"$out" 2>&1; rc="${rc}n$?" ;;
    s_mask_two)
      scan_cmd "$tools" mask-files --root "$d" a.md >"$out" 2>&1; rc="m$?"
      scan_cmd "$tools" scan --root "$d" a.md >>"$out" 2>&1; rc="${rc}s$?"
      if grep -qi -- "$U" "$d/a.md"; then rc="${rc}l1"; else rc="${rc}l0"; fi ;;
    s_maskdb_engine)
      h0="$(sha256sum <"$d/a.db")"
      scan_cmd "$tools" mask-db "$d/a.db" >"$out" 2>&1; rc=$?
      h1="$(sha256sum <"$d/a.db")"
      if [ "$h0" = "$h1" ]; then rc="${rc}same"; else rc="${rc}changed"; fi ;;
    s_maskdb_hardlink) # the backup shares the inode; it must keep its bytes
      ln "$d/a.db" "$w/backup.db"; h0="$(sha256sum <"$w/backup.db")"
      scan_cmd "$tools" mask-db "$d/a.db" >"$out" 2>&1; rc=$?
      h1="$(sha256sum <"$w/backup.db")"
      if [ "$h0" = "$h1" ]; then rc="${rc}same"; else rc="${rc}changed"; fi ;;
    s_maskdb_symlink) # SQLite would write through the link into the real file
      ln -s a.db "$d/link.db"; h0="$(sha256sum <"$d/a.db")"
      scan_cmd "$tools" mask-db "$d/link.db" >"$out" 2>&1; rc=$?
      h1="$(sha256sum <"$d/a.db")"
      if [ "$h0" = "$h1" ]; then rc="${rc}same"; else rc="${rc}changed"; fi ;;
    s_maskdb_ident) scan_cmd "$tools" mask-db "$d/a.db" >"$out" 2>&1; rc=$? ;;
    # sidecars: SQLite writes -wal, -shm and a hot -journal in place, so a hardlinked backup of any
    # of them would change. The advice ("copy it to break the link") must lead somewhere safe.
    s_maskdb_wal_hardlink|s_maskdb_shm_hardlink|s_maskdb_journal_hardlink|s_maskdb_wal_broken|s_maskdb_wal_symlink)
      bk="$w/bk"; mkdir -p "$bk"
      if [ "$n" = s_maskdb_wal_symlink ]; then
        mv "$d/a.db-wal" "$w/real.wal"; ln -s "$w/real.wal" "$d/a.db-wal"
        h0="$(sha256sum <"$w/real.wal")"
      else
        for x in "" -wal -shm -journal; do [ -e "$d/a.db$x" ] && ln "$d/a.db$x" "$bk/a.db$x"; done
        for x in "" -wal -shm; do # break the links the way the advice says: copy, then move over
          case "$n:$x" in
            s_maskdb_wal_hardlink:-wal|s_maskdb_wal_hardlink:-shm|s_maskdb_journal_hardlink:-wal|s_maskdb_journal_hardlink:-shm) continue ;;
            s_maskdb_shm_hardlink:-shm) continue ;;
          esac
          [ -e "$d/a.db$x" ] && { cp "$d/a.db$x" "$d/a.db$x.n" && mv "$d/a.db$x.n" "$d/a.db$x"; }
        done
        h0="$(cd "$bk" && sha256sum a.db* | sha256sum)"
      fi
      scan_cmd "$tools" mask-db "$d/a.db" >"$out" 2>&1; rc=$?
      if [ "$n" = s_maskdb_wal_symlink ]; then h1="$(sha256sum <"$w/real.wal")"
      else h1="$(cd "$bk" && sha256sum a.db* | sha256sum)"; fi
      if [ "$h0" = "$h1" ]; then rc="${rc}same"; else rc="${rc}changed"; fi ;;
    s_scan_outside) scan_cmd "$tools" scan --root "$d" a.md ../outside.md >"$out" 2>&1; rc=$? ;;
    s_mask_nul)
      h0="$(sha256sum <"$d/a.bin")"
      scan_cmd "$tools" mask-files --root "$d" a.bin b.txt >"$out" 2>&1; rc="m$?"
      h1="$(sha256sum <"$d/a.bin")"
      if [ "$h0" = "$h1" ]; then rc="${rc}same"; else rc="${rc}changed"; fi
      grep -qF -- "MASKED 1 b.txt" "$out" || rc="${rc}nomask" ;;
    s_mask_fifo) # a FIFO must be skipped, never opened blocking; the control file after it is masked
      mkfifo "$d/p.fifo"
      timeout 10 env HELIX_LOCAL_USER="$U" python3 -I "$tools/$SCAN_REL" mask-files --root "$d" p.fifo b.txt >"$out" 2>&1; rc="m$?"
      grep -qF -- "MASKED 1 b.txt" "$out" || rc="${rc}nomask" ;;
    gate_blind_excl) # the root path holds the account name; the refusal must not print it
      mkdir -p "$w/h/$U"; mv "$d" "$w/h/$U/r"; rm -f "$w/h/$U/r/docs/security/local_path_mask_exclusions.tsv"
      gate_cmd "$tools" "$w/h/$U/r" >"$out" 2>&1; rc=$? ;;
    gate_blind_scanner) # the tools directory holds the account name
      mkdir -p "$w/h/$U"; mktools "$w/h/$U/t"; rm -f "$w/h/$U/t/$SCAN_REL"
      gate_cmd "$w/h/$U/t" "$d" >"$out" 2>&1; rc=$? ;;
    s_usage_name) scan_cmd "$tools" "bogus-$U" >"$out" 2>&1; rc=$? ;;
    s_maskdb_plain)
      scan_cmd "$tools" mask-db "$d/a.db" >"$out" 2>&1; rc=$?
      scan_cmd "$tools" scan --root "$d" a.db >>"$out" 2>&1; rc="${rc}s$?" ;;
    symlink_nogit) # no .git: the gate lists files with find; the ceiling stops git at this case
      GIT_CEILING_DIRECTORIES="$w" gate_cmd "$tools" "$d" >"$out" 2>&1; rc=$? ;;
    s_mask_symlink|s_mask_parent_link)
      if [ "$n" = s_mask_symlink ]; then t="$w/outside.md"; f=a.md; else t="$w/outdir/a.md"; f=sub/a.md; fi
      h0="$(sha256sum <"$t")"
      scan_cmd "$tools" mask-files --root "$d" "$f" >"$out" 2>&1; rc="m$?"
      h1="$(sha256sum <"$t")"
      if [ "$h0" = "$h1" ]; then rc="${rc}same"; else rc="${rc}changed"; fi ;;
    ambient_env) HELIX_LOCAL_USER=zqxwrongname gate_cmd "$tools" "$d" >"$out" 2>&1; rc=$? ;;
    gate_tmp_clean)
      mkdir -p "$w/gt"; TMPDIR="$w/gt" gate_cmd "$tools" "$d" >"$out" 2>&1; rc=$?
      if [ -z "$(ls -A "$w/gt")" ]; then rc="${rc}e"; else rc="${rc}n"; fi ;;
    s_scan_empty) : >"$d/empty.list"
      scan_cmd "$tools" scan --root "$d" --files-from "$d/empty.list" >"$out" 2>&1; rc=$? ;;
    s_scan_missing) scan_cmd "$tools" scan --root "$d" a.md none.md >"$out" 2>&1; rc=$? ;;
    s_mask_hardlink)
      ln "$d/a.md" "$w/backup.md"; h0="$(sha256sum <"$w/backup.md")"
      scan_cmd "$tools" mask-files --root "$d" a.md >"$out" 2>&1; rc="m$?"
      h1="$(sha256sum <"$w/backup.md")"
      if [ "$h0" = "$h1" ]; then rc="${rc}same"; else rc="${rc}changed"; fi
      if grep -qi -- "$U" "$d/a.md"; then rc="${rc}l1"; else rc="${rc}l0"; fi ;;
    s_mask_mode)
      chmod 640 "$d/a.md"
      scan_cmd "$tools" mask-files --root "$d" a.md >"$out" 2>&1; rc="m$?"
      rc="${rc}p$(stat -c %a "$d/a.md")" ;;
    s_mask_excl|s_mask_excl_dot|s_mask_excl_abs)
      case "$n" in s_mask_excl) f=docs/qa/ev/log.txt ;; s_mask_excl_dot) f=./docs/qa/ev/log.txt ;;
        *) f="$d/docs/qa/ev/log.txt" ;; esac
      h0="$(sha256sum <"$d/docs/qa/ev/log.txt")"
      scan_cmd "$tools" mask-files --root "$d" --exclusions "$d/docs/security/local_path_mask_exclusions.tsv" "$f" >"$out" 2>&1; rc="m$?"
      h1="$(sha256sum <"$d/docs/qa/ev/log.txt")"
      if [ "$h0" = "$h1" ]; then rc="${rc}same"; else rc="${rc}changed"; fi ;;
    s_mask_binary)
      h0="$(sha256sum <"$d/a.pdf")"
      scan_cmd "$tools" mask-files --root "$d" a.pdf >"$out" 2>&1; rc="m$?"
      h1="$(sha256sum <"$d/a.pdf")"
      if [ "$h0" = "$h1" ]; then rc="${rc}same"; else rc="${rc}changed"; fi ;;
    s_maskdb_residue) # the library default here may be secure_delete=1; force 0 (SQLite's upstream default)
      HELIX_LOCAL_USER="$U" python3 -I -c 'import importlib.util, sqlite3, sys
spec = importlib.util.spec_from_file_location("lups", sys.argv[1]); m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m); orig = sqlite3.connect
def conn(*a, **k):
    x = orig(*a, **k); x.execute("pragma secure_delete=0"); return x
sqlite3.connect = conn
sys.exit(m.main(["mask-db", sys.argv[2]]))' "$tools/$SCAN_REL" "$d/a.db" >"$out" 2>&1; rc=$?
      if python3 -I -c 'import sys; sys.exit(0 if sys.argv[2].lower().encode() in open(sys.argv[1], "rb").read().lower() else 1)' "$d/a.db" "$U"
      then rc="${rc}r1"; else rc="${rc}r0"; fi ;;
    *) gate_cmd "$tools" "$d" >"$out" 2>&1; rc=$? ;;
  esac
  if [ -n "${WHY[$n]:-}" ]; then
    if grep -qF -- "${WHY[$n]}" "$out"; then rc="$rc~why"; else rc="$rc~other"; fi
  fi
  # neither the synthetic name nor any 5+ character piece of it may be printed
  [ "$(leak_check "$out")" = CLEAN ] || rc="$rc+leak"
  chmod -R u+rwX "${w:?}" 2>/dev/null
  echo "$rc"
}

expected_of() { local c; for c in $CASES; do [ "${c%%:*}" = "$1" ] && { echo "${c#*:}"; return; }; done; }

# ── mutants: id@@file@@hint-cases@@old@@new (file: gate or scanner) ───────
# old and new are exact source strings; @@ occurs in none of them.
MUTANTS=$(cat <<'EOF_MUT'
M1_drop_prefix_form@@scanner@@prefix@@    ("prefix", r"(?<![" + WORDCH + r"])home{SL}(?P<u>{P})(?![" + WORDCH + r"])"),@@
M2_no_sqlite_layer@@scanner@@sqlite@@if buf.startswith(b"SQLite format 3\x00"):@@if False:
M3_exclude_everything@@scanner@@exact@@    return any(fnmatch.fnmatchcase(rel, g) for g in globs)@@    return True
M4_no_stale_check@@scanner@@stale_row@@    return 1 if (hits or stale) else 0@@    return 1 if hits else 0
M5_mask_noop@@scanner@@s_mask_two@@            text = text[:s] + PLACEHOLDER + text[e:]@@            pass
M6_no_utf16_layer@@scanner@@utf16@@        if self.u16 in low:@@        if False:
M7_reason_optional@@scanner@@excluded_no_reason@@if len(parts) < 3 or not all(p.strip() for p in parts[:3]):@@if len(parts) < 3:
M8_gate_blind_is_pass@@gate@@bad_zip@@  *) blind "scanner rc=$src@@  *) echo "VERDICT: PASS"; exit 0; blind "scanner rc=$src
M9_case_sensitive@@scanner@@mixedcase@@        out.append((name, re.compile(rx, re.I)))@@        out.append((name, re.compile(rx)))
M10_gate_ignores_exclusions@@gate@@excluded_ok@@ --exclusions "$EXCL" --files-from0 "$TMPD/files.list"@@ --files-from0 "$TMPD/files.list"
M11_no_pdf_text_layer@@scanner@@pdf_text@@        if buf.startswith(b"%PDF"):@@        if False:
M12_no_zip_layer@@scanner@@docx@@        if buf[:4] == b"PK\x03\x04":@@        if False:
RA_no_xz_layer@@scanner@@xz@@(b"\xfd7zXZ\x00", lzma.decompress)@@(b"\xfd7zXZ\x01", lzma.decompress)
RB_no_bz2_layer@@scanner@@bz9@@(b"BZh9", bz2.decompress)@@(b"BZh0", bz2.decompress)
RC_no_pdf_inflate@@scanner@@pdf_inflate@@for m in re.finditer(rb"stream\r?\n(.*?)\r?\nendstream", buf, re.S):@@for m in []:
RD_mask_one_occurrence@@scanner@@s_mask_two@@        for s, e in spans:@@        for s, e in spans[:1]:
RE_gate_negname_control_off@@gate@@ctl_name_ignored@@HELIX_LOCAL_USER=zqxnobodyq "${PY[@]}" scan --root "$TMPD/fx/pos" --files-from "$TMPD/pos.list"@@true
RF_user_at_no_lookbehind@@scanner@@golden_false@@("user_at", r"(?<![" + WORDCH + r".@-])(?P<u>{F})@"),@@("user_at", r"(?P<u>{F})@"),
RG_gate_pos_control_rc_any@@gate@@ctl_rc_lie@@[ "$prc" -eq 1 ] || blind@@[ "$prc" -ge 0 ] || blind
N1_prefilter_case_sensitive@@scanner@@mixedcase@@        if self.pre not in text.lower():@@        if self.pre not in text:
N2_wrap_newline_only@@scanner@@wrapped@@WRAP_RX = re.compile(r"[ \t]*\r?\n[ \t]*")@@WRAP_RX = re.compile(r"\r?\n")
N3_no_wrapped_layer@@scanner@@wrapped@@        for n, s, e in self.wrapped_hits(text):@@        for n, s, e in []:
N4_b64_one_alignment@@scanner@@base64_a1@@    for k in (0, 1, 2):@@    for k in (0,):
N5_no_hex_upper@@scanner@@hex_upper@@        self.hexn = sorted({needle.hex().encode(), needle.hex().upper().encode()})@@        self.hexn = sorted({needle.hex().encode()})
N6_no_utf32_layer@@scanner@@utf32@@        if self.u32 in low:@@        if False:
N7_bz2_level9_only@@scanner@@bz1@@BZ2_LOWER_LEVELS = tuple((b"BZh%d" % i, bz2.decompress) for i in range(1, 9))@@BZ2_LOWER_LEVELS = ()
N8_no_zstd@@scanner@@zst@@        if buf.startswith(ZSTD_MAGIC):@@        if False:
N9_unopenable_ignored@@scanner@@sevenz@@        for magic, kind in UNOPENABLE:@@        for magic, kind in ():
N10_crash_not_blind@@scanner@@s_files_from_missing@@    except Exception as ex:  # an unexpected error is never a verdict@@    except ZeroDivisionError as ex:  # an unexpected error is never a verdict
N11_missing_value_accepted@@scanner@@s_missing_value@@    if i + 1 >= len(args) or not args[i + 1]:@@    if False:
N12_gate_form_check_off@@gate@@ctl_pos_missing_form@@miss = [n for n in need if n not in forms]@@miss = []
N13_gate_agree_check_off@@gate@@ctl_rc0_lie_leak@@  0|1) [ "$agree" = "AGREE" ] || blind@@  0|1) true || blind
N14_gate_agree_rc1_relaxed@@gate@@ctl_rc1_lie_clean@@ok = (rc == "0" and h == 0 and st == 0) or (rc == "1" and (h > 0 or st > 0))@@ok = (rc == "0" and h == 0 and st == 0) or (rc == "1")
N15_maskdb_engine_guard_off@@scanner@@s_maskdb_engine@@    if {"items", "item_history"} <= tabs:@@    if False:
N16_label_not_masked@@scanner@@zipname@@        return self.label_rx.sub("<USER>", label)@@        return label
N17_gate_check_fail_open@@gate@@ctl_posjson_garbage@@[ "$check" = "CHECKED" ] || blind@@[ "${check#MISSING}" = "$check" ] || blind
N18_no_path_layer@@scanner@@path_name@@        for name, s, e in sc.hits_text(rel):@@        for name, s, e in []:
N19_gate_negname_rc_any@@gate@@ctl_name_ignored@@[ "$nrc" -eq 0 ] || blind@@[ "$nrc" -ge 0 ] || blind
N20_gate_golden_rc_any@@gate@@ctl_golden_fires@@[ "$grc" -eq 0 ] || blind@@[ "$grc" -ge 0 ] || blind
N21_windows_single_backslash@@scanner@@windows_json@@Users\\{1,2}(?P<u>{N})@@Users\\(?P<u>{N})
N22_no_html_sol@@scanner@@html_sol@@&#[xX]0*2[Ff];|&sol;)@@&#[xX]0*2[Ff];)
N23_split_home_only@@scanner@@split_media@@['"](?:home|Users|media)['"]@@['"](?:home)['"]
N24_exclusion_id_unchecked@@scanner@@excluded_bad_id@@    if not re.fullmatch(r"[A-Z]{2,}-\d+", parts[2].strip()):@@    if False:
N25_mnt_direct_only@@scanner@@mnt_volume@@mnt{SL}(?:[^/\\\s]{1,64}{SL})?(?P<u>{F})@@mnt{SL}(?P<u>{F})
N26_url_single_depth@@scanner@@url_double@@%(?:25)*2[Ff]home%(?:25)*2[Ff]@@%2[Ff]home%2[Ff]
N27_gate_rc1_is_pass@@gate@@exact@@  1) echo "VERDICT: FAIL"; exit 1 ;;@@  1) echo "VERDICT: PASS"; exit 0 ;;
N28_no_symlink_layer@@scanner@@symlink_leak@@                buf = os.fsencode(os.readlink(p))@@                buf = b""
N29_mask_follows_symlink@@scanner@@s_mask_symlink@@        if os.path.islink(p):  # never write through a link@@        if False:
N30_mask_outside_root_allowed@@scanner@@s_mask_parent_link@@    if parent != top and not parent.startswith(top.rstrip(os.sep) + os.sep):@@    if False:
N31_gate_find_files_only@@gate@@symlink_nogit@@\( -type f -o -type l \)@@-type f
N32_gate_symlink_control_off@@gate@@ctl_pos_no_symlink@@    miss.append("layer:symlink")@@    pass
RV2_ctx_form_mask_off@@scanner@@ctx_two_prefix@@        for x, y in self.mask_spans(text[wa:wb]):@@        for x, y in []:
RV3_maskfiles_ignores_exclusions@@scanner@@s_mask_excl@@        if excluded(nr, globs):@@        if False:
RV4_no_scanned_zero_guard@@scanner@@s_scan_empty@@    if scanned == 0:@@    if False:
RV5_no_pdftotext_joined@@scanner@@pdf_joined@@, ("pdftotext-joined", re.sub(r"[\s\x0c]+", "", t))):@@,):
RV7_excluded_not_scanned@@scanner@@excluded_ok@@            sc.scan_bytes(rel_lab, buf, lambda *a: n0.append(a), fp)@@            pass
RV8_tilde_no_lookahead@@scanner@@golden_false@@    ("tilde", r"~(?P<u>{F})(?![" + WORDCH + r"])"),@@    ("tilde", r"~(?P<u>{F})"),
RV9_gate_keeps_fixtures@@gate@@gate_tmp_clean@@trap cleanup EXIT@@true
RV10_gate_reads_ambient_name@@gate@@ambient_env@@export HELIX_LOCAL_USER="$LU"@@export HELIX_LOCAL_USER="${HELIX_LOCAL_USER:-$LU}"
R4a_mask_writes_in_place@@scanner@@s_mask_hardlink@@            write_atomic(p, new.encode("utf-8"), st)@@            fd = os.open(p, os.O_WRONLY | os.O_TRUNC | os.O_NOFOLLOW); os.write(fd, new.encode("utf-8")); os.close(fd)
R4b_mask_mode_not_kept@@scanner@@s_mask_mode@@        os.chmod(tmp, stat.S_IMODE(st.st_mode))@@        pass
R4c_mask_exclusion_lexical@@scanner@@s_mask_excl_dot,s_mask_excl_abs@@        if excluded(nr, globs):@@        if excluded(rel, globs):
R4d_label_full_name_only@@scanner@@label_prefix@@        return self.label_rx.sub("<USER>", label)@@        return self.mask_rx.sub("<USER>", label)
R4e_ctx_cut_before_mask@@scanner@@ctx_edge@@        pad = len(self.user) + 64@@        pad = 0
R4f_no_separator_normaliser@@scanner@@home_dslash@@SL = r"/+(?:\./+)*"@@SL = r"/"
R4g_tmp_no_middle_segment@@scanner@@tmp_private_full@@tmp{SL}(?:[^/\\\s]{1,64}{SL})?(?P<u>{N})@@tmp{SL}(?P<u>{N})
R4h_tmp_full_name_only@@scanner@@tmp_private_p5@@{1,64}{SL})?(?P<u>{N})@@{1,64}{SL})?(?P<u>{F})
R4i_missing_path_skipped@@scanner@@s_scan_missing@@            raise Blind("listed path missing or not a regular file: " + sc.safe(rel))@@            continue
R4j_gate_gitlink_kept@@gate@@gitlink@@ if x and not x.startswith(b"160000 ")@@ if x
R4k_gate_list_not_nul@@gate@@nonascii_name@@git -C "$ROOT" ls-files -z --format='%(objectmode) %(path)'@@git -C "$ROOT" ls-files --format='%(objectmode) %(path)' | tr '\n' '\0'
R4l_stale_zero_hit_off@@scanner@@excluded_clean_row@@    stale = [g for g in globs if g not in used or ghits[g] == 0]@@    stale = [g for g in globs if g not in used]
R4m_no_secure_delete@@scanner@@s_maskdb_residue@@    con.execute("pragma secure_delete=ON")@@    pass
R4n_binary_not_skipped@@scanner@@s_mask_binary@@        if buf.startswith(BINARY_MAGICS) or b"\0" in buf:@@        if False:
R4o_gate_joined_control_off@@gate@@ctl_pos_no_joined@@        "joined.pdf": lambda h: h["layer"] == "pdftotext-joined",@@
R4q_maskdb_hardlink_allowed@@scanner@@s_maskdb_hardlink@@    if nl > 1:@@    if False:
R4p_gate_pdftext_any_layer@@gate@@ctl_pos_no_pdftext@@        "doc.pdf": lambda h: h["layer"] == "pdftotext",@@        "doc.pdf": lambda h: h["layer"].startswith("pdftotext"),
RR1_maskdb_symlink_allowed@@scanner@@s_maskdb_symlink@@    if os.path.islink(db):@@    if False:
RR2_scan_outside_root_skipped@@scanner@@s_scan_outside@@            raise Blind("listed path outside the root: " + sc.safe(rel))@@            continue
RR3_binary_nul_clause_off@@scanner@@s_mask_nul@@        if buf.startswith(BINARY_MAGICS) or b"\0" in buf:@@        if buf.startswith(BINARY_MAGICS):
RR4_tmp_segment_short@@scanner@@tmp_systemd_long@@tmp{SL}(?:[^/\\\s]{1,64}@@tmp{SL}(?:[^/\\\s]{1,9}
RR5_ctx_pad_no_margin@@scanner@@ctx_far_form@@        pad = len(self.user) + 64@@        pad = len(self.user)
RR6_files_from0_drops_last@@scanner@@nonascii_name@@        files += [os.fsdecode(x) for x in f.read().split(b"\0") if x]@@        files += [os.fsdecode(x) for x in f.read().split(b"\0")[:-2] if x]
RR7_norm_rel_lexical_parent@@scanner@@s_mask_parent_link@@        parent = os.path.realpath(os.path.dirname(p) or ".")@@        parent = os.path.abspath(os.path.dirname(p) or ".")
RR8_write_atomic_copy_into_inode@@scanner@@s_mask_hardlink@@        os.replace(tmp, p)@@        shutil.copyfile(tmp, p); os.unlink(tmp)
R5a_sidecar_hardlink_allowed@@scanner@@s_maskdb_wal_hardlink@@        if sn > 1:@@        if False:
R5b_sidecar_symlink_allowed@@scanner@@s_maskdb_wal_symlink@@        if os.path.islink(sp):@@        if False:
R5c_sidecar_shm_unchecked@@scanner@@s_maskdb_shm_hardlink@@SQLITE_SIDECARS = ("-wal", "-shm", "-journal")@@SQLITE_SIDECARS = ("-wal", "-journal")
R5d_sidecar_journal_unchecked@@scanner@@s_maskdb_journal_hardlink@@SQLITE_SIDECARS = ("-wal", "-shm", "-journal")@@SQLITE_SIDECARS = ("-wal", "-shm")
R5e_ctx_piece_kept@@scanner@@ctx_piece@@        return self.label_rx.sub("<USER>", c).replace("\n", "\\n")@@        return c.replace("\n", "\\n")
R5f_fifo_blocking_open@@scanner@@s_mask_fifo@@os.O_NOFOLLOW | os.O_NONBLOCK)@@os.O_NOFOLLOW)
R5g_stale_glob_unsafe@@scanner@@stale_row_name@@(sc.safe(g), why))@@(g, why))
R5h_maskdb_ident_unsafe@@scanner@@s_maskdb_ident@@sc.safe("%s.%s" % (t, c))@@"%s.%s" % (t, c)
R5i_gate_blind_raw@@gate@@gate_blind_excl@@  echo "VERDICT: BLIND ($m)"; exit 2@@  echo "VERDICT: BLIND ($*)"; exit 2
R5j_usage_unsafe@@scanner@@s_usage_name@@print("USAGE " + safe(str(u))@@print("USAGE " + str(u)
R5k_json_single_sep@@scanner@@dbl_json@@(?:\\/)+home(?:\\/)+(?P<u>{N})@@\\/home\\/(?P<u>{N})
R5l_url_single_sep@@scanner@@dbl_url@@(?:%(?:25)*2[Ff])+home(?:%(?:25)*2[Ff])+(?P<u>{N})@@%(?:25)*2[Ff]home%(?:25)*2[Ff](?P<u>{N})
R5m_html_single_sep@@scanner@@dbl_html@@(?:" + ENT_SLASH + r")+home(?:" + ENT_SLASH + r")+(?P<u>@@" + ENT_SLASH + r"home" + ENT_SLASH + r"(?P<u>
R5n_win_two_bs@@scanner@@dbl_win@@Users\\+(?P<u>{N})@@Users\\{1,2}(?P<u>{N})
R5o_shell_single_sep@@scanner@@dbl_shell@@\}?[/\\]+(?P<u>{F})@@\}?[/\\](?P<u>{F})
EOF_MUT
)

# run_mutant <line> <resultfile>: KILLED if any case's outcome differs
run_mutant() {
  local line="$1" res="$2" id file hint old new t w tgt c n e got order
  id="${line%%@@*}"; t="${line#*@@}"
  file="${t%%@@*}"; t="${t#*@@}"
  hint="${t%%@@*}"; t="${t#*@@}"
  old="${t%%@@*}"; new="${t#*@@}"
  w="$MT_W/m/${id:?}"; mkdir -p "$w"; mktools "$w/tools"
  tgt="$w/tools/$SCAN_REL"; [ "$file" = gate ] && tgt="$w/tools/$GATE_REL"
  if ! replace_once "$tgt" "$old" "$new"; then echo "APPLY-FAILED $id" >"$res"; return; fi
  order="${hint//,/ }"
  for c in $CASES; do n="${c%%:*}"; case " $order " in *" $n "*) ;; *) order="$order $n" ;; esac; done
  for n in $order; do
    e="$(expected_of "$n")"
    got="$(run_case "$w/tools" "$n" "$w/c.$n")"
    rm -rf -- "${w:?}/c.${n:?}"
    if [ "$got" != "$e" ]; then echo "KILLED   $id by $n (got $got, expected $e)" >"$res"; return; fi
  done
  echo "SURVIVED $id" >"$res"
}

mt_init() {
  command -v git >/dev/null && command -v python3 >/dev/null && command -v pdftotext >/dev/null \
    || { echo "HARNESS-BLIND: git, python3 and pdftotext are required"; return 2; }
  # the gate must never read the name from the environment (R2-6); the harness
  # does not either, so an ambient value cannot steer any case
  unset HELIX_LOCAL_USER
  MT_W="$(mktemp -d "${TMPDIR:-/tmp}/cm_nlup_mt.XXXXXX")" || return 2
  mkdir -p "$MT_W/tmp" "$MT_W/r" "$MT_W/m"
  export TMPDIR="$MT_W/tmp"
  mktools "$MT_W/base"
  # control needles of the leak check itself (§11.4.273): a 5-character piece must be
  # found, a clean line must not, and a verbatim help line of the scanner is a carrier
  printf 'x home/%s/ y\n' "$P5" >"$MT_W/lk.pos"; printf 'clean\n' >"$MT_W/lk.neg"
  grep -m1 'fixtures DIR' "$SCAN_SRC" >"$MT_W/lk.car"
  [ "$(leak_check "$MT_W/lk.pos")" = LEAK ] && [ "$(leak_check "$MT_W/lk.neg")" = CLEAN ] \
    && [ -s "$MT_W/lk.car" ] && [ "$(leak_check "$MT_W/lk.car")" = CLEAN ] \
    || { echo "HARNESS-BLIND: leak check control needles misbehaved"; return 2; }
  # base fixtures (containers and byte layers) from the unmutated scanner
  scan_cmd "$MT_W/base" fixtures "$MT_W/fx" >/dev/null 2>&1 \
    || { echo "HARNESS-BLIND: fixture writer failed"; return 2; }
}
mt_cleanup() {
  [ -n "${MT_W:-}" ] && [ -d "${MT_W:?}" ] || return 0
  chmod -R u+rwX "${MT_W:?}" 2>/dev/null
  rm -rf -- "${MT_W:?}"
}

# run_cases <tools> <tag>: every case in parallel; prints ok/FAIL; returns mismatches
run_cases() {
  local tools="$1" tag="${2:?}" c n e got bad=0
  mkdir -p "$MT_W/r/$tag"
  for c in $CASES; do
    n="${c%%:*}"
    while [ "$(jobs -rp | wc -l)" -ge "$MT_JOBS" ]; do wait -n; done
    ( got="$(run_case "$tools" "$n" "$MT_W/r/$tag/c.$n")"
      echo "$got" >"$MT_W/r/$tag/$n.rc"
      rm -rf -- "${MT_W:?}/r/${tag:?}/c.${n:?}" ) &
  done
  wait
  for c in $CASES; do
    n="${c%%:*}"; e="${c#*:}"; got="$(cat "$MT_W/r/$tag/$n.rc" 2>/dev/null)"
    if [ "$got" = "$e" ]; then echo "ok   $n $got"
    else echo "FAIL $n got=${got:-none} expected=$e"; bad=$((bad + 1)); fi
  done
  return "$bad"
}

main() {
  local only=0 j line surv=0 nm=0 base_bad id
  MT_JOBS=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --cases-only) only=1; shift ;;
      --jobs) MT_JOBS="${2:?--jobs needs a value}"; shift 2 ;;
      *) echo "usage: $0 [--cases-only] [--jobs N]" >&2; return 64 ;;
    esac
  done
  case "$MT_JOBS" in
    '') j=$(( $(nproc) / 4 )); [ "$j" -lt 2 ] && j=2; [ "$j" -gt 6 ] && j=6
      # host-load aware (§12.11/§12.12): one job when the 1-minute load is at or above half the
      # CPUs or the CPU pressure (some, avg10) is 20 or more; an unreadable gauge keeps the clamp
      ld="$(cut -d. -f1 /proc/loadavg 2>/dev/null)"; ps="$(sed -n 's/^some avg10=\([0-9]*\).*/\1/p' /proc/pressure/cpu 2>/dev/null)"
      { [ -n "$ld" ] && [ "$ld" -ge $(( $(nproc) / 2 )) ]; } || { [ -n "$ps" ] && [ "$ps" -ge 20 ]; } && j=1
      MT_JOBS="$j" ;;
    *[!0-9]*|0) echo "usage: --jobs needs a positive integer" >&2; return 64 ;;
  esac
  mt_init || return 2
  trap mt_cleanup EXIT
  echo "== part 1: cases (synthetic account name, jobs=$MT_JOBS)"
  run_cases "$MT_W/base" base; base_bad=$?
  if [ "$only" -eq 1 ]; then echo "RESULT base_mismatches=$base_bad"; [ "$base_bad" -eq 0 ]; return; fi
  echo "== part 2: mutants"
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    id="${line%%@@*}"; nm=$((nm + 1))
    while [ "$(jobs -rp | wc -l)" -ge "$MT_JOBS" ]; do wait -n; done
    run_mutant "$line" "$MT_W/m/$id.res" &
  done <<<"$MUTANTS"
  wait
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    id="${line%%@@*}"
    cat "$MT_W/m/$id.res" 2>/dev/null || echo "NO-RESULT $id"
    grep -q '^KILLED' "$MT_W/m/$id.res" 2>/dev/null || surv=$((surv + 1))
  done <<<"$MUTANTS"
  echo "RESULT base_mismatches=$base_bad mutants=$nm not_killed=$surv"
  [ "$base_bad" -eq 0 ] && [ "$surv" -eq 0 ]
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  main "$@"
  exit $?
fi
