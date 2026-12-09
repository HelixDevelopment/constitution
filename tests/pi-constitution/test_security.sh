#!/usr/bin/env bash
# shellcheck disable=SC2034  # T_NAME, OUT and RC are shared with lib.sh
# tests/pi-constitution/test_security.sh — security properties of the pi-constitution plugin:
# no secrets in manifests, no network access at install/runtime, no code execution at install,
# no forbidden APIs, triage codes are deterministic (not model prose).
#
# Oracle strategy: SPECIFIED (expected outcomes hand-written from the security contract).
#
# Run: bash tests/pi-constitution/test_security.sh
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _gx_v in GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL; do unset "$_gx_v"; done; unset _gx_v  # extra variables this file clears beyond the canonical list (CON-653)
. "$(dirname "$0")/lib.sh"
new_sandbox
T_NAME=security
# Opt-in assertion floor (T_MIN_ASSERTIONS, see lib.sh): S0 2 + S1 1 + S2 1 + S3 1 + S4 4 + S5 2.
T_MIN_ASSERTIONS=11

PLUGIN_JSON="$REPO/plugins/pi-constitution/plugin.json"
PLUGIN_TS="$REPO/plugins/pi-constitution/pi-constitution.ts"

# --- S0: the fixtures every property below is asserted against exist ----------
# Without this, each `if [ -f … ]` guard below silently skipped its whole property and the
# suite exited green having asserted nothing at all (measured 2026-12-10: a tree without these
# two files printed `security: PASS 0 FAIL 0` and exited 0). A missing fixture is a FAILURE of
# this suite, never an unasserted property.
for _f in "$PLUGIN_JSON" "$PLUGIN_TS"; do
  if [ -f "$_f" ]; then ok "fixture present: ${_f#"$REPO"/}"
  else nok "fixture missing: ${_f#"$REPO"/} (its security property below is unasserted)"; fi
done
unset _f

# --- S1: No secrets in plugin.json --------------------------------------------
if [ -f "$PLUGIN_JSON" ]; then
  SECRET_PATTERNS=("sk-" "AKIA" "ghp_" "glpat" "xoxb" "-----BEGIN" "password" "secret" "token")
  SECRET_FOUND=0
  for s in "${SECRET_PATTERNS[@]}"; do
    if grep -qiF -- "$s" "$PLUGIN_JSON"; then
      nok "secret-like pattern in plugin.json: $s"
      SECRET_FOUND=1
    fi
  done
  [ "$SECRET_FOUND" -eq 0 ] && ok "no secrets in plugin.json"
fi

# --- S2: No network access in pi-constitution.ts ------------------------------
if [ -f "$PLUGIN_TS" ]; then
  NET_PATTERNS=("fetch(" "XMLHttpRequest" "WebSocket(" "axios(" "got(" "node:http" "node:https" "request(" "http.request")
  NET_FOUND=0
  for n in "${NET_PATTERNS[@]}"; do
    if grep -vE '^\s*(//|\*)' "$PLUGIN_TS" | grep -qF -- "$n"; then
      nok "network access pattern in pi-constitution.ts: $n"
      NET_FOUND=1
    fi
  done
  [ "$NET_FOUND" -eq 0 ] && ok "no network access in pi-constitution.ts"
fi

# --- S3: No code execution at install (no install hook, no postinstall) -------
if [ -f "$PLUGIN_JSON" ]; then
  INSTALL_KEY=$(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("install","") or d.get("postinstall","") or "")' "$PLUGIN_JSON" 2>/dev/null || echo "")
  if [ -z "$INSTALL_KEY" ]; then
    ok "no install/postinstall hook in plugin.json"
  else
    nok "install hook present in plugin.json"
  fi
fi

# --- S4: Triage codes are deterministic (fixed catalog, not model prose) ------
if [ -f "$PLUGIN_TS" ]; then
  for code in "constitution_submodule_missing" "constitution_governance_file_missing" "constitution_mandate_section_missing" "constitution_pointer_stale"; do
    if grep -qF -- "$code" "$PLUGIN_TS"; then
      ok "triage code declared: $code"
    else
      nok "triage code missing: $code"
    fi
  done
fi

# --- S5: No shell injection vectors in command construction -------------------
# The property is: pi.exec is always given its ARGUMENT VECTOR as an array, so no shell string is
# built and re-parsed (no injection surface). It is asserted as two facts, both of which can fail:
#   (a) at least one call site exists — a floor, so a plugin with no subprocess at all, or a scan
#       that finds none, can never be reported as "all use array args";
#   (b) no call site passes a QUOTED STRING as its argument vector (`pi.exec(cmd, "git " + p)`).
# A line whose first non-blank characters are `//` or `*` is prose, not a call site (the plugin
# documents this rule in a comment that mentions pi.exec), so such lines are excluded. A call whose
# argument list runs over several lines is joined with its continuation lines before (b) is applied.
# Scope, stated honestly: a call nested inside another call's own argument list is not counted
# separately (only the outer call is), and a line inside a multi-line string literal that happens to
# read `pi.exec(` would be counted as a call site — that makes (a) pass on a file with no real call,
# never the reverse.
if [ -f "$PLUGIN_TS" ]; then
  PI_EXEC_SITES=0
  PI_EXEC_STRING_ARG=""
  mapfile -t _lines <"$PLUGIN_TS"
  _n=${#_lines[@]}; _i=0
  while [ "$_i" -lt "$_n" ]; do
    _text="${_lines[_i]}"
    _i=$((_i + 1))
    _trim="${_text#"${_text%%[![:space:]]*}"}"
    case "$_trim" in '//'*|'*'*) continue ;; esac
    case "$_text" in *'pi.exec('*) ;; *) continue ;; esac
    PI_EXEC_SITES=$((PI_EXEC_SITES + 1))
    # the second top-level argument (the argument vector) must not be a quoted string; join the
    # continuation lines of a call whose argument list is not closed on its own line
    _rest="${_text#*pi.exec(}"
    _joined=0
    while [ "$_i" -lt "$_n" ] && [ "$_joined" -lt 10 ]; do
      case "$_rest" in *')'*) break ;; esac
      _rest+=" ${_lines[_i]}"
      _i=$((_i + 1)); _joined=$((_joined + 1))
    done
    if [[ "$_rest" =~ ^[^,]+,[[:space:]]*[\"\'\`] ]]; then
      PI_EXEC_STRING_ARG+=" ${_rest}"
    fi
  done
  unset _lines _n _i _text _trim _rest _joined
  if [ "$PI_EXEC_SITES" -ge 1 ]; then
    ok "pi.exec call sites found: $PI_EXEC_SITES"
  else
    nok "no pi.exec call site recognised in pi-constitution.ts (the array-args property is unasserted)"
  fi
  if [ -z "$PI_EXEC_STRING_ARG" ]; then
    ok "every pi.exec call passes its argument vector as an array (no shell string)"
  else
    nok "pi.exec call passes a quoted shell string:$(printf '%s' "$PI_EXEC_STRING_ARG" | head -c 200)"
  fi
fi

finish
