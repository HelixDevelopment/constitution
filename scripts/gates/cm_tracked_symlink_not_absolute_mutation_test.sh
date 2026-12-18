#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# =============================================================================
# cm_tracked_symlink_not_absolute_mutation_test.sh — paired §1.1 mutation test
# for CM-TRACKED-SYMLINK-NOT-ABSOLUTE (CON-655: SC-01 link-authority ping-pong,
# SC-10 host-baked tracked links).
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
#   M9  the pre-fix shape: no HOME redirect, no --home, no engine pins
#       (a stub pi models pi's PI_CODING_AGENT_DIR-before-HOME rule)   -> TSA-A9 FAIL
#   M9b the fixture run writes ~/.claude/skills/<x> and ~/.pi/agent/mcp.json
#       naming the fixture root                            -> TSA-A9 FAIL
#   M9c same as M9 plus a decoy PI_CODING_AGENT_DIR       -> TSA-A9 FAIL
#   M9e the real tools' RELATIVE spelling (relative package path + relative link)
#       written into the watched dirs, TMPDIR under the fake HOME -> TSA-A9 FAIL
#   M9f control: M9 with a stub that stores the path verbatim       -> TSA-A9 FAIL
#   M9g M9 with TMPDIR sharing no prefix with HOME (/dev/shm)        -> TSA-A9 FAIL
#   M9d an unrelated writer touches the watched tree (content never names
#       the fixture root) -> TSA-A9 BLIND, never a false FAIL
#   M8  blind the extractor in the gate under test         -> TSA-A2 BLIND/FAIL,
#       i.e. a scan that cannot see can never read as clean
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
GATE="$SELF_DIR/cm_tracked_symlink_not_absolute.sh"
[ -f "$GATE" ] || { echo "META FAIL — gate not found: $GATE"; exit 1; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/cm_tsa_mut.XXXXXX") || exit 1
SHM_DIRS=()   # tmpfs scratch dirs created by leakcase (M9g); removed by the trap, never left behind (§12.9)
cleanup() {
    local d
    for d in ${SHM_DIRS[@]+"${SHM_DIRS[@]}"}; do
        case "$d" in /dev/shm/cm_tsa_leak.*) rm -rf -- "${d:?}" ;; esac
    done
    rm -rf -- "${TMP:?}"
}
trap cleanup EXIT INT TERM
# F-R4-1: the shared hermetic sandbox first (HOME, agent dir, XDG, npm config all inside $TMP; guard stubs for
# pi/claude/npm first on PATH). The M9 stub pi resolves its agent dir as ${PI_CODING_AGENT_DIR:-$HOME/.pi/agent},
# so a caller-exported PI_CODING_AGENT_DIR would have been written by every leakcase that does not pass its own.
. "$REPO/tests/lib/hermetic_home.sh" || exit 2
hh_init "$TMP"
# A sentinel caller agent dir, exported like a real caller would: every leakcase must leave it byte-identical.
CALLER_AGENT="$TMP/callerhome/.pi/agent"
mkdir -p "$CALLER_AGENT"; printf '{"packages":["caller-sentinel"]}\n' > "$CALLER_AGENT/settings.json"
export PI_CODING_AGENT_DIR="$CALLER_AGENT"
SENT_SHA=$(sha256sum "$CALLER_AGENT/settings.json" | cut -d' ' -f1)

bad=0
KILLED=0    # mutants that were actually run and killed (a SKIP is never added)
SKIPPED=0   # cases that could not run on this host: reported as SKIP, never counted as a kill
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

# ── Part 1: the clean fixture must PASS (anti-false-refusal) ────────────────
gate_run "$FIX" "$TMP/clean.log"; rc=$?
if [ "$rc" -eq 0 ] && [ "$(tail -n 1 "$TMP/clean.log")" = "$(printf 'VERDICT\tCM-TRACKED-SYMLINK-NOT-ABSOLUTE\tPASS')" ]; then
    ok "clean fixture: gate PASSes (exit 0) — it does not refuse the correct state"
else
    BAD "clean fixture: gate did not PASS (exit $rc)"; sed 's/^/     /' "$TMP/clean.log"
fi
for id in TSA-A0-INSTRUMENTS TSA-A1-NO-ABSOLUTE-LINK TSA-A2-CONTROL-NEEDLE TSA-A3-ONE-MECHANISM \
          TSA-A4-ONE-WRITER TSA-A5-DELEGATION TSA-A6-NO-FLIP TSA-A7-DIFFER-SELF-VALID TSA-A9-NO-HOME-LEAK; do
    [ "$(check_of "$TMP/clean.log" "$id")" = PASS ] || BAD "clean fixture: $id did not PASS"
done

# ── Part 2: determinism N=3 ────────────────────────────────────────────────
for i in 1 2 3; do gate_run "$FIX" "$TMP/det$i.log" >/dev/null 2>&1; echo "rc=$?" >> "$TMP/det$i.rc"; done
if cmp -s "$TMP/det1.log" "$TMP/det2.log" && cmp -s "$TMP/det1.log" "$TMP/det3.log" \
   && cmp -s "$TMP/det1.rc" "$TMP/det2.rc" && cmp -s "$TMP/det1.rc" "$TMP/det3.rc"; then
    ok "determinism: N=3 runs produced byte-identical CHECK lines and exit codes"
else
    BAD "determinism: the three runs disagree"; diff "$TMP/det1.log" "$TMP/det2.log" | head -5 | sed 's/^/     /'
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
        KILLED=$((KILLED + 1)); ok "$label: $cid -> $got (gate exit $mrc)"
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
open(p, "w").write(s.replace(want, 'case "$t" in "/never/") printf', 1))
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
        KILLED=$((KILLED + 1)); ok "M8-blind-extractor: the blinded extractor reports A1=PASS (its vacuous zero) and A2=$m8got, so the gate exits $m8rc — the needle is what stops a blind zero from reading as clean"
    else
        BAD "M8-blind-extractor: A1=$m8a1 A2=$m8got (exit $m8rc) — expected A1=PASS with A2=BLIND"
        sed 's/^/     /' "$TMP/M8.log"
    fi
fi

# M9 family — THE HOME LEAK. A stub pi that models the real CLI's precedence (agent dir =
# PI_CODING_AGENT_DIR, else $HOME/.pi/agent) is first on PATH for every case, so no real
# pi/claude is ever run. Each case edits COPIES of the gate/engine only.
subst() { # <file> <old> <new> — exactly one occurrence must exist, else the mutation did not apply
    python3 -I -c 'import sys
f,o,n=sys.argv[1:4]
s=open(f).read()
if s.count(o)!=1: sys.exit(3)
open(f,"w").write(s.replace(o,n,1))' "$1" "$2" "$3"
}
STUBPI="$TMP/stubpi"; mkdir -p "$STUBPI"
cat > "$STUBPI/pi" <<'STUB'
#!/usr/bin/env bash
agent=${PI_CODING_AGENT_DIR:-${HOME:?}/.pi/agent}
settings="$agent/settings.json"
case "${1:-}" in
  list) [ -r "$settings" ] || exit 0
        python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); [print("  "+p) for p in d.get("packages",[]) if isinstance(p,str)]' "$settings" ;;
  install) mkdir -p "$agent"; [ -f "$settings" ] || printf '{}\n' > "$settings"
        # real pi (normalizePackageSourceForSettings) stores a local source RELATIVE to the agent dir;
        # PI_STUB_ABS=1 selects the verbatim spelling for the control case
        python3 -I -c 'import json,os,sys; f,src,absm=sys.argv[1:4]; d=json.load(open(f)); d.setdefault("packages",[]).append(src if (absm=="1" or not os.path.isabs(src)) else os.path.relpath(src, os.path.dirname(f))); json.dump(d,open(f,"w"))' "$settings" "$2" "${PI_STUB_ABS:-0}" ;;
esac
STUB
chmod +x "$STUBPI/pi"
GATE_FX_A='run_A() { fx_env bash "$FX/$OTHER_INSTALLER_REL" "$FXP" --skills-only --home "$FXH" >/dev/null 2>&1; }'
leakcase() { # <label> <expected A9 status> <decoy agent dir or -> <mode> [tmpdir-style] — mode: pins | pins-abs | writes | writes-rel | concurrent; tmpdir-style: home (TMPDIR under the fake HOME, the agent-session shape) | shm
    local label=$1 want=$2 decoy=$3 mode=$4 style=${5:-home}
    local -a leak_env=()
    local g="$TMP/gate-$label.sh" fx="$TMP/mut-$label-fix" lh="$TMP/leakhome-$label" applied=0 shmd=""
    cp "$GATE" "$g"; cp -a "$FIX" "$fx"
    mkdir -p "$lh/.pi/agent" "$lh/.claude/skills" "$lh/tmp"
    if [ "$style" = shm ]; then
        [ -w /dev/shm ] || { SKIPPED=$((SKIPPED + 1)); printf 'SKIP %s: no writable /dev/shm on this host — not a kill\n' "$label"; return; }
        shmd=$(mktemp -d /dev/shm/cm_tsa_leak.XXXXXX) || { BAD "$label: cannot create the tmpfs scratch dir"; return; }
        SHM_DIRS+=("$shmd")
        leak_env=(TMPDIR="$shmd")
    else leak_env=(TMPDIR="$lh/tmp"); fi
    printf '{}\n' > "$lh/.pi/agent/settings.json"
    case "$mode" in
      pins|pins-abs)  # drop the gate's whole redirection AND the engine's pins: the pre-fix shape
        subst "$g" "$GATE_FX_A" 'run_A() { bash "$FX/$OTHER_INSTALLER_REL" "$FXP" --skills-only >/dev/null 2>&1; }' \
          && subst "$g" 'run_B() { fx_env bash' 'run_B() { bash' \
          && subst "$fx/scripts/agent_extensions/install_pi_required_packages.sh" 'env "${unsets[@]}" HOME="$HOME_DIR" PI_CODING_AGENT_DIR="$SETTINGS_DIR" NODE_DISABLE_COMPILE_CACHE=1 "$@"' 'env "$@"' \
          && applied=1 ;;
      writes-rel)  # the real tools' spelling: a package path and a link text RELATIVE to the watched dirs
        subst "$g" "$GATE_FX_A" 'run_A() { mkdir -p "$HOME/.claude/skills" "$HOME/.pi/agent"; python3 -I -c "import os,sys; h,t=sys.argv[1:3]; open(h+\"/.pi/agent/mcp.json\",\"w\").write(os.path.relpath(t,h+\"/.pi/agent\")+\"\\n\"); os.symlink(os.path.relpath(t,h+\"/.claude/skills\"), h+\"/.claude/skills/review-leak\")" "$HOME" "$FXH"; fx_env bash "$FX/$OTHER_INSTALLER_REL" "$FXP" --skills-only --home "$FXH" >/dev/null 2>&1; }' \
          && applied=1 ;;
      writes)  # the fixture run itself writes two user-scope files that name the fixture root
        subst "$g" "$GATE_FX_A" 'run_A() { mkdir -p "$HOME/.claude/skills/review-leak" "$HOME/.pi/agent"; printf "%s\n" "$FXH" > "$HOME/.claude/skills/review-leak/SKILL.md"; printf "%s\n" "$FXH" > "$HOME/.pi/agent/mcp.json"; fx_env bash "$FX/$OTHER_INSTALLER_REL" "$FXP" --skills-only --home "$FXH" >/dev/null 2>&1; }' \
          && applied=1 ;;
      concurrent)  # an unrelated writer touches the watched tree; its content never names the fixture root
        subst "$g" "$GATE_FX_A" 'run_A() { printf "unrelated\n" > "$HOME/.claude/skills/unrelated-writer.txt"; fx_env bash "$FX/$OTHER_INSTALLER_REL" "$FXP" --skills-only --home "$FXH" >/dev/null 2>&1; }' \
          && applied=1 ;;
    esac
    if [ "$applied" -ne 1 ]; then BAD "$label: mutation did not apply (anchor not found)"; return; fi
    bash -n "$g" 2>/dev/null || { BAD "$label: mutated gate does not parse"; return; }
    if [ "$decoy" = "-" ]; then
        env -u PI_CODING_AGENT_DIR -u CLAUDE_CONFIG_DIR "${leak_env[@]}" PI_STUB_ABS="$([ "$mode" = pins-abs ] && echo 1 || echo 0)" PATH="$STUBPI:$PATH" HOME="$lh" bash "$g" --root "$fx" --quiet > "$TMP/$label.log" 2>&1; mrc=$?
    else
        mkdir -p "$decoy"
        env -u CLAUDE_CONFIG_DIR "${leak_env[@]}" PI_STUB_ABS="$([ "$mode" = pins-abs ] && echo 1 || echo 0)" PATH="$STUBPI:$PATH" HOME="$lh" PI_CODING_AGENT_DIR="$decoy" bash "$g" --root "$fx" --quiet > "$TMP/$label.log" 2>&1; mrc=$?
    fi
    local got; got=$(check_of "$TMP/$label.log" TSA-A9-NO-HOME-LEAK)
    if [ "$got" = "$want" ] && { [ "$want" != FAIL ] || [ "$mrc" -ne 0 ]; }; then
        KILLED=$((KILLED + 1)); ok "$label: TSA-A9 -> $got (gate exit $mrc) as required"
    else
        BAD "$label: A9=$got (exit $mrc) — expected $want"; sed 's/^/     /' "$TMP/$label.log" | head -n 8
    fi
}
leakcase M9-home-leak FAIL - pins
leakcase M9b-writes-user-scope FAIL - writes
leakcase M9c-decoy-agent-dir FAIL "$TMP/decoyagent" pins
leakcase M9d-unattributed-writer BLIND - concurrent
leakcase M9e-writes-relative-spelling FAIL - writes-rel
leakcase M9f-verbatim-stub-control FAIL - pins-abs
leakcase M9g-no-common-prefix-tmpdir FAIL - pins shm

# ── scrub mutants (F-R3-3 / G1) ───────────────────────────────────────────────
# The gate's fx_env must scrub every override a caller can export, or a caller's opt-out changes what
# the fixture wires (reviewer mutant G1: with HELIX_AGENT_EXTENSIONS=off in the caller and the scrub
# dropped, the clean run produced no links and A8 FAILed). Each case: (1) CONTROL — the UNMUTATED gate
# run with the hostile value exported must PASS (the scrub works); (2) the MUTANT — the same gate with
# that one `-u VAR` removed, run with the same hostile value, must NOT pass. A control that fails, or a
# mutant that still passes, is a BAD (an unobservable scrub would be decoration, not a test).
subst_re() { # <file> <regex> — exactly one match is replaced by nothing, else the mutation did not apply
    python3 -I -c 'import re,sys
f,r=sys.argv[1:3]
s=open(f).read()
n=re.subn(r,"",s)
if n[1]!=1: sys.exit(3)
open(f,"w").write(n[0])' "$1" "$2"
}
# An EMPTY override file is observable for the three link-wiring tables; the two hooks tables are only
# observable through a path that does not exist (measured: an empty hooks file changed nothing the gate
# reads, so dropping its scrub survived — the first attempt at S4/S5 was decoration).
EMPTYTSV="$TMP/empty-override.tsv"; : > "$EMPTYTSV"
scrubcase() { # <label> <VAR> <hostile value>
    local label=$1 var=$2 val=$3
    local g="$TMP/gate-$label.sh"
    cp "$GATE" "$g"
    if ! subst_re "$g" "-u $var(?=[ \\\n])"; then BAD "$label: scrub mutation did not apply (anchor for -u $var not found exactly once)"; return; fi
    bash -n "$g" 2>/dev/null || { BAD "$label: mutated gate does not parse"; return; }
    env "$var=$val" bash "$GATE" --root "$FIX" --quiet > "$TMP/$label.ctl.log" 2>&1; local crc=$?
    env "$var=$val" bash "$g" --root "$FIX" --quiet > "$TMP/$label.log" 2>&1; local mrc=$?
    if [ "$crc" -ne 0 ]; then
        BAD "$label: CONTROL failed — the unmutated gate does not survive $var=$val (exit $crc)"; sed 's/^/     /' "$TMP/$label.ctl.log" | head -n 6
    elif [ "$mrc" -eq 0 ]; then
        BAD "$label: dropping -u $var SURVIVED (hostile $var=$val changes nothing observable)"
    else
        KILLED=$((KILLED + 1)); ok "$label: without -u $var the hostile caller value breaks the clean run (exit $mrc); with it the gate PASSes"
    fi
}
scrubcase S1-scrub-HELIX_AGENT_EXTENSIONS      HELIX_AGENT_EXTENSIONS      off
scrubcase S2-scrub-HELIX_AGENT_PLATFORMS_FILE  HELIX_AGENT_PLATFORMS_FILE  "$EMPTYTSV"
scrubcase S3-scrub-HELIX_AGENT_EXTENSIONS_FILE HELIX_AGENT_EXTENSIONS_FILE "$EMPTYTSV"
scrubcase S4-scrub-HELIX_AGENT_HOOKS_FILE      HELIX_AGENT_HOOKS_FILE      "$TMP/absent-hooks.tsv"
scrubcase S5-scrub-HELIX_GUARD_HOOKS_FILE      HELIX_GUARD_HOOKS_FILE      "$TMP/absent-guard-hooks.tsv"

# ── caller-protection guard (F-R4-1) ───────────────────────────────────────────
# Every case above ran with PI_CODING_AGENT_DIR exported to a sentinel caller dir. (1) the sentinel must be
# byte-identical now; (2) CONTROL (golden-bad): the same stub pi run WITHOUT the unset DOES write the sentinel,
# so the check above is not vacuous.
if [ "$(sha256sum "$CALLER_AGENT/settings.json" | cut -d' ' -f1)" = "$SENT_SHA" ]; then
    ok "caller PI_CODING_AGENT_DIR sentinel unchanged after every case"
else BAD "a case wrote the caller's exported PI_CODING_AGENT_DIR/settings.json (F-R4-1 class)"; fi
mkdir -p "$TMP/ctl-pkg"
env PATH="$STUBPI:$PATH" "$STUBPI/pi" install "$TMP/ctl-pkg" >/dev/null 2>&1
if [ "$(sha256sum "$CALLER_AGENT/settings.json" | cut -d' ' -f1)" != "$SENT_SHA" ]; then
    ok "control: the stub pi without the unset DOES write the caller dir (the sentinel check is load-bearing)"
else BAD "control: the stub pi did not write the sentinel; the caller-protection check is vacuous"; fi

# ── verdict ────────────────────────────────────────────────────────────────
if [ "$bad" -eq 0 ]; then
    echo "META PASS — CM-TRACKED-SYMLINK-NOT-ABSOLUTE: clean fixture green, $KILLED mutants killed, $SKIPPED skipped (not counted), N=3 deterministic"
    exit 0
fi
echo "META FAIL — at least one mutation survived or the clean fixture was refused"
exit 1
