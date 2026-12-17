#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_no_byte_identical_fork.sh — CM-NO-BYTE-IDENTICAL-FORK gate (§11.4.251).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.251 forbids maintaining the same code as two (or more) near-identical
# copies that differ only in configuration, in place of ONE code copy plus a
# role-as-data-pack. The copies drift, one gets patched and the other does not,
# and the drift becomes an unowned defect surface (§11.4.251's own forensic
# account). The mechanically decidable core of that rule is: two tracked source
# files under the same scan root must not be BYTE-IDENTICAL above a real-content
# size floor.
#
# Being explicit about what this does NOT do (§11.4.6): byte-identity is the
# DECIDABLE subset. Two "near-identical" forks that differ in a hostname or a
# flag value are NOT caught here — deciding those needs a judgement about which
# bytes are configuration, and a gate that guessed would either refuse correct
# code or wave the real fork through. That half stays §11.4.142 / §11.4.194
# review territory, and the honest boundary says so on every verdict.
#
# Copies that are legitimate and MUST NOT be flagged (the false-positive guard):
# test fixtures, recorded evidence, vendored/third-party trees and build caches.
# They are excluded by a declared, reviewable regex — never by a silent skip.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_no_byte_identical_fork.sh [--root DIR]
#
# ── Inputs (consumer DATA — §11.4.35; no project path is hardcoded here) ─────
#   CM_FORK_SCAN_ROOTS     space-separated repo-relative roots (default: scripts)
#   CM_FORK_MIN_BYTES      content floor; smaller files are trivially identical
#                          and are not a fork claim (default: 200)
#   CM_FORK_EXCLUDE_RE     ERE of legitimate duplicate paths (default below)
#   CM_FORK_ALLOWLIST      file of extra literal path prefixes to exempt, one
#                          per line, `#` comments, each line needing a reason
#                          after a tab (default: none)
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : `VERDICT: PASS|FAIL|BLIND|SKIP`, one line per duplicate group
#            naming every path, then a `NOTE:` honest-boundary line
#   exit   : 0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (an explicitly disabled scan) · 64 usage
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None on the tree. Scrubs to a temp dir via `mktemp -d`, removed on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils (find, md5sum/shasum, sort, awk)
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.251 (mandate) · §11.4.28 (decoupling) · §11.4.142/§11.4.194 (the
#   near-identical half this gate cannot decide) · §11.4.201 (BLIND/SKIP honesty)
#   paired test: cm_no_byte_identical_fork_mutation_test.sh
#   guide: docs/scripts/cm_no_byte_identical_fork.md
set -uo pipefail

GATE="CM-NO-BYTE-IDENTICAL-FORK"
ROOT="."
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        -h|--help) sed -n '1,52p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done

blind() { echo "VERDICT: BLIND"; echo "${GATE}: BLIND -- $1"; exit 2; }
note()  { echo "NOTE: BYTE-identical forks only — near-identical copies differing in configuration values need §11.4.142/§11.4.194 review, not this text instrument"; }

# verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ temp path for paths)
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi

# Every one of these decides what is compared and what is exempt: the ROOT-RELATIVE scan roots (value not path — they are
# joined to the root and the list is word-split), the content floor, the legitimate-duplicate ERE and the allowlist path
# (also ROOT-RELATIVE, tried as "$ROOT/$ALLOWLIST" first). "-" roots mean an explicit SKIP.
cm_gate_env_set SCAN_ROOTS CM_FORK_SCAN_ROOTS "scripts" value
cm_gate_env_set MIN_BYTES CM_FORK_MIN_BYTES "200" value
cm_gate_env_set EXCLUDE_RE CM_FORK_EXCLUDE_RE '/tests?/|/fixtures?/|/testdata/|__pycache__|/vendor/|/third_party/|/node_modules/|/\.git/' value
cm_gate_env_set ALLOWLIST CM_FORK_ALLOWLIST "" value

[ -d "$ROOT" ] || blind "root not found: $ROOT"
[ "$SCAN_ROOTS" = "-" ] && { echo "VERDICT: SKIP"; echo "${GATE}: SKIP -- CM_FORK_SCAN_ROOTS=- (scan explicitly disabled)"; exit 3; }
case "$MIN_BYTES" in ''|*[!0-9]*) blind "CM_FORK_MIN_BYTES is not a non-negative integer: $MIN_BYTES" ;; esac

# Extra allowlisted path prefixes, each line justified in its own file.
allow_file=""
if [ -n "$ALLOWLIST" ]; then
    if [ ! -r "$ROOT/$ALLOWLIST" ] && [ ! -r "$ALLOWLIST" ]; then
        blind "declared CM_FORK_ALLOWLIST is unreadable: $ALLOWLIST"
    fi
    allow_file="$ROOT/$ALLOWLIST"; [ -r "$allow_file" ] || allow_file="$ALLOWLIST"
fi
is_allowlisted() {
    [ -n "$allow_file" ] || return 1
    local p="$1" line prefix
    while IFS= read -r line; do
        case "$line" in ''|'#'*) continue ;; esac
        prefix=$(printf '%s\n' "$line" | cut -f1 | tr -d '[:space:]')
        [ -n "$prefix" ] || continue
        case "$p" in "$prefix"*) return 0 ;; esac
    done < "$allow_file"
    return 1
}

tmp=$(mktemp -d); trap 'rm -rf "${tmp:?}"' EXIT

# Enumerate content-hashed candidates once. A root that does not exist is a
# BLIND (a scan that silently found nothing would look exactly like a clean
# tree), not a PASS.
seen_any=0
: > "$tmp/hashes"
for r in $SCAN_ROOTS; do
    if [ ! -d "$ROOT/$r" ]; then
        echo "${GATE}: FAIL -- declared scan root missing: $r"
        echo "VERDICT: FAIL"; note; exit 1
    fi
    seen_any=1
    find "$ROOT/$r" -type f \( -name '*.sh' -o -name '*.bash' -o -name '*.py' -o -name '*.js' -o -name '*.ts' -o -name '*.go' -o -name '*.rb' -o -name '*.pl' \) \
        -size +"$MIN_BYTES"c 2>/dev/null \
      | sed "s|^$ROOT/||" \
      | grep -Ev "$EXCLUDE_RE" \
      | while IFS= read -r rel; do
            # A file that vanishes mid-scan is not a clean file: it is an
            # UNINSPECTED one. Record it so the verdict can be BLIND rather
            # than a confident PASS over a partial corpus (§11.4.201(6)).
            if ! h=$(sha256sum "$ROOT/$rel" 2>/dev/null | cut -d' ' -f1) || [ -z "$h" ]; then
                printf '%s\n' "$rel" >> "$tmp/unhashed"
                continue
            fi
            printf '%s  %s\n' "$h" "$rel"
        done >> "$tmp/hashes"
done

[ "$seen_any" -eq 1 ] || blind "no scan root inspected"
if [ -s "$tmp/unhashed" ]; then
    blind "$(wc -l < "$tmp/unhashed" | tr -d '[:space:]') candidate file(s) could not be read during the scan (first: $(head -1 "$tmp/unhashed")): an incomplete scan is not a clean tree"
fi
if [ ! -s "$tmp/hashes" ]; then
    blind "scan produced zero candidate files: nothing was inspected, which is not the same as clean"
fi

# Group by content hash and report any group with two or more distinct paths.
findings=0
groups=$(sort "$tmp/hashes" | awk '{h=$1; $1=""; sub(/^ +/,""); if(h==prev){printf "%s\n%s\n", prevline, $0} prev=h; prevline=$0}' | sort -u)
if [ -n "$groups" ]; then
    # Re-derive full groups so a 3+ way fork is reported once, naming every path.
    sort "$tmp/hashes" | awk '{c[$1]++; p[$1]=p[$1]"\n    "$2} END{for(h in c) if(c[h]>1) print h p[h]}' > "$tmp/groups"
    while IFS= read -r line; do
        case "$line" in
            ''|'    '*) continue ;;
        esac
        hash="$line"
        paths=$(awk -v h="$hash" '$1==h{sub(/^[^ ]+ +/,""); print}' "$tmp/hashes" | sort -u)
        # Drop allowlisted paths; a group is a fork only if 2+ real paths remain.
        kept=""
        while IFS= read -r p; do
            [ -n "$p" ] || continue
            is_allowlisted "$p" && continue
            kept="$kept$p"$'\n'
        done <<EOF
$paths
EOF
        n=$(printf '%s' "$kept" | grep -c . || true)
        if [ "${n:-0}" -ge 2 ]; then
            echo "${GATE}: FAIL -- byte-identical fork (${n} copies, sha256 ${hash:0:12}…):"
            printf '%s' "$kept" | sed '/^$/d; s/^/    /'
            findings=$((findings+1))
        fi
    done < "$tmp/groups"
fi

if [ "$findings" -gt 0 ]; then
    echo "${GATE}: §11.4.251 requires ONE code copy plus role-as-data-pack; resolve each group above by extracting the differing configuration into data"
    echo "VERDICT: FAIL"; note; exit 1
fi
total=$(wc -l < "$tmp/hashes" | tr -d '[:space:]')
echo "VERDICT: PASS"
echo "${GATE}: PASS -- ${total} candidate file(s) across '${SCAN_ROOTS}' hold no byte-identical group above ${MIN_BYTES} bytes outside the declared legitimate-duplicate exclusions"
note
exit 0
