#!/usr/bin/env bash
# lib.sh — helpers for the Jev LIVE test matrix (source, do not exec).
# Evidence classes: LIVE (real system), GATE-LOGIC (fixture/offline; proves a gate decides, never that the
# system works, §11.4.289(C)), EXPECTED-RED (behaviour owned by a not-yet-landed backlog item).
# Credentials are referenced ONLY by variable name; values are read in subshells and never printed.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

JL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$JL_DIR/../.." && pwd)"
TK="$ROOT/submodules/claude_toolkit/scripts"
GATE="$TK/jev-gate.sh"
PROVIDERS="$TK/claude-providers.sh"
REAL_HOME="${JEV_LIVE_REAL_HOME:-$HOME}"
REAL_KEYS="${JEV_LIVE_REAL_KEYS:-$REAL_HOME/api_keys.sh}"
TMPBASE="${JEV_LIVE_TMPBASE:-$HOME/.cache/claude-tmp}"

RUN_ID="$(date -u +%Y%m%dT%H%M%SZ)"
EV="${JEV_LIVE_EVIDENCE:-$JL_DIR/evidence/$RUN_ID}"

sb_create() { # sandbox root made with mktemp -d, asserted non-empty and under TMPBASE
  mkdir -p "$TMPBASE"
  SB="$(mktemp -d "$TMPBASE/jevlive-a5.XXXXXX")"
  : "${SB:?sandbox root empty}"
  case "$SB" in "$TMPBASE"/jevlive-a5.*) ;; *) echo "sandbox outside temp base: $SB" >&2; exit 2 ;; esac
  SBHOME="$SB/home"; PROJ="$SB/sample-project"; SBKEYS="$SBHOME/api_keys.sh"
  mkdir -p "$SBHOME/.config/jev" "$SBHOME/.local/state/jev" "$PROJ"
}
sb_destroy() {
  [ "${KEEP:-0}" = 1 ] && { echo "sandbox kept: $SB" >&2; return 0; }
  [ -n "${SB:-}" ] || return 0
  SAFE_RM_ALLOWED_ROOTS="$TMPBASE" bash -c 'source "$1/scripts/lib/safe_rm.sh" && safe_rm_rf "$2"' _ "$ROOT" "${SB:?}"
}
sb_populate() {
  ( cd "$PROJ" && git init -q . && git config user.email t@example.invalid && git config user.name jevlive
    printf '# Sample project\n\n## INHERITED FROM constitution/CLAUDE.md\n\nGovernance stub for live Jev tests.\n' > CLAUDE.md
    printf 'print("hello")\n' > app.py
    git add -A && git commit -qm "sample" )
  # minimal keys file: REFERENCES the real keys file, contains no key values.
  { echo '# sandbox keys file: each line resolves a variable BY NAME from the operator keys file at source time; no values stored'
    for n in TYPESAFE_API_KEY OPENROUTER_API_KEY LLMCTL_API_KEY; do
      printf 'export %s="$( HOME=%q; . %q >/dev/null 2>&1; printf %%s "${%s:-}" )"\n' "$n" "$REAL_HOME" "$REAL_KEYS" "$n"
    done; } > "$SBKEYS"
  chmod 600 "$SBKEYS"
}

# genv: run a command in a hermetic environment (ambient JEV_*/CMA_* leaks are a measured root cause of false
# endpoint_error: a stale JEV_MODEL/JEV_CA_FILE from an agent shell made a healthy TypeSafe look dead).
genv() { env -i PATH="$PATH" HOME="$SBHOME" TERM=dumb CMA_KEYS_FILE="$SBKEYS" "$@"; }

keypats() { # one pattern per line, values never reach a terminal/log; used only as grep -F -f <(keypats)
  ( set +u; . "$REAL_KEYS" >/dev/null 2>&1
    for n in TYPESAFE_API_KEY OPENROUTER_API_KEY LLMCTL_API_KEY; do v="${!n:-}"; [ "${#v}" -ge 12 ] && printf '%s\n' "$v"; done )
}
have_key() { ( set +u; . "$REAL_KEYS" >/dev/null 2>&1; [ "${#TYPESAFE_API_KEY}" -ge 12 ] ); }

gate_json() { printf '{"tool_name":"%s","tool_input":{"command":%s}}' "${1:-Bash}" "$(jq -Rn --arg c "${2:-ls -la}" '$c')"; }
ms_now() { echo $(( $(date +%s%N) / 1000000 )); }

pctl() { # pctl <p> numbers... (nearest-rank)
  local p="$1"; shift; printf '%s\n' "$@" | sort -n | awk -v p="$p" '{a[NR]=$1} END{i=int((p/100)*NR); if(i<(p/100)*NR)i++; if(i<1)i=1; print a[i]}'
}

# ---- evidence recording ----
rec_init() { mkdir -p "$EV/artifacts" "$EV/verdicts"; : > "$EV/results.tsv"; }
# rec ID TYPE CLASS VERDICT DETAIL CMD [ARTIFACT_FILE]
rec() {
  local id="$1" type="$2" cls="$3" verdict="$4" detail="$5" cmd="$6" art="${7:-}" sha="" asha=""
  if [ -n "$art" ] && [ -f "$art" ]; then cp "$art" "$EV/artifacts/$id.out"; asha="$(sha256sum "$EV/artifacts/$id.out" | cut -d' ' -f1)"; fi
  jq -n --arg id "$id" --arg type "$type" --arg cls "$cls" --arg v "$verdict" --arg d "$detail" --arg c "$cmd" \
        --arg sha "$asha" --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{id:$id,test_type:$type,evidence_class:$cls,verdict:$v,detail:$d,producing_command:$c,artifact_sha256:($sha|if .=="" then null else . end),timestamp:$ts}' > "$EV/verdicts/$id.json"
  printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$type" "$cls" "$verdict" "$detail" >> "$EV/results.tsv"
  printf '%-9s %-14s %-11s %-22s %s\n' "$verdict" "$type" "$cls" "$id" "$detail"
}
# chk ID TYPE CLASS RC DETAIL CMD [ART]   — RC 0 => PASS else FAIL
chk() { local v=PASS; [ "$4" -eq 0 ] || v=FAIL; rec "$1" "$2" "$3" "$v" "$5" "$6" "${7:-}"; }
# red ID TYPE RC DETAIL CMD [ART] — RC 0 => FLIPPED-GREEN (owner landed it) else EXPECTED-RED
red() { local v=EXPECTED-RED; [ "$3" -eq 0 ] && v=FLIPPED-GREEN; rec "$1" "$2" "EXPECTED-RED" "$v" "$4" "$5" "${6:-}"; }
skip() { rec "$1" "$2" "${3:-LIVE}" SKIP "$4" "-"; }
