#!/usr/bin/env bash
# test_con650_setup_pin.sh — CON-650 (supply chain): scripts/install.sh must verify the sha256 of the setup.sh it DOWNLOADS
# against a pin BEFORE executing it, and execute exactly the verified bytes. UNIT / gate-logic test of the downloader
# (section 11.4.289 class: a local file:// URL inside a throwaway dir serves a stub setup.sh; it proves the downloader's decision
# logic, NOT live behaviour against the real raw URL). No network. Includes a paired-mutant section (one-line mutants of
# install.sh that this test must kill).
# Usage: bash tests/install/test_con650_setup_pin.sh [path-to-install.sh]    Exit 0 all pass · 1 a case failed · 2 env error.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
REAL_INSTALL="${1:-$ROOT/scripts/install.sh}"
[ -f "$REAL_INSTALL" ] || { echo "env error: $REAL_INSTALL missing" >&2; exit 2; }
SB="$(mktemp -d "${TMPDIR:-/tmp}/con650.XXXXXX")" || exit 2
case "$SB" in /*/con650.*) ;; *) echo "env error: bad sandbox" >&2; exit 2 ;; esac
trap 'chmod -R u+rwx -- "${SB:?}" 2>/dev/null; rm -rf -- "${SB:?}"' EXIT
FAILS=0; PASSES=0
ok()  { PASSES=$((PASSES + 1)); [ "${QUIET:-0}" = 1 ] || echo "  ok   $1"; }
nok() { FAILS=$((FAILS + 1));  [ "${QUIET:-0}" = 1 ] || echo "  FAIL $1"; }
eq()  { if [ "$2" = "$3" ]; then ok "$1"; else nok "$1 (want '$2', got '$3')"; fi; }
sha_of() { sha256sum "$1" | cut -d' ' -f1; }

# the stub setup.sh a download serves; the last line is the completeness marker install.sh requires
mk_stub() { # $1 path, $2 extra line (may be empty)
  { echo '#!/usr/bin/env bash'
    echo 'printf "RAN %s\n" "$*" >>"$CON650_MARK"'
    echo 'printf "SELF_SHA %s\n" "$(sha256sum "$0" | cut -d" " -f1)" >>"$CON650_MARK"'
    echo 'printf "MODE %s DIRMODE %s\n" "$(stat -c %a "$0")" "$(stat -c %a "$(dirname "$0")")" >>"$CON650_MARK"'
    [ -n "$2" ] && echo "$2"
    echo 'exit 0'
    echo '# __HELIX_SETUP_SH_END__'; } >"$1"
}

# run_inst INSTALL_FILE SERVE_DIR_OR_"" [VAR=VAL ...] -> sets RC, MARKTXT, ERR, LEFT
run_inst() {
  local inst="$1" serve="$2"; shift 2
  local d="$SB/run.$RANDOM"; mkdir -p "$d/t"; cp "$inst" "$d/install.sh"
  MARKF="$d/mark"; : >"$MARKF"
  local base="file://$serve"; [ -n "$serve" ] || base="file://$SB/none"
  ERR="$(cd "$d" && env -u HELIX_SETUP_SHA256 TMPDIR="$d/t" CON650_MARK="$MARKF" HELIX_SETUP_BASE_URL="$base" "$@" bash "$d/install.sh" --probe 2>&1 </dev/null)"; RC=$?
  MARKTXT="$(cat "$MARKF")"
  LEFT="$(ls -A "$d/t" | wc -l)"
}

run_cases() { # $1 = install.sh under test
  local inst="$1" good="$SB/good" evil="$SB/evil" empty="$SB/empty" dg bad p
  rm -rf -- "${SB:?}/good" "${SB:?}/evil" "${SB:?}/empty"; mkdir -p "$good" "$evil" "$empty"
  mk_stub "$good/setup.sh" ''
  mk_stub "$evil/setup.sh" 'echo EVIL_PAYLOAD >>"$CON650_MARK"'
  : >"$empty/setup.sh"
  dg="$(sha_of "$good/setup.sh")"

  # c1 REPRODUCTION: a modified (evil) download with NO pin must not run
  run_inst "$inst" "$evil"
  case "$MARKTXT" in *EVIL_PAYLOAD*) nok "c1 unpinned modified download was EXECUTED (rc=$RC)" ;; *) ok "c1 unpinned modified download not executed" ;; esac
  eq "c1 unpinned: exit 68" 68 "$RC"
  case "$ERR" in *"UNPINNED"*"tag"*"HELIX_SETUP_SHA256"*) ok "c1 UNPINNED message names the tag one-liner and HELIX_SETUP_SHA256" ;; *) nok "c1 UNPINNED message missing/wrong: $ERR" ;; esac
  case "$ERR" in *"64 hex"*) nok "c1 UNPINNED got the malformed-pin message (dead UNPINNED branch)" ;; *) ok "c1 UNPINNED not reported as malformed" ;; esac
  run_inst "$inst" "$evil" HELIX_SETUP_SHA256=UNPINNED
  eq "c1 env pin UNPINNED: exit 68" 68 "$RC"
  # c2 pinned to the good digest: good download runs, exit 0, the executed file IS the verified bytes
  run_inst "$inst" "$good" HELIX_SETUP_SHA256="$dg"
  eq "c2 pinned good: exit 0" 0 "$RC"
  case "$MARKTXT" in *"RAN --probe"*) ok "c2 setup ran with its arguments" ;; *) nok "c2 setup did not run: $ERR" ;; esac
  case "$MARKTXT" in *"SELF_SHA $dg"*) ok "c2 executed file sha == pin (verify-then-exec same bytes)" ;; *) nok "c2 executed bytes differ from the pin" ;; esac
  case "$MARKTXT" in *"MODE 400 DIRMODE 700"*) ok "c2 executed file 0400 in a 0700 private dir" ;; *) nok "c2 file/dir modes ($(grep MODE <<<"$MARKTXT"))" ;; esac
  eq "c2 temp dir removed" 0 "$LEFT"
  # c3 pinned to the good digest but the server delivers the evil file: refuse, nothing runs
  run_inst "$inst" "$evil" HELIX_SETUP_SHA256="$dg"
  eq "c3 digest mismatch: exit 68" 68 "$RC"
  case "$MARKTXT" in '') ok "c3 mismatch: nothing ran" ;; *) nok "c3 mismatch ran something" ;; esac
  eq "c3 temp dir removed" 0 "$LEFT"
  # c4 missing pin must refuse BEFORE any download (unreachable base still gives 68, not 67)
  run_inst "$inst" ""
  eq "c4 no pin, unreachable base: exit 68 (refused before download)" 68 "$RC"
  # c5 malformed pins refuse (no fall back to the embedded constant)
  for bad in abc "${dg%?}" "${dg}0" "ZZ${dg#??}" "$(printf '%064d' 0 | tr 0 g)"; do
    run_inst "$inst" "$good" HELIX_SETUP_SHA256="$bad"
    eq "c5 malformed pin '${bad:0:12}..': exit 68" 68 "$RC"
    case "$MARKTXT" in '') : ;; *) nok "c5 malformed pin ran something" ;; esac
  done
  # c5b empty / malformed ENV pin must NOT fall back to a valid embedded constant (kills R3, R5)
  sed "s/^HI_SETUP_SHA256=.*/HI_SETUP_SHA256=$dg/" "$inst" >"$SB/inst_pinned.sh"
  run_inst "$SB/inst_pinned.sh" "$good" HELIX_SETUP_SHA256=""
  eq "c5b empty env pin, valid constant: exit 68 (no fallback)" 68 "$RC"
  case "$MARKTXT" in '') ok "c5b empty env pin: nothing ran" ;; *) nok "c5b empty env pin fell back and ran" ;; esac
  for bad in abc "${dg%?}" "${dg}0" "$(printf '%064d' 0 | tr 0 g)"; do
    run_inst "$SB/inst_pinned.sh" "$good" HELIX_SETUP_SHA256="$bad"
    eq "c5b malformed env pin '${bad:0:12}..', valid constant: exit 68" 68 "$RC"
    case "$MARKTXT" in '') : ;; *) nok "c5b malformed env pin fell back and ran" ;; esac
  done
  run_inst "$inst" "$good" HELIX_SETUP_SHA256="$(printf '%s' "$dg" | tr a-f A-F)"
  eq "c5 uppercase hex pin is accepted (normalised)" 0 "$RC"
  # c6 empty download refuses (67) even when the pin is the digest of the empty file
  run_inst "$inst" "$empty" HELIX_SETUP_SHA256="$(sha_of "$empty/setup.sh")"
  eq "c6 empty download: exit 67" 67 "$RC"; case "$MARKTXT" in '') ok "c6 nothing ran" ;; *) nok "c6 ran" ;; esac
  # c7 download failure refuses (67)
  run_inst "$inst" "$SB/nonexistent" HELIX_SETUP_SHA256="$dg"
  eq "c7 download failed: exit 67" 67 "$RC"
  # c8 no sha256 tool at all: refuse (68), nothing runs (PATH holds only the tools install.sh needs)
  local tb="$SB/tb" t; rm -rf -- "${tb:?}"; mkdir -p "$tb"
  for t in bash env mktemp curl rm rmdir cat tail cut dirname head sleep tr wc ls chmod stat date uname sed grep awk timeout; do
    p="$(command -v "$t" 2>/dev/null)" && ln -s "$p" "$tb/$t"
  done
  run_inst "$inst" "$good" PATH="$tb" HELIX_SETUP_SHA256="$dg"
  eq "c8 no sha256 tool: exit 68" 68 "$RC"; case "$MARKTXT" in '') ok "c8 nothing ran" ;; *) nok "c8 ran" ;; esac
  # c9 exactly one download (the verified file is the one executed, no second fetch)
  rm -f "$tb/curl"
  printf '#!/bin/sh\necho hit >>"%s/curlhits"\nexec "%s" "$@"\n' "$SB" "$(command -v curl)" >"$tb/curl"
  chmod +x "$tb/curl"; ln -s "$(command -v sha256sum)" "$tb/sha256sum"; rm -f "$SB/curlhits"
  run_inst "$inst" "$good" PATH="$tb" HELIX_SETUP_SHA256="$dg"
  eq "c9 exactly one download" 1 "$(wc -l <"$SB/curlhits" 2>/dev/null || echo 0)"
  # c10 embedded constant is honoured when no env pin is set; a wrong constant refuses
  run_inst "$SB/inst_pinned.sh" "$good"; eq "c10 embedded constant pin: exit 0" 0 "$RC"
  run_inst "$SB/inst_pinned.sh" "$evil"; eq "c10 embedded constant, evil download: exit 68" 68 "$RC"
  case "$MARKTXT" in *EVIL*) nok "c10 evil ran" ;; *) ok "c10 evil did not run" ;; esac
  # c11 production scheme: an https:// base must be verified too (curl shim serves the fixture; kills R18)
  local sh="$SB/shim"; rm -rf -- "${sh:?}"; mkdir -p "$sh"
  cat >"$sh/curl" <<'SHIM'
#!/bin/sh
out=""; while [ $# -gt 0 ]; do case "$1" in -o) out="$2"; shift 2 ;; *) shift ;; esac; done
cp "$SHIM_SERVE/setup.sh" "$out"
SHIM
  chmod +x "$sh/curl"
  run_inst "$inst" "$evil" PATH="$sh:$PATH" SHIM_SERVE="$evil" HELIX_SETUP_BASE_URL=https://example.invalid/scripts HELIX_SETUP_SHA256="$dg"
  eq "c11 https evil vs good pin: exit 68" 68 "$RC"; case "$MARKTXT" in '') ok "c11 https evil did not run" ;; *) nok "c11 https evil ran" ;; esac
  run_inst "$inst" "$good" PATH="$sh:$PATH" SHIM_SERVE="$good" HELIX_SETUP_BASE_URL=https://example.invalid/scripts HELIX_SETUP_SHA256="$dg"
  eq "c11 https good vs good pin: exit 0" 0 "$RC"
  # c12 the FULL digest is compared: a hasher answering with a digest sharing the pin's first 16 chars must refuse (kills R19)
  rm -rf -- "${SB:?}/shim2"; mkdir -p "$SB/shim2"
  printf '#!/bin/sh
cat >/dev/null 2>&1
echo "%s%s  -"
' "${dg:0:16}" "$(printf '%048d' 0)" >"$SB/shim2/sha256sum"; chmod +x "$SB/shim2/sha256sum"
  run_inst "$inst" "$evil" PATH="$SB/shim2:$PATH" HELIX_SETUP_SHA256="$dg"
  eq "c12 prefix-only digest match: exit 68" 68 "$RC"; case "$MARKTXT" in '') ok "c12 nothing ran" ;; *) nok "c12 ran on a prefix match" ;; esac
  # c13 a TMPDIR containing a backslash must not refuse a good file (hash from stdin, F5)
  mkdir -p "$SB/bs\\dir"
  run_inst "$inst" "$good" TMPDIR="$SB/bs\\dir" HELIX_SETUP_SHA256="$dg"
  eq "c13 backslash TMPDIR, good file: exit 0" 0 "$RC"

  # ── round 3 (N1/N4): the documented tagged command, the piped production form, the wget path, the shasum/openssl branches ──
  local TAGBASE="https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/vTEST/scripts"
  local MAINBASE="https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts"
  local ush="$SB/urlshim"; rm -rf -- "${ush:?}"; mkdir -p "$ush"
  # a URL-aware curl AND wget: the tag URL serves the GOOD setup.sh, the main URL serves a DIFFERENT (moved-on) setup.sh
  for t in curl wget; do
    cat >"$ush/$t" <<'SHIM'
#!/bin/sh
out=""; url=""
while [ $# -gt 0 ]; do case "$1" in -o|-O) out="$2"; shift 2 ;; -*) shift ;; *) url="$1"; shift ;; esac; done
echo "$url" >>"$SHIM_LOG"
case "$url" in */HelixConstitution/vTEST/scripts/setup.sh) cp "$SHIM_TAG/setup.sh" "$out" ;; */HelixConstitution/main/scripts/setup.sh) cp "$SHIM_MAIN/setup.sh" "$out" ;; *) exit 22 ;; esac
SHIM
    chmod +x "$ush/$t"
  done
  local tools="bash env mktemp rm rmdir cat tail cut dirname head sleep tr wc ls chmod stat date uname sed grep awk timeout cp"
  # run_pipe INSTALL SERVE_TAG SERVE_MAIN CWD_SETUP(yes|no) PATHDIR [VAR=VAL ...] — the production form: install.sh piped into bash
  run_pipe() {
    local inst="$1" stag="$2" smain="$3" plant="$4" pathdir="$5"; shift 5
    local d="$SB/pipe.$RANDOM"; mkdir -p "$d/t" "$d/cwd"; MARKF="$d/mark"; : >"$MARKF"; SLOG="$d/urls"; : >"$SLOG"
    [ "$plant" = yes ] && { mk_stub "$d/cwd/setup.sh" 'echo PLANTED_CWD >>"$CON650_MARK"'; }
    ERR="$(cd "$d/cwd" && cat "$inst" | env -u HELIX_SETUP_SHA256 -u HELIX_SETUP_BASE_URL PATH="$pathdir" TMPDIR="$d/t" CON650_MARK="$MARKF" SHIM_LOG="$SLOG" SHIM_TAG="$stag" SHIM_MAIN="$smain" "$@" bash -s -- --probe 2>&1 </dev/stdin)"; RC=$?
    MARKTXT="$(cat "$MARKF")"; FETCHED="$(cat "$SLOG")"
  }
  # pathdir builders: PATH holds symlinks to only the named tools
  mkpath() { local dir="$1"; shift; rm -rf -- "${dir:?}"; mkdir -p "$dir"; local x p; for x in $tools "$@"; do p="$(command -v "$x" 2>/dev/null)" && ln -s "$p" "$dir/$x"; done; }
  mkpath "$SB/p_curl" sha256sum; cp "$ush/curl" "$SB/p_curl/curl" 2>/dev/null || { rm -f "$SB/p_curl/curl"; cp "$ush/curl" "$SB/p_curl/curl"; }
  # c14 N1 reproduction: the OLD documented form (pin only, default base = main) verifies the tag digest against main's setup.sh
  mk_stub "$SB/movedmain.sh" 'echo MAIN_MOVED_ON >>"$CON650_MARK"'; mkdir -p "$SB/main_serve"; cp "$SB/movedmain.sh" "$SB/main_serve/setup.sh"
  run_pipe "$inst" "$good" "$SB/main_serve" no "$SB/p_curl" HELIX_SETUP_SHA256="$dg"
  eq "c14 (E1) old documented form, main moved on: exit 68" 68 "$RC"
  case "$FETCHED" in *"/main/scripts/setup.sh"*) ok "c14 (E1) old form fetched main's setup.sh (the defect)" ;; *) nok "c14 (E1) old form did not fetch main: $FETCHED" ;; esac
  case "$MARKTXT" in '') ok "c14 (E1) nothing ran" ;; *) nok "c14 (E1) ran something" ;; esac
  # c15 N1 fix: the documented form with HELIX_SETUP_BASE_URL=<tag url> fetches the TAG's setup.sh and runs it
  run_pipe "$inst" "$good" "$SB/main_serve" no "$SB/p_curl" HELIX_SETUP_BASE_URL="$TAGBASE" HELIX_SETUP_SHA256="$dg"
  eq "c15 (E2) documented tagged form (pin + tag base): exit 0" 0 "$RC"
  case "$FETCHED" in *"/vTEST/scripts/setup.sh"*) ok "c15 (E2) fetched the tag's setup.sh" ;; *) nok "c15 (E2) fetched: $FETCHED" ;; esac
  case "$MARKTXT" in *"RAN --probe"*) ok "c15 (E2) the tag's setup.sh ran" ;; *) nok "c15 (E2) did not run: $ERR" ;; esac
  # c16 the refusal message prints the FULL working command: tag URL for install.sh, the tag base URL and the pin variable (kills V6/RM14)
  run_pipe "$inst" "$good" "$SB/main_serve" no "$SB/p_curl"
  eq "c16 unpinned piped: exit 68" 68 "$RC"
  case "$FETCHED" in '') ok "c16 unpinned piped: nothing fetched" ;; *) nok "c16 fetched $FETCHED" ;; esac
  case "$ERR" in *"HelixConstitution/<TAG>/scripts/install.sh"*) ok "c16 message names the <TAG> install.sh URL" ;; *) nok "c16 message lacks the <TAG> install.sh URL: $ERR" ;; esac
  case "$ERR" in *"HELIX_SETUP_BASE_URL=https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/<TAG>/scripts"*) ok "c16 message sets HELIX_SETUP_BASE_URL to the tag base" ;; *) nok "c16 message lacks HELIX_SETUP_BASE_URL=<tag base>: $ERR" ;; esac
  case "$ERR" in *"HELIX_SETUP_SHA256=<"*) ok "c16 message sets HELIX_SETUP_SHA256" ;; *) nok "c16 message lacks HELIX_SETUP_SHA256=: $ERR" ;; esac
  case "$ERR" in *"/main/scripts/install.sh"*) nok "c16 message points at main's install.sh" ;; *) ok "c16 message does not point at main" ;; esac
  # c17 piped production form: an evil download against the good pin is refused; a setup.sh planted in the cwd is never run (V11, V12)
  run_pipe "$inst" "$evil" "$SB/main_serve" no "$SB/p_curl" HELIX_SETUP_BASE_URL="$TAGBASE" HELIX_SETUP_SHA256="$dg"
  eq "c17 piped evil vs good pin: exit 68" 68 "$RC"; case "$MARKTXT" in '') ok "c17 piped evil did not run" ;; *) nok "c17 piped evil ran: $MARKTXT" ;; esac
  run_pipe "$inst" "$good" "$SB/main_serve" yes "$SB/p_curl" HELIX_SETUP_BASE_URL="$TAGBASE" HELIX_SETUP_SHA256="$dg"
  eq "c17 piped with a planted cwd setup.sh: exit 0" 0 "$RC"
  case "$MARKTXT" in *PLANTED_CWD*) nok "c17 the planted cwd setup.sh RAN" ;; *) ok "c17 the planted cwd setup.sh did not run" ;; esac
  case "$MARKTXT" in *"RAN --probe"*) ok "c17 the verified download ran" ;; *) nok "c17 verified download did not run" ;; esac
  run_pipe "$inst" "$evil" "$SB/main_serve" yes "$SB/p_curl" HELIX_SETUP_BASE_URL="$TAGBASE" HELIX_SETUP_SHA256="$dg"
  eq "c17 piped, planted cwd + evil download: exit 68" 68 "$RC"; case "$MARKTXT" in '') ok "c17 neither planted nor evil ran" ;; *) nok "c17 something ran: $MARKTXT" ;; esac
  # c18 wget as the only downloader (V1): good runs, evil refused
  mkpath "$SB/p_wget" sha256sum; cp "$ush/wget" "$SB/p_wget/wget"
  run_pipe "$inst" "$good" "$SB/main_serve" no "$SB/p_wget" HELIX_SETUP_BASE_URL="$TAGBASE" HELIX_SETUP_SHA256="$dg"
  eq "c18 wget-only good: exit 0" 0 "$RC"
  run_pipe "$inst" "$evil" "$SB/main_serve" no "$SB/p_wget" HELIX_SETUP_BASE_URL="$TAGBASE" HELIX_SETUP_SHA256="$dg"
  eq "c18 wget-only evil: exit 68" 68 "$RC"; case "$MARKTXT" in '') ok "c18 wget evil did not run" ;; *) nok "c18 wget evil ran" ;; esac
  # c19 shasum-only and openssl-only hashers (V7): good runs, evil refused
  local h
  for h in shasum openssl; do
    if command -v "$h" >/dev/null 2>&1; then
      mkpath "$SB/p_$h" "$h"; cp "$ush/curl" "$SB/p_$h/curl"
      run_pipe "$inst" "$good" "$SB/main_serve" no "$SB/p_$h" HELIX_SETUP_BASE_URL="$TAGBASE" HELIX_SETUP_SHA256="$dg"
      eq "c19 $h-only good: exit 0" 0 "$RC"
      run_pipe "$inst" "$evil" "$SB/main_serve" no "$SB/p_$h" HELIX_SETUP_BASE_URL="$TAGBASE" HELIX_SETUP_SHA256="$dg"
      eq "c19 $h-only evil: exit 68" 68 "$RC"; case "$MARKTXT" in '') ok "c19 $h evil did not run" ;; *) nok "c19 $h evil ran" ;; esac
    else nok "c19 $h is not installed on this host (cannot cover its branch)"; fi
  done
}

# static doc checks (N1/N2/N3/N7): every documented tagged command carries the pin AND the tag base URL; the docs say which tags verify
doc_checks() {
  local f n
  for f in docs/scripts/install.md docs/guides/setup_script.md; do
    n="$(awk '/<TAG>\/scripts\/install\.sh/ { w=3; blk="" } w>0 { blk=blk $0 "\n"; w--; if (w==0 && blk !~ /HELIX_SETUP_BASE_URL=[^ ]*<TAG>\/scripts/ ) bad++ } END { print bad+0 }' "$ROOT/$f")"
    eq "doc $f: every <TAG> install.sh command also sets HELIX_SETUP_BASE_URL=<tag base>" 0 "$n"
    grep -q 'older tag' "$ROOT/$f" && ok "doc $f: says older tags do not verify" || nok "doc $f: no statement that older tags do not verify"
    grep -Eq '^\| `?68`? \|' "$ROOT/$f" && ok "doc $f: exit-code table has a row for 68" || nok "doc $f: exit code 68 missing"
  done
  grep -q 'since the CON-650\|since CON-650' "$ROOT/docs/security/SLSA_LEVEL.md" && ok "doc SLSA_LEVEL: §3.4 updated for CON-650" || nok "doc SLSA_LEVEL: §3.4 still the pre-change claim"
  grep -q 'no sha256 of `setup.sh` is published or compared anywhere' "$ROOT/docs/security/SLSA_LEVEL.md" && nok "doc SLSA_LEVEL: stale 'no sha256 compared anywhere' claim remains" || ok "doc SLSA_LEVEL: stale claim gone"
}

echo "== CON-650 install.sh setup.sh pin: real install.sh =="
run_cases "$REAL_INSTALL"
echo "== docs =="
doc_checks
echo "== shipped pin state =="
pin="$(sed -n 's/^HI_SETUP_SHA256=\([^ ]*\).*/\1/p' "$REAL_INSTALL" | head -n 1)"
if [ "$pin" = UNPINNED ]; then ok "shipped constant is UNPINNED (branch state; the release engine pins it at tag time, see docs follow-up)"
elif [ "$pin" = "$(sha_of "$ROOT/scripts/setup.sh")" ]; then ok "shipped constant equals sha256(scripts/setup.sh)"
else nok "shipped constant '$pin' is neither UNPINNED nor sha256(scripts/setup.sh)"; fi

if [ "${CON650_NO_MUTANTS:-0}" != 1 ]; then
  echo "== paired mutants (each must be killed: run_cases must report >=1 failure) =="
  mut() { # $1 name, $2 sed expression
    local f="$SB/mut_$1.sh" sf sp killed
    sed "$2" "$REAL_INSTALL" >"$f"
    if cmp -s "$f" "$REAL_INSTALL"; then nok "mutant $1: sed did not change install.sh (stale mutant)"; return; fi
    sf=$FAILS; sp=$PASSES; QUIET=1 run_cases "$f"; killed=$((FAILS - sf)); FAILS=$sf; PASSES=$sp
    if [ "$killed" -gt 0 ]; then ok "mutant $1 killed ($killed assertions)"; else nok "mutant $1 SURVIVED"; fi
  }
  mut M1_skip_compare       's/if \[ "\$got" != "\$HI_PIN" \]/if false/'
  mut M2_unpinned_proceeds  's/if \[ "\${#p}" -ne 64 \]/if false/;/UNPINNED|unpinned)/s/return 68 ;;/: ;;/'
  mut M3_uppercase_not_normalised 's/tr .A-F. .a-f./cat/'
  mut M4_no_sha_tool_ok     '/no sha256 tool (sha256sum, shasum/s/return 68;/got="$HI_PIN";/'
  mut M5_no_chmod_0400      's/chmod 0400/chmod 0600/'
  mut M7_env_ignored        's/\${HELIX_SETUP_SHA256+x}/${HELIX_SETUP_SHA256_X+x}/'
  mut M8_mismatch_runs      's/hi_pin_check "\$dl" || { rc=\$?; hi_cleanup; return "\$rc"; }/hi_pin_check "$dl" || :/'
  mut R3_empty_env_falls_back 's/\${HELIX_SETUP_SHA256+x}/${HELIX_SETUP_SHA256:+x}/'
  mut R5_malformed_falls_back 's/\*\[!0-9a-f\]\*) p="" ;;/*[!0-9a-f]*) p="$HI_SETUP_SHA256" ;;/'
  mut R18_https_unchecked   's/^  hi_pin_check "\$dl" || .*/  case "$base" in https:*) : ;; *) hi_pin_check "$dl" || { rc=$?; hi_cleanup; return "$rc"; } ;; esac/'
  mut R19_prefix_compare    's/if \[ "\$got" != "\$HI_PIN" \]/if [ "${got:0:16}" != "${HI_PIN:0:16}" ]/'
  mut R20_hash_by_name      's/sha256sum <"\$1"/sha256sum -- "$1"/'
  mut M9_check_deleted      '/^  hi_pin_check "\$dl"/d'
  # round-3 mutants (N4): the piped production form, the wget downloader, the shasum/openssl branches, the refusal command
  mut V11_piped_skips_check 's/^  hi_pin_check "\$dl" || \(.*\)$/  if [ -n "$src" ]; then hi_pin_check "$dl" || \1; fi/'
  mut V12_piped_runs_cwd_setup 's/^  if \[ -n "\$src" \] \&\& \[ -f "\$src" \]; then/  if true; then/;s/dir="\$(cd "\$(dirname "\$src")" \&\& pwd)"/dir="$PWD"/'
  mut V1_check_only_with_curl 's/^  hi_pin_check "\$dl" || \(.*\)$/  if command -v curl >\/dev\/null 2>\&1; then hi_pin_check "$dl" || \1; fi/'
  mut V7_openssl_no_r 's/openssl dgst -sha256 -r/openssl dgst -sha256/'
  mut V13_shasum_wrong_alg 's/shasum -a 256/shasum -a 1/'
  mut V6_refusal_points_at_main 's#HelixConstitution/<TAG>/scripts/install.sh |#HelixConstitution/main/scripts/install.sh |#'
  mut V14_refusal_drops_base_url 's/HELIX_SETUP_BASE_URL=https:[^ ]* //'
  # NOT a mutant: the 64-hex FORMAT check (case/length) is belt-and-braces: a malformed pin can never equal a real digest, so
  # removing it still fails closed at the compare; it only gives a clearer message and refuses before the download.
fi
echo "passes=$PASSES fails=$FAILS"
[ "$FAILS" -eq 0 ]
