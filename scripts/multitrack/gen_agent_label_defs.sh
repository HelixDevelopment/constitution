#!/usr/bin/env bash
# =============================================================================
# gen_agent_label_defs.sh — generate the §11.4.182 / §11.4.231(F) agent-type
#   label definitions: one Claude Code custom agent per (model x effort),
#   named exactly T<N>-<sanitised-branch>-<model>-<effort>.
#
# Purpose : the agents list shows only "<subagent_type>  <live progress>", so the
#   work-stream label is baked into the agent TYPE NAME. The definition also
#   SETS model and effort (frontmatter `model:` / `effort:`). Honest boundary
#   (review 2026-11-03, F2): an Agent call's own `model` / `effort` parameters
#   override that frontmatter, so the definition does not enforce them on its
#   own; guard-track-branch-label.sh warns (or, under AGENT_TYPE_LABEL_ENFORCE=1,
#   blocks) a call whose parameters disagree with the type name.
#   T<N>-<branch>-opus-xhigh is the §11.4.209 reviewer / §11.4.211
#   merge-conflict substrate.
# Usage   : gen_agent_label_defs.sh --track <N> --branch <name> --out-dir <dir>
#             [--models sonnet,opus] [--efforts low,medium,high,xhigh,max]
#             [--colors-file <tsv>] [--check] [--dry-run]
#           gen_agent_label_defs.sh --classify <file>   (prints absent|handmade|edited|genuine)
# Inputs  : the flags above; agent_label_colors.tsv beside this script (DATA:
#   track -> colour, "*" = default); AGENT_LABEL_MODEL_NAMES (below).
#   AGENT_LABEL_MODEL_NAMES = false | true   (DEFAULT false)
#     false -> the model segment is NOT optional: every type name keeps it,
#              T<N>-<branch>-<model>-<effort> (today's canon 11.4.182 extension (8) shape).
#     true  -> the model segment MAY be omitted, so every NON-opus type drops it:
#              T<N>-<branch>-<effort>; the opus types KEEP it, because
#              T<N>-<branch>-opus-<effort> is the 11.4.209 reviewer / 11.4.211
#              merge-conflict substrate and must stay recognisable.
#     In BOTH modes the model: / effort: frontmatter and the
#     (T<N>/<branch> - <alias> - <model> - <effort>) description label are unchanged.
#   Flipping the DEFAULT to true is an OPERATOR decision that needs the canon
#   sentence amended first (this script does not amend Constitution.md); the
#   proposal docs/proposals/1814-182-model-name-optional.md records the exact
#   sentence and the covering tests. Any other value is refused (exit 2, §11.4.201).
# Outputs : <out-dir>/T<N>-<branch>-<model>-<effort>.md files (frontmatter +
#   generated marker line + short project-agnostic worker preamble). Output is
#   deterministic (no timestamps) and idempotent (rerun = byte-identical).
#   --check : write nothing; exit 1 on missing / stale / hand-edited / extra
#             generated files for this track+branch prefix.
#   --dry-run: write nothing; print the plan.
# Exit codes: 0 ok · 1 drift (--check) · 2 usage · 3 a target exists and is
#   HAND-MADE (no generated marker) — refused, nothing written · 4 a target is a
#   generated file that was HAND-EDITED (hash mismatch) — refused, nothing
#   written · 5 internal error.
# Generated-file form (marker is AFTER the closing --- so frontmatter parsing
#   cannot be affected):
#     ---
#     name: ... / description: "..." / model: ... / effort: ... / color: ...
#     ---
#     <!-- generated-by: gen_agent_label_defs.sh v1 (...); content-sha256: <hex>; ... -->
#     <body>
#   content-sha256 covers the frontmatter block + the body (not the marker line).
# Side-effects: writes only inside --out-dir (atomic temp+rename); never deletes.
# Deps    : bash, sha256sum, sed, awk, tr, cmp.
# Cross-refs: §11.4.182, §11.4.231(F), §11.4.209, §11.4.211, §11.4.177 (inherited
#   by reference), §11.4.201 (refuses on unresolvable state), gate
#   CM-AGENT-TYPE-LABEL, docs/scripts/gen_agent_label_defs.md.
# Classification: universal (§11.4.17) — no project literal.
# =============================================================================
set -uo pipefail
unset CDPATH   # a relative cd must never be redirected by CDPATH (review round 6)
# exported functions named like the tools (BASH_FUNC_cd%% ...) must not answer for them (review round 7, cheap hardening)
builtin unset -f cd pwd readlink getconf dirname 2>/dev/null || true
# exact_out CMD [ARGS...]: EXACT := the byte-exact stdout of CMD minus the ONE trailing newline that pwd,
# readlink and printf '%s\n' add. A plain $(...) strips EVERY trailing newline, so a link target or a cwd ending
# in a newline was checked under a different name than the one written (review round 7, R7-1/R7-2). Returns CMD's
# status, or 97 when CMD succeeded but EXACT still holds a newline (every caller refuses such a path).
exact_out() {
  local _eo_r _eo_s=0
  _eo_r="$("$@"; _eo_s=$?; printf x; exit "$_eo_s")" || _eo_s=$?
  _eo_r="${_eo_r%x}"; EXACT="${_eo_r%$'\n'}"
  [ "$_eo_s" -eq 0 ] || return "$_eo_s"
  case "$EXACT" in *$'\n'*) return 97 ;; esac
  return 0
}
# shellcheck disable=SC2329 # invoked indirectly, as the command argument of exact_out
cdpwd() { CDPATH='' builtin cd -P -- "$1" 2>/dev/null && builtin pwd -P; }
# this script's own directory, byte-exact (a copy in 'x\n' beside a decoy 'x' never uses the decoy, R7)
_src="${BASH_SOURCE[0]}"; case "$_src" in */*) _srcd="${_src%/*}" ;; *) _srcd=. ;; esac
case "$_srcd" in '') _srcd=/ ;; /*) ;; *) _srcd="./$_srcd" ;; esac
if ! exact_out cdpwd "$_srcd" || [ -z "$EXACT" ]; then echo "gen_agent_label_defs: cannot resolve this script's own directory exactly (unreadable, or its path holds a newline)" >&2; exit 5; fi
HERE="$EXACT"
MODELS_ALLOWED=(sonnet opus)
EFFORTS_ALLOWED=(low medium high xhigh max)
COLORS_ALLOWED=(red blue green yellow purple orange pink cyan)

# --- sha256_stdin: the sha256 of stdin, independent of the working directory. Measured on this
# host (review round 6): uutils coreutils 0.8.0 'sha256sum' with no file argument fails with
# "-: Is a directory" when the cwd holds a DIRECTORY named '-', so it runs from '/'.
sha256_stdin() { (builtin cd / && sha256sum) | cut -d' ' -f1; }
# --- classify <file>: absent | handmade | edited | genuine
MARK_RE='^<!-- generated-by: gen_agent_label_defs\.sh v1 .*content-sha256: ([0-9a-f]{64});'
classify() {
  local f="$1" k mk want got
  # a relative name is read as ./<name>: sed/awk would take "-y.md" for an option (review round 7, R7-4)
  case "$f" in /*) ;; *) f="./$f" ;; esac
  [ -e "$f" ] || { echo absent; return; }
  [ "$(sed -n 1p "$f" 2>/dev/null)" = "---" ] || { echo handmade; return; }
  k="$(awk 'NR>1 && $0=="---" {print NR; exit}' "$f")"
  [ -n "$k" ] || { echo handmade; return; }
  mk="$(sed -n "$((k+1))p" "$f")"
  if ! [[ "$mk" =~ $MARK_RE ]]; then echo handmade; return; fi
  want="${BASH_REMATCH[1]}"
  got="$({ sed -n "1,${k}p" "$f"; sed -n "$((k+2)),\$p" "$f"; } | sha256_stdin)"
  if [ "$want" = "$got" ]; then echo genuine; else echo edited; fi
}


track=""; branch=""; out_dir=""; models="sonnet,opus"; efforts="low,medium,high,xhigh,max"
colors_file="$HERE/agent_label_colors.tsv"; do_check=0; dry=0

usage() { sed -n '2,59p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2; }
die2() { echo "gen_agent_label_defs: $*" >&2; exit 2; }

while [ $# -gt 0 ]; do
  case "$1" in
    --track)       [ $# -ge 2 ] || die2 "--track needs a value"; track="$2"; shift 2 ;;
    --branch)      [ $# -ge 2 ] || die2 "--branch needs a value"; branch="$2"; shift 2 ;;
    --out-dir)     [ $# -ge 2 ] || die2 "--out-dir needs a value"; out_dir="$2"; shift 2 ;;
    --models)      [ $# -ge 2 ] || die2 "--models needs a value"; models="$2"; shift 2 ;;
    --efforts)     [ $# -ge 2 ] || die2 "--efforts needs a value"; efforts="$2"; shift 2 ;;
    --colors-file) [ $# -ge 2 ] || die2 "--colors-file needs a value"; colors_file="$2"; shift 2 ;;
    --classify)    [ $# -ge 2 ] || die2 "--classify needs a file"; classify "$2"; exit 0 ;;
    --check)       do_check=1; shift ;;
    --dry-run)     dry=1; shift ;;
    -h|--help)     usage; exit 0 ;;
    *)             die2 "unknown argument '$1'" ;;
  esac
done

case "$track" in ''|*[!0-9]*) die2 "--track must be a decimal number (got '${track}')" ;; esac
[ "${#track}" -le 9 ] || die2 "--track must have at most 9 digits (got '${track}')"
track="$((10#$track))"   # T007 and T7 are the same track (review 2026-11-03, F9)
[ -n "$branch" ]  || die2 "--branch is required"
[ -n "$out_dir" ] || die2 "--out-dir is required"
# A relative out-dir is used as ./<dir>, so every path handed to a tool starts with / or ./ and a
# name such as '-', '--' or '-x' is never read as an option (review round 6, R6-1 hygiene).
case "$out_dir" in /*) ;; *) out_dir="./$out_dir" ;; esac
case "$colors_file" in /*) ;; *) colors_file="./$colors_file" ;; esac   # awk must never read it as an option (R7-4)

in_set() { # value set...
  local v="$1"; shift; local x
  for x in "$@"; do [ "$x" = "$v" ] && return 0; done
  return 1
}
split_list() { printf '%s' "$1" | tr ',' ' '; }
read -r -a MODEL_LIST <<<"$(split_list "$models")"
read -r -a EFFORT_LIST <<<"$(split_list "$efforts")"
[ "${#MODEL_LIST[@]}" -gt 0 ]  || die2 "--models is empty"
[ "${#EFFORT_LIST[@]}" -gt 0 ] || die2 "--efforts is empty"
for m in "${MODEL_LIST[@]}";  do in_set "$m" "${MODELS_ALLOWED[@]}" || die2 "model '$m' not in {sonnet,opus}"; done
for e in "${EFFORT_LIST[@]}"; do in_set "$e" "${EFFORTS_ALLOWED[@]}" || die2 "effort '$e' not in {low,medium,high,xhigh,max}"; done

# --- branch sanitisation: lowercase, '/'->'-', only [a-z0-9-], collapsed, trimmed
san="$(printf '%s' "$branch" | tr '[:upper:]' '[:lower:]' | sed -e 's#/#-#g' -e 's/[^a-z0-9-]/-/g' -e 's/--*/-/g' -e 's/^-//' -e 's/-$//')"
[ -n "$san" ] || die2 "branch '$branch' sanitises to an empty name"
# label branch text: the raw branch only when it is plain; otherwise the sanitised form
case "$branch" in
  *[!A-Za-z0-9._/-]*) label_branch="$san" ;;
  *)                  label_branch="$branch" ;;
esac
case "$label_branch" in *' '*|*')'*|*'"'*|*"\\"*) label_branch="$san" ;; esac

# --- colour by track (DATA file)
[ -r "$colors_file" ] || { echo "gen_agent_label_defs: colours file unreadable: $colors_file" >&2; exit 2; }
color="$(awk -F'\t' -v t="$track" '/^#/ || NF<2 {next} $1==t {print $2; f=1; exit} $1=="*" {d=$2} END{ if(!f && d!="") print d }' "$colors_file")"
in_set "$color" "${COLORS_ALLOWED[@]}" || { echo "gen_agent_label_defs: colour '${color}' for track $track not in the supported set" >&2; exit 2; }

cap() { case "$1" in sonnet) echo Sonnet ;; opus) echo Opus ;; *) echo "$1" ;; esac; }

# --- model segment in the TYPE NAME (§11.4.182 extension (8)) ---------------------------------
# AGENT_LABEL_MODEL_NAMES = false | true   (DEFAULT false)
#   false (DEFAULT) -> the model segment is NOT optional: every type name keeps it,
#                      T<N>-<branch>-<model>-<effort> (today's canon shape, byte-identical).
#   true            -> the model segment MAY be omitted: every NON-opus type drops it,
#                      T<N>-<branch>-<effort>; opus types KEEP it (the §11.4.209 reviewer /
#                      §11.4.211 merge-conflict substrate).
# The default is a DATA decision (config/agent_label.conf) and is byte-identical to the
# pre-switch generator; flipping it needs the canon sentence amended FIRST (this script never
# amends the canon) - docs/proposals/1814-182-model-name-optional.md records both.
# An unrecognised value is refused (§11.4.201(4) fail closed, never a guessed default).
case "${AGENT_LABEL_MODEL_NAMES:-false}" in
  false) model_optional=0 ;;
  true)  model_optional=1 ;;
  *) echo "gen_agent_label_defs: AGENT_LABEL_MODEL_NAMES must be 'false' or 'true' (got '${AGENT_LABEL_MODEL_NAMES}')" >&2; exit 2 ;;
esac
# model_in_type <model>: does this model's type name carry the model segment?
model_in_type() { [ "$model_optional" -eq 0 ] || [ "$1" = opus ]; }
# type_name <model> <effort>: the agent TYPE name (and so the file basename) for one (model, effort)
type_name() {
  if model_in_type "$1"; then printf 'T%s-%s-%s-%s' "$track" "$san" "$1" "$2"
  else printf 'T%s-%s-%s' "$track" "$san" "$2"; fi
}

# --- render <model> <effort>: the full expected file content on stdout
render() {
  local m="$1" e="$2" name fm body hash
  name="$(type_name "$m" "$e")"
  fm="$(printf -- '---\nname: %s\ndescription: "(T%s/%s - <alias> - %s - %s) T%s/%s worker on %s at %s effort. The work-stream label is baked into this agent type. This definition sets model and effort, but an Agent call that passes its own model or effort parameter would override them, so leave those parameters unset or equal to the type name (constitution 11.4.182, 11.4.231(F)). The Agent description must still carry the live label and the item id."\nmodel: %s\neffort: %s\ncolor: %s\n---' \
    "$name" "$track" "$label_branch" "$m" "$e" "$track" "$label_branch" "$(cap "$m")" "$e" "$m" "$e" "$color")"
  body="$(printf 'You are a worker agent for track T%s, branch %s, running on %s at %s effort. The model and the effort are set by this agent definition; the dispatching call must not override them with its own model or effort parameter.\nFollow the dispatching prompt exactly and stay inside its scope. Report concrete evidence (commands run, outputs, file paths), never narrated success. Do not commit, push, tag or change shared state unless the prompt says so.' \
    "$track" "$label_branch" "$(cap "$m")" "$e")"
  if [ "$m" = opus ] && [ "$e" = xhigh ]; then
    body="$body
This type is the independent code-review (11.4.209) and merge-conflict-resolution (11.4.211) substrate: Opus at xhigh effort, as set by this definition (valid only when the dispatching call does not override the model or the effort). Act as a structurally separate verifier, never as the author of the work under review."
  fi
  hash="$({ printf '%s\n' "$fm"; printf '%s\n' "$body"; } | sha256_stdin)"
  [[ "$hash" =~ ^[0-9a-f]{64}$ ]] || { echo "gen_agent_label_defs: sha256 of the rendered content failed" >&2; return 1; }
  printf '%s\n' "$fm"
  printf '<!-- generated-by: gen_agent_label_defs.sh v1 (constitution 11.4.182/11.4.231(F)); content-sha256: %s; regenerate with the generator, do not edit -->\n' "$hash"
  printf '%s\n' "$body"
}

TMPS=()
# shellcheck disable=SC2329 # this function is invoked indirectly through the EXIT trap handler
cleanup() { local t; for t in "${TMPS[@]:-}"; do [ -n "$t" ] && rm -f -- "$t"; done; }
trap cleanup EXIT

declare -A STATE
declare -A ME      # target file -> "<model> <effort>" (the shape decides the NAME, never the parse-back)
TARGETS=()
for m in "${MODEL_LIST[@]}"; do
  for e in "${EFFORT_LIST[@]}"; do
    f="$out_dir/$(type_name "$m" "$e").md"
    dup=0; for t in "${TARGETS[@]:-}"; do [ "$t" = "$f" ] && dup=1; done
    [ "$dup" -eq 1 ] && continue
    TARGETS+=("$f"); ME[$f]="$m $e"
  done
done

# decide each target's state
nhand=0; nedit=0; ndrift=0
for f in "${TARGETS[@]}"; do
  c="$(classify "$f")"
  case "$c" in
    absent)   STATE[$f]="absent" ;;
    handmade) STATE[$f]="handmade"; nhand=$((nhand+1)) ;;
    edited)   STATE[$f]="edited";   nedit=$((nedit+1)) ;;
    genuine)
      # shellcheck disable=SC2086 # ME[$f] is "<model> <effort>": split on purpose
      if render ${ME[$f]} | cmp -s - "$f"; then STATE[$f]="same"; else STATE[$f]="stale"; fi ;;
  esac
done

# extra generated files for this track+branch prefix (check mode)
EXTRA=()
if [ -d "$out_dir" ]; then
  shopt -s nullglob
  for f in "$out_dir"/T"${track}"-"${san}"-*.md; do
    b="${f##*/}"
    # BOTH shapes are in scope: T<N>-<branch>-<model>-<effort> and (model-less) T<N>-<branch>-<effort>
    [[ "$b" =~ ^T${track}-${san}-(sonnet-|opus-)?(low|medium|high|xhigh|max)\.md$ ]] || continue
    inset=0; for t in "${TARGETS[@]}"; do [ "$t" = "$f" ] && inset=1; done
    [ "$inset" -eq 1 ] && continue
    cl="$(classify "$f")"
    case "$cl" in genuine|edited) EXTRA+=("$f") ;; esac   # hand-made files are never "extra"
  done
  shopt -u nullglob
fi

if [ "$do_check" -eq 1 ]; then
  for f in "${TARGETS[@]}"; do
    case "${STATE[$f]}" in
      same) echo "OK       ${f##*/}" ;;
      *)    echo "DRIFT    ${f##*/} (${STATE[$f]})"; ndrift=$((ndrift+1)) ;;
    esac
  done
  for f in "${EXTRA[@]:-}"; do [ -n "$f" ] && { echo "DRIFT    ${f##*/} (extra generated file)"; ndrift=$((ndrift+1)); }; done
  echo "gen_agent_label_defs: --check T${track}/${label_branch}: ${#TARGETS[@]} expected, ${ndrift} drift"
  [ "$ndrift" -eq 0 ] && exit 0 || exit 1
fi

# write / dry-run: refuse before touching anything
if [ "$nhand" -gt 0 ] || [ "$nedit" -gt 0 ]; then
  for f in "${TARGETS[@]}"; do
    case "${STATE[$f]}" in
      handmade) echo "REFUSE   ${f##*/} exists and is HAND-MADE (no generated marker); not overwriting" >&2 ;;
      edited)   echo "REFUSE   ${f##*/} is a generated file that was HAND-EDITED (hash mismatch); not overwriting" >&2 ;;
    esac
  done
  [ "$nhand" -gt 0 ] && exit 3
  exit 4
fi

nw=0; nu=0
for f in "${TARGETS[@]}"; do
  case "${STATE[$f]}" in
    same)
      echo "UNCHANGED ${f##*/}"; nu=$((nu+1)) ;;
    absent|stale)
      if [ "$dry" -eq 1 ]; then echo "PLAN     ${f##*/} (${STATE[$f]})"; nw=$((nw+1)); continue; fi
      mkdir -p -- "$out_dir" || { echo "gen_agent_label_defs: cannot create $out_dir" >&2; exit 5; }
      tmp="$out_dir/.${f##*/}.tmp.$$"; TMPS+=("$tmp")
      # shellcheck disable=SC2086 # ME[$f] is "<model> <effort>": split on purpose
      render ${ME[$f]} >"$tmp" || { echo "gen_agent_label_defs: render failed for ${f##*/}" >&2; exit 5; }
      mv -f -- "$tmp" "$f" || { echo "gen_agent_label_defs: cannot place ${f##*/}" >&2; exit 5; }
      echo "WROTE    ${f##*/} (${STATE[$f]})"; nw=$((nw+1)) ;;
  esac
done
echo "gen_agent_label_defs: T${track}/${label_branch}: ${#TARGETS[@]} definitions, written=${nw} unchanged=${nu}$([ "$dry" -eq 1 ] && echo ' (dry-run)')"
exit 0
