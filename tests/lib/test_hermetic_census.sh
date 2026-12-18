#!/usr/bin/env bash
# tests/lib/test_hermetic_census.sh -- proves tests/lib/hermetic_census.py (the hermetic-home CENSUS, defined BY REACH) is a
# gate that can FAIL, and runs it on the real tree. Class inventory: docs/qa/g3_round6/class_inventory.md.
#   Fixture mutants: M1..M18 (census bookkeeping), A/B/C (the three F-R5-1c text-only passes), I1..I3 (indirect reach),
#   L1..L4 (the LIVE class), D1..D3 (the ratchet: swap / shrink), P1..P5 (run-time proof of the helper: narrowed stubs,
#   survivor config variables, missing probe, guard reached before hh_init), C1/C2 (reviewer census mutants).
#   Real tree: R1, R2 and one H<n> per HH family; needles: the scan finds known direct AND indirect candidates.
# Runs under the shared sandbox itself.
set -uo pipefail
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
ROOT=$(cd -- "$HERE/../.." && pwd -P) || exit 2
SB=$(mktemp -d "${TMPDIR:-/tmp}/hh-census.XXXXXX") || exit 2
# shellcheck source=hermetic_home.sh
. "$HERE/hermetic_home.sh" || exit 2
hh_init "$SB"
trap 'hh_release; rm -rf -- "${SB:?}"' EXIT INT TERM
CEN="$HERE/hermetic_census.py"; DATA="$HERE/hermetic_census.tsv"; BASE="$HERE/hermetic_census_baseline.txt"
# The ratchet's anchor: the OWED count in the real census may only go DOWN. Lower this when a script adopts the helper.
OWED_BASELINE=142
P=0; F=0
ok()  { P=$((P+1)); printf '  ok   %s\n' "$*"; }
nok() { F=$((F+1)); printf '  FAIL %s\n' "$*"; }
want() { # <label> <expected rc> <expected fragment> -- cmd...
    local label=$1 rc=$2 frag=$3; shift 4
    local out got; out=$("$@" 2>&1); got=$?
    if [ "$got" -eq "$rc" ] && case "$out" in *"$frag"*) true ;; *) false ;; esac; then ok "$label"; else nok "$label (rc=$got want $rc; frag [$frag]; out: $(printf '%s' "$out" | head -c 300))"; fi
}

# ── needles on the REAL tree (§11.4.273): the scan sees direct AND indirect reach, and not decoys ──────────────
CANDS=$(python3 -I "$CEN" --root "$ROOT" --candidates)
has() { case "$CANDS" in *"$1"*) return 0 ;; *) return 1 ;; esac; }
has tests/install/test_round9.sh && ok "needle+: a known direct candidate (tests/install/test_round9.sh)" || nok "needle+: round9 not seen"
has tests/install/test_round8.sh && ok "needle+: and round8 (the F-R4-12 member)" || nok "needle+: round8 not seen"
has $'tests/pi-constitution/lib.sh\t' && ok "needle+ (indirect): tests/pi-constitution/lib.sh (\"\$PI\" --print) is a candidate (F-R5-1a)" || nok "needle+: lib.sh not seen (indirect reach is blind)"
has tests/pi-constitution/test_cli.sh && ok "needle+ (wrapper): test_cli.sh reaches pi through pi_doctor" || nok "needle+: test_cli.sh not seen"
has tests/jev/test_jev_calibrate_live.sh && ok "needle+: the live claude call (tests/jev/test_jev_calibrate_live.sh) is a candidate" || nok "needle+: calibrate_live not seen"
has scripts/codegraph/tests/test_resolve1.sh && ok "needle+ (verb outside the old whitelist): \`npm root -g\` is reach" || nok "needle+: test_resolve1 not seen"
case "$CANDS" in *definitely/not/a/real/test_zzz.sh*|*tests/lib/hermetic_home.sh*) nok "needle-: a fabricated path or the helper appeared as a candidate" ;; *) ok "needle-: a fabricated path and the helper itself are not candidates" ;; esac
case "$CANDS" in *tests/forge/test_forge_detect.sh*) nok "needle- (basename collision): a test that sources ITS OWN lib.sh was made a candidate by pi-constitution/lib.sh" ;; *) ok "needle- (basename collision): tests/forge sourcing its own lib.sh is not a candidate" ;; esac

# ── the real tree must PASS; the census may not have grown ──────────────────────────────────────────────────────
want "REAL tree: complete (every candidate classified, HH proven at run time, INERT/LIVE hashes current, baseline exact)" 0 "CENSUS PASS" -- python3 -I "$CEN" --root "$ROOT" --census "$DATA" --baseline "$BASE"
OWEDN=$(awk -F'\t' '!/^#/ && $2=="OWED"' "$DATA" | wc -l | tr -d ' ')
if [ "$OWEDN" -le "$OWED_BASELINE" ]; then ok "ratchet: OWED rows ($OWEDN) <= the baseline in this test ($OWED_BASELINE)"; else nok "ratchet RAISED: OWED=$OWEDN > $OWED_BASELINE"; fi
# the baseline against the MERGE BASE with main (F-S1-7: a HEAD-vs-HEAD compare passes a growth already committed on this branch;
# the merge base is what the branch must not outgrow without an operator acknowledgement). No git / no main ref = an explicit SKIP, never a PASS.
MB=""
if git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1; then
    for ref in main origin/main; do MB=$(git -C "$ROOT" merge-base HEAD "$ref" 2>/dev/null) && [ -n "$MB" ] && break; MB=""; done
fi
if [ -z "$MB" ]; then printf '  SKIP ratchet vs the merge base: no git history / no main ref here (the ratchet is proven on fixtures D1..D7); NOT a pass\n'
elif git -C "$ROOT" cat-file -e "$MB:tests/lib/hermetic_census_baseline.txt" 2>/dev/null; then
    git -C "$ROOT" show "$MB:tests/lib/hermetic_census_baseline.txt" > "$SB/prev_baseline.txt"
    want "REAL tree vs the merge base's baseline: no name added without a matching #OPERATOR_ACK" 0 "CENSUS PASS" -- python3 -I "$CEN" --root "$ROOT" --census "$DATA" --baseline "$BASE" --prev-baseline "$SB/prev_baseline.txt"
else
    : > "$SB/prev_baseline.txt"
    want "REAL tree vs an ABSENT merge-base baseline (= empty set): every name needs a matching #OPERATOR_ACK" 0 "CENSUS PASS" -- python3 -I "$CEN" --root "$ROOT" --census "$DATA" --baseline "$BASE" --prev-baseline "$SB/prev_baseline.txt"
fi

# ── fixture tree ────────────────────────────────────────────────────────────
mkfx() { # <dir>
    local d=$1; mkdir -p "$d/tests/a" "$d/tests/lib"
    cp "$HERE/hermetic_home.sh" "$d/tests/lib/hermetic_home.sh"
    local hh='#!/usr/bin/env bash
D=$(cd "$(dirname "$0")" && pwd)
. "$D/../lib/hermetic_home.sh" || exit 2
SB=$(mktemp -d "${TMPDIR:-/tmp}/fx.XXXXXX")'
    printf '%s\n%s\n%s\n' "$hh" 'hh_init "$SB"' 'bash scripts/setup.sh' > "$d/tests/a/test_hh.sh"
    printf '%s\n%s\n%s\n' "$hh" 'hh_init "$SB" --no-path-stubs' 'bash scripts/setup.sh' > "$d/tests/a/test_hh_nostub.sh"
    printf '%s\n' '#!/usr/bin/env bash' 'grep -q x scripts/setup.sh' > "$d/tests/a/test_inert.sh"
    printf '%s\n' '#!/usr/bin/env bash' 'bash "$INSTALLER" --run-setup' > "$d/tests/a/test_owed.sh"
    printf '%s\n' '#!/usr/bin/env bash' '# bash scripts/setup.sh  (only in a comment)' 'echo hi' > "$d/tests/a/test_comment_only.sh"
    printf '%s\n' '#!/usr/bin/env bash' '"$PI" --print "hello"' > "$d/tests/a/test_live.sh"
    printf '%s\n' '#!/usr/bin/env bash' 'run_it() { "$PI" --help; }' 'run_quiet() { echo ok; }' > "$d/tests/a/lib_x.sh"
    printf '%s\n' '#!/usr/bin/env bash' '. "$(dirname "$0")/lib_x.sh"' 'run_it' > "$d/tests/a/test_src.sh"
    printf '%s\n' '#!/usr/bin/env bash' '. "$(dirname "$0")/lib_x.sh"' 'run_quiet' > "$d/tests/a/test_src_nocall.sh"
    local h; h=$(sha256sum "$d/tests/a/test_inert.sh" | cut -d' ' -f1)
    local hl; hl=$(sha256sum "$d/tests/a/test_live.sh" | cut -d' ' -f1)
    local hx; hx=$(sha256sum "$d/tests/a/lib_x.sh" | cut -d' ' -f1)
    printf '#OWED_COUNT=2\n#LIVE_COUNT=2\ntests/a/test_hh.sh\tHH\t-\tn\ntests/a/test_hh_nostub.sh\tHH\t-\tn\ntests/a/test_inert.sh\tINERT\t%s\tn\ntests/a/test_owed.sh\tOWED\t-\tn\ntests/a/test_live.sh\tLIVE\t%s\tlive leg: real pi on purpose\ntests/a/lib_x.sh\tLIVE\t%s\tlive leg: library that runs the real pi on purpose\ntests/a/test_src.sh\tOWED\t-\tn\n' "$h" "$hl" "$hx" > "$d/census.tsv"
    printf 'OWED\ttests/a/test_owed.sh\nOWED\ttests/a/test_src.sh\nLIVE\ttests/a/test_live.sh\nLIVE\ttests/a/lib_x.sh\n' > "$d/baseline.txt"
}
fxrun() { python3 -I "$CEN" --root "$1" --census "$1/census.tsv" --baseline "$1/baseline.txt" --list <(cd "$1" && find tests -name '*.sh' | sort) "${@:2}"; }
D=$SB/fx0; mkfx "$D"
out=$(fxrun "$D"); rc=$?; [ "$rc" -eq 0 ] && case "$out" in *"CENSUS PASS candidates=7 HH=2 INERT=1 LIVE=2 OWED=2"*) true ;; *) false ;; esac && ok "M0 golden-good: passes; 7 candidates (comment-only and the sourced-but-never-called file are NOT candidates: golden-FALSE)" || nok "M0 rc=$rc $out"
mut() { # <label> <rc> <fragment> <shell snippet run in the fixture dir> [extra census args...]
    local d=$SB/fx-$1; rm -rf -- "${d:?}"; mkfx "$d"; ( cd "$d" && eval "$4" )
    out=$(fxrun "$d" "${@:5}"); rc=$?
    if [ "$rc" -eq "$2" ] && case "$out" in *"$3"*) true ;; *) false ;; esac; then ok "$1 killed (rc=$rc, $3)"; else nok "$1 SURVIVED or wrong verdict (rc=$rc): $(printf '%s' "$out" | head -c 260)"; fi
}
mut M1-drop-hh_init-call           1 "class HH but it does not source"  "sed -i '/^hh_init \"\$SB\"\$/d' tests/a/test_hh.sh"
mut M2-drop-helper-source          1 "class HH but it does not source"  "sed -i '/hermetic_home.sh/d' tests/a/test_hh.sh"
mut M3-hh_init-only-in-a-comment   1 "class HH but it does not source"  "sed -i 's/^hh_init/# hh_init/' tests/a/test_hh.sh"
mut M4-new-candidate-without-row   1 "NO census row"                    "printf '%s\n' 'bash scripts/post_update_hook.sh' > tests/a/test_new.sh"
mut M5-new-CLI-candidate           1 "NO census row"                    "printf '%s\n' 'pi install npm:x' > tests/a/test_cli.sh"
mut M6-inert-file-edited           1 "sha256 drift"                     "printf '%s\n' 'echo more' >> tests/a/test_inert.sh"
mut M7-owed-count-too-high         1 "#OWED_COUNT=3 but the census has 2"   "sed -i 's/^#OWED_COUNT=2/#OWED_COUNT=3/' census.tsv"
mut M7b-owed-count-too-low         1 "#OWED_COUNT=1 but the census has 2"   "sed -i 's/^#OWED_COUNT=2/#OWED_COUNT=1/' census.tsv"
mut M8-stale-row-for-gone-file     1 "stale census row"                 "rm tests/a/test_owed.sh"
mut M9-unknown-class               1 "unknown class"                    "sed -i 's/\tOWED\t/\tFINE\t/' census.tsv"
mut M10-duplicate-row              1 "duplicate census row"             "printf 'tests/a/test_owed.sh\tOWED\t-\tn\n' >> census.tsv"
mut M11-malformed-row              1 "malformed census row"             "printf 'tests/a/test_x.sh\tOWED\n' >> census.tsv"
mut M12-header-removed             2 "lacks #OWED_COUNT"                "sed -i '/^#OWED_COUNT/d' census.tsv"
mut M13-no-candidate-at-all        2 "no candidate script found"        "rm tests/a/test_hh.sh tests/a/test_hh_nostub.sh tests/a/test_inert.sh tests/a/test_owed.sh tests/a/test_live.sh tests/a/lib_x.sh tests/a/test_src.sh; sed -i '/^tests/d' census.tsv; : > baseline.txt"
mut M14-census-file-missing        2 "census file missing"              "rm census.tsv"
mut M15-HH-label-on-a-plain-file   1 "class HH but it does not source"  "sed -i 's/^tests\/a\/test_owed.sh\tOWED/tests\/a\/test_owed.sh\tHH/' census.tsv"
mut M16-hh_init-in-a-string        1 "class HH but it does not source"  "sed -i 's/^hh_init.*/echo hh_init/' tests/a/test_hh.sh"
mut M17-hh_init-after-a-hash       1 "class HH but it does not source"  "sed -i 's/^hh_init.*/: # hh_init \"\$SB\"/' tests/a/test_hh.sh"
mut M18-count-header-garbage       2 "bad #OWED_COUNT"                  "sed -i 's/^#OWED_COUNT=2/#OWED_COUNT=lots/' census.tsv"
mut M19-baseline-file-missing      2 "baseline file missing"            "rm baseline.txt"
# the three F-R5-1(c) text-only passes: all must FAIL at run time
mut A-hh_init-in-an-uncalled-fn    1 "hh_init was never reached"        "printf '%s\n' '#!/usr/bin/env bash' 'D=\$(cd \"\$(dirname \"\$0\")\" && pwd)' '. \"\$D/../lib/hermetic_home.sh\"' 'f() { hh_init \"\$(mktemp -d)\"; }' 'bash scripts/setup.sh' > tests/a/test_hh.sh"
mut B-hh_init-after-the-entry      1 "BEFORE hh_init"                   "printf '%s\n' '#!/usr/bin/env bash' 'D=\$(cd \"\$(dirname \"\$0\")\" && pwd)' '. \"\$D/../lib/hermetic_home.sh\"' 'pi list' 'hh_init \"\$(mktemp -d)\"' > tests/a/test_hh.sh"
mut C-helper-in-echo-exit-first    1 "hh_init was never reached"        "printf '%s\n' '#!/usr/bin/env bash' 'echo . hermetic_home.sh' 'exit 0' 'hh_init \"\$(mktemp -d)\"' 'bash scripts/setup.sh' > tests/a/test_hh.sh"
# indirect reach (F-R5-1a) and the SRC fixed point
mut I1-var-held-cli-no-row         1 "tests/a/test_i1.sh: candidate (VAR) with NO census row" "printf '%s\n' '\"\$PI\" --print x' > tests/a/test_i1.sh"
mut I2-wrapper-no-row              1 "tests/a/test_i2.sh: candidate (WRAP) with NO census row" "printf '%s\n' 'cma_run -p x' > tests/a/test_i2.sh"
mut I3-sources-a-reaching-lib      1 "tests/a/test_i3.sh: candidate (SRC) with NO census row" "printf '%s\n' '. \"\$(dirname \"\$0\")/lib_x.sh\"' 'run_it' > tests/a/test_i3.sh"
mut I4-unknown-verb-direct         1 "NO census row"                    "printf '%s\n' 'npm root -g' > tests/a/test_i4.sh"
mut I5-env-prefixed-cli            1 "NO census row"                    "printf '%s\n' 'timeout 5 claude --version' > tests/a/test_i5.sh"
# LIVE class
mut L1-live-without-reason         1 "needs a note starting \"live leg:\"" "sed -i 's/live leg: real pi on purpose/real pi on purpose/' census.tsv"
mut L2-live-not-in-baseline        1 "class LIVE is not in the baseline" "sed -i '/^LIVE\ttests\/a\/test_live.sh/d' baseline.txt"
mut L3-live-file-changed           1 "class LIVE but the file changed"   "printf '%s\n' 'echo more' >> tests/a/test_live.sh"
mut L4-owed-mislabelled-live       1 "class LIVE but the file changed"   "sed -i 's/^\(tests\/a\/test_owed.sh\t\)OWED\t-\t/\1LIVE\tdeadbeef\tlive leg: x/' census.tsv"
# the ratchet (F-R5-1e)
mut D1-owed-not-in-baseline        1 "class OWED is not in the baseline" "sed -i '/^OWED\ttests\/a\/test_owed.sh/d' baseline.txt"
mut D2-baseline-line-left-after-adoption 1 "remove the baseline line" "sed -i 's/^\(tests\/a\/test_owed.sh\t\)OWED\t-\t/\1INERT\t-\t/' census.tsv; sed -i '/^#OWED_COUNT/s/2/1/' census.tsv"
printf 'OWED\ttests/a/test_owed.sh\nLIVE\ttests/a/test_live.sh\nLIVE\ttests/a/lib_x.sh\n' > "$SB/prev_swap.txt"           # previous: no test_src.sh -> it is a NEW name now
mut D3-swap-adopted-for-a-new-one  1 "new in the baseline"             ":" --prev-baseline "$SB/prev_swap.txt"
printf 'OWED\ttests/a/test_owed.sh\nOWED\ttests/a/test_src.sh\nOWED\ttests/a/gone.sh\nLIVE\ttests/a/test_live.sh\nLIVE\ttests/a/lib_x.sh\n' > "$SB/prev_super.txt"
mut D4-shrink-vs-previous-is-fine  0 "CENSUS PASS"                      ":" --prev-baseline "$SB/prev_super.txt"
DG=$(printf 'OWED\ttests/a/test_src.sh' | sha256sum | cut -c1-8)
mut D5-growth-without-ack-refused  1 "carries no matching \`#OPERATOR_ACK="  ":" --prev-baseline "$SB/prev_swap.txt"
mut D6-growth-with-matching-ack    0 "CENSUS PASS"                      "printf '#OPERATOR_ACK=OP-TEST-1:$DG\n' >> baseline.txt" --prev-baseline "$SB/prev_swap.txt"
mut D7-growth-with-wrong-digest    1 "carries no matching"              "printf '#OPERATOR_ACK=OP-TEST-1:00000000\n' >> baseline.txt" --prev-baseline "$SB/prev_swap.txt"
# ack-check mutant: the census COPY with the ack requirement disabled must ACCEPT the D5 growth (proving D5 is what kills it)
d=$SB/cm-ack; rm -rf -- "${d:?}"; mkdir -p "$d"; cp "$CEN" "$d/c.py"; cp -r "$SB/fx0" "$d/fx"
if python3 -I - "$d/c.py" <<'PY2'
import sys
p=sys.argv[1]; s=open(p).read(); a='if not good:'
if a not in s: sys.exit(3)
open(p,'w').write(s.replace(a,'if False:',1))
PY2
then out=$(python3 -I "$d/c.py" --root "$d/fx" --census "$d/fx/census.tsv" --baseline "$d/fx/baseline.txt" --prev-baseline "$SB/prev_swap.txt" --list <(cd "$d/fx" && find tests -name '*.sh' | sort) 2>&1); rc=$?
     if [ "$rc" -eq 0 ]; then ok "C9 the ack-check mutant is killed by D5 (the mutant accepts the growth, the real census refuses it)"; else nok "C9 mutant still refused (rc=$rc): not a distinct mutant"; fi
else nok "C9 mutation did not apply"; fi
# the run-time proof of the helper (F-R5-1c, F-R5-2): a bad helper makes every HH file fail the census
mut P1-stubs-narrowed              1 "no guard stub resolves first for:" "sed -i 's/^HH_GUARDED_CLIS=.*/HH_GUARDED_CLIS=\"pi claude npm\"/' tests/lib/hermetic_home.sh"
mut P2-unset-narrowed              1 "run-time proof failed" "sed -i 's/^HH_UNSET_VARS=.*/HH_UNSET_VARS=\"PI_CODING_AGENT_DIR\"/' tests/lib/hermetic_home.sh"
mut P3-probe-hook-missing          1 "hh_init was never reached"        "sed -i 's/^    hh_census_probe\$/    :/' tests/lib/hermetic_home.sh"
mut P4-guardbin-after-path         1 "run-time proof failed" "sed -i 's|export PATH=\"\$HH_SB/guardbin:\$PATH\"|export PATH=\"\$PATH:\$HH_SB/guardbin\"|' tests/lib/hermetic_home.sh"
mut P5-home-not-callerhome         1 "run-time proof failed"            "sed -i 's|^    export HOME=\"\$HH_SB/callerhome\"|    export HOME=\"\$HH_SB/other\"; mkdir -p \"\$HOME\"|' tests/lib/hermetic_home.sh"
# the round-5 reviewer census mutants, applied to a COPY of the census tool run on the golden fixture
cmut() { # <label> <fixed python text> <replacement> -- the census COPY must then be unable to reject its own bad fixture
    local d=$SB/cm-$1; rm -rf -- "${d:?}"; mkdir -p "$d"; cp "$CEN" "$d/c.py"; cp -r "$SB/fx0" "$d/fx"
    python3 -I - "$d/c.py" "$2" "$3" <<'PY' || { nok "$1: mutation did not apply"; return; }
import sys
p,a,b=sys.argv[1:4]; s=open(p).read()
if a not in s: sys.exit(3)
open(p,'w').write(s.replace(a,b,1))
PY
    # the bad fixture the mutant must still catch: the helper name only in an echo, hh_init after exit 0
    printf '%s\n' '#!/usr/bin/env bash' 'echo . hermetic_home.sh' 'exit 0' 'hh_init "$(mktemp -d)"' > "$d/fx/tests/a/test_hh.sh"
    printf '%s\n' '#!/usr/bin/env bash' 'bash "$INSTALLER"' > "$d/fx/tests/a/test_c1.sh"
    out=$(python3 -I "$d/c.py" --root "$d/fx" --census "$d/fx/census.tsv" --baseline "$d/fx/baseline.txt" --list <(cd "$d/fx" && find tests -name '*.sh' | sort) 2>&1); rc=$?
    if [ "$rc" -eq 1 ]; then ok "$1 killed (the mutated census still rejects the bad fixture)"; else nok "$1 SURVIVED: rc=$rc $(printf '%s' "$out" | head -c 160)"; fi
}
cmut C1-helper-name-counted-on-comment-lines "return any('hermetic_home.sh' in l for l in code) and any(HH_CALL.search(l) for l in unquoted)" "return any(HH_CALL.search(l) for l in unquoted) or True"
cmut C2-install_pi_required-dropped-from-ENTRY "install_pi_required|" ""
cmut C3-probe-disabled "ok, why = probe_hh(root, rel, timeout)" "ok, why = True, ''"
cmut C4-sha-check-disabled "if cls in ('INERT', 'LIVE') and r[2] != sha(p):" "if False:"
cmut C5-count-check-disabled "if counts[c] != n[c]:" "if False:"
cmut C6-baseline-membership-disabled "base.get(rel) != cls: bad.append" "False: bad.append"
cmut C7-src-propagation-disabled "if top or calls_any(files[rel][0], fn): hit = True; break" "pass"
cmut C8-stale-row-check-disabled "if rel not in seen: bad.append" "if False: bad.append"

# ── real-tree mutants: R1/R2 (census row edits) and one per HH family (drop hh_init from that file) ──────────
rmut() { # <label> <fragment> <sed-expression for a census copy>
    local c=$SB/cen-$1.tsv; sed "$3" "$DATA" > "$c"
    out=$(python3 -I "$CEN" --root "$ROOT" --census "$c" --baseline "$BASE" 2>&1); rc=$?
    if [ "$rc" -eq 1 ] && case "$out" in *"$2"*) true ;; *) false ;; esac; then ok "$1 killed ($2)"; else nok "$1 SURVIVED (rc=$rc): $(printf '%s' "$out" | head -c 200)"; fi
}
rmut R1-delete-round9-row "tests/install/test_round9.sh: candidate" '\#^tests/install/test_round9.sh\t#d'
rmut R2-relabel-round9-INERT "tests/install/test_round9.sh: class INERT but the file changed" 's#^\(tests/install/test_round9.sh\t\)HH\t-#\1INERT\t-#'
rmut R3-delete-pi-lib-row "tests/pi-constitution/lib.sh: candidate" '\#^tests/pi-constitution/lib.sh\t#d'
HHF=$(awk -F'\t' '!/^#/ && $2=="HH"{print $1}' "$DATA")
n=0
for f in $HHF; do
    n=$((n+1)); d=$SB/hhm$n; mkdir -p "$d/$(dirname "$f")"
    sed '/^[[:space:]]*hh_init\b/d' "$ROOT/$f" > "$d/$f"
    cmp -s "$ROOT/$f" "$d/$f" && { nok "H$n $f: the mutation did not apply (a no-op mutant proves nothing)"; continue; }
    printf '%s\n' "$f" > "$d/list"; awk -F'\t' '/^#(OWED|LIVE)_COUNT/ || $1==f' f="$f" "$DATA" > "$d/census.tsv"; : > "$d/baseline.txt"
    out=$(python3 -I "$CEN" --root "$d" --census "$d/census.tsv" --baseline "$d/baseline.txt" --list "$d/list" 2>&1); rc=$?
    if [ "$rc" -eq 1 ] && case "$out" in *"$f: class HH but it does not source"*) true ;; *) false ;; esac; then ok "H$n drop hh_init from $f -> detected"; else nok "H$n drop hh_init from $f SURVIVED (rc=$rc): $(printf '%s' "$out" | head -c 200)"; fi
done
[ "$n" -ge 8 ] && ok "every HH family was mutated (n=$n >= 8)" || nok "only $n HH families found"

printf 'test_hermetic_census: PASS %d FAIL %d\n' "$P" "$F"
[ "$F" -eq 0 ]
