#!/usr/bin/env bash
# =============================================================================
# tests/lib/test_agent_wiring_verdict.sh — the SC-09 classifier, tested BOTH ways
# (§11.4.201(1), §11.4.107(10), §11.4.50 N=3).
#
# ── What is under test ─────────────────────────────────────────────────────
#   scripts/lib/agent_wiring_verdict.sh — the three-verdict classifier the
#   post-update hook uses to decide whether an agent-wiring failure is a DEFECT
#   (the hook records it in DEFECTS and exits 3) or an honest EXTERNAL condition
#   (a WARNING; the hook still exits 0).
#
# ── Why both directions are asserted ───────────────────────────────────────
# A classifier that answered DEFECT unconditionally would "fix" SC-09 by making
# every pull fail on hosts that cannot wire anything (a CI container, a minimal
# vendored checkout) — a false refusal, which §11.4.201(1) forbids as strongly as
# a false pass. So every case has a golden-TRUE twin and a golden-FALSE twin whose
# ONLY difference is the measured evidence, which proves the verdict comes from
# that evidence and not from a constant.
#
# ── Determinism (§11.4.50) ────────────────────────────────────────────────
# Every case is EXECUTED N=3 times in fresh subshells and all three outputs must
# be identical. (Repeating a cached string would assert nothing; the loop below
# re-runs the command.)
#
# Usage : bash tests/lib/test_agent_wiring_verdict.sh
# Exit  : 0 all cases pass · 1 a case failed · 2 environment error
# Fixtures: a throwaway $TMPDIR tree. $HOME is READ for detection only; the
#   fixture HOME lives in the temp dir and the real one is never written.
# =============================================================================
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
LIB="$REPO/scripts/lib/agent_wiring_verdict.sh"
N_ITER=3

command -v git >/dev/null 2>&1 || { echo "env: git is required" >&2; exit 2; }
[ -r "$LIB" ] || { echo "env: classifier missing: $LIB" >&2; exit 2; }
TMP="$(mktemp -d "${TMPDIR:-/tmp}/awv_test.XXXXXX")" || { echo "env: no temp dir" >&2; exit 2; }
# shellcheck disable=SC2064
trap 'rm -rf -- "$TMP"' EXIT INT TERM

pass=0
fail=0
ok() { pass=$((pass + 1)); printf 'PASS  %s\n' "$*"; }
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$*"; }

# ── fixtures ─────────────────────────────────────────────────────────────────
MECH_DIR="$TMP/const"
mkdir -p "$MECH_DIR/scripts/agent_extensions" "$MECH_DIR/scripts/skill_activation"
cat >"$MECH_DIR/scripts/agent_extensions/platforms.tsv" <<'TSV'
# platform	detect_cli	detect_dirs	mechanism	project_skills_dir	user_skills_dir	project_extension_dir	user_extension_dir	evidence
claude	no-such-cli-awv	~/.no-such-dir-awv	skills-dir	.claude/skills	.claude/skills	-	-	fixture row (detector: absent)
TSV
printf '#!/bin/sh\n' >"$MECH_DIR/scripts/agent_extensions/install_agent_extensions.sh"
printf '#!/bin/sh\n' >"$MECH_DIR/scripts/skill_activation/skill_activate.sh"
(
    cd "$MECH_DIR" || exit 2
    git init -q -b main .
    git add -A
    git -c user.email=t@t -c user.name=t commit -q -m fixture
) || { echo "env: cannot build the git fixture" >&2; exit 2; }

FAKE_HOME="$TMP/home"
mkdir -p "$FAKE_HOME/.pi/agent"
PRESENT_TSV="$TMP/platforms_present.tsv"
cat >"$PRESENT_TSV" <<'TSV'
pi	no-such-cli-awv	~/.pi/agent	skills-dir	.pi/skills	.pi/agent/skills	.pi/extensions	.pi/agent/extensions	fixture row (detector: present via dir)
TSV

# ── the harness: run a command N times, require identical output for all ───
check_cmd() { # <label> <expected> <cmd...>
    local label=$1 want=$2
    shift 2
    local first="" got="" i
    for i in $(seq "$N_ITER"); do
        got="$("$@" 2>/dev/null)"
        if [ "$i" -eq 1 ]; then
            first="$got"
            continue
        fi
        if [ "$got" != "$first" ]; then
            bad "$label: iteration $i returned '$got' but iteration 1 returned '$first' — NON-DETERMINISTIC, so this verdict cannot drive an exit code"
            return
        fi
    done
    if [ "$first" = "$want" ]; then
        ok "$label -> $first (executed N=$N_ITER, identical)"
    else
        bad "$label -> got '$first', want '$want'"
    fi
}

classify_ext() { env CONST_DIR="$MECH_DIR" HOME="$FAKE_HOME" "$@" bash -c '. "$1"; _agent_wiring_classify_extensions "$2"' _ "$LIB" ; }
ext_rc() { # <rc> [extra env assignments...]
    local rc=$1
    shift
    env CONST_DIR="$MECH_DIR" HOME="$FAKE_HOME" "$@" bash -c '. "$1"; _agent_wiring_classify_extensions "$2"' _ "$LIB" "$rc"
}
classify_plugins() { # <rc> <output> [extra env...]
    local rc=$1 out=$2
    shift 2
    env CONST_DIR="$MECH_DIR" HOME="$FAKE_HOME" "$@" bash -c '. "$1"; _agent_wiring_classify_plugins "$2" "$3"' _ "$LIB" "$rc" "$out"
}
missing_mech() { # <const dir> <rel path>
    env CONST_DIR="$1" HOME="$FAKE_HOME" bash -c '. "$1"; _agent_wiring_missing_mechanism "$2"' _ "$LIB" "$2"
}
platform_present() {
    env CONST_DIR="$MECH_DIR" HOME="$FAKE_HOME" "$@" bash -c '. "$1"; _agent_platform_present && echo present || echo absent' _ "$LIB"
}

# ── cases ───────────────────────────────────────────────────────────────────
check_cmd "extensions rc=0 (wired)" PASS ext_rc 0
check_cmd "extensions rc=1 (installer failed) — the SC-09 defect itself" DEFECT ext_rc 1
check_cmd "extensions rc=4 + NO platform installed (honest empty host)" EXTERNAL ext_rc 4
check_cmd "extensions rc=4 + a platform IS installed (self-contradiction)" DEFECT \
    ext_rc 4 HELIX_AGENT_PLATFORMS_FILE="$PRESENT_TSV"
check_cmd "plugins rc=0 (wired)" PASS classify_plugins 0 'WARN anything'
check_cmd "plugins rc=1 quoting the external-CLI line" EXTERNAL \
    classify_plugins 1 'WARN the `claude` CLI is NOT on PATH — the plugin was NOT installed.'
check_cmd "plugins rc=1 with a link failure (the discriminating twin)" DEFECT \
    classify_plugins 1 'WARN project side: only 3/11 skill(s) linked into .claude/skills/'

# a mechanism HEAD tracks but the checkout lacks: a broken checkout
mv "$MECH_DIR/scripts/skill_activation/skill_activate.sh" "$TMP/moved_away.sh"
check_cmd "mechanism tracked at HEAD but absent on disk" MISSING-DEFECT \
    missing_mech "$MECH_DIR" scripts/skill_activation/skill_activate.sh
mv "$TMP/moved_away.sh" "$MECH_DIR/scripts/skill_activation/skill_activate.sh"

check_cmd "mechanism HEAD never tracked (minimal subset)" MISSING-EXTERNAL \
    missing_mech "$MECH_DIR" scripts/optional/not_shipped.sh

PLAIN="$TMP/plain"
mkdir -p "$PLAIN"
check_cmd "mechanism in a non-git checkout (undeterminable -> not a defect)" MISSING-EXTERNAL \
    missing_mech "$PLAIN" scripts/whatever.sh

check_cmd "platform detector sees the fixture dir" present \
    platform_present HELIX_AGENT_PLATFORMS_FILE="$PRESENT_TSV"
check_cmd "platform detector reports absent for the empty fixture home" absent platform_present

# ── control needle: every verdict value the suite relies on is REACHABLE ───
# A classifier that always returned one value would pass a one-sided suite and
# fail here. This is the §11.4.201(7)(b) needle for the suite itself.
reachable="$(ext_rc 0) $(ext_rc 1) $(ext_rc 4) $(classify_plugins 1 'the `claude` CLI is NOT on PATH')"
for want in PASS DEFECT EXTERNAL; do
    case " $reachable " in
        *" $want "*) ok "control needle: verdict '$want' is reachable" ;;
        *) bad "control needle: verdict '$want' is NOT reachable (the classifier may be a constant) — reached: $reachable" ;;
    esac
done

echo "----------------------------------------------------------------------"
echo "agent-wiring verdict suite: $pass passed, $fail failed"
if [ "$fail" -eq 0 ]; then
    echo "RESULT: GREEN"
    exit 0
fi
echo "RESULT: RED"
exit 1
