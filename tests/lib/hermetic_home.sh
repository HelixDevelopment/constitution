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
#   3. puts guard stubs for pi, claude, kimi, opencode, npm, npx first on PATH: any call that reaches one
#      exits 97 and is counted in $SB/guardbin.log (a case that wants a stub puts its own stub earlier).
#      --no-path-stubs skips this step for a test whose subject DETECTS platforms by the CLIs on PATH (a
#      guard `claude` would change what is detected); such a test must stop the real CLIs another way
#      (PI_REQUIRED_PACKAGES=off) and its HOME/XDG/npm sandbox still holds;
#   4. REFUSES to continue (exit 2) when HOME equals the passwd home, when HOME, PI_CODING_AGENT_DIR or any
#      XDG variable does not resolve inside the sandbox, or when the resolved ~/.pi is not inside the sandbox.
#
# hh_guard_calls prints how many guard-stub calls happened; a test asserts it is 0 at the end.
# Safe to source twice. No network, never writes outside the sandbox it is handed.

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
            "$sb"|"$sb"/*) : ;;
            *) printf 'hermetic_home: REFUSING: %s=[%s] resolves outside the sandbox [%s]\n' "$v" "$val" "$sb" >&2; exit 2 ;;
        esac
    done
    # ~/.pi must resolve inside the sandbox. (A sandbox may itself live under the account home, as a
    # scratch dir under ~/.cache does, so "under the account home" is not the test: inside-the-sandbox is.)
    r=$(hh_resolve "$HOME/.pi")
    case "$r" in
        "$sb"/*) : ;;
        *) printf 'hermetic_home: REFUSING: ~/.pi resolves to [%s], outside the sandbox [%s] (account home [%s])\n' "$r" "$sb" "$phome" >&2; exit 2 ;;
    esac
}

hh_init() {
    HH_SB=$1
    local want_stubs=1
    [ "${2:-}" = --no-path-stubs ] && want_stubs=0
    [ -n "$HH_SB" ] && [ -d "$HH_SB" ] || { printf 'hermetic_home: hh_init needs an existing sandbox directory\n' >&2; exit 2; }
    HH_SB=$(hh_resolve "$HH_SB")
    HH_PASSWD_HOME=$(getent passwd "$(id -u)" 2>/dev/null | cut -d: -f6)
    [ -n "$HH_PASSWD_HOME" ] || HH_PASSWD_HOME=${HOME:-/nonexistent-account-home}
    local v
    while IFS= read -r v; do unset "$v"; done < <(compgen -e | grep -i '^npm_config_')
    mkdir -p "$HH_SB/callerhome" "$HH_SB/hh_xdg/config" "$HH_SB/hh_xdg/data" "$HH_SB/hh_xdg/cache" \
             "$HH_SB/hh_xdg/state" "$HH_SB/hh_npm" "$HH_SB/guardbin"
    export HOME="$HH_SB/callerhome"
    unset PI_CODING_AGENT_DIR CLAUDE_CONFIG_DIR OPENCODE_CONFIG OPENCODE_CONFIG_DIR CODEX_HOME GEMINI_CLI_HOME
    export XDG_CONFIG_HOME="$HH_SB/hh_xdg/config" XDG_DATA_HOME="$HH_SB/hh_xdg/data" \
           XDG_CACHE_HOME="$HH_SB/hh_xdg/cache" XDG_STATE_HOME="$HH_SB/hh_xdg/state"
    export npm_config_cache="$HH_SB/hh_npm/cache" npm_config_userconfig="$HH_SB/hh_npm/npmrc" \
           npm_config_globalconfig="$HH_SB/hh_npm/globalrc" npm_config_prefix="$HH_SB/hh_npm/prefix"
    : > "$HH_SB/guardbin.log"
    local t
    if [ "$want_stubs" -eq 1 ]; then
        for t in pi claude kimi opencode npm npx; do
            printf '#!/bin/sh\nprintf "%%s %%s\\n" "%s" "$*" >> "%s/guardbin.log"\nexit 97\n' "$t" "$HH_SB" > "$HH_SB/guardbin/$t"
            chmod +x "$HH_SB/guardbin/$t"
        done
        export PATH="$HH_SB/guardbin:$PATH"
    fi
    hh_assert_sandboxed
}

# hh_release — call at the START of the test's cleanup. safe_rm_rf refuses to delete a directory that is an
# ancestor of $HOME, and the sandbox is an ancestor of the sandboxed HOME, so without this the sandbox leaks
# (measured in round 4: relink-test.* and helix-install-test.* were left behind). It points HOME at a path that
# does not exist; nothing can be written through it.
hh_release() { export HOME=/nonexistent-hh-released; }

hh_guard_calls() { wc -l < "${HH_SB:?}/guardbin.log" 2>/dev/null | tr -d ' '; }
