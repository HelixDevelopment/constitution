#!/usr/bin/env bash
# cm_workable_items_db_tracked_mutation_test.sh — paired §1.1 meta-test for
# cm_workable_items_db_tracked.sh (CM-WORKABLE-ITEMS-DB-TRACKED, §11.4.95).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.95 states this gate's paired mutation verbatim: "adds the DB to
# `.gitignore` → gate FAILs". This harness proves that, and the two other ways
# the tracked-DB property can be broken, against REAL scratch git repositories —
# no doubles, a real index and real ignore rules (§11.4.289).
#
# Cases (golden):
#   G1 DB committed, no ignore rule                       -> exit 0
#   G2 DB present on disk but dropped from the index      -> exit 1
#   G3 DB still tracked AND matched by a .gitignore rule   -> exit 1
#   G4 no DB on disk                                      -> exit 3 (SKIP)
#   G5 root is not a git work tree                        -> exit 2 (BLIND)
#
# G3 is the case that makes `--no-index` load-bearing: `git check-ignore`
# without it declines to report a TRACKED path as ignored, so a default-mode
# instrument would PASS the very tree §11.4.95's mutation describes.
#
# Paired mutations (one-place mutant copies of the gate):
#   GM0 identity control            -> every case passes unchanged
#   GM1 index check disabled        -> G2 must be caught
#   GM2 ignore check disabled       -> G3 must be caught
#   GM3 absent-DB branch returns 0  -> G4 must be caught (absent is a SKIP, never a PASS)
#   GM4 --no-index dropped          -> G3 must be caught (the instrument regression)
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_workable_items_db_tracked_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   CM_WIDB_TRACKED_GATE_UNDER_TEST  optional gate-path override (mutants only).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `PASS:` / `FAIL:` lines, then `SUMMARY pass=N fail=M`.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   A private `mktemp -d` holding scratch git repositories (removed on exit).
#   The real repository is never modified (§11.4.84).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, git, python3, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.95, §11.4.93, §11.4.201(1)/(7)(b)/(7)(c), §11.4.289,
#   §11.4.18 (guide: docs/scripts/cm_workable_items_db_tracked.md).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or a mutation
#   failed · 2 environment error (git/python3 missing).
#
# Classification: universal (§11.4.17).

set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_WIDB_TRACKED_GATE_UNDER_TEST:-$HERE/cm_workable_items_db_tracked.sh}"
for dep in git python3; do
    command -v "$dep" >/dev/null 2>&1 || { echo "BLIND: '$dep' is required" >&2; exit 2; }
done
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_widb_tracked_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=mut GIT_AUTHOR_EMAIL=mut@example.invalid
export GIT_COMMITTER_NAME=mut GIT_COMMITTER_EMAIL=mut@example.invalid
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

G() { git -c core.hooksPath=/dev/null -C "$1" "${@:2}"; }

# fixture <dir> <mode>
fixture() {
    local d="$1" mode="$2"
    mkdir -p "$d"
    case "$mode" in
        not-a-repo)
            mkdir -p "$d/docs"; printf 'x\n' > "$d/docs/workable_items.db"
            ;;
        no-db)
            G "$d" init -q -b main . || return 1
            mkdir -p "$d/docs"; printf 'seed\n' > "$d/README.md"
            G "$d" add -A && G "$d" commit -q -m init
            ;;
        *)
            G "$d" init -q -b main . || return 1
            mkdir -p "$d/docs"
            printf 'x\n' > "$d/docs/workable_items.db"
            printf 'seed\n' > "$d/README.md"
            G "$d" add -A && G "$d" commit -q -m init
            case "$mode" in
                tracked) : ;;
                untracked) G "$d" rm -q --cached -- docs/workable_items.db >/dev/null ;;
                ignored) printf 'docs/workable_items.db\n' >> "$d/.gitignore" ;;
                *) echo "BLIND: unknown fixture mode $mode" >&2; exit 2 ;;
            esac
            ;;
    esac
}

expect() { # expect <case-id> <expected-rc> <fixture-mode> <gate>
    local id="$1" want="$2" mode="$3" gate="$4" d out rc
    d="$TMP/case_${id}_$(basename "$gate" .sh)"
    fixture "$d" "$mode" || { bad "${id}: fixture setup failed"; return; }
    out="$(bash "$gate" --root "$d" --quiet 2>&1)"; rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "${id} -> exit ${rc} as expected"
    else
        bad "${id} -> exit ${rc}, expected ${want} | out=[$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-160)]"
    fi
}

run_cases() {
    expect G1 0 tracked    "$1"
    expect G2 1 untracked  "$1"
    expect G3 1 ignored    "$1"
    expect G4 3 no-db      "$1"
    expect G5 2 not-a-repo "$1"
}

echo "== the real gate =="
run_cases "$GATE"

echo "== paired mutations =="
mutate() { # mutate <name> <old> <new>
    local name="$1" old="$2" new="$3" m
    m="$TMP/mut_${name}.sh"
    if ! python3 - "$GATE" "$m" "$old" "$new" <<'PY'
import sys
src, dst, old, new = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
n = t.count(old)
if n != 1:
    sys.stderr.write("target occurs %d times (need exactly 1)\n" % n)
    sys.exit(2)
open(dst, "w", encoding="utf-8").write(t.replace(old, new))
PY
    then
        bad "mutation ${name} could not be applied"; return
    fi
    chmod +x "$m"
    local p0=$PASS f0=$FAIL
    run_cases "$m" > "$TMP/mut_${name}.out" 2>&1
    PASS=$p0; FAIL=$f0
    local mf
    mf="$(grep -c '^FAIL' "$TMP/mut_${name}.out" || true)"
    if [ "$name" = GM0_identity ]; then
        if [ "${mf:-0}" -eq 0 ]; then ok "GM0 identity control: an unmodified copy passes every case"
        else bad "GM0 identity control failed a case ($(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-140))"; fi
    elif [ "${mf:-0}" -gt 0 ]; then
        ok "MUTATION ${name} caught — ${mf} case(s) FAIL, first: $(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-140)"
    else
        bad "MUTATION ${name} SURVIVED — the check it disables is decorative"
    fi
}

mutate GM0_identity 'set -uo pipefail' 'set -uo pipefail'
mutate GM1_index_check_disabled \
    'if G ls-files --error-unmatch -- "$DB" >/dev/null 2>&1; then' \
    'if true; then'
mutate GM2_ignore_check_disabled \
    '    0) fail "C4 an ignore rule excludes ${DB} — §11.4.95 forbids it, and the anchor'"'"'s paired mutation is exactly this tree" ;;' \
    '    0) : "C4 disabled by the mutation harness" ;;'
mutate GM3_absent_db_passes \
    '    exit 3' \
    '    exit 0'
mutate GM4_no_index_dropped \
    'G check-ignore -q --no-index -- "$DB" >/dev/null 2>&1' \
    'G check-ignore -q -- "$DB" >/dev/null 2>&1'

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
exit 1
