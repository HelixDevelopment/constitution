#!/usr/bin/env bash
# test_guard_git_identity_mutation.sh - paired mutation test (section 1.1) for
# guard-git-identity.sh: each mutant is a one-line change to a scratch copy of the
# guard and the suite test_guard_git_identity.sh MUST FAIL against it. A control
# (unmutated copy) MUST pass. Usage: bash scripts/hooks/test_guard_git_identity_mutation.sh
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
SB="$(mktemp -d)" || exit 1
: "${SB:?}"
trap 'rm -rf -- "${SB:?}"' EXIT
cp "$HERE/guard-git-identity.sh" "$HERE/forbidden_git_identities.list" "$SB/"
chmod +x "$SB/guard-git-identity.sh"
mut() { # name  python-regex  replacement
  cp "$SB/guard-git-identity.sh" "$SB/m.sh"
  if ! python3 -I - "$SB/m.sh" "$2" "$3" <<'PY'
import sys,re
p,a,b=sys.argv[1:4]
s=open(p).read()
n=s.replace(a,b,1)
if n==s: sys.exit(9)
open(p,'w').write(n)
PY
  then printf 'MUTATION NOT APPLIED: %s\n' "$1" >&2; FAILED=1; return; fi
  chmod +x "$SB/m.sh"
  if GUARD_UNDER_TEST="$SB/m.sh" bash "$HERE/test_guard_git_identity.sh" >/dev/null 2>&1; then
    printf 'SURVIVED: %s\n' "$1" >&2; FAILED=1
  else printf 'killed: %s\n' "$1"; fi
}
FAILED=0
if GUARD_UNDER_TEST="$SB/guard-git-identity.sh" bash "$HERE/test_guard_git_identity.sh" >/dev/null 2>&1; then
  echo "control passes"; else echo "CONTROL FAILED" >&2; FAILED=1; fi
mut "no-dot rule off"        'elif "." not in e.rsplit("@", 1)[1]:' 'elif False:'
mut "deny-email off"         'if k == "deny-email" and fnmatch' 'if False and fnmatch'
mut "allow overrides never"  'allowed = any(' 'allowed = False and any('
mut "allow everything"       'allowed = any(' 'allowed = True or any('
mut "empty name allowed"     'if not n:' 'if False:'
mut "case sensitive"         'e = email.strip().lower()' 'e = email.strip()'
mut "committer unchecked"    '("committer", c)' '("committer", None)'
mut "author override ignored" 'a = parse_ident(author_override + " 0 +0000") if author_override else' 'a = None if False else'
mut "pretool exit 0"         'return 2
    return 0

def githook' 'return 0
    return 0

def githook'
mut "githook exit 0"         'return 1
    return 0

def check_range' 'return 0
    return 0

def check_range'
mut "carrier scan any word"  'if words[0] != "git":' 'if False:'
mut "-c ignored"             'gcfg.append(words[j + 1]); j += 2' 'j += 2'
mut "export ignored"         'env[k] = v
            continue' 'continue'
mut "rules missing fails open" 'return 2 if not a else 1' 'return 0'
mut "range rc inverted"      'return 1 if bad else 0' 'return 0'
mut "-C ignored"             'gcwd = d if os.path.isabs(d) or not gcwd else os.path.join(gcwd, d)' 'pass'
mut "commit subs empty"      'if sub not in COMMIT_SUBS:' 'if True:'
exit "$FAILED"
