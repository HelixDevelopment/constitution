#!/usr/bin/env bash
#
# Purpose
#   Behavioural test for `scripts/testing/doc_revision_bump.sh` and its literal-path forwarder
#   `scripts/doc_revision_bump.sh` (§11.4.44 auto-bump tooling). Every check runs the REAL script
#   against a temporary fixture tree, so the header parsing, the value rewriting, the refusal
#   classes, the fail-closed paths, the no-op window and the atomic write are proven end to end
#   rather than asserted by reading the source (§11.4.289: no mocks, no stand-ins).
#
#   The expected bytes are printed by THIS test from the same templates the fixtures are written
#   from, which makes it an independent oracle (§11.4.245): if the script reformatted one byte
#   outside the two values, the comparison fails rather than the test agreeing with whatever the
#   script happened to produce.
#
# Usage
#   bash tests/testing/test_doc_revision_bump.sh
#
# Inputs
#   scripts/testing/doc_revision_bump.sh, scripts/doc_revision_bump.sh (must both exist).
#
# Outputs
#   One PASS/FAIL line per check, a `total:` line, and `RESULT: PASS|FAIL`. Exit 0 iff every
#   check passed.
#
# Side-effects
#   Creates one sandbox under ${TMPDIR:-/tmp} and removes it on exit (${VAR:?}-guarded). Never
#   touches a real repository document: every path it writes is inside the sandbox. No network,
#   no git.
#
# Dependencies
#   bash >= 4, awk, sed, date (GNU), mktemp, chmod, stat, sha256sum, wc, python3 (only for the
#   mutation checks). Not root (the unreadable-file check is skipped, loudly, if it is).
#
# Cross-references
#   docs/scripts/doc_revision_bump.md, §11.4.44, §11.4.18, §11.4.201(4), §11.4.245, §11.4.289,
#   §1.1 (paired mutation).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
ROOT="$(cd "$HERE/../.." && pwd -P)"
SRC="$ROOT/scripts/testing/doc_revision_bump.sh"
FWD="$ROOT/scripts/doc_revision_bump.sh"

[ -f "$SRC" ] || { printf 'FATAL: implementation not found at %s\n' "$SRC"; exit 1; }
[ -f "$FWD" ] || { printf 'FATAL: §11.4.44 forwarder not found at %s\n' "$FWD"; exit 1; }

W="$(mktemp -d "${TMPDIR:-/tmp}/doc-revision-bump-test.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT

pass=0 fail=0
ok()  { pass=$((pass+1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail+1)); printf 'FAIL %s\n' "$1"; }
check() { if [ "${2:-}" = "${3:-}" ]; then ok "$1"; else bad "$1 (expected [${3:-}], got [${2:-}])"; fi; }

# --- fixture templates: the oracle prints from these same functions -------------------------
bold_doc() {   # bold_doc <rev> <ts> <path>
    printf '# Bold doc\n\n**Revision:** %s\n**Last modified:** %s\n\nBody line one.\nBody line two.\n' "$1" "$2" >"$3"
}
table_doc() {  # table_doc <rev> <ts> <path>
    printf '# Table doc\n\n| Field | Value |\n|---|---|\n| Revision | %s |\n| Last modified | %s |\n\nBody.\n' "$1" "$2" >"$3"
}
written_doc() {  # written_doc <rev> <ts> <path>  (the docs/CONTINUATION.md shape)
    printf '# CONTINUATION\n\n| Field | Value |\n|---|---|\n| Revision | %s |\n| Written | %s |\n' "$1" "$2" >"$3"
}

# value readers (the test reads the file the way a human would, with its own regexes)
read_bold_ts()  { sed -n 's/^\*\*Last modified:\*\* //p'            "$1" | head -1; }
read_bold_rev() { sed -n 's/^\*\*Revision:\*\* //p'                  "$1" | head -1; }
read_row()      { sed -n "s/^| ${2} | \(.*\) |$/\1/p"               "$1" | head -1; }

# ts_is_iso_z_recent <value> — ISO-8601 Z with second precision, within 300 s of now.
ts_is_iso_z_recent() {
    [[ "${1:-}" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || return 1
    local e n
    e="$(date -u -d "$1" +%s 2>/dev/null)" || return 1
    n="$(date -u +%s)"
    [ $((n - e)) -le 300 ] && [ $((e - n)) -le 300 ]
}
# ts_is_minute_utc_recent <value> — 'YYYY-MM-DD HH:MM UTC', within 300 s of now.
ts_is_minute_utc_recent() {
    [[ "${1:-}" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}\ [0-9]{2}:[0-9]{2}\ UTC$ ]] || return 1
    local e n
    e="$(date -u -d "${1% UTC}" +%s 2>/dev/null)" || return 1
    n="$(date -u +%s)"
    [ $((n - e)) -le 300 ] && [ $((e - n)) -le 300 ]
}
sha() { sha256sum "$1" | cut -d' ' -f1; }

D="$W/docs"; mkdir -p "$D"

# ---------------------------------------------------------------------------------------------
# 1. bold form: revision +1, timestamp rewritten in the same shape, nothing else changed
# ---------------------------------------------------------------------------------------------
bold_doc 7 2026-12-03T19:17:41Z "$D/bold.md"
before_sha="$(sha "$D/bold.md")"
out="$(bash "$SRC" "$D/bold.md" 2>&1)"; rc=$?
check "bold form: exit 0"                       "$rc" "0"
check "bold form: revision 7 -> 8"              "$(read_bold_rev "$D/bold.md")" "8"
newts="$(read_bold_ts "$D/bold.md")"
ts_is_iso_z_recent "$newts" && ok "bold form: timestamp is ISO-8601 Z, second precision, recent" \
                            || bad "bold form: timestamp is ISO-8601 Z, second precision, recent (got [$newts])"
bold_doc 8 "$newts" "$W/expect-bold.md"
cmp -s "$W/expect-bold.md" "$D/bold.md" && ok "bold form: every other byte unchanged (byte-exact)" \
                                        || bad "bold form: every other byte unchanged (byte-exact)"
check "bold form: BUMP line on stdout"          "$(printf '%s' "$out" | grep -c "BUMP bold.md: revision 7 -> 8")" "1"
check "bold form: file did change"              "$([ "$(sha "$D/bold.md")" = "$before_sha" ] && echo same || echo changed)" "changed"

# ---------------------------------------------------------------------------------------------
# 2. table form: both cells rewritten, row padding and label preserved byte-exactly
# ---------------------------------------------------------------------------------------------
table_doc 4 2026-10-05T09:59:56Z "$D/table.md"
chmod 640 "$D/table.md"
mode_before="$(stat -c %a "$D/table.md")"
bash "$SRC" "$D/table.md" >/dev/null 2>&1; rc=$?
check "table form: exit 0"                      "$rc" "0"
check "table form: revision 4 -> 5"             "$(read_row "$D/table.md" Revision)" "5"
tnew="$(read_row "$D/table.md" 'Last modified')"
ts_is_iso_z_recent "$tnew" && ok "table form: timestamp rewritten" || bad "table form: timestamp rewritten (got [$tnew])"
table_doc 5 "$tnew" "$W/expect-table.md"
cmp -s "$W/expect-table.md" "$D/table.md" && ok "table form: every other byte unchanged (byte-exact)" \
                                          || bad "table form: every other byte unchanged (byte-exact)"
check "table form: file mode preserved"         "$(stat -c %a "$D/table.md")" "$mode_before"
check "table form: exactly one Revision row"    "$(grep -cE '^\| Revision \|' "$D/table.md")" "1"

# ---------------------------------------------------------------------------------------------
# 3. Written alias: updated in ITS OWN style (minute precision + ' UTC'), label kept
# ---------------------------------------------------------------------------------------------
written_doc 6 '2026-12-03 17:15 UTC' "$D/CONTINUATION.md"
bash "$SRC" "$D/CONTINUATION.md" >/dev/null 2>&1; rc=$?
check "Written alias: exit 0"                   "$rc" "0"
check "Written alias: revision 6 -> 7"          "$(read_row "$D/CONTINUATION.md" Revision)" "7"
wnew="$(read_row "$D/CONTINUATION.md" Written)"
ts_is_minute_utc_recent "$wnew" && ok "Written alias: kept its 'YYYY-MM-DD HH:MM UTC' style" \
                                || bad "Written alias: kept its 'YYYY-MM-DD HH:MM UTC' style (got [$wnew])"
check "Written alias: label not converted to 'Last modified'" \
      "$(grep -c '^| Written |' "$D/CONTINUATION.md")" "1"
written_doc 7 "$wnew" "$W/expect-written.md"
cmp -s "$W/expect-written.md" "$D/CONTINUATION.md" && ok "Written alias: every other byte unchanged" \
                                                   || bad "Written alias: every other byte unchanged"

# ---------------------------------------------------------------------------------------------
# 4. trailing annotation preserved verbatim (measured: four real documents annotate the value)
# ---------------------------------------------------------------------------------------------
printf '# Tail\n\n| Field | Value |\n|---|---|\n| Revision | 2 |\n| Last modified | 2026-11-18 (revision 2: source of the waiver terms quoted accurately) |\n' >"$D/tail.md"
bash "$SRC" "$D/tail.md" >/dev/null 2>&1
check "trailing annotation: date replaced, annotation kept verbatim" \
      "$(read_row "$D/tail.md" 'Last modified' | sed -E 's/^[0-9]{4}-[0-9]{2}-[0-9]{2} //')" \
      "(revision 2: source of the waiver terms quoted accurately)"
check "trailing annotation: revision bumped"    "$(read_row "$D/tail.md" Revision)" "3"

# ---------------------------------------------------------------------------------------------
# 5. date-only shape stays date-only
# ---------------------------------------------------------------------------------------------
printf '# DateOnly\n\n| Field | Value |\n|---|---|\n| Revision | 3 |\n| Last modified | 2026-11-25 |\n' >"$D/dateonly.md"
bash "$SRC" "$D/dateonly.md" >/dev/null 2>&1
check "date-only shape: kept date-only"         "$(read_row "$D/dateonly.md" 'Last modified' | grep -cE '^[0-9]{4}-[0-9]{2}-[0-9]{2}$')" "1"
check "date-only shape: revision bumped"        "$(read_row "$D/dateonly.md" Revision)" "4"

# ---------------------------------------------------------------------------------------------
# 6. a file whose last line has no newline keeps that shape (no silent trailing-newline add)
# ---------------------------------------------------------------------------------------------
printf '# Nonl\n\n**Revision:** 5\n**Last modified:** 2026-12-03T19:00:00Z\n\nlast line no newline' >"$D/nonl.md"
bytes_before="$(wc -c <"$D/nonl.md")"
bash "$SRC" "$D/nonl.md" >/dev/null 2>&1
check "no final newline: still no final newline" "$(tail -c 1 "$D/nonl.md")" "e"
# Both values are the same length before and after (rev 5 and 6 are both single digits; both
# timestamps are 20 characters), so the file size is UNCHANGED — which also proves no trailing
# newline was appended. Had one been added the size would have grown by 1.
check "no final newline: byte count unchanged (no newline appended, values same width)" \
      "$(( $(wc -c <"$D/nonl.md") - bytes_before ))" "0"
check "no final newline: revision bumped"       "$(read_bold_rev "$D/nonl.md")" "6"

# ---------------------------------------------------------------------------------------------
# 7. out-of-scope refusal for each class — refused BY NAME, file untouched, exit 1
# ---------------------------------------------------------------------------------------------
mkdir -p "$D/sub"
printf '# CLAUDE\n\n**Revision:** 2\n**Last modified:** 2026-12-03T19:00:00Z\n' >"$W/CLAUDE.md"
printf '# README\n\n**Revision:** 2\n**Last modified:** 2026-12-03T19:00:00Z\n' >"$W/README.md"
printf '# AGENTS\n\n**Revision:** 2\n**Last modified:** 2026-12-03T19:00:00Z\n' >"$D/AGENTS.md"
printf 'MIT License\n' >"$W/LICENSE"
printf '1.2.3\n' >"$W/VERSION"
printf '<p>**Revision:** 2</p>\n' >"$D/sub/page.html"
printf '%%PDF-1.4\n' >"$D/sub/page.pdf"
printf '#!/bin/sh\n# **Revision:** 2\n' >"$D/sub/tool.sh"
for f in "$W/CLAUDE.md" "$W/README.md" "$D/AGENTS.md" "$W/LICENSE" "$W/VERSION" "$D/sub/page.html" "$D/sub/page.pdf" "$D/sub/tool.sh"; do
    h_before="$(sha "$f")"
    msg="$(bash "$SRC" "$f" 2>&1)"; rc=$?
    base="$(basename "$f")"
    check "out-of-scope REFUSED: ${base} exits 1"                 "$rc" "1"
    check "out-of-scope REFUSED: ${base} names §11.4.44"          "$(printf '%s' "$msg" | grep -c 'REFUSE')" "1"
    check "out-of-scope REFUSED: ${base} names the rule text"     "$(printf '%s' "$msg" | grep -c '11.4.44')" "1"
    check "out-of-scope REFUSED: ${base} left untouched"          "$(sha "$f")" "$h_before"
done

# 7b. §11.4.201(1) false-positive guard: a README.md *under docs/* is a work document, not
#     "standard metadata" (measured 2026-12-03: 47 such documents already carry a real header),
#     so it MUST be bumped, not refused. The agent-instruction names stay refused at every layer.
mkdir -p "$D/research/round1"
bold_doc 4 2026-12-03T19:00:00Z "$D/research/round1/README.md"
bash "$SRC" "$D/research/round1/README.md" >/dev/null 2>&1; rc=$?
check "nested docs/README.md with a header is BUMPED, not refused (§11.4.201(1))" "$rc" "0"
check "nested docs/README.md: revision advanced"          "$(read_bold_rev "$D/research/round1/README.md")" "5"
printf '# Nested agents\n\n**Revision:** 2\n**Last modified:** 2026-12-03T19:00:00Z\n' >"$D/research/round1/AGENTS.md"
bash "$SRC" "$D/research/round1/AGENTS.md" >/dev/null 2>&1; rc=$?
check "nested AGENTS.md still refused (canon: every layer)" "$rc" "1"
check "nested AGENTS.md untouched"                        "$(read_bold_rev "$D/research/round1/AGENTS.md")" "2"
printf '# Nested README with no header\n\nBody only.\n' >"$D/research/round1/noheader-README.md"
bash "$SRC" "$D/research/round1/noheader-README.md" >/dev/null 2>&1; rc=$?
check "a docs/ Markdown with no header fails closed (never refused-as-metadata, never created)" "$rc" "1"
check "  ... and no header was created"                    "$(grep -c 'Revision' "$D/research/round1/noheader-README.md")" "0"

# ---------------------------------------------------------------------------------------------
# 8. fail-closed refusals: no header, Revision without a last-modified row, bad values,
#    missing path, unreadable file — every one leaves the file untouched and creates no header
# ---------------------------------------------------------------------------------------------
printf '# No header\n\nJust body text with nothing to parse.\n' >"$D/noheader.md"
h_before="$(sha "$D/noheader.md")"
msg="$(bash "$SRC" "$D/noheader.md" 2>&1)"; rc=$?
check "no header: exit 1"                        "$rc" "1"
check "no header: file untouched"                "$(sha "$D/noheader.md")" "$h_before"
check "no header: NO header was created"         "$(grep -c 'Revision' "$D/noheader.md")" "0"
check "no header: says it never creates a header" "$(printf '%s' "$msg" | grep -c 'never creates a header')" "1"

printf '# Created-only\n\n| Field | Value |\n|---|---|\n| Revision | 1 |\n| Created | 2026-11-15 |\n' >"$D/created.md"
h_before="$(sha "$D/created.md")"
msg="$(bash "$SRC" "$D/created.md" 2>&1)"; rc=$?
check "Revision without last-modified: exit 1"   "$rc" "1"
check "Revision without last-modified: untouched" "$(sha "$D/created.md")" "$h_before"
check "Revision without last-modified: names the missing field" "$(printf '%s' "$msg" | grep -c "no 'Last modified'")" "1"
check "Revision without last-modified: 'Created' not bumped"    "$(read_row "$D/created.md" Created)" "2026-11-15"

printf '# Zero\n\n**Revision:** 0\n**Last modified:** 2026-12-03T19:00:00Z\n' >"$D/zero.md"
bash "$SRC" "$D/zero.md" >/dev/null 2>&1; rc=$?
check "revision 0 refused (not a positive integer)" "$rc" "1"
check "revision 0: untouched"                    "$(read_bold_rev "$D/zero.md")" "0"

printf '# Bad rev\n\n**Revision:** two\n**Last modified:** 2026-12-03T19:00:00Z\n' >"$D/badrev.md"
bash "$SRC" "$D/badrev.md" >/dev/null 2>&1; rc=$?
check "non-numeric revision refused"             "$rc" "1"
check "non-numeric revision: untouched"          "$(read_bold_rev "$D/badrev.md")" "two"

printf '# Bad ts\n\n**Revision:** 2\n**Last modified:** soon\n' >"$D/badts.md"
bash "$SRC" "$D/badts.md" >/dev/null 2>&1; rc=$?
check "unparseable last-modified refused"        "$rc" "1"
check "unparseable last-modified: untouched"     "$(read_bold_ts "$D/badts.md")" "soon"

bash "$SRC" "$D/does-not-exist.md" >/dev/null 2>&1; rc=$?
check "absent path refused"                      "$rc" "1"
bash "$SRC" "$D" >/dev/null 2>&1; rc=$?
check "directory refused"                        "$rc" "1"

if [ "$(id -u)" = "0" ]; then
    printf 'SKIP unreadable-file check (running as root, mode bits do not deny)\n'
else
    printf '# Unreadable\n\n**Revision:** 3\n**Last modified:** 2026-12-03T19:00:00Z\n' >"$D/unreadable.md"
    h_before="$(sha "$D/unreadable.md")"
    chmod 000 "$D/unreadable.md"
    bash "$SRC" "$D/unreadable.md" >/dev/null 2>&1; rc=$?
    chmod 640 "$D/unreadable.md"
    check "unreadable file refused"              "$rc" "1"
    check "unreadable file untouched"            "$(sha "$D/unreadable.md")" "$h_before"
fi

# ---------------------------------------------------------------------------------------------
# 9. per-file semantics: one in-scope + one out-of-scope in ONE invocation
#    -> the in-scope file IS bumped, the run still exits 1
# ---------------------------------------------------------------------------------------------
bold_doc 1 2026-12-03T19:00:00Z "$D/mixed.md"
bash "$SRC" "$D/mixed.md" "$W/README.md" >/dev/null 2>&1; rc=$?
check "mixed batch: exit 1 (a refusal is never silent)" "$rc" "1"
check "mixed batch: the in-scope file was still bumped" "$(read_bold_rev "$D/mixed.md")" "2"

# ---------------------------------------------------------------------------------------------
# 10. repeated invocation
#     (a) --force: N calls => revision + N (the caller who wants N bumps asks for them)
#     (b) default: a second call inside the canon's window is a NOOP, exit 0, not a corrupt file
# ---------------------------------------------------------------------------------------------
bold_doc 10 2026-12-03T19:00:00Z "$D/repeat.md"
bash "$SRC" --force "$D/repeat.md" >/dev/null 2>&1
check "repeat --force #1: 10 -> 11"              "$(read_bold_rev "$D/repeat.md")" "11"
bash "$SRC" --force "$D/repeat.md" >/dev/null 2>&1
check "repeat --force #2: 11 -> 12"              "$(read_bold_rev "$D/repeat.md")" "12"
check "repeat --force: exactly one Revision line" "$(grep -c '^\*\*Revision:\*\*' "$D/repeat.md")" "1"
check "repeat --force: exactly one Last-modified line" "$(grep -c '^\*\*Last modified:\*\*' "$D/repeat.md")" "1"
bold_doc 12 "$(read_bold_ts "$D/repeat.md")" "$W/expect-repeat.md"
cmp -s "$W/expect-repeat.md" "$D/repeat.md" && ok "repeat --force: file is still well formed" \
                                           || bad "repeat --force: file is still well formed"

bold_doc 20 2026-12-03T19:00:00Z "$D/window.md"
bash "$SRC" --force "$D/window.md" >/dev/null 2>&1          # revision 21, timestamp = now
h_after_first="$(sha "$D/window.md")"
out="$(bash "$SRC" --window 3600 "$D/window.md" 2>&1)"; rc=$?
check "window: second call exits 0 (NOOP is not a failure)" "$rc" "0"
check "window: second call did not bump"         "$(read_bold_rev "$D/window.md")" "21"
check "window: second call wrote nothing"        "$(sha "$D/window.md")" "$h_after_first"
check "window: reports NOOP"                     "$(printf '%s' "$out" | grep -c 'NOOP')" "1"

# ---------------------------------------------------------------------------------------------
# 11. --dry-run parses and reports but writes nothing
# ---------------------------------------------------------------------------------------------
bold_doc 3 2026-12-03T19:00:00Z "$D/dry.md"
h_before="$(sha "$D/dry.md")"
out="$(bash "$SRC" --dry-run "$D/dry.md" 2>&1)"; rc=$?
check "dry-run: exit 0"                          "$rc" "0"
check "dry-run: file untouched"                  "$(sha "$D/dry.md")" "$h_before"
check "dry-run: reports the would-be revision"   "$(printf '%s' "$out" | grep -c '3 -> 4')" "1"

# ---------------------------------------------------------------------------------------------
# 12. a header-shaped line quoted in the BODY (past the 40-line window) is not the header
# ---------------------------------------------------------------------------------------------
{
    printf '# Prose\n\n**Revision:** 4\n**Last modified:** 2026-12-03T19:00:00Z\n'
    for i in $(seq 1 60); do printf 'prose line %s\n' "$i"; done
    printf '\nQuoting the form:\n\n**Revision:** 99\n**Last modified:** 1999-01-01T00:00:00Z\n'
} >"$D/prose.md"
bash "$SRC" --force "$D/prose.md" >/dev/null 2>&1; rc=$?
check "prose citation: exit 0"                   "$rc" "0"
check "prose citation: real header bumped 4 -> 5" "$(sed -n '3p' "$D/prose.md" | sed 's/^\*\*Revision:\*\* //')" "5"
check "prose citation: the quoted line is untouched" "$(grep -c '^\*\*Revision:\*\* 99$' "$D/prose.md")" "1"

# ---------------------------------------------------------------------------------------------
# 13. usage errors exit 2 and touch nothing
# ---------------------------------------------------------------------------------------------
bash "$SRC" >/dev/null 2>&1;                     check "no arguments: exit 2"       "$?" "2"
bash "$SRC" --nope "$D/bold.md" >/dev/null 2>&1; check "unknown flag: exit 2"       "$?" "2"
bash "$SRC" --window abc "$D/bold.md" >/dev/null 2>&1; check "bad --window: exit 2" "$?" "2"
bash "$SRC" --help >/dev/null 2>&1;              check "--help: exit 0"             "$?" "0"

# ---------------------------------------------------------------------------------------------
# 14. the literal §11.4.44 path is a working forwarder, byte-identical in effect
# ---------------------------------------------------------------------------------------------
bold_doc 30 2026-12-03T19:00:00Z "$D/fwd-a.md"
bold_doc 30 2026-12-03T19:00:00Z "$D/fwd-b.md"
bash "$SRC" --force "$D/fwd-a.md" >/dev/null 2>&1; impl_rc=$?
bash "$FWD" --force "$D/fwd-b.md" >/dev/null 2>&1; fwd_rc=$?
check "forwarder: same exit status as the implementation" "${impl_rc}/${fwd_rc}" "0/0"
check "forwarder: same revision as the implementation" "$(read_bold_rev "$D/fwd-b.md")" "$(read_bold_rev "$D/fwd-a.md")"
bash "$FWD" --nope >/dev/null 2>&1
check "forwarder: refuses usage errors like the implementation" "$?" "2"

# ---------------------------------------------------------------------------------------------
# 15. paired mutations (§1.1) — the checks above must be load-bearing, not decorative
# ---------------------------------------------------------------------------------------------
MUTD_A="$W/mut-a"; mkdir -p "$MUTD_A/scripts/testing"
cp "$SRC" "$MUTD_A/scripts/testing/doc_revision_bump.sh"
cp "$(dirname -- "$SRC")/pi_frontmatter.py" "$MUTD_A/scripts/testing/pi_frontmatter.py"   # the bump's byte writer
MUT_A="$MUTD_A/scripts/testing/doc_revision_bump.sh"
MUTD_B="$W/mut-b"; mkdir -p "$MUTD_B/scripts/testing"
cp "$SRC" "$MUTD_B/scripts/testing/doc_revision_bump.sh"
cp "$(dirname -- "$SRC")/pi_frontmatter.py" "$MUTD_B/scripts/testing/pi_frontmatter.py"   # the bump's byte writer
MUT_B="$MUTD_B/scripts/testing/doc_revision_bump.sh"
MUT="$MUT_A"   # the mutation helper below is pointed at each copy in turn

# Mutation A: the increment is broken so the script writes back the SAME number.
mutA_rc=0
python3 - "$MUT" <<'PY' || mutA_rc=$?
import sys
p = sys.argv[1]
src = open(p).read()
old = "local new_rev=$((rev_val + 1))"
if old not in src:
    sys.exit(9)                       # fail closed: an unapplied mutation must never read as a kill
open(p, "w").write(src.replace(old, "local new_rev=$((rev_val + 0))"))
PY
check "mutation A (increment broken) applied"    "$mutA_rc" "0"
bold_doc 7 2026-12-03T19:00:00Z "$D/mut-a.md"
bash "$MUT" --force "$D/mut-a.md" >/dev/null 2>&1
check "mutation A killed: revision did NOT advance -> the bump check above is load-bearing" \
      "$(read_bold_rev "$D/mut-a.md")" "7"

# Mutation B: the out-of-scope classifier stops recognising README.md (its own clean copy).
mutB_rc=0
MUT="$MUT_B"
python3 - "$MUT" <<'PY' || mutB_rc=$?
import sys
p = sys.argv[1]
src = open(p).read()
old = "readme.md|license|licence|notice|version|owners|contributing.md)"
if old not in src:
    sys.exit(9)
# Drop README from the metadata class only; every other name stays, so the mutant is narrow.
open(p, "w").write(src.replace(old, "license|licence|notice|version|owners|contributing.md)", 1))
PY
check "mutation B (README scope check removed) applied" "$mutB_rc" "0"
mk_readme() { printf '# README\n\n**Revision:** 2\n**Last modified:** 2026-12-03T19:00:00Z\n' >"$1"; }

# The real script refuses this file; the mutant bumps it. If the two behaved identically the
# section-7 refusal checks would be decorative and this mutation test would not be killed.
# Each fixture lives its own directory because the refusal is keyed on the BASENAME and on
# whether the path sits under a docs/ tree (a README under docs/ is a work document).
mkdir -p "$W/scope-real" "$W/scope-mut"
mk_readme "$W/scope-real/README.md"
bash "$SRC" "$W/scope-real/README.md" >/dev/null 2>&1; real_rc=$?
mk_readme "$W/scope-mut/README.md"
bash "$MUT" "$W/scope-mut/README.md" >/dev/null 2>&1; mut_rc=$?
check "mutation B killed: real script refuses (exit 1), mutant accepts (exit 0)" "${real_rc}/${mut_rc}" "1/0"
check "mutation B killed: the mutant really bumped the README" "$(read_bold_rev "$W/scope-mut/README.md")" "3"
check "mutation B killed: the real script left it untouched" "$(read_bold_rev "$W/scope-real/README.md")" "2"

# Restore an unmutated copy and prove the checks pass again (the kill was the mutation).
MUT="$W/mut-restored"; mkdir -p "$MUT/scripts/testing"
cp "$SRC" "$MUT/scripts/testing/doc_revision_bump.sh"
cp "$(dirname -- "$SRC")/pi_frontmatter.py" "$MUT/scripts/testing/pi_frontmatter.py"   # the bump's byte writer
MUT="$MUT/scripts/testing/doc_revision_bump.sh"
bold_doc 7 2026-12-03T19:00:00Z "$D/mut-c.md"
bash "$MUT" --force "$D/mut-c.md" >/dev/null 2>&1
check "restored script bumps again (proves the kill was the mutation, not the fixture)" \
      "$(read_bold_rev "$D/mut-c.md")" "8"

# --- README doc-link row refresh (CON-PENDING-V74-README-CONTINUATION-ROW-STALE) ------------------
# Root cause of the stale README row: the doc-link generator ran only from sync_issues_docs.sh, so a
# direct bump of docs/CONTINUATION.md left the README row at the old revision. The bump now refreshes
# the row in the SAME repository when it bumped a document that lives there.
RR="$W/rr"; mkdir -p "$RR/scripts/testing" "$RR/docs"
cp "$SRC" "$RR/scripts/testing/doc_revision_bump.sh"
cp "$(dirname -- "$SRC")/pi_frontmatter.py" "$RR/scripts/testing/pi_frontmatter.py"
cp "$(dirname -- "$SRC")/update_readme_doc_links.sh" "$RR/scripts/testing/update_readme_doc_links.sh"
printf '# Doc\n\n| Field | Value |\n| --- | --- |\n| Revision | 5 |\n| Last modified | 2026-12-03T19:00:00Z |\n\nBody.\n' >"$RR/docs/CONTINUATION.md"
printf '# Readme\n\n## Tracked-Items + Status Documents\n\n<!-- doc-link-section:begin -->\nold\n<!-- doc-link-section:end -->\n' >"$RR/README.md"
bash "$RR/scripts/testing/update_readme_doc_links.sh" --quiet >/dev/null 2>&1
check "README row starts at the document revision" "$(grep -c '| CONTINUATION | 2026-12-03T19:00:00Z | 5 |' "$RR/README.md")" "1"
bash "$RR/scripts/testing/doc_revision_bump.sh" --force "$RR/docs/CONTINUATION.md" >/dev/null 2>&1
check "bumping the document refreshes its README row to revision 6" "$(grep -c '| CONTINUATION | .* | 6 |' "$RR/README.md")" "1"
stale_row() { sed -i 's/| CONTINUATION | [^|]* | [0-9]* |/| CONTINUATION | x | 1 |/' "$RR/README.md"; }
# The row is made STALE before each "must not refresh" check, so a mutant that refreshes anyway is visible.
stale_row; cp "$RR/README.md" "$RR/README.before"
bash "$RR/scripts/testing/doc_revision_bump.sh" --dry-run --force "$RR/docs/CONTINUATION.md" >/dev/null 2>&1
check "dry-run leaves a STALE README untouched" "$(cmp -s "$RR/README.md" "$RR/README.before" && echo same || echo changed)" "same"
# A document OUTSIDE the script's own repository never touches that repository's README.
stale_row; cp "$RR/README.md" "$RR/README.before"
bold_doc 3 2026-12-03T19:00:00Z "$W/outside.md"
bash "$RR/scripts/testing/doc_revision_bump.sh" --force "$W/outside.md" >/dev/null 2>&1
check "a document outside the repository does not rewrite a STALE README" "$(cmp -s "$RR/README.md" "$RR/README.before" && echo same || echo changed)" "same"
# A no-op bump (nothing written) does not refresh either.
stale_row; cp "$RR/README.md" "$RR/README.before"
bash "$RR/scripts/testing/doc_revision_bump.sh" "$RR/docs/CONTINUATION.md" >/dev/null 2>&1
check "a no-op bump (no write) leaves a STALE README untouched" "$(cmp -s "$RR/README.md" "$RR/README.before" && echo same || echo changed)" "same"
# Generator failure must surface: a failing generator makes the bump exit non-zero and say so.
printf '#!/usr/bin/env bash\nexit 1\n' >"$RR/scripts/testing/update_readme_doc_links.sh"
out="$(bash "$RR/scripts/testing/doc_revision_bump.sh" --force "$RR/docs/CONTINUATION.md" 2>&1)"; rc=$?
check "generator failure makes the bump exit non-zero" "$([ "$rc" -ne 0 ] && echo nonzero || echo zero)" "nonzero"
check "generator failure is reported as a WARN" "$(printf '%s' "$out" | grep -c 'WARN: README doc-link refresh failed')" "1"
cp "$(dirname -- "$SRC")/update_readme_doc_links.sh" "$RR/scripts/testing/update_readme_doc_links.sh"

# ---------------------------------------------------------------------------------------------
printf '\ntotal: PASS=%d FAIL=%d\n' "$pass" "$fail"
if [ "$fail" -eq 0 ]; then printf 'RESULT: PASS\n'; exit 0; else printf 'RESULT: FAIL\n'; exit 1; fi
