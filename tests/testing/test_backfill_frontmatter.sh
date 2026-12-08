#!/usr/bin/env bash
#
# Purpose
#   Regression test for the frontmatter-blind `find_h1` defect in
#   `scripts/testing/backfill_md_metadata.py`. Commit 318e1ec5 ran that tool over
#   the tree; for any SKILL.md whose YAML frontmatter held a `# comment` line the
#   tool took the comment as "the document H1" and inserted the §11.4.61 metadata
#   table + `## Table of contents` INSIDE the frontmatter, so pi 1.8.0's
#   `parseFrontmatter` failed ("Implicit keys need to be on a single line") and 7
#   skills were dropped at load time.
#
#     F1 YAML-COMMENT-NOT-H1   frontmatter containing `# comment`: the table is
#                              NOT inside the frontmatter and IS under the body H1.
#     F2 FRONTMATTER-INTACT    the frontmatter block is byte-identical after apply.
#     F3 NO-FRONTMATTER        a file without frontmatter behaves as before.
#     F4 UNTERMINATED          an unterminated `---` opener is not frontmatter
#                              (same rule as pi: no closing line, no frontmatter);
#                              the tool must not crash and must not corrupt.
#     F5 CRLF                  CRLF frontmatter is recognised.
#     F6 FENCE-DASHES          `---` inside a body code fence is not a closer, and
#                              a fenced `# x` is not an H1 (existing behaviour kept).
#     F7 IDEMPOTENT            a second apply is byte-identical.
#     F8 ALL-SKILLS-PARSE      every skills/*/SKILL.md frontmatter parses, and (F8c)
#                              so does every other tracked *.md that carries
#                              frontmatter. Parser: pi's own parseFrontmatter
#                              (read-only import from the NEWEST installed pi,
#                              `sort -V`) and/or PyYAML with pi's closing rule. The
#                              parser actually used is printed. Each variant SKIPs
#                              honestly when its parser is absent; BOTH absent is
#                              BLIND = FAIL (non-zero exit), proven by F8n below.
#     F8n NEGATIVE-CONTROL     the test re-run with both parsers hidden MUST exit
#                              non-zero and say BLIND (§11.4.201(6)/§11.4.273).
#     F10..F20 PI-BOUNDARY     the tool's frontmatter boundary equals pi's
#                              (BOM, `--- # end` and `----` closers, trailing spaces,
#                              fence line inside frontmatter, body `---` hr with no
#                              frontmatter) — judged by an oracle written at the TEXT
#                              level from pi's own string operations, not by the
#                              tool's line-based code. Pi's real parser is also run
#                              over every fixture when present.
#     F21..F24 LONG-FRONTMATTER header windows are offset by the frontmatter: a long
#                              frontmatter never yields a duplicate table/row, and
#                              doc_revision_bump.sh still finds the header (S2).
#     F25 CORRUPT-FM           a table/ToC already inside frontmatter is reported
#                              (skip-corrupt-frontmatter), never stacked (S3).
#     F26 SCAFFOLD             doc_header_scaffold.py never puts its header inside
#                              frontmatter (same class).
#     F9 PAIRED-MUTATIONS      every mutant of the tool (and of doc_revision_bump.sh)
#                              MUST be killed by the fixtures (§1.1); the mutants
#                              include the independent reviewer's M2/M7/M8/M9.
#
# Usage
#   bash tests/testing/test_backfill_frontmatter.sh [--quiet]
#   env: SKILLS_ROOT (default: repo root) ; PI_FRONTMATTER_JS (override path).
#
# Inputs / Outputs
#   Repository skills/ tree (read-only). PASS/FAIL/SKIP lines; exit 0 when no FAIL.
#
# Side-effects
#   One mktemp -d sandbox under $TMPDIR, removed on exit (path-guarded, §11.4.287).
#
# Dependencies
#   bash, python3, git, mktemp; optional: node + installed pi, PyYAML.
#
# Cross-references
#   §11.4.61, §1.1, §11.4.18, §11.4.201, scripts/testing/backfill_md_metadata.py,
#   tests/testing/test_backfill_md_metadata.sh.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TOOL="$REPO_ROOT/scripts/testing/backfill_md_metadata.py"
BUMP="$REPO_ROOT/scripts/testing/doc_revision_bump.sh"
SCAFFOLD="$REPO_ROOT/scripts/testing/doc_header_scaffold.py"
SKILLS_ROOT="${SKILLS_ROOT:-$REPO_ROOT}"
THIS="$SCRIPT_DIR/$(basename "${BASH_SOURCE[0]}")"
QUIET=0
[[ "${1:-}" == "--quiet" ]] && QUIET=1
PASS=0; FAIL=0; SKIP=0
ok()   { PASS=$((PASS+1)); [[ $QUIET -eq 0 ]] && printf 'PASS  %s\n' "$1"; return 0; }
bad()  { FAIL=$((FAIL+1)); printf 'FAIL  %s\n' "$1"; return 0; }
skip() { SKIP=$((SKIP+1)); printf 'SKIP  %s\n' "$1"; return 0; }

SANDBOX="$(mktemp -d "${TMPDIR:-/tmp}/backfill-fm-test.XXXXXX")" || { echo "FATAL: no sandbox" >&2; exit 1; }
cleanup() {
    case "$SANDBOX" in
        "${TMPDIR:-/tmp}"/backfill-fm-test.?*) rm -rf -- "${SANDBOX:?}" ;;
        *) echo "WARN: refusing to remove unexpected path: $SANDBOX" >&2 ;;
    esac
}
trap cleanup EXIT

# ORACLE (pi's rule, written at the TEXT level from pi 1.8.0's extractFrontmatter string
# operations: stripBom, newline normalisation, startsWith('---'), indexOf('\n---', 3),
# slice(4, end)). Deliberately NOT the tool's line-based implementation, so the two can
# disagree and the test can see it (§11.4.245 oracle independence).
cat > "$SANDBOX/fm.py" <<'PY'
import re, sys

def split(text):
    """(frontmatter, body) per pi's extractFrontmatter; (None, text) when none."""
    if text.startswith("﻿"):
        text = text[1:]
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    if not text.startswith("---"):
        return None, text
    end = text.find("\n---", 3)
    if end == -1:
        return None, text
    return text[4:end], text[end + 4:]

def rd(path):
    return open(path, encoding="utf-8", newline="").read()

if __name__ == "__main__":
    mode, path = sys.argv[1], sys.argv[2]
    fm, body = split(rd(path))
    if mode == "fm":
        sys.stdout.write(fm if fm is not None else "")
    elif mode in ("check", "checkt"):
        if fm is None:
            sys.exit(3)
        if "| Field | Value |" in fm or "## Table of contents" in fm:
            sys.exit(1)
        good = "| Field | Value |" in body
        if mode == "check":
            good = good and "## Table of contents" in body
        sys.exit(0 if good else 1)
    elif mode == "same":                      # same <orig> <after>: frontmatter text equal
        fm2, _ = split(rd(sys.argv[3]))
        sys.exit(0 if (fm is not None and fm == fm2) else 1)
    elif mode == "hr":                        # no frontmatter; table + ToC with A and B
        ok = (fm is None and "| Field | Value |" in body
              and re.search(r"^- \[A\]\(#a\)$", body, re.M)
              and re.search(r"^- \[B\]\(#b\)$", body, re.M))
        sys.exit(0 if ok else 1)
    elif mode == "count":                     # count <path> <literal>: print occurrences
        print(rd(path).count(sys.argv[3]))
PY

# Fixture writer: bytes-exact so BOM / CRLF / trailing spaces / long frontmatter are real.
cat > "$SANDBOX/mkfix.py" <<'PY'
import os, sys
d = sys.argv[1]
def w(name, text, crlf=False):
    if crlf:
        text = text.replace("\n", "\r\n")
    with open(os.path.join(d, name), "w", encoding="utf-8", newline="") as fh:
        fh.write(text)
AB = "\n## A\n\nx\n\n## B\n\ny\n"
w("skill.md", "---\nname: demo\ndescription: a demo skill\nversion: 1.0.0\n\n"
  "# --- superset fields (a YAML comment that looks like an H1) ---\n"
  "# Optional consumer fields below\ntriggers:\n  - demo\n---\n# Demo skill\n\nIntro text.\n" + AB)
w("plain.md", "# Plain doc\n\nintro\n" + AB)
w("unterminated.md", "---\nname: broken\n# not a heading\n\n# Real H1\n" + AB)
w("crlf.md", "---\nname: crlf\n# yaml comment\ndescription: d\n---\n# Crlf skill\n" + AB, crlf=True)
w("fence.md", "---\nname: fence\n# yaml comment\n---\n# Fence doc\n\n```yaml\n---\n# not a heading\n---\n```\n" + AB)
w("bom.md", "﻿---\nname: bom\n# yaml comment\n---\n# Bom skill\n" + AB)
w("pclose.md", "---\nname: pc\n# yaml comment\n--- # end\n# Pc skill\n" + AB)
w("dash4.md", "---\nname: d4\n# yaml comment\n----\n# D4 skill\n" + AB)
w("dash4open.md", "----\nname: d4o\n# yaml comment\n---\n# D4o skill\n" + AB)
w("trail.md", "--- \nname: tr\n# yaml comment\n--- \n# Trail skill\n" + AB)
w("hr.md", "# Hr doc\n\nintro\n\n---\n\n## A\n\nx\n\n---\n\n## B\n\ny\n")
w("fencefm.md", "---\nname: ff\nnotes: |\n  ```python\n  # yaml comment\n---\n# Ff skill\n" + AB)
fill = "".join("# filler comment %d\n" % i for i in range(45))
w("longfm.md", "---\nname: long\n" + fill + "---\n# Long skill\n" + AB)
w("longpart.md", "---\nname: lp\n" + fill + "---\n# Longpart skill\n\n| Field | Value |\n|---|---|\n"
  "| Revision | 2 |\n| Last modified | 2026-01-01T00:00:00Z |\n| Status | active |\n" + AB)
w("corrupt.md", "---\nname: c\n| Field | Value |\n|---|---|\n| Revision | 1 |\n\n"
  "## Table of contents\n\n- [A](#a)\n---\n# Corrupt skill\n" + AB)
PY

# fixture_run TOOL: fresh repo, write fixtures, apply TOOL, emit "PASS name"/"FAIL name".
fixture_run() {
    local tool="$1" d="$SANDBOX/run.$RANDOM.$RANDOM"
    mkdir -p "$d/orig" && cd "$d" || return 1
    git init -q . && git config user.email t@example.invalid && git config user.name t
    python3 "$SANDBOX/mkfix.py" "$d"
    cp -- "$d"/*.md "$d/orig/" && ( cd "$d" && git add -A -- '*.md' && git reset -q orig 2>/dev/null; git commit -qm fixtures ) >/dev/null 2>&1
    local dry; dry="$(python3 "$tool" --root "$d" --dry-run 2>&1)"
    python3 "$tool" --root "$d" --apply --quiet >/dev/null 2>&1 || echo "FAIL F0 tool apply rc != 0"
    local fm="$SANDBOX/fm.py" f
    chk() { local name="$1"; shift; if "$@" >/dev/null 2>&1; then echo "PASS $name"; else echo "FAIL $name"; fi; }
    for f in skill bom pclose dash4 dash4open trail crlf fence fencefm longfm; do
        chk "F10 pi-boundary $f: no table/ToC in frontmatter, both under body H1" python3 "$fm" check "$d/$f.md"
        chk "F11 pi-boundary $f: frontmatter text unchanged" python3 "$fm" same "$d/orig/$f.md" "$d/$f.md"
    done
    chk "F1b table is first block under '# Demo skill'" \
        bash -c "awk '/^# Demo skill/{f=1;next} f&&NF{print;exit}' '$d/skill.md' | grep -q '^| Field | Value |'"
    chk "F3 no-frontmatter file gets table under its H1" \
        bash -c "awk '/^# Plain doc/{f=1;next} f&&NF{print;exit}' '$d/plain.md' | grep -q '^| Field | Value |'"
    chk "F4 unterminated opener = not frontmatter (as pi): handled" grep -q '^| Field | Value |' "$d/unterminated.md"
    chk "F6 fenced --- / # x ignored" \
        bash -c "awk '/^# Fence doc/{f=1;next} f&&NF{print;exit}' '$d/fence.md' | grep -q '^| Field | Value |'"
    chk "F12 body --- hr with no frontmatter is not an opener (M2)" python3 "$fm" hr "$d/hr.md"
    chk "F13 BOM kept after apply" bash -c "head -c3 '$d/bom.md' | od -An -tx1 | grep -q 'ef bb bf'"
    chk "F25 corrupt frontmatter (table/ToC inside) left byte-identical" cmp -s "$d/orig/corrupt.md" "$d/corrupt.md"
    chk "F25b corrupt frontmatter is REPORTED as skip-corrupt-frontmatter" \
        bash -c "printf '%s' \"\$1\" | grep -q 'skip-corrupt-frontmatter'" _ "$(python3 "$tool" --root "$d" --dry-run 2>&1; echo "$dry")"
    # long frontmatter: second apply must be a no-op (S2) and must not duplicate rows
    ( cd "$d" && git add -A -- '*.md' && git reset -q orig 2>/dev/null; git commit -qm run1 ) >/dev/null 2>&1
    python3 "$tool" --root "$d" --apply --quiet >/dev/null 2>&1
    chk "F7 second apply is a no-op on every fixture (incl. 47-line frontmatter)" \
        bash -c "cd '$d' && [ -z \"\$(git status --porcelain -- '*.md' ':!orig')\" ]"
    chk "F21 long frontmatter: exactly ONE metadata table" bash -c "[ \"\$(python3 '$fm' count '$d/longfm.md' '| Field | Value |')\" = 1 ]"
    chk "F22 long frontmatter + partial table: exactly ONE table" bash -c "[ \"\$(python3 '$fm' count '$d/longpart.md' '| Field | Value |')\" = 1 ]"
    chk "F22b long frontmatter + partial table: exactly ONE Created row" bash -c "[ \"\$(python3 '$fm' count '$d/longpart.md' '| Created |')\" = 1 ]"
    chk "F22c long frontmatter + partial table: exactly ONE Status row" bash -c "[ \"\$(python3 '$fm' count '$d/longpart.md' '| Status |')\" = 1 ]"
    cd "$SANDBOX" || true
}

# bump_run SCRIPT: doc_revision_bump.sh must find a header that sits below a LONG frontmatter,
# and must ignore a decoy table row INSIDE frontmatter.
bump_run() {
    local script="$1" d="$SANDBOX/bump.$RANDOM.$RANDOM"
    mkdir -p "$d/docs" || return 1
    python3 - "$d/docs" <<'PY'
import os, sys
d = sys.argv[1]
fill = "".join("# filler comment %d\n" % i for i in range(45))
hdr = "\n| Field | Value |\n|---|---|\n| Revision | 3 |\n| Created | 2026-01-01 |\n| Last modified | 2026-01-01T00:00:00Z |\n| Status | active |\n"
open(os.path.join(d, "long.md"), "w").write("---\nname: l\n" + fill + "---\n# Long\n" + hdr + "\n## A\n\nx\n\n## B\n\ny\n")
open(os.path.join(d, "decoy.md"), "w").write("---\nname: dc\nnotes: |\n  | Revision | 9 |\n---\n# Decoy\n" + hdr + "\n## A\n\nx\n\n## B\n\ny\n")
PY
    bash "$script" --force --quiet "$d/docs/long.md" >/dev/null 2>&1
    if grep -q '^| Revision | 4 |' "$d/docs/long.md"; then echo "PASS F23 bump finds header below 47-line frontmatter"; else echo "FAIL F23 bump finds header below 47-line frontmatter"; fi
    bash "$script" --force --quiet "$d/docs/decoy.md" >/dev/null 2>&1
    if grep -q '^| Revision | 4 |' "$d/docs/decoy.md" && grep -q '^  | Revision | 9 |' "$d/docs/decoy.md"; then
        echo "PASS F24 bump ignores a decoy Revision row inside frontmatter"; else echo "FAIL F24 bump ignores a decoy Revision row inside frontmatter"; fi
}

# scaffold_run SCRIPT: the header must land under the body H1, not inside frontmatter.
scaffold_run() {
    local script="$1" d="$SANDBOX/scaf.$RANDOM.$RANDOM"
    mkdir -p "$d/docs" && ( cd "$d" && git init -q . ) || return 1
    python3 - "$d/docs" <<'PY'
import os, sys
open(os.path.join(sys.argv[1], "fm.md"), "w").write("---\nname: s\n# yaml comment\n---\n# Scaf doc\n\nintro\n")
PY
    python3 "$script" --root "$d" --exemptions /nonexistent/none.tsv --apply --quiet --timestamp 2026-12-08T00:00:00Z >/dev/null 2>&1
    python3 - "$d/docs/fm.md" "$SANDBOX/fm.py" <<'PY' && echo "PASS F26 scaffold header under body H1, not in frontmatter" || echo "FAIL F26 scaffold header under body H1, not in frontmatter"
import sys
sys.path.insert(0, __import__("os").path.dirname(sys.argv[2]))
import fm
f, body = fm.split(fm.rd(sys.argv[1]))
sys.exit(0 if (f is not None and "**Revision:**" not in f and "**Revision:** 1" in body) else 1)
PY
}

report_lines() { # stdin: PASS/FAIL lines
    local line
    while IFS= read -r line; do
        case "$line" in
            PASS\ *) ok "${line#PASS }" ;;
            FAIL\ *) bad "${line#FAIL }" ;;
        esac
    done
}

# ---- F8: every shipped skill (and every other tracked frontmatter doc) parses ----
run_f8() {
    local ran=0
    shopt -s nullglob
    local SKILL_FILES=("$SKILLS_ROOT"/skills/*/SKILL.md)
    if [[ ${#SKILL_FILES[@]} -eq 0 ]]; then
        bad "F8 BLIND: no skills/*/SKILL.md found under $SKILLS_ROOT"; return
    fi
    # every other tracked *.md that pi's rule treats as having frontmatter (T3)
    local OTHER_FILES=() f
    if git -C "$SKILLS_ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        while IFS= read -r -d '' f; do
            python3 - "$SKILLS_ROOT/$f" "$SANDBOX" <<'PY' && OTHER_FILES+=("$SKILLS_ROOT/$f")
import sys
sys.path.insert(0, sys.argv[2])
import fm
try:
    t = fm.rd(sys.argv[1])
except Exception:
    sys.exit(1)
sys.exit(0 if fm.split(t)[0] is not None else 1)
PY
        done < <(git -C "$SKILLS_ROOT" ls-files -z -- '*.md')
    fi
    local PI_JS="${PI_FRONTMATTER_JS:-}"
    if [[ -z "$PI_JS" ]]; then
        PI_JS="$(printf '%s\n' "$HOME"/.pi/agent/install/releases/*/node_modules/@earendil-works/pi-coding-agent/dist/utils/frontmatter.js | sort -V | tail -1)"
    fi
    if [[ -n "$PI_JS" && -f "$PI_JS" ]] && command -v node >/dev/null 2>&1; then
        cat > "$SANDBOX/pi_check.mjs" <<'JS'
import { pathToFileURL } from "node:url";
import fs from "node:fs";
const { parseFrontmatter } = await import(pathToFileURL(process.argv[2]));
const needName = process.argv[3] === "skill";
let bad = 0;
for (const f of process.argv.slice(4)) {
  try { const { frontmatter } = parseFrontmatter(fs.readFileSync(f, "utf-8"));
        if (needName && !frontmatter.name) throw new Error("no name field");
  } catch (e) { bad++; console.log("  parse-fail " + f + " :: " + String(e.message).split("\n")[0]); }
}
process.exit(bad ? 1 : 0);
JS
        ran=$((ran+1))
        echo "INFO  F8 parser: pi parseFrontmatter ($PI_JS)"
        local OUT
        if OUT="$(node "$SANDBOX/pi_check.mjs" "$PI_JS" skill "${SKILL_FILES[@]}" 2>&1)"; then
            ok "F8a pi parseFrontmatter parses all ${#SKILL_FILES[@]} skills"
        else bad "F8a pi parseFrontmatter failures:"$'\n'"$OUT"; fi
        if [[ ${#OTHER_FILES[@]} -gt 0 ]]; then
            if OUT="$(node "$SANDBOX/pi_check.mjs" "$PI_JS" any "${OTHER_FILES[@]}" 2>&1)"; then
                ok "F8c pi parseFrontmatter parses all ${#OTHER_FILES[@]} other tracked frontmatter docs"
            else bad "F8c pi parseFrontmatter failures:"$'\n'"$OUT"; fi
        else skip "F8c no other tracked frontmatter docs (or not a git tree)"; fi
    else
        skip "F8a pi parser: no installed pi frontmatter.js (or no node) — reason: pi absent"
    fi
    if python3 -c "import yaml" 2>/dev/null; then
        ran=$((ran+1))
        echo "INFO  F8 parser: PyYAML safe_load with pi's closing rule"
        cat > "$SANDBOX/ycheck.py" <<'PY'
import sys, yaml
sys.path.insert(0, sys.argv[1])
import fm
need = sys.argv[2] == "skill"
bad = 0
for f in sys.argv[3:]:
    try:
        y, _ = fm.split(fm.rd(f))
        if y is None: raise ValueError("no frontmatter block")
        d = yaml.safe_load(y)
        if need and (not isinstance(d, dict) or not d.get("name")): raise ValueError("no name")
    except Exception as e:
        bad += 1; print("  parse-fail", f, "::", str(e).splitlines()[0])
sys.exit(1 if bad else 0)
PY
        local PYOUT
        if PYOUT="$(python3 "$SANDBOX/ycheck.py" "$SANDBOX" skill "${SKILL_FILES[@]}" 2>&1)"; then
            ok "F8b PyYAML parses all ${#SKILL_FILES[@]} skills"
        else bad "F8b PyYAML failures:"$'\n'"$PYOUT"; fi
        if [[ ${#OTHER_FILES[@]} -gt 0 ]]; then
            if PYOUT="$(python3 "$SANDBOX/ycheck.py" "$SANDBOX" any "${OTHER_FILES[@]}" 2>&1)"; then
                ok "F8d PyYAML parses all ${#OTHER_FILES[@]} other tracked frontmatter docs"
            else bad "F8d PyYAML failures:"$'\n'"$PYOUT"; fi
        fi
    else
        skip "F8b PyYAML parser — reason: PyYAML not installed"
    fi
    if [[ $ran -eq 0 ]]; then
        bad "F8 BLIND: neither pi's parser nor PyYAML is available — nothing parsed any skill; a zero-parser run is NOT a pass (§11.4.201(6))"
    fi
}

if [[ -n "${FM_ONLY_F8:-}" ]]; then
    run_f8
    printf '\n--- summary ---\npassed: %d\nfailed: %d\nskipped: %d\n' "$PASS" "$FAIL" "$SKIP"
    if [[ $FAIL -gt 0 ]]; then echo "RESULT: FAIL"; exit 1; fi
    echo "RESULT: PASS"; exit 0
fi

# ---- fixtures through the real tool ------------------------------------------
report_lines < <(fixture_run "$TOOL")
report_lines < <(bump_run "$BUMP")
report_lines < <(scaffold_run "$SCAFFOLD")

# pi's REAL parser over every fixture, before vs after (when pi is present)
PI_JS2="${PI_FRONTMATTER_JS:-$(printf '%s\n' "$HOME"/.pi/agent/install/releases/*/node_modules/@earendil-works/pi-coding-agent/dist/utils/frontmatter.js | sort -V | tail -1)}"
if [[ -f "$PI_JS2" ]] && command -v node >/dev/null 2>&1; then
    cat > "$SANDBOX/pi_cmp.mjs" <<'JS'
import { pathToFileURL } from "node:url";
import fs from "node:fs";
const { parseFrontmatter } = await import(pathToFileURL(process.argv[2]));
let bad = 0;
for (const n of ["skill","bom","pclose","dash4","dash4open","trail","crlf","fence","fencefm","longfm"]) {
  try {
    const a = parseFrontmatter(fs.readFileSync(process.argv[3] + "/" + n + ".md", "utf-8")).frontmatter;
    const b = parseFrontmatter(fs.readFileSync(process.argv[4] + "/" + n + ".md", "utf-8")).frontmatter;
    if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error("frontmatter changed");
  } catch (e) { bad++; console.log("  " + n + " :: " + String(e.message).split("\n")[0]); }
}
process.exit(bad ? 1 : 0);
JS
    PIDIR="$SANDBOX/pirun"; mkdir -p "$PIDIR/orig" && ( cd "$PIDIR" && git init -q . && python3 "$SANDBOX/mkfix.py" "$PIDIR" && cp -- ./*.md orig/ && git add -A -- '*.md' >/dev/null 2>&1; git -c user.email=t@e.i -c user.name=t commit -qm f >/dev/null 2>&1 )
    python3 "$TOOL" --root "$PIDIR" --apply --quiet >/dev/null 2>&1
    if OUT="$(node "$SANDBOX/pi_cmp.mjs" "$PI_JS2" "$PIDIR/orig" "$PIDIR" 2>&1)"; then
        ok "F14 pi's REAL parser: parsed frontmatter identical before/after on every fixture"
    else bad "F14 pi's real parser disagrees:"$'\n'"$OUT"; fi
else
    skip "F14 pi real parser over fixtures — reason: pi/node absent (oracle fm.py still ran)"
fi

run_f8

# ---- F8n: negative control of the test itself: both parsers hidden => BLIND ---
mkdir -p "$SANDBOX/noyaml"
printf 'raise ImportError("hidden for the F8 negative control")\n' > "$SANDBOX/noyaml/yaml.py"
NEG_OUT="$(FM_ONLY_F8=1 PI_FRONTMATTER_JS=/nonexistent/frontmatter.js PYTHONPATH="$SANDBOX/noyaml" bash "$THIS" --quiet 2>&1)"; NEG_RC=$?
if [[ $NEG_RC -ne 0 && "$NEG_OUT" == *BLIND* ]]; then
    ok "F8n negative control: with both parsers hidden the test exits non-zero and says BLIND"
else
    bad "F8n negative control: both parsers hidden but rc=$NEG_RC and no BLIND (a zero-parser run passed)"
fi

# ---- F9: paired mutations (§1.1) ----------------------------------------------
mutate() { # mutate SRC OUT OLD NEW [all]
    python3 - "$@" <<'PY'
import sys
src, out, old, new = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
if old not in s:
    sys.stderr.write("MUTANT PATTERN NOT FOUND: %r\n" % old); sys.exit(3)
s = s.replace(old, new) if len(sys.argv) > 5 else s.replace(old, new, 1)
open(out, "w", encoding="utf-8").write(s)
PY
}
kill_tool_mutant() { # name old new [all]
    local name="$1" old="$2" new="$3" mode="${4:-}" m="$SANDBOX/mut_$RANDOM.py" out
    if ! mutate "$TOOL" "$m" "$old" "$new" $mode 2>"$SANDBOX/mut.err"; then
        bad "F9 $name: mutant could not be built ($(cat "$SANDBOX/mut.err"))"; return
    fi
    out="$(fixture_run "$m" 2>&1)"
    if grep -q '^FAIL' <<<"$out"; then ok "F9 mutant killed: $name"; else bad "F9 mutant SURVIVED: $name (fixtures are decorative for it)"; fi
}
kill_tool_mutant "M2 no line-0 opener check (first --- anywhere opens)" '    if not first.startswith("---"):
        return 0
' '    pass
'
kill_tool_mutant "M6 exact opener (rstrip == ---), no pi prefix opener" 'if not first.startswith("---"):' 'if first.rstrip() != "---":'
kill_tool_mutant "M7 exact closer (rstrip == ---), no pi prefix closer" 'if lines[i].startswith("---"):' 'if lines[i].rstrip() == "---":'
kill_tool_mutant "M9 BOM not stripped before the opener test" 'lines[0][1:] if' 'lines[0] if'
kill_tool_mutant "M3 unterminated opener masks the whole file" '            return i
    return 0
' '            return i
    return len(lines) - 1
'
kill_tool_mutant "M5 frontmatter not masked at all" 'if idx <= fm_end and fm_end:' 'if False:'
kill_tool_mutant "M8 fence lines inside frontmatter toggle the fence state" '            mask.append(True)
            continue
' '            mask.append(True)
            if FENCE_RE.match(line):
                inside = not inside
            continue
'
kill_tool_mutant "S2 header window NOT offset by frontmatter" 'limit = header_limit(lines)' 'limit = min(len(lines), HEADER_WINDOW)' all
kill_tool_mutant "S3 no detection of a table/ToC already inside frontmatter" 'if corrupt_frontmatter(lines):' 'if False:'

BM="$SANDBOX/bump_mut.sh"
if mutate "$BUMP" "$BM" '-v off="$fm_end"' '-v off=0' 2>/dev/null; then
    if grep -q '^FAIL' <<<"$(bump_run "$BM")"; then ok "F9 mutant killed: bump window not offset by frontmatter"; else bad "F9 mutant SURVIVED: bump window not offset"; fi
else bad "F9 bump mutant (offset) could not be built"; fi
if mutate "$BUMP" "$BM" 'NR <= off { next }' '' 2>/dev/null; then
    if grep -q '^FAIL' <<<"$(bump_run "$BM")"; then ok "F9 mutant killed: bump reads header rows inside frontmatter"; else bad "F9 mutant SURVIVED: bump reads frontmatter rows"; fi
else bad "F9 bump mutant (frontmatter rows) could not be built"; fi
SM="$SANDBOX/scaffold_mut.py"
if mutate "$SCAFFOLD" "$SM" 'if fm_end and i <= fm_end:' 'if False:' 2>/dev/null; then
    if grep -q '^FAIL' <<<"$(scaffold_run "$SM")"; then ok "F9 mutant killed: scaffold ignores frontmatter"; else bad "F9 mutant SURVIVED: scaffold ignores frontmatter"; fi
else bad "F9 scaffold mutant could not be built"; fi

printf '\n--- summary ---\npassed: %d\nfailed: %d\nskipped: %d\n' "$PASS" "$FAIL" "$SKIP"
if [[ $FAIL -gt 0 ]]; then echo "RESULT: FAIL"; exit 1; fi
echo "RESULT: PASS"; exit 0
