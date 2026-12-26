#!/usr/bin/env bash
# tests/context/test_consumer_mode_safety.sh
#
# Purpose : test-first safety suite for scripts/context/consumer_mode.sh (context-efficiency WP12, round 2 of the review of
#           PR 143): data safety on a failing or full disk, `check` verdicts for the unsafe consumers, byte preservation (BOM),
#           the opt-in attestation, import forms setup.sh accepts, quoting of the printed fix command. Every case runs on a
#           THROWAWAY consumer fixture under one mktemp -d sandbox, with env -i and a temporary HOME (§11.4.287).
#           Failing writers are injected as PATH shims (head, tail, cp, mv); the full-disk case uses a REAL size-limited tmpfs
#           (bwrap --size) and sweeps the free space, or is an honest SKIP when bwrap or a tmpfs is not available.
# Usage   : bash tests/context/test_consumer_mode_safety.sh [path-to-consumer_mode.sh]   (a mutant copy may be given)
# Inputs  : the repository this file lives in (read-only).
# Outputs : "ok"/"FAIL"/"SKIP" lines and "RESULT: P passed, F failed, S skipped".
# Exit    : 0 all pass | 1 a case failed | 2 environment.
# Side-effects: one sandbox directory, removed by a guarded trap; no network; the real HOME is never read.
# Deps    : bash, git, jq, cmp, sha256sum, stat, mkfifo; bwrap (optional, for the full-disk sweep).
# Cross-refs: docs/scripts/consumer_mode.md, tests/context/test_consumer_mode.sh, §11.4.224, §11.4.287, §11.4.289 (gate-logic
#             tests on fixtures: they prove the decisions of the script, not behaviour in a live agent session).
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
CM="${1:-$REPO/scripts/context/consumer_mode.sh}"
SB="$(mktemp -d "${TMPDIR:-/tmp}/cmsafe.XXXXXX")" || exit 2
case "$SB" in /*/cmsafe.*) ;; *) echo "env error: bad sandbox" >&2; exit 2 ;; esac
trap 'chmod -R u+rwx -- "${SB:?}" 2>/dev/null; rm -rf -- "${SB:?}"' EXIT
pass=0; fail=0; skip=0
ok()   { pass=$((pass+1)); echo "ok   $*"; }
bad()  { fail=$((fail+1)); echo "FAIL $*"; }
skp()  { skip=$((skip+1)); echo "SKIP $*"; }
eq()   { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (want '$2', got '$3')"; fi; }
ne()   { if [ "$2" != "$3" ]; then ok "$1"; else bad "$1 (both '$2')"; fi; }
sha()  { sha256sum -- "$1" | cut -d' ' -f1; }
hex()  { od -An -tx1 <"$1" | tr -d ' \n'; }
has()  { case "$3" in *"$2"*) ok "$1" ;; *) bad "$1 (missing [$2] in: $(printf '%s' "$3" | head -c 400))" ;; esac; }
hasnt(){ case "$3" in *"$2"*) bad "$1 (unexpected [$2])" ;; *) ok "$1" ;; esac; }
HOMEDIR="$SB/home"; mkdir -p "$HOMEDIR"
[ -f "$CM" ] || { bad "consumer_mode.sh missing: $CM"; echo "RESULT: $pass passed, $fail failed, $skip skipped"; exit 1; }

SHIMPATH="$SB/shim:/usr/bin:/bin"
run_cm()  { OUT="$(env -i PATH=/usr/bin:/bin HOME="$HOMEDIR" TMPDIR="$SB" LC_ALL=C bash "$CM" "$@" 2>&1)"; RC=$?; }
run_cms() { OUT="$(env -i PATH="$SHIMPATH" HOME="$HOMEDIR" TMPDIR="$SB" LC_ALL=C SB="$SB" bash "$CM" "$@" 2>&1)"; RC=$?; }

N=0; REL=submodules/constitution
mk_consumer() { # FORM(full|core) -> R, C
  N=$((N+1)); R="$SB/c$N"; C="$R/$REL"; mkdir -p "$C/carriers/full" "$C/config" "$C/scripts/context/hooks"
  printf '# Constitution (fixture)\n' >"$C/Constitution.md"
  printf '# Canon CLAUDE.md (fixture, full text)\n\n## Overview\n' >"$C/carriers/full/CLAUDE.full.md"
  if [ "$1" = full ]; then cp "$C/carriers/full/CLAUDE.full.md" "$C/CLAUDE.md"; else printf '# thin core\n' >"$C/CLAUDE.md"; fi
  printf 'CLAUDE.md\t%s\tcarriers/full/CLAUDE.full.md\n' "$1" >"$C/config/carrier_forms.tsv"
  : >"$C/scripts/context/hooks/session_start.sh"; : >"$C/scripts/context/hooks/pre_tool.sh"
  git -C "$R" init -q 2>/dev/null
  printf '## INHERITED FROM %s/CLAUDE.md\n\n@%s/CLAUDE.md\n\nProject rules below.\n' "$REL" "$REL" >"$R/CLAUDE.md"
}
reg_hooks() { # root [command-for-both-events]
  local cmd="${2:-bash $REL/scripts/context/hooks/session_start.sh}"; mkdir -p "$1/.claude"
  jq -n --arg c "$cmd" '{hooks:{SessionStart:[{hooks:[{type:"command",command:$c}]}],PreToolUse:[{matcher:"*",hooks:[{type:"command",command:$c}]}]}}' >"$1/.claude/settings.json"
}
litter() { find "$1" -maxdepth 1 -name '.CLAUDE.md.cmode.*' | wc -l; }
mkshim() { mkdir -p "$SB/shim"; find "$SB/shim" -maxdepth 1 -type f -delete; rm -f -- "${SB:?}/mvcalls" "${SB:?}/armed"; }
shim() { printf '#!/bin/bash\n%s\n' "$2" >"$SB/shim/$1"; chmod +x "$SB/shim/$1"; }
backup_of() { find "$1/.git/helix-consumer-mode" -maxdepth 1 -name "CLAUDE.md.*.$2" 2>/dev/null | head -1; }

# ===== F1: every write is checked; a short or failed temp file is never renamed over the original ================
echo "== F1 write failures (PATH shims)"
for kind in head_c tail_c tail_short head_wrong tail_wrong; do
  mk_consumer core; printf '# Mine\n\n## INHERITED FROM %s/CLAUDE.md\n@%s/CLAUDE.md\nthe text after the import line, long enough for a short write\n' "$REL" "$REL" >"$R/CLAUDE.md"; b="$(sha "$R/CLAUDE.md")"
  mkshim
  case "$kind" in
    head_c)     shim head '[ "$1" = -c ] && [ "${2:-x}" != 3 ] && exit 1; exec /usr/bin/head "$@"' ;;
    tail_c)     shim tail '[ "$1" = -c ] && exit 1; exec /usr/bin/tail "$@"' ;;
    tail_short) shim tail '[ "$1" = -c ] && { /usr/bin/tail "$@" | /usr/bin/head -c 7; exit 0; }; exec /usr/bin/tail "$@"' ;;
    head_wrong) shim head '[ "$1" = -c ] && [ "${2:-x}" != 3 ] && { exec /usr/bin/head -c "$2" /dev/zero; }; exec /usr/bin/head "$@"' ;;
    tail_wrong) shim tail '[ "$1" = -c ] && { exec /usr/bin/head -c "$2" /dev/zero; }; exec /usr/bin/tail "$@"' ;;
  esac
  run_cms pin-full --root "$R"
  ne "F1 $kind: pin-full does not exit 0" 0 "$RC"
  eq "F1 $kind: CLAUDE.md is byte-identical to the original" "$b" "$(sha "$R/CLAUDE.md")"
  eq "F1 $kind: no temporary file is left" 0 "$(litter "$R")"
  has "F1 $kind: the message names the backup" "backup" "$OUT"
  case "$kind" in
    head_c|tail_c) has "F1 $kind: the failed write itself is reported" "write failed" "$OUT" ;;
    tail_short) has "F1 $kind: the short file is reported by its size" "the new file has" "$OUT" ;;
    head_wrong|tail_wrong) has "F1 $kind: wrong bytes of the right length are caught by the verification" "verification of the new file failed" "$OUT" ;;
  esac
done
# a corrupt backup is caught before anything is written
mk_consumer core; b="$(sha "$R/CLAUDE.md")"; mkshim
shim cp 'for last; do :; done; /usr/bin/cp "$@"; rc=$?; case "$last" in *helix-consumer-mode*) printf x >>"$last" ;; esac; exit $rc'
run_cms pin-full --root "$R"; ne "F1 corrupt backup: pin-full does not exit 0" 0 "$RC"; eq "F1 corrupt backup: CLAUDE.md untouched" "$b" "$(sha "$R/CLAUDE.md")"
has "F1 corrupt backup: reported" "not byte-identical" "$OUT"

# post-check failure restores; a failing restore is exit 4 and prints the backup path
echo "== F1 post-check and restore"
mk_consumer core; b="$(sha "$R/CLAUDE.md")"; mkshim
printf '%s' "$C/carriers/full/CLAUDE.full.md" >"$SB/fulltext_path"
shim mv 'c=$(cat "$SB/mvcalls" 2>/dev/null || echo 0); c=$((c+1)); echo $c >"$SB/mvcalls"; /usr/bin/mv "$@"; rc=$?; [ "$c" = 2 ] && /usr/bin/rm -f -- "$(cat "$SB/fulltext_path")"; exit $rc'
run_cms pin-full --root "$R"
eq "F1 post-check failure after the rename: exit 1 (restored)" 1 "$RC"
eq "F1 post-check failure: the original bytes are back" "$b" "$(sha "$R/CLAUDE.md")"
has "F1 post-check failure says it restored" "restored" "$OUT"
mk_consumer core; b="$(sha "$R/CLAUDE.md")"; mkshim; printf '%s' "$C/carriers/full/CLAUDE.full.md" >"$SB/fulltext_path"
shim mv 'c=$(cat "$SB/mvcalls" 2>/dev/null || echo 0); c=$((c+1)); echo $c >"$SB/mvcalls"; /usr/bin/mv "$@"; rc=$?; [ "$c" = 2 ] && { /usr/bin/rm -f -- "$(cat "$SB/fulltext_path")"; : >"$SB/armed"; }; exit $rc'
shim cp '[ -e "$SB/armed" ] && exit 1; exec /usr/bin/cp "$@"'
run_cms pin-full --root "$R"
eq "F1 failing restore: exit 4" 4 "$RC"
has "F1 failing restore: says RESTORE FAILED" "RESTORE FAILED" "$OUT"
bakp="$(backup_of "$R" pin-full)"
if [ -n "$bakp" ]; then has "F1 failing restore: prints the backup path" "$bakp" "$OUT"; eq "F1 failing restore: the backup is the original" "$b" "$(sha "$bakp")"; else bad "F1 no backup file found"; fi
# opt-in has the same post-check
mk_consumer core; reg_hooks "$R"; run_cm pin-full --root "$R"; mkshim
printf 'HELIX-CTX ACTIVE ts=%s project=%s\n' "$(date +%s)" "$R" >"$SB/ev1"
shim mv 'for last; do :; done; c=$(cat "$SB/mvcalls" 2>/dev/null || echo 0); c=$((c+1)); echo $c >"$SB/mvcalls"; /usr/bin/mv "$@"; rc=$?; [ "$c" = 2 ] && case "$last" in /*) [ -f "$last" ] && printf "@%s/CLAUDE.md\n" "submodules/constitution" >>"$last" ;; esac; exit $rc'
run_cms opt-in --root "$R" --live-evidence "$SB/ev1"
eq "F1 opt-in: a file that differs from the verified new file after the rename: exit 4" 4 "$RC"
has "F1 opt-in: that is reported" "differs from the verified new file" "$OUT"
has "F1 opt-in: and the backup path is printed" "cp -p --" "$OUT"

# atomic rename: the inode changes; the backup store is private
mk_consumer core; i0="$(stat -c %i "$R/CLAUDE.md")"; run_cm pin-full --root "$R"
ne "F1 the file is replaced by a rename (new inode), not rewritten in place" "$i0" "$(stat -c %i "$R/CLAUDE.md")"
eq "F1 backup directory mode" 700 "$(stat -c %a "$R/.git/helix-consumer-mode")"
bk="$(backup_of "$R" pin-full)"
eq "F1 backup file mode" 600 "$(stat -c %a "$bk")"
# undo: tampered backup refused; symlinked CLAUDE.md refused; file already equal to the backup (killed between rename and state)
b2="$(sha "$R/CLAUDE.md")"; cp -p "$bk" "$SB/bk.save"; printf x >>"$bk"
run_cm undo --root "$R"; eq "F1 undo with a tampered backup: exit 1" 1 "$RC"; eq "F1 that refusal leaves CLAUDE.md" "$b2" "$(sha "$R/CLAUDE.md")"
cp -p "$SB/bk.save" "$bk"
cp "$R/CLAUDE.md" "$SB/realcopy"; rm -f -- "${R:?}/CLAUDE.md"; ln -s "$SB/realcopy" "$R/CLAUDE.md"
run_cm undo --root "$R"; eq "F1 undo through a symlinked CLAUDE.md: exit 1" 1 "$RC"
if [ -L "$R/CLAUDE.md" ]; then ok "F1 the symlink is still a symlink"; else bad "F1 the symlink was replaced"; fi
rm -f -- "${R:?}/CLAUDE.md"; cp "$bk" "$R/CLAUDE.md"
run_cm undo --root "$R"; eq "F1 undo when the file already equals the backup (killed between rename and state): exit 0" 0 "$RC"

# ===== F1: a real full disk ======================================================================================
echo "== F1 real ENOSPC sweep (size-limited tmpfs)"
cat >"$SB/enospc_inner.sh" <<'INNER'
#!/usr/bin/env bash
# args: MNT FREEPAGES OP CM  — runs inside bwrap with a size-limited tmpfs at MNT
set -uo pipefail
M="$1"; FP="$2"; OP="$3"; CM="$4"
T='@submodules/constitution/CLAUDE.md'; P='@submodules/constitution/carriers/full/CLAUDE.full.md'; HD='## INHERITED FROM submodules/constitution/CLAUDE.md'
R="$M/r"; C="$R/submodules/constitution"; mkdir -p "$C/carriers/full" "$C/config" "$C/scripts/context/hooks" "$R/.claude"
echo c >"$C/Constitution.md"; echo f >"$C/carriers/full/CLAUDE.full.md"; printf 'CLAUDE.md\tcore\tx\n' >"$C/config/carrier_forms.tsv"
: >"$C/scripts/context/hooks/a.sh"
h='bash submodules/constitution/scripts/context/hooks/a.sh'; printf '{"hooks":{"SessionStart":[{"hooks":[{"command":"%s"}]}],"PreToolUse":[{"hooks":[{"command":"%s"}]}]}}' "$h" "$h" >"$R/.claude/settings.json"
printf 'HELIX-CTX ACTIVE ts=%s project=%s\n' "$(date +%s)" "$R" >"$M/ev"
imp="$T"; want="$P"; [ "$OP" = opt-in ] && { imp="$P"; want="$T"; }
{ for i in $(seq 1 330); do echo "user line $i with some text to fill it up"; done; echo "$HD"; printf '%s\n' "$imp"; } >"$R/CLAUDE.md"
orig=$(sha256sum <"$R/CLAUDE.md")
{ for i in $(seq 1 330); do echo "user line $i with some text to fill it up"; done; echo "$HD"; printf '%s\n' "$want"; } >"$M/expected"
exp=$(sha256sum <"$M/expected"); rm -f "$M/expected"
avail=$(df --output=avail -k "$M" | tail -1); fill=$(( avail - FP*4 )); [ "$fill" -gt 0 ] && head -c "${fill}k" /dev/zero >"$M/fill"
out=$(env -i PATH=/usr/bin:/bin HOME=/nonexistent TMPDIR=/dev/shm bash "$CM" "$OP" --root "$R" --live-evidence "$M/ev" 2>&1); rc=$?
now=$(sha256sum <"$R/CLAUDE.md")
st=CORRUPT; [ "$now" = "$orig" ] && st=intact; [ "$now" = "$exp" ] && st=new
echo "rc=$rc state=$st litter=$(ls -A "$R" | grep -c cmode\\.) :: $(echo "$out" | tail -1 | cut -c1-100)"
INNER
if [ "${CM_SKIP_ENOSPC:-0}" = 1 ]; then skp "F1 ENOSPC sweep skipped by CM_SKIP_ENOSPC=1 (the mutation runner; the standalone run does the sweep)"
elif command -v bwrap >/dev/null 2>&1 && bwrap --dev-bind / / --perms 0777 --size 409600 --tmpfs "$SB/small" true 2>/dev/null; then
  for op in pin-full opt-in; do
    corrupt=0; badrc=0; seen_fail=0; seen_new=0
    for fp in 0 1 2 3 4 5 6 7 8 9 10 11 12 14 16 20 24 30; do
      line="$(bwrap --dev-bind / / --perms 0777 --size 409600 --tmpfs "$SB/small" bash "$SB/enospc_inner.sh" "$SB/small" "$fp" "$op" "$CM" 2>&1 | tail -1)"
      case "$line" in *state=CORRUPT*) corrupt=$((corrupt+1)); echo "     $op free=${fp}p: $line" ;; esac
      case "$line" in
        rc=0\ state=new*) seen_new=$((seen_new+1)) ;;
        rc=0*) badrc=$((badrc+1)); echo "     $op free=${fp}p: $line" ;;
        *state=new*) badrc=$((badrc+1)); echo "     $op free=${fp}p: $line" ;;
        *state=intact*) seen_fail=$((seen_fail+1)) ;;
      esac
    done
    eq "F1 ENOSPC $op: no free-space value leaves a corrupt CLAUDE.md" 0 "$corrupt"
    eq "F1 ENOSPC $op: exit 0 only when the file is the complete new file" 0 "$badrc"
    if [ "$seen_fail" -gt 0 ]; then ok "F1 ENOSPC $op: the sweep reached refusals ($seen_fail) and successes ($seen_new)"; else bad "F1 ENOSPC $op: the sweep never hit a full disk"; fi
  done
else skp "F1 ENOSPC: bwrap with a size-limited tmpfs is not usable on this host (the PATH-shim cases above still run)"; fi

# ===== F3: check must not say ok where the rules are not loaded =================================================
echo "== F3 check verdicts"
mk_consumer core; reg_hooks "$R" 'true # scripts/context/hooks/session_start.sh'; run_cm check --root "$R"
eq "F3 a hook command that only mentions the marker in a shell comment: unsafe" 1 "$RC"
mk_consumer core; reg_hooks "$R"; run_cm check --root "$R"; eq "F3 control: a real hook command is accepted" 0 "$RC"
mk_consumer core; reg_hooks "$R"; jq '. + {disableAllHooks:true}' "$R/.claude/settings.json" >"$R/.claude/x" && mv "$R/.claude/x" "$R/.claude/settings.json"
run_cm check --root "$R"; eq "F3 disableAllHooks true: unsafe" 1 "$RC"
mk_consumer core; reg_hooks "$R"; printf '{"disableAllHooks":true}\n' >"$R/.claude/settings.local.json"; run_cm check --root "$R"; eq "F3 disableAllHooks true in settings.local.json: unsafe" 1 "$RC"
mk_consumer core; reg_hooks "$R"; find "$C/scripts/context/hooks" -type f -delete; run_cm check --root "$R"; eq "F3 the hook file does not exist: unsafe" 1 "$RC"
mk_consumer core; printf 'AGENTS.md\tcore\tx\n' >"$C/config/carrier_forms.tsv"; run_cm check --root "$R"; eq "F3 carrier_forms.tsv without a CLAUDE.md row: unsafe (not 'still full')" 1 "$RC"
has "F3 ... and the message says unknown" "unknown" "$OUT"
mk_consumer core; chmod 000 "$C/config/carrier_forms.tsv"; run_cm check --root "$R"; eq "F3 unreadable carrier_forms.tsv: unsafe" 1 "$RC"; chmod 644 "$C/config/carrier_forms.tsv"
mk_consumer core; printf 'CLAUDE.md\tbogus\tx\n' >"$C/config/carrier_forms.tsv"; run_cm check --root "$R"; eq "F3 a form outside {full,core,cards}: unsafe" 1 "$RC"
mk_consumer core; rm -f -- "${C:?}/config/carrier_forms.tsv"; run_cm check --root "$R"; eq "F3 an absent table (an old checkout) stays full: ok" 0 "$RC"
mk_consumer core; rm -f -- "${C:?}/config/carrier_forms.tsv"; mkfifo "$C/config/carrier_forms.tsv"
OUT="$(env -i PATH=/usr/bin:/bin HOME="$HOMEDIR" TMPDIR="$SB" timeout 10 bash "$CM" check --root "$R" 2>&1)"; RC=$?; eq "F3 a FIFO as carrier_forms.tsv does not hang and is unsafe" 1 "$RC"
mk_consumer core; printf '# Mine\n\n## INHERITED FROM %s/CLAUDE.md\n\n```\n@%s/CLAUDE.md\n```\n' "$REL" "$REL" >"$R/CLAUDE.md"; reg_hooks "$R"
run_cm check --root "$R"; eq "F3 the import only inside a code fence: not an import (unsafe)" 1 "$RC"
b="$(sha "$R/CLAUDE.md")"; run_cm pin-full --root "$R"; eq "F3 pin-full finds nothing to pin in a code fence: exit 2" 2 "$RC"; eq "F3 ... and leaves the file" "$b" "$(sha "$R/CLAUDE.md")"
printf '~~~\n@%s/CLAUDE.md\n~~~\n\n@%s/CLAUDE.md\n' "$REL" "$REL" >"$R/CLAUDE.md"; run_cm check --root "$R"; eq "F3 a real import after a closed fence counts" 0 "$RC"
mk_consumer core; : >"$C/carriers/full/CLAUDE.full.md"; printf '## INHERITED FROM %s/CLAUDE.md\n\n@%s/carriers/full/CLAUDE.full.md\n' "$REL" "$REL" >"$R/CLAUDE.md"
run_cm check --root "$R"; eq "F3 an empty full text under a pin: unsafe" 1 "$RC"
mk_consumer core; : >"$C/carriers/full/CLAUDE.full.md"; run_cm pin-full --root "$R"; eq "F3 pin-full refuses an empty full text: exit 2" 2 "$RC"
mk_consumer full; : >"$C/CLAUDE.md"; run_cm check --root "$R"; eq "F3 thin import while the constitution CLAUDE.md is empty: unsafe" 1 "$RC"
# a heading that merely starts with the gate's heading text is not the heading (substring match would accept it)
mk_consumer core; printf '## INHERITED FROM %s/CLAUDE.mdx\n\n@%s/carriers/full/CLAUDE.full.md\n' "$REL" "$REL" >"$R/CLAUDE.md"
run_cm check --root "$R"; eq "F3 a look-alike heading is not the heading: unsafe" 1 "$RC"
# hooks registered only in settings.local.json count
mk_consumer core; reg_hooks "$R"; mv "$R/.claude/settings.json" "$R/.claude/settings.local.json"; run_cm check --root "$R"; eq "F3 hooks registered in settings.local.json count" 0 "$RC"
# SessionStart alone is not enough, PreToolUse alone is not enough
mk_consumer core; reg_hooks "$R"; jq 'del(.hooks.PreToolUse)' "$R/.claude/settings.json" >"$R/.claude/x" && mv "$R/.claude/x" "$R/.claude/settings.json"; run_cm check --root "$R"; eq "F3 SessionStart without PreToolUse: unsafe" 1 "$RC"
mk_consumer core; reg_hooks "$R"; jq 'del(.hooks.SessionStart)' "$R/.claude/settings.json" >"$R/.claude/x" && mv "$R/.claude/x" "$R/.claude/settings.json"; run_cm check --root "$R"; eq "F3 PreToolUse without SessionStart: unsafe" 1 "$RC"

# ===== F4: the BOM on the import line is kept ====================================================================
echo "== F4 BOM"
mk_consumer core; { printf '\357\273\277@%s/CLAUDE.md\nrest\n' "$REL"; } >"$R/CLAUDE.md"
run_cm pin-full --root "$R"; eq "F4 pin-full with a BOM on the import line: exit 0" 0 "$RC"
want="$(printf '\357\273\277## INHERITED FROM %s/CLAUDE.md\n@%s/carriers/full/CLAUDE.full.md\nrest\n' "$REL" "$REL" | od -An -tx1 | tr -d ' \n')"
eq "F4 the BOM is the first three bytes of the result" "$want" "$(hex "$R/CLAUDE.md")"
run_cm undo --root "$R"; want="$(printf '\357\273\277@%s/CLAUDE.md\nrest\n' "$REL" | od -An -tx1 | tr -d ' \n')"; eq "F4 undo restores the BOM" "$want" "$(hex "$R/CLAUDE.md")"
mk_consumer core; { printf '\357\273\277## INHERITED FROM %s/CLAUDE.md\n\n@%s/CLAUDE.md\n' "$REL" "$REL"; } >"$R/CLAUDE.md"
run_cm pin-full --root "$R"; want="$(printf '\357\273\277## INHERITED FROM %s/CLAUDE.md\n\n@%s/carriers/full/CLAUDE.full.md\n' "$REL" "$REL" | od -An -tx1 | tr -d ' \n')"
eq "F4 a BOM on the heading line is kept" "$want" "$(hex "$R/CLAUDE.md")"

# ===== F6: the opt-in attestation ================================================================================
echo "== F6 evidence"
mk_consumer core; reg_hooks "$R"; run_cm pin-full --root "$R"; pinned="$(sha "$R/CLAUDE.md")"; now="$(date +%s)"
try_ev() { printf '%b' "$1" >"$SB/ev"; [ -n "${2:-}" ] && touch -d "$2" "$SB/ev"; run_cm opt-in --root "$R" --live-evidence "$SB/ev"; }
try_ev "HELIX-CTX ACTIVE\n"; eq "F6 a bare 'HELIX-CTX ACTIVE' line (the old evidence) is refused" 1 "$RC"
try_ev "HELIX-CTX ACTIVEforged ts=$now project=$R\n"; eq "F6 a forged prefix is refused" 1 "$RC"
try_ev "xHELIX-CTX ACTIVE ts=$now project=$R\n"; eq "F6 the line must start at column 1 (anchored)" 1 "$RC"
try_ev "HELIX-CTX ACTIVE ts=$now project=$SB/other\n"; eq "F6 evidence for another project is refused" 1 "$RC"
try_ev "HELIX-CTX ACTIVE ts=$((now-200000)) project=$R\n"; eq "F6 an old timestamp is refused" 1 "$RC"
try_ev "HELIX-CTX ACTIVE ts=$((now+100000)) project=$R\n"; eq "F6 a timestamp in the future is refused" 1 "$RC"
try_ev "HELIX-CTX ACTIVE ts=$now project=$R\n" "3 days ago"; eq "F6 an old evidence FILE is refused" 1 "$RC"
try_ev "HELIX-CTX ACTIVE project=$R\n"; eq "F6 a line without ts is refused" 1 "$RC"
eq "F6 every refusal left the pin" "$pinned" "$(sha "$R/CLAUDE.md")"
try_ev "noise\nHELIX-CTX ACTIVE ts=$now project=$R\r\n"; eq "F6 a valid attestation line (CRLF, among other lines) is accepted" 0 "$RC"
mk_consumer core; run_cm pin-full --root "$R"; reg_hooks "$R" 'true # scripts/context/hooks/session_start.sh'; printf 'HELIX-CTX ACTIVE ts=%s project=%s\n' "$now" "$R" >"$SB/ev"
run_cm opt-in --root "$R" --live-evidence "$SB/ev"; eq "F6 a valid line does not rescue hooks that are not runnable" 1 "$RC"

# ===== F7 / F8 / F9 =============================================================================================
echo "== F7 F8 F9"
mk_consumer core; run_cm pin-full --root "$R"; reg_hooks "$R"; printf 'HELIX-CTX ACTIVE ts=%s project=%s\n' "$(date +%s)" "$R" >"$SB/ev"; run_cm opt-in --root "$R" --live-evidence "$SB/ev"
rm -rf -- "${R:?}/.claude"; run_cm opt-in --root "$R" --live-evidence "$SB/ev"; eq "F7 opt-in on an already thin but unsafe consumer: exit 1 (same verdict as check)" 1 "$RC"
mk_consumer core; printf '# Mine\n' >"$R/CLAUDE.md"; run_cm check --root "$R"; eq "F8 state none: unsafe" 1 "$RC"; hasnt "F8 state none does not recommend pin-full" "pin-full" "$OUT"
N=$((N+1)); SP="$SB/with space $N"; mkdir -p "$SP"; R="$SP/proj"; C="$R/$REL"; mkdir -p "$C/carriers/full" "$C/config" "$C/scripts/context/hooks"
printf '# c\n' >"$C/Constitution.md"; printf '# f\n' >"$C/carriers/full/CLAUDE.full.md"; printf '# t\n' >"$C/CLAUDE.md"; cp "$CM" "$C/scripts/context/consumer_mode.sh"; printf 'CLAUDE.md\tcore\tx\n' >"$C/config/carrier_forms.tsv"; git -C "$R" init -q
printf '## INHERITED FROM %s/CLAUDE.md\n\n@%s/CLAUDE.md\n' "$REL" "$REL" >"$R/CLAUDE.md"
run_cm check --root "$R"; fixc="$(printf '%s' "$OUT" | sed -n 's/.*Fix: //p' | head -1)"
if [ -n "$fixc" ]; then ok "F8 check printed a fix command"; else bad "F8 no fix command in: $OUT"; fi
printf '%s\n' "$fixc" >"$SB/fix.sh"
env -i PATH=/usr/bin:/bin HOME="$HOMEDIR" TMPDIR="$SB" bash "$SB/fix.sh" >/dev/null 2>&1; eq "F8 the printed fix command works when pasted (project path with a space)" 0 "$?"
eq "F8 ... and pinned the import" 1 "$(grep -c "^@$REL/carriers/full/CLAUDE.full.md\$" "$R/CLAUDE.md")"
mk_consumer core; run_cm pin-full --root "$R"; has "F8 the undo hint is printed" "undo --root" "$OUT"
# forms setup.sh accepts
mk_consumer full; printf '## INHERITED FROM %s/CLAUDE.md\n\n@%s/CLAUDE.md \n' "$REL" "$REL" >"$R/CLAUDE.md"; run_cm check --root "$R"; eq "F9 check accepts: a trailing space on the import line" 0 "$RC"
mk_consumer full; printf '## INHERITED FROM %s/CLAUDE.md\n\n@./%s/CLAUDE.md\n' "$REL" "$REL" >"$R/CLAUDE.md"; run_cm check --root "$R"; eq "F9 check accepts: a ./ prefix" 0 "$RC"
mk_consumer full; printf '## INHERITED FROM %s/CLAUDE.md\n\n@%s/%s/CLAUDE.md\n' "$REL" "$R" "$REL" >"$R/CLAUDE.md"; run_cm check --root "$R"; eq "F9 check accepts: an absolute path to the checkout" 0 "$RC"
mk_consumer full; printf '## INHERITED FROM %s/CLAUDE.md\n\n@%s/CLAUDE.md\n' "$REL" "$REL" >"$R/AGENTS.md"; rm -f -- "${R:?}/CLAUDE.md"; ln -s AGENTS.md "$R/CLAUDE.md"
run_cm check --root "$R"; eq "F9 check accepts: CLAUDE.md as a symlink to an AGENTS.md that imports" 0 "$RC"
b="$(sha "$R/AGENTS.md")"; run_cm pin-full --root "$R"; eq "F9 pin-full through a symlink to an AGENTS.md that imports (thin): exit 2" 2 "$RC"; has "F9 ... and says why (a symlink), not a bogus disk-full message" "is a symlink" "$OUT"; eq "F9 ... target untouched" "$b" "$(sha "$R/AGENTS.md")"; if [ -L "$R/CLAUDE.md" ]; then ok "F9 ... the symlink is still a symlink"; else bad "F9 ... the symlink was replaced"; fi
mk_consumer full; printf '<!-- BEGIN helix-constitution-inheritance (written by setup.sh; keep this block) -->\n## INHERITED FROM %s/CLAUDE.md\n\n> Base agent rules: %s/AGENTS.md\n<!-- END helix-constitution-inheritance -->\n' "$REL" "$REL" >"$R/AGENTS.md"; rm -f -- "${R:?}/CLAUDE.md"; ln -s AGENTS.md "$R/CLAUDE.md"
run_cm check --root "$R"; eq "F9 check accepts: a symlink to an AGENTS.md with setup's text pointer (carriers still full)" 0 "$RC"; hasnt "F9 ... without the untrue 'does not import' message" "does not import" "$OUT"
b="$(sha "$R/AGENTS.md")"; run_cm pin-full --root "$R"; eq "F9 pin-full still refuses to write through the symlink: exit 2" 2 "$RC"; eq "F9 ... and leaves the target" "$b" "$(sha "$R/AGENTS.md")"

# ===== round 3: fence tracking, hook operators, surviving mutants ============================================
echo "== R3 fences"
fence_case() { # LABEL WANT-RC CONTENT(printf format, %s = REL)
  mk_consumer core; reg_hooks "$R"; printf "$3" "$REL" "$REL" "$REL" >"$R/CLAUDE.md"; run_cm check --root "$R"; eq "R3 $1" "$2" "$RC"
}
fence_case "an import after an inline triple-backtick span is a real import" 0 '## INHERITED FROM %s/CLAUDE.md\n\n```inline``` and more\n@%s/CLAUDE.md\n'
fence_case "an import after a 4-backtick block holding a 3-backtick line is a real import" 0 '## INHERITED FROM %s/CLAUDE.md\n\n````\n```\n````\n@%s/CLAUDE.md\n'
fence_case "an import after a list-item fence is a real import" 0 '## INHERITED FROM %s/CLAUDE.md\n\n- ```\n  code\n  ```\n@%s/CLAUDE.md\n'
fence_case "an import INSIDE a 4-backtick block after a 3-backtick line is fenced" 1 '## INHERITED FROM %s/CLAUDE.md\n\n````\n```\n@%s/CLAUDE.md\n````\n'
fence_case "a ~~~ line does not close a backtick fence" 1 '## INHERITED FROM %s/CLAUDE.md\n\n```\n~~~\n@%s/CLAUDE.md\n```\n'
fence_case "a fence line with an info string does not close a fence" 1 '## INHERITED FROM %s/CLAUDE.md\n\n```\n``` text\n@%s/CLAUDE.md\n```\n'
fence_case "a shorter closing run does not close a longer fence" 1 '## INHERITED FROM %s/CLAUDE.md\n\n~~~~\n~~~\n@%s/CLAUDE.md\n~~~~\n'
mk_consumer core; reg_hooks "$R"; printf '## INHERITED FROM %s/CLAUDE.md\n\n```inline``` x\n@%s/CLAUDE.md\n' "$REL" "$REL" >"$R/CLAUDE.md"
run_cm pin-full --root "$R"; eq "R3 pin-full works on an import that follows an inline span" 0 "$RC"

echo "== R3 hook command operators"
hook_case() { # LABEL WANT-RC COMMAND
  mk_consumer core; reg_hooks "$R" "$3"; run_cm check --root "$R"; eq "R3 hook $1" "$2" "$RC"
}
HK="$REL/scripts/context/hooks/session_start.sh"
hook_case "control: 'bash <hook>' (project-relative path of an existing file) runs the hook" 0 "bash $HK"
hook_case "'bash <hook>; exit 0' is refused (an operator: the recogniser is a closed list)" 1 "bash $HK; exit 0"
hook_case "'<hook>||true' is refused (an operator)" 1 "bash $HK||true"
hook_case "'bash <hook> >/dev/null 2>&1' is refused (a redirection)" 1 "bash $HK >/dev/null 2>&1"
hook_case "'cd . && bash <hook>' is refused (an operator)" 1 "cd . && bash $HK"
hook_case "'FOO=1 bash <hook>' is refused (a variable assignment)" 1 "FOO=1 bash $HK"
hook_case "a hook that is only inside a comment is not run" 1 "cd . # note; bash $HK"
hook_case "'echo <hook>' does not run it" 1 "echo $HK"
hook_case "'true <hook>' does not run it" 1 "true $HK"
hook_case "'false && bash <hook>' does not run it" 1 "false && bash $HK"
hook_case "'exit 0; bash <hook>' does not run it" 1 "exit 0; bash $HK"
hook_case "F2 the constitution-relative path (exits 127 from the project root) is refused" 1 "bash scripts/context/hooks/session_start.sh"

echo "== R3 write and evidence failures"
mk_consumer core; reg_hooks "$R"; b="$(sha "$R/CLAUDE.md")"; mkshim
shim chmod 'for last; do :; done; case "$last" in *.new) exit 1 ;; esac; exec /usr/bin/chmod "$@"'
run_cms pin-full --root "$R"; eq "R3 a failing state-file write: pin-full does not exit 0" 2 "$RC"
eq "R3 ... and CLAUDE.md is untouched" "$b" "$(sha "$R/CLAUDE.md")"; has "R3 ... and the message says so" "cannot write the state file" "$OUT"
mk_consumer core; run_cm pin-full --root "$R"; reg_hooks "$R"; pinned="$(sha "$R/CLAUDE.md")"
run_cm opt-in --root "$R" --live-evidence "$SB/no_such_evidence_file"; eq "R3 opt-in with a missing evidence file is refused" 1 "$RC"
hasnt "R3 ... with no shell error noise" "syntax error" "$OUT"; hasnt "R3 ... and no stat error" "cannot stat" "$OUT"; eq "R3 ... pin unchanged" "$pinned" "$(sha "$R/CLAUDE.md")"

# ===== F11 =======================================================================================================
# ===== WP12 follow-ups (B1 wrappers, B2 list fences, T2, R4, R5) ===============================================
echo "== FU B1 the closed list: [timeout <number>] bash|sh|python3|node <path>, nothing else is accepted"
hook_case "'timeout 10 bash <hook>' runs the hook" 0 "timeout 10 bash $HK"
hook_case "'timeout 1.5s sh <hook>' runs the hook" 0 "timeout 1.5s sh $HK"
hook_case "'bash \"\$CLAUDE_PROJECT_DIR/<hook>\"' runs the hook" 0 "bash \"\$CLAUDE_PROJECT_DIR/$HK\""
hook_case "'bash \$CLAUDE_PROJECT_DIR/<hook>' (unquoted) runs the hook" 0 "bash \$CLAUDE_PROJECT_DIR/$HK"
hook_case "a single-quoted \$CLAUDE_PROJECT_DIR is a literal and is refused" 1 "bash '\$CLAUDE_PROJECT_DIR/$HK'"
echo "== FU B1 / T2 a command that does NOT run the hook (or is not on the closed list) is refused"
hook_case "'timeout bash <hook>' (no duration: invalid) is refused" 1 "timeout bash $HK"
hook_case "'timeout -k 5 10 bash <hook>' (a flag) is refused" 1 "timeout -k 5 10 bash $HK"
hook_case "'timeout --version 1 bash <hook>' is refused" 1 "timeout --version 1 bash $HK"
hook_case "'command -v <hook>' only looks the name up" 1 "command -v $HK"
hook_case "'command -V <hook> >/dev/null 2>&1 && true' only looks the name up" 1 "command -V $HK >/dev/null 2>&1 && true"
hook_case "'nohup --version <hook>' prints and exits" 1 "nohup --version $HK"
hook_case "'echo \"x; bash <hook>\"' is text, not a command" 1 "echo \"x; bash $HK\""
hook_case "'bash --version <hook>' prints the version" 1 "bash --version $HK"
hook_case "'bash --help <hook>' prints the help" 1 "bash --help $HK"
hook_case "'bash -s <hook>' reads the script from stdin" 1 "bash -s $HK"
hook_case "'python3 -V <hook>' prints the version" 1 "python3 -V $HK"
hook_case "'node --check <hook>' only checks" 1 "node --check $HK"
hook_case "'bash -n <hook>' only checks the syntax" 1 "bash -n $HK"
hook_case "'sh -n <hook>' only checks the syntax" 1 "sh -n $HK"
hook_case "'bash -c <hook>' is inline code" 1 "bash -c $HK"
hook_case "'bash -e <hook>' (a flag, safe side) is refused" 1 "bash -e $HK"
hook_case "'nice -n 5 bash <hook>' (a wrapper, safe side) is refused" 1 "nice -n 5 bash $HK"
hook_case "'env -i FOO=1 bash <hook>' is refused" 1 "env -i FOO=1 bash $HK"
hook_case "'true || bash <hook>' never runs it" 1 "true || bash $HK"
hook_case "'exit 0 <newline> bash <hook>' (two lines) is refused" 1 "$(printf 'exit 0\nbash %s' "$HK")"
hook_case "'bash <hook> <newline> exit 0' (two lines) is refused" 1 "$(printf 'bash %s\nexit 0' "$HK")"
hook_case "'timeout 10 echo <hook>' does not run it" 1 "timeout 10 echo $HK"
hook_case "'[ -f <hook> ]' alone does not run it" 1 "[ -f $HK ]"
hook_case "'python3 -c <hook>' is inline code" 1 "python3 -c $HK"
hook_case "'python3 <hook>.sh' (the interpreter does not fit the file) is refused" 1 "python3 $HK"
echo "== FU B1 the exact form the constitution declares"
exact_case() { # LABEL WANT-RC DECLARED-COMMAND REGISTERED-COMMAND [FILE-PRESENT yes|no]
  mk_consumer core; reg_hooks "$R" "$4"
  [ "${5:-yes}" = yes ] || find "$C/scripts/context/hooks" -type f -delete
  printf 'SessionStart\t%s\tscripts/context/hooks/session_start.sh\nPreToolUse\t%s\tscripts/context/hooks/session_start.sh\n' "$3" "$3" >"$C/config/ctx_hook_commands.tsv"
  run_cm check --root "$R"; eq "FU exact $1" "$2" "$RC"
}
exact_case "a declared form the tolerant parser cannot read is accepted when registered byte for byte" 0 'bash -c "{REL}/scripts/context/hooks/session_start.sh"' "bash -c \"$REL/scripts/context/hooks/session_start.sh\""
exact_case "the same form with one character changed is refused" 1 'bash -c "{REL}/scripts/context/hooks/session_start.sh"' "bash -c \"$REL/scripts/context/hooks/session_start.shx\""
exact_case "a declared form whose hook file is missing is refused" 1 'bash -c "{REL}/scripts/context/hooks/session_start.sh"' "bash -c \"$REL/scripts/context/hooks/session_start.sh\"" no
mk_consumer core; reg_hooks "$R" "bash -c \"$REL/scripts/context/hooks/session_start.sh\""; run_cm check --root "$R"
eq "FU exact: with no declaring table the same command is refused (the table is what makes it known)" 1 "$RC"
echo "== FU B2 list-item fences"
fence_case "a list fence closed at column 0: the unindented fence line opens a NEW block, the import is code" 1 '## INHERITED FROM %s/CLAUDE.md\n\n- ```\n  c\n```\n@%s/CLAUDE.md\n```\n'
fence_case "a list fence never closed, then dedented: the import is real" 0 '## INHERITED FROM %s/CLAUDE.md\n\n- ```\n  code\n\n@%s/CLAUDE.md\n'
fence_case "a list-like fence line indented 5 after a blank line is indented code, not a fence" 0 '## INHERITED FROM %s/CLAUDE.md\n\n     - ```\n@%s/CLAUDE.md\n'
fence_case "a list-like fence line indented 5 inside a paragraph is text, not a fence" 0 '## INHERITED FROM %s/CLAUDE.md\n\ntext\n     - ```\n@%s/CLAUDE.md\n'
fence_case "a list fence closed at 4 or more spaces past the item content stays open" 1 '## INHERITED FROM %s/CLAUDE.md\n\n- ```\n  c\n      ```\n  @%s/CLAUDE.md\n  ```\n'
fence_case "a fence inside a nested list item closed at the item content is closed" 0 '## INHERITED FROM %s/CLAUDE.md\n\n1. a\n   - ```\n     x\n     ```\n@%s/CLAUDE.md\n'
fence_case "a numbered-list fence closed at the item content is closed" 0 '## INHERITED FROM %s/CLAUDE.md\n\n1. ```\n   c\n   ```\n@%s/CLAUDE.md\n'
fence_case "a blank line inside a list fence does not end it" 1 '## INHERITED FROM %s/CLAUDE.md\n\n- ```\n  a\n\n  @%s/CLAUDE.md\n  ```\n'
echo "== FU R4 CRLF file, import on the last line without a line end, heading missing"
mk_consumer core; printf '# Mine\r\n@%s/CLAUDE.md' "$REL" >"$R/CLAUDE.md"; run_cm pin-full --root "$R"; eq "FU R4 pin-full: exit 0" 0 "$RC"
eq "FU R4 the inserted heading line ends in CRLF like the rest of the file" "$(printf '# Mine\r\n## INHERITED FROM %s/CLAUDE.md\r\n@%s/carriers/full/CLAUDE.full.md' "$REL" "$REL" | od -An -tx1 | tr -d ' \n')" "$(hex "$R/CLAUDE.md")"
echo "== FU R5 a project path holding a backslash"
mk_consumer core; reg_hooks "$R"; run_cm pin-full --root "$R"; NR="$SB/bk\\sl"; mv "$R" "$NR"
printf 'HELIX-CTX ACTIVE ts=%s project=%s\n' "$(date +%s)" "$NR" >"$SB/ev_bs"
run_cm check --root "$NR"; eq "FU R5 check on a pinned consumer under a backslash path: exit 0" 0 "$RC"
run_cm opt-in --root "$NR" --live-evidence "$SB/ev_bs"; eq "FU R5 opt-in under a backslash path accepts the evidence: exit 0" 0 "$RC"

echo "== F11"
run_cm --help; eq "F11 --help exits 0" 0 "$RC"; has "F11 --help prints the usage" "Usage" "$OUT"
run_cm check --help; eq "F11 check --help exits 0" 0 "$RC"

echo "RESULT: $pass passed, $fail failed, $skip skipped"
[ "$fail" -eq 0 ]
