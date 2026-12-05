#!/usr/bin/env bash
# scripts/lib/wizard_ui.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   The ONE output convention shared by the install/update wizards
#   (scripts/setup.sh, scripts/update.sh, scripts/install.sh) and reusable by any
#   script that wants the same look (CON-651).
#
#   Before this file each script invented its own feedback: setup.sh had hs_ok /
#   hs_warn / hs_err beside a legacy info / warn / error pair that hardcoded ANSI
#   escapes and so coloured output even in a pipe; update.sh had say / warn / vsay
#   with no prefix at all; neither printed a summary of what it changed. The result
#   was output you could not grep, colour leaking into CI logs, and no way for a
#   test to assert an outcome without matching English prose.
#
#   This file fixes that with three things:
#     1. ONE level vocabulary with a STABLE, fixed-width prefix per level, so a
#        line can be classified with a regex and columns never shift.
#     2. ONE colour decision, made once in ui_init, honouring NO_COLOR / TERM=dumb
#        / non-TTY / WU_COLOR=never|always (§11.4.201: a displayed fact is stated,
#        not guessed).
#     3. ONE machine-readable mode (WU_JSON=1 -> JSON Lines on stdout) plus an
#        optional log file, so a test asserts a JSON field, not prose.
#
#   THE PREFIX TABLE (the whole convention). The five LEVEL prefixes are each
#   exactly 5 characters wide, so a level's text always starts in column 6 and
#   columns never shift between levels; `==>` is 4 characters because it is the
#   step HEADING (it starts at column 1 and introduces the step it names). A
#   line's level is therefore greppable with an anchored regex:
#
#     level    prefix   stream  meaning
#     step     "==> "   stdout  a step of the plan (numbered when a total is set)
#     info     "  -> "  stdout  progress / what is happening now
#     ok       "  ok "  stdout  something was CHANGED and verified
#     detail   "  .. "  stdout  verbose detail / progress line start
#     warn     "  !! "  stderr  succeeded with a caveat
#     skip     "  ?? "  stderr  deliberately not done, WITH a reason
#     error    "  xx "  stderr  a step FAILED (counted in the summary)
#
#   The markers are deliberately ASCII in every locale: this output is pasted into
#   issues and CI logs, and ASCII survives every font, terminal and encoding.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   . scripts/lib/wizard_ui.sh
#   ui_init                      # decide colour/TTY/unicode once, after flag parsing
#   ui_banner "install wizard"   # the logo banner (see the degradation matrix)
#   ui_step "Install constitution"
#   ui_info "fetching from github"
#   ui_ok   "installed at submodules/constitution"
#   ui_present "helix-deps.yaml"           # already there (idempotent re-run)
#   ui_skip "codegraph indexing" "codegraph not installed"
#   ui_warn "no agent platform detected"
#   ui_err  "clone failed"
#   ui_summary "setup"           # prints the tally; returns 1 if anything failed
#
#   Configuration (all optional, read at ui_init time):
#     WU_COLOR=auto|always|never   colour decision            (default auto)
#     WU_JSON=0|1                  JSON Lines instead of prose (default 0)
#     WU_QUIET=0|1                 suppress info/ok/detail     (default 0)
#     WU_VERBOSE=0|1               also print detail           (default 0)
#     WU_LOG=FILE                  append every event to FILE  (never truncated)
#     WU_BANNER=auto|always|never  banner policy               (default auto)
#     WU_BANNER_DELAY=SEC          per-frame reveal delay      (default 0.035)
#     WU_PROJECT=NAME              banner/summary title
#     WU_ART_FILE=FILE             art data file (default <this dir>/logo_ascii.txt)
#
#   BANNER DEGRADATION MATRIX (the whole policy, one table):
#
#     condition                                   banner printed
#     ------------------------------------------  ------------------------------
#     WU_BANNER=never / --no-banner                nothing at all
#     WU_BANNER=always                            full art, ONE static frame, no
#                                                 animation (for a log, not a human)
#     auto + TTY + TERM!=dumb + no $CI + !quiet    full art, animated reveal
#     auto + anything else (pipe, CI, dumb, quiet) ONE title line, no art
#     art requested but the art cannot be read     title line + an honest detail
#                                                 line; never a blank rectangle
#
#   Only the "animated reveal" row can emit ANY terminal control: and even that
#   row emits no escape sequence for the animation itself — the reveal APPENDS rows
#   rather than redrawing with cursor-up codes, so the animation cannot leak
#   terminal control into a log. Colour escapes appear only when the colour
#   decision above says yes.
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   WU_ART_FILE, or <this directory>/logo_ascii.txt — the art generated from the
#   real logo by scripts/lib/gen_logo_ascii.py. A host that cannot read a file
#   (setup.sh piped from curl) defines ui_art_rows itself; see "art source" below.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   Prose on stdout/stderr in the prefix table above, or one JSON object per line
#   on stdout when WU_JSON=1. Nothing is written to disk unless WU_LOG is set.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Prints only; appends to WU_LOG when set. Never exits, never touches git, the
#   network or $HOME: the caller decides what a failure means. ui_summary returns
#   a status rather than exiting, so a caller keeps control of its exit code.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash >= 4.2, coreutils. No external command is required: TTY detection uses
#   `[ -t 1 ]`, the locale is read from the environment, and the reveal delay uses
#   `sleep` only when present (absent `sleep` makes the reveal instant, never an
#   error).
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.201 (a degradation states its resolved reason; an unresolvable signal
#   takes the safe default), §11.4.289 (no stubbed output: the banner is the real
#   generated art or an honest title, never a fake), §11.4.273 (an empty result is
#   not by itself evidence), §11.4.18 (this doc block + docs/scripts/wizard_ui.md),
#   §11.4.50 (deterministic output: no timestamps in JSON, so tests are stable).
#   Consumers: scripts/setup.sh (carries an IDENTICAL inline copy of the marked
#   block below, because it is piped from curl and has no checkout to source from —
#   the copy is kept honest by scripts/gates/cm_wizard_ui_block_consistent.sh),
#   scripts/update.sh, scripts/install.sh.
#   Docs: docs/scripts/wizard_ui.md, docs/guides/setup_script.md
#   Tests: tests/wizard_ui/run_all.sh
# Classification: universal (§11.4.17).

# >>> WIZARD_UI_SHARED (canonical; scripts/setup.sh carries an identical copy) >>>
# ui__now -> seconds (integer). Used for progress durations only and never emitted
# into JSON, so a test's assertion never depends on the clock.
ui__now() { printf '%s' "${SECONDS:-0}"; }

# ui__state — make every variable this convention reads exist, ONCE.
# This exists because a script running under `set -u` may emit a warning from an
# early flag-validation path BEFORE ui_init is reached (setup.sh does exactly
# that: an unknown argument is reported before the colour decision is made). Under
# `set -u` an unset WU_C_RED is a hard abort, so the safe default is established
# here instead of assuming a call order the caller does not guarantee (§11.4.201).
ui__state() {
  [ -n "${WU_STATE_READY:-}" ] && return 0
  : "${WU_COLOR:=auto}"; : "${WU_JSON:=0}"; : "${WU_QUIET:=0}"; : "${WU_VERBOSE:=0}"
  : "${WU_LOG:=}"; : "${WU_BANNER:=auto}"; : "${WU_BANNER_DELAY:=0.035}"
  : "${WU_PROJECT:=Helix Constitution}"
  : "${WU_C_RESET:=}"; : "${WU_C_RED:=}"; : "${WU_C_GREEN:=}"; : "${WU_C_YELLOW:=}"
  : "${WU_C_BLUE:=}"; : "${WU_C_BOLD:=}"; : "${WU_C_DIM:=}"
  WU_TTY=${WU_TTY:-0}; WU_COLOR_ON=${WU_COLOR_ON:-0}; WU_UNICODE=${WU_UNICODE:-0}
  WU_SEQ=${WU_SEQ:-0}; WU_STEP_N=${WU_STEP_N:-0}; WU_STEP_TOTAL=${WU_STEP_TOTAL:-0}
  WU_ART_CACHE=${WU_ART_CACHE:-}; WU_ART_ROWS=${WU_ART_ROWS:-0}
  WU_PROG_LABEL=${WU_PROG_LABEL:-}; WU_PROG_T0=${WU_PROG_T0:-0}
  # The five record arrays must exist too: `ui_summary` reads ${#WU_FAILED[@]},
  # and under `set -u` an UNSET array is a hard "unbound variable" abort. The
  # ${VAR+x} form tests existence without reading the value, so this is safe
  # under `set -u` and does not clobber an array a caller already filled.
  [ -n "${WU_CHANGED+x}" ] || WU_CHANGED=()
  [ -n "${WU_ALREADY+x}" ] || WU_ALREADY=()
  [ -n "${WU_SKIPPED+x}" ] || WU_SKIPPED=()
  [ -n "${WU_FAILED+x}" ]  || WU_FAILED=()
  [ -n "${WU_WARNED+x}" ]  || WU_WARNED=()
  WU_STATE_READY=1
  return 0
}

# ui_init — decide TTY / colour / unicode ONCE. Every later function reads this
# decision, so a mid-run environment change cannot produce half-coloured output.
# All defaults are resolved here (not at source time) so the marked block is pure
# function definitions and can be embedded in a script that must not execute
# anything while being parsed.
ui_init() {
  ui__state
  : "${WU_COLOR:=auto}"
  : "${WU_JSON:=0}"
  : "${WU_QUIET:=0}"
  : "${WU_VERBOSE:=0}"
  : "${WU_LOG:=}"
  : "${WU_BANNER:=auto}"
  : "${WU_BANNER_DELAY:=0.035}"
  : "${WU_PROJECT:=Helix Constitution}"
  WU_TTY=0; WU_COLOR_ON=0; WU_UNICODE=0
  WU_SEQ=0; WU_STEP_N=0; WU_STEP_TOTAL=${WU_STEP_TOTAL:-0}
  WU_PROG_LABEL=''; WU_PROG_T0=0
  WU_CHANGED=(); WU_ALREADY=(); WU_SKIPPED=(); WU_FAILED=(); WU_WARNED=()
  local on=0
  if [ -t 1 ]; then WU_TTY=1; fi
  case "$WU_COLOR" in
    always) on=1 ;;
    never)  on=0 ;;
    *)      # auto: a real terminal, no NO_COLOR, and not a dumb terminal.
            if [ "$WU_TTY" = 1 ] && [ -z "${NO_COLOR:-}" ] && [ "${TERM:-dumb}" != dumb ]; then on=1; fi ;;
  esac
  WU_COLOR_ON=$on
  case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
    *[Uu][Tt][Ff]*) WU_UNICODE=1 ;;
    *)              WU_UNICODE=0 ;;
  esac
  if [ "$on" = 1 ]; then
    WU_C_RESET=$'\033[0m'; WU_C_RED=$'\033[31m'; WU_C_GREEN=$'\033[32m'
    WU_C_YELLOW=$'\033[33m'; WU_C_BLUE=$'\033[34m'; WU_C_BOLD=$'\033[1m'
    WU_C_DIM=$'\033[2m'
  else
    WU_C_RESET=''; WU_C_RED=''; WU_C_GREEN=''; WU_C_YELLOW=''
    WU_C_BLUE=''; WU_C_BOLD=''; WU_C_DIM=''
  fi
  return 0
}

# ui__jesc VAR TEXT — assign TEXT escaped for a JSON string to VAR (no subshell,
# so it is cheap enough for a loop).
ui__jesc() {
  local s=$2
  s=${s//\\/\\\\}; s=${s//\"/\\\"}
  s=${s//$'\t'/\\t}; s=${s//$'\n'/\\n}; s=${s//$'\r'/\\r}
  printf -v "$1" '%s' "$s"
}

# ui__emit LEVEL TEXT — the single sink. Every public function funnels here, so
# the prefix table, the JSON shape and the log file are defined in exactly one
# place and cannot drift apart.
ui__emit() {
  ui__state
  local level=$1 text=$2 prefix stream=1 esc='' line
  case "$level" in
    step)   prefix='==> '; esc=$WU_C_BOLD ;;
    info)   prefix='  -> '; esc=$WU_C_BLUE ;;
    ok)     prefix='  ok '; esc=$WU_C_GREEN ;;
    warn)   prefix='  !! '; esc=$WU_C_YELLOW; stream=2 ;;
    skip)   prefix='  ?? '; esc=$WU_C_DIM;    stream=2 ;;
    error)  prefix='  xx '; esc=$WU_C_RED;    stream=2 ;;
    *)      prefix='  .. '; esc=$WU_C_DIM ;;
  esac
  WU_SEQ=$((WU_SEQ + 1))
  if [ "$WU_JSON" = 1 ]; then
    local jt jl jp
    ui__jesc jt "$text"; ui__jesc jl "$level"; ui__jesc jp "${prefix% }"
    line=$(printf '{"event":"log","level":"%s","prefix":"%s","seq":%d,"text":"%s"}' \
      "$jl" "$jp" "$WU_SEQ" "$jt")
  else
    line=$(printf '%s%s%s%s' "$esc" "$prefix" "$text" "$WU_C_RESET")
  fi
  if [ "$stream" = 2 ]; then
    printf '%s\n' "$line" >&2
  else
    printf '%s\n' "$line"
  fi
  [ -n "${WU_LOG:-}" ] && printf '%s\n' "$line" >>"$WU_LOG" 2>/dev/null
  return 0
}

# ── levels ────────────────────────────────────────────────────────────────────
ui_step() {
  WU_STEP_N=$((WU_STEP_N + 1))
  if [ "$WU_JSON" = 0 ] && [ "${WU_STEP_TOTAL:-0}" -gt 0 ]; then
    ui__emit step "[$WU_STEP_N/$WU_STEP_TOTAL] $*"
  else
    ui__emit step "$*"
  fi
}
ui_info()   { [ "${WU_QUIET:-0}" = 1 ] && return 0; ui__emit info "$*"; }
ui_ok()     { [ "${WU_QUIET:-0}" = 1 ] && return 0; WU_CHANGED+=("$*"); ui__emit ok "$*"; }
ui_warn()   { WU_WARNED+=("$*"); ui__emit warn "$*"; }
ui_err()    { WU_FAILED+=("$*"); ui__emit error "$*"; }
ui_detail() { { [ "${WU_VERBOSE:-0}" = 1 ] || [ "${WU_QUIET:-0}" = 1 ]; } && return 0; ui__emit detail "$*"; }

# ui_skip WHAT [WHY] — a deliberate omission. The WHY matters: an omission without
# a reason is indistinguishable from a bug (§11.4.3 SKIP-with-reason).
ui_skip() {
  local what=$1 why=${2:-}
  if [ -z "$why" ]; then why='no reason given'; fi
  WU_SKIPPED+=("$what"$'\t'"$why")
  ui__emit skip "$what - $why"
}

# ui_present TEXT — record something ALREADY in place. Kept separate from ui_ok so
# the summary can tell "this run changed it" from "it was already correct".
ui_present() { [ "${WU_QUIET:-0}" = 1 ] && return 0; WU_ALREADY+=("$*"); ui__emit info "$* (already present)"; }

# ── progress ─────────────────────────────────────────────────────────────────
# ui_progress_start LABEL — announce a long step before it runs.
ui_progress_start() {
  WU_PROG_LABEL=$1
  WU_PROG_T0=$(ui__now)
  [ "${WU_QUIET:-0}" = 1 ] && return 0
  ui__emit detail "start: $1"
  return 0
}

# ui_progress_tick [TEXT] — a live line, only on an interactive terminal, only in
# text mode, only when verbose. A \r in a log file is garbage, so it is never
# written there; off a TTY this prints nothing at all.
ui_progress_tick() {
  { [ "$WU_TTY" = 1 ] && [ "$WU_JSON" = 0 ] && [ "$WU_QUIET" = 0 ] && [ "${WU_VERBOSE:-0}" = 1 ]; } || return 0
  printf '\r%s  .. %s%s' "$WU_C_DIM" "${1:-$WU_PROG_LABEL}" "$WU_C_RESET" >&2
  return 0
}

# ui_progress_done [ok|fail] — close the label with its duration.
ui_progress_done() {
  local st=${1:-ok} t0=${WU_PROG_T0:-0} dur=$(( $(ui__now) - t0 ))
  if { [ "$WU_TTY" = 1 ] && [ "$WU_JSON" = 0 ] && [ "${WU_VERBOSE:-0}" = 1 ] && [ "$WU_QUIET" = 0 ]; }; then
    printf '\r\033[K' >&2
  fi
  if [ "$st" = ok ]; then
    [ "${WU_QUIET:-0}" = 1 ] || ui__emit ok "$WU_PROG_LABEL (${dur}s)"
  else
    ui__emit error "$WU_PROG_LABEL (${dur}s)"
  fi
  return 0
}

# ── summary ──────────────────────────────────────────────────────────────────
# ui_summary TITLE — the per-run tally: what changed, what was already present,
# what was skipped and why, what failed. Returns 1 when anything failed (so the
# caller keeps ownership of its exit code); 0 otherwise, warnings included.
ui_summary() {
  ui__state
  local title=${1:-run}
  local n_changed=${#WU_CHANGED[@]} n_already=${#WU_ALREADY[@]}
  local n_skipped=${#WU_SKIPPED[@]} n_failed=${#WU_FAILED[@]} n_warned=${#WU_WARNED[@]}
  local result=ok
  [ "$n_failed" -gt 0 ] && result=failed
  if [ "$WU_JSON" = 1 ]; then
    local e k s title_e
    ui__jesc title_e "$title"
    printf '{"event":"summary","title":"%s","result":"%s",' "$title_e" "$result"
    printf '"counts":{"changed":%d,"already":%d,"skipped":%d,"warned":%d,"failed":%d},' \
      "$n_changed" "$n_already" "$n_skipped" "$n_warned" "$n_failed"
    printf '"changed":['
    k=0; for s in ${WU_CHANGED[@]+"${WU_CHANGED[@]}"}; do ui__jesc e "$s"
      [ "$k" -gt 0 ] && printf ','; printf '"%s"' "$e"; k=$((k + 1)); done
    printf '],"already":['
    k=0; for s in ${WU_ALREADY[@]+"${WU_ALREADY[@]}"}; do ui__jesc e "$s"
      [ "$k" -gt 0 ] && printf ','; printf '"%s"' "$e"; k=$((k + 1)); done
    printf '],"skipped":['
    k=0; for s in ${WU_SKIPPED[@]+"${WU_SKIPPED[@]}"}; do
      [ "$k" -gt 0 ] && printf ','
      ui__jesc e "${s%%$'\t'*}"; printf '{"what":"%s",' "$e"
      ui__jesc e "${s#*$'\t'}"; printf '"why":"%s"}' "$e"; k=$((k + 1)); done
    printf '],"failed":['
    k=0; for s in ${WU_FAILED[@]+"${WU_FAILED[@]}"}; do ui__jesc e "$s"
      [ "$k" -gt 0 ] && printf ','; printf '"%s"' "$e"; k=$((k + 1)); done
    printf ']}\n'
  else
    printf '\n'
    ui__emit step "$title - summary"
    [ "$n_changed" -gt 0 ] && printf '      changed:   %d\n' "$n_changed"
    [ "$n_already" -gt 0 ] && printf '      present:   %d\n' "$n_already"
    [ "$n_skipped" -gt 0 ] && printf '      skipped:   %d\n' "$n_skipped"
    [ "$n_warned"  -gt 0 ] && printf '      warnings:  %d\n' "$n_warned"
    printf '      failed:    %d\n' "$n_failed"
    local s
    for s in ${WU_SKIPPED[@]+"${WU_SKIPPED[@]}"}; do
      printf '      ? %s (%s)\n' "${s%%$'\t'*}" "${s#*$'\t'}"
    done
    if [ "$n_failed" -gt 0 ]; then
      printf '\n'
      for s in ${WU_FAILED[@]+"${WU_FAILED[@]}"}; do ui__emit error "$s"; done
      ui__emit error "RESULT: FAILED"
    else
      ui__emit ok "RESULT: OK"
    fi
  fi
  [ "$n_failed" -gt 0 ] && return 1
  return 0
}

# ── banner ───────────────────────────────────────────────────────────────────
# ui__banner_mode -> art | title | none (the matrix in this file's header).
ui__banner_mode() {
  case "${WU_BANNER:-auto}" in
    never)  printf 'none' ; return 0 ;;
    always) printf 'art'  ; return 0 ;;
  esac
  # --quiet is an explicit request for no decorative output at all: honour it here
  # rather than relying on the title branch's own quiet handling, so the matrix in
  # this file's header and the code agree exactly.
  [ "${WU_QUIET:-0}" = 1 ] && { printf 'none'; return 0; }
  if [ "$WU_TTY" = 1 ] && [ "${TERM:-dumb}" != dumb ] && [ -z "${CI:-}" ]; then
    printf 'art'
  else
    printf 'title'
  fi
}

# ui__art_load — fill WU_ART_CACHE from ui_art_rows (once, lazily). Returns 1 when
# the art is unavailable, which is a legitimate state (a piped run with no
# checkout): the banner then degrades to its title line (§11.4.201(4)).
ui__art_load() {
  WU_ART_CACHE=${WU_ART_CACHE:-}
  WU_ART_ROWS=${WU_ART_ROWS:-0}
  [ -n "$WU_ART_CACHE" ] && return 0
  local raw
  raw=$(ui_art_rows 2>/dev/null) || return 1
  [ -n "$raw" ] || return 1
  # Strip the data file's provenance header when present; a host that emits bare
  # rows (setup.sh's inline block) passes through unchanged.
  WU_ART_CACHE=$(printf '%s\n' "$raw" | sed -n '/^--- art ---$/,$p' | sed '1d')
  [ -n "$WU_ART_CACHE" ] || WU_ART_CACHE=$raw
  WU_ART_ROWS=$(printf '%s\n' "$WU_ART_CACHE" | grep -c '' 2>/dev/null || printf '0')
  return 0
}

# ui__art_rule — a rule exactly as wide as the art, so the banner reads as a block.
ui__art_rule() {
  local w=0 line rule
  while IFS= read -r line; do [ "${#line}" -gt "$w" ] && w=${#line}; done <<EOF
${WU_ART_CACHE:-}
EOF
  [ "$w" -lt 8 ] && w=8
  printf -v rule '%*s' "$w" ''
  printf '%s' "${rule// /-}"
}

# ui__reveal_art — the animation: a top-down reveal that APPENDS. Each frame
# prints only rows not yet printed, so the seal draws itself and the final screen
# is exactly the static art. Appending needs no cursor-control escape, so the
# animation can never leak terminal control sequences; and it runs only on an
# interactive terminal (the matrix above).
ui__reveal_art() {
  local total=${WU_ART_ROWS:-0} chunk printed=0 line
  if [ "$WU_TTY" != 1 ] || [ "$WU_JSON" = 1 ] || [ "${WU_QUIET:-0}" = 1 ] \
     || ! command -v sleep >/dev/null 2>&1; then
    printf '%s\n' "${WU_ART_CACHE:-}"
    return 0
  fi
  chunk=$(( total / 6 )); [ "$chunk" -lt 1 ] && chunk=1
  while IFS= read -r line; do
    printed=$((printed + 1))
    printf '%s%s%s\n' "$WU_C_DIM" "$line" "$WU_C_RESET"
    if [ $((printed % chunk)) -eq 0 ] && [ "$printed" -lt "$total" ]; then
      sleep "$WU_BANNER_DELAY" 2>/dev/null || true
    fi
  done <<EOF
${WU_ART_CACHE:-}
EOF
  return 0
}

# ui_banner [SUBTITLE] — print the banner per the matrix, then return. The ONLY
# escape sequences it can emit are colour ones, and only when ui_init enabled
# colour; the reveal itself is pure text (§ see ui__reveal_art).
ui_banner() {
  local subtitle=${1:-} mode
  mode=$(ui__banner_mode)
  [ "$mode" = none ] && return 0
  ui__art_load >/dev/null 2>&1 || true
  if [ "$mode" = title ]; then
    if [ "$WU_JSON" = 1 ]; then
      ui__emit step "$WU_PROJECT${subtitle:+ - $subtitle}"
    else
      printf '%s==> %s%s%s\n' "$WU_C_BOLD" "$WU_PROJECT" \
        "${subtitle:+ - $subtitle}" "$WU_C_RESET"
    fi
    return 0
  fi
  if [ "${WU_ART_ROWS:-0}" -le 0 ]; then
    # Art was requested but is unreadable. Say so (a silent blank would be the
    # "absence of error = pass" bluff) and fall back to the title (§11.4.201).
    if [ "$WU_JSON" = 0 ]; then
      printf '%s==> %s%s\n' "$WU_C_BOLD" "$WU_PROJECT" "$WU_C_RESET"
      WU_QUIET=0 ui__emit info "banner art unavailable - title only"
    fi
    return 0
  fi
  if [ "$WU_JSON" = 0 ]; then
    local rule; rule=$(ui__art_rule)
    ui__reveal_art
    printf '%s%s%s\n' "$WU_C_DIM" "$rule" "$WU_C_RESET"
    printf '  %s%s%s\n' "$WU_C_BOLD" "$WU_PROJECT" "$WU_C_RESET"
    [ -n "$subtitle" ] && printf '  %s%s%s\n' "$WU_C_DIM" "$subtitle" "$WU_C_RESET"
    printf '%s%s%s\n\n' "$WU_C_DIM" "$rule" "$WU_C_RESET"
  fi
  return 0
}
# <<< WIZARD_UI_SHARED <<<

# ── art source ───────────────────────────────────────────────────────────────
# Deliberately OUTSIDE the shared block: where the art comes from is the one thing
# a host legitimately differs on. scripts/update.sh (always a checkout) reads the
# generated data file; scripts/setup.sh may be piped from curl with no checkout and
# defines ui_art_rows from its inline generated block instead. A host that defines
# ui_art_rows before sourcing this file keeps its own definition.
if ! declare -F ui_art_rows >/dev/null 2>&1; then
  ui_art_rows() {
    local f=${WU_ART_FILE:-}
    if [ -z "$f" ]; then
      f="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" 2>/dev/null && pwd -P)/logo_ascii.txt"
    fi
    [ -r "$f" ] || return 1
    cat -- "$f"
  }
fi
