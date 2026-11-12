# shellcheck shell=bash disable=SC2034   # sourced; the variables are read by the suites that source it
# tests/release/env_allow.sh — sourced by the release suites (round 7): the names a child of a release script may
# have in its environment, as the test's own copy of the specification (never read from the library under test,
# so a mutant that widens the library's list is seen). ENV_ALLOW holds the allow-list of rc_env_clean (paths,
# sockets, locale; LC_* by prefix), the names rc_git_env and the scripts set themselves (LC_ALL, GIT_TRACE_REDACT,
# GIT_TERMINAL_PROMPT, GIT_TRACE2*, TAG for awk), and the three names bash adds to every child it starts (PWD, SHLVL,
# _; OLDPWD after a cd). A suite adds the names of its own RELEASE_ENV_KEEP.
ENV_ALLOW="PATH HOME USER LOGNAME SHELL PWD LANG LANGUAGE LC_ALL TZ TMPDIR TERM XDG_CONFIG_HOME XDG_CACHE_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS SSH_AUTH_SOCK GIT_SSH GIT_SSH_COMMAND GIT_SSH_VARIANT GIT_ASKPASS SSH_ASKPASS GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_NOSYSTEM GNUPGHOME GH_CONFIG_DIR GH_HOST GLAB_CONFIG_DIR GITLAB_HOST GIT_TRACE_REDACT GIT_TERMINAL_PROMPT GIT_TRACE2 GIT_TRACE2_EVENT GIT_TRACE2_PERF TAG SHLVL _ OLDPWD"
# the dirty caller environment of the L1/L2 cases: entries whose names are not shell identifiers (bash cannot
# un-export them), a plain variable, and an inherited allexport; the values are markers
ENV_DIRTY=('BAD-NAME=ZZNONID7' 'A.TOKEN=ZZDOT7' 'npm_config_//h.invalid/:_authToken=ZZNPM7' 'ZZPLAIN7=ZZPLAINV7')
ENV_MARKERS="ZZNONID7 ZZDOT7 ZZNPM7 ZZPLAINV7"
# hup_ignored: status 0 when SIGHUP is ignored in this process (for example under nohup). Bash cannot trap a
# signal that was ignored when it started, so a HUP case would test the caller's signal state, not the script:
# such a case is SKIPPED with this reason (round 7, L4).
hup_ignored() { local m; m="$(awk '/^SigIgn:/{print $2}' "/proc/$$/status" 2>/dev/null)"; [ -n "$m" ] && (( (16#$m) & 1 )); }
# hup_control: the control needles of hup_ignored. "ok": an ignored SIGHUP is seen in a child that ignores it, and a
# child that does not ignore it reads clean; "ok-positive-only": this process ignores SIGHUP itself, so no child can
# be made to not ignore it (a signal ignored at start cannot be reset) and only the positive needle ran;
# "blind-positive" / "blind-negative": the detector is broken.
hup_control() {
  local f="${BASH_SOURCE[0]}"
  bash -c 'trap "" HUP; exec bash -c ". \"\$1\"; hup_ignored" _ "$1"' _ "$f" || { echo blind-positive; return; }
  if hup_ignored; then echo ok-positive-only; return; fi
  bash -c '. "$1"; hup_ignored' _ "$f" && { echo blind-negative; return; }
  echo ok
}
