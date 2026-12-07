#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_item_obsolete_details.sh — CM-ITEM-OBSOLETE-DETAILS gate (§11.4.90).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.90 closes the tracker vocabulary with `Obsolete (→ Fixed.md)` and names
# this gate verbatim:
#
#   "Pre-build gates ... `CM-ITEM-OBSOLETE-DETAILS` (every `Obsolete` heading
#    carries `**Obsolete-Details:**` line within 8 lines)"
#
# An `Obsolete` closure is the ONE terminal state that asserts the requirement
# itself no longer exists, so it must carry its own evidence — otherwise it is
# indistinguishable from a silently dropped item (§11.4.97 / §11.4.197 loss of
# requirements). The §11.4.34 Reopened-Details pattern is the sibling shape.
#
# Checks:
#   C0 control needle — a synthetic tracker with two `Obsolete` items, one
#      carrying the details line and one without, is run through the SAME
#      checker. If the checker does not flag exactly one, the gate is BLIND
#      (exit 2): a clean reading would then prove nothing (§11.4.201(6)-(7)).
#   C1 no tracker present ⇒ SKIP 3.
#   C2 zero `Obsolete` items across the trackers ⇒ SKIP 3 — the SUBJECT is
#      absent, and "no obsolete items" must never be reported as a PASS
#      (§11.4.201(6) false-null).
#   C3 every `Obsolete` item carries the details field within the window.
#   C4 every details line is non-empty (a bare `**Obsolete-Details:**` with no
#      value is a placeholder, not evidence).
#
# ── Out-of-the-box (no project literals) ────────────────────────────────────
#   CM_OBSOLETE_ROOT           project root (default: git top-level of $PWD,
#                              else the tree above this script)
#   CM_OBSOLETE_TRACKERS       space-separated tracker paths (default
#                              "docs/Fixed.md docs/Issues.md")
#   CM_OBSOLETE_STATUS_PREFIX  Status value prefix marking an obsolete item
#                              (default "Obsolete")
#   CM_OBSOLETE_FIELD          the required field literal
#                              (default "**Obsolete-Details:**")
#   CM_OBSOLETE_WINDOW         non-blank lines scanned after a heading (default 8)
#   CM_OBSOLETE_REQUIRE_NONEMPTY 1 = C4 binds (default 1)
# A consumer with different tracker names overrides CM_OBSOLETE_TRACKERS; a
# consumer that renamed the field overrides CM_OBSOLETE_FIELD.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# Proves the PRESENCE and non-emptiness of the evidence line, not that the stated
# reason is true (§11.4.194 review + §11.4.115(F) verdicts own correctness), and
# not that the removed capability was really unused (§11.4.124).
#
# ── Usage ──────────────────────────────────────────────────────────────────
#   cm_item_obsolete_details.sh [--root DIR] [--trackers "PATH ..."]
#                               [--window N] [--quiet]
#     -h|--help  print this header
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   The tracker files and the environment variables above.
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   `✅ PASS` / `❌ FAIL` per check, one line per violation, an obsolete-item
#   count, a summary line.
#
# ── Side-effects / Dependencies ────────────────────────────────────────────
#   Read-only over the project; the needle tracker lives in a `mktemp -d`
#   removed on exit. bash, python3, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §11.4.90 (closure vocabulary + this gate), §11.4.15 (Status set),
#   §11.4.34 (Reopened-Details sibling pattern), §11.4.19 (atomic closure),
#   §11.4.197 (a started requirement never evaporates), §11.4.201(1)/(6)/(7),
#   §1.1 (paired mutation: cm_item_obsolete_details_mutation_test.sh),
#   §11.4.18 (guide: docs/scripts/cm_item_obsolete_details.md), §11.4.177.
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (no tracker, or no obsolete item)
#   · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-ITEM-OBSOLETE-DETAILS"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

# verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ temp path for paths)
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi

# Every one of these decides what counts as an obsolete item and whether its details are checked: the root is the scan
# root (path), the trackers are ROOT-RELATIVE file names, and the rest are the status literal, the required field, the
# look-ahead window, the non-empty requirement and the quiet flag (values). --root/--trackers/--window/--quiet stay honoured.
cm_gate_env_set ROOT CM_OBSOLETE_ROOT "" path
cm_gate_env_set TRACKERS CM_OBSOLETE_TRACKERS "docs/Fixed.md docs/Issues.md" value
cm_gate_env_set STATUS_PREFIX CM_OBSOLETE_STATUS_PREFIX "Obsolete" value
cm_gate_env_set FIELD CM_OBSOLETE_FIELD "**Obsolete-Details:**" value
cm_gate_env_set WINDOW CM_OBSOLETE_WINDOW "8" value
cm_gate_env_set REQUIRE_NONEMPTY CM_OBSOLETE_REQUIRE_NONEMPTY "1" value
cm_gate_env_set QUIET CM_OBSOLETE_QUIET "0" value

while [ $# -gt 0 ]; do
    case "$1" in
        --root)     [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --trackers) [ $# -ge 2 ] || { echo "${GATE}: --trackers needs a value" >&2; exit 64; }; TRACKERS="$2"; shift 2 ;;
        --window)   [ $# -ge 2 ] || { echo "${GATE}: --window needs a value" >&2; exit 64; }; WINDOW="$2"; shift 2 ;;
        --quiet)    QUIET=1; shift ;;
        -h|--help)  sed -n '1,110p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done

[ -n "$ROOT" ] || ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
[ -n "$ROOT" ] || ROOT="$(cd "$HERE/../.." && pwd)"
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"

case "$WINDOW" in ''|*[!0-9]*) echo "${GATE}: --window must be a positive integer" >&2; exit 64 ;; esac
[ "$WINDOW" -ge 1 ] || { echo "${GATE}: --window must be >= 1" >&2; exit 64; }

FAILN=0
say()   { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass()  { say "✅ PASS  $1"; }
fail()  { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }
skip()  { echo "${GATE}: SKIP -- $1"; exit 3; }

command -v python3 >/dev/null 2>&1 || blind "python3 is required to read the tracker"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_obsolete.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${WORK:?}"' EXIT

# checker <tracker> <status-prefix> <field> <window>
#   prints one line per violation: <line><TAB><state><TAB><heading>
#   state ∈ missing-details | empty-details
#   and, on stdout, a trailing count line `ITEMS<TAB>n` reporting how many
#   obsolete items were examined (so the caller can distinguish an absent
#   subject from a clean one).
checker() {
    python3 - "$1" "$2" "$3" "$4" <<'PY'
import re, sys
tracker, prefix, field, window = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
lines = open(tracker, encoding='utf-8', errors='replace').read().splitlines()
heads = [i for i, l in enumerate(lines) if re.match(r'^#{2,4} ', l)]
examined = 0
for idx, i in enumerate(heads):
    end = heads[idx + 1] if idx + 1 < len(heads) else len(lines)
    seen = 0
    status = None
    details_line = None
    details_line_no = None
    j = i + 1
    while j < end and seen < window:
        if lines[j].strip():
            seen += 1
            m = re.match(r'^\*\*Status:\*\*[ \t]*(.*?)[ \t]*$', lines[j])
            if m and status is None:
                status = m.group(1)
            if lines[j].startswith(field) and details_line is None:
                details_line = lines[j]
                details_line_no = j + 1
        j += 1
    if status is None or not status.startswith(prefix):
        continue
    examined += 1
    if details_line is None:
        print('%d\tmissing-details\t%s' % (i + 1, lines[i]))
    else:
        value = details_line[len(field):].strip()
        if not value:
            print('%d\tempty-details\t%s' % (i + 1, lines[i]))
print('ITEMS\t%d' % examined)
PY
}

# ── C0 control needle ──────────────────────────────────────────────────────
cat > "$WORK/needle.md" <<'NEEDLE'
## §0.1. [NDL-001] needle obsolete item WITH details

**Status:** Obsolete (→ Fixed.md)
**Obsolete-Details:** removed with the feature X retirement; evidence: commit abc123.

## §0.2. [NDL-002] needle obsolete item WITHOUT details

**Status:** Obsolete (→ Fixed.md)

## §0.3. [NDL-003] needle non-obsolete item (out of scope)

**Status:** Fixed (→ Fixed.md)
NEEDLE
needle_out=$(checker "$WORK/needle.md" "$STATUS_PREFIX" "$FIELD" "$WINDOW")
needle_hits=$(printf '%s\n' "$needle_out" | grep -c '^[0-9]' || true)
needle_items=$(printf '%s\n' "$needle_out" | awk -F'\t' '/^ITEMS/{print $2}')
if [ "$needle_hits" -ne 1 ] || [ "${needle_items:-0}" -ne 2 ]; then
    blind "control needle not seen (violations ${needle_hits}/1, obsolete items examined ${needle_items:-0}/2) — the checker is blind, so a clean reading proves nothing (§11.4.201(6))"
fi
pass "C0 control needle: the checker examines only obsolete items and flags the one lacking details"

# ── C1/C3/C4 the real trackers ─────────────────────────────────────────────
present=0
examined_total=0
for rel in $TRACKERS; do
    abs="$ROOT/$rel"
    if [ ! -f "$abs" ]; then
        [ "$present" -eq 0 ] && say "ℹ️  INFO  tracker absent ($rel) — honest gap, not a PASS"
        continue
    fi
    present=$((present + 1))
    out=$(checker "$abs" "$STATUS_PREFIX" "$FIELD" "$WINDOW")
    items=$(printf '%s\n' "$out" | awk -F'\t' '/^ITEMS/{print $2}')
    examined_total=$((examined_total + ${items:-0}))
    n=$(printf '%s\n' "$out" | grep -c '^[0-9]' || true)
    if [ "$n" -eq 0 ]; then
        pass "C3 $rel: ${items:-0} obsolete item(s), every one carries '$FIELD'"
    else
        # ROOT CAUSE (found by the independent gate auditor, 2026-12-07): the loop
        # below parsed EVERY line of $out, including the checker's trailing
        # `ITEMS<TAB>n` count line. For that line `state` is the COUNT, matching
        # neither missing-details nor empty-details, so it fell to the `*)` arm and
        # emitted a phantom "unclassified violation". Two real violations were
        # therefore reported as three. A count that OVERSTATES the debt is exactly as
        # wrong as one that understates it, and it makes the number untrustworthy.
        # The trailer is metadata, never a finding.
        while IFS=$'\t' read -r line state heading; do
            case "$state" in
                missing-details) fail "C3 $rel:$line ${heading#\#\# } — obsolete item with no '$FIELD' within ${WINDOW} non-blank lines (§11.4.90)" ;;
                empty-details)   fail "C4 $rel:$line ${heading#\#\# } — '$FIELD' present but EMPTY (a placeholder is not evidence)" ;;
                *)               fail "$rel:$line — unclassified violation '$state'" ;;
            esac
        done <<< "$(printf '%s\n' "$out" | grep -v '^ITEMS')"
    fi
done

if [ "$present" -eq 0 ]; then
    skip "none of the declared trackers exist (${TRACKERS}) — absent subject, never PASS"
fi

# ── C2 obsolete subject present ────────────────────────────────────────────
if [ "$examined_total" -eq 0 ]; then
    skip "zero '${STATUS_PREFIX}' items across the present trackers — absent subject, never PASS (§11.4.201(6) false-null)"
fi

echo "── ${GATE}: ${examined_total} obsolete item(s) examined, ${FAILN} violation(s)"
[ "$FAILN" -eq 0 ] || exit 1
say "✅ ${GATE}: PASS"
exit 0
