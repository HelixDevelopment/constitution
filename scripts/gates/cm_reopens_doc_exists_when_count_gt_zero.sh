#!/usr/bin/env bash
# cm_reopens_doc_exists_when_count_gt_zero.sh — CM-REOPENS-DOC-EXISTS-WHEN-COUNT-GT-ZERO
# gate (§11.4.55, the per-item arm of the §11.4.106 docs chain).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.55: "Every workable item with `reopens_count > 0` MUST have
# `docs/issues/<ATM-NNN>/Reopens.md` (+ HTML + PDF)." The reopen history is the signal
# §11.4.132(d) / §11.4.189 use to aim the deepest scrutiny at the most fragile work, so
# an item that keeps breaking without its history doc is invisible to exactly the ranking
# that should catch it. Until now this gate was a NAME with no code: registered deferral
# OWED-GATE-192 in the §11.4.227 ledger, and in no executable seam.
#
# ── What it counts (the condition, not an artefact) ─────────────────────────
# The reopen COUNT is derived from the append-only history the SSoT already carries
# (`item_history.event_type = 'Reopened'`, §11.4.34's own vocabulary), never from a
# hand-maintained column and never from prose in the documents. For every item with
# count > 0 the gate requires `docs/issues/<id>/Reopens.md` to exist, be non-degenerate,
# and carry the id — so a stub file cannot satisfy it.
#
# ── What it FAILs on (exit 1) ────────────────────────────────────────────────
# `DEBT: <class> <id>` per identity:
#   MISSING-DOC     reopen count > 0 and no Reopens.md at the declared path
#   DEGENERATE-DOC  the file exists but is smaller than the floor (default 200 bytes)
#   WRONG-ITEM      the file exists and non-degenerate but never names its own item id
#
# ── The ratchet (§11.4.135 / §11.4.224(E)) — pre-existing debt, monotone-decreasing ──
# MEASURED 2026-12-08: this repository carries 2 items with reopen history (CON-255,
# CON-257) and `docs/issues/` holds ZERO directories, so both are in debt. Landing a
# strict gate over that is an always-red check whose practical effect is to teach
# operators to bypass it (§11.4.201(1)), so the sanctioned pattern applies: a checked-in
# baseline (default docs/findings/reopens_docs_ratchet.tsv) lists the identities already
# in debt. New identities FAIL; a baseline row that no longer reproduces is printed
# PRUNEABLE so the baseline can only shrink. `--strict` ignores the baseline.
#
# ── What it reports BLIND (exit 2) on ───────────────────────────────────────
#   USAGE        bad argument, unmeasurable --root, missing sqlite3, absent --db
#   UNVERIFIED   the store or the history table is unreadable, or the baseline is malformed
#   BLIND        the history table holds ZERO rows (an empty history and a history with no
#                reopens are indistinguishable — §11.4.201(6)), or the needle failed
#
# ── The control needle (§11.4.273) — BOTH polarities ───────────────────────
# Before ANY PASS two throwaway stores are built and run through the SAME census:
#   (a) one item with a Reopened event and no document -> MUST be reported MISSING-DOC
#   (b) the same store WITH the document present        -> MUST report nothing
# (a) alone would be satisfied by a detector that reports everything; only the pair proves
# the join distinguishes present from absent.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/gates/cm_reopens_doc_exists_when_count_gt_zero.sh
#   bash scripts/gates/cm_reopens_doc_exists_when_count_gt_zero.sh --strict
#   bash scripts/gates/cm_reopens_doc_exists_when_count_gt_zero.sh --print-baseline
#   bash scripts/gates/cm_reopens_doc_exists_when_count_gt_zero.sh --root /path/to/project
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   --root DIR        tree to MEASURE (default: the tree that owns this gate)
#   --db PATH         the SSoT store (default: <root>/docs/workable_items.db)
#   --issues-dir DIR  where per-item directories live (default: <root>/docs/issues)
#   --baseline PATH   ratchet baseline (default: <root>/docs/findings/reopens_docs_ratchet.tsv)
#   --min-bytes N     non-degeneracy floor for a Reopens.md (default 200)
#   --strict          ignore the baseline; every identity in debt FAILs
#   --print-baseline  emit a baseline TSV for the current census (stdout) and exit 0
#   --quiet           suppress the census line
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout: measured tree, census, `DEBT:` / `NEW-DEBT:` / `DISCLOSED:` lines, needle
#   result, and a machine verdict line beginning PASS / FAIL / BLIND / SKIP.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (USAGE/UNVERIFIED/BLIND) · 3 SKIP (no reopen history at all
#   is NOT a skip — that is a measured PASS; SKIP is for a tree with no SSoT store but an
#   explicitly declared `--db` that is absent is a BLIND, so SKIP is reserved for a tree
#   that declares no workable-items registry whatsoever).
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   READ-ONLY. Scratch stores live in one mktemp -d removed on every exit path (§11.4.287(C)(3)).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, sqlite3, awk, grep, sort, comm, stat, mktemp.
#
# ── Honest boundaries (§11.4.6) ─────────────────────────────────────────────
#   * It proves the DOCUMENT EXISTS, is non-degenerate and names its item. It does NOT
#     prove the timeline inside is complete or accurate against item_history — a
#     content-equality detector is a separate mechanism and is tracked, not claimed.
#   * The HTML/PDF twins §11.4.55 also mandates are NOT checked here; export existence is
#     CM-EXPORTED-DOC-VISUALLY-VALIDATED's mandate (§11.4.168) and duplicating it here
#     would create a second, disagreeing source (§11.4.227).
#   * A store whose history records reopens under a different event vocabulary declares it
#     with --reopen-event; without that it reads zero reopens and says so (a PASS with the
#     count printed, never a silent zero).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.55 per-item Reopens.md · §11.4.34 reopen attribution · §11.4.54 stable ids
#   §11.4.189 / §11.4.132(d) the ranking that consumes the count
#   §11.4.135 ratchet; §11.4.273 / §11.4.201(6) needle + false-null
#   scripts/gates/cm_reopens_doc_exists_when_count_gt_zero_mutation_test.sh — paired §1.1
#   docs/scripts/cm_reopens_doc_exists_when_count_gt_zero.md — operator guide
set -uo pipefail

GATE="CM-REOPENS-DOC-EXISTS-WHEN-COUNT-GT-ZERO"
ANCHOR="11.4.55"

blind()   { local sub="$1"; shift; echo "⚠ $GATE: BLIND (exit 2, $sub) — $*"; echo "BLIND $GATE $sub — $*"; exit 2; }
failed()  { echo "❌ $GATE: FAIL — $*"; echo "FAIL $GATE — $*"; exit 1; }
passed()  { echo "✅ $GATE: PASS — $*"; echo "PASS $GATE — $*"; exit 0; }
skipped() { echo "⏭ $GATE: SKIP (exit 3) — $*"; echo "SKIP $GATE — $*"; exit 3; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate_repo="$(cd "$here/../.." && pwd)"
root="$gate_repo"; root_given=0
db=""; issues_dir=""; baseline=""; reopen_event="Reopened"; min_bytes=200
strict=0; print_baseline=0; quiet=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)          root="${2:-}"; root_given=1; shift 2 ;;
        --db)            db="${2:-}"; shift 2 ;;
        --issues-dir)    issues_dir="${2:-}"; shift 2 ;;
        --baseline)      baseline="${2:-}"; shift 2 ;;
        --reopen-event)  reopen_event="${2:-}"; shift 2 ;;
        --min-bytes)     min_bytes="${2:-}"; shift 2 ;;
        --strict)        strict=1; shift ;;
        --print-baseline) print_baseline=1; shift ;;
        --quiet)         quiet=1; shift ;;
        -h|--help)
            awk 'NR>1 && /^#/ { sub(/^# ?/, ""); print; seen=1; next }
                 NR>1 && /^$/ { if (seen) exit; next }
                 NR>1 { exit }' "${BASH_SOURCE[0]}"
            exit 0 ;;
        *) blind USAGE "unknown argument '$1'; nothing was measured." ;;
    esac
done

case "$min_bytes" in ''|*[!0-9]*) blind USAGE "--min-bytes '$min_bytes' is not a non-negative integer; nothing was measured." ;; esac
[ -z "$root" ] || [ ! -d "$root" ] && blind USAGE "the tree to measure '$root' is not a directory; nothing was measured."
root="$(cd "$root" && pwd)" || blind USAGE "the tree to measure cannot be entered; nothing was measured."
[ -z "$db" ] && db="$root/docs/workable_items.db"
[ -z "$issues_dir" ] && issues_dir="$root/docs/issues"
[ -z "$baseline" ] && baseline="$root/docs/findings/reopens_docs_ratchet.tsv"

diag() { if [ "$print_baseline" -eq 1 ]; then echo "$@" >&2; else echo "$@"; fi; }
if [ "$root_given" -eq 1 ]; then diag "$GATE: measuring root=$root (selected by --root)"
else diag "$GATE: measuring root=$root (default: the tree that owns this gate)"; fi
diag "$GATE: SSoT store=$db ; per-item dir=$issues_dir ; baseline=$([ "$strict" -eq 1 ] && echo '(ignored: --strict)' || echo "$baseline")"

# A tree that declares no workable-items registry at all is a SKIP, not a failure.
if [ ! -f "$db" ]; then
    skipped "no workable-items registry at '$db', so this tree tracks no reopen history and §11.4.55 owes no per-item document there; reason code feature_disabled_by_config."
fi
command -v sqlite3 >/dev/null 2>&1 || blind USAGE "sqlite3 is required to read the reopen history; nothing was measured."
[ -r "$db" ] || blind UNVERIFIED "the SSoT store '$db' is unreadable; nothing was measured."

schema="$(sqlite3 "file:$db?mode=ro" "PRAGMA table_info(item_history);" 2>/dev/null | cut -d'|' -f2 | tr '\n' ' ')"
case "$schema" in
    *atm_id*event_type*) : ;;
    *) blind UNVERIFIED "the store '$db' has no item_history(atm_id, event_type) schema (columns seen: ${schema:-<none>}); the reopen history is not readable, so no verdict is claimed." ;;
esac

workdir="$(mktemp -d "${TMPDIR:-/tmp}/cmreopens.XXXXXX")" || blind USAGE "mktemp failed; nothing was measured."
trap 'rm -rf -- "${workdir:?}"' EXIT

# ── the ONE census: store + dir -> debt identities. Used for the tree AND both needles.
census() { # <db> <issues-dir> <out-file>
    local sdb="$1" idir="$2" out="$3"
    : > "$out"
    sqlite3 "file:$sdb?mode=ro" \
        "select h.atm_id, count(*) from item_history h where h.event_type='$reopen_event' group by h.atm_id having count(*) > 0;" \
        2>/dev/null | env LC_ALL=C sort -u > "$workdir/hot.ids" || return 4
    while IFS='|' read -r id _n; do
        [ -n "$id" ] || continue
        local doc="$idir/$id/Reopens.md"
        if [ ! -f "$doc" ]; then
            printf 'MISSING-DOC\t%s\n' "$id" >> "$out"; continue
        fi
        local sz; sz="$(stat -c %s "$doc" 2>/dev/null || echo 0)"
        if [ "$sz" -lt "$min_bytes" ]; then printf 'DEGENERATE-DOC\t%s\n' "$id" >> "$out"; continue; fi
        # The document must name its OWN id as a whole id: RB-100's document naming only RB-1000 or XRB-100 is the
        # wrong item (review r4 of vehicle/gates-main, the id-substring class). The id comes from the store, so every
        # ERE metacharacter in it is escaped and matched literally.
        local id_ere; id_ere="$(printf '%s' "$id" | sed 's/[][\.*^$+?(){}|/]/\\&/g')"
        grep -Eq -- "(^|[^A-Za-z0-9_])${id_ere}([^A-Za-z0-9_]|\$)" "$doc" 2>/dev/null || printf 'WRONG-ITEM\t%s\n' "$id" >> "$out"
    done < "$workdir/hot.ids"
    return 0
}

hist_rows="$(sqlite3 "file:$db?mode=ro" "select count(*) from item_history;" 2>/dev/null)"
case "$hist_rows" in ''|*[!0-9]*) blind UNVERIFIED "the store '$db' did not answer a history row count; nothing was measured." ;; esac
# ── THE FALSE-NULL GUARD: an empty history is not a clean history ──────────
if [ "$hist_rows" -eq 0 ]; then
    blind BLIND "the store '$db' holds ZERO history rows, so 'no item was ever reopened' and 'the history was never recorded' are indistinguishable; nothing is claimed (§11.4.201(6))."
fi

census "$db" "$issues_dir" "$workdir/debt.tsv"; crc=$?
[ "$crc" -eq 4 ] && blind UNVERIFIED "the reopen history could not be queried from '$db'; nothing was measured."
n_hot="$(wc -l < "$workdir/hot.ids" | tr -d ' ')"
n_debt="$(wc -l < "$workdir/debt.tsv" | tr -d ' ')"
[ "$quiet" -eq 0 ] && diag "$GATE: census — $hist_rows history row(s), $n_hot item(s) with reopen event '$reopen_event', $n_debt identit(ies) in debt"

if [ "$print_baseline" -eq 1 ]; then
    echo "# reopens_docs_ratchet.tsv — §11.4.55 per-item Reopens.md debt ratchet (MONOTONE-DECREASING)."
    echo "# Schema (parsed by scripts/gates/cm_reopens_doc_exists_when_count_gt_zero.sh):"
    echo "#   <class>\t<item-id>     one row per identity already in debt; NEW identities FAIL."
    echo "# Regenerate with --print-baseline after a repair: the baseline may only SHRINK."
    env LC_ALL=C sort -u "$workdir/debt.tsv"
    exit 0
fi

# ── the control needle, BOTH polarities ────────────────────────────────────
ndb="$workdir/needle.db"
sqlite3 "$ndb" "create table items (atm_id text primary key, status text); create table item_history (id integer primary key, atm_id text, event_type text);
                insert into items values ('ND-100','Reopened');
                insert into item_history (atm_id, event_type) values ('ND-100','Reopened'), ('ND-200','Opened');" 2>/dev/null \
    || blind USAGE "the needle store could not be created, so a PASS cannot be justified."
mkdir -p "$workdir/nd_empty" "$workdir/nd_present/ND-100"
census "$ndb" "$workdir/nd_empty" "$workdir/nd_a.tsv"
nd_a="$(awk -F'\t' '$1=="MISSING-DOC" && $2=="ND-100"' "$workdir/nd_a.tsv" | wc -l | tr -d ' ')"
nd_a_extra="$(awk -F'\t' '!($1=="MISSING-DOC" && $2=="ND-100")' "$workdir/nd_a.tsv" | wc -l | tr -d ' ')"
{ echo "# ND-100 reopen history"; echo; echo "Asset: ND-100"; echo "## Cycle 1"; 
  for i in $(seq 1 40); do echo "detail line $i for ND-100 recording the reopen cycle"; done; } > "$workdir/nd_present/ND-100/Reopens.md"
census "$ndb" "$workdir/nd_present" "$workdir/nd_b.tsv"
nd_b="$(wc -l < "$workdir/nd_b.tsv" | tr -d ' ')"
if [ "$nd_a" -ne 1 ] || [ "$nd_a_extra" -ne 0 ]; then
    blind BLIND "the control needle FAILED polarity (a): a planted reopen with no document was reported ${nd_a} time(s) and unrelated identities ${nd_a_extra} time(s); the census cannot see a planted miss, so its verdict on root=$root is a blind instrument talking (§11.4.273)."
fi
if [ "$nd_b" -ne 0 ]; then
    blind BLIND "the control needle FAILED polarity (b): with the document present the census still reported $nd_b identit(ies), so it reports debt unconditionally and its real-tree verdict means nothing."
fi
[ "$quiet" -eq 0 ] && diag "   needle: both polarities proven — a planted reopen without its document is reported, the same store with the document reports nothing"

# ── verdict ────────────────────────────────────────────────────────────────
if [ "$strict" -eq 1 ] || [ ! -f "$baseline" ] || [ ! -r "$baseline" ]; then
    if [ "$n_debt" -gt 0 ]; then
        head -20 "$workdir/debt.tsv" | sed 's/^/DEBT: /'
        [ "$n_debt" -gt 20 ] && echo "   ... and $((n_debt - 20)) more"
        failed "§$ANCHOR: $n_debt item(s) with reopen history lack a usable docs/issues/<id>/Reopens.md ($([ "$strict" -eq 1 ] && echo '--strict' || echo "no readable baseline at '$baseline'")). Author the history document from item_history — never stub it."
    fi
    passed "§$ANCHOR satisfied across root=$root — $n_hot item(s) with reopen history, every one carrying a non-degenerate document that names itself; both needle polarities proven."
fi

env LC_ALL=C grep -vE '^[[:space:]]*(#|$)' "$baseline" 2>/dev/null \
    | awk -F'\t' 'NF>=2 {print $1"\t"$2}' | env LC_ALL=C sort -u > "$workdir/base.tsv" || true
bad_rows="$(env LC_ALL=C grep -vE '^[[:space:]]*(#|$)' "$baseline" 2>/dev/null | awk -F'\t' 'NF<2' | wc -l | tr -d ' ')"
[ "$bad_rows" -gt 0 ] && blind UNVERIFIED "the baseline '$baseline' carries $bad_rows row(s) that are not <class>TAB<id>; a malformed baseline must not silently accept debt."

env LC_ALL=C sort -u "$workdir/debt.tsv" > "$workdir/debt.sorted.tsv"
env LC_ALL=C comm -23 "$workdir/debt.sorted.tsv" "$workdir/base.tsv" > "$workdir/new.tsv"
env LC_ALL=C comm -13 "$workdir/debt.sorted.tsv" "$workdir/base.tsv" > "$workdir/prunable.tsv"
n_new="$(wc -l < "$workdir/new.tsv" | tr -d ' ')"
n_prune="$(wc -l < "$workdir/prunable.tsv" | tr -d ' ')"

if [ "$n_new" -gt 0 ]; then
    head -20 "$workdir/new.tsv" | sed 's/^/NEW-DEBT: /'
    failed "§$ANCHOR: $n_new NEW item(s) with reopen history and no usable document, beyond the checked-in baseline '$baseline' (which already discloses $n_prune). Write the Reopens.md — do not widen the baseline."
fi
[ "$n_debt" -gt 0 ] && echo "$GATE: DISCLOSED — $n_debt pre-existing identit(ies) in debt, all in the baseline (monotone-decreasing; §11.4.135)"
[ "$n_prune" -gt 0 ] && echo "$GATE: PRUNEABLE — $n_prune baseline identit(ies) no longer reproduce; regenerate with --print-baseline"
passed "§$ANCHOR satisfied across root=$root — $n_hot item(s) with reopen history; $n_debt in debt, all disclosed by the baseline, 0 NEW. Both needle polarities proven."
