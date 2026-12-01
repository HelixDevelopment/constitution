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
  eq "snapshot: mode 600" 600 "$(stat -c %a "$f" 2>/dev/null)"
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
SCENARIOS_CORE="sanitiser fresh_behind nested rebase_local dirty_autostash conflict stash_conflict detached_root missing_upstream fallback_remote offline timeout dry_run lock interrupt idempotent no_push no_secrets snapshot op_in_progress shallow init_submodules only hook determinism cli"
run_scenario() { echo "--- scenario: $1"; "sc_$1"; }
