#!/usr/bin/env bash
# Purpose: install_cli_agent_plugins.sh must act ONLY on link paths it can prove are its own
#   (B1 user dangling links in .gemini/.qwen/prompts kept, B2 user symlink at a generated name kept,
#   B3 every target dir containment-checked, B4 user dangling */skills/<name> link kept).
#   Tree checksums of the project sandbox and of an outside decoy prove "untouched".
# Env: none. Exit 0 all pass. One mktemp sandbox, safe_rm_rf. Does not reassign HOME.
set -uo pipefail
real="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$real/scripts/lib/safe_rm.sh"
sb="$(mktemp -d)"; : "${sb:?}"
trap 'safe_rm_rf "$sb"' EXIT
# WIT-C02 (ownership wave 2 review r2, F5): the installer regenerates the command sets of the constitution it
# lives in (and unsets HELIX_ACTION_OUT_ROOT by design, layout test H3), so running it from the real tree rewrote
# the real tracked generated sets. Every installer run below uses this throw-away constitution copy instead.
here="$sb/const"; mkdir -p "$here/scripts" "$here/docs/guides"
cp -a "$real"/scripts/*.sh "$here/scripts/"; cp -a "$real/scripts/lib" "$real/scripts/hooks" "$here/scripts/"
# CON-655: skills are linked by the one link authority, so the throw-away constitution must carry it (without it the
# installer stops at "link authority missing" before it reaches the skill section).
cp -a "$real/scripts/agent_extensions" "$here/scripts/"
cp -a "$real/actions" "$real/plugins" "$real/skills" "$here/"
cp -a "$real/docs/guides/constitution_command_guide.md" "$here/docs/guides/"
fail=0; ck(){ if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi; }
tsum(){ ( cd "$1" && find . -mindepth 1 -type l -printf 'L %p -> %l\n' | LC_ALL=C sort; find . -mindepth 1 -type d | LC_ALL=C sort; find . -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum ) | sha256sum; }
inst(){ RC=0; HOME="$sb/home" bash "$here/scripts/install_cli_agent_plugins.sh" --no-plugin "$1" >"$sb/out" 2>&1 || RC=$?; }
mkdir -p "$sb/home" "$sb/decoy"; printf 'precious\n' > "$sb/decoy/keep.txt"
gen="$here/actions/generated/gemini"; one="$(ls "$gen"/*.toml | head -1)"; base="$(basename "$one")"

# R13_ONLY=1 runs only the round-13 section (the earlier sections spawn ~20 slow installer runs)
if [ -z "${R13_ONLY:-}" ]; then
# B1 + B4 + B2 in one project
p="$sb/p1"; mkdir -p "$p/.gemini/commands" "$p/.qwen/commands" "$p/prompts" "$p/.claude/skills" "$p/mine"
printf 'u\n' > "$p/mine/file"
ln -s "$p/gone" "$p/prompts/my_dangling.md"
ln -s "$p/gone" "$p/.gemini/commands/my_dangling.toml"
ln -s "$p/gone" "$p/.qwen/commands/my_dangling.toml"
ln -s "/x/skills/foo" "$p/.claude/skills/foo"
ln -s "$p/mine/file" "$p/.gemini/commands/$base"
inst "$p"
ck "B1 user dangling prompts link kept" "[ -L '$p/prompts/my_dangling.md' ]"
ck "B1 user dangling gemini link kept" "[ -L '$p/.gemini/commands/my_dangling.toml' ]"
ck "B1 user dangling qwen link kept" "[ -L '$p/.qwen/commands/my_dangling.toml' ]"
ck "B4 user dangling */skills/foo link kept" "[ \"\$(readlink '$p/.claude/skills/foo')\" = /x/skills/foo ]"
ck "B2 user symlink at generated name kept" "[ \"\$(readlink '$p/.gemini/commands/$base')\" = '$p/mine/file' ]"
ck "B2 user target file untouched" "[ \"\$(cat '$p/mine/file')\" = u ]"
ck "B2 refusal reported (rc non-zero or warn)" "grep -q 'left untouched' '$sb/out'"
# ours still wired + ours-dangling reaped
ck "own links wired (a different gemini cmd linked)" "[ \$(find '$p/.gemini/commands' -type l -name '*.toml' | wc -l) -gt 3 ]"
ln -s "$here/actions/generated/gemini/zz_removed.toml" "$p/.gemini/commands/zz_removed.toml"
ln -s "$here/skills/zz_removed_skill" "$p/.claude/skills/zz_removed_skill"
inst "$p"
ck "own dangling command link reaped" "[ ! -L '$p/.gemini/commands/zz_removed.toml' ]"
ck "own dangling skill link reaped" "[ ! -L '$p/.claude/skills/zz_removed_skill' ]"
ck "user dangling still kept after 2nd run" "[ -L '$p/prompts/my_dangling.md' ] && [ -L '$p/.claude/skills/foo' ]"
# B4 (reap must be dangling-only AND ownership-bound): a LIVE user alias into our skills dir, a LIVE foreign link and a
# dangling link whose target only shares our path as a string prefix must all survive a run. Kills a reap that drops
# the "dangling" test (it would delete live links) or loosens the ownership test (sibling prefix).
mkdir -p "$p/real_x"; echo keep > "$p/real_x/f"
ln -s "$here/skills/constitution" "$p/.claude/skills/user_live_alias"
ln -s "$p/real_x" "$p/.claude/skills/live_foreign"
ln -s "${here}_other/skills/zz" "$p/.claude/skills/sib_prefix"
ln -s "$one" "$p/.gemini/commands/my_live_alias.toml"   # live user alias into our generated dir (second reap, review R2-2)
inst "$p"
ck "B4 live user alias into our skills kept" "[ -L '$p/.claude/skills/user_live_alias' ] && [ \"\$(readlink '$p/.claude/skills/user_live_alias')\" = '$here/skills/constitution' ]"
ck "B4 live foreign link kept" "[ \"\$(readlink '$p/.claude/skills/live_foreign')\" = '$p/real_x' ] && [ -f '$p/real_x/f' ]"
ck "B4 sibling-prefix dangling link kept" "[ \"\$(readlink '$p/.claude/skills/sib_prefix')\" = '${here}_other/skills/zz' ]"
ck "B4 live user alias into our generated commands kept" "[ \"\$(readlink '$p/.gemini/commands/my_live_alias.toml')\" = '$one' ]"

# B3 every target dir symlinked outside the project: nothing written outside
for d in .gemini .qwen prompts .claude; do
  q="$sb/q_${d#.}"; mkdir -p "$q"; ln -s "$sb/decoy" "$q/$d"
  before="$(tsum "$sb/decoy")"
  inst "$q"
  ck "B3 $d symlinked outside: decoy untouched" "[ '$before' = \"\$(tsum '$sb/decoy')\" ]"
  ck "B3 $d symlinked outside: rc non-zero" "[ $RC -ne 0 ]"
done
# parent-level: .gemini real dir, commands symlinked outside
q="$sb/q_sub"; mkdir -p "$q/.gemini"; ln -s "$sb/decoy" "$q/.gemini/commands"
before="$(tsum "$sb/decoy")"; inst "$q"
ck "B3 .gemini/commands symlinked outside: decoy untouched" "[ '$before' = \"\$(tsum '$sb/decoy')\" ]"
# symlink INSIDE the project is fine
q="$sb/q_in"; mkdir -p "$q/real_g"; ln -s real_g "$q/.gemini"; inst "$q"
ck "B3 .gemini symlinked inside project ok" "[ -L '$q/real_g/commands/$base' ]"
# R1: a user link to a NON-skills, NON-generated constitution file at a generated name is left untouched
q="$sb/q_r1"; mkdir -p "$q/.gemini/commands"
ln -s "$here/docs/guides/constitution_command_guide.md" "$q/.gemini/commands/$base"
inst "$q"
ck "R1 user link to other constitution file kept" "[ \"\$(readlink '$q/.gemini/commands/$base')\" = '$here/docs/guides/constitution_command_guide.md' ]"
# R4: sibling-prefix (<project>-evil) must be refused and the sibling stays empty
q="$sb/q_r4"; mkdir -p "$q" "$sb/q_r4-evil"; ln -s "../q_r4-evil" "$q/.qwen"
inst "$q"
ck "R4 .qwen -> sibling-prefix dir: sibling empty" "[ -z \"\$(ls -A '$sb/q_r4-evil')\" ]"
ck "R4 .qwen -> sibling-prefix dir: rc non-zero" "[ $RC -ne 0 ]"
# F1: .claude symlinked outside must not receive settings.json(.bak) even via the standalone prefix installer
q="$sb/q_f1"; mkdir -p "$q"; ln -s "$sb/decoy" "$q/.claude"; before="$(tsum "$sb/decoy")"
RC=0; bash "$here/scripts/install_action_prefix.sh" "$q" >/dev/null 2>&1 || RC=$?
ck "F1 standalone install_action_prefix refuses outside .claude" "[ '$before' = \"\$(tsum '$sb/decoy')\" ] && [ $RC -ne 0 ]"
ck "final: decoy + home untouched" "[ \"\$(cat '$sb/decoy/keep.txt')\" = precious ] && [ ! -e '$sb/decoy/commands' ]"

fi
# ── Round-13 additions (review of 380e692) ──
PROD="$here/scripts/install_action_prefix.sh"
pfx(){ RC=0; "${@:2}" bash "$ACT" "$1" >"$sb/out" 2>&1 || RC=$?; }
ACT="$PROD"
nojq="$sb/nojq_bin"; mkdir -p "$nojq"
for t in bash python3 dirname readlink mkdir mktemp mv cp rm ls cat sed grep stat ln basename env id tr head wc find sort uname chmod touch sleep od; do
  w="$(command -v "$t" 2>/dev/null)" && ln -s "$w" "$nojq/$t"
done
# hck: like ck but counts failures in H1F (so the same case set can be replayed against mutated COPIES)
H1F=0; hck(){ if eval "$2"; then [ -n "${VERBOSE_H1-1}" ] && echo "PASS $1"; else [ -n "${VERBOSE_H1-1}" ] && echo "FAIL $1"; H1F=$((H1F+1)); fi; }
mjson(){ printf '{"outside":"%s"}\n' "$1"; }
# cases_h1 <tag>: hard links (readlink -m cannot see them) must never let an outside file be overwritten;
# outside fixtures are VALID JSON so a parse failure cannot mask a write-through; the project must also
# end up wired (rc 0 + hook present) so the rename path really ran.
cases_h1(){
  local tag="$1" mode what q out_f
  for mode in jq nojq; do
    for what in settings.json.bak settings.json.tmp settings.json; do
      q="$sb/${tag}_${mode}_${what//./_}"; mkdir -p "$q/.claude"; out_f="$sb/${tag}_out_${mode}_${what//./_}"
      mjson "$what" > "$out_f"; local want; want="$(cat "$out_f")"
      [ "$what" != settings.json ] && printf '{}\n' > "$q/.claude/settings.json"
      ln "$out_f" "$q/.claude/$what"
      if [ $mode = nojq ]; then pfx "$q" env PATH="$nojq"; else pfx "$q" env; fi
      hck "H1/$mode hard-linked $what: outside file unchanged" "[ \"\$(cat '$out_f')\" = '$want' ]"
      hck "H1/$mode hard-linked $what: project wired (rc 0 + hook)" "[ $RC -eq 0 ] && grep -q action_prefix_expand '$q/.claude/settings.json'"
    done
  done
}
cases_h1 h1
ck "H1 all cases (production script)" "[ $H1F -eq 0 ]"
# control: the no-jq (python fallback) path really works when nothing is hard-linked
q="$sb/h1_ctl"; mkdir -p "$q"; pfx "$q" env PATH="$nojq"
ck "H1 control: python fallback installs hook (rc 0)" "[ $RC -eq 0 ] && grep -q action_prefix_expand '$q/.claude/settings.json'"
# cp -al snapshot: hard-linked settings.json is NOT refused (every write is mktemp+rename); other link keeps old content
for mode in jq nojq; do
  q="$sb/cpal_$mode"; mkdir -p "$q/.claude"; printf '{"a":1}\n' > "$q/.claude/settings.json"; ln "$q/.claude/settings.json" "$sb/cpal_snap_$mode"
  if [ $mode = nojq ]; then pfx "$q" env PATH="$nojq"; else pfx "$q" env; fi
  ck "LC/$mode cp -al snapshot: rc 0, project wired" "[ $RC -eq 0 ] && grep -q action_prefix_expand '$q/.claude/settings.json'"
  ck "LC/$mode cp -al snapshot: other link keeps old content" "[ \"\$(cat '$sb/cpal_snap_$mode')\" = '{\"a\":1}' ]"
  ck "LC/$mode cp -al snapshot: warning on stderr" "grep -q 'more than one hard link' '$sb/out'"
done
# cases_mode <tag>: finding 1 (stat -L) + finding 4 (modes of new/existing files)
cases_mode(){
  local tag="$1" mode q m
  for mode in jq nojq; do
    q="$sb/${tag}_sym_$mode"; mkdir -p "$q/.claude"; printf '{}\n' > "$q/.claude/real_settings"; chmod 644 "$q/.claude/real_settings"
    ln -s real_settings "$q/.claude/settings.json"
    if [ $mode = nojq ]; then pfx "$q" env PATH="$nojq"; else pfx "$q" env; fi
    m="$(stat -L -c %a "$q/.claude/settings.json" 2>/dev/null)"
    hck "MODE/$mode symlinked settings.json -> 644 file: rc 0" "[ $RC -eq 0 ]"
    hck "MODE/$mode symlinked settings.json: not group/other-writable (got $m)" "[ '$m' = 644 ]"
    hck "MODE/$mode symlinked settings.json: replaced by a regular file" "[ ! -L '$q/.claude/settings.json' ] && [ -f '$q/.claude/settings.json' ]"
    hck "MODE/$mode symlinked settings.json: stderr warning names the symlink" "grep -q 'settings.json is a symlink' '$sb/out'"
    local um want_f want_d
    for um in 000:644:755 077:600:700 027:640:750 022:644:755; do
      IFS=: read -r um want_f want_d <<<"$um"
      q="$sb/${tag}_new_${mode}_$um"; mkdir -p "$q"
      if [ $mode = nojq ]; then ( umask "$um"; pfx "$q" env PATH="$nojq" ); else ( umask "$um"; pfx "$q" env ); fi
      hck "MODE/$mode umask $um: new settings.json is $want_f" "[ \"\$(stat -c %a '$q/.claude/settings.json')\" = $want_f ]"
      hck "MODE/$mode umask $um: new .bak is $want_f" "[ \"\$(stat -c %a '$q/.claude/settings.json.bak')\" = $want_f ]"
      hck "MODE/$mode umask $um: new .claude is $want_d (no group/other write)" "[ \"\$(stat -c %a '$q/.claude')\" = $want_d ]"
    done
    q="$sb/${tag}_old_$mode"; mkdir -p "$q/.claude"; printf '{}\n' > "$q/.claude/settings.json"; chmod 600 "$q/.claude/settings.json"
    if [ $mode = nojq ]; then pfx "$q" env PATH="$nojq"; else pfx "$q" env; fi
    hck "MODE/$mode existing 600 settings.json keeps 600" "[ \"\$(stat -c %a '$q/.claude/settings.json')\" = 600 ]"
  done
}
cases_mode md
ck "MODE all cases (production script)" "[ $H1F -eq 0 ]"
# finding 5 + round 14: anything but exactly ONE well-formed JSON object is REFUSED (clear message, no
# traceback, file byte-identical) on BOTH paths: invalid, array, empty, whitespace, multi-doc, null, bad hooks.
INV_BODIES=('not json {' '[1,2]' '' $'  \n\t\n' '{} {}' 'null' '{"hooks":"x"}' '{"hooks":null}' '{"hooks":{"UserPromptSubmit":"x"}}' '{"hooks":{"UserPromptSubmit":[1]}}' '{"hooks":{"UserPromptSubmit":[{"hooks":"x"}]}}' '{"hooks":{"UserPromptSubmit":[{"hooks":[1]}]}}')
cases_invalid(){
  local tag="$1" mode body q i
  for mode in jq nojq; do
    for i in "${!INV_BODIES[@]}"; do
      body="${INV_BODIES[$i]}"
      q="$sb/${tag}_bad_${mode}_$i"; mkdir -p "$q/.claude"; printf '%s' "$body" > "$q/.claude/settings.json"; cp "$q/.claude/settings.json" "$q/orig"
      if [ $mode = nojq ]; then pfx "$q" env PATH="$nojq"; else pfx "$q" env; fi
      hck "INVALID/$mode #$i: rc non-zero" "[ $RC -ne 0 ]"
      hck "INVALID/$mode #$i: settings.json byte-identical" "cmp -s '$q/orig' '$q/.claude/settings.json'"
      hck "INVALID/$mode #$i: clear REFUSED message, no traceback, no 'wired'" "grep -q REFUSED '$sb/out' && ! grep -q Traceback '$sb/out' && ! grep -q 'wired UserPromptSubmit' '$sb/out'"
    done
  done
  # nit 5: settings.json is a directory: early clear refusal, no hard-link warning, no seed leftover
  for mode in jq nojq; do
    q="$sb/${tag}_dir_$mode"; mkdir -p "$q/.claude/settings.json"
    if [ $mode = nojq ]; then pfx "$q" env PATH="$nojq"; else pfx "$q" env; fi
    hck "DIR/$mode settings.json directory: rc 1" "[ $RC -eq 1 ]"
    hck "DIR/$mode settings.json directory: clear message, no hard-link warning" "grep -q 'is a directory (or a symlink to one) - REFUSED' '$sb/out' && ! grep -q 'hard link' '$sb/out'"
    hck "DIR/$mode settings.json directory: still a directory, no leftover files" "[ -d '$q/.claude/settings.json' ] && [ -z \"\$(ls -A '$q/.claude' | grep -v '^settings.json\$')\" ]"
  done
}
cases_invalid inv
ck "INVALID all cases (production script)" "[ $H1F -eq 0 ]"
# SDR: model a path swap AFTER the readlink -m containment loop (TOCTOU) with a lying readlink that
# answers -m lexically; only the later pwd -P check (settings_dir_real) can then stop a write outside.
cases_sdr(){
  local tag="$1" fb q; fb="$sb/${tag}_fakebin"
  mkdir -p "$fb"; ln -sf "$(command -v readlink)" "$fb/real_readlink"
  printf '#!/bin/sh\nif [ "$1" = -m ]; then shift; [ "$1" = -- ] && shift; printf "%%s\\n" "$1"; exit 0; fi\nexec "$(dirname "$0")/real_readlink" "$@"\n' > "$fb/readlink"; chmod +x "$fb/readlink"
  q="$sb/${tag}_sdr"; mkdir -p "$q" "$sb/${tag}_sdr_out"; ln -s "$sb/${tag}_sdr_out" "$q/.claude"
  pfx "$q" env PATH="$fb:$PATH"
  hck "SDR lying readlink, .claude -> outside: rc non-zero" "[ $RC -ne 0 ]"
  hck "SDR lying readlink, .claude -> outside: nothing written outside" "[ -z \"\$(ls -A '$sb/${tag}_sdr_out')\" ]"
}
cases_sdr sdr
ck "SDR all cases (production script)" "[ $H1F -eq 0 ]"

# cases_f <tag>: round-15 (review of 4d39b88): python number fidelity + strict output, NaN/Infinity/BOM
# refusal on both paths, .bak order + original-preserving, 0444, deep nesting, signal cleanup, spaced hook path.
cases_f(){
  local tag="$1" mode q i body tok fb sg
  for mode in jq nojq; do
    mp(){ if [ $mode = nojq ]; then pfx "$1" env PATH="$nojq"; else pfx "$1" env; fi; }
    # NaN / Infinity / BOM refused (rc!=0, byte-identical, REFUSED, no .bak created by a refused run)
    i=0
    for body in '{"a":NaN}' '{"a":Infinity}' '{"a":-Infinity}' $'\xef\xbb\xbf{}'; do
      i=$((i+1)); q="$sb/${tag}_nf_${mode}_$i"; mkdir -p "$q/.claude"; printf '%s' "$body" > "$q/.claude/settings.json"; cp "$q/.claude/settings.json" "$q/orig"
      mp "$q"
      hck "F-NF/$mode #$i: rc!=0, unchanged, REFUSED" "[ $RC -ne 0 ] && cmp -s '$q/orig' '$q/.claude/settings.json' && grep -q REFUSED '$sb/out' && ! grep -q Traceback '$sb/out'"
      hck "F-BAK/$mode #$i: refused run creates no .bak" "[ ! -e '$q/.claude/settings.json.bak' ]"
    done
    # refused run never clobbers a good existing .bak
    q="$sb/${tag}_bakkeep_$mode"; mkdir -p "$q/.claude"; printf '{"good":"bak"}\n' > "$q/.claude/settings.json.bak"; printf 'not json {' > "$q/.claude/settings.json"
    mp "$q"
    hck "F-BAK/$mode refused run keeps existing .bak" "[ $RC -ne 0 ] && [ \"\$(cat '$q/.claude/settings.json.bak')\" = '{\"good\":\"bak\"}' ]"
    # original-preserving: 1st run backs up the pre-install file, later runs never overwrite it
    q="$sb/${tag}_bakorig_$mode"; mkdir -p "$q/.claude"; printf '{"orig":1}\n' > "$q/.claude/settings.json"
    mp "$q"; hck "F-BAK/$mode first run ok + .bak is the original" "[ $RC -eq 0 ] && [ \"\$(cat '$q/.claude/settings.json.bak')\" = '{\"orig\":1}' ]"
    printf '{"second":2}\n' > "$q/.claude/settings.json"; mp "$q"
    hck "F-BAK/$mode repeated success keeps the FIRST original .bak" "[ $RC -eq 0 ] && [ \"\$(cat '$q/.claude/settings.json.bak')\" = '{\"orig\":1}' ] && grep -q second '$q/.claude/settings.json'"
    # 0444 settings.json is rewritten and keeps its mode
    q="$sb/${tag}_ro_$mode"; mkdir -p "$q/.claude"; printf '{}\n' > "$q/.claude/settings.json"; chmod 444 "$q/.claude/settings.json"
    mp "$q"; hck "F-RO/$mode 0444 settings.json: wired, mode stays 444" "[ $RC -eq 0 ] && grep -q action_prefix_expand '$q/.claude/settings.json' && [ \"\$(stat -c %a '$q/.claude/settings.json')\" = 444 ]"
    # very deep nesting: REFUSED on both paths, no traceback, unchanged
    q="$sb/${tag}_deep_$mode"; mkdir -p "$q/.claude"; python3 -c "open('$q/.claude/settings.json','w').write('{\"x\":'+'['*200000+']'*200000+'}')"; cp "$q/.claude/settings.json" "$q/orig"
    mp "$q"; hck "F-DEEP/$mode: rc!=0, REFUSED, no traceback, unchanged" "[ $RC -ne 0 ] && grep -q REFUSED '$sb/out' && ! grep -q Traceback '$sb/out' && cmp -s '$q/orig' '$q/.claude/settings.json'"
  done
  # dangling .bak symlink (inside the project): replaced by a regular file, never written through
  for mode in jq nojq; do
    q="$sb/${tag}_dbak_$mode"; mkdir -p "$q/.claude"; printf '{"orig":1}\n' > "$q/.claude/settings.json"; ln -s "$q/dangling_target" "$q/.claude/settings.json.bak"
    mp "$q"
    hck "F-BAK/$mode dangling .bak symlink: replaced by a regular file, target not created" "[ $RC -eq 0 ] && [ ! -L '$q/.claude/settings.json.bak' ] && [ -f '$q/.claude/settings.json.bak' ] && [ ! -e '$q/dangling_target' ]"
  done
  # python number fidelity: tokens survive textually, output is strict JSON (no Infinity/NaN), existing content kept
  q="$sb/${tag}_num"; mkdir -p "$q/.claude"
  printf '{"big":1e400,"small":1e-400,"p":1.0000000000000000001,"e":1.5e3,"i":123456789012345678901234567890,"z":-0.0,"s":"1e400"}\n' > "$q/.claude/settings.json"
  pfx "$q" env PATH="$nojq"
  for tok in '"big": 1e400' '"small": 1e-400' '"p": 1.0000000000000000001' '"e": 1.5e3' '"i": 123456789012345678901234567890' '"z": -0.0' '"s": "1e400"'; do
    hck "F-NUM/python keeps token $tok" "grep -qF '$tok' '$q/.claude/settings.json'"
  done
  hck "F-NUM/python: rc 0, wired, strict JSON" "[ $RC -eq 0 ] && grep -q action_prefix_expand '$q/.claude/settings.json' && python3 -c \"import json,sys; json.loads(open(sys.argv[1]).read(), parse_constant=lambda c: (_ for _ in ()).throw(ValueError(c)))\" '$q/.claude/settings.json'"
  # signal cleanup: a TERM (jq path) / INT (python path) arriving after the temp file exists leaves no temp files
  fb="$sb/${tag}_sigjq"; mkdir -p "$fb"
  printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = -s ] && exec %s "$@"; done\n%s "$@"; rc=$?; kill -$SIGN $PPID; exit $rc\n' "$(command -v jq)" "$(command -v jq)" > "$fb/jq"; chmod +x "$fb/jq"
  sg="$sb/${tag}_sigpy"; mkdir -p "$sg"; cp -a "$nojq/." "$sg/"; rm -f "$sg/python3"
  printf '#!/bin/sh\n%s "$@"; rc=$?; kill -$SIGN $PPID; exit $rc\n' "$(command -v python3)" > "$sg/python3"; chmod +x "$sg/python3"
  q="$sb/${tag}_sig_jq"; mkdir -p "$q/.claude"; printf '{"keep":1}\n' > "$q/.claude/settings.json"
  pfx "$q" env PATH="$fb:$PATH" SIGN=TERM
  hck "F-SIG/jq TERM: rc 143, no temp files, settings unchanged" "[ $RC -eq 143 ] && [ -z \"\$(ls -A '$q/.claude' | grep '^\\.settings\\.')\" ] && [ \"\$(cat '$q/.claude/settings.json')\" = '{\"keep\":1}' ]"
  q="$sb/${tag}_sig_py"; mkdir -p "$q/.claude"; printf '{"keep":1}\n' > "$q/.claude/settings.json"
  pfx "$q" env PATH="$sg" SIGN=INT
  hck "F-SIG/python INT: rc 130, no temp files, settings unchanged" "[ $RC -eq 130 ] && [ -z \"\$(ls -A '$q/.claude' | grep '^\\.settings\\.')\" ] && [ \"\$(cat '$q/.claude/settings.json')\" = '{\"keep\":1}' ]"
  # spaced / quoted constitution path: the stored hook command must run under sh -c (not rc 127)
  for mode in jq nojq; do
    local r="$sb/${tag}_sp_$mode/it's a dir/const" c
    mkdir -p "$r/scripts/hooks" "$sb/${tag}_sp_$mode/proj"
    cp "$ACT" "$r/scripts/install_action_prefix.sh"; cp "$here/scripts/hooks/action_prefix_expand.sh" "$r/scripts/hooks/"; cp "$here/scripts/action_prefix_lib.sh" "$r/scripts/"
    q="$sb/${tag}_sp_$mode/proj"
    if [ $mode = nojq ]; then RC=0; env PATH="$nojq" bash "$r/scripts/install_action_prefix.sh" "$q" >"$sb/out" 2>&1 || RC=$?; else RC=0; bash "$r/scripts/install_action_prefix.sh" "$q" >"$sb/out" 2>&1 || RC=$?; fi
    c="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['hooks']['UserPromptSubmit'][0]['hooks'][0]['command'])" "$q/.claude/settings.json" 2>/dev/null)"
    local hrc=0; ( cd "$q" && printf '{}' | sh -c "$c" >"$sb/hookout" 2>&1 ) || hrc=$?
    hck "F-SPACE/$mode: install rc 0 and stored command runs under sh -c (hook rc $hrc)" "[ $RC -eq 0 ] && [ $hrc -eq 0 ] && ! grep -qi 'not found\|syntax error' '$sb/hookout'"
  done
}
cases_f f15
ck "F15 all cases (production script)" "[ $H1F -eq 0 ]"
# ── mutants (on COPIES in a mini constitution root; production code is never altered) ──
mkmut(){ # <name> <python-snippet operating on s> ; creates $sb/mut_<name>/scripts/...
  local r="$sb/mut_$1"; mkdir -p "$r/scripts/hooks"; cp "$here/scripts/hooks/action_prefix_expand.sh" "$r/scripts/hooks/"
  python3 - "$PROD" "$r/scripts/install_action_prefix.sh" "$2" <<'PYEOF' || return 1
import sys
s=open(sys.argv[1]).read(); orig=s
ns={'s':s}; exec(sys.argv[3],ns); s=ns['s']
if s==orig: sys.exit(3)
open(sys.argv[2],'w').write(s)
PYEOF
}
run_mut(){ # <name> ; replay all case sets against the mutant; killed if any case fails
  local name="$1"; ACT="$sb/mut_$name/scripts/install_action_prefix.sh"
  H1F=0; VERBOSE_H1=""; cases_h1 "mh_$name"; cases_mode "mm_$name"; cases_invalid "mi_$name"; cases_sdr "ms_$name"; cases_f "mf_$name"; VERBOSE_H1=1; ACT="$PROD"
  [ $H1F -gt 0 ]
}
declare -A MUT
MUT[LC]='s=s.replace("hard link; it is replaced by a new file (rename), the other links keep the old content\" >&2","hard link REFUSED\" >&2; exit 1")'
MUT[MV]='s=s.replace("mv -f -- \"$NEW_TMP\" \"$settings\" || exit 1","cat \"$NEW_TMP\" > \"$settings\" || exit 1")'
MUT[BAK]='s=s.replace("cp -f -- \"$settings\" \"$_bak\" && chmod \"$new_mode\" \"$_bak\" && mv -f -- \"$_bak\" \"$settings.bak\"","cp -f -- \"$settings\" \"$settings.bak\"")'
MUT[BAKORIG]='s=s.replace("if [ ! -e \"$settings.bak\" ]; then","if true; then")'
MUT[BAKORDER]='s=s.replace("if command -v jq >/dev/null 2>&1; then\n  merge_with_jq","cp -f -- \"$settings\" \"$settings.bak\"\nif command -v jq >/dev/null 2>&1; then\n  merge_with_jq")'
MUT[TRAP]='s=s.replace("trap cleanup EXIT\ntrap \x27exit 143\x27 TERM\ntrap \x27exit 130\x27 INT\n","")'
MUT[QUOTE]='s=s.replace("*[!A-Za-z0-9_@%+=:,./-]*) hook_cmd","*[!A-Za-z0-9_@%+=:,./-]X*) hook_cmd")'
MUT[PYNUM]='s=s.replace("parse_float=num, parse_int=num, ","")'
MUT[PYNAN]='s=s.replace("raise ValueError(\"%s is not valid JSON\" % name)","return 0").replace("if back != data:","if False:")'
MUT[BOM]='s=s.replace("= \"efbbbf\" ]; then","= \"zzzz\" ]; then")'
MUT[JQNAN]='s=s.replace("and (.[0] | nonfinite | not)","")'
MUT[STAT]='s=s.replace("settings_mode=\"$(stat -L -c","settings_mode=\"$(stat -c")'
MUT[SDR]='s=s.replace("  \"$proj_real\"/*) ;;\n  *) echo \"install_action_prefix: $settings_dir resolves outside the project — REFUSED\" >&2; exit 1 ;;","  *) ;;")'
MUT[PYVAL]='s=s.replace("except Exception as exc:\n        refuse(\"is not exactly one valid JSON document (%s)\" % exc)","except Exception as exc:\n        data = {}")'
MUT[PYNULL]='s=s.replace("if not isinstance(data, dict):\n        refuse(\"top level is not an object\")","if data is None:\n        data = {}\n    if not isinstance(data, dict):\n        refuse(\"top level is not an object\")")'
MUT[PYHOOKS]='s=s.replace("if not isinstance(hooks, dict):\n        refuse(","if False:\n        refuse(").replace("refuse(\"could not be processed (%s)\" % exc)","pass")'
MUT[JQNOVAL]='s=s.replace("if ! jq -s -e \"$JQ_VALID\"","if false && jq -s -e \"$JQ_VALID\"").replace("     && jq -s -e --arg cmd \"$hook_cmd\" \x27length == 1 and (.[0] | type) == \"object\" and ([.[0].hooks.UserPromptSubmit[]?.hooks[]? | .command] | any(. == $cmd))\x27 \"$NEW_TMP\" >/dev/null 2>&1\n","\n")'
MUT[JQMULTI]='s=s.replace("length == 1 and (.[0] | valid) and","all(.[]; valid) and").replace("     && jq -s -e --arg cmd \"$hook_cmd\" \x27length == 1 and (.[0] | type) == \"object\" and ([.[0].hooks.UserPromptSubmit[]?.hooks[]? | .command] | any(. == $cmd))\x27 \"$NEW_TMP\" >/dev/null 2>&1\n","\n")'
MUT[JQNULL]='s=s.replace("length == 1 and (.[0] | valid) and","length == 1 and ((.[0] == null) or (.[0] | valid)) and")'
MUT[JQHOOKS]='s=s.replace("length == 1 and (.[0] | valid) and (.[0] | nonfinite | not)\x27","length == 1 and (.[0] | type) == \"object\" and (.[0] | nonfinite | not)\x27")'
MUT[MODE]='s=s.replace("& ~022 )))","))) ")'
MUT[SYM]='s=s.replace("$settings is a symlink;","$settings is a link;")'
MUT[DIR]='s=s.replace("if [ -d \"$settings\" ]; then\n  echo \"install_action_prefix: $settings is a directory","if false; then\n  echo \"install_action_prefix: $settings is a directory")'
for name in LC MV BAK BAKORIG BAKORDER TRAP QUOTE PYNUM PYNAN BOM JQNAN STAT SDR PYVAL PYNULL PYHOOKS JQNOVAL JQMULTI JQNULL JQHOOKS MODE SYM DIR; do
  if mkmut "$name" "${MUT[$name]}"; then
    ck "MUTANT $name is killed by the suite" "run_mut $name"
  else
    ck "MUTANT $name could not be built (BROKEN mutant)" "false"
  fi
done
# combined LC+JQ: refusal removed AND write-through
if mkmut LCJQ "${MUT[LC]}; ${MUT[MV]}"; then ck "MUTANT LC+JQ is killed by the suite" "run_mut LCJQ"; else ck "MUTANT LC+JQ BROKEN" "false"; fi
# M1: dangling .tmp symlink pointing outside must be refused, nothing created outside
q="$sb/m1"; mkdir -p "$q/.claude"; ln -s "$sb/m1_outside_new" "$q/.claude/settings.json.tmp"
pfx "$q" env
ck "M1 dangling .tmp -> outside: rc 1" "[ $RC -eq 1 ]"
ck "M1 dangling .tmp -> outside: nothing created outside" "[ ! -e '$sb/m1_outside_new' ]"
# M4: standalone prefix installer, .claude -> sibling-prefix dir
q="$sb/m4"; mkdir -p "$q" "$sb/m4-evil"; ln -s "../m4-evil" "$q/.claude"
pfx "$q" env
ck "M4 .claude -> sibling-prefix: sibling empty" "[ -z \"\$(ls -A '$sb/m4-evil')\" ]"
ck "M4 .claude -> sibling-prefix: rc non-zero" "[ $RC -ne 0 ]"
# M2: link_skills first check, .claude -> sibling-prefix dir
q="$sb/m2"; mkdir -p "$q" "$sb/m2-evil"; ln -s "../m2-evil" "$q/.claude"
inst "$q"
ck "M2 link_skills .claude -> sibling-prefix: sibling empty" "[ -z \"\$(ls -A '$sb/m2-evil')\" ]"
# H3: an ambient HELIX_ACTION_OUT_ROOT must not redirect generated output
q="$sb/h3"; mkdir -p "$q"; RC=0
HOME="$sb/home" HELIX_ACTION_OUT_ROOT="$sb/h3_redirect" bash "$here/scripts/install_cli_agent_plugins.sh" --no-plugin "$q" >"$sb/out" 2>&1 || RC=$?
ck "H3 installer ignores ambient HELIX_ACTION_OUT_ROOT (installer)" "[ ! -e '$sb/h3_redirect' ]"
RC=0; HELIX_ACTION_OUT_ROOT="$sb/h3_redirect2" bash "$here/scripts/install_action_prefix.sh" "$q" >/dev/null 2>&1 || RC=$?
ck "H3 installer ignores ambient HELIX_ACTION_OUT_ROOT (prefix)" "[ ! -e '$sb/h3_redirect2' ]"
exit $fail
