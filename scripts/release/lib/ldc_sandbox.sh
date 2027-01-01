#!/usr/bin/env bash
# scripts/release/lib/ldc_sandbox.sh - the SANDBOX (zone Z3) of the landing-check judge (CON-446/516/517, structural replacement).
# Sourced by scripts/release/lib/ldc_judge.sh at the top of its main(); never run. It is the ONLY place where the resource scope, the
# fd-closing wrapper and the bubblewrap flags live. Design: docs/scripts/ldc_judge.md (INV-2, the sandbox profile, the purpose-built git dir).
#
# What a check runs in (outermost first):
#   <bounded scope: systemd-run --user --scope -p MemoryMax -p TasksMax -p MemorySwapMax=0 -p OOMPolicy=continue, or prlimit>
#     bash <scope wrapper>        reads the scope's own cgroup counters after the run (host side)
#       timeout -s KILL <T>
#         python3 -I -S <fd wrapper>   closes every fd >= 4 (os.closerange(4, 2**31-1): the bound is NOT the soft RLIMIT_NOFILE);
#                                      fd 3 is bwrap's --json-status-fd file, and the probe asserts it is not visible inside
#           bwrap --unshare-all ...    read-only /usr /etc, C ro, a purpose-built git dir G ro over C/.git, S ro, tmpfs /tmp /home
# Every property the design relies on is checked by ldc_sb_probe through this exact chain before any check runs; a property that is
# missing, a tool that is absent, or a probe that does not finish makes the judge BLIND (exit 2): there is NO weaker mode.
#
# Interface (globals SB_*; functions return 0 on success, 1 with SB_WHY set on failure; ldc_sb_run returns 2 when the child never started):
#   ldc_sb_init <C> <L> <G>        resolve tools, compute the host-adaptive limits, build G (ldc_sb_build_gitdir), bind sources
#   ldc_sb_probe <S0> <work dir>   run the property probe (S0 = an empty staging dir)
#   ldc_sb_run <S> <script rel> <log> <timeout> <cap> <args...>   run one check; sets SB_RC SB_CAPPED SB_LOGBYTES SB_LOGSHA SB_RESLIMIT
#   ldc_sb_release                 remove this judge's presence marker
# Policy constants (the values USED are derived from measured MemAvailable and the uid's task headroom, section 12.11):
#   a quarter of MemAvailable shared by the live judges, tasks = headroom/8 (floor 128, ceiling 4096), /tmp tmpfs = a quarter of the memory bound.
# guardrails:allow trusted library: bash -c of fixed strings defined in this file, rm of this judge's own presence marker only
set +x +v
LDC_SB_PATH=/usr/bin:/bin
# The prlimit fallback bounds memory per process (RLIMIT_AS), not in total, and the probe cannot prove a total bound (CON-446 review F2, section 12.6).
# It is therefore NOT permitted unless a recorded operator decision (section 11.4.66) is named here as its id, of the form OPDEC-YYYY-MM-DD-<name>
# (round-2 review N4: free text is refused; whether the id resolves to a real record stays a review obligation, UNCONFIRMED). No decision is
# recorded, so the value is empty and the judge is BLIND whenever the scope mode does not pass its probe. Do not invent a value.
LDC_SB_PRLIMIT_DECISION=""

# the in-scope wrapper (host-side, trusted): runs the chain with fd 3 on the bwrap status file, then records the cgroup counters
LDC_SB_SCOPE_SH='side=$1; status=$2; shift 2
cg=/sys/fs/cgroup$(sed -n "s/^0:://p" /proc/self/cgroup 2>/dev/null)
"$@" 3>"$status" </dev/null; rc=$?
{
  printf "rc=%s\n" "$rc"
  for k in memory.max memory.swap.max pids.max; do v=$(cat "$cg/$k" 2>/dev/null); printf "%s=%s\n" "$k" "${v:-unknown}"; done
  v=$(sed -n "s/^oom_kill //p" "$cg/memory.events" 2>/dev/null); printf "oom_kill=%s\n" "${v:-unknown}"
  v=$(sed -n "s/^max //p" "$cg/pids.events" 2>/dev/null); printf "pids_max_events=%s\n" "${v:-unknown}"
} > "$side" 2>/dev/null
exit "$rc"'
# the fd wrapper: every fd >= 4 is closed (not SC_OPEN_MAX: the soft limit leaves higher fds open); then exec
LDC_SB_FD_PY='import os,sys; os.closerange(4, 2**31-1); os.execv(sys.argv[1], sys.argv[1:])'
# the log drain: keeps the first CAP bytes, counts every byte, never closes the pipe early so the real exit status survives
LDC_SB_DRAIN_PY='import os,sys
cap=int(sys.argv[1]); log=sys.argv[2]; cnt=sys.argv[3]
fd=os.open(log, os.O_WRONLY|os.O_CREAT|os.O_TRUNC, 0o600)
tot=0; kept=0
while True:
    b=os.read(0,65536)
    if not b: break
    tot+=len(b)
    if kept<cap:
        w=b[:cap-kept]; os.write(fd,w); kept+=len(w)
os.close(fd)
open(cnt,"w").write(str(tot))'
# the property probe, run inside Z3; prints key=value lines the judge checks. $1 C  $2 S  $3 listener port  $4 connect wait in seconds (a fixed constant of the judge, never read from the environment)
LDC_SB_PROBE_SH='C=$1; S=$2; port=$3; ct=$4; anc=$5
echo "nnp=$(sed -n "s/^NoNewPrivs:[[:space:]]*//p" /proc/self/status)"
fl=(/proc/$$/fd/*); f=""; for x in "${fl[@]}"; do [ -e "$x" ] && f="$f ${x##*/}"; done; echo "fds=$f"
echo "uidmap=$(tr -s " \t" " " < /proc/self/uid_map | tr "\n" ";")"
n=""; while read -r l; do case "$l" in *:*) l=${l%%:*}; l=${l// /}; n="$n,$l" ;; esac; done < <(tail -n +3 /proc/net/dev); echo "net=$n"
p=""; for x in /proc/[0-9]*; do p="$p ${x##*/}"; done; echo "pids=$p"
for w in "$C/.ldc_probe_w" "$S/.ldc_probe_w" "$C/.git/.ldc_probe_w"; do if ( : > "$w" ) 2>/dev/null; then echo "write=yes:$w"; else echo "write=no"; fi; done
echo "gcfg=$(sha256sum "$C/.git/config" 2>/dev/null | cut -d" " -f1)"
echo "home=$(stat -f -c %T /home) [$(ls -A /home | tr "\n" " ")]"
echo "sbx=$(stat -f -c %T /home/sandbox) [$(ls -A /home/sandbox | tr "\n" " ")]"
echo "tmp=$(stat -f -c "%b %S" /tmp) home=$(stat -f -c "%b %S" /home)"
shopt -s dotglob nullglob
for x in /home/*; do echo "hwe=/home|${x##*/}"; done
while IFS= read -r a; do
  [ -n "$a" ] || continue
  if [ -d "$a" ] && [ ! -L "$a" ]; then echo "hwt=$a|$(stat -f -c %T "$a")"; else echo "hwt=$a|notdir"; fi
  for x in "$a"/*; do echo "hwe=$a|${x##*/}"; done
done <<< "$anc"
echo "conn=$(python3 -I -S -c "import socket,sys
s=socket.socket(); s.settimeout(float(sys.argv[2]))
try:
    s.connect((\"127.0.0.1\", int(sys.argv[1]))); print(\"connected\")
except Exception:
    print(\"refused\")" "$port" "$ct" 2>&1)"
echo "cwd=$(pwd)"
echo "envn=$(env | wc -l)"'

SB_WHY="" SB_WHYS=""
SB_C="" SB_L="" SB_G="" SB_MEM=0 SB_TASKS=0 SB_TMP_BYTES=0 SB_HOME_BYTES=0 SB_SCOPE_MODE="" SB_BWRAP="" SB_PY="" SB_UID=""
SB_OBJDIRS=() SB_BIND_SOURCES=() SB_JFILE="" SB_SEQ=0 SB_BW=()
SB_RC=0 SB_CAPPED=0 SB_LOGBYTES=0 SB_LOGSHA="" SB_RESLIMIT=0 SB_NEVER_STARTED=0
SB_BWRAP_SHA="" SB_BWRAP_VERSION="" SB_INPUTS="" SB_PROBE_S="" SB_HOME_ANC="" SB_CUR_S=""

ldc_sb_fail() { SB_WHY=$*; return 1; }

ldc_sb_tools() { # resolve every tool to an absolute path once: fixed PATH, nothing from the caller
  local t p
  SB_UID=$(PATH=$LDC_SB_PATH id -u) || { ldc_sb_fail "cannot read the uid"; return 1; }
  p=$(PATH=$LDC_SB_PATH command -v bwrap) || p=""
  case "$p" in /*) [ -x "$p" ] || p="" ;; *) p="" ;; esac
  [ -n "$p" ] || { ldc_sb_fail "bwrap (bubblewrap) is not installed in $LDC_SB_PATH"; return 1; }
  SB_BWRAP=$p
  p=$(PATH=$LDC_SB_PATH command -v python3) || p=""
  [ -n "$p" ] && [ -x "$p" ] || { ldc_sb_fail "python3 is not installed in $LDC_SB_PATH (the fd wrapper and the log drain need it)"; return 1; }
  SB_PY=$p
  for t in timeout sha256sum sed awk stat ps find tr grep cut getent; do
    PATH=$LDC_SB_PATH command -v "$t" >/dev/null 2>&1 || { ldc_sb_fail "$t is not installed in $LDC_SB_PATH"; return 1; }
  done
  SB_BWRAP_SHA=$(PATH=$LDC_SB_PATH sha256sum "$SB_BWRAP" | cut -d' ' -f1)
  SB_BWRAP_VERSION=$("$SB_BWRAP" --version 2>&1 | head -1)
  return 0
}

ldc_sb_limits() { # host-adaptive bounds: the values used are derived, never literals
  local avail_kb judges soft used head d f
  # host-limit: constant 0 marks a failed MemAvailable read, which the next line refuses as unreadable
  avail_kb=$(PATH=$LDC_SB_PATH awk '/^MemAvailable:/ {print $2}' /proc/meminfo) || avail_kb=0
  case "$avail_kb" in ''|*[!0-9]*) ldc_sb_fail "cannot read MemAvailable"; return 1 ;; esac
  # concurrent judges of this uid share the headroom: live presence markers are counted
  judges=0; d=/run/user/$SB_UID/ldc_judges
  if mkdir -p "$d" 2>/dev/null; then
    for f in "$d"/*; do
      [ -e "$f" ] || continue
      if kill -0 "${f##*/}" 2>/dev/null; then judges=$((judges + 1)); else rm -f -- "$f"; fi
    done
    if : > "$d/$$" 2>/dev/null; then SB_JFILE="$d/$$"; fi
  fi
  SB_MEM=$(( avail_kb * 1024 / 4 / (judges + 1) ))
  [ "$SB_MEM" -ge 268435456 ] || { ldc_sb_fail "not enough available memory for a bounded run (MemAvailable ${avail_kb} kB, live judges $judges)"; return 1; }
  [ "$SB_MEM" -le 8589934592 ] || SB_MEM=8589934592
  SB_MEM=$(( SB_MEM / 4096 * 4096 ))   # the kernel rounds memory.max down to a page: an unaligned value never reads back equal
  soft=$(ulimit -u); case "$soft" in unlimited|'') soft=32768 ;; esac
  used=$(PATH=$LDC_SB_PATH ps -u "$SB_UID" -L -o lwp= 2>/dev/null | wc -l)
  head=$((soft - used))
  SB_TASKS=$((head / 8))
  [ "$SB_TASKS" -ge 128 ] || { ldc_sb_fail "not enough per-uid task headroom for a bounded run (limit $soft, in use $used)"; return 1; }
  [ "$SB_TASKS" -le 4096 ] || SB_TASKS=4096
  SB_TMP_BYTES=$(( SB_MEM / 4 )); [ "$SB_TMP_BYTES" -le 1073741824 ] || SB_TMP_BYTES=1073741824
  SB_TMP_BYTES=$(( SB_TMP_BYTES / 4096 * 4096 ))
  SB_HOME_BYTES=16777216
  SB_INPUTS="MemAvailable_kB=$avail_kb live_judges=$judges mem_bytes=$SB_MEM nproc_soft=$soft tasks_in_use=$used tasks_max=$SB_TASKS tmp_bytes=$SB_TMP_BYTES"
  return 0
}

ldc_sb_alternates() { # ldc_sb_alternates <objects dir> <depth>: print every object dir of the alternates chain; unreadable entries and depth > 16 refused
  local od=$1 depth=$2 a f
  [ "$depth" -le 16 ] || { echo "alternates chain too deep" >&2; return 1; }
  f="$od/info/alternates"
  [ -f "$f" ] || return 0
  while IFS= read -r a; do
    [ -n "$a" ] || continue
    case "$a" in \#*) continue ;; /*) : ;; *) a="$od/$a" ;; esac
    a=$(cd "$a" 2>/dev/null && pwd -P) || { echo "unreadable alternate" >&2; return 1; }
    printf '%s\n' "$a"
    ldc_sb_alternates "$a" $((depth + 1)) || return 1
  done < "$f"
}

# ldc_sb_covers <a> <b>: 0 when a equals b or is an ancestor of b (both absolute, normalised strings; "/" covers everything)
ldc_sb_covers() {
  local a=${1%/} b=${2%/}
  [ -n "$a" ] || return 0
  [ "$a" = "$b" ] && return 0
  case "$b" in "$a"/*) return 0 ;; esac
  return 1
}

# ldc_sb_home_dirs: print the real home directories of this uid (raw and resolved $HOME, the passwd entry), one per line
ldc_sb_home_dirs() {
  local h r
  for h in "${HOME:-}" "$(PATH=$LDC_SB_PATH getent passwd "$SB_UID" 2>/dev/null | cut -d: -f6)"; do
    case "$h" in /*) : ;; *) continue ;; esac
    printf '%s\n' "${h%/}"
    r=$(cd "$h" 2>/dev/null && pwd -P) && printf '%s\n' "$r"
  done
}

# The names git itself writes in an object directory (PR 206 round 2, R2-1 / R2-4; round 4, R3-1 / R3-2). Derivation, none of it guessed: strace -f (openat, mkdir,
# rename, unlink) of git 2.53.0 running commit, add with core.fsyncMethod=batch, gc, maintenance run (gc, commit-graph, loose-objects, incremental-repack), commit-graph write
# (split and not), repack -adb / --cruft / --geometric --write-midx, multi-pack-index write (--bitmap, --incremental), update-server-info, push to a bare
# repository (the quarantine directory), index-pack --rev-index, and the name templates compiled into the git binary (strings): tmp_obj_XXXXXX,
# pack/tmp_{pack,idx,rev,bitmap,mtimes}_XXXXXX, .tmp-%d-pack, info/commit-graphs/tmp_graph_XXXXXX, pack/multi-pack-index.d/tmp_midx_XXXXXX,
# tmp_objdir-%s-XXXXXX, bulk_fsync_XXXXXX, bitmap-ref-tips, info/packs_XXXXXX, loose-object-idx. Any file git creates through its lockfile API is its
# name plus ".lock" (maintenance.lock was observed held for the whole of a gc run: openat O_CREAT|O_EXCL, unlink at the end). XXXXXX is mkstemp's 6 characters
# [A-Za-z0-9]. Everything not in this set is refused, in particular every dotfile except the pack/.tmp-<pid>-pack-<hash>.<ext> temporaries, every symlink
# and every non-regular file. A quarantine directory (tmp_objdir-<name>-XXXXXX, or the older incoming-XXXXXX) is itself an object directory and is held to
# the same set. Two families are taken from the compiled-in templates only and were not produced by the battery above: loose-object-idx(.lock) and
# pack/multi-pack-index.d/ with its tmp_midx_ (the multi-pack-index chain file itself was produced).
# Correction (round 4, R3-5): the strace battery above did NOT contain pack/loose-<hash>.{pack,idx,rev}; those names were found by a REAL run, not in the original
# strace: two 'git maintenance run --schedule=daily' under maintenance.strategy=incremental (what 'git maintenance start' sets up) write and keep them (the
# loose-objects task). pack/.tmp-<pid>-pack-<hash>.promisor was likewise added after being seen in a real run, not from the first strace. objects/schedule.lock
# was NOT observed (strace of daily, hourly and weekly maintenance runs, twice each: no schedule lock is opened), so it is still refused.
LDC_SB_OD_TX='[A-Za-z0-9]{6}'
LDC_SB_OD_HASH='([0-9a-f]{40}|[0-9a-f]{64})'
LDC_SB_OD_DIRS='pack|info|info/commit-graphs|pack/multi-pack-index\.d|[0-9a-f]{2}'
LDC_SB_OD_FILES="[0-9a-f]{2}/([0-9a-f]{38}|[0-9a-f]{62}|tmp_obj_$LDC_SB_OD_TX)"
LDC_SB_OD_FILES+="|tmp_obj_$LDC_SB_OD_TX|bulk_fsync_$LDC_SB_OD_TX|bitmap-ref-tips_$LDC_SB_OD_TX"
LDC_SB_OD_FILES+="|info/(alternates|packs|commit-graph)(\\.lock)?|info/packs_$LDC_SB_OD_TX"
LDC_SB_OD_FILES+="|info/commit-graphs/(commit-graph-chain(\\.lock)?|graph-$LDC_SB_OD_HASH\\.graph|tmp_graph_$LDC_SB_OD_TX)"
LDC_SB_OD_FILES+="|pack/((pack|loose)-$LDC_SB_OD_HASH\\.(pack|idx|rev|bitmap|keep|promisor|mtimes)|tmp_(pack|idx|rev|bitmap|mtimes)_$LDC_SB_OD_TX"
LDC_SB_OD_FILES+="|\\.tmp-[0-9]+-pack-$LDC_SB_OD_HASH\\.(pack|idx|rev|bitmap|mtimes|promisor)|multi-pack-index(\\.lock)?|multi-pack-index-$LDC_SB_OD_HASH\\.(bitmap|rev))"
LDC_SB_OD_FILES+="|pack/multi-pack-index\\.d/(multi-pack-index-chain(\\.lock)?|multi-pack-index-$LDC_SB_OD_HASH\\.(midx|bitmap|rev)|tmp_midx_$LDC_SB_OD_TX)"
LDC_SB_OD_QUAR="(tmp_objdir-[a-z-]+-$LDC_SB_OD_TX|incoming-$LDC_SB_OD_TX)"
# top-level only: a lock the maintenance command holds, the compat-hash loose-object index
LDC_SB_OD_RE="^(d($LDC_SB_OD_DIRS|$LDC_SB_OD_QUAR(/($LDC_SB_OD_DIRS))?)|f($LDC_SB_OD_FILES|$LDC_SB_OD_QUAR/($LDC_SB_OD_FILES)|maintenance\\.lock|loose-object-idx(\\.lock)?))\$"

# ldc_sb_objdir_check <dir>: the directory is shaped like a git object directory, holds only names git itself writes (LDC_SB_OD_RE, at every depth), and exposes
# no real home. Refused: a name other than objects, a symlink, any entry (at any depth) outside that set, a listing that fails (an unreadable directory, a
# missing find: fail closed, R2-3), an object dir equal to or an ancestor of a home directory of this uid, of C, or of the current staging dir (SB_CUR_S).
# CON-PENDING-V74-LDC-SANDBOX-HOME-BLIND review F1, PR 206 round 2.
ldc_sb_objdir_check() {
  local d=$1 h out rcs bad
  case "$d" in /*) : ;; *) ldc_sb_fail "object dir '$d' is not absolute"; return 1 ;; esac
  case "$d" in *$'\n'*|*//*|*/./*|*/../*|*/.|*/..) ldc_sb_fail "object dir '$d' is not normalised"; return 1 ;; esac
  [ "${d##*/}" = objects ] || { ldc_sb_fail "object dir '$d' is not named objects (an alternate must be a git object directory)"; return 1; }
  [ -d "$d" ] && [ ! -L "$d" ] || { ldc_sb_fail "object dir '$d' is not a real directory"; return 1; }
  while IFS= read -r h; do
    ldc_sb_covers "$d" "$h" && { ldc_sb_fail "object dir '$d' is, or contains, a home directory of this user: refused"; return 1; }
  done < <(ldc_sb_home_dirs)
  ldc_sb_covers "$d" "$SB_C" && { ldc_sb_fail "object dir '$d' is, or contains, the candidate clone: refused"; return 1; }
  if [ -n "$SB_CUR_S" ]; then ldc_sb_covers "$d" "$SB_CUR_S" && { ldc_sb_fail "object dir '$d' is, or contains, the staging dir: refused"; return 1; }; fi
  # one listing of the whole tree: find | tr (a newline in a name becomes \001, so it can match nothing) | grep -zv (drops every record in the allowed set, so only
  # offenders are left) | tr. The exit status of every stage is read: a failing find (unreadable directory, no find) or a failing grep refuses.
  # A concurrent git gc can remove a directory between find's readdir and its descent (measured: 1 of 234 samples), which makes find fail once; the listing is
  # therefore tried up to 3 times and refused when no attempt completes (fail closed: a persistent failure, e.g. an unreadable directory, refuses as before).
  local attempt
  for attempt in 1 2 3; do
    out=$(PATH=$LDC_SB_PATH find "$d" -mindepth 1 -printf '%y%P\0' 2>/dev/null | PATH=$LDC_SB_PATH tr '\n' '\001' | PATH=$LDC_SB_PATH grep -zvE -- "$LDC_SB_OD_RE" | PATH=$LDC_SB_PATH tr '\0' '\n'
          printf '\n#RC=%s' "${PIPESTATUS[*]}")
    rcs=${out##*$'\n#RC='}; bad=${out%$'\n#RC='*}
    case "$rcs" in "0 0 0 0"|"0 0 1 0") break ;; esac
  done
  case "$rcs" in
    "0 0 0 0"|"0 0 1 0") : ;;
    *) ldc_sb_fail "object dir '$d' could not be listed completely after 3 attempts (stage status '$rcs'): refused"; return 1 ;;
  esac
  if [ -n "$bad" ]; then
    bad=$(printf '%s' "$bad" | head -n 3 | tr '\001\n' '?,')
    ldc_sb_fail "object dir '$d' holds entries that git does not write there (first: ${bad:0:200}): refused"; return 1
  fi
  return 0
}

# ldc_sb_objdirs_recheck: re-run the shape check and the resolved-path equality on every recorded object dir. Called by ldc_sb_build_gitdir and again by
# ldc_sb_launch just before every launch (review F1: a directory swapped for a symlink or for other content between init and launch is caught here).
# Remaining race, stated honestly: a swap that happens after this re-check and before bwrap's own bind is NOT detected; closing it needs bwrap to bind a
# descriptor, which it cannot. Measured (round 2): 38.6 to 44.2 ms from the end of this function to the first instruction of the sandboxed child (an upper bound
# of the window, 8 runs, host load about 46; see docs/scripts/ldc_sandbox.md). The caller owns the candidate clone (the judge builds it privately), so an attacker
# would need write access to it, or to an alternate it points at.
ldc_sb_objdirs_recheck() {
  local i o r
  for ((i = 0; i < ${#SB_OBJDIRS[@]}; i++)); do
    o=${SB_OBJDIRS[i]}
    ldc_sb_objdir_check "$o" || return 1
    if [ "$i" -gt 0 ]; then
      r=$(cd "$o" 2>/dev/null && pwd -P) || { ldc_sb_fail "object dir '$o' is unreadable"; return 1; }
      [ "$r" = "$o" ] || { ldc_sb_fail "object dir '$o' now resolves to '$r': refused"; return 1; }
    fi
  done
  return 0
}

# ldc_sb_build_gitdir <C> <G>: the purpose-built git dir mounted over C/.git. G holds a detached HEAD at C's actual HEAD, a minimal config (no
# remotes, no credential helpers, no includes), a read-only copy of C's index, an empty objects/ mount point, NO refs, NO packed-refs, NO logs,
# NO replace refs, NO grafts. C's own object dir and its alternates chain are bound read-only at their own paths.
ldc_sb_build_gitdir() {
  local c=$1 g=$2 head fmt a seen="" od
  [ -d "$c/.git" ] && [ ! -L "$c/.git" ] || { ldc_sb_fail "the candidate clone has no .git directory"; return 1; }
  head=$(git --no-replace-objects --git-dir="$c/.git" rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null) || { ldc_sb_fail "cannot read the candidate clone HEAD"; return 1; }
  fmt=$(git --no-replace-objects --git-dir="$c/.git" rev-parse --show-object-format 2>/dev/null) || fmt=sha1
  mkdir -p "$g/objects" "$g/refs" || { ldc_sb_fail "cannot create the sandbox git dir"; return 1; }
  printf '%s\n' "$head" > "$g/HEAD"
  { printf '[core]\n\trepositoryformatversion = %s\n\tbare = false\n' "$([ "$fmt" = sha256 ] && echo 1 || echo 0)"
    if [ "$fmt" = sha256 ]; then printf '[extensions]\n\tobjectformat = sha256\n'; fi; } > "$g/config"
  if [ -f "$c/.git/index" ]; then cp "$c/.git/index" "$g/index" || { ldc_sb_fail "cannot copy the index"; return 1; }; fi
  SB_OBJDIRS=("$c/.git/objects")
  while IFS= read -r a; do
    case ",$seen," in *",$a,"*) ldc_sb_fail "alternates cycle at $a"; return 1 ;; esac
    seen="$seen,$a"; SB_OBJDIRS+=("$a")
  done < <(ldc_sb_alternates "$(cd "$c/.git/objects" 2>/dev/null && pwd -P)" 0) || { ldc_sb_fail "alternates chain refused"; return 1; }
  [ "${#SB_OBJDIRS[@]}" -gt 0 ] || { ldc_sb_fail "no object directory"; return 1; }
  # grafts ARE honoured by git (measured): a repository that has one is refused. Replace refs stay in C; G has none and every git call is --no-replace-objects.
  for od in "${SB_OBJDIRS[@]}"; do
    [ ! -e "${od%/objects}/info/grafts" ] || { ldc_sb_fail "an info/grafts file exists next to $od; refused"; return 1; }
  done
  ldc_sb_objdirs_recheck || return 1
  return 0
}

ldc_sb_init() { # ldc_sb_init <C> <L> <G>
  SB_C=$1 SB_L=$2 SB_G=$3
  ldc_sb_tools || return 1
  ldc_sb_limits || return 1
  ldc_sb_build_gitdir "$SB_C" "$SB_G" || return 1
  SB_BIND_SOURCES=("$SB_C" "$SB_G" "${SB_OBJDIRS[@]}")
  printf '%s\n' "$LDC_SB_SCOPE_SH" > "$SB_L/.scope.sh" || { ldc_sb_fail "cannot write the scope wrapper"; return 1; }
  return 0
}

ldc_sb_release() { if [ -n "$SB_JFILE" ]; then rm -f -- "$SB_JFILE"; fi; SB_JFILE=""; }

# ldc_sb_bwrap_args <S>: fills SB_BW with the bubblewrap arguments (everything after the executable)
ldc_sb_bwrap_args() {
  local s=$1 d o
  SB_CUR_S=$s
  SB_BW=(--unshare-all --die-with-parent --new-session --json-status-fd 3)
  for d in bin lib lib64 sbin; do
    if [ -L "/$d" ]; then SB_BW+=(--symlink "$(readlink "/$d")" "/$d"); elif [ -d "/$d" ]; then SB_BW+=(--ro-bind "/$d" "/$d"); fi
  done
  SB_BW+=(--ro-bind /usr /usr --ro-bind /etc /etc --dev /dev --proc /proc
          --size "$SB_TMP_BYTES" --tmpfs /tmp --size "$SB_HOME_BYTES" --tmpfs /home --dir /home/sandbox
          --ro-bind "$SB_C" "$SB_C" --ro-bind "$SB_G" "$SB_C/.git")
  for o in "${SB_OBJDIRS[@]}"; do SB_BW+=(--ro-bind "$o" "$o"); done
  SB_BW+=(--ro-bind "$s" "$s"
          --clearenv --setenv PATH "$LDC_SB_PATH" --setenv HOME /home/sandbox --setenv TMPDIR /tmp --setenv LC_ALL C
          --setenv GIT_OPTIONAL_LOCKS 0 --setenv GIT_CONFIG_GLOBAL /dev/null --setenv GIT_CONFIG_NOSYSTEM 1 --setenv GIT_TERMINAL_PROMPT 0
          --setenv GIT_NO_REPLACE_OBJECTS 1 --setenv GIT_DIR "$SB_C/.git" --setenv GIT_WORK_TREE "$SB_C"
          --setenv GIT_CONFIG_COUNT 5
          --setenv GIT_CONFIG_KEY_0 safe.bareRepository --setenv GIT_CONFIG_VALUE_0 explicit
          --setenv GIT_CONFIG_KEY_1 core.hooksPath --setenv GIT_CONFIG_VALUE_1 /dev/null
          --setenv GIT_CONFIG_KEY_2 core.fsmonitor --setenv GIT_CONFIG_VALUE_2 false
          --setenv GIT_CONFIG_KEY_3 protocol.allow --setenv GIT_CONFIG_VALUE_3 never
          --setenv GIT_CONFIG_KEY_4 core.attributesFile --setenv GIT_CONFIG_VALUE_4 /dev/null
          --chdir /)
}

# ldc_sb_launch <side> <status> <timeout> <inner argv...>: scope -> wrapper -> timeout -> fd wrapper -> bwrap <SB_BW> <inner argv>; output of the chain on fd 1
ldc_sb_launch() {
  local side=$1 status=$2 to=$3; shift 3
  ldc_sb_objdirs_recheck || { echo "ldc sandbox: launch refused: $SB_WHY"; return 98; }
  local -a chain=(timeout -s KILL "$to" "$SB_PY" -I -S -c "$LDC_SB_FD_PY" "$SB_BWRAP" "${SB_BW[@]}" "$@")
  local -a lim
  case "$SB_SCOPE_MODE" in
    scope)
      env -i PATH="$LDC_SB_PATH" XDG_RUNTIME_DIR="/run/user/$SB_UID" systemd-run --user --scope --quiet \
        -p MemoryMax="$SB_MEM" -p MemorySwapMax=0 -p TasksMax="$SB_TASKS" -p OOMPolicy=continue \
        -- bash "$SB_L/.scope.sh" "$side" "$status" "${chain[@]//\$/\$\$}" 2>&1 ;;
    prlimit)
      lim=(prlimit --as="$((SB_MEM * 4))" --nproc="$((SB_TASKS + $(PATH=$LDC_SB_PATH ps -u "$SB_UID" -L -o lwp= | wc -l)))")
      env -i PATH="$LDC_SB_PATH" "${lim[@]}" -- bash "$SB_L/.scope.sh" "$side" "$status" "${chain[@]}" 2>&1 ;;
    *) return 99 ;;
  esac
}

ldc_sb_side() { # ldc_sb_side <file> <key>: value of key= in the scope's side file
  sed -n "s/^$2=//p" "$1" 2>/dev/null | head -1
}

# ldc_sb_run <S> <script rel path> <log> <timeout> <cap> <args...>
ldc_sb_run() {
  local s=$1 script=$2 log=$3 to=$4 cap=$5; shift 5
  local side status cnt rc oom pm
  SB_SEQ=$((SB_SEQ + 1))
  side="$log.side"; status="$log.status"; cnt="$log.count"
  : > "$side"; : > "$status"
  SB_RC=0 SB_CAPPED=0 SB_LOGBYTES=0 SB_LOGSHA="" SB_RESLIMIT=0 SB_NEVER_STARTED=0
  ldc_sb_bwrap_args "$s"
  ldc_sb_launch "$side" "$status" "$to" /usr/bin/bash "$s/$script" --root "$SB_C" "$@" 2>&1 | "$SB_PY" -I -S -c "$LDC_SB_DRAIN_PY" "$cap" "$log" "$cnt"
  rc=${PIPESTATUS[0]}
  SB_RC=$rc
  SB_LOGBYTES=$(cat "$cnt" 2>/dev/null || echo 0)
  SB_LOGSHA=$(PATH=$LDC_SB_PATH sha256sum "$log" 2>/dev/null | cut -d' ' -f1)
  if [ "$SB_LOGBYTES" -gt "$cap" ] 2>/dev/null; then SB_CAPPED=1; fi
  oom=$(ldc_sb_side "$side" oom_kill); pm=$(ldc_sb_side "$side" pids_max_events)
  case "$oom" in ''|0|unknown) : ;; *) SB_RESLIMIT=1 ;; esac
  case "$pm" in ''|0|unknown) : ;; *) SB_RESLIMIT=1 ;; esac
  # the child never started (a bwrap setup failure returns 1 like a check failure, and bwrap has already printed "child-pid" by then):
  # no child-pid at all, or an exit status 1 with no "exit-code" line (bwrap prints that line only when the child ran to its end; measured, bwrap 0.11.1)
  if ! grep -q '"child-pid"' "$status" 2>/dev/null; then SB_NEVER_STARTED=1; return 2; fi
  if [ "$rc" -eq 1 ] && ! grep -q '"exit-code"' "$status" 2>/dev/null; then SB_NEVER_STARTED=1; return 2; fi
  return 0
}

# ldc_sb_probe <S0 dir> <work dir>: run the property probe through the real chain; scope first, prlimit second; return 1 (BLIND) when neither proves every property
# host-limit: constant fixed wait of the in-sandbox connect attempt; the isolated connect is refused at once, this only bounds a broken sandbox
SB_PROBE_CONNECT_S=2
# host-limit: constant fixed lifetime of the host-side listener, long enough that a connect from a broken sandbox is accepted and seen
SB_PROBE_ACCEPT_S=30
ldc_sb_probe() {
  local s0=$1 w=$2 mode out port pf lpid rc
  SB_WHYS=""
  SB_PROBE_S=$s0
  ldc_sb_home_expect "$s0" > "$w/home_expect.txt" || { SB_WHY="cannot compute the expected /home layout: ${SB_WHY:-unknown}"; SB_WHYS=$SB_WHY; SB_SCOPE_MODE=""; return 1; }
  SB_HOME_ANC=$(sed -n 's/^A|//p' "$w/home_expect.txt")
  for mode in scope prlimit; do
    SB_SCOPE_MODE=$mode
    if [ "$mode" = scope ] && ! PATH=$LDC_SB_PATH command -v systemd-run >/dev/null 2>&1; then continue; fi
    if [ "$mode" = prlimit ] && ! PATH=$LDC_SB_PATH command -v prlimit >/dev/null 2>&1; then continue; fi
    if [ "$mode" = prlimit ] && ! [[ "$LDC_SB_PRLIMIT_DECISION" =~ ^OPDEC-[0-9]{4}-[0-9]{2}-[0-9]{2}-[A-Za-z0-9._-]+$ ]]; then
      SB_WHYS="${SB_WHYS}${SB_WHYS:+; }[prlimit] not permitted: its memory bound is per process, not in total, and no recorded operator decision (an id of the form OPDEC-YYYY-MM-DD-name) allows it (fallback mode refused, the judge is BLIND)"
      continue
    fi
    pf="$w/probe_port"; : > "$pf"; rm -f -- "$w/probe_conn"
    "$SB_PY" -I -S -c 'import socket,sys
s=socket.socket(); s.bind(("127.0.0.1",0)); s.listen(1); s.settimeout(float(sys.argv[3]))
open(sys.argv[1],"w").write(str(s.getsockname()[1]))
try:
    c,_=s.accept(); open(sys.argv[2],"w").write("conn")
except Exception:
    pass' "$pf" "$w/probe_conn" "$SB_PROBE_ACCEPT_S" </dev/null >/dev/null 2>&1 &
    lpid=$!
    # host-limit: constant bounded wait of at most 2 s for the local listener to publish its port; expiry is refused below, never read as isolation
    for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do [ -s "$pf" ] && break; sleep 0.1; done
    port=$(cat "$pf")
    case "$port" in
      ''|*[!0-9]*)
        kill "$lpid" 2>/dev/null; wait "$lpid" 2>/dev/null
        SB_WHYS="${SB_WHYS}${SB_WHYS:+; }[$mode] the host-side probe listener published no usable port ('$port'): the network-isolation probe cannot run, so nothing is proven"
        continue ;;
    esac
    ldc_sb_bwrap_args "$s0"
    out="$w/probe.$mode.out"
    printf '%s\n' "$LDC_SB_PROBE_SH" > "$s0/probe.sh"
    ldc_sb_launch "$w/probe.$mode.side" "$w/probe.$mode.status" 60 /usr/bin/bash "$s0/probe.sh" "$SB_C" "$s0" "$port" "$SB_PROBE_CONNECT_S" "$SB_HOME_ANC" > "$out" 2>&1
    rc=$?
    kill "$lpid" 2>/dev/null; wait "$lpid" 2>/dev/null
    if ldc_sb_probe_check "$out" "$w/probe.$mode.side" "$w/probe_conn" "$rc"; then SB_WHY=""; return 0; fi
    SB_WHYS="${SB_WHYS}${SB_WHYS:+; }[$mode] $SB_WHY"
  done
  SB_WHY=${SB_WHYS:-"no bounded-run mechanism available"}
  SB_SCOPE_MODE=""
  return 1
}

# ldc_sb_home_expect <S>: the layout /home must have inside the sandbox, printed as lines. bwrap creates the parent directories of every bind
# destination under /home inside the tmpfs /home (measured, bwrap 0.11.1), so when C, an object dir or S lives under /home the strict
# ancestors of those paths exist as EMPTY stubs that lead to the bound paths and hold nothing else.
#   A|<dir>          a strict ancestor stub (never /home itself)
#   E|<dir>|<name>   the one entry <dir> may hold: the next component toward a bound path, or sandbox in /home
# A path that is not absolute, is not normalised, or has a name with a newline is refused (fail closed, SB_WHY set).
ldc_sb_home_expect() {
  local s=$1 p d comp q parts i stop
  local -a bound=("$SB_C" "$SB_C/.git" "${SB_OBJDIRS[@]}" "$s")
  local -A edges=() anc=()
  edges["/home|sandbox"]=1
  for p in "${bound[@]}"; do
    case "$p" in /home/*) : ;; *) continue ;; esac
    case "$p" in /home/sandbox|/home/sandbox/*) ldc_sb_fail "a bound path is under /home/sandbox: '$p'"; return 1 ;; esac
    case "$p" in *$'\n'*|*//*|*/./*|*/../*|*/.|*/..) ldc_sb_fail "a bound path is not normalised: '$p'"; return 1 ;; esac
    p=${p%/}
    IFS=/ read -r -a parts <<< "${p#/}"
    d=/home; stop=0
    for ((i = 1; i < ${#parts[@]}; i++)); do
      # d is a strict ancestor of p. Inside a bound path (or at one) the content is real and not a stub.
      for q in "${bound[@]}"; do
        if [ "$d" = "${q%/}" ] || case "$d" in "${q%/}"/*) true ;; *) false ;; esac; then stop=1; fi
      done
      [ "$stop" -eq 0 ] || break
      comp=${parts[i]}
      edges["$d|$comp"]=1
      [ "$d" = /home ] || anc["$d"]=1
      d=$d/$comp
    done
  done
  for d in "${!anc[@]}"; do printf 'A|%s\n' "$d"; done | LC_ALL=C sort
  for d in "${!edges[@]}"; do printf 'E|%s\n' "$d"; done | LC_ALL=C sort
}

# ldc_sb_home_check <probe output> <S>: /home is a tmpfs holding only sandbox and the ancestor stubs of the bound paths; every stub is a tmpfs
# directory that holds nothing but the next component toward a bound path. Anything else is host content and the probe fails.
ldc_sb_home_check() {
  local out=$1 s=$2 v exp act t
  v=$(ldc_sb_pv "$out" home)
  case "$v" in "tmpfs ["*) : ;; *) ldc_sb_fail "/home inside the sandbox is '$v', not a tmpfs"; return 1 ;; esac
  ldc_sb_home_expect "$s" > /dev/null || return 1   # not in a command substitution: SB_WHY must survive
  exp=$(ldc_sb_home_expect "$s")
  v=$(ldc_sb_pv "$out" sbx)
  [ "$v" = "tmpfs []" ] || { ldc_sb_fail "/home/sandbox inside the sandbox is '$v', not an empty tmpfs directory"; return 1; }
  # expected entries, as dir|name
  act=$(sed -n 's/^hwe=//p' "$out" | LC_ALL=C sort)
  [ "$act" = "$(printf '%s\n' "$exp" | sed -n 's/^E|//p' | LC_ALL=C sort)" ] || { ldc_sb_fail "/home inside the sandbox holds '$(printf '%s' "$act" | tr '\n' ' ')', not only sandbox and the empty ancestor stubs of the bound paths"; return 1; }
  act=$(sed -n 's/^hwt=//p' "$out" | LC_ALL=C sort)
  t=$(printf '%s\n' "$exp" | sed -n 's/^A|\(.*\)$/\1|tmpfs/p' | LC_ALL=C sort)
  [ "$act" = "$t" ] || { ldc_sb_fail "the ancestor stubs of the bound paths inside the sandbox are '$(printf '%s' "$act" | tr '\n' ' ')', not tmpfs directories"; return 1; }
  return 0
}

ldc_sb_pv() { sed -n "s/^$2=//p" "$1" | head -1; }
ldc_sb_probe_check() { # ldc_sb_probe_check <probe output> <side file> <conn file> <rc>
  local out=$1 side=$2 conn=$3 rc=$4 v exp pj tb
  [ "$rc" -eq 0 ] || { ldc_sb_fail "the property probe did not run (status $rc): $(head -c 300 "$out" | tr '\n' ' ')"; return 1; }
  v=$(ldc_sb_pv "$out" nnp); [ "$v" = 1 ] || { ldc_sb_fail "NoNewPrivs is '$v', not 1"; return 1; }
  v=$(ldc_sb_pv "$out" fds); v=$(printf '%s' "$v" | tr -s ' '); v=${v# }
  case "$v" in "0 1 2"|"0 1 2 255") : ;; *) ldc_sb_fail "file descriptors inside the sandbox are '$v', not 0 1 2"; return 1 ;; esac
  v=$(ldc_sb_pv "$out" uidmap)
  [ -n "$v" ] || { ldc_sb_fail "no uid map"; return 1; }
  if printf '%s' "$v" | grep -Eq '^ ?0 0 4294967295;'; then ldc_sb_fail "the uid map is the identity map: no user namespace"; return 1; fi
  v=$(ldc_sb_pv "$out" net); [ "$v" = ",lo" ] || { ldc_sb_fail "network interfaces inside the sandbox are '$v', not only lo"; return 1; }
  v=$(ldc_sb_pv "$out" conn); [ "$v" = refused ] || { ldc_sb_fail "a connection to a host-side listener is '$v', not refused"; return 1; }
  [ ! -s "$conn" ] || { ldc_sb_fail "the host-side listener saw a connection"; return 1; }
  v=$(ldc_sb_pv "$out" pids)
  for pj in "$$" "$BASHPID" "$PPID"; do
    if printf ' %s ' "$v" | grep -q -- " $pj "; then ldc_sb_fail "a pid of the judge is visible inside the sandbox"; return 1; fi
  done
  printf ' %s ' "$v" | grep -q -- ' 1 ' || { ldc_sb_fail "pid 1 is not visible: the pid namespace is not private"; return 1; }
  [ "$(grep -c '^write=no' "$out")" -eq 3 ] || { ldc_sb_fail "a write to C, to the staging directory or to C/.git succeeded inside the sandbox"; return 1; }
  exp=$(PATH=$LDC_SB_PATH sha256sum "$SB_G/config" | cut -d' ' -f1)
  v=$(ldc_sb_pv "$out" gcfg); [ "$v" = "$exp" ] || { ldc_sb_fail "C/.git/config inside the sandbox is not the purpose-built one"; return 1; }
  ldc_sb_home_check "$out" "$SB_PROBE_S" || return 1
  v=$(ldc_sb_pv "$out" tmp); v=${v%% home=*}
  # shellcheck disable=SC2086 # two numbers: blocks and block size
  set -- $v
  tb=$(( ${1:-0} * ${2:-0} ))
  [ $((tb - SB_TMP_BYTES)) -ge -4096 ] && [ $((tb - SB_TMP_BYTES)) -le 4096 ] || { ldc_sb_fail "the /tmp size bound inside is $tb, not $SB_TMP_BYTES"; return 1; }
  v=$(ldc_sb_pv "$out" cwd); [ "$v" = / ] || { ldc_sb_fail "the working directory inside is '$v'"; return 1; }
  v=$(ldc_sb_pv "$out" envn); [ "$v" -le 32 ] 2>/dev/null || { ldc_sb_fail "unexpected environment size inside the sandbox ($v)"; return 1; }
  # the bounded scope, read host-side from the chain's own cgroup (cgroup files do not exist inside the sandbox)
  if [ "$SB_SCOPE_MODE" = scope ]; then
    v=$(ldc_sb_side "$side" memory.max); [ "$v" = "$SB_MEM" ] || { ldc_sb_fail "memory.max reads '$v', not $SB_MEM"; return 1; }
    v=$(ldc_sb_side "$side" memory.swap.max); [ "$v" = 0 ] || { ldc_sb_fail "memory.swap.max reads '$v', not 0"; return 1; }
    v=$(ldc_sb_side "$side" pids.max); [ "$v" = "$SB_TASKS" ] || { ldc_sb_fail "pids.max reads '$v', not $SB_TASKS"; return 1; }
  fi
  return 0
}
