#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_llmctl_only_acquisition.sh — §11.4.277(C) CM-LLMCTL-ONLY-ACQUISITION
#
# Purpose:  FAIL when a model is launched or acquired outside the vendored llmctl
#           (§11.4.277(C): "Acquire and run ONLY through the vendored llmctl; no
#           ad-hoc `llama-server`, hand-written units or manual downloads").
# Usage:    cm_llmctl_only_acquisition.sh [--scan-root DIR]
# Inputs:   --scan-root  tree to scan (default: the repository root this script lives in).
# Outputs:  one line per violation, then "VERDICT: PASS|FAIL|SKIP <reason>".
#           Exit 0 PASS, 1 FAIL, 3 SKIP (nothing scannable — never a silent PASS).
# Side-effects: none (read-only scan).
# Dependencies: bash, awk, grep, find.
# Cross-refs:  Constitution.md §11.4.277; docs/scripts/cm_llmctl_only_acquisition.md;
#              scripts/gates/cm_llmctl_only_acquisition_mutation_test.sh (paired §1.1).
#
# Declared rule set — an INVOCATION is asserted on; a MENTION is not:
#  RULE A  command position in a shell file: (start | ; | & | | | () llama-<tool>
#  RULE B  a launcher name on a line that also calls a process-spawning API
#          (subprocess.*, Popen, check_output/check_call, os.system/os.exec*, Command::new)
#  RULE C  a model-file fetch: curl/wget in command position on a line naming a .gguf
# Carrier carve-out: a `printf`/`echo` SEGMENT never executes its argument as argv, so a
# fixture generator is not an invocation (§11.4.201(1) — no false-positive refusal).
# Exemptions: paths under submodules/ (the vendored llmctl lives there) and this script's
# own source (a gate must not judge its own rule text).
# Declared limit (§11.4.6): a launcher reached through an indirect variable, an alias or a
# downloaded script is not modelled; this gate reads literal invocations.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCAN="$ROOT"
while [ $# -gt 0 ]; do
    case "$1" in
        --scan-root) SCAN="${2:?--scan-root needs a value}"; shift 2 ;;
        -h|--help) sed -n '2,32p' "${BASH_SOURCE[0]}"; exit 0 ;;
        *) printf 'usage: %s [--scan-root DIR]\n' "$(basename "$0")" >&2; exit 2 ;;
    esac
done

if [ ! -d "$SCAN" ]; then
    printf 'VERDICT: FAIL scan-root does not exist: %s\n' "$SCAN"
    exit 1
fi

SELF="$ROOT/scripts/gates/cm_llmctl_only_acquisition.sh"
LAUNCHERS='llama-server|llama-cli|llama-bench|llama-quantize|llama-gguf'
SPAWN='subprocess|Popen|check_output|check_call|os[.]system|os[.]exec|Command::new'
CMDPOS='(^|:)[[:space:]]*|[:;&|)][[:space:]]*'

files="$(find "$SCAN" -type f \
        \( -name '*.sh' -o -name '*.bash' -o -name '*.py' -o -name '*.pl' -o -name '*.rb' \) \
        -not -path '*/submodules/*' -not -path '*/.git/*' -not -path '*/docs/*' \
        -not -path '*/node_modules/*' -not -path '*/__pycache__/*' 2>/dev/null | sort)"

count=0
[ -n "$files" ] && count=$(printf '%s\n' "$files" | wc -l | tr -d ' ')
if [ "$count" -eq 0 ]; then
    printf 'VERDICT: SKIP no_scannable_files (searched %s)\n' "$SCAN"
    exit 3
fi

violations=0
emit() { printf 'VIOLATION %s:%s: %s\n' "$1" "$2" "$3"; violations=$((violations + 1)); }

# Emit "<lineno>:<line with payload-writer segments removed>", skipping comment lines.
segfilter() {
    awk '{
        if ($0 ~ /^[[:space:]]*#/) next
        out = ""; cnt = split($0, seg, ";")
        for (i = 1; i <= cnt; i++) {
            s = seg[i]; sub(/^[[:space:]]+/, "", s)
            if (s ~ /^(printf|echo)([[:space:]]|$)/) continue
            out = out (out == "" ? "" : ";") s
        }
        if (out ~ /[^[:space:]]/) printf "%d:%s\n", NR, out
    }' "$1"
}

while IFS= read -r f; do
    [ -n "$f" ] || continue
    [ "$(cd "$(dirname "$f")" && pwd)/$(basename "$f")" = "$SELF" ] && continue
    rel="${f#"$SCAN"/}"
    filtered="$(segfilter "$f")"
    [ -n "$filtered" ] || continue
    while IFS= read -r hit; do
        emit "$rel" "${hit%%:*}" "RULE A launcher invocation outside vendored llmctl: ${hit#*:}"
    done < <(printf '%s\n' "$filtered" | grep -E "($CMDPOS)($LAUNCHERS)([[:space:]]|$)")
    while IFS= read -r hit; do
        emit "$rel" "${hit%%:*}" "RULE B launcher passed where a process-spawning API is called: ${hit#*:}"
    done < <(printf '%s\n' "$filtered" | grep -E "$SPAWN" | grep -E "($LAUNCHERS)")
    while IFS= read -r hit; do
        emit "$rel" "${hit%%:*}" "RULE C model-file fetch outside vendored llmctl: ${hit#*:}"
    done < <(printf '%s\n' "$filtered" | grep -E "($CMDPOS)(curl|wget)([[:space:]]|$)" | grep -E '[.]gguf')
done <<< "$files"

if [ "$violations" -gt 0 ]; then
    printf 'VERDICT: FAIL %d out-of-llmctl model acquisition/launch site(s) in %d scanned file(s)\n' "$violations" "$count"
    exit 1
fi
printf 'VERDICT: PASS no out-of-llmctl model acquisition or launch in %d scanned file(s)\n' "$count"
exit 0
