#!/usr/bin/env bash
# test_pdftotext_setup_dependency.sh — poppler's pdftotext is a SETUP DEPENDENCY (operator decision 2026-12-18).
# Revision: 2 | Created: 2026-12-18 | Roadmap-Item: CON-PENDING-POPPLER-SETUP-DEP
#
# Proves, through the REAL invocation paths (scripts/post_update_hook.sh, scripts/setup.sh and the shared
# scripts/lib/setup_dependencies.sh), in a hermetic sandbox (fake HOME, throwaway constitution + project):
#   present            -> the hook proceeds past the preflight (STEP 5e is reached)
#   absent (full mode) -> exit non-zero, message names the poppler package per distro and how to install,
#                         STEP 5e never reached, and NOTHING in the sandbox changed (no side effects)
#   absent (rules-only / off, the declared partial / opt-out modes) -> no dependency stop
#   golden-FALSE       -> an unrelated missing tool (pandoc) is never blamed and never stops the run
# Every ENTRY PATH is covered (class inventory, review R1 finding F1): the post-update hook (own scripts/lib and
# lone copy), setup.sh hook mode (default, rules-only, off, --check-only), setup.sh bootstrap (direct, through
# scripts/install.sh, piped on stdin as `curl | bash` does), and scripts/update.sh (which runs the hook).
# Bootstrap/hook/setup absent runs fingerprint the whole sandbox INCLUDING the fake HOME before and after.
# Classification: gate-logic unit test (§11.4.289(C)(2)); the stub `pdftotext` only has to EXIST on PATH.
# Usage: test_pdftotext_setup_dependency.sh [--mutants]   (mutants: each MUST be killed; exit 1 if one survives)
set -u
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
		( cd "$d" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum; find . | LC_ALL=C sort )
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
# gone <text>: the stop is genuinely the dependency stop (not an unrelated early failure)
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
	before="$(snap "$D2" "$HT")"
	out="$(hook "$D2" "$PATH_ABSENT")"; rc="$(rc_of "$out")"
	after="$(snap "$D2" "$HT")"
	[ "${rc:-0}" = 1 ] && ok "$1: hook, pdftotext absent -> exit 1" || no "$1: hook absent exited $rc (want 1)"
	has_six "$out" && named "$out" && ok "$1: hook message names the dependency and carries all six install lines" || no "$1: hook message lacks the dependency/six install lines"
	printf '%s' "$out" | grep -q 'STEP [0-9]\|Post-Update Auto-Propagation' && no "$1: a step or the banner ran before the stop (preflight is not first)" || ok "$1: hook stops before any step or banner (preflight is first)"
	[ "$before" = "$after" ] && ok "$1: hook stop wrote nothing (sandbox + HOME fingerprint unchanged)" || no "$1: the hook stop wrote something"
	printf '%s' "$out" | grep -qi 'pandoc' && no "$1: an unrelated tool (pandoc) was blamed" || ok "$1: golden-FALSE: pandoc missing too, never blamed"
	o2="$( ( cd "$D2/proj" && env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_ABSENT" HOME="$HT" CONST_DIR="$D2/const" PROJECT_ROOT="$D2/proj" bash "$D2/const/scripts/post_update_hook.sh" 2>/dev/null ) )"
	printf '%s' "$o2" | grep -qi 'poppler' && no "$1: the hook error went to stdout" || ok "$1: the hook error goes to stderr, stdout is clean"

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
	before="$(snap "$L" "$HT")"
	out="$( ( cd "$L/proj" && env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_ABSENT" HOME="$HT" bash "$L/scripts/post_update_hook.sh" 2>&1 ); echo "RC=$?" )"
	after="$(snap "$L" "$HT")"
	[ "$(rc_of "$out")" = 1 ] && has_six "$out" && named "$out" && ok "$1: lone-copy hook, absent -> exit 1, dependency named, six install lines" || no "$1: lone-copy absent: rc=$(rc_of "$out") $(printf '%s' "$out" | tail -2)"
	printf '%s' "$out" | grep -q 'stopped before any step ran' && ! printf '%s' "$out" | grep -q 'STEP [0-9]\|Post-Update Auto-Propagation' && ok "$1: lone-copy hook stopped before any step (it did not continue past the message)" || no "$1: lone-copy hook continued past the missing dependency"
	[ "$before" = "$after" ] && ok "$1: lone-copy stop wrote nothing" || no "$1: lone-copy stop wrote something"
	out="$( ( cd "$L/proj" && env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_PRESENT" HOME="$HT" bash "$L/scripts/post_update_hook.sh" 2>&1 ); echo "RC=$?" )"
	named "$out" && no "$1: lone-copy hook stopped although pdftotext is present" || ok "$1: lone-copy hook, present -> no dependency stop"

	# ── 4. setup.sh hook mode ─────────────────────────────────────────────────
	build "$TMP/$1_set" 2>/dev/null; D3="$TMP/$1_set"
	before="$(snap "$D3" "$HT")"
	out="$(setup "$D3" "$PATH_ABSENT" --)"; rc="$(rc_of "$out")"; after="$(snap "$D3" "$HT")"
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
	printf '%s' "$e2" | grep -qi 'poppler' && no "$1: the bootstrap error went to stdout" || ok "$1: bootstrap error goes to stderr"
	# through scripts/install.sh (forwarder) and piped on stdin (curl | bash -s --)
	out="$( ( env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_ABSENT" HOME="$TMP/$1_boot/home" bash "$ROOT/scripts/install.sh" "${BARGS[@]}" 2>&1 ); echo "RC=$?" )"
	[ "$(rc_of "$out")" = 1 ] && named "$out" && ok "$1: scripts/install.sh absent -> exit 1 (same stop)" || no "$1: install.sh absent: rc=$(rc_of "$out") $(printf '%s' "$out" | tail -2)"
	out="$( ( cat "$ROOT/scripts/setup.sh" | env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_ABSENT" HOME="$TMP/$1_boot/home" bash -s -- "${BARGS[@]}" 2>&1 ); echo "RC=$?" )"
	[ "$(rc_of "$out")" = 1 ] && named "$out" && ok "$1: setup.sh piped on stdin (curl|bash -s --) absent -> exit 1" || no "$1: piped setup.sh absent: rc=$(rc_of "$out") $(printf '%s' "$out" | tail -2)"
	out="$( ( cat "$ROOT/scripts/install.sh" | env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_ABSENT" HOME="$TMP/$1_boot/home" HELIX_SETUP_BASE_URL="file://$ROOT/scripts" bash -s -- "${BARGS[@]}" 2>&1 ); echo "RC=$?" )"
	[ "$(rc_of "$out")" = 1 ] && named "$out" && ok "$1: install.sh piped on stdin (curl|bash, setup.sh downloaded) absent -> exit 1" || no "$1: piped install.sh absent: rc=$(rc_of "$out") $(printf '%s' "$out" | tail -2)"
	[ "$before" = "$(snap "$TMP/$1_boot")" ] && ok "$1: none of the bootstrap entry paths wrote anything" || no "$1: a bootstrap entry path wrote something"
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
	    && git clone -q --bare seed remote.git && git clone -q remote.git work \
	    && git -C seed commit -q --allow-empty -m c2 -c user.email=t@example.invalid 2>/dev/null; true )
	( cd "$U/seed" && git -c user.email=t@example.invalid -c user.name=t commit -q --allow-empty -m c2 && git push -q "$U/remote.git" HEAD:main ) 2>/dev/null
	out="$( ( cd "$U/work" && env -u CONSTITUTION_RULES_SWEEP PATH="$PATH_ABSENT" HOME="$HT" GIT_CONFIG_GLOBAL=/dev/null UPDATE_STATE_DIR="$U/state" CONSTITUTION_JEV_HOOK=off bash "$ROOT/scripts/update.sh" --root "$U/work" --no-color 2>&1 </dev/null ); echo "RC=$?" )"
	if printf '%s' "$out" | grep -q 'running scripts/post_update_hook.sh'; then
		printf '%s' "$out" | grep -q 'post_update_hook.sh exited 1' && named "$out" && has_six "$out" && ok "$1: update.sh ran the hook; the hook stopped on the missing dependency (warning, six install lines)" || no "$1: update.sh/hook absent: $(printf '%s' "$out" | tail -4)"
		[ "$(rc_of "$out")" = 0 ] && ok "$1: update.sh keeps the update and exits 0 (the stop is a warning)" || no "$1: update.sh rc=$(rc_of "$out")"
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
	printf '#!/bin/sh\nexit 0\n' > "$X/good/pdftotext"; chmod +x "$X/good/pdftotext"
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
}

if [ "$MODE" != "--mutants" ]; then
	run_suite base
	echo "RESULT: pass=$pass fail=$fail"; [ "$fail" -eq 0 ]; exit $?
fi

# ── mutants: each is applied to a COPY of the files the suite uses; the suite MUST fail on it ──
# The copy holds only scripts the suite runs (not the 69 MB scripts tree) and is removed right after its run.
survivors=0; killed=0
run_mutant() { # run_mutant <name> <file-rel> <python statements editing the string s>
	local name="$1" f="$2" code="$3" M="$TMP/mut_$1" out rc
	# MUT_ONLY (optional regex): run only the mutants whose name matches, for a quick re-check of a few
	if [ -n "${MUT_ONLY:-}" ] && ! printf '%s' "$name" | grep -Eq "$MUT_ONLY"; then return 0; fi
	mkdir -p "$M/scripts" "$M/tests/deps"
	cp "$ROOT"/scripts/post_update_hook.sh "$ROOT"/scripts/setup.sh "$ROOT"/scripts/install.sh "$ROOT"/scripts/update.sh "$M/scripts/"
	cp -a "$ROOT/scripts/lib" "$M/scripts/lib"; cp -a "$ROOT/scripts/hooks" "$M/scripts/hooks"; cp "$0" "$M/tests/deps/t.sh"
	python3 - "$M/$f" "$code" <<'PY'
import sys
p, code = sys.argv[1], sys.argv[2]
s = open(p).read(); o = s
exec(code)
open(p, "w").write(s)
sys.exit(0 if s != o else 3)
PY
	if [ "$?" -ne 0 ]; then echo "  MUTANT $name: did not apply"; survivors=$((survivors+1)); safe_rm_rf "${M:?}"; return; fi
	out="$(bash "$M/tests/deps/t.sh" 2>&1)"; rc=$?
	if [ "$rc" -ne 0 ]; then killed=$((killed+1)); echo "  KILLED   $name ($(printf '%s' "$out" | grep -c '  FAIL') failing assertions)"
	else survivors=$((survivors+1)); echo "  SURVIVED $name"; fi
	safe_rm_rf "${M:?}"
}
LIB=scripts/lib/setup_dependencies.sh; HK=scripts/post_update_hook.sh; ST=scripts/setup.sh
run_mutant M1-lib-always-ok        $LIB 's=s.replace("if sd_runs pdftotext; then return 0; fi","return 0")'
run_mutant M2-lib-wrong-rc         $LIB 's=s.replace("    return 3\n}","    return 1\n}")'
run_mutant M3-hook-no-preflight    $HK  's=s.replace("    require_setup_dependencies || {","    : || {")'
run_mutant M4-hook-error-ignored   $HK  'import re; s=re.sub(r"require_setup_dependencies \|\| \{ error \"setup dependency missing[^}]*exit 1; \}","require_setup_dependencies || true",s)'
run_mutant M5-hook-partial-modes-required $HK 's=s.replace("rules-only|off) return 0 ;; esac","NEVER) return 0 ;; esac")'
run_mutant M6-lib-no-package-name  $LIB 's=s.replace("poppler-utils","the-package")'
run_mutant M7-setup-no-preflight   $ST  's=s.replace("else error \"setup dependency missing: nothing was written.\"; exit 1; fi","else :; fi")'
run_mutant M8-lib-inverted-probe   $LIB 's=s.replace("[ -n \"$p\" ] && [ -f \"$p\" ] && [ -x \"$p\" ]","! { [ -n \"$p\" ] && [ -f \"$p\" ] && [ -x \"$p\" ]; }")'
run_mutant M9-lib-blames-pandoc    $LIB 's=s.replace("was not found on PATH.\"","was not found on PATH (also pandoc).\"")'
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
run_mutant B1-bootstrap-no-preflight $ST 's=s.replace("    rules-only|off) ;;\n    *)\n      local hs_pt hs_prc=0","    *) ;;\n    NEVER)\n      local hs_pt hs_prc=0")'
run_mutant B2-bootstrap-exit-0     $ST  's=s.replace("        hs_err \"  macOS (Homebrew): brew install poppler\"\n        return 1","        hs_err \"  macOS (Homebrew): brew install poppler\"\n        return 0")'
run_mutant B3-bootstrap-after-write $ST 's=s.replace("  case \"${CONSTITUTION_RULES_SWEEP:-full}\" in\n    rules-only|off) ;;\n    *)\n      local hs_pt","  [ \"$HS_DRY\" = 1 ] || { : > \"${DIR:-$PWD}/.gitmodules\"; }\n  case \"${CONSTITUTION_RULES_SWEEP:-full}\" in\n    rules-only|off) ;;\n    *)\n      local hs_pt")'
run_mutant F6-probe-presence-only  $LIB 's=s.replace("    p=\"$(type -P -- \"${1:-}\" 2>/dev/null)\" || return 1\n    [ -n \"$p\" ] && [ -f \"$p\" ] && [ -x \"$p\" ]","    command -v \"${1:-}\" >/dev/null 2>&1")'
run_mutant F6-shim-127-accepted    $LIB 's=s.replace("[ \"$rc\" -ne 126 ] && [ \"$rc\" -ne 127 ]","true")'
run_mutant U1-update-hook-skipped  scripts/update.sh 's=s.replace("bash \"$cdir/scripts/post_update_hook.sh\" ${hargs[@]+\"${hargs[@]}\"}",":")'
echo "MUTANTS: killed=$killed survived=$survivors"
[ "$survivors" -eq 0 ]
