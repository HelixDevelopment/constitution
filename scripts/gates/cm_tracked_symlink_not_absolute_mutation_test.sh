#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# =============================================================================
# cm_tracked_symlink_not_absolute_mutation_test.sh — paired §1.1 mutation test
# for CM-TRACKED-SYMLINK-NOT-ABSOLUTE (SC-01 link-authority ping-pong and SC-10
# host-baked tracked links; roadmap item CON-PENDING-SYMLINK-GATE-META).
# =============================================================================
# ── What a paired mutation test must prove ──────────────────────────────────
#   A gate that can never FAIL is decoration (§1.1, §11.4.115(F)). This test
#   builds a DISPOSABLE repository fixture, asserts the real gate PASSES on the
#   clean fixture (the anti-false-refusal half — a gate that refuses correct
#   state is a FAIL-bluff of equal severity, §11.4.201(1)), then injects one
#   defect per check and asserts THAT check — named by id, not by count —
#   flips to FAIL/BLIND and the gate stops exiting 0.
#
# ── Mutations ──────────────────────────────────────────────────────────────
#   M1  commit a tracked symlink with an ABSOLUTE target   -> TSA-A1 FAIL
#   M2  add a SECOND writer that hand-rolls `ln -sfn`      -> TSA-A4 FAIL
#   M3  restore a link primitive inside link_skills()      -> TSA-A5 FAIL
#   M4  drop the shared mechanism from the authority       -> TSA-A3 FAIL
#   M5  make the authority store ABSOLUTE text (the SC-01
#       defect itself: relative vs absolute)               -> TSA-A6 FAIL
#   M6  delete the delegation call                         -> TSA-A5 FAIL
#   M7  leave a STALE allow-list row (path not tracked)    -> TSA-A1 FAIL
#   M8  blind the extractor in the gate under test         -> TSA-A2 BLIND/FAIL,
#       i.e. a scan that cannot see can never read as clean
#
#   Part 4 (round 4, structural): the writer gate is FAIL-CLOSED and bash's OWN parser
#   is the tokenizer (no hand-written quote tracking). It never proves what a variable
#   holds: any code line that spells a link construct in a file naming a declared platform
#   destination FAILs unless a reviewed allow-list row (statement hash + count + whole-file
#   pin, or an instrument file hash, instrument paths only) covers it. Every reviewer mutant
#   of rounds 1-3 is a permanent case here.
#   Part 5 (round 4): the RESULT SCAN. Writers are EXECUTED in a sandbox HOME and the gate's
#   --result-scan mode must find the absolute link they left behind, whatever spelling made it. Tested (round 5; the counts are printed by the run itself, never typed here):
#   carriers, disguised-writer bodies, library / mechanism cases, odd-filename cases,
#   allow-list cases (generated from the gate's own --print-allow-candidates),
#   awk-failure modes (BLIND, never "no writer"), --root as last argument, awk parity
#   (gawk/mawk/busybox), gate-edit mutants (one rule broken per copy of the gate; every
#   round-4 reviewer mutant RG01-RG26 is a permanent mutant here), full-mode A9 mutants, an early-exit-pipe lint whose
#   self-check injects every spelling, and N=20 determinism.
#   Env: TSA_META_GATE=<path> runs the table against another gate (RED observation);
#        TSA_META_SKIP_FULL=1 skips the full (A6-A8) runs of Parts 1-3 (~6 min).
#
# ── Determinism (§11.4.50) ─────────────────────────────────────────────────
#   The gate is run N=3 times on the clean fixture and the CHECK lines plus the
#   exit code must be byte-identical across all three runs.
#
# Usage : bash scripts/gates/cm_tracked_symlink_not_absolute_mutation_test.sh
# Exit  : 0 META PASS (clean fixture green, every mutant killed)
#         1 META FAIL (a mutant survived, the clean fixture was refused, or the
#                     run was not deterministic)
# Deps  : bash, git, cp, sed, diff, mktemp. Every fixture lives under a temp
#         HOME of its own; the real repository and the real $HOME are never
#         written to (the installers are pointed at the fixture with --home).
# Xref  : §1.1 · §11.4.115(F) · §11.4.201(1)(7) · §11.4.273 · §11.4.50
# Classification: universal (§11.4.17)
# =============================================================================

set -uo pipefail

SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
REPO=$(cd -- "$SELF_DIR/../.." && pwd -P) || exit 2
GATE="${TSA_META_GATE:-$SELF_DIR/cm_tracked_symlink_not_absolute.sh}"
[ -f "$GATE" ] || { echo "META FAIL — gate not found: $GATE"; exit 1; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/cm_tsa_mut.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT INT TERM
export HOME="$TMP/home"
mkdir -p "$HOME"

bad=0
ok()  { printf 'ok   %s\n' "$*"; }
BAD() { printf 'BAD  %s\n' "$*"; bad=1; }

# ── fixture builder ────────────────────────────────────────────────────────
# build <dir> — a minimal but REAL repository: the real installers, the real
# library, the real data tables, the real entry points (for the A5 greps) and
# two real skills (so the authority can actually wire something).
build() {
    local d=$1
    mkdir -p "$d/scripts/gates" "$d/scripts/agent_extensions" "$d/scripts/skill_activation"
    cp -a "$REPO/skills" "$d/skills"
    cp -a "$REPO/plugins" "$d/plugins"
    cp -a "$REPO/scripts/portable_symlink_lib.sh" "$d/scripts/"
    cp -a "$REPO/scripts/install_cli_agent_plugins.sh" "$d/scripts/"
    cp -a "$REPO/scripts/setup.sh" "$REPO/scripts/update.sh" \
          "$REPO/scripts/post_update_hook.sh" "$d/scripts/"
    cp -a "$REPO/scripts/agent_extensions/." "$d/scripts/agent_extensions/"
    cp -a "$REPO/scripts/skill_activation/." "$d/scripts/skill_activation/"
    cp -a "$REPO/scripts/gates/tracked_symlink_absolute_allowlist.tsv" "$d/scripts/gates/"
    # A tracked RELATIVE link and a tracked ABSOLUTE fixture, exactly like the
    # real repository (scripts/release.sh + the dangling-link fixture).
    mkdir -p "$d/.pi/skills" "$d/fx"
    ln -s ../skills/constitution "$d/.pi/skills/constitution"
    ln -s /nonexistent/target/does/not/exist "$d/fx/dangling_link"
    # the REAL reviewed rows for the files this fixture copies (a row for an absent file is stale)
    local wl="$REPO/scripts/gates/tracked_symlink_writer_fixture_allowlist.tsv" rl rp
    : > "$d/scripts/gates/tracked_symlink_writer_fixture_allowlist.tsv"
    while IFS= read -r rl; do
        case "$rl" in '#'*|'') printf '%s\n' "$rl" >> "$d/scripts/gates/tracked_symlink_writer_fixture_allowlist.tsv"; continue ;; esac
        rp=$(printf '%s' "$rl" | cut -f2)
        [ -f "$d/$rp" ] && printf '%s\n' "$rl" >> "$d/scripts/gates/tracked_symlink_writer_fixture_allowlist.tsv"
    done < "$wl"
    printf '%s\t%s\n' "fx/dangling_link" "dangling fixture: must be an unresolvable path, never a host path" \
        > "$d/scripts/gates/tracked_symlink_absolute_allowlist.tsv"
    ( cd "$d" && git init -q . && git add -A >/dev/null 2>&1 \
        && git -c user.email=t@t -c user.name=t commit -qm fixture ) >/dev/null 2>&1
}

check_of() { # <gate-log> <check-id> -> PASS|FAIL|BLIND|SKIP|ABSENT
    awk -F'\t' -v id="$2" '$1=="CHECK" && $2==id {print $3; f=1} END{if(!f) print "ABSENT"}' "$1"
}
gate_run() { # <root> <log> -> exit code
    bash "$GATE" --root "$1" --quiet > "$2" 2>&1
    return $?
}

FIX="$TMP/base"
build "$FIX"

if [ "${TSA_META_SKIP_FULL:-0}" != 1 ]; then
# ── Part 1: the clean fixture must PASS (anti-false-refusal) ────────────────
gate_run "$FIX" "$TMP/clean.log"; rc=$?
if [ "$rc" -eq 0 ] && [ "$(tail -n 1 "$TMP/clean.log")" = "$(printf 'VERDICT\tCM-TRACKED-SYMLINK-NOT-ABSOLUTE\tPASS')" ]; then
    ok "clean fixture: gate PASSes (exit 0) — it does not refuse the correct state"
else
    BAD "clean fixture: gate did not PASS (exit $rc)"; sed 's/^/     /' "$TMP/clean.log"
fi
for id in TSA-A0-INSTRUMENTS TSA-A1-NO-ABSOLUTE-LINK TSA-A2-CONTROL-NEEDLE TSA-A3-ONE-MECHANISM \
          TSA-A4-ONE-WRITER TSA-A5-DELEGATION TSA-A6-NO-FLIP TSA-A7-DIFFER-SELF-VALID; do
    [ "$(check_of "$TMP/clean.log" "$id")" = PASS ] || BAD "clean fixture: $id did not PASS"
done

# ── Part 2: determinism N=3 ────────────────────────────────────────────────
for i in 1 2 3; do gate_run "$FIX" "$TMP/det$i.log" >/dev/null 2>&1; echo "rc=$?" >> "$TMP/det$i.rc"; done
if cmp -s "$TMP/det1.log" "$TMP/det2.log" && cmp -s "$TMP/det1.log" "$TMP/det3.log" \
   && cmp -s "$TMP/det1.rc" "$TMP/det2.rc" && cmp -s "$TMP/det1.rc" "$TMP/det3.rc"; then
    ok "determinism: N=3 runs produced byte-identical CHECK lines and exit codes"
else
    BAD "determinism: the three runs disagree"; { diff "$TMP/det1.log" "$TMP/det2.log" || true; } > "$TMP/dd.txt"; sed -n '1,5p' "$TMP/dd.txt" | sed 's/^/     /'
fi

# ── Part 3: mutants ────────────────────────────────────────────────────────
# Each mutant: fresh copy of the clean fixture, one targeted edit, then assert
# (a) the gate no longer exits 0 and (b) the NAMED check flipped.
mutant() { # <label> <check-id> <expected-status> <shell-snippet operating in $M>
    local label=$1 cid=$2 want=$3 snippet=$4
    local M="$TMP/mut-$label"
    cp -a "$FIX" "$M"
    ( cd "$M" && eval "$snippet" ) || { BAD "$label: mutation did not apply"; return; }
    gate_run "$M" "$TMP/$label.log"; local mrc=$?
    local got; got=$(check_of "$TMP/$label.log" "$cid")
    if [ "$mrc" -eq 0 ]; then
        BAD "$label: gate still exited 0 — mutation SURVIVED"; sed 's/^/     /' "$TMP/$label.log"; return
    fi
    if [ "$got" = "$want" ]; then
        ok "$label: $cid -> $got (gate exit $mrc)"
    else
        BAD "$label: $cid reported '$got', expected '$want' (gate exit $mrc)"
        sed 's/^/     /' "$TMP/$label.log"
    fi
}

# M1 — the SC-10 defect itself: a tracked, host-baked absolute link.
mutant M1-absolute-tracked-link TSA-A1-NO-ABSOLUTE-LINK FAIL '
    rm -f .pi/skills/constitution
    ln -s /home/somebody/elsewhere/skills/constitution .pi/skills/constitution
    git add -A .pi >/dev/null 2>&1'

# M2 — the SC-01 defect: a SECOND writer that hand-rolls the link text.
mutant M2-second-writer TSA-A4-ONE-WRITER FAIL '
    cat > scripts/install_links_copycat.sh <<EOF
#!/usr/bin/env bash
# a second author of the same .claude/skills destination
dst=\"\${1:-.}/.claude/skills\"
mkdir -p \"\$dst\"
for s in skills/*/; do [ -f \"\$s/SKILL.md\" ] || continue
  ln -sfn \"\$(cd \"\$s\" && pwd)\" \"\$dst/\$(basename \"\$s\")\"
done
EOF
    chmod +x scripts/install_links_copycat.sh'

# M3 — reinstate the old in-installer link creation (delegation removed).
mutant M3-link-skills-writes-again TSA-A5-DELEGATION FAIL '
    python3 - <<EOF
import re,io
p="scripts/install_cli_agent_plugins.sh"
s=open(p).read()
s=s.replace("  out=\"\$(\"\${cmd[@]}\" 2>&1)\" || rc=\$?",
            "  mkdir -p \"\$skills_dst\"; ln -sfn \"\$skills_src\" \"\$skills_dst/probe\"\n  out=\"\$(\"\${cmd[@]}\" 2>&1)\" || rc=\$?",1)
open(p,"w").write(s)
EOF'

# M4 — the authority stops going through the one mechanism.
mutant M4-authority-skips-mechanism TSA-A3-ONE-MECHANISM FAIL '
    sed -i "s|portable_symlink_lib\\.sh|portable_link_rule_v2.sh|g" scripts/agent_extensions/install_agent_extensions.sh'

# M5 — THE SC-01 MECHANISM: the authority stores ABSOLUTE text again, so the
# two installers would once more disagree on the stored target.
mutant M5-authority-stores-absolute TSA-A8-FIXTURE-LINKS-PORTABLE FAIL '
    sed -i "s|if ! hc_ln_relative \"\$src\" \"\$target\" 2>/dev/null; then|if ! ln -sfn \"\$src\" \"\$target\" 2>/dev/null; then|" \
        scripts/agent_extensions/install_agent_extensions.sh'

# M6 — delegation call deleted outright.
mutant M6-delegation-call-deleted TSA-A5-DELEGATION FAIL '
    sed -i "s|agent_extensions/install_agent_extensions.sh|agent_extensions/somewhere_else.sh|g" \
        scripts/install_cli_agent_plugins.sh'

# M7 — a stale exemption (allow-list row naming a path nobody tracks).
mutant M7-stale-allowlist-row TSA-A1-NO-ABSOLUTE-LINK FAIL '
    printf "%s\t%s\n" "fx/ghost_link" "stale exemption" >> scripts/gates/tracked_symlink_absolute_allowlist.tsv'

# M8 — INSTRUMENT MUTANT: blind the gate's own absolute-target extractor and
# prove the resulting zero cannot read as clean. The mutation is applied to a
# COPY of the gate (the real one is never edited) and run against the clean
# fixture: every recorded target is relative, so a blinded extractor reports
# "no absolute links" — and the control needle (A2) must fail closed on it.
GATE_BLIND="$TMP/gate-blind.sh"
cp "$GATE" "$GATE_BLIND"
python3 - "$GATE_BLIND" <<'EOF'
import sys
p = sys.argv[1]
s = open(p).read()
want = 'case "$t" in /*) printf'
if want not in s:
    sys.exit(3)
open(p, "w").write(s.replace(want, 'case "$t" in "/never/") printf'))  # every extractor copy (A1 and the A9 result scan)
EOF
if [ $? -ne 0 ]; then
    BAD "M8-blind-extractor: could not blind the extractor (pattern not found) — the mutation did not apply"
else
    bash "$GATE_BLIND" --root "$FIX" --quiet > "$TMP/M8.log" 2>&1; m8rc=$?
    m8got=$(check_of "$TMP/M8.log" TSA-A2-CONTROL-NEEDLE)
    m8a1=$(check_of "$TMP/M8.log" TSA-A1-NO-ABSOLUTE-LINK)
    if [ "$m8rc" -eq 0 ]; then
        BAD "M8-blind-extractor: a BLINDED scan still exited 0 — a blind instrument read as clean"
    elif [ "$m8got" = BLIND ] && [ "$m8a1" = PASS ]; then
        ok "M8-blind-extractor: the blinded extractor reports A1=PASS (its vacuous zero) and A2=$m8got, so the gate exits $m8rc — the needle is what stops a blind zero from reading as clean"
    else
        BAD "M8-blind-extractor: A1=$m8a1 A2=$m8got (exit $m8rc) — expected A1=PASS with A2=BLIND"
        sed 's/^/     /' "$TMP/M8.log"
    fi
fi

fi  # TSA_META_SKIP_FULL

# ── Part 4: the fail-closed writer classifier (A3/A4/A5), proven by property ──
# round 3/4. The gate does NOT prove what a variable
# holds; it flags EVERY code line that spells a link construct in a file that
# names a declared platform destination, and only a reviewed allow-list row (exact
# statement hash + count, or an instrument file hash) exempts one. So the tests
# are PROPERTIES of that rule, not an inventory of shapes:
#   car  CARRIER  looks like a writer but is not: the gate must stay green
#                 (static run rc 3 = SKIP, A3/A4/A5 PASS)          §11.4.201(1)
#   mut  MUTANT   a real writer, a bad exemption or a blinded instrument: the NAMED
#                 check must FAIL (or the gate must go BLIND, rc 2)
# Then every classifier/allow-list RULE is broken in a COPY of the gate (gate-edit
# mutants G*) and the case that depends on it must flip. All runs use --static-only
# against the one fixture repository, restored after every case.
sgate() { # <gate> <log> [extra args...] -> rc
    local g=$1 l=$2; shift 2
    bash "$g" --root "$FIX" --quiet --static-only "$@" > "$l" 2>&1
}
reset_fix() { git -C "${FIX:?}" checkout -q -- . 2>/dev/null; git -C "${FIX:?}" clean -fdq 2>/dev/null; }
verdict_of() { awk -F'\t' '$1=="VERDICT"{print $3}' "$1"; }

# eval_want <want> <log> <rc> — 0 when the run matches the expectation.
#   PASS        static run clean: rc 3, A3/A4/A5 PASS
#   FAIL:<chk>  rc 1 and that check FAIL (A3|A4|A5)
#   BLIND       rc 2 and the verdict BLIND
eval_want() {
    local want=$1 log=$2 rc=$3
    case "$want" in
        PASS) [ "$rc" -eq 3 ] && [ "$(check_of "$log" TSA-A3-ONE-MECHANISM)" = PASS ] \
              && [ "$(check_of "$log" TSA-A4-ONE-WRITER)" = PASS ] && [ "$(check_of "$log" TSA-A5-DELEGATION)" = PASS ] ;;
        FAIL:A3) [ "$rc" -eq 1 ] && [ "$(check_of "$log" TSA-A3-ONE-MECHANISM)" = FAIL ] ;;
        FAIL:A4) [ "$rc" -eq 1 ] && [ "$(check_of "$log" TSA-A4-ONE-WRITER)" = FAIL ] ;;
        FAIL:A5) [ "$rc" -eq 1 ] && [ "$(check_of "$log" TSA-A5-DELEGATION)" = FAIL ] ;;
        BLIND) [ "$rc" -eq 2 ] && [ "$(verdict_of "$log")" = BLIND ] ;;
        *) return 2 ;;
    esac
}

# ── case table ───────────────────────────────────────────────────────────────
# A body case becomes scripts/zz_<label>.sh with the preamble D="$HOME/.claude/skills"
# (so the file NAMES a declared destination) unless its kind is nd/mnd.
mkdir -p "$TMP/cases"
declare -A WANT=() KIND=()
LABELS=()
parse_cases() {
    local line cur="" kind want
    while IFS= read -r line; do
        case "$line" in
            '@@ '*) set -- ${line#@@ }; kind=$1; cur=$2; want=$3
                    WANT[$cur]=$want; KIND[$cur]=$kind; LABELS+=("$cur"); : > "$TMP/cases/$cur" ;;
            *) [ -z "$cur" ] || printf '%s\n' "$line" >> "$TMP/cases/$cur" ;;
        esac
    done
}
parse_cases <<'CASES'
@@ b C01_comment_full_line PASS
# ln -s a "$D/x"   a prose line only
@@ b C02_comment_after_code PASS
echo ok   # ln -s a "$D/x"
@@ b C03_variable_named_like PASS
lnk=1; ln_x=2; line=3; echo "$lnk$ln_x$line"; for a in "$@"; do echo "$a"; done
@@ b C04_lib_sourced_and_called PASS
. "$(dirname "$0")/portable_symlink_lib.sh"
hc_ln_relative a "$D/x"
@@ b C05_lib_via_variable PASS
L="$HERE/scripts/portable_symlink_lib.sh"
. "$L"
hc_ln_relative a "$D/x"
@@ b C06_hc_named_in_string_only PASS
echo "hc_ln_relative and hc_want_relative are described here, not called"
@@ b C07_comment_ending_backslash PASS
# a comment ending in a backslash must not swallow the next line \
echo next
@@ nd M51_dest_split_by_quotes FAIL:A4
ln -s a "$HOME/.cla""ude/skills/x"
@@ nd C08_no_destination_named PASS
echo "this file names no platform destination"
@@ b M01_plain_ln FAIL:A4
ln -s a "$D/x"
@@ b M02_scratch_looking FAIL:A4
S=$(mktemp -d); mkdir -p "$S/.claude/skills"; ln -s a "$S/.claude/skills/x"
@@ b M03_var_reassigned FAIL:A4
S=$(mktemp -d); S=/home/someone; ln -s a "$S/.claude/skills/x"
@@ b M04_function_sets_root FAIL:A4
setroot() { S=/home/someone; }; S=$(mktemp -d); setroot; ln -s a "$S/x"
@@ b M05_printf_v FAIL:A4
printf -v S '%s' "$HOME"; ln -s a "$S/.claude/skills/x"
@@ b M06_nameref FAIL:A4
declare -n R=HOME; ln -s a "$R/.claude/skills/x"
@@ b M07_eval FAIL:A4
eval "$CMD"
@@ b M08_export_tmpdir FAIL:A4
export TMPDIR=$HOME; T=$(mktemp -d); ln -s a "$T/x"
@@ b M09_array_element FAIL:A4
A=("$HOME"); ln -s a "${A[0]}/.claude/skills/x"
@@ b M10_dotdot_climb FAIL:A4
S=$(mktemp -d); ln -s a "$S/../../../.claude/skills/x"
@@ b M11_redirect_word FAIL:A4
ln -s a b > "$D/x"
@@ b M12_redirect_fd FAIL:A4
ln -s a b 2> "$D/x" > /dev/null
@@ b M13_redirect_append FAIL:A4
ln -s a b >> "$D/log"
@@ b M14_combined_option FAIL:A4
ln -sS.bak a "$D/x"
@@ b M15_target_directory_long FAIL:A4
ln --target-directory="$D" a
@@ b M16_sym_abbrev FAIL:A4
ln --sym a "$D/x"
@@ b M17_fs FAIL:A4
ln -fs a "$D/x"
@@ b M18_abs_path FAIL:A4
/bin/ln -s a "$D/x"
@@ b M19_backslash_ln FAIL:A4
\ln -s a "$D/x"
@@ b M20_quoted_ln FAIL:A4
"ln" -s a "$D/x"
@@ b M21_sudo_var FAIL:A4
$SUDO ln -s a "$D/x"
@@ b M22_busybox FAIL:A4
busybox ln -s a "$D/x"
@@ b M23_one_line_function FAIL:A4
function f { ln -s a "$D/x"; }; f
@@ b M24_sudo_sh_c FAIL:A4
sudo sh -c 'ln -s a "$1"' _ "$D/x"
@@ b M25_time_p FAIL:A4
time -p ln -s a "$D/x"
@@ b M26_xargs_sh_c FAIL:A4
printf '%s\n' a | xargs sh -c 'ln -s "$0" "$1"' "$D/x"
@@ b M27_command_ln FAIL:A4
command ln -s a "$D/x"
@@ b M28_env_ln FAIL:A4
env ln -s a "$D/x"
@@ b M29_split_quotes FAIL:A4
l""n -s a "$D/x"
@@ b M30_single_quote_split FAIL:A4
'l'n -s a "$D/x"
@@ b M31_backslash_inside FAIL:A4
l\n -s a "$D/x"
@@ b M32_ifs_separated FAIL:A4
ln${IFS}-s${IFS}a${IFS}"$D/x"
@@ b M33_ansi_c_escape FAIL:A4
$'\x6c\x6e' -s a "$D/x"
@@ b M34_cp_s FAIL:A4
cp -s a "$D/x"
@@ b M35_cp_symbolic_long FAIL:A4
cp --symbolic-link a "$D/x"
@@ b M36_python_symlink FAIL:A4
python3 -c 'import os; os.symlink("a", "b")'
@@ b M37_node_symlink FAIL:A4
node -e 'require("fs").symlinkSync("a","b")'
@@ b M38_perl_symlink FAIL:A4
perl -e 'symlink("a","b")'
@@ b M39_sh_c_variable FAIL:A4
sh -c "$CMD"
@@ b M40_continued_line FAIL:A4
ln \
  -s a "$D/x"
@@ b M41_hardlink FAIL:A4
ln a "$D/x"
@@ b M42_message_with_ln FAIL:A4
echo "run: ln -s a $D/x"
@@ b M43_subshell FAIL:A4
( ln -s a "$D/x" )
@@ b M44_command_substitution FAIL:A4
x=$(ln -s a "$D/x")
@@ b M45_after_and FAIL:A4
true && ln -s a "$D/x"
@@ b M46_pipeline_tail FAIL:A4
echo a | ln -s /dev/stdin "$D/x"
@@ b M47_comment_then_code_same_line FAIL:A4
echo ok; ln -s a "$D/x"   # prose
@@ b M48_comment_ending_backslash_then_ln FAIL:A4
# a comment ending in a backslash must NOT hide the next line \
ln -s a "$D/x"
@@ b M49_here_string FAIL:A4
ln -s a "$D/x" <<< "x"
@@ b M50_case_arm FAIL:A4
case "$1" in a) ln -s a "$D/x" ;; esac
@@ b M52_r01_multiline_string_hides_ln FAIL:A4
: '
# '; ln -sfn /abs/src "$D/x"
@@ b M53_r02_dollar_paren_quote_desync FAIL:A4
y=$(echo ")" " #"); ln -sfn /abs/src "$D/x"
@@ b M54_r03_ansi_c_escaped_quote FAIL:A4
x=$'it\'s  # '; ln -sfn /abs/src "$D/x"
@@ b M55_r04_backslash_newline_inside_ln FAIL:A4
l\
n -sfn /abs/src "$D/x"
@@ nd M56_r06_double_slash_destination FAIL:A4
ln -sfn /abs/src "$HOME/.claude//skills/x"
@@ nd M57_r06b_dot_segment_destination FAIL:A4
ln -sfn /abs/src "$HOME/.claude/./skills/x"
@@ b M58_r10_cp_a_copies_links FAIL:A4
cp -a "$PWD/.pi/skills/." "$D/"
@@ b M59_r10b_rsync_a FAIL:A4
rsync -a "$PWD/links/" "$D/"
@@ b M60_r10c_tar_extract FAIL:A4
tar -xf links.tar -C "$D"
@@ b M61_r11_bash_c_dashdash_var FAIL:A4
bash -c -- "$CMD" _ "$D/x"
@@ b M62_r11b_sh_c_prefixed_var FAIL:A4
sh -c ": ; $CMD" _ "$D/x"
@@ b M63_r11c_source_process_substitution FAIL:A4
source <(printf '%s\n' "$CMD")
@@ b M64_early_brace_escape FAIL:A4
}
ln -s a "$D/x"
f() { :
@@ b M65_python_c_variable FAIL:A4
python3 -c "$CODE"
@@ b M66_cp_long_archive FAIL:A4
cp --archive "$PWD/links/." "$D/"
@@ b M70_cp_preserve_links FAIL:A4
cp --preserve=links "$PWD/links/x" "$D/x"
@@ b M71_raw_ansi_c_ln FAIL:A4
if true; then $'\x6c\x6e' -s a "$D/x"
@@ b M67_cp_no_dereference FAIL:A4
cp --no-dereference "$PWD/links/x" "$D/x"
@@ b M68_unparsable_file_with_ln FAIL:A4
if true; then ln -s a "$D/x"
@@ b M69_heredoc_body_text_is_flagged_failclosed FAIL:A4
cat <<'TXT'
ln -s a b is only text in a heredoc body here
TXT
@@ b C09_reads_links_only PASS
printf 'link count: %s\n' "$(find "$D" -type l | wc -l)"
@@ b C10_word_unlinked_in_comment PASS
echo "unlinked: $D"   # an 'unlink' mention and 'ln' in prose
@@ b C11_ln_as_dash_suffix_is_flagged_failclosed FAIL:A4
printf '%s\n' "a-ln-b" "x.ln"
@@ b N01_declare_override_escape FAIL:A4
}
declare() { printf '%s\n' 'x() { :; }'; }
l""n -s a "$D/x"
f() { :
@@ b N02_alias_brace_escape FAIL:A4
}
alias declare=:
ln -s a "$D/x"
f() { :
@@ b N03_override_relpath_after_lib FAIL:A3
. "$HERE/portable_symlink_lib.sh"
if :; then hc_relpath() { printf '%s\n' "$1"; }; fi   # inside an `if` so the whole-tree definition scan does not see this meta-test as a second definition
hc_ln_relative a "$D/x"
@@ b N04_cp_r_copies_links FAIL:A4
cp -r "$PWD/links/." "$D/"
@@ b N05_cp_capital_r FAIL:A4
cp -R "$PWD/links/." "$D/"
@@ b N06_cp_long_recursive FAIL:A4
cp --recursive "$PWD/links/." "$D/"
@@ b N07_cp_archive_glued_var FAIL:A4
cp -a"$E" "$PWD/links/." "$D/"
@@ b N08_cp_long_archive_glued_var FAIL:A4
cp --archive"$E" "$PWD/links/." "$D/"
@@ b N09_cp_noderef_glued_then_r FAIL:A4
cp --no-dereference"$E" -r "$PWD/links/." "$D/"
@@ b N10_cpio_extract FAIL:A4
cpio -id < links.cpio
@@ b N11_unzip_extract FAIL:A4
unzip -o links.zip -d "$D"
@@ b N12_checkout_index FAIL:A4
git checkout-index -a --prefix="$D/"
@@ b N13_systemd_tmpfiles FAIL:A4
systemd-tmpfiles --create tmpfiles.conf
@@ b N14_bsdtar_extract FAIL:A4
bsdtar -xf links.tar -C "$D"
@@ b N15_git_apply FAIL:A4
git apply links.patch
@@ b N16_patch_apply FAIL:A4
patch -p1 < links.patch
@@ b N17_bash_here_string FAIL:A4
bash <<< "$CMD"
@@ b N18_shell_var_dash_c FAIL:A4
"$SHELL" -c "$CMD"
@@ b N19_bash_process_substitution FAIL:A4
bash <(printf '%s\n' "$CMD")
@@ b N20_pipe_into_bash FAIL:A4
printf '%s\n' "$CMD" | bash
@@ b N21_sh_heredoc_program FAIL:A4
sh <<EOT
echo hi
EOT
@@ b N22_python_heredoc_symlink_body FAIL:A4
python3 - "$1" <<EOT
import os, sys
os.symlink(sys.argv[1], sys.argv[2])
EOT
@@ b N23_raw_ansi_c_u_escape FAIL:A4
if true; then $'\u6c\u6e' -s a "$D/x"
@@ b N24_raw_ansi_c_big_u_escape FAIL:A4
if true; then $'\U0000006c\U0000006e' -s a "$D/x"
@@ b C20_cp_force PASS
cp -f "$PWD/a" "$PWD/b"
@@ b C21_cp_pv PASS
cp -pv "$PWD/a" "$PWD/b"
@@ b C22_cp_dashdash PASS
cp -- "$PWD/a" "$PWD/b"
@@ b C23_install_d PASS
install -d "$PWD/x"
@@ b C24_python_heredoc_plain PASS
python3 - "$1" <<'PY'
print(1)
PY
@@ b C25_tr_c PASS
printf %s "$a" | tr -c a-z '?'
@@ b C26_cp_force_verbose PASS
cp --force --verbose "$PWD/a" "$PWD/b"
@@ b C27_cat_heredoc_script_file PASS
cat > "$PWD/clean.sh" <<'EOF2'
#!/usr/bin/env bash
echo hi
EOF2
@@ b NC1_cp_r_docs_copy_accepted_false_refusal FAIL:A4
cp -r "$PWD/docs" "$PWD/docs_copy"
CASES

# write_body <label> — materialise a body case in the fixture.
write_body() {
    local l=$1 f="$FIX/scripts/zz_$1.sh"
    mkdir -p "$FIX/scripts"
    { printf '#!/usr/bin/env bash\n'
      [ "${KIND[$l]}" = nd ] || printf 'D="$HOME/.claude/skills"\n'
      cat "$TMP/cases/$l"; } > "$f"
}
# run_label <gate> <label> -> sets RUN_LOG, RUN_RC
run_label() {
    local g=$1 l=$2
    reset_fix
    write_body "$l"
    RUN_LOG="$TMP/run_$l.log"
    sgate "$g" "$RUN_LOG"; RUN_RC=$?
}

nmut=0; ncar=0
for l in "${LABELS[@]}"; do
    run_label "$GATE" "$l"
    if eval_want "${WANT[$l]}" "$RUN_LOG" "$RUN_RC"; then
        ok "$l: want ${WANT[$l]} (rc $RUN_RC)"
    else
        BAD "$l: expected ${WANT[$l]}, got rc $RUN_RC / A3=$(check_of "$RUN_LOG" TSA-A3-ONE-MECHANISM) A4=$(check_of "$RUN_LOG" TSA-A4-ONE-WRITER)"
    fi
    case "${WANT[$l]}" in PASS) ncar=$((ncar+1)) ;; *) nmut=$((nmut+1)) ;; esac
done

# ── structural cases (need more than one file or an edited data file) ────────
STRUCT=()
add_struct() { STRUCT+=("$1|$2"); }   # label|want
add_struct L01_forked_library_basename FAIL:A3
s_L01_forked_library_basename() { mkdir -p "$FIX/scripts/lib2"; printf '%s\n' '#!/usr/bin/env bash' ': a second file with the library name, defining nothing' > "$FIX/scripts/lib2/portable_symlink_lib.sh"; }
add_struct L02_second_definition_of_rule FAIL:A3
s_L02_second_definition_of_rule() { printf '%s\n' '#!/usr/bin/env bash' '. "$HERE/portable_symlink_lib.sh"' 'hc_ln_relative() { :; }' > "$FIX/scripts/zz_fndef.sh"; }
add_struct L03_rooted_library_path FAIL:A3
s_L03_rooted_library_path() { printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' '. /opt/x/portable_symlink_lib.sh' 'hc_ln_relative a "$D/x"' > "$FIX/scripts/zz_rooted.sh"; }
add_struct L04_home_rooted_library_path FAIL:A3
s_L04_home_rooted_library_path() { printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' '. "$HOME/x/portable_symlink_lib.sh"' 'hc_ln_relative a "$D/x"' > "$FIX/scripts/zz_homerooted.sh"; }
add_struct L05_same_basename_hop FAIL:A3
s_L05_same_basename_hop() {
    mkdir -p "$FIX/scripts/a" "$FIX/scripts/b"
    printf '%s\n' '#!/usr/bin/env bash' ': nothing' > "$FIX/scripts/a/helper_lib.sh"
    printf '%s\n' '#!/usr/bin/env bash' '. "$HERE/portable_symlink_lib.sh"' > "$FIX/scripts/b/helper_lib.sh"
    printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' '. "$HERE/helper_lib.sh"' 'hc_ln_relative a "$D/x"' > "$FIX/scripts/zz_hop.sh"; }
add_struct L06_hop_that_does_not_source_lib FAIL:A3
s_L06_hop_that_does_not_source_lib() {
    printf '%s\n' '#!/usr/bin/env bash' ': a helper that never sources the library' > "$FIX/scripts/zz_helper_lib.sh"
    printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' '. "$HERE/zz_helper_lib.sh"' 'hc_ln_relative a "$D/x"' > "$FIX/scripts/zz_hop2.sh"; }
add_struct L07_unique_hop_carrier PASS
s_L07_unique_hop_carrier() {
    printf '%s\n' '#!/usr/bin/env bash' '. "$HERE/portable_symlink_lib.sh"' > "$FIX/scripts/zz_helper_lib.sh"
    printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' '. "$HERE/zz_helper_lib.sh"' 'hc_ln_relative a "$D/x"' > "$FIX/scripts/zz_hop3.sh"; }
add_struct L08_forked_library_name_sourced FAIL:A3
s_L08_forked_library_name_sourced() { printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' '. "$HERE/legacy_portable_symlink_lib.sh"' 'hc_ln_relative a "$D/x"' > "$FIX/scripts/zz_legacy.sh"; }
add_struct L09_mention_only_of_library FAIL:A3
s_L09_mention_only_of_library() { printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' '# . portable_symlink_lib.sh' 'hc_ln_relative a "$D/x"' > "$FIX/scripts/zz_mention.sh"; }
add_struct FN01_filename_with_spaces FAIL:A4
s_FN01_filename_with_spaces() { printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' 'ln -s a "$D/x"' > "$FIX/scripts/zz sp ace.sh"; }
add_struct FN02_filename_with_newline FAIL:A4
s_FN02_filename_with_newline() { printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' 'ln -s a "$D/x"' > "$FIX/scripts/zz"$'\n'"nl.sh"; }
add_struct FN03_filename_with_quote_and_glob FAIL:A4
s_FN03_filename_with_quote_and_glob() { printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' 'ln -s a "$D/x"' > "$FIX/scripts/zz'q*?.sh"; }
add_struct FN04_writer_under_mcp FAIL:A4
s_FN04_writer_under_mcp() { mkdir -p "$FIX/mcp/x"; printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' 'ln -s a "$D/x"' > "$FIX/mcp/x/w.sh"; }
add_struct FN05_writer_deep_directory FAIL:A4
s_FN05_writer_deep_directory() { mkdir -p "$FIX/scripts/a/b/c/d"; printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' 'ln -s a "$D/x"' > "$FIX/scripts/a/b/c/d/w.sh"; }
add_struct L10_r05_cross_file_helper FAIL:A4
s_L10_r05_cross_file_helper() {
    mkdir -p "$FIX/scripts/lib"
    printf '%s\n' '#!/usr/bin/env bash' 'mklink() { ln -sfn "$1" "$2"; }' > "$FIX/scripts/lib/zz_fsutil.sh"
    printf '%s\n' '#!/usr/bin/env bash' '. "$(dirname "$0")/lib/zz_fsutil.sh"' 'mklink "$PWD/skills/constitution" "$HOME/.claude/skills/constitution"' > "$FIX/scripts/zz_r05.sh"; }
add_struct L11_r08_forked_library_under_plugins FAIL:A3
s_L11_r08_forked_library_under_plugins() {
    mkdir -p "$FIX/plugins/zz"
    printf '%s\n' '#!/usr/bin/env bash' 'hc_ln_relative() { ln -sfn "$(readlink -f "$1")" "$2"; }' 'hc_want_relative() { readlink -f "$1"; }' > "$FIX/plugins/zz/portable_symlink_lib.sh"
    printf '%s\n' '#!/usr/bin/env bash' 'HERE=$(cd "$(dirname "$0")" && pwd)' 'D="$HOME/.claude/skills"' '. "$HERE/../plugins/zz/portable_symlink_lib.sh"' 'hc_ln_relative "$PWD/skills/constitution" "$D/constitution"' > "$FIX/scripts/zz_r08.sh"; }
add_struct L12_r08b_forked_library_at_repo_root FAIL:A3
s_L12_r08b_forked_library_at_repo_root() {
    printf '%s\n' '#!/usr/bin/env bash' 'hc_ln_relative() { ln -sfn "$(readlink -f "$1")" "$2"; }' > "$FIX/portable_symlink_lib.sh"
    printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' '. "$(dirname "$0")/../portable_symlink_lib.sh"' 'hc_ln_relative "$PWD/skills/constitution" "$D/constitution"' > "$FIX/scripts/zz_r08b.sh"; }
add_struct L13_r13_helper_link_then_mv FAIL:A4
s_L13_r13_helper_link_then_mv() {
    mkdir -p "$FIX/scripts/lib"
    printf '%s\n' '#!/usr/bin/env bash' 'mk_tmp_link() { local t; t=$(mktemp -u); ln -s "$1" "$t"; printf "%s\n" "$t"; }' > "$FIX/scripts/lib/zz_mk.sh"
    printf '%s\n' '#!/usr/bin/env bash' '. "$(dirname "$0")/lib/zz_mk.sh"' 'mv "$(mk_tmp_link /abs/src)" "$HOME/.claude/skills/x"' > "$FIX/scripts/zz_r13.sh"; }
add_struct L14_library_content_changed_since_review FAIL:A3
s_L14_library_content_changed_since_review() { printf '%s\n' ': an unreviewed edit of the one library' >> "$FIX/scripts/portable_symlink_lib.sh"; }
add_struct L15_library_pin_row_removed FAIL:A3
s_L15_library_pin_row_removed() { sed -i '/^lib\t/d' "$FIX/scripts/gates/tracked_symlink_writer_fixture_allowlist.tsv"; }
add_struct L16_helper_two_hops_deep FAIL:A4
s_L16_helper_two_hops_deep() {
    mkdir -p "$FIX/scripts/lib"
    printf '%s\n' '#!/usr/bin/env bash' 'mklink() { ln -sfn "$1" "$2"; }' > "$FIX/scripts/lib/zz_leaf.sh"
    printf '%s\n' '#!/usr/bin/env bash' '. "$(dirname "$0")/zz_leaf.sh"' > "$FIX/scripts/lib/zz_mid.sh"
    printf '%s\n' '#!/usr/bin/env bash' '. "$(dirname "$0")/lib/zz_mid.sh"' 'mklink a "$HOME/.claude/skills/x"' > "$FIX/scripts/zz_two.sh"; }
add_struct DT01_empty_destination_table BLIND
s_DT01_empty_destination_table() { printf '%s\n' '# nothing declared' > "$FIX/scripts/agent_extensions/platforms.tsv"; }
add_struct DT02_missing_destination_table BLIND
s_DT02_missing_destination_table() { rm -f "$FIX/scripts/agent_extensions/platforms.tsv"; }
add_struct WL01_writer_allowlist_unreadable_row_kind FAIL:A4
s_WL01_writer_allowlist_unreadable_row_kind() { printf 'bogus\tscripts/setup.sh\t%064d\t1\twhy\n' 0 >> "$FIX/scripts/gates/tracked_symlink_writer_fixture_allowlist.tsv"; }

# round 5: structural cases from the round-4 review (RG01-RG26 and friends)
add_struct N30_chain3_helpers_unreviewed FAIL:A4
add_struct N31_chain4_helpers_unreviewed FAIL:A4
add_struct N32_lib_row_other_path FAIL:A3
add_struct N33_lib_row_duplicated FAIL:A4
add_struct N34_helper_stmt_rows_reviewed PASS
add_struct N35_relocation_helper_removed FAIL:A4
add_struct N36_function_keyword_fork FAIL:A3
add_struct N37_function_brace_fork FAIL:A3
add_struct N38_want_only_fork FAIL:A3
add_struct N39_mixed_stmt_then_file_rows FAIL:A4
add_struct N40_duplicate_pin_row_bogus_first FAIL:A4
w() { mkdir -p "$(dirname "$FIX/$1")"; cat > "$FIX/$1"; }
ALW="scripts/gates/tracked_symlink_writer_fixture_allowlist.tsv"
tsa_chain() { local n=$1 p=zc$1 i
  for i in $(seq 1 "$n"); do
    if [ "$i" -lt "$n" ]; then printf '%s\n' '#!/usr/bin/env bash' ". \"\$(dirname \"\${BASH_SOURCE[0]}\")/${p}_h$((i+1)).sh\"" | w "scripts/lib/${p}_h$i.sh"
    else printf '%s\n' '#!/usr/bin/env bash' 'mkc() { ln -sfn "$1" "$2"; }' | w "scripts/lib/${p}_h$i.sh"; fi
  done
  printf '%s\n' '#!/usr/bin/env bash' ". \"\$(dirname \"\$0\")/lib/${p}_h1.sh\"" 'mkc /abs/src/chain "$HOME/.claude/skills/x"' | w "scripts/zz_${p}.sh"; }
s_N30_chain3_helpers_unreviewed() { tsa_chain 3; }
s_N31_chain4_helpers_unreviewed() { tsa_chain 4; }
s_N32_lib_row_other_path() { sed -i 's|^lib\tscripts/portable_symlink_lib.sh\t|lib\tscripts/setup.sh\t|' "$FIX/$ALW"; }
s_N33_lib_row_duplicated() { grep -P '^lib\t' "$FIX/$ALW" > "$TMP/librow"; cat "$TMP/librow" >> "$FIX/$ALW"; }
s_N34_helper_stmt_rows_reviewed() {
  printf '%s\n' '#!/usr/bin/env bash' 'zz_ev() { eval "$1"; }' | w scripts/lib/zz_help.sh
  TSA_CAND_EXTRA=scripts/lib/zz_help.sh bash "$GATE" --root "$FIX" --quiet --print-allow-candidates 2>/dev/null \
    | awk -F'\t' '($1=="pin"||$1=="stmt") && $2=="scripts/lib/zz_help.sh"{printf "%s\t%s\t%s\t%s\treviewed helper\n",$1,$2,$3,$4}' >> "$FIX/$ALW"; }
s_N35_relocation_helper_removed() { rm -f "$FIX/scripts/skill_activation/skill_activation_lib.sh"; }
s_N36_function_keyword_fork() { printf '%s\n' '#!/usr/bin/env bash' 'function hc_ln_relative() { ln -sfn "$1" "$2"; }' | w plugins/zz/fork.sh; }
s_N37_function_brace_fork() { printf '%s\n' '#!/usr/bin/env bash' 'function hc_want_relative {' '  printf %s "$1"' '}' | w plugins/zz/fork2.sh; }
s_N38_want_only_fork() { printf '%s\n' '#!/usr/bin/env bash' 'hc_want_relative() { printf %s "$1"; }' | w plugins/zz/fork3.sh; }
s_N39_mixed_stmt_then_file_rows() {
  local aif=scripts/gates/cm_tracked_symlink_not_absolute_mutation_test.sh
  printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' 'ln -s a "$D/x"' | w "$aif"
  bash "$GATE" --root "$FIX" --quiet --print-allow-candidates 2>/dev/null > "$TMP/cand_n39.txt"
  awk -F'\t' -v f="$aif" '($1=="pin"||$1=="stmt") && $2==f{printf "%s\t%s\t%s\t%s\twhy\n",$1,$2,$3,$4}' "$TMP/cand_n39.txt" >> "$FIX/$ALW"
  awk -F'\t' -v f="$aif" '$1=="file" && $2==f{printf "%s\t%s\t%s\t%s\twhy\n",$1,$2,$3,$4}' "$TMP/cand_n39.txt" >> "$FIX/$ALW"; }
s_N40_duplicate_pin_row_bogus_first() {
  printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' 'ln -s a "$D/x"' | w scripts/zz_row.sh
  printf 'pin\tscripts/zz_row.sh\t%064d\t-\twhy\n' 0 >> "$FIX/$ALW"
  bash "$GATE" --root "$FIX" --quiet --print-allow-candidates 2>/dev/null \
    | awk -F'\t' '($1=="pin"||$1=="stmt") && $2=="scripts/zz_row.sh"{printf "%s\t%s\t%s\t%s\twhy\n",$1,$2,$3,$4}' >> "$FIX/$ALW"; }

for entry in "${STRUCT[@]}"; do
    l=${entry%%|*}; want=${entry#*|}
    reset_fix; "s_$l"
    RUN_LOG="$TMP/run_$l.log"; sgate "$GATE" "$RUN_LOG"; RUN_RC=$?
    if eval_want "$want" "$RUN_LOG" "$RUN_RC"; then ok "$l: want $want (rc $RUN_RC)"
    else BAD "$l: expected $want, got rc $RUN_RC / A3=$(check_of "$RUN_LOG" TSA-A3-ONE-MECHANISM) A4=$(check_of "$RUN_LOG" TSA-A4-ONE-WRITER) verdict=$(verdict_of "$RUN_LOG")"; fi
    case "$want" in PASS) ncar=$((ncar+1)) ;; *) nmut=$((nmut+1)) ;; esac
done

# ── allow-list cases: rows are generated by the gate's OWN --print-allow-candidates
# and given a reason here (that also exercises the print mode) ────────────────
ALW="scripts/gates/tracked_symlink_writer_fixture_allowlist.tsv"
mkrows() { # <file-relative> <kind: stmt|file> [reason] -> appends rows for that file (stmt also appends its pin row)
    local f=$1 kind=$2 reason=${3-"reviewed in the mutation test: fixture statement"}
    sgate "$GATE" "$TMP/cand.log" --print-allow-candidates; : # candidates go to stdout (the log)
    awk -F'\t' -v f="$f" -v k="$kind" -v r="$reason" '($1=="stmt"||$1=="file"||$1=="pin") && $2==f && ($1==k || ($1=="pin" && k=="stmt")) {printf "%s\t%s\t%s\t%s\t%s\n",$1,$2,$3,$4,r}' "$TMP/cand.log" >> "$FIX/$ALW"
}
declare -A ALFN=() ALWANT=()
al_case() { # <label> <want> <setup-fn>
    local l=$1 want=$2
    ALFN[$l]=$3; ALWANT[$l]=$2
    reset_fix; "$3"
    RUN_LOG="$TMP/run_$l.log"; sgate "$GATE" "$RUN_LOG"; RUN_RC=$?
    if eval_want "$want" "$RUN_LOG" "$RUN_RC"; then ok "$l: want $want (rc $RUN_RC)"
    else BAD "$l: expected $want, got rc $RUN_RC / A4=$(check_of "$RUN_LOG" TSA-A4-ONE-WRITER)"; sed -n 's/^CHECK\tTSA-A4[^\t]*\t[A-Z]*\t//p' "$RUN_LOG" | cut -c1-300 | sed 's/^/     /'; fi
    case "$want" in PASS) ncar=$((ncar+1)) ;; *) nmut=$((nmut+1)) ;; esac
}
AWF="scripts/zz_row.sh"
mk_row_file() { printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' 'ln -s a "$D/x"' > "$FIX/$AWF"; }
a1() { mk_row_file; mkrows "$AWF" stmt; }
AIF="scripts/gates/cm_tracked_symlink_not_absolute_mutation_test.sh"   # an INSTRUMENT path: the only place a whole-file row is legal
mk_inst_file() { mkdir -p "$FIX/scripts/gates"; printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' 'ln -s a "$D/x"' > "$FIX/$AIF"; }
a1c() { mk_inst_file; mkrows "$AIF" file; }
a1d() { mk_row_file; mkrows "$AWF" file; }
a2() { mk_row_file; mkrows "$AWF" stmt; printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' 'echo gone' > "$FIX/$AWF"; }
a2b() { mkdir -p "$FIX/scripts/gates"; printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' 'echo clean' > "$FIX/$AIF"; local h; h=$(sha256sum < "$FIX/$AIF" | cut -d' ' -f1); printf 'file\t%s\t%s\t-\twhy\n' "$AIF" "$h" >> "$FIX/$ALW"; }
a3() { mk_inst_file; mkrows "$AIF" file; printf '%s\n' 'echo more' >> "$FIX/$AIF"; }
a4() { mk_row_file; mkrows "$AWF" stmt; sed -i "/zz_row/s|\t1\t|\t2\t|" "$FIX/$ALW"; }
a4b() { printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' 'ln -s a "$D/x"' 'ln -s a "$D/x"' > "$FIX/$AWF"; mkrows "$AWF" stmt; sed -i "/zz_row/s|\t2\t|\t1\t|" "$FIX/$ALW"; }
a5() { mk_row_file; mkrows "$AWF" stmt REASON-REQUIRED; }
a6() { printf 'stmt\tscripts/does_not_exist.sh\t%064d\t1\twhy\n' 0 >> "$FIX/$ALW"; }
a7() { mk_row_file; mkrows "$AWF" stmt; mkrows "$AWF" stmt; }
a8() { mk_row_file; mkrows "$AWF" stmt; printf '%s\n' 'ln -s b "$D/y"' >> "$FIX/$AWF"; }
a9() { mk_row_file; mkrows "$AWF" stmt; cp "$FIX/$AWF" "$FIX/scripts/zz_other.sh"; }
a10() { mk_inst_file; mkrows "$AIF" file; mkrows "$AIF" stmt; }
a14() { mk_row_file; mkrows "$AWF" stmt; sed -i 's|^sb=.*$||; s|^D="\$HOME/.claude/skills"$|D="$HOME/.claude/skills" # edited after review|' "$FIX/$AWF"; }
a15() { mk_row_file; mkrows "$AWF" stmt; sed -i '/^pin\t/d' "$FIX/$ALW"; }
a16() { printf '%s\n' '#!/usr/bin/env bash' 'D="$HOME/.claude/skills"' 'echo clean' > "$FIX/$AWF"; printf 'pin\t%s\t%s\t-\twhy\n' "$AWF" "$(sha256sum < "$FIX/$AWF" | cut -d' ' -f1)" >> "$FIX/$ALW"; }
a17() { # R09b: a stmt row pins statement text; then ONLY the (unflagged) destination assignment changes
    printf '%s\n' '#!/usr/bin/env bash' '# fixture: names .claude/skills in a message only' 'sb=$(mktemp -d)' 'echo "building a .claude/skills fixture"' 'ln -sfn ../skills/x "$sb/x"' > "$FIX/$AWF"
    mkrows "$AWF" stmt
    sed -i 's|^sb=$(mktemp -d)$|sb="$HOME/.claude/skills"|' "$FIX/$AWF"; }
a11() { mk_row_file; mkrows "$AWF" stmt; sed -i "/zz_row/s|\t1\t|\t0\t|" "$FIX/$ALW"; }
a12() { mk_row_file; mkrows "$AWF" stmt; sed -i "/zz_row/s|^stmt\t\([^\t]*\)\t[0-9a-f]\{64\}|stmt\t\1\tabc123|" "$FIX/$ALW"; }
a13() { mk_row_file; mkrows "$AWF" stmt ""; }
al_case AL01_stmt_row_with_reason PASS a1
al_case AL02_file_row_on_instrument_path_with_reason PASS a1c
al_case AL02b_file_row_on_ordinary_writer_x01 FAIL:A4 a1d
al_case AL03_stale_stmt_row FAIL:A4 a2
al_case AL04_stale_file_row_on_clean_file FAIL:A4 a2b
al_case AL05_file_changed_since_review FAIL:A4 a3
al_case AL06_row_pins_more_than_file_has FAIL:A4 a4
al_case AL06b_row_pins_fewer_than_file_has FAIL:A4 a4b
al_case AL07_reason_required_left_in FAIL:A4 a5
al_case AL08_row_for_missing_file FAIL:A4 a6
al_case AL09_duplicate_row FAIL:A4 a7
al_case AL10_new_statement_beside_covered_one FAIL:A4 a8
al_case AL11_row_does_not_travel_to_copy FAIL:A4 a9
al_case AL12_file_and_stmt_rows_mixed FAIL:A4 a10
al_case AL13_zero_count FAIL:A4 a11
al_case AL14_bad_hash FAIL:A4 a12
al_case AL15_empty_reason FAIL:A4 a13
al_case AL16_whole_file_edit_after_review_f04 FAIL:A4 a14
al_case AL17_stmt_rows_without_pin_row FAIL:A4 a15
al_case AL18_pin_row_without_stmt_rows FAIL:A4 a16
al_case AL19_r09b_destination_line_changed_row_stays_but_pin_goes_stale FAIL:A4 a17

# ── instrument-failure cases: a failing classifier is BLIND, never "no writer" ──
SHIM="$TMP/shim"; mkdir -p "$SHIM"
REALAWK=$(command -v gawk || command -v awk)
mkshim() { # <mode>
    cat > "$SHIM/awk" <<SHEOF
#!/usr/bin/env bash
in=\$(cat)
case "\$in" in
  *FVMARK*) case "$1" in
      fail_nothing) exit 2 ;;
      good_but_rc)  printf '%s\n' "\$in" | $REALAWK "\$@"; exit 2 ;;
      good_but_err) echo noise >&2; printf '%s\n' "\$in" | $REALAWK "\$@"; exit 0 ;;
      drop_sentinel) printf '%s\n' "\$in" | $REALAWK "\$@" | grep -v '^DONE 1\$'; exit 0 ;;
      drop_prims) printf '%s\n' "\$in" | $REALAWK "\$@" | grep -v '^PRIMS '; exit 0 ;;
    esac ;;
esac
printf '%s\n' "\$in" | $REALAWK "\$@"
SHEOF
    chmod +x "$SHIM/awk"
}
for mode in fail_nothing good_but_rc good_but_err drop_sentinel drop_prims; do
    reset_fix; mkshim "$mode"
    printf '%s\n' '#!/usr/bin/env bash' ': FVMARK' 'echo hello' > "$FIX/scripts/zz_fvmark.sh"
    RUN_LOG="$TMP/run_FV_$mode.log"; PATH="$SHIM:$PATH" sgate "$GATE" "$RUN_LOG"; RUN_RC=$?
    if eval_want BLIND "$RUN_LOG" "$RUN_RC"; then ok "FV_$mode: a classifier failing on ONE file is BLIND (rc $RUN_RC), not 'no writer'"
    else BAD "FV_$mode: expected BLIND, got rc $RUN_RC verdict=$(verdict_of "$RUN_LOG")"; fi
    nmut=$((nmut+1))
done
# control: the same shim in pass-through mode must not blind the gate (the shim itself is sound)
reset_fix; mkshim pass_through
RUN_LOG="$TMP/run_FV_ctl.log"; PATH="$SHIM:$PATH" sgate "$GATE" "$RUN_LOG"; RUN_RC=$?
eval_want PASS "$RUN_LOG" "$RUN_RC" && ok "FV control: the pass-through shim leaves the gate green (the shim is not the cause)" \
    || BAD "FV control: pass-through shim changed the verdict (rc $RUN_RC)"

# P3: --root as the LAST argument must fail fast (it used to loop forever)
reset_fix
timeout 10 bash "$GATE" --root > "$TMP/p3.log" 2>&1; p3rc=$?
[ "$p3rc" -eq 2 ] && ok "P3: '--root' with no value exits 2 at once" || BAD "P3: '--root' with no value returned $p3rc (124 = hung)"
timeout 10 bash "$GATE" --quiet --static-only --root > "$TMP/p3b.log" 2>&1; p3rc=$?
[ "$p3rc" -eq 2 ] && ok "P3b: '--root' last after other flags exits 2 at once" || BAD "P3b: returned $p3rc"
( cd "$FIX" && timeout 10 bash "$GATE" --root "" --quiet --static-only ) > "$TMP/p3d.log" 2>&1; p3rc=$?
[ "$p3rc" -eq 2 ] && ok "P3d (F06): an EMPTY --root is a usage error (exit 2), never a silent check of another tree" || BAD "P3d: --root '' returned $p3rc"
timeout 10 bash "$GATE" --bogus-flag > "$TMP/p3c.log" 2>&1; p3rc=$?
[ "$p3rc" -eq 2 ] && ok "P3c: an unknown flag exits 2 (usage)" || BAD "P3c: unknown flag returned $p3rc"

# ── awk parity: the classifier output must be identical under every awk that exists ──
reset_fix
for l in "${LABELS[@]}"; do write_body "$l"; done
sgate "$GATE" "$TMP/par_default.log" --print-allow-candidates
par_n=0
for cand in gawk mawk busybox; do
    command -v "$cand" >/dev/null 2>&1 || { ok "awk parity: $cand not installed on this host — leg SKIPPED (not a pass of anything)"; continue; }
    P="$TMP/awk_$cand"; mkdir -p "$P"
    if [ "$cand" = busybox ]; then printf '#!/bin/sh\nexec busybox awk "$@"\n' > "$P/awk"; else printf '#!/bin/sh\nexec %s "$@"\n' "$(command -v "$cand")" > "$P/awk"; fi
    chmod +x "$P/awk"
    PATH="$P:$PATH" sgate "$GATE" "$TMP/par_$cand.log" --print-allow-candidates
    if cmp -s "$TMP/par_default.log" "$TMP/par_$cand.log" && [ -s "$TMP/par_$cand.log" ]; then ok "awk parity: $cand classifier output is byte-identical to the default awk ($(wc -l < "$TMP/par_$cand.log") lines)"
    else BAD "awk parity: $cand differs from the default awk"; { diff "$TMP/par_default.log" "$TMP/par_$cand.log" || true; } > "$TMP/dd.txt"; sed -n '1,4p' "$TMP/dd.txt" | sed 's/^/     /'; fi
    par_n=$((par_n+1))
done
reset_fix

# ── determinism N=20 on a mutant and a carrier ──
for l in M01_plain_ln C04_lib_sourced_and_called; do
    reset_fix; write_body "$l"; : > "$TMP/det20.sum"
    for i in $(seq 1 20); do sgate "$GATE" "$TMP/det20.log"; printf 'rc=%s\n' "$?" >> "$TMP/det20.log"; sha256sum < "$TMP/det20.log" >> "$TMP/det20.sum"; done
    [ "$(sort -u "$TMP/det20.sum" | wc -l)" -eq 1 ] && ok "determinism: $l is byte-identical across N=20 runs" || BAD "determinism: $l varies across 20 runs"
done
reset_fix

# ── gate-edit mutants: break ONE rule in a COPY of the gate; the case that needs it must flip ──
# gedit <label> <case-label> <anchor> <replacement> — kills when the case's expectation is NO LONGER met.
ngm=0
gedit() {
    local gl=$1 cl=$2 g="$TMP/gate_$1.sh"
    shift 2
    cp "$GATE" "$g"
    if ! python3 - "$g" "$@" <<'PYEOF'
import sys
p = sys.argv[1]
pairs = sys.argv[2:]
s = open(p).read()
for i in range(0, len(pairs), 2):
    a, r = pairs[i], pairs[i + 1]
    if a not in s:
        sys.exit(3)
    s = s.replace(a, r)
open(p, "w").write(s)
PYEOF
    then BAD "$gl: the edit did not apply (anchor not found) — the mutation is not real"; return; fi
    ngm=$((ngm+1))
    local want
    RUN_LOG="$TMP/run_$gl.log"
    if [ -n "${WANT[$cl]+x}" ]; then
        run_label "$g" "$cl"; want=${WANT[$cl]}
    elif [ -n "${STRUCT_FN[$cl]+x}" ]; then
        reset_fix; "${STRUCT_FN[$cl]}"; sgate "$g" "$RUN_LOG"; RUN_RC=$?; want=${STRUCT_WANT[$cl]}
    elif [ -n "${ALFN[$cl]+x}" ]; then
        reset_fix; "${ALFN[$cl]}"; sgate "$g" "$RUN_LOG"; RUN_RC=$?; want=${ALWANT[$cl]}
    else
        reset_fix; mkshim "${cl#FV_}"
        printf '%s\n' '#!/usr/bin/env bash' ': FVMARK' 'echo hello' > "$FIX/scripts/zz_fvmark.sh"
        PATH="$SHIM:$PATH" sgate "$g" "$RUN_LOG"; RUN_RC=$?; want=BLIND
    fi
    if eval_want "$want" "$RUN_LOG" "$RUN_RC"; then
        BAD "$gl: SURVIVED — with that rule broken, $cl still gives its expected verdict ($want)"
    else
        ok "$gl: killed by $cl (rc $RUN_RC, A3=$(check_of "$RUN_LOG" TSA-A3C-CLASSIFIER-CERT)/$(check_of "$RUN_LOG" TSA-A4-ONE-WRITER))"
    fi
}
declare -A STRUCT_FN=() STRUCT_WANT=()
for entry in "${STRUCT[@]}"; do l=${entry%%|*}; STRUCT_FN[$l]="s_$l"; STRUCT_WANT[$l]=${entry#*|}; done
gedit G02-normaliser-never-used C01_comment_full_line '       && env -i HOME=/nonexistent PATH= "$BASH_BIN" --norc' '       && false && env -i HOME=/nonexistent PATH= "$BASH_BIN" --norc'
gedit G03-quotes-not-stripped M29_split_quotes 'cc=code; gsub(/["'"'"'\\]/, "", cc)' 'cc=""'
gedit G04-backslash-not-stripped M31_backslash_inside 'cc=code; gsub(/["'"'"'\\]/, "", cc)' 'cc=code; gsub(/["'"'"']/, "", cc)'
gedit G05-ln-needs-leading-space M18_abs_path '(^|[^A-Za-z0-9_])ln([^A-Za-z0-9_]|$)' '[ \t]ln([^A-Za-z0-9_]|$)'
gedit G06-eval-not-flagged M07_eval 'if (!hit) hit=(cc ~ /(^|[^A-Za-z0-9_])eval([^A-Za-z0-9_]|$)/)' 'if (0) hit=0'
gedit G07-sh-c-variable-not-flagged M39_sh_c_variable '(sh|bash|dash|zsh|ksh|ash|fish|busybox)[ \t]+(.*[ \t])?-[A-Za-z]*c[ \t].*([$]|`)' 'NEVERSHELLC'
gedit G07b-interpreter-c-variable-not-flagged M65_python_c_variable '(python[0-9.]*|perl|node|ruby)[ \t]+(.*[ \t])?-[A-Za-z]*[ce][ \t]+([$]|`)' 'NEVERINTERP'
gedit G07c-source-process-substitution-not-flagged M63_r11c_source_process_substitution '(source|[.])[ \t]+[^;|&]*<[(]' 'NEVERSRCPS'
# (round 5 correction of a round-4 claim: the gate has NO per-name rule for --archive/--no-dereference/--preserve any more — every long cp option outside the safe-strip list is caught by ONE generic rule '--[A-Za-z]', which G08c/G08f break and the cases N06/M70/M66/M67/N08/N09 depend on; the old 'equivalent mutant' claim is withdrawn)
gedit G08d-rsync-not-flagged M59_r10b_rsync_a '(^|[^A-Za-z0-9_])rsync([^A-Za-z0-9_]|$)' 'NEVERRSYNC'
gedit G09-symlink-api-not-flagged M36_python_symlink '[.]symlink|symlink_to|symlinkSync|symlinkat[ \t]*[(]|symlink[ \t]*[(][^)]*,|perl[ \t][^|]*symlink|--symbolic' 'NEVERSYM'
gedit G11-dest-only-from-raw-code M51_dest_split_by_quotes 'index(code, TOKS[i]) > 0 || index(cc, TOKS[i]) > 0 || index(cn, TOKS[i]) > 0' 'index(code, TOKS[i]) > 0 || 0 || 0'
gedit G11b-double-slash-not-collapsed M56_r06_double_slash_destination 'cn=cc; gsub(/\/+/, "/", cn);' 'cn=cc;'
gedit G11c-dot-segment-not-collapsed M57_r06b_dot_segment_destination 'while (cn ~ /\/\.\//) gsub(/\/\.\//, "/", cn)' 'cn=cn'
gedit G12-awk-rc-not-checked FV_good_but_rc '[ "$rc" -eq 0 ] || return 1' 'true'
gedit G13-awk-stderr-not-checked FV_good_but_err '[ ! -s "$TMP/awk.err" ] || return 1' 'true'
gedit G14-sentinel-not-checked FV_drop_sentinel '*$'"'"'\nDONE 1\n'"'"'*) ;; *) return 1 ;; esac' '*) ;; esac'
gedit G15-stmt-count-not-checked AL06_row_pins_more_than_file_has '[ "${FOUND[$h]}" != "${WS[$f|$h]}" ]' 'false'
gedit G16-stale-stmt-row-not-checked AL03_stale_stmt_row '[ "${FOUND[$h]:-0}" -eq 0 ]' 'false'
gedit G17-file-hash-not-checked AL05_file_changed_since_review '[ "$fh" != "${WF[$f]}" ]' 'false'
gedit G18-stale-file-row-not-checked AL04_stale_file_row_on_clean_file 'elif [ "$prims" -eq 0 ] && [ "$mech" -eq 0 ] && [ "$fndef" -eq 0 ]; then' 'elif false; then'
gedit G19-reason-required-accepted AL07_reason_required_left_in '[ "$wreason" = REASON-REQUIRED ]' 'false'
gedit G20-library-name-not-unique-in-whole-tree L01_forked_library_basename 'if [ "$nlib" != 1 ] || [ "$(sed -n '"'"'1p'"'"' "$TMP/libfiles")" != "$ROOT/$LIB_REL" ]; then' 'if false; then'
gedit G21-second-definition-not-flagged L02_second_definition_of_rule 'if [ "$fndef" -gt 0 ] && [ "$f" != "$LIB_REL" ]; then' 'if false; then' 'stray="$stray ${df#"$ROOT"/}"' ':'
gedit G22-hop-not-required-to-source-lib L06_hop_that_does_not_source_lib '[ "${C_LIBSRC[$hp]:-0}" = 1 ] && via=1' 'via=1'
gedit G23-hop-basename-uniqueness-dropped L05_same_basename_hop '[ "${BASECOUNT[$sw]:-0}" = 1 ] || continue' 'true'
gedit G24-rooted-source-path-accepted L03_rooted_library_path "/*|'~'*|'\$HOME'*|'\${HOME}'*|'\$TMPDIR'*|'\${TMPDIR'*) continue ;; esac" 'NEVER) continue ;; esac'
gedit G25-row-for-unscanned-file-accepted AL08_row_for_missing_file '[ -z "${C_DEST[$wp]+x}" ]' 'false'
gedit G26-duplicate-row-accepted AL09_duplicate_row '[ -n "${WS[$wp|$wkey]+x}" ]' 'false' 'if [ -n "${WF[$wp]+x}" ] || [ -n "${WPIN[$wp]+x}" ]; then walw_bad' 'if false; then walw_bad'
# (a malformed row hash is caught twice — the length/hex check and the 'row no longer matches any flagged statement' check — so no single edit flips AL14)
gedit G29-empty-reason-accepted AL15_empty_reason '[ -z "${wreason:-}" ] ||' 'false ||'
gedit G30-library-pin-not-checked L14_library_content_changed_since_review 'elif [ "$lh" != "$LIB_PIN" ]; then' 'elif false; then'
gedit G30b-library-pin-row-not-required L15_library_pin_row_removed 'if [ -z "$LIB_PIN" ]; then lib_bad=' 'if false; then lib_bad=' 'elif [ "$lh" != "$LIB_PIN" ]; then' 'elif false; then'
gedit G31-helper-closure-dropped L10_r05_cross_file_helper '[ -z "$hh" ] || bad_helper="$bad_helper $f(sources:$hh)"' ':'
gedit G31b-helper-closure-one-hop-only L16_helper_two_hops_deep '[ "$depth" -lt 4 ]' '[ "$depth" -lt 1 ]'
gedit G32-stmt-rows-without-pin-accepted AL17_stmt_rows_without_pin_row 'if [ -z "${WPIN[$f]+x}" ]; then' 'if false; then'
gedit G33-pin-hash-not-checked AL16_whole_file_edit_after_review_f04 'elif [ "$fh" != "${WPIN[$f]}" ]; then' 'elif false; then'
gedit G33b-pin-without-stmt-rows-accepted AL18_pin_row_without_stmt_rows 'walw_bad="$walw_bad $f(pin-row-without-stmt-rows: stale)"' ':'
gedit G34-file-row-on-ordinary-file-accepted AL02b_file_row_on_ordinary_writer_x01 '*" $wp "*) ;; *) walw_bad="$walw_bad $wp(file-row-for-a-file-that-is-not-the-instrument' '*) ;; *) walw_bad="$walw_bad $wp(file-row-for-a-file-that-is-not-the-instrument'
# round 5 gate-edit mutants (replace the stale round-4 G02b/G08*/G10 edits; every RG01-RG26 reviewer mutant maps to one)
gedit G02b-standalone-parse-check-dropped N01_declare_override_escape '"$BASH_BIN" --norc --noprofile -n "$1" >/dev/null 2>&1' '"$BASH_BIN" --norc --noprofile -c : >/dev/null 2>&1'
gedit G02c-standalone-parse-check-dropped-alias N02_alias_brace_escape '"$BASH_BIN" --norc --noprofile -n "$1" >/dev/null 2>&1' '"$BASH_BIN" --norc --noprofile -c : >/dev/null 2>&1'
gedit G08-cp-s-not-flagged M34_cp_s '-[fviuxbnTtpZSL]*[^fviuxbnTtpZSL \t-]' '-[fviuxbnTtpZSL]*[rRadP]'
gedit G08b-cp-r-short-not-flagged N04_cp_r_copies_links '-[fviuxbnTtpZSL]*[^fviuxbnTtpZSL \t-]' '-[fviuxbnTtpZSL]*[adP]'
gedit G08b2-cp-R-short-not-flagged N05_cp_capital_r '-[fviuxbnTtpZSL]*[^fviuxbnTtpZSL \t-]' '-[fviuxbnTtpZSL]*[adP]'
gedit G08c-cp-long-recursive-not-flagged N06_cp_long_recursive '|--[A-Za-z])/)' '|--NEVER)/)'
gedit G08f-cp-preserve-not-flagged M70_cp_preserve_links '|--[A-Za-z])/)' '|--NEVER)/)'
gedit G08g-cp-force-not-stripped C26_cp_force_verbose '(force|verbose|' '(verbose|'
gedit G08e-tar-not-flagged M60_r10c_tar_extract '(tar|gtar|bsdtar|' '(NEVERT1|NEVERT2|bsdtar|'
gedit G08e2-bsdtar-not-flagged N14_bsdtar_extract '|bsdtar|cpio|' '|NEVERT3|cpio|'
gedit G08e3-cpio-not-flagged N10_cpio_extract '|cpio|bsdcpio|' '|NEVERC1|bsdcpio|'
gedit G08e4-unzip-not-flagged N11_unzip_extract '|unzip|7z|' '|NEVERU1|7z|'
gedit G08e5-tmpfiles-not-flagged N13_systemd_tmpfiles '|systemd-tmpfiles)' '|NEVERS1)'
gedit G08e6-patch-not-flagged N16_patch_apply '|patch|systemd-tmpfiles' '|NEVERP1|systemd-tmpfiles'
gedit G08h-checkout-index-not-flagged N12_checkout_index 'cc ~ /checkout-index/' 'cc ~ /NEVERCI/'
gedit G08i-git-apply-not-flagged N15_git_apply '(apply|am|read-tree)' '(NEVERGA)'
gedit G10-ansi-c-hex-not-flagged M71_raw_ansi_c_ln '(x[0-9A-Fa-f]|[0-7]|u[0-9A-Fa-f]|U[0-9A-Fa-f])' '([0-7]|u[0-9A-Fa-f]|U[0-9A-Fa-f])'
gedit G10b-ansi-c-u-not-flagged N23_raw_ansi_c_u_escape '(x[0-9A-Fa-f]|[0-7]|u[0-9A-Fa-f]|U[0-9A-Fa-f])' '(x[0-9A-Fa-f]|[0-7]|U[0-9A-Fa-f])'
gedit G10c-ansi-c-U-not-flagged N24_raw_ansi_c_big_u_escape '(x[0-9A-Fa-f]|[0-7]|u[0-9A-Fa-f]|U[0-9A-Fa-f])' '(x[0-9A-Fa-f]|[0-7]|u[0-9A-Fa-f])'
gedit G12b-library-function-names-not-derived N03_override_relpath_after_lib 'LC_ALL=C sort -u > "$LIBFNS"' 'LC_ALL=C sort -u | grep -E "^hc_(ln_relative|want_relative)$" > "$LIBFNS"'
gedit G31c-helper-closure-depth-2 N30_chain3_helpers_unreviewed '[ "$depth" -lt 4 ]' '[ "$depth" -lt 2 ]'
gedit G31d-helper-closure-depth-3 N31_chain4_helpers_unreviewed '[ "$depth" -lt 4 ]' '[ "$depth" -lt 3 ]'
gedit G27-lib-row-path-not-checked N32_lib_row_other_path 'if [ "$wk" = lib ] && [ "$wp" != "$LIB_REL" ]; then' 'if false; then'
gedit G28-duplicate-lib-row-accepted N33_lib_row_duplicated 'if [ -n "$LIB_PIN" ]; then walw_bad=' 'if false; then walw_bad='
gedit G35-stmt-rows-counted-only-for-destination-files N34_helper_stmt_rows_reviewed 'if [ "$dest" = 1 ] || [ "${C_PRIMS[$f]}" -gt 0 ]; then' 'if [ "$dest" = 1 ]; then'
gedit G36-relocation-helper-existence-not-checked N35_relocation_helper_removed 'elif [ ! -f "$ROOT/$RELOCATION_HELPER_REL" ]; then' 'elif false; then'
gedit G37-fndef-misses-function-keyword N36_function_keyword_fork '(function[[:space:]]+($LIBFN_ALT)([[:space:](;{]|\$)|($LIBFN_ALT)[[:space:]]*[(][[:space:]]*[)])' '(($LIBFN_ALT)[[:space:]]*[(][[:space:]]*[)])'
gedit G37b-fndef-misses-brace-form N37_function_brace_fork '([[:space:](;{]|\$)' '([(;]|\$)'
gedit G38-fndef-prefilter-names-only-one-function N38_want_only_fork 'grep -IlF -f "$LIBFNS"' 'grep -IlF -e hc_ln_relative'
gedit G39-mixed-stmt-then-file-rows-accepted N39_mixed_stmt_then_file_rows 'if [ -n "${WF[$wp]+x}" ] || [ -n "${WSF[$wp]+x}" ] || [ -n "${WPIN[$wp]+x}" ]; then' 'if [ -n "${WF[$wp]+x}" ]; then'
gedit G40-duplicate-pin-row-accepted N40_duplicate_pin_row_bogus_first 'if [ -n "${WF[$wp]+x}" ] || [ -n "${WPIN[$wp]+x}" ]; then walw_bad' 'if [ -n "${WF[$wp]+x}" ]; then walw_bad'
gedit G41-static-only-run-reads-as-clean-pass C01_comment_full_line 'if [ "$N_PASS" -eq 0 ] || [ "$STATIC" -eq 1 ]; then' 'if [ "$N_PASS" -eq 0 ]; then'
gedit G42-fail-verdict-exit-code-changed M01_plain_ln $'"$GATE" "$N_FAIL" "$N_PASS" "$N_FAIL" "$N_BLIND" "$N_SKIP"\n    exit 1' $'"$GATE" "$N_FAIL" "$N_PASS" "$N_FAIL" "$N_BLIND" "$N_SKIP"\n    exit 2'
# (the empty-destination-table BLIND has two independent layers — the A3C cert and the 'no writer identified' backstop — so no single-rule edit can flip DT01; it is covered by the case itself)
reset_fix

# ── Part 5: the RESULT SCAN, proven by EXECUTING writers (round 4) ───────────────────────────
# The lexical classifier above is a cheap pre-filter. The PROPERTY (no absolute link is left in a
# platform destination) is checked on what the writers actually PRODUCED: each writer below is run
# in a sandbox HOME and the gate's --result-scan mode must report the absolute link it left
# behind, whatever construct spelled it. A writer that spells the link in a way no pattern knows
# is still caught here; that is the point of the structural layer.
RSB="$TMP/rs"; mkdir -p "$RSB"
nrs=0; nrs_ctl=0; nrs_skip=0
rs_sandbox() { # -> sets SB
    SB=$(mktemp -d "$RSB/sb.XXXXXX")
    mkdir -p "$SB/home/.claude/skills" "$SB/tmp" "$SB/w/skills/constitution" "$SB/w/links" "$SB/w/scripts/lib" "$SB/w/plugins/zz"
    ln -s "$SB/w/skills/constitution" "$SB/w/links/x"; ln -s "$SB/w/skills/constitution" "$SB/w/links/y"
    ( cd "$SB/w/links" && tar -cf ../links.tar x y )
}
rs_exec() { ( cd "$SB/w" && env -i HOME="$SB/home" PATH="$PATH" TMPDIR="$SB/tmp" bash writer.sh ) > "$SB/exec.log" 2>&1; }
rs_gate() { # <gate> -> rc of the result scan on the sandbox destination
    bash "$1" --root "$FIX" --quiet --result-scan "$SB/home/.claude/skills" > "$SB/gate.log" 2>&1; return $?
}
rs_links() { find "$SB/home/.claude/skills" -type l 2>/dev/null | wc -l | tr -d ' '; }
# rs_case <label> <expect: FAIL|PASS> — the writer text is on stdin; $RS_EXTRA (a function name) may create helper files in $SB/w
rs_case() {
    local l=$1 want=$2 g=${3:-$GATE} rc n
    rs_sandbox
    { printf '#!/usr/bin/env bash\nD="$HOME/.claude/skills"\n'; cat; } > "$SB/w/writer.sh"
    [ -z "${RS_EXTRA:-}" ] || "$RS_EXTRA"
    rs_exec; n=$(rs_links)
    if [ "$n" -lt 1 ]; then BAD "RS $l: the writer produced NO link in the sandbox — the case itself is broken (exec log: $(head -c 200 "$SB/exec.log"))"; return; fi
    rs_gate "$g"; rc=$?
    if { [ "$want" = FAIL ] && [ "$rc" -eq 1 ] && [ "$(check_of "$SB/gate.log" TSA-A9-RESULT-SCAN)" = FAIL ]; } \
       || { [ "$want" = PASS ] && [ "$rc" -eq 0 ] && [ "$(check_of "$SB/gate.log" TSA-A9-RESULT-SCAN)" = PASS ]; }; then
        ok "RS $l: the result scan says $want after the writer ran ($n link(s) produced, rc $rc)"
    else
        BAD "RS $l: expected $want from the result scan, got rc $rc A9=$(check_of "$SB/gate.log" TSA-A9-RESULT-SCAN)"
    fi
    case "$want" in FAIL) nrs=$((nrs+1)) ;; *) nrs_ctl=$((nrs_ctl+1)) ;; esac
}
RS_EXTRA=""
rs_case R01_multiline_string FAIL <<'EOF'
: '
# '; ln -sfn "$PWD/skills/constitution" "$D/x"
EOF
rs_case R02_dollar_paren_desync FAIL <<'EOF'
y=$(echo ")" " #"); ln -sfn "$PWD/skills/constitution" "$D/x"
EOF
rs_case R03_ansi_c_escaped_quote FAIL <<'EOF'
x=$'it\'s  # '; ln -sfn "$PWD/skills/constitution" "$D/x"
EOF
rs_case R04_backslash_newline_in_word FAIL <<'EOF'
l\
n -sfn "$PWD/skills/constitution" "$D/x"
EOF
rs_extra_r05() { printf '%s\n' 'mklink() { ln -sfn "$1" "$2"; }' > "$SB/w/scripts/lib/zz_fsutil.sh"; }
RS_EXTRA=rs_extra_r05 rs_case R05_cross_file_helper FAIL <<'EOF'
. "$PWD/scripts/lib/zz_fsutil.sh"
mklink "$PWD/skills/constitution" "$D/x"
EOF
rs_extra_r08() { printf '%s\n' 'hc_ln_relative() { ln -sfn "$(readlink -f "$1")" "$2"; }' > "$SB/w/plugins/zz/portable_symlink_lib.sh"; cp "$SB/w/plugins/zz/portable_symlink_lib.sh" "$SB/w/portable_symlink_lib.sh"; }
RS_EXTRA=rs_extra_r08 rs_case R08_forked_library_under_plugins FAIL <<'EOF'
. "$PWD/plugins/zz/portable_symlink_lib.sh"
hc_ln_relative "$PWD/skills/constitution" "$D/x"
EOF
RS_EXTRA=rs_extra_r08 rs_case R08b_forked_library_at_root FAIL <<'EOF'
. "$PWD/portable_symlink_lib.sh"
hc_ln_relative "$PWD/skills/constitution" "$D/x"
EOF
rs_case R09b_destination_assigned_from_unflagged_line FAIL <<'EOF'
sb=$(mktemp -d)
ln -sfn "$PWD/skills/constitution" "$sb/x"
sb="$D"
ln -sfn "$PWD/skills/constitution" "$sb/x"
EOF
rs_extra_r13() { printf '%s\n' 'mk_tmp_link() { local t; t=$(mktemp -u); ln -s "$1" "$t"; printf "%s\n" "$t"; }' > "$SB/w/scripts/lib/zz_mk.sh"; }
RS_EXTRA=rs_extra_r13 rs_case R13_helper_link_then_mv FAIL <<'EOF'
. "$PWD/scripts/lib/zz_mk.sh"
mv "$(mk_tmp_link "$PWD/skills/constitution")" "$D/x"
EOF
rs_case cp_a_copies_absolute_links FAIL <<'EOF'
cp -a links/. "$D/"
EOF
rs_case cp_R_copies_absolute_links FAIL <<'EOF'
cp -R links/. "$D/"
EOF
rs_case cp_s_makes_a_link FAIL <<'EOF'
cp -s "$PWD/links.tar" "$D/x"
EOF
if command -v rsync >/dev/null 2>&1; then
    rs_case rsync_a_copies_absolute_links FAIL <<'EOF'
rsync -a links/ "$D/"
EOF
else ok "RS rsync_a: rsync is not installed on this host — leg SKIPPED (not a pass of anything)"; nrs_skip=$((nrs_skip+1)); fi
rs_case tar_x_extracts_absolute_links FAIL <<'EOF'
tar -xf links.tar -C "$D"
EOF
rs_case python_os_symlink FAIL <<'EOF'
python3 -c 'import os,sys; os.symlink(sys.argv[1], sys.argv[2])' "$PWD/skills/constitution" "$D/x"
EOF
rs_case python_copytree_symlinks_true FAIL <<'EOF'
python3 -c 'import shutil,sys; shutil.copytree(sys.argv[1], sys.argv[2], symlinks=True, dirs_exist_ok=True)' links "$D"
EOF
rs_case mv_from_scratch FAIL <<'EOF'
t=$(mktemp -d); ln -s "$PWD/skills/constitution" "$t/x"; mv "$t/x" "$D/x"
EOF
rs_case command_word_from_variable FAIL <<'EOF'
L=l; ${L}n -sfn "$PWD/skills/constitution" "$D/x"
EOF
rs_case absolute_path_ln FAIL <<'EOF'
/bin/ln -sfn "$PWD/skills/constitution" "$D/x"
EOF
rs_case perl_symlink FAIL <<'EOF'
perl -e 'symlink($ARGV[0], $ARGV[1])' "$PWD/skills/constitution" "$D/x"
EOF
# controls: the same machinery must say PASS for a RELATIVE link and for an empty destination
rs_case ctl_relative_link_writer PASS <<'EOF'
ln -sfn ../../w/skills/constitution "$D/x"
EOF
rs_sandbox; rs_gate "$GATE"; rc=$?
if [ "$rc" -eq 0 ]; then ok "RS ctl_empty_destination: no link, the result scan PASSes (it does not refuse the empty state)"; else BAD "RS ctl_empty_destination: rc $rc"; fi
nrs_ctl=$((nrs_ctl+1))
rs_sandbox; bash "$GATE" --root "$FIX" --quiet --result-scan "$SB/does-not-exist" > "$SB/gate.log" 2>&1; rc=$?
if [ "$rc" -eq 2 ]; then ok "RS ctl_unreadable_destination: an unreadable result directory is BLIND (rc 2), never clean"; else BAD "RS ctl_unreadable_destination: rc $rc"; fi
nrs_ctl=$((nrs_ctl+1))
# instrument mutants of the result scan itself, each run against writer R01: the scan must stop reporting
# (and the control needle must turn the blind scan into BLIND, never into a clean PASS).
rsedit() { # <label> <anchor> <replacement> [<anchor2> <replacement2>] [expect-rc-not-1 is the kill condition]
    local gl=$1 g="$TMP/gate_$1.sh" rc
    cp "$GATE" "$g"
    if ! python3 - "$g" "${@:2}" <<'PYEOF'
import sys
p = sys.argv[1]; pairs = sys.argv[2:]
s = open(p).read()
for i in range(0, len(pairs), 2):
    if pairs[i] not in s:
        sys.exit(3)
    s = s.replace(pairs[i], pairs[i+1])
open(p, "w").write(s)
PYEOF
    then BAD "$gl: the edit did not apply (anchor not found) — the mutation is not real"; return; fi
    ngm=$((ngm+1))
    rs_sandbox; printf '#!/usr/bin/env bash\nD="$HOME/.claude/skills"\nln -sfn "$PWD/skills/constitution" "$D/x"\n' > "$SB/w/writer.sh"; rs_exec
    rs_gate "$g"; rc=$?
    if [ "$rc" -eq 1 ]; then BAD "$gl: SURVIVED — the result scan still reports the absolute link with that rule broken"
    else ok "$gl: killed (result scan rc $rc instead of 1; A9=$(check_of "$SB/gate.log" TSA-A9-RESULT-SCAN))"; fi
}
RSBLIND_A="case \"\$t\" in /*) printf '%s\\t%s\\n' \"\$l\" \"\$t\" ;; esac"
RSBLIND_R="case \"\$t\" in \"/never/\") printf '%s\\t%s\\n' \"\$l\" \"\$t\" ;; esac"
RSNEEDLE_A='case "$got" in *abs_needle*) ;; *) echo "the result scan did NOT report its own absolute needle link"; return 1 ;; esac'
rsedit G50-result-scan-sees-no-absolute-link "$RSBLIND_A" "$RSBLIND_R"
# the needle is what turns the blind scan above into BLIND (rc 2); remove it as well and the blind scan reads CLEAN (rc 0):
rsedit G51-blind-scan-plus-needle-check-removed "$RSBLIND_A" "$RSBLIND_R" "$RSNEEDLE_A" ':'
rsedit G53-result-scan-find-not-recursive 'find "$d" -type l -print0' 'find "$d" -maxdepth 0 -type l -print0'
rsedit G54-result-scan-relative-targets-also-reported "case \"\$t\" in /*) printf '%s\\t%s\\n' \"\$l\" \"\$t\" ;; esac" "case \"\$t\" in *) printf '%s\\t%s\\n' \"\$l\" \"\$t\" ;; esac"
reset_fix

# ── round 5: A9 result-scan mutants that need the FULL run (installers + post-update hook executed) ──
# fmutant <label> <setup-fn> <A9 status of the ORIGINAL gate on that fixture> <anchor> <replacement>
# The original gate must give the wanted A9 status on the fixture (so the fixture is real) and the edited
# gate must NOT (so the edited rule is load-bearing). Measured per mutant, never assumed equivalent.
nfm=0
fmutant() {
    local gl=$1 setup=$2 want=$3 anchor=$4 repl=$5 g="$TMP/gate_$1.sh" o m
    cp "$GATE" "$g"
    if ! python3 - "$g" "$anchor" "$repl" <<'PYEOF'
import sys
p=sys.argv[1]; s=open(p).read()
if sys.argv[2] not in s: sys.exit(3)
open(p,"w").write(s.replace(sys.argv[2], sys.argv[3]))
PYEOF
    then BAD "$gl: the edit did not apply (anchor not found) — the mutation is not real"; return; fi
    ngm=$((ngm+1)); nfm=$((nfm+1))
    reset_fix; "$setup"
    bash "$GATE" --root "$FIX" --quiet > "$TMP/fm_$gl.orig.log" 2>&1; o=$(check_of "$TMP/fm_$gl.orig.log" TSA-A9-RESULT-SCAN)
    reset_fix; "$setup"
    bash "$g" --root "$FIX" --quiet > "$TMP/fm_$gl.mut.log" 2>&1; m=$(check_of "$TMP/fm_$gl.mut.log" TSA-A9-RESULT-SCAN)
    reset_fix
    if [ "$o" != "$want" ]; then BAD "$gl: the ORIGINAL gate gave A9=$o on the fixture, expected $want — the fixture does not exercise the rule"
    elif [ "$m" = "$want" ]; then BAD "$gl: SURVIVED — with that rule broken A9 is still $want"
    else ok "$gl: killed (A9 $want -> $m)"; fi
}
HKF="$FIX/scripts/post_update_hook.sh"
s_hook_no_links() { python3 - "$HKF" <<'PYEOF'
import sys
p=sys.argv[1]; s=open(p).read()
a=s.index('\ninstall_skills() {'); b=s.index('\n}\n', a)
open(p,'w').write(s[:a]+'\ninstall_skills() {\n    : # no link made\n'+s[b:])
PYEOF
}
s_hook_returns_1() { python3 - "$HKF" <<'PYEOF'
import sys
p=sys.argv[1]; s=open(p).read()
a=s.index('\ninstall_skills() {'); b=s.index('\n}\n', a)
open(p,'w').write(s[:b]+'\n    return 1'+s[b:])
PYEOF
}
s_hook_abs_into_home() { python3 - "$FIX/skills/skill-catalog/register.sh" <<'PYEOF'
import sys
p=sys.argv[1]; s=open(p).read().split('\n',1)
open(p,'w').write(s[0]+'\nln -sfn /abs/src/hkh "$HOME/zz_abs_home_link"\n'+s[1])
PYEOF
}
s_hook_old_abs_link() { sed -i 's|if rm -f "$dst" \&\& hc_ln_relative "$src" "$dst"; then   # MUT:skillerr|if rm -f "$dst" \&\& ln -s "$src" "$dst"; then   # MUT:skillerr|' "$HKF"; grep -q 'ln -s "$src" "$dst"' "$HKF"; }
fmutant RG17-A9-hook-without-links-not-blind s_hook_no_links BLIND '[ "$hk_ran" -ne 1 ] || [ "$hk_links" -eq 0 ]' '[ "$hk_ran" -ne 1 ]'
fmutant RG26-A9-hook-failure-not-blind s_hook_returns_1 BLIND '[ "$hk_ran" -ne 1 ] || [ "$hk_links" -eq 0 ]' '[ "$hk_links" -eq 0 ]'
fmutant RG24-A9-hook-home-tree-not-scanned s_hook_abs_into_home FAIL '"$FXP" "$FXH" "$HKP" "$HKH"' '"$FXP" "$FXH" "$HKP"'
fmutant RG25-A9-hook-project-tree-not-scanned s_hook_old_abs_link FAIL '"$FXP" "$FXH" "$HKP" "$HKH"' '"$FXP" "$FXH" "$HKH"'

# RG18: a --root that is not a directory is a usage error (rc 2), never a silent fall-back to the current directory
reset_fix
g="$TMP/gate_RG18.sh"; cp "$GATE" "$g"
if python3 - "$g" <<'PYEOF'
import sys
p=sys.argv[1]; s=open(p).read()
a='ROOT=$(cd -- "$ROOT" 2>/dev/null && pwd -P) || { printf \'root is not a directory\\n\' >&2; exit 2; }'
if a not in s: sys.exit(3)
open(p,"w").write(s.replace(a,'ROOT=$(cd -- "$ROOT" 2>/dev/null && pwd -P) || ROOT=$PWD'))
PYEOF
then
    ngm=$((ngm+1))
    ( cd "$FIX" && bash "$GATE" --root "$TMP/does-not-exist" --quiet --static-only > "$TMP/rg18.o.log" 2>&1 ); o=$?
    ( cd "$FIX" && bash "$g" --root "$TMP/does-not-exist" --quiet --static-only > "$TMP/rg18.m.log" 2>&1 ); m=$?
    if [ "$o" -eq 2 ] && [ "$m" -ne 2 ]; then ok "RG18-missing-root-falls-back-to-cwd: killed (rc $o -> $m)"
    else BAD "RG18-missing-root-falls-back-to-cwd: original rc $o, edited rc $m (expected 2 then not 2)"; fi
else BAD "RG18: the edit did not apply (anchor not found)"; fi
reset_fix

# ── F1 lint: no pipeline into an early-exit reader (SIGPIPE + pipefail flips a verdict) ──
# Every early-exit spelling must be REPORTED (so a spelling the lint misses is a failing test),
# and benign readers must NOT be. '@' stands for '|' in the data so this file does not contain the
# very pattern it lints.
lint_pipes() { # <file> -> prints offending lines
    grep -nE '\|[[:space:]]*(\{[[:space:]]*)?(timeout[[:space:]]+[^|[:space:]]+[[:space:]]+)?(((grep|egrep|fgrep)([[:space:]][^|]*)?[[:space:]](-[A-Za-z]*[qlLm][A-Za-z0-9]*|--quiet|--silent|--max-count|--files-with)([[:space:]=]|$))|(head([[:space:]]|$))|(sed([[:space:]][^|]*)?[[:space:]'"'"'";{}\\]([0-9$]+)?q(['"'"'";}[:space:]]|$))|(awk[[:space:]][^|]*exit)|(read([[:space:]]|$)))' "$1" \
        | grep -vE '^[0-9]+:[[:space:]]*#' | grep -v 'lint:early-exit-ok'
}
lint_spell=(
    'x @ grep -q a'  'x @ grep -E -q a'  'x @ grep --quiet a'  'x @ grep -l a'  'x @ grep -m1 a'  'x @ grep -F -q a'
    'x @ grep -qE a' 'x @ grep -cq a'    'x @ grep -L a'       'x @ grep --max-count=1 a'
    'x @ head -1'    'x @ head -n 1'     'x @ head'
    'x @ sed 1q'     'x @ sed q'         "x @ sed -n '1p;1q'"  "x @ sed '1q'"       'x @ sed -n 1p\;q'
    "x @ awk '{exit}'" "x @ awk 'NR==1{print;exit}'"
    'x @ read a'     'x @ { read a; }'
    'x @ timeout 5 grep -q a'
)
lint_benign=( 'x @ grep a' 'x @ grep -E a' 'x @ grep -v a' 'x @ grep -oE a' 'x @ sed s/a/b/' "x @ awk '{print}'" 'x @ sort -u' 'x @ cut -f1' 'x @ tr a b' 'x @ wc -l' 'x @ sha256sum' 'x @ while read -r a; do :; done' )
lint_miss=0
for s in "${lint_spell[@]}"; do
    printf '%s\n' "${s//@/|}" > "$TMP/lint_case.sh"
    # the `timeout` spelling wraps the reader: only the inner reader after the pipe counts as the reader
    [ -n "$(lint_pipes "$TMP/lint_case.sh")" ] || { BAD "F1 lint: the early-exit spelling [$s] is NOT reported"; lint_miss=1; }
done
for s in "${lint_benign[@]}"; do
    printf '%s\n' "${s//@/|}" > "$TMP/lint_case.sh"
    [ -z "$(lint_pipes "$TMP/lint_case.sh")" ] || { BAD "F1 lint: the benign reader [$s] is reported (false positive)"; lint_miss=1; }
done
[ "$lint_miss" -eq 0 ] && ok "F1 lint self-check: all ${#lint_spell[@]} early-exit spellings reported, all ${#lint_benign[@]} benign readers left alone"
for f in "$GATE" "$SELF_DIR/cm_tracked_symlink_not_absolute_mutation_test.sh"; do
    hits=$(lint_pipes "$f")
    if [ -z "$hits" ]; then ok "F1 lint: no pipeline into an early-exit reader in $(basename "$f")"
    else BAD "F1 lint: $(basename "$f") pipes into an early-exit reader (SIGPIPE under pipefail):"; printf '%s\n' "$hits" | sed 's/^/     /'; fi
done

# ── mawk leg of the verdict: covered by the awk parity block above ──
if [ "$bad" -eq 0 ]; then
    echo "META PASS — CM-TRACKED-SYMLINK-NOT-ABSOLUTE: $ncar carriers stay green, $nmut mutants/bad exemptions/instrument failures flip the named check, $nrs executed writers are caught by the RESULT scan ($nrs_ctl controls, $nrs_skip skipped), $ngm gate-edit mutants killed ($nfm of them full-mode A9 mutants), awk parity ($par_n alternate awks), F1 lint (${#lint_spell[@]} spellings), N=3 and N=20 deterministic"
    exit 0
fi
echo "META FAIL — at least one mutation survived, a carrier was refused, an instrument failure read as clean, or the clean fixture was refused"
exit 1
