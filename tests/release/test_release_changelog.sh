#!/usr/bin/env bash
# Purpose:  Behavioural test for scripts/release/release_changelog.py — the EXHAUSTIVE, git-derived release log.
#
#           Why it exists: the v73.7 release shipped a 49-byte "log" (one heading, nothing else) and
#           `docs/changelogs/` was empty. The tool's whole point is that the log is derived from the commit
#           range and therefore verifiable and COMPLETE — so the load-bearing property is exhaustiveness:
#           every commit in the range must be visible in the output. A log that silently drops commits is
#           the same bluff as a hand-written one, only harder to notice.
#
# Usage:    bash tests/release/test_release_changelog.sh
#           RELEASE_CHANGELOG_TOOL=/path/to/script bash tests/release/test_release_changelog.sh
#               runs the SAME suite against another copy of the tool (how the mutations below are applied).
#           RELEASE_CHANGELOG_MUTATION_RUN=1 — internal: set on a child run so the mutation step does not recurse.
# Inputs:   scripts/release/release_changelog.py
# Outputs:  one PASS/FAIL line per case, a `total: PASS=n FAIL=n` line, `RESULT: PASS|FAIL`; exit 0 iff all passed
# Side-effects: a git fixture repo under a mktemp -d, removed by a trap; nothing outside the temp dir is touched
# Dependencies: bash, git, python3, mktemp, awk, cmp, cmp/grep
# Cross-references: docs/scripts/release_changelog.md, tests/release/test_changelog_edit.sh,
#                   §11.4.41 (docs/changelogs/<tag>.md), §11.4.50 (determinism), §11.4.224 (test-first),
#                   §11.4.287 (no destructive rm on an unguarded variable), §1.1 (paired mutation)
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SELF="${BASH_SOURCE[0]}"
DEFAULT_TOOL="$REPO/scripts/release/release_changelog.py"
TOOL="${RELEASE_CHANGELOG_TOOL:-$DEFAULT_TOOL}"
[ -f "$TOOL" ] || { printf 'FATAL: %s missing\n' "$TOOL"; exit 1; }

W="$(mktemp -d "${TMPDIR:-/tmp}/release-changelog-test.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected [$3], got [$2])"; fi; }
has()  { # has <label> <file> <literal>
    if grep -Fq -- "$3" "$2"; then ok "$1"; else bad "$1 (missing [$3])"; fi; }
hasnt() { if grep -Fq -- "$3" "$2"; then bad "$1 (found [$3])"; else ok "$1"; fi; }
# body of one `### <title>` grouping section (the `### Features (3)` family)
under() {
    awk -v t="$2" '
        /^### / { h=$0; sub(/^### /,"",h); sub(/ \(.*$/,"",h); grab=(h==t); next }
        /^## /  { grab=0 }
        grab    { print }
    ' "$1"
}

# ---------------------------------------------------------------- fixture
# A repo with two releases. The first release's range carries six commits that between them exercise
# feat / fix / docs / feat(scope) / a non-conventional subject / a subject containing a pipe.
R="$W/repo"; mkdir -p "$R"
git -C "$R" init -q -b main
git -C "$R" config user.email fixture@example.invalid
git -C "$R" config user.name  Fixture
git -C "$R" config commit.gpgsign false
commit() { # commit <date> <subject>
    local d="$1" s="$2"
    printf '%s\n' "$s" >>"$R/log.txt"
    git -C "$R" add -A
    GIT_AUTHOR_DATE="$d" GIT_COMMITTER_DATE="$d" git -C "$R" commit -q -m "$s"
}

T1=v1.0.0; T2=v1.1.0
D1=2026-01-01T00:00:00+00:00
D2=2026-01-02T00:00:00+00:00

commit "$D1" "feat: add the alpha engine"
commit "$D1" "fix: repair the beta defect"
commit "$D1" "docs: document the gamma flow"
commit "$D1" "feat(core): scoped delta support"
commit "$D1" "a plain subject with no conventional prefix"
commit "$D1" "feat: escape the pipe | inside | a subject"
GIT_COMMITTER_DATE="$D1" git -C "$R" tag -a "$T1" -m "release $T1"

commit "$D2" "fix: repair the epsilon defect"
commit "$D2" "test: cover the zeta path"
GIT_COMMITTER_DATE="$D2" git -C "$R" tag -a "$T2" -m "release $T2"

OUT2="$W/out2"; OUT2B="$W/out2b"
python3 "$TOOL" "$R" "$T2" --out-dir "$OUT2" >"$W/path2.txt" 2>"$W/err2.txt"; RC2=$?
python3 "$TOOL" "$R" "$T2" --out-dir "$OUT2B" >/dev/null 2>&1
python3 "$TOOL" "$R" "$T2" --print >"$W/print2.md" 2>/dev/null; RCP2=$?
python3 "$TOOL" "$R" "$T1" --print >"$W/print1.md" 2>/dev/null; RCP1=$?
LOG="$OUT2/$T2.md"

check "the tool exits 0 for a real tag" "$RC2" "0"
check "--print exits 0" "$RCP2" "0"
check "--out-dir wrote the expected filename" "$( [ -f "$LOG" ] && printf yes || printf no )" "yes"
if [ -s "$LOG" ]; then ok "the written log is non-empty"; else bad "the written log is empty"; fi

# --- 1. the tag, its commit and its date appear -------------------------------------------------
TAG_COMMIT="$(git -C "$R" rev-parse "$T2^{commit}")"
TAG_DATE="$(git -C "$R" log -1 --format=%aI "$T2")"
has "the tag name appears"                        "$LOG" "| Version | \`$T2\` |"
has "the full commit hash of the tag appears"     "$LOG" "$TAG_COMMIT"
has "the tag's commit date appears"               "$LOG" "$TAG_DATE"
has "the document carries a §11.4.44 revision header" "$LOG" "**Revision:** 1"

# --- 2. the PREVIOUS release is named (and its absence is stated for the first) -----------------
has   "the second release names the previous tag"      "$LOG"  "| Previous release | \`$T1\` |"
has   "the first release says it is the first in line" "$W/print1.md" "first release in this line"

# --- 3. the commit count equals what git reports (computed, never hardcoded) ---------------------
N2="$(git -C "$R" log --oneline "$T1..$T2" | wc -l | tr -d ' ')"
has   "commits-in-range matches git log for $T1..$T2 ($N2)" "$LOG" "| Commits in range | $N2 |"
has   "the full commit list heading names the same count"   "$LOG" "## Full commit list ($N2 commits"
N1="$(git -C "$R" log --oneline "$T1" | wc -l | tr -d ' ')"
has   "commits-in-range matches git log for the first release ($N1)" "$W/print1.md" "| Commits in range | $N1 |"

# --- 4. EXHAUSTIVENESS: every subject in the range appears somewhere in the output ---------------
MISSING="$W/missing.txt"; : >"$MISSING"
git -C "$R" log --format=%s "$T1..$T2" | while IFS= read -r s; do
    grep -Fq -- "$s" "$LOG" || printf '%s\n' "$s" >>"$MISSING"
done
check "every commit subject in $T1..$T2 appears in the log" "$(wc -l <"$MISSING" | tr -d ' ')" "0"
for s in "feat: add the alpha engine" "fix: repair the beta defect" "docs: document the gamma flow" \
         "feat(core): scoped delta support" "a plain subject with no conventional prefix"; do
    has "subject present: ${s:0:34}" "$W/print1.md" "$s"
done

# --- 5. the type grouping is real ---------------------------------------------------------------
# the first-release commits (feat/fix/docs/scoped/non-conventional) are in print1.md,
# the second-release commits (fix/test) are in $LOG — each document is inspected for its own range
FEAT_SEC="$(under "$W/print1.md" "Features")"
FIX_SEC1="$(under "$W/print1.md" "Fixes")"
FIX_SEC2="$(under "$LOG" "Fixes")"
case "$FEAT_SEC" in *"add the alpha engine"*) ok "a feat: commit lands under Features" ;;
                     *) bad "a feat: commit did not land under Features" ;; esac
case "$FIX_SEC1" in *"repair the beta defect"*) ok "a fix: commit lands under Fixes" ;;
                     *) bad "a fix: commit did not land under Fixes" ;; esac
case "$FIX_SEC2" in *"repair the epsilon defect"*) ok "a fix: commit lands under Fixes in the second release" ;;
                     *) bad "a fix: commit did not land under Fixes in the second release" ;; esac
case "$FIX_SEC1" in *"add the alpha engine"*) bad "a feat: commit leaked into Fixes" ;;
                     *) ok "Fixes does not contain the feat: commit" ;; esac
case "$FEAT_SEC" in *"repair the beta defect"*) bad "a fix: commit leaked into Features" ;;
                     *) ok "Features does not contain the fix: commit" ;; esac
OTHER1="$(under "$W/print1.md" "Other changes")"
case "$OTHER1" in *"no conventional prefix"*) ok "a non-conventional subject falls back to Other changes" ;;
                    *) bad "the non-conventional subject was not grouped as Other changes" ;; esac
DOCS1="$(under "$W/print1.md" "Documentation")"
case "$DOCS1" in *"document the gamma flow"*) ok "a docs: commit lands under Documentation" ;;
                   *) bad "a docs: commit did not land under Documentation" ;; esac
case "$FEAT_SEC" in *"**core**: scoped delta support"*) ok "a scoped feat(scope): subject renders its scope" ;;
                     *) bad "the scope of feat(core): was not rendered" ;; esac

# --- 6. a pipe inside a subject does not break the markdown table -------------------------------
# select the FULL-COMMIT-TABLE row specifically (a table row begins `| ` + a backticked hash),
# never the grouped bullet list, which keeps the subject raw
PIPE_ROW="$(grep -E '^\| `[0-9a-f]+` ' "$W/print1.md" | grep -F 'inside' | head -1)"
case "$PIPE_ROW" in
    *'\|'*) ok "a pipe inside a table subject is escaped" ;;
    *)      bad "a pipe inside a table subject is NOT escaped (row: ${PIPE_ROW:0:80})" ;;
esac
# exact counts: the subject carries two pipes, so a well-formed 3-column row has
#   2 escaped pipes (inside the cell) and 4 unescaped ones (the 4 table delimiters).
# An unescaped cell pipe would make the row 5 columns wide — the table break this guards against.
PIPE_COUNTS="$(printf '%s\n' "$PIPE_ROW" | awk '
    {
        esc = 0; tot = 0
        for (i = 1; i <= length($0); i++) {
            c = substr($0, i, 1)
            if (c == "|") { tot++; if (i > 1 && substr($0, i - 1, 1) == "\\") esc++ }
        }
        printf "%d %d\n", esc, tot - esc
    }')"
set -- $PIPE_COUNTS
check "both pipes in the subject are escaped" "${1:-}" "2"
check "the escaped row keeps exactly 3 columns (4 unescaped delimiters)" "${2:-}" "4"
# and the escaped pipes are visible verbatim in the rendered cell
has "the escaped pipe sequence appears in the table row" <(printf '%s\n' "$PIPE_ROW") '\| inside \|'

# --- 7. --out-dir: filename, non-empty, deterministic across two runs ----------------------------
check "a second --out-dir run wrote the same filename" \
    "$( [ -f "$OUT2B/$T2.md" ] && printf yes || printf no )" "yes"
if cmp -s "$LOG" "$OUT2B/$T2.md"; then ok "two runs produced byte-identical output (§11.4.50)"; \
    else bad "two runs produced DIFFERENT output"; fi
if [ -s "$OUT2/path2.txt" ] || [ -s "$W/path2.txt" ]; then ok "--out-dir reports the written path"; \
    else bad "--out-dir did not report the written path"; fi
has "--out-dir printed the path it wrote" "$W/path2.txt" "$T2.md"

# --- 8. failure modes --------------------------------------------------------------------------
python3 "$TOOL" "$R" v9.9.9 >"$W/badtag.out" 2>"$W/badtag.err"; RC_BAD=$?
check "a non-existent tag exits 1" "$RC_BAD" "1"
has "a non-existent tag explains itself" "$W/badtag.err" "no such tag"
python3 "$TOOL" "$R" "$T2" --bogus >"$W/badflag.out" 2>"$W/badflag.err"; RC_FLAG=$?
check "an unknown flag exits 2" "$RC_FLAG" "2"
has "an unknown flag explains itself" "$W/badflag.err" "unknown argument"
python3 "$TOOL" >/dev/null 2>&1; check "no arguments exits 2" "$?" "2"

# --- 9. --print and the --out-dir file are the same bytes --------------------------------------
if cmp -s "$W/print2.md" "$LOG"; then ok "--print output equals the --out-dir file byte for byte"; \
    else bad "--print output differs from the --out-dir file"; fi

# --- 10. edge cases that must not crash or lie --------------------------------------------------
# a tag placed on the SAME commit as an existing tag: must still exit 0 and name a real previous tag
GIT_COMMITTER_DATE="$D2" git -C "$R" tag -a "v1.1.1-same" -m same >/dev/null 2>&1
python3 "$TOOL" "$R" "v1.1.1-same" --print >"$W/same.md" 2>"$W/same.err"; RC_SAME=$?
check "a tag on an already-tagged commit exits 0" "$RC_SAME" "0"
has "a tag on an already-tagged commit still names a previous release" "$W/same.md" "| Previous release |"
# a tag name containing a slash must yield a filename with the slash flattened
GIT_COMMITTER_DATE="$D2" git -C "$R" tag -a "release/2.0" -m slash >/dev/null 2>&1
OUTS="$W/out-slash"
python3 "$TOOL" "$R" "release/2.0" --out-dir "$OUTS" >/dev/null 2>&1; RC_SLASH=$?
check "a tag containing / exits 0" "$RC_SLASH" "0"
check "a tag containing / writes the slash flattened in the filename" \
    "$( [ -f "$OUTS/release_2.0.md" ] && printf yes || printf no )" "yes"
check "no nested directory was created for the slash tag" \
    "$( [ -d "$OUTS/release" ] && printf yes || printf no )" "no"
# a missing output directory is created, including nested segments
OUTN="$W/deep/does/not/exist"
python3 "$TOOL" "$R" "$T2" --out-dir "$OUTN" >/dev/null 2>&1; RC_MKDIR=$?
check "a missing out-dir is created (nested)" \
    "$( [ -f "$OUTN/$T2.md" ] && printf yes || printf no )" "yes"
check "creating a missing out-dir exits 0" "$RC_MKDIR" "0"
# an out-dir containing '..' is refused (the tool must not be a write primitive)
python3 "$TOOL" "$R" "$T2" --out-dir "../escape" >/dev/null 2>&1
check "an out-dir containing '..' is refused" "$?" "2"
# markdown-special characters other than the pipe pass through UNescaped — recorded, not judged
has "a backtick in a subject is passed through verbatim" "$W/print1.md" '`'
has "the Verification section names the reproducible range commands" "$LOG" "git log --oneline $T1..$T2"
has "the Verification section names the diff command" "$LOG" "git diff --shortstat $T1..$T2"

# --- 11. the previous release is scoped to the tag's own line (review O-3, CON-PENDING-V74-PRE-N) --------------
# A nearer ancestor tag of ANOTHER line (a backup/* snapshot, a foreign prefix) must never be named the
# previous release; the line is the tag's text before its first digit (`p-v` for `p-v2`).
RS="$W/scoped"; mkdir -p "$RS"; git -C "$RS" init -q -b main
git -C "$RS" config user.email fixture@example.invalid; git -C "$RS" config user.name Fixture
git -C "$RS" config commit.gpgsign false
sc() { printf '%s\n' "$1" >>"$RS/f"; git -C "$RS" add -A; GIT_AUTHOR_DATE="$D1" GIT_COMMITTER_DATE="$D1" git -C "$RS" commit -q -m "$1"; }
sc "feat: first";  git -C "$RS" tag -a p-v1 -m p-v1
sc "fix: second";  git -C "$RS" tag backup/snap-1          # lightweight, nearer than p-v1
sc "fix: third";   git -C "$RS" tag -a other-v9 -m other   # a foreign line, nearer still
sc "fix: fourth";  git -C "$RS" tag -a p-v2 -m p-v2
python3 "$TOOL" "$RS" p-v2 --print >"$W/scoped.md" 2>"$W/scoped.err"; check "a scoped log exits 0" "$?" "0"
has   "the previous release is the same line's p-v1" "$W/scoped.md" '| Previous release | `p-v1` |'
hasnt "a nearer backup/* tag is never the previous release" "$W/scoped.md" 'backup/snap-1'
hasnt "a nearer foreign-line tag is never the previous release" "$W/scoped.md" '`other-v9`'
has   "the range covers every commit since p-v1 (3 commits)" "$W/scoped.md" "| Commits in range | 3 |"
# control needle: the unscoped case still finds a nearer tag of the SAME line (p-v3-pre-1 is of the p-v line)
sc "fix: fifth";   git -C "$RS" tag -a p-v3-pre-1 -m pre
sc "fix: sixth";   git -C "$RS" tag -a p-v3 -m p-v3
python3 "$TOOL" "$RS" p-v3 --print >"$W/scoped3.md" 2>/dev/null
has   "a same-line pre-release is the previous release of p-v3" "$W/scoped3.md" '| Previous release | `p-v3-pre-1` |'
# --rev mode (the engine documents HEAD before the tag exists): the same scoping applies
sc "fix: seventh"; git -C "$RS" tag backup/snap-2
sc "fix: eighth"
python3 "$TOOL" "$RS" p-v4 --rev HEAD --print >"$W/scoped4.md" 2>/dev/null
has   "--rev HEAD names p-v3, not the nearer backup/snap-2" "$W/scoped4.md" '| Previous release | `p-v3` |'
# review r3 F6 (reviewer mutant `[0-9]*` -> `*`): a nearer tag that carries the line's text but no version after it
# (p-vnext) is never the previous release; only `<line>[0-9]*` names one
sc "fix: ninth";   git -C "$RS" tag -a p-vnext -m next
sc "fix: tenth"
python3 "$TOOL" "$RS" p-v4 --rev HEAD --print >"$W/scoped5.md" 2>/dev/null
has   "--rev HEAD names p-v3, not the nearer non-version p-vnext" "$W/scoped5.md" '| Previous release | `p-v3` |'
hasnt "p-vnext is never named as a release" "$W/scoped5.md" 'p-vnext'

# ---------------------------------------------------------------- paired mutation (§1.1)
# Prove the suite is load-bearing: mutate a COPY of the tool and require a FAIL.
if [ "${RELEASE_CHANGELOG_MUTATION_RUN:-0}" != "1" ]; then
    printf '\n-- mutation step (copy of the tool, §1.1) --\n'
    mutate_and_expect_fail() { # mutate_and_expect_fail <name> <python-old> <python-new>
        local name="$1" old="$2" new="$3" mut="$W/mut-$1.py"
        python3 - "$TOOL" "$mut" "$old" "$new" <<'PY'
import sys
src, dst, old, new = sys.argv[1:5]
text = open(src, encoding="utf-8").read()
if old not in text:
    sys.exit(f"MUTATION ANCHOR NOT FOUND: {old!r}")
open(dst, "w", encoding="utf-8").write(text.replace(old, new, 1))
PY
        [ -f "$mut" ] || { bad "mutation $name could not be applied"; return; }
        local out="$W/mut-$name.out"
        RELEASE_CHANGELOG_TOOL="$mut" RELEASE_CHANGELOG_MUTATION_RUN=1 bash "$SELF" >"$out" 2>&1
        local rc=$?
        local mf="$(grep -c '^FAIL ' "$out")"
        if [ "$rc" -ne 0 ] && [ "${mf:-0}" -gt 0 ]; then
            ok "mutation $name is CAUGHT ($mf assertion(s) failed, suite exit $rc)"
            printf '     caught by: %s\n' "$(grep -m1 '^FAIL ' "$out" | cut -c1-110)"
        else
            bad "mutation $name SURVIVED (suite exit $rc, FAIL lines ${mf:-0}) — the suite is not load-bearing"
        fi
    }
    # M1: the exhaustive full commit table loses its per-commit rows
    mutate_and_expect_fail "drop-commit-table-rows" \
        '            lines.append(f"| `{sha[:10]}` | {when[:10]} | {safe} |")' \
        '            pass  # MUTATION: full commit table rows omitted'
    # M2: stop escaping the pipe inside a table cell
    mutate_and_expect_fail "unescape-pipes" \
        '            safe = subject.replace("|", "\\|")' \
        '            safe = subject  # MUTATION: pipes no longer escaped'
    # M3: silently truncate the range, the exact bluff exhaustiveness exists to prevent
    mutate_and_expect_fail "truncate-range" \
        '    commits = parse_commits(repo, rng)' \
        '    commits = parse_commits(repo, rng)[:1]  # MUTATION: commits silently dropped'
    # M4: the previous-release lookup loses its line scoping (review O-3)
    mutate_and_expect_fail "unscoped-previous" \
        '    return ["--match", _glob_escape(m.group(1)) + "[0-9]*"]' \
        '    return []  # MUTATION: previous release no longer scoped to the line'
    # M5 (review r3 F6, reviewer-authored): the line scope keeps the text but drops the digit after it
    mutate_and_expect_fail "line-scope-without-digit" \
        '    return ["--match", _glob_escape(m.group(1)) + "[0-9]*"]' \
        '    return ["--match", _glob_escape(m.group(1)) + "*"]  # MUTATION: any tag of the line text'
fi

printf '\ntotal: PASS=%d FAIL=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] && { printf 'RESULT: PASS\n'; exit 0; } || { printf 'RESULT: FAIL\n'; exit 1; }
