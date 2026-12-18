#!/usr/bin/env bash
# tests/update/test_unit.sh — unit tests of the pure functions of scripts/update.sh (sourced, no repositories).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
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
# F12: exact path-segment matching on the parsed declared URL (scp-like, ssh://, https://, file://)
own() { ( OWN_ORGS="${2:-vasic-digital helixdevelopment helix helixconstitution}"; EXTRA_OWN=(); is_own_url "$1" ); }
for u in "git@github.com:vasic-digital/x.git" "ssh://git.m3w.org:2222/Helix/constitution.git" "https://github.com/HelixDevelopment/HelixQA.git" \
         "file:///srv/git/vasic-digital/y.git" "ssh://git@host/vasic-digital/z" "https://github.com/helixconstitution/x.git"; do
  check "own: $u" own "$u"
done
for u in "https://github.com/notvasic-digital/x.git" "https://github.com/someone/helixdevelopment-notes.git" "https://github.com/ggerganov/llama.cpp.git" \
         "git@github.com:acme/vasic-digital-fork.git" "https://example.org/helixx/y.git" "" \
         "https://github.com/helix-editor/helix.git" "git@github.com:someone/helix.git" "git@gitlab.com:someone/helixconstitution.git" "https://github.com/x/vasic-digital.git"; do
  check "not own: ${u:-<empty>}" bash -c '! { OWN_ORGS="vasic-digital helixdevelopment helix helixconstitution"; EXTRA_OWN=(); . "$0" 2>/dev/null; is_own_url "$1"; }' "$UPDATE_SH" "$u"
done
eq "url_path scp-like" "vasic-digital/x" "$(url_path 'git@github.com:Vasic-Digital/x.git')"
eq "url_path ssh with port" "helix/constitution" "$(url_path 'ssh://git.m3w.org:2222/Helix/constitution.git')"
eq "url_path https trailing slash" "a/b" "$(url_path 'https://h/a/b.git/')"
eq "url_path file" "tmp/r/own" "$(url_path 'file:///tmp/r/own.git')"
eq "url_path plain path" "tmp/r/own" "$(url_path '/tmp/r/own.git')"
# review round 2: relative submodule URLs are resolved against the parent's remote before classification
eq "resolve ../ scp-like" "git@github.com:vasic-digital/own.git" "$(resolve_url 'git@github.com:vasic-digital/main.git' '../own.git')"
eq "resolve ../../ https" "https://github.com/acme/x.git" "$(resolve_url 'https://github.com/vasic-digital/main.git' '../../acme/x.git')"
eq "resolve ./ path" "/srv/r/main.git/sub" "$(resolve_url '/srv/r/main.git' './sub')"
eq "resolve absolute unchanged" "git@h:o/r.git" "$(resolve_url 'git@github.com:a/b.git' 'git@h:o/r.git')"
eq "resolve trailing slash base" "ssh://h/vasic-digital/own" "$(resolve_url 'ssh://h/vasic-digital/main/' '../own')"
OWN_ORGS="vasic-digital"; EXTRA_OWN=()
check "relative own url classified own" is_own_url "$(resolve_url 'git@github.com:vasic-digital/main.git' '../own.git')"
check "relative third url classified third" bash -c '! { OWN_ORGS="vasic-digital"; EXTRA_OWN=(); . "$0" 2>/dev/null; is_own_url "$(resolve_url "git@github.com:vasic-digital/main.git" "../../acme/x.git")"; }' "$UPDATE_SH"
# review round 2: a printed repository path never carries control characters
o=$( USE_ICONS=0; QUIET=0; rec $'evil\e[31mpath\a' UPDATED "d" ; printf '%s\n' "${R_PATH[0]}" )
hasnt "rec: no ESC in printed path" $'\033' "$o"; hasnt "rec: no BEL in printed path" $'\x07' "$o"; has "rec: path text kept" "evil[31mpath" "$o"
# F5: manifest flags read from helix-deps.yaml
md=$(mktemp -d "${TMPDIR:-/tmp}/updunit.XXXXXX"); SANDBOXES+=("$md")
printf 'schema_version: 1\ndeps:\n  - name: a\n    path: sub/a\n    recursive_init: false   # why\n  - name: "b"\n    path: "vendor/b"\n    third_party: true\n    licence: MIT\n  - name: c\n    ssh_url: x\ntransitive_handling:\n  recursive: true\n' >"$md/helix-deps.yaml"
eq "manifest: recursive_init false" "false -" "$(manifest_flags "$md" sub/a)"
eq "manifest: third_party true (quoted values)" "- true" "$(manifest_flags "$md" vendor/b)"
eq "manifest: entry without path matched by name" "- -" "$(manifest_flags "$md" c)"
eq "manifest: unknown path" "- -" "$(manifest_flags "$md" nope)"
eq "manifest: missing file" "- -" "$(manifest_flags "$md/none" x)"
hook_declares_project_root "$(printf '#!/bin/sh\n# HELIX_HOOK_CAPABILITIES: a project-root b\n')" && ok "capability line detected" || nok "capability line detected"
hook_declares_project_root "$(printf '#!/bin/sh\n# HELIX_HOOK_CAPABILITIES: other\n')" && nok "other capability is not project-root" || ok "other capability is not project-root"
eq "join_files" "a"$'\036'"b c" "$(join_files $'a\nb c')"
parse_args --dry-run --no-fetch --only a/b --timeout 5 --own-org zz --no-init --init-third-party --no-hook --quiet --max-depth 3; r=$?
eq "parse ok rc" 0 "$r"; eq "parse dry" 1 "$DRY"; eq "parse nofetch" 1 "$NOFETCH"; eq "parse only" a/b "$ONLY"; eq "parse timeout" 5 "$TIMEOUT"
eq "parse init" 0 "$INIT"; eq "parse init-third-party" 1 "$INITTP"; eq "parse hook" 0 "$HOOK"; eq "parse quiet" 1 "$QUIET"; eq "parse maxdepth" 3 "$MAXDEPTH"
case " ${EXTRA_OWN[*]} " in *" zz "*) ok "parse own-org collected" ;; *) nok "parse own-org collected" ;; esac
EXTRA_OWN=(); ( parse_args --nope ) 2>/dev/null; eq "parse unknown rc 2" 2 $?
( parse_args --timeout ) 2>/dev/null; eq "parse missing value rc 2" 2 $?
( parse_args --timeout 0 ) 2>/dev/null; eq "parse zero timeout rc 2" 2 $?
( parse_args --help >/dev/null ); eq "parse help rc 10" 10 $?
# capture first: `usage_text | grep -q` under pipefail fails at random when grep exits before sed is done (SIGPIPE)
has "usage_text has exit codes" "Exit codes" "$(usage_text)"
eq "err_line: every error line, cause first" "error: gpg failed to sign the data:; error: failed to write commit object" "$(err_line $'Rebasing (1/1)\rerror: gpg failed to sign the data:\n(no gpg output)\nerror: failed to write commit object\nhint: Could not execute the todo command')"
eq "err_line: hints never chosen" "x went wrong" "$(err_line $'x went wrong\nhint: Could not execute')"
eq "err_line: could-not line without error prefix" "Could not read from remote repository." "$(err_line $'banner\nCould not read from remote repository.')"
# ── docs chain (§11.4.106) for the review-round-2 residual-2 DECISION ─────────────────────────────────────────────────────
# A repository holding an edit hidden from git is SKIPPED and the run exits 0 (it was not touched and nothing is claimed kept;
# exit 1 stays reserved for FAILED). The contract is stated in the script's own exit-code table AND in the guide, and a caller
# that needs per-repository state is told to read the counts. The behaviour itself is pinned by the scenarios (hidden_edit(A),
# hidden_unreadable); this pins the words so the two texts cannot drift from the code or from each other.
GUIDE="$REPO/docs/guides/update_script.md"
_block() { sed -n "$1" "$2"; }
hblk=$(_block '/^#   0 every repository/,/^#   2 usage error/p' "$UPDATE_SH")
gblk=$(_block '/^## Exit codes/,/^## Safety and fallbacks/p' "$GUIDE")
for _p in header:"$hblk" guide:"$gblk"; do
  _n="${_p%%:*}"; _b="${_p#*:}"
  check "docs($_n): the exit-code table was found" test -n "$_b"
  has "docs($_n): exit 0 says a SKIPPED does not fail the run" "does not fail the run" "$_b"
  has "docs($_n): it names the hidden-edit case explicitly" "assume-unchanged" "$_b"
  has "docs($_n): it sends a caller to the counts, not the exit code" 'skipped=' "$_b"
  has "docs($_n): it keeps exit 1 for FAILED" 'FAILED' "$_b"
done
finish
