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
#                              window edge (body line 40 found, 41 not); a file with a CR
#                              not followed by LF (bare CR, mixed line ends, CR at EOF) is
#                              refused (pi_bare_cr), a CRLF file still bumps.
#     F25 CORRUPT-FM           a table or a ToC (any case, also on the last frontmatter
#                              line) already inside frontmatter: file left unchanged, its
#                              PATH printed as SKIP-CORRUPT-FRONTMATTER (also with
#                              --quiet), and the run exits 3 in --apply AND --dry-run
#                              (finding S5 of review round 2; F5/F7 of round 3).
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
#     F31b CALL-SITE PINS      the bump computes fm_end only through "$PI_FM_AWK" (one
#                              call site, no second /^---/ regex) after pi_bare_cr; every
#                              tool's HEADER_WINDOW is the module's, unchanged (review
#                              round 3, F2/F3).
#     F32 REAL-IO CORPUS       the F30 corpus through each tool's REAL file read, write and
#                              command line (backfill --apply, scaffold --apply, the bump
#                              CLI), then the oracle and pi's real parser compare every
#                              file before and after; a tool that wrote nothing is BLIND
#                              (review round 3, F1: step 2 of pi's rule lives in the read).
#                              The F9 batteries use a sample (REALIO_SAMPLE=4: all hand
#                              cases + every 4th generated case); the main run uses all.
#     F33 SCAFFOLD-WINDOW      header on body line 40 found, 41 not (review round 3, F3).
#     F34 LOADER               a pi_frontmatter.py planted beside a symlink to a tool is not
#                              run (control: beside a copy it is); a broken or incomplete
#                              module exits 2, never a traceback (review round 3, F6/F8).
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

BOM = "\ufeff"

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
BOM = "\ufeff"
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
w("toclast.md", "---\nname: t\n## Table of contents\n---\n# Toclast skill\n" + AB)
w("toccase.md", "---\nname: t\n## TABLE OF CONTENTS\n\n- [A](#a)\n---\n# Toccase skill\n" + AB)
PY
FM_FIXTURES="skill bom pclose dash4 dash4open trail crlf fence fencefm longfm u2028 nel ff"

# fixture_run DIR: fresh repo, write fixtures, apply DIR's backfill, emit "PASS name"/"FAIL name".
fixture_run() {
    local tool="$1/backfill_md_metadata.py" d="$SANDBOX/run.$RANDOM.$RANDOM" rc dry
    mkdir -p "$d/orig" && cd "$d" || return 1
    git init -q .
    python3 "$SANDBOX/mkfix.py" "$d"
    cp -- "$d"/*.md "$d/orig/" && ( git add -A -- '*.md' && git reset -q orig 2>/dev/null; git "${GIT_ID[@]}" commit -qm fixtures ) >/dev/null 2>&1
    local dry_rc dryq dryq_rc
    dry="$(python3 "$tool" --root "$d" --dry-run 2>&1)"; dry_rc=$?
    dryq="$(python3 "$tool" --root "$d" --dry-run --quiet 2>&1)"; dryq_rc=$?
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
    chk "F25e ToC heading inside frontmatter in another case (TABLE OF CONTENTS) left byte-identical (V8)" \
        cmp -s "$d/orig/toccase.md" "$d/toccase.md"
    chk "F25f toccase.md reported as SKIP-CORRUPT-FRONTMATTER (V8)" \
        bash -c 'grep -q "^SKIP-CORRUPT-FRONTMATTER toccase\.md (" <<<"$1"' _ "$dry"
    chk "F25j a ToC heading on the last frontmatter line is detected: file left byte-identical" \
        cmp -s "$d/orig/toclast.md" "$d/toclast.md"
    chk "F25g dry-run exits 3 when a corrupt file is skipped (V6)" test "$dry_rc" -eq 3
    chk "F25h dry-run --quiet exits 3 too (V6)" test "$dryq_rc" -eq 3
    chk "F25i --quiet still prints every SKIP-CORRUPT-FRONTMATTER path (V7)" \
        bash -c 'for f in corrupt tocfm toccase toclast; do grep -q "^SKIP-CORRUPT-FRONTMATTER $f\.md (" <<<"$1" || exit 1; done' _ "$dryq"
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
BOM = "\ufeff"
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
# review round 3, F1b: pi turns the bare CR into a line break, so the two indented rows sit
# INSIDE pi's frontmatter; the bump must refuse, not bump them
w("mixcr.md", "---\nname: w\n  | Revision | 9 |\n  | Last modified | 2026-01-01T00:00:00Z |\n"
  "description: d\r---\r# Title\n\nBody.\n")
w("eofcr.md", "# T\n\n| Revision | 3 |\n| Last modified | 2026-01-01T00:00:00Z |\n\r")
w("crlf.md", "---\r\nname: c\r\n---\r\n# T\r\n\r\n| Revision | 3 |\r\n| Last modified | 2026-01-01T00:00:00Z |\r\n")
PY
    local f
    for f in long:F23 pclose:F23b bom:F23c win_nofm_40:F27a win_fm_40:F27b crlf:F27h; do
        bash "$script" --force --quiet "$d/docs/${f%:*}.md" >/dev/null 2>&1
        if grep -q '^| Revision | 4 |' "$d/docs/${f%:*}.md"; then echo "PASS ${f#*:} bump finds the header in ${f%:*}.md"
        else echo "FAIL ${f#*:} bump finds the header in ${f%:*}.md"; fi
    done
    for f in win_nofm_41:F27c win_fm_41:F27d barecr:F27e mixcr:F27f eofcr:F27g; do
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
BOM = "\ufeff"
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

# scaffold_window_run DIR (F33, review round 3 F3): the scaffold's header window is pinned at its
# boundary exactly like the bump's (F27): a Last-modified row on body line 40 is inside the window
# (document compliant, left alone), on body line 41 it is not (MISSING), with and without
# frontmatter.
scaffold_window_run() {
    local script="$1/doc_header_scaffold.py" d="$SANDBOX/scw.$RANDOM.$RANDOM" out name
    mkdir -p "$d/docs" && ( cd "$d" && git init -q . ) || return 1
    python3 - "$d/docs" <<'PY'
import os, sys
for fm in (False, True):
    for n in (40, 41):
        head = "---\nname: w\n# c0\n# c1\n---\n" if fm else ""
        body = ("# T\n" + "".join("pad %d\n" % i for i in range(n - 3))
                + "**Revision:** 3\n**Last modified:** 2026-01-01T00:00:00Z\n")
        with open(os.path.join(sys.argv[1], "w_%s_%d.md" % ("fm" if fm else "nofm", n)), "w", encoding="utf-8", newline="") as fh:
            fh.write(head + body)
PY
    cp -- "$d/docs/w_nofm_40.md" "$d/nofm40.orig"; cp -- "$d/docs/w_fm_40.md" "$d/fm40.orig"
    out="$(python3 -I "$script" --root "$d" --exemptions /nonexistent/none.tsv --check 2>&1)"
    for name in nofm_40 fm_40; do
        if grep -q "MISSING.*w_$name\.md" <<<"$out"; then echo "FAIL F33 scaffold window: body line 40 is inside the window ($name)"
        else echo "PASS F33 scaffold window: body line 40 is inside the window ($name)"; fi
    done
    for name in nofm_41 fm_41; do
        if grep -q "^MISSING.*w_$name\.md" <<<"$out"; then echo "PASS F33 scaffold window: body line 41 is outside the window ($name)"
        else echo "FAIL F33 scaffold window: body line 41 is outside the window ($name)"; fi
    done
    python3 -I "$script" --root "$d" --exemptions /nonexistent/none.tsv --apply --quiet --timestamp 2026-12-08T00:00:00Z >/dev/null 2>&1
    if cmp -s "$d/nofm40.orig" "$d/docs/w_nofm_40.md" && cmp -s "$d/fm40.orig" "$d/docs/w_fm_40.md"; then
        echo "PASS F33 scaffold --apply leaves a header on body line 40 alone (no second header)"
    else echo "FAIL F33 scaffold --apply added a second header to a document whose header sits on body line 40"; fi
}

# loader_run DIR (F34, review round 3 F6/F8): both Python tools load pi_frontmatter.py from the
# directory of their REAL path. A pi_frontmatter.py planted beside a symlink to a tool must not run
# (control: beside a COPY of the tool it does run, so the plant is live). A present but broken
# module stops the tool with exit 2 and a "not loadable" message, never a traceback with exit 1
# (exit 1 is the scaffold's "debt remains" verdict).
loader_run() {
    local dir="$1" p="$SANDBOX/plant.$RANDOM.$RANDOM" t out rc args kind
    mkdir -p "$p/link" "$p/copy" "$p/empty/docs" && ( cd "$p/empty" && git init -q . ) || return 1
    printf 'import sys\nprint("PLANTED MODULE EXECUTED")\nsys.exit(99)\n' > "$p/planted.py"
    for t in backfill_md_metadata.py doc_header_scaffold.py; do
        case "$t" in
            backfill*) args=(--root "$p/empty" --dry-run) ;;
            *)         args=(--root "$p/empty" --exemptions /nonexistent/none.tsv --check) ;;
        esac
        ln -sf -- "$dir/$t" "$p/link/$t"; cp -- "$p/planted.py" "$p/link/pi_frontmatter.py"
        out="$(python3 -I "$p/link/$t" "${args[@]}" 2>&1)"; rc=$?
        if [[ $rc -ne 99 && $rc -ne 2 && "$out" != *PLANTED* ]]; then
            echo "PASS F34 $t through a symlink loads the rule beside its real path, not the planted file"
        else echo "FAIL F34 $t through a symlink ran a planted pi_frontmatter.py or failed (rc=$rc)"; fi
        cp -- "$dir/$t" "$p/copy/$t"; cp -- "$p/planted.py" "$p/copy/pi_frontmatter.py"
        out="$(python3 -I "$p/copy/$t" "${args[@]}" 2>&1)"; rc=$?
        if [[ $rc -eq 99 && "$out" == *PLANTED* ]]; then echo "PASS F34 control needle: the planted file runs beside a copy of $t"
        else echo "FAIL F34 control needle: the planted file did not run beside a copy of $t (rc=$rc): the plant test is blind"; fi
        for kind in syntax nameerror noattr notint; do
            mkdir -p "$p/$kind"; cp -- "$dir/$t" "$p/$kind/$t"
            case "$kind" in
                syntax)    printf 'def (:\n' > "$p/$kind/pi_frontmatter.py" ;;
                nameerror) sed 's/^HEADER_WINDOW = 40$/HEADER_WINDOW = NOT_DEFINED_NAME/' "$dir/pi_frontmatter.py" > "$p/$kind/pi_frontmatter.py" ;;
                noattr)    sed '/^HEADER_WINDOW = 40$/d' "$dir/pi_frontmatter.py" > "$p/$kind/pi_frontmatter.py" ;;
                notint)    sed 's/^HEADER_WINDOW = 40$/HEADER_WINDOW = "40"/' "$dir/pi_frontmatter.py" > "$p/$kind/pi_frontmatter.py" ;;
            esac
            out="$(python3 -I "$p/$kind/$t" "${args[@]}" 2>&1)"; rc=$?
            if [[ $rc -eq 2 && "$out" == *"not loadable"* && "$out" != *Traceback* ]]; then
                echo "PASS F34 $t with a broken pi_frontmatter.py ($kind) exits 2 with 'not loadable'"
            else echo "FAIL F34 $t with a broken pi_frontmatter.py ($kind): rc=$rc (want 2, 'not loadable', no traceback)"; fi
        done
    done
}

# pins_run DIR (F31b, review round 3 F2/F3): the places where the rule is USED, not only where it
# is defined. The bump computes fm_end only through "$PI_FM_AWK" (one call site, no second /^---/
# regex outside the marked block) and checks pi_bare_cr first; every tool's header window is the
# module's HEADER_WINDOW, unmodified.
pins_run() {
    python3 - "$1" <<'PY'
import importlib.util, os, re, sys
d = sys.argv[1]
def emit(ok, msg):
    print(("PASS " if ok else "FAIL ") + msg)
bump = open(os.path.join(d, "doc_revision_bump.sh"), encoding="utf-8").read()
m = re.search(r"^# >>> PI_FM_AWK\n.*?^# <<< PI_FM_AWK\n", bump, re.S | re.M)
emit(m is not None, "F31b bump carries one marked PI_FM_AWK block")
outside = bump.replace(m.group(0), "") if m else bump
call = 'fm_end="$(awk "$PI_FM_AWK" "$target" 2>/dev/null)" || fm_end=0'
code = "\n".join(l for l in outside.split("\n") if not l.lstrip().startswith("#"))
emit(code.count('"$PI_FM_AWK"') == 1 and call in code, "F31b bump's fm_end comes from \"$PI_FM_AWK\" at its one call site (V3)")
emit("^---" not in code, "F31b bump keeps no second frontmatter regex outside the marked block (V3)")
cr = code.find('pi_bare_cr "$target"')
emit(0 <= cr < code.find(call), "F31b bump checks pi_bare_cr before computing fm_end")
spec = importlib.util.spec_from_file_location("pfpin", os.path.join(d, "pi_frontmatter.py"))
mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)
w = re.search(r"^HEADER_WINDOW=(\d+)$", bump, re.M)
emit(w is not None and int(w.group(1)) == mod.HEADER_WINDOW, "F31b bump HEADER_WINDOW equals the module's (%s)" % mod.HEADER_WINDOW)
for name in ("backfill_md_metadata.py", "doc_header_scaffold.py"):
    src = open(os.path.join(d, name), encoding="utf-8").read()
    vals = re.findall(r"^HEADER_WINDOW\s*=\s*([^#\n]*?)\s*(?:#.*)?$", src, re.M)
    emit(vals == ["_pf.HEADER_WINDOW"], "F31b %s HEADER_WINDOW is exactly _pf.HEADER_WINDOW (V5), found %s" % (name, vals))
PY
}

# Seeded corpus (deterministic): hand cases for every class the reviews named, plus 1200
# generated inputs mixing openers, closers, BOMs and every line separator pi does or does not
# split on. Written once per run as corpus.jsonl + one file per case.
cat > "$SANDBOX/gen.py" <<'PY'
import json, os, random, sys
out = sys.argv[1]
os.makedirs(os.path.join(out, "cases"), exist_ok=True)
BOM = "\ufeff"
rnd = random.Random(20261208)
LINES = ["---", "----", "--- # end", "--- ", "---x", " ---", "-- -", "...", "# yaml comment",
         "# Title", "name: demo", 'description: "a --- b"', "```", "~~~", "", "  - item",
         "| Field | Value |", "key: |", "  ---", "\t---", "---\t", "x: '---'", "---: weird",
         "---" + BOM, "## Table of contents", "body text", "a --- b", "a\x85---",
         BOM + "---", BOM + "--- # x", BOM + "----"]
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
    "h_midbom_close": "---\nname: x\n" + BOM + "---\n# c\n---\n# T\n",
    "h_midbom_only": "---\nname: x\n" + BOM + "---\n# c\n# T\n",
    "h_midbom_body": "# T\n" + BOM + "---\nx\n",
    "h_mixcr": "---\nname: w\n  | Revision | 9 |\ndescription: d\r---\r# Title\n",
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

# The awk leg of F30: the bump's own boundary code, extracted from between its markers and run
# exactly as the bump runs it: pi_bare_cr FILE first (a CR not followed by LF: the bump refuses
# the file, because pi turns that CR into a line break and awk does not), then
# awk "$PI_FM_AWK" FILE. Every corpus input is included; a bare-CR input must give "CR".
corpus_awk() {
    local script="$1" cdir="$2" prog id
    prog="$(sed -n '/^# >>> PI_FM_AWK/,/^# <<< PI_FM_AWK/p' "$script")"
    if [[ -z "$prog" ]]; then echo "FAIL F30 corpus awk: no PI_FM_AWK block in $script"; return; fi
    local PI_FM_AWK=""
    unset -f pi_bare_cr
    eval "$prog"
    if [[ -z "$PI_FM_AWK" ]]; then echo "FAIL F30 corpus awk: PI_FM_AWK block defines nothing"; return; fi
    if ! declare -F pi_bare_cr >/dev/null; then echo "FAIL F30 corpus awk: PI_FM_AWK block defines no pi_bare_cr"; return; fi
    : > "$cdir/awk.tsv"
    while IFS= read -r id; do
        if pi_bare_cr "$cdir/cases/$id.md"; then printf '%s\tCR\n' "$id" >> "$cdir/awk.tsv"
        else printf '%s\t%s\n' "$id" "$(awk "$PI_FM_AWK" "$cdir/cases/$id.md" 2>/dev/null || echo ERR)" >> "$cdir/awk.tsv"; fi
    done < <(python3 -c 'import json,sys; [print(json.loads(l)["id"]) for l in open(sys.argv[1], encoding="utf-8")]' "$cdir/corpus.jsonl")
    python3 - "$cdir" "$SANDBOX" <<'PY'
import json, re, sys
cdir, sandbox = sys.argv[1:3]
sys.path.insert(0, sandbox)
import fm
got = dict(line.rstrip("\n").split("\t", 1) for line in open(cdir + "/awk.tsv", encoding="utf-8"))
n = crs = 0
bad = []
for raw in open(cdir + "/corpus.jsonl", encoding="utf-8"):
    c = json.loads(raw)
    n += 1
    if re.search(r"\r(?!\n)", c["text"]):
        crs += 1
        want = "CR"
    else:
        w = fm.closer(c["text"])
        want = str(w + 1 if w else 0)
    if got.get(c["id"]) != want:
        bad.append("%s want=%s got=%s" % (c["id"], want, got.get(c["id"])))
if bad:
    print("FAIL F30 corpus bump-awk: %d/%d disagree with pi's rule, e.g. %s" % (len(bad), n, "; ".join(bad[:3])))
else:
    print("PASS F30 corpus bump-awk: %d/%d agree with pi's rule (%d bare-CR inputs refused)" % (n, n, crs))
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

# F32: the corpus through each tool's REAL file read, write and command line (review round 3,
# F1/F2/F4). F30 feeds pre-normalised strings to functions; that never exercises the read path
# (universal newlines = step 2 of pi's rule) or the bump's call site. Here every corpus case is
# written as raw bytes into a file, wrapped so the tool has something to do (a body H1 for the
# backfill and the scaffold; a decoy Revision row on line 2 and a real header in the body for
# the bump), the real tool runs once over all files, and every result is checked against the
# oracle: the frontmatter text is unchanged; the bump bumps exactly when pi's body holds one
# header, leaves the file byte-identical otherwise, and refuses every file with a bare CR.
cat > "$SANDBOX/realio.py" <<'PY'
import json, os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fm

BODY_BF = "\n# T\n\n## A\n\nx\n"
BODY_SC = "\n# T\n\nintro\n"
DECOY = "  | Revision | 9 |\n"
BODY_BU = "\n# T\n\n| Revision | 3 |\n| Last modified | 2026-01-01T00:00:00Z |\n"
REV_T = re.compile(r"^[ \t]*\|[ \t]*Revision[ \t]*\|[^|]*\|[ \t]*$")
MOD_T = re.compile(r"^[ \t]*\|[ \t]*(Last modified|Last updated|Written)[ \t]*\|[^|]*\|[ \t]*$")
REV_B = re.compile(r"^\*\*Revision:\*\*[ \t]*[^ \t]")
MOD_B = re.compile(r"^\*\*Last modified:\*\*[ \t]*[^ \t]")

def wb(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="") as fh:
        fh.write(text)

def rd(path):
    with open(path, encoding="utf-8", newline="") as fh:
        return fh.read()

def bump_variant(text):
    i = text.find("\n")
    if i < 0:
        return text + "\n" + DECOY + BODY_BU
    return text[: i + 1] + DECOY + text[i + 1:] + BODY_BU

SAMPLE = int(os.environ.get("REALIO_SAMPLE", "1") or "1")

def cases(cdir):
    """Every corpus case; with REALIO_SAMPLE=k (the F9 batteries) the hand cases plus every k-th
    generated one, so a mutant run stays affordable. The main run always uses all cases."""
    for k, raw in enumerate(open(os.path.join(cdir, "corpus.jsonl"), encoding="utf-8")):
        c = json.loads(raw)
        if SAMPLE > 1 and not c["id"].startswith("h_") and k % SAMPLE:
            continue
        yield c["id"], c["text"]

def prep(cdir, out):
    for cid, text in cases(cdir):
        for leg, rel, var in (("bf", "c/%s.md", text + BODY_BF),
                              ("sc", "docs/c/%s.md", text + BODY_SC),
                              ("bu", "docs/%s.md", bump_variant(text))):
            wb(os.path.join(out, leg, rel % cid), var)
            wb(os.path.join(out, "orig", leg, cid + ".md"), var)

def bump_expect(text):
    """('ERROR', None) or ('BUMP', (revln, modln)) for the bump on this variant (pi's rule)."""
    if re.search(r"\r(?!\n)", text):
        return "ERROR", None
    lines = text.split("\n")
    c = fm.closer(text)  # index in normalised text == index here (no bare CR; BOM is in line 0)
    start = c + 1 if c else 0
    rev, mod = [], []
    for k in range(start, min(len(lines), start + 40)):
        line = lines[k][:-1] if lines[k].endswith("\r") else lines[k]
        if REV_B.match(line) or REV_T.match(line):
            rev.append(k)
        elif MOD_B.match(line) or MOD_T.match(line):
            mod.append(k)
    if len(rev) == 1 and len(mod) == 1:
        return "BUMP", (rev[0], mod[0])
    return "ERROR", None

def check(cdir, out, legs):
    name = {"bf": "backfill --apply", "sc": "scaffold --apply", "bu": "bump CLI"}
    res = {leg: [] for leg in legs}
    worked = {leg: 0 for leg in legs}
    n = 0
    for cid, _ in cases(cdir):
        n += 1
        for leg in legs:
            rel = {"bf": "c/%s.md", "sc": "docs/c/%s.md", "bu": "docs/%s.md"}[leg] % cid
            before = rd(os.path.join(out, "orig", leg, cid + ".md"))
            try:
                after = rd(os.path.join(out, leg, rel))
            except OSError as exc:
                res[leg].append("%s missing after run (%s)" % (cid, exc)); continue
            if after != before:
                worked[leg] += 1
            if fm.split(before)[0] != fm.split(after)[0]:
                res[leg].append("%s frontmatter text changed" % cid); continue
            if leg == "bf" and after.count("| Field | Value |") > before.count("| Field | Value |") + 1:
                res[leg].append("%s duplicate table" % cid); continue
            if leg == "sc" and after.count("**Revision:**") > max(1, before.count("**Revision:**")):
                res[leg].append("%s duplicate header" % cid); continue
            if leg == "bu":
                want, where = bump_expect(before)
                if want == "ERROR":
                    if after != before:
                        res[leg].append("%s want refusal (file unchanged), file was written" % cid)
                    continue
                bl, al = before.split("\n"), after.split("\n")
                diff = [k for k in range(max(len(bl), len(al))) if k >= len(bl) or k >= len(al) or bl[k] != al[k]]
                rl, ml = where
                if len(bl) != len(al) or set(diff) != {rl, ml} or "| 4 |" not in al[rl]:
                    res[leg].append("%s want bump of lines %d/%d, changed %s" % (cid, rl + 1, ml + 1, [d + 1 for d in diff][:4]))
    for leg in legs:
        bad = res[leg]
        if not worked[leg]:
            # control needle: a tool that wrote nothing would pass every check above
            print("FAIL F32 real-io %s: the tool changed 0/%d files (blind: nothing was exercised)" % (name[leg], n))
            continue
        if bad:
            print("FAIL F32 real-io %s: %d/%d cases wrong, e.g. %s" % (name[leg], len(bad), n, "; ".join(bad[:3])))
        else:
            print("PASS F32 real-io %s: %d/%d cases right, %d files written (frontmatter unchanged%s)" % (
                name[leg], n, n, worked[leg], ", bump/refuse as pi's rule says" if leg == "bu" else ", no duplicate"))
    # control needle: the checker must see a changed frontmatter
    probe = "---\nname: x\n---\n# T\n"
    if fm.split(probe)[0] == fm.split(probe.replace("name: x", "name: y"))[0]:
        print("FAIL F32 control needle: the frontmatter comparison is blind")

def pilist(cdir, out, legs):
    """Print 'before<TAB>after' path pairs for pi's real parser."""
    for cid, _ in cases(cdir):
        for leg in legs:
            rel = {"bf": "c/%s.md", "sc": "docs/c/%s.md", "bu": "docs/%s.md"}[leg] % cid
            print(os.path.join(out, "orig", leg, cid + ".md") + "\t" + os.path.join(out, leg, rel))

if __name__ == "__main__":
    mode, cdir, out = sys.argv[1:4]
    legs = sys.argv[4].split(",") if len(sys.argv) > 4 else ["bf", "sc", "bu"]
    {"prep": lambda: prep(cdir, out), "check": lambda: check(cdir, out, legs),
     "pilist": lambda: pilist(cdir, out, legs)}[mode]()
PY

# pi's real parser after each --apply: the parsed frontmatter (or the parse error) is the same
# before and after, for every file the real tools rewrote.
cat > "$SANDBOX/pi_pairs.mjs" <<'JS'
import { pathToFileURL } from "node:url";
import fs from "node:fs";
const { parseFrontmatter } = await import(pathToFileURL(process.argv[2]));
const res = (p) => { try { return JSON.stringify({ ok: parseFrontmatter(fs.readFileSync(p, "utf-8")).frontmatter }); }
                     catch (e) { return JSON.stringify({ err: String(e.message).split("\n")[0] }); } };
let n = 0; const bad = [];
for (const line of fs.readFileSync(process.argv[3], "utf-8").split("\n").filter(Boolean)) {
  const [a, b] = line.split("\t"); n++;
  if (res(a) !== res(b)) bad.push(b.split("/").slice(-2).join("/"));
}
console.log(bad.length ? `FAIL F32pi pi's real parser after the real tools: ${bad.length}/${n} files parse differently, e.g. ${bad.slice(0, 4).join(" ")}`
                       : `PASS F32pi pi's real parser after the real tools: ${n}/${n} files parse the same before and after`);
JS

realio_run() { # realio_run TOOLDIR BUMPSCRIPT LEGS(bf,sc,bu)
    local tooldir="$1" script="$2" legs="$3" cdir="$SANDBOX/corpus" o="$SANDBOX/rio.$RANDOM.$RANDOM"
    if [[ ! -f "$cdir/corpus.jsonl" ]]; then
        mkdir -p "$cdir" && python3 "$SANDBOX/gen.py" "$cdir" >/dev/null || { echo "FAIL F32 corpus generator failed"; return; }
    fi
    mkdir -p "$o" && python3 "$SANDBOX/realio.py" prep "$cdir" "$o" || { echo "FAIL F32 prep failed"; return; }
    local rc
    if [[ ",$legs," == *,bf,* ]]; then
        ( cd "$o/bf" && git init -q . && git add -A . && git "${GIT_ID[@]}" commit -qm c ) >/dev/null 2>&1
        python3 "$tooldir/backfill_md_metadata.py" --root "$o/bf" --apply --quiet >/dev/null 2>&1; rc=$?
        [[ $rc -eq 0 || $rc -eq 3 ]] || echo "FAIL F32 real-io backfill --apply exit $rc (want 0 or 3)"
    fi
    if [[ ",$legs," == *,sc,* ]]; then
        ( cd "$o/sc" && git init -q . ) >/dev/null 2>&1
        python3 -I "$tooldir/doc_header_scaffold.py" --root "$o/sc" --exemptions /nonexistent/none.tsv \
            --apply --quiet --timestamp 2026-12-08T00:00:00Z >/dev/null 2>&1; rc=$?
        [[ $rc -le 1 ]] || echo "FAIL F32 real-io scaffold --apply exit $rc (want 0 or 1)"
    fi
    if [[ ",$legs," == *,bu,* ]]; then
        bash "$script" --force --quiet "$o"/bu/docs/*.md >/dev/null 2>&1
    fi
    python3 "$SANDBOX/realio.py" check "$cdir" "$o" "$legs" || echo "FAIL F32 checker crashed"
    if have_pi; then
        python3 "$SANDBOX/realio.py" pilist "$cdir" "$o" "$legs" > "$o/pairs.tsv"
        node "$SANDBOX/pi_pairs.mjs" "$PI_JS" "$o/pairs.tsv" 2>&1 || true
    fi
}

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
report_lines < <(scaffold_window_run "$TOOLDIR")
report_lines < <(corpus_run "$TOOLDIR" "$BUMP")
report_lines < <(realio_run "$TOOLDIR" "$BUMP" bf,sc,bu)
report_lines < <(loader_run "$TOOLDIR")
report_lines < <(pins_run "$TOOLDIR")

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
    local REALIO_SAMPLE=4; export REALIO_SAMPLE
    for f in pi_frontmatter.py backfill_md_metadata.py doc_header_scaffold.py doc_revision_bump.sh; do cp -- "$TOOLDIR/$f" "$md/$f"; done
    if ! mutate "$TOOLDIR/$file" "$md/$file" "$old" "$new" $mode 2>"$SANDBOX/mut.err"; then
        bad "F9 $name: mutant could not be built ($(cat "$SANDBOX/mut.err"))"; return
    fi
    case "$file" in
        doc_revision_bump.sh) out="$(bump_run "$md/$file"; corpus_run "$md" "$md/$file" awk
                                     realio_run "$md" "$md/$file" bu; pins_run "$md")" ;;
        doc_header_scaffold.py) out="$(scaffold_run "$md"; scaffold_window_run "$md"; corpus_run "$md" "$BUMP" python
                                       realio_run "$md" "$BUMP" sc; loader_run "$md"; pins_run "$md")" ;;
        backfill_md_metadata.py) out="$(fixture_run "$md"; window_run "$md"; corpus_run "$md" "$BUMP" python
                                        realio_run "$md" "$BUMP" bf; loader_run "$md"; pins_run "$md")" ;;
        *) out="$(fixture_run "$md"; window_run "$md"; scaffold_run "$md"; scaffold_window_run "$md"
                  corpus_run "$md" "$BUMP" python; realio_run "$md" "$md/doc_revision_bump.sh" bf,sc,bu
                  loader_run "$md"; pins_run "$md")" ;;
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

# Review round 3 (§11.4.276(D)): the independent reviewer's surviving mutants V1..V11, adopted
# verbatim (old and new text exactly as the reviewer defined them).
kill_mutant "V1 backfill reads without universal newlines (step 2 of the rule dropped)" $B \
    'with open(path, "r", encoding="utf-8") as fh:' 'with open(path, "r", encoding="utf-8", newline="") as fh:'
kill_mutant "V2 scaffold reads without universal newlines (step 2 of the rule dropped)" $SC \
    'with open(path, encoding="utf-8", errors="replace") as fh:' 'with open(path, encoding="utf-8", errors="replace", newline="") as fh:'
V3_OLD='fm_end="$(awk "$PI_FM_AWK" "$target" 2>/dev/null)" || fm_end=0'
V3_NEW="$(cat <<'EOF'
fm_end="$(awk 'NR == 1 { sub(/^\357\273\277/, ""); if ($0 !~ /^---[ \t]*$/) exit }
        NR > 1 && /^---/ { print NR; found = 1; exit }
        END { if (!found) print 0 }' "$target" 2>/dev/null)" || fm_end=0
EOF
)"
kill_mutant "V3 bump call site drifts from PI_FM_AWK (inline copy, exact opener)" $BU "$V3_OLD" "$V3_NEW"
kill_mutant "V5 scaffold local HEADER_WINDOW drifts (40 -> 39)" $SC $'HEADER_WINDOW = _pf.HEADER_WINDOW\n' $'HEADER_WINDOW = _pf.HEADER_WINDOW - 1\n'
kill_mutant "V5b scaffold _head slice one line short" $SC 'return "".join(lines[start:end])' 'return "".join(lines[start:end - 1])'
kill_mutant "V6 exit 3 only in --apply (dry-run exits 0 with corrupt files)" $B '    return 3 if corrupt else 0' '    return 3 if (corrupt and apply_mode) else 0'
kill_mutant "V7 --quiet suppresses the SKIP-CORRUPT-FRONTMATTER path lines" $B \
    '            print(f"SKIP-CORRUPT-FRONTMATTER {rel} ({detail})")' '            if not args.quiet: print(f"SKIP-CORRUPT-FRONTMATTER {rel} ({detail})")'
kill_mutant "V8 corrupt ToC check case-sensitive" $B 'if text.lower() == TOC_HEADING.lower():' 'if text == TOC_HEADING:'
kill_mutant "V9 module closer accepts a BOM-prefixed --- line mid-file" $M '        if lines[i].startswith("---"):' '        if lines[i].lstrip(BOM).startswith("---"):'
kill_mutant "V9b bump awk strips a BOM from every line (closer after mid-file BOM)" $BU \
    '    NR > 1 && /^---/ { print NR; found = 1; exit }' $'    NR > 1 { sub(/^\\357\\273\\277/, "") }\n    NR > 1 && /^---/ { print NR; found = 1; exit }'
kill_mutant "V11 backfill loads the rule beside abspath(__file__), not realpath (symlink plant)" $B \
    'os.path.dirname(os.path.realpath(__file__))' 'os.path.dirname(os.path.abspath(__file__))'
# Round 4 own mutants (beyond the reviewer's).
kill_mutant "O1 bump skips the bare-CR refusal" $BU 'if pi_bare_cr "$target"; then' 'if false; then'
kill_mutant "O2 bump bare-CR check misses a CR at end of file" $BU \
    '    [ "$(LC_ALL=C tail -c 1 -- "$1" | od -An -c | tr -d '"' '"')" = '"'\\r'"' ] && return 0' '    :'
kill_mutant "O3 bump bare-CR check also refuses CRLF (trailing CR counted)" $BU 'substr($0, 1, length($0) - 1)' '$0'
kill_mutant "O4 backfill loader catches only OSError/ImportError/AttributeError (broken module = traceback)" $B \
    'except Exception as exc:  # a present but broken file' 'except (OSError, ImportError, AttributeError) as exc:  # a present but broken file'
kill_mutant "O5 scaffold loader does not validate the module's interface" $SC '    if bad:' '    if False:'
kill_mutant "O6 scaffold _has_h1 skips the first body line" $SC 'lines[_pf.body_start(lines):])' 'lines[_pf.body_start(lines) + 1:])'
kill_mutant "O7 module split_lines drops a last line without a line end" $M $'    if parts[-1]:\n        out.append(parts[-1])' $'    if False:\n        out.append(parts[-1])'
kill_mutant "O8 bump header window 41" $BU 'HEADER_WINDOW=40' 'HEADER_WINDOW=41'
kill_mutant "O9 corrupt check misses the last frontmatter line" $B 'enumerate(lines[1:fm_end], start=1)' 'enumerate(lines[1:fm_end - 1], start=1)'
kill_mutant "O10 scaffold insert_header skips an H1 right after the closer" $SC 'if start and i < start:' 'if start and i <= start:'

summary_exit
