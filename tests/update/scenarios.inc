# (sourced helper; deliberately no shebang and no .sh extension: not a test entry point for the full-suite census)
# tests/update/scenarios.inc — behavioural scenarios for scripts/update.sh (sourced by test_update.sh and the
# mutation runner). Each sc_* function builds its own sandbox with real git repositories (see common.inc) and
# returns by incrementing T_PASS / T_FAIL. LIVE-class (§11.4.289): real git, real repositories, no doubles.
# shellcheck disable=SC2034

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
sc_fresh_behind() { # integration: a fresh clone behind its remote is updated
  mkworld; advance main root.txt "root v2" "root: v2"
  local pre; pre=$(head_of "$W"); run_upd
  eq "fresh_behind: exit 0" 0 "$RC"
  has "fresh_behind: root UPDATED" "UPDATED" "$OUT"
  eq "fresh_behind: root file is v2" "root v2" "$(cat "$W/root.txt")"
  eq "fresh_behind: HEAD equals remote main" "$(git -C "$R/main.git" rev-parse main)" "$(head_of "$W")"
  check "fresh_behind: HEAD moved" test "$pre" != "$(head_of "$W")"
  has "fresh_behind: result line" "RESULT: OK" "$OUT"
}
sc_nested() { # e2e: nested submodules updated recursively, third-party stays pinned
  mkworld; advance own own.txt "own v2" "own: v2"; advance deep deep.txt "deep v2" "deep: v2"; advance third third.txt "third v2" "third: v2"
  local tpre; tpre=$(head_of "$W/vendor/third"); run_upd
  eq "nested: exit 0" 0 "$RC"
  eq "nested: own at remote main" "$(git -C "$R/own.git" rev-parse main)" "$(head_of "$W/own")"
  eq "nested: own/deep at remote main (depth 2)" "$(git -C "$R/deep.git" rev-parse main)" "$(head_of "$W/own/deep")"
  eq "nested: third-party stays at pinned commit" "$tpre" "$(head_of "$W/vendor/third")"
  has "nested: third-party reported at pinned" "third-party, at pinned" "$OUT"
  has "nested: pointer report names own" "own: recorded" "$OUT"
  has "nested: pointer report names own/deep" "own/deep: recorded" "$OUT"
  eq "nested: own submodule content" "own v2" "$(cat "$W/own/own.txt")"
}
sc_rebase_local() { # local commits go back on top of the new upstream
  mkworld; advance main root.txt "root v2" "root: v2"
  cf "$W" local.txt "mine" "local: work"
  advance own own.txt "own v2" "own: v2"; cf "$W/own" ownlocal.txt "mine too" "own local"
  local lroot lown; run_upd
  eq "rebase_local: exit 0" 0 "$RC"
  has "rebase_local: REBASED reported" "REBASED" "$OUT"
  eq "rebase_local: root has upstream change" "root v2" "$(cat "$W/root.txt")"
  eq "rebase_local: root keeps local file" "mine" "$(cat "$W/local.txt")"
  eq "rebase_local: local commit sits on remote tip" "$(git -C "$R/main.git" rev-parse main)" "$(git -C "$W" rev-parse HEAD~1)"
  eq "rebase_local: own (detached) rebased too" "$(git -C "$R/own.git" rev-parse main)" "$(git -C "$W/own" rev-parse HEAD~1)"
  eq "rebase_local: own local file kept" "mine too" "$(cat "$W/own/ownlocal.txt")"
  has "rebase_local: mentions 1 local commit" "1 commit local" "$OUT"
}
sc_dirty_autostash() { # uncommitted tracked change is preserved
  mkworld; advance main root.txt "root v2" "root: v2"
  printf 'dirty edit\n' >"$W/shared.txt"
  run_upd
  eq "dirty: exit 0" 0 "$RC"
  has "dirty: UPDATED" "UPDATED" "$OUT"
  eq "dirty: uncommitted change preserved" "dirty edit" "$(cat "$W/shared.txt")"
  eq "dirty: upstream change arrived" "root v2" "$(cat "$W/root.txt")"
  eq "dirty: stash is empty (change re-applied)" "" "$(git -C "$W" stash list)"
}
sc_conflict() { # conflicting rebase: aborted, state restored, reported, exit 3, others continue
  mkworld; advance main shared.txt "upstream says" "root: upstream shared"
  cf "$W" shared.txt "local says" "local: shared"; advance own own.txt "own v2" "own: v2"
  local pre; pre=$(head_of "$W"); run_upd
  eq "conflict: exit 3" 3 "$RC"
  has "conflict: CONFLICT reported" "CONFLICT" "$OUT"
  has "conflict: file named" "shared.txt" "$OUT"
  has "conflict: resolution commands printed" "git rebase --continue" "$OUT"
  eq "conflict: HEAD restored" "$pre" "$(head_of "$W")"
  eq "conflict: working tree clean" "" "$(git -C "$W" status --porcelain --ignore-submodules=all)"
  check "conflict: no rebase left in progress" test ! -e "$W/.git/rebase-merge" -a ! -e "$W/.git/rebase-apply"
  eq "conflict: local content intact" "local says" "$(cat "$W/shared.txt")"
  eq "conflict: other repository still updated" "$(git -C "$R/own.git" rev-parse main)" "$(head_of "$W/own")"
  has "conflict: result CONFLICT" "RESULT: CONFLICT" "$OUT"
}
sc_stash_conflict() { # uncommitted changes that would conflict: verified BEFORE any write, nothing changed, exit 3
  mkworld; advance main shared.txt "upstream says" "root: upstream shared"
  printf 'my uncommitted\n' >"$W/shared.txt"; local pre; pre=$(head_of "$W"); run_upd
  eq "stash_conflict: exit 3" 3 "$RC"
  has "stash_conflict: CONFLICT" "CONFLICT" "$OUT"
  has "stash_conflict: says nothing changed" "nothing changed" "$OUT"
  eq "stash_conflict: no stash entry" 0 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
  eq "stash_conflict: HEAD not moved" "$pre" "$(head_of "$W")"
  eq "stash_conflict: the user's text is still in the file" "my uncommitted" "$(cat "$W/shared.txt")"
}
sc_detached_root() { # detached HEAD follows upstream main
  mkworld; git -C "$W" checkout -q --detach; advance main root.txt "root v2" "root: v2"; run_upd
  eq "detached: exit 0" 0 "$RC"
  eq "detached: moved to remote main" "$(git -C "$R/main.git" rev-parse main)" "$(head_of "$W")"
  eq "detached: still detached" "" "$(git -C "$W" symbolic-ref -q HEAD || true)"
}
sc_missing_upstream() { # no remote / no such branch
  mkworld; git -C "$W" remote remove origin; run_upd
  eq "no_remote: exit 0 (skipped is not a failure)" 0 "$RC"
  has "no_remote: SKIPPED no remote" "no remote configured" "$OUT"
  git -C "$W" remote add origin "$R/main.git"; git -C "$W" checkout -q -b topic
  run_upd --only .
  has "no_upstream_branch: SKIPPED" "no upstream branch topic on any remote" "$OUT"
  eq "no_upstream_branch: exit 0" 0 "$RC"
}
sc_fallback_remote() { # first remote unreachable, mirror used; credentials never printed
  mkworld; advance main root.txt "root v2" "root: v2"
  git -C "$W" remote set-url origin "https://user:SUPERSECRET123@127.0.0.1:9/nope.git"
  git -C "$W" remote add mirror "$R/main.git"
  run_upd
  eq "fallback: exit 0" 0 "$RC"
  eq "fallback: updated through the mirror" "$(git -C "$R/main.git" rev-parse main)" "$(head_of "$W")"
  has "fallback: output says via mirror" "via mirror" "$OUT"
  hasnt "fallback: no secret in output" "SUPERSECRET123" "$OUT"
  hasnt "fallback: no userinfo in output" "user:" "$(printf '%s' "$OUT" | grep -o 'https://[^ ]*' || true)"
}
sc_offline() { # every remote unreachable: failed, nothing changed
  mkworld; git -C "$W" remote set-url origin "$S/does-not-exist.git"
  local pre; pre=$(tree_state); run_upd --only .
  eq "offline: exit 1" 1 "$RC"
  has "offline: could not update message" "could not update, local state unchanged" "$OUT"
  eq "offline: tree unchanged" "$pre" "$(tree_state)"
}
sc_timeout() { # a hanging remote is bounded by --timeout, then the next remote is tried
  command -v timeout >/dev/null 2>&1 || { ok "timeout: skipped (no timeout command)"; return; }
  mkworld; advance main root.txt "root v2" "root: v2"
  git -C "$W" remote set-url origin "ext::sleep 30"; git -C "$W" remote add mirror "$R/main.git"
  local t0=$SECONDS; run_upd --timeout 2 --only .
  eq "timeout: exit 0 via mirror" 0 "$RC"
  has "timeout: reported" "timed out after 2s" "$OUT"
  check "timeout: bounded (took < 25s)" test $((SECONDS-t0)) -lt 25
  eq "timeout: updated from mirror" "$(git -C "$R/main.git" rev-parse main)" "$(head_of "$W")"
}
sc_dry_run() { # dry-run changes nothing: no fetch, no state, no snapshot
  mkworld; advance main root.txt "root v2" "root: v2"; advance own own.txt "own v2" "own: v2"
  cf "$W" l.txt x "local"; printf 'dirty\n' >"$W/shared.txt"
  git -C "$W" fetch -q origin; git -C "$W/own" fetch -q origin   # dry-run never fetches: it reports from the refs already cached
  advance main root.txt "root v3" "root: v3 (not fetched: a dry-run that fetches would pick it up)"
  local pre; pre=$(tree_state); run_upd --dry-run
  eq "dry_run: exit 0" 0 "$RC"
  has "dry_run: plan shown" "WOULD-" "$OUT"
  eq "dry_run: nothing changed (HEADs, status, all refs incl. remote-tracking)" "$pre" "$(tree_state)"
  check "dry_run: no snapshot written" test -z "$(ls -A "$S/state")"
  eq "dry_run: no stash created" "" "$(git -C "$W" stash list)"
}
sc_sanitiser() { # san() removes credentials from anything printed (direct test of the function, real code)
  local o; o=$( . "$UPDATE_SH" 2>/dev/null; san 'fatal: https://alice:S3CRETPW@host.example/x.git?token=TOK123&a=b ghp_ABCDEFGH12345678' )
  hasnt "sanitiser: userinfo removed" "S3CRETPW" "$o"; hasnt "sanitiser: query token removed" "TOK123" "$o"
  hasnt "sanitiser: ghp token removed" "ghp_ABCDEFGH" "$o"; has "sanitiser: host kept" "host.example/x.git" "$o"
}
sc_lock() { # a second run is refused while the lock is held
  mkworld; command -v flock >/dev/null 2>&1 || { ok "lock: skipped (no flock; mkdir fallback not exercised here)"; return; }
  advance main root.txt "root v2" "root: v2"
  local key rootabs; rootabs=$(cd "$W" && pwd -P); key=$(printf '%s' "$rootabs" | cksum | tr -d ' \t' | cut -c1-16)
  ( exec 9>"$S/state/lock-$key"; flock -n 9 && exec sleep 6 ) & local holder=$!
  sleep 1; local pre; pre=$(head_of "$W"); run_upd
  eq "lock: exit 4" 4 "$RC"
  has "lock: message" "another update run holds the lock" "$OUT"
  eq "lock: nothing changed" "$pre" "$(head_of "$W")"
  kill "$holder" 2>/dev/null; wait "$holder" 2>/dev/null
  run_upd
  eq "lock: runs once the lock is free" 0 "$RC"
}
sc_interrupt() { # TERM during the verification rebase: it is stopped, the repository is untouched, nothing new starts, 130, lock freed
  mkworld; advance own own.txt "own v2" "own: v2"; advance deep deep.txt "deep v2" "deep: v2"; cf "$W/own" ownlocal.txt x "own local"
  local hd; hd=$(git -C "$W/own" rev-parse --git-path hooks); case "$hd" in /*) ;; *) hd="$W/own/$hd" ;; esac
  mkdir -p "$hd"; printf '#!/bin/sh\n: > "%s/hook.started"\nsleep 3\n: > "%s/hook.finished"\n' "$S" "$S" >"$hd/post-rewrite"; chmod +x "$hd/post-rewrite"
  local ownpre; ownpre=$(head_of "$W/own")
  env UPDATE_STATE_DIR="$S/state" UPDATE_OWN_ORGS="$OWN" bash "$UPDATE_SH" --root "$W" --no-color >"$S/int.out" 2>&1 </dev/null &
  local upid=$!
  local i=0; while [ ! -e "$S/hook.started" ] && [ $i -lt 100 ]; do sleep 0.1; i=$((i+1)); done
  check "interrupt: hook step reached" test -e "$S/hook.started"
  kill -TERM "$upid" 2>/dev/null
  wait "$upid"; local irc=$?
  local o; o=$(cat "$S/int.out" 2>/dev/null)
  eq "interrupt: exit 130" 130 "$irc"
  sleep 4; check "interrupt: the stopped step was really stopped (its hook never finished)" test ! -e "$S/hook.finished"
  has "interrupt: summary printed" "RESULT: INTERRUPTED" "$o"
  check "interrupt: no rebase left in progress" test ! -e "$(git -C "$W/own" rev-parse --git-path rebase-merge)"
  eq "interrupt: own HEAD untouched (the stopped rebase was only a check)" "$ownpre" "$(head_of "$W/own")"
  eq "interrupt: no temporary worktree left" 1 "$(git -C "$W/own" worktree list --porcelain | grep -c '^worktree ')"
  has "interrupt: own reported INTERRUPTED" "INTERRUPTED" "$o"
  eq "interrupt: nested repo after it not started" "$(git -C "$W/own/deep" rev-parse HEAD)" "$(git -C "$W/own" ls-tree HEAD deep | awk '{print $3}')"
  rm -f "$hd/post-rewrite"; run_upd
  eq "interrupt: lock released, next run works" 0 "$RC"
}
sc_idempotent() { # second run is a no-op
  mkworld; advance main root.txt "root v2" "root: v2"; advance own own.txt "own v2" "own: v2"; cf "$W" l.txt x "local"
  run_upd; local first=$RC s1; s1=$(tree_state)
  run_upd
  eq "idempotent: first run ok" 0 "$first"; eq "idempotent: second run ok" 0 "$RC"
  eq "idempotent: state identical after second run" "$s1" "$(tree_state)"
  hasnt "idempotent: nothing updated/rebased 2nd time" "UPDATED " "$(printf '%s' "$OUT" | grep -v '^Summary' | grep '^\[' || true)"
  has "idempotent: all up to date" "updated=0 rebased=0" "$OUT"
}
sc_no_push() { # no remote ref ever changes through update.sh
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local root commit"; cf "$W/own" l2.txt y "local own commit"
  advance own own.txt "own v2" "own: v2"
  local before; before=$(remote_state); run_upd
  eq "no_push: exit 0" 0 "$RC"
  has "no_push: local commits were rebased (so a push was possible)" "REBASED" "$OUT"
  eq "no_push: every remote ref unchanged" "$before" "$(remote_state)"
}
sc_no_secrets() { # URLs with credentials and token-looking values never appear
  mkworld; git -C "$W" remote set-url origin "https://tok:ghp_ABCDEFGH12345678@127.0.0.1:9/x.git?access_token=XYZSECRET"
  run_upd --only . --verbose
  hasnt "no_secrets: password/token absent" "ghp_ABCDEFGH12345678" "$OUT"
  hasnt "no_secrets: query token absent" "XYZSECRET" "$OUT"
  hasnt "no_secrets: userinfo absent" "tok:" "$OUT"
}
sc_snapshot() { # snapshot written before changes, mode 0600; --restore prints and runs nothing
  mkworld; advance main root.txt "root v2" "root: v2"; local pre; pre=$(head_of "$W"); run_upd
  local f; f=$(ls "$S/state"/*.jsonl 2>/dev/null | head -1)
  check "snapshot: file exists" test -n "$f"
  eq "snapshot: mode 600" 600 "$(stat_mode "$f")"
  has "snapshot: pre-update HEAD recorded" "$pre" "$(cat "$f" 2>/dev/null)"
  local post; post=$(head_of "$W")
  OUT=$(bash "$UPDATE_SH" --restore "$f" 2>&1); RC=$?
  eq "restore: exit 0" 0 "$RC"
  has "restore: prints a reset command" "reset --hard $pre" "$OUT"
  has "restore: says nothing was run" "NOTHING below was run" "$OUT"
  eq "restore: HEAD untouched" "$post" "$(head_of "$W")"
}
sc_op_in_progress() { # a repository in the middle of a rebase is skipped and left alone
  mkworld; cf "$W" shared.txt "mine" "local shared"; advance main shared.txt "theirs" "up shared"
  git -C "$W" fetch -q origin; git -C "$W" rebase origin/main >/dev/null 2>&1
  check "op: fixture has a rebase in progress" test -e "$W/.git/rebase-merge" -o -e "$W/.git/rebase-apply"
  local st; st=$(git -C "$W" status --porcelain=v1); run_upd --only .
  has "op: SKIPPED" "SKIPPED" "$OUT"; has "op: reason" "rebase is in progress" "$OUT"
  eq "op: status untouched" "$st" "$(git -C "$W" status --porcelain=v1)"
  check "op: rebase still in progress" test -e "$W/.git/rebase-merge" -o -e "$W/.git/rebase-apply"
  eq "op: exit 0" 0 "$RC"
}
sc_shallow() { # shallow clone is updated
  mkworld; local c="$S/shallow"; git clone -q --depth 1 "file://$R/main.git" "$c" 2>/dev/null
  advance main root.txt "root v2" "root: v2"; ROOTOVR="$c" run_upd --only .
  eq "shallow: exit 0" 0 "$RC"; eq "shallow: at remote tip" "$(git -C "$R/main.git" rev-parse main)" "$(head_of "$c")"
}
sc_init_submodules() { # submodule not checked out: initialised (or skipped with --no-init)
  mkworld; local c="$S/plain"; git clone -q "$R/main.git" "$c" 2>/dev/null
  ROOTOVR="$c" run_upd --no-init
  has "init: --no-init SKIPPED" "submodule not checked out" "$OUT"; check "init: nothing checked out with --no-init" test ! -e "$c/own/.git"
  ROOTOVR="$c" run_upd
  eq "init: exit 0" 0 "$RC"; check "init: own checked out" test -e "$c/own/.git"; check "init: nested deep checked out" test -e "$c/own/deep/.git"
}
sc_only() { # --only limits the work
  mkworld; advance main root.txt "root v2" "root: v2"; advance own own.txt "own v2" "own: v2"; local rpre; rpre=$(head_of "$W")
  run_upd --only own
  eq "only: exit 0" 0 "$RC"; eq "only: root untouched" "$rpre" "$(head_of "$W")"
  eq "only: own updated" "$(git -C "$R/own.git" rev-parse main)" "$(head_of "$W/own")"
  hasnt "only: root not listed" "main  " "$(printf '%s' "$OUT" | grep '^\[' | grep ' \. ' || true)"
}
sc_hook() { # hook runs only when the constitution moved; failure never fails the update
  mkworld; local m="$S/hook.marker"; export UPD_TEST_MARKER="$m"
  run_upd; check "hook: not run when nothing changed" test ! -e "$m"
  advance main root.txt "root v2" "root: v2"; run_upd
  check "hook: run after the constitution moved" test -e "$m"
  rm -f "$m"; run_upd; check "hook: not run on the idempotent second run" test ! -e "$m"
  advance main root.txt "root v3" "root: v3"; export UPD_TEST_HOOK_RC=7; run_upd
  eq "hook: failing hook does not fail the update" 0 "$RC"; has "hook: warns" "post_update_hook.sh exited 7" "$OUT"
  advance main root.txt "root v4" "root: v4"; unset UPD_TEST_HOOK_RC; rm -f "$m"; run_upd --no-hook
  check "hook: --no-hook skips it" test ! -e "$m"; unset UPD_TEST_MARKER
}
sc_determinism() { # three fresh identical worlds → identical normalised output
  local a b c
  for n in 1 2 3; do
    TICK=0; mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"; advance own own.txt "own v2" "own: v2"; advance deep deep.txt "d2" "deep: v2"
    run_upd; local o; o=$(norm "$OUT")
    case $n in 1) a="$o" ;; 2) b="$o" ;; 3) c="$o" ;; esac
  done
  eq "determinism: run 1 == run 2" "$a" "$b"; eq "determinism: run 2 == run 3" "$b" "$c"
  has "determinism: output is non-trivial" "REBASED" "$a"
}
sc_cli() { # CLI behaviour through the real entry point
  mkworld
  OUT=$(bash "$UPDATE_SH" --bogus 2>&1); RC=$?; eq "cli: unknown flag exit 2" 2 "$RC"; has "cli: unknown flag message" "unknown argument" "$OUT"
  OUT=$(bash "$UPDATE_SH" --timeout abc --root "$W" 2>&1); RC=$?; eq "cli: bad timeout exit 2" 2 "$RC"
  OUT=$(bash "$UPDATE_SH" --root "$S/nonexistent" 2>&1); RC=$?; eq "cli: bad root exit 2" 2 "$RC"
  OUT=$(bash "$UPDATE_SH" --root "$S" 2>&1); RC=$?; eq "cli: non-repo exit 2" 2 "$RC"
  OUT=$(bash "$UPDATE_SH" --help 2>&1); RC=$?; eq "cli: --help exit 0" 0 "$RC"; has "cli: --help mentions rebase" "rebase" "$OUT"
  run_upd --quiet; eq "cli: --quiet exit 0" 0 "$RC"; has "cli: --quiet still prints RESULT" "RESULT:" "$OUT"
  hasnt "cli: --quiet hides per-repo lines" "[  1]" "$OUT"
  run_upd --no-fetch; eq "cli: --no-fetch exit 0" 0 "$RC"
}
# ───────────── review round 1 scenarios (each was RED against the round-0 script) ─────────────
sc_merge_evil() { # F0: manual changes inside a LOCAL MERGE COMMIT must never be silently dropped by --rebase-merges
  mkworld; advance main root.txt "root v2" "root: v2"
  git -C "$W" checkout -q -b side; cf "$W" side.txt s "side work"; git -C "$W" checkout -q main
  cf "$W" main2.txt m "main2 local"
  tick; git -C "$W" merge -q --no-ff --no-commit side >/dev/null 2>&1
  printf 'EVIL FIXUP\n' >"$W/shared.txt"; git -C "$W" add shared.txt; tick; git -C "$W" commit -q -m "local merge with manual fixup"
  git -C "$W" branch -q -D side
  local pre; pre=$(head_of "$W"); run_upd --only .
  eq "merge_evil: exit 3 (needs attention)" 3 "$RC"
  has "merge_evil: CONFLICT reported" "CONFLICT" "$OUT"
  hasnt "merge_evil: NOT reported as REBASED" "REBASED" "$OUT"
  has "merge_evil: explains the lost manual changes" "manual changes" "$OUT"
  has "merge_evil: names the merge alternative" "merge --no-ff" "$OUT"
  eq "merge_evil: HEAD restored to the pre-update commit" "$pre" "$(head_of "$W")"
  eq "merge_evil: manual fixup content still there" "EVIL FIXUP" "$(cat "$W/shared.txt")"
  eq "merge_evil: tree clean" "" "$(git -C "$W" status --porcelain --ignore-submodules=all)"
  # a local merge WITHOUT manual changes must still rebase, with the merge replayed
  mkworld; advance main root.txt "root v2" "root: v2"
  git -C "$W" checkout -q -b side; cf "$W" side.txt s "side work"; git -C "$W" checkout -q main
  cf "$W" main2.txt m "main2 local"; tick; git -C "$W" merge -q --no-ff side -m "plain local merge" >/dev/null 2>&1; git -C "$W" branch -q -D side
  run_upd --only .
  eq "merge_clean: exit 0" 0 "$RC"; has "merge_clean: REBASED" "REBASED" "$OUT"
  eq "merge_clean: upstream change arrived" "root v2" "$(cat "$W/root.txt")"
  eq "merge_clean: side work kept" "s" "$(cat "$W/side.txt")"
  eq "merge_clean: merge commit replayed (HEAD is still a merge)" 3 "$(git -C "$W" rev-list --parents -n1 HEAD | wc -w | tr -d ' ')"
  # a linear world with local commits is untouched by the check
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"
  run_upd --only .; eq "linear: exit 0" 0 "$RC"; has "linear: REBASED" "REBASED" "$OUT"
}
sc_merge_nomergetree() { # F0 fallback: without `git merge-tree --write-tree` a local range with merges is refused, linear still rebases
  mkworld; advance main root.txt "root v2" "root: v2"
  git -C "$W" checkout -q -b side; cf "$W" side.txt s "side work"; git -C "$W" checkout -q main
  cf "$W" main2.txt m "main2 local"; tick; git -C "$W" merge -q --no-ff side -m "plain local merge" >/dev/null 2>&1; git -C "$W" branch -q -D side
  local pre; pre=$(head_of "$W"); export UPDATE_ASSUME_NO_MERGE_TREE=1; run_upd --only .
  eq "no_merge_tree: exit 0 (skipped, not failed)" 0 "$RC"; has "no_merge_tree: SKIPPED" "SKIPPED" "$OUT"
  has "no_merge_tree: explains and gives instructions" "merge --no-ff" "$OUT"; eq "no_merge_tree: HEAD unchanged" "$pre" "$(head_of "$W")"
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"; run_upd --only .
  eq "no_merge_tree: linear world still rebases" 0 "$RC"; has "no_merge_tree: linear REBASED" "REBASED" "$OUT"; unset UPDATE_ASSUME_NO_MERGE_TREE
}
sc_hook_conflict() { # F1: the hook must not run when a CONFLICT was reported (submodule conflict, root stash conflict)
  mkworld; local m="$S/hook.marker"; export UPD_TEST_MARKER="$m"
  advance main root.txt "root v2" "root: v2"
  advance own own.txt "own upstream" "own: upstream"; cf "$W/own" own.txt "own local" "own: local conflicting"
  run_upd; eq "hook_conflict(submodule): exit 3" 3 "$RC"
  check "hook_conflict(submodule): hook did NOT run" test ! -e "$m"
  mkworld; m="$S/hook.marker"; export UPD_TEST_MARKER="$m"
  advance main shared.txt "upstream says" "root: upstream shared"; printf 'my uncommitted\n' >"$W/shared.txt"
  run_upd --only .; eq "hook_conflict(root stash): exit 3" 3 "$RC"
  check "hook_conflict(root stash): hook did NOT run" test ! -e "$m"
  unset UPD_TEST_MARKER
}
sc_detached_pushed() { # F2: detached HEAD on an upstream commit that is not on main is never rebased into an unpushed copy
  mkworld; local w="$S/fw" F; git clone -q "$R/own.git" "$w"; git -C "$w" checkout -q -b feature; cf "$w" feat.txt f1 "own: feature commit"; git -C "$w" push -q origin feature
  F=$(git -C "$w" rev-parse HEAD)
  git -C "$W/own" fetch -q origin; git -C "$W/own" checkout -q --detach "$F"
  advance own own.txt "own v2" "own: v2 on main"
  run_upd --only own
  eq "detached_pushed: exit 0" 0 "$RC"; has "detached_pushed: SKIPPED" "SKIPPED" "$OUT"
  has "detached_pushed: reason names the remote branch" "not on" "$OUT"
  eq "detached_pushed: HEAD unchanged" "$F" "$(head_of "$W/own")"
  eq "detached_pushed: no unpushed commit created" 0 "$(git -C "$W/own" rev-list --count HEAD --not --remotes)"
  # detached on a commit already on main, strictly behind: still fast-forwarded
  mkworld; git -C "$W/own" fetch -q origin; advance own own.txt "own v2" "own: v2"; run_upd --only own
  eq "detached_behind: fast-forwarded" "$(git -C "$R/own.git" rev-parse main)" "$(head_of "$W/own")"
}
sc_update_refs() { # F3: the user's rebase.updateRefs=true must not move other branches
  mkworld; printf '[rebase]\n\tupdateRefs = true\n' >>"$GIT_CONFIG_GLOBAL"
  advance main root.txt "root v2" "root: v2"; cf "$W" l1.txt a "local 1"; git -C "$W" branch -q other; cf "$W" l2.txt b "local 2"
  local o; o=$(git -C "$W" rev-parse other); run_upd --only .
  eq "update_refs: exit 0" 0 "$RC"; has "update_refs: REBASED" "REBASED" "$OUT"
  eq "update_refs: another branch was not moved" "$o" "$(git -C "$W" rev-parse other)"
}
sc_hook_env() { # F4: PROJECT_ROOT/CONST_DIR come from the resolved paths, never inherited; --project-root only when declared
  mkworld; mkproj; export UPD_TEST_ENVLOG="$S/env.log" UPD_TEST_MARKER="$S/hook.marker" PROJECT_ROOT=/nonexistent/ambient CONST_DIR=/nonexistent/ambient-const
  advance cons cons.txt c2 "cons: v2"; ROOTOVR="$P" run_upd; local pr; pr=$(cd "$P" && pwd -P)
  eq "hook_env: exit 0" 0 "$RC"; check "hook_env: hook ran" test -e "$S/hook.marker"
  local l; l=$(cat "$S/env.log" 2>/dev/null)
  has "hook_env: PROJECT_ROOT is the project, not the ambient value" "PROJECT_ROOT=$pr" "$l"
  hasnt "hook_env: ambient PROJECT_ROOT not leaked" "ambient" "$l"
  has "hook_env: CONST_DIR is the resolved checkout" "CONST_DIR=$pr/constitution" "$l"
  has "hook_env: explicit --project-root passed (hook declares the capability)" "ARGS=--project-root $pr" "$l"
  # a hook that does not declare the capability gets no argument but still the right environment
  rm -f "$S/hook.marker" "$S/env.log"; advance cons scripts/post_update_hook.sh "$(hook_text nocap)" "cons: hook without capability"
  advance cons cons.txt c3 "cons: v3"; ROOTOVR="$P" run_upd; l=$(cat "$S/env.log" 2>/dev/null)
  has "hook_env(nocap): env PROJECT_ROOT right" "PROJECT_ROOT=$pr" "$l"; hasnt "hook_env(nocap): no --project-root" "--project-root" "$l"
  # root IS the constitution: PROJECT_ROOT is unset for the hook (it derives the owner itself), CONST_DIR is the root
  mkworld; export UPD_TEST_ENVLOG="$S/env.log" UPD_TEST_MARKER="$S/hook.marker"; advance main root.txt "root v2" "root: v2"; ROOTOVR=""; run_upd; l=$(cat "$S/env.log" 2>/dev/null)
  has "hook_env(root=constitution): PROJECT_ROOT unset" "PROJECT_ROOT=
CONST_DIR" "$l"; has "hook_env(root=constitution): CONST_DIR is the root" "CONST_DIR=$(cd "$W" && pwd -P)" "$l"
  unset UPD_TEST_ENVLOG UPD_TEST_MARKER PROJECT_ROOT CONST_DIR
}
sc_init_policy() { # F5: nested init honours helix-deps.yaml recursive_init:false / third_party:true unless --init-third-party
  mkworld
  local mf; mf="schema_version: 1
deps:
  - name: own
    path: own
    ssh_url: $R/own.git
    ref: main
    why: \"own-org engine\"
    layout: flat
    recursive_init: false
  - name: third
    path: vendor/third
    ssh_url: $R/third.git
    ref: x
    why: \"third-party\"
    layout: flat
    third_party: true
    licence: MIT"
  advance main helix-deps.yaml "$mf" "root: manifest"
  local c="$S/plain"; git clone -q "$R/main.git" "$c" 2>/dev/null
  ROOTOVR="$c" run_upd
  eq "init_policy: exit 0" 0 "$RC"
  check "init_policy: own initialised" test -e "$c/own/.git"
  check "init_policy: own/deep NOT initialised (own is recursive_init:false)" test ! -e "$c/own/deep/.git"
  check "init_policy: third-party NOT initialised" test ! -e "$c/vendor/third/.git"
  has "init_policy: reports why" "--init-third-party" "$OUT"
  ROOTOVR="$c" run_upd --init-third-party
  check "init_policy: --init-third-party initialises third-party" test -e "$c/vendor/third/.git"
  check "init_policy: --init-third-party initialises the nested own/deep" test -e "$c/own/deep/.git"
  # no manifest at all: everything is initialised as before
  mkworld; c="$S/plain2"; git clone -q "$R/main.git" "$c" 2>/dev/null; ROOTOVR="$c" run_upd
  check "init_policy(no manifest): nested initialised" test -e "$c/own/deep/.git" -a -e "$c/vendor/third/.git"
  ROOTOVR=""
}
sc_classify() { # F12: classification by the declared URL + manifest, not by substring over every remote
  mkworld; advance third third.txt "third v2" "third: v2"
  git -C "$W/vendor/third" remote add fork "$R/own.git"   # a remote that matches an own-org pattern must not make it own-org
  local t; t=$(head_of "$W/vendor/third"); run_upd
  eq "classify: third-party with an own-org fork remote stays at pinned" "$t" "$(head_of "$W/vendor/third")"
  has "classify: reported as third-party" "third-party" "$OUT"
  # manifest third_party:true overrides an own-org URL
  mkworld; advance own own.txt "own v2" "own: v2"
  printf 'schema_version: 1\ndeps:\n  - name: own\n    path: own\n    ssh_url: %s\n    ref: main\n    why: "x"\n    layout: flat\n    third_party: true\n    licence: MIT\n' "$R/own.git" >"$W/helix-deps.yaml"
  local o; o=$(head_of "$W/own"); run_upd --only own
  eq "classify: manifest third_party:true keeps an own-org URL at its pin" "$o" "$(head_of "$W/own")"
}
sc_sigint() { # F6: SIGINT to the whole process group: the verification step is stopped by the script, the repository untouched
  command -v python3 >/dev/null 2>&1 || { ok "sigint: skipped (no python3)"; return; }
  mkworld; advance own own.txt "own v2" "own: v2"; cf "$W/own" ownlocal.txt x "own local"
  local hd; hd=$(git -C "$W/own" rev-parse --git-path hooks); case "$hd" in /*) ;; *) hd="$W/own/$hd" ;; esac
  mkdir -p "$hd"; printf '#!/bin/sh\n: > "%s/hook.started"\nsleep 3\n: > "%s/hook.finished"\n' "$S" "$S" >"$hd/post-rewrite"; chmod +x "$hd/post-rewrite"
  local ownpre; ownpre=$(head_of "$W/own")
  # a background job of a non-interactive shell starts with SIGINT ignored: restore the default disposition and start a new session/group in python
  python3 -I -c 'import os,signal,sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.setsid(); os.execvp(sys.argv[1], sys.argv[1:])' \
    env UPDATE_STATE_DIR="$S/state" UPDATE_OWN_ORGS="$OWN" bash "$UPDATE_SH" --root "$W" --no-color >"$S/int.out" 2>&1 </dev/null &
  local upid=$! i=0; while [ ! -e "$S/hook.started" ] && [ $i -lt 100 ]; do sleep 0.1; i=$((i+1)); done
  check "sigint: hook step reached" test -e "$S/hook.started"
  kill -INT -- "-$upid" 2>/dev/null
  wait "$upid"; local irc=$? o; o=$(cat "$S/int.out" 2>/dev/null)
  eq "sigint: exit 130" 130 "$irc"
  sleep 4; check "sigint: the stopped step was really stopped (its hook never finished)" test ! -e "$S/hook.finished"
  has "sigint: summary says INTERRUPTED" "RESULT: INTERRUPTED" "$o"
  hasnt "sigint: no bogus CONFLICT with unknown files" "unknown files" "$o"
  check "sigint: no rebase left in progress" test ! -e "$(git -C "$W/own" rev-parse --git-path rebase-merge)"
  eq "sigint: own HEAD untouched" "$ownpre" "$(head_of "$W/own")"
  hasnt "sigint: no CONFLICT" "CONFLICT" "$o"
}
sc_remote_ahead() { # F7: the freshest remote wins, not the first one that answers
  mkworld; git clone -q --bare "$R/main.git" "$S/mirror2.git"; git -C "$W" remote add github "$S/mirror2.git"
  local w2="$S/gw"; git clone -q "$S/mirror2.git" "$w2"; cf "$w2" root.txt "root v2 (github only)" "root: v2 on github"; git -C "$w2" push -q origin HEAD:main
  run_upd --only .
  eq "remote_ahead: exit 0" 0 "$RC"; eq "remote_ahead: took the newer mirror's commit" "root v2 (github only)" "$(cat "$W/root.txt")"
  eq "remote_ahead: HEAD is the mirror tip" "$(git -C "$S/mirror2.git" rev-parse main)" "$(head_of "$W")"
  has "remote_ahead: says why" "ahead" "$OUT"
  # diverged remotes: the preferred one is used and the divergence is reported
  mkworld; git clone -q --bare "$R/main.git" "$S/m3.git"; git -C "$W" remote add mirror "$S/m3.git"
  advance main root.txt "root v2" "root: v2 on origin"
  local w3="$S/gw3"; git clone -q "$S/m3.git" "$w3"; cf "$w3" other.txt o "other: diverged on mirror"; git -C "$w3" push -q origin HEAD:main
  run_upd --only .; has "remote_diverged: reported" "diverge" "$OUT"
  eq "remote_diverged: origin (preferred) used" "$(git -C "$R/main.git" rev-parse main)" "$(head_of "$W")"
}
sc_ssh_config() { # F8: the user's core.sshCommand / GIT_SSH are honoured; the built-in default applies only when none is set
  mkworld; printf '#!/bin/sh\necho used >>"%s/ssh.used"\nexit 255\n' "$S" >"$S/myssh"; chmod +x "$S/myssh"
  git -C "$W" remote set-url origin "ssh://git@127.0.0.1:9/x.git"
  git -C "$W" config core.sshCommand "$S/myssh"
  run_upd --only .; check "ssh_config: core.sshCommand was used" test -s "$S/ssh.used"
  rm -f "$S/ssh.used"; git -C "$W" config --unset core.sshCommand
  GIT_SSH="$S/myssh" run_upd --only .; check "ssh_config: GIT_SSH was used" test -s "$S/ssh.used"
}
sc_lock_fd() { # F9: children never inherit the lock fd: a daemon a hook leaves behind must not hold the lock
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"
  local hd; hd=$(git -C "$W" rev-parse --git-path hooks); case "$hd" in /*) ;; *) hd="$W/$hd" ;; esac
  mkdir -p "$hd"; printf '#!/bin/sh\nsleep 20 >/dev/null 2>&1 </dev/null &\necho $! >"%s/sleeper.pid"\n' "$S" >"$hd/post-rewrite"; chmod +x "$hd/post-rewrite"
  run_upd --only .; eq "lock_fd: first run ok" 0 "$RC"
  advance main root.txt "root v3" "root: v3"; run_upd --only .
  eq "lock_fd: second run is not refused by a leaked lock" 0 "$RC"; hasnt "lock_fd: no lock message" "holds the lock" "$OUT"
  kill "$(cat "$S/sleeper.pid" 2>/dev/null)" 2>/dev/null
  # the same through a short (never-interrupted) git step: a reference-transaction hook run by the publishing update-ref
  rm -f "$hd/post-rewrite"; advance main root.txt "root v4" "root: v4"
  printf '#!/bin/sh\n[ "$1" = committed ] || exit 0\n[ -e "%s/rsleeper.pid" ] && exit 0\nwhile read o n r; do [ "$r" = refs/heads/main ] && m=1; done\n[ -n "$m" ] || exit 0\nsleep 20 >/dev/null 2>&1 </dev/null &\necho $! >"%s/rsleeper.pid"\n' "$S" "$S" >"$hd/reference-transaction"; chmod +x "$hd/reference-transaction"
  run_upd --only .; eq "lock_fd(ref hook): run ok" 0 "$RC"; check "lock_fd(ref hook): hook daemon started" test -s "$S/rsleeper.pid"
  rm -f "$hd/reference-transaction"; advance main root.txt "root v5" "root: v5"; run_upd --only .
  eq "lock_fd(ref hook): next run not refused" 0 "$RC"; hasnt "lock_fd(ref hook): no lock message" "holds the lock" "$OUT"
  kill "$(cat "$S/rsleeper.pid" 2>/dev/null)" 2>/dev/null
  # and through a READ step run in the main shell (g): the user's clean filter, run by `git status` on a file whose stat
  # data changed, leaves a daemon (since round 5 every hook-running WRITE runs inside the publish child, so this read is
  # what still exercises g's own fd close)
  printf '#!/bin/sh\n[ -e "%s/fsleeper.pid" ] || { sleep 20 >/dev/null 2>&1 </dev/null & echo $! >"%s/fsleeper.pid"; }\ncat\n' "$S" "$S" >"$S/fclean.sh"; chmod +x "$S/fclean.sh"
  git -C "$W" config filter.dmn.clean "$S/fclean.sh"; printf 'shared.txt filter=dmn\n' >>"$W/.git/info/attributes"
  advance main root.txt "root v6" "root: v6"; touch -d '2001-01-01' "$W/shared.txt"; run_upd --only .
  eq "lock_fd(read filter): run ok" 0 "$RC"; check "lock_fd(read filter): filter daemon started" test -s "$S/fsleeper.pid"
  advance main root.txt "root v7" "root: v7"; run_upd --only .
  eq "lock_fd(read filter): next run not refused" 0 "$RC"; hasnt "lock_fd(read filter): no lock message" "holds the lock" "$OUT"
  kill "$(cat "$S/fsleeper.pid" 2>/dev/null)" 2>/dev/null
}
sc_lock_fallback() { # F14/F10: mkdir lock when flock is missing: stale pid reclaimed, live pid refused, empty dir reclaimed after a grace
  mkworld; advance main root.txt "root v2" "root: v2"
  local nf; nf=$(mk_nf_path flock); local key; key=$(printf '%s' "$(cd "$W" && pwd -P)" | cksum | tr -d ' \t' | cut -c1-16)
  local ld="$S/state/lock-$key.d"
  mkdir "$ld"; echo 999999 >"$ld/pid"; RUNPATH="$nf" run_upd --only .
  eq "lock_fallback: stale pid reclaimed, run ok" 0 "$RC"; check "lock_fallback: lock dir removed after the run" test ! -e "$ld"
  mkdir "$ld"; echo $$ >"$ld/pid"; advance main root.txt "root v3" "root: v3"; RUNPATH="$nf" run_upd --only .
  eq "lock_fallback: live holder refused (exit 4)" 4 "$RC"; has "lock_fallback: message" "holds the lock" "$OUT"
  check "lock_fallback: the refused run left the holder's lock in place" test -e "$ld/pid"
  rm -f "$ld/pid"; rmdir "$ld"
  mkdir "$ld"; RUNPATH="$nf" run_upd --only .
  eq "lock_fallback: FRESH empty lock dir refused (holder may be mid-write)" 4 "$RC"
  touch -d '2 minutes ago' "$ld" 2>/dev/null || touch -t 200001010000 "$ld"; RUNPATH="$nf" run_upd --only .
  eq "lock_fallback: OLD empty lock dir (no pid file) is stale and reclaimed" 0 "$RC"
}
sc_no_timeout() { # F14: no timeout/gtimeout: a built-in watchdog still bounds the network call, said honestly
  mkworld; advance main root.txt "root v2" "root: v2"
  git -C "$W" remote set-url origin "ext::sleep 30"; git -C "$W" remote add mirror "$R/main.git"
  local nf; nf=$(mk_nf_path timeout gtimeout); local t0=$SECONDS; RUNPATH="$nf" run_upd --timeout 2 --only .
  eq "no_timeout: exit 0 via mirror" 0 "$RC"; has "no_timeout: timed out reported" "timed out after 2s" "$OUT"
  check "no_timeout: bounded (took < 25s)" test $((SECONDS-t0)) -lt 25
  has "no_timeout: says the built-in watchdog is used" "built-in watchdog" "$OUT"
  eq "no_timeout: updated from the mirror" "$(git -C "$R/main.git" rev-parse main)" "$(head_of "$W")"
}
sc_recovery_cmds() { # F11 (retargeted): the printed set-aside command for a conflicting uncommitted change works
  mkworld; advance main shared.txt "upstream says" "root: upstream shared"; printf 'my uncommitted\n' >"$W/shared.txt"; run_upd --only .
  local cmd; cmd=$(printf '%s\n' "$OUT" | grep -E '^ +git -C .* stash +#' | head -1 | sed -e 's/^ *//' -e 's/ *#.*$//')
  has "recovery: a stash command is printed" " stash" "$cmd"
  ( eval "$cmd" ) >/dev/null 2>&1; eq "recovery: the printed command succeeds" 0 $?
  run_upd --only .; eq "recovery: the update then succeeds" 0 "$RC"
  eq "recovery: file has the new upstream content" "upstream says" "$(cat "$W/shared.txt")"
  eq "recovery: the stash holds the user's change" 1 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
  has "recovery: stash keeps the user's text" "my uncommitted" "$(git -C "$W" stash show -p stash@{0})"
}
sc_pointer_advice() { # F13: pointer report must not invite recording an older pin or an unpushed commit
  mkworld; advance own own.txt "own v2" "own: v2"; cf "$W/own" ownlocal.txt x "own local"; run_upd --only own
  has "pointer: unpushed own-org commit is flagged" "not on any remote" "$OUT"
  mkworld; advance third third.txt "third v2" "third: v2"; local t="$W/vendor/third" c0 c1; c0=$(head_of "$t")
  git -C "$t" fetch -q origin; c1=$(git -C "$t" rev-parse origin/main); git -C "$t" checkout -q --detach "$c1"; git -C "$W" add vendor/third; tick; git -C "$W" commit -q -m "root: pin third v2"
  git -C "$t" checkout -q --detach "$c0"; printf 'dirty\n' >>"$t/third.txt"; run_upd --only vendor/third
  has "pointer: third-party SKIPPED (dirty)" "local changes present" "$OUT"
  has "pointer: older checkout is flagged" "OLDER" "$OUT"
}
sc_third_move() { # F15 (mutants MB, MC): the third-party pin-move path: clean / dirty / diverged / ahead
  local t c0 c1 d
  _tw() { mkworld; advance third third.txt "third v2" "third: v2"; t="$W/vendor/third"; c0=$(head_of "$t"); git -C "$t" fetch -q origin; c1=$(git -C "$t" rev-parse origin/main)
          git -C "$t" checkout -q --detach "$c1"; git -C "$W" add vendor/third; tick; git -C "$W" commit -q -m "root: pin third v2"; git -C "$t" checkout -q --detach "$c0"; }
  _tw; run_upd --only vendor/third; eq "third_move(clean): exit 0" 0 "$RC"; has "third_move(clean): UPDATED to the pin" "UPDATED" "$OUT"; eq "third_move(clean): HEAD is the pinned commit" "$c1" "$(head_of "$t")"
  _tw; printf 'dirty\n' >>"$t/third.txt"; run_upd --only vendor/third
  has "third_move(dirty): SKIPPED with the local-changes reason" "third-party: local changes present" "$OUT"; eq "third_move(dirty): HEAD unchanged" "$c0" "$(head_of "$t")"; has "third_move(dirty): edit preserved" "dirty" "$(cat "$t/third.txt")"
  _tw; cf "$t" d.txt x "local D"; d=$(head_of "$t"); run_upd --only vendor/third
  has "third_move(diverged): SKIPPED with the diverged reason" "diverged from pinned" "$OUT"; eq "third_move(diverged): HEAD unchanged (no commit orphaned)" "$d" "$(head_of "$t")"
  mkworld; t="$W/vendor/third"; cf "$t" d.txt x "local D"; d=$(head_of "$t"); run_upd --only vendor/third
  has "third_move(ahead): SKIPPED ahead of pinned" "ahead of the pinned" "$OUT"; eq "third_move(ahead): HEAD unchanged" "$d" "$(head_of "$t")"
}
sc_index_lock() { # F15 (mutant MD): a held index.lock is skipped, never fought
  mkworld; advance main root.txt "root v2" "root: v2"; : >"$W/.git/index.lock"; local pre; pre=$(head_of "$W"); run_upd --only .
  has "index_lock: SKIPPED with the lock reason" "index.lock is held" "$OUT"; eq "index_lock: HEAD unchanged" "$pre" "$(head_of "$W")"; eq "index_lock: exit 0" 0 "$RC"
}
sc_abort_unrestored() { # F15 retargeted: the branch move (CAS) is refused AFTER the uncommitted changes were set aside:
  # nothing may be lost, the changes come back, the status says FAILED / nothing changed, never REBASED
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"; printf 'my uncommitted\n' >"$W/shared.txt"
  local pre; pre=$(head_of "$W")
  local hd; hd=$(git -C "$W" rev-parse --git-path hooks); case "$hd" in /*) ;; *) hd="$W/$hd" ;; esac
  mkdir -p "$hd"; printf '#!/bin/sh\n[ "$1" = prepared ] || exit 0\nwhile read old new ref; do [ "$ref" = refs/heads/main ] && [ "$old" != "$new" ] && exit 1; done\nexit 0\n' >"$hd/reference-transaction"; chmod +x "$hd/reference-transaction"
  run_upd --only .
  eq "abort_unrestored: exit 1" 1 "$RC"; has "abort_unrestored: FAILED" "FAILED" "$OUT"
  has "abort_unrestored: names the refused move" "could not move HEAD" "$OUT"; has "abort_unrestored: says nothing changed" "nothing changed" "$OUT"
  hasnt "abort_unrestored: never claims REBASED" "REBASED" "$OUT"
  eq "abort_unrestored: HEAD unchanged" "$pre" "$(head_of "$W")"
  eq "abort_unrestored: uncommitted change back in the file" "my uncommitted" "$(cat "$W/shared.txt")"
  eq "abort_unrestored: status as before" " M shared.txt|" "$(git -C "$W" status --porcelain --untracked-files=no --ignore-submodules=all | tr '\n' '|')"
  eq "abort_unrestored: no stash entry left" 0 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
}
sc_own_match() { # F12: own-org classification of a declared URL is an EXACT path-segment match (the real is_own_url, sourced in a subshell)
  local r; r=$( . "$UPDATE_SH" 2>/dev/null; OWN_ORGS="vasic-digital helixdevelopment helix helixconstitution acme/tool"; EXTRA_OWN=()
    for u in "git@github.com:vasic-digital/x.git" "ssh://git.m3w.org:2222/Helix/constitution.git" "https://github.com/notvasic-digital/x.git" \
             "https://github.com/someone/helixdevelopment-notes.git" "https://github.com/ggerganov/llama.cpp.git" \
             "https://github.com/helix-editor/helix.git" "https://github.com/someone/helix.git" "https://github.com/helix/x.git" \
             "https://github.com/acme/tool.git" "https://github.com/acme/toolbox.git" "https://github.com/xacme/tool.git"; do
      if is_own_url "$u"; then echo "OWN $u"; else echo "NOT $u"; fi
    done )
  has "own_match: vasic-digital is own" "OWN git@github.com:vasic-digital/x.git" "$r"
  has "own_match: ssh://git.m3w.org:2222/Helix/constitution.git is own" "OWN ssh://git.m3w.org:2222/Helix/constitution.git" "$r"
  has "own_match: notvasic-digital is NOT own" "NOT https://github.com/notvasic-digital/x.git" "$r"
  has "own_match: helixdevelopment-notes is NOT own" "NOT https://github.com/someone/helixdevelopment-notes.git" "$r"
  has "own_match: llama.cpp is NOT own" "NOT https://github.com/ggerganov/llama.cpp.git" "$r"
  has "own_match: helix-editor/helix is NOT own (repo name is not an org)" "NOT https://github.com/helix-editor/helix.git" "$r"
  has "own_match: someone/helix is NOT own" "NOT https://github.com/someone/helix.git" "$r"
  has "own_match: helix/x is own (org segment)" "OWN https://github.com/helix/x.git" "$r"
  has "own_match: org/repo pattern matches the repo" "OWN https://github.com/acme/tool.git" "$r"
  has "own_match: org/repo pattern does not match toolbox" "NOT https://github.com/acme/toolbox.git" "$r"
  has "own_match: org/repo pattern does not match xacme" "NOT https://github.com/xacme/tool.git" "$r"
}
sc_portability() { # F14: the script avoids bash-4-only and GNU-only constructs (static check of the real file)
  check "portability: no \${var,,} / \${var^^} case modifiers" test -z "$(grep -nE '\$\{[A-Za-z_0-9@*]+(,,|\^\^)\}' "$UPDATE_SH" | grep -vE '^[0-9]+:[[:space:]]*#')"
  check "portability: no associative arrays / mapfile / readarray" test -z "$(grep -nE '(^|[[:space:];])(declare -A|local -A|mapfile|readarray)([[:space:]]|$)' "$UPDATE_SH" | grep -vE '^[0-9]+:[[:space:]]*#')"
  check "portability: no GNU-only sed I flag" test -z "$(grep -nE "#[gI]*I[gI]*'" "$UPDATE_SH" | grep -vE '^[0-9]+:[[:space:]]*#')"
}
# ───────────── review round 2 scenarios (structural round 3; each was RED against the round-2 script) ─────────────
# untouched DIR → one line describing everything the user can see of a repository: HEAD, branch, reflog depth, status
# (incl. untracked), stash depth, contents of the dirty files, operations in progress, linked worktrees.
untouched() {
  local d="$1"
  printf 'HEAD=%s\n' "$(head_of "$d")"
  printf 'branch=%s\n' "$(git -C "$d" symbolic-ref -q HEAD || echo detached)"
  printf 'reflog=%s\n' "$(git -C "$d" reflog 2>/dev/null | wc -l | tr -d ' ')"
  printf 'status=%s\n' "$(git -C "$d" status --porcelain --untracked-files=all --ignore-submodules=all | tr '\n' '|')"
  printf 'stash=%s\n' "$(git -C "$d" stash list | wc -l | tr -d ' ')"
  printf 'index=%s\n' "$(git -C "$d" ls-files -s | cksum)"
  local f; for f in $(git -C "$d" status --porcelain --untracked-files=all --ignore-submodules=all | awk '{print $NF}'); do
    [ -f "$d/$f" ] && printf 'file %s=%s\n' "$f" "$(cksum <"$d/$f")"; done
  printf 'ops=%s\n' "$(ls -d "$d/.git/rebase-merge" "$d/.git/rebase-apply" "$d/.git/MERGE_HEAD" 2>/dev/null | wc -l | tr -d ' ')"
  printf 'worktrees=%s\n' "$(git -C "$d" worktree list --porcelain | grep -c '^worktree ')"
}
mk_evil() { # local merge commit carrying a manual change (fixup.txt exists only inside the merge commit)
  git -C "$W" checkout -q -b side; cf "$W" side.txt s "side work"; git -C "$W" checkout -q main
  cf "$W" main2.txt m "main2 local"; tick; git -C "$W" merge -q --no-ff --no-commit side >/dev/null 2>&1
  printf 'EVIL FIXUP\n' >"$W/fixup.txt"; git -C "$W" add fixup.txt; tick; git -C "$W" commit -q -m "local merge with manual fixup"; git -C "$W" branch -q -D side
}
sc_vbr_evil_dirty() { # N1/N2: evil merge + dirty tree: the lossy result is never published, the user's state is untouched
  local u
  # N1a: dirty edit that conflicts with upstream (old: stash conflict path skipped the merge check)
  mkworld; advance main shared.txt "upstream says" "root: upstream shared"; mk_evil
  printf 'my uncommitted\n' >"$W/shared.txt"; u=$(untouched "$W"); run_upd --only .
  eq "vbr_evil_dirty(conflicting edit): exit 3" 3 "$RC"
  eq "vbr_evil_dirty(conflicting edit): user state untouched" "$u" "$(untouched "$W")"
  check "vbr_evil_dirty(conflicting edit): manual merge change still in HEAD" git -C "$W" cat-file -e HEAD:fixup.txt
  hasnt "vbr_evil_dirty(conflicting edit): never reported REBASED" "REBASED" "$OUT"
  # N2: dirty edit in a file that differs between pre and the rebased tree (old: reset --keep undo refused)
  mkworld; advance main big.txt "$(printf 'a\nb\nc\nd\ne\nf\ng')" "root: big"; git -C "$W" pull -q --ff-only origin main
  mk_evil; advance main big.txt "$(printf 'A-upstream\nb\nc\nd\ne\nf\ng')" "root: big line 1 upstream"
  printf 'a\nb\nc\nd\ne\nf\ng-mine\n' >"$W/big.txt"; u=$(untouched "$W"); run_upd --only .
  eq "vbr_evil_dirty(undo variant): exit 3" 3 "$RC"
  has "vbr_evil_dirty(undo variant): explains manual merge changes" "manual changes" "$OUT"
  hasnt "vbr_evil_dirty(undo variant): no failed undo" "UNDO FAILED" "$OUT"
  eq "vbr_evil_dirty(undo variant): user state untouched" "$u" "$(untouched "$W")"
  # N1c: unrelated dirty edit
  mkworld; advance main root.txt "root v2" "root: v2"; mk_evil; printf 'mine\n' >>"$W/shared.txt"; u=$(untouched "$W"); run_upd --only .
  eq "vbr_evil_dirty(unrelated edit): exit 3" 3 "$RC"; eq "vbr_evil_dirty(unrelated edit): user state untouched" "$u" "$(untouched "$W")"
}
sc_vbr_dirty() { # autostash semantics with verify-before-rewrite: clean 3-way re-apply moves; a conflicting one changes nothing
  local u
  mkworld; advance main big.txt "$(printf 'a\nb\nc\nd\ne\nf\ng')" "root: big"; git -C "$W" pull -q --ff-only origin main
  cf "$W" l.txt x "local"; advance main big.txt "$(printf 'A-upstream\nb\nc\nd\ne\nf\ng')" "root: big line 1 upstream"
  printf 'a\nb\nc\nd\ne\nf\ng-mine\n' >"$W/big.txt"; run_upd --only .
  eq "vbr_dirty(overlapping clean): exit 0" 0 "$RC"; has "vbr_dirty(overlapping clean): REBASED" "REBASED" "$OUT"
  eq "vbr_dirty(overlapping clean): both edits present" "A-upstream|b|c|d|e|f|g-mine|" "$(tr '\n' '|' <"$W/big.txt")"
  eq "vbr_dirty(overlapping clean): local commit on the remote tip" "$(git -C "$R/main.git" rev-parse main)" "$(git -C "$W" rev-parse HEAD~1)"
  eq "vbr_dirty(overlapping clean): no stash left" 0 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
  eq "vbr_dirty(overlapping clean): no extra worktree" 1 "$(git -C "$W" worktree list --porcelain | grep -c '^worktree ')"
  mkworld; advance main shared.txt "upstream says" "root: upstream shared"; cf "$W" l.txt x "local"
  printf 'my uncommitted\n' >"$W/shared.txt"; u=$(untouched "$W"); run_upd --only .
  eq "vbr_dirty(conflicting): exit 3" 3 "$RC"; has "vbr_dirty(conflicting): names the file" "shared.txt" "$OUT"
  has "vbr_dirty(conflicting): says nothing changed" "nothing changed" "$OUT"
  eq "vbr_dirty(conflicting): user state untouched" "$u" "$(untouched "$W")"
}
sc_vbr_untracked() { # N8: an untracked file the update would overwrite: nothing changed, reported (rebase and fast-forward)
  local u
  mkworld; advance main new.txt "upstream new" "root: add new.txt"; cf "$W" l.txt x "local"
  printf 'my untracked\n' >"$W/new.txt"; printf 'dirty tracked\n' >"$W/shared.txt"; u=$(untouched "$W"); run_upd --only .
  eq "vbr_untracked(rebase): exit 3" 3 "$RC"; has "vbr_untracked(rebase): names the file" "new.txt" "$OUT"
  eq "vbr_untracked(rebase): user state untouched" "$u" "$(untouched "$W")"
  mkworld; advance main new.txt "upstream new" "root: add new.txt"
  printf 'my untracked\n' >"$W/new.txt"; printf 'dirty tracked\n' >"$W/shared.txt"; u=$(untouched "$W"); run_upd --only .
  eq "vbr_untracked(fast-forward): exit 3" 3 "$RC"; eq "vbr_untracked(fast-forward): user state untouched" "$u" "$(untouched "$W")"
}
sc_vbr_hook() { # N9: a refusing pre-rebase hook is honoured: FAILED with git's text, nothing changed
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"
  printf '#!/bin/sh\necho "policy: no rebase here" >&2\nexit 1\n' >"$W/.git/hooks/pre-rebase"; chmod +x "$W/.git/hooks/pre-rebase"
  printf 'dirty\n' >"$W/shared.txt"; local u; u=$(untouched "$W"); run_upd --only .
  eq "vbr_hook: exit 1" 1 "$RC"; has "vbr_hook: FAILED" "FAILED" "$OUT"; has "vbr_hook: git's reason shown" "pre-rebase hook refused" "$OUT"
  eq "vbr_hook: user state untouched" "$u" "$(untouched "$W")"
}
sc_gpg_fail() { # N6: a rebase stop WITHOUT unmerged files (signing fails) is FAILED with git's error, never CONFLICT "unknown files"
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" mine.txt m "local work"
  git -C "$W" config commit.gpgSign true; git -C "$W" config gpg.program false
  local u; u=$(untouched "$W"); run_upd --only .
  eq "gpg_fail: exit 1" 1 "$RC"; has "gpg_fail: FAILED" "FAILED" "$OUT"
  hasnt "gpg_fail: not a bogus conflict" "unknown files" "$OUT"; hasnt "gpg_fail: no CONFLICT" "CONFLICT" "$OUT"
  has "gpg_fail: git's error text" "gpg" "$OUT"
  eq "gpg_fail: user state untouched" "$u" "$(untouched "$W")"
}
mk_many() { # dir n → n local commits (fast-import: one process)
  local d="$1" n="$2" i p; p=$(head_of "$d")
  { for i in $(seq 1 "$n"); do
      printf 'commit refs/heads/main\ncommitter update-test <t@example.invalid> %s +0000\ndata 9\nlocal %03d' $((1600100000+i)) "$i"
      printf '\n'; [ "$i" = 1 ] && printf 'from %s\n' "$p"
      printf 'M 100644 inline f%s.txt\ndata %s\n%s\n\n' "$i" $((${#i}+1)) "$i"
    done; } | git -C "$d" fast-import --quiet --force
  git -C "$d" reset -q --hard main
}
in_rebase_now() { # dir → 0 when a rebase is running in the work tree or in any linked worktree of it
  local x; for x in "$1"/.git/worktrees/*/rebase-merge "$1/.git/rebase-merge"; do [ -d "$x" ] && return 0; done; return 1
}
sc_sigint_hookfree() { # N5/N6 (n7/n7b/n8 shapes): Ctrl-C to the whole process group mid-pick, no git hooks: no half state, exit 130
  command -v python3 >/dev/null 2>&1 || { ok "sigint_hookfree: skipped (no python3)"; return; }
  local sig delay="" u o rc inreb ownpre
  for sig in INT INT INT TERM; do
    case "$sig$delay" in INT) delay=0.05 ;; INT0.05) delay=0.4 ;; INT0.4) delay=1.0 ;; *) delay=0.3 ;; esac
    mkworld; advance main root.txt "root v2" "root: v2"; advance own own.txt "own v2" "own: v2"; mk_many "$W" 400
    u=$(untouched "$W"); ownpre=$(head_of "$W/own"); rm -f "$S/pg"
    python3 -I -c 'import os,signal,sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.setsid(); open(sys.argv[1],"w").write(str(os.getpid())); os.execvp(sys.argv[2], sys.argv[2:])' \
      "$S/pg" env UPDATE_STATE_DIR="$S/state" UPDATE_OWN_ORGS="$OWN" bash "$UPDATE_SH" --root "$W" --no-color >"$S/int.out" 2>&1 </dev/null &
    local bp=$! n=0
    until in_rebase_now "$W" || [ $n -ge 1500 ]; do sleep 0.01; n=$((n+1)); done
    sleep "$delay"; inreb=no; in_rebase_now "$W" && inreb=yes
    if [ "$sig" = INT ]; then kill -INT -- "-$(cat "$S/pg")" 2>/dev/null; else kill -TERM "$(cat "$S/pg")" 2>/dev/null; fi
    wait "$bp"; rc=$?; o=$(cat "$S/int.out")
    local tag="sigint_hookfree($sig after ${delay}s)"
    eq "$tag: rebase was in progress when the signal arrived" yes "$inreb"
    eq "$tag: exit 130" 130 "$rc"; has "$tag: RESULT INTERRUPTED printed" "RESULT: INTERRUPTED" "$o"
    hasnt "$tag: no bogus conflict" "CONFLICT" "$o"; hasnt "$tag: the stopped check is not reported FAILED" "FAILED" "$o"
    eq "$tag: user's branch, tree, index, stash and worktrees untouched" "$u" "$(untouched "$W")"
    eq "$tag: nothing new started (own not touched)" "$ownpre" "$(head_of "$W/own")"
  done
}
sc_third_nested() { # N3: a nested submodule inside a third-party submodule is never initialised (§11.4.28(C))
  mkworld
  local w="$S/tw" c="$S/bump"; git clone -q "$R/third.git" "$w"; git -C "$w" submodule -q add "$R/deep.git" nested 2>/dev/null; tick; git -C "$w" commit -q -m "third: add nested"; git -C "$w" push -q origin HEAD:main
  git clone -q --recursive "$R/main.git" "$c" 2>/dev/null; git -C "$c/vendor/third" fetch -q origin; git -C "$c/vendor/third" checkout -q --detach origin/main
  git -C "$c" add vendor/third; tick; git -C "$c" commit -q -m "root: bump third"; git -C "$c" push -q origin main
  git -C "$W" pull -q --ff-only origin main; git -C "$W" submodule -q update vendor/third 2>/dev/null
  check "third_nested: fixture has the nested submodule NOT checked out" test ! -e "$W/vendor/third/nested/.git"
  run_upd
  check "third_nested: nested submodule of a third-party repo not initialised" test ! -e "$W/vendor/third/nested/.git"
  has "third_nested: reported why" "inside third-party" "$OUT"
  run_upd --init-third-party
  check "third_nested: --init-third-party initialises it" test -e "$W/vendor/third/nested/.git"
}
sc_merge_advice() { # N4: the printed resolution command keeps local merge commits (--rebase-merges)
  mkworld; advance main root.txt "root v2" "root: v2"
  git -C "$W" checkout -q -b side; cf "$W" shared.txt "side says" "side: shared"; git -C "$W" checkout -q main; cf "$W" shared.txt "main says" "main: shared"
  tick; git -C "$W" merge -q --no-ff side >/dev/null 2>&1; printf 'resolved by hand\n' >"$W/shared.txt"; git -C "$W" add shared.txt; tick; git -C "$W" commit -q --no-edit; git -C "$W" branch -q -D side
  local u; u=$(untouched "$W"); run_upd --only .
  eq "merge_advice: exit 3" 3 "$RC"; eq "merge_advice: user state untouched" "$u" "$(untouched "$W")"
  has "merge_advice: printed rebase command keeps merges" "rebase --autostash --rebase-merges" "$OUT"
  # linear conflict: the advice carries --rebase-merges as well (harmless without merges)
  mkworld; advance main shared.txt "upstream says" "root: upstream shared"; cf "$W" shared.txt "local says" "local: shared"; run_upd --only .
  has "merge_advice(linear): printed command" "rebase --autostash --rebase-merges" "$OUT"
}
sc_dry_verify() { # dry-run writes no object and says WOULD-REBASE only when the real run would succeed
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"; git -C "$W" fetch -q origin
  local objs; objs=$(git -C "$W" count-objects -v | grep -E '^(count|size|in-pack|packs):')
  local u; u=$(untouched "$W"); run_upd --dry-run --only .
  has "dry_verify(clean): WOULD-REBASE" "WOULD-REBASE" "$OUT"
  eq "dry_verify(clean): no object written" "$objs" "$(git -C "$W" count-objects -v | grep -E '^(count|size|in-pack|packs):')"
  eq "dry_verify(clean): user state untouched" "$u" "$(untouched "$W")"
  mkworld; advance main shared.txt "upstream says" "root: upstream shared"; cf "$W" shared.txt "local says" "local: shared"; git -C "$W" fetch -q origin
  objs=$(git -C "$W" count-objects -v | grep -E '^(count|size|in-pack|packs):'); run_upd --dry-run --only .
  hasnt "dry_verify(conflict): no WOULD-REBASE" "WOULD-REBASE" "$OUT"; has "dry_verify(conflict): predicts the conflict" "CONFLICT" "$OUT"
  eq "dry_verify(conflict): no object written" "$objs" "$(git -C "$W" count-objects -v | grep -E '^(count|size|in-pack|packs):')"
  mkworld; advance main root.txt "root v2" "root: v2"; mk_evil; git -C "$W" fetch -q origin; run_upd --dry-run --only .
  hasnt "dry_verify(evil merge): no WOULD-REBASE" "WOULD-REBASE" "$OUT"
}
sc_git_env() { # NM8: GIT_DIR/GIT_WORK_TREE/GIT_INDEX_FILE exported by the caller are ignored; the other repository stays untouched
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" mine.txt m "local"
  git init -q "$S/other"; cf "$S/other" o.txt o "other: initial"; local ob ou pre; ob=$(head_of "$S/other"); ou=$(untouched "$S/other"); pre=$(head_of "$W")
  OUT=$(env GIT_DIR="$S/other/.git" GIT_WORK_TREE="$S/other" GIT_INDEX_FILE="$S/other/.git/index" UPDATE_STATE_DIR="$S/state" UPDATE_OWN_ORGS="$OWN" bash "$UPDATE_SH" --root "$W" --only . --no-color 2>&1 </dev/null); RC=$?
  eq "git_env: exit 0" 0 "$RC"; eq "git_env: other repository untouched" "$ou" "$(untouched "$S/other")"
  check "git_env: target rebased" git -C "$W" merge-base --is-ancestor origin/main HEAD
  check "git_env: target moved" test "$pre" != "$(head_of "$W")"
}
sc_git_config_env() { # GIT_CONFIG_PARAMETERS / GIT_CONFIG_COUNT of the caller never reach the update's git calls
  mkworld; advance main root.txt "root v2" "root: v2"
  OUT=$(env GIT_CONFIG_PARAMETERS="'remote.origin.url'='$S/nope.git'" UPDATE_STATE_DIR="$S/state" UPDATE_OWN_ORGS="$OWN" bash "$UPDATE_SH" --root "$W" --only . --no-color 2>&1 </dev/null); RC=$?
  eq "git_config_env(PARAMETERS): exit 0" 0 "$RC"; eq "git_config_env(PARAMETERS): updated" "$(git -C "$R/main.git" rev-parse main)" "$(head_of "$W")"
  mkworld; advance main root.txt "root v2" "root: v2"
  OUT=$(env GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=remote.origin.url GIT_CONFIG_VALUE_0="$S/nope.git" UPDATE_STATE_DIR="$S/state" UPDATE_OWN_ORGS="$OWN" bash "$UPDATE_SH" --root "$W" --only . --no-color 2>&1 </dev/null); RC=$?
  eq "git_config_env(COUNT): exit 0" 0 "$RC"; eq "git_config_env(COUNT): updated" "$(git -C "$R/main.git" rev-parse main)" "$(head_of "$W")"
}
sc_hook_lock_fd() { # NM9: post_update_hook.sh never inherits the lock fd (a daemon it starts cannot hold the lock)
  mkworld; command -v flock >/dev/null 2>&1 || { ok "hook_lock_fd: skipped (no flock)"; return; }
  advance main scripts/post_update_hook.sh "$(printf '#!/bin/sh\nsleep 20 >/dev/null 2>&1 </dev/null &\necho $! >"%s/hsleeper.pid"\n' "$S")" "root: hook leaves a daemon"
  run_upd --only .; eq "hook_lock_fd: first run ok" 0 "$RC"; check "hook_lock_fd: hook ran" test -s "$S/hsleeper.pid"
  advance main root.txt "root v3" "root: v3"; run_upd --only .
  eq "hook_lock_fd: next run not refused by a leaked lock" 0 "$RC"; hasnt "hook_lock_fd: no lock message" "holds the lock" "$OUT"
  kill "$(cat "$S/hsleeper.pid" 2>/dev/null)" 2>/dev/null
}
sc_state_dir() { # user-supplied UPDATE_STATE_DIR is not re-permissioned; a lock refusal leaves no empty snapshot
  mkworld; command -v flock >/dev/null 2>&1 || { ok "state_dir: skipped (no flock)"; return; }
  chmod 755 "$S/state"; advance main root.txt "root v2" "root: v2"; run_upd --only .
  eq "state_dir: exit 0" 0 "$RC"; eq "state_dir: user-supplied dir keeps its mode" 755 "$(stat_mode "$S/state")"
  local key; key=$(printf '%s' "$(cd "$W" && pwd -P)" | cksum | tr -d ' \t' | cut -c1-16)
  local n0; n0=$(ls "$S/state" | grep -c '\.jsonl$')
  ( exec 9>"$S/state/lock-$key"; flock -n 9 && exec sleep 6 ) & local holder=$!
  sleep 1; run_upd --only .
  eq "state_dir: refused" 4 "$RC"; eq "state_dir: no snapshot file created by the refused run" "$n0" "$(ls "$S/state" | grep -c '\.jsonl$')"
  kill "$holder" 2>/dev/null; wait "$holder" 2>/dev/null
}
sc_relative_url() { # a relative submodule url ("../own.git") is resolved against the parent's remote before classifying
  mkworld; advance own own.txt "own v2" "own: v2"
  git -C "$W" config -f .gitmodules submodule.own.url ../own.git
  run_upd --only own
  eq "relative_url: exit 0" 0 "$RC"
  eq "relative_url: ../own.git classified own-org and updated" "$(git -C "$R/own.git" rev-parse main)" "$(head_of "$W/own")"
}
sc_rec_sanitise() { # control characters in a printed path or detail never reach the terminal (the real rec, sourced)
  local o; o=$( . "$UPDATE_SH" 2>/dev/null; USE_ICONS=0; QUIET=0; rec $'ev\033[31mil\apath' UPDATED $'de\033]0;x\atail'; printf '%s|%s\n' "${R_PATH[0]}" "${R_DETAIL[0]}" )
  hasnt "rec_sanitise: no ESC" $'\033' "$o"; hasnt "rec_sanitise: no BEL" $'\a' "$o"; has "rec_sanitise: text kept" "ev[31milpath" "$o"
}
sc_head_moved() { # a commit made in the repository while the check runs: the update refuses, nothing is overwritten
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"
  local hd; hd=$(git -C "$W" rev-parse --git-path hooks); case "$hd" in /*) ;; *) hd="$W/$hd" ;; esac
  mkdir -p "$hd"; printf '#!/bin/sh\ncd "%s" && env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_PREFIX git commit -q --allow-empty -m concurrent >/dev/null 2>&1\nexit 0\n' "$W" >"$hd/post-rewrite"; chmod +x "$hd/post-rewrite"
  run_upd --only .
  local top; top=$(git -C "$W" log -1 --format=%s)
  eq "head_moved: exit 1" 1 "$RC"; has "head_moved: says HEAD moved" "HEAD moved during the update" "$OUT"
  eq "head_moved: the concurrent commit is still HEAD" concurrent "$top"
  hasnt "head_moved: never claims REBASED" "REBASED" "$OUT"
}
sc_head_moved_cas() { # F1: the branch moves AFTER the HEAD check with a commit that CHANGES the tree (a real `git commit` made
  # while the stash entry is stored): the compare-and-swap refuses, and index + work tree hold the concurrent commit plus the
  # user's own uncommitted change (never a revert of the concurrent commit), stash list and worktree list as before
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"; printf 'my uncommitted\n' >"$W/shared.txt"
  local hd; hd=$(hooks_dir "$W")
  printf '#!/bin/sh\n[ "$1" = committed ] || exit 0\n[ -e "%s/moved" ] && exit 0\nm=; while read o n r; do [ "$r" = refs/stash ] && m=1; done\n[ -n "$m" ] || exit 0\n: >"%s/moved"\ncd "%s" || exit 0\nunset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX\nprintf "teammate tool commit\\n" >conc.txt\ngit add conc.txt && git commit -q -m concurrent >/dev/null 2>&1\nexit 0\n' "$S" "$S" "$W" >"$hd/reference-transaction"; chmod +x "$hd/reference-transaction"
  run_upd --only .
  check "head_moved_cas: the concurrent commit happened" test -e "$S/moved"
  eq "head_moved_cas: exit 1" 1 "$RC"; has "head_moved_cas: says HEAD moved" "HEAD moved during the update" "$OUT"
  has "head_moved_cas: says nothing changed" "nothing changed" "$OUT"; hasnt "head_moved_cas: never claims REBASED" "REBASED" "$OUT"
  eq "head_moved_cas: the concurrent commit is kept" concurrent "$(git -C "$W" log -1 --format=%s)"
  eq "head_moved_cas: concurrent file on disk" "teammate tool commit" "$(cat "$W/conc.txt" 2>/dev/null)"
  eq "head_moved_cas: index equals the new HEAD (no reverted commit staged)" "" "$(git -C "$W" diff --cached --name-status HEAD)"
  eq "head_moved_cas: status is only the user's change" " M shared.txt|" "$(git -C "$W" status --porcelain --untracked-files=all --ignore-submodules=all | tr '\n' '|')"
  eq "head_moved_cas: uncommitted change back" "my uncommitted" "$(cat "$W/shared.txt")"
  eq "head_moved_cas: stash list as before" 0 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
  eq "head_moved_cas: worktree list as before" 1 "$(git -C "$W" worktree list --porcelain | grep -c '^worktree ')"
}
# ── round 3: a REAL concurrent writer at every failure exit of the publish step (apply_result) ──
hooks_dir() { local hd; hd=$(git -C "$1" rev-parse --git-path hooks); case "$hd" in /*) ;; *) hd="$1/$hd" ;; esac; mkdir -p "$hd"; printf '%s' "$hd"; }
ustate() { # the user's state without the reflog (a refused-then-rolled-back move adds reflog entries, nothing else)
  local d="$1"
  printf 'HEAD=%s branch=%s\n' "$(head_of "$d")" "$(git -C "$d" symbolic-ref -q HEAD || echo detached)"
  printf 'status=%s\n' "$(git -C "$d" status --porcelain --untracked-files=all --ignore-submodules=all | tr '\n' '|')"
  printf 'cached=%s\n' "$(git -C "$d" diff --cached | cksum)"; printf 'unstaged=%s\n' "$(git -C "$d" diff | cksum)"
  printf 'stash=%s worktrees=%s\n' "$(git -C "$d" stash list | wc -l | tr -d ' ')" "$(git -C "$d" worktree list --porcelain | grep -c '^worktree ')"
  local f; for f in $(git -C "$d" status --porcelain --untracked-files=all --ignore-submodules=all | awk '{print $NF}'); do
    [ -f "$d/$f" ] && printf 'file %s=%s\n' "$f" "$(cksum <"$d/$f")"; done
}
# hook_on_main_move DIR MARKER SHELL-BODY → reference-transaction hook running BODY once, when refs/heads/main of DIR is moved
# by a process whose cwd is DIR (the publish step's compare-and-swap; the temporary worktree's rebase runs elsewhere)
hook_on_main_move() {
  local hd; hd=$(hooks_dir "$1")
  printf '#!/bin/sh\n[ "$1" = committed ] || exit 0\n[ "$PWD" = "%s" ] || exit 0\n[ -e "%s" ] && exit 0\nm=; while read o n r; do [ "$r" = refs/heads/main ] && m=1; done\n[ -n "$m" ] || exit 0\n: >"%s"\ncd "%s" || exit 0\n%s\nexit 0\n' "$1" "$2" "$2" "$1" "$3" >"$hd/reference-transaction"
  chmod +x "$hd/reference-transaction"
}
sc_edit_during_check() { # the user's editor saves a newer edit while the rebase is checked in the temporary worktree:
  # the publish step refuses, both edits stay in the file, nothing changed (reviewer mutant R2)
  mkworld; advance main root.txt "root v2 (upstream)" "upstream: root"; cf "$W" local.txt "local committed" "local: commit"
  printf 'MY EDIT\n' >>"$W/shared.txt"
  local hd pre; hd=$(hooks_dir "$W"); pre=$(head_of "$W")
  printf '#!/bin/sh\n[ "$1" = committed ] || exit 0\n[ "$PWD" = "%s" ] && exit 0\n[ -e "%s/fired" ] && exit 0\n: >"%s/fired"; printf "NEWER EDIT\\n" >>"%s/shared.txt"\n' "$W" "$S" "$S" "$W" >"$hd/reference-transaction"; chmod +x "$hd/reference-transaction"
  run_upd --only .
  check "edit_during_check: the edit was saved during the check" test -e "$S/fired"
  eq "edit_during_check: exit 1" 1 "$RC"; has "edit_during_check: says the changes changed" "changed during the update" "$OUT"
  has "edit_during_check: says nothing changed" "nothing changed" "$OUT"
  eq "edit_during_check: both edits kept" "base line|MY EDIT|NEWER EDIT|" "$(tr '\n' '|' <"$W/shared.txt")"
  eq "edit_during_check: HEAD unchanged" "$pre" "$(head_of "$W")"
  eq "edit_during_check: stash list as before" 0 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
  eq "edit_during_check: worktree list as before" 1 "$(git -C "$W" worktree list --porcelain | grep -c '^worktree ')"
}
sc_edit_at_cas() { # the editor saves at the very moment the branch is moved (after every earlier check): the move is undone,
  # the saved edit is never overwritten, nothing changed (dirty variant: the edit is added to the user's own change)
  local pre u
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"; printf 'my uncommitted\n' >"$W/shared.txt"
  pre=$(head_of "$W"); hook_on_main_move "$W" "$S/fired" 'printf "EDIT AT MOVE\n" >>shared.txt'
  run_upd --only .
  check "edit_at_cas(dirty): the edit was saved at the move" test -e "$S/fired"
  eq "edit_at_cas(dirty): exit 1" 1 "$RC"; has "edit_at_cas(dirty): says nothing changed" "nothing changed" "$OUT"
  hasnt "edit_at_cas(dirty): never claims REBASED" "REBASED" "$OUT"
  eq "edit_at_cas(dirty): both the change and the edit kept" "my uncommitted|EDIT AT MOVE|" "$(tr '\n' '|' <"$W/shared.txt")"
  eq "edit_at_cas(dirty): HEAD back where it was" "$pre" "$(head_of "$W")"
  eq "edit_at_cas(dirty): status as before" " M shared.txt|" "$(git -C "$W" status --porcelain --untracked-files=all --ignore-submodules=all | tr '\n' '|')"
  eq "edit_at_cas(dirty): stash list as before" 0 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"
  pre=$(head_of "$W"); hook_on_main_move "$W" "$S/fired" 'printf "EDIT AT MOVE\n" >>root.txt'
  run_upd --only .
  eq "edit_at_cas(clean): exit 1" 1 "$RC"; has "edit_at_cas(clean): says nothing changed" "nothing changed" "$OUT"
  eq "edit_at_cas(clean): the edit kept" "root v1|EDIT AT MOVE|" "$(tr '\n' '|' <"$W/root.txt")"
  eq "edit_at_cas(clean): HEAD back where it was" "$pre" "$(head_of "$W")"
}
sc_stash_store_refused() { # saving the uncommitted changes is refused (a reference-transaction hook rejects refs/stash): nothing changed
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"; printf 'my uncommitted\n' >"$W/shared.txt"
  local hd u; hd=$(hooks_dir "$W"); u=$(ustate "$W")
  printf '#!/bin/sh\n[ "$1" = prepared ] || exit 0\nwhile read o n r; do [ "$r" = refs/stash ] && exit 1; done\nexit 0\n' >"$hd/reference-transaction"; chmod +x "$hd/reference-transaction"
  run_upd --only .
  eq "stash_store_refused: exit 1" 1 "$RC"; has "stash_store_refused: says why" "could not save your uncommitted changes" "$OUT"
  eq "stash_store_refused: user state as before" "$u" "$(ustate "$W")"
}
sc_reset_fails() { # the index is locked by another git process right after the branch move: the work tree cannot be cleared;
  # the move is undone and the user's state is as before (the changes were never taken out of the work tree)
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"; printf 'my uncommitted\n' >"$W/shared.txt"
  local u; u=$(ustate "$W"); hook_on_main_move "$W" "$S/fired" ': >.git/index.lock'
  run_upd --only .
  check "reset_fails: the index was locked at the move" test -e "$S/fired"
  rm -f "$W/.git/index.lock"
  eq "reset_fails: exit 1" 1 "$RC"; has "reset_fails: names the step" "could not clear the work tree" "$OUT"
  has "reset_fails: says nothing changed" "nothing changed" "$OUT"
  eq "reset_fails: user state as before" "$u" "$(ustate "$W")"
}
sc_switch_fails() { # another tool writes an untracked file where the update adds one, right after the branch move: the switch is
  # refused, the move is undone, the user's uncommitted changes come back, the untracked file is kept (mutants R5, R6)
  mkworld; advance main new.txt "upstream new" "root: add new.txt"; cf "$W" l.txt x "local"; printf 'my uncommitted\n' >"$W/shared.txt"
  local pre; pre=$(head_of "$W"); hook_on_main_move "$W" "$S/fired" 'printf "other tool\n" >new.txt'
  run_upd --only .
  check "switch_fails: the file was written at the move" test -e "$S/fired"
  eq "switch_fails: exit 1" 1 "$RC"; has "switch_fails: names the step" "the work tree could not be switched" "$OUT"
  has "switch_fails: says nothing changed" "nothing changed" "$OUT"
  eq "switch_fails: HEAD back where it was" "$pre" "$(head_of "$W")"
  eq "switch_fails: uncommitted change back" "my uncommitted" "$(cat "$W/shared.txt")"
  eq "switch_fails: untracked file kept" "other tool" "$(cat "$W/new.txt")"
  eq "switch_fails: status" " M shared.txt|?? new.txt|" "$(git -C "$W" status --porcelain --untracked-files=all --ignore-submodules=all | tr '\n' '|')"
  eq "switch_fails: stash list as before" 0 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
  eq "switch_fails: worktree list as before" 1 "$(git -C "$W" worktree list --porcelain | grep -c '^worktree ')"
}
sc_apply_after_publish() { # a tracked file is edited after the switch, just before the uncommitted changes are re-applied (hook on
  # ORIG_HEAD): the update is published, the user's changes stay SAFE in the stash list, the result says CONFLICT, exit 3
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"; printf 'my uncommitted\n' >"$W/shared.txt"
  local hd; hd=$(hooks_dir "$W")
  printf '#!/bin/sh\n[ "$1" = committed ] || exit 0\n[ "$PWD" = "%s" ] || exit 0\n[ -e "%s/fired" ] && exit 0\nm=; while read o n r; do [ "$r" = ORIG_HEAD ] && m=1; done\n[ -n "$m" ] || exit 0\n: >"%s/fired"; printf "CONCURRENT\\n" >>"%s/shared.txt"\n' "$W" "$S" "$S" "$W" >"$hd/reference-transaction"; chmod +x "$hd/reference-transaction"
  run_upd --only .
  check "apply_after_publish: the edit happened" test -e "$S/fired"
  eq "apply_after_publish: exit 3" 3 "$RC"; has "apply_after_publish: says the re-apply conflicted" "re-applying your uncommitted changes conflicted" "$OUT"
  has "apply_after_publish: the message names what git said (AP_FILES travels in the child's result file)" "conflicted: error: Your local changes" "$OUT"
  eq "apply_after_publish: update published" "$(git -C "$R/main.git" rev-parse main)" "$(git -C "$W" rev-parse HEAD~1)"
  eq "apply_after_publish: changes SAFE in the stash list" 1 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
  has "apply_after_publish: the stash holds the user's change" "my uncommitted" "$(git -C "$W" stash show -p 2>/dev/null)"
  has "apply_after_publish: the concurrent edit kept" "CONCURRENT" "$(cat "$W/shared.txt")"
  eq "apply_after_publish: worktree list as before" 1 "$(git -C "$W" worktree list --porcelain | grep -c '^worktree ')"
}
sc_staged_split() { # staged and unstaged parts of an uncommitted change keep their split (reviewer mutant R1)
  mkworld; advance main root.txt "root v2 (upstream)" "upstream: root"; cf "$W" local.txt "local committed" "local: commit"
  printf 'STAGED edit\n' >>"$W/shared.txt"; git -C "$W" add shared.txt; printf 'UNSTAGED edit\n' >>"$W/shared.txt"
  printf 'only unstaged\n' >"$W/local.txt"
  run_upd --only .
  eq "staged_split: exit 0" 0 "$RC"; has "staged_split: REBASED" "REBASED" "$OUT"
  eq "staged_split: status keeps the split" " M local.txt|MM shared.txt|" "$(git -C "$W" status --porcelain --untracked-files=all --ignore-submodules=all | tr '\n' '|')"
  local c; c=$(git -C "$W" diff --cached shared.txt)
  has "staged_split: staged part staged" "+STAGED edit" "$c"; hasnt "staged_split: unstaged part not staged" "UNSTAGED" "$c"
  has "staged_split: unstaged part in the work tree" "+UNSTAGED edit" "$(git -C "$W" diff shared.txt)"
  eq "staged_split: stash list empty" 0 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
}
sc_dir2file() { # M2: upstream replaces a tracked directory by a file; untracked AND ignored files inside it (plus a dirty
  # tracked change elsewhere): CONFLICT naming the files, nothing changed, nothing lost
  mkworld; local w u; w=$(mktemp -d "$S/adv2.XXXXXX"); git clone -q "$R/main.git" "$w/c" 2>/dev/null
  cf "$w/c" d/a.txt "a" "add d/a"; git -C "$w/c" push -q origin HEAD:main
  git -C "$W" pull -q --no-rebase origin main 2>/dev/null
  git -C "$w/c" rm -q -r d; printf 'now a file\n' >"$w/c/d"; git -C "$w/c" add d; tick; git -C "$w/c" commit -q -m "d becomes a file"; git -C "$w/c" push -q origin HEAD:main
  cf "$W" l.txt x "local"; printf 'my uncommitted\n' >"$W/shared.txt"
  printf 'PRECIOUS untracked\n' >"$W/d/notes.txt"; printf 'd/*.log\n' >>"$W/.git/info/exclude"; printf 'ignored precious\n' >"$W/d/run.log"
  u=$(ustate "$W"); run_upd --only .
  eq "dir2file: exit 3" 3 "$RC"; has "dir2file: CONFLICT" "CONFLICT" "$OUT"
  has "dir2file: names the untracked file" "d/notes.txt" "$OUT"; has "dir2file: names the ignored file" "d/run.log" "$OUT"
  has "dir2file: says nothing changed" "nothing changed" "$OUT"
  eq "dir2file: untracked kept" "PRECIOUS untracked" "$(cat "$W/d/notes.txt")"; eq "dir2file: ignored kept" "ignored precious" "$(cat "$W/d/run.log")"
  eq "dir2file: user state as before" "$u" "$(ustate "$W")"
}
sc_parent_file() { # an untracked FILE stands where the update needs a directory: CONFLICT naming it, nothing changed (mutant R7)
  mkworld; advance main x/y.txt "upstream y" "root: add x/y.txt"; cf "$W" l.txt x "local"; printf 'my untracked x\n' >"$W/x"
  local u; u=$(ustate "$W"); run_upd --only .
  eq "parent_file: exit 3" 3 "$RC"; has "parent_file: names the file" "would be overwritten by the update: x;" "$OUT"
  eq "parent_file: file kept" "my untracked x" "$(cat "$W/x")"; eq "parent_file: user state as before" "$u" "$(ustate "$W")"
}
sc_moved_submodule() { # F2: a submodule whose saved git directory holds commits on no remote is never initialised over (moved
  # path upstream, or deinit -f); the old directory is named; a clean moved one is initialised and the old directory named
  local lc
  mkworld; cf "$W/own" ownlocal.txt "mine" "own: LOCAL unpushed"; lc=$(head_of "$W/own")
  local w; w=$(mktemp -d "$S/mv.XXXXXX"); git clone -q --recursive "$R/main.git" "$w/c" 2>/dev/null
  mkdir -p "$w/c/lib"; git -C "$w/c" mv own lib/own; tick; git -C "$w/c" commit -q -m "move own to lib/own"; git -C "$w/c" push -q origin HEAD:main
  run_upd
  eq "moved_submodule(unpushed): exit 0" 0 "$RC"
  has "moved_submodule(unpushed): lib/own SKIPPED" "SKIPPED      lib/own" "$OUT"
  has "moved_submodule(unpushed): names the unpushed commit" "${lc:0:7}" "$OUT"
  has "moved_submodule(unpushed): names the old directory" "$(cd "$W/own" && pwd -P)" "$OUT"
  check "moved_submodule(unpushed): not initialised over" test ! -e "$W/lib/own/.git"
  eq "moved_submodule(unpushed): local commit still checked out in the old directory" "$lc" "$(head_of "$W/own")"
  eq "moved_submodule(unpushed): local file still there" "mine" "$(cat "$W/own/ownlocal.txt" 2>/dev/null)"
  mkworld; w=$(mktemp -d "$S/mv.XXXXXX"); git clone -q --recursive "$R/main.git" "$w/c" 2>/dev/null
  mkdir -p "$w/c/lib"; git -C "$w/c" mv own lib/own; tick; git -C "$w/c" commit -q -m "move own to lib/own"; git -C "$w/c" push -q origin HEAD:main
  run_upd
  eq "moved_submodule(clean): exit 0" 0 "$RC"; check "moved_submodule(clean): initialised at the new path" test -e "$W/lib/own/.git"
  has "moved_submodule(clean): names the old directory as no longer used" "no longer used" "$OUT"
  mkworld; cf "$W/own" ownlocal.txt "mine" "own: LOCAL unpushed"; lc=$(head_of "$W/own"); git -C "$W" submodule -q deinit -f own 2>/dev/null
  run_upd
  has "moved_submodule(deinit): own SKIPPED" "SKIPPED      own" "$OUT"; check "moved_submodule(deinit): not initialised" test ! -e "$W/own/.git"
  eq "moved_submodule(deinit): saved git directory keeps the commit" "$lc" "$(git -C "$W/.git/modules/own" rev-parse HEAD)"
}
sc_reltmp() { # M1: a relative TMPDIR is made absolute; a TMPDIR inside the repository is refused before anything is done
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"; mkdir -p "$S/cwd/reltmp"
  OUT=$(cd "$S/cwd" && env TMPDIR=reltmp UPDATE_STATE_DIR="$S/state" UPDATE_OWN_ORGS="$OWN" bash "$UPDATE_SH" --root "$W" --no-color --only . 2>&1 </dev/null); RC=$?
  eq "reltmp: exit 0" 0 "$RC"; has "reltmp: REBASED" "REBASED" "$OUT"
  eq "reltmp: nothing left in the repository" "" "$(git -C "$W" status --porcelain --untracked-files=all --ignore-submodules=all)"
  eq "reltmp: worktree list" 1 "$(git -C "$W" worktree list --porcelain | grep -c '^worktree ')"
  advance main root.txt "root v3" "root: v3"; mkdir -p "$W/.tmpin"; local pre; pre=$(head_of "$W")
  OUT=$(env TMPDIR="$W/.tmpin" UPDATE_STATE_DIR="$S/state" UPDATE_OWN_ORGS="$OWN" bash "$UPDATE_SH" --root "$W" --no-color --only . 2>&1 </dev/null); RC=$?
  eq "reltmp(inside): exit 2" 2 "$RC"; has "reltmp(inside): says why" "inside the repository" "$OUT"
  eq "reltmp(inside): HEAD unchanged" "$pre" "$(head_of "$W")"
}
sc_sigint_init() { # Ctrl-C / hang-up to the whole process group while a submodule is initialised: the init is not cut
  # half-way (git runs in its own process group, so the signal reaches the script only), then exit 130
  command -v python3 >/dev/null 2>&1 || { ok "sigint_init: skipped (no python3)"; return; }
  local sig hd bp n rc o pth
  for sig in INT HUP HUP-no-timeout; do   # the last: no timeout/gtimeout, so the built-in watchdog runs git directly
    pth="$PATH"
    mkworld; git -C "$W" submodule -q deinit -f own 2>/dev/null
    hd="$(git -C "$W" rev-parse --git-common-dir)"; case "$hd" in /*) ;; *) hd="$W/$hd" ;; esac; hd="$hd/modules/own/hooks"
    mkdir -p "$hd"; printf '#!/bin/sh\n: > "%s/init.started"\nsleep 3\n: > "%s/init.finished"\n' "$S" "$S" >"$hd/post-checkout"; chmod +x "$hd/post-checkout"
    rm -f "$S/pg"; [ "$sig" = HUP-no-timeout ] && pth=$(mk_nf_path timeout gtimeout)
    python3 -I -c 'import os,signal,sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.setsid(); open(sys.argv[1],"w").write(str(os.getpid())); os.execvp(sys.argv[2], sys.argv[2:])' \
      "$S/pg" env PATH="$pth" UPDATE_STATE_DIR="$S/state" UPDATE_OWN_ORGS="$OWN" bash "$UPDATE_SH" --root "$W" --no-color --no-fetch >"$S/int.out" 2>&1 </dev/null &
    bp=$! n=0; while [ ! -e "$S/init.started" ] && [ $n -lt 200 ]; do sleep 0.05; n=$((n+1)); done
    check "sigint_init($sig): init step reached" test -e "$S/init.started"
    kill -"${sig%%-*}" -- "-$(cat "$S/pg")" 2>/dev/null
    wait "$bp"; rc=$?; o=$(cat "$S/int.out")
    eq "sigint_init($sig): exit 130" 130 "$rc"; has "sigint_init($sig): RESULT INTERRUPTED" "RESULT: INTERRUPTED" "$o"
    check "sigint_init($sig): the init finished (not cut half-way)" test -e "$S/init.finished"
    check "sigint_init($sig): submodule checked out" test -e "$W/own/.git"
  done
}
# ── round 5 ──
# run_upd_pg ARGS… → OUT, RC: update.sh as the leader of its own process group (its pgid in $S/pg), like a terminal job
run_upd_pg() {
  rm -f "$S/pg"
  python3 -I -c 'import os,signal,sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.setsid(); open(sys.argv[1],"w").write(str(os.getpid())); os.execvp(sys.argv[2], sys.argv[2:])' \
    "$S/pg" env UPDATE_STATE_DIR="$S/state" UPDATE_OWN_ORGS="$OWN" bash "$UPDATE_SH" --root "$W" --no-color "$@" >"$S/pg.out" 2>&1 </dev/null &
  local bp=$!; wait "$bp"; RC=$?; OUT=$(cat "$S/pg.out" 2>/dev/null)
}
# kill_pg_text SIG → shell text that sends SIG to update.sh's process group (pgid read from $S/pg), then waits a little
# (`kill -SIG -PGID`: no `--`, which dash's kill rejects as "Illegal number")
kill_pg_text() { printf 'pg=$(cat "%s/pg"); case "$pg" in ""|*[!0-9]*) ;; *) [ "$pg" -gt 1 ] && kill -%s "-$pg" 2>/dev/null ;; esac\nsleep 0.5' "$S" "$1"; }
sc_sig_publish() { # A: TERM / hang-up to the whole process group while the publish step moves the branch (reference-transaction
  # hook) and while it writes the work tree (smudge filter): the step is completed, never cut, then exit 130 with the truth
  command -v python3 >/dev/null 2>&1 || { ok "sig_publish: skipped (no python3)"; return; }
  local sig at up
  for sig in TERM HUP; do for at in cas switch; do
    mkworld; advance main root.txt "root v2 UPSTREAM" "upstream: root v2"; cf "$W" l.txt x "local"; printf 'my uncommitted\n' >"$W/shared.txt"
    if [ "$at" = cas ]; then hook_on_main_move "$W" "$S/fired" "$(kill_pg_text "$sig")"
    else
      printf 'if [ "$PWD" = "%s" ] && [ ! -e "%s/fired" ]; then\n: >"%s/fired"\n%s\nfi\ncat\n' "$W" "$S" "$S" "$(kill_pg_text "$sig")" >"$S/smudge.sh"; chmod +x "$S/smudge.sh"
      git -C "$W" config filter.slow.smudge "$S/smudge.sh"; git -C "$W" config filter.slow.clean cat
      printf 'root.txt filter=slow\n' >>"$W/.git/info/attributes"
    fi
    run_upd_pg --only .; up=$(git -C "$R/main.git" rev-parse main)
    check "sig_publish($sig@$at): the signal was sent at that step" test -e "$S/fired"
    eq "sig_publish($sig@$at): exit 130" 130 "$RC"; has "sig_publish($sig@$at): RESULT INTERRUPTED" "RESULT: INTERRUPTED" "$OUT"
    has "sig_publish($sig@$at): says the step was completed" "which was completed first" "$OUT"
    has "sig_publish($sig@$at): REBASED reported" "REBASED" "$OUT"
    eq "sig_publish($sig@$at): published on top of upstream" "$up" "$(git -C "$W" rev-parse HEAD~1)"
    eq "sig_publish($sig@$at): work tree holds the update" "root v2 UPSTREAM" "$(cat "$W/root.txt")"
    eq "sig_publish($sig@$at): status is only the user's change" " M shared.txt|" "$(git -C "$W" status --porcelain --untracked-files=all --ignore-submodules=all | tr '\n' '|')"
    eq "sig_publish($sig@$at): stash list empty" 0 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
    eq "sig_publish($sig@$at): worktree list" 1 "$(git -C "$W" worktree list --porcelain | grep -c '^worktree ')"
  done; done
}
sc_publish_window() { # B: a real `git commit` in the window after the branch moved and before the work tree is switched records
  # the PRE-update files on top of the update: never reported REBASED; CONFLICT, exit 3, the commit and the files kept
  local v cmd
  for v in clean staged; do
    mkworld; advance main root.txt "root v2 UPSTREAM" "upstream: root v2"; cf "$W" l.txt x "local"
    case "$v" in
      clean) cmd='git commit -q --allow-empty -m concurrent' ;;
      staged) printf 'my staged\n' >>"$W/shared.txt"; git -C "$W" add shared.txt; cmd='git commit -q -m concurrent' ;;
    esac
    hook_on_main_move "$W" "$S/fired" "unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX; $cmd >/dev/null 2>&1"
    run_upd --only .
    check "publish_window($v): the commit was made in the window" test -e "$S/fired"
    eq "publish_window($v): exit 3" 3 "$RC"; has "publish_window($v): CONFLICT" "CONFLICT" "$OUT"
    has "publish_window($v): says what happened" "another git command moved the branch" "$OUT"
    hasnt "publish_window($v): never claims REBASED" "REBASED" "$OUT"
    has "publish_window($v): says the work tree was not touched" "Index and work tree were not touched" "$OUT"
    eq "publish_window($v): work tree still holds the pre-update file" "root v1" "$(cat "$W/root.txt")"
    eq "publish_window($v): the concurrent commit kept" concurrent "$(git -C "$W" log -1 --format=%s)"
    [ "$v" = staged ] && has "publish_window($v): the staged change kept" "my staged" "$(git -C "$W" show HEAD:shared.txt)"
    eq "publish_window($v): worktree list" 1 "$(git -C "$W" worktree list --porcelain | grep -c '^worktree ')"
  done
}
sc_gitdir_gone() { # C: the saved git directory holds an unpushed commit and its old checkout was removed (git run inside the saved
  # git directory fails then): never initialised over it, same path or moved path
  local v lc w p
  for v in same moved; do
    mkworld; cf "$W/own" ownlocal.txt "mine" "own: LOCAL unpushed"; lc=$(head_of "$W/own"); p=own
    if [ "$v" = moved ]; then
      w=$(mktemp -d "$S/mv.XXXXXX"); git clone -q --recursive "$R/main.git" "$w/c" 2>/dev/null
      mkdir -p "$w/c/lib"; git -C "$w/c" mv own lib/own; tick; git -C "$w/c" commit -q -m "move own to lib/own"; git -C "$w/c" push -q origin HEAD:main
      run_upd; p=lib/own
    fi
    SAFE_RM_ALLOWED_ROOTS="$W" safe_rm_rf "$W/own"
    run_upd
    has "gitdir_gone($v): $p SKIPPED" "SKIPPED      $p" "$OUT"
    has "gitdir_gone($v): names the unpushed commit" "${lc:0:7}" "$OUT"
    check "gitdir_gone($v): not initialised over it" test ! -e "$W/$p/.git"
    eq "gitdir_gone($v): the saved git directory keeps the commit as HEAD" "$lc" "$(git --git-dir="$W/.git/modules/own" --work-tree=/ rev-parse HEAD 2>/dev/null)"
  done
}
sc_moved_submodule_dry() { # G1: a dry run applies the same saved-git-directory check (never says it would initialise over it)
  local lc w
  mkworld; cf "$W/own" ownlocal.txt "mine" "own: LOCAL unpushed"; lc=$(head_of "$W/own")
  w=$(mktemp -d "$S/mv.XXXXXX"); git clone -q --recursive "$R/main.git" "$w/c" 2>/dev/null
  mkdir -p "$w/c/lib"; git -C "$w/c" mv own lib/own; tick; git -C "$w/c" commit -q -m "move own to lib/own"; git -C "$w/c" push -q origin HEAD:main
  git -C "$W" pull -q --no-rebase --no-recurse-submodules origin main 2>/dev/null
  run_upd --dry-run --no-fetch
  has "moved_submodule_dry: lib/own SKIPPED" "SKIPPED      lib/own" "$OUT"
  has "moved_submodule_dry: names the unpushed commit" "${lc:0:7}" "$OUT"
  hasnt "moved_submodule_dry: never says it would initialise" "would initialise at recorded commit" "$OUT"
  check "moved_submodule_dry: nothing initialised" test ! -e "$W/lib/own/.git"
}
sc_switch_halfway() { # D: a clean fast-forward whose switch fails half-way (a read-only directory): the files already written are
  # named, never "nothing changed"; HEAD back where it was
  mkworld; local w pre; w=$(mktemp -d "$S/hw.XXXXXX"); git clone -q "$R/main.git" "$w/c" 2>/dev/null
  cf "$w/c" a.txt "a v1" "add a"; cf "$w/c" ro/b.txt "b v1" "add ro/b"; git -C "$w/c" push -q origin HEAD:main
  git -C "$W" pull -q --ff-only origin main 2>/dev/null
  cf "$w/c" a.txt "a v2" "a v2"; cf "$w/c" ro/b.txt "b v2" "b v2"; git -C "$w/c" push -q origin HEAD:main
  pre=$(head_of "$W"); chmod 555 "$W/ro"
  run_upd --only .; chmod 755 "$W/ro"
  eq "switch_halfway: exit 3" 3 "$RC"; has "switch_halfway: CONFLICT" "CONFLICT" "$OUT"
  has "switch_halfway: says files were written" "the switch had already written" "$OUT"
  has "switch_halfway: names the written file" "a.txt" "$OUT"
  hasnt "switch_halfway: never says nothing changed" "nothing changed" "$OUT"
  eq "switch_halfway: HEAD back where it was" "$pre" "$(head_of "$W")"
}
sc_partial_reset() { # H/RM4: clearing the work tree fails half-way (read-only directory): the changes that could not be put back
  # stay SAFE in the stash list (never dropped), CONFLICT, exit 3
  mkworld; local w; w=$(mktemp -d "$S/pr.XXXXXX"); git clone -q "$R/main.git" "$w/c" 2>/dev/null
  cf "$w/c" a.txt "a v1" "add a"; cf "$w/c" ro/b.txt "b v1" "add ro/b"; git -C "$w/c" push -q origin HEAD:main
  git -C "$W" pull -q --ff-only origin main 2>/dev/null
  advance main root.txt "root v2" "upstream: root"; cf "$W" local.txt "x" "local"
  printf 'PRECIOUS A EDIT\n' >"$W/a.txt"; printf 'b edit\n' >"$W/ro/b.txt"; chmod 555 "$W/ro"
  run_upd --only .; chmod 755 "$W/ro"
  eq "partial_reset: exit 3" 3 "$RC"; has "partial_reset: says the changes are SAFE" "SAFE in 'git stash list'" "$OUT"
  eq "partial_reset: one stash entry" 1 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
  has "partial_reset: the stash holds the change" "PRECIOUS A EDIT" "$(git -C "$W" stash show -p 2>/dev/null)"
}
sc_stage_during_check() { # H/RM5: the user stages the change while the check runs: the staged/unstaged split changed, nothing changed
  mkworld; advance main root.txt "root v2" "upstream: root"; cf "$W" local.txt "x" "local"; printf 'MY EDIT\n' >>"$W/shared.txt"
  local hd; hd=$(hooks_dir "$W")
  printf '#!/bin/sh\n[ "$1" = committed ] || exit 0\n[ "$PWD" = "%s" ] && exit 0\n[ -e "%s/fired" ] && exit 0\n: >"%s/fired"\ncd "%s" && env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_PREFIX git add shared.txt\nexit 0\n' "$W" "$S" "$S" "$W" >"$hd/reference-transaction"; chmod +x "$hd/reference-transaction"
  run_upd --only .
  check "stage_during_check: staged during the check" test -e "$S/fired"
  eq "stage_during_check: exit 1" 1 "$RC"; has "stage_during_check: says nothing changed" "nothing changed" "$OUT"
  eq "stage_during_check: status keeps the staged change" "M  shared.txt|" "$(git -C "$W" status --porcelain --untracked-files=no | tr '\n' '|')"
}
sc_theirs_stash() { # H/RM1, RM12: another process stores its own stash entry during the publish step (at the branch move and
  # at ORIG_HEAD); the update only ever drops the entry it stored itself
  local x hd at
  for at in move orig; do
    mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"
    printf 'their wip\n' >>"$W/root.txt"; x=$(git -C "$W" stash create); git -C "$W" checkout -q -- root.txt
    printf 'my uncommitted\n' >"$W/shared.txt"
    if [ "$at" = move ]; then
      hook_on_main_move "$W" "$S/fired" "unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX; git stash store -m theirs $x; printf 'EDIT\n' >>l.txt"
    else
      hd=$(hooks_dir "$W")
      printf '#!/bin/sh\n[ "$1" = committed ] || exit 0\n[ "$PWD" = "%s" ] || exit 0\n[ -e "%s/fired" ] && exit 0\nm=; while read o n r; do [ "$r" = ORIG_HEAD ] && m=1; done\n[ -n "$m" ] || exit 0\n: >"%s/fired"\nunset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX\ngit stash store -m theirs %s\n' "$W" "$S" "$S" "$x" >"$hd/reference-transaction"; chmod +x "$hd/reference-transaction"
    fi
    run_upd --only .
    check "theirs_stash($at): the other entry was stored" test -e "$S/fired"
    eq "theirs_stash($at): the other process's entry kept" 1 "$(git -C "$W" stash list | grep -c theirs)"
    has "theirs_stash($at): the update's own entry named" "stays in 'git stash list'" "$OUT"
  done
}
sc_switch_fails_dirty_back() { # H/RM7, RM11: the switch fails, and a file is edited when the branch is moved back: the user's
  # changes are not applied over that edit, they stay SAFE in the stash list, CONFLICT, exit 3 (never "nothing changed")
  mkworld; advance main new.txt "upstream new" "root: add new.txt"; cf "$W" l.txt x "local"; printf 'my uncommitted\n' >"$W/shared.txt"
  local hd; hd=$(hooks_dir "$W")
  printf '#!/bin/sh\n[ "$1" = committed ] || exit 0\n[ "$PWD" = "%s" ] || exit 0\nm=; while read o n r; do [ "$r" = refs/heads/main ] && m=1; done\n[ -n "$m" ] || exit 0\nif [ ! -e "%s/fired1" ]; then : >"%s/fired1"; printf "other tool\\n" >new.txt\nelif [ ! -e "%s/fired2" ]; then : >"%s/fired2"; printf "EDIT AT BACK\\n" >>root.txt; fi\nexit 0\n' "$W" "$S" "$S" "$S" "$S" >"$hd/reference-transaction"; chmod +x "$hd/reference-transaction"
  run_upd --only .
  check "switch_fails_dirty_back: the edit at the move back happened" test -e "$S/fired2"
  eq "switch_fails_dirty_back: exit 3" 3 "$RC"; hasnt "switch_fails_dirty_back: never says nothing changed" "nothing changed" "$OUT"
  has "switch_fails_dirty_back: says the changes are SAFE" "SAFE in 'git stash list'" "$OUT"
  eq "switch_fails_dirty_back: not applied over the edit" "base line" "$(cat "$W/shared.txt")"
  has "switch_fails_dirty_back: the edit kept" "EDIT AT BACK" "$(cat "$W/root.txt")"
  has "switch_fails_dirty_back: the stash holds the change" "my uncommitted" "$(git -C "$W" stash show -p 2>/dev/null)"
}
sc_olddirty() { # H/RM2: the old checkout of a moved submodule has uncommitted changes: the new path is not initialised
  mkworld; local f w; f=$(git -C "$W/own" ls-files -s | awk '$1=="100644" && $4!=".gitmodules"{print $4; exit}'); printf 'precious uncommitted edit\n' >>"$W/own/$f"
  w=$(mktemp -d "$S/mv.XXXXXX"); git clone -q --recursive "$R/main.git" "$w/c" 2>/dev/null
  mkdir -p "$w/c/lib"; git -C "$w/c" mv own lib/own; tick; git -C "$w/c" commit -q -m "move own to lib/own"; git -C "$w/c" push -q origin HEAD:main
  run_upd
  has "olddirty: lib/own SKIPPED" "SKIPPED      lib/own" "$OUT"; has "olddirty: says why" "has uncommitted changes" "$OUT"
  check "olddirty: not initialised" test ! -e "$W/lib/own/.git"
}
sc_gitdir_unreadable() { # H/RM3: the history of the saved git directory cannot be fully read (an object is missing): fail closed
  mkworld; cf "$W/own" o1.txt "one" "own: local 1"; local c1; c1=$(head_of "$W/own"); cf "$W/own" o2.txt "two" "own: local 2"
  git -C "$W" submodule -q deinit -f own 2>/dev/null
  rm -f "$W/.git/modules/own/objects/${c1:0:2}/${c1:2}"
  run_upd --no-fetch
  has "gitdir_unreadable: own SKIPPED" "SKIPPED      own" "$OUT"; has "gitdir_unreadable: says why" "history not fully readable" "$OUT"
  check "gitdir_unreadable: not initialised" test ! -e "$W/own/.git"
}
sc_head_moved_tree() { # F: a commit that CHANGES the tree made while the check runs: the update says HEAD moved, nothing changed
  local v
  for v in clean dirty; do
    mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"
    [ "$v" = dirty ] && printf 'my uncommitted\n' >"$W/shared.txt"
    local hd; hd=$(hooks_dir "$W")
    printf '#!/bin/sh\ncd "%s" && printf "teammate\\n" >conc.txt && env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_PREFIX sh -c "git add conc.txt && git commit -q -m concurrent" >/dev/null 2>&1\nexit 0\n' "$W" >"$hd/post-rewrite"; chmod +x "$hd/post-rewrite"
    run_upd --only .
    eq "head_moved_tree($v): exit 1" 1 "$RC"; has "head_moved_tree($v): says HEAD moved" "HEAD moved during the update" "$OUT"
    eq "head_moved_tree($v): the concurrent commit is HEAD" concurrent "$(git -C "$W" log -1 --format=%s)"
    eq "head_moved_tree($v): stash list empty" 0 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
  done
}
sc_tmpdir_root() { # H/RM6: TMPDIR equal to the repository root itself is refused before anything is done
  mkworld; advance main root.txt "root v2" "root: v2"; local pre; pre=$(head_of "$W")
  OUT=$(env TMPDIR="$W" UPDATE_STATE_DIR="$S/state" UPDATE_OWN_ORGS="$OWN" bash "$UPDATE_SH" --root "$W" --no-color --only . 2>&1 </dev/null); RC=$?
  eq "tmpdir_root: exit 2" 2 "$RC"; has "tmpdir_root: says why" "inside the repository" "$OUT"
  eq "tmpdir_root: HEAD unchanged" "$pre" "$(head_of "$W")"
}
sc_sig_gitdir_check() { # sweep guard (a signal during a $(…) read that decides a write): a TERM to the whole process group
  # while the saved git directory of a moved submodule is read (git shim on `config --get core.worktree`). Such a capture
  # keeps git's output but returns 143; every read there is fail-closed, so the init is never decided on it. Passes on the
  # round-4 script too (no RED: a guard that the fail-closed reads stay fail-closed under a signal)
  command -v python3 >/dev/null 2>&1 || { ok "sig_gitdir_check: skipped (no python3)"; return; }
  mkworld; local f w rg; f=$(git -C "$W/own" ls-files -s | awk '$1=="100644" && $4!=".gitmodules"{print $4; exit}'); printf 'precious uncommitted edit\n' >>"$W/own/$f"
  w=$(mktemp -d "$S/mv.XXXXXX"); git clone -q --recursive "$R/main.git" "$w/c" 2>/dev/null
  mkdir -p "$w/c/lib"; git -C "$w/c" mv own lib/own; tick; git -C "$w/c" commit -q -m "move own to lib/own"; git -C "$w/c" push -q origin HEAD:main
  rg=$(command -v git); mkdir -p "$S/shim"
  printf '#!/bin/sh\ncase " $* " in *" config --get core.worktree "*) if [ ! -e "%s/fired" ]; then : >"%s/fired"; %s; fi ;; esac\nexec "%s" "$@"\n' "$S" "$S" "$(kill_pg_text TERM | tr '\n' ';')" "$rg" >"$S/shim/git"; chmod +x "$S/shim/git"
  PATH="$S/shim:$PATH" run_upd_pg
  check "sig_gitdir_check: the signal was sent during the read" test -e "$S/fired"
  eq "sig_gitdir_check: exit 130" 130 "$RC"; has "sig_gitdir_check: RESULT INTERRUPTED" "RESULT: INTERRUPTED" "$OUT"
  check "sig_gitdir_check: not initialised on a half-read answer" test ! -e "$W/lib/own/.git"
  has "sig_gitdir_check: the old checkout's change kept" "precious uncommitted edit" "$(cat "$W/own/$f")"
}
# ── round 6 (U-01b): structural fix of the signal-window class ──
# Snapshot lines of a run: every one must be complete (the --restore recipe is built from them)
_snap_valid() { # → 0 when every snapshot line has a non-empty repo and path and a 40+ hex head; prints the bad ones
  local f l bad=0; for f in "$S"/state/*.jsonl; do [ -e "$f" ] || continue
    while IFS= read -r l; do
      printf '%s' "$l" | grep -Eq '^\{"repo":"[^"]+","path":"[^"]+","head":"[0-9a-f]{40,}","branch":"[^"]*","stash_count":[0-9]+\}$' || { echo "BAD snapshot line: $l"; bad=1; }
    done <"$f"; done; return $bad
}
# _sweep_shim SIGNAL_TEXT: a git shim that counts every git call ($S/n) and sends the signal at call number $S/target
_sweep_shim() {
  local rg; rg=$(command -v git); mkdir -p "$S/shim"; : >"$S/n"; echo 0 >"$S/target"
  printf '#!/bin/sh\nn=0; read n <"%s/n" 2>/dev/null; n=$((n+1)); echo $n >"%s/n"; echo "$*" >>"%s/calls"\nread t <"%s/target"\nif [ "$n" = "$t" ]; then : >"%s/fired"; %s; fi\nexec "%s" "$@"\n' \
    "$S" "$S" "$S" "$S" "$S" "$1" "$rg" >"$S/shim/git"; chmod +x "$S/shim/git"
}
# _sweep_world W → prepares world A (dirty rebase publish), B (third-party pin move, submodule on a branch), C (init over a saved git
# directory holding an unpushed commit); sets SW_ARGS (update.sh args), SW_PRE (HEAD before)
_sweep_world() {
  local t c0 c1
  mkworld
  case "$1" in
    A) advance main root.txt "root v2 UPSTREAM" "upstream: root v2"; cf "$W" l.txt x "local"; printf 'my uncommitted\n' >"$W/shared.txt"
       SW_ARGS="--only ."; SW_PRE=$(head_of "$W"); SW_LIM="--walk-reflogs --count refs/stash" ;;
    B) advance third third.txt "third v2" "third: v2"; t="$W/vendor/third"; c0=$(head_of "$t"); git -C "$t" fetch -q origin; c1=$(git -C "$t" rev-parse origin/main)
       git -C "$t" checkout -q --detach "$c1"; git -C "$W" add vendor/third; tick; git -C "$W" commit -q -m "root: pin third v2"
       git -C "$t" checkout -q -B main "$c0"; SW_ARGS="--only vendor/third --no-fetch"; SW_PRE="$c0"; SW_C1="$c1"; SW_LIM="checkout --detach" ;;
    C) git -C "$W/own" checkout -q --detach; cf "$W/own" unpushed.txt u "own: unpushed detached work"; SW_PRE=$(head_of "$W/own")
       git -C "$W" submodule -q deinit -f own 2>/dev/null; SW_ARGS="--only own --no-fetch"; SW_LIM="" ;;
    D) SW_PRE=$(head_of "$W/own"); git -C "$W" submodule -q deinit -f own 2>/dev/null; SW_ARGS="--only own --no-fetch"; SW_LIM="submodule update --init" ;;
  esac
}
# _sweep_check W SIG K FIRED → the invariants after a signal at git call K of world W
_sweep_check() {
  local w="$1" tag="sig_sweep($1/$2@$3)" t hd gd snap
  check "$tag: no BAD snapshot line" _snap_valid
  case "$w" in
    A) hd=$(head_of "$W")
       if [ "$hd" = "$SW_PRE" ]; then
         eq "$tag: nothing written: root.txt" "root v1" "$(cat "$W/root.txt")"
         eq "$tag: nothing written: no snapshot" 0 "$(cat "$S"/state/*.jsonl 2>/dev/null | wc -l | tr -d ' ')"
       else
         eq "$tag: written: on top of upstream" "$(git -C "$R/main.git" rev-parse main)" "$(git -C "$W" rev-parse HEAD~1)"
         eq "$tag: written: work tree holds the update" "root v2 UPSTREAM" "$(cat "$W/root.txt")"
         has "$tag: written: snapshot holds the old HEAD" "$SW_PRE" "$(cat "$S"/state/*.jsonl 2>/dev/null)"
       fi
       eq "$tag: the user's change is in the file" "my uncommitted" "$(cat "$W/shared.txt")"
       eq "$tag: status is only the user's change" " M shared.txt|" "$(git -C "$W" status --porcelain --untracked-files=all --ignore-submodules=all | tr '\n' '|')"
       eq "$tag: stash list empty" 0 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
       eq "$tag: worktree list" 1 "$(git -C "$W" worktree list --porcelain | grep -c '^worktree ')" ;;
    B) t="$W/vendor/third"; hd=$(head_of "$t"); snap=$(cat "$S"/state/*.jsonl 2>/dev/null)
       if [ "$hd" = "$SW_PRE" ]; then
         eq "$tag: not moved: still on its branch" main "$(git -C "$t" symbolic-ref -q --short HEAD)"
       else
         eq "$tag: moved: at the pin" "$SW_C1" "$hd"
         has "$tag: moved: snapshot names the repository" '"repo":"vendor/third"' "$snap"
         has "$tag: moved: snapshot keeps the branch" '"branch":"main"' "$snap"
         has "$tag: moved: snapshot keeps the old head" "$SW_PRE" "$snap"
       fi ;;
    D) if [ -e "$W/own/.git" ]; then eq "$tag: initialised at the recorded commit" "$SW_PRE" "$(head_of "$W/own")"; fi
       eq "$tag: worktree list" 1 "$(git -C "$W" worktree list --porcelain | grep -c '^worktree ')" ;;
    C) check "$tag: not initialised" test ! -e "$W/own/.git"
       gd="$W/.git/modules/own"
       eq "$tag: the unpushed commit still reachable" "$SW_PRE" "$(git --git-dir="$gd" rev-parse HEAD 2>/dev/null)" ;;
  esac
}
sc_sig_sweep() { # structural sweep (§11.4.276(C)): a TERM / HUP / INT to the whole process group at EVERY git call of the three write
  # paths (publish, third-party pin move, init): either no write started or it completed with a valid snapshot; nothing is lost
  command -v python3 >/dev/null 2>&1 || { ok "sig_sweep: skipped (no python3)"; return; }
  local w sig k n rc lim
  for w in ${SWEEP_WORLDS:-A B C D}; do
    _sweep_world "$w"; _sweep_shim ":"
    PATH="$S/shim:$PATH" run_upd_pg $SW_ARGS; n=$(cat "$S/n"); rc=$RC
    # the sweep covers the calls up to just past the start of the write (the write itself runs with signals ignored)
    if [ -n "$SW_LIM" ]; then lim=$(grep -n -F -m1 -- "$SW_LIM" "$S/calls" | cut -d: -f1); [ -n "$lim" ] && [ $((lim + 1)) -lt "$n" ] && n=$((lim + 1)); fi
    eq "sig_sweep($w): baseline run counted the git calls" 1 "$([ "$n" -gt 5 ] && echo 1 || echo 0)"
    for sig in ${SWEEP_SIGS:-TERM HUP INT}; do
      for k in $(seq 1 "$n"); do
        # TERM at every call; HUP and INT at every sixth (offset by signal): the whole class stays covered by TERM
        case "$sig" in HUP) [ $((k % 6)) -eq 1 ] || continue ;; INT) [ $((k % 6)) -eq 4 ] || continue ;; esac
        _sweep_world "$w"; _sweep_shim "$(kill_pg_text "$sig" | tr '\n' ';')"; echo "$k" >"$S/target"
        PATH="$S/shim:$PATH" run_upd_pg $SW_ARGS
        if [ -e "$S/fired" ]; then case "$RC" in 130|129|143|0) ;; *) nok "sig_sweep($w/$sig@$k): exit $RC (want 130, or 129/143 before the trap, or 0)" ;; esac; fi
        _sweep_check "$w" "$sig" "$k"
      done
    done
  done
}
sc_sweep_A() { SWEEP_WORLDS=A SWEEP_SIGS=TERM sc_sig_sweep; }
sc_sweep_B() { SWEEP_WORLDS=B SWEEP_SIGS=TERM sc_sig_sweep; }
sc_sweep_C() { SWEEP_WORLDS=C SWEEP_SIGS=TERM sc_sig_sweep; }
sc_sweep_D() { SWEEP_WORLDS=D SWEEP_SIGS=TERM sc_sig_sweep; }
# _final_check W PATTERN NTH → TERM sent at the NTH git call whose arguments contain PATTERN (a baseline run finds its number):
# the write path must then stop at its final INTERRUPTED check and say so (the call is the last read before that check)
sc_final_check() { # §11.4.276(C): one probe per write site; each is the one that fails when that site's final check is removed
  command -v python3 >/dev/null 2>&1 || { ok "final_check: skipped (no python3)"; return; }
  local w pat nth want idx
  for w in A B D; do
    case "$w" in A) pat="rev-parse -q --verify refs/stash"; nth=1; want="stopped after the check; nothing changed" ;;
                 B) pat="symbolic-ref -q --short HEAD"; nth=2; want="stopped before the move; nothing changed" ;;
                 D) pat="submodule update --init"; nth=1; want="stopped before the initialisation; nothing changed" ;; esac
    _sweep_world "$w"; _sweep_shim ":"; : >"$S/calls"; PATH="$S/shim:$PATH" run_upd_pg $SW_ARGS
    idx=$(grep -n -F -- "$pat" "$S/calls" | sed -n "${nth}p" | cut -d: -f1)
    [ "$w" = D ] && idx=$((idx - 2))    # the call before the write is gnx's own `config --get core.sshCommand`, after the check
    check "final_check($w): the probe call was found in the baseline" test -n "$idx"
    _sweep_world "$w"; _sweep_shim "$(kill_pg_text TERM | tr '\n' ';')"; echo "$idx" >"$S/target"
    PATH="$S/shim:$PATH" run_upd_pg $SW_ARGS
    check "final_check($w): the signal was sent" test -e "$S/fired"
    eq "final_check($w): exit 130" 130 "$RC"; has "final_check($w): says it stopped before the write" "$want" "$OUT"
    case "$w" in
      A) eq "final_check(A): HEAD unchanged" "$SW_PRE" "$(head_of "$W")"; eq "final_check(A): no snapshot written" 0 "$(cat "$S"/state/*.jsonl 2>/dev/null | wc -l | tr -d ' ')" ;;
      B) eq "final_check(B): still on its branch" main "$(git -C "$W/vendor/third" symbolic-ref -q --short HEAD)"; eq "final_check(B): no snapshot written" 0 "$(cat "$S"/state/*.jsonl 2>/dev/null | wc -l | tr -d ' ')" ;;
      D) check "final_check(D): not initialised" test ! -e "$W/own/.git" ;;
    esac
  done
}
sc_head_moved_switch() { # NM1: HEAD moved (plumbing, no tree change) while the switch writes the work tree: CONFLICT, never REBASED
  mkworld; advance main root.txt "root v2 UPSTREAM" "upstream: root v2"; cf "$W" l.txt x "local"; printf 'my uncommitted\n' >"$W/shared.txt"
  printf '#!/bin/sh\nif [ "$PWD" = "%s" ] && [ ! -e "%s/fired" ]; then\n  : >"%s/fired"\n  env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_PREFIX sh -c '"'"'h=$(git rev-parse HEAD) && c=$(git commit-tree "HEAD^{tree}" -p "$h" -m concurrent) && git update-ref -m concurrent HEAD "$c" "$h"'"'"' >/dev/null 2>&1\nfi\ncat\n' "$W" "$S" "$S" >"$S/smudge.sh"
  chmod +x "$S/smudge.sh"; git -C "$W" config filter.hm.smudge "$S/smudge.sh"; git -C "$W" config filter.hm.clean cat; printf 'root.txt filter=hm\n' >>"$W/.git/info/attributes"
  run_upd --only .
  check "head_moved_switch: the branch was moved in the window" test -e "$S/fired"
  eq "head_moved_switch: exit 3" 3 "$RC"; has "head_moved_switch: says another git command moved the branch" "another git command moved the branch" "$OUT"
  hasnt "head_moved_switch: never claims REBASED" "REBASED" "$OUT"; eq "head_moved_switch: the concurrent commit is HEAD" concurrent "$(git -C "$W" log -1 --format=%s)"
  has "head_moved_switch: the changes are said to be kept in the stash, not re-applied" "not re-applied" "$OUT"
  eq "head_moved_switch: the user's change was not re-applied onto the moved HEAD (stash kept)" 1 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
}
sc_head_moved_apply() { # NM2: HEAD moved while the user's changes are re-applied (smudge filter on the dirty file, run by stash apply)
  mkworld; advance main root.txt "root v2 UPSTREAM" "upstream: root v2"; cf "$W" l.txt x "local"; printf 'my uncommitted\n' >"$W/shared.txt"
  printf '#!/bin/sh\nif [ "$PWD" = "%s" ] && [ ! -e "%s/fired" ] && tr "\\0" " " </proc/$PPID/cmdline | grep -q "stash apply"; then\n  : >"%s/fired"\n  env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_PREFIX sh -c '"'"'h=$(git rev-parse HEAD) && c=$(git commit-tree "HEAD^{tree}" -p "$h" -m concurrent) && git update-ref -m concurrent HEAD "$c" "$h"'"'"' >/dev/null 2>&1\nfi\ncat\n' "$W" "$S" "$S" >"$S/smudge.sh"
  chmod +x "$S/smudge.sh"; git -C "$W" config filter.ha.smudge "$S/smudge.sh"; git -C "$W" config filter.ha.clean cat; printf 'shared.txt filter=ha\n' >>"$W/.git/info/attributes"
  run_upd --only .
  check "head_moved_apply: the branch was moved during the re-apply" test -e "$S/fired"
  has "head_moved_apply: says another git command moved the branch" "another git command moved the branch" "$OUT"
  hasnt "head_moved_apply: never claims REBASED" "REBASED" "$OUT"; eq "head_moved_apply: the user's change is back in the file" "my uncommitted" "$(cat "$W/shared.txt")"
}
sc_init_sig() { # F2: a signal while the saved git directory is read (git-path, config, HEAD, refs): the init is refused, never decided on
  # an empty answer. World: the saved git directory carries a detached unpushed commit; the old checkout is deinit'ed
  command -v python3 >/dev/null 2>&1 || { ok "init_sig: skipped (no python3)"; return; }
  local sig pat
  for sig in TERM HUP INT; do for pat in '--git-path modules/own' 'config --get core.worktree' 'rev-parse -q --verify HEAD'; do
    mkworld; git -C "$W/own" checkout -q --detach; cf "$W/own" unpushed.txt u "own: unpushed detached work"; local up; up=$(head_of "$W/own")
    git -C "$W" submodule -q deinit -f own 2>/dev/null
    local rg; rg=$(command -v git); mkdir -p "$S/shim"
    printf '#!/bin/sh\ncase " $* " in *" %s"*) if [ ! -e "%s/fired" ] && [ -e "%s/arm" ]; then : >"%s/fired"; %s; fi ;; esac\nexec "%s" "$@"\n' \
      "$pat" "$S" "$S" "$S" "$(kill_pg_text "$sig" | tr '\n' ';')" "$rg" >"$S/shim/git"; chmod +x "$S/shim/git"; : >"$S/arm"
    PATH="$S/shim:$PATH" run_upd_pg --only own --no-fetch
    check "init_sig($sig,$pat): the signal was sent" test -e "$S/fired"
    check "init_sig($sig,$pat): own not initialised" test ! -e "$W/own/.git"
    eq "init_sig($sig,$pat): the unpushed commit still the saved HEAD" "$up" "$(git --git-dir="$W/.git/modules/own" rev-parse HEAD 2>/dev/null)"
  done; done
}
sc_old_noaccess() { # F4: the old checkout of a moved submodule exists but cannot be entered (mode 000): never treated as absent
  [ "$(id -u)" -ne 0 ] || { ok "old_noaccess: skipped (running as root: mode 000 does not stop it)"; return; }
  mkworld; local f w; f=$(git -C "$W/own" ls-files -s | awk '$1=="100644" && $4!=".gitmodules"{print $4; exit}'); printf 'precious uncommitted edit\n' >>"$W/own/$f"
  w=$(mktemp -d "$S/mv.XXXXXX"); git clone -q --recursive "$R/main.git" "$w/c" 2>/dev/null
  mkdir -p "$w/c/lib"; git -C "$w/c" mv own lib/own; tick; git -C "$w/c" commit -q -m "move own to lib/own"; git -C "$w/c" push -q origin HEAD:main
  chmod 000 "$W/own"; run_upd; chmod 755 "$W/own"
  check "old_noaccess: lib/own not initialised" test ! -e "$W/lib/own/.git"
  has "old_noaccess: says why" "cannot be entered" "$OUT"
  has "old_noaccess: the edit is still there" "precious uncommitted edit" "$(cat "$W/own/$f")"
  has "old_noaccess: lib/own SKIPPED" "SKIPPED" "$OUT"
}
# Static guards over scripts/update.sh (the script text, not a run)
_audit_between() { # FILE START END → the text between the marker lines (exclusive); control: empty when a marker is missing
  awk -v s="$2" -v e="$3" 'index($0,s){f=1;next} index($0,e){f=0} f' "$1"
}
sc_markers_static() { # the final check and the write at each of the 3 write sites are adjacent: no $(…) / backtick between them
  local site txt n
  for site in publish third init; do
    n=$(grep -c "# @final-check $site\$" "$UPDATE_SH"); eq "markers_static($site): one @final-check marker" 1 "$n"
    n=$(grep -c "# @write $site\$" "$UPDATE_SH"); eq "markers_static($site): one @write marker" 1 "$n"
    txt=$(_audit_between "$UPDATE_SH" "# @final-check $site" "# @write $site")
    check "markers_static($site): the window is not empty" test -n "$txt"
    hasnt "markers_static($site): no command substitution between the check and the write" '$(' "$txt"
    hasnt "markers_static($site): no backtick between the check and the write" '`' "$txt"
    has "markers_static($site): the window checks INTERRUPTED" 'INTERRUPTED' "$txt"
  done
  # follow the called function (round 7): after each @write marker the write goes through xrun with XGUARD=1, and xrun's own
  # window (its XGUARD check up to the start of the child) holds no command substitution or backtick
  for site in publish third init; do
    n=$(awk -v s="# @write $site" 'index($0,s){f=1;next} f&&/XGUARD=1/{c++} f&&/XGUARD=1/{exit} END{print c+0}' "$UPDATE_SH")
    eq "markers_static($site): the write after the marker carries XGUARD=1" 1 "$n"
  done
  txt=$(awk '/^xrun\(\)/{p=1} p&&/XGUARD:-0/{f=1} f{print} f&&/pid=\$!/{exit}' "$UPDATE_SH")
  check "markers_static(xrun): the window is not empty" test -n "$txt"
  has "markers_static(xrun): the window checks INTERRUPTED" 'INTERRUPTED' "$txt"
  hasnt "markers_static(xrun): no command substitution between the guard and the child start" '$(' "$txt"
  hasnt "markers_static(xrun): no backtick between the guard and the child start" '`' "$txt"
  # control needle: the extractor sees a capture when there is one, and not one that is not there
  mkworld; printf 'a\n# @final-check zz\nx=$(date)\n# @write zz\nb\n' >"$S/needle.txt"
  has "markers_static: control needle (a capture in the window is found)" '$(date)' "$(_audit_between "$S/needle.txt" "# @final-check zz" "# @write zz")"
  hasnt "markers_static: control needle (a fabricated capture is not found)" '$(nosuchthing)' "$(_audit_between "$S/needle.txt" "# @final-check zz" "# @write zz")"
}
# _audit_unaudited FILE FN → the captures of function FN that are not on the audited list (one per line)
_audit_unaudited() {
  # AUDITED: (1) text/path builders that are not git decision reads (san, printf, plural, classify_counts, join_files, cd+pwd,
  # mktemp, umask, find_constitution, the [ -n … ] message fragments, gitpath, hidden_refusal, readlink, stat, unmerged_files, op_in_progress, order_remotes:
  # these helpers fail closed themselves); (2) every `$(g …)` git-read capture must be listed in READS.md under its function
  # with a failure class (FAIL-CLOSED / FAIL-SAFE / HARMLESS): a new fail-open read cannot be added without being classified.
  local allowed='\$\(san |\$\(printf |\$\(plural|\$\(classify_counts|\$\(unmerged_files|\$\(op_in_progress|\$\(order_remotes|\$\(join_files|\$\(cd |\$\(mktemp|\$\(umask|\$\(find_constitution|\$\(gitpath|\$\(hidden_refusal|\$\(readlink|\$\(LC_ALL=C stat|\$\(\[ '
  local listf="${READS_FILE:-$HERE/READS.md}"
  awk -v f="$2" '$0 ~ "^"f"\\(\\) *\\{"{p=1} p{print} p && /^}/{exit}' "$1" | grep -v '^[[:space:]]*#' | sed -E 's/[[:space:]]#.*$//' \
    | grep -oE '\$\(\(?[^)]{0,60}|`[^`]{0,60}' | grep -v '^\$((' | sort -u | grep -vE "$allowed" \
    | awk -v fn="$2" -F'\t' 'NR==FNR{ if (NF>=3 && $1==fn) k[++n]=$2; next } { for(i=1;i<=n;i++) if (index($0,k[i])==1) next; print }' \
        <(awk '/^```$/{f=!f;next} f' "$listf") -
  return 0
}
sc_capture_audit() { # class-exhaustive: every $(…) / backtick capture inside the functions on the write paths is on the audited
  # list or absent: a new capture on a write path must be classified in _audit_unaudited
  mkworld; local fn bad
  for fn in process_repo vbr_update main fetch_target untracked_collisions pointer_report order_remotes apply_result ap_publish ap_publish_child process_third module_gitdir_check gitpath_v walk_repo hidden_edits path_state gitcfg_v gitmodules_state op_in_progress index_locked merge_tree_ok has_commit; do
    check "capture_audit($fn): function found" grep -q "^$fn() *{" "$UPDATE_SH"
    bad=$(_audit_unaudited "$UPDATE_SH" "$fn")
    eq "capture_audit($fn): no unaudited capture" "" "$bad"
  done
  # control needle (same filter): a fabricated capture is seen, an allowed one is not
  printf 'process_repo() {\n  x=$(git rev-parse HEAD)\n  y=$(san "$z")\n}\n' >"$S/needle2.txt"
  bad=$(_audit_unaudited "$S/needle2.txt" process_repo)
  has "capture_audit: control needle (an unaudited capture is seen)" '$(git rev-parse' "$bad"
  hasnt "capture_audit: control needle (an allowed capture is not flagged)" '$(san' "$bad"
}
sc_result_file() { # F10: a result file without the end marker (truncated, or a step that wrote nothing) is never a success
  local v out rc
  for v in truncated empty good; do
    out=$( . "$UPDATE_SH" 2>/dev/null; set +e
      case "$v" in
        truncated) ap_publish_child() { printf 'AP_MSG=ok\nAP_FILES=\n' >"$1"; return 0; } ;;
        empty) ap_publish_child() { : >"$1"; return 0; } ;;
        good) ap_publish_child() { printf 'AP_MSG=ok\nAP_FILES=\nAP_END=1\n' >"$1"; return 0; } ;;
      esac
      apply_result x; r=$?; echo "rc=$r msg=$AP_MSG"; rt_cleanup 2>/dev/null )
    case "$v" in
      good) has "result_file($v): success" "rc=0 msg=ok" "$out" ;;
      *) has "result_file($v): rc 3" "rc=3" "$out"; has "result_file($v): says it ended without reporting" "ended without reporting" "$out" ;;
    esac
  done
}
sc_kill9_child() { # F5: kill -9 of the publish CHILD while the switch writes the work tree (smudge filter): CONFLICT "ended without
  # reporting", never REBASED; the user's uncommitted change is recoverable from the stash; nothing is deleted
  mkworld; advance main root.txt "root v2 UPSTREAM" "upstream: root v2"; cf "$W" l.txt x "local"; printf 'my uncommitted\n' >"$W/shared.txt"
  printf '#!/bin/sh\nif [ "$PWD" = "%s" ] && [ ! -e "%s/fired" ]; then\n  : >"%s/fired"\n  p=$(ps -o ppid= -p $PPID | tr -d " ")\n  while [ -n "$p" ] && [ "$p" -gt 1 ]; do\n    g=$(ps -o pgid= -p "$p" | tr -d " ")\n    if [ "$g" = "$p" ]; then kill -9 "$p"; break; fi\n    p=$(ps -o ppid= -p "$p" | tr -d " ")\n  done\nfi\ncat\n' "$W" "$S" "$S" >"$S/smudge.sh"
  chmod +x "$S/smudge.sh"; git -C "$W" config filter.k9.smudge "$S/smudge.sh"; git -C "$W" config filter.k9.clean cat
  printf 'root.txt filter=k9\n' >>"$W/.git/info/attributes"
  run_upd --only .; sleep 1
  check "kill9_child: the child was killed at the switch" test -e "$S/fired"
  eq "kill9_child: exit 3" 3 "$RC"; has "kill9_child: CONFLICT" "CONFLICT" "$OUT"
  has "kill9_child: says it ended without reporting" "ended without reporting" "$OUT"; hasnt "kill9_child: never claims REBASED" "REBASED" "$OUT"
  eq "kill9_child: the user's change is recoverable from the stash" 1 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
  has "kill9_child: the stash holds the user's change" "my uncommitted" "$(git -C "$W" stash show -p stash@{0} 2>/dev/null)"
  eq "kill9_child: HEAD is the update (the move had happened)" "$(git -C "$R/main.git" rev-parse main)" "$(git -C "$W" rev-parse HEAD~1)"
}
sc_lock_kill9() { # F6: kill -9 of the script during the publish step: the run lock stays held by the child until it ends (flock),
  # and the private run directory the dead run left is removed by the next run
  command -v python3 >/dev/null 2>&1 && command -v flock >/dev/null 2>&1 || { ok "lock_kill9: skipped (no python3 / flock)"; return; }
  mkworld; local TMPDIR="$S/tmp"; export TMPDIR; mkdir -p "$TMPDIR"
  advance main root.txt "root v2 UPSTREAM" "upstream: root v2"; cf "$W" l.txt x "local"; printf 'my uncommitted\n' >"$W/shared.txt"
  printf '#!/bin/sh\nif [ "$PWD" = "%s" ] && [ ! -e "%s/fired" ]; then\n  : >"%s/fired"; kill -9 "$(cat "%s/pg")"; sleep 0.5\n  for l in "%s"/state/lock-*; do if flock -n "$l" true; then echo FREE >"%s/lockres"; else echo HELD >"%s/lockres"; fi; done\n  sleep 1\nfi\ncat\n' "$W" "$S" "$S" "$S" "$S" "$S" "$S" >"$S/smudge.sh"
  chmod +x "$S/smudge.sh"; git -C "$W" config filter.lk.smudge "$S/smudge.sh"; git -C "$W" config filter.lk.clean cat
  printf 'root.txt filter=lk\n' >>"$W/.git/info/attributes"
  run_upd_pg --only .; sleep 3
  check "lock_kill9: the script was killed at the switch" test -e "$S/fired"
  eq "lock_kill9: the lock was HELD by the publish child" HELD "$(cat "$S/lockres" 2>/dev/null)"
  eq "lock_kill9: the child completed the publish (work tree holds the update)" "root v2 UPSTREAM" "$(cat "$W/root.txt")"
  eq "lock_kill9: the user's change is in the file" "my uncommitted" "$(cat "$W/shared.txt")"
  check "lock_kill9: the dead run left its private directory" test -n "$(ls -d "$TMPDIR"/update-sh-run.* 2>/dev/null)"
  run_upd --only .
  eq "lock_kill9: the next run removed the dead run's directory" "" "$(ls -d "$TMPDIR"/update-sh-run.* 2>/dev/null)"
}
sc_tmp_clean() { # F8 (script side): a normal run leaves nothing of its own in TMPDIR
  mkworld; local TMPDIR="$S/tmp"; export TMPDIR; mkdir -p "$TMPDIR"
  advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"; printf 'my uncommitted\n' >"$W/shared.txt"
  run_upd; eq "tmp_clean: exit 0" 0 "$RC"
  eq "tmp_clean: nothing left in TMPDIR" "" "$(ls -A "$TMPDIR" 2>/dev/null)"
}
sc_snapshot_valid() { # snapshot fields are validated before anything is written: an empty or malformed field is refused
  local out
  out=$( . "$UPDATE_SH" 2>/dev/null; set +e; h=0123456789abcdef0123456789abcdef01234567
    snapshot_line "" /p "$h" main 0; echo "empty_rel=$?"; snapshot_line r "" "$h" main 0; echo "empty_path=$?"
    snapshot_line r /p "" main 0; echo "empty_head=$?"; snapshot_line r /p abc main 0; echo "short_head=$?"
    snapshot_line r /p "${h:0:39}g" main 0; echo "nonhex_head=$?"; snapshot_line r /p "$h" main x; echo "bad_stash=$?"
    snapshot_line r /p "$h" "" 0; echo "empty_branch_ok=$?"; echo "line=$SNAP_LINE" )
  has "snapshot_valid: empty repo refused" "empty_rel=1" "$out"; has "snapshot_valid: empty path refused" "empty_path=1" "$out"
  has "snapshot_valid: empty head refused" "empty_head=1" "$out"; has "snapshot_valid: short head refused" "short_head=1" "$out"
  has "snapshot_valid: non-hex head refused" "nonhex_head=1" "$out"; has "snapshot_valid: non-numeric stash count refused" "bad_stash=1" "$out"
  has "snapshot_valid: a detached checkout (empty branch) is valid" "empty_branch_ok=0" "$out"
  has "snapshot_valid: the line is well formed" '"repo":"r","path":"/p","head":"0123456789abcdef0123456789abcdef01234567","branch":"","stash_count":0' "$out"
}
sc_third_write_complete() { # NM11: TERM at the third-party checkout itself: it completes (never cut), UPDATED, a valid snapshot with the branch
  command -v python3 >/dev/null 2>&1 || { ok "third_write_complete: skipped (no python3)"; return; }
  local idx
  _sweep_world B; _sweep_shim ":"; PATH="$S/shim:$PATH" run_upd_pg $SW_ARGS
  idx=$(grep -n -F -m1 -- "checkout --detach" "$S/calls" | cut -d: -f1)
  _sweep_world B; _sweep_shim "$(kill_pg_text TERM | tr '\n' ';')"; echo "$idx" >"$S/target"
  PATH="$S/shim:$PATH" run_upd_pg $SW_ARGS
  check "third_write_complete: the signal was sent at the checkout" test -e "$S/fired"
  eq "third_write_complete: exit 130" 130 "$RC"; has "third_write_complete: UPDATED" "UPDATED" "$OUT"
  eq "third_write_complete: at the pin" "$SW_C1" "$(head_of "$W/vendor/third")"
  has "third_write_complete: snapshot keeps the branch" '"branch":"main"' "$(cat "$S"/state/*.jsonl 2>/dev/null)"
}
sc_gitdir_head_bad() { # NM7: the HEAD of the saved git directory cannot be read: not initialised (unknown is a reason to refuse)
  mkworld; git -C "$W" submodule -q deinit -f own 2>/dev/null; printf 'garbage\n' >"$W/.git/modules/own/HEAD"
  run_upd --only own --no-fetch
  has "gitdir_head_bad: SKIPPED" "SKIPPED" "$OUT"; has "gitdir_head_bad: says the HEAD could not be read" "HEAD could not be read" "$OUT"
  check "gitdir_head_bad: not initialised" test ! -e "$W/own/.git"
}
sc_old_status_bad() { # NM8: the status of the old checkout of a moved submodule cannot be read (corrupt index): not initialised
  mkworld; local w; w=$(mktemp -d "$S/mv.XXXXXX"); git clone -q --recursive "$R/main.git" "$w/c" 2>/dev/null
  mkdir -p "$w/c/lib"; git -C "$w/c" mv own lib/own; tick; git -C "$w/c" commit -q -m "move own to lib/own"; git -C "$w/c" push -q origin HEAD:main
  # the status read of the OLD checkout fails (exit 128): only that call (a corrupt index would fail every read of the repository
  # earlier, and the run would stop before this check: a stronger refusal, but not this path)
  local rg; rg=$(command -v git); mkdir -p "$S/shim"
  cat >"$S/shim/git" <<SH
#!/bin/sh
case " \$* " in *" -C $W/own status --porcelain --ignore-submodules=all --untracked-files=no"*) echo "fatal: simulated failure" >&2; exit 128 ;; esac
exec "$rg" "\$@"
SH
  chmod +x "$S/shim/git"
  RUNPATH="$S/shim:$PATH" run_upd
  has "old_status_bad: lib/own SKIPPED" "SKIPPED" "$OUT"; has "old_status_bad: says the status could not be read" "could not be read" "$OUT"
  check "old_status_bad: lib/own not initialised" test ! -e "$W/lib/own/.git"
}
sc_apply_index_fallback() { # NM10: the staged state cannot be re-applied (the index merge conflicts although the work tree merges
  # cleanly: the user's staged "aaa" then "bbb" in the tree, upstream also wrote "bbb"): the plain apply is the fallback, never a conflict
  mkworld; advance main shared.txt "bbb" "upstream: shared bbb"; printf 'aaa\n' >"$W/shared.txt"; git -C "$W" add shared.txt; printf 'bbb\n' >"$W/shared.txt"
  run_upd --only .
  eq "apply_index_fallback: exit 0" 0 "$RC"; has "apply_index_fallback: UPDATED" "UPDATED" "$OUT"; hasnt "apply_index_fallback: no conflict" "CONFLICT" "$OUT"
  eq "apply_index_fallback: the file is as the user left it" bbb "$(cat "$W/shared.txt")"
  eq "apply_index_fallback: stash list empty" 0 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
}
SCENARIOS_CORE="sanitiser fresh_behind nested rebase_local dirty_autostash conflict stash_conflict detached_root missing_upstream fallback_remote offline timeout dry_run lock interrupt idempotent no_push no_secrets snapshot op_in_progress shallow init_submodules only hook determinism cli merge_evil merge_nomergetree hook_conflict detached_pushed update_refs hook_env init_policy classify sigint remote_ahead ssh_config lock_fd lock_fallback no_timeout recovery_cmds pointer_advice third_move index_lock abort_unrestored own_match portability vbr_evil_dirty vbr_dirty vbr_untracked vbr_hook gpg_fail sigint_hookfree third_nested merge_advice dry_verify git_env git_config_env hook_lock_fd state_dir relative_url rec_sanitise head_moved head_moved_cas sigint_init edit_during_check edit_at_cas stash_store_refused reset_fails switch_fails apply_after_publish staged_split dir2file parent_file moved_submodule reltmp sig_publish publish_window gitdir_gone moved_submodule_dry switch_halfway partial_reset stage_during_check theirs_stash switch_fails_dirty_back olddirty gitdir_unreadable head_moved_tree tmpdir_root sig_gitdir_check sig_sweep final_check head_moved_switch head_moved_apply init_sig apply_index_fallback snapshot_valid third_write_complete gitdir_head_bad old_status_bad old_noaccess markers_static capture_audit result_file kill9_child lock_kill9 tmp_clean failsweep_R failsweep_M failsweep_T failsweep_I failsweep_W reads_census rv_umask rv_reap rv_gitdir_cfg rv_third_symref rv_head_symref rv_hook_int hidden_edit hidden_unreadable hidden_late third_hidden walk_unreadable failsweep_cfg gitpath_fail dry_merge_objects restore_fields restore_advice snapshot_unwritable unmerged_noop"
run_scenario() { # NAME — run one scenario by name. A scenario that CANNOT be run, or that records NO
  # assertion, is a FAILURE and never silence: `test_update.sh <typo>` used to print `sc_<typo>: command
  # not found`, report `pass=0 fail=0` and exit 0 — a run that proved nothing, reported as a green suite.
  # A non-zero exit WITH assertions recorded is not flagged here: those scenarios already failed or passed
  # on their own assertions, and some legitimately end on a command that returns non-zero (sc_state_dir
  # ends on `wait` after killing its lock holder, which returns 143).
  local name="$1" before=$((T_PASS + T_FAIL)) rc=0
  if ! declare -F "sc_$name" >/dev/null 2>&1; then
    nok "unknown scenario: $name (no sc_$name function)"
    return 0
  fi
  echo "--- scenario: $name"
  "sc_$name" || rc=$?
  if [ $((T_PASS + T_FAIL)) -eq "$before" ]; then
    nok "scenario $name recorded no assertion (exit $rc): a scenario that asserts nothing proves nothing"
  fi
  return 0
}
# ── round 7 (U-01c): the failure class — a deciding git read that FAILS (exit 128, not a signal) must fail CLOSED ──
# _fs_shim K: a git shim that counts the calls ($S/n) and makes call number K exit 128 ("fatal: simulated failure"); K=0 = never
_fs_shim() {
  local rg; rg=$(command -v git); mkdir -p "$S/shim"; : >"$S/n"; rm -f "$S/failed"
  cat >"$S/shim/git" <<SH
#!/bin/sh
n=0; read n <"$S/n" 2>/dev/null; n=\$((n+1)); echo \$n >"$S/n"
if [ "\$n" = "$1" ]; then echo "\$*" >"$S/failed"; echo "fatal: simulated failure" >&2; exit 128; fi
exec "$rg" "\$@"
SH
  chmod +x "$S/shim/git"
}
# _fs_world X → prepares world X: R (local commit + dirty, upstream ahead), M (local merge with a manual fixup), T (third-party pin
# move), I (submodule to initialise), W (whole walk, every submodule behind); sets FS_ARGS FS_PRE
_fs_world() {
  local t c0 c1
  mkworld
  case "$1" in
    R) advance main root.txt "root v2 UPSTREAM" "upstream: root v2"; cf "$W" l.txt x "local: precious"; printf 'my uncommitted\n' >>"$W/shared.txt"
       FS_ARGS="--only ." ;;
    M) advance main root.txt "root v2" "root: v2"
       git -C "$W" checkout -q -b side; cf "$W" side.txt s "side work"; git -C "$W" checkout -q main
       cf "$W" main2.txt m "main2 local"; tick; git -C "$W" merge -q --no-ff --no-commit side >/dev/null 2>&1
       printf 'EVIL FIXUP\n' >"$W/shared.txt"; git -C "$W" add shared.txt; tick; git -C "$W" commit -q -m "local merge with manual fixup"
       git -C "$W" branch -q -D side; FS_ARGS="--only ." ;;
    T) advance third third.txt "third v2" "third: v2"; t="$W/vendor/third"; c0=$(head_of "$t"); git -C "$t" fetch -q origin; c1=$(git -C "$t" rev-parse origin/main)
       git -C "$t" checkout -q --detach "$c1"; git -C "$W" add vendor/third; tick; git -C "$W" commit -q -m "root: pin third v2"
       git -C "$t" checkout -q -B main "$c0"; FS_ARGS="--only vendor/third --no-fetch"; FS_PRE="$c0"; FS_C1="$c1" ;;
    I) # a moved submodule (own -> lib/own) whose old checkout holds a commit on no branch and no remote: the init must be refused
       # whatever git read fails (it is refused in the control run too); the old checkout keeps its commit
       cf "$W/own" ownlocal.txt "mine" "own: LOCAL unpushed"; FS_PRE=$(head_of "$W/own")
       t=$(mktemp -d "$S/mv.XXXXXX"); git clone -q --recursive "$R/main.git" "$t/c" 2>/dev/null
       mkdir -p "$t/c/lib"; git -C "$t/c" mv own lib/own; tick; git -C "$t/c" commit -q -m "move own to lib/own"; git -C "$t/c" push -q origin HEAD:main
       FS_ARGS="" ;;
    W) advance main root.txt "root v2" "root: v2"; advance own own.txt "own v2" "own: v2"; advance deep deep.txt "deep v2" "deep: v2"
       FS_ARGS="" ;;
  esac
}
# _fs_check W K → the invariants after a git read failed at call K of world W: whatever the outcome, nothing is lost and no
# repository is silently reported as done (or left out) because a read that decides failed
_fs_check() {
  local w="$1" tag="fail_sweep($1@$2)" st up r hd
  check "$tag: no BAD snapshot line" _snap_valid
  case "$w" in
    R|M)
      st=$(printf '%s\n' "$OUT" | grep -E '^\[  1\]' | awk '{print $2}')
      eq "$tag: HEAD is still the branch main (never detached by a failed read)" refs/heads/main "$(git -C "$W" symbolic-ref -q HEAD || echo DETACHED)"
      if [ "$w" = R ]; then
        eq "$tag: the local commit is still on main" x "$(git -C "$W" show refs/heads/main:l.txt 2>/dev/null)"
        if ! grep -q 'my uncommitted' "$W/shared.txt" 2>/dev/null && [ -z "$(git -C "$W" stash list)" ]; then nok "$tag: the uncommitted change is lost"; else ok "$tag: the uncommitted change is kept"; fi
      else
        check "$tag: both local commits are on main" sh -c "git -C '$W' cat-file -e refs/heads/main:main2.txt && git -C '$W' cat-file -e refs/heads/main:side.txt"
        eq "$tag: the manual fixup of the local merge is kept" "EVIL FIXUP" "$(git -C "$W" show refs/heads/main:shared.txt 2>/dev/null)"
      fi
      case "$st" in UP-TO-DATE|UPDATED|REBASED)
        up=$(git -C "$R/main.git" rev-parse main)
        check "$tag: status $st means upstream is in HEAD" git -C "$W" merge-base --is-ancestor "$up" HEAD ;;
      esac ;;
    T) hd=$(head_of "$W/vendor/third")
       if [ "$hd" != "$FS_PRE" ] && [ "$hd" != "$FS_C1" ]; then nok "$tag: third-party HEAD is neither its old commit nor the pin"; else ok "$tag: third-party HEAD is old or pinned"; fi
       if [ "$hd" != "$FS_PRE" ]; then   # moved: the safety snapshot must name the branch it was on, never an empty one (a failed read of it)
         has "$tag: the snapshot of the move records branch main" '"repo":"vendor/third"' "$(cat "$S"/state/*.jsonl 2>/dev/null)"
         has "$tag: the snapshot line names the branch" '"branch":"main"' "$(grep vendor/third "$S"/state/*.jsonl 2>/dev/null)"
       fi ;;
    I) check "$tag: lib/own is not initialised over the saved git directory" test ! -e "$W/lib/own/.git"
       eq "$tag: the old checkout keeps its unpushed commit" "$FS_PRE" "$(head_of "$W/own")" ;;
    W) if [ "$RC" -eq 0 ]; then
         for r in own own/deep vendor/third; do has "$tag: rc 0 means $r was reported" " $r" "$OUT"; done
         # R2-6: a read that failed is FAILED, never a SKIPPED that still ends in rc 0 (the world has no legitimate reason to skip)
         hasnt "$tag: rc 0 means no repository was SKIPPED by a failed read" "SKIPPED " "$OUT"
       else ok "$tag: run reported a failure (rc $RC)"; fi ;;
  esac
}
sc_fail_sweep() { # §11.4.276(C), class "a deciding git read fails": git call K exits 128 (a non-signal failure) for every K of the
  # worlds R M T I W; the invariants hold after every run and a control run (no failure) holds them too
  local w k n
  for w in ${FS_WORLDS:-R M T I W}; do
    _fs_world "$w"; _fs_shim 0; RUNPATH="$S/shim:$PATH" run_upd $FS_ARGS; n=$(cat "$S/n")
    eq "fail_sweep($w): baseline run counted the git calls" 1 "$([ "$n" -gt 5 ] && echo 1 || echo 0)"
    _fs_check "$w" control
    for k in $(seq 1 "$n"); do
      _fs_world "$w"; _fs_shim "$k"; RUNPATH="$S/shim:$PATH" run_upd $FS_ARGS
      [ -e "$S/failed" ] || continue
      _fs_check "$w" "$k"
    done
  done
}
sc_failsweep_R() { FS_WORLDS=R sc_fail_sweep; }
sc_failsweep_M() { FS_WORLDS=M sc_fail_sweep; }
sc_failsweep_T() { FS_WORLDS=T sc_fail_sweep; }
sc_failsweep_I() { FS_WORLDS=I sc_fail_sweep; }
sc_failsweep_W() { FS_WORLDS=W sc_fail_sweep; }

sc_reads_census() { # every git-read capture in the script is listed in READS.md with its class; none listed that vanished
  local keys listed miss gone
  keys=$(bash "$HERE/reads_keys.sh" "$UPDATE_SH" | LC_ALL=C sort -u)
  listed=$(awk '/^```$/{f=!f;next} f' "$HERE/READS.md" | awk -F'\t' 'NF>=3{print $1"\t"$2}' | LC_ALL=C sort -u)
  check "reads_census: the extractor finds captures" test -n "$keys"
  check "reads_census: the list is not empty" test -n "$listed"
  miss=$(comm -23 <(printf '%s\n' "$keys") <(printf '%s\n' "$listed"))
  gone=$(comm -13 <(printf '%s\n' "$keys") <(printf '%s\n' "$listed"))
  eq "reads_census: no capture missing from READS.md" "" "$miss"
  eq "reads_census: no listed capture vanished" "" "$gone"
  # control needles: a fabricated capture is seen as missing, a real one is not
  mkworld; printf 'foo() {\n  x=$(g "$d" rev-list --count a..b 2>/dev/null)\n}\n' >"$S/needle3.txt"
  has "reads_census: control needle (an unlisted capture is extracted)" 'rev-list --count' "$(bash "$HERE/reads_keys.sh" "$S/needle3.txt")"
  hasnt "reads_census: control needle (a fabricated key is not in the real keys)" 'nosuchthing' "$keys"
}

# ── review round 6 reviewer mutants RV1..RV7 (U-01c): each has a scenario that fails when the guarded read/step is removed ──
sc_rv_umask() { # RV2: the umask set to create the snapshot file (mode 0600) is put back afterwards
  local out
  mkworld
  out=$( . "$UPDATE_SH" 2>/dev/null; set +e; umask 0022; UMASK0=0022; SNAP="$S/rv2.snap"; SNAP_LINE='{"x":1}'
    snapshot_append; echo "rc=$? umask=$(umask) mode=$(stat -c %a "$SNAP")" )
  has "rv_umask: snapshot written" "rc=0" "$out"; has "rv_umask: the caller's umask is restored" "umask=0022" "$out"; has "rv_umask: the file is 0600" "mode=600" "$out"
}
sc_rv_reap() { # RV3: a run directory of a LIVE pid is never reaped, that of a dead pid is
  local live dead out
  mkworld; mkdir -p "$S/tmp"
  sleep 60 & live=$!
  ( exit 0 ) & dead=$!; wait "$dead"
  mkdir -p "$S/tmp/update-sh-run.$live.live" "$S/tmp/update-sh-run.$dead.dead"
  out=$( export TMPDIR="$S/tmp"; . "$UPDATE_SH" 2>/dev/null; set +e; rt_reap_stale; echo done )
  kill "$live" 2>/dev/null; wait "$live" 2>/dev/null
  has "rv_reap: ran" "done" "$out"
  check "rv_reap: the run directory of a live pid is kept" test -d "$S/tmp/update-sh-run.$live.live"
  check "rv_reap: control: the run directory of a dead pid is removed" test ! -e "$S/tmp/update-sh-run.$dead.dead"
}
sc_rv_gitdir_cfg() { # RV4: moved submodule with unpushed work in its saved gitdir; the config read on that gitdir fails once: no init
  local w lc rg
  mkworld; cf "$W/own" ownlocal.txt "mine" "own: LOCAL unpushed"; lc=$(head_of "$W/own")
  w=$(mktemp -d "$S/mv.XXXXXX"); git clone -q --recursive "$R/main.git" "$w/c" 2>/dev/null
  mkdir -p "$w/c/lib"; git -C "$w/c" mv own lib/own; tick; git -C "$w/c" commit -q -m "move own to lib/own"; git -C "$w/c" push -q origin HEAD:main
  rg=$(command -v git); mkdir -p "$S/shim"
  cat >"$S/shim/git" <<SH
#!/bin/sh
case " \$* " in *" config --get core.worktree"*) if [ ! -e "$S/fired" ]; then : >"$S/fired"; echo "fatal: simulated failure" >&2; exit 128; fi ;; esac
exec "$rg" "\$@"
SH
  chmod +x "$S/shim/git"
  RUNPATH="$S/shim:$PATH" run_upd
  check "rv_gitdir_cfg: the shim fired (the read failed)" test -e "$S/fired"
  check "rv_gitdir_cfg: lib/own is not initialised over the saved git directory" test ! -e "$W/lib/own/.git"
  eq "rv_gitdir_cfg: the unpushed commit is still in the old checkout" "$lc" "$(head_of "$W/own")"
}
sc_rv_third_symref() { # RV7: the HEAD read in a third-party checkout fails: no pin move
  local t c0 c1 rg
  mkworld; advance third third.txt "third v2" "third: v2"; t="$W/vendor/third"; c0=$(head_of "$t"); git -C "$t" fetch -q origin; c1=$(git -C "$t" rev-parse origin/main)
  git -C "$t" checkout -q --detach "$c1"; git -C "$W" add vendor/third; tick; git -C "$W" commit -q -m "root: pin third v2"; git -C "$t" checkout -q -B localbr "$c0"
  rg=$(command -v git); mkdir -p "$S/shim"
  cat >"$S/shim/git" <<SH
#!/bin/sh
case " \$* " in *vendor/third*" symbolic-ref "*) : >>"$S/calls"; echo "fatal: simulated failure" >&2; exit 128 ;; esac
exec "$rg" "\$@"
SH
  chmod +x "$S/shim/git"
  RUNPATH="$S/shim:$PATH" run_upd --only vendor/third
  check "rv_third_symref: the shim fired" test -e "$S/calls"
  eq "rv_third_symref: the third-party HEAD was not moved" "$c0" "$(head_of "$t")"
  eq "rv_third_symref: the local branch is still checked out" localbr "$(git -C "$t" symbolic-ref -q --short HEAD)"
  has "rv_third_symref: reported FAILED" "FAILED" "$OUT"
}
sc_rv_head_symref() { # RV1: the HEAD symbolic-ref read in the root fails (each of the first calls in turn): HEAD stays on main, main is not moved
  local k before rg ref up cur
  for k in 1 2 3 4; do
    mkworld; advance main root.txt "root v2 UPSTREAM" "upstream: root v2"
    before=$(git -C "$W" rev-parse refs/heads/main)
    rg=$(command -v git); mkdir -p "$S/shim"; : >"$S/n"; rm -f "$S/failed"
    cat >"$S/shim/git" <<SH
#!/bin/sh
case " \$* " in *" symbolic-ref "*) n=0; read n <"$S/n" 2>/dev/null; n=\$((n+1)); echo \$n >"$S/n"
  if [ "\$n" = "$k" ]; then echo "\$*" >"$S/failed"; echo "fatal: simulated failure" >&2; exit 128; fi ;; esac
exec "$rg" "\$@"
SH
    chmod +x "$S/shim/git"
    RUNPATH="$S/shim:$PATH" run_upd --only .
    ref=$(git -C "$W" symbolic-ref -q HEAD || echo DETACHED)
    if [ -e "$S/failed" ]; then
      eq "rv_head_symref($k): HEAD still points at refs/heads/main" refs/heads/main "$ref"
      up=$(git -C "$R/main.git" rev-parse main); cur=$(git -C "$W" rev-parse refs/heads/main)
      if [ "$cur" = "$before" ] || [ "$cur" = "$up" ]; then ok "rv_head_symref($k): refs/heads/main is the old commit or the verified upstream"; else nok "rv_head_symref($k): refs/heads/main is neither (got $cur)"; fi
    else ok "rv_head_symref($k): call $k does not exist (fewer symbolic-ref reads)"; fi
  done
}
sc_rv_hook_int() { # RV6: a signal that arrives after the constitution's HEAD was re-read must stop the post-update hook from starting
  command -v python3 >/dev/null 2>&1 || { ok "rv_hook_int: skipped (no python3)"; return; }
  local realgit cnt N bp n pg
  mkworld; advance main root.txt "root v2 UPSTREAM" "upstream: root v2"
  realgit=$(command -v git); mkdir -p "$S/shim"
  # count the root HEAD reads of a normal run, then slow down the LAST one (the read after the update) and signal during it
  cat >"$S/shim/git" <<EOS
#!/bin/bash
case " \$* " in *" -C $W "*"rev-parse -q --verify HEAD "*) echo x >>"$S/cnt"; c=\$(wc -l <"$S/cnt")
  if [ "\$c" = "\$(cat "$S/N" 2>/dev/null || echo 0)" ]; then : >"$S/inwin"; sleep 2; fi ;; esac
exec "$realgit" "\$@"
EOS
  chmod +x "$S/shim/git"
  RUNPATH="$S/shim:$PATH" UPD_TEST_MARKER="$S/hookran0" run_upd
  cnt=$(wc -l <"$S/cnt"); N=$cnt
  check "rv_hook_int: control: the normal run starts the hook" test -e "$S/hookran0"
  eq "rv_hook_int: control: the read counter is usable" 1 "$([ "$N" -ge 1 ] && echo 1 || echo 0)"
  mkworld; advance main root.txt "root v2 UPSTREAM" "upstream: root v2"; mkdir -p "$S/shim"; : >"$S/cnt"; echo "$N" >"$S/N"
  cat >"$S/shim/git" <<EOS
#!/bin/bash
case " \$* " in *" -C $W "*"rev-parse -q --verify HEAD "*) echo x >>"$S/cnt"; c=\$(wc -l <"$S/cnt")
  if [ "\$c" = "\$(cat "$S/N" 2>/dev/null || echo 0)" ]; then : >"$S/inwin"; sleep 2; fi ;; esac
exec "$realgit" "\$@"
EOS
  chmod +x "$S/shim/git"
  python3 -I -c 'import os,signal,sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.setsid(); open(sys.argv[1],"w").write(str(os.getpid())); os.execvp(sys.argv[2], sys.argv[2:])' \
    "$S/pg" env PATH="$S/shim:$PATH" UPD_TEST_MARKER="$S/hookran" UPDATE_STATE_DIR="$S/state" UPDATE_OWN_ORGS="$OWN" GIT_COMMITTER_DATE="$GITC_DATE" GIT_AUTHOR_DATE="$GITC_DATE" bash "$UPDATE_SH" --root "$W" --no-color >"$S/out" 2>&1 </dev/null &
  bp=$!; n=0; while [ ! -e "$S/inwin" ] && [ $n -lt 1500 ]; do sleep 0.02; n=$((n+1)); done
  check "rv_hook_int: the signal window was reached" test -e "$S/inwin"
  sleep 0.3; pg=$(cat "$S/pg"); [ "$pg" -gt 1 ] && kill -INT -- "-$pg" 2>/dev/null
  wait "$bp"; local rc=$?
  eq "rv_hook_int: exit 130" 130 "$rc"
  check "rv_hook_int: the post-update hook was NOT started after the interrupt" test ! -e "$S/hookran"
}

# ── round 3 (U-01c, review round 2): the class "a state git (or the shell) cannot SEE is read as no state" ────────────────────────
# R2-1 an edit to an assume-unchanged file is invisible to status / diff / stash; R2-2 a file that cannot be READ (exit 1 of
# `git config -f`, EACCES on a file test) is read as "nothing there"; R2-3 a failed git-path read is read as "in progress"
# _pat_shim PATTERN RC MSG [ONLYNTH]: a git shim that makes every call whose argument text contains PATTERN exit RC with MSG on stderr
# (or only the ONLYNTH-th matching call); the matching calls are logged in $S/pat.log (a control needle: the shim IS reached)
_pat_shim() {
  local rg; rg=$(command -v git); mkdir -p "$S/shim"; : >"$S/pat.log"; : >"$S/pat.n"
  cat >"$S/shim/git" <<SH
#!/bin/bash
case " \$* " in *"$1"*)
  n=0; read n <"$S/pat.n" 2>/dev/null; n=\$((n+1)); echo \$n >"$S/pat.n"; echo "\$*" >>"$S/pat.log"
  if [ -z "$4" ] || [ "\$n" = "$4" ]; then echo "$3" >&2; exit $2; fi ;;
esac
exec "$rg" "\$@"
SH
  chmod +x "$S/shim/git"
}
_skip_root() { [ "$(id -u)" = 0 ] && { echo "  SKIP $1: running as root (a mode-000 path is still readable)"; return 0; }; return 1; }
_hidden_world() { # mkworld; shared.txt is committed; marks it assume-unchanged and writes MY HIDDEN EDIT into it
  mkworld; git -C "$W" update-index --assume-unchanged shared.txt; printf 'MY HIDDEN EDIT\n' >"$W/shared.txt"
}
sc_hidden_edit() { # R2-1: an edit to an assume-unchanged file is refused (SKIPPED, nothing changed), never overwritten as "local changes kept"
  local pre
  # A: another tracked file is dirty (the stash path: read-tree --reset -u is what destroyed the edit); upstream changes another file
  _hidden_world; advance main other.txt "o" "up: other"; printf 'B dirty\n' >>"$W/root.txt"; pre=$(head_of "$W")
  run_upd --only .
  # residual 2 of review round 2 — DECISION, pinned here so it cannot drift: a repository holding a hidden edit is SKIPPED and
  # the run exits 0. The run completed and that repository was not touched, and nothing is claimed to have been kept; exit 1
  # is reserved for FAILED (a step that could not be decided or completed). Consistent with every other SKIPPED (an operation
  # in progress, a held index.lock, a third-party pin it must not move, a submodule left uninitialised), so a caller that must
  # know whether a SPECIFIC repository is current reads the progress line or the RESULT counts, never the exit code.
  eq "hidden_edit(A): exit 0 — a SKIPPED does not fail the run (residual-2 contract, pinned)" 0 "$RC"
  has "hidden_edit(A): SKIPPED" "SKIPPED" "$OUT"
  has "hidden_edit(A): RESULT: OK (the run itself succeeded)" "RESULT: OK" "$OUT"
  has "hidden_edit(A): the RESULT counts the skip, so a caller can tell it apart" "skipped=1" "$OUT"
  has "hidden_edit(A): names the file" "shared.txt (edited)" "$OUT"; has "hidden_edit(A): names the marker" "assume-unchanged" "$OUT"
  hasnt "hidden_edit(A): never claims the changes were kept" "local changes kept" "$OUT"
  eq "hidden_edit(A): the hidden edit is intact" "MY HIDDEN EDIT" "$(cat "$W/shared.txt")"
  eq "hidden_edit(A): the visible change is intact" "root v1|B dirty|" "$(tr '\n' '|' <"$W/root.txt")"
  eq "hidden_edit(A): HEAD unchanged" "$pre" "$(head_of "$W")"; eq "hidden_edit(A): no stash entry" 0 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
  # B: upstream changes the SAME file (the switch itself would overwrite the edit)
  _hidden_world; advance main shared.txt "shared v2 UPSTREAM" "up: shared"; pre=$(head_of "$W")
  run_upd --only .
  has "hidden_edit(B): SKIPPED naming the file" "shared.txt (edited)" "$OUT"
  eq "hidden_edit(B): the hidden edit is intact" "MY HIDDEN EDIT" "$(cat "$W/shared.txt")"; eq "hidden_edit(B): HEAD unchanged" "$pre" "$(head_of "$W")"
  # C: a local commit forces a rebase; upstream changes the same file
  _hidden_world; advance main shared.txt "shared v2 UPSTREAM" "up: shared"; cf "$W" l.txt x "local"; pre=$(head_of "$W")
  run_upd --only .
  has "hidden_edit(C): SKIPPED (rebase path)" "shared.txt (edited)" "$OUT"; eq "hidden_edit(C): the hidden edit is intact" "MY HIDDEN EDIT" "$(cat "$W/shared.txt")"
  eq "hidden_edit(C): HEAD unchanged (the local commit is where it was)" "$pre" "$(head_of "$W")"
  # D: golden-FALSE: the marker WITHOUT an edit is no reason to refuse (the update runs, the visible change is kept)
  mkworld; git -C "$W" update-index --assume-unchanged shared.txt; advance main other.txt "o" "up: other"; printf 'B dirty\n' >>"$W/root.txt"
  run_upd --only .
  has "hidden_edit(D): an unedited assume-unchanged file does not stop the update" "UPDATED" "$OUT"; hasnt "hidden_edit(D): not refused" "SKIPPED" "$OUT"
  eq "hidden_edit(D): the visible change was kept" "root v1|B dirty|" "$(tr '\n' '|' <"$W/root.txt")"
  # E: nothing to update: the hidden edit is no reason to refuse (no write happens)
  _hidden_world; run_upd --only .
  has "hidden_edit(E): up to date is reported as such" "UP-TO-DATE" "$OUT"; eq "hidden_edit(E): the hidden edit is intact" "MY HIDDEN EDIT" "$(cat "$W/shared.txt")"
  # F: dry-run says the same and writes nothing
  _hidden_world; advance main other.txt "o" "up: other"; git -C "$W" fetch -q origin; pre=$(head_of "$W"); run_upd --only . --dry-run
  has "hidden_edit(F): dry-run is SKIPPED too" "SKIPPED" "$OUT"; hasnt "hidden_edit(F): dry-run does not promise a rebase" "WOULD-" "$OUT"
  eq "hidden_edit(F): the hidden edit is intact" "MY HIDDEN EDIT" "$(cat "$W/shared.txt")"
  # G: the file was deleted behind git's back
  _hidden_world; rm -f "$W/shared.txt"; advance main other.txt "o" "up: other"; run_upd --only .
  has "hidden_edit(G): a deleted assume-unchanged file is named" "shared.txt (deleted)" "$OUT"; check "hidden_edit(G): still deleted (not restored by the update)" test ! -e "$W/shared.txt"
  # H: a symbolic link re-pointed behind git's back; the unchanged link is no reason to refuse
  mkworld; ln -s one "$W/lnk"; git -C "$W" add lnk; tick; git -C "$W" commit -q -m "root: link"; git -C "$W" push -q origin HEAD:main
  git -C "$W" update-index --assume-unchanged lnk; advance main other.txt "o" "up: other"; run_upd --only .
  has "hidden_edit(H): an unchanged link does not stop the update" "UPDATED" "$OUT"
  advance main other2.txt "o2" "up: other2"; ln -sfn two "$W/lnk"; pre=$(head_of "$W"); run_upd --only .
  has "hidden_edit(H): a re-pointed link is named" "lnk (symbolic link target changed)" "$OUT"; eq "hidden_edit(H): the link still points to two" two "$(readlink "$W/lnk")"
  eq "hidden_edit(H): HEAD unchanged" "$pre" "$(head_of "$W")"
}
sc_hidden_unreadable() { # review round 2, residual 1: when `git ls-files -v` ITSELF fails, hidden_edits() must answer "cannot tell" (2),
  # never "no hidden edits" (0): the repository is FAILED with nothing changed. A failed listing read as "none" is the fail-open
  # shape of the whole R2 class (tests/update/READS.md: a failed read is never no/0/absent). Both call sites are exercised.
  local pre
  # A: the listing fails at the check before the first write; without that check the run would update (an upstream commit and a
  # visible dirty file are present) and the visible change would be carried, so a fail-open answer is observable as UPDATED
  mkworld; advance main other.txt "o" "up: other"; printf 'B dirty\n' >>"$W/root.txt"; pre=$(head_of "$W")
  _pat_shim " ls-files -v " 128 "fatal: index file smaller than expected" ""
  RUNPATH="$S/shim:$PATH" run_upd --only .
  # control needle (§11.4.201(7)(b)): the injected call WAS reached, so the FAILED below is about the injected failure and not
  # about a shim that never ran (a broken instrument returns the same quiet nothing as a clean run)
  check "hidden_unreadable(A): the listing call was reached (control needle)" grep -q -- "ls-files -v" "$S/pat.log"
  eq "hidden_unreadable(A): exit 1 (a deciding read that failed is FAILED, never RESULT: OK)" 1 "$RC"
  has "hidden_unreadable(A): FAILED, never SKIPPED/UPDATED" "FAILED" "$OUT"
  has "hidden_unreadable(A): says which comparison it could not make" "cannot compare the files marked assume-unchanged with the index" "$OUT"
  hasnt "hidden_unreadable(A): never SKIPPED as if there were no hidden edits" "SKIPPED" "$OUT"
  hasnt "hidden_unreadable(A): never UPDATED" "UPDATED" "$OUT"; hasnt "hidden_unreadable(A): never RESULT: OK" "RESULT: OK" "$OUT"
  eq "hidden_unreadable(A): HEAD unchanged" "$pre" "$(head_of "$W")"
  eq "hidden_unreadable(A): the visible change is intact" "root v1|B dirty|" "$(tr '\n' '|' <"$W/root.txt")"
  eq "hidden_unreadable(A): no stash entry" 0 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
  # B: the listing fails at the PUBLISH step (the first call passed): the branch is not moved and nothing is written
  mkworld; advance main other.txt "o" "up: other"; printf 'B dirty\n' >>"$W/root.txt"; pre=$(head_of "$W")
  _pat_shim " ls-files -v " 128 "fatal: index file smaller than expected" 2
  RUNPATH="$S/shim:$PATH" run_upd --only .
  eq "hidden_unreadable(B): the listing was called twice (control needle)" 2 "$(cat "$S/pat.n")"
  eq "hidden_unreadable(B): exit 1" 1 "$RC"; has "hidden_unreadable(B): FAILED at the publish step" "FAILED" "$OUT"
  has "hidden_unreadable(B): says the branch and work tree were not touched" "your branch, index and work tree were not touched" "$OUT"
  eq "hidden_unreadable(B): HEAD unchanged" "$pre" "$(head_of "$W")"
  eq "hidden_unreadable(B): the visible change is intact" "root v1|B dirty|" "$(tr '\n' '|' <"$W/root.txt")"
  eq "hidden_unreadable(B): no stash entry" 0 "$(git -C "$W" stash list | wc -l | tr -d ' ')"
  # C: golden-FALSE: the same shim, injected failure NOT on the listing → nothing fires, the run updates as it should (so A and B
  # fail on the injected listing failure itself, not on running under a shim)
  mkworld; advance main other.txt "o" "up: other"; printf 'B dirty\n' >>"$W/root.txt"
  _pat_shim " ls-files --nonexistent-update-sh-flag " 128 "fatal: nope" ""
  RUNPATH="$S/shim:$PATH" run_upd --only .
  eq "hidden_unreadable(C): golden-FALSE: exit 0" 0 "$RC"; has "hidden_unreadable(C): golden-FALSE: UPDATED" "UPDATED" "$OUT"
  hasnt "hidden_unreadable(C): golden-FALSE: nothing FAILED" "FAILED" "$OUT"
  eq "hidden_unreadable(C): golden-FALSE: the visible change was kept" "root v1|B dirty|" "$(tr '\n' '|' <"$W/root.txt")"
}
sc_hidden_late() { # R2-1: the edit is made AFTER the first check (while the rebase is verified): the publish step refuses, the edit is never overwritten
  mkworld; git -C "$W" update-index --assume-unchanged shared.txt
  advance main shared.txt "shared v2 UPSTREAM" "up: shared"; cf "$W" l.txt x "local"
  local hd pre; hd=$(hooks_dir "$W"); pre=$(head_of "$W")
  printf '#!/bin/sh\n[ "$1" = committed ] || exit 0\n[ "$PWD" = "%s" ] && exit 0\n[ -e "%s/fired" ] && exit 0\n: >"%s/fired"; printf "LATE HIDDEN EDIT\\n" >"%s/shared.txt"\n' "$W" "$S" "$S" "$W" >"$hd/reference-transaction"; chmod +x "$hd/reference-transaction"
  run_upd --only .
  check "hidden_late: the edit was saved during the check" test -e "$S/fired"
  eq "hidden_late: exit 1" 1 "$RC"; has "hidden_late: says the edit appeared during the update" "appeared during the update" "$OUT"
  has "hidden_late: says nothing was touched" "were not touched" "$OUT"
  eq "hidden_late: the late edit is intact" "LATE HIDDEN EDIT" "$(cat "$W/shared.txt")"
  eq "hidden_late: HEAD unchanged" "$pre" "$(head_of "$W")"
}
sc_third_hidden() { # R2-1: the third-party pin move (a checkout) refuses an assume-unchanged edit too
  local t c0 c1 pre
  mkworld; advance third third.txt "third v2" "third: v2"; t="$W/vendor/third"; c0=$(head_of "$t"); git -C "$t" fetch -q origin; c1=$(git -C "$t" rev-parse origin/main)
  git -C "$t" checkout -q --detach "$c1"; git -C "$W" add vendor/third; tick; git -C "$W" commit -q -m "root: pin third v2"
  git -C "$t" checkout -q -B main "$c0"; git -C "$t" update-index --assume-unchanged third.txt; printf 'MY HIDDEN THIRD EDIT\n' >"$t/third.txt"
  pre=$(head_of "$t"); run_upd --only vendor/third --no-fetch
  has "third_hidden: SKIPPED naming the file" "third.txt (edited)" "$OUT"; eq "third_hidden: the edit is intact" "MY HIDDEN THIRD EDIT" "$(cat "$t/third.txt")"
  eq "third_hidden: third-party HEAD unchanged" "$pre" "$(head_of "$t")"
  git -C "$t" update-index --no-assume-unchanged third.txt; git -C "$t" checkout -q -- third.txt; run_upd --only vendor/third --no-fetch
  has "third_hidden: control: without the hidden edit the pin move happens" "UPDATED" "$OUT"; eq "third_hidden: control: HEAD is the pin" "$c1" "$(head_of "$t")"
}
sc_walk_unreadable() { # R2-2: a .gitmodules or a submodule directory that cannot be READ is FAILED (exit 1), never "no submodules" / "not checked out"
  local v
  # a: .gitmodules is a dangling symbolic link (no permission trick: also runs as root)
  mkworld; advance deep deep.txt "deep v2" "deep: v2"; git -C "$W/own/deep" fetch -q origin
  git -C "$W/own" update-index --assume-unchanged .gitmodules 2>/dev/null; rm -f "$W/own/.gitmodules"; ln -s /nonexistent-update-sh-test "$W/own/.gitmodules"
  run_upd --no-hook
  eq "walk_unreadable(a): exit 1" 1 "$RC"; has "walk_unreadable(a): FAILED naming .gitmodules" "cannot read .gitmodules" "$OUT"
  hasnt "walk_unreadable(a): never RESULT: OK" "RESULT: OK" "$OUT"
  # b: .gitmodules not readable (mode 000)
  if ! _skip_root walk_unreadable; then
    mkworld; advance deep deep.txt "deep v2" "deep: v2"; git -C "$W/own/deep" fetch -q origin; chmod 000 "$W/own/.gitmodules"; run_upd --no-hook; chmod 644 "$W/own/.gitmodules"
    eq "walk_unreadable(b): exit 1" 1 "$RC"; has "walk_unreadable(b): FAILED naming .gitmodules" "cannot read .gitmodules" "$OUT"; hasnt "walk_unreadable(b): never RESULT: OK" "RESULT: OK" "$OUT"
    # c: a checked-out submodule whose directory cannot be entered; also with --no-init (which used to say "submodule not checked out")
    for v in "" "--no-init"; do
      mkworld; advance own own.txt "own v2" "own: v2"; chmod 000 "$W/own"; run_upd --no-hook $v; chmod 755 "$W/own"
      eq "walk_unreadable(c${v:+,$v}): exit 1" 1 "$RC"; has "walk_unreadable(c${v:+,$v}): FAILED, cannot tell whether it is checked out" "cannot tell whether the submodule is checked out" "$OUT"
      hasnt "walk_unreadable(c${v:+,$v}): never SKIPPED as not checked out / not initialised" "not initialised" "$OUT"; hasnt "walk_unreadable(c${v:+,$v}): never RESULT: OK" "RESULT: OK" "$OUT"
    done
  fi
  # e: helix-deps.yaml that exists but is not a readable file (a dangling link): FAILED, never "no manifest" (a third-party submodule read as own)
  mkworld; ln -s /nonexistent-update-sh-test "$W/helix-deps.yaml"; run_upd --no-hook
  eq "walk_unreadable(e): exit 1" 1 "$RC"; has "walk_unreadable(e): FAILED naming helix-deps.yaml" "cannot read helix-deps.yaml" "$OUT"; hasnt "walk_unreadable(e): never RESULT: OK" "RESULT: OK" "$OUT"
  rm -f "$W/helix-deps.yaml"; run_upd --no-hook; eq "walk_unreadable(e): control: no manifest at all is fine (exit 0)" 0 "$RC"
  # d: golden-FALSE: everything readable, the nested repository is visited and updated
  mkworld; advance deep deep.txt "deep v2" "deep: v2"; run_upd --no-hook
  eq "walk_unreadable(d): control: exit 0" 0 "$RC"; has "walk_unreadable(d): control: own/deep was visited" " own/deep" "$OUT"
  eq "walk_unreadable(d): control: deep is current" "deep v2" "$(cat "$W/own/deep/deep.txt")"
}
sc_failsweep_cfg() { # R2-2 / R2-6: `git config -f .gitmodules` answers exit 1 WITH an error text when the file cannot be read: for EVERY such call
  # of the whole walk the run ends FAILED (never RESULT: OK with a subtree unvisited); nothing is lost
  local w k n
  for w in W R; do
    _fs_world "$w"; _pat_shim " config -f .gitmodules " 0 "x" 0; RUNPATH="$S/shim:$PATH" run_upd $FS_ARGS; n=$(cat "$S/pat.n"); eq "failsweep_cfg($w): baseline counted the .gitmodules reads" 1 "$([ "$n" -ge 1 ] && echo 1 || echo 0)"
    for k in $(seq 1 "$n"); do
      _fs_world "$w"; _pat_shim " config -f .gitmodules " 1 "warning: unable to access '.gitmodules': Permission denied" "$k"; RUNPATH="$S/shim:$PATH" run_upd $FS_ARGS
      [ -s "$S/pat.log" ] || continue
      _fs_check "$w" "cfg$k"
      if [ "$w" = W ]; then
        check "failsweep_cfg($w@$k): the failed read is reported FAILED (rc 1), never RESULT: OK" test "$RC" -eq 1
      fi
    done
  done
}
sc_gitpath_fail() { # R2-3: a failed `rev-parse --git-path` read is FAILED (exit 1), never a false "a rebase is in progress" SKIPPED (exit 0)
  mkworld; advance main root.txt "root v2" "root: v2"; local pre; pre=$(head_of "$W")
  _pat_shim " --git-path " 128 "fatal: simulated failure" ""; RUNPATH="$S/shim:$PATH" run_upd --only .
  check "gitpath_fail: the shim was reached" test -s "$S/pat.log"
  eq "gitpath_fail: exit 1" 1 "$RC"; has "gitpath_fail: FAILED" "FAILED" "$OUT"; has "gitpath_fail: says it cannot tell" "cannot tell whether a rebase" "$OUT"
  hasnt "gitpath_fail: never a false 'in progress' reason" "is in progress here" "$OUT"; eq "gitpath_fail: HEAD unchanged" "$pre" "$(head_of "$W")"
  # the index.lock read alone fails (the first git-path read, the operation names, answers): FAILED too
  mkworld; advance main root.txt "root v2" "root: v2"; pre=$(head_of "$W")
  _pat_shim " --git-path index.lock" 128 "fatal: simulated failure" ""; RUNPATH="$S/shim:$PATH" run_upd --only .
  check "gitpath_fail(lock): the shim was reached" test -s "$S/pat.log"
  eq "gitpath_fail(lock): exit 1" 1 "$RC"; has "gitpath_fail(lock): says it cannot tell" "cannot tell whether index.lock is held" "$OUT"
  hasnt "gitpath_fail(lock): never a false 'held' reason" "index.lock is held (another git process" "$OUT"; eq "gitpath_fail(lock): HEAD unchanged" "$pre" "$(head_of "$W")"
  # golden-FALSE: a real index.lock is still SKIPPED, a real rebase in progress is still SKIPPED
  mkworld; : >"$W/.git/index.lock"; run_upd --only .; has "gitpath_fail: a real index.lock is still SKIPPED" "index.lock is held (another git process" "$OUT"; eq "gitpath_fail: ... exit 0" 0 "$RC"; rm -f "$W/.git/index.lock"
}
sc_dry_merge_objects() { # R2-4: a dry run with a local merge commit (merge-tree --write-tree) writes no object into the real object store
  local before after
  mkworld; advance main root.txt "root v2" "root: v2"
  git -C "$W" checkout -q -b side; cf "$W" side.txt s "side work"; git -C "$W" checkout -q main
  cf "$W" main2.txt m "main2 local"; tick; git -C "$W" merge -q --no-ff -m "local clean merge" side >/dev/null 2>&1; git -C "$W" branch -q -D side
  git -C "$W" fetch -q origin; before=$(find "$W/.git/objects" -type f | wc -l | tr -d ' ')
  run_upd --only . --dry-run
  after=$(find "$W/.git/objects" -type f | wc -l | tr -d ' ')
  has "dry_merge_objects: the dry run verified the rebase of the merge" "WOULD-REBASE" "$OUT"
  eq "dry_merge_objects: the real object store has the same number of files" "$before" "$after"
  # the real run still verifies (control: the same world, not dry)
  run_upd --only .; has "dry_merge_objects: control: the real run rebases" "REBASED" "$OUT"
}
sc_restore_fields() { # R2-7: --restore never prints an unchecked field as a command; a path with a space stays ONE argument
  local f="$S/snap.jsonl" good bad
  mkworld; good=$(printf '%040d' 1 | tr 0 a)
  printf '%s\n' \
    "{\"repo\":\"a b\",\"path\":\"$S/dir with space/repo\",\"head\":\"$good\",\"branch\":\"main\",\"stash_count\":0}" \
    '{"repo":"x","path":"/tmp/x","head":"HEAD; touch /tmp/PWNED #","branch":"main","stash_count":0}' \
    "{\"repo\":\"y\",\"path\":\"/tmp/y\",\"head\":\"$good\",\"branch\":\"--upload-pack=evil\",\"stash_count\":0}" \
    '{"repo":"z","head":"'"$good"'"}' >"$f"
  OUT=$(bash "$UPDATE_SH" --restore "$f" 2>&1); RC=$?
  eq "restore_fields: exit 0" 0 "$RC"
  hasnt "restore_fields: the injected head never appears as a command" "touch /tmp/PWNED" "$OUT"
  hasnt "restore_fields: an option-like branch is never printed" "upload-pack" "$OUT"
  eq "restore_fields: three entries refused" 3 "$(printf '%s\n' "$OUT" | grep -c 'not a valid snapshot entry')"
  # the one valid line, run with `git` replaced by a function that prints its arguments one per line
  bad=$(printf '%s\n' "$OUT" | grep -E '^git -C ')
  local run; run=$( git() { printf '[%s]\n' "$@"; }; eval "$bad" )
  has "restore_fields: a path with a space stays one argument" "[$S/dir with space/repo]" "$run"
  has "restore_fields: the head is the full commit id" "[$good]" "$run"
}
sc_restore_advice() { # R2-8: when git cannot say where the saved git directory is, the advice is not an empty `--git-dir=''` command
  _fs_world I; _pat_shim " --git-path modules/" 128 "fatal: simulated failure" ""; RUNPATH="$S/shim:$PATH" run_upd
  check "restore_advice: the shim was reached" test -s "$S/pat.log"
  has "restore_advice: not initialised" "lib/own" "$OUT"; hasnt "restore_advice: no empty --git-dir command" "--git-dir=''" "$OUT"
  has "restore_advice: tells how to find the directory" "rev-parse --git-path modules" "$OUT"; check "restore_advice: lib/own was not initialised" test ! -e "$W/lib/own/.git"
}
sc_snapshot_unwritable() { # the safety snapshot cannot be written (the state directory became read-only after the lock was taken): nothing changed, FAILED
  _skip_root snapshot_unwritable && return
  mkworld; advance main root.txt "root v2" "root: v2"; cf "$W" l.txt x "local"; local pre; pre=$(head_of "$W")
  local rg; rg=$(command -v git); mkdir -p "$S/shim"
  printf '#!/bin/bash\ncase " $* " in *" fetch "*) chmod 500 "%s/state" ;; esac\nexec "%s" "$@"\n' "$S" "$rg" >"$S/shim/git"; chmod +x "$S/shim/git"
  RUNPATH="$S/shim:$PATH" run_upd --only .; chmod 700 "$S/state"
  eq "snapshot_unwritable: exit 1" 1 "$RC"; has "snapshot_unwritable: FAILED, says why" "cannot write the safety snapshot" "$OUT"; has "snapshot_unwritable: says nothing changed" "nothing changed" "$OUT"
  hasnt "snapshot_unwritable: never REBASED" "REBASED" "$OUT"; eq "snapshot_unwritable: HEAD unchanged (the local commit is where it was)" "$pre" "$(head_of "$W")"
  check "snapshot_unwritable: no snapshot file exists" test -z "$(ls "$S/state"/*.jsonl 2>/dev/null)"
}
sc_unmerged_noop() { # unmerged index entries WITHOUT an operation in progress (MERGE_HEAD removed): SKIPPED "unmerged files present", nothing changed
  mkworld; git -C "$W" checkout -q -b side; cf "$W" shared.txt "side edit" "side: shared"; git -C "$W" checkout -q main
  cf "$W" shared.txt "main edit" "main: shared"; tick; git -C "$W" merge -q side >/dev/null 2>&1
  rm -f "$W/.git/MERGE_HEAD" "$W/.git/MERGE_MSG" "$W/.git/MERGE_MODE"
  advance main root.txt "root v2" "root: v2"; local pre; pre=$(head_of "$W")
  check "unmerged_noop: the index holds unmerged entries" test -n "$(git -C "$W" diff --name-only --diff-filter=U)"
  check "unmerged_noop: no merge is in progress" test ! -e "$W/.git/MERGE_HEAD"
  run_upd --only .
  eq "unmerged_noop: exit 0" 0 "$RC"; has "unmerged_noop: SKIPPED for the unmerged files" "unmerged files present" "$OUT"
  hasnt "unmerged_noop: not reported as an operation in progress" "in progress" "$OUT"; eq "unmerged_noop: HEAD unchanged" "$pre" "$(head_of "$W")"
  eq "unmerged_noop: still unmerged" shared.txt "$(git -C "$W" diff --name-only --diff-filter=U)"
}
