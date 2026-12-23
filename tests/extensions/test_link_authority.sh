#!/usr/bin/env bash
# =============================================================================
# test_link_authority.sh — §11.4.115 polarity + idempotency guard for the ONE
# agent-extension link authority (CON-655: SC-01 ping-pong, SC-10 host-baked
# tracked links).
# =============================================================================
# ── Purpose ─────────────────────────────────────────────────────────────────
#   Prove, behaviourally and on LINK TARGETS (never merely on exit codes), that:
#     LA-T1  ONE AUTHORITY     the authority wires every declared platform
#                              destination through the shared mechanism, and the
#                              delegating installer adds `.claude/skills` only —
#                              never `.pi/*`, never `.opencode/*`
#     LA-T2  NO FLIP           a second and third consecutive run of EITHER
#                              installer leaves every stored target
#                              BYTE-IDENTICAL (the ping-pong is gone)
#     LA-T3  SELF-HEALING      a host-baked ABSOLUTE link planted by hand is
#                              repaired to the portable text in ONE run, and the
#                              repair is stable on the next run
#     LA-T4  NO CONTAINMENT    an agent directory that is a symlink ESCAPING the
#                              project is refused, and NOTHING is written outside
#     LA-T5  OUTSIDE-REPO      user-scope links land in the (fixture) home, never
#                              in the project, and a repository can never track
#                              them: `.claude/` is gitignored, so the only
#                              destinations that end up tracked are the
#                              repo-internal ones — which T2 proves are relative
#     LA-T6  GITIGNORE RULE    a project-scope link under `.claude/` is ignored by
#                              git in a real repository (checked with
#                              `git check-ignore`, not by reading .gitignore)
#
# ── Fixtures ────────────────────────────────────────────────────────────────
#   Everything happens under a fresh temp root with its OWN $HOME (exported for
#   the fixture processes) — the operator's real ~/.pi, ~/.claude and ~/.config
#   are never read for wiring decisions and never written.
#
# Usage : bash tests/extensions/test_link_authority.sh
# Exit  : 0 all PASS (skips are not failures but are printed), 1 any FAIL
# Deps  : bash, git, find, readlink, cmp, mktemp
# Xref  : §11.4.111 · §11.4.30 · §11.4.201 · §11.4.227 · §11.4.251 · §11.4.273
#         · docs/scripts/install_agent_extensions.md · CM-TRACKED-SYMLINK-NOT-ABSOLUTE
# Classification: universal (§11.4.17)
# =============================================================================
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
REPO=$(cd -- "$SELF_DIR/../.." && pwd -P) || exit 2
AUTH="$REPO/scripts/agent_extensions/install_agent_extensions.sh"
OTHER="$REPO/scripts/install_cli_agent_plugins.sh"
LIB="$REPO/scripts/portable_symlink_lib.sh"
for f in "$AUTH" "$OTHER" "$LIB"; do
    [ -f "$f" ] || { echo "FATAL: missing $f"; exit 2; }
done

TMP=$(mktemp -d "${TMPDIR:-/tmp}/link_authority.XXXXXX") || exit 2
trap 'rm -rf "$TMP"' EXIT INT TERM
export HOME="$TMP/home"
mkdir -p "$HOME/.claude" "$HOME/.pi/agent" "$HOME/.config/opencode"

pass_n=0; fail_n=0; skip_n=0
P() { pass_n=$((pass_n + 1)); printf 'PASS  %s\n' "$*"; }
F() { fail_n=$((fail_n + 1)); printf 'FAIL  %s\n' "$*"; }
S() { skip_n=$((skip_n + 1)); printf 'SKIP  %s\n' "$*"; }

PROJ="$TMP/proj"; mkdir -p "$PROJ"
manifest() { ( cd "$1" && find . -type l -print0 2>/dev/null | while IFS= read -r -d '' l; do
                   printf '%s\t%s\n' "${l#./}" "$(readlink -- "$l")"; done ) | LC_ALL=C sort; }
run_auth() { bash "$AUTH" --project-root "$PROJ" --home "$HOME" --scope project --non-interactive --quiet >/dev/null 2>&1; }
run_other() { bash "$OTHER" "$PROJ" --skills-only >/dev/null 2>&1; }

# ── LA-T1 one authority ────────────────────────────────────────────────────
run_auth
after_auth=$(manifest "$PROJ")
n_pi=$(printf '%s\n' "$after_auth" | grep -c '^\.pi/skills/' || true)
n_ext=$(printf '%s\n' "$after_auth" | grep -c '^\.pi/extensions/' || true)
n_claude=$(printf '%s\n' "$after_auth" | grep -c '^\.claude/skills/' || true)
if [ "${n_pi:-0}" -gt 0 ] && [ "${n_ext:-0}" -gt 0 ] && [ "${n_claude:-0}" -gt 0 ]; then
    P "LA-T1 the authority wired .pi/skills ($n_pi), .pi/extensions ($n_ext) and .claude/skills ($n_claude)"
else
    F "LA-T1 the authority did not wire every declared destination (pi/skills=$n_pi pi/ext=$n_ext claude=$n_claude)"
fi
# The delegating installer must add ONLY .claude/skills — never .pi/*, never
# .opencode/* (that would be the second writer the gate refuses).
PROJ2="$TMP/proj_otheronly"; mkdir -p "$PROJ2"
( cd "$REPO" && bash "$OTHER" "$PROJ2" --skills-only >/dev/null 2>&1 )
other_only=$(manifest "$PROJ2")
bad_scope=$(printf '%s\n' "$other_only" | grep -vE '^\.(claude|gemini|qwen)/' | grep -vE '^(prompts|\.claude-plugin|\.mcp\.json)' | grep -cE '^\.pi/|^\.opencode/' || true)
if [ "${bad_scope:-0}" -eq 0 ]; then
    P "LA-T1 the delegating installer writes no .pi/* or .opencode/* link of its own ($(printf '%s\n' "$other_only" | wc -l | tr -d ' ') links, all .claude/*)"
else
    F "LA-T1 the delegating installer wrote $bad_scope .pi/.opencode link(s) — it must own ONE destination set"
fi

# ── LA-T2 no flip: two more consecutive runs, targets byte-identical ────────
m0=$(manifest "$PROJ")
run_other; m1=$(manifest "$PROJ")
run_auth;  m2=$(manifest "$PROJ")
run_other; m3=$(manifest "$PROJ")
run_auth;  m4=$(manifest "$PROJ")
flip=""
for m in "$m1" "$m2" "$m3" "$m4"; do [ "$m" = "$m0" ] || flip="$flip yes"; done
if [ -z "$flip" ]; then
    P "LA-T2 four further runs (A,B,A,B) left all $(printf '%s\n' "$m0" | wc -l | tr -d ' ') stored targets BYTE-IDENTICAL — no ping-pong"
else
    F "LA-T2 a re-run changed the stored targets:$(diff <(printf '%s\n' "$m0") <(printf '%s\n' "$m2") | head -6 | tr '\n' ' ')"
fi
# Determinism N=3 on the whole sequence (§11.4.50).
d1=$(manifest "$PROJ"); run_auth; run_other; d2=$(manifest "$PROJ"); run_other; run_auth; d3=$(manifest "$PROJ")
if [ "$d1" = "$d2" ] && [ "$d2" = "$d3" ]; then
    P "LA-T2 determinism: N=3 identical manifests across repeated anchor runs"
else
    F "LA-T2 determinism: the manifests diverged across identical runs"
fi

# ── LA-T3 self-healing: an absolute link is repaired in ONE run ─────────────
# shellcheck source=/dev/null
. "$LIB"
plant_target="$PROJ/.pi/skills/constitution"
before_rel=$(readlink -- "$plant_target" 2>/dev/null)
rm -f "$plant_target"
ln -s "$REPO/skills/constitution" "$plant_target"      # the SC-10 defect, by hand
run_auth
after_1=$(readlink -- "$plant_target" 2>/dev/null)
want=$(hc_want_relative "$REPO/skills/constitution" "$plant_target")
run_auth
after_2=$(readlink -- "$plant_target" 2>/dev/null)
if [ -n "$after_1" ] && [ "$after_1" = "$want" ] && [ "$after_2" = "$after_1" ]; then
    P "LA-T3 a hand-planted ABSOLUTE link ('$REPO/skills/constitution') was repaired to '$after_1' in one run and is stable"
else
    F "LA-T3 absolute link not repaired (after run 1: '${after_1:-<none>}', want '$want', after run 2: '${after_2:-<none>}', was '$before_rel')"
fi

# ── LA-T4 containment: an escaping agent dir is refused ────────────────────
OUTSIDE="$TMP/outside"; mkdir -p "$OUTSIDE"
PROJ3="$TMP/proj_escape"; mkdir -p "$PROJ3"
ln -s "$OUTSIDE" "$PROJ3/.pi"
out3=$(bash "$AUTH" --project-root "$PROJ3" --home "$HOME" --scope project --non-interactive --quiet 2>&1)
n_out=$(find "$OUTSIDE" -mindepth 1 2>/dev/null | wc -l | tr -d ' ')
# `printf | grep -q` under `set -o pipefail` reports the WRITER's SIGPIPE as the
# pipeline status, so a matching grep can still read as a non-match (§11.4.201(12)
# instrument footgun). Match with a case statement instead.
case "$out3" in *REFUSED*) said_refused=1 ;; *) said_refused=0 ;; esac
if [ "$n_out" -eq 0 ] && [ "$said_refused" -eq 1 ]; then
    P "LA-T4 a .pi/ symlink escaping the project is REFUSED and nothing was written outside it"
elif [ "$n_out" -eq 0 ]; then
    F "LA-T4 nothing was written outside, but the refusal was not reported (silent skip)"
else
    F "LA-T4 the authority wrote $n_out entr(ies) OUTSIDE the project through an escaping .pi/ symlink"
fi

# ── LA-T5 user scope stays outside the project, and is untracked ────────────
PROJ4="$TMP/proj_userscope"; mkdir -p "$PROJ4"
bash "$AUTH" --project-root "$PROJ4" --home "$HOME" --scope user --non-interactive --quiet >/dev/null 2>&1
u_home=$(find "$HOME" -type l 2>/dev/null | wc -l | tr -d ' ')
u_proj=$(find "$PROJ4" -type l 2>/dev/null | wc -l | tr -d ' ')
if [ "$u_home" -gt 0 ] && [ "$u_proj" -eq 0 ]; then
    P "LA-T5 user scope wrote $u_home link(s) into the fixture HOME and 0 into the project"
else
    F "LA-T5 user scope wiring wrong (home=$u_home project=$u_proj)"
fi

# ── LA-T6 a repository cannot track a .claude/ link ────────────────────────
GITPROJ="$TMP/gitproj"; mkdir -p "$GITPROJ/.claude/skills"
( cd "$GITPROJ" && git init -q . 2>/dev/null
  cp "$REPO/.gitignore" . 2>/dev/null || true
  ln -s ../../x .claude/skills/x ) >/dev/null 2>&1
cp_ignore=0
[ -f "$REPO/.gitignore" ] && cp_ignore=1
if [ "$cp_ignore" -eq 0 ]; then
    S "LA-T6 no repository .gitignore to copy — the gitignore rule is asserted by the gate instead"
elif ( cd "$GITPROJ" && git check-ignore -q .claude/skills/x ); then
    P "LA-T6 git IGNORES a project-scope .claude/skills link (git check-ignore), so an outside-repo destination can never become tracked state"
else
    F "LA-T6 .claude/ is NOT gitignored — a project-scope agent link could be committed"
fi

# ── LA-T7 file-writing axes (MCP / instructions / hooks) refuse an escaping WRITE TARGET ────────────────
# LA-T4 covers one shape (an escaping agent DIRECTORY on the MCP axis). The three file-writing axes also write
# LEAF files (AGENTS.md, CLAUDE.md, .mcp.json, .claude/settings.json); a leaf that is a symlink out of the project,
# live or dangling, in a sibling directory sharing the project's name as a prefix, or an escaping .claude directory
# must be REFUSED and leave the outside tree byte-identical (review R2-1 of PR 111: four mutants of
# ae_write_target_contained survived LA-T4 alone).
export CODEGRAPH_BIN=/bin/true     # the MCP axis must not skip on a host without the codegraph CLI
t7_run() { bash "$AUTH" --project-root "$1" --home "$HOME" --scope project --platforms claude,pi --only mcp,instructions,hooks --non-interactive --quiet 2>&1; }
t7_sum() { ( cd "$1" && find . -mindepth 1 \( -type f -o -type l -o -type d \) -printf '%y %p\n' | LC_ALL=C sort; find . -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum ) | sha256sum | cut -c1-16; }
t7_case() { # t7_case <n> <live|dangling> <out|evil> <leaf relative path>
    local kind=$2 where=$3 leaf=$4 pr out o before after said
    pr="$TMP/t7_$1"; mkdir -p "$pr/.claude"
    if [ "$where" = evil ]; then o="$pr-evil"; else o="$TMP/out_t7_${1}"; fi
    mkdir -p "$o"
    [ "$kind" = live ] && printf '{}\n' > "$o/target"
    ln -s "$o/target" "$pr/$leaf"
    before=$(t7_sum "$o"); out=$(t7_run "$pr"); after=$(t7_sum "$o")
    case "$out" in *REFUSED*) said=1 ;; *) said=0 ;; esac
    if [ "$before" = "$after" ] && [ "$said" -eq 1 ]; then
        P "LA-T7 $leaf ($kind leaf link, outside=$where) REFUSED and the outside tree is unchanged"
    else
        F "LA-T7 $leaf ($kind leaf link, outside=$where): refused=$said outside-unchanged=$([ "$before" = "$after" ] && echo yes || echo NO)"
    fi
}
n=0
for where in out evil; do
    for kind in live dangling; do
        for leaf in CLAUDE.md AGENTS.md .claude/settings.json; do
            n=$((n + 1)); t7_case "$n" "$kind" "$where" "$leaf"
        done
    done
done
# (c) .claude is an escaping DIRECTORY link; .claude/settings.json is checked OUTSIDE
pr="$TMP/t7_cdir"; o="$TMP/t7_cdir_out"; mkdir -p "$pr" "$o"; printf '{"keep":1}\n' > "$o/settings.json"
ln -s "$o" "$pr/.claude"
before=$(t7_sum "$o"); out=$(t7_run "$pr"); after=$(t7_sum "$o")
case "$out" in *REFUSED*) said=1 ;; *) said=0 ;; esac
if [ "$before" = "$after" ] && [ "$said" -eq 1 ]; then
    P "LA-T7 an escaping .claude directory link is REFUSED and its outside settings.json is unchanged"
else
    F "LA-T7 escaping .claude directory: refused=$said outside-unchanged=$([ "$before" = "$after" ] && echo yes || echo NO)"
fi
# (d) positive control: CLAUDE.md -> AGENTS.md INSIDE the project is still written (the guard is not a blanket refusal)
pr="$TMP/t7_pos"; mkdir -p "$pr"; printf 'doc\n' > "$pr/AGENTS.md"; ln -s AGENTS.md "$pr/CLAUDE.md"
# claude ALONE: with pi in the run, the pi row writes AGENTS.md first and the claude row reports already-present,
# so the marker would be there even if CLAUDE.md were refused (review R3-1 of PR 111). Also fail on any REFUSED row.
d_out=$(bash "$AUTH" --project-root "$pr" --home "$HOME" --scope project --platforms claude --only mcp,instructions,hooks --non-interactive --quiet 2>&1)
case "$d_out" in *REFUSED*) d_refused=1 ;; *) d_refused=0 ;; esac
if [ "$d_refused" -eq 0 ] && grep -q 'helix-agent-extensions:begin' "$pr/AGENTS.md" 2>/dev/null && [ -L "$pr/CLAUDE.md" ] && [ "$(readlink "$pr/CLAUDE.md")" = AGENTS.md ]; then
    P "LA-T7 positive control: CLAUDE.md -> AGENTS.md inside the project is still written through"
else
    F "LA-T7 positive control: an in-project CLAUDE.md -> AGENTS.md link was refused or not written"
fi

printf '\n== link-authority: PASS=%s FAIL=%s SKIP=%s ==\n' "$pass_n" "$fail_n" "$skip_n"
[ "$fail_n" -eq 0 ] || exit 1
exit 0
