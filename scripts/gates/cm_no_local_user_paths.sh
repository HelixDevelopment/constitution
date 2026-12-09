#!/usr/bin/env bash
# cm_no_local_user_paths.sh — CM-NO-LOCAL-USER-PATHS gate (§11.4.10, §11.4.303, CON-584).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# Fails when the local operator account name appears inside a path-shaped
# string in any tracked file of the repository (text, Office/zip members,
# gzip/xz/bz2 streams, SQLite text cells, the PDF text layer, UTF-16 text).
# The forms are defined ONCE, in scripts/security/local_user_path_scan.py,
# which is also the tool that masks them; this gate only runs that scanner.
#
# ── Control needles (§11.4.273, §11.4.201(7)(b)) ──────────────────────────
#   1. scanner self-test: a positive needle per form, a fabricated-name
#      negative needle and golden-FALSE text (the USER placeholder, a forge
#      handle, a package segment) — all in memory;
#   2. real-path positive: the scanner writes one control file per form and
#      per container (docx, gz, sqlite, pdf, utf16) into a mktemp directory
#      and the SAME `scan` path must report every form there;
#   3. real-path negative: the same files scanned under a fabricated name
#      must report nothing, and the golden-FALSE file must report nothing.
#   Any control that misbehaves makes the verdict BLIND (2), never PASS.
#
# ── Exclusions ────────────────────────────────────────────────────────────
# docs/security/local_path_mask_exclusions.tsv: <glob>\t<reason>\t<item-id>.
# Every row needs a reason and a real tracked-item id; a row that matches no
# tracked file is STALE and fails the gate. The excluded files are still
# scanned and their hit count reported (they must stay visible).
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_no_local_user_paths.sh [--root <repo>] [--exclusions <tsv>] [--json <out>]
#   HELIX_LOCAL_USER  test seam for the account name (default: the OS user).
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
#   bash, git, python3, pdftotext (only when a tracked PDF exists).
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SCANNER="${CM_NO_LOCAL_USER_PATHS_SCANNER:-$ROOT/scripts/security/local_user_path_scan.py}"
EXCL=""
JSON=""
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="${2:?--root needs a value}"; shift 2 ;;
    --exclusions) EXCL="${2:?--exclusions needs a value}"; shift 2 ;;
    --json) JSON="${2:?--json needs a value}"; shift 2 ;;
    -h|--help) sed -n '2,40p' "$0"; exit 0 ;;
    *) echo "usage: $0 [--root R] [--exclusions TSV] [--json OUT]" >&2; exit 64 ;;
  esac
done
[ -n "$EXCL" ] || EXCL="$ROOT/docs/security/local_path_mask_exclusions.tsv"

blind() { echo "VERDICT: BLIND ($*)"; exit 2; }
[ -f "$SCANNER" ] || blind "scanner missing: $SCANNER"
[ -f "$EXCL" ] || blind "exclusions file missing: $EXCL"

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
missing="$(python3 -I - "$TMPD/pos.json" <<'PYEOF'
import json, sys
d = json.load(open(sys.argv[1]))
got = {h["form"].replace("utf16:", "utf16|") for h in d["hits"]}
forms = {f.split("|")[0] for f in got}
need = ["exact", "prefix", "encoded", "run_media", "enc_run_media", "macos",
        "json_escaped", "url_encoded", "tilde", "user_at", "utf16"]
# each container must be reached THROUGH its own layer, not by a raw-bytes
# accident (an uncompressed SQLite page or PDF stream also matches raw)
want = {"doc.docx": lambda h: h["file"].startswith("doc.docx!"),
        "log.gz": lambda h: h["file"] == "log.gz!decompressed",
        "t.db": lambda h: h["layer"] == "sqlite",
        "doc.pdf": lambda h: h["layer"].startswith("pdftotext"),
        "utf16.bin": lambda h: h["layer"] == "utf16"}
miss = [n for n in need if n not in forms]
miss += ["container:" + c for c, ok in want.items()
         if not any(h["file"].split("!")[0] == c and ok(h) for h in d["hits"])]
print(" ".join(miss))
PYEOF
)"
[ -z "$missing" ] || blind "positive control missed: $missing"
HELIX_LOCAL_USER=zqxnobodyq "${PY[@]}" scan --root "$TMPD/fx/pos" --files-from "$TMPD/pos.list" >"$TMPD/negname.out" 2>&1
nrc=$?
[ "$nrc" -eq 0 ] || blind "negative control (fabricated name): scanner rc=$nrc, expected 0"
echo golden_false.md >"$TMPD/neg.list"
"${PY[@]}" scan --root "$TMPD/fx/neg" --files-from "$TMPD/neg.list" >"$TMPD/neg.out" 2>&1
grc=$?
[ "$grc" -eq 0 ] || blind "golden-FALSE control: scanner rc=$grc, expected 0"
echo "CONTROL positive=11-forms+5-containers negative=fabricated-name golden-FALSE=placeholder+handle+package: PASS"

# ── the real scan ────────────────────────────────────────────────────────
if git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  git -C "$ROOT" ls-files >"$TMPD/files.list" || blind "git ls-files failed"
else
  (cd "$ROOT" && find . -path ./.git -prune -o -type f -print | sed 's#^\./##' | LC_ALL=C sort) >"$TMPD/files.list"
fi
[ -s "$TMPD/files.list" ] || blind "no file to scan under $ROOT"
JOUT="${JSON:-$TMPD/scan.json}"
"${PY[@]}" scan --root "$ROOT" --exclusions "$EXCL" --files-from "$TMPD/files.list" --json "$JOUT" 2>"$TMPD/scan.err"
src=$?
case "$src" in
  0) echo "VERDICT: PASS"; exit 0 ;;
  1) echo "VERDICT: FAIL"; exit 1 ;;
  *) blind "scanner rc=$src: $(tail -1 "$TMPD/scan.err")" ;;
esac
