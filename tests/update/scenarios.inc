# (sourced helper; deliberately no shebang and no .sh extension: not a test entry point for the full-suite census)
# tests/update/scenarios.inc — behavioural scenarios for scripts/update.sh (sourced by test_update.sh and the
# mutation runner). Each sc_* function builds its own sandbox with real git repositories (see common.inc) and
# returns by incrementing T_PASS / T_FAIL. LIVE-class (§11.4.289): real git, real repositories, no doubles.
# shellcheck disable=SC2034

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
sc_stash_conflict() { # re-applying uncommitted changes conflicts: changes safe in stash, exit 3
  mkworld; advance main shared.txt "upstream says" "root: upstream shared"
  printf 'my uncommitted\n' >"$W/shared.txt"; run_upd
  eq "stash_conflict: exit 3" 3 "$RC"
  has "stash_conflict: CONFLICT" "CONFLICT" "$OUT"
  has "stash_conflict: says stash holds changes" "SAFE in 'git stash list'" "$OUT"
  eq "stash_conflict: one stash entry kept" 1 "$(git -C "$W" stash list | wc -l)"
  has "stash_conflict: stash still holds the user's text" "my uncommitted" "$(git -C "$W" stash show -p stash@{0})"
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
sc_interrupt() { # TERM during a git step: the step finishes, nothing new starts, summary printed, 130, lock freed
  mkworld; advance own own.txt "own v2" "own: v2"; advance deep deep.txt "deep v2" "deep: v2"; cf "$W/own" ownlocal.txt x "own local"
  local hd; hd=$(git -C "$W/own" rev-parse --git-path hooks); case "$hd" in /*) ;; *) hd="$W/own/$hd" ;; esac
  mkdir -p "$hd"; printf '#!/bin/sh\n: > "%s/hook.started"\nsleep 3\n' "$S" >"$hd/post-rewrite"; chmod +x "$hd/post-rewrite"
  env UPDATE_STATE_DIR="$S/state" UPDATE_OWN_ORGS="$OWN" bash "$UPDATE_SH" --root "$W" --no-color >"$S/int.out" 2>&1 </dev/null &
  local upid=$!
  local i=0; while [ ! -e "$S/hook.started" ] && [ $i -lt 100 ]; do sleep 0.1; i=$((i+1)); done
  check "interrupt: hook step reached" test -e "$S/hook.started"
  kill -TERM "$upid" 2>/dev/null
  wait "$upid"; local irc=$?
  local o; o=$(cat "$S/int.out" 2>/dev/null)
  eq "interrupt: exit 130" 130 "$irc"
  has "interrupt: summary printed" "RESULT: INTERRUPTED" "$o"
  check "interrupt: own rebase completed, not left in progress" test ! -e "$(git -C "$W/own" rev-parse --git-path rebase-merge)"
  eq "interrupt: own is rebased on remote tip" "$(git -C "$R/own.git" rev-parse main)" "$(git -C "$W/own" rev-parse HEAD~1)"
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
sc_sigint() { # F6: SIGINT to the whole process group must not kill the git step in flight
  command -v python3 >/dev/null 2>&1 || { ok "sigint: skipped (no python3)"; return; }
  mkworld; advance own own.txt "own v2" "own: v2"; cf "$W/own" ownlocal.txt x "own local"
  local hd; hd=$(git -C "$W/own" rev-parse --git-path hooks); case "$hd" in /*) ;; *) hd="$W/own/$hd" ;; esac
  mkdir -p "$hd"; printf '#!/bin/sh\n: > "%s/hook.started"\nsleep 3\n' "$S" >"$hd/post-rewrite"; chmod +x "$hd/post-rewrite"
  # a background job of a non-interactive shell starts with SIGINT ignored: restore the default disposition and start a new session/group in python
  python3 -I -c 'import os,signal,sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.setsid(); os.execvp(sys.argv[1], sys.argv[1:])' \
    env UPDATE_STATE_DIR="$S/state" UPDATE_OWN_ORGS="$OWN" bash "$UPDATE_SH" --root "$W" --no-color >"$S/int.out" 2>&1 </dev/null &
  local upid=$! i=0; while [ ! -e "$S/hook.started" ] && [ $i -lt 100 ]; do sleep 0.1; i=$((i+1)); done
  check "sigint: hook step reached" test -e "$S/hook.started"
  kill -INT -- "-$upid" 2>/dev/null
  wait "$upid"; local irc=$? o; o=$(cat "$S/int.out" 2>/dev/null)
  eq "sigint: exit 130" 130 "$irc"; has "sigint: summary says INTERRUPTED" "RESULT: INTERRUPTED" "$o"
  hasnt "sigint: no bogus CONFLICT with unknown files" "unknown files" "$o"
  check "sigint: the rebase in flight completed" test ! -e "$(git -C "$W/own" rev-parse --git-path rebase-merge)"
  eq "sigint: own rebased on the remote tip" "$(git -C "$R/own.git" rev-parse main)" "$(git -C "$W/own" rev-parse HEAD~1)"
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
}
sc_lock_fallback() { # F14/F10: mkdir lock when flock is missing: stale pid reclaimed, live pid refused, empty dir reclaimed after a grace
  mkworld; advance main root.txt "root v2" "root: v2"
  local nf; nf=$(mk_nf_path flock); local key; key=$(printf '%s' "$(cd "$W" && pwd -P)" | cksum | tr -d ' \t' | cut -c1-16)
  local ld="$S/state/lock-$key.d"
  mkdir "$ld"; echo 999999 >"$ld/pid"; RUNPATH="$nf" run_upd --only .
  eq "lock_fallback: stale pid reclaimed, run ok" 0 "$RC"; check "lock_fallback: lock dir removed after the run" test ! -e "$ld"
  mkdir "$ld"; echo $$ >"$ld/pid"; advance main root.txt "root v3" "root: v3"; RUNPATH="$nf" run_upd --only .
  eq "lock_fallback: live holder refused (exit 4)" 4 "$RC"; has "lock_fallback: message" "holds the lock" "$OUT"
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
sc_recovery_cmds() { # F11: the printed recovery command for a stash conflict actually works on unmerged paths
  mkworld; advance main shared.txt "upstream says" "root: upstream shared"; printf 'my uncommitted\n' >"$W/shared.txt"; run_upd --only .
  local cmd; cmd=$(printf '%s\n' "$OUT" | grep 'checkout' | head -1 | sed -e 's/^ *or discard the merge attempt and retry: //' -e 's/ *&& .*stash pop.*$//')
  has "recovery: command uses HEAD" "checkout HEAD --" "$cmd"
  ( eval "$cmd" ) >/dev/null 2>&1; eq "recovery: the printed checkout command succeeds on unmerged paths" 0 $?
  eq "recovery: file is back to the new upstream content" "upstream says" "$(cat "$W/shared.txt")"
  eq "recovery: stash still holds the user's change" 1 "$(git -C "$W" stash list | wc -l)"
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
sc_abort_unrestored() { # F15 (mutant MA): when `rebase --abort` cannot restore, the status must say so (never "state restored")
  mkworld; advance main shared.txt "upstream says" "root: upstream shared"; cf "$W" shared.txt "local says" "local: shared"
  local pre; pre=$(head_of "$W"); printf '%s' "$pre" >"$S/block.sha"
  local hd; hd=$(git -C "$W" rev-parse --git-path hooks); case "$hd" in /*) ;; *) hd="$W/$hd" ;; esac
  mkdir -p "$hd"; printf '#!/bin/sh\n[ "$1" = prepared ] || exit 0\nb=$(cat "%s/block.sha")\nwhile read old new ref; do [ "$new" = "$b" ] && exit 1; done\nexit 0\n' "$S" >"$hd/reference-transaction"; chmod +x "$hd/reference-transaction"
  run_upd --only .
  eq "abort_unrestored: exit 3" 3 "$RC"; has "abort_unrestored: says the abort did not restore" "ABORT DID NOT FULLY RESTORE" "$OUT"
  hasnt "abort_unrestored: does not claim the state was restored" "aborted, state restored" "$OUT"
  has "abort_unrestored: gives the pre-update HEAD" "$pre" "$OUT"
}
sc_own_match() { # F12: own-org classification of a declared URL is an EXACT path-segment match (the real is_own_url, sourced in a subshell)
  local r; r=$( . "$UPDATE_SH" 2>/dev/null; OWN_ORGS="vasic-digital helixdevelopment helix helixconstitution"; EXTRA_OWN=()
    for u in "git@github.com:vasic-digital/x.git" "ssh://git.m3w.org:2222/Helix/constitution.git" "https://github.com/notvasic-digital/x.git" \
             "https://github.com/someone/helixdevelopment-notes.git" "https://github.com/ggerganov/llama.cpp.git"; do
      if is_own_url "$u"; then echo "OWN $u"; else echo "NOT $u"; fi
    done )
  has "own_match: vasic-digital is own" "OWN git@github.com:vasic-digital/x.git" "$r"
  has "own_match: ssh://git.m3w.org:2222/Helix/constitution.git is own" "OWN ssh://git.m3w.org:2222/Helix/constitution.git" "$r"
  has "own_match: notvasic-digital is NOT own" "NOT https://github.com/notvasic-digital/x.git" "$r"
  has "own_match: helixdevelopment-notes is NOT own" "NOT https://github.com/someone/helixdevelopment-notes.git" "$r"
  has "own_match: llama.cpp is NOT own" "NOT https://github.com/ggerganov/llama.cpp.git" "$r"
}
sc_portability() { # F14: the script avoids bash-4-only and GNU-only constructs (static check of the real file)
  check "portability: no \${var,,} / \${var^^} case modifiers" test -z "$(grep -nE '\$\{[A-Za-z_0-9@*]+(,,|\^\^)\}' "$UPDATE_SH" | grep -vE '^[0-9]+:[[:space:]]*#')"
  check "portability: no associative arrays / mapfile / readarray" test -z "$(grep -nE '(^|[[:space:];])(declare -A|local -A|mapfile|readarray)([[:space:]]|$)' "$UPDATE_SH" | grep -vE '^[0-9]+:[[:space:]]*#')"
  check "portability: no GNU-only sed I flag" test -z "$(grep -nE "#[gI]*I[gI]*'" "$UPDATE_SH" | grep -vE '^[0-9]+:[[:space:]]*#')"
}
SCENARIOS_CORE="sanitiser fresh_behind nested rebase_local dirty_autostash conflict stash_conflict detached_root missing_upstream fallback_remote offline timeout dry_run lock interrupt idempotent no_push no_secrets snapshot op_in_progress shallow init_submodules only hook determinism cli merge_evil merge_nomergetree hook_conflict detached_pushed update_refs hook_env init_policy classify sigint remote_ahead ssh_config lock_fd lock_fallback no_timeout recovery_cmds pointer_advice third_move index_lock abort_unrestored own_match portability"
run_scenario() { echo "--- scenario: $1"; "sc_$1"; }
