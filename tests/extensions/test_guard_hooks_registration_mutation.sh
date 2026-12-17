#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034  # the mutation anchors are single-quoted on purpose: their $VARs must NOT expand here
# tests/extensions/test_guard_hooks_registration_mutation.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   The paired §1.1 mutation suite for the GUARD-HOOK REGISTRATION seam
#   (scripts/agent_extensions/install_agent_extensions.sh wire_hooks +
#   agent_ext_hooks_config.py + hooks.tsv + guard_hooks.tsv, §11.4.287).
#
#   tests/extensions/test_guard_hooks_registration.sh proves the good path: the
#   guards get registered and the registered command really blocks. That alone
#   proves nothing about whether the suite would NOTICE a registration that does
#   not happen — §11.4.107(10) / §11.4.201(1) demand the golden-BAD half. Each
#   mutation below breaks exactly ONE guarantee and is "killed" only when the
#   end-to-end suite turns RED under it:
#
#     M1 HOOKS AXIS DEAD        wire_hooks() returns immediately, so nothing is
#                               registered => "guard installed" and the blocked-
#                               probe checks MUST FAIL
#     M2 GUARD IS A NO-OP       the destructive-path guard is replaced by a script
#                               that always exits 0 — a registration that LOOKS
#                               right and protects nothing => the blocked-probe
#                               check MUST FAIL (and the installer MUST report
#                               failed, not installed)
#     M3 COMMAND MISROUTED      the registered command points at a missing path
#                               => the blocked-probe check MUST FAIL
#     M4 PROBE SKIPPED          the installer records success without running the
#                               probe (guard_probe always echoes rc=2) => the
#                               BENIGN-allowed check MUST FAIL
#     M5 FOREIGN ENTRIES LOST   the merge writes a document containing only our
#                               entry => the operator-preservation check MUST FAIL
#     M6 SILENT REWRITE         the merge never takes the `unchanged` shortcut, so
#                               every run rewrites and re-backs-up => the
#                               byte-identical / no-extra-backup checks MUST FAIL
#     M7 UNVERIFIED PLATFORM WIRED  hooks.tsv marks gemini SUPPORTED (its real
#                               verdict is UNVERIFIED) => the "no config invented
#                               for an unverified mechanism" check MUST FAIL
#
#   Every mutant runs in its own tree shaped like this repository, so the suite's
#   real relative paths resolve. The unmutated tree is run FIRST as the baseline:
#   if the baseline is red the suite reports INCONCLUSIVE, never a kill.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash tests/extensions/test_guard_hooks_registration_mutation.sh [--quiet]
# ── Inputs ───────────────────────────────────────────────────────────────────
#   this repository (read-only), python3 (exact-string patcher), $TMPDIR.
# ── Outputs ──────────────────────────────────────────────────────────────────
#   one line per mutant: KILLED / SURVIVED / INVALID, then a total.
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every mutant killed (and the baseline was green) · 1 a mutant SURVIVED or
#   the baseline was already red (INCONCLUSIVE is reported as a failure, never a
#   pass) · 2 cannot run (missing files, python3, or the patcher refused).
# ── Side-effects ─────────────────────────────────────────────────────────────
#   A mktemp sandbox (removed on exit through safe_rm_rf restricted to it) and
#   fixture copies. $HOME is never reassigned.
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils, python3, diff.
# ── Cross-references ────────────────────────────────────────────────────────
#   §1.1, §11.4.201(1), §11.4.107(10), §11.4.287,
#   tests/extensions/test_guard_hooks_registration.sh
# Classification: universal (§11.4.17).
set -uo pipefail

QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1

SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
REPO_DIR=$(cd -- "$SELF_DIR/../.." && pwd -P) || exit 2
SUITE="$SELF_DIR/test_guard_hooks_registration.sh"
INST="$REPO_DIR/scripts/agent_extensions/install_agent_extensions.sh"
HELPER="$REPO_DIR/scripts/agent_extensions/agent_ext_hooks_config.py"
for f in "$SUITE" "$INST" "$HELPER"; do
    [ -f "$f" ] || { printf 'FAIL: required file missing: %s\n' "$f"; exit 2; }
done
command -v python3 >/dev/null 2>&1 || { printf 'SKIP: python3 absent, cannot patch mutants\n'; exit 2; }
# shellcheck source=../../scripts/lib/safe_rm.sh
. "$REPO_DIR/scripts/lib/safe_rm.sh"

MUT=$(mktemp -d "${TMPDIR:-/tmp}/helix-guard-mut.XXXXXX") || exit 2
MUT=$(realpath -e "$MUT") || exit 2
export SAFE_RM_ALLOWED_ROOTS="$MUT"
cleanup() { [ -d "${MUT:-}" ] || return 0; chmod -R u+w "$MUT" 2>/dev/null || true; safe_rm_rf "$MUT"; }
trap cleanup EXIT

# new_tree <name> — a tree shaped like this repository, printing its root.
new_tree() {
    local t="$MUT/$1"
    mkdir -p "$t/scripts/agent_extensions" "$t/scripts/hooks" "$t/scripts/lib" \
             "$t/tests/extensions" "$t/skills"
    cp "$INST" "$t/scripts/agent_extensions/install_agent_extensions.sh"
    cp "$HELPER" "$t/scripts/agent_extensions/agent_ext_hooks_config.py"
    cp "$REPO_DIR/scripts/agent_extensions/agent_ext_mcp_config.py" "$t/scripts/agent_extensions/" 2>/dev/null || true
    cp "$REPO_DIR/scripts/agent_extensions/platforms.tsv" "$t/scripts/agent_extensions/"
    cp "$REPO_DIR/scripts/agent_extensions/extensions.tsv" "$t/scripts/agent_extensions/"
    cp "$REPO_DIR/scripts/agent_extensions/hooks.tsv" "$t/scripts/agent_extensions/"
    cp "$REPO_DIR/scripts/agent_extensions/guard_hooks.tsv" "$t/scripts/agent_extensions/"
    cp "$REPO_DIR/scripts/portable_symlink_lib.sh" "$t/scripts/"
    cp "$REPO_DIR/scripts/lib/safe_rm.sh" "$t/scripts/lib/"
    cp "$REPO_DIR"/scripts/hooks/guard-* "$t/scripts/hooks/"
    cp "$SUITE" "$t/tests/extensions/"
    # skills/ is read-only input for the suite's fixture builder: link it.
    rm -rf "${t:?}/skills"
    ln -s "$REPO_DIR/skills" "$t/skills"
    printf '%s' "$t"
}

patch() { # patch <file> <old> <new> <label>
    python3 - "$1" "$2" "$3" "$4" <<'PY'
import sys, pathlib
path, old, new, label = sys.argv[1:5]
p = pathlib.Path(path)
text = p.read_text(encoding="utf-8")
if old not in text:
    print(f"INVALID {label}: anchor not found in {path}")
    sys.exit(3)
if text.count(old) != 1:
    print(f"INVALID {label}: anchor occurs {text.count(old)} times in {path}")
    sys.exit(3)
p.write_text(text.replace(old, new, 1), encoding="utf-8")
PY
}

run_suite() { # run_suite <tree> -> rc
    ( cd "$1" && bash "$1/tests/extensions/test_guard_hooks_registration.sh" ) >"$MUT/last.log" 2>&1
    printf '%s' "$?"
}

KILLED=0; SURVIVED=0; INVALID=0; TOTAL=0
# Mutation anchors kept OUT of the script body so no nested quoting can silently
# change them: the patcher matches these byte for byte.
_M3_OLD='printf '\''%s "$CLAUDE_PROJECT_DIR/%s"'\'' "$runner" "${REPO_DIR#"$PROJECT_ROOT"/}/$rel"'
_M3_NEW='printf '\''%s "$CLAUDE_PROJECT_DIR/%s"'\'' "$runner" "${REPO_DIR#"$PROJECT_ROOT"/}/missing-$rel"  # M3'
_M4_OLD='            invalid|conflict|failed|"")'
_M4_NEW='            invalid|conflict|failed|"") status=installed; detail="M4: a refusal reported as success"; record "$pid" "guard-$gid" "$status" "$detail"; continue'
verdict() { # verdict <label> <mutated-rc> <grep-needle-that-must-be-red>
    local label=$1 rc=$2 needle=$3
    TOTAL=$((TOTAL + 1))
    if [ "$rc" -ne 0 ] && grep -q "$needle" "$MUT/last.log"; then
        KILLED=$((KILLED + 1))
        [ "$QUIET" -eq 1 ] || printf 'KILLED    %s (suite exited %s; red on: %s)\n' "$label" "$rc" "$needle"
    else
        SURVIVED=$((SURVIVED + 1))
        printf 'SURVIVED  %s (suite exited %s; expected red on: %s)\n' "$label" "$rc" "$needle"
        grep -E '^  FAIL' "$MUT/last.log" | head -6 | sed 's/^/           red: /'
    fi
}

printf '== guard-hook registration mutations (§1.1) ==\n'

# ── baseline: the unmutated tree MUST be green, or nothing below means anything
BASE=$(new_tree baseline)
b_rc=$(run_suite "${BASE:?}")
if [ "$b_rc" -ne 0 ]; then
    printf 'INCONCLUSIVE — the baseline suite is already red (rc=%s); mutants prove nothing:\n' "$b_rc"
    sed -n '1,40p' "$MUT/last.log" | sed 's/^/  | /'
    exit 1
fi
[ "$QUIET" -eq 1 ] || printf 'baseline  GREEN (rc=0) — the mutants below start from a passing suite\n'

# ── M1: the hooks axis does nothing ────────────────────────────────────────
T=$(new_tree m1)
if ! patch "$T/scripts/agent_extensions/install_agent_extensions.sh" \
        'guard_selected "$gid" "$gdefault" || continue' \
        'continue  # M1: the hooks axis is dead' M1; then
    INVALID=$((INVALID + 1))
else
    verdict "M1 hooks axis dead (nothing registered)" "$(run_suite "${T:?}")" \
        'FAIL 2 destructive-path guard reported installed'
fi

# ── M2: the guard is a no-op that always allows ────────────────────────────
T=$(new_tree m2)
printf '#!/usr/bin/env python3\n# M2: a guard that always allows — registration that protects nothing\nimport sys\nsys.exit(0)\n' \
    >"$T/scripts/hooks/guard-destructive-paths.py"
verdict "M2 guard always allows (looks registered, protects nothing)" "$(run_suite "${T:?}")" \
    'FAIL 2 destructive-path guard reported installed'

# ── M3: the registered command points nowhere ──────────────────────────────
T=$(new_tree m3)
if ! patch "$T/scripts/agent_extensions/install_agent_extensions.sh" \
        "${_M3_OLD}" "${_M3_NEW}" M3; then
    INVALID=$((INVALID + 1))
else
    verdict "M3 registered command misrouted to a missing path" "$(run_suite "${T:?}")" \
        'FAIL 3 §11.4.287 class-P probe'
fi

# ── M4: a REFUSED merge reported as installed ─────────────────────────────
T=$(new_tree m4)
if ! patch "$T/scripts/agent_extensions/install_agent_extensions.sh" \
        "${_M4_OLD}" "${_M4_NEW}" M4; then
    INVALID=$((INVALID + 1))
else
    verdict "M4 a refused merge reported as installed" "$(run_suite "${T:?}")" \
        'FAIL 8 an unparsable settings file makes the installer exit 1'
fi

# ── M5: the merge throws away foreign hook entries ────────────────────────
T=$(new_tree m5)
if ! patch "$T/scripts/agent_extensions/agent_ext_hooks_config.py" \
        '    new = copy.deepcopy(doc)
    new.setdefault("hooks", {}).setdefault(event, []).append(entry)' \
        '    new = {"hooks": {event: [entry]}}  # M5: the operator'"'"'s settings are discarded' M5; then
    INVALID=$((INVALID + 1))
else
    verdict "M5 foreign hook entries discarded on merge" "$(run_suite "${T:?}")" \
        'FAIL 2 forbidden-command guard reported installed'
fi

# ── M6: the merge always rewrites (no idempotence) ────────────────────────
T=$(new_tree m6)
if ! patch "$T/scripts/agent_extensions/agent_ext_hooks_config.py" \
        '        if len(ours) == 1 and ours[0] == entry:
            return doc, "unchanged", f"{path} already carries the requested entry"' \
        '        if False:  # M6: never idempotent — every run rewrites and re-backs-up
            return doc, "unchanged", "unreachable"' M6; then
    INVALID=$((INVALID + 1))
else
    verdict "M6 idempotence removed (rewrite + re-backup every run)" "$(run_suite "${T:?}")" \
        'FAIL 6'
fi

# ── M7: an UNVERIFIED platform is wired anyway ────────────────────────────
T=$(new_tree m7)
if ! patch "$T/scripts/agent_extensions/hooks.tsv" \
        'gemini	settings-hooks-json	.gemini/settings.json	~/.gemini/settings.json	PreToolUse	UNVERIFIED' \
        'gemini	settings-hooks-json	.gemini/settings.json	~/.gemini/settings.json	PreToolUse	SUPPORTED' M7; then
    INVALID=$((INVALID + 1))
else
    verdict "M7 unverified platform wired as if supported" "$(run_suite "${T:?}")" \
        'FAIL 10 gemini is reported unsupported'
fi

printf 'test_guard_hooks_registration_mutation: %d mutants, KILLED %d SURVIVED %d INVALID %d\n' \
    "$TOTAL" "$KILLED" "$SURVIVED" "$INVALID"
[ "$SURVIVED" -eq 0 ] && [ "$INVALID" -eq 0 ] && [ "$TOTAL" -gt 0 ]
