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

# ── Part 4: golden-FALSE-with-carrier (§11.4.201(1)) + disguise mutants ─────
# The writer classifier must (a) NOT fire on carriers that merely MENTION an
# agent destination (a comment, a *_test.sh file, a fixture link under a
# mktemp-rooted scratch tree) and (b) STILL fire on a real second writer that
# dresses itself up as one (so the carrier exemptions are not a hole).
carrier() { # <label> <shell-snippet operating in $M> — gate must stay exit 0, A3+A4 PASS
    local label=$1 snippet=$2 M="$TMP/car-$1"
    cp -a "$FIX" "$M"
    ( cd "$M" && eval "$snippet" ) || { BAD "$label: carrier did not apply"; return; }
    gate_run "$M" "$TMP/$label.log"; local crc=$?
    if [ "$crc" -eq 0 ] && [ "$(check_of "$TMP/$label.log" TSA-A3-ONE-MECHANISM)" = PASS ] \
       && [ "$(check_of "$TMP/$label.log" TSA-A4-ONE-WRITER)" = PASS ]; then
        ok "$label: carrier is NOT misclassified as a link writer (gate exit 0, A3/A4 PASS)"
    else
        BAD "$label: false positive — gate refused a carrier (exit $crc)"; sed 's/^/     /' "$TMP/$label.log"
    fi
}

# C1 — destination named only in a COMMENT, with an unrelated bare `ln -s`.
carrier C1-comment-only-mention '
    printf "%s\n" "#!/usr/bin/env bash" "# links live under ~/.claude/skills (prose only)" \
        "ln -s \"\$1\" \"\$2\"" > scripts/mentions_dest_in_comment.sh'
# C2 — a *_test.sh fixture that links under a real destination name.
carrier C2-test-file-fixture '
    printf "%s\n" "#!/usr/bin/env bash" "mkdir -p \"\$S/.claude/skills\"" \
        "ln -s \"\$X\" \"\$S/.claude/skills/x\"" > scripts/thing_mutation_test.sh'
# C3 — fixture link rooted in a mktemp scratch tree (one transitive hop).
carrier C3-scratch-rooted-fixture '
    printf "%s\n" "#!/usr/bin/env bash" "st=\$(mktemp -d)" "nc=\"\$st/nc\"" \
        "mkdir -p \"\$nc/.pi/extensions\"" "ln -s ../x \"\$nc/.pi/extensions/x.ts\"" \
        > scripts/selftest_host.sh'

# M9 — a REAL second writer: destination rooted in $HOME, not a scratch var.
mutant M9-real-writer-not-scratch TSA-A4-ONE-WRITER FAIL '
    printf "%s\n" "#!/usr/bin/env bash" "st=\$(mktemp -d)" \
        "ln -s \"\$1\" \"\$HOME/.claude/skills/x\"" > scripts/real_second_writer.sh'
# M10 — a real writer that reuses a scratch var name but roots the link at HOME
# (scratch var exists, link is NOT under it): must still fail.
mutant M10-scratch-var-present-link-elsewhere TSA-A4-ONE-WRITER FAIL '
    printf "%s\n" "#!/usr/bin/env bash" "st=\$(mktemp -d)" "dst=\"\$HOME/.claude/skills\"" \
        "ln -sfn \"\$1\" \"\$dst/x\"" > scripts/real_second_writer2.sh'
# M11 — mechanism bypass: writer names the destination in code, uses hc_ln_relative
# but never sources the portable library.
mutant M11-writer-without-library TSA-A3-ONE-MECHANISM FAIL '
    printf "%s\n" "#!/usr/bin/env bash" "d=\"\$HOME/.claude/skills\"" \
        "hc_ln_relative \"\$1\" \"\$d/x\"" > scripts/mech_bypass.sh'

# ── verdict ────────────────────────────────────────────────────────────────
if [ "$bad" -eq 0 ]; then
    echo "META PASS — CM-TRACKED-SYMLINK-NOT-ABSOLUTE: clean fixture green, 11 mutants killed, 3 carriers not misclassified, N=3 deterministic"
    exit 0
fi
echo "META FAIL — at least one mutation survived or the clean fixture was refused"
exit 1
