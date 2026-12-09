#!/usr/bin/env bash
# cm_no_local_user_paths.sh — CM-NO-LOCAL-USER-PATHS gate (§11.4.10, §11.4.303, CON-584).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# Fails when the local operator account name appears inside a path-shaped
# string in any tracked file of the repository: plain text, a line-wrapped
# path, UTF-16/UTF-32 text, base64 or hex of the path, zip members (docx,
# xlsx), gzip/xz/bzip2/zstd streams, SQLite text cells, the PDF text layer,
# PDF Flate streams, a symlink's target text, and the tracked file path
# itself. The forms and layers
# are declared ONCE, in
# scripts/security/local_user_path_scan.py (the closed list is in its
# header), which is also the tool that masks them; this gate only runs it.
#
# ── Control needles (§11.4.273, §11.4.201(7)(b)) ──────────────────────────
#   1. scanner self-test: a positive needle per form and per byte layer, a
#      fabricated-name negative needle and golden-FALSE text (the USER
#      placeholder, a forge handle, a package segment, an sshd log line, the
#      owner columns of `ls -l`) — all in memory;
#   2. real-path positive: the scanner writes one control file per form, per
#      byte layer and per container into a mktemp directory and the SAME
#      `scan` path must exit 1 and report every form there, each container
#      through its own layer, the path layer and the symlink layer (a
#      dangling link whose target text alone holds the name); the check fails
#      closed (it must print CHECKED);
#   3. real-path negative: the same files scanned under a fabricated name
#      must exit 0, and the golden-FALSE file must exit 0.
#   Any control that misbehaves makes the verdict BLIND (2), never PASS.
#
# ── The real scan ─────────────────────────────────────────────────────────
#   Every tracked file and symlink (git ls-files -z, NUL-separated so a path
#   git would quote is still scanned; submodule gitlinks, mode 160000, are not
#   files and are left out; without a .git directory, every file and symlink
#   that find lists). The worktree copy is scanned: a listed path missing from
#   the worktree is BLIND. Exit 0 must come with a JSON summary
#   of zero hits and zero stale rows, exit 1 with at least one of them;
#   any other exit code, or a code the JSON contradicts, is BLIND.
#
# ── Exclusions ────────────────────────────────────────────────────────────
# docs/security/local_path_mask_exclusions.tsv: <glob>\t<reason>\t<item-id>.
# Every row needs a reason and a real tracked-item id; a row that matches no
# tracked file is STALE and fails the gate. The excluded files are still
# scanned and their hit count reported (they must stay visible). The policy
# and the out-of-scope classes are in docs/security/local_path_mask_exclusions.md.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_no_local_user_paths.sh [--root <repo>] [--exclusions <tsv>] [--json <out>]
#                             [--local-user <name>]
#   --local-user  the account name to look for (a test seam; default: the
#                 OS account running the gate, from `id -un`). The name is
#                 never printed; the CONTROL line says which source was used.
#
# ── Outputs / exit codes ──────────────────────────────────────────────────
#   HIT lines (account name masked as <USER>), a SUMMARY line, a CONTROL line
#   and a final `VERDICT:` line. 0 PASS · 1 FAIL · 2 BLIND · 64 usage.
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   Read-only on the repository. Writes control files to a mktemp directory
#   that it removes on exit. No network.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, git, python3 (>= 3.14 for zstd), id, pdftotext (poppler).
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SCANNER="$HERE/../security/local_user_path_scan.py"
EXCL=""
JSON=""
LU=""
LU_SRC="os"
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="${2:?--root needs a value}"; shift 2 ;;
    --exclusions) EXCL="${2:?--exclusions needs a value}"; shift 2 ;;
    --json) JSON="${2:?--json needs a value}"; shift 2 ;;
    --local-user) LU="${2:?--local-user needs a value}"; LU_SRC="flag"; shift 2 ;;
    -h|--help) awk 'NR == 1 { next } /^#/ { print; next } { exit }' "$0"; exit 0 ;;
    *) echo "usage: $0 [--root R] [--exclusions TSV] [--json OUT] [--local-user NAME]" >&2; exit 64 ;;
  esac
done
[ -n "$EXCL" ] || EXCL="$ROOT/docs/security/local_path_mask_exclusions.tsv"

# a refusal never prints an absolute path: the checkout may sit under the account's home
# directory, so every known path and the account name are replaced before printing (F1)
blind() {
  local m="$*"
  [ -z "${EXCL:-}" ] || m="${m//"$EXCL"/<exclusions>}"
  [ -z "${SCANNER:-}" ] || m="${m//"$SCANNER"/<scanner>}"
  [ -z "${ROOT:-}" ] || m="${m//"$ROOT"/<root>}"
  [ -z "${HERE:-}" ] || m="${m//"$HERE"/<gates>}"
  [ -z "${TMPD:-}" ] || m="${m//"$TMPD"/<tmp>}"
  case "${HOME:-/}" in /|"") ;; *) m="${m//"$HOME"/~}" ;; esac
  [ -z "${LU:-}" ] || m="${m//"$LU"/<USER>}"
  echo "VERDICT: BLIND ($m)"; exit 2
}
[ -f "$SCANNER" ] || blind "scanner missing: $SCANNER"
[ -f "$EXCL" ] || blind "exclusions file missing: $EXCL"
if [ -z "$LU" ]; then
  LU="$(id -un)" || blind "cannot read the OS account name"
  [ -n "$LU" ] || blind "cannot read the OS account name"
fi
# the scanner reads the name from here; this assignment overwrites any
# value inherited from the caller, so the gate never takes it from ambient env
export HELIX_LOCAL_USER="$LU"

TMPD="$(mktemp -d "${TMPDIR:-/tmp}/cm_nlup.XXXXXX")" || blind "mktemp failed"
cleanup() { [ -n "${TMPD:-}" ] && [ -d "${TMPD:?}" ] && rm -rf -- "${TMPD:?}"; }
trap cleanup EXIT
chmod 700 "$TMPD"

PY=(python3 -I "$SCANNER")

# ── control needles (2) and (3) ──────────────────────────────────────────
"${PY[@]}" fixtures "$TMPD/fx" >"$TMPD/fx.log" 2>&1 || blind "fixture writer failed: $(tail -1 "$TMPD/fx.log")"
(cd "$TMPD/fx/pos" && ls -1 | LC_ALL=C sort) >"$TMPD/pos.list"
"${PY[@]}" scan --root "$TMPD/fx/pos" --files-from "$TMPD/pos.list" --json "$TMPD/pos.json" >"$TMPD/pos.out" 2>&1
prc=$?
[ "$prc" -eq 1 ] || blind "positive control: scanner rc=$prc, expected 1"
check="$(python3 -I - "$TMPD/pos.json" "$TMPD/fx/pos" <<'PYEOF'
import json, os, sys
d = json.load(open(sys.argv[1]))
hits = d["hits"]
forms = {h["form"].split(":")[0] for h in hits}
need = ["exact", "encoded", "systemd_unit", "underscore", "run_media", "enc_run_media",
        "macos", "windows", "tmp_dir", "mnt_volume", "shell_var", "json_escaped",
        "url_encoded", "html_entity", "split_list", "tilde", "user_at",
        "utf16", "utf32", "base64", "hex"]
if os.path.exists(os.path.join(sys.argv[2], "prefix.txt")):
    need.append("prefix")
# each container and byte layer must be reached THROUGH its own layer, not by
# a raw-bytes accident (an uncompressed SQLite page or PDF stream also matches raw)
want = {"doc.docx": lambda h: h["file"].startswith("doc.docx!"),
        "log.gz": lambda h: h["file"] == "log.gz!decompressed",
        "log.xz": lambda h: h["file"] == "log.xz!decompressed",
        "log9.bz2": lambda h: h["file"] == "log9.bz2!decompressed",
        "log1.bz2": lambda h: h["file"] == "log1.bz2!decompressed",
        "log.zst": lambda h: h["file"] == "log.zst!decompressed",
        "t.db": lambda h: h["layer"] == "sqlite",
        "doc.pdf": lambda h: h["layer"] == "pdftotext",
        "joined.pdf": lambda h: h["layer"] == "pdftotext-joined",
        "meta.pdf": lambda h: h["layer"] == "pdf-inflated",
        "utf16.bin": lambda h: h["layer"] == "utf16",
        "utf32.bin": lambda h: h["layer"] == "utf32",
        "base64.bin": lambda h: h["layer"] == "base64",
        "hex.bin": lambda h: h["layer"] == "hex",
        "wrapped.bin": lambda h: h["layer"] == "wrapped"}
miss = [n for n in need if n not in forms]
miss += ["container:" + c for c, ok in want.items()
         if not any(h["file"].split("!")[0] == c and ok(h) for h in hits)]
# the name only in a file NAME (home-<name>-Projects.txt) must hit the path layer
if not any(h["layer"] == "path" and h["file"] == "home-<USER>-Projects.txt" for h in hits):
    miss.append("layer:path")
# the name only in a symlink's TARGET text (link.lnk, dangling) must hit the
# symlink layer: git publishes that text as the link's blob
if not any(h["file"] == "link.lnk!symlink-target" for h in hits):
    miss.append("layer:symlink")
print("MISSING " + " ".join(miss) if miss else "CHECKED")
PYEOF
)"
# fail closed: only the exact word CHECKED passes; a crash prints nothing
[ "$check" = "CHECKED" ] || blind "positive control: ${check:-no verdict from the check}"
HELIX_LOCAL_USER=zqxnobodyq "${PY[@]}" scan --root "$TMPD/fx/pos" --files-from "$TMPD/pos.list" >"$TMPD/negname.out" 2>&1
nrc=$?
[ "$nrc" -eq 0 ] || blind "negative control (fabricated name): scanner rc=$nrc, expected 0"
echo golden_false.md >"$TMPD/neg.list"
"${PY[@]}" scan --root "$TMPD/fx/neg" --files-from "$TMPD/neg.list" >"$TMPD/neg.out" 2>&1
grc=$?
[ "$grc" -eq 0 ] || blind "golden-FALSE control: scanner rc=$grc, expected 0"
echo "CONTROL account=$LU_SRC positive=all-forms+layers+containers+path+symlink negative=fabricated-name golden-FALSE=placeholder+handle+package+sshd+ls: PASS"

# ── the real scan ────────────────────────────────────────────────────────
if git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  git -C "$ROOT" ls-files -z --format='%(objectmode) %(path)' >"$TMPD/files.raw" || blind "git ls-files failed"
  # drop submodule gitlinks (mode 160000): a gitlink is a commit id, not a file
  python3 -I -c 'import sys
d = open(sys.argv[1], "rb").read().split(b"\0")
sys.stdout.buffer.write(b"".join(x.split(b" ", 1)[1] + b"\0" for x in d if x and not x.startswith(b"160000 ")))' \
    "$TMPD/files.raw" >"$TMPD/files.list" || blind "cannot filter the git file list"
else
  # files AND symlinks: a link's target text is content the scanner reads
  (cd "$ROOT" && find . -path ./.git -prune -o \( -type f -o -type l \) -print0) >"$TMPD/files.list"
fi
[ -s "$TMPD/files.list" ] || blind "no file to scan under $ROOT"
JOUT="${JSON:-$TMPD/scan.json}"
rm -f -- "$JOUT"
"${PY[@]}" scan --root "$ROOT" --exclusions "$EXCL" --files-from0 "$TMPD/files.list" --json "$JOUT" 2>"$TMPD/scan.err"
src=$?
# the exit code must agree with the JSON the same run wrote
agree="$(python3 -I - "$JOUT" "$src" <<'PYEOF'
import json, sys
try:
    s = json.load(open(sys.argv[1]))["summary"]
    h, st = int(s["hits"]), int(s["stale_exclusions"])
except Exception:
    print("NO-JSON"); sys.exit(0)
rc = sys.argv[2]
ok = (rc == "0" and h == 0 and st == 0) or (rc == "1" and (h > 0 or st > 0))
print("AGREE" if ok else "DISAGREE hits=%d stale=%d" % (h, st))
PYEOF
)"
case "$src" in
  0|1) [ "$agree" = "AGREE" ] || blind "scanner rc=$src contradicts its JSON: ${agree:-no answer}" ;;
esac
case "$src" in
  0) echo "VERDICT: PASS"; exit 0 ;;
  1) echo "VERDICT: FAIL"; exit 1 ;;
  *) blind "scanner rc=$src: $(tail -1 "$TMPD/scan.err")" ;;
esac
