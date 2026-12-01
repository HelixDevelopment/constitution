#!/usr/bin/env bash
# tests/install/test_setup_script.sh — suite for scripts/setup.sh BOOTSTRAP mode and scripts/install.sh.
#
# What is REAL here: the scripts under test, real git repositories (bare upstreams, projects, nested
# submodules) built under one mktemp -d sandbox, file:// remotes (no network, no secrets), the real
# codegraph/lumen are never reached (PATH is restricted).
# What is a LABELLED TEST FIXTURE (gate-logic tests, section 11.4.289(C)): the fixture constitution's
# scripts/setup.sh / update.sh / update_constitution.sh (they record their arguments), and the PATH-shimmed
# `codegraph` / `lumen` that record call order and arguments. They prove setup.sh calls them correctly; they
# do not prove codegraph or lumen work. The one test against the REAL constitution scripts is t22.
#
# Usage: bash tests/install/test_setup_script.sh            (all tests)
#        SETUP_TESTS="t06 t07" bash tests/install/test_setup_script.sh
#        SETUP_UNDER_TEST=/path/to/setup.sh ...    (mutation runner uses this)
# Exit 0 when every assertion passed.
T_NAME="setup-script"
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
SETUP="${SETUP_UNDER_TEST:-$REPO/scripts/setup.sh}"
INSTALL_SH="${INSTALL_UNDER_TEST:-$REPO/scripts/install.sh}"
new_sandbox
export NO_COLOR=1
BIN="$SB/bin"; mkdir -p "$BIN"
LOG="$SB/fixture.log"; : >"$LOG"
export HELIX_FIXTURE_LOG="$LOG"
# restricted PATH: system tools + our shim dir; the host's real codegraph / lumen are NOT on it
SAFE_PATH="$BIN:/usr/bin:/bin"
eq "control needle: real codegraph is not on the restricted PATH" "" "$(PATH="$SAFE_PATH" command -v codegraph || true)"
eq "control needle: real lumen is not on the restricted PATH" "" "$(PATH="$SAFE_PATH" command -v lumen || true)"
check "control needle: git is on the restricted PATH" env PATH="$SAFE_PATH" sh -c 'command -v git >/dev/null'

# ── fixtures ────────────────────────────────────────────────────────────
# mk_nested NAME — bare repo with one commit
mk_nested() {
  local n="$1" w="$SB/nest_$1.work"
  [ -d "$SB/nest_$n.git" ] && return 0
  git init -q "$w" && printf 'nested %s\n' "$n" >"$w/README" && git -C "$w" add README && git -C "$w" commit -q -m "nested $n" \
    && git clone -q --bare "$w" "$SB/nest_$n.git"
}
# mk_upstream NAME [update_sh] [update_const] [nogemini] — LABELLED TEST FIXTURE constitution
mk_upstream() {
  local name="$1"; shift; local f w="$SB/$name.work" b="$SB/$name.git" us=0 uc=0 ng=0
  for f in "$@"; do case "$f" in update_sh) us=1 ;; update_const) uc=1 ;; nogemini) ng=1 ;; esac; done
  mk_nested a; mk_nested b; mk_nested tp
  git init -q "$w" || return 1
  printf '# TEST FIXTURE constitution\n' >"$w/Constitution.md"
  local n; for n in CLAUDE AGENTS QWEN GEMINI; do
    [ "$n" = GEMINI ] && [ "$ng" = 1 ] && continue
    printf '# TEST FIXTURE %s.md\n' "$n" >"$w/$n.md"
  done
  mkdir -p "$w/scripts"
  cat >"$w/scripts/setup.sh" <<'EOF'
#!/usr/bin/env bash
# TEST FIXTURE hook installer (records its arguments; not the real scripts/setup.sh)
printf 'hooks-setup %s\n' "$*" >>"${HELIX_FIXTURE_LOG:-/dev/null}"
[ "${HELIX_FIXTURE_HOOK_FAIL:-0}" = 1 ] && exit 1
exit 0
EOF
  printf '#!/usr/bin/env bash\n# TEST FIXTURE\nexit 0\n' >"$w/scripts/post_update_hook.sh"
  if [ "$us" = 1 ]; then cat >"$w/scripts/update.sh" <<'EOF'
#!/usr/bin/env bash
# TEST FIXTURE update.sh (records its arguments; fast-forwards the submodule it lives in)
printf 'update.sh %s\n' "$*" >>"${HELIX_FIXTURE_LOG:-/dev/null}"
d="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[ "${HELIX_FIXTURE_UPDATE_RC:-0}" != 0 ] && exit "$HELIX_FIXTURE_UPDATE_RC"
git -C "$d" merge --ff-only --quiet origin/main
EOF
  fi
  if [ "$uc" = 1 ]; then cat >"$w/scripts/update_constitution.sh" <<'EOF'
#!/usr/bin/env bash
# TEST FIXTURE update_constitution.sh (records its arguments; fast-forwards the submodule it lives in)
printf 'update_constitution.sh %s\n' "$*" >>"${HELIX_FIXTURE_LOG:-/dev/null}"
d="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
git -C "$d" merge --ff-only --quiet origin/main
EOF
  fi
  cat >"$w/helix-deps.yaml" <<EOF
schema_version: 1
deps:
  - name: nest_a
    ssh_url: git@example.invalid:o/nest_a.git
    ref: main
    why: "fixture own-org dependency"
    layout: grouped
  - name: nest_b
    ssh_url: git@example.invalid:o/nest_b.git
    ref: main
    why: "fixture own-org dependency"
    layout: grouped
  - name: nest_tp
    ssh_url: git@example.invalid:o/nest_tp.git
    ref: main
    why: "fixture third-party dependency"
    layout: grouped
    third_party: true
    licence: MIT
EOF
  git -C "$w" -c protocol.file.allow=always submodule add -q "file://$SB/nest_a.git" submodules/nest_a >/dev/null 2>&1 || return 1
  git -C "$w" -c protocol.file.allow=always submodule add -q "file://$SB/nest_b.git" submodules/nest_b >/dev/null 2>&1 || return 1
  git -C "$w" -c protocol.file.allow=always submodule add -q "file://$SB/nest_tp.git" submodules/nest_tp >/dev/null 2>&1 || return 1
  git -C "$w" add -A && git -C "$w" commit -q -m "fixture constitution" || return 1
  git clone -q --bare "$w" "$b" || return 1
  git -C "$w" remote add origin "$b" 2>/dev/null; git -C "$w" fetch -q origin 2>/dev/null; git -C "$w" branch -q -u origin/main 2>/dev/null || true
}
advance_up() { # NAME — one more commit on main of the fixture upstream
  local w="$SB/$1.work"
  printf 'advance\n' >>"$w/Constitution.md"; git -C "$w" commit -q -am "advance" && git -C "$w" push -q "$SB/$1.git" HEAD:main
}
UP_F="$SB/up_full.git"; mk_upstream up_full update_sh update_const || { echo "fixture build failed"; exit 2; }
mk_upstream up_uc update_const || exit 2
mk_upstream up_none || exit 2
mk_upstream up_ng nogemini || exit 2
mk_upstream up_us update_sh || exit 2

# shims: LABELLED TEST FIXTURE codegraph / lumen
mk_shims() {
  cat >"$BIN/codegraph" <<'EOF'
#!/usr/bin/env bash
# TEST FIXTURE codegraph shim: records cwd + args, creates .codegraph on init, rc from FAKE_CODEGRAPH_RC
printf 'codegraph %s (cwd=%s)\n' "$*" "$(basename "$PWD")" >>"${HELIX_FIXTURE_LOG:-/dev/null}"
[ "$1" = init ] && mkdir -p .codegraph
exit "${FAKE_CODEGRAPH_RC:-0}"
EOF
  cat >"$BIN/lumen" <<'EOF'
#!/usr/bin/env bash
# TEST FIXTURE lumen shim: records cwd + args, rc from FAKE_LUMEN_RC
printf 'lumen %s (cwd=%s)\n' "$*" "$(basename "$PWD")" >>"${HELIX_FIXTURE_LOG:-/dev/null}"
exit "${FAKE_LUMEN_RC:-0}"
EOF
  chmod +x "$BIN/codegraph" "$BIN/lumen"
}
rm_shims() { rm -f -- "${BIN:?}/codegraph" "${BIN:?}/lumen"; }

# run_setup PROJECT ARGS... — the curl-pipe form: the script text on stdin of `bash -s --`, cwd = PROJECT
run_setup() {
  local p="$1"; shift
  OUT="$( cd "$p" && PATH="$SAFE_PATH" bash -s -- "$@" <"$SETUP" 2>&1 )"; RC=$?
}
run_setup_in() { # DIR ARGS... — same, cwd = DIR (a subdirectory)
  local d="$1"; shift
  OUT="$( cd "$d" && PATH="$SAFE_PATH" bash -s -- "$@" <"$SETUP" 2>&1 )"; RC=$?
}
NP_N=0
newp() { NP_N=$((NP_N + 1)); NEWP="$SB/proj$NP_N"; new_project "$NEWP" >/dev/null 2>&1; }
logc() { grep -c -- "$1" "$LOG" 2>/dev/null || true; }
has() { grep -qF -- "$1" <<<"$OUT"; }   # here-string, not a pipe: grep -q exiting early would SIGPIPE printf under pipefail
CARRIERS="CLAUDE.md AGENTS.md QWEN.md GEMINI.md"

# ── tests ───────────────────────────────────────────────────────────────
t01_fresh_install() {
  echo "t01 fresh project install"
  local p; newp; p="$NEWP"; : >"$LOG"; local head0; head0="$(git -C "$p" rev-parse HEAD)"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t01 exit 0" 0 "$RC"; has "SETUP VERDICT: OK" && ok "t01 verdict OK" || { nok "t01 verdict OK ($OUT)"; }
  check "t01 submodule checked out" test -f "$p/submodules/constitution/Constitution.md"
  check "t01 .gitmodules written" grep -q 'submodules/constitution' "$p/.gitmodules"
  eq "t01 gitlink in the index" 1 "$(git -C "$p" ls-files -s -- submodules/constitution | grep -c '^160000')"
  local f; for f in $CARRIERS; do
    check "t01 $f created" test -f "$p/$f"
    check "t01 $f has the inheritance heading" grep -qx "## INHERITED FROM submodules/constitution/$f" "$p/$f"
  done
  check "t01 CLAUDE.md has the @import line" grep -qx '@submodules/constitution/CLAUDE.md' "$p/CLAUDE.md"
  check "t01 AGENTS.md has the pointer line" grep -qxF '> Base agent rules: submodules/constitution/AGENTS.md' "$p/AGENTS.md"
  check "t01 nested own-org a initialised" test -e "$p/submodules/constitution/submodules/nest_a/.git"
  check "t01 nested own-org b initialised" test -e "$p/submodules/constitution/submodules/nest_b/.git"
  check "t01 third-party nested NOT initialised" test ! -e "$p/submodules/constitution/submodules/nest_tp/.git"
  eq "t01 hook installer called once with --project-root" 1 "$(grep -c "^hooks-setup --project-root $p\$" "$LOG")"
  eq "t01 nothing committed (HEAD unchanged)" "$head0" "$(git -C "$p" rev-parse HEAD)"
  eq "t01 no push possible/needed: project has no remote" "" "$(git -C "$p" remote)"
}
t02_idempotent() {
  echo "t02 idempotent second run"
  local p; newp; p="$NEWP"; run_setup "$p" --repo-url "$UP_F" --no-index; local rc1=$RC
  local s1; s1="$(project_state "$p")"; local c1; c1="$(cat "$p"/CLAUDE.md "$p"/AGENTS.md "$p"/QWEN.md "$p"/GEMINI.md | sha256sum)"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t02 first run ok" 0 "$rc1"; eq "t02 second run exit 0" 0 "$RC"
  eq "t02 project state unchanged by the second run" "$s1" "$(project_state "$p")"
  eq "t02 carrier bytes unchanged" "$c1" "$(cat "$p"/CLAUDE.md "$p"/AGENTS.md "$p"/QWEN.md "$p"/GEMINI.md | sha256sum)"
  has "unchanged" && ok "t02 second run reports unchanged" || nok "t02 second run reports unchanged"
}
t03_uptodate_no_update() {
  echo "t03 already installed and up to date: no update step"
  local p; newp; p="$NEWP"; run_setup "$p" --repo-url "$UP_F" --no-index; : >"$LOG"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t03 exit 0" 0 "$RC"; eq "t03 update.sh not called" 0 "$(logc '^update\.sh')"; eq "t03 update_constitution.sh not called" 0 "$(logc '^update_constitution\.sh')"
  has "up to date" && ok "t03 says up to date" || nok "t03 says up to date"
}
t04_behind_update_paths() {
  echo "t04 behind latest: update seam, three variants"
  local v p tip
  for v in up_full up_uc up_none up_us; do
    newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/$v.git" --no-index; : >"$LOG"
    advance_up "$v"; tip="$(git -C "$SB/$v.git" rev-parse main)"
    run_setup "$p" --repo-url "$SB/$v.git" --no-index
    eq "t04 $v exit 0" 0 "$RC"
    eq "t04 $v checkout moved to the upstream tip" "$tip" "$(git -C "$p/submodules/constitution" rev-parse HEAD)"
    case "$v" in
      up_full) eq "t04 $v used update.sh" 1 "$(logc '^update\.sh --project-root')"; eq "t04 $v did not need update_constitution.sh" 0 "$(logc '^update_constitution\.sh')" ;;
      up_us)   eq "t04 $v used update.sh" 1 "$(logc '^update\.sh --project-root')" ;;
      up_uc)   eq "t04 $v fell back to update_constitution.sh" 1 "$(logc '^update_constitution\.sh --project-root')" ;;
      up_none) eq "t04 $v used the built-in fast-forward (no script called)" 0 "$(( $(logc '^update') ))" ;;
    esac
    eq "t04 $v gitlink staged at the new tip" "$tip" "$(git -C "$p" ls-files -s -- submodules/constitution | awk '{print $2}')"
  done
  # update.sh rejecting the arguments (exit 2) falls through to update_constitution.sh
  newp; p="$NEWP"; run_setup "$p" --repo-url "$UP_F" --no-index; advance_up up_full; : >"$LOG"
  HELIX_FIXTURE_UPDATE_RC=2 run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t04 update.sh exit 2 falls back to update_constitution.sh" 1 "$(logc '^update_constitution\.sh')"
  # --force-update runs the seam even when up to date
  newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_full.git" --no-index; : >"$LOG"
  run_setup "$p" --repo-url "$SB/up_full.git" --no-index --force-update
  eq "t04 --force-update calls update.sh" 1 "$(logc '^update\.sh')"
  # a failing update is a blocked exit, no indexing
  newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_full.git" --no-index; advance_up up_full; mk_shims; : >"$LOG"
  HELIX_FIXTURE_UPDATE_RC=1 FAKE_X=1 run_setup "$p" --repo-url "$SB/up_full.git"
  eq "t04 failed update: exit 3" 3 "$RC"; eq "t04 failed update: no indexing" 0 "$(logc '^codegraph\|^lumen')"; rm_shims
}
t05_missing_files_only_existing_parents() {
  echo "t05 only parent files that exist are linked"
  local p; newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_ng.git" --no-index
  eq "t05 exit 0" 0 "$RC"; check "t05 CLAUDE.md created" test -f "$p/CLAUDE.md"; check "t05 QWEN.md created" test -f "$p/QWEN.md"
  check "t05 GEMINI.md NOT created (no parent in the constitution)" test ! -e "$p/GEMINI.md"
}
t06_prepend_preserves() {
  echo "t06 existing carrier without inheritance: block at the TOP, content kept byte for byte"
  local p; newp; p="$NEWP"
  printf '# My rules\n\nline two\nno trailing newline' >"$p/CLAUDE.md"
  printf '# agents\r\nwindows line\r\n' >"$p/AGENTS.md"
  : >"$p/QWEN.md"
  local sum_c sum_a; sum_c="$(sha256sum <"$p/CLAUDE.md")"; sum_a="$(sha256sum <"$p/AGENTS.md")"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t06 exit 0" 0 "$RC"
  eq "t06 CLAUDE.md first line is the block marker" '<!-- BEGIN helix-constitution-inheritance (written by setup.sh; keep this block) -->' "$(head -n1 "$p/CLAUDE.md")"
  local n; n="$(grep -n -m1 '^<!-- END helix-constitution-inheritance -->$' "$p/CLAUDE.md" | cut -d: -f1)"
  # block = lines 1..n plus one blank line
  eq "t06 CLAUDE.md original content intact below the block" "$sum_c" "$(tail -n +$((n + 2)) "$p/CLAUDE.md" | sha256sum)"
  n="$(grep -n -m1 '^<!-- END helix-constitution-inheritance -->$' "$p/AGENTS.md" | cut -d: -f1)"
  eq "t06 AGENTS.md (CRLF) original content intact below the block" "$sum_a" "$(tail -n +$((n + 2)) "$p/AGENTS.md" | sha256sum)"
  check "t06 empty QWEN.md got the block" grep -qx '## INHERITED FROM submodules/constitution/QWEN.md' "$p/QWEN.md"
  check "t06 content before the block does not exist (block is the first line)" test "$(head -c 4 "$p/AGENTS.md")" = '<!--'
}
t07_existing_inheritance_untouched() {
  echo "t07 existing inheritance anywhere: file untouched"
  local p; newp; p="$NEWP"
  printf '# Proj\n\n## INHERITED FROM constitution/CLAUDE.md\n\nAll rules apply.\n' >"$p/CLAUDE.md"
  printf '# Agents\nsome text\n@submodules/constitution/AGENTS.md\n' >"$p/AGENTS.md"
  printf 'This file extends submodules/constitution/QWEN.md unconditionally.\n' >"$p/QWEN.md"
  printf '<!-- BEGIN helix-constitution-inheritance (written by install_constitution.sh; keep this block) -->\n## INHERITED FROM submodules/constitution/GEMINI.md\n<!-- END helix-constitution-inheritance -->\n' >"$p/GEMINI.md"
  local s0; s0="$(cat "$p"/CLAUDE.md "$p"/AGENTS.md "$p"/QWEN.md "$p"/GEMINI.md | sha256sum)"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t07 exit 0" 0 "$RC"
  eq "t07 all four files byte-identical" "$s0" "$(cat "$p"/CLAUDE.md "$p"/AGENTS.md "$p"/QWEN.md "$p"/GEMINI.md | sha256sum)"
  # a file that merely MENTIONS the parent is not an inheritance
  local q; newp; q="$NEWP"; printf 'see constitution/CLAUDE.md for history\n' >"$q/CLAUDE.md"
  run_setup "$q" --repo-url "$UP_F" --no-index
  check "t07 a bare mention does not count: block added" grep -qx '## INHERITED FROM submodules/constitution/CLAUDE.md' "$q/CLAUDE.md"
}
t08_nongit() {
  echo "t08 not a git repository"
  local d="$SB/plain"; mkdir -p "$d"; printf 'x\n' >"$d/keep.txt"; local s0; s0="$(tree_fingerprint "$d")"
  run_setup "$d" --repo-url "$UP_F" --no-index
  eq "t08 refused with exit 3" 3 "$RC"; eq "t08 nothing changed" "$s0" "$(tree_fingerprint "$d")"; has "--init-git" && ok "t08 message names --init-git" || nok "t08 message names --init-git"
  run_setup "$d" --repo-url "$UP_F" --no-index --init-git
  eq "t08 --init-git: exit 0" 0 "$RC"; check "t08 --init-git: repository created" test -d "$d/.git"; check "t08 --init-git: submodule added" test -f "$d/submodules/constitution/Constitution.md"
}
t09_pipe_and_subdir() {
  echo "t09 curl-pipe style from a subdirectory; --dir"
  local p; newp; p="$NEWP"; mkdir -p "$p/a/b"
  run_setup_in "$p/a/b" --repo-url "$UP_F" --no-index
  eq "t09 exit 0 from a subdirectory" 0 "$RC"; check "t09 installed at the git root, not the subdirectory" test -f "$p/submodules/constitution/Constitution.md"
  check "t09 no stray files in the subdirectory" test -z "$(ls -A "$p/a/b")"
  local q; newp; q="$NEWP"; ( cd "$SB" && PATH="$SAFE_PATH" bash "$SETUP" --bootstrap --dir "$q" --repo-url "$UP_F" --no-index >/dev/null 2>&1 ); eq "t09 --dir works from elsewhere (file form)" 0 "$?"
  check "t09 --dir target installed" test -f "$q/submodules/constitution/Constitution.md"
}
t10_truncation() {
  echo "t10 truncated download executes nothing"
  local p; newp; p="$NEWP"; local s0; s0="$(project_state "$p")"
  local endline; endline="$(grep -n '^  exit "\$hs_rc"$' "$SETUP" | head -1 | cut -d: -f1)"; endline=$((endline + 1))   # the closing `fi`
  local total_ok=1 cuts=0 n bad=0 f="$SB/trunc.sh"
  # every 25th line boundary before the end of the dispatch, plus byte-level cuts and the two lines around it
  for n in $(seq 5 25 "$endline") $((endline - 4)) $((endline - 3)) $((endline - 2)) $((endline - 1)); do
    head -n "$n" "$SETUP" >"$f"; cuts=$((cuts + 1))
    (cd "$p" && PATH="$SAFE_PATH" bash -s -- --repo-url "$UP_F" --no-index <"$f" >/dev/null 2>&1)
    [ "$(project_state "$p")" = "$s0" ] || { bad=$((bad + 1)); echo "    changed after a $n-line cut"; }
  done
  local size; size="$(head -n "$((endline - 1))" "$SETUP" | wc -c)"
  for n in 1000 5000 20000 $((size / 2)) $((size - 40)) $((size - 3)) $((size - 1)); do
    head -c "$n" "$SETUP" >"$f"; cuts=$((cuts + 1))
    (cd "$p" && PATH="$SAFE_PATH" bash -s -- --repo-url "$UP_F" --no-index <"$f" >/dev/null 2>&1)
    [ "$(project_state "$p")" = "$s0" ] || { bad=$((bad + 1)); echo "    changed after a $n-byte cut"; }
  done
  eq "t10 $cuts cut points: project never changed" 0 "$bad"
  [ "$cuts" -ge 15 ] && ok "t10 enough cut points exercised ($cuts)" || nok "t10 only $cuts cut points"
  check "t10 a cut to the middle of the dispatch fails to parse (control: the cut script is invalid)" bash -c '! bash -n "$1" 2>/dev/null' _ "$f"
  # the complete script, for contrast, does change the project (control for the assertion above)
  run_setup "$p" --repo-url "$UP_F" --no-index; check "t10 control: the whole script does change the project" test "$(project_state "$p")" != "$s0"
}
t11_indexing() {
  echo "t11 codegraph / lumen"
  local p; newp; p="$NEWP"; rm_shims; : >"$LOG"
  run_setup "$p" --repo-url "$UP_F"
  eq "t11 tools absent: exit 0" 0 "$RC"; has "codegraph is not installed" && ok "t11 absent codegraph skipped with a message" || nok "t11 absent codegraph message"
  has "lumen is not installed" && ok "t11 absent lumen skipped with a message" || nok "t11 absent lumen message"
  eq "t11 no indexing calls recorded" 0 "$(logc '^codegraph\|^lumen')"
  mk_shims; : >"$LOG"; local q; newp; q="$NEWP"
  run_setup "$q" --repo-url "$UP_F"
  eq "t11 present: exit 0" 0 "$RC"
  local calls; calls="$(grep -E '^(codegraph|lumen)' "$LOG" | sed 's/(cwd=[^)]*)/(cwd=P)/')"
  eq "t11 call order and arguments" $'codegraph init . (cwd=P)\nlumen index . (cwd=P)' "$calls"
  grep -E '^(codegraph|lumen)' "$LOG" | grep -q "cwd=$(basename "$q")" && ok "t11 run in the project root" || nok "t11 run in the project root"
  : >"$LOG"; run_setup "$q" --repo-url "$UP_F"
  eq "t11 second run: sync because .codegraph exists" $'codegraph sync . (cwd=P)\nlumen index . (cwd=P)' "$(grep -E '^(codegraph|lumen)' "$LOG" | sed 's/(cwd=[^)]*)/(cwd=P)/')"
  local r; newp; r="$NEWP"; : >"$LOG"
  FAKE_CODEGRAPH_RC=1 run_setup "$r" --repo-url "$UP_F"
  eq "t11 failing codegraph: still exit 0" 0 "$RC"; has "codegraph init failed (exit 1)" && ok "t11 failure reported as a warning" || nok "t11 failure warning"
  eq "t11 failing codegraph: lumen still ran" 1 "$(logc '^lumen index')"
  has "OK-WITH-WARNINGS" || has "verdict:      OK" && ok "t11 summary shows the warning verdict" || nok "t11 summary verdict"
  local s; newp; s="$NEWP"; : >"$LOG"
  FAKE_LUMEN_RC=3 run_setup "$s" --repo-url "$UP_F"; eq "t11 failing lumen: exit 0" 0 "$RC"; has "lumen index failed (exit 3)" && ok "t11 lumen failure reported" || nok "t11 lumen failure reported"
  local t; newp; t="$NEWP"; : >"$LOG"; run_setup "$t" --repo-url "$UP_F" --no-index
  eq "t11 --no-index: no calls" 0 "$(logc '^codegraph\|^lumen')"
  rm_shims
}
t12_no_index_on_failed_verification() {
  echo "t12 verification failure: no indexing"
  mk_shims; : >"$LOG"; local p; newp; p="$NEWP"
  HELIX_FIXTURE_HOOK_FAIL=1 run_setup "$p" --repo-url "$UP_F"
  eq "t12 exit 5" 5 "$RC"; has "SETUP VERDICT: FAILED" && ok "t12 verdict FAILED" || nok "t12 verdict FAILED"
  eq "t12 codegraph not called" 0 "$(logc '^codegraph')"; eq "t12 lumen not called" 0 "$(logc '^lumen')"
  has "skipped: verification failed" && ok "t12 says why indexing was skipped" || nok "t12 skip reason"
  rm_shims
}
t13_dry_run() {
  echo "t13 dry-run changes nothing"
  mk_shims; : >"$LOG"; local p; newp; p="$NEWP"; local s0; s0="$(project_state "$p")"
  run_setup "$p" --repo-url "$UP_F" --dry-run
  eq "t13 fresh: exit 0" 0 "$RC"; eq "t13 fresh: project state unchanged" "$s0" "$(project_state "$p")"; eq "t13 fresh: git dir unchanged (no .gitmodules/modules)" 0 "$(ls "$p/.git" | grep -c '^modules$')"
  run_setup "$p" --repo-url "$UP_F" --no-index; advance_up up_full
  local s1; s1="$(project_state "$p")"; printf 'tail\n' >>"$p/CLAUDE.md"; sed -i '1,/^<!-- END/d' "$p/CLAUDE.md"; s1="$(project_state "$p")"
  : >"$LOG"; run_setup "$p" --repo-url "$UP_F" --dry-run
  eq "t13 installed: exit 0" 0 "$RC"; eq "t13 installed: project state unchanged (carrier would be amended, is not)" "$s1" "$(project_state "$p")"
  eq "t13 installed: no update script called" 0 "$(logc '^update')"; eq "t13 no indexing" 0 "$(logc '^codegraph\|^lumen')"
  has "DRY RUN" && ok "t13 output says DRY RUN" || nok "t13 DRY RUN banner"
  rm_shims
}
t14_no_secrets() {
  echo "t14 no secrets printed"
  local p; newp; p="$NEWP"
  GITHUB_TOKEN=ghp_SECRETSECRETSECRET123 ANTHROPIC_API_KEY=sk-SECRETSECRET456 OPENAI_API_KEY=sk-SECRETSECRET789 \
    run_setup "$p" --repo-url "$UP_F" --no-index
  printf '%s' "$OUT" | grep -q 'SECRETSECRET' && nok "t14 env secret printed" || ok "t14 env secrets not printed"
  local q; newp; q="$NEWP"
  run_setup "$q" --repo-url "https://user:hunter2PASSWORD@example.invalid/x.git" --no-index
  eq "t14 password URL refused (exit 2)" 2 "$RC"; printf '%s' "$OUT" | grep -q 'hunter2PASSWORD' && nok "t14 URL password printed" || ok "t14 URL password not printed"
  run_setup "$q" --repo-url "https://user:tok@example.invalid/x.git?token=QSECRET99" --no-index
  printf '%s' "$OUT" | grep -q 'QSECRET99' && nok "t14 query token printed" || ok "t14 query token not printed"
  check "t14 the script never reads or echoes credential variables" bash -c '! grep -nE "TOKEN|API_KEY|PASSWORD" "$1" | grep -vE "^[0-9]+:[[:space:]]*#|password|PASSWORD" | grep -q .' _ "$SETUP"
}
norm() { sed -E "s#$SB#SB#g; s#det[0-9]/proj#PROJ#g; s#proj[0-9]+#PROJ#g; s#\\b[0-9a-f]{7,40}\\b#SHA#g; s#helix-install-test\\.[A-Za-z0-9]+#TMP#g; s#\\.[A-Za-z.]+\\.helix\\.[A-Za-z0-9]+#TMPF#g"; }
t15_determinism() {
  echo "t15 determinism: three identical runs"
  local i out0="" cur
  for i in 1 2 3; do
    local p="$SB/det$i/proj"; mkdir -p "$SB/det$i"; new_project "$p" >/dev/null 2>&1
    run_setup "$p" --repo-url "$UP_F" --no-index; cur="$(printf '%s\nRC=%s\n' "$OUT" "$RC" | norm)"
    [ -z "$out0" ] && out0="$cur"
    [ "$cur" = "$out0" ] && ok "t15 run $i output identical to run 1 (normalised)" || { nok "t15 run $i differs"; diff <(printf '%s' "$out0") <(printf '%s' "$cur") | head -5; }
  done
}
t16_mirrors_offline() {
  echo "t16 mirror fallback and offline"
  local p; newp; p="$NEWP"
  run_setup "$p" --repo-url "$SB/does-not-exist.git" --repo-url "$UP_F" --no-index
  eq "t16 second URL used: exit 0" 0 "$RC"; has "not reachable" && ok "t16 unreachable first URL reported" || nok "t16 unreachable reported"
  check "t16 installed from the second URL" test -f "$p/submodules/constitution/Constitution.md"
  local q; newp; q="$NEWP"; run_setup "$q" --repo-url "$SB/nope1.git" --repo-url "$SB/nope2.git" --no-index
  eq "t16 no URL answers: exit 1" 1 "$RC"; eq "t16 nothing created" 0 "$(ls -A "$q" | grep -c -v '^README.md$\|^\.git$')"
  # offline with an existing install: break the remote, setup must only verify
  git -C "$p/submodules/constitution" remote set-url origin "$SB/gone.git"
  : >"$LOG"; run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t16 offline + installed: exit 0 (verify only)" 0 "$RC"; has "OFFLINE" && ok "t16 offline is reported" || nok "t16 offline reported"
  eq "t16 offline: no update attempted" 0 "$(logc '^update')"
}
t17_refuse_constitution_repo() {
  echo "t17 refuses to run inside the constitution repository itself"
  local d="$SB/constclone"; git clone -q "$UP_F" "$d" 2>/dev/null; local s0; s0="$(project_state "$d")"
  run_setup "$d" --no-index; eq "t17 exit 3" 3 "$RC"; eq "t17 nothing changed" "$s0" "$(project_state "$d")"
}
t18_modes() {
  echo "t18 mode selection"
  # a file inside a constitution checkout is hook mode: legacy help text, no bootstrap banner
  local out; out="$(cd "$SB" && bash "$SETUP" --help 2>&1)"
  printf '%s' "$out" | grep -q 'BOOTSTRAP MODE' && ok "t18 legacy --help documents both modes" || nok "t18 legacy --help documents both modes"
  out="$(cd "$SB" && bash "$SETUP" --bootstrap --help 2>&1)"
  printf '%s' "$out" | grep -q 'Exit codes: 0 ok' && ok "t18 --bootstrap --help prints the bootstrap help" || nok "t18 --bootstrap --help"
  out="$(cd "$SB" && bash "$SETUP" --bogus-flag 2>&1)"; local rc=$?
  eq "t18 hook mode: unknown flag exit 2 (legacy behaviour kept)" 2 "$rc"
  out="$(cd "$SB" && PATH="$SAFE_PATH" HELIX_SETUP_MODE=bootstrap bash "$SETUP" --bogus-flag 2>&1)"; rc=$?
  eq "t18 bootstrap: unknown flag exit 2" 2 "$rc"
  # a copy outside any constitution checkout is bootstrap mode
  cp "$SETUP" "$SB/lonely_setup.sh"; out="$(cd "$SB" && bash "$SB/lonely_setup.sh" --help 2>&1)"
  printf '%s' "$out" | grep -q 'Exit codes: 0 ok' && ok "t18 a downloaded copy defaults to bootstrap mode" || nok "t18 downloaded copy mode"
  out="$(cd "$SB" && bash "$SETUP" --version 2>&1)"; printf '%s' "$out" | grep -q 'bootstrap' && nok "t18 hook mode does not know --version (legacy rejects it)" || ok "t18 --version belongs to bootstrap only"
  # the entry refuses to run without its sentinel
  sed -n '1,/^# Dispatch\./p' "$SETUP" | sed '$d' >"$SB/defs_only.sh"
  out="$(bash -c '. "$1"; hs_main || echo rc=$?' _ "$SB/defs_only.sh" 2>&1)"
  printf '%s' "$out" | grep -q 'rc=64' && ok "t18 hs_main without the sentinel returns 64 and does nothing" || nok "t18 sentinel ($out)"
}
t19_existing_other_path() {
  echo "t19 constitution already installed at the legacy path"
  local p; newp; p="$NEWP"; git -C "$p" -c protocol.file.allow=always submodule add -q "file://$UP_F" constitution >/dev/null 2>&1
  git -C "$p" commit -q -m "add constitution"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t19 exit 0" 0 "$RC"; check "t19 no duplicate submodules/constitution created" test ! -e "$p/submodules/constitution"
  check "t19 carriers point at constitution/" grep -qx '## INHERITED FROM constitution/CLAUDE.md' "$p/CLAUDE.md"
}
t20_install_sh() {
  echo "t20 install.sh forwarder"
  local d="$SB/fwd"; mkdir -p "$d"; cp "$SETUP" "$d/setup.sh"; cp "$INSTALL_SH" "$d/install.sh"
  local out rc
  out="$(cd "$SB" && bash "$d/install.sh" --help 2>&1)"; rc=$?
  eq "t20 local forward: exit 0" 0 "$rc"; printf '%s' "$out" | grep -q 'Exit codes: 0 ok' && ok "t20 forwarded to setup.sh bootstrap help" || nok "t20 local forward"
  local p; newp; p="$NEWP"
  out="$(cd "$p" && PATH="$SAFE_PATH" bash "$d/install.sh" --repo-url "$UP_F" --no-index 2>&1)"; rc=$?
  eq "t20 local forward installs" 0 "$rc"; check "t20 forwarded run installed the submodule" test -f "$p/submodules/constitution/Constitution.md"
  # piped install.sh downloads setup.sh from the base URL (file://)
  local q; newp; q="$NEWP"; mkdir -p "$SB/served"; cp "$SETUP" "$SB/served/setup.sh"
  out="$(cd "$q" && PATH="$SAFE_PATH" HELIX_SETUP_BASE_URL="file://$SB/served" bash -s -- --repo-url "$UP_F" --no-index <"$INSTALL_SH" 2>&1)"; rc=$?
  eq "t20 piped: exit 0" 0 "$rc"; check "t20 piped: installed" test -f "$q/submodules/constitution/Constitution.md"
  # truncated download is rejected and nothing runs
  local r; newp; r="$NEWP"; local s0; s0="$(project_state "$r")"; head -c 6000 "$SETUP" >"$SB/served/setup.sh"
  out="$(cd "$r" && PATH="$SAFE_PATH" HELIX_SETUP_BASE_URL="file://$SB/served" bash -s -- --repo-url "$UP_F" --no-index <"$INSTALL_SH" 2>&1)"; rc=$?
  eq "t20 truncated download: exit 67" 67 "$rc"; eq "t20 truncated download: nothing ran" "$s0" "$(project_state "$r")"
  out="$(cd "$r" && PATH="$SAFE_PATH" HELIX_SETUP_BASE_URL="file://$SB/missing" bash -s -- --no-index <"$INSTALL_SH" 2>&1)"; rc=$?
  eq "t20 missing download: exit 67" 67 "$rc"
  # truncation of install.sh itself
  local n bad=0 tot; tot="$(wc -l <"$INSTALL_SH")"
  for n in 10 25 40 $((tot - 6)) $((tot - 4)) $((tot - 2)); do
    head -n "$n" "$INSTALL_SH" >"$SB/inst_cut.sh"; s0="$(project_state "$r")"
    (cd "$r" && PATH="$SAFE_PATH" HELIX_SETUP_BASE_URL="file://$SB/fwdsrv" bash -s -- --repo-url "$UP_F" --no-index <"$SB/inst_cut.sh" >/dev/null 2>&1)
    [ "$(project_state "$r")" = "$s0" ] || bad=$((bad + 1))
  done
  eq "t20 truncated install.sh never changes the project" 0 "$bad"
  check "t20 install.sh is executable in git" test "$(git -C "$REPO" ls-files -s scripts/install.sh | cut -c1-6)" = 100755
}
t21_table_parity() {
  echo "t21 mirror table equals the installer's table"
  local a b
  a="$(sed -n '/^hs_upstream_table()/,/^}/p' "$SETUP" | grep -oE "'[a-z-]+\|https[^']*'" | tr -d "'" | sort)"
  b="$(sed -n '/^hi_upstream_table()/,/^}/p' "$INSTALLER" | grep -oE "'[a-z-]+\|[^']*'" | tr -d "'" | awk -F'|' '{print $1"|"$3"|"$4}' | sort)"
  eq "t21 names, https and ssh URLs identical" "$b" "$a"
  [ -n "$a" ] && ok "t21 table not empty" || nok "t21 table empty"
}
t22_real_scripts() {
  echo "t22 against the REAL constitution scripts (hooks installer, helix-deps scaffold)"
  local d="$SB/real"; mkdir -p "$d"
  # the REAL repository at the commit under test, plus the working-tree setup.sh/install.sh on top
  _refuse_shallow "$REPO" "source repository" || { nok "t22 source repository shallow"; return; }
  _bounded_git clone -q --bare --no-recurse-submodules "$REPO" "$d/up.git" || { nok "t22 clone"; return; }
  git -C "$d/up.git" remote remove origin 2>/dev/null
  local under; under="$(git -C "$REPO" rev-parse --verify -q 'HEAD^{commit}')"; git -C "$d/up.git" update-ref refs/heads/main "$under"; git -C "$d/up.git" symbolic-ref HEAD refs/heads/main
  local p="$SB/realproj"; new_project "$p" >/dev/null 2>&1
  # The real hook installer wires user-level config (Jev, skills) and runs the constitution's own gates
  # against the commit under test: isolate HOME and switch the wiring off so the test never touches the host.
  mkdir -p "$SB/realhome"
  local R_ENV="HOME=$SB/realhome JEV_WIRING=off XDG_CONFIG_HOME=$SB/realhome/.config XDG_DATA_HOME=$SB/realhome/.local/share TYPESAFE_API_KEY= OPENROUTER_API_KEY= LLMCTL_API_KEY="
  real_run() { OUT="$( cd "$p" && env $R_ENV PATH="$SAFE_PATH" bash -s -- "$@" <"$SETUP" 2>&1 )"; RC=$?; }
  real_run --repo-url "$d/up.git" --skip-nested --no-index
  echo "$OUT" | tail -n 25 | sed 's/^/    | /'
  # The exit code is 0 (verdict OK) or 5 (verdict FAILED because the constitution's own post-update gates
  # report a problem in the commit under test). Either way the verdict line must agree with the exit code.
  case "$RC" in
    0) has "SETUP VERDICT: OK" && ok "t22 real run: exit 0 and verdict OK" || nok "t22 real run: exit 0 without verdict OK" ;;
    5) has "SETUP VERDICT: FAILED" && has "hook installer failed" && ok "t22 real run: exit 5 and the failing hook installer is reported" || nok "t22 real run: exit 5 without matching report" ;;
    *) nok "t22 real run: unexpected exit $RC" ;;
  esac
  local rc1="$RC"
  check "t22 helix-deps.yaml created by the real scaffold" test -f "$p/helix-deps.yaml"
  check "t22 real hooks installed (post-merge)" test -f "$p/.git/hooks/post-merge"
  check "t22 real constitution carries CLAUDE.md inheritance" grep -qx '@submodules/constitution/CLAUDE.md' "$p/CLAUDE.md"
  local s1; s1="$(project_state "$p")"; real_run --repo-url "$d/up.git" --skip-nested --no-index
  eq "t22 second real run: same exit as the first" "$rc1" "$RC"; eq "t22 second real run changes nothing" "$s1" "$(project_state "$p")"
}

ALL="t01_fresh_install t02_idempotent t03_uptodate_no_update t04_behind_update_paths t05_missing_files_only_existing_parents t06_prepend_preserves t07_existing_inheritance_untouched t08_nongit t09_pipe_and_subdir t10_truncation t11_indexing t12_no_index_on_failed_verification t13_dry_run t14_no_secrets t15_determinism t16_mirrors_offline t17_refuse_constitution_repo t18_modes t19_existing_other_path t20_install_sh t21_table_parity t22_real_scripts"
for t in $ALL; do
  short="${t%%_*}"
  if [ -n "${SETUP_TESTS:-}" ]; then case " $SETUP_TESTS " in *" $short "*) ;; *) continue ;; esac; fi
  "$t"
done
finish
