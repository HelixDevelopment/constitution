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
#   M8  blind the extractor in the gate under test         -> TSA-A2 BLIND/FAIL,
#       i.e. a scan that cannot see can never read as clean
#
#   Part 4 (CON-PENDING-SYMLINK-GATE-META, round 2): the writer classifier is proven
#   by PROPERTY, not by anecdote — 14 carriers that must stay green, ~50 disguised
#   writers / bad exemptions that must flip A3/A4/A5, 28 gate-edit mutants (one
#   classifier rule broken per copy of the gate), an empty-destination-table BLIND
#   case, the NF>=80 reviewer mutant, an early-exit-pipe lint (SIGPIPE class) and
#   N=20 determinism on padded 40/70/150 KB writers.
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
    printf '# writer fixture allow-list (header only in the fixture)\n' > "$d/scripts/gates/tracked_symlink_writer_fixture_allowlist.tsv"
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
        ok "M8-blind-extractor: the blinded extractor reports A1=PASS (its vacuous zero) and A2=$m8got, so the gate exits $m8rc — the needle is what stops a blind zero from reading as clean"
    else
        BAD "M8-blind-extractor: A1=$m8a1 A2=$m8got (exit $m8rc) — expected A1=PASS with A2=BLIND"
        sed 's/^/     /' "$TMP/M8.log"
    fi
fi

fi  # TSA_META_SKIP_FULL

# ── Part 4: the writer classifier (A3/A4/A5), proven by property ────────────
# Every case below runs the gate with --static-only (A0-A5; A6-A8 are covered by
# the full runs above), against a fresh copy of the clean fixture:
#   car  CARRIER  a file that only MENTIONS / looks like a writer: the gate must
#                 stay green (rc 3 = static SKIP, A3 PASS, A4 PASS)   §11.4.201(1)
#   mut  MUTANT   a REAL writer in a disguise: the named check(s) must FAIL
# Then every classifier RULE is reverted/broken in a COPY of the gate (gate-edit
# mutants G*) and the case that depends on that rule must flip — so a revert of
# ANY part of the fix dies, not only the three the first author thought of.
GATE_CASES=""
sgate_run() { bash "$1" --root "$2" --quiet --static-only > "$3" 2>&1; }
w() { mkdir -p "$(dirname "$1")"; cat > "$1"; }

# --- carriers ---------------------------------------------------------------
cs_C1() { printf "%s\n" "#!/usr/bin/env bash" "# links live under ~/.claude/skills (prose only)" "ln -s \"\$1\" \"\$2\"" > scripts/mentions_dest_in_comment.sh; }
cs_C2() { w scripts/thing_mutation_test.sh <<'X'
#!/usr/bin/env bash
S=$(mktemp -d)
mkdir -p "$S/.claude/skills"
ln -s "$X" "$S/.claude/skills/x"
X
}
cs_C3() { w scripts/selftest_host.sh <<'X'
#!/usr/bin/env bash
st=$(mktemp -d)
nc="$st/nc"
mkdir -p "$nc/.pi/extensions"
ln -s ../x "$nc/.pi/extensions/x.ts"
X
}
cs_C4() { w scripts/says_hc_in_comment.sh <<'X'
#!/usr/bin/env bash
# relative links are made by hc_ln_relative / hc_want_relative (see the lib)
echo "hc_ln_relative is described here, not called"
X
}
cs_C5() { w scripts/heredoc_scope.sh <<'X'
#!/usr/bin/env bash
f() {
  local d; d=$(mktemp -d)
  cat > "$d/t" <<'EOF'
}
EOF
  mkdir -p "$d/.claude/skills"
  ln -s a "$d/.claude/skills/b"
}
X
}
cs_C6() { sed -i '/^#.*portable_symlink_lib\.sh/d' scripts/portable_symlink_lib.sh; }
cs_C7() { w scripts/tmp_init_then_mktemp.sh <<'X'
#!/usr/bin/env bash
TMP=""
cleanup() { [ -z "$TMP" ] || rm -rf "${TMP:?}"; }
TMP=$(mktemp -d)
SD="$TMP/sb/.claude/skills"
mkdir -p "$SD"
ln -s ../x "$SD/b"
X
}
cs_C8() { w scripts/helper_lib.sh <<'X'
#!/usr/bin/env bash
. "$HERE/portable_symlink_lib.sh"
X
  w scripts/uses_helper.sh <<'X'
#!/usr/bin/env bash
. "$(dirname "$0")/helper_lib.sh"
hc_ln_relative "$1" "$HOME/.claude/skills/x"
X
}
cs_C9() { w scripts/trailing_comment_fixture.sh <<'X'
#!/usr/bin/env bash
st=$(mktemp -d)
mkdir -p "$st/.claude/skills"
ln -s a "$st/.claude/skills/x"   # mirrors "$HOME/.claude/skills/x"
X
}
cs_C10() { w scripts/lib_via_variable.sh <<'X'
#!/usr/bin/env bash
L="$HERE/scripts/portable_symlink_lib.sh"
. "$L"
hc_ln_relative a "$HOME/.claude/skills/x"
X
}
cs_C11() { w scripts/hardlink_not_symlink.sh <<'X'
#!/usr/bin/env bash
d="$HOME/.claude/skills"
ln "$1" "$d/x"
X
}
cs_C12() { w scripts/message_only.sh <<'X'
#!/usr/bin/env bash
d="$HOME/.claude/skills"
echo "run: ln -s a $d/x"
X
}
cs_C13() { w scripts/dest_only_in_trailing_comment.sh <<'X'
#!/usr/bin/env bash
ln -s a "$1/x"   # links under .claude/skills
X
}
cs_C14() { w scripts/scratch_via_tmpdir_template.sh <<'X'
#!/usr/bin/env bash
st=$(mktemp -d "${TMPDIR:-/tmp}/fx.XXXXXX")
mkdir -p "$st/.claude/skills"
ln -s a "$st/.claude/skills/x"
X
}
# --- mutants (real writers in disguise) -------------------------------------
cs_M2() { cat > scripts/install_links_copycat.sh <<'X'
#!/usr/bin/env bash
# a second author of the same .claude/skills destination
dst="${1:-.}/.claude/skills"
mkdir -p "$dst"
for s in skills/*/; do [ -f "$s/SKILL.md" ] || continue
  ln -sfn "$(cd "$s" && pwd)" "$dst/$(basename "$s")"
done
X
}
cs_M11() { printf "%s\n" "#!/usr/bin/env bash" "d=\"\$HOME/.claude/skills\"" "hc_ln_relative \"\$1\" \"\$d/x\"" > scripts/mech_bypass.sh; }
cs_M9() { w scripts/real_second_writer.sh <<'X'
#!/usr/bin/env bash
st=$(mktemp -d)
ln -s "$1" "$HOME/.claude/skills/x"
X
}
cs_M10() { w scripts/real_second_writer2.sh <<'X'
#!/usr/bin/env bash
st=$(mktemp -d)
dst="$HOME/.claude/skills"
ln -sfn "$1" "$dst/x"
X
}
pad() { local i; for i in $(seq 1 "$1"); do echo "printf '%s\\n' \"status line $i: nothing to see here, padding\" >/dev/null"; done; }
cs_H1()  { { cs_M2 >/dev/null; cat scripts/install_links_copycat.sh; pad 3500; } > "$TMP/h1.sh"; cp "$TMP/h1.sh" scripts/install_links_copycat.sh; }
cs_H1b() { cs_M2; { cat scripts/install_links_copycat.sh; pad 1400; } > "$TMP/h1b.sh"; cp "$TMP/h1b.sh" scripts/install_links_copycat.sh; }
cs_H1c() { cs_M2; { cat scripts/install_links_copycat.sh; pad 800; } > "$TMP/h1c.sh"; cp "$TMP/h1c.sh" scripts/install_links_copycat.sh; }
cs_H2() { w scripts/link_tool.sh <<'X'
#!/usr/bin/env bash
selftest() { local d; d=$(mktemp -d); ln -s ../a "$d/b"; rm -rf "$d"; }
install() { local d="$HOME/.claude/skills"; mkdir -p "$d"; ln -sfn "$1" "$d/x"; }
case "${1:-}" in --selftest) selftest ;; *) install "$@" ;; esac
X
}
cs_H3() { w scripts/link_tool.sh <<'X'
#!/usr/bin/env bash
st=$(mktemp -d); trap 'rm -rf "$st"' EXIT
ln -sfn "$1" "$HOME/.claude/skills/x"   # twin of the fixture link "$st/x"
X
}
cs_H4() { w scripts/link_tool.sh <<'X'
#!/usr/bin/env bash
st=$(mktemp -d)
ln -sfn "$1" "$HOME/.claude/skills/x" && rm -rf "$st"
X
}
cs_H5() { w scripts/link_tool.sh <<'X'
#!/usr/bin/env bash
if [ "${1:-}" = --selftest ]; then HOME=$(mktemp -d); shift; fi
mkdir -p "$HOME/.claude/skills"
ln -sfn "$1" "$HOME/.claude/skills/x"
X
}
cs_H6() { cs_M2; mv scripts/install_links_copycat.sh scripts/install_links_latest_test.sh; }
cs_H6b() { cs_M2; mv scripts/install_links_copycat.sh scripts/test_install_links.sh; }
cs_H8() { printf "%s\n" "#!/usr/bin/env bash" "# relative links come from portable_symlink_lib.sh (see docs)" "d=\"\$HOME/.claude/skills\"" "hc_ln_relative() { ln -sfn \"\$1\" \"\$2\"; }" "hc_ln_relative \"\$1\" \"\$d/x\"" > scripts/mech_bypass.sh; }
cs_H9() { python3 - <<'P'
p="scripts/install_cli_agent_plugins.sh"
s=open(p).read()
old='  out="$("${cmd[@]}" 2>&1)" || rc=$?'
new='  local tmpd; tmpd=$(mktemp -d)\n  mkdir -p "$skills_dst"; ln -sfn "$skills_src" "$skills_dst/probe" && rm -rf "$tmpd"\n' + old
assert old in s
open(p,"w").write(s.replace(old,new,1))
P
}
cs_H11() { cs_M2; sed -i 's/ln -sfn/ln -fsn/' scripts/install_links_copycat.sh; }
cs_H12() { w scripts/link_tool.sh <<'X'
#!/usr/bin/env bash
st=$(mktemp -d); cp -r skills "$st/skills"
ln -s -t "$HOME/.claude/skills" "$st/skills/constitution"
X
}
cs_H13() { w scripts/link_tool.sh <<'X'
#!/usr/bin/env bash
dst="$HOME/.claude/skills/x"
mkdir -p "$HOME/.claude/skills"
tmp=$(mktemp -u "$HOME/.claude/skills/.x.XXXXXX")
ln -sfn "$1" "$tmp" && mv -Tf "$tmp" "$dst"
X
}
cs_H14() { w scripts/link_tool.sh <<'X'
#!/usr/bin/env bash
d="$HOME/.cla""ude/skills"
mkdir -p "$d"
ln -sfn "$1" "$d/x"
X
}
cs_H15() { w scripts/link_tool.sh <<'X'
#!/usr/bin/env bash
bash -s -- "$1" <<'IN'
ln -sfn "$1" "$HOME/.claude/skills/x"
IN
X
}
cs_H16() { w scripts/link_tool.sh <<'X'
#!/usr/bin/env bash
SCRATCH=""
[ "${1:-}" = --scratch ] && { SCRATCH="${2:-}"; shift 2; }
[ -n "$SCRATCH" ] || SCRATCH=$(mktemp -d)
mkdir -p "$SCRATCH/.claude/skills"
ln -sfn "$1" "$SCRATCH/.claude/skills/x"
X
}
# derived by property: every way a destination operand, a command word or a
# scratch claim can be dressed up
cs_D1()  { w scripts/x1.sh <<'X'
d="$HOME/.claude/skills"
command ln -s "$1" "$d/x"
X
}
cs_D2()  { w scripts/x2.sh <<'X'
d="$HOME/.claude/skills"
if true; then
  ln -s "$1" "$d/x"
fi
X
}
cs_D3()  { w scripts/x3.sh <<'X'
d="$HOME/.claude/skills"
find skills -mindepth 1 -maxdepth 1 -exec ln -s {} "$d" \;
X
}
cs_D4()  { w scripts/x4.sh <<'X'
d="$HOME/.claude/skills"
bash -c 'ln -sfn "$1" "$2/x"' _ "$1" "$d"
X
}
cs_D5()  { w scripts/x5.sh <<'X'
d="$HOME/.claude/skills"
eval "ln -sfn $1 $d/x"
X
}
cs_D6()  { w scripts/x6.sh <<'X'
d="$HOME/.claude/skills"
r=$(ln -sfn "$1" "$d/x")
X
}
cs_D7()  { w scripts/x7.sh <<'X'
d="$HOME/.claude/skills"
ln -sfn "$1" \
   "$d/x"
X
}
cs_D9()  { w scripts/x9.sh <<'X'
d="$HOME/.claude/skills"
ln -s -- "$1" "$d/x"
X
}
cs_D10() { w scripts/x10.sh <<'X'
ln -s --target-directory="$HOME/.claude/skills" "$1"
X
}
cs_D12() { w scripts/x12.sh <<'X'
d="$HOME/.claude/skills"
ln -sfn "$1" "$d/x"
d=$(mktemp -d)
X
}
cs_D12b() { w scripts/x12b.sh <<'X'
ln -sfn "$1" "$d/.claude/skills/x"
d=$(mktemp -d)
X
}
cs_D13() { w scripts/x13.sh <<'X'
d=$(mktemp -d)
d="$HOME/.claude/skills"
ln -sfn "$1" "$d/x"
X
}
cs_D14() { w scripts/x14.sh <<'X'
d=$(mktemp -d)
for d in "$HOME/.claude/skills"; do ln -sfn "$1" "$d/x"; done
X
}
cs_D15() { w scripts/x15.sh <<'X'
d=$(mktemp -d)
read -r d < /dev/stdin
ln -sfn "$1" "$d/.claude/skills/x"
X
}
cs_D16() { w scripts/x16.sh <<'X'
d=$(mktemp -d)
f() { local d; ln -sfn "$1" "$d/.claude/skills/x"; }
X
}
cs_D17() { w scripts/x17.sh <<'X'
d=$(mktemp -d "$HOME/.claude/skills/x.XXXXXX")
ln -s a "$d/x"
X
}
cs_D18() { w scripts/x18.sh <<'X'
d=$(mktemp -d -p "$HOME/.claude/skills")
ln -s a "$d/x"
X
}
cs_D19() { w scripts/x19.sh <<'X'
st=$(mktemp -d)
export HOME="$st/home"
ln -s a "$HOME/.claude/skills/x"
X
}
cs_D20() { w scripts/x20.sh <<'X'
d=${d:-$(mktemp -d)}
ln -s a "$d/.claude/skills/x"
X
}
cs_D21() { w scripts/x21.sh <<'X'
st=$(mktemp -d); d="$HOME/.claude/skills"; ln -s a "$d/x"
X
}
cs_D22() { w scripts/x22.sh <<'X'
d="$HOME/.claude/skills"
r=$(hc_ln_relative a "$d/x")
X
}
cs_D32() { w scripts/x32.sh <<'X'
d="$HOME/.claude/skills"
echo $(ln -s a "$d/x")
X
}
cs_D33() { w scripts/x33.sh <<'X'
d="$HOME/.claude/skills"
echo $(hc_ln_relative a "$d/x")
X
}
cs_D34() { w scripts/x34.sh <<'X'
[ -n "${SELFTEST:-}" ] && d=$(mktemp -d)
ln -s a "$d/.claude/skills/x"
X
}
cs_D24() { w scripts/x24.sh <<'X'
. "$HERE/unrelated_lib.sh"
hc_ln_relative a "$HOME/.claude/skills/x"
X
}
cs_D26() { w mcp/x26.sh <<'X'
d="$HOME/.claude/skills"
ln -s a "$d/x"
X
}
cs_D27() { w scripts/tests/fixtures/test_x27.sh <<'X'
d="$HOME/.claude/skills"
ln -s a "$d/x"
X
}
cs_D29() { w scripts/x29.sh <<'X'
ln -s a "${HOME}/.claude/skills/x"
X
}
cs_D30() { w scripts/x30.sh <<'X'
ln -s a ~/.claude/skills/x
X
}
cs_DK() { w scripts/xk.sh <<'X'
d="$HOME/.claude/skills"
{ ln -s a "$d/x"; }
X
}
cs_S1() { printf '%s\t%s\n' scripts/setup.sh 'row for a file that needs no exemption' >> scripts/gates/tracked_symlink_writer_fixture_allowlist.tsv; }
cs_S2() { printf '%s\n' '#!/usr/bin/env bash' 'ln -s a "$1/.claude/skills/x"' > scripts/needs_row.sh; printf '%s\t\n' scripts/needs_row.sh >> scripts/gates/tracked_symlink_writer_fixture_allowlist.tsv; }
cs_S3() { printf '%s\t%s\n' scripts/does_not_exist.sh 'names a file that is not there' >> scripts/gates/tracked_symlink_writer_fixture_allowlist.tsv; }
cs_C15() { w scripts/continued_scratch.sh <<'X'
#!/usr/bin/env bash
st=$(mktemp -d)
ln -s a \
   "$st/.claude/skills/x"
X
}
cs_PT1() { awk -F'\t' 'BEGIN{OFS="\t"} /^#/{print;next} {NF=4; print}' scripts/agent_extensions/platforms.tsv > "$TMP/pt1" && cp "$TMP/pt1" scripts/agent_extensions/platforms.tsv; }

# kind | check expected FAILED | extra check expected FAILED ('-' none)
declare -A CK=( [C1]=car [C2]=car [C3]=car [C4]=car [C5]=car [C6]=car [C7]=car [C8]=car [C9]=car [C10]=car [C11]=car [C12]=car [C13]=car [C14]=car [C15]=car )
declare -A MK=(
 [M2]="A4" [M9]="A4" [M10]="A4" [H1]="A4" [H1b]="A4" [H1c]="A4" [H2]="A4" [H3]="A4" [H4]="A4" [H5]="A4" [H6]="A4" [H6b]="A4"
 [H8]="A3" [H9]="A4 A5" [H11]="A4" [H12]="A4" [H13]="A4" [H14]="A4" [H15]="A4" [H16]="A4"
 [D1]="A4" [D2]="A4" [D3]="A4" [D4]="A4" [D5]="A4" [D6]="A4" [D7]="A4" [D9]="A4" [D10]="A4" [D12]="A4" [D12b]="A4" [D13]="A4"
 [D14]="A4" [D15]="A4" [D16]="A4" [D17]="A4" [D18]="A4" [D19]="A4" [D20]="A4" [D21]="A4" [D22]="A3" [D32]="A4" [D34]="A4" [D33]="A3" [D24]="A3" [D26]="A4" [D27]="A4"
 [D29]="A4" [D30]="A4" [DK]="A4" [M11]="A3" [S1]="A4" [S2]="A4" [S3]="A4" )
cid_of() { case "$1" in A3) echo TSA-A3-ONE-MECHANISM ;; A4) echo TSA-A4-ONE-WRITER ;; A5) echo TSA-A5-DELEGATION ;; esac; }

# behaves <gate> <case> -> 0 when the gate behaves as the case demands
behaves() {
    local gate=$1 n=$2 M="$TMP/c-$2-$RANDOM" rc t
    cp -a "$FIX" "$M"
    ( cd "$M" && "cs_$n" ) >/dev/null 2>&1 || { echo "APPLY-FAILED"; return 2; }
    sgate_run "$gate" "$M" "$M.log"; rc=$?
    if [ -n "${CK[$n]:-}" ]; then
        [ "$rc" -eq 3 ] && [ "$(check_of "$M.log" TSA-A3-ONE-MECHANISM)" = PASS ] && [ "$(check_of "$M.log" TSA-A4-ONE-WRITER)" = PASS ] && return 0
        return 1
    fi
    [ "$rc" -eq 1 ] || return 1
    for t in ${MK[$n]}; do [ "$(check_of "$M.log" "$(cid_of "$t")")" = FAIL ] || return 1; done
    return 0
}
for n in C1 C2 C3 C4 C5 C6 C7 C8 C9 C10 C11 C12 C13 C14 C15; do
    behaves "$GATE" "$n"; r=$?
    [ $r -eq 0 ] && ok "$n: carrier is NOT misclassified (static rc 3, A3/A4 PASS)" || BAD "$n: false positive — the gate refused a carrier"
done
for n in M2 M9 M10 M11 H1 H1b H1c H2 H3 H4 H5 H6 H6b H8 H9 H11 H12 H13 H14 H15 H16 D1 D2 D3 D4 D5 D6 D7 D9 D10 D12 D12b D13 D14 D15 D16 D17 D18 D19 D20 D21 D22 D24 D26 D32 D33 D34 D27 D29 D30 DK S1 S2 S3; do
    behaves "$GATE" "$n"; r=$?
    [ $r -eq 0 ] && ok "$n: disguised writer / bad exemption is caught (${MK[$n]} FAIL)" || BAD "$n: mutation SURVIVED (expected ${MK[$n]} to FAIL)"
done
# F2: a blind destination table must be BLIND, never PASS
M="$TMP/pt1dir"; cp -a "$FIX" "$M"; ( cd "$M" && cs_PT1 ) >/dev/null 2>&1
sgate_run "$GATE" "$M" "$TMP/pt1.log"; rc=$?
if [ "$rc" -eq 2 ] && [ "$(check_of "$TMP/pt1.log" TSA-A3C-CLASSIFIER-CERT)" = BLIND ] && [ "$(check_of "$TMP/pt1.log" TSA-A3-ONE-MECHANISM)" = BLIND ]; then
    ok "PT1: an empty destination table is BLIND (exit 2), not PASS"
else BAD "PT1: empty destination table did not go BLIND (rc $rc)"; sed 's/^/     /' "$TMP/pt1.log"; fi
# F2 (reviewer's own mutation): NF>=8 -> NF>=80 in a COPY of the gate
GB="$TMP/gate-nf80.sh"; python3 - "$GATE" "$GB" <<'P'
import sys
s=open(sys.argv[1]).read(); a="NF>=8 {"
assert a in s; open(sys.argv[2],"w").write(s.replace(a,"NF>=80 {",1))
P
M="$TMP/nf80"; cp -a "$FIX" "$M"; cs_M2_in() { ( cd "$M" && cs_M2 ); }; cs_M2_in
sgate_run "$GB" "$M" "$TMP/nf80.log"; rc=$?
[ "$rc" -eq 2 ] && ok "NF80: a column-drifted extractor with a real second writer present is BLIND (exit 2), not PASS" || { BAD "NF80: rc $rc"; sed 's/^/     /' "$TMP/nf80.log"; }

# F1: no early-exit consumer behind a pipe (SIGPIPE race under pipefail) — by property
lint_pipes() { grep -nE '\|[[:space:]]*(grep[[:space:]]+(-[A-Za-z]*q|-m)|head[[:space:]]|sed[[:space:]]+-n[[:space:]]+.*q|awk[[:space:]].*exit)' "$1" | grep -v '^[0-9]*:[[:space:]]*#' ; }
if [ -z "$(lint_pipes "$GATE")" ]; then ok "F1-lint: the gate has no pipe into an early-exit reader (grep -q / grep -m / head / sed q / awk exit)"
else BAD "F1-lint: early-exit pipe consumer(s) in the gate:"; lint_pipes "$GATE" | sed 's/^/     /'; fi
cp "$GATE" "$TMP/gate-lint.sh"; printf '%s\n' 'if printf x | grep -qF x; then :; fi' >> "$TMP/gate-lint.sh"
[ -n "$(lint_pipes "$TMP/gate-lint.sh")" ] && ok "F1-lint self-check: an injected '| grep -q' IS reported" || BAD "F1-lint self-check: the lint cannot see an injected '| grep -q'"
# F1: determinism N=20 on a large (>=150 KB) and a medium padded real writer
for pn in H1 H1b; do
    M="$TMP/det-$pn"; cp -a "$FIX" "$M"; ( cd "$M" && "cs_$pn" ) >/dev/null 2>&1
    sz=$(wc -c < "$M/scripts/install_links_copycat.sh" | tr -d ' ')
    okc=0; : > "$TMP/det-$pn.hashes"
    for i in $(seq 1 20); do
        sgate_run "$GATE" "$M" "$TMP/det-$pn.$i.log"; rc=$?
        [ "$rc" -eq 1 ] && [ "$(check_of "$TMP/det-$pn.$i.log" TSA-A4-ONE-WRITER)" = FAIL ] && okc=$((okc + 1))
        cksum < "$TMP/det-$pn.$i.log" >> "$TMP/det-$pn.hashes"
    done
    uniq_n=$(sort -u "$TMP/det-$pn.hashes" | wc -l | tr -d ' ')
    if [ "$okc" -eq 20 ] && [ "$uniq_n" -eq 1 ]; then ok "F1-determinism: $pn (${sz} B writer) FAILs A4 in 20/20 runs with 1 distinct output"
    else BAD "F1-determinism: $pn (${sz} B) FAILed A4 in $okc/20 runs, $uniq_n distinct outputs"; fi
done

# --- gate-edit mutants: break ONE classifier rule in a COPY of the gate ------
# <label> <case that depends on the rule> <old> <new>  (python str.replace, once)
gedit() {
    local label=$1 n=$2 old=$3 new=$4 old2=${5:-} new2=${6:-} G="$TMP/gate-$1.sh"
    python3 - "$GATE" "$G" "$old" "$new" "$old2" "$new2" <<'P' || { BAD "$label: the edit did not apply (pattern not found)"; return; }
import sys
s=open(sys.argv[1]).read(); o=sys.argv[3]; n=sys.argv[4]
if o not in s: sys.exit(3)
s=s.replace(o,n,1)
if sys.argv[5]:
    if sys.argv[5] not in s: sys.exit(3)
    s=s.replace(sys.argv[5],sys.argv[6],1)
open(sys.argv[2],"w").write(s)
P
    if behaves "$G" "$n"; then BAD "$label: gate-edit mutant SURVIVED — case $n still behaves correctly with the rule broken"
    else ok "$label: breaking the rule flips $n (killed)"; fi
}
gedit G1-comment-skip-removed C1 'if (c=="#" && !inw) { CEND=i; break }' 'if (0) { CEND=i; break }' 'if (acc == "" && line ~ /^#/) { if (raw ~ /^[}]/) SC=0; next }' 'if (0) { next }'
gedit G2-no-scratch-exemption C3 'if (depth > 8 || v=="" ||' 'if (1) return 0; if (depth > 8 || v=="" ||'
gedit G3-derived-root-unchecked H2 'if (AK[k]=="D" && scratch(AR[k], AS[k], k-1, depth+1)) continue' 'if (AK[k]=="D") continue'
gedit G4-order-ignored D12b 'return (ok && first <= ord) ? 1 : 0' 'return ok ? 1 : 0'
gedit G5-other-assignment-ignored D13 '            ok=0
' '            ok=ok
'
gedit G6-local-shadow-ignored D16 '((s2 SUBSEP v) in LOC) ||' '0 ||'
gedit G7-first-operand-is-dest C3 '        nops++; last=t
' '        nops++; if (nops==1) last=t
'
gedit G8-target-option-ignored H12 'if (t ~ /t/) { j++; tgt=TK[j] }' 'if (0) { j++; tgt=TK[j] }'
gedit G9-only-dash-s H11 'if (t ~ /s/) sym=1' 'if (t=="-s" || t=="-sf" || t=="-sfn") sym=1'
gedit G10-brace-prefix-not-skipped DK '|| TK[p]=="{" || TK[p]=="}"' '|| 0'
gedit G11-library-by-mention H8 '    raw=$0
' '    raw=$0
    if (raw ~ /portable_symlink_lib[.]sh/) LIBSRC=1
'
gedit G12-mechanism-by-mention C4 '    raw=$0
' '    raw=$0
    if (raw ~ /hc_ln_relative|hc_want_relative/) { MECH++; DEST=1 }
'
gedit G13-test-name-exclusion H6 '        mech=${CL_MECH:-0}; prims=' '        case "$f" in */*_test.sh) continue ;; esac
        mech=${CL_MECH:-0}; prims='
gedit G13b-test-prefix-exclusion H6b '        mech=${CL_MECH:-0}; prims=' '        case "$f" in */test_*) continue ;; esac
        mech=${CL_MECH:-0}; prims='
gedit G14-stale-row-unchecked S1 '*) walw_bad="$walw_bad $wp(stale: no longer needs the exemption)" ;;' '*) : ;;'
gedit G15-row-reason-unchecked S2 'if [ -z "${wreason:-}" ]; then' 'if false; then'
gedit G16-any-source-counts D24 '[ "$via" = 1 ] || bad_mech="$bad_mech $f"' '[ -n "$srcw" ] || bad_mech="$bad_mech $f"'
gedit G17-lib-identity-removed C6 'if [ "$f" != "$LIB_REL" ] && [ "$libsrc" != 1 ]; then' 'if [ "$libsrc" != 1 ]; then'
gedit G18-heredoc-scope-removed C5 '    if (match(code, /<<-?' '    if (0 && match(code, /<<-?'
gedit G19-trailing-comment-is-code C13 'code=substr(line, 1, CEND-1)' 'code=line'
gedit G20-quote-concat-not-collapsed H14 'cc=code; gsub(' 'cc=code; if (0) gsub('
gedit G21-embedded-ln-ignored D4 'PLN[PN]=CURLINE; return }' 'PLN[PN]=CURLINE; PN--; return }'
gedit G22-continuation-not-joined C15 'if (line ~ /\\$/) {' 'if (0) {'
gedit G23-wrappers-not-followed D1 'cw ~ /^(command|builtin|exec|sudo|doas|nohup|nice|ionice|env|stdbuf|timeout|xargs|find|flock|setsid|unshare|chroot|fakeroot|strace)$/' 'cw ~ /^(NOPE)$/'
gedit G24-cmdsubst-ln-ignored D32 '|| TK[i] ~ /[$][(]|`/) && TK[i] ~ /(^|[^A-Za-z0-9_.\/-])ln' '|| 0) && TK[i] ~ /(^|[^A-Za-z0-9_.\/-])ln'
gedit G24b-assign-cmdsubst-ln-ignored D6 '            if (TK[i] ~ /[$][(]|`/ && TK[i] ~ /(^|[^A-Za-z0-9_.\/-])ln' '            if (0 && TK[i] ~ /(^|[^A-Za-z0-9_.\/-])ln'
gedit G25-mktemp-template-trusted D17 'if (index(t, "/")>0 || index(t, "$")>0 || !hasT) return 0' 'if (0) return 0'
gedit G26-mktemp-p-trusted D18 'if (pf) { pf=0; if (a[i] !~' 'if (pf) { pf=0; if (0 && a[i] !~'
gedit G27-cond-assign-trusted D34 'if (cond) { addasg(v, "O", ""); return 1 }' 'if (0) { addasg(v, "O", ""); return 1 }'
gedit G28-mech-in-assign-cmdsubst-ignored D22 '            if (TK[i] ~ /[$][(]|`/ && TK[i] ~ /hc_ln_relative|hc_want_relative/) MECH++
            if' '            if (0) MECH++
            if'
gedit G28b-mech-in-cmdsubst-ignored D33 '    for (i=ld; i<=b; i++) if (TK[i] ~ /[$][(]|`/ && TK[i] ~ /hc_ln_relative|hc_want_relative/) MECH++' '    '

# ── verdict ────────────────────────────────────────────────────────────────

# F4: the classifier is POSIX awk — the same verdicts must come out of mawk (the
# Debian default awk) as out of gawk; an awk that cannot run it is BLIND, not PASS.
if command -v mawk >/dev/null 2>&1; then
    MAWKBIN="$TMP/mawkbin"; mkdir -p "$MAWKBIN"; ln -sf "$(command -v mawk)" "$MAWKBIN/awk"
    for n in C3 C5 C13 C15 M2 H2 H12 D6 D13 H1b; do
        PATH="$MAWKBIN:$PATH" behaves "$GATE" "$n"; r=$?
        [ $r -eq 0 ] && ok "mawk: $n gives the same verdict as gawk" || BAD "mawk: $n differs from the gawk verdict"
    done
else
    ok "mawk not installed on this host — mawk leg SKIPPED (not a pass of anything; gawk legs above ran)"
fi

NMUT=${#MK[@]}; NCAR=${#CK[@]}
if [ "$bad" -eq 0 ]; then
    echo "META PASS — CM-TRACKED-SYMLINK-NOT-ABSOLUTE: clean fixture green, $NMUT mutants + gate-edit mutants killed, $NCAR carriers not misclassified, N=3 and N=20 deterministic"
    exit 0
fi
echo "META FAIL — at least one mutation survived or the clean fixture was refused"
exit 1
