#!/usr/bin/env bash
#
# Purpose
#   Regression test for pi-frontmatter handling in the three header tools:
#   `scripts/testing/backfill_md_metadata.py`, `scripts/testing/doc_header_scaffold.py`
#   and `scripts/testing/doc_revision_bump.sh`, plus the shared rule they use,
#   `scripts/testing/pi_frontmatter.py`. Commit 318e1ec5 ran the backfill over the tree;
#   for any SKILL.md whose YAML frontmatter held a `# comment` line the tool took the
#   comment as "the document H1" and inserted the §11.4.61 metadata table + `## Table of
#   contents` INSIDE the frontmatter, so pi 1.8.0's `parseFrontmatter` failed
#   ("Implicit keys need to be on a single line") and 7 skills were dropped at load time.
#
#     F0g GIT-ENV-HERMETIC     the test runs with GIT_DIR pointing at a sentinel
#                              repository and leaves it untouched (0 commits, same
#                              config). The scrub below is what makes this true.
#     F1..F7, F10..F15         fixtures through the real backfill --apply: the table
#                              and ToC land under the body H1, the frontmatter is
#                              byte-identical, a second apply is a no-op. Covers BOM,
#                              `--- # end` / `----` closers, `----` / `--- ` openers,
#                              CRLF, fences, an unterminated opener, a body `---` rule,
#                              two BOMs (pi strips one: not frontmatter), and U+2028 /
#                              NEL / form feed inside a frontmatter value (pi does not
#                              split lines on them: finding S4 of review round 2).
#     F8  ALL-FRONTMATTER-PARSES every tracked *.md that has frontmatter (skills
#                              included) parses with pi's own parseFrontmatter (newest
#                              installed pi by `sort -V`, imported read-only) and/or
#                              PyYAML with pi's closing rule. BOTH absent is BLIND =
#                              FAIL (non-zero exit), proven by F8n.
#     F21..F22 LONG-FRONTMATTER a 47-line frontmatter never yields a duplicate table/row.
#     F23..F24, F27 BUMP       doc_revision_bump.sh: header below a long frontmatter,
#                              decoy row inside frontmatter, `--- # end` closer, BOM,
#                              window edge (body line 40 found, 41 not), bare-CR file
#                              refused (the awk does not split on a bare CR; it fails
#                              closed rather than guess).
#     F25 CORRUPT-FM           a table or a ToC already inside frontmatter: file left
#                              unchanged, its PATH printed as SKIP-CORRUPT-FRONTMATTER,
#                              and the run exits 3 (finding S5 of review round 2).
#     F26 SCAFFOLD             doc_header_scaffold.py: header under the body H1 for a
#                              plain, `--- # end`, BOM and U+2028 frontmatter; an existing
#                              header under a 47-line frontmatter is found (no duplicate);
#                              a YAML `# comment` is not an H1 (REFUSE-noh1).
#     F28 WINDOW-EDGE          backfill: a table whose header row is at body offset 37
#                              is seen, at 38 it is not, with and without frontmatter.
#     F30 CORPUS               one seeded corpus (hand cases + 1200 generated inputs)
#                              run against EVERY implementation of the boundary: the
#                              shared module, the backfill, the scaffold, and the bump's
#                              awk program (extracted from the bump script and run as
#                              the bump runs it). The reference is fm.py below, which is
#                              itself checked against pi's real parser on the same
#                              corpus when pi is installed (F30pi, with a control needle).
#     F31 ONE-IMPLEMENTATION   the two Python tools carry no own copy of the rule.
#     F9  PAIRED-MUTATIONS     every mutant of the shared rule, the backfill, the
#                              scaffold and the bump MUST be killed (§1.1). The set
#                              includes the independent reviewers' M2..M9 (round 1)
#                              and R1..R12 (round 2), re-targeted where the code they
#                              hit moved into pi_frontmatter.py.
#
# Usage
#   bash tests/testing/test_backfill_frontmatter.sh [--quiet]
#   env: SKILLS_ROOT (default: repo root) ; PI_FRONTMATTER_JS (override path).
#   internal modes: FM_ONLY_F8=1 (F8 only, used by F8n), FM_ONLY_FIXTURES=1 (one fixture
#   run, used by F0g).
#
# Inputs / Outputs
#   Repository files (read-only). PASS/FAIL/SKIP lines; exit 0 when no FAIL.
#
# Side-effects
#   One mktemp -d sandbox under $TMPDIR, removed on exit (path-guarded, §11.4.287).
#   The caller's repository-locating git variables are cleared first, so no git command
#   of this test (or of the tools it runs) can write into another repository.
#
# Dependencies
#   bash, python3, git, awk, mktemp; optional: node + installed pi, PyYAML.
#
# Cross-references
#   §11.4.61, §1.1, §11.4.18, §11.4.201, §11.4.276(C)/(D), scripts/testing/pi_frontmatter.py,
#   scripts/testing/backfill_md_metadata.py, tests/testing/test_backfill_md_metadata.sh.

set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TOOLDIR="$REPO_ROOT/scripts/testing"
BUMP="$TOOLDIR/doc_revision_bump.sh"
SKILLS_ROOT="${SKILLS_ROOT:-$REPO_ROOT}"
THIS="$SCRIPT_DIR/$(basename "${BASH_SOURCE[0]}")"
QUIET=0
[[ "${1:-}" == "--quiet" ]] && QUIET=1
PASS=0; FAIL=0; SKIP=0
ok()   { PASS=$((PASS+1)); [[ $QUIET -eq 0 ]] && printf 'PASS  %s\n' "$1"; return 0; }
bad()  { FAIL=$((FAIL+1)); printf 'FAIL  %s\n' "$1"; return 0; }
skip() { SKIP=$((SKIP+1)); printf 'SKIP  %s\n' "$1"; return 0; }
GIT_ID=(-c user.email=t@example.invalid -c user.name=t)

SANDBOX="$(mktemp -d "${TMPDIR:-/tmp}/backfill-fm-test.XXXXXX")" || { echo "FATAL: no sandbox" >&2; exit 1; }
cleanup() {
    case "$SANDBOX" in
        "${TMPDIR:-/tmp}"/backfill-fm-test.?*) rm -rf -- "${SANDBOX:?}" ;;
        *) echo "WARN: refusing to remove unexpected path: $SANDBOX" >&2 ;;
    esac
}
trap cleanup EXIT

PI_JS="${PI_FRONTMATTER_JS:-$(printf '%s\n' "$HOME"/.pi/agent/install/releases/*/node_modules/@earendil-works/pi-coding-agent/dist/utils/frontmatter.js | sort -V | tail -1)}"
have_pi() { [[ -n "$PI_JS" && -f "$PI_JS" ]] && command -v node >/dev/null 2>&1; }

# ORACLE (pi's rule, written at the TEXT level from pi 1.8.0's extractFrontmatter string
# operations: stripBom, newline normalisation, startsWith('---'), indexOf('\n---', 3),
# slice(4, end)). Deliberately NOT the tools' line-based implementation, so the two can
# disagree and the test can see it (§11.4.245 oracle independence). F30pi checks this
# oracle against pi's real parser.
cat > "$SANDBOX/fm.py" <<'PY'
import re, sys

BOM = "﻿"

def norm(text):
    if text.startswith(BOM):
        text = text[1:]
    return text.replace("\r\n", "\n").replace("\r", "\n")

def split(text):
    """(frontmatter, body) per pi's extractFrontmatter; (None, text) when none."""
    text = norm(text)
    if not text.startswith("---"):
        return None, text
    end = text.find("\n---", 3)
    if end == -1:
        return None, text
    return text[4:end], text[end + 4:]

def closer(text):
    """0-based index of the closing line in the normalised text, 0 when no frontmatter."""
    text = norm(text)
    if not text.startswith("---"):
        return 0
    end = text.find("\n---", 3)
    return 0 if end == -1 else text[: end + 1].count("\n")

def rd(path):
    return open(path, encoding="utf-8", newline="").read()

def first_block_after(path, heading):
    lines = rd(path).replace("\r\n", "\n").split("\n")
    for i, line in enumerate(lines):
        if line == heading:
            for nxt in lines[i + 1:]:
                if nxt.strip():
                    return nxt
    return None

if __name__ == "__main__":
    mode, path = sys.argv[1], sys.argv[2]
    fm, body = split(rd(path))
    if mode in ("check", "checkt"):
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
    elif mode == "under":                     # under <path> <heading>: table right below it
        sys.exit(0 if first_block_after(path, sys.argv[3]) == "| Field | Value |" else 1)
    elif mode == "hr":                        # no frontmatter; table + ToC with A and B
        ok = (fm is None and "| Field | Value |" in body
              and re.search(r"^- \[A\]\(#a\)$", body, re.M)
              and re.search(r"^- \[B\]\(#b\)$", body, re.M))
        sys.exit(0 if ok else 1)
    elif mode == "count":                     # count <path> <literal>: print occurrences
        print(rd(path).count(sys.argv[3]))
PY

# Fixture writer: bytes-exact so BOM / CRLF / separators / long frontmatter are real.
cat > "$SANDBOX/mkfix.py" <<'PY'
import os, sys
BOM = "﻿"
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
w("bom.md", BOM + "---\nname: bom\n# yaml comment\n---\n# Bom skill\n" + AB)
w("twobom.md", BOM + BOM + "---\nname: tb\n# yaml comment\n---\n# Twobom skill\n" + AB)
w("pclose.md", "---\nname: pc\n# yaml comment\n--- # end\n# Pc skill\n" + AB)
w("dash4.md", "---\nname: d4\n# yaml comment\n----\n# D4 skill\n" + AB)
w("dash4open.md", "----\nname: d4o\n# yaml comment\n---\n# D4o skill\n" + AB)
w("trail.md", "--- \nname: tr\n# yaml comment\n--- \n# Trail skill\n" + AB)
w("hr.md", "# Hr doc\n\nintro\n\n---\n\n## A\n\nx\n\n---\n\n## B\n\ny\n")
w("fencefm.md", "---\nname: ff\nnotes: |\n  ```python\n  # yaml comment\n---\n# Ff skill\n" + AB)
w("u2028.md", "---\nname: u\ndescription: a --- b\n# yaml comment\n---\n# U2028 skill\n" + AB)
w("nel.md", "---\nname: n\ndescription: a\x85--- b\n# yaml comment\n---\n# Nel skill\n" + AB)
w("ff.md", "---\nname: f\ndescription: a\x0c--- b\n# yaml comment\n---\n# Ff2 skill\n" + AB)
fill = "".join("# filler comment %d\n" % i for i in range(45))
w("longfm.md", "---\nname: long\n" + fill + "---\n# Long skill\n" + AB)
w("longpart.md", "---\nname: lp\n" + fill + "---\n# Longpart skill\n\n| Field | Value |\n|---|---|\n"
  "| Revision | 2 |\n| Last modified | 2026-01-01T00:00:00Z |\n| Status | active |\n" + AB)
w("corrupt.md", "---\nname: c\n| Field | Value |\n|---|---|\n| Revision | 1 |\n\n"
  "## Table of contents\n\n- [A](#a)\n---\n# Corrupt skill\n" + AB)
w("tocfm.md", "---\nname: t\n## Table of contents\n\n- [A](#a)\n---\n# Tocfm skill\n" + AB)
PY
FM_FIXTURES="skill bom pclose dash4 dash4open trail crlf fence fencefm longfm u2028 nel ff"

# fixture_run DIR: fresh repo, write fixtures, apply DIR's backfill, emit "PASS name"/"FAIL name".
fixture_run() {
    local tool="$1/backfill_md_metadata.py" d="$SANDBOX/run.$RANDOM.$RANDOM" rc dry
    mkdir -p "$d/orig" && cd "$d" || return 1
    git init -q .
    python3 "$SANDBOX/mkfix.py" "$d"
    cp -- "$d"/*.md "$d/orig/" && ( git add -A -- '*.md' && git reset -q orig 2>/dev/null; git "${GIT_ID[@]}" commit -qm fixtures ) >/dev/null 2>&1
    dry="$(python3 "$tool" --root "$d" --dry-run 2>&1)"
    python3 "$tool" --root "$d" --apply --quiet >/dev/null 2>&1; rc=$?
    local fm="$SANDBOX/fm.py" f
    chk() { local name="$1"; shift; if "$@" >/dev/null 2>&1; then echo "PASS $name"; else echo "FAIL $name"; fi; }
    if [[ $rc -eq 3 ]]; then echo "PASS F0 apply exits 3 (corrupt frontmatter skipped) on a tree holding corrupt fixtures"
    else echo "FAIL F0 apply exits 3 (corrupt frontmatter skipped) on a tree holding corrupt fixtures (rc=$rc)"; fi
    for f in $FM_FIXTURES; do
        chk "F10 pi-boundary $f: no table/ToC in frontmatter, both under body H1" python3 "$fm" check "$d/$f.md"
        chk "F11 pi-boundary $f: frontmatter text unchanged" python3 "$fm" same "$d/orig/$f.md" "$d/$f.md"
    done
    chk "F1b table is first block under '# Demo skill'" python3 "$fm" under "$d/skill.md" "# Demo skill"
    chk "F3 no-frontmatter file gets table under its H1" python3 "$fm" under "$d/plain.md" "# Plain doc"
    chk "F4 unterminated opener = not frontmatter (as pi): table under its first H1 '# not a heading'" \
        python3 "$fm" under "$d/unterminated.md" "# not a heading"
    chk "F6 fenced --- / # x ignored" python3 "$fm" under "$d/fence.md" "# Fence doc"
    chk "F12 body --- hr with no frontmatter is not an opener (M2)" python3 "$fm" hr "$d/hr.md"
    chk "F13 BOM kept after apply" bash -c "head -c3 '$d/bom.md' | od -An -tx1 | grep -q 'ef bb bf'"
    chk "F15 two BOMs = no frontmatter (pi strips ONE): table under the first H1 '# yaml comment' (R11)" \
        python3 "$fm" under "$d/twobom.md" "# yaml comment"
    chk "F25 corrupt frontmatter (table/ToC inside) left byte-identical" cmp -s "$d/orig/corrupt.md" "$d/corrupt.md"
    chk "F25c ToC-only inside frontmatter left byte-identical (R9)" cmp -s "$d/orig/tocfm.md" "$d/tocfm.md"
    chk "F25b corrupt.md reported by PATH as SKIP-CORRUPT-FRONTMATTER" \
        bash -c 'grep -q "^SKIP-CORRUPT-FRONTMATTER corrupt\.md (" <<<"$1"' _ "$dry"
    chk "F25d tocfm.md reported by PATH as SKIP-CORRUPT-FRONTMATTER (R9)" \
        bash -c 'grep -q "^SKIP-CORRUPT-FRONTMATTER tocfm\.md (" <<<"$1"' _ "$dry"
    # second apply must be a no-op (S2) and must not duplicate rows
    ( git add -A -- '*.md' && git reset -q orig 2>/dev/null; git "${GIT_ID[@]}" commit -qm run1 ) >/dev/null 2>&1
    python3 "$tool" --root "$d" --apply --quiet >/dev/null 2>&1
    chk "F7 second apply is a no-op on every fixture (incl. 47-line frontmatter)" \
        bash -c "cd '$d' && [ -z \"\$(git status --porcelain -- '*.md' ':!orig')\" ]"
    chk "F21 long frontmatter: exactly ONE metadata table" bash -c "[ \"\$(python3 '$fm' count '$d/longfm.md' '| Field | Value |')\" = 1 ]"
    chk "F22 long frontmatter + partial table: exactly ONE table" bash -c "[ \"\$(python3 '$fm' count '$d/longpart.md' '| Field | Value |')\" = 1 ]"
    chk "F22b long frontmatter + partial table: exactly ONE Created row" bash -c "[ \"\$(python3 '$fm' count '$d/longpart.md' '| Created |')\" = 1 ]"
    chk "F22c long frontmatter + partial table: exactly ONE Status row" bash -c "[ \"\$(python3 '$fm' count '$d/longpart.md' '| Status |')\" = 1 ]"
    cd "$SANDBOX" || true
}

# window_run DIR: the backfill's header window ends at body offset 37 (the table header row
# must leave room for its separator and one row inside the 40-line window). Offset 37 is seen
# (one table stays), 38 is not (a table is added under the H1). Pins R5 and R10.
window_run() {
    local tool="$1/backfill_md_metadata.py" d="$SANDBOX/win.$RANDOM.$RANDOM"
    mkdir -p "$d" && cd "$d" || return 1
    git init -q .
    python3 - "$d" <<'PY'
import os, sys
T = ("| Field | Value |\n|---|---|\n| Revision | 2 |\n| Created | 2026-01-01 |\n"
     "| Last modified | 2026-01-01T00:00:00Z |\n| Status | active |\n")
for fm in (False, True):
    for k in (37, 38):
        head = "---\nname: w\n# yaml comment\n# more\n---\n" if fm else ""
        body = "# Title\n" + "".join("pad %d\n" % i for i in range(k - 1)) + T
        open(os.path.join(sys.argv[1], "w_%s_%d.md" % ("fm" if fm else "nofm", k)), "w").write(head + body)
PY
    git add -A >/dev/null 2>&1; git "${GIT_ID[@]}" commit -qm w >/dev/null 2>&1
    python3 "$tool" --root "$d" --apply --quiet >/dev/null 2>&1
    local name n want
    for name in nofm_37:1 nofm_38:2 fm_37:1 fm_38:2; do
        want="${name#*:}"; name="${name%:*}"
        n="$(python3 "$SANDBOX/fm.py" count "$d/w_$name.md" '| Field | Value |')"
        if [[ "$n" == "$want" ]]; then echo "PASS F28 window edge $name: $want table(s)"
        else echo "FAIL F28 window edge $name: want $want table(s), got $n"; fi
    done
    cd "$SANDBOX" || true
}

# bump_run SCRIPT: doc_revision_bump.sh must find a header below frontmatter of any pi shape,
# ignore a decoy row inside frontmatter, respect the window edge, and refuse a bare-CR file.
bump_run() {
    local script="$1" d="$SANDBOX/bump.$RANDOM.$RANDOM"
    mkdir -p "$d/docs" || return 1
    python3 - "$d/docs" <<'PY'
import os, sys
d = sys.argv[1]
BOM = "﻿"
fill = "".join("# filler comment %d\n" % i for i in range(45))
hdr = "\n| Field | Value |\n|---|---|\n| Revision | 3 |\n| Created | 2026-01-01 |\n| Last modified | 2026-01-01T00:00:00Z |\n| Status | active |\n"
AB = "\n## A\n\nx\n\n## B\n\ny\n"
def w(name, text):
    with open(os.path.join(d, name), "w", encoding="utf-8", newline="") as fh:
        fh.write(text)
w("long.md", "---\nname: l\n" + fill + "---\n# Long\n" + hdr + AB)
w("decoy.md", "---\nname: dc\nnotes: |\n  | Revision | 9 |\n---\n# Decoy\n" + hdr + AB)
w("pclose.md", "---\nname: p\n" + fill + "--- # end\n# Pclose\n" + hdr + AB)
w("bom.md", BOM + "---\nname: b\n" + fill + "---\n# Bom\n" + hdr + AB)
# window edge: the Revision row on body line 40 is inside, 41 outside (off = frontmatter end)
for fm in (False, True):
    for n in (40, 41):
        head = "---\nname: w\n# c0\n# c1\n# c2\n---\n" if fm else ""
        body = ("# T\n" + "".join("pad %d\n" % i for i in range(n - 3))
                + "| Last modified | 2026-01-01T00:00:00Z |\n| Revision | 3 |\n")
        w("win_%s_%d.md" % ("fm" if fm else "nofm", n), head + body)
w("barecr.md", "---\rname: c\r---\r# T\r\r| Revision | 3 |\r| Last modified | 2026-01-01T00:00:00Z |\r")
PY
    local f
    for f in long:F23 pclose:F23b bom:F23c win_nofm_40:F27a win_fm_40:F27b; do
        bash "$script" --force --quiet "$d/docs/${f%:*}.md" >/dev/null 2>&1
        if grep -q '^| Revision | 4 |' "$d/docs/${f%:*}.md"; then echo "PASS ${f#*:} bump finds the header in ${f%:*}.md"
        else echo "FAIL ${f#*:} bump finds the header in ${f%:*}.md"; fi
    done
    for f in win_nofm_41:F27c win_fm_41:F27d barecr:F27e; do
        cp -- "$d/docs/${f%:*}.md" "$d/${f%:*}.orig"
        if ! bash "$script" --force --quiet "$d/docs/${f%:*}.md" >/dev/null 2>&1 && cmp -s "$d/${f%:*}.orig" "$d/docs/${f%:*}.md"; then
            echo "PASS ${f#*:} bump refuses ${f%:*}.md and writes nothing"
        else echo "FAIL ${f#*:} bump refuses ${f%:*}.md and writes nothing"; fi
    done
    bash "$script" --force --quiet "$d/docs/decoy.md" >/dev/null 2>&1
    if grep -q '^| Revision | 4 |' "$d/docs/decoy.md" && grep -q '^  | Revision | 9 |' "$d/docs/decoy.md"; then
        echo "PASS F24 bump ignores a decoy Revision row inside frontmatter"; else echo "FAIL F24 bump ignores a decoy Revision row inside frontmatter"; fi
}

# scaffold_run DIR: DIR's doc_header_scaffold.py puts its header under the body H1 (never inside
# frontmatter), finds an existing header below a long frontmatter, and refuses a YAML comment as H1.
scaffold_run() {
    local script="$1/doc_header_scaffold.py" d="$SANDBOX/scaf.$RANDOM.$RANDOM" out
    mkdir -p "$d/docs" && ( cd "$d" && git init -q . ) || return 1
    python3 - "$d/docs" <<'PY'
import os, sys
d = sys.argv[1]
BOM = "﻿"
def w(name, text):
    with open(os.path.join(d, name), "w", encoding="utf-8", newline="") as fh:
        fh.write(text)
w("fm.md", "---\nname: s\n# yaml comment\n---\n# Scaf doc\n\nintro\n")
w("pclose.md", "---\nname: p\n# yaml comment\n--- # end\n# Scaf pclose\n\nintro\n")
w("bom.md", BOM + "---\nname: b\n# yaml comment\n---\n# Scaf bom\n\nintro\n")
w("u2028.md", "---\nname: u\ndescription: a --- b\n# yaml comment\n---\n# Scaf u2028\n\nintro\n")
fill = "".join("# filler comment %d\n" % i for i in range(45))
w("long.md", "---\nname: l\n" + fill + "---\n# Scaf long\n\n**Revision:** 3\n**Last modified:** 2026-01-01T00:00:00Z\n\nintro\n")
w("noh1.md", "---\nname: n\n# only a yaml comment\n---\nno heading in the body\n")
PY
    cp -- "$d/docs/long.md" "$d/long.orig"; cp -- "$d/docs/noh1.md" "$d/noh1.orig"
    out="$(python3 -I "$script" --root "$d" --exemptions /nonexistent/none.tsv --check 2>&1)"
    if grep -q $'^REFUSE-noh1\tdocs/noh1.md' <<<"$out"; then echo "PASS F26d scaffold: a YAML '# comment' is not an H1 (REFUSE-noh1) (R4)"
    else echo "FAIL F26d scaffold: a YAML '# comment' is not an H1 (REFUSE-noh1) (R4)"; fi
    python3 -I "$script" --root "$d" --exemptions /nonexistent/none.tsv --apply --quiet --timestamp 2026-12-08T00:00:00Z >/dev/null 2>&1
    local f
    for f in fm:F26 pclose:F26a bom:F26b u2028:F26e; do
        python3 - "$d/docs/${f%:*}.md" "$SANDBOX" <<'PY' && echo "PASS ${f#*:} scaffold header under body H1, not in frontmatter (${f%:*}.md)" || echo "FAIL ${f#*:} scaffold header under body H1, not in frontmatter (${f%:*}.md)"
import sys
sys.path.insert(0, sys.argv[2])
import fm
f, body = fm.split(fm.rd(sys.argv[1]))
sys.exit(0 if (f is not None and "**Revision:**" not in f and "**Revision:** 1" in body) else 1)
PY
    done
    if cmp -s "$d/long.orig" "$d/docs/long.md"; then echo "PASS F26c scaffold finds the header below a 47-line frontmatter (no duplicate) (R3)"
    else echo "FAIL F26c scaffold finds the header below a 47-line frontmatter (no duplicate) (R3)"; fi
    if cmp -s "$d/noh1.orig" "$d/docs/noh1.md"; then echo "PASS F26f scaffold leaves the no-H1 file unchanged"
    else echo "FAIL F26f scaffold leaves the no-H1 file unchanged"; fi
}

# Seeded corpus (deterministic): hand cases for every class the reviews named, plus 1200
# generated inputs mixing openers, closers, BOMs and every line separator pi does or does not
# split on. Written once per run as corpus.jsonl + one file per case.
cat > "$SANDBOX/gen.py" <<'PY'
import json, os, random, sys
out = sys.argv[1]
os.makedirs(os.path.join(out, "cases"), exist_ok=True)
BOM = "﻿"
rnd = random.Random(20261208)
LINES = ["---", "----", "--- # end", "--- ", "---x", " ---", "-- -", "...", "# yaml comment",
         "# Title", "name: demo", 'description: "a --- b"', "```", "~~~", "", "  - item",
         "| Field | Value |", "key: |", "  ---", "\t---", "---\t", "x: '---'", "---: weird",
         "---" + BOM, "## Table of contents", "body text", "a --- b", "a\x85---"]
SEPS = (["\n"] * 60 + ["\r\n"] * 15 + ["\r"] * 7
        + [" ", " ", "\x85", "\x0c", "\x0b", "\x1c", "\x1d", "\x1e"] * 2 + ["\r\r\n", "\n\r"])
PRE = [""] * 80 + [BOM] * 15 + [BOM + BOM] * 3 + ["\n"] * 2
HAND = {
    "h_bom": BOM + "---\nname: b\n# c\n---\n# T\n",
    "h_two_bom": BOM + BOM + "---\nname: x\n---\n# T\n",
    "h_pclose": "---\nname: p\n--- # end\n# T\n",
    "h_dash4close": "---\nname: d\n----\n# T\n",
    "h_dash4open": "----\nname: d\n---\n# T\n",
    "h_trail": "--- \nname: t\n--- \n# T\n",
    "h_crlf": "---\r\nname: c\r\n# c\r\n---\r\n# T\r\n",
    "h_barecr": "---\rname: c\r# c\r---\r# T\r",
    "h_unterminated": "---\nname: u\n# c\n# T\n",
    "h_fence_in_fm": "---\nname: f\nnotes: |\n  ```\n# c\n---\n# T\n```\nx\n",
    "h_empty_fm": "---\n---\n# T\n",
    "h_fm_only": "---\nname: o\n---\n",
    "h_fm_only_noeol": "---\nname: o\n---",
    "h_opener_only": "---",
    "h_windows": BOM + "---\r\nname: w\r\n---\r\n# T\r\n",
    "h_u2028": "---\nname: u\ndescription: a --- b\n# c\n---\n# T\n",
    "h_u2029": "---\nname: u\ndescription: a --- b\n# c\n---\n# T\n",
    "h_nel": "---\nname: u\ndescription: a\x85--- b\n# c\n---\n# T\n",
    "h_ff": "---\nname: u\n# c\x0c--- hidden\n# c2\n---\n# T\n",
    "h_vt": "---\nname: u\n# c\x0b---\n# c2\n---\n# T\n",
    "h_fs_gs_rs": "---\nname: u\n# a\x1c---\x1d---\x1e---\n---\n# T\n",
    "h_leading_blank": "\n---\nname: x\n---\n# T\n",
    "h_indented_close": "---\nname: x\n ---\n# c\n---\n# T\n",
}
cases = [{"id": k, "text": v} for k, v in HAND.items()]
for n in range(1200):
    lines = [rnd.choice(LINES) for _ in range(rnd.randint(0, 10))]
    if lines and rnd.random() < 0.7:
        lines[0] = rnd.choice(["---", "----", "--- ", "---x", "--- # c"])
    text = rnd.choice(PRE)
    for i, line in enumerate(lines):
        text += line
        if i < len(lines) - 1 or rnd.random() < 0.5:
            text += rnd.choice(SEPS)
    cases.append({"id": "r%04d" % n, "text": text})
with open(os.path.join(out, "corpus.jsonl"), "w", encoding="utf-8") as fh:
    for c in cases:
        fh.write(json.dumps(c) + "\n")
        with open(os.path.join(out, "cases", c["id"] + ".md"), "w", encoding="utf-8", newline="") as g:
            g.write(c["text"])
print(len(cases))
PY

# The Python legs of F30: the shared module, the backfill, the scaffold, each through its own
# line splitter, against the oracle's closing line; the backfill's header window too.
cat > "$SANDBOX/corpus_py.py" <<'PY'
import importlib.util, json, os, sys
corpus, tooldir, sandbox = sys.argv[1:4]
sys.path.insert(0, sandbox)
import fm
def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod
fails = {"module": [], "backfill": [], "backfill-window": [], "scaffold": []}
try:
    m = load("pi_frontmatter", os.path.join(tooldir, "pi_frontmatter.py"))
    b = load("backfill_md_metadata", os.path.join(tooldir, "backfill_md_metadata.py"))
    s = load("doc_header_scaffold", os.path.join(tooldir, "doc_header_scaffold.py"))
    legs = {
        "module": lambda t: m.frontmatter_end(m.split_lines(t)),
        "backfill": lambda t: b.frontmatter_end(b.read_lines(t)),
        "scaffold": lambda t: s._fm_end(s._lines(t)),
    }
    b.read_lines, b.header_limit  # the interfaces the loop below calls must exist
except Exception as exc:  # an interface that cannot be loaded is a FAIL, never a skip
    print("FAIL F30 corpus: implementations could not be loaded: %s: %s" % (type(exc).__name__, exc))
    sys.exit(0)
n = 0
for raw in open(corpus, encoding="utf-8"):
    c = json.loads(raw)
    n += 1
    text = c["text"].replace("\r\n", "\n").replace("\r", "\n")  # what open() hands the tools
    want = fm.closer(c["text"])
    for leg, fn in legs.items():
        try:
            got = fn(text)
        except Exception as exc:
            got = "raised %s" % type(exc).__name__
        if got != want:
            fails[leg].append("%s want=%s got=%s" % (c["id"], want, got))
    lines = b.read_lines(text)
    start = want + 1 if want else 0
    if b.header_limit(lines) != min(len(lines), start + 40):
        fails["backfill-window"].append(c["id"])
for leg, bad in fails.items():
    if bad:
        print("FAIL F30 corpus %s: %d/%d disagree with pi's rule, e.g. %s" % (leg, len(bad), n, "; ".join(bad[:3])))
    else:
        print("PASS F30 corpus %s: %d/%d agree with pi's rule" % (leg, n, n))
PY

# The awk leg of F30: the bump's own awk program, extracted from between its markers and run
# exactly as the bump runs it (awk "$PI_FM_AWK" FILE). Bare-CR inputs are counted and left out:
# awk splits on \n only, so such a file is one line to it (the bump then refuses: F27e).
corpus_awk() {
    local script="$1" cdir="$2" prog id
    prog="$(sed -n '/^# >>> PI_FM_AWK/,/^# <<< PI_FM_AWK/p' "$script")"
    if [[ -z "$prog" ]]; then echo "FAIL F30 corpus awk: no PI_FM_AWK block in $script"; return; fi
    local PI_FM_AWK=""
    eval "$prog"
    if [[ -z "$PI_FM_AWK" ]]; then echo "FAIL F30 corpus awk: PI_FM_AWK block defines nothing"; return; fi
    : > "$cdir/awk.tsv"
    while IFS= read -r id; do
        printf '%s\t%s\n' "$id" "$(awk "$PI_FM_AWK" "$cdir/cases/$id.md" 2>/dev/null || echo ERR)" >> "$cdir/awk.tsv"
    done < <(python3 -c 'import json,sys; [print(json.loads(l)["id"]) for l in open(sys.argv[1], encoding="utf-8")]' "$cdir/corpus.jsonl")
    python3 - "$cdir" "$SANDBOX" <<'PY'
import json, re, sys
cdir, sandbox = sys.argv[1:3]
sys.path.insert(0, sandbox)
import fm
got = dict(line.rstrip("\n").split("\t", 1) for line in open(cdir + "/awk.tsv", encoding="utf-8"))
n = excluded = 0
bad = []
for raw in open(cdir + "/corpus.jsonl", encoding="utf-8"):
    c = json.loads(raw)
    if re.search(r"\r(?!\n)", c["text"]):
        excluded += 1
        continue
    n += 1
    want = fm.closer(c["text"])
    if got.get(c["id"]) != str(want + 1 if want else 0):
        bad.append("%s want=%s got=%s" % (c["id"], want + 1 if want else 0, got.get(c["id"])))
if bad:
    print("FAIL F30 corpus bump-awk: %d/%d disagree with pi's rule, e.g. %s" % (len(bad), n, "; ".join(bad[:3])))
else:
    print("PASS F30 corpus bump-awk: %d/%d agree with pi's rule (%d bare-CR inputs left out, see F27e)" % (n, n, excluded))
PY
}

# F30pi: the oracle against pi's REAL parser on the same corpus (read-only import).
cat > "$SANDBOX/corpus_pi.mjs" <<'JS'
import { pathToFileURL } from "node:url";
import { createRequire } from "node:module";
import fs from "node:fs";
const [PIJS, ORACLE] = process.argv.slice(2);
const { parseFrontmatter } = await import(pathToFileURL(PIJS));
const yaml = createRequire(PIJS)("yaml");
let n = 0, agree = 0; const dis = [];
for (const line of fs.readFileSync(ORACLE, "utf-8").split("\n").filter(Boolean)) {
  const o = JSON.parse(line); n++;
  let exp, act;
  try {
    let fmv = {};
    if (o.fm !== null && o.fm !== "") fmv = yaml.parse(o.fm) ?? {};
    exp = { ok: true, fm: JSON.stringify(fmv), body: o.fm === null ? o.body : o.body.trim() };
  } catch (e) { exp = { ok: false, err: String(e.message).split("\n")[0] }; }
  try { const r = parseFrontmatter(o.text); act = { ok: true, fm: JSON.stringify(r.frontmatter), body: r.body }; }
  catch (e) { act = { ok: false, err: String(e.message).split("\n")[0] }; }
  if (JSON.stringify(exp) === JSON.stringify(act)) agree++; else dis.push(o.id);
}
console.log(dis.length ? `FAIL F30pi oracle vs pi's real parser: ${dis.length}/${n} disagree, e.g. ${dis.slice(0, 5).join(" ")}`
                       : `PASS F30pi oracle equals pi's real parser on ${n}/${n} corpus inputs`);
JS

corpus_run() { # corpus_run TOOLDIR BUMPSCRIPT [python|awk|all]
    local tooldir="$1" script="$2" legs="${3:-all}" cdir="$SANDBOX/corpus"
    if [[ ! -f "$cdir/corpus.jsonl" ]]; then
        mkdir -p "$cdir" && python3 "$SANDBOX/gen.py" "$cdir" >/dev/null || { echo "FAIL F30 corpus generator failed"; return; }
    fi
    if [[ "$legs" != awk ]]; then
        python3 "$SANDBOX/corpus_py.py" "$cdir/corpus.jsonl" "$tooldir" "$SANDBOX" 2>"$cdir/py.err" \
            || echo "FAIL F30 corpus python legs crashed (rc=$?): $(tail -1 "$cdir/py.err")"
    fi
    [[ "$legs" == python ]] || corpus_awk "$script" "$cdir"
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

summary_exit() {
    printf '\n--- summary ---\npassed: %d\nfailed: %d\nskipped: %d\n' "$PASS" "$FAIL" "$SKIP"
    if [[ $FAIL -gt 0 ]]; then echo "RESULT: FAIL"; exit 1; fi
    echo "RESULT: PASS"; exit 0
}

# ---- F8: every tracked frontmatter doc (skills included) parses --------------------
run_f8() {
    local ran=0
    shopt -s nullglob
    local SKILL_FILES=("$SKILLS_ROOT"/skills/*/SKILL.md)
    if [[ ${#SKILL_FILES[@]} -eq 0 ]]; then
        bad "F8 BLIND: no skills/*/SKILL.md found under $SKILLS_ROOT"; return
    fi
    # every tracked *.md that pi's rule treats as having frontmatter (T3), one python process
    local ALL_FM=() f
    if git -C "$SKILLS_ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        while IFS= read -r -d '' f; do ALL_FM+=("$f"); done < <(
            git -C "$SKILLS_ROOT" ls-files -z -- '*.md' | python3 -c '
import sys
sys.path.insert(0, sys.argv[2])
import fm
for rel in sys.stdin.buffer.read().decode("utf-8").split("\0"):
    if not rel:
        continue
    path = sys.argv[1] + "/" + rel
    try:
        if fm.split(fm.rd(path))[0] is not None:
            sys.stdout.write(path + "\0")
    except Exception:
        pass
' "$SKILLS_ROOT" "$SANDBOX")
    fi
    if have_pi; then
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
            ok "F8a pi parseFrontmatter parses all ${#SKILL_FILES[@]} skills (and each has a name)"
        else bad "F8a pi parseFrontmatter failures:"$'\n'"$OUT"; fi
        if [[ ${#ALL_FM[@]} -gt 0 ]]; then
            if OUT="$(node "$SANDBOX/pi_check.mjs" "$PI_JS" any "${ALL_FM[@]}" 2>&1)"; then
                ok "F8c pi parseFrontmatter parses all ${#ALL_FM[@]} tracked frontmatter docs (skills included)"
            else bad "F8c pi parseFrontmatter failures:"$'\n'"$OUT"; fi
        else skip "F8c no tracked frontmatter docs (or not a git tree)"; fi
    else
        skip "F8a pi parser: no installed pi frontmatter.js (or no node) — reason: pi absent"
    fi
    if python3 -c "import yaml" 2>/dev/null; then
        ran=$((ran+1))
        echo "INFO  F8 parser: PyYAML safe_load with pi's closing rule (an approximation of pi's yaml parser)"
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
            ok "F8b PyYAML (approximation of pi) parses all ${#SKILL_FILES[@]} skills"
        else bad "F8b PyYAML failures:"$'\n'"$PYOUT"; fi
        if [[ ${#ALL_FM[@]} -gt 0 ]]; then
            if PYOUT="$(python3 "$SANDBOX/ycheck.py" "$SANDBOX" any "${ALL_FM[@]}" 2>&1)"; then
                ok "F8d PyYAML (approximation of pi) parses all ${#ALL_FM[@]} tracked frontmatter docs (skills included)"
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
    summary_exit
fi
if [[ -n "${FM_ONLY_FIXTURES:-}" ]]; then
    report_lines < <(fixture_run "$TOOLDIR")
    summary_exit
fi

# ---- F0g: git-env hermetic -----------------------------------------------------
SENT="$SANDBOX/sentinel"
mkdir -p "$SENT" && git -C "$SENT" init -q . && git -C "$SENT" "${GIT_ID[@]}" commit -q --allow-empty -m s0
SENT_N0="$(git -C "$SENT" rev-list --count HEAD)"; SENT_C0="$(cat "$SENT/.git/config")"
G_OUT="$(GIT_DIR="$SENT/.git" GIT_WORK_TREE="$SENT" FM_ONLY_FIXTURES=1 bash "$THIS" --quiet 2>&1)"; G_RC=$?
SENT_N1="$(git -C "$SENT" rev-list --count HEAD)"; SENT_C1="$(cat "$SENT/.git/config")"
if [[ "$SENT_N1" == "$SENT_N0" && "$SENT_C1" == "$SENT_C0" ]]; then
    ok "F0g git-env hermetic: with GIT_DIR on a sentinel repo the run made 0 commits there and left its config unchanged"
else
    bad "F0g git-env hermetic: sentinel commits $SENT_N0 -> $SENT_N1, config changed: $([[ "$SENT_C1" == "$SENT_C0" ]] && echo no || echo yes)"
fi
if [[ $G_RC -eq 0 && "$G_OUT" == *"RESULT: PASS"* ]]; then ok "F0g fixture run under a foreign GIT_DIR still passes"
else bad "F0g fixture run under a foreign GIT_DIR: rc=$G_RC"; fi

# ---- fixtures through the real tools --------------------------------------------
report_lines < <(fixture_run "$TOOLDIR")
report_lines < <(window_run "$TOOLDIR")
report_lines < <(bump_run "$BUMP")
report_lines < <(scaffold_run "$TOOLDIR")
report_lines < <(corpus_run "$TOOLDIR" "$BUMP")

# F30pi: is the oracle itself pi's rule? (pi's real parser over the same corpus)
if have_pi; then
    python3 - "$SANDBOX/corpus/corpus.jsonl" "$SANDBOX" > "$SANDBOX/corpus/oracle.jsonl" <<'PY'
import json, sys
sys.path.insert(0, sys.argv[2])
import fm
for raw in open(sys.argv[1], encoding="utf-8"):
    c = json.loads(raw)
    f, body = fm.split(c["text"])
    print(json.dumps({"id": c["id"], "text": c["text"], "fm": f, "body": body}))
PY
    report_lines < <(node "$SANDBOX/corpus_pi.mjs" "$PI_JS" "$SANDBOX/corpus/oracle.jsonl" 2>&1 || true)
    # the oracle check must be able to fail: a deliberately wrong oracle row must disagree
    python3 - "$SANDBOX/corpus/oracle.jsonl" > "$SANDBOX/corpus/oracle_wrong.jsonl" <<'PY'
import json, sys
for raw in open(sys.argv[1], encoding="utf-8"):
    o = json.loads(raw)
    if o["id"] == "h_pclose":
        o["fm"], o["body"] = None, o["text"]
    print(json.dumps(o))
PY
    if node "$SANDBOX/corpus_pi.mjs" "$PI_JS" "$SANDBOX/corpus/oracle_wrong.jsonl" 2>&1 | grep -q '^FAIL F30pi.*h_pclose'; then
        ok "F30pi control needle: a wrong oracle row (h_pclose) is detected"
    else bad "F30pi control needle: a wrong oracle row went unnoticed (the comparison is blind)"; fi

    # F14: pi's real parser over the backfill fixtures, before vs after
    cat > "$SANDBOX/pi_cmp.mjs" <<'JS'
import { pathToFileURL } from "node:url";
import fs from "node:fs";
const { parseFrontmatter } = await import(pathToFileURL(process.argv[2]));
let bad = 0;
for (const n of process.argv[5].split(" ")) {
  try {
    const a = parseFrontmatter(fs.readFileSync(process.argv[3] + "/" + n + ".md", "utf-8")).frontmatter;
    const b = parseFrontmatter(fs.readFileSync(process.argv[4] + "/" + n + ".md", "utf-8")).frontmatter;
    if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error("frontmatter changed");
  } catch (e) { bad++; console.log("  " + n + " :: " + String(e.message).split("\n")[0]); }
}
process.exit(bad ? 1 : 0);
JS
    PIDIR="$SANDBOX/pirun"; mkdir -p "$PIDIR/orig" && ( cd "$PIDIR" && git init -q . && python3 "$SANDBOX/mkfix.py" "$PIDIR" && cp -- ./*.md orig/ && git add -A -- '*.md' >/dev/null 2>&1; git "${GIT_ID[@]}" commit -qm f >/dev/null 2>&1 )
    python3 "$TOOLDIR/backfill_md_metadata.py" --root "$PIDIR" --apply --quiet >/dev/null 2>&1
    if OUT="$(node "$SANDBOX/pi_cmp.mjs" "$PI_JS" "$PIDIR/orig" "$PIDIR" "$FM_FIXTURES" 2>&1)"; then
        ok "F14 pi's REAL parser: parsed frontmatter identical before/after on every fixture"
    else bad "F14 pi's real parser disagrees:"$'\n'"$OUT"; fi
else
    skip "F30pi / F14 pi's real parser — reason: pi/node absent (the fm.py oracle still ran)"
fi

# ---- F31: one implementation -----------------------------------------------------
if python3 - "$TOOLDIR" <<'PY'
import os, sys
d = sys.argv[1]
bad = []
for name in ("backfill_md_metadata.py", "doc_header_scaffold.py"):
    src = open(os.path.join(d, name), encoding="utf-8").read()
    if 'startswith("---")' in src or "startswith('---')" in src:
        bad.append(name + " carries its own '---' boundary test")
    if "pi_frontmatter.py" not in src:
        bad.append(name + " does not load pi_frontmatter.py")
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY
then ok "F31 the Python tools load the one shared rule and carry no copy of it"
else bad "F31 a Python tool carries its own copy of the frontmatter rule"; fi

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
# Each mutant is built in its own copy of the tool directory (the three Python files and the
# bump), so the mutated file is loaded exactly the way the real one is. A mutant counts as
# killed when the battery for its file prints at least one FAIL line.
mutate() { # mutate SRC OUT OLD NEW [all]
    python3 - "$@" <<'PY'
import sys
src, out, old, new = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
n = s.count(old)
if n == 0 or (n > 1 and len(sys.argv) <= 5):
    sys.stderr.write("MUTANT PATTERN COUNT %d (want exactly 1, or 'all'): %r\n" % (n, old)); sys.exit(3)
s = s.replace(old, new) if len(sys.argv) > 5 else s.replace(old, new, 1)
open(out, "w", encoding="utf-8").write(s)
PY
}
kill_mutant() { # kill_mutant NAME FILE OLD NEW [all]
    local name="$1" file="$2" old="$3" new="$4" mode="${5:-}" md="$SANDBOX/mut.$RANDOM.$RANDOM" out f
    mkdir -p "$md"
    for f in pi_frontmatter.py backfill_md_metadata.py doc_header_scaffold.py doc_revision_bump.sh; do cp -- "$TOOLDIR/$f" "$md/$f"; done
    if ! mutate "$TOOLDIR/$file" "$md/$file" "$old" "$new" $mode 2>"$SANDBOX/mut.err"; then
        bad "F9 $name: mutant could not be built ($(cat "$SANDBOX/mut.err"))"; return
    fi
    case "$file" in
        doc_revision_bump.sh) out="$(bump_run "$md/$file"; corpus_run "$md" "$md/$file" awk)" ;;
        doc_header_scaffold.py) out="$(scaffold_run "$md"; corpus_run "$md" "$BUMP" python)" ;;
        *) out="$(fixture_run "$md"; window_run "$md"; scaffold_run "$md"; corpus_run "$md" "$BUMP" python)" ;;
    esac
    if grep -q '^FAIL' <<<"$out"; then ok "F9 mutant killed: $name"; else bad "F9 mutant SURVIVED: $name (fixtures are decorative for it)"; fi
}
M=pi_frontmatter.py
kill_mutant "M2 no line-0 opener check (first --- anywhere opens)" $M '    if not first.startswith("---"):
        return 0
' '    pass
'
kill_mutant "M6 exact opener (rstrip == ---), no pi prefix opener" $M 'if not first.startswith("---"):' 'if first.rstrip() != "---":'
kill_mutant "M7/R1/R6py exact closer (rstrip == ---), no pi prefix closer" $M 'if lines[i].startswith("---"):' 'if lines[i].rstrip() == "---":'
kill_mutant "M9/R2 BOM not stripped before the opener test" $M 'first = lines[0][1:] if lines[0].startswith(BOM) else lines[0]' 'first = lines[0]'
kill_mutant "R11 strips ALL leading BOMs (pi strips one)" $M 'first = lines[0][1:] if lines[0].startswith(BOM) else lines[0]' 'first = lines[0].lstrip(BOM)'
kill_mutant "M3 unterminated opener masks the whole file" $M '            return i
    return 0
' '            return i
    return len(lines) - 1
'
kill_mutant "S4 module splits lines like str.splitlines() (U+2028/NEL/FF/...)" $M '    parts = text.split("\n")' '    return text.splitlines(keepends=True)
    parts = text.split("\n")'
kill_mutant "R5 header window one line short (40 -> 39)" $M 'return start, min(len(lines), start + window)' 'return start, min(len(lines), start + window - 1)'
kill_mutant "R10 window start shifted by one when there is no frontmatter" $M 'return end + 1 if end else 0' 'return end + 1'
B=backfill_md_metadata.py
kill_mutant "S4b backfill splits lines with str.splitlines()" $B '    return _pf.split_lines(text)' '    return text.splitlines(keepends=True)'
kill_mutant "M5 frontmatter not masked at all" $B 'if idx <= fm_end and fm_end:' 'if False:'
kill_mutant "M8 fence lines inside frontmatter toggle the fence state" $B '            mask.append(True)
            continue
' '            mask.append(True)
            if FENCE_RE.match(line):
                inside = not inside
            continue
'
kill_mutant "S2 header window NOT offset by frontmatter" $B '    return _pf.header_window(lines, HEADER_WINDOW)[1]' '    return min(len(lines), HEADER_WINDOW)'
kill_mutant "S3 no detection of a table/ToC already inside frontmatter" $B 'reason = corrupt_frontmatter(lines)' 'reason = None'
kill_mutant "R9 corrupt-frontmatter: ToC-only not detected" $B 'if text.lower() == TOC_HEADING.lower():' 'if False:'
kill_mutant "S5a corrupt skip not reported by path" $B '            print(f"SKIP-CORRUPT-FRONTMATTER {rel} ({detail})")' '            pass'
kill_mutant "S5b corrupt skip leaves exit code 0" $B '    return 3 if corrupt else 0' '    return 0'
SC=doc_header_scaffold.py
kill_mutant "scaffold insert_header ignores frontmatter" $SC 'if start and i < start:' 'if False:'
kill_mutant "R3 scaffold _head window not offset by frontmatter" $SC '    start, end = _pf.header_window(lines, HEADER_WINDOW)' '    start, end = 0, min(len(lines), HEADER_WINDOW)'
kill_mutant "R4 scaffold _has_h1 frontmatter-blind" $SC '    return any(H1.match(line) for line in lines[_pf.body_start(lines):])' '    return any(H1.match(line) for line in lines)'
kill_mutant "S4c scaffold splits lines with str.splitlines()" $SC '    return _pf.split_lines(text)' '    return text.splitlines(keepends=True)'
BU=doc_revision_bump.sh
kill_mutant "bump window not offset by frontmatter" $BU '-v off="$fm_end"' '-v off=0'
kill_mutant "bump reads header rows inside frontmatter" $BU 'NR <= off { next }' ''
kill_mutant "R6 bump awk: exact closer" $BU "NR > 1 && /^---/ { print NR" "NR > 1 && /^---[ \\t]*\\r?\$/ { print NR"
kill_mutant "R7 bump awk: BOM not stripped" $BU 'sub(/^\357\273\277/, ""); ' ''
kill_mutant "R8 bump awk: window edge off by one (>=)" $BU 'NR > off + win { next }' 'NR >= off + win { next }'
kill_mutant "R12 bump: fm_end failure silently becomes window 0" $BU "    case \"\${fm_end:-x}\" in ''|*[!0-9]*) fm_end=0 ;; esac" '    fm_end=0'

summary_exit
