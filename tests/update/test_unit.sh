#!/usr/bin/env bash
# tests/update/test_unit.sh — unit tests of the pure functions of scripts/update.sh (sourced, no repositories).
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; T_NAME=update-unit
. "$HERE/common.inc"
# shellcheck source=../../scripts/update.sh
. "$UPDATE_SH" 2>/dev/null || { nok "cannot source $UPDATE_SH"; finish; exit 1; }
set +e
eq "classify 0/0" UP-TO-DATE "$(classify_counts 0 0)"
eq "classify ahead only" UP-TO-DATE "$(classify_counts 3 0)"
eq "classify behind only" UPDATE "$(classify_counts 0 2)"
eq "classify diverged" REBASE "$(classify_counts 1 2)"
eq "plural 1" "1 commit" "$(plural 1)"; eq "plural 3" "3 commits" "$(plural 3)"
eq "json_esc quotes" 'a\"b\\c' "$(json_esc 'a"b\c')"
eq "san userinfo" "https://host/x" "$(san 'https://u:p@host/x')"
eq "san token query" "x?access_token=REDACTED" "$(san 'x?access_token=abc123')"
eq "san ghp" "REDACTED" "$(san 'ghp_ABCDEFGH12345678')"
OWN_ORGS="vasic-digital Foo"; EXTRA_OWN=()
check "own url match (case-insens)" is_own_url "git@github.com:Vasic-Digital/x.git"
check "own url second pattern" is_own_url "https://x/foo/y"
check "third-party url" bash -c '! { OWN_ORGS="vasic-digital"; EXTRA_OWN=(); . "$0" 2>/dev/null; is_own_url "https://github.com/other/x.git"; }' "$UPDATE_SH"
EXTRA_OWN=("acme"); check "--own-org extra pattern" is_own_url "https://git/acme/x"
parse_args --dry-run --no-fetch --only a/b --timeout 5 --own-org zz --no-init --no-hook --quiet --max-depth 3; r=$?
eq "parse ok rc" 0 "$r"; eq "parse dry" 1 "$DRY"; eq "parse nofetch" 1 "$NOFETCH"; eq "parse only" a/b "$ONLY"; eq "parse timeout" 5 "$TIMEOUT"
eq "parse init" 0 "$INIT"; eq "parse hook" 0 "$HOOK"; eq "parse quiet" 1 "$QUIET"; eq "parse maxdepth" 3 "$MAXDEPTH"
case " ${EXTRA_OWN[*]} " in *" zz "*) ok "parse own-org collected" ;; *) nok "parse own-org collected" ;; esac
EXTRA_OWN=(); ( parse_args --nope ) 2>/dev/null; eq "parse unknown rc 2" 2 $?
( parse_args --timeout ) 2>/dev/null; eq "parse missing value rc 2" 2 $?
( parse_args --timeout 0 ) 2>/dev/null; eq "parse zero timeout rc 2" 2 $?
( parse_args --help >/dev/null ); eq "parse help rc 10" 10 $?
usage_text | grep -q 'Exit codes' && ok "usage_text has exit codes" || nok "usage_text has exit codes"
finish
