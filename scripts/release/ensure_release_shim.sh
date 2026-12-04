#!/usr/bin/env bash
# Purpose:  Give a project its `scripts/release.sh` shim — a symlink to the Constitution's release engine
#           that forwards every argument. Run by the Constitution's install, setup and update entrypoints so
#           that EVERY incorporating project can release itself with one command, from its own root, using
#           the same engine the Constitution uses (§11.4.177 inherit-by-reference — no per-project copy to
#           drift, §11.4.28 decoupling).
#
# Usage:    ensure_release_shim.sh [--check|--force|--quiet] <project-root>
#             --check   verify only; exit 1 when the shim is missing or wrong (no writes)
#             --force   replace a real file or a wrong symlink at the shim path
#             --quiet   only print problems
#
# Inputs:   <project-root> — the project to give the shim to
# Outputs:  one line describing the outcome; exit 0 ok / 1 check failed / 2 usage or environment error
# Side-effects: creates or repoints <project-root>/scripts/release.sh (a symlink; a directory is created
#           only when missing). With --check it writes NOTHING.
# Dependencies: bash, readlink, python3 (relative-path computation only)
# Cross-references: docs/scripts/ensure_release_shim.md, docs/scripts/release_all.md,
#           §11.4.177, §11.4.28, §11.4.29, §11.4.18
set -uo pipefail

MODE="apply"
QUIET=0
ROOT=""
for arg in "$@"; do
    case "$arg" in
        --check) MODE="check" ;;
        --force) MODE="force" ;;
        --quiet) QUIET=1 ;;
        -h|--help) sed -n '2,24p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        -*) printf 'ensure_release_shim: unknown option %s\n' "$arg" >&2; exit 2 ;;
        *)  [ -z "$ROOT" ] && ROOT="$arg" || { printf 'ensure_release_shim: only one project root\n' >&2; exit 2; } ;;
    esac
done
say() { [ "$QUIET" -eq 1 ] || printf '  %s\n' "$*"; }
err() { printf 'ensure_release_shim: %s\n' "$*" >&2; }

[ -n "$ROOT" ] || { err "usage: ensure_release_shim.sh [--check|--force] <project-root>"; exit 2; }
[ -d "$ROOT" ] || { err "project root '$ROOT' is not a directory"; exit 2; }
ROOT="$(cd -P "$ROOT" && pwd)"

# the engine, resolved through our own (possibly symlinked) path
SELF="${BASH_SOURCE[0]}"
_hop=0
while [ -L "$SELF" ]; do
    _hop=$((_hop+1))
    [ "$_hop" -le 40 ] || { printf 'ensure_release_shim: symlink cycle while resolving %s\n' "${BASH_SOURCE[0]}" >&2; exit 2; }
    _d="$(cd -P "$(dirname "$SELF")" && pwd)"; SELF="$(readlink "$SELF")"
    case "$SELF" in /*) ;; *) SELF="$_d/$SELF" ;; esac
done
ENGINE="$(cd -P "$(dirname "$SELF")" && pwd)/release_all.sh"
[ -f "$ENGINE" ] || { err "release engine not found next to this helper ($ENGINE)"; exit 2; }
CONSTITUTION_ROOT="$(cd -P "$(dirname "$ENGINE")/../.." && pwd)"

SHIM="$ROOT/scripts/release.sh"

# Inside the Constitution itself the shim points at its own engine by a plain relative path; inside a
# consumer it must still be RELATIVE (an absolute link breaks when the checkout moves, and a link that
# escapes the repository is surprising), so compute it with python3's os.path.relpath.
desired_target() {
    python3 - "$ENGINE" "$ROOT/scripts" <<'PY'
import os, sys
engine, scripts_dir = sys.argv[1], sys.argv[2]
print(os.path.relpath(engine, scripts_dir))
PY
}

WANT="$(desired_target)" || { err "could not compute the relative link target"; exit 2; }

current_target() { [ -L "$SHIM" ] && readlink "$SHIM"; return 0; }

case "$MODE" in
    check)
        if [ ! -e "$SHIM" ] && [ ! -L "$SHIM" ]; then
            err "missing: $SHIM (a project without it cannot release itself)"; exit 1
        fi
        [ -L "$SHIM" ] || { err "$SHIM exists but is not a symlink to the Constitution's engine"; exit 1; }
        [ -e "$SHIM" ] || { err "$SHIM is a symlink to '$(current_target)', which does not exist (dangling)"; exit 1; }
        [ "$(current_target)" = "$WANT" ] || { err "$SHIM points at '$(current_target)', expected '$WANT'"; exit 1; }
        [ -x "$SHIM" ] && [ -r "$SHIM" ] || { err "$SHIM does not resolve to a readable engine"; exit 1; }
        say "release shim OK: $SHIM -> $WANT"
        exit 0
        ;;
    force)
        if [ -d "$SHIM" ] && [ ! -L "$SHIM" ]; then
            err "$SHIM is a real directory — refusing to replace it (remove it yourself if that is intended)"; exit 2
        fi
        [ -d "$ROOT/scripts" ] || mkdir -p "$ROOT/scripts" || { err "cannot create $ROOT/scripts"; exit 2; }
        ln -sfn "$WANT" "$SHIM" || { err "could not write $SHIM"; exit 2; }
        say "release shim replaced: $SHIM -> $WANT"
        exit 0
        ;;
esac

# apply: idempotent, non-destructive. Never clobbers a real file — that could be a project's own script.
[ -d "$ROOT/scripts" ] || mkdir -p "$ROOT/scripts" || { err "cannot create $ROOT/scripts"; exit 2; }
if [ -L "$SHIM" ]; then
    if [ "$(current_target)" = "$WANT" ]; then say "release shim already correct: $SHIM -> $WANT"; exit 0; fi
    ln -sfn "$WANT" "$SHIM" || { err "could not repoint $SHIM"; exit 2; }
    say "release shim repointed: $SHIM -> $WANT"; exit 0
fi
if [ -e "$SHIM" ]; then
    err "$SHIM already exists and is NOT a symlink — left untouched (use --force if it should be replaced)"
    exit 1
fi
ln -s "$WANT" "$SHIM" || { err "could not create $SHIM"; exit 2; }
say "release shim created: $SHIM -> $WANT"

# prove the shim actually reaches the engine (a broken link is worse than no link: it looks installed)
[ -r "$SHIM" ] && [ -x "$SHIM" ] || { err "$SHIM does not resolve to a readable engine"; exit 1; }
if [ "$CONSTITUTION_ROOT" != "$ROOT" ]; then
    say "consumer project: it releases ITSELF (its own tags, changelog and targets), not the Constitution"
fi
exit 0
