#!/usr/bin/env bash
# ============================================================================
# skill_budget_gate.sh — CM-SKILL-SURFACE-BUDGET
# ============================================================================
# Why this gate exists (the defect it is built to catch):
#   The per-turn cost of the available-skills list depends on TWO things the
#   project does not control: how many skills are active, and whether the
#   platform renders them NAME-ONLY or NAME+DESCRIPTION. Measured on this host
#   2026-09-07 (claude 2.1.263) over a 955-skill pool:
#       name-only          ~29 KB   (~7.3K tokens/turn)
#       name+description  ~423 KB  (~106K tokens/turn)   <- 14x cliff
#   An upstream change to description-eager rendering would silently cost ~100K
#   tokens EVERY TURN with nothing watching. This gate makes that break LOUDLY.
#
#   It therefore budgets BOTH render modes: a project can be safe today and one
#   upstream release away from catastrophe, and the gate refuses to certify a
#   surface that would blow up under the eager render.
#
# Usage:
#   skill_budget_gate.sh [PROJECT_ROOT]
# Env (project instantiation, §11.4.35):
#   HELIX_SKILL_BUDGET_NAME_BYTES  default 4096
#   HELIX_SKILL_BUDGET_DESC_BYTES  default 24576
# Exit: 0 PASS · 1 FAIL (budget exceeded, explicit reason) · 2 BLIND (the gate could
#       not see the skills directory, or its own counter failed its control needle).
#       Never silent (§11.4.201). BLIND is not PASS: before WP7 a root without
#       .claude/skills printed 0 skills and PASS, which a project with no skill
#       wiring at all could not tell from a project with a minimal core.
# What it counts: the entries of <root>/.claude/skills only. It does NOT count plugin
#   skills, user-scope skills (~/.claude/skills) or built-in skills; it says so in its output.
# ============================================================================
set -uo pipefail
SA_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
. "$SA_DIR/skill_activation_lib.sh"

LIM_NAME="${HELIX_SKILL_BUDGET_NAME_BYTES:-4096}"
LIM_DESC="${HELIX_SKILL_BUDGET_DESC_BYTES:-24576}"

case "$LIM_NAME" in ''|*[!0-9]*) echo "  BLIND: HELIX_SKILL_BUDGET_NAME_BYTES='$LIM_NAME' is not a non-negative integer" >&2; echo "        This is not a PASS: the gate cannot compare against a limit it cannot read." >&2; exit 2;; esac
case "$LIM_DESC" in ''|*[!0-9]*) echo "  BLIND: HELIX_SKILL_BUDGET_DESC_BYTES='$LIM_DESC' is not a non-negative integer" >&2; echo "        This is not a PASS: the gate cannot compare against a limit it cannot read." >&2; exit 2;; esac

blind() { echo "  BLIND: $*" >&2; echo "        This is not a PASS: the gate could not measure the skill surface." >&2; exit 2; }

# count_skills <dir> — sets C_FOUND C_ACTIVE C_NOTACTIVE C_BNAME C_BDESC C_WORST C_WORSTLEN.
# Returns 2 when a SKILL.md exists but cannot be read (an under-count would be silent).
count_skills() {
  local d="$1" e p nm dsc
  local LC_ALL=C   # ${#x} then counts BYTES, which is what the report says
  C_FOUND=0; C_ACTIVE=0; C_NOTACTIVE=0; C_BNAME=0; C_BDESC=0; C_WORST=""; C_WORSTLEN=0
  for e in "$d"/*; do
    [ -e "$e" ] || [ -L "$e" ] || continue
    C_FOUND=$((C_FOUND+1))
    if [ -d "$e" ] && { [ ! -r "$e" ] || [ ! -x "$e" ]; }; then return 2; fi   # cannot look inside: not "not active"
    p="$e/SKILL.md"
    if [ ! -f "$p" ]; then C_NOTACTIVE=$((C_NOTACTIVE+1)); continue; fi   # dangling link, or a directory with no SKILL.md
    [ -r "$p" ] || return 2
    nm="$(basename "$e")"
    dsc="$(awk '
      /^description:/ && !seen { seen=1; v=$0; sub(/^description: */,"",v)
        if (v ~ /^[>|][-+0-9]*[ \t]*$/) { blk=1; lit=(substr(v,1,1)=="|"); out=""; first=1; next }
        print v; exit }
      blk { if ($0 ~ /^[ \t]/ || $0 ~ /^$/) { line=$0; sub(/^[ \t]+/,"",line)
              if (first) { out=line; first=0 } else { out=out (lit?"\n":" ") line }
              next }
            else { print out; done=1; exit } }
      END { if (blk && !done) print out }' "$p" 2>/dev/null)" || return 2
    C_ACTIVE=$((C_ACTIVE+1))
    C_BNAME=$((C_BNAME + ${#nm} + 3))          # "- <name>\n"
    C_BDESC=$((C_BDESC + ${#nm} + ${#dsc} + 5))  # "- <name>: <description>\n"
    if [ ${#dsc} -gt $C_WORSTLEN ]; then C_WORSTLEN=${#dsc}; C_WORST="$nm"; fi
  done
  return 0
}

# Control needle (§11.4.201(7)(b), §11.4.273): the counter must see ONE known skill in a
# scratch directory that holds a LINK to it, and ZERO in an empty one, before its answer
# about the real project is believed.
CN="$(mktemp -d)" || blind "cannot create a scratch directory for the control needle"
: "${CN:?}"
mkdir -p "$CN/pool/needle" "$CN/pool/blk" "$CN/pos" "$CN/neg"
printf -- '---\nname: needle\ndescription: control needle\n---\n' > "$CN/pool/needle/SKILL.md"
printf -- '---\nname: blk\ndescription: >-\n  ab\n  cd\n---\n' > "$CN/pool/blk/SKILL.md"
ln -s "$CN/pool/needle" "$CN/pos/needle"
ln -s "$CN/pool/blk" "$CN/pos/blk"
count_skills "$CN/pos"; _pos="$C_ACTIVE"; _pn="$C_BNAME"; _pd="$C_BDESC"
count_skills "$CN/neg"; _neg="$C_ACTIVE"; _nn="$C_BNAME"; _nd="$C_BDESC"
rm -rf -- "${CN:?}"
# exact expectations: needle 6+3=9 / 6+14+5=25 ; blk (folded "ab cd") 3+3=6 / 3+5+5=13 ; empty dir 0 / 0 / 0
[ "$_pos" = "2" ] && [ "$_pn" = "15" ] && [ "$_pd" = "38" ] && [ "$_neg" = "0" ] && [ "$_nn" = "0" ] && [ "$_nd" = "0" ] \
  || blind "the counter failed its control needle (linked+block skills: count ${_pos}/bytes ${_pn}/${_pd}, expected 2/15/38; empty dir: ${_neg}/${_nn}/${_nd}, expected 0/0/0)"

if [ -d "${1:-$PWD}" ]; then root="$(sa_project_root "${1:-$PWD}")"; else blind "project root '${1:-$PWD}' is not a directory"; fi
adir="$(sa_active_dir "$root")"
[ -d "$adir" ] || blind "no skills directory at $adir (nothing is wired, or the path is not a directory)"
[ -r "$adir" ] && [ -x "$adir" ] || blind "cannot read the skills directory $adir"
count_skills "$adir" || blind "a SKILL.md under $adir exists but cannot be read; the count would be too low"
n="$C_ACTIVE"; b_name="$C_BNAME"; b_desc="$C_BDESC"; worst="$C_WORST"; worst_len="$C_WORSTLEN"

echo "CM-SKILL-SURFACE-BUDGET"
echo "  root                     : $root"
echo "  skills directory         : $adir"
echo "  entries found            : $C_FOUND"
echo "  active skills            : $n"
echo "  not active               : $C_NOTACTIVE  (dangling link, or no readable SKILL.md)"
echo "  render name-only         : ${b_name} B  (~$((b_name/4)) tok/turn)   limit ${LIM_NAME} B"
echo "  render name+description  : ${b_desc} B  (~$((b_desc/4)) tok/turn)   limit ${LIM_DESC} B"
[ -n "$worst" ] && echo "  longest description      : ${worst} (${worst_len} B)"
echo "  NOT COUNTED              : plugin skills, user-scope skills (~/.claude/skills) and built-in skills; a session lists those too"

rc=0
if [ "$b_name" -gt "$LIM_NAME" ]; then
  echo "  FAIL: name-only render ${b_name} B exceeds ${LIM_NAME} B — too many skills are active." >&2
  echo "        Deactivate what this project does not need every session, or raise HELIX_SKILL_BUDGET_NAME_BYTES deliberately." >&2
  rc=1
fi
if [ "$b_desc" -gt "$LIM_DESC" ]; then
  echo "  FAIL: name+description render ${b_desc} B exceeds ${LIM_DESC} B." >&2
  echo "        This is the cost you would pay if the platform switched to a description-eager render." >&2
  rc=1
fi
[ "$rc" = "0" ] && echo "  PASS"
exit $rc
