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
#      XDG variable does not resolve inside the sandbox, or when the resolved ~/.pi is not inside the sandbox.
#
# hh_guard_calls prints how many guard-stub calls happened; a test asserts it is 0 at the end.
# Safe to source twice. No network, never writes outside the sandbox it is handed.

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
}

hh_init() {
    HH_SB=$1
    local want_stubs=1
    [ "${2:-}" = --no-path-stubs ] && want_stubs=0
    [ -n "$HH_SB" ] && [ -d "$HH_SB" ] || { printf 'hermetic_home: hh_init needs an existing sandbox directory\n' >&2; exit 2; }
    HH_SB=$(hh_resolve "$HH_SB")
    HH_PASSWD_HOME=$(getent passwd "$(id -u)" 2>/dev/null | cut -d: -f6)
    [ -n "$HH_PASSWD_HOME" ] || HH_PASSWD_HOME=${HOME:-/nonexistent-account-home}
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
    hh_census_probe
}

# hh_census_probe — run-time proof for tests/lib/hermetic_census.py (class HH). Only active when the census sets
# HH_CENSUS_PROBE=<file>: it records what is TRUE right now (the helper's own assertion has just passed), then exits 0 so
# nothing after hh_init in the probed file runs. Facts are resolved here from the environment, independent of the helper's
# own lists: which CLI names the census requires resolve first to a stub inside the sandbox, which variables are gone.
hh_census_probe() {
    [ -n "${HH_CENSUS_PROBE:-}" ] || return 0
    local c v p
    {
        printf 'HH_SB=%s\nHOME=%s\nSTUBS=%s\nASSERT=ok\n' "$HH_SB" "$HOME" "${HH_STUBS:-0}"
        for c in ${HH_CENSUS_REQUIRE_STUBS:-}; do
            p=$(command -v "$c" 2>/dev/null)
            case "$p" in "$HH_SB/guardbin/$c") printf 'stub:%s=guard\n' "$c" ;; *) printf 'stub:%s=other\n' "$c" ;; esac
        done
        for v in ${HH_CENSUS_REQUIRE_UNSET:-}; do
            if [ -n "${!v-}" ]; then printf 'cfg:%s=set\n' "$v"; else printf 'cfg:%s=unset\n' "$v"; fi
        done
    } > "$HH_CENSUS_PROBE" 2>/dev/null
    exit 0
}

# hh_release — call at the START of the test's cleanup. safe_rm_rf refuses to delete a directory that is an
# ancestor of $HOME, and the sandbox is an ancestor of the sandboxed HOME, so without this the sandbox leaks
# (measured in round 4: relink-test.* and helix-install-test.* were left behind). It points HOME at a path that
# does not exist; nothing can be written through it.
hh_release() { export HOME=/nonexistent-hh-released; }

hh_guard_calls() { wc -l < "${HH_SB:?}/guardbin.log" 2>/dev/null | tr -d ' '; }
