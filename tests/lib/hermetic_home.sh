#!/usr/bin/env bash
# tests/lib/hermetic_home.sh — the ONE shared sandbox for every test that can reach a CLI which owns a
# per-user config location (pi, claude, kimi, opencode, npm). SOURCE it, then call:
#
#     hh_init <sandbox-dir> [--no-path-stubs]
#
# Why (§11.4.276(E)(1), class "a test or harness touches the caller's real HOME"): this class recurred in
# four review rounds, each time one more test that ran a real engine with the caller's HOME or
# PI_CODING_AGENT_DIR and wrote the caller's ~/.pi/agent/settings.json the moment the guarantee under test
# regressed. A test that checks "the engine pins HOME" must not itself depend on that pin to be safe, so the
# sandbox is established here, before any case runs, independently of the code under test.
#
# hh_init does, in this order:
#   1. records the account's own home from the passwd database (never from $HOME) in HH_PASSWD_HOME;
#   2. gives the test its own HOME ($SB/callerhome), its own agent dir and XDG tree, and an npm
#      config/cache that live under the sandbox (every npm_config_* of the caller is unset first);
#   3. puts guard stubs for the full CLI set (HH_GUARDED_CLIS) first on PATH: any call that reaches one
#      exits 97 and is counted in $SB/guardbin.log (a case that wants a stub puts its own stub earlier).
#      --no-path-stubs skips this step for a test whose subject DETECTS platforms by the CLIs on PATH (a
#      guard `claude` would change what is detected); such a test must stop the real CLIs another way
#      (PI_REQUIRED_PACKAGES=off) and its HOME/XDG/npm sandbox still holds;
#   4. REFUSES to continue (exit 2) when HOME equals the passwd home, when HOME, PI_CODING_AGENT_DIR or any
#      XDG variable does not resolve inside the sandbox, or when the resolved ~/.pi is not inside the sandbox;
#   5. (round 7, F-S1-1/-5) the proof is INHERITED STATE, not a variable check that an escape can dodge:
#      - hh_init REFUSES unless it runs in the TOP-LEVEL shell (BASHPID = $$): a subshell, command substitution,
#        pipeline or background hh_init would leave the test body with the caller's real HOME;
#      - the account home comes from the passwd database (getent, then python pwd) and NEVER from $HOME; when neither
#        answers, hh_init refuses (exit 2);
#      - after hh_init a DEBUG trap (set -T, inherited by subshells and command substitutions) stops the shell
#        (exit 99) before any command runs with a HOME other than the sandbox one; hh_set_home / hh_release are the
#        only sanctioned changes;
#      - a signature of the account home's config files is taken at hh_init and compared at EVERY exit of the test (the
#        `trap` builtin is shadowed so a test's own EXIT trap still runs the check): a changed signature exits 99.
#        This is the filesystem RESULT proof: a write that bypassed every variable check is still caught.
#
# hh_guard_calls prints how many guard-stub calls happened; a test asserts it is 0 at the end.
# Safe to source twice. No network, never writes outside the sandbox it is handed.
# Honest limits: `trap - DEBUG`, `builtin trap`, `env HOME=<real> cmd` and a write through a path saved BEFORE hh_init
# are deliberate acts the DEBUG trap cannot see; the last one is caught after the fact by the exit signature check.

# The full CLI set the guard stubs cover and the config variables the sandbox unsets. ONE list each, used by hh_init
# AND by hh_assert_sandboxed, so narrowing one narrows the check as well (F-R5-2).
HH_GUARDED_CLIS="pi claude kimi opencode codex gemini kilo qwen npm npx"
HH_UNSET_VARS="PI_CODING_AGENT_DIR CLAUDE_CONFIG_DIR OPENCODE_CONFIG OPENCODE_CONFIG_DIR CODEX_HOME GEMINI_CLI_HOME"

hh_resolve() { readlink -m -- "$1" 2>/dev/null || printf '%s' "$1"; }

hh_assert_sandboxed() {
    local sb phome v val r
    # F-R4-7: without hh_init the ${HH_SB:?} below fires inside a command substitution, which only fails the
    # assignment and lets the function carry on; refuse explicitly instead.
    if [ -z "${HH_SB:-}" ] || [ -z "${HH_PASSWD_HOME:-}" ]; then
        printf 'hermetic_home: REFUSING: hh_init was not called (no sandbox is in force)\n' >&2; exit 2
    fi
    sb=$(hh_resolve "${HH_SB:?hh_init not called}")
    phome=$(hh_resolve "${HH_PASSWD_HOME:?}")
    r=$(hh_resolve "${HOME:-}")
    if [ -z "${HOME:-}" ] || [ "$r" = "$phome" ] || [ "$r" = / ]; then
        printf 'hermetic_home: REFUSING: HOME [%s] is the account home or empty\n' "${HOME:-}" >&2; exit 2
    fi
    for v in HOME PI_CODING_AGENT_DIR XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME XDG_STATE_HOME \
             npm_config_cache npm_config_userconfig npm_config_globalconfig npm_config_prefix; do
        val=${!v-}
        [ -n "$val" ] || continue
        r=$(hh_resolve "$val")
        case "$r" in
            "$sb"/?*) : ;;
            *) printf 'hermetic_home: REFUSING: %s=[%s] resolves outside the sandbox [%s]\n' "$v" "$val" "$sb" >&2; exit 2 ;;
        esac
    done
    # F-R5-2/-3: every config variable must be gone, and every guard stub must exist and be first on PATH.
    for v in OPENCODE_CONFIG OPENCODE_CONFIG_DIR CODEX_HOME GEMINI_CLI_HOME CLAUDE_CONFIG_DIR; do
        if [ -n "${!v-}" ]; then printf 'hermetic_home: REFUSING: %s is set [%s]; it must be unset in the sandbox\n' "$v" "${!v}" >&2; exit 2; fi
    done
    if [ "${HH_STUBS:-0}" = 1 ]; then
        for v in $HH_GUARDED_CLIS; do
            [ -x "$sb/guardbin/$v" ] || { printf 'hermetic_home: REFUSING: guard stub %s is missing or not executable\n' "$v" >&2; exit 2; }
        done
        case "$PATH" in "$HH_SB/guardbin:"*) : ;; *) printf 'hermetic_home: REFUSING: guardbin is not first on PATH\n' >&2; exit 2 ;; esac
    fi
    # ~/.pi must resolve inside the sandbox. (A sandbox may itself live under the account home, as a
    # scratch dir under ~/.cache does, so "under the account home" is not the test: inside-the-sandbox is.)
    r=$(hh_resolve "$HOME/.pi")
    case "$r" in
        "$sb"/*) : ;;
        *) printf 'hermetic_home: REFUSING: ~/.pi resolves to [%s], outside the sandbox [%s] (account home [%s])\n' "$r" "$sb" "$phome" >&2; exit 2 ;;
    esac
    HH_ASSERT_DONE=$(( ${HH_ASSERT_DONE:-0} + 1 ))   # the census proof requires this: the probe cannot run before the assertion
}

# hh_account_home — the account's own home from the passwd database, NEVER from $HOME (F-S1-5). getent first, then python's
# pwd module; prints nothing and returns 1 when neither answers, and the caller must refuse.
hh_account_home() {
    local u h
    u=$(id -u 2>/dev/null) || return 1
    case "$u" in ''|*[!0-9]*) return 1 ;; esac
    h=$(getent passwd "$u" 2>/dev/null | cut -d: -f6)
    if [ -z "$h" ] && command -v python3 >/dev/null 2>&1; then
        h=$(python3 -I -c 'import pwd,sys; print(pwd.getpwuid(int(sys.argv[1])).pw_dir)' "$u" 2>/dev/null)
    fi
    case "$h" in /?*) printf '%s' "$h" ;; *) return 1 ;; esac
}

# The config files whose content is the filesystem RESULT proof: a test that touched any of them in the account home
# has reached the real caller. (Content only: directory mtimes change under a live agent session.)
HH_SIG_FILES=".pi/agent/settings.json .pi/agent/models.json .pi/agent/provider-failover.json .claude/settings.json .config/opencode/opencode.json .codex/config.toml .gemini/settings.json .kimi/config.toml .config/kilo/kilo.json .qwen/settings.json .npmrc"
hh_sig() { # <home> -> one line per file: name + sha256 | ABSENT | LINK->target
    local h=$1 f
    for f in $HH_SIG_FILES; do
        if [ -L "$h/$f" ]; then printf '%s LINK->%s\n' "$f" "$(readlink -- "$h/$f" 2>/dev/null)"
        elif [ -f "$h/$f" ]; then printf '%s %s\n' "$f" "$(sha256sum < "$h/$f" 2>/dev/null | cut -c1-64)"
        else printf '%s ABSENT\n' "$f"; fi
    done
}
hh_exit_check() {
    local rc=$?
    [ -n "${HH_SIG0+x}" ] && [ "${BASHPID:-}" = "${HH_TOP:-}" ] || return "$rc"
    local now; now=$(hh_sig "${HH_PASSWD_HOME:?}")
    if [ "$now" != "$HH_SIG0" ]; then
        printf 'hermetic_home: REFUSING: the account home [%s] config files changed while this test ran (it reached the real caller):\n' "$HH_PASSWD_HOME" >&2
        diff <(printf '%s\n' "$HH_SIG0") <(printf '%s\n' "$now") >&2
        exit 99
    fi
    return "$rc"
}
# Shadow the trap builtin: every EXIT trap a test sets afterwards still runs hh_exit_check (a test's own cleanup trap must not
# silence the proof). `builtin trap` is the escape, and an acknowledged limit.
trap() {
    if [ "$#" -ge 2 ] && { [ "${1#-}" = "$1" ] || [ "$1" = - ]; } && case " $* " in *" EXIT "*|*" 0 "*|*" exit "*) true ;; *) false ;; esac; then
        local act=$1; shift
        [ "$act" = - ] && act=:
        builtin trap "$act
hh_exit_check" "$@"
        return
    fi
    builtin trap "$@"
}
# the DEBUG guard: HOME must stay what hh_init (or hh_set_home) made it. Inline (no function) so the trap cannot recurse.
hh_arm_debug() { set -T; builtin trap '[ "$HOME" = "${HH_HOME_NOW-}" ] || { printf "hermetic_home: REFUSING: HOME is [%s] but the sandbox HOME is [%s]: a test escaped the sandbox (use hh_set_home)\n" "$HOME" "${HH_HOME_NOW-}" >&2; exit 99; }' DEBUG; }
hh_set_home() { # <path inside the sandbox>
    local r; r=$(hh_resolve "${1:?hh_set_home needs a path}")
    case "$r" in "${HH_SB:?hh_init not called}"/?*) : ;; *) printf 'hermetic_home: REFUSING: hh_set_home [%s] is outside the sandbox\n' "$1" >&2; exit 2 ;; esac
    builtin trap - DEBUG; HH_HOME_NOW=$1; export HOME=$1; hh_arm_debug
}

hh_init() {
    local sbarg=$1 want_stubs=1
    [ "${2:-}" = --no-path-stubs ] && want_stubs=0
    # F-S1-1: only the top-level shell may call hh_init. In a subshell / $( ) / pipeline / background job the HOME and PATH it sets
    # die with that process and the test body runs with the caller's real HOME.
    if [ "${BASHPID:-x}" != "$$" ]; then
        printf 'hermetic_home: REFUSING: hh_init was called outside the top-level shell (subshell, command substitution, pipeline or background job)\n' >&2
        hh_probe_nontop
        exit 2
    fi
    HH_TOP=$$
    hh_probe_disarm_if_stray
    HH_SB=$sbarg
    [ -n "$HH_SB" ] && [ -d "$HH_SB" ] || { printf 'hermetic_home: hh_init needs an existing sandbox directory\n' >&2; exit 2; }
    HH_SB=$(hh_resolve "$HH_SB")
    HH_PASSWD_HOME=$(hh_account_home) || { printf 'hermetic_home: REFUSING: cannot determine the account home (getent and python pwd both failed); never falling back to $HOME\n' >&2; exit 2; }
    # F-R5-3: never accept the root, the account home, an ancestor of it, or an unwritable directory as the sandbox.
    local ph; ph=$(hh_resolve "$HH_PASSWD_HOME")
    case "$HH_SB" in
        /) printf 'hermetic_home: REFUSING: the sandbox is /\n' >&2; exit 2 ;;
        "$ph") printf 'hermetic_home: REFUSING: the sandbox is the account home [%s]\n' "$ph" >&2; exit 2 ;;
    esac
    case "$ph/" in "$HH_SB"/*) printf 'hermetic_home: REFUSING: the sandbox [%s] is an ancestor of the account home [%s]\n' "$HH_SB" "$ph" >&2; exit 2 ;; esac
    [ -w "$HH_SB" ] && [ -x "$HH_SB" ] || { printf 'hermetic_home: REFUSING: the sandbox [%s] is not writable\n' "$HH_SB" >&2; exit 2; }
    local v
    while IFS= read -r v; do unset "$v"; done < <(compgen -e | grep -i '^npm_config_')
    mkdir -p "$HH_SB/callerhome" "$HH_SB/hh_xdg/config" "$HH_SB/hh_xdg/data" "$HH_SB/hh_xdg/cache" \
             "$HH_SB/hh_xdg/state" "$HH_SB/hh_npm" "$HH_SB/guardbin" \
        || { printf 'hermetic_home: REFUSING: could not create the sandbox tree under [%s]\n' "$HH_SB" >&2; exit 2; }
    export HOME="$HH_SB/callerhome"
    for v in $HH_UNSET_VARS; do unset "$v"; done
    export XDG_CONFIG_HOME="$HH_SB/hh_xdg/config" XDG_DATA_HOME="$HH_SB/hh_xdg/data" \
           XDG_CACHE_HOME="$HH_SB/hh_xdg/cache" XDG_STATE_HOME="$HH_SB/hh_xdg/state"
    export npm_config_cache="$HH_SB/hh_npm/cache" npm_config_userconfig="$HH_SB/hh_npm/npmrc" \
           npm_config_globalconfig="$HH_SB/hh_npm/globalrc" npm_config_prefix="$HH_SB/hh_npm/prefix"
    : > "$HH_SB/guardbin.log" || { printf 'hermetic_home: REFUSING: cannot write the guard log\n' >&2; exit 2; }
    local t
    HH_STUBS=0
    if [ "$want_stubs" -eq 1 ]; then
        HH_STUBS=1
        for t in $HH_GUARDED_CLIS; do
            printf '#!/bin/sh\nprintf "%%s %%s\\n" "%s" "$*" >> "%s/guardbin.log"\nexit 97\n' "$t" "$HH_SB" > "$HH_SB/guardbin/$t"
            chmod +x "$HH_SB/guardbin/$t" || { printf 'hermetic_home: REFUSING: cannot create guard stub %s\n' "$t" >&2; exit 2; }
        done
        export PATH="$HH_SB/guardbin:$PATH"
    fi
    hh_assert_sandboxed
    HH_SIG0=$(hh_sig "$HH_PASSWD_HOME")
    HH_HOME_NOW=$HOME
    # chain hh_exit_check onto any EXIT trap the test set BEFORE hh_init, then guard HOME
    local old oldact=:; old=$(builtin trap -p EXIT)
    if [ -n "$old" ]; then eval "set -- $old"; oldact=${3:-:}; fi
    builtin trap "$oldact
hh_exit_check" EXIT
    hh_arm_debug
    hh_census_probe
}

# ── census run-time proof (tests/lib/hermetic_census.py, class HH) ─────────────────────────────────────────────────────
# The probe is ARMED only when the census launched this very process: HH_CENSUS_PROBE names the proof file and the file
# "$HH_CENSUS_PROBE.arm" holds this shell's pid (the census launcher writes its own pid and execs bash on the test, so the pid
# is the test's top-level shell). A stray HH_CENSUS_PROBE in a caller's environment is therefore inert (F-S1-6): it is
# reported, cleared, and the suite runs normally instead of exiting 0 right after hh_init.
hh_probe_armed() { [ -n "${HH_CENSUS_PROBE:-}" ] && [ -f "$HH_CENSUS_PROBE.arm" ] && [ "$(cat "$HH_CENSUS_PROBE.arm" 2>/dev/null)" = "$$" ]; }
hh_probe_disarm_if_stray() {
    [ -n "${HH_CENSUS_PROBE:-}" ] || return 0
    hh_probe_armed && return 0
    printf 'hermetic_home: NOTE: HH_CENSUS_PROBE is set but was not armed by a census run for this process; ignoring and clearing it\n' >&2
    unset HH_CENSUS_PROBE HH_CENSUS_REQUIRE_STUBS HH_CENSUS_REQUIRE_UNSET
}
# hh_init called from a non-top-level context: when armed the census proof records it (TOP=no); always the TOP-LEVEL shell is
# stopped too (SIGKILL, one pid, validated an integer > 1 and never a group), so the body of the file never runs with the
# caller's real HOME after a subshell / command-substitution / pipeline / background hh_init.
hh_probe_nontop() {
    if hh_probe_armed; then printf 'TOP=no\nPID=%s\nBASHPID=%s\n' "$$" "${BASHPID:-}" > "$HH_CENSUS_PROBE" 2>/dev/null; fi
    case "$$" in ''|*[!0-9]*) return 0 ;; esac
    [ "$$" -gt 1 ] && kill -KILL "$$" 2>/dev/null
    return 0
}
HH_PROBE_RC=87
hh_census_probe() {
    hh_probe_armed || return 0
    local c v p a=missing
    [ "${HH_ASSERT_DONE:-0}" -ge 1 ] && a=ok
    {
        printf 'TOP=yes\nPID=%s\nBASHPID=%s\nHH_SB=%s\nHOME=%s\nSTUBS=%s\nASSERT=%s\nPIDIR=%s\n' "$$" "${BASHPID:-}" "$HH_SB" "$HOME" "${HH_STUBS:-0}" "$a" "$(hh_resolve "$HOME/.pi")"
        for v in PI_CODING_AGENT_DIR XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME XDG_STATE_HOME npm_config_cache npm_config_userconfig npm_config_globalconfig npm_config_prefix; do
            printf 'path:%s=%s\n' "$v" "$(hh_resolve "${!v-}")"
        done
        for c in ${HH_CENSUS_REQUIRE_STUBS:-}; do
            p=$(command -v "$c" 2>/dev/null)
            case "$p" in "$HH_SB/guardbin/$c") printf 'stub:%s=guard\n' "$c" ;; *) printf 'stub:%s=other\n' "$c" ;; esac
        done
        for v in ${HH_CENSUS_REQUIRE_UNSET:-}; do
            if [ -n "${!v-}" ]; then printf 'cfg:%s=set\n' "$v"; else printf 'cfg:%s=unset\n' "$v"; fi
        done
    } > "$HH_CENSUS_PROBE" 2>/dev/null
    exit "$HH_PROBE_RC"
}

# hh_release — call at the START of the test's cleanup. safe_rm_rf refuses to delete a directory that is an
# ancestor of $HOME, and the sandbox is an ancestor of the sandboxed HOME, so without this the sandbox leaks
# (measured in round 4: relink-test.* and helix-install-test.* were left behind). It points HOME at a path that
# does not exist; nothing can be written through it.
hh_release() { builtin trap - DEBUG 2>/dev/null; HH_HOME_NOW=/nonexistent-hh-released; export HOME=/nonexistent-hh-released; hh_arm_debug; }

hh_guard_calls() { wc -l < "${HH_SB:?}/guardbin.log" 2>/dev/null | tr -d ' '; }
