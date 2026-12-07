#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_mermaid_renders.sh — CM-MERMAID-RENDERS gate (§11.4.258 — a diagram must be
# "rendered non-blank and non-degenerate").
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Every Mermaid block this repository ships is EXTRACTED and RENDERED with a real
# renderer, and the gate FAILs on any block that does not parse into a
# non-degenerate image. It exists because the gap was measured, not theorised:
# before this gate, `docs/diagrams/` was covered by a reachability gate
# (CM-DOC-REACHABILITY) and an orphan gate (CM-DIAGRAM-EMBEDDED-NOT-ORPHAN), and
# BOTH read LINKS. Neither renders anything, so a document could carry a Mermaid
# block that does not parse — an image nobody can see — and pass every check. A
# picture nobody can see is the same failure as a document nobody can reach.
#
# ── The oracle, and why it is needled first ──────────────────────────────────
# The verdict comes from the renderer's EXIT STATUS plus a minimum SVG size, and
# that oracle is CONTROL-NEEDLED before any document is judged (§11.4.273): a
# built-in known-good block is rendered first. If it does not render, the
# INSTRUMENT is broken and the gate reports BLIND (exit 2) — it never converts a
# broken renderer into a list of "broken documents". This is the §11.4.201(6)
# false-null guard: an unrenderable check and a clean check must never return
# the same quiet zero.
#
# Two measured traps are designed out, both found while building this gate:
#   * a "broken" fixture that is actually VALID Mermaid renders and exits 0 (its
#     bracket text becomes a label), so the gate trusts the exit status rather
#     than a regex over the block;
#   * the emitted SVG contains a stylesheet that DEFINES an `.error-icon` class
#     even for a clean diagram, so grepping the SVG for `error-icon` reports an
#     error on a perfectly good render — a carrier false-match (§11.4.201(7)(a)).
#     The gate therefore never greps the SVG for error markers.
#
# ── What it FAILs on ─────────────────────────────────────────────────────────
#   * a block whose first line is not a recognised Mermaid diagram keyword
#     (so a block that accidentally holds two diagrams, or prose, cannot pass);
#   * a block the renderer rejects (non-zero exit, or no SVG produced);
#   * a block whose SVG is degenerate (smaller than the minimum, i.e. blank).
#
# ── Exit codes (§11.4.201: BLIND is never a pass) ────────────────────────────
#   0 — every block rendered, OR there was nothing to check (SKIP, said so)
#   1 — at least one block failed to render (each offender is named)
#   2 — BLIND: no renderer on this host, or the control needle did not render,
#       so no judgement about any document is possible
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_mermaid_renders.sh [--root DIR] [--files FILE ...] [--report-control-needle]
#                         [--jobs N] [--quiet]
#     --root DIR   project root to scan (default: the git toplevel, or the CWD)
#     --files F    check only these Markdown files (incremental/pre-build use)
#     --report-control-needle  always print the control-needle result line
#     --jobs N     render N blocks concurrently (default 4)
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   env MERMAID_ROOTS   colon-separated subdirectories to scan (default: "docs")
#   env MERMAID_CMD     renderer command (default: mmdc)
#   env MERMAID_MIN_SVG minimum acceptable SVG bytes (default 600)
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One line per rendered block, a named FAIL line per offender, and a final
#   machine-readable `VERDICT: PASS|FAIL|BLIND|SKIP` line. Callers MUST parse the
#   VERDICT line: the exit code alone is ambiguous by design (0 covers PASS and
#   SKIP, per the house gate convention).
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Writes only under a temporary directory (extracted blocks, SVGs, puppeteer
#   config); removes it on exit. Touches no tracked file.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, and a Mermaid renderer (mmdc, i.e. @mermaid-js/mermaid-cli,
#   which needs a headless Chromium). The renderer is invoked with
#   --no-sandbox because the harness runs in a container where Chromium's
#   unprivileged sandbox is unavailable; only local, repository content is
#   rendered. Absent renderer ⇒ exit 2, never 0.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.258 (the four diagram classes + the render mandate), §11.4.201(6)(7)
#   (blind instrument / carrier false-match), §11.4.273 (control needle),
#   §11.4.220 (diagrams stay diffable open-format source), §11.4.107(10)
#   (self-validated analyzer), cm_doc_reachability.sh and
#   cm_diagram_embedded_not_orphan.sh (the two LINK-reading siblings this gate
#   complements — reachability and visibility, not just presence), and
#   cm_mermaid_renders_mutation_test.sh (its paired §1.1 mutation test).
#
# Classification: universal (§11.4.17) — carries zero project literals; a
# consumer supplies its scan roots and renderer as DATA per §11.4.35.

set -u

ROOT=""
FILES=()
QUIET=0
REPORT_NEEDLE=0

# verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ temp path for paths)
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi

# Each of these decides the verdict: the renderer (a command NAME resolved on PATH, so value not path — a resolved
# absolute path would defeat command -v), the minimum SVG size, the ROOT-RELATIVE scan roots and the job count. Guarding
# straight into the canonical names means the renderer children (exported below) inherit ONLY the guarded values, never a
# rejected ambient one.
cm_gate_env_set JOBS MERMAID_JOBS "4" value
cm_gate_env_set MERMAID_CMD MERMAID_CMD "mmdc" value
cm_gate_env_set MERMAID_MIN_SVG MERMAID_MIN_SVG "600" value
cm_gate_env_set MERMAID_ROOTS MERMAID_ROOTS "docs" value

while [ $# -gt 0 ]; do
    case "$1" in
        --root) shift; ROOT="${1:?--root needs a value}" ;;
        --files) shift; while [ $# -gt 0 ] && [ "${1#--}" = "$1" ]; do FILES+=("$1"); shift; done; continue ;;
        --jobs) shift; JOBS="${1:?--jobs needs a value}"; shift; continue ;;
        --quiet) QUIET=1 ;;
        --report-control-needle) REPORT_NEEDLE=1 ;;
        -h|--help) sed -n '2,90p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'cm_mermaid_renders: unknown argument %s (try --help)\n' "$1" >&2; exit 2 ;;
    esac
    shift
done

case "$JOBS" in ''|*[!0-9]*|0) JOBS=4 ;; esac

if [ -z "$ROOT" ]; then
    ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
fi
[ -d "$ROOT" ] || { printf 'VERDICT: BLIND\n'; printf 'cm_mermaid_renders: no such root: %s\n' "$ROOT" >&2; exit 2; }

say() { [ "$QUIET" -eq 1 ] || printf '%s\n' "$*"; }

# ── renderer present? ────────────────────────────────────────────────────────
if ! command -v "$MERMAID_CMD" >/dev/null 2>&1; then
    printf 'VERDICT: BLIND\n'
    printf 'cm_mermaid_renders: renderer %s not found on PATH — cannot judge any diagram (§11.4.201(6): BLIND is never a pass)\n' "$MERMAID_CMD" >&2
    exit 2
fi

tmp="$(mktemp -d)"
cleanup() { rm -rf "${tmp:?must be non-empty}"; }
trap cleanup EXIT INT TERM

# Chromium's unprivileged sandbox is unavailable in the container this runs in;
# only local repository content is rendered, so --no-sandbox is scoped to that.
cat >"$tmp/pp.json" <<'JSON'
{"args":["--no-sandbox","--disable-setuid-sandbox","--disable-dev-shm-usage"]}
JSON

render() { # IN.mmd OUT.svg -> 0 ok / nonzero
    "$MERMAID_CMD" -i "$1" -o "$2" -p "$tmp/pp.json" --quiet >"$tmp/render.log" 2>&1
}

# ── control needle: prove the instrument can see BEFORE judging documents ────
cat >"$tmp/needle.mmd" <<'MMD'
flowchart TD
    A["control"] --> B["needle"]
MMD
if ! render "$tmp/needle.mmd" "$tmp/needle.svg" \
   || [ ! -s "$tmp/needle.svg" ] \
   || [ "$(wc -c <"$tmp/needle.svg")" -lt "$MERMAID_MIN_SVG" ]; then
    printf 'VERDICT: BLIND\n'
    printf 'control-needle: FAILED — the renderer could not render a known-good block, so a document failure cannot be told apart from a broken instrument (§11.4.273)\n' >&2
    exit 2
fi
if [ "$REPORT_NEEDLE" -eq 1 ] || [ "$QUIET" -eq 0 ]; then
    printf 'control-needle: rendered OK (%s bytes) — the instrument can see\n' "$(wc -c <"$tmp/needle.svg")"
fi

# ── collect the Markdown files to scan ───────────────────────────────────────
list="$tmp/files.txt"
: >"$list"
if [ "${#FILES[@]}" -gt 0 ]; then
    for f in "${FILES[@]}"; do [ -f "$f" ] && printf '%s\n' "$f" >>"$list"; done
else
    roots=()
    IFS=':' read -r -a _r <<<"$MERMAID_ROOTS"
    for r in "${_r[@]}"; do [ -d "$ROOT/$r" ] && roots+=("$ROOT/$r"); done
    # A project with no conventional docs root is scanned whole rather than
    # silently skipped: a false SKIP would be the very bluff this gate removes.
    [ "${#roots[@]}" -gt 0 ] || roots=("$ROOT")
    find "${roots[@]}" -type f -name '*.md' \
        -not -path '*/.git/*' -not -path '*/node_modules/*' -not -path '*/.pi/*' \
        -not -path '*/vendor/*' -not -path '*/_build/*' 2>/dev/null | sort -u >"$list"
fi

nfiles="$(wc -l <"$list" | tr -d ' ')"
if [ "$nfiles" -eq 0 ]; then
    printf 'VERDICT: SKIP\n'
    say 'cm_mermaid_renders: no Markdown files to scan'
    exit 0
fi

# ── extract every block, keeping its file and line for the report ────────────
# python3 does the extraction because the block boundary is a fence, and a
# shell/awk splitter mangles blocks containing a bare ``` inside a label.
python3 - "$list" "$tmp" <<'PY'
import json, pathlib, re, sys

list_path, out_dir = sys.argv[1], pathlib.Path(sys.argv[2])
manifest = []
known = ("flowchart", "graph", "sequencediagram", "statediagram", "statediagram-v2",
         "classdiagram", "erdiagram", "journey", "gantt", "pie", "gitgraph",
         "mindmap", "timeline", "quadrantchart", "requirementdiagram",
         "c4context", "c4container", "c4component", "c4dynamic", "sankey-beta",
         "xychart-beta", "block-beta", "packet-beta", "architecture-beta", "kanban")
for line in pathlib.Path(list_path).read_text().splitlines():
    if not line.strip():
        continue
    p = pathlib.Path(line)
    try:
        text = p.read_text(encoding="utf-8", errors="replace")
    except OSError:
        continue
    for i, m in enumerate(re.finditer(r"^```mermaid[ \t]*\n(.*?)^```", text, re.S | re.M), 1):
        body = m.group(1)
        first = next((ln.strip() for ln in body.splitlines() if ln.strip()), "")
        opener = first.split()[0].lower() if first else ""
        out = out_dir / ("blk_%03d.mmd" % len(manifest))
        out.write_text(body, encoding="utf-8")
        manifest.append({
            "file": str(p),
            "block": i,
            "line": text[: m.start()].count("\n") + 1,
            "opener": opener,
            "opener_known": opener in known,
            "mmd": str(out),
        })
pathlib.Path(out_dir, "manifest.json").write_text(json.dumps(manifest))
print(len(manifest))
PY

nblocks="$(python3 -c 'import json,sys;print(len(json.load(open(sys.argv[1]))))' "$tmp/manifest.json")"
if [ "$nblocks" -eq 0 ]; then
    printf 'VERDICT: SKIP\n'
    say 'cm_mermaid_renders: no mermaid blocks found in the scanned Markdown'
    exit 0
fi
say "cm_mermaid_renders: ${nblocks} block(s) in ${nfiles} file(s)"

# ── render each block (bounded parallelism) ─────────────────────────────────
cat >"$tmp/one.sh" <<'ONE'
#!/usr/bin/env bash
set -u
mmd="$1"; svg="${mmd%.mmd}.svg"
if "$MERMAID_CMD" -i "$mmd" -o "$svg" -p "$MERMAID_PP" --quiet >"${mmd%.mmd}.log" 2>&1 \
   && [ -s "$svg" ] && [ "$(wc -c <"$svg")" -ge "$MERMAID_MIN_SVG" ]; then
    printf 'OK\t%s\t%s\n' "$mmd" "$(wc -c <"$svg")"
else
    printf 'BAD\t%s\t%s\n' "$mmd" "$(tail -c 400 "${mmd%.mmd}.log" 2>/dev/null | tr '\n' ' ')"
fi
ONE
chmod +x "$tmp/one.sh"
export MERMAID_CMD MERMAID_MIN_SVG MERMAID_PP="$tmp/pp.json"
python3 -c 'import json,sys;[print(b["mmd"]) for b in json.load(open(sys.argv[1]))]' "$tmp/manifest.json" \
    | xargs -r -P "$JOBS" -n 1 "$tmp/one.sh" >"$tmp/results.tsv" 2>&1

# ── judge ───────────────────────────────────────────────────────────────────
report="$(python3 - "$tmp/manifest.json" "$tmp/results.tsv" "$ROOT" <<'PY'
import json, sys

manifest = json.load(open(sys.argv[1]))
results = {}
for line in open(sys.argv[2], errors="replace"):
    parts = line.rstrip("\n").split("\t")
    if len(parts) >= 2:
        results[parts[1]] = (parts[0], parts[2] if len(parts) > 2 else "")
root = sys.argv[3].rstrip("/") + "/"

fails, oks = [], 0
for b in manifest:
    verdict, detail = results.get(b["mmd"], ("MISSING", "the renderer produced no result line"))
    rel = b["file"][len(root):] if b["file"].startswith(root) else b["file"]
    if not b["opener_known"]:
        fails.append("%s:%d block %d — first line is not a Mermaid diagram keyword (got %r); a block holding "
                     "two diagrams or prose cannot pass" % (rel, b["line"], b["block"], b["opener"]))
    elif verdict != "OK":
        fails.append("%s:%d block %d — render FAILED (%s)" % (rel, b["line"], b["block"], detail.strip()[:200]))
    else:
        oks += 1
for f in fails:
    print("FAIL: " + f)
print("RESULT\t%d\t%d" % (oks, len(fails)))
PY
)"
printf '%s\n' "$report" | grep -v '^RESULT' || true
line="$(printf '%s\n' "$report" | grep '^RESULT' || true)"
oks="$(printf '%s' "$line" | cut -f2)"
nfail="$(printf '%s' "$line" | cut -f3)"

if [ "${nfail:-1}" -eq 0 ]; then
    printf 'VERDICT: PASS\n'
    say "cm_mermaid_renders: ${oks}/${nblocks} block(s) rendered"
    exit 0
fi
printf 'VERDICT: FAIL\n'
printf 'cm_mermaid_renders: %s of %s block(s) did not render\n' "$nfail" "$nblocks" >&2
exit 1
