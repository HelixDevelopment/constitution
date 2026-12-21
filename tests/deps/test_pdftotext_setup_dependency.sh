#!/usr/bin/env bash
# test_pdftotext_setup_dependency.sh — poppler's pdftotext is a SETUP DEPENDENCY (operator decision 2026-12-18).
# Revision: 4 | Created: 2026-12-18 | Roadmap-Item: named by the Roadmap-Item trailer of the commit that added this file
#
# Proves, through the REAL invocation paths (scripts/post_update_hook.sh, scripts/setup.sh and the shared
# scripts/lib/setup_dependencies.sh), in a hermetic sandbox (fake HOME, throwaway constitution + project):
#   present            -> the hook proceeds past the preflight (STEP 5e is reached)
#   absent (full mode) -> exit non-zero, message names the poppler package per distro and how to install,
#                         STEP 5e never reached, and NOTHING in the sandbox changed (no side effects)
#   absent (rules-only / off, the declared partial / opt-out modes) -> no dependency stop
#   golden-FALSE       -> an unrelated missing tool (pandoc) is never blamed and never stops the run
# ENTRY-PATH INVENTORY (class by property, §11.4.276(C); review R1 F1, R2 P2-2): every script that installs, updates or
# bootstraps the constitution and so can write to a project or HOME is listed here with its absent-tool behaviour:
#   scripts/post_update_hook.sh        hook (own scripts/lib and lone copy): stops first, exit 1, nothing written
#   scripts/setup.sh (hook mode)       step 1b: exit 1; --check-only: drift first, exit 4 when only the tool is missing
#   scripts/setup.sh --bootstrap       inline probe before any write: exit 1 (direct, via install.sh, piped as curl|bash, --dry-run too)
#   scripts/install.sh                 forwarder to the bootstrap above
#   scripts/install_constitution.sh    preflight before any lock/backup/clone, --dry-run too: exit 3, nothing written
#   scripts/update_constitution.sh     the update is made, the hook stops: exit 1, update kept, gitlink staged, hook wrote nothing
#   scripts/update.sh                  fleet updater: runs the hook, the stop is a warning, exit 0 (documented contract)
# Found by grep for post_update_hook.sh / setup.sh callers; the other callers (jev, agent_extensions, label-sync, multitrack,
# fastcycle) only call setup.sh pieces from inside an already-set-up constitution and cannot be an entry path.
# A tool counts as present ONLY when it extracts a per-run random token from a tiny embedded PDF (P2-1): stubs that print nothing,
# print another text, exit 1/2/99/126/127, segfault, hang, or only answer -v are absent. The "present" stub of this suite extracts
# the token from the PDF it is given (a test double of the TOOL: gate-logic test, §11.4.289(C)(2)); the real tool is exercised
# when the host has one (honest SKIP otherwise). All copies of the probe are compared by sha256.
# Classification: gate-logic unit test (§11.4.289(C)(2)).
# Usage: test_pdftotext_setup_dependency.sh [--mutants]   (mutants: each MUST be killed; exit 1 if one survives)
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE; do unset "$_v"; done
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MODE="${1:-}"
# shellcheck source=/dev/null
. "$ROOT/scripts/lib/safe_rm.sh"
TMP="$(mktemp -d)"; : "${TMP:?}"
trap 'safe_rm_rf "${TMP:?}"' EXIT
# HOME is never reassigned globally: commands get `env HOME=$HT`.
HT="$TMP/home"; mkdir -p "${HT:?}"

pass=0; fail=0
ok(){ pass=$((pass+1)); echo "  PASS  $*"; }
no(){ fail=$((fail+1)); echo "  FAIL  $*"; }
skip(){ echo "  SKIP  $* (not counted as a pass)"; }
export SD_PROBE_TIMEOUT="${SD_PROBE_TIMEOUT:-5}"   # the hang cases wait this long; the real tool needs milliseconds
newhome() { HT="$TMP/home_$((++HN))"; mkdir -p "${HT:?}"; }   # a FRESH fake HOME per absent case: a write is never hidden by an earlier case
HN=0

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
# PATH WITHOUT timeout/gtimeout either (the probe's fallback branch: macOS without coreutils, BusyBox without timeout)
NOTM="$TMP/bin_notm"; mkdir -p "$NOTM"
for f in "$NOPDF"/*; do b="${f##*/}"; case "$b" in timeout|gtimeout) continue ;; esac; ln -s "$(readlink "$f")" "$NOTM/$b" 2>/dev/null || :; done
HAVE="$TMP/bin_have"; mkdir -p "$HAVE"
# the "present" stub: a minimal extractor: prints the text token found in the PDF it is given (`pdftotext -q FILE -`)
cat > "$HAVE/pdftotext" <<'STUB'
#!/bin/sh
[ "$1" = "-v" ] && { echo "pdftotext stub 1.0" >&2; exit 0; }
f="$2"; [ -r "$f" ] || exit 1
sed -n 's/.*(\(HLX[0-9A-Za-z]*\)).*/\1/p' "$f"
exit 0
STUB
chmod +x "$HAVE/pdftotext"
REALPT="$(PATH="$PATH" command -v pdftotext 2>/dev/null || true)"   # the host's own pdftotext, if any (real-tool case)
PATH_ABSENT="$NOPDF"
PATH_PRESENT="$HAVE:$NOPDF"
if PATH="$NOTM" command -v timeout >/dev/null 2>&1 || PATH="$NOTM" command -v gtimeout >/dev/null 2>&1; then
	echo "BLIND: the no-timeout PATH still finds timeout"; exit 2
fi
if PATH="$PATH_ABSENT" command -v pdftotext >/dev/null 2>&1 || PATH="$PATH_PRESENT" command -v pandoc >/dev/null 2>&1; then
	echo "BLIND: sandbox PATH construction failed"; exit 2
fi

build() { # build <dir>: sandbox constitution + project from the tree under test
	local C="$1/const" P="$1/proj"
	mkdir -p "$C/scripts/lib" "$P"
	cp "$ROOT/scripts/post_update_hook.sh" "$ROOT/scripts/setup.sh" "$ROOT/scripts/install.sh" "$ROOT/scripts/update.sh" "$C/scripts/"
	[ -d "$ROOT/scripts/hooks" ] && cp -a "$ROOT/scripts/hooks" "$C/scripts/hooks"
	cp "$ROOT"/scripts/lib/*.sh "$ROOT"/scripts/lib/protected_paths.list "$C/scripts/lib/" 2>/dev/null
	echo "# c" > "$C/Constitution.md"; echo "# c" > "$C/CLAUDE.md"
	git -C "$C" init -q -b main
	git -C "$C" add -A; git -C "$C" -c user.email=t@example.invalid -c user.name=t commit -qm c1
	git -C "$P" init -q -b main
}
snap() { # deterministic fingerprint of every file (content+mode) and directory under every given dir, .git included
	local d
	for d in "$@"; do
		( cd "$d" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum; find . -printf '%m %p\n' | LC_ALL=C sort )
	done | sha256sum | cut -d' ' -f1
}
hook() { # hook <dir> <PATH> [env...]  -> merged output + RC
	local d="$1" p="$2"; shift 2
	( cd "$d/proj" && env -u CONSTITUTION_RULES_SWEEP PATH="$p" HOME="$HT" CONST_DIR="$d/const" PROJECT_ROOT="$d/proj" "$@" \
	    bash "$d/const/scripts/post_update_hook.sh" 2>&1 ); echo "RC=$?"
}
setup() { # setup <dir> <PATH> [env...] -- [setup args...]  (hook mode, merged output + RC)
	local d="$1" p="$2"; shift 2
	local -a ev=() ; while [ $# -gt 0 ] && [ "$1" != "--" ]; do ev+=("$1"); shift; done; [ "${1:-}" = "--" ] && shift
	( cd "$d/proj" && env -u CONSTITUTION_RULES_SWEEP PATH="$p" HOME="$HT" ${ev[@]+"${ev[@]}"} bash "$d/const/scripts/setup.sh" --project-root "$d/proj" "$@" 2>&1 ); echo "RC=$?"
}
rc_of() { printf '%s\n' "$1" | sed -n 's/^RC=//p' | tail -1; }
SIX='Debian / Ubuntu : sudo apt-get install poppler-utils|Fedora / RHEL   : sudo dnf install poppler-utils|Arch            : sudo pacman -S poppler|openSUSE        : sudo zypper install poppler-tools|Alpine          : sudo apk add poppler-utils|macOS (Homebrew): brew install poppler'
has_six() { # has_six <text>: all six install lines, verbatim and complete to the end of the line (identical in every entry path)
	local t="$1" l n=0 IFS='|'
	for l in $SIX; do
		printf '%s\n' "$t" | awk -v l="$l" '{ i = index($0, l) } i > 0 && substr($0, length($0) - length(l) + 1) == l { f = 1 } END { exit !f }' && n=$((n+1))
	done
	[ "$n" = 6 ]
}
# named <text>: the stop is genuinely the dependency stop (not an unrelated early failure)
named() { case "$1" in *"pdftotext"*"setup dependency"*|*"setup dependency"*"pdftotext"*) return 0 ;; esac; return 1; }

mk_project() { mkdir -p "$1"; git -C "$1" init -q -b main; }

run_suite() { # run_suite <label> -- the assertions, against the sandbox built from $ROOT
	local D="$TMP/$1"; mkdir -p "$D"; build "$D"
	local before after out rc o2 e2 D2 D3 D4 P1 b

	# ── 1. hook: present -> proceeds ──────────────────────────────────────────
	out="$(hook "$D" "$PATH_PRESENT")"
	if printf '%s' "$out" | grep -q 'STEP 5e' && ! printf '%s' "$out" | grep -qi 'setup dependency'; then
		ok "$1: hook, pdftotext present -> proceeds to STEP 5e, no dependency stop"
	else no "$1: hook present case: $(printf '%s' "$out" | tail -3)"; fi

	# ── 2. hook: absent (default full mode) -> hard stop first, actionable, nothing written ──
	build "$TMP/$1_abs" 2>/dev/null; D2="$TMP/$1_abs"
	newhome
	before="$(snap "$D2" "$HT")"
	out="$(hook "$D2" "$PATH_ABSENT")"; rc="$(rc_of "$out")"
	after="$(snap "$D2" "$HT")"
	[ "${rc:-0}" = 1 ] && ok "$1: hook, pdftotext absent -> exit 1" || no "$1: hook absent exited $rc (want 1)"
	has_six "$out" && named "$out" && ok "$1: hook message names the dependency and carries all six install lines" || no "$1: hook message lacks the dependency/six install lines"
	printf '%s' "$out" | grep -q 'nothing was written' && ok "$1: hook message says 'nothing was written' (and the fingerprint below proves it)" || no "$1: hook message lacks 'nothing was written'"
	printf '%s' "$out" | grep -q 'STEP [0-9]\|Post-Update Auto-Propagation' && no "$1: a step or the banner ran before the stop (preflight is not first)" || ok "$1: hook stops before any step or banner (preflight is first)"
	[ "$before" = "$after" ] && ok "$1: hook stop wrote nothing (sandbox + HOME fingerprint unchanged)" || no "$1: the hook stop wrote something"
	printf '%s' "$out" | grep -qi 'pandoc' && no "$1: an unrelated tool (pandoc) was blamed" || ok "$1: golden-FALSE: pandoc missing too, never blamed"
	o2="$( ( cd "$D2/proj" && env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_ABSENT" HOME="$HT" CONST_DIR="$D2/const" PROJECT_ROOT="$D2/proj" bash "$D2/const/scripts/post_update_hook.sh" 2>/dev/null ) )"
	printf '%s' "$o2" | grep -qi 'setup dependency of the constitution\|apt-get install poppler-utils' && no "$1: the hook error went to stdout" || ok "$1: the hook error goes to stderr, stdout is clean"

	# unusual values are treated as full (only the exact rules-only|off are exempt)
	for m in OFF Off none FULL garbage ''; do
		out="$(hook "$D2" "$PATH_ABSENT" CONSTITUTION_RULES_SWEEP="$m")"
		[ "$(rc_of "$out")" = 1 ] && named "$out" && ok "$1: hook, CONSTITUTION_RULES_SWEEP='$m' + absent -> stopped (not an exemption)" || no "$1: hook mode '$m' was not stopped"
	done
	# declared partial / opt-out modes do not need it (operator decision: the exemption stands)
	for m in rules-only off; do
		out="$(hook "$D" "$PATH_ABSENT" CONSTITUTION_RULES_SWEEP="$m")"
		named "$out" && no "$1: hook mode $m was stopped by the dependency" || ok "$1: hook, absent + CONSTITUTION_RULES_SWEEP=$m -> no dependency stop"
	done

	# ── 3. hook: lone copy (no scripts/lib next to it) uses the same probe, stop and six lines ──
	local L="$TMP/$1_lone"; mkdir -p "$L/scripts" "$L/proj"; cp "$ROOT/scripts/post_update_hook.sh" "$L/scripts/"; echo "# c" > "$L/Constitution.md"; echo "# c" > "$L/CLAUDE.md"
	newhome
	before="$(snap "$L" "$HT")"
	out="$( ( cd "$L/proj" && env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_ABSENT" HOME="$HT" bash "$L/scripts/post_update_hook.sh" 2>&1 ); echo "RC=$?" )"
	after="$(snap "$L" "$HT")"
	[ "$(rc_of "$out")" = 1 ] && has_six "$out" && named "$out" && ok "$1: lone-copy hook, absent -> exit 1, dependency named, six install lines" || no "$1: lone-copy absent: rc=$(rc_of "$out") $(printf '%s' "$out" | tail -2)"
	printf '%s' "$out" | grep -q 'stopped before any step ran' && ! printf '%s' "$out" | grep -q 'STEP [0-9]\|Post-Update Auto-Propagation' && ok "$1: lone-copy hook stopped before any step (it did not continue past the message)" || no "$1: lone-copy hook continued past the missing dependency"
	[ "$before" = "$after" ] && ok "$1: lone-copy stop wrote nothing" || no "$1: lone-copy stop wrote something"
	printf '%s' "$out" | grep -q 'nothing was written' && ok "$1: lone-copy message says 'nothing was written'" || no "$1: lone-copy message lacks 'nothing was written'"
	o2="$( ( cd "$L/proj" && env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_ABSENT" HOME="$HT" bash "$L/scripts/post_update_hook.sh" 2>/dev/null ) )"
	printf '%s' "$o2" | grep -qi 'setup dependency of the constitution\|apt-get install poppler-utils' && no "$1: the lone-copy error went to stdout" || ok "$1: lone-copy error goes to stderr, stdout clean"
	out="$( ( cd "$L/proj" && env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_PRESENT" HOME="$HT" bash "$L/scripts/post_update_hook.sh" 2>&1 ); echo "RC=$?" )"
	named "$out" && no "$1: lone-copy hook stopped although pdftotext is present" || ok "$1: lone-copy hook, present -> no dependency stop"

	# ── 4. setup.sh hook mode ─────────────────────────────────────────────────
	build "$TMP/$1_set" 2>/dev/null; D3="$TMP/$1_set"
	newhome
	before="$(snap "$D3" "$HT")"
	out="$(setup "$D3" "$PATH_ABSENT" --)"; rc="$(rc_of "$out")"; after="$(snap "$D3" "$HT")"
	printf '%s' "$out" | grep -q 'nothing was written' && ok "$1: setup.sh message says 'nothing was written'" || no "$1: setup.sh message lacks 'nothing was written'"
	[ "$rc" = 1 ] && has_six "$out" && ok "$1: setup.sh absent -> exit 1 with all six install lines" || no "$1: setup.sh absent: rc=$rc $(printf '%s' "$out" | tail -2)"
	[ "$before" = "$after" ] && ok "$1: setup.sh stop wrote nothing (sandbox + HOME)" || no "$1: setup.sh stop wrote something"
	for m in OFF none garbage; do
		out="$(setup "$D3" "$PATH_ABSENT" CONSTITUTION_RULES_SWEEP="$m" --)"
		[ "$(rc_of "$out")" = 1 ] && ok "$1: setup.sh mode '$m' + absent -> stopped" || no "$1: setup.sh mode '$m' not stopped (rc=$(rc_of "$out"))"
	done
	for m in rules-only off; do
		out="$(setup "$D3" "$PATH_ABSENT" CONSTITUTION_RULES_SWEEP="$m" --)"
		named "$out" && no "$1: setup.sh mode $m was stopped" || ok "$1: setup.sh absent + $m -> no dependency stop (declared partial/opt-out)"
	done
	build "$TMP/$1_set2" 2>/dev/null; D3="$TMP/$1_set2"
	out="$(setup "$D3" "$PATH_PRESENT" --)"
	named "$out" && no "$1: setup.sh stopped although pdftotext is present" || ok "$1: setup.sh present -> no dependency stop"
	# --check-only: runs the drift check FIRST; exit 4 = dependency missing while the hooks are in sync; 1 stays drift
	out="$(setup "$D3" "$PATH_PRESENT" CONSTITUTION_RULES_SWEEP=off -- --check-only)"
	rc="$(rc_of "$out")"
	if [ "$rc" = 0 ]; then
		before="$(snap "$D3" "$HT")"
		out="$(setup "$D3" "$PATH_ABSENT" -- --check-only)"; after="$(snap "$D3" "$HT")"
		[ "$(rc_of "$out")" = 4 ] && ok "$1: --check-only, hooks in sync + pdftotext absent -> exit 4 (not 1: not drift)" || no "$1: --check-only absent+in-sync rc=$(rc_of "$out")"
		printf '%s' "$out" | grep -q 'post_update_hook.sh: OK' && printf '%s' "$out" | grep -q 'in sync' && ok "$1: --check-only still ran the drift check on a host without pdftotext" || no "$1: --check-only skipped the drift check"
		has_six "$out" && ok "$1: --check-only reports the six install lines" || no "$1: --check-only lacks the install lines"
		[ "$before" = "$after" ] && ok "$1: --check-only wrote nothing" || no "$1: --check-only wrote something"
		out="$(setup "$D3" "$PATH_PRESENT" -- --check-only)"; [ "$(rc_of "$out")" = 0 ] && ok "$1: --check-only present + in sync -> exit 0" || no "$1: --check-only present rc=$(rc_of "$out")"
		printf '%s\n' '# drift' >> "$D3/proj/.git/hooks/post-merge"
		out="$(setup "$D3" "$PATH_ABSENT" -- --check-only)"; [ "$(rc_of "$out")" = 1 ] && printf '%s' "$out" | grep -q DRIFT && ok "$1: --check-only absent + DRIFT -> exit 1 (drift keeps its meaning)" || no "$1: --check-only drift+absent rc=$(rc_of "$out")"
		out="$(setup "$D3" "$PATH_ABSENT" CONSTITUTION_RULES_SWEEP=off -- --check-only)"; named "$out" && no "$1: --check-only off was stopped" || ok "$1: --check-only absent + off -> no dependency check"
	else no "$1: could not install hooks in the sandbox to prepare the --check-only cases (rc=$rc): $(printf '%s' "$out" | tail -2)"; fi

	# ── 5. setup.sh BOOTSTRAP (curl|bash path): hard stop before ANY write ──────
	P1="$TMP/$1_boot/proj"; mk_project "$P1"; mkdir -p "$TMP/$1_boot/home"
	# a REAL local bare repository of the sandbox constitution: a bootstrap that is not stopped would clone it and write the project
	git clone -q --bare "$D/const" "$TMP/$1_remote.git" 2>/dev/null
	local BARGS=(--dir "$P1" --repo-url "$TMP/$1_remote.git" --skip-nested --no-index --agent-extensions off --no-banner --no-color)
	before="$(snap "$TMP/$1_boot")"
	out="$( ( env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_ABSENT" HOME="$TMP/$1_boot/home" bash "$ROOT/scripts/setup.sh" --bootstrap "${BARGS[@]}" 2>&1 ); echo "RC=$?" )"
	after="$(snap "$TMP/$1_boot")"
	[ "$(rc_of "$out")" = 1 ] && has_six "$out" && named "$out" && ok "$1: bootstrap absent -> exit 1, dependency named, six install lines" || no "$1: bootstrap absent: rc=$(rc_of "$out") $(printf '%s' "$out" | tail -2)"
	[ "$before" = "$after" ] && ok "$1: bootstrap stop left the project and HOME unchanged (fingerprint)" || no "$1: bootstrap wrote something before stopping"
	[ ! -e "$P1/.gitmodules" ] && [ ! -e "$P1/CLAUDE.md" ] && [ ! -e "$P1/submodules" ] && [ -z "$(git -C "$P1" status --porcelain)" ] && ok "$1: bootstrap stop: no .gitmodules, no carriers, nothing staged" || no "$1: bootstrap left files or staged entries"
	printf '%s' "$out" | grep -qi 'nothing was written' && ok "$1: bootstrap says 'Nothing was written' and it is true" || no "$1: bootstrap lacks the nothing-written statement"
	e2="$( ( env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_ABSENT" HOME="$TMP/$1_boot/home" bash "$ROOT/scripts/setup.sh" --bootstrap "${BARGS[@]}" 2>/dev/null ) )"
	printf '%s' "$e2" | grep -qi 'setup dependency of the constitution\|apt-get install poppler-utils' && no "$1: the bootstrap error went to stdout" || ok "$1: bootstrap error goes to stderr"
	# through scripts/install.sh (forwarder) and piped on stdin (curl | bash -s --)
	out="$( ( env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_ABSENT" HOME="$TMP/$1_boot/home" bash "$ROOT/scripts/install.sh" "${BARGS[@]}" 2>&1 ); echo "RC=$?" )"
	[ "$(rc_of "$out")" = 1 ] && named "$out" && ok "$1: scripts/install.sh absent -> exit 1 (same stop)" || no "$1: install.sh absent: rc=$(rc_of "$out") $(printf '%s' "$out" | tail -2)"
	out="$( ( cat "$ROOT/scripts/setup.sh" | env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_ABSENT" HOME="$TMP/$1_boot/home" bash -s -- "${BARGS[@]}" 2>&1 ); echo "RC=$?" )"
	[ "$(rc_of "$out")" = 1 ] && named "$out" && ok "$1: setup.sh piped on stdin (curl|bash -s --) absent -> exit 1" || no "$1: piped setup.sh absent: rc=$(rc_of "$out") $(printf '%s' "$out" | tail -2)"
	out="$( ( cat "$ROOT/scripts/install.sh" | env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_ABSENT" HOME="$TMP/$1_boot/home" HELIX_SETUP_SHA256="$(sha256sum "$ROOT/scripts/setup.sh" | cut -d" " -f1)" HELIX_SETUP_BASE_URL="file://$ROOT/scripts" bash -s -- "${BARGS[@]}" 2>&1 ); echo "RC=$?" )"
	[ "$(rc_of "$out")" = 1 ] && named "$out" && ok "$1: install.sh piped on stdin (curl|bash, setup.sh downloaded) absent -> exit 1" || no "$1: piped install.sh absent: rc=$(rc_of "$out") $(printf '%s' "$out" | tail -2)"
	[ "$before" = "$(snap "$TMP/$1_boot")" ] && ok "$1: none of the bootstrap entry paths wrote anything" || no "$1: a bootstrap entry path wrote something"
	for m in OFF Off none garbage; do
		out="$( ( env PATH="$PATH_ABSENT" HOME="$TMP/$1_boot/home" CONSTITUTION_RULES_SWEEP="$m" bash "$ROOT/scripts/setup.sh" --bootstrap "${BARGS[@]}" 2>&1 ); echo "RC=$?" )"
		[ "$(rc_of "$out")" = 1 ] && named "$out" && ok "$1: bootstrap mode '$m' + absent -> stopped (not an exemption)" || no "$1: bootstrap mode '$m' not stopped (rc=$(rc_of "$out"))"
	done
	[ "$before" = "$(snap "$TMP/$1_boot")" ] && ok "$1: the odd-mode bootstrap stops wrote nothing" || no "$1: an odd-mode bootstrap stop wrote something"
	# present / declared partial modes: no dependency stop (the run fails or dry-runs later for its own reasons)
	out="$( ( env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_PRESENT" HOME="$TMP/$1_boot/home" bash "$ROOT/scripts/setup.sh" --bootstrap --dry-run "${BARGS[@]}" 2>&1 ); echo "RC=$?" )"
	named "$out" && no "$1: bootstrap stopped although pdftotext is present" || ok "$1: bootstrap present -> no dependency stop"
	for m in rules-only off; do
		out="$( ( env PATH="$PATH_ABSENT" HOME="$TMP/$1_boot/home" CONSTITUTION_RULES_SWEEP="$m" bash "$ROOT/scripts/setup.sh" --bootstrap --dry-run "${BARGS[@]}" 2>&1 ); echo "RC=$?" )"
		named "$out" && no "$1: bootstrap mode $m was stopped" || ok "$1: bootstrap absent + $m -> no dependency stop"
	done
	out="$( ( env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_ABSENT" HOME="$TMP/$1_boot/home" bash "$ROOT/scripts/setup.sh" --bootstrap --dry-run "${BARGS[@]}" 2>&1 ); echo "RC=$?" )"
	[ "$(rc_of "$out")" = 1 ] && ok "$1: bootstrap --dry-run absent -> still exit 1 (a dry run does not report a host as ready)" || no "$1: bootstrap dry-run absent rc=$(rc_of "$out")"

	# ── 6. scripts/update.sh: runs the real hook after the constitution moved; the stop is a warning, the update is kept ──
	local U="$TMP/$1_upd"; mkdir -p "$U"
	( cd "$U" && git init -q -b main seed && cp -a "$D/const/scripts" seed/scripts && echo "# c" > seed/Constitution.md && echo "# c" > seed/CLAUDE.md \
	    && git -C seed add -A && git -C seed -c user.email=t@example.invalid -c user.name=t commit -qm c1 \
	    && git clone -q --bare seed remote.git \
	    && git clone -q remote.git work ) >/dev/null 2>&1
	( cd "$U/seed" && git -c user.email=t@example.invalid -c user.name=t commit -q --allow-empty -m c2 && git push -q "$U/remote.git" HEAD:main ) 2>/dev/null
	out="$( ( cd "$U/work" && env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_ABSENT" HOME="$HT" GIT_CONFIG_GLOBAL=/dev/null UPDATE_STATE_DIR="$U/state" CONSTITUTION_JEV_HOOK=off bash "$ROOT/scripts/update.sh" --root "$U/work" --no-color 2>&1 </dev/null ); echo "RC=$?" )"
	if printf '%s' "$out" | grep -q 'running scripts/post_update_hook.sh'; then
		printf '%s' "$out" | grep -q 'post_update_hook.sh exited 1' && named "$out" && has_six "$out" && ok "$1: update.sh ran the hook; the hook stopped on the missing dependency (warning, six install lines)" || no "$1: update.sh/hook absent: $(printf '%s' "$out" | tail -4)"
		[ "$(rc_of "$out")" = 0 ] && ok "$1: update.sh keeps the update and exits 0 (documented contract: a failing hook never fails the fleet update; update_constitution.sh exits 1, see docs/guides/setup_script.md)" || no "$1: update.sh rc=$(rc_of "$out")"
	else no "$1: update.sh did not reach the hook in the sandbox: $(printf '%s' "$out" | tail -4)"; fi

	# ── 7. the shared library directly: exit codes and what counts as 'present' ──
	( PATH="$PATH_ABSENT"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_require_pdftotext 2>/dev/null; echo "$?" ) | grep -qx 3 \
		&& ok "$1: sd_require_pdftotext absent -> 3" || no "$1: lib absent rc != 3"
	( PATH="$PATH_PRESENT"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_require_pdftotext 2>/dev/null; echo "$?" ) | grep -qx 0 \
		&& ok "$1: sd_require_pdftotext present -> 0" || no "$1: lib present rc != 0"
	( PATH="$PATH_PRESENT"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_have_tool pandoc; echo "$?" ) | grep -qx 1 \
		&& ok "$1: sd_have_tool reports pandoc absent without touching the verdict on pdftotext" || no "$1: lib golden-FALSE"
	( set -u; PATH="$PATH_PRESENT"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_have_tool; echo "$?" ) 2>&1 | grep -qx 1 \
		&& ok "$1: sd_have_tool with no argument -> 1 (no unbound-variable crash under set -u)" || no "$1: sd_have_tool no-arg"
	# probe: an executable REGULAR FILE that STARTS (not a function, a directory, a non-executable file, a dangling link, a broken shim)
	local X="$TMP/$1_probe" want
	mkdir -p "$X/func" "$X/nonexec" "$X/dir/pdftotext" "$X/dangling" "$X/shim127" "$X/good"
	: > "$X/nonexec/pdftotext"; chmod 644 "$X/nonexec/pdftotext"
	ln -s "$X/does-not-exist" "$X/dangling/pdftotext"
	printf '#!/bin/sh\nexit 127\n' > "$X/shim127/pdftotext"; chmod +x "$X/shim127/pdftotext"
	cp "$HAVE/pdftotext" "$X/good/pdftotext"
	for want in nonexec:3 dir:3 dangling:3 shim127:3 good:0; do
		( PATH="$X/${want%%:*}:$PATH_ABSENT"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_require_pdftotext >/dev/null 2>&1; echo "$?" ) | grep -qx "${want##*:}" \
			&& ok "$1: probe '${want%%:*}' -> ${want##*:}" || no "$1: probe '${want%%:*}' did not give ${want##*:}"
	done
	( pdftotext() { :; }; export -f pdftotext; PATH="$PATH_ABSENT"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_require_pdftotext >/dev/null 2>&1; echo "$?" ) | grep -qx 3 \
		&& ok "$1: probe: an exported shell function named pdftotext is NOT the tool -> 3" || no "$1: a shell function passed the probe"
	# the same probe in the inline copies (hook lone copy and bootstrap): a broken shim and a non-executable file stop them too
	for want in nonexec shim127; do
		out="$( ( cd "$L/proj" && env -u CONSTITUTION_RULES_SWEEP PATH="$X/$want:$PATH_ABSENT" HOME="$HT" bash "$L/scripts/post_update_hook.sh" 2>&1 ); echo "RC=$?" )"
		[ "$(rc_of "$out")" = 1 ] && named "$out" && ok "$1: lone-copy hook, $want pdftotext -> stopped" || no "$1: lone-copy hook accepted $want"
		out="$( ( env -u CONSTITUTION_RULES_SWEEP PATH="$X/$want:$PATH_ABSENT" HOME="$TMP/$1_boot/home" bash "$ROOT/scripts/setup.sh" --bootstrap "${BARGS[@]}" 2>&1 ); echo "RC=$?" )"
		[ "$(rc_of "$out")" = 1 ] && named "$out" && ok "$1: bootstrap, $want pdftotext -> stopped" || no "$1: bootstrap accepted $want"
	done
	# the lib message: all six lines, same text as the inline copies (identical lists everywhere)
	out="$( PATH="$PATH_ABSENT"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_require_pdftotext 2>&1 )"
	has_six "$out" && ok "$1: library message carries the six install lines verbatim" || no "$1: library message lacks a hint line"
	( PATH="$PATH_ABSENT"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_require_pdftotext 2>/dev/null ) | grep -q . && no "$1: the library message went to stdout" || ok "$1: library message goes to stderr, stdout clean"
	printf '%s' "$out" | grep -q 'nothing was written' && ok "$1: library message says 'nothing was written'" || no "$1: library message lacks 'nothing was written'"

	# ── 8. content-verified probe (P2-1): every fake/failing/crashing/hanging pdftotext is ABSENT on EVERY entry path ──
	mkdir -p "$TMP/$1_ic"; local ICP="$TMP/$1_ic/proj" ICH="$TMP/$1_ic/home" v SB S8 SL
	mk_project "$ICP"; mkdir -p "$ICH"; git -C "$ICP" -c user.email=t@example.invalid -c user.name=t commit -q --allow-empty -m init
	local -a ICARGS=(--project-root "$ICP" --upstream-url "$TMP/$1_remote.git" --ref main --non-interactive --agent none --yes)
	SB="$TMP/$1_bad"; mkdir -p "$SB"
	# name:body  (body of /bin/sh stub; "link:" = symlink to a real coreutils binary)
	for v in 'silent:exit 0' 'vonly:[ "$1" = "-v" ] && echo v >&2; exit 0' 'exit1:exit 1' 'exit2:exit 2' 'exit99:exit 99' 'exit126:exit 126' 'exit127:exit 127' \
	         'segv:kill -SEGV $$' 'wrong:echo WRONGTEXT; exit 0' 'fixedtok:echo HLX1234567; exit 0' 'tokexit1:sed -n "s/.*(\\(HLX[0-9A-Za-z]*\\)).*/\\1/p" "$2"; exit 1' 'stderronly:sed -n "s/.*(\(HLX[0-9A-Za-z]*\)).*/\1/p" "$2" >&2; exit 0' \
	         'hang:sleep 60' 'link:true' 'link:false'; do
		local vn="${v%%:*}" vb="${v#*:}"
		if [ "$vn" = link ]; then vn="link_$vb"; mkdir -p "$SB/$vn"; ln -sf "$(PATH="$NOPDF" command -v "$vb")" "$SB/$vn/pdftotext"
		else mkdir -p "$SB/$vn"; printf '#!/bin/sh\n%s\n' "$vb" > "$SB/$vn/pdftotext"; chmod +x "$SB/$vn/pdftotext"; fi
		S8="$SB/$vn:$PATH_ABSENT"
		( PATH="$S8"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_require_pdftotext >/dev/null 2>&1; echo "$?" ) | grep -qx 3 \
			&& ok "$1: probe[$vn] lib -> absent (3)" || no "$1: probe[$vn] lib did not give 3"
		out="$( PATH="$S8"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_require_pdftotext 2>&1 )"
		printf '%s' "$out" | grep -q 'did not extract text from a test PDF' && ! printf '%s' "$out" | grep -q 'could not run' \
			&& ok "$1: probe[$vn] lib message says the tool did not extract text (present-but-broken is named as such)" || no "$1: probe[$vn] lib message lacks 'did not extract text from a test PDF'"
		newhome; before="$(snap "$L" "$HT")"
		out="$( ( cd "$L/proj" && env -u CONSTITUTION_RULES_SWEEP PATH="$S8" HOME="$HT" bash "$L/scripts/post_update_hook.sh" 2>&1 ); echo "RC=$?" )"
		[ "$(rc_of "$out")" = 1 ] && named "$out" && [ "$before" = "$(snap "$L" "$HT")" ] && ok "$1: probe[$vn] lone-copy hook -> stopped, nothing written" || no "$1: probe[$vn] lone-copy hook not stopped (rc=$(rc_of "$out"))"
		newhome; before="$(snap "$D2" "$HT")"
		out="$(hook "$D2" "$S8")"
		[ "$(rc_of "$out")" = 1 ] && named "$out" && [ "$before" = "$(snap "$D2" "$HT")" ] && ok "$1: probe[$vn] hook (library) -> stopped, nothing written" || no "$1: probe[$vn] hook (library) not stopped (rc=$(rc_of "$out"))"
		# step 1b of setup.sh hook mode (R3-A): the stop must BE step 1b ("nothing was written") and the sandbox fingerprint
		# must be unchanged; a bare exit 1 is not proof (a good tool also exits 1 here later, the sweep is absent in the sandbox)
		build "$TMP/$1_s8_$vn" 2>/dev/null; newhome; before="$(snap "$TMP/$1_s8_$vn" "$HT")"
		out="$(setup "$TMP/$1_s8_$vn" "$S8" --)"
		[ "$(rc_of "$out")" = 1 ] && printf '%s' "$out" | grep -q 'setup dependency missing: nothing was written' && [ "$before" = "$(snap "$TMP/$1_s8_$vn" "$HT")" ] \
			&& ok "$1: probe[$vn] setup.sh step 1b -> stopped with its message, nothing written (fingerprint)" || no "$1: probe[$vn] setup.sh not stopped at step 1b (rc=$(rc_of "$out"))"
		safe_rm_rf "${TMP:?}/$1_s8_$vn"
		before="$(snap "$TMP/$1_boot")"
		out="$( ( env -u CONSTITUTION_RULES_SWEEP PATH="$S8" HOME="$TMP/$1_boot/home" bash "$ROOT/scripts/setup.sh" --bootstrap "${BARGS[@]}" 2>&1 ); echo "RC=$?" )"
		[ "$(rc_of "$out")" = 1 ] && named "$out" && [ "$before" = "$(snap "$TMP/$1_boot")" ] && ok "$1: probe[$vn] bootstrap -> stopped, nothing written" || no "$1: probe[$vn] bootstrap not stopped (rc=$(rc_of "$out"))"
		before="$(snap "$ICP" "$ICH")"
		out="$( ( cd "$ICP" && env -u CONSTITUTION_RULES_SWEEP -i PATH="$S8" HOME="$ICH" TERM=dumb SD_PROBE_TIMEOUT="$SD_PROBE_TIMEOUT" bash "$ROOT/scripts/install_constitution.sh" "${ICARGS[@]}" --dry-run 2>&1 ); echo "RC=$?" )"
		[ "$(rc_of "$out")" = 3 ] && named "$out" && [ "$before" = "$(snap "$ICP" "$ICH")" ] && ok "$1: probe[$vn] install_constitution.sh --dry-run -> exit 3, nothing written" || no "$1: probe[$vn] installer not stopped (rc=$(rc_of "$out"))"
	done
	( PATH="$PATH_PRESENT"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_require_pdftotext >/dev/null 2>&1; echo "$?" ) | grep -qx 0 \
		&& ok "$1: probe[good extractor stub] lib -> present (0)" || no "$1: the good extractor stub was refused"
	# the probe leaves no temp directory behind, on success, failure and timeout
	SL="$TMP/$1_leak"; mkdir -p "$SL"
	( TMPDIR="$SL"; PATH="$PATH_PRESENT"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_pdftotext_usable; PATH="$SB/hang:$PATH_ABSENT"; sd_pdftotext_usable; PATH="$SB/segv:$PATH_ABSENT"; sd_pdftotext_usable ) >/dev/null 2>&1
	[ -z "$(ls -A "$SL")" ] && ok "$1: the probe removes its temp directory on success, timeout and crash" || no "$1: the probe left $(ls -A "$SL")"
	# the time bound: a hanging tool is cut off at SD_PROBE_TIMEOUT, not waited for
	local t0 t1; t0=$SECONDS; ( PATH="$SB/hang:$PATH_ABSENT"; SD_PROBE_TIMEOUT=2; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_pdftotext_usable ) >/dev/null 2>&1; t1=$((SECONDS - t0))
	[ "$t1" -lt 15 ] && ok "$1: a hanging pdftotext is cut off by the time bound (${t1}s, bound 2s)" || no "$1: the hang took ${t1}s"

	# ── 8b. the probe's fallback branch (PATH without timeout/gtimeout), process group, time bound, configuration (R3-B, R3-D, R3-F) ──
	local FB="$TMP/$1_fb" fv fbn fbb pidf gcf t2 t3 lp
	mkdir -p "$FB"; pidf="$FB/pid"; gcf="$FB/gcpid"
	for fv in 'tokexit1:sed -n "s/.*(\\(HLX[0-9A-Za-z]*\\)).*/\\1/p" "$2"; exit 1' 'segv:sed -n "s/.*(\\(HLX[0-9A-Za-z]*\\)).*/\\1/p" "$2"; kill -SEGV $$' \
	          'silent:exit 0' 'exit127:exit 127' 'hang:echo $$ > "$SD_TEST_PIDF"; exec sleep 40' 'grandchild:sleep 41 & echo $! > "$SD_TEST_GCF"; wait'; do
		fbn="${fv%%:*}"; fbb="${fv#*:}"; mkdir -p "$FB/$fbn"; printf '#!/bin/sh\n%s\n' "$fbb" > "$FB/$fbn/pdftotext"; chmod +x "$FB/$fbn/pdftotext"
		rm -f "$pidf" "$gcf"
		t2=$SECONDS
		( PATH="$FB/$fbn:$NOTM"; export SD_TEST_PIDF="$pidf" SD_TEST_GCF="$gcf"; SD_PROBE_TIMEOUT=2; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_pdftotext_usable; echo "$?" ) 2>/dev/null | grep -qx 1 \
			&& ok "$1: fallback[$fbn] (no timeout/gtimeout) lib -> absent, caller alive" || no "$1: fallback[$fbn] was not refused or the caller aborted"
		t3=$((SECONDS - t2))
		[ "$t3" -lt 12 ] && ok "$1: fallback[$fbn] returned within the bound (${t3}s)" || no "$1: fallback[$fbn] took ${t3}s"
		if [ -s "$pidf" ]; then   # the probe's own child must be gone (killed on time-out)
			lp="$(cat "$pidf")"; sleep 0.5
			if kill -0 "$lp" 2>/dev/null; then no "$1: fallback[$fbn] left the timed-out child $lp running"; { [ "$lp" -gt 1 ] && kill -9 "$lp"; } 2>/dev/null; else ok "$1: fallback[$fbn] killed the timed-out child"; fi
		fi
		if [ -s "$gcf" ]; then   # a wrapper's grandchild must die with the child's process group
			lp="$(cat "$gcf")"; sleep 0.5
			if kill -0 "$lp" 2>/dev/null; then no "$1: fallback[$fbn] left the grandchild $lp running (process group not killed)"; { [ "$lp" -gt 1 ] && kill -9 "$lp"; } 2>/dev/null; else ok "$1: fallback[$fbn] killed the grandchild with the process group"; fi
		fi
	done
	# the same fallback on one entry path (lone-copy hook): stopped, nothing written
	for fbn in tokexit1 segv hang; do
		newhome; before="$(snap "$L" "$HT")"
		out="$( ( cd "$L/proj" && env -u CONSTITUTION_RULES_SWEEP PATH="$FB/$fbn:$NOTM" HOME="$HT" SD_TEST_PIDF="$pidf" bash "$L/scripts/post_update_hook.sh" 2>&1 ); echo "RC=$?" )"
		[ "$(rc_of "$out")" = 1 ] && named "$out" && [ "$before" = "$(snap "$L" "$HT")" ] && ok "$1: fallback[$fbn] lone-copy hook -> stopped, nothing written" || no "$1: fallback[$fbn] lone-copy hook not stopped (rc=$(rc_of "$out"))"
	done
	{ [ -s "$pidf" ] && [ "$(cat "$pidf")" -gt 1 ] && kill -9 "$(cat "$pidf")"; } 2>/dev/null || :
	mkdir -p "$FB/good"; cp "$HAVE/pdftotext" "$FB/good/pdftotext"
	( PATH="$FB/good:$NOTM"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_pdftotext_usable; echo "$?" ) | grep -qx 0 \
		&& ok "$1: fallback[good extractor] -> present" || no "$1: the good extractor was refused on the fallback branch"
	# a fractional SD_PROBE_TIMEOUT is tolerated on both branches (the caller does not abort) and still bounds a hang
	for lp in "$NOTM" "$NOPDF"; do
		( PATH="$FB/good:$lp"; SD_PROBE_TIMEOUT=1.5; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_pdftotext_usable; echo "after rc=$?" ) 2>&1 | grep -qx 'after rc=0' \
			&& ok "$1: SD_PROBE_TIMEOUT=1.5 accepted, caller continues (PATH ${lp##*/})" || no "$1: SD_PROBE_TIMEOUT=1.5 broke the probe or the caller (PATH ${lp##*/})"
		t2=$SECONDS; ( PATH="$SB/hang:$lp"; SD_PROBE_TIMEOUT=1.5; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_pdftotext_usable; echo "after rc=$?" ) 2>&1 | grep -qx 'after rc=1' \
			&& ok "$1: a hang is cut at SD_PROBE_TIMEOUT=1.5 in $(( SECONDS - t2 ))s (PATH ${lp##*/})" || no "$1: fractional timeout did not bound the hang (PATH ${lp##*/})"
	done
	# a tool that ignores TERM is killed after the grace period (timeout -k): the hang class for TERM-ignoring tools
	mkdir -p "$FB/termign"; printf '#!/bin/sh\ntrap "" TERM\nexec sleep 30\n' > "$FB/termign/pdftotext"; chmod +x "$FB/termign/pdftotext"
	t2=$SECONDS; ( PATH="$FB/termign:$NOPDF"; SD_PROBE_TIMEOUT=2; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_pdftotext_usable ) >/dev/null 2>&1; t3=$((SECONDS - t2))
	[ "$t3" -lt 15 ] && ok "$1: a TERM-ignoring pdftotext is killed after the grace period (${t3}s, bound 2s)" || no "$1: a TERM-ignoring pdftotext held the probe for ${t3}s"
	# the token is random per run: two separate runs must extract two different tokens
	mkdir -p "$FB/rec"; printf '#!/bin/sh\nt="$(sed -n "s/.*(\\(HLX[0-9A-Za-z]*\\)).*/\\1/p" "$2")"; echo "$t" >> "$SD_TEST_REC"; echo "$t"\n' > "$FB/rec/pdftotext"; chmod +x "$FB/rec/pdftotext"
	rm -f "$FB/rec.log"
	for lp in 1 2; do ( PATH="$FB/rec:$NOPDF"; export SD_TEST_REC="$FB/rec.log"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_pdftotext_usable ) >/dev/null 2>&1; done
	[ "$(sort -u "$FB/rec.log" 2>/dev/null | grep -c '^HLX')" = 2 ] && ok "$1: the probe token differs between two runs (per-run random)" || no "$1: the probe token was not random per run: $(tr '\n' ' ' < "$FB/rec.log" 2>/dev/null)"
	# configuration/environment problems are their own refusal (R3-D): not "not found, install poppler", never a pass
	local cf cname
	for cf in 'TMPDIR=/nonexistent/sd-probe-dir' 'SD_PROBE_TIMEOUT=abc' 'SD_PROBE_TIMEOUT=-1' 'SD_PROBE_TIMEOUT=0' 'SD_PROBE_TIMEOUT=0.0' 'SD_PROBE_TIMEOUT=1.2.3'; do
		cname="${cf%%=*}"
		# library
		out="$( PATH="$PATH_PRESENT"; export "$cf"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_require_pdftotext 2>&1; echo "RC=$?" )"
		[ "$(rc_of "$out")" = 3 ] && printf '%s' "$out" | grep -q 'could not run' && printf '%s' "$out" | grep -q "$cname" \
			&& ! printf '%s' "$out" | grep -q 'was not found on PATH\|apt-get install' \
			&& ok "$1: $cf -> lib refuses with its own message (names $cname, no install advice)" || no "$1: $cf lib refusal wrong (rc=$(rc_of "$out")): $(printf '%s' "$out" | head -2 | tr '\n' ' ')"
		# lone-copy hook, bootstrap, installer, setup.sh hook mode: refused, nothing written
		newhome; before="$(snap "$L" "$HT")"
		out="$( ( cd "$L/proj" && env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_PRESENT" HOME="$HT" "$cf" bash "$L/scripts/post_update_hook.sh" 2>&1 ); echo "RC=$?" )"
		[ "$(rc_of "$out")" = 1 ] && printf '%s' "$out" | grep -q 'could not run' && ! printf '%s' "$out" | grep -q 'was not found on PATH' && [ "$before" = "$(snap "$L" "$HT")" ] \
			&& ok "$1: $cf -> lone-copy hook refuses with its own message, nothing written" || no "$1: $cf lone-copy hook wrong (rc=$(rc_of "$out"))"
		before="$(snap "$TMP/$1_boot")"
		out="$( ( env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_PRESENT" HOME="$TMP/$1_boot/home" "$cf" bash "$ROOT/scripts/setup.sh" --bootstrap "${BARGS[@]}" 2>&1 ); echo "RC=$?" )"
		[ "$(rc_of "$out")" = 1 ] && printf '%s' "$out" | grep -q 'could not run' && ! printf '%s' "$out" | grep -q 'was not found on PATH' && [ "$before" = "$(snap "$TMP/$1_boot")" ] \
			&& ok "$1: $cf -> bootstrap refuses with its own message, nothing written" || no "$1: $cf bootstrap wrong (rc=$(rc_of "$out"))"
		before="$(snap "$ICP" "$ICH")"
		out="$( ( cd "$ICP" && env -u CONSTITUTION_RULES_SWEEP -i PATH="$PATH_PRESENT" HOME="$ICH" TERM=dumb "$cf" bash "$ROOT/scripts/install_constitution.sh" "${ICARGS[@]}" --dry-run 2>&1 ); echo "RC=$?" )"
		[ "$(rc_of "$out")" = 3 ] && printf '%s' "$out" | grep -q 'could not run' && ! printf '%s' "$out" | grep -q 'was not found on PATH' && [ "$before" = "$(snap "$ICP" "$ICH")" ] \
			&& ok "$1: $cf -> install_constitution.sh refuses with its own message, nothing written" || no "$1: $cf installer wrong (rc=$(rc_of "$out"))"
		build "$TMP/$1_cf" 2>/dev/null; newhome; before="$(snap "$TMP/$1_cf" "$HT")"
		out="$(setup "$TMP/$1_cf" "$PATH_PRESENT" "$cf" --)"
		[ "$(rc_of "$out")" = 1 ] && printf '%s' "$out" | grep -q 'setup dependency missing: nothing was written' && printf '%s' "$out" | grep -q 'could not run' && [ "$before" = "$(snap "$TMP/$1_cf" "$HT")" ] \
			&& ok "$1: $cf -> setup.sh step 1b refuses with its own message, nothing written" || no "$1: $cf setup.sh wrong (rc=$(rc_of "$out"))"
		safe_rm_rf "${TMP:?}/$1_cf"
	done

	# ── 9. ONE probe source: the four copies are byte-identical (the bootstrap and the installer run before the library exists) ──
	local f h0="" h1c okc=1 blkf
	for f in scripts/lib/setup_dependencies.sh scripts/post_update_hook.sh scripts/setup.sh scripts/install_constitution.sh; do
		blkf="$(awk '/^# >>> SD_PDFTOTEXT_PROBE/{p=1} p{print} /^# <<< SD_PDFTOTEXT_PROBE/{p=0}' "$ROOT/$f")"
		[ -n "$blkf" ] || { okc=0; no "$1: $f carries no SD_PDFTOTEXT_PROBE block"; continue; }
		h1c="$(printf '%s\n' "$blkf" | sha256sum | cut -d' ' -f1)"
		[ -n "$h0" ] || h0="$h1c"
		[ "$h1c" = "$h0" ] || { okc=0; no "$1: the probe block in $f differs from the library's (sha256)"; }
	done
	[ "$okc" = 1 ] && ok "$1: the SD_PDFTOTEXT_PROBE block is byte-identical in all four files (sha256 ${h0:0:12})" || :

	# ── 10. scripts/install_constitution.sh: preflight before any write, --dry-run included (P2-2) ──
	local ICP2="$TMP/$1_ic/proj2"; mk_project "$ICP2"; git -C "$ICP2" -c user.email=t@example.invalid -c user.name=t commit -q --allow-empty -m init
	local -a ICARGS2=(--project-root "$ICP2" --upstream-url "$TMP/$1_remote.git" --ref main --non-interactive --agent none --yes)
	for v in "" --dry-run; do
		before="$(snap "$ICP2" "$ICH")"
		out="$( ( cd "$ICP2" && env -i PATH="$PATH_ABSENT" HOME="$ICH" TERM=dumb bash "$ROOT/scripts/install_constitution.sh" "${ICARGS2[@]}" ${v:+"$v"} 2>&1 ); echo "RC=$?" )"
		[ "$(rc_of "$out")" = 3 ] && named "$out" && has_six "$out" && ok "$1: install_constitution.sh ${v:-(real run)} absent -> exit 3, dependency named, six lines" || no "$1: installer ${v:-real} absent rc=$(rc_of "$out") $(printf '%s' "$out" | tail -2)"
		printf '%s' "$out" | grep -q 'Nothing was changed' && ok "$1: install_constitution.sh ${v:-(real run)} says 'Nothing was changed' (and it is true, below)" || no "$1: installer message lacks 'Nothing was changed'"
		[ "$before" = "$(snap "$ICP2" "$ICH")" ] && ok "$1: install_constitution.sh ${v:-(real run)} stop wrote nothing (project + HOME fingerprint, modes included)" || no "$1: the installer stop wrote something (${v:-real})"
		[ -z "$(git -C "$ICP2" status --porcelain)" ] && [ ! -e "$ICP2/.gitmodules" ] && [ ! -e "$ICP2/.constitution-install-backup" ] && ok "$1: installer stop: no staged entries, no .gitmodules, no backup directory" || no "$1: installer left staged entries or a backup directory"
	done
	out="$( ( cd "$ICP2" && cat "$ROOT/scripts/install_constitution.sh" | env -i PATH="$PATH_ABSENT" HOME="$ICH" TERM=dumb bash -s -- "${ICARGS2[@]}" 2>&1 ); echo "RC=$?" )"
	[ "$(rc_of "$out")" = 3 ] && named "$out" && ok "$1: install_constitution.sh piped on stdin (curl|bash) absent -> exit 3" || no "$1: piped installer rc=$(rc_of "$out") $(printf '%s' "$out" | tail -2)"
	for m in OFF none garbage; do
		out="$( ( cd "$ICP2" && env -i PATH="$PATH_ABSENT" HOME="$ICH" TERM=dumb CONSTITUTION_RULES_SWEEP="$m" bash "$ROOT/scripts/install_constitution.sh" "${ICARGS2[@]}" --dry-run 2>&1 ); echo "RC=$?" )"
		[ "$(rc_of "$out")" = 3 ] && named "$out" && ok "$1: installer mode '$m' + absent -> stopped (not an exemption)" || no "$1: installer mode '$m' not stopped (rc=$(rc_of "$out"))"
	done
	for m in rules-only off; do
		out="$( ( cd "$ICP2" && env -i PATH="$PATH_ABSENT" HOME="$ICH" TERM=dumb CONSTITUTION_RULES_SWEEP="$m" bash "$ROOT/scripts/install_constitution.sh" "${ICARGS2[@]}" --dry-run 2>&1 ); echo "RC=$?" )"
		named "$out" && no "$1: installer mode $m was stopped" || ok "$1: installer absent + $m -> no dependency stop"
	done
	out="$( ( cd "$ICP2" && env -i PATH="$PATH_PRESENT" HOME="$ICH" TERM=dumb bash "$ROOT/scripts/install_constitution.sh" "${ICARGS2[@]}" --dry-run 2>&1 ); echo "RC=$?" )"
	named "$out" && no "$1: installer stopped although a working pdftotext is present" || ok "$1: install_constitution.sh --dry-run, working pdftotext -> no dependency stop (rc=$(rc_of "$out"))"

	# ── 11. scripts/update_constitution.sh: the update is made, the hook stops on the dependency: exit 1, update kept, hook wrote nothing ──
	local UC="$TMP/$1_uc" G
	G=(git -c user.email=t@example.invalid -c user.name=t -c protocol.file.allow=always)
	mkdir -p "$UC/seed/scripts/lib" "$UC/home"
	cp "$ROOT/scripts/post_update_hook.sh" "$ROOT/scripts/setup.sh" "$ROOT/scripts/update_constitution.sh" "$UC/seed/scripts/"
	cp "$ROOT"/scripts/lib/*.sh "$ROOT/scripts/lib/protected_paths.list" "$UC/seed/scripts/lib/" 2>/dev/null
	echo "# c" > "$UC/seed/Constitution.md"; echo "# c" > "$UC/seed/CLAUDE.md"
	( cd "$UC" && git init -q -b main seed && "${G[@]}" -C seed add -A && "${G[@]}" -C seed commit -qm c1 && git clone -q --bare seed remote.git \
	    && git init -q -b main proj && "${G[@]}" -C proj commit -q --allow-empty -m i && "${G[@]}" -C proj submodule add -q "$UC/remote.git" submodules/constitution \
	    && "${G[@]}" -C proj commit -qm sub && "${G[@]}" -C seed commit -q --allow-empty -m c2 && git -C seed push -q ../remote.git HEAD:main ) >/dev/null 2>&1
	before="$(snap "$UC/home")"
	out="$( ( cd "$UC/proj/submodules/constitution" && env -i HOME="$UC/home" PATH="$PATH_ABSENT" GIT_CONFIG_GLOBAL=/dev/null TERM=dumb bash scripts/update_constitution.sh --project-root "$UC/proj" 2>&1 ); echo "RC=$?" )"
	[ "$(rc_of "$out")" = 1 ] && named "$out" && has_six "$out" && ok "$1: update_constitution.sh absent -> exit 1, hook stopped on the dependency, six install lines" || no "$1: update_constitution.sh absent rc=$(rc_of "$out") $(printf '%s' "$out" | tail -3)"
	[ "$(git -C "$UC/proj" status --porcelain)" = "M  submodules/constitution" ] && ok "$1: update_constitution.sh kept the update: only the gitlink is staged, nothing else written" || no "$1: update_constitution.sh project state: $(git -C "$UC/proj" status --porcelain | head -3)"
	[ "$before" = "$(snap "$UC/home")" ] && ok "$1: update_constitution.sh stop: HOME unchanged (the hook wrote nothing)" || no "$1: update_constitution.sh stop wrote into HOME"

	# ── 12. the host's REAL pdftotext (honest SKIP when the host has none) ──
	if [ -n "$REALPT" ]; then
		mkdir -p "$TMP/$1_real"; ln -sf "$REALPT" "$TMP/$1_real/pdftotext"
		( PATH="$TMP/$1_real:$PATH_ABSENT"; . "$D/const/scripts/lib/setup_dependencies.sh"; sd_require_pdftotext >/dev/null 2>&1; echo "$?" ) | grep -qx 0 \
			&& ok "$1: the host's real pdftotext ($REALPT) is accepted by the content probe" || no "$1: the host's real pdftotext was REFUSED by the probe"
		out="$( ( cd "$L/proj" && env -u CONSTITUTION_RULES_SWEEP PATH="$TMP/$1_real:$PATH_ABSENT" HOME="$HT" bash "$L/scripts/post_update_hook.sh" 2>&1 ); echo "RC=$?" )"
		named "$out" && no "$1: lone-copy hook stopped with the real tool" || ok "$1: lone-copy hook, real pdftotext -> no dependency stop"
		out="$( ( env -u CONSTITUTION_RULES_SWEEP PATH="$TMP/$1_real:$PATH_ABSENT" HOME="$TMP/$1_boot/home" bash "$ROOT/scripts/setup.sh" --bootstrap --dry-run "${BARGS[@]}" 2>&1 ); echo "RC=$?" )"
		named "$out" && no "$1: bootstrap stopped with the real tool" || ok "$1: bootstrap, real pdftotext -> no dependency stop"
	else skip "$1: this host has no pdftotext, so the real-tool case did not run"; fi
}

if [ "$MODE" != "--mutants" ]; then
	run_suite base
	echo "RESULT: pass=$pass fail=$fail"; [ "$fail" -eq 0 ]; exit $?
fi

# ── mutants: each is applied to a COPY of the files the suite uses; the suite MUST fail on it ──
# The copy holds only scripts the suite runs (not the 69 MB scripts tree) and is removed right after its run.
survivors=0; killed=0
run_mutant() { # run_mutant <name> <file-rel[ file-rel...]> <python statements editing the string s> (the SAME edit is applied to every listed file)
	local name="$1" files="$2" code="$3" M="$TMP/mut_$1" out rc f
	# MUT_ONLY (optional regex): run only the mutants whose name matches, for a quick re-check of a few
	if [ -n "${MUT_ONLY:-}" ] && ! printf '%s' "$name" | grep -Eq "$MUT_ONLY"; then return 0; fi
	mkdir -p "$M/scripts" "$M/tests/deps"
	cp "$ROOT"/scripts/post_update_hook.sh "$ROOT"/scripts/setup.sh "$ROOT"/scripts/install.sh "$ROOT"/scripts/update.sh "$ROOT"/scripts/install_constitution.sh "$ROOT"/scripts/update_constitution.sh "$M/scripts/"
	cp -a "$ROOT/scripts/lib" "$M/scripts/lib"; cp -a "$ROOT/scripts/hooks" "$M/scripts/hooks"; cp "$0" "$M/tests/deps/t.sh"
	rc=0
	for f in $files; do
		python3 - "$M/$f" "$code" <<'PY' || rc=1
import sys
p, code = sys.argv[1], sys.argv[2]
s = open(p).read(); o = s
exec(code)
open(p, "w").write(s)
sys.exit(0 if s != o else 3)
PY
	done
	if [ "$rc" -ne 0 ]; then echo "  MUTANT $name: did not apply"; survivors=$((survivors+1)); safe_rm_rf "${M:?}"; return; fi
	out="$(SD_PROBE_TIMEOUT=2 bash "$M/tests/deps/t.sh" 2>&1)"; rc=$?
	if [ "$rc" -ne 0 ]; then killed=$((killed+1)); echo "  KILLED   $name ($(printf '%s' "$out" | grep -c '  FAIL') failing assertions; first: $(printf '%s' "$out" | grep -m1 '  FAIL' | cut -c1-110))"
	else survivors=$((survivors+1)); echo "  SURVIVED $name"; fi
	safe_rm_rf "${M:?}"
}
LIB=scripts/lib/setup_dependencies.sh; HK=scripts/post_update_hook.sh; ST=scripts/setup.sh; IC=scripts/install_constitution.sh
ALL4="$LIB $HK $ST $IC"
# --- the probe, mutated IDENTICALLY in all four copies (so the byte-identity test cannot be what kills it) ---
run_mutant P1-no-content-check     "$ALL4" 's=s.replace("if [ \"$rc\" = 0 ]; then grep -qF -- \"$tok\" \"$o\" 2>/dev/null || rc=1; fi",":")'
run_mutant P2-nonzero-exit-ok      "$ALL4" 's=s.replace("if [ \"$rc\" = 0 ]; then grep -qF","rc=0; if [ \"$rc\" = 0 ]; then grep -qF")'
run_mutant P3-fixed-token          "$ALL4" 's=s.replace("tok=\"HLX${RANDOM}${RANDOM}${RANDOM}X$$\"","tok=\"HLX1234567\"")'
run_mutant P4-no-time-bound        "$ALL4" 's=s.replace("{ \"$tm\" -k 1 \"$t\" \"$pt\" -q","{ \"$pt\" -q")'
run_mutant P5-temp-dir-leaked      "$ALL4" 's=s.replace("rm -f -- \"${pdf:?}\" \"${o:?}\" 2>/dev/null; rmdir -- \"${tmp:?}\" 2>/dev/null",":")'
run_mutant P6-stderr-counts        "$ALL4" 's=s.replace("- >\"$o\" 2>/dev/null </dev/null; } 2>/dev/null || rc=$?","- >\"$o\" 2>&1 </dev/null; } 2>/dev/null || rc=$?")'
run_mutant P7-inverted-file-check  "$ALL4" 's=s.replace("{ [ -n \"$pt\" ] && [ -f \"$pt\" ] && [ -x \"$pt\" ]; } || return 1","{ [ -n \"$pt\" ] && [ -f \"$pt\" ] && [ -x \"$pt\" ]; } && return 1")'
run_mutant P8-presence-only        "$ALL4" 's=s.replace("sd_pdftotext_usable() {","sd_pdftotext_usable() { type -P pdftotext >/dev/null 2>&1; return $?; }\nsd_pdftotext_usable_orig() {",1)'
run_mutant P9-timeout-kills-nothing "$ALL4" 's=s.replace("\"$tm\" -k 1 \"$t\"","\"$tm\" -k 1 600")'
# --- review round 3 (R3-A, R3-B, R3-D, R3-F): reviewer mutants adopted, each applied identically to the four copies where it is in the probe ---
run_mutant R3-09-setup-1b-presence-only $ST 's=s.replace("if ! sd_require_pdftotext; then","if ! { sd_have_tool pdftotext || sd_require_pdftotext; }; then")'
run_mutant R3-01-fallback-no-kill  "$ALL4" 's=s.replace("if [ \"$pid\" -gt 1 ]; then kill -9 -- \"-$pid\" 2>/dev/null || kill -9 \"$pid\" 2>/dev/null; fi",":")'
run_mutant R3-02-fallback-success-without-tool "$ALL4" 's=s.replace("\"$pt\" -q \"$pdf\" - >\"$o\" 2>/dev/null </dev/null & pid=$!","printf \"%s\\n\" \"$tok\" >\"$o\" & pid=$!")'
run_mutant R3-14-fallback-status-ignored "$ALL4" 's=s.replace("wait \"$pid\"; w=$?; exit \"$w\" )","wait \"$pid\"; exit 0 )")'
run_mutant R3-15-fallback-kills-child-only "$ALL4" 's=s.replace("kill -9 -- \"-$pid\" 2>/dev/null || kill -9 \"$pid\" 2>/dev/null","kill -9 \"$pid\" 2>/dev/null")'  # killpg-gate:allow mutant text only: the python replace edits a COPY of the setup script and runs it under run_mutant; the original line carries the 'pid > 1' guard
run_mutant R3-16-fallback-no-set-m  "$ALL4" 's=s.replace("( set -m; \"$pt\"","( \"$pt\"")'
run_mutant R3-03-mktemp-fail-open  "$ALL4" 's=s.replace("|| { SD_PROBE_WHY=\"cannot create a temporary directory under \x27${TMPDIR:-/tmp}\x27 (TMPDIR missing or not writable)\"; return 2; }","|| return 0")'
run_mutant R3-17-timeout-not-validated "$ALL4" 's=s.replace("if [ -z \"$lim\" ] || [ \"$lim\" -lt 1 ] 2>/dev/null; then","if false; then")'
run_mutant R3-05-constant-token    "$ALL4" 's=s.replace("tok=\"HLX${RANDOM}${RANDOM}${RANDOM}X$$\"","tok=\"HLXFIXEDX1\"")'
run_mutant R3-06-no-kill-grace     "$ALL4" 's=s.replace("\"$tm\" -k 1 \"$t\"","\"$tm\" \"$t\"")'
run_mutant R3-12-message-drops-extraction "$ALL4" 's=s.replace(", or it did not extract text from a test PDF","")'
# --- one copy only (the byte-identity test and/or the behaviour test must kill it) ---
run_mutant D1-hook-copy-drifts     $HK  's=s.replace("tok=\"HLX${RANDOM}${RANDOM}${RANDOM}X$$\"","tok=\"HLX${RANDOM}${RANDOM}${RANDOM}Y$$\"")'
run_mutant D2-installer-copy-drifts $IC 's=s.replace("local pt tmp tok body pdf o rc=0","local pt tmp tok body pdf o rc=0 zz=1")'
# --- the library, the hook, setup.sh ---
run_mutant M1-lib-always-ok        $LIB 's=s.replace("if sd_pdftotext_usable; then return 0; fi","return 0")'
run_mutant M2-lib-wrong-rc         $LIB 's=s.replace("    return 3\n}","    return 1\n}")'
run_mutant M3-hook-no-preflight    $HK  's=s.replace("    require_setup_dependencies || {","    : || {")'
run_mutant M4-hook-error-ignored   $HK  'import re; s=re.sub(r"require_setup_dependencies \|\| \{ error \"setup dependency missing[^}]*exit 1; \}","require_setup_dependencies || true",s)'
run_mutant M5-hook-partial-modes-required $HK 's=s.replace("rules-only|off) return 0 ;; esac","NEVER) return 0 ;; esac")'
run_mutant M6-lib-no-package-name  $LIB 's=s.replace("poppler-utils","the-package")'
run_mutant M7-setup-no-preflight   $ST  's=s.replace("else error \"setup dependency missing: nothing was written.\"; exit 1; fi","else :; fi")'
run_mutant M9-lib-blames-pandoc    $LIB 's=s.replace("did not extract text from a test PDF.\"","did not extract text from a test PDF (also pandoc).\"")'
run_mutant R01-setup-partial-modes-required $ST 's=s.replace("case \"${CONSTITUTION_RULES_SWEEP:-full}\" in\n  rules-only|off) ;;\n  *)\n    # shellcheck source=lib/setup_dependencies.sh","case \"${CONSTITUTION_RULES_SWEEP:-full}\" in\n  NEVER) ;;\n  *)\n    # shellcheck source=lib/setup_dependencies.sh")'
run_mutant R02-hook-lonecopy-passes $HK 's=s.replace("        } >&2\n        return 3\n","        } >&2\n        return 0\n")'
run_mutant R03-hook-preflight-after-banner $HK 's=s.replace("    require_setup_dependencies || { error \"setup dependency missing — the post-update hook stopped before any step ran\"; exit 1; }\n    echo \"\"\n","    echo \"\"\n    echo \"STEP 1 before the stop\"\n    require_setup_dependencies || { error \"setup dependency missing — the post-update hook stopped before any step ran\"; exit 1; }\n",1)'
run_mutant R04-lib-drops-fedora    $LIB 's="".join(l for l in s.splitlines(True) if "Fedora / RHEL" not in l)'
run_mutant R05-lib-drops-opensuse-alpine $LIB 's="".join(l for l in s.splitlines(True) if "openSUSE" not in l and "Alpine" not in l)'
run_mutant R06-lib-message-to-stdout $LIB 's=s.replace("    } >&2\n    return 3","    }\n    return 3")'
run_mutant R10-setup-checkonly-exempt $ST 's=s.replace("if [ \"$CHECK_ONLY\" -eq 1 ]; then SETUP_DEP_MISSING=1","if [ \"$CHECK_ONLY\" -eq 1 ]; then SETUP_DEP_MISSING=0")'
run_mutant R11-hook-OFF-exempt     $HK  's=s.replace("rules-only|off) return 0 ;; esac","rules-only|off|OFF|none) return 0 ;; esac")'
run_mutant R14-lib-wrong-debian-pkg $LIB 's=s.replace("sudo apt-get install poppler-utils","sudo apt-get install poppler")'
run_mutant R15-lib-wrong-macos-formula $LIB 's=s.replace("brew install poppler","brew install poppler-utils")'
run_mutant B1-bootstrap-no-preflight $ST 's=s.replace("    rules-only|off) ;;\n    *)\n      if ! sd_pdftotext_usable; then","    *) ;;\n    NEVER)\n      if ! sd_pdftotext_usable; then")'
run_mutant B2-bootstrap-exit-0     $ST  's=s.replace("        hs_err \"  macOS (Homebrew): brew install poppler\"\n        return 1","        hs_err \"  macOS (Homebrew): brew install poppler\"\n        return 0")'
run_mutant B3-bootstrap-after-write $ST 's=s.replace("  case \"${CONSTITUTION_RULES_SWEEP:-full}\" in\n    rules-only|off) ;;\n    *)\n      if ! sd_pdftotext_usable; then","  [ \"$HS_DRY\" = 1 ] || { : > \"${DIR:-$PWD}/.gitmodules\"; }\n  case \"${CONSTITUTION_RULES_SWEEP:-full}\" in\n    rules-only|off) ;;\n    *)\n      if ! sd_pdftotext_usable; then")'
run_mutant B4-bootstrap-OFF-exempt $ST  's=s.replace("    rules-only|off) ;;\n    *)\n      if ! sd_pdftotext_usable; then","    rules-only|off|OFF|none|garbage) ;;\n    *)\n      if ! sd_pdftotext_usable; then")'
run_mutant R16-hook-lone-msg-stdout $HK 's=s.replace("        } >&2\n        return 3\n","        }\n        return 3\n")'
run_mutant R17-lib-no-nothing-written $LIB 's=s.replace("nothing was written.","all done.")'
run_mutant R18-hook-writes-home-first $HK 's=s.replace("require_setup_dependencies() {\n","require_setup_dependencies() {\n    mkdir -p \"$HOME/.sdprobe_w\" && : > \"$HOME/.sdprobe_w/f\"\n",1)'
run_mutant R19-hook-exit-0-on-stop $HK  's=s.replace("stopped before any step ran\"; exit 1; }","stopped before any step ran\"; exit 0; }")'
run_mutant R20-setup-hookmode-exit-0 $ST 's=s.replace("else error \"setup dependency missing: nothing was written.\"; exit 1; fi","else error \"setup dependency missing: nothing was written.\"; exit 0; fi")'
# --- install_constitution.sh ---
run_mutant I1-installer-no-preflight $IC 's=s.replace("  hi_require_pdftotext || exit 3 ","  : ")'
run_mutant I2-installer-exit-0     $IC  's=s.replace("  hi_require_pdftotext || exit 3 ","  hi_require_pdftotext || exit 0 ")'
run_mutant I3-installer-dryrun-exempt $IC 's=s.replace("hi_require_pdftotext() {\n","hi_require_pdftotext() {\n  [ \"${O_DRY:-0}\" = 1 ] && return 0\n",1)'
run_mutant I4-installer-OFF-exempt $IC  's=s.replace("  case \"${CONSTITUTION_RULES_SWEEP:-full}\" in rules-only|off) return 0 ;; esac\n  sd_pdftotext_usable","  case \"${CONSTITUTION_RULES_SWEEP:-full}\" in rules-only|off|OFF|none|garbage) return 0 ;; esac\n  sd_pdftotext_usable")'
run_mutant I5-installer-msg-false-claim $IC 's=s.replace("Nothing was changed.","Nothing was written to your home.")' 
# --- update.sh / update_constitution.sh ---
run_mutant U1-update-hook-skipped  scripts/update.sh 's=s.replace("bash \"$cdir/scripts/post_update_hook.sh\" ${hargs[@]+\"${hargs[@]}\"}",":")'
run_mutant U2-updconst-hook-skipped scripts/update_constitution.sh 's=s.replace("bash \"$SUB/scripts/post_update_hook.sh\" \\\n      ${hook_args[@]+\"${hook_args[@]}\"}) >&2","true) >&2")'
run_mutant U3-updconst-hook-failure-swallowed scripts/update_constitution.sh 's=s.replace("[ \"$rc\" = 0 ] || exit 1\nexit 0","exit 0")'
echo "MUTANTS: killed=$killed survived=$survivors"
[ "$survivors" -eq 0 ]
