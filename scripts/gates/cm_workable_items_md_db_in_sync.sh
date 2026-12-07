#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_workable_items_md_db_in_sync.sh — CM-WORKABLE-ITEMS-MD-DB-IN-SYNC gate
# (§11.4.93 / §11.4.95 single-source-of-truth, the DB↔rendered-document arm of the
# §11.4.106 docs chain).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.93 makes the workable-items SQLite store the SINGLE SOURCE OF TRUTH and every
# tracker document a RENDERING of it; §11.4.95 makes the authoritative-registry rule
# explicit ("authoritative => tracked, NOT a build artefact, IS authoritative source
# data"). This gate asserts the consequence nobody was measuring: every item in the
# SSoT has its own rendered placement in the document that is supposed to carry it, so
# the document and the database cannot silently disagree. Until now the name sat in the
# §11.4.227 named-gate ledger as the registered deferral OWED-GATE-192 and in no
# executable seam.
#
# ── Why an identity join, not a count (D43 / §11.4.201(8)) ───────────────────
# A count comparison ("issues.md has N headings, the DB has N items") is satisfied by a
# render that emits the wrong items — it moves with the definition of done only by
# coincidence. This gate joins on the ITEM IDENTITY (the stable `atm_id`, §11.4.54's
# per-project key), so a document missing item X and carrying a duplicate of item Y is a
# defect no matter how the totals look.
#
# ── What it FAILs on (exit 1) ────────────────────────────────────────────────
# An identity present in the SSoT and absent from its rendered document, or present in a
# rendered document and absent from the SSoT — printed as `NEW-DEBT: <class> <id>`:
#   OPEN-MISSING    a NON-TERMINAL item with no `## …<id>` heading in the issues document
#   CLOSED-MISSING  a TERMINAL item with no `## …<id>` heading in the closed document
# A GHOST class (a heading whose id the SSoT does not carry) is NOT implemented, and the
# reason is measured rather than assumed: this project still carries legacy `ATM-` ids
# beside its `CK`/`CON-` ids (§11.4.288 extension — the ticket key is per-project DATA), so
# an id with no row is a legacy alias whose mapping belongs to §11.4.146(D3), not drift.
# Reporting it here would manufacture debt out of an alias table (§11.4.201(1)).
#
# ── The ratchet (§11.4.135 / §11.4.224(E)) — pre-existing debt, monotone-decreasing ──
# This repository carries pre-existing drift, MEASURED 2026-12-08: 17 OPEN-MISSING and
# 19 CLOSED-MISSING identities. Landing a strict gate over that would produce an
# always-red check whose only effect is to teach operators to bypass it (§11.4.201(1)),
# so the sanctioned pattern applies: a CHECKED-IN baseline (`--baseline`, default
# docs/findings/md_db_sync_ratchet.tsv) lists the identities that were already in debt.
#   * an identity in the baseline and still in debt  -> disclosed, PASS may still hold
#   * an identity in debt and NOT in the baseline    -> NEW DEBT, FAIL (the disease cannot grow)
#   * a baseline identity that no longer reproduces  -> printed as PRUNABLE (the baseline
#     is only ever allowed to SHRINK; `--print-baseline` emits the current census so a
#     repair is captured by re-generating it)
# `--strict` ignores the baseline entirely and reports every identity as debt.
#
# ── What it reports BLIND (exit 2) on, and why that is not a FAIL ────────────
#   USAGE        bad argument, unmeasurable --root, missing sqlite3, an explicitly
#                named --db that does not exist
#   UNVERIFIED   the database cannot be read, the schema is not the declared one, a
#                rendered document is unreadable, or the baseline is malformed
#   BLIND        ZERO items in the SSoT, or the control needle failed — an empty store
#                and a clean store MUST NOT look identical (§11.4.201(6))
#
# ── The control needle (§11.4.273, §11.4.201(6)-(7)) — BOTH polarities ───────
# Before ANY PASS the SAME detector runs over a scratch SQLite store + scratch documents
# built by this run, twice:
#   (a) one item rendered and one withheld -> the withheld id MUST be reported
#   (b) every item rendered                -> ZERO debt MUST be reported
# (a) alone is not enough: a detector that reports everything would pass it. Only the
# PAIR proves the join distinguishes present from absent, which is what makes the real
# tree's result a measurement rather than a blind instrument talking.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/gates/cm_workable_items_md_db_in_sync.sh
#   bash scripts/gates/cm_workable_items_md_db_in_sync.sh --root /path/to/project
#   bash scripts/gates/cm_workable_items_md_db_in_sync.sh --strict
#   bash scripts/gates/cm_workable_items_md_db_in_sync.sh --print-baseline
#   bash scripts/gates/cm_workable_items_md_db_in_sync.sh --db docs/other.db --issues docs/I.md
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   --root DIR        the tree to MEASURE (default: the tree that owns this gate)
#   --db PATH         the SSoT store (default: <root>/docs/workable_items.db)
#   --issues PATH     the open tracker document (default: <root>/docs/Issues.md)
#   --fixed PATH      the closed tracker document (default: <root>/docs/Fixed.md)
#   --baseline PATH   the ratchet baseline (default: <root>/docs/findings/md_db_sync_ratchet.tsv)
#   --strict          ignore the baseline; every identity in debt is a FAIL
#   --print-baseline  emit a baseline TSV for the CURRENT census and exit 0
#   --quiet           suppress the census line; FAIL and BLIND lines are never suppressed
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout: the measured tree, the census, `NEW-DEBT:` and `DISCLOSED:` lines, the needle
#   result, and a machine verdict line beginning with PASS / FAIL / BLIND / SKIP.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0  PASS   every SSoT item has its rendered placement, or the only identities in debt
#             are the disclosed baseline ones; needle proven in both polarities
#   1  FAIL   NEW debt beyond the baseline (or any debt under --strict); each id is named
#   2  BLIND  NOT compliance and NOT a pass (§11.4.201(6)); subclass USAGE/UNVERIFIED/BLIND
#   3  SKIP   neither tracker document exists, so nothing is rendered there (§11.4.3)
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   READ-ONLY with respect to the measured tree: the store is opened read-only and no
#   document is rewritten. Scratch space is one mktemp'd directory holding a throwaway
#   SQLite store and two documents, removed on every exit path (§11.4.287(C)(3)).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, sqlite3, awk, grep, sort, comm, mktemp. No network, no python3.
#
# ── Honest boundaries (§11.4.6) ─────────────────────────────────────────────
#   * It proves IDENTITY PLACEMENT, nothing else. It does not prove a rendered row's
#     Status/Type/ATM cells are correct (CM-ITEM-TYPE-TRACKING and the summary gates own
#     that), nor that the rendered prose matches the item body.
#   * TERMINAL STATE IS READ FROM THE STORE by prefix, exactly as §11.4.33 defines the
#     closed vocabulary (Fixed / Completed / Implemented / Obsolete). A store using a
#     different closure vocabulary declares it with --terminal-prefixes; without that,
#     such a store reads every item as open and the gate says so rather than guessing.
#   * The heading match is `^## ` + the id. A renderer that emits items at another level
#     would read as MISSING; that is a contract this gate states, not one it can infer.
#   * Reopened items live in the OPEN class (§11.4.34 keeps them in the open tracker).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.93 / §11.4.95 SSoT + authoritative-registry (the anchors)
#   §11.4.106 docs chain; §11.4.186 doc/DB cross-consistency
#   §11.4.54 stable item identity; §11.4.33 type-aware closure vocabulary
#   §11.4.135 ratchet precedent; §11.4.224(E) exclusion/ratchet fence
#   §11.4.227(A) a named gate must be implemented or carry a registered deferral
#   scripts/gates/cm_workable_items_md_db_in_sync_mutation_test.sh — the paired §1.1 test
#   docs/scripts/cm_workable_items_md_db_in_sync.md — the operator guide
set -uo pipefail

GATE="CM-WORKABLE-ITEMS-MD-DB-IN-SYNC"
ANCHOR="11.4.93"

blind()   { local sub="$1"; shift; echo "⚠ $GATE: BLIND (exit 2, $sub) — $*"; echo "BLIND $GATE $sub — $*"; exit 2; }
failed()  { echo "❌ $GATE: FAIL — $*"; echo "FAIL $GATE — $*"; exit 1; }
passed()  { echo "✅ $GATE: PASS — $*"; echo "PASS $GATE — $*"; exit 0; }
skipped() { echo "⏭ $GATE: SKIP (exit 3) — $*"; echo "SKIP $GATE — $*"; exit 3; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate_repo="$(cd "$here/../.." && pwd)"
root="$gate_repo"; root_given=0
db=""; issues=""; fixed=""; baseline=""
strict=0; print_baseline=0; quiet=0
terminal_prefixes="Fixed|Completed|Implemented|Obsolete"

while [ $# -gt 0 ]; do
    case "$1" in
        --root)       root="${2:-}"; root_given=1; shift 2 ;;
        --db)         db="${2:-}"; shift 2 ;;
        --issues)     issues="${2:-}"; shift 2 ;;
        --fixed)      fixed="${2:-}"; shift 2 ;;
        --baseline)   baseline="${2:-}"; shift 2 ;;
        --terminal-prefixes) terminal_prefixes="${2:-}"; shift 2 ;;
        --strict)     strict=1; shift ;;
        --print-baseline) print_baseline=1; shift ;;
        --quiet)      quiet=1; shift ;;
        -h|--help)
            awk 'NR>1 && /^#/ { sub(/^# ?/, ""); print; seen=1; next }
                 NR>1 && /^$/ { if (seen) exit; next }
                 NR>1 { exit }' "${BASH_SOURCE[0]}"
            exit 0 ;;
        *) blind USAGE "unknown argument '$1'; nothing was measured." ;;
    esac
done

[ -z "$root" ] || [ ! -d "$root" ] && blind USAGE "the tree to measure '$root' is not a directory; nothing was measured."
root="$(cd "$root" && pwd)" || blind USAGE "the tree to measure cannot be entered; nothing was measured."
[ -z "$db" ] && db="$root/docs/workable_items.db"
[ -z "$issues" ] && issues="$root/docs/Issues.md"
[ -z "$fixed" ] && fixed="$root/docs/Fixed.md"
[ -z "$baseline" ] && baseline="$root/docs/findings/md_db_sync_ratchet.tsv"
command -v sqlite3 >/dev/null 2>&1 || blind USAGE "sqlite3 is required to open the SSoT store; nothing was measured."

# When a baseline is being EMITTED, every diagnostic goes to stderr: a `--print-baseline`
# run redirects stdout straight into the checked-in TSV, so a stray echo would become a
# malformed baseline row (MEASURED 2026-12-08: the first --print-baseline attempt wrote
# three `CM-WORKABLE-ITEMS-...` prose lines into the baseline).
diag() { if [ "$print_baseline" -eq 1 ]; then echo "$@" >&2; else echo "$@"; fi; }
if [ "$root_given" -eq 1 ]; then
    diag "$GATE: measuring root=$root (selected by --root)"
else
    diag "$GATE: measuring root=$root (default: the tree that owns this gate)"
fi
diag "$GATE: SSoT store=$db ; open tracker=$issues ; closed tracker=$fixed ; baseline=$([ "$strict" -eq 1 ] && echo '(ignored: --strict)' || echo "$baseline")"

[ -f "$db" ] || blind UNVERIFIED "the SSoT store '$db' does not exist, so the declaration of what SHOULD be rendered is unreadable; nothing was measured."
[ -r "$db" ] || blind UNVERIFIED "the SSoT store '$db' is unreadable; nothing was measured."

# ── schema check: a store that is not the declared shape is not evidence ────
cols="$(sqlite3 "file:$db?mode=ro" "PRAGMA table_info(items);" 2>/dev/null | cut -d'|' -f2 | tr '\n' ' ')"
case "$cols" in
    *atm_id*status*) : ;;
    *) blind UNVERIFIED "the store '$db' has no items(atm_id, status) schema (columns seen: ${cols:-<none>}); it is not the declared SSoT shape, so no verdict is claimed." ;;
esac

has_doc() { [ -f "$1" ] && [ -r "$1" ]; }
if ! has_doc "$issues" && ! has_doc "$fixed"; then
    skipped "neither tracker document exists (issues=$issues, fixed=$fixed), so no rendering is owed in this tree; reason code feature_disabled_by_config."
fi
[ -f "$issues" ] && [ ! -r "$issues" ] && blind UNVERIFIED "the open tracker '$issues' is unreadable; its rendered set is UNCONFIRMED."
[ -f "$fixed" ]  && [ ! -r "$fixed" ]  && blind UNVERIFIED "the closed tracker '$fixed' is unreadable; its rendered set is UNCONFIRMED."

workdir="$(mktemp -d "${TMPDIR:-/tmp}/cmwidb.XXXXXX")" || blind USAGE "mktemp failed; nothing was measured."
trap 'rm -rf -- "${workdir:?}"' EXIT

# ── the ONE census function: given a store + two documents, print the debt identities.
#    Used for the measured tree AND for both needle polarities, so the needle exercises
#    exactly the code path that produces the verdict (§11.4.273).
census() { # <db> <issues-doc> <fixed-doc> <out-file>
    # MEASURED DEFECT, FIXED 2026-12-08: a naive `grep -oE '[A-Z][A-Z0-9]*-[0-9]+'` over the
    # document extracts SUFFIX FRAGMENTS — 'GITHUB-ISSUES-SYNC-1' yields 'SYNC-1' and
    # '…-N-1' yields 'N-1' — which then sorted out of order and made every `comm` complain
    # ('file 2 is not in sorted order') while silently corrupting the join. The extractor
    # below rejects a token whose PRECEDING character is '-' or alphanumeric, and the
    # comparison is DRIVEN BY THE DB IDENTITY SET so a fragment can never become debt.
    # GHOST detection is deliberately NOT implemented: this project still carries legacy
    # `ATM-` ids beside its `CON-` ids (§11.4.288 extension — the key is per-project DATA),
    # and an id with no DB row would be reported as drift when it is a legacy alias whose
    # mapping is §11.4.146(D3)'s job. The class is recorded as out of scope, not guessed.
    local sdb="$1" iss="$2" fix="$3" out="$4"
    # MEASURED DEFECT, FIXED 2026-12-08: `comm` reported 'file 2 is not in sorted order'
    # on every run because `sort` and `comm` were resolving collation differently for ids
    # such as 'N099-7' vs 'N-1'. Both sides are now sorted and compared under ONE locale,
    # LC_ALL=C, so the join is collation-independent (§11.4.50 determinism).
    local SORT="env LC_ALL=C sort -u" COMM="env LC_ALL=C comm"
    : > "$out"
    sqlite3 "file:$sdb?mode=ro" "select atm_id, status from items;" 2>/dev/null > "$workdir/pairs.tsv" \
        || return 4
    awk -F'|' -v pat="^($terminal_prefixes)" '$2 ~ pat {print $1}' "$workdir/pairs.tsv" | $SORT > "$workdir/closed.ids"
    awk -F'|' -v pat="^($terminal_prefixes)" '$2 !~ pat {print $1}' "$workdir/pairs.tsv" | $SORT > "$workdir/open.ids"
    : > "$workdir/iss.ids"; : > "$workdir/fix.ids"
    headings() { # <doc> — heading-borne ids, left-boundary-checked, one per line
        [ -n "$1" ] && [ -r "$1" ] || return 0
        awk '
            /^##[ \t]/ {
                line = $0
                while (match(line, /[A-Z][A-Z0-9]*-[0-9]+/)) {
                    tok = substr(line, RSTART, RLENGTH)
                    pre = (RSTART > 1) ? substr(line, RSTART - 1, 1) : ""
                    if (pre !~ /[-A-Za-z0-9]/) print tok
                    line = substr(line, RSTART + RLENGTH)
                }
            }' "$1" | $SORT
    }
    headings "$iss" > "$workdir/iss.ids"
    headings "$fix" > "$workdir/fix.ids"
    $COMM -23 "$workdir/open.ids"   "$workdir/iss.ids" | sed 's/^/OPEN-MISSING\t/'   >> "$out"
    $COMM -23 "$workdir/closed.ids" "$workdir/fix.ids" | sed 's/^/CLOSED-MISSING\t/' >> "$out"
    return 0
}

n_items="$(sqlite3 "file:$db?mode=ro" "select count(*) from items;" 2>/dev/null)"
case "$n_items" in
    ''|*[!0-9]*) blind UNVERIFIED "the store '$db' did not answer a row count; nothing was measured." ;;
esac

census "$db" "$issues" "$fixed" "$workdir/debt.tsv"
crc=$?
[ "$crc" -eq 4 ] && blind UNVERIFIED "the SSoT store '$db' could not be queried; nothing was measured."

# ── THE FALSE-NULL GUARD: an empty store is not a clean store ───────────────
if [ "$n_items" -eq 0 ]; then
    blind BLIND "the SSoT store '$db' holds ZERO items, so 'no drift' and 'nothing was ever declared' are indistinguishable; nothing is claimed (§11.4.201(6))."
fi

n_debt="$(wc -l < "$workdir/debt.tsv" | tr -d ' ')"
[ "$quiet" -eq 0 ] && diag "$GATE: census — $n_items item(s) in the SSoT, $n_debt identit(ies) in debt across the two rendered documents"

# ── --print-baseline: emit the current census as a baseline, then exit ──────
if [ "$print_baseline" -eq 1 ]; then
    echo "# md_db_sync_ratchet.tsv — §11.4.93/§11.4.95 DB↔rendered-document debt ratchet (MONOTONE-DECREASING)."
    echo "# Schema (parsed by scripts/gates/cm_workable_items_md_db_in_sync.sh):"
    echo "#   <class>\t<item-id>     one row per identity already in debt; NEW identities FAIL."
    echo "# Regenerate with --print-baseline after a repair: the baseline may only SHRINK."
    env LC_ALL=C sort -u "$workdir/debt.tsv"
    exit 0
fi

[ "$n_debt" -eq 0 ] && [ "$quiet" -eq 0 ] && echo "   every SSoT item has its rendered placement"

# ── the control needle, BOTH polarities (§11.4.273) ────────────────────────
needle_db="$workdir/needle.db"
sqlite3 "$needle_db" "create table items (atm_id text primary key, status text); insert into items values ('ND-001','Queued'),('ND-002','Queued'),('ND-003','Fixed (→ Fixed.md)');" 2>/dev/null \
    || blind USAGE "the needle store could not be created, so a PASS cannot be justified."
mkdir -p "$workdir/nd"
printf '## ND-001 — rendered\n' > "$workdir/nd/issues_a.md"
printf '## ND-003 — rendered\n' > "$workdir/nd/fixed_a.md"
census "$needle_db" "$workdir/nd/issues_a.md" "$workdir/nd/fixed_a.md" "$workdir/nd/debt_a.tsv"
nd_a_hit="$(awk -F'\t' '$1=="OPEN-MISSING" && $2=="ND-002"' "$workdir/nd/debt_a.tsv" | wc -l | tr -d ' ')"
nd_a_clean="$(awk -F'\t' '!($1=="OPEN-MISSING" && $2=="ND-002")' "$workdir/nd/debt_a.tsv" | wc -l | tr -d ' ')"
printf '## ND-001 — rendered\n## ND-002 — rendered\n' > "$workdir/nd/issues_b.md"
census "$needle_db" "$workdir/nd/issues_b.md" "$workdir/nd/fixed_a.md" "$workdir/nd/debt_b.tsv"
nd_b_hit="$(awk -F'\t' '$1=="OPEN-MISSING"' "$workdir/nd/debt_b.tsv" | wc -l | tr -d ' ')"
if [ "$nd_a_hit" -ne 1 ] || [ "$nd_a_clean" -ne 0 ]; then
    blind BLIND "the control needle FAILED polarity (a): a deliberately withheld item was reported ${nd_a_hit} time(s) and unrelated identities ${nd_a_clean} time(s); the join cannot see a planted miss, so its verdict on root=$root is a blind instrument talking (§11.4.273)."
fi
if [ "$nd_b_hit" -ne 0 ]; then
    blind BLIND "the control needle FAILED polarity (b): with every item rendered the detector still reported $nd_b_hit OPEN-MISSING identit(ies), so it reports debt unconditionally and its real-tree verdict means nothing."
fi
[ "$quiet" -eq 0 ] && echo "   needle: both polarities proven — a withheld item is reported, a fully rendered store reports nothing"

# ── the ratchet comparison (§11.4.135) ─────────────────────────────────────
if [ "$strict" -eq 1 ]; then
    if [ "$n_debt" -gt 0 ]; then
        head -20 "$workdir/debt.tsv" | sed 's/^/NEW-DEBT: /'
        [ "$n_debt" -gt 20 ] && echo "   ... and $((n_debt - 20)) more"
        failed "§$ANCHOR --strict: $n_debt identit(ies) in debt across root=$root. Re-render the tracker documents from the SSoT (never hand-edit a rendered document)."
    fi
    passed "§$ANCHOR --strict satisfied across root=$root — $n_items SSoT item(s), 0 in debt, both needle polarities proven."
fi

if [ ! -f "$baseline" ] || [ ! -r "$baseline" ]; then
    if [ "$n_debt" -gt 0 ]; then
        head -20 "$workdir/debt.tsv" | sed 's/^/NEW-DEBT: /'
        failed "§$ANCHOR: $n_debt identit(ies) in debt and no readable baseline at '$baseline' (declared by --baseline). A ratchet with no baseline is a strict gate; name the baseline or pass --strict explicitly."
    fi
    passed "§$ANCHOR satisfied across root=$root — $n_items SSoT item(s), 0 in debt, both needle polarities proven (no baseline was needed)."
fi

# baseline rows: `<class>\t<id>`; comments (#) and blanks inert
# MEASURED FALSE POSITIVE, FIXED 2026-12-08: a baseline holding ONLY comments (the
# legitimate "no debt declared" state) made `grep` exit 1 on "no matching line", which
# the `||` read as a PARSE FAILURE — so a clean project was reported BLIND. The filter's
# exit status is therefore not evidence; the parse check is `bad_rows` below, which
# measures the rows that actually FAILED the <class>TAB<id> shape.
env LC_ALL=C grep -vE '^[[:space:]]*(#|$)' "$baseline" 2>/dev/null | awk -F'\t' 'NF>=2 {print $1"\t"$2}' | env LC_ALL=C sort -u > "$workdir/base.tsv" || true
bad_rows="$(grep -vE '^[[:space:]]*(#|$)' "$baseline" | awk -F'\t' 'NF<2 {print}' | wc -l | tr -d ' ')"
[ "$bad_rows" -gt 0 ] && blind UNVERIFIED "the baseline '$baseline' carries $bad_rows row(s) that are not <class>TAB<id>; a malformed baseline must not silently accept debt."

env LC_ALL=C sort -u "$workdir/debt.tsv" > "$workdir/debt.sorted.tsv"
env LC_ALL=C comm -23 "$workdir/debt.sorted.tsv" "$workdir/base.tsv" > "$workdir/new.tsv"
env LC_ALL=C comm -13 "$workdir/debt.sorted.tsv" "$workdir/base.tsv" > "$workdir/prunable.tsv"
n_new="$(wc -l < "$workdir/new.tsv" | tr -d ' ')"
n_prune="$(wc -l < "$workdir/prunable.tsv" | tr -d ' ')"

if [ "$n_new" -gt 0 ]; then
    head -20 "$workdir/new.tsv" | sed 's/^/NEW-DEBT: /'
    [ "$n_new" -gt 20 ] && echo "   ... and $((n_new - 20)) more"
    failed "§$ANCHOR: $n_new NEW identit(ies) in debt beyond the checked-in baseline '$baseline' (which already discloses $n_prune pre-existing entitle(s)). The rendered documents drifted from the SSoT — re-render them; never widen the baseline to accept new drift."
fi

if [ "$strict" -eq 0 ]; then
    [ "$n_debt" -gt 0 ] && echo "$GATE: DISCLOSED — $n_debt pre-existing identit(ies) in debt, all present in the baseline (monotone-decreasing; §11.4.135)"
    [ "$n_prune" -gt 0 ] && echo "$GATE: PRUNEABLE — $n_prune baseline identit(ies) no longer reproduce (a repair landed); regenerate with --print-baseline so the baseline shrinks"
fi
passed "§$ANCHOR satisfied across root=$root — $n_items SSoT item(s); $n_debt in debt and every one of them disclosed by the baseline, 0 NEW. Both needle polarities proven."
