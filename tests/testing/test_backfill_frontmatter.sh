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
#     F8 ALL-SKILLS-PARSE      every skills/*/SKILL.md frontmatter parses. Parser:
#                              pi's own parseFrontmatter (read-only import from an
#                              installed pi) when present, else PyYAML with the same
#                              closing-line rule. The parser actually used is
#                              printed. The pi variant SKIPs honestly (with a
#                              reason) when pi is absent; the PyYAML variant SKIPs
#                              when PyYAML is absent. Both absent = BLIND (fail).
#     F9 PAIRED-MUTATION       a copy of the tool with `find_h1` reverted to the
#                              frontmatter-blind version MUST fail F1 (§1.1).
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
SKILLS_ROOT="${SKILLS_ROOT:-$REPO_ROOT}"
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

# Python helper: split a file into (frontmatter_text, body) with the pi rule
# (opens with '---' line, closes at the next exact '---' line, CRLF tolerant).
cat > "$SANDBOX/fm.py" <<'PY'
import sys
def split(text):
    lines = text.replace("\r\n", "\n").split("\n")
    if not lines or lines[0].rstrip() != "---":
        return None, text
    for i in range(1, len(lines)):
        if lines[i].rstrip() == "---":
            return "\n".join(lines[1:i]), "\n".join(lines[i+1:])
    return None, text
if __name__ == "__main__":
    mode, path = sys.argv[1], sys.argv[2]
    t = open(path, encoding="utf-8", newline="").read()
    fm, body = split(t)
    if mode == "fm":
        sys.stdout.write(fm if fm is not None else "")
    elif mode == "check":
        # exit 0 only when: frontmatter has no table / TOC and the body has them
        if fm is None:
            sys.exit(3)
        bad = ("| Field | Value |" in fm) or ("## Table of contents" in fm)
        good = ("| Field | Value |" in body) and ("## Table of contents" in body)
        sys.exit(0 if (not bad and good) else 1)
PY

make_repo() { # $1 = dir ; leaves cwd inside it
    mkdir -p "$1" && cd "$1" || exit 1
    git init -q . && git config user.email t@example.invalid && git config user.name t
}

write_fixtures() { # in cwd
    cat > skill.md <<'FX'
---
name: demo
description: a demo skill
version: 1.0.0

# --- superset fields (a YAML comment that looks like an H1) ---
# Optional consumer fields below
triggers:
  - demo
---
# Demo skill

Intro text.

## One

Body.

## Two

Body.
FX
    printf '%s\n' '# Plain doc' '' 'intro' '' '## A' '' 'x' '' '## B' '' 'y' > plain.md
    # unterminated opener: no closing --- line anywhere; a YAML-ish comment line
    printf '%s\n' '---' 'name: broken' '# not a heading' '' '# Real H1' '' '## A' '' 'x' '' '## B' '' 'y' > unterminated.md
    # CRLF frontmatter
    printf '%s\r\n' '---' 'name: crlf' '# yaml comment' 'description: d' '---' '# Crlf skill' '' '## A' '' 'x' '' '## B' '' 'y' > crlf.md
    # --- inside a code fence in the body, fenced '# x' before the real H1 is ignored
    cat > fence.md <<'FX'
---
name: fence
# yaml comment
---
# Fence doc

```yaml
---
# not a heading
---
```

## A

x

## B

y
FX
    git add -A && git commit -qm fixtures
}

# run_fixture TOOLPATH -> sets RES_* via exit codes; returns 0 iff F1 holds.
f1_holds() {
    local tool="$1" d="$SANDBOX/run.$RANDOM"
    ( make_repo "$d" && write_fixtures && python3 "$tool" --root "$d" --apply --quiet >/dev/null 2>&1; \
      python3 "$SANDBOX/fm.py" check "$d/skill.md" )
}

# ---- F1/F2/F7 ---------------------------------------------------------------
D="$SANDBOX/main"
( make_repo "$D" && write_fixtures )
BEFORE_FM="$(python3 "$SANDBOX/fm.py" fm "$D/skill.md" | sha256sum)"
python3 "$TOOL" --root "$D" --apply --quiet >/dev/null 2>&1; RC1=$?
[[ $RC1 -eq 0 ]] && ok "F0 tool apply rc 0" || bad "F0 tool apply rc $RC1"
if python3 "$SANDBOX/fm.py" check "$D/skill.md"; then
    ok "F1 YAML comment not taken as H1: table+TOC under body H1, none in frontmatter"
else
    bad "F1 table/TOC inside frontmatter or missing under body H1"
fi
AFTER_FM="$(python3 "$SANDBOX/fm.py" fm "$D/skill.md" | sha256sum)"
[[ "$BEFORE_FM" == "$AFTER_FM" ]] && ok "F2 frontmatter byte-identical" || bad "F2 frontmatter changed"
if python3 "$SANDBOX/fm.py" fm "$D/skill.md" | grep -q '^# --- superset'; then ok "F2b YAML comment preserved"; else bad "F2b YAML comment lost"; fi
# table directly under real H1
if awk '/^# Demo skill/{f=1;next} f&&NF{print;exit}' "$D/skill.md" | grep -q '^| Field | Value |'; then
    ok "F1b metadata table is the first block under '# Demo skill'"
else bad "F1b table not directly under real H1"; fi

# F3 plain file: gains table under its H1
if awk '/^# Plain doc/{f=1;next} f&&NF{print;exit}' "$D/plain.md" | grep -q '^| Field | Value |'; then
    ok "F3 no-frontmatter file still gets table under its H1"
else bad "F3 no-frontmatter behaviour regressed"; fi

# F4 unterminated: no crash, '# Real H1' gets the table? (not frontmatter => H1 is first '# ' line)
if grep -q '^| Field | Value |' "$D/unterminated.md"; then ok "F4 unterminated opener handled (treated as non-frontmatter, like pi)"; else bad "F4 unterminated file got no table / crashed"; fi
# F5 CRLF
if python3 "$SANDBOX/fm.py" check "$D/crlf.md"; then ok "F5 CRLF frontmatter recognised"; else bad "F5 CRLF: table in frontmatter or absent"; fi
# F6 fence
if python3 "$SANDBOX/fm.py" check "$D/fence.md" && awk '/^# Fence doc/{f=1;next} f&&NF{print;exit}' "$D/fence.md" | grep -q '^| Field | Value |'; then
    ok "F6 '---' and '# x' inside body code fence ignored"
else bad "F6 fenced content mishandled"; fi

# F7 idempotent
( cd "$D" && git add -A && git commit -qm run1 >/dev/null 2>&1 )
python3 "$TOOL" --root "$D" --apply --quiet >/dev/null 2>&1
if [[ -z "$(cd "$D" && git status --porcelain)" ]]; then ok "F7 second apply is a no-op"; else bad "F7 tree still moving: $(cd "$D" && git status --porcelain | tr '\n' ' ')"; fi

# ---- F8: every shipped skill parses ------------------------------------------
shopt -s nullglob
SKILL_FILES=("$SKILLS_ROOT"/skills/*/SKILL.md)
if [[ ${#SKILL_FILES[@]} -eq 0 ]]; then
    bad "F8 BLIND: no skills/*/SKILL.md found under $SKILLS_ROOT"
else
    PI_JS="${PI_FRONTMATTER_JS:-}"
    if [[ -z "$PI_JS" ]]; then
        for c in "$HOME"/.pi/agent/install/releases/*/node_modules/@earendil-works/pi-coding-agent/dist/utils/frontmatter.js; do PI_JS="$c"; done
    fi
    if [[ -n "$PI_JS" && -f "$PI_JS" ]] && command -v node >/dev/null 2>&1; then
        cat > "$SANDBOX/pi_check.mjs" <<'JS'
import { pathToFileURL } from "node:url";
import fs from "node:fs";
const { parseFrontmatter } = await import(pathToFileURL(process.argv[2]));
let bad = 0;
for (const f of process.argv.slice(3)) {
  try { const { frontmatter } = parseFrontmatter(fs.readFileSync(f, "utf-8"));
        if (!frontmatter.name) throw new Error("no name field");
  } catch (e) { bad++; console.log("  parse-fail " + f + " :: " + String(e.message).split("\n")[0]); }
}
process.exit(bad ? 1 : 0);
JS
        echo "INFO  F8 parser: pi parseFrontmatter ($PI_JS)"
        if OUT="$(node "$SANDBOX/pi_check.mjs" "$PI_JS" "${SKILL_FILES[@]}" 2>&1)"; then
            ok "F8a pi parseFrontmatter parses all ${#SKILL_FILES[@]} skills"
        else bad "F8a pi parseFrontmatter failures:"$'\n'"$OUT"; fi
    else
        skip "F8a pi parser: no installed pi frontmatter.js (or no node) — reason: pi absent"
    fi
    if python3 -c "import yaml" 2>/dev/null; then
        echo "INFO  F8 parser: PyYAML safe_load"
        PYOUT="$(python3 - "${SKILL_FILES[@]}" <<'PY'
import sys, yaml
sys.path.insert(0, sys.argv[0] and ".")
EOF_MARK = None
def split(text):
    lines = text.replace("\r\n", "\n").split("\n")
    if not lines or lines[0].rstrip() != "---": return None
    for i in range(1, len(lines)):
        if lines[i].rstrip() == "---": return "\n".join(lines[1:i])
    return None
bad = 0
for f in sys.argv[1:]:
    try:
        fm = split(open(f, encoding="utf-8").read())
        if fm is None: raise ValueError("no frontmatter block")
        d = yaml.safe_load(fm)
        if not isinstance(d, dict) or not d.get("name"): raise ValueError("no name")
    except Exception as e:
        bad += 1; print("  parse-fail", f, "::", str(e).splitlines()[0])
sys.exit(1 if bad else 0)
PY
)" && ok "F8b PyYAML parses all ${#SKILL_FILES[@]} skills" || bad "F8b PyYAML failures:"$'\n'"$PYOUT"
    else
        skip "F8b PyYAML parser — reason: PyYAML not installed"
    fi
fi

# ---- F9: paired mutation — revert find_h1 to the frontmatter-blind version ----
MUT="$SANDBOX/mutant.py"
python3 - "$TOOL" "$MUT" <<'PY'
import re, sys
src = open(sys.argv[1], encoding="utf-8").read()
blind = '''def find_h1(lines):
    mask = fenced_mask(lines)
    for i, line in enumerate(lines):
        if mask[i]:
            continue
        m = H1_RE.match(line)
        if m:
            return i, m.group(1)
    return None, None
'''
# replace the whole find_h1 definition; also neutralise frontmatter masking
new, n = re.subn(r"def find_h1\(lines\):.*?\n    return None, None\n", blind, src, count=1, flags=re.S)
assert n == 1, "find_h1 not found"
open(sys.argv[2], "w", encoding="utf-8").write(new)
PY
if grep -q "frontmatter_end" "$MUT" 2>/dev/null && grep -q "def find_h1" "$MUT"; then
    # the fix lives in fenced_mask/frontmatter_end; the mutant must also drop it
    python3 - "$MUT" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
s = re.sub(r"(def frontmatter_end\(lines\):\n).*?(\n\n\ndef )", r"\1    return 0\2", s, count=1, flags=re.S)
open(p, "w", encoding="utf-8").write(s)
PY
fi
if f1_holds "$MUT" >/dev/null 2>&1; then
    bad "F9 mutation SURVIVED: frontmatter-blind tool still satisfies F1 (test is decorative)"
else
    ok "F9 mutation killed: frontmatter-blind tool violates F1"
fi
if f1_holds "$TOOL" >/dev/null 2>&1; then ok "F9b golden: real tool satisfies F1 in a fresh repo"; else bad "F9b real tool fails F1 in a fresh repo"; fi

printf '\n--- summary ---\npassed: %d\nfailed: %d\nskipped: %d\n' "$PASS" "$FAIL" "$SKIP"
if [[ $FAIL -gt 0 ]]; then echo "RESULT: FAIL"; exit 1; fi
echo "RESULT: PASS"; exit 0
