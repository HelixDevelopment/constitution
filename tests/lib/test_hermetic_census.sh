#!/usr/bin/env bash
# tests/lib/test_hermetic_census.sh -- proves tests/lib/hermetic_census.py (the hermetic-home CENSUS) is a gate that can
# FAIL, and runs it on the real tree. Paired §1.1 mutations (>=15): each breaks ONE guarantee and the census must say so.
#   Fixture mutants (a tiny tree): M1..M14      Real-tree mutants: R1, R2 and one H-<file> per HH family
#   (drop hh_init from each file that adopted the helper).  Needles: the scan finds a known candidate (positive) and
#   not a fabricated one or the helper itself (negative); a golden-FALSE (a trigger only in a comment) must PASS.
# Runs under the shared sandbox itself (it spawns no CLI, but the class rule applies to this file too).
set -uo pipefail
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
ROOT=$(cd -- "$HERE/../.." && pwd -P) || exit 2
SB=$(mktemp -d "${TMPDIR:-/tmp}/hh-census.XXXXXX") || exit 2
# shellcheck source=hermetic_home.sh
. "$HERE/hermetic_home.sh" || exit 2
hh_init "$SB"
trap 'hh_release; rm -rf -- "${SB:?}"' EXIT INT TERM
CEN="$HERE/hermetic_census.py"; DATA="$HERE/hermetic_census.tsv"
# The ratchet's anchor: the header number may only go DOWN. Lower this constant when a script adopts the helper.
OWED_BASELINE=124
P=0; F=0
ok()  { P=$((P+1)); printf '  ok   %s\n' "$*"; }
nok() { F=$((F+1)); printf '  FAIL %s\n' "$*"; }
run() { python3 -I "$CEN" "$@" 2>&1; }
want() { # <label> <expected rc> <expected fragment> -- cmd...   (cmd output captured)
    local label=$1 rc=$2 frag=$3; shift 4
    local out got; out=$("$@" 2>&1); got=$?
    if [ "$got" -eq "$rc" ] && case "$out" in *"$frag"*) true ;; *) false ;; esac; then ok "$label"; else nok "$label (rc=$got want $rc; frag [$frag]; out: $(printf '%s' "$out" | head -c 300))"; fi
}

# ── needles on the REAL tree ─────────────────────────────────────────────
CANDS=$(python3 -I "$CEN" --root "$ROOT" --candidates)
case "$CANDS" in *tests/install/test_round9.sh*) ok "needle+: the scan finds a known candidate (tests/install/test_round9.sh)" ;; *) nok "needle+: the scan did not see test_round9.sh (blind)" ;; esac
case "$CANDS" in *tests/install/test_round8.sh*) ok "needle+: and round8 (the F-R4-12 member)" ;; *) nok "needle+: round8 not seen" ;; esac
case "$CANDS" in *definitely/not/a/real/test_zzz.sh*|*tests/lib/hermetic_home.sh*) nok "needle-: a fabricated path or the helper appeared as a candidate" ;; *) ok "needle-: a fabricated path and the helper itself are not candidates" ;; esac

# ── the real tree must PASS and the ratchet must not have been raised ──────
want "REAL tree: the census is complete (every candidate classified, HH verified, INERT hashes current)" 0 "CENSUS PASS" -- python3 -I "$CEN" --root "$ROOT" --census "$DATA"
MAXV=$(sed -n 's/^#OWED_MAX=//p' "$DATA")
if [ "${MAXV:-999}" -le "$OWED_BASELINE" ]; then ok "ratchet: #OWED_MAX ($MAXV) <= the baseline in this test ($OWED_BASELINE)"; else nok "ratchet RAISED: #OWED_MAX=$MAXV > $OWED_BASELINE"; fi

# ── fixture tree for M1..M14 ─────────────────────────────────────────────
mkfx() { # <dir> — HH file, INERT file, OWED file, comment-only file
    local d=$1; mkdir -p "$d/tests/a"
    printf '%s\n' '#!/usr/bin/env bash' '. "$HERE/tests/lib/hermetic_home.sh"' 'hh_init "$SB"' 'bash scripts/setup.sh' > "$d/tests/a/test_hh.sh"
    printf '%s\n' '#!/usr/bin/env bash' 'grep -q x scripts/setup.sh' > "$d/tests/a/test_inert.sh"
    printf '%s\n' '#!/usr/bin/env bash' 'bash "$INSTALLER" --run-setup' > "$d/tests/a/test_owed.sh"
    printf '%s\n' '#!/usr/bin/env bash' '# bash scripts/setup.sh  (only in a comment)' 'echo hi' > "$d/tests/a/test_comment_only.sh"
    local h; h=$(sha256sum "$d/tests/a/test_inert.sh" | cut -d' ' -f1)
    printf '#OWED_MAX=1\ntests/a/test_hh.sh\tHH\t-\tn\ntests/a/test_inert.sh\tINERT\t%s\tn\ntests/a/test_owed.sh\tOWED\t-\tn\n' "$h" > "$d/census.tsv"
}
fxrun() { python3 -I "$CEN" --root "$1" --census "$1/census.tsv" --list <(cd "$1" && find tests -name '*.sh' | sort); }
D=$SB/fx0; mkfx "$D"
out=$(fxrun "$D"); rc=$?; [ "$rc" -eq 0 ] && case "$out" in *"CENSUS PASS candidates=3"*) true ;; *) false ;; esac && ok "M0 golden-good: the fixture passes, 3 candidates (the comment-only file is NOT one: golden-FALSE)" || nok "M0 rc=$rc $out"
mut() { # <label> <rc> <fragment> <shell snippet run in the fixture dir>
    local d=$SB/fx-$1; rm -rf -- "${d:?}"; mkfx "$d"; ( cd "$d" && eval "$4" )
    out=$(fxrun "$d"); rc=$?
    if [ "$rc" -eq "$2" ] && case "$out" in *"$3"*) true ;; *) false ;; esac; then ok "$1 killed (rc=$rc, $3)"; else nok "$1 SURVIVED or wrong verdict (rc=$rc): $(printf '%s' "$out" | head -c 240)"; fi
}
mut M1-drop-hh_init-call           1 "class HH but it does not source"  "sed -i '/^hh_init/d' tests/a/test_hh.sh"
mut M2-drop-helper-source          1 "class HH but it does not source"  "sed -i '/hermetic_home.sh/d' tests/a/test_hh.sh"
mut M3-hh_init-only-in-a-comment   1 "class HH but it does not source"  "sed -i 's/^hh_init/# hh_init/' tests/a/test_hh.sh"
mut M4-new-candidate-without-row   1 "NO census row"                    "printf '%s\n' 'bash scripts/post_update_hook.sh' > tests/a/test_new.sh"
mut M5-new-CLI-candidate           1 "NO census row"                    "printf '%s\n' 'pi install npm:x' > tests/a/test_cli.sh"
mut M6-inert-file-edited           1 "sha256 drift"                     "printf '%s\n' 'echo more' >> tests/a/test_inert.sh"
mut M7-owed-over-ratchet           1 "exceed the ratchet"               "sed -i 's/^#OWED_MAX=1/#OWED_MAX=0/' census.tsv"
mut M8-stale-row-for-gone-file     1 "stale census row"                 "rm tests/a/test_owed.sh"
mut M9-unknown-class               1 "unknown class"                    "sed -i 's/\tOWED\t/\tFINE\t/' census.tsv"
mut M10-duplicate-row              1 "duplicate census row"             "printf 'tests/a/test_owed.sh\tOWED\t-\tn\n' >> census.tsv"
mut M11-malformed-row              1 "malformed census row"             "printf 'tests/a/test_x.sh\tOWED\n' >> census.tsv"
mut M12-header-removed             2 "no #OWED_MAX"                     "sed -i '/^#OWED_MAX/d' census.tsv"
mut M13-no-candidate-at-all        2 "no candidate script found"        "rm tests/a/test_hh.sh tests/a/test_inert.sh tests/a/test_owed.sh; sed -i '/^tests/d' census.tsv"
mut M14-census-file-missing        2 "census file missing"              "rm census.tsv"
mut M15-HH-label-on-a-plain-file   1 "class HH but it does not source"  "sed -i 's/^tests\/a\/test_owed.sh\tOWED/tests\/a\/test_owed.sh\tHH/' census.tsv"

mut M16-hh_init-in-a-string        1 "class HH but it does not source"  "sed -i 's/^hh_init.*/echo hh_init/' tests/a/test_hh.sh"
mut M17-hh_init-after-a-hash       1 "class HH but it does not source"  "sed -i 's/^hh_init.*/: # hh_init \"\$SB\"/' tests/a/test_hh.sh"
mut M18-ratchet-header-garbage     2 "bad #OWED_MAX"                    "sed -i 's/^#OWED_MAX=1/#OWED_MAX=lots/' census.tsv"

# ── real-tree mutants: R1/R2 (census row edits) and one per HH family (drop hh_init from that file) ──────────
rmut() { # <label> <fragment> <sed-expression for a census copy>
    local c=$SB/cen-$1.tsv; sed "$3" "$DATA" > "$c"
    out=$(python3 -I "$CEN" --root "$ROOT" --census "$c" 2>&1); rc=$?
    if [ "$rc" -eq 1 ] && case "$out" in *"$2"*) true ;; *) false ;; esac; then ok "$1 killed ($2)"; else nok "$1 SURVIVED (rc=$rc): $(printf '%s' "$out" | head -c 200)"; fi
}
rmut R1-delete-round9-row "tests/install/test_round9.sh: candidate with NO census row" '\#^tests/install/test_round9.sh\t#d'
rmut R2-relabel-round9-INERT "tests/install/test_round9.sh: class INERT but the file changed" 's#^\(tests/install/test_round9.sh\t\)HH\t-#\1INERT\t-#'
HHF=$(awk -F'\t' '!/^#/ && $2=="HH"{print $1}' "$DATA")
n=0
for f in $HHF; do
    n=$((n+1)); d=$SB/hhm$n; mkdir -p "$d/$(dirname "$f")"
    sed '/^[[:space:]]*hh_init\b/d' "$ROOT/$f" > "$d/$f"
    cmp -s "$ROOT/$f" "$d/$f" && { nok "H$n $f: the mutation did not apply (a no-op mutant proves nothing)"; continue; }
    printf '%s\n' "$f" > "$d/list"; awk -F'\t' -v f="$f" '/^#OWED_MAX/ || $1==f' "$DATA" > "$d/census.tsv"
    out=$(python3 -I "$CEN" --root "$d" --census "$d/census.tsv" --list "$d/list" 2>&1); rc=$?
    if [ "$rc" -eq 1 ] && case "$out" in *"$f: class HH but it does not source"*) true ;; *) false ;; esac; then ok "H$n drop hh_init from $f -> detected"; else nok "H$n drop hh_init from $f SURVIVED (rc=$rc): $(printf '%s' "$out" | head -c 200)"; fi
done
[ "$n" -ge 8 ] && ok "every HH family was mutated (n=$n >= 8)" || nok "only $n HH families found"

printf 'test_hermetic_census: PASS %d FAIL %d\n' "$P" "$F"
[ "$F" -eq 0 ]
