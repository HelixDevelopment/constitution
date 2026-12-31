#!/usr/bin/env bash
# scripts/sync/push_all_upstreams.sh -- §11.4.299 guarded post-merge helper: fast-forward push of one merged sha to
# EVERY upstream of one repository that does not yet carry it, then a read-back with verify_upstream_parity.sh.
# USAGE  push_all_upstreams.sh --repo DIR --sha SHA [--branch main] [--exempt FILE] [--apply] [--jobs N] [--push-timeout SEC]
#   HELIX_PUSH_TIMEOUT=SEC (env) sets the default per-upstream limit; --push-timeout overrides it. --jobs/--push-timeout/the env
#   value must be a positive integer WITHOUT a leading zero (00 / 08 are usage errors, exit 2).
#   default is a DRY RUN (prints the pushes it would make); --apply performs them.
#   PARALLEL (S10)  the owed pushes run concurrently (--jobs, default 8; 1 = the old sequential order), each under a
#   per-upstream time limit (--push-timeout, default 120 s). A push that hits the limit is reported TIMEOUT (pending),
#   counts as a refusal (exit 1) and is RESUMABLE: re-running the same command only pushes what is still BEHIND.
#   Closure (exit 0) needs the per-upstream read-back (git ls-remote) to show every upstream carrying the sha. A TIMEOUT line
#   keeps exit 1 even when the read-back shows the sha landed (conservative: the push never confirmed; re-run to settle).
#   ALIAS RETRY  a BLOCKED upstream is retried ONCE, sequentially, after the wave with the same unforced refspec (a transient
#   refusal, or two declared URLs naming one repository: the concurrent loser is rejected although the sha landed); a real refusal
#   stays BLOCKED (exit 1). Total retry time is bounded by (rejected upstreams) x (push timeout + 5 s kill grace).
#   INTERRUPT (INT/TERM/HUP) terminates the recorded push jobs (by recorded pid), removes the result dir, exits non-zero.
# SAFETY  never force: the refspec is `SHA:refs/heads/BRANCH` (never `+`), no --force/--force-with-lease/--no-verify; git itself
#   refuses a non-fast-forward and the refusal is reported as BLOCKED, never bypassed. SHA must be a commit of DIR and an
#   ancestor-or-equal of DIR's local BRANCH tip is NOT required (a merged sha fetched from the platform is accepted) but
#   it must exist locally. Per-upstream result lines: PUSHED / BLOCKED / TIMEOUT. EXIT 0 every upstream reads the sha
#   after the push (read-back) · 1 a push was refused or a read-back differs · 2 cannot determine / usage.
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE; do unset "$_v"; done
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 2
REPO=""; SHA=""; BRANCH=main; EXEMPT=""; APPLY=0; JOBS=8; PTO="${HELIX_PUSH_TIMEOUT:-120}"  # host-limit: constant default push fan-out/time limit (network-bound, not host-capacity-bound; override --jobs / HELIX_PUSH_TIMEOUT / --push-timeout)
while [ $# -gt 0 ]; do case "$1" in
  --repo) REPO="${2:-}"; [ $# -ge 2 ] || { echo "push_all_upstreams: option needs a value" >&2; exit 2; }; shift 2;; --sha) SHA="${2:-}"; [ $# -ge 2 ] || { echo "push_all_upstreams: option needs a value" >&2; exit 2; }; shift 2;; --branch) BRANCH="${2:-}"; [ $# -ge 2 ] || { echo "push_all_upstreams: option needs a value" >&2; exit 2; }; shift 2;;
  --exempt) EXEMPT="${2:-}"; [ $# -ge 2 ] || { echo "push_all_upstreams: option needs a value" >&2; exit 2; }; shift 2;; --apply) APPLY=1; shift;;
  --jobs) JOBS="${2:-}"; [ $# -ge 2 ] || { echo "push_all_upstreams: option needs a value" >&2; exit 2; }; case "$JOBS" in ''|*[!0-9]*|0*) echo "push_all_upstreams: --jobs must be a positive integer without leading zero" >&2; exit 2;; esac; shift 2;;
  --push-timeout) PTO="${2:-}"; [ $# -ge 2 ] || { echo "push_all_upstreams: option needs a value" >&2; exit 2; }; case "$PTO" in ''|*[!0-9]*|0*) echo "push_all_upstreams: --push-timeout must be a positive integer without leading zero" >&2; exit 2;; esac; shift 2;;
  -h|--help) sed -n '2,/^# Classification/p' "$0"; exit 0;;
  *) echo "push_all_upstreams: unknown argument: $1" >&2; exit 2;; esac; done
case "$PTO" in ''|*[!0-9]*|0*) echo "push_all_upstreams: push timeout (HELIX_PUSH_TIMEOUT / --push-timeout) must be a positive integer without leading zero" >&2; exit 2;; esac
[ -n "$REPO" ] && [ -n "$SHA" ] || { echo "push_all_upstreams: --repo and --sha are required" >&2; exit 2; }
git -C "$REPO" cat-file -e "$SHA^{commit}" 2>/dev/null || { echo "push_all_upstreams: sha not in $REPO" >&2; exit 2; }
EX=(); [ -n "$EXEMPT" ] && EX=(--exempt "$EXEMPT")
out=$(VUP_RAW=1 bash "$HERE/verify_upstream_parity.sh" --repo "$REPO" --branch "$BRANCH" --sha "$SHA" "${EX[@]}" 2>&1); rc=$?
printf '%s\n' "$out" | sed -E 's#(://)[^/@]*@#\1#'
[ "$rc" = 2 ] && grep -q 'no upstream is declared' <<<"$out" && exit 2
BLOCK=0; URLS=()
while read -r word url _; do
  [ "$word" = BEHIND ] || continue
  case "$url" in -*) echo "BLOCKED  refused URL beginning with -"; BLOCK=1; continue;; esac
  URLS+=("$url")
done < <(grep -E '^[[:space:]]+BEHIND[[:space:]]' <<<"$out")
strip() { sed -E 's#(://)[^/@]*@#\1#g'; }
if [ "$APPLY" = 1 ] && [ "${#URLS[@]}" -gt 0 ]; then
  RES=$(mktemp -d) || exit 2; PIDS=()
  stop_jobs() { # terminate the recorded push jobs by their recorded pids only (never pgid <= 1, never a pattern match)
    local p
    for p in $(jobs -rp); do case "$p" in ''|*[!0-9]*) continue;; esac; [ "$p" -gt 1 ] && kill -TERM "$p" 2>/dev/null; done
    wait 2>/dev/null; rm -rf "${RES:?}"
  }
  trap 'rm -rf "${RES:?}"' EXIT
  trap 'stop_jobs; echo "push_all_upstreams: interrupted; push jobs terminated, nothing is claimed delivered (re-run to resume)" >&2; trap - EXIT; exit 130' INT TERM HUP
  one() { # one IDX URL: bounded fast-forward push of SHA to one upstream; result files rc/err (never forced)
    local prc url="$2" tp
    GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh} -o BatchMode=yes" timeout -k 5 "$PTO" git -C "$REPO" push "$url" "$SHA:refs/heads/$BRANCH" >/dev/null 2>"$RES/$1.err" & tp=$!  # host-limit: constant kill grace (5 s) after the push limit
    trap 'kill -TERM "$tp" 2>/dev/null' TERM INT HUP
    wait "$tp"; prc=$?
    printf '%s\n' "$prc" > "$RES/$1.rc"
  }
  i=0
  for url in "${URLS[@]}"; do
    while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do wait -n 2>/dev/null || true; done
    one "$i" "$url" & PIDS+=("$!"); i=$((i + 1))
  done
  wait
  PIDS=()  # the wave is over; the INT/TERM/HUP trap stays armed for the retry phase (a retry runs as a background job, so stop_jobs reaches it)
  i=0
  for url in "${URLS[@]}"; do
    prc=$(cat "$RES/$i.rc" 2>/dev/null || echo 125); shown=$(printf '%s' "$url" | strip)
    case "$prc" in 0|124|137) ;; *) # ALIAS RETRY: once, sequential, same unforced refspec; a real refusal fails again and stays BLOCKED
      one "$i" "$url" & wait "$!"; prc=$(cat "$RES/$i.rc" 2>/dev/null || echo 125)  # background + wait: the armed trap runs at once on a signal and stop_jobs terminates the retry push
      [ "$prc" = 0 ] && echo "RETRY    $shown  (first push was refused, sequential retry accepted: the refusal was transient or two declared URLs name one repository)";; esac
    case "$prc" in
      0) echo "PUSHED   $shown";;
      124|137) echo "TIMEOUT  $shown  (pending: no answer within ${PTO}s; re-run to resume, never forced)"; BLOCK=1;;
      *) echo "BLOCKED  $shown  (push refused; never forced): $(tr '\n' ' ' < "$RES/$i.err" | strip | cut -c1-300)"; BLOCK=1;;
    esac
    i=$((i + 1))
  done
elif [ "$APPLY" != 1 ]; then
  for url in "${URLS[@]}"; do echo "WOULD-PUSH  $(printf '%s' "$url" | strip)"; done
fi
[ "$APPLY" = 1 ] || { echo "DRY-RUN: nothing pushed (use --apply)"; exit "$rc"; }
echo "-- read-back --"
bash "$HERE/verify_upstream_parity.sh" --repo "$REPO" --branch "$BRANCH" --sha "$SHA" "${EX[@]}"; rc2=$?
[ "$BLOCK" = 1 ] && rc2=1   # a refused push is a finding: 1 outranks 2
exit "$rc2"
