#!/usr/bin/env bash
# scripts/release/redact_cut.sh — the output controls of the release scripts for text that comes from an
# external command or from the caller (CON-234 class, §11.4.10; round 5 structural redesign, threat model:
# docs/qa/con227_234_2026_11_11/round5/threat_model.md).
#
# Sourced, never executed (round 6: `. "$(cd "$_rc_d" && pwd)/redact_cut.sh"`, the directory taken with a
# parameter expansion so no external command runs before rc_env_lockdown). Seven public functions, the four
# below, rc_env_lockdown and rc_url_has_userinfo (round 6, K3 and K1) and rc_env_clean (round 7, L1 and L2:
# the script re-executes itself with an empty environment and rebuilds it from an allow-list, so every child
# gets an environment built positively); each has its own comment above it. Channel census:
# docs/qa/con227_234_2026_11_11/round6/threat_model.md, round7/threat_model.md and tests/release/channels.tsv.
#
#   rc_err_class            stdin -> stdout. The PRIMARY control for network commands (git fetch, git push,
#                           curl): their stderr is never printed; this function turns it into ONE word of a
#                           closed set (no-message, url-invalid, tls-error, auth-failed, ref-error,
#                           repository-not-found, rejected-non-fast-forward, remote-rejected, rejected,
#                           network-unreachable, unknown). The awk program prints string literals only, so
#                           no byte of the input can reach the output, whatever the input holds. The word is
#                           a hint chosen by fixed phrases; a password that happens to hold such a phrase
#                           can make it wrong, never make it leak. ("timeout" is the eleventh word; the
#                           callers derive it from the exit status of timeout(1), not from text.)
#   rc_safe_url URL         prints "scheme://host[:port]" when URL starts with exactly that shape
#                           (scheme http, https, ssh or git; host of [A-Za-z0-9.-] or an IPv6 literal; no
#                           userinfo), else the literal "<url not shown>". Never prints a path or a query.
#   rc_git_env              unsets every GIT_TRACE* variable and GIT_CURL_VERBOSE of the caller, then
#                           exports GIT_TRACE_REDACT=1, GIT_TERMINAL_PROMPT=0 and GIT_TRACE2=0,
#                           GIT_TRACE2_EVENT=0, GIT_TRACE2_PERF=0 (git writes no trace anywhere, never
#                           prompts on a terminal, and redacts if a trace is turned on by a config file).
#   rc_redact_cut N [mark]  stdin -> stdout. DEFENCE IN DEPTH for text that is printed: the stderr of LOCAL
#                           commands flushed at exit (git show, sqlite3, jq), and the publisher's own
#                           message lines. Every line is redacted (rules below), THEN at most N bytes of the
#                           redacted text are printed. With "mark", a cut output ends with the line
#                           "(truncated: K more bytes not shown)". N must be a decimal number.
#
# rc_redact_cut rules, applied to each line in this order; every rule scans the WHOLE line (round 5, J2:
# there is no scan window, so a replacement can never move unscanned bytes into the printed region). A line
# longer than 16384 bytes is not printed at all: it is replaced by "(a line of K bytes is not shown: longer
# than 16384 bytes)". The URL rules run before the header rule (round 5, J1: the header rule drops the rest of
# the line, and it must never remove the "@" that the URL rules use to find the end of a userinfo):
#   R3 URL userinfo: from the FIRST "://" of the line to the LAST "@" of the line -> "://<redacted>@"
#      (over-redaction of a later path "@" or of a second URL's host is accepted: detail lost, never a secret);
#   R4 scheme-less userinfo: a word (no "://", delimited by blanks, quotes, <, >, parentheses) that holds a
#      ":" before its last "@" -> "<redacted>@host...";
#   R1 header: a field name ending in authorization, token, secret, password, passwd, api-key, apikey,
#      api_key, cookie or credential, followed by ":" -> everything after the ":" is <redacted>;
#   R2 "Bearer" + blanks or TABs + a word -> "Bearer <redacted>";
#   R5 parameters: NAME=VALUE where NAME ends in token, secret, password, passwd, pwd, pass, key, sig,
#      signature, auth, credential, session or jwt (any case) -> NAME=<redacted>; VALUE ends at & # ;
#      blank, quote, < or >;
#      round 6 (N1): blanks around "=" ("PASSWORD = x"), the percent-encoded "NAME%3Dvalue", and the JSON pair
#      "NAME" : "value" are covered too. These shapes are reachable only through the defence-in-depth paths:
#      the stderr of network commands is never printed at all (rc_err_class), so it never reaches this helper;
#   R6 token shapes: gh[pousr]_..., github_pat_..., glpat-... (20+ characters) -> <redacted>.
# The helper sets LC_ALL=C itself (bytes, whatever the caller's locale) and drops NUL bytes. Honest limits of
# rc_redact_cut (they matter only for the defence-in-depth paths): a parameter VALUE holding a raw blank or
# one of the end characters above prints its tail after that character; a scheme-less userinfo holding a raw
# blank is split into words; a credential split over two lines is not seen; a secret printed in none of the
# shapes above (a bare word) is not recognised.
rc_err_class() {
  LC_ALL=C tr -d '\000' | LC_ALL=C awk '
    { t = t " " tolower($0) }
    END {
      if (t ~ /^[ \t\r]*$/) { print "no-message"; exit }
      if (t ~ /url rejected|malformed|port number|unsupported protocol|bad\/illegal format|url using bad/) { print "url-invalid"; exit }
      if (t ~ /ssl|certificate|tls/) { print "tls-error"; exit }
      if (t ~ /authentication failed|could not read username|could not read password|permission denied|invalid username or password|access denied|returned error: 40[13]|terminal prompts disabled|unauthorized|forbidden/) { print "auth-failed"; exit }
      if (t ~ /find remote ref|invalid refspec|src refspec|does not match any|unknown revision/) { print "ref-error"; exit }
      if (t ~ /repository not found|does not appear to be a git repository|returned error: 404|not found|no such file or directory/) { print "repository-not-found"; exit }
      if (t ~ /non-fast-forward|fetch first|stale info/) { print "rejected-non-fast-forward"; exit }
      if (t ~ /remote rejected|hook declined|pre-receive|protected branch|denied/) { print "remote-rejected"; exit }
      if (t ~ /rejected/) { print "rejected"; exit }
      if (t ~ /resolve|connection refused|failed to connect|could not connect|timed out|unreachable|no route to host|connection reset|empty reply|transfer closed|recv failure|send failure|too slow|early eof|hung up/) { print "network-unreachable"; exit }
      print "unknown"
    }'
}

rc_safe_url() {
  local LC_ALL=C re='^(https?|ssh|git)://([A-Za-z0-9.-]+|\[[0-9A-Fa-f:.]+\])(:[0-9]{1,5})?(/|$)'
  if [[ ${1:-} =~ $re ]]; then printf '%s://%s%s' "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}"
  else printf '<url not shown>'; fi
}

rc_git_env() {
  local v
  for v in $(compgen -e); do case "$v" in GIT_TRACE*|GIT_CURL_VERBOSE) unset "$v" ;; esac; done
  export GIT_TRACE_REDACT=1 GIT_TERMINAL_PROMPT=0 GIT_TRACE2=0 GIT_TRACE2_EVENT=0 GIT_TRACE2_PERF=0
}

# rc_env_lockdown (round 6, K3): the environment every child process of the calling script receives is an
# allow-list. Every exported variable whose name is not on the list below is un-exported (export -n): the
# calling shell keeps its value (the publisher still reads the token variable it is told to read), but no
# child (timeout, git, git-remote-https, curl, gh, glab, jq, sqlite3, coreutils) receives it. A caller's
# M3W_GITEA_TOKEN, GH_TOKEN, GITLAB_TOKEN, any *_TOKEN, a proxy URL with a password, GIT_CONFIG_COUNT /
# GIT_CONFIG_KEY_n / GIT_CONFIG_VALUE_n / GIT_CONFIG_PARAMETERS (they can carry http.extraHeader), BASH_ENV
# and SHELLOPTS are therefore never passed on. The list holds names of paths, sockets and locale settings
# only, each named exactly (round 8, N1: the thirteen locale categories one by one, never the prefix LC_*: a
# prefix passed any caller variable named LC_<anything>, and ssh sends LC_* to the remote server), and each
# value must have the shape its name is meant to hold (_rc_env_shape_ok below); an allow-listed variable whose
# value does not is un-exported like any other. RELEASE_ENV_KEEP="NAME ..." adds names (meant for the tests, for the
# state files of their doubles; nothing can tell a test from a caller, so it is bounded instead, round 9, F7): a name
# that looks like a credential (TOK (also TOKEN, and the publisher's _rpg_tok), SECRET, PASS, PWD, KEY, CRED, AUTH,
# COOKIE, SESSION, JWT, PROXY, any case), a name of a channel git, ssh, curl, gh or glab reads (GIT_*, which holds
# GIT_CONFIG_PARAMETERS and GIT_CONFIG_COUNT/KEY_n/VALUE_n; SSH_*, CURL_*, GH_*, GLAB_*, GITLAB_*, LD_*, *_URL, *_URI),
# a name ssh sends to the remote server (round 10, R9-1 of the round-9 review: LANG*, LC_*, COLORTERM and NO_COLOR, the
# SendEnv line of the default ssh_config, as a class by name, and every SendEnv pattern of the ssh configuration
# _rc_env_sendenv reads at run time; when that configuration cannot be read as plain patterns, every name is refused),
# a name bash gives a meaning of its own (_rc_env_reserved), or a name that is not a plain identifier is refused there
# and stays un-exported (round 10, N2: the words of RELEASE_ENV_KEEP are never glob-expanded); the value of a name it adds gets the common checks of _rc_env_common_ok (no URL user
# information, no token shape, no control character, at most 4096 bytes), else it is un-exported too. So
# GIT_CONFIG_PARAMETERS is never passed on, also not through RELEASE_ENV_KEEP. gh and glab therefore use their own
# stored login (gh auth login, glab auth login), never a token variable of the caller.
# _rc_env_shape_ok NAME VALUE (round 8, N1): status 0 when VALUE has the shape the allow-listed NAME is meant to
# hold, else 1 (rc_env_lockdown then un-exports it). Every value (_rc_env_common_ok, round 9: also the values of the
# RELEASE_ENV_KEEP names): at most 4096 bytes, no control character (a newline included), no URL user information
# ("://" and a later "@"), no token shape (gh?_ with ? one of p o u s r, github_pat_, glpat-).
# Then by class: locale (LANG and the thirteen LC_ names; ssh sends LANG and LC_* off-host) a locale name of
# _rc_env_locale_ok (round 10, F8), up to 64 bytes; LANGUAGE a ":"-separated list of such names, up to 256; TZ, TERM, USER, LOGNAME, GIT_SSH_VARIANT,
# GIT_CONFIG_NOSYSTEM their own small character sets; GH_HOST and GITLAB_HOST a host name with an optional
# http(s):// and port and no user information; DBUS_SESSION_BUS_ADDRESS the D-Bus address characters;
# SSH_AUTH_SOCK an absolute path to an existing socket; the directory and file names an absolute path or empty;
# GIT_SSH, GIT_ASKPASS, SSH_ASKPASS an absolute path or a plain program name. PATH and GIT_SSH_COMMAND get the
# common checks only (a command line the caller chose; honest limit: a password written in it by the caller is not
# recognised). A bare word that is a secret cannot be told from a locale or path value: the protection against it
# is the exact list of names (no caller credential variable has one of these names). Builtins only.
_rc_env_common_ok() { # VALUE: status 0 when VALUE passes the checks every passed-on value gets (see above)
  local LC_ALL=C x="$1"
  [ "${#x}" -le 4096 ] || return 1
  case "$x" in *[[:cntrl:]]*) return 1 ;; *://*@*) return 1 ;; esac
  [[ ${x,,} =~ gh[pousr]_[a-z0-9]{20}|github_pat_[a-z0-9_]{20}|glpat-[a-z0-9_-]{20} ]] && return 1
  return 0
}
# _rc_env_locale_ok VALUE (round 10, F8 of the round-8 review and the R9-1 class): status 0 when VALUE is empty or a
# locale name: C or POSIX, or a language of 2 or 3 lower-case letters with an optional _TERRITORY (2 upper-case letters
# or 3 digits), then an optional .codeset (letters, digits, "-", up to 32) and @modifier (lower-case letters and digits,
# up to 32). ssh sends LANG and LC_* to the remote server, so a bare 40-hex token or "user:password@host" there would
# leave the host; both fail this grammar. Honest limit: a secret that happens to be a locale name ("ab_CD") is kept.
_rc_env_locale_ok() {
  local LC_ALL=C re='^((C|POSIX|[a-z]{2,3}(_([A-Z]{2}|[0-9]{3}))?)([.][A-Za-z0-9-]{1,32})?(@[a-z0-9]{1,32})?)?$'
  [[ $1 =~ $re ]]
}
_rc_env_shape_ok() {
  local LC_ALL=C n="$1" x="$2" re
  _rc_env_common_ok "$x" || return 1
  case "$n" in
    LANG|LC_ALL|LC_CTYPE|LC_COLLATE|LC_MESSAGES|LC_MONETARY|LC_NUMERIC|LC_TIME|LC_PAPER|LC_NAME|LC_ADDRESS|LC_TELEPHONE|LC_MEASUREMENT|LC_IDENTIFICATION)
      [ "${#x}" -le 64 ] && _rc_env_locale_ok "$x" ;;
    LANGUAGE) [ "${#x}" -le 256 ] || return 1   # round 10 (F8): a ":"-separated list, every element a locale name
      local rest="$x" e
      while [ -n "$rest" ]; do e="${rest%%:*}"; _rc_env_locale_ok "$e" || return 1
        case "$rest" in *:*) rest="${rest#*:}" ;; *) rest="" ;; esac; done ;;
    TZ) re='^:?[A-Za-z0-9/_.,:+<>-]{0,128}$'; [[ $x =~ $re ]] ;;
    TERM) [[ $x =~ ^[A-Za-z0-9._+-]{0,64}$ ]] ;;
    USER|LOGNAME) [[ $x =~ ^[A-Za-z0-9._@-]{0,64}$ ]] ;;
    GIT_SSH_VARIANT) [[ $x =~ ^(|auto|ssh|plink|putty|tortoiseplink|simple)$ ]] ;;
    GIT_CONFIG_NOSYSTEM) [[ $x =~ ^[A-Za-z0-9]{0,8}$ ]] ;;
    GH_HOST|GITLAB_HOST) [[ $x =~ ^((https?://)?[A-Za-z0-9.-]{1,253}(:[0-9]{1,5})?/?)?$ ]] ;;
    DBUS_SESSION_BUS_ADDRESS) re='^[A-Za-z0-9/_.,=:;%-]{0,512}$'; [[ $x =~ $re ]] ;;
    SSH_AUTH_SOCK) [ -z "$x" ] || { [[ $x == /* ]] && [ -S "$x" ]; } ;;
    HOME|PWD|SHELL|TMPDIR|XDG_CONFIG_HOME|XDG_CACHE_HOME|XDG_DATA_HOME|XDG_STATE_HOME|XDG_RUNTIME_DIR|GNUPGHOME|GH_CONFIG_DIR|GLAB_CONFIG_DIR|GIT_CONFIG_GLOBAL|GIT_CONFIG_SYSTEM)
      [ -z "$x" ] || [[ $x == /* ]] ;;
    GIT_SSH|GIT_ASKPASS|SSH_ASKPASS) [ -z "$x" ] || [[ $x == /* ]] || [[ $x =~ ^[A-Za-z0-9._+-]{1,64}$ ]] ;;
    PATH|GIT_SSH_COMMAND) return 0 ;;
    *) return 1 ;;   # a name of the list without a class here: never passed on (fail closed)
  esac
}
# _rc_env_sendenv (round 10, R9-1 of the round-9 review): sets _RC_SENDENV_PATS to the SendEnv patterns of every
# ssh configuration file ssh may read for this user (builtins only): /etc/ssh/ssh_config, the user's ~/.ssh/config
# (both $HOME and the home directory of the passwd entry of $UID, which is the one ssh uses), every file a "-F FILE"
# of GIT_SSH_COMMAND names, and every file an Include line of these names (globs expanded; a relative name is taken
# from ~/.ssh for the user file and from /etc/ssh otherwise; up to 8 levels). The Host and Match context is ignored
# (every SendEnv line counts, so the list is a superset of what ssh sends to any host). A leading "-" (ssh's "do not
# send") is dropped, so such a pattern is refused too. _RC_SENDENV_BLIND is set to 1 (rc_env_lockdown then refuses
# every RELEASE_ENV_KEEP name, fail closed) when a SendEnv argument is not a plain pattern of letters, digits, "_",
# "*" and "?", when GIT_SSH_COMMAND names SendEnv itself, or when a git configuration file this run may read names it
# (core.sshCommand with SendEnv: $GIT_CONFIG_GLOBAL or ~/.gitconfig, $XDG_CONFIG_HOME/git/config, $GIT_CONFIG_SYSTEM
# or /etc/gitconfig, ./.git/config); else 0. A file that cannot be read is skipped (ssh, as the same user, cannot read
# it either). _RC_SENDENV_FILES lists the files that were read. Honest limits: SendEnv given through a GIT_SSH wrapper program, a -F file named inside core.sshCommand,
# an include.path of git, or an ssh_config Include outside these rules is not seen.
# _rc_env_pwhome FILE: sets _RC_PWHOME to the home directory of the passwd line of $UID in FILE (empty when none)
_rc_env_pwhome() {
  local u id h
  _RC_PWHOME=""
  { while IFS=: read -r u _ id _ _ h _ || [ -n "$u" ]; do [ "$id" = "$UID" ] && { _RC_PWHOME="$h"; break; }; done <"$1"; } 2>/dev/null
  return 0
}
_rc_env_sendenv() {
  local -; set -f
  local ph c w low files=() q
  _RC_SENDENV_PATS="" _RC_SENDENV_BLIND=0 _RC_SENDENV_FILES=""
  _rc_env_pwhome /etc/passwd; ph="$_RC_PWHOME"
  low="${GIT_SSH_COMMAND:-}"; low="${low,,}"
  case "$low" in *sendenv*) _RC_SENDENV_BLIND=1 ;; esac
  for c in "${GIT_CONFIG_GLOBAL:-${HOME:-/nonexistent}/.gitconfig}" "${XDG_CONFIG_HOME:-${HOME:-/nonexistent}/.config}/git/config" "${GIT_CONFIG_SYSTEM:-/etc/gitconfig}" ./.git/config; do
    { while IFS= read -r w || [ -n "$w" ]; do w="${w,,}"; case "$w" in *sendenv*) _RC_SENDENV_BLIND=1 ;; esac; done <"$c"; } 2>/dev/null
  done
  files=("S:/etc/ssh/ssh_config")
  [ -n "${HOME:-}" ] && files+=("U:$HOME/.ssh/config")
  [ -n "$ph" ] && [ "$ph" != "${HOME:-}" ] && files+=("U:$ph/.ssh/config")
  set -- ${GIT_SSH_COMMAND:-}
  while [ $# -gt 0 ]; do
    case "$1" in -F) [ $# -ge 2 ] && files+=("U:${2//[\"\']/}"); shift ;; -F?*) q="${1#-F}"; files+=("U:${q//[\"\']/}") ;; esac; shift
  done
  _rc_env_sendenv_read 0 "$ph" "${files[@]}"
}
_rc_env_sendenv_read() { # DEPTH PWHOME KIND:FILE...: reads SendEnv and Include lines (see _rc_env_sendenv)
  local -; set -f   # the SendEnv patterns hold * and ?: never glob-expanded while they are read
  local d="$1" ph="$2" ent kind f line kw rest a b inc bases; shift 2
  [ "$d" -le 8 ] || { _RC_SENDENV_BLIND=1; return 0; }
  for ent in "$@"; do
    kind="${ent%%:*}"; f="${ent#*:}"
    [ -f "$f" ] && [ -r "$f" ] || continue
    _RC_SENDENV_FILES="$_RC_SENDENV_FILES $f"   # the files read (for the census tests)
    while IFS= read -r line || [ -n "$line" ]; do
      line="${line#"${line%%[![:space:]]*}"}"
      case "$line" in ''|'#'*) continue ;; esac
      kw="${line%%[[:space:]=]*}"; rest="${line:${#kw}}"; rest="${rest#"${rest%%[![:space:]]*}"}"; rest="${rest#=}"
      case "${kw,,}" in
        sendenv)
          for a in $rest; do
            case "$a" in '#'*) break ;; esac
            a="${a//[\"\']/}"; a="${a#-}"
            if [[ $a =~ ^[A-Za-z0-9_*?]+$ ]]; then _RC_SENDENV_PATS="$_RC_SENDENV_PATS $a"; else _RC_SENDENV_BLIND=1; fi
          done ;;
        include)
          for a in $rest; do
            case "$a" in '#'*) break ;; esac
            a="${a//[\"\']/}"
            case "$a" in *[%\$]*) _RC_SENDENV_BLIND=1; continue ;; esac   # a token or variable ssh expands: not followed, fail closed
            # a relative name: ~/.ssh for a user file (both home directories, and the file's own directory), /etc/ssh else
            # shellcheck disable=SC2088   # a literal "~/" prefix of an Include argument, mapped to a home directory here
            case "$a" in "~/"*) bases=("${ph:-${HOME:-/nonexistent}}"); a="${a#\~/}" ;; /*) bases=("") ;;
              *) if [ "$kind" = U ]; then bases=("${ph:-/nonexistent}/.ssh" "${HOME:-/nonexistent}/.ssh" "${f%/*}"); else bases=(/etc/ssh); fi ;; esac
            for b in "${bases[@]}"; do
              set +f; for inc in ${b:+$b/}$a; do _rc_env_sendenv_read "$((d + 1))" "$ph" "$kind:$inc"; done; set -f
            done
          done ;;
      esac
    done <"$f"
  done
}
rc_env_lockdown() {
  local -   # round 10 (N2): the RELEASE_ENV_KEEP words are never glob-expanded (set -f below, restored on return)
  local v p ok keep=" PATH HOME USER LOGNAME SHELL PWD LANG LANGUAGE LC_ALL LC_CTYPE LC_COLLATE LC_MESSAGES LC_MONETARY LC_NUMERIC LC_TIME LC_PAPER LC_NAME LC_ADDRESS LC_TELEPHONE LC_MEASUREMENT LC_IDENTIFICATION TZ TMPDIR TERM XDG_CONFIG_HOME XDG_CACHE_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS SSH_AUTH_SOCK GIT_SSH GIT_SSH_COMMAND GIT_SSH_VARIANT GIT_ASKPASS SSH_ASKPASS GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_NOSYSTEM GNUPGHOME GH_CONFIG_DIR GH_HOST GLAB_CONFIG_DIR GITLAB_HOST " extra=""
  [ -n "${RELEASE_ENV_KEEP:-}" ] && _rc_env_sendenv   # round 10 (R9-1): the SendEnv patterns of the ssh configuration
  set -f
  for v in ${RELEASE_ENV_KEEP:-}; do
    [[ $v =~ ^[A-Za-z_][A-Za-z0-9_]{0,63}$ ]] || continue
    [[ ${v^^} =~ TOK|SECRET|PASS|PWD|KEY|CRED|AUTH|COOKIE|SESSION|JWT|PROXY ]] && continue
    case "${v^^}" in GIT_*|SSH_*|CURL_*|GH_*|GLAB_*|GITLAB_*|LD_*|*_URL|*_URI) continue ;; esac   # round 9 (F7): a channel of git, ssh, curl, gh, glab or the loader
    case "${v^^}" in LANG*|LC_*|COLORTERM|NO_COLOR) continue ;; esac   # round 10 (R9-1): the SendEnv names of the default ssh_config
    [ "$_RC_SENDENV_BLIND" = 0 ] || continue   # round 10 (R9-1): an ssh or git configuration that cannot be read as plain patterns
    ok=1
    # shellcheck disable=SC2053   # glob match on purpose: $p is an ssh SendEnv pattern of [A-Za-z0-9_*?] only
    for p in $_RC_SENDENV_PATS; do [[ $v == $p || ${v^^} == $p || ${v,,} == $p ]] && { ok=0; break; }; done   # round 10 (R9-1)
    [ "$ok" = 1 ] || continue
    _rc_env_reserved "$v" && continue
    extra="$extra $v"
  done
  set +f
  # RELEASE_ENV_KEEP names (meant for the tests) are not in the base list; their values get the common checks (round 9, F7)
  for v in $(compgen -e); do
    # shellcheck disable=SC2163   # indirect on purpose: the variable NAMED by $v is un-exported
    case "$keep" in
      *" $v "*) _rc_env_shape_ok "$v" "${!v}" || export -n "$v" 2>/dev/null ;;   # allow-listed: the value is checked too
      *) case "$extra " in *" $v "*) _rc_env_common_ok "${!v}" || export -n "$v" 2>/dev/null ;; *) export -n "$v" 2>/dev/null ;; esac ;;
    esac
  done
  # shellcheck disable=SC2163   # indirect on purpose, as above
  for v in $(compgen -A function); do export -n -f "$v" 2>/dev/null; done   # no exported function either
  return 0
}

# rc_env_clean READS "$@" (round 7, L1 and L2 of the round-6 review): the environment of every child process is
# built POSITIVELY. Each release script runs `rc_env_clean READS "$@"` as its first command after loading this file
# (no external command before it; tests/release/channel_census.py lint checks that). In the caller's process it runs
# rc_env_lockdown and then re-executes the script ONCE with an EMPTY environment (bash `exec -c`, argv[0]
# "rc-clean-env", the same script path and arguments). The values travel on file descriptor 9, a pipe written by
# shell builtins in a forked subshell (never in an argv, never in a file): every variable that is still exported
# after rc_env_lockdown (the allow-list) as an exported variable, and each name in READS and RELEASE_ENV_KEEP as a
# plain shell variable that no child receives (the publisher's token variable, RELEASE_NET_TIMEOUT). In the
# re-executed process (argv[0] "rc-clean-env" and an empty /proc/$$/environ) it reads the records, runs
# rc_env_lockdown again (the same allow-list decides a second time), closes fd 9 and returns 0. Nothing else can
# reach a child: not an environment entry whose name is not a shell identifier ("A-B=...",
# "npm_config_//host/:_authToken=..."; bash keeps those for its children and cannot un-export them), not
# SHELLOPTS or BASHOPTS (an inherited allexport or xtrace), not BASH_ENV, not an exported function; and every shell
# option of the re-executed bash is at its default (allexport and xtrace off), because no option crosses the exec.
# Round 8: in the re-executed process every inherited file descriptor above 2 except fd 9 is closed first (N3: the
# process-substitution pipe of the exec, fd 63, and any descriptor of the caller would otherwise reach every
# child; round 9, F1: whatever the number of digits, and when the descriptors cannot be listed the function refuses,
# status 3); a process that already carries the marker never re-executes again (N2: a state other than "clean"
# there means the check is broken, so the function refuses, status 4, instead of looping); and a script that was
# SOURCED by another script refuses (N4: $0 is then the sourcing script, which must never be re-executed).
# Status 2: a READS name is not a plain identifier or bash gives it a meaning of its own; 3: /proc/$$/cmdline,
# /proc/$$/environ or (round 9) the descriptor list /proc/$$/fd cannot be read (Linux /proc is required: without it the state cannot be checked, so the script
# refuses rather than run with the caller's environment); 4: the script path is not a readable file, the script
# was sourced, the process already carries the marker but is not clean, or the exec failed. The caller prints its
# own message and exits. Honest limit (N7): `bash -x` together with a caller PS4 that names a variable prints
# that variable on the trace lines the FIRST process writes before the exec (caller-controlled, the same class as
# BASH_ENV: the caller chose to trace with its own prompt); the re-executed process has xtrace off and no PS4.
_RC_ENV_MARK=rc-clean-env
_rc_env_reserved() { # NAME: status 0 when bash gives NAME a meaning of its own (never carried over)
  case "$1" in BASH*|SHELLOPTS|ENV|IFS|PS[0-4]|POSIXLY_CORRECT|CDPATH|GLOBIGNORE|EXECIGNORE|FUNCNEST|TMOUT|HISTFILE|PROMPT_COMMAND|_RC_*|_rc_*) return 0 ;; esac
  return 1
}
# _rc_env_state DIR: sets _RC_ENV_STATE to "clean" (argv[0] is the marker and the start environment is empty),
# "dirty", or "blind" (DIR/cmdline or DIR/environ cannot be read); rc_env_clean passes /proc/$$
_rc_env_state() {
  local a0="" e n=0
  _RC_ENV_STATE=blind
  { [ -r "$1/cmdline" ] && [ -r "$1/environ" ]; } || return 0
  { IFS= read -r -d '' a0 <"$1/cmdline"; } 2>/dev/null || [ -n "$a0" ] || return 0
  while IFS= read -r -d '' e || [ -n "$e" ]; do n=$((n + 1)); e=""; done <"$1/environ" 2>/dev/null || return 0
  if [ "$a0" = "$_RC_ENV_MARK" ] && [ "$n" -eq 0 ]; then _RC_ENV_STATE=clean; else _RC_ENV_STATE=dirty; fi
}
# _rc_env_dump READS: the records "e|s NUL NAME NUL VALUE NUL" (builtins only; it runs in a forked subshell)
_rc_env_dump() {
  local v
  printf 's\0RELEASE_ENV_KEEP\0%s\0' "${RELEASE_ENV_KEEP-}"
  for v in $(compgen -e); do printf 'e\0%s\0%s\0' "$v" "${!v}"; done
  for v in $1; do [ -n "${!v+x}" ] && printf 's\0%s\0%s\0' "$v" "${!v}"; done
}
# _rc_env_closefds DIR (round 8, N3; round 9, F1 of the round-8 review): close every descriptor this process can pass
# on to a child: each entry of DIR/fd (rc_env_clean passes /proc/$$), whatever its number of digits (round 8 skipped
# numbers of five or more digits, so fd 10000 reached every child), other than 0, 1, 2 and 9, unless DIR/fdinfo shows
# its close-on-exec flag. A descriptor whose flags cannot be read is closed (fail closed). bash's own descriptors (the
# script on 255, saved copies) carry the flag and stay. Status 1 when DIR/fd lists no descriptor at all (it cannot be
# read: rc_env_clean then refuses with status 3), else 0. Builtins only.
_rc_env_closefds() {
  local f n fl k v seen=0
  for f in "$1"/fd/*; do
    n="${f##*/}"
    [[ $n =~ ^[0-9]+$ ]] || continue
    seen=1
    case "$n" in 0|1|2|9) continue ;; esac
    fl=""
    { while read -r k v; do [ "$k" = flags: ] && fl="$v"; done <"$1/fdinfo/$n"; } 2>/dev/null
    if [[ $fl =~ ^[0-7]{1,11}$ ]] && (( (8#$fl) & 8#2000000 )); then continue; fi
    eval "exec $n<&-"
  done
  [ "$seen" -eq 1 ]
}
# _rc_env_restore READS: read the records from fd 9 in the re-executed process, then decide again with
# rc_env_lockdown
_rc_env_restore() {
  local k n val
  if { : <&9; } 2>/dev/null; then
    while IFS= read -r -d '' k <&9 && IFS= read -r -d '' n <&9 && IFS= read -r -d '' val <&9; do
      [[ $n =~ ^[A-Za-z_][A-Za-z0-9_]{0,63}$ ]] || continue
      _rc_env_reserved "$n" && continue
      case "$k" in
        e) printf -v "$n" '%s' "$val" 2>/dev/null && export "${n?}" ;;
        s) case " $1 RELEASE_ENV_KEEP " in *" $n "*) printf -v "$n" '%s' "$val" 2>/dev/null ;; esac ;;
      esac
    done
    exec 9<&-
  fi
  rc_env_lockdown
}
rc_env_clean() {
  local reads="$1" v; shift
  for v in $reads; do
    [[ $v =~ ^[A-Za-z_][A-Za-z0-9_]{0,63}$ ]] || return 2
    _rc_env_reserved "$v" && return 2
  done
  _rc_env_state "/proc/$$"
  case "$_RC_ENV_STATE" in
    clean) _rc_env_closefds "/proc/$$" || return 3; _rc_env_restore "$reads"; return 0 ;;
    blind) return 3 ;;
  esac
  # loop guard (N2): argv[0] read again here, independently of _rc_env_state
  local a0=""
  { IFS= read -r -d '' a0 <"/proc/$$/cmdline"; } 2>/dev/null
  [ "$a0" = "$_RC_ENV_MARK" ] && return 4
  # sourced (N4): the caller of this function must be the script bash runs ($0), at the top of the source stack
  { [ "${#BASH_SOURCE[@]}" -ge 2 ] && [ "${BASH_SOURCE[1]}" = "$0" ] && [ "${BASH_SOURCE[-1]}" = "$0" ]; } || return 4
  { [ -n "${BASH:-}" ] && [ -f "$0" ] && [ -r "$0" ]; } || return 4
  rc_env_lockdown
  shopt -s execfail
  exec -c -a "$_RC_ENV_MARK" "$BASH" "$0" "$@" 9< <(_rc_env_dump "$reads")
  return 4
}

# rc_url_has_userinfo URL (round 6, K1): status 0 when URL carries a user name or a password that git would
# place in the argv of its transport helper (git remote-https, git-remote-https: /proc/PID/cmdline is
# readable by every local user), else 1. Refused: any userinfo in an http, https, ftp or ftps URL (a user
# name there is often a token); a userinfo with a ":" (a password) in any other scheme ("ssh://u:p@h"); an
# scp-like "u:p@host:path". Allowed: "ssh://git@host/r" and "git@host:r" (a user name without a password),
# local paths. Nothing is printed.
rc_url_has_userinfo() {
  local LC_ALL=C u="${1:-}" auth scheme ui
  if [[ $u =~ ^([A-Za-z][A-Za-z0-9+.-]*)://([^/?#]*) ]]; then
    scheme="${BASH_REMATCH[1],,}"; auth="${BASH_REMATCH[2]}"
    case "$auth" in *@*) ;; *) return 1 ;; esac
    ui="${auth%@*}"
    case "$scheme" in http|https|ftp|ftps) return 0 ;; esac
    case "$ui" in *:*|*%3[Aa]*) return 0 ;; esac
    return 1
  fi
  case "$u" in /*|./*|../*) return 1 ;; esac
  # scp-like or anything else: a "@" before the first "/" with a ":" (or an encoded one) before that "@"
  auth="${u%%/*}"
  case "$auth" in *@*) ui="${auth%@*}"; case "$ui" in *:*|*%3[Aa]*) return 0 ;; esac ;; esac
  return 1
}

rc_redact_cut() {
  local n="${1:?rc_redact_cut needs a byte count}" mark="${2:-}"
  case "$n" in ''|*[!0-9]*) printf 'rc_redact_cut: byte count must be a number\n' >&2; return 2 ;; esac
  LC_ALL=C tr -d '\000' | LC_ALL=C awk -v max="$n" -v mark="$mark" -v lmax=16384 '
    function put(r) {             # replace line[S..S+L-1] by r in both the text and its lower-case copy
      line = substr(line, 1, S - 1) r substr(line, S + L); low = substr(low, 1, S - 1) tolower(r) substr(low, S + L)
      lim += length(r) - L          # the scanned end moves with the text (lim is the whole line)
    }
    function each(re, kind,   pos, rest, a, b, pre, w, k, c) {   # apply rule kind at every match of re
      pos = 1
      while (pos <= lim) {
        rest = substr(low, pos, lim - pos + 1)
        if (!match(rest, re)) break
        S = pos + RSTART - 1; L = RLENGTH; w = substr(line, S, L)
        if (kind == "bearer") { put(substr(w, 1, 6) " <redacted>"); pos = S + 17; continue }
        if (kind == "param") { k = index(w, "="); S = S + k; L = L - k; put("<redacted>"); pos = S + 10; continue }
        if (kind == "param3d") { k = index(tolower(w), "%3d"); S = S + k + 2; L = L - k - 2; put("<redacted>"); pos = S + 10; continue }
        if (kind == "json") { k = index(substr(w, 2), "\""); c = substr(w, k + 2); k = k + 1 + index(c, "\"")
                              S = S + k; L = L - k - 1; put("<redacted>"); pos = S + 11; continue }
        if (kind == "shape") { put("<redacted>"); pos = S + 10; continue }
        if (kind == "word") {
          if (index(w, "://") == 0 && match(w, /@[^@]*$/)) {
            a = RSTART; pre = substr(w, 1, a - 1)
            if (index(pre, ":") > 0 && pre != "<redacted>") { L = a - 1; put("<redacted>"); pos = S + 11; continue }
          }
          pos = S + L; continue
        }
      }
    }
    {
      line = $0
      if (length(line) > lmax) {
        out = "(a line of " length(line) " bytes is not shown: longer than " lmax " bytes)\n"
      } else {
        low = tolower(line)
        # R3 URL userinfo, whole line: first "://" to last "@" (before any rule that can drop text)
        if ((i = index(low, "://")) > 0 && match(substr(low, i + 3), /@[^@]*$/)) {
          line = substr(line, 1, i + 2) "<redacted>" substr(line, i + 2 + RSTART); low = tolower(line)
        }
        lim = length(line)   # R4 scans the whole line
        each("[^ \t\"'\''<>()]+", "word")
        # R1 header lines: the rest of the line after the field name is dropped
        if (match(low, /(^|[^a-z0-9_-])[a-z0-9_-]*(authorization|token|secret|password|passwd|api-key|apikey|api_key|cookie|credential)[ \t]*:/)) {
          line = substr(line, 1, RSTART + RLENGTH - 1) " <redacted>"; low = tolower(line)
        }
        lim = length(line)   # R2, R5 and R6 scan the whole line
        each("bearer[ \t]+[^ \t\"'\''<>]+", "bearer")
        each("[a-z0-9_.-]*(token|secret|password|passwd|pwd|pass|key|sig|signature|auth|credential|session|jwt)[ \t]*=[ \t]*[^&#; \t\"'\''<>]*", "param")
        each("[a-z0-9_.-]*(token|secret|password|passwd|pwd|pass|key|sig|signature|auth|credential|session|jwt)%3d[^&#; \t\"'\''<>]*", "param3d")
        each("\"[a-z0-9_.-]*(token|secret|password|passwd|pwd|pass|key|sig|signature|auth|credential|session|jwt)\"[ \t]*:[ \t]*\"[^\"]*\"", "json")
        each("(gh[pousr]_[a-z0-9]{20,}|github_pat_[a-z0-9_]{20,}|glpat-[a-z0-9_-]{20,})", "shape")
        out = line "\n"
      }
      if (used >= max) { dropped += length(out); next }
      if (used + length(out) <= max) { printf "%s", out; used += length(out); next }
      printf "%s", substr(out, 1, max - used); dropped += length(out) - (max - used); used = max
    }
    END { if (dropped > 0 && mark != "") printf "\n(truncated: %d more bytes not shown)\n", dropped }'
}
