#!/usr/bin/env bash
# tests/security/lib/real_gitleaks.sh -- real-binary harness for the secret-scanner engine tests (design rev 3, T3, 7.1).
# Source this file. Functions:
#   real_gitleaks_path            print the real gitleaks path (SCAN_ENGINE_GITLEAKS) after checking its sha256 against
#                                 config/security/gitleaks_release.sha256 (override GITLEAKS_PIN_FILE for a negative test)
#   rand_ghp | rand_ghu | rand_generic   print a CSPRNG value: ghp_+36, ghu_+36, 32 plain characters, over [A-Za-z0-9]
#   calibrate <ghp|ghu|generic> <value> [config]   run `gitleaks stdin` with the common flags on one line in the kind's
#                                 shape; require rc 9, one stderr line of the exact leaks form, a one-finding report whose
#                                 RuleID is the kind's target rule (github-pat | github-app-token | generic-api-key)
# Values are never printed by this library. No `set -e` (library). Contained: temp dirs under mktemp, removed with safe_rm_rf.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
_RG_HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../../.." && pwd)"
. "$_RG_HERE/scripts/lib/safe_rm.sh" 2>/dev/null || true

real_gitleaks_path() {
    local bin="${SCAN_ENGINE_GITLEAKS:-}" pin="${GITLEAKS_PIN_FILE:-$_RG_HERE/config/security/gitleaks_release.sha256}" want got
    [ -n "$bin" ] && [ -x "$bin" ] || { echo "real_gitleaks_path: SCAN_ENGINE_GITLEAKS unset or not executable" >&2; return 1; }
    [ -r "$pin" ] || { echo "real_gitleaks_path: pin file unreadable: $pin" >&2; return 1; }
    want="$(awk 'NF{print $1; exit}' "$pin")"
    got="$(sha256sum "$bin" | awk '{print $1}')"
    [ -n "$want" ] && [ "$want" = "$got" ] || { echo "real_gitleaks_path: sha256 of the binary does not match the pin" >&2; return 1; }
    printf '%s\n' "$bin"
}

_rg_rand() { python3 -I -c 'import secrets,string,sys
a=string.ascii_letters+string.digits
print(sys.argv[1]+"".join(secrets.choice(a) for _ in range(int(sys.argv[2]))))' "$1" "$2"; }
rand_ghp() { _rg_rand ghp_ 36; }
rand_ghu() { _rg_rand ghu_ 36; }
rand_generic() { _rg_rand "" 32; }

calibrate() {
    local kind="$1" value="$2" cfg="${3:-}" bin t rule line rc
    bin="$(real_gitleaks_path)" || return 1
    case "$kind" in
        ghp) rule=github-pat; line="token = \"$value\"" ;;
        ghu) rule=github-app-token; line="token = \"$value\"" ;;
        generic) rule=generic-api-key; line="api_key = \"$value\"" ;;
        *) echo "calibrate: unknown kind $kind" >&2; return 2 ;;
    esac
    t="$(mktemp -d)" || return 1
    : > "$t/empty.ign"; chmod 600 "$t/empty.ign"
    local -a args=(stdin --no-banner --no-color -l warn -i "$t/empty.ign" --ignore-gitleaks-allow --exit-code 9 --report-format json --report-path "$t/rep.json")
    [ -n "$cfg" ] && args+=(-c "$cfg")
    printf '%s\n' "$line" | ( cd "$t" && env -i PATH=/usr/bin:/bin HOME="$t" LC_ALL=C "$bin" "${args[@]}" >"$t/out" 2>"$t/err" ); rc=$?
    local verdict
    verdict="$(python3 -I - "$t" "$rc" "$rule" <<'PY'
import json, re, sys
t, rc, rule = sys.argv[1], int(sys.argv[2]), sys.argv[3]
csi = re.compile(r"\x1b\[[0-9;?]*[ -/]*[@-~]")
out = [l for l in csi.sub("", open(t + "/out", errors="replace").read()).splitlines() if l.strip()]
err = [l for l in csi.sub("", open(t + "/err", errors="replace").read()).splitlines() if l.strip()]
if rc != 9: print("rc=%d" % rc); sys.exit()
if out: print("stdout-not-empty"); sys.exit()
m = re.fullmatch(r"\d{1,2}:\d{2}(AM|PM) WRN leaks found: (\d+)", err[0]) if len(err) == 1 else None
if not m: print("stderr-grammar"); sys.exit()
try: rep = json.load(open(t + "/rep.json"))
except Exception: print("report-invalid"); sys.exit()
if not isinstance(rep, list) or len(rep) != 1 or int(m.group(2)) != 1: print("findings=%s" % (len(rep) if isinstance(rep, list) else "?")); sys.exit()
print("ok" if rep[0].get("RuleID") == rule else "ruleid=" + str(rep[0].get("RuleID")))
PY
)"
    safe_rm_rf "$t"
    [ "$verdict" = "ok" ] || { echo "calibrate: kind $kind rejected ($verdict)" >&2; return 1; }
    return 0
}
