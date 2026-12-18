#!/usr/bin/env bash
# test_pdftotext_setup_dependency.sh — poppler's pdftotext is a SETUP DEPENDENCY (operator decision 2026-12-18).
# Revision: 1 | Created: 2026-12-18 | Roadmap-Item: CON-PENDING-POPPLER-SETUP-DEP
#
# Proves, through the REAL invocation paths (scripts/post_update_hook.sh, scripts/setup.sh and the shared
# scripts/lib/setup_dependencies.sh), in a hermetic sandbox (fake HOME, throwaway constitution + project):
#   present            -> the hook proceeds past the preflight (STEP 5e is reached)
#   absent (full mode) -> exit non-zero, message names the poppler package per distro and how to install,
#                         STEP 5e never reached, and NOTHING in the sandbox changed (no side effects)
#   absent (rules-only / off, the declared partial / opt-out modes) -> no dependency stop
#   golden-FALSE       -> an unrelated missing tool (pandoc) is never blamed and never stops the run
# Classification: gate-logic unit test (§11.4.289(C)(2)); the stub `pdftotext` only has to EXIST on PATH.
# Usage: test_pdftotext_setup_dependency.sh [--mutants]   (mutants: each MUST be killed; exit 1 if one survives)
set -u
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE; do unset "$_v"; done
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MODE="${1:-}"
# shellcheck source=/dev/null
. "$ROOT/scripts/lib/safe_rm.sh"
TMP="$(mktemp -d)"; : "${TMP:?}"
ORIG_HOME="${HOME:-}"
trap 'HOME="$ORIG_HOME" safe_rm_rf "${TMP:?}"' EXIT
export HOME="$TMP/home"; mkdir -p "$HOME"

pass=0; fail=0
ok(){ pass=$((pass+1)); echo "  PASS  $*"; }
no(){ fail=$((fail+1)); echo "  FAIL  $*"; }

# PATH WITHOUT pdftotext: symlink every executable of the system bin dirs except pdftotext* (and pandoc, for the
# golden-FALSE case, so "an unrelated tool is missing" is real in every run).
NOPDF="$TMP/bin_nopdf"; mkdir -p "$NOPDF"
for d in /usr/bin /bin /usr/local/bin; do
	[ -d "$d" ] || continue
	for f in "$d"/*; do
		b="${f##*/}"
		case "$b" in pdftotext*|pandoc*) continue ;; esac
		[ -e "$NOPDF/$b" ] || ln -s "$f" "$NOPDF/$b" 2>/dev/null || :
	done
done
HAVE="$TMP/bin_have"; mkdir -p "$HAVE"
printf '#!/bin/sh\nexit 0\n' > "$HAVE/pdftotext"; chmod +x "$HAVE/pdftotext"
PATH_ABSENT="$NOPDF"
PATH_PRESENT="$HAVE:$NOPDF"
if PATH="$PATH_ABSENT" command -v pdftotext >/dev/null 2>&1 || PATH="$PATH_PRESENT" command -v pandoc >/dev/null 2>&1; then
	echo "BLIND: sandbox PATH construction failed"; exit 2
fi

build() { # build <dir>: sandbox constitution + project from the tree under test
	local C="$1/const" P="$1/proj"
	mkdir -p "$C/scripts/lib" "$P"
	cp "$ROOT/scripts/post_update_hook.sh" "$ROOT/scripts/setup.sh" "$C/scripts/"
	cp "$ROOT"/scripts/lib/*.sh "$ROOT"/scripts/lib/protected_paths.list "$C/scripts/lib/" 2>/dev/null
	echo "# c" > "$C/Constitution.md"; echo "# c" > "$C/CLAUDE.md"
	git -C "$C" init -q -b main
	git -C "$C" add -A; git -C "$C" -c user.email=t@t -c user.name=t commit -qm c1
	git -C "$P" init -q -b main
}
snap() { # deterministic fingerprint of every file (content+mode) under the sandbox, .git included
	( cd "$1" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum; find . -type d | LC_ALL=C sort ) | sha256sum | cut -d' ' -f1
}
hook() { # hook <dir> <PATH> [env...]
	local d="$1" p="$2"; shift 2
	( cd "$d/proj" && env -u CONSTITUTION_RULES_SWEEP PATH="$p" HOME="$HOME" CONST_DIR="$d/const" PROJECT_ROOT="$d/proj" "$@" \
	    bash "$d/const/scripts/post_update_hook.sh" 2>&1 ); echo "RC=$?"
}
setup() { ( cd "$1/proj" && env -u CONSTITUTION_RULES_SWEEP PATH="$2" HOME="$HOME" bash "$1/const/scripts/setup.sh" --project-root "$1/proj" 2>&1 ); echo "RC=$?"; }
rc_of() { printf '%s\n' "$1" | sed -n 's/^RC=//p' | tail -1; }

run_suite() { # run_suite <label> — the assertions, against the sandbox built from $ROOT
	local D="$TMP/$1"; mkdir -p "$D"; build "$D"
	local before after out rc

	# 1. present -> proceeds (STEP 5e is reached; the sandbox has no sweep engine so 5e itself reports it, which is fine)
	out="$(hook "$D" "$PATH_PRESENT")"
	if printf '%s' "$out" | grep -q 'STEP 5e' && ! printf '%s' "$out" | grep -qi 'setup dependency'; then
		ok "$1: pdftotext present -> hook proceeds to STEP 5e, no dependency stop"
	else no "$1: present case: $(printf '%s' "$out" | tail -3)"; fi

	# 2. absent (default full mode) -> hard stop, actionable, no side effects
	build "$TMP/$1_abs" 2>/dev/null; D2="$TMP/$1_abs"
	before="$(snap "$D2")"
	out="$(hook "$D2" "$PATH_ABSENT")"; rc="$(rc_of "$out")"
	after="$(snap "$D2")"
	[ "${rc:-0}" != 0 ] && ok "$1: pdftotext absent -> hook exits non-zero (rc=$rc)" || no "$1: absent case exited $rc"
	printf '%s' "$out" | grep -q 'poppler-utils' && printf '%s' "$out" | grep -q 'brew install poppler' \
		&& printf '%s' "$out" | grep -q 'pacman -S poppler' && ok "$1: message names the package per distro and how to install" \
		|| no "$1: message lacks the per-distro install lines"
	printf '%s' "$out" | grep -q 'STEP 5e\|STEP 2\|STEP 3' && no "$1: a step ran after the missing dependency" || ok "$1: no step ran (stopped before STEP 2..5e)"
	[ "$before" = "$after" ] && ok "$1: no side effects (sandbox fingerprint unchanged)" || no "$1: the stop wrote something"
	printf '%s' "$out" | grep -qi 'pandoc' && no "$1: an unrelated tool (pandoc) was blamed" || ok "$1: golden-FALSE: pandoc missing too, never blamed"

	# 3. declared partial / opt-out modes do not need it
	for m in rules-only off; do
		out="$(hook "$D" "$PATH_ABSENT" CONSTITUTION_RULES_SWEEP="$m")"
		printf '%s' "$out" | grep -qi 'setup dependency' && no "$1: mode $m was stopped by the dependency" || ok "$1: absent + CONSTITUTION_RULES_SWEEP=$m -> no dependency stop"
	done

	# 4. setup.sh: same stop, before any write
	build "$TMP/$1_set" 2>/dev/null; D3="$TMP/$1_set"
	before="$(snap "$D3")"
	out="$(setup "$D3" "$PATH_ABSENT")"; rc="$(rc_of "$out")"; after="$(snap "$D3")"
	[ "${rc:-0}" != 0 ] && printf '%s' "$out" | grep -q 'poppler-utils' && ok "$1: setup.sh absent -> exit $rc with the install message" || no "$1: setup.sh absent: rc=$rc $(printf '%s' "$out" | tail -2)"
	[ "$before" = "$after" ] && ok "$1: setup.sh stop wrote nothing" || no "$1: setup.sh stop wrote something"
	out="$(setup "$D3" "$PATH_PRESENT")"
	printf '%s' "$out" | grep -qi 'setup dependency' && no "$1: setup.sh stopped although pdftotext is present" || ok "$1: setup.sh present -> no dependency stop"

	# 5. the shared library directly (exit codes + golden-FALSE)
	( PATH="$PATH_ABSENT"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_require_pdftotext 2>/dev/null; echo "$?" ) | grep -qx 3 \
		&& ok "$1: sd_require_pdftotext absent -> 3" || no "$1: lib absent rc != 3"
	( PATH="$PATH_PRESENT"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_require_pdftotext 2>/dev/null; echo "$?" ) | grep -qx 0 \
		&& ok "$1: sd_require_pdftotext present -> 0" || no "$1: lib present rc != 0"
	( PATH="$PATH_PRESENT"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_have_tool pandoc; echo "$?" ) | grep -qx 1 \
		&& ok "$1: sd_have_tool reports pandoc absent without touching the verdict on pdftotext" || no "$1: lib golden-FALSE"
}

if [ "$MODE" != "--mutants" ]; then
	run_suite base
	echo "RESULT: pass=$pass fail=$fail"; [ "$fail" -eq 0 ]; exit $?
fi

# ── mutants: each is applied to a COPY of the tree under test; the suite MUST fail on it ──
survivors=0; killed=0
# The sandbox builder copies from $ROOT, so mutants run the suite with ROOT pointing at a mutated tree copy.
run_mutant() { # run_mutant <name> <file-rel> <sed-expr>
	local name="$1" f="$2" expr="$3" M="$TMP/mut_$1" out rc
	mkdir -p "$M"; cp -a "$ROOT/scripts" "$M/scripts"; mkdir -p "$M/tests/deps"; cp "$0" "$M/tests/deps/t.sh"
	sed -i "$expr" "$M/$f"
	if cmp -s "$ROOT/$f" "$M/$f"; then echo "  MUTANT $name: did not apply"; survivors=$((survivors+1)); return; fi
	out="$(bash "$M/tests/deps/t.sh" 2>&1)"; rc=$?
	if [ "$rc" -ne 0 ]; then killed=$((killed+1)); echo "  KILLED   $name ($(printf '%s' "$out" | grep -c '  FAIL') failing assertions)"
	else survivors=$((survivors+1)); echo "  SURVIVED $name"; fi
}
run_mutant M1-lib-always-ok        scripts/lib/setup_dependencies.sh 's/if sd_have_tool pdftotext; then return 0; fi/return 0/'
run_mutant M2-lib-wrong-rc         scripts/lib/setup_dependencies.sh 's/return 3$/return 1/'
run_mutant M3-hook-no-preflight    scripts/post_update_hook.sh       's/^    require_setup_dependencies || .*/    :/'
run_mutant M4-hook-error-ignored   scripts/post_update_hook.sh       's/require_setup_dependencies || { error "setup dependency missing[^}]*exit 1; }/require_setup_dependencies || true/'
run_mutant M5-hook-partial-modes-required scripts/post_update_hook.sh 's/rules-only|off) return 0 ;; esac/NEVER) return 0 ;; esac/'
run_mutant M6-lib-no-package-name  scripts/lib/setup_dependencies.sh 's/poppler-utils/the-package/g'
run_mutant M7-setup-no-preflight   scripts/setup.sh                  's/sd_require_pdftotext || { error "setup dependency missing: nothing was written."; exit 1; }/:/'
run_mutant M8-lib-inverted-probe   scripts/lib/setup_dependencies.sh 's/^sd_have_tool() { command -v "$1"/sd_have_tool() { ! command -v "$1"/'
run_mutant M9-lib-blames-pandoc    scripts/lib/setup_dependencies.sh 's/was not found on PATH\./was not found on PATH (also pandoc)./'
echo "MUTANTS: killed=$killed survived=$survivors"
[ "$survivors" -eq 0 ]
