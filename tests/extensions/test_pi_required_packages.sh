#!/usr/bin/env bash
# tests/extensions/test_pi_required_packages.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Functional + adversarial test for the DECLARED Pi package set seam
#   (§11.4.304): scripts/agent_extensions/install_pi_required_packages.sh and the
#   gate scripts/gates/cm_pi_required_extensions_present.sh.
#
#   The invariants under test are the ones the anchor claims:
#     T1  a MISSING declared group is DETECTED
#     T2  it is INSTALLED on an apply run and VERIFIED on BOTH surfaces
#         (settings.json AND `pi list`) — the install command's exit status alone
#         is never accepted as proof (§11.4.200 / §11.4.108 layer 3)
#     T3  a SECOND run is a byte-stable NO-OP (idempotent)
#     T4  a FAILED fetch is a SKIP (exit 3) with a reason — never a hard failure
#         of the caller, and never a PASS (§11.4.3)
#     T5  an operator's existing `packages` entries, order and unrelated keys are
#         never clobbered or reordered
#     T6  NO `pi` CLI on the host is SKIP (exit 5 / gate 3) with reason
#         `unsupported` — never PASS (§11.4.280, §11.4.96)
#     T7  an unreadable settings surface is BLIND (exit 2) — never "empty"
#         (§11.4.201)
#     T8  ANOTHER member of the same group satisfies it (never both forced)
#     T9  the gate maps a missing group on a pi-present host to FAIL (1), NOT to
#         the engine's SKIP — a check-mode skip means VIOLATED for the gate
#     T10 the gate on a satisfied host is PASS (0)
#     T11 `--check` / `--dry-run` writes and installs NOTHING
#     T12 the declaration itself is DATA: an override file with a different
#         required set is honoured (no engine edit)
#
# ── Method (§11.4.289 evidence class, stated honestly) ──────────────────────
#   The SUBJECT is real: the real engine and the real gate run every case, against
#   a REAL fixture home under an explicit `mktemp -d` sandbox (§11.4.287). The
#   operator's ~/.pi is never read for a write and never written — every run is
#   `--home <sandbox>`.
#   The `pi` CLI is a STUB, and that is labelled for what it is: this is a
#   UNIT-CLASS / gate-logic test (§11.4.289(C)(2)). It proves the engine's
#   detection, install-invocation, verification and reporting LOGIC. It proves
#   NOTHING about npm reachability, about the real `pi install`, or about the
#   spinner's CPU behaviour — those need a live host and are reported as such in
#   the anchor's honest-boundary clause. The stub reads/writes exactly the surface
#   the real CLI owns (the `packages` array), so the verification logic is
#   exercised on the same shape it meets in production.
#
# ── Safety ───────────────────────────────────────────────────────────────────
#   Every destructive path is guarded with ${VAR:?} and confined to $SB
#   (§11.4.287(C)). No network. No ~/.pi, ~/.claude or ~/.config write.

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
export CONSTITUTION_JEV_HOOK=off
export GIT_TERMINAL_PROMPT=0

T_NAME=test_pi_required_packages
T_PASS=0
T_FAIL=0
ok()   { T_PASS=$((T_PASS + 1)); printf '  ok   %s\n' "$*"; }
nok()  { T_FAIL=$((T_FAIL + 1)); printf '  FAIL %s\n' "$*"; }
eq()   { if [ "$2" = "$3" ]; then ok "$1"; else nok "$1 (expected [$2] got [$3])"; fi; }
has()  { case "$3" in *"$2"*) ok "$1" ;; *) nok "$1 (missing [$2] in: $(printf '%s' "$3" | head -c 400))" ;; esac; }
hasnt(){ case "$3" in *"$2"*) nok "$1 (unexpected [$2])" ;; *) ok "$1" ;; esac; }
finish() { printf '%s: PASS %d FAIL %d\n' "$T_NAME" "$T_PASS" "$T_FAIL"; [ "$T_FAIL" -eq 0 ]; }

SB=$(mktemp -d "${TMPDIR:-/tmp}/con704-pipkg.XXXXXX") || exit 2
export SAFE_RM_ALLOWED_ROOTS="$SB"
cleanup() {
    case "$SB" in
        "${TMPDIR:-/tmp}"/con704-pipkg.*) rm -rf -- "${SB:?}" ;;
        *) printf 'refusing to remove unexpected sandbox %s\n' "$SB" >&2 ;;
    esac
}
trap cleanup EXIT INT TERM

HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
ROOT=$(cd -- "$HERE/../.." && pwd -P) || exit 2
# The engine/gate under test are overridable so the paired §1.1 mutation suite
# (test_pi_required_packages_mutation.sh) can point them at a deliberately broken
# copy and prove this suite turns RED (§11.4.107(10), §11.4.201(1)).
# ── hermetic sandbox (F-R3-1, §11.4.276(E)(1)): established BEFORE any case runs, independently of the ──
# code under test. Every case below runs with HOME, PI_CODING_AGENT_DIR, XDG_*, the npm config and the
# PATH CLIs owned by the sandbox, so a regression of the very pins this suite checks can never write
# the account's real ~/.pi. hh_init refuses to continue if the sandbox is not in force.
# shellcheck source=../lib/hermetic_home.sh
. "$ROOT/tests/lib/hermetic_home.sh" || exit 2
hh_init "$SB"
ENGINE=${CONSTITUTION_PI_ENGINE:-$ROOT/scripts/agent_extensions/install_pi_required_packages.sh}
GATE=${CONSTITUTION_PI_GATE:-$ROOT/scripts/gates/cm_pi_required_extensions_present.sh}
DATA=$ROOT/scripts/agent_extensions/pi_required_packages.tsv
[ -f "$ENGINE" ] || { printf 'engine missing: %s\n' "$ENGINE" >&2; exit 2; }
[ -f "$GATE" ]   || { printf 'gate missing: %s\n' "$GATE" >&2; exit 2; }
[ -f "$DATA" ]   || { printf 'declaration missing: %s\n' "$DATA" >&2; exit 2; }

# ── the stub `pi` CLI (unit-class; see the Method note) ─────────────────────
#   `pi list`   prints the packages of the settings file named by PI_STUB_SETTINGS,
#               in the real CLI's two-line shape (name, then its path).
#   `pi install <src>`  appends <src> to that file's packages array — the same
#               mutation the real CLI performs; PI_STUB_FAIL=1 makes it exit 1
#               WITHOUT writing (a failed fetch).
STUBDIR=$SB/bin
mkdir -p "$STUBDIR"
cat > "$STUBDIR/pi" <<'STUB'
#!/usr/bin/env bash
set -uo pipefail
settings=${PI_STUB_SETTINGS:?stub needs PI_STUB_SETTINGS}
[ -z "${PI_STUB_HOME_LOG:-}" ] || printf '%s\n' "${HOME:-}" >> "$PI_STUB_HOME_LOG"
case "${1:-}" in
  list)
    [ -r "$settings" ] || exit 0
    python3 - "$settings" <<'PY'
import json, sys
try:
    doc = json.load(open(sys.argv[1], encoding="utf-8"))
except Exception:
    sys.exit(0)
for p in doc.get("packages") or []:
    print("  " + p)
    print("    /stub/node_modules/" + p)
PY
    exit 0
    ;;
  install)
    src=${2:-}
    [ -n "$src" ] || exit 2
    if [ "${PI_STUB_FAIL:-0}" = 1 ]; then
      echo "npm ERR! network unreachable (stub)" >&2
      exit 1
    fi
    python3 - "$settings" "$src" <<'PY'
import json, os, sys
path, src = sys.argv[1], sys.argv[2]
doc = {}
if os.path.exists(path):
    with open(path, encoding="utf-8") as fh:
        doc = json.load(fh)
pkgs = doc.get("packages") or []
if src not in pkgs:
    pkgs.append(src)
doc["packages"] = pkgs
os.makedirs(os.path.dirname(path), exist_ok=True)
with open(path, "w", encoding="utf-8") as fh:
    json.dump(doc, fh, indent=2)
    fh.write("\n")
PY
    exit 0
    ;;
  *) exit 2 ;;
esac
STUB
chmod +x "$STUBDIR/pi"

# new_home <name> — a fixture home with a settings.json carrying one unrelated
# package, plus the key order an operator's file would have.
new_home() {
    local name=$1
    H="$SB/$name"
    mkdir -p "$H/.pi/agent"
    S="$H/.pi/agent/settings.json"
    cat > "$S" <<'JSON'
{
  "lastChangelogVersion": "1.8.0",
  "theme": "dark",
  "packages": [
    "npm:pi-lmstudio",
    "npm:pi-web-access"
  ]
}
JSON
}

run_engine() { # run_engine <home> <args...>
    local h=$1; shift
    OUT=$(PATH="$STUBDIR:$PATH" PI_STUB_SETTINGS="$h/.pi/agent/settings.json" \
          bash "$ENGINE" --home "$h" "$@" </dev/null 2>&1)
    RC=$?
}
run_gate() { # run_gate <home>
    OUT=$(PATH="$STUBDIR:$PATH" PI_STUB_SETTINGS="$1/.pi/agent/settings.json" \
          bash "$GATE" --root "$ROOT" --home "$1" </dev/null 2>&1)
    RC=$?
}
pkgs_of() { python3 -c 'import json,sys;print("\n".join(json.load(open(sys.argv[1])).get("packages") or []))' "$1" 2>/dev/null; }

printf '%s\n' "== §11.4.304 declared Pi package set =="

# ── T1 detection + T11 check writes nothing ────────────────────────────────
new_home h1
before=$(sha256sum "$S" | cut -d' ' -f1)
run_engine "$H" --check
eq "T1 a missing declared package is DETECTED (engine exit 3 = SKIP-deferred)" 3 "$RC"
has "T1 the missing package is named in the report" "npm:@pi-plugins/no-spinner" "$OUT"
eq "T11 --check writes NOTHING (settings byte-identical)" "$before" "$(sha256sum "$S" | cut -d' ' -f1)"

# ── T2 + T3 install, verify both surfaces, then no-op ──────────────────────
run_engine "$H"
eq "T2 an apply run installs the missing package (exit 0 = PASS)" 0 "$RC"
has "T2 the install is verified on BOTH surfaces (settings + pi list)" "verified in settings.json AND pi list" "$OUT"
has "T2 the package really landed in settings.json" "npm:@pi-plugins/no-spinner" "$(pkgs_of "$S")"
hasnt "T2b the working-indicator alternate is not forced on top of the first satisfier" "RESULT npm:pi-static-working-indicator installed" "$OUT"
# The in-tree row must be CLASSIFIED either way — installed when its source exists,
# skipped with `source-absent` when it does not. What is forbidden is silence.
has "T2b the optional in-tree row is reported, never silently ignored" "RESULT scripts/agent_extensions/pi-msub " "$OUT"
has "T2c an install makes a restart necessary and the run SAYS so" "RESTART-REQUIRED installed=" "$OUT"
has "T2c the restart line names the session-scope reason" "start a NEW Pi session" "$OUT"
after1=$(sha256sum "$S" | cut -d' ' -f1)
count1=$(pkgs_of "$S" | wc -l | tr -d ' ')
run_engine "$H"
eq "T3 a SECOND run is a no-op (exit 0)" 0 "$RC"
has "T3 the second run reports present, not installed" "RESULT npm:@pi-plugins/no-spinner present" "$OUT"
eq "T3 the second run leaves settings byte-identical (idempotent)" "$after1" "$(sha256sum "$S" | cut -d' ' -f1)"
# No magic number: the count after the first run is the baseline, and a second run
# must not move it. (A hardcoded count silently asserts "the declaration has N
# rows", which is not what idempotence means and reddens on every declaration
# change — the assertion was decoration for the property it claimed, §11.4.201(8).)
eq "T3 the second run appends nothing (count unchanged)" "$count1" "$(pkgs_of "$S" | wc -l | tr -d ' ')"
if [ "$count1" -gt 2 ]; then
    ok "T3 the first run really installed the missing declared packages ($count1 rows, 2 were the fixture's own)"
else
    nok "T3 the first run installed NOTHING — the install assertion above proves nothing"
fi
hasnt "T3 the second run does not claim an install" "RESULT npm:@pi-plugins/no-spinner installed" "$OUT"
hasnt "T3 the second run does not demand a restart (nothing was installed)" "RESTART-REQUIRED" "$OUT"

# ── T5 never clobbers the operator's entries ───────────────────────────────
has "T5 the operator's first entry is untouched" "npm:pi-lmstudio" "$(pkgs_of "$S")"
has "T5 the operator's second entry is untouched" "npm:pi-web-access" "$(pkgs_of "$S")"
eq "T5 the operator's entry ORDER is preserved" "npm:pi-lmstudio" "$(pkgs_of "$S" | head -n 1)"
has "T5 unrelated keys survive the install" '"theme": "dark"' "$(cat "$S")"

# ── T4 a failed fetch is a SKIP, never a hard failure and never a PASS ─────
new_home h2
before2=$(sha256sum "$S" | cut -d' ' -f1)
OUT=$(PATH="$STUBDIR:$PATH" PI_STUB_SETTINGS="$H/.pi/agent/settings.json" PI_STUB_FAIL=1 \
      bash "$ENGINE" --home "$H" </dev/null 2>&1); RC=$?
eq "T4 a failed fetch is NOT a hard failure (exit 3 SKIP, not 1)" 3 "$RC"
has "T4 the skip carries a reason" "install-failed(rc=1)" "$OUT"
has "T4 the skip is never reported as PASS" "VERDICT:SKIP" "$OUT"
hasnt "T4 no PASS verdict on a failed fetch" "VERDICT:PASS" "$OUT"
eq "T4 nothing was written by the failed fetch" "$before2" "$(sha256sum "$S" | cut -d' ' -f1)"

# ── T6 no pi CLI at all ────────────────────────────────────────────────────
new_home h3
OUT=$(PATH="/usr/bin:/bin" bash -c 'command -v pi >/dev/null && exit 9; exit 0') || :
# a PATH without the stub AND without a real pi, if the host has one
NOPI_PATH=$SB/nopibin
mkdir -p "$NOPI_PATH"
for tool in bash python3 sha256sum mkdir cat rm sed grep tail head wc cut dirname tr; do
    p=$(command -v "$tool" 2>/dev/null) && ln -sf "$p" "$NOPI_PATH/$tool" 2>/dev/null
done
if [ ! -x "$NOPI_PATH/pi" ]; then
    OUT=$(PATH="$NOPI_PATH" bash "$ENGINE" --home "$H" </dev/null 2>&1); RC=$?
    eq "T6 no pi CLI is UNSUPPORTED (exit 5), never PASS" 5 "$RC"
    has "T6 the reason is stated" "no pi CLI on PATH" "$OUT"
    hasnt "T6 no PASS verdict without a pi CLI" "VERDICT:PASS" "$OUT"
else
    ok "T6 skipped — a real pi is present in the reduced PATH (documented gap)"
fi

# ── T7 unreadable settings surface is BLIND ────────────────────────────────
new_home h4
printf 'not json at all {{{\n' > "$S"
OUT=$(PATH="$STUBDIR:$PATH" PI_STUB_SETTINGS="$S" bash "$ENGINE" --home "$H" --check </dev/null 2>&1); RC=$?
eq "T7 an unparsable settings surface is BLIND (exit 2), never 'empty'" 2 "$RC"
has "T7 the BLIND verdict is explicit" "VERDICT:BLIND" "$OUT"

# ── T8 the alternate member satisfies the group ────────────────────────────
new_home h5
# The fixture carries the OTHER required group's member so the working-indicator
# group is the only variable this case measures (the declaration gained a required
# group with the multi-subscription rows; a home without it would leave the run
# legitimately unsatisfied and this case would assert nothing about alternates).
python3 - "$S" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p, encoding="utf-8"))
d["packages"].append("npm:pi-multi-account")
d["packages"].append("npm:pi-static-working-indicator")
json.dump(d, open(p, "w", encoding="utf-8"), indent=2)
PY
run_engine "$H" --check
eq "T8 the ALTERNATE member satisfies the group (nothing missing)" 0 "$RC"
has "T8 both required groups are satisfied" "satisfied=2" "$OUT"
has "T8 nothing is counted missing" "missing=0" "$OUT"
has "T8 the optional in-tree group is counted separately, not as missing" "optional-groups=1" "$OUT"

# ── T9/T10 the gate ────────────────────────────────────────────────────────
new_home h6
run_gate "$H"
eq "T9 the gate FAILs (1) when a declared group is missing on a pi host" 1 "$RC"
has "T9 the gate names the violated group" "unsatisfied" "$OUT"
hasnt "T9 the gate never reports the engine's SKIP as its own verdict" "VERDICT: SKIP (CM-PI-REQUIRED-EXTENSIONS-PRESENT)" "$OUT"
run_engine "$H" >/dev/null
run_gate "$H"
eq "T10 the gate PASSes (0) once the group is satisfied" 0 "$RC"
has "T10 the PASS verdict is explicit" "VERDICT: PASS" "$OUT"

# ── T12 the declaration is DATA ────────────────────────────────────────────
new_home h7
ALT_DATA=$SB/alt.tsv
printf '# override declaration\nnpm:nonexistent-test-pkg\trequired\tprobe\tprobe-defect\ta test-only declaration\n' > "$ALT_DATA"
OUT=$(PATH="$STUBDIR:$PATH" PI_STUB_SETTINGS="$S" HELIX_PI_REQUIRED_PACKAGES_FILE="$ALT_DATA" \
      bash "$ENGINE" --home "$H" --check </dev/null 2>&1); RC=$?
eq "T12 an override declaration is honoured (no engine edit)" 3 "$RC"
has "T12 the override's own package is the one reported" "npm:nonexistent-test-pkg" "$OUT"
hasnt "T12 the repository's package is NOT reported under the override" "npm:@pi-plugins/no-spinner" "$OUT"

# ── T13 an empty declaration is BLIND, never clean (§11.4.201) ────────────
: > "$SB/empty.tsv"
printf '# only comments\n' > "$SB/empty.tsv"
OUT=$(PATH="$STUBDIR:$PATH" PI_STUB_SETTINGS="$S" HELIX_PI_REQUIRED_PACKAGES_FILE="$SB/empty.tsv" \
      bash "$ENGINE" --home "$H" --check </dev/null 2>&1); RC=$?
eq "T13 an EMPTY declaration is a usage/BLIND refusal (exit 2), never a clean pass" 2 "$RC"
has "T13 the refusal explains itself" "empty declaration is BLIND" "$OUT"

# ── T14 a PATH source that EXISTS is installed FROM the absolute path ─────
#    (the in-tree extension mechanism: §11.4.28(B) — installed from its canonical
#    location, never carried as one host's absolute path in the declaration)
new_home h8
mkdir -p "$SB/inext"
printf '{"name":"inext","version":"0.0.1"}\n' > "$SB/inext/package.json"
printf '# path declaration\n%s\trequired\tin-tree\tin-tree-probe\ta fixture in-tree package\n' "$SB/inext" > "$SB/path.tsv"
OUT=$(PATH="$STUBDIR:$PATH" PI_STUB_SETTINGS="$S" HELIX_PI_REQUIRED_PACKAGES_FILE="$SB/path.tsv" \
      bash "$ENGINE" --home "$H" </dev/null 2>&1); RC=$?
eq "T14 an EXISTING path source is installed (exit 0)" 0 "$RC"
has "T14 the install is verified on both surfaces" "verified in settings.json AND pi list" "$OUT"
has "T14 the absolute path really landed in settings.json" "$SB/inext" "$(pkgs_of "$S")"
has "T14 the run demands a restart for the new package" "RESTART-REQUIRED installed=1" "$OUT"
# A second run must recognise the installed path entry as the SAME package as its
# declaration (identity, not spelling) — otherwise it reinstalls on every pass.
OUT=$(PATH="$STUBDIR:$PATH" PI_STUB_SETTINGS="$S" HELIX_PI_REQUIRED_PACKAGES_FILE="$SB/path.tsv" \
      bash "$ENGINE" --home "$H" </dev/null 2>&1); RC=$?
eq "T15 a path package is recognised on the second run (idempotent)" 0 "$RC"
has "T15 it is reported PRESENT, not reinstalled" "RESULT $SB/inext present" "$OUT"
hasnt "T15 no second install, so no second restart demand" "RESTART-REQUIRED" "$OUT"

# ── T15b a declared PATH whose directory is ABSENT is a SKIP, never a FAIL ──
#    (the state the in-tree row is in before its source is TRACKED: declared,
#    reported, and never counted as a missing REQUIRED group)
new_home h10
printf '# absent in-tree declaration\nscripts/agent_extensions/__absent_test_pkg__\toptional\tin-tree-absent\tin-tree-probe\tfixture row whose source does not exist\n' > "$SB/absent.tsv"
OUT=$(PATH="$STUBDIR:$PATH" PI_STUB_SETTINGS="$S" HELIX_PI_REQUIRED_PACKAGES_FILE="$SB/absent.tsv" \
      bash "$ENGINE" --home "$H" </dev/null 2>&1); RC=$?
has "T15b an absent path source is SKIPPED with a reason" "skipped source-absent" "$OUT"
has "T15b the skip names the RESOLVED absolute path" "$ROOT/scripts/agent_extensions/__absent_test_pkg__" "$OUT"
has "T15b an optional group is NOT a missing required group" "missing=0" "$OUT"
has "T15b nothing was installed, so no restart demand" "installed=0" "$OUT"

# ── T16 a repo-relative declaration matches an ABSOLUTE registration ──────
#    (the real-world in-tree case: the pi CLI stores the path it was handed)
new_home h9
python3 - "$S" "$ROOT/scripts/agent_extensions/pi-msub" <<'PY'
import json, sys
p, abs_path = sys.argv[1], sys.argv[2]
d = json.load(open(p, encoding="utf-8"))
d["packages"].append("npm:pi-multi-account")
d["packages"].append("npm:@pi-plugins/no-spinner")   # every OTHER required group satisfied, so this case measures only the path match
d["packages"].append(abs_path)
json.dump(d, open(p, "w", encoding="utf-8"), indent=2)
PY
run_engine "$H" --check
eq "T16 a repo-relative declaration matches an absolute registration (nothing missing)" 0 "$RC"
has "T16 the in-tree row is PRESENT although its registered spelling is absolute" "RESULT scripts/agent_extensions/pi-msub present" "$OUT"
hasnt "T16 it is not reported missing" "RESULT scripts/agent_extensions/pi-msub missing" "$OUT"

# ── T17 the DECLARATION is complete: the multi-subscription rows are real ──
DECL=$(cat "$ROOT/scripts/agent_extensions/pi_required_packages.tsv")
has "T17 pi-multi-account is DECLARED required" "npm:pi-multi-account	required	" "$DECL"
has "T17 pi-msub is DECLARED with its in-tree path source" "scripts/agent_extensions/pi-msub	optional	" "$DECL"
HOSTDECL=$(cat "$ROOT/scripts/agent_extensions/host_pi_packages.tsv")
has "T17 the registered multi-account package is in the host inventory" "npm:pi-multi-account	multi-account-failover" "$HOSTDECL"
has "T17 the in-tree extension is in the host inventory" "scripts/agent_extensions/pi-msub	multi-subscription-control" "$HOSTDECL"
has "T17 an installed-but-unregistered package is declared, never left undeclared" "installed-inactive" "$HOSTDECL"

# ── T18 --home pins the HOME the pi CLI sees (the real-home leak) ──────────
#    The pi CLI owns <HOME>/.pi: with --home <fixture> every `pi list` / `pi install`
#    must run with HOME=<fixture>, even when the caller's HOME is somewhere else.
new_home h18
DECOY=$SB/decoyhome; mkdir -p "$DECOY"
HLOG=$SB/h18_home.log; : > "$HLOG"
OUT=$(HOME="$DECOY" PATH="$STUBDIR:$PATH" PI_STUB_SETTINGS="$H/.pi/agent/settings.json" PI_STUB_HOME_LOG="$HLOG" \
      bash "$ENGINE" --home "$H" </dev/null 2>&1); RC=$?
CALLS=$(wc -l < "$HLOG" | tr -d ' ')
[ "${CALLS:-0}" -ge 2 ] && ok "T18 the stub pi was called ($CALLS time(s): list and install) so the HOME record is an observation" || nok "T18 stub pi never called ($CALLS)"
BADH=$(grep -vxF "$H" "$HLOG" | head -n 2 | tr '\n' ' ')
eq "T18 every pi call saw HOME=<--home dir>, never the caller's HOME" "" "$BADH"

# ── T19 PI_CODING_AGENT_DIR is pinned too (the second real-home leak) ──────
#    pi picks its agent dir from PI_CODING_AGENT_DIR BEFORE HOME. This stub models that
#    precedence (agent dir = $PI_CODING_AGENT_DIR else $HOME/.pi/agent) and records it, so a
#    decoy PI_CODING_AGENT_DIR in the caller's environment must NOT be the dir pi writes to.
MODELDIR=$SB/modelbin; mkdir -p "$MODELDIR"
cat > "$MODELDIR/pi" <<'STUB'
#!/usr/bin/env bash
agent=${PI_CODING_AGENT_DIR:-${HOME:?}/.pi/agent}
settings="$agent/settings.json"
printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$agent" "$(env | grep -i '^npm_config_' | cut -d= -f1 | LC_ALL=C sort | paste -sd, -)" "${NPM_CONFIG_LOGS_DIR:-}" "${NODE_DISABLE_COMPILE_CACHE:-}" "${XDG_CONFIG_HOME:-}${XDG_DATA_HOME:-}${XDG_CACHE_HOME:-}${XDG_STATE_HOME:-}" >> "${PI_MODEL_LOG:?}"
case "${1:-}" in
  list) [ -r "$settings" ] || exit 0
        python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); [print("  "+p) for p in d.get("packages",[]) if isinstance(p,str)]' "$settings" ;;
  install) mkdir -p "$agent"; [ -f "$settings" ] || printf '{}\n' > "$settings"
        python3 -I -c 'import json,sys; f=sys.argv[1]; d=json.load(open(f)); d.setdefault("packages",[]).append(sys.argv[2]); json.dump(d,open(f,"w"))' "$settings" "$2" ;;
esac
STUB
chmod +x "$MODELDIR/pi"
new_home h19
DECOYAGENT=$SB/decoyagent; mkdir -p "$DECOYAGENT"
MLOG=$SB/h19_model.log; : > "$MLOG"
OUT=$(PI_CODING_AGENT_DIR="$DECOYAGENT" npm_config_logs_dir=decoy-npm-logs NPM_CONFIG_LOGS_DIR=decoy-NPM-logs \
      npm_config_cache=decoy-cache npm_config_userconfig=decoy-rc npm_config_prefix=decoy-prefix Npm_Config_Mixed=decoy-mixed PATH="$MODELDIR:$PATH" PI_MODEL_LOG="$MLOG" \
      bash "$ENGINE" --home "$H" </dev/null 2>&1); RC=$?
CALLS=$(wc -l < "$MLOG" | tr -d ' ')
[ "${CALLS:-0}" -ge 2 ] && ok "T19 the modelled pi was called ($CALLS time(s))" || nok "T19 modelled pi never called ($CALLS)"
BADA=$(cut -f2 "$MLOG" | grep -vxF "$H/.pi/agent" | head -n 2 | tr '\n' ' ')
eq "T19 every pi call used the asserted agent dir, never the caller's PI_CODING_AGENT_DIR" "" "$BADA"
eq "T19 the decoy agent dir stayed empty" "0" "$(find "$DECOYAGENT" -mindepth 1 | wc -l | tr -d ' ')"

# EVERY call is checked (a first-call-only check lets a per-call regression through; F-R3-3), and every
# case variant of the npm_config class is covered (E2), the compile-cache pin (E3) and the XDG class (E4).
# F-R4-2: column 3 is the NAME of EVERY variable matching ^npm_config_ (case-insensitive) that the pi call saw,
# so narrowing the scrub to one name (reviewer mutant EM2) leaves names behind and FAILs here.
eq "T19 fixture mode: EVERY npm_config_* name (any case: cache, userconfig, prefix, logs_dir, mixed) is unset on EVERY pi call" "" "$(cut -f3 "$MLOG" | grep -v '^$' | tr '\n' ' ')"
eq "T19 fixture mode: the caller's UPPERCASE NPM_CONFIG_* is unset on EVERY pi call (every case-variant)" "" "$(cut -f4 "$MLOG" | grep -v '^$' | tr '\n' ' ')"
eq "T19 NODE_DISABLE_COMPILE_CACHE=1 on EVERY pi call (node writes no compile cache under TMPDIR)" "" "$(cut -f5 "$MLOG" | grep -vx '1' | tr '\n' ' ')"
eq "T19 fixture mode: the sandbox's XDG_* location variables are unset on EVERY pi call" "" "$(cut -f6 "$MLOG" | grep -v '^$' | tr '\n' ' ')"

# ── T20 --settings: the agent dir pi sees is the directory of the asserted settings file ──
new_home h20
ALT=$SB/altagent; mkdir -p "$ALT"; printf '{}\n' > "$ALT/settings.json"
MLOG2=$SB/h20_model.log; : > "$MLOG2"
OUT=$(PATH="$MODELDIR:$PATH" PI_MODEL_LOG="$MLOG2" bash "$ENGINE" --home "$H" --settings "$ALT/settings.json" </dev/null 2>&1); RC=$?
[ "$(wc -l < "$MLOG2" | tr -d ' ')" -ge 2 ] && ok "T20 the modelled pi was called with --settings" || nok "T20 pi never called"
eq "T20 every pi call used the --settings directory, not <home>/.pi/agent" "" "$(cut -f2 "$MLOG2" | grep -vxF "$ALT" | head -n 2 | tr '\n' ' ')"
eq "T20 nothing was written under <home>/.pi/agent" "settings.json" "$(ls "$H/.pi/agent" | tr '\n' ' ' | sed 's/ $//')"

# ── T21 real mode (--home equal to the caller's HOME): the operator's npm settings are KEPT ──
new_home h21
MLOG3=$SB/h21_model.log; : > "$MLOG3"
OUT=$(HOME="$H" npm_config_logs_dir=keep-me PATH="$MODELDIR:$PATH" PI_MODEL_LOG="$MLOG3" bash "$ENGINE" --home "$H" </dev/null 2>&1); RC=$?
CALLS3=$(wc -l < "$MLOG3" | tr -d ' ')
[ "${CALLS3:-0}" -ge 2 ] && ok "T21 the modelled pi was called ($CALLS3 time(s))" || nok "T21 pi never called ($CALLS3)"
eq "T21 real mode keeps the caller's npm_config_* settings on EVERY pi call" "" "$(cut -f3 "$MLOG3" | grep -v 'npm_config_logs_dir' | tr '\n' ' ')"
eq "T21 real mode keeps the caller's XDG_* settings on EVERY pi call (the sandbox's four, none stripped)" "" "$(cut -f6 "$MLOG3" | grep -vxF "$XDG_CONFIG_HOME$XDG_DATA_HOME$XDG_CACHE_HOME$XDG_STATE_HOME" | tr '\n' ' ')"

# T21b (F-R4-5, reviewer mutant EM1): real mode is decided on the RESOLVED home, so a HOME given as a symlink
# or with a trailing slash that resolves to --home is still real mode (the operator's npm settings kept).
for variant in link slash; do
    new_home h21$variant
    case "$variant" in link) ln -s "$H" "$SB/homelink21"; HV="$SB/homelink21" ;; slash) HV="$H/" ;; esac
    MLOGV=$SB/h21$variant.log; : > "$MLOGV"
    OUT=$(HOME="$HV" npm_config_logs_dir=keep-me PATH="$MODELDIR:$PATH" PI_MODEL_LOG="$MLOGV" bash "$ENGINE" --home "$H" </dev/null 2>&1); RC=$?
    [ "$(wc -l < "$MLOGV" | tr -d ' ')" -ge 2 ] && ok "T21b($variant) the modelled pi was called" || nok "T21b($variant) pi never called"
    eq "T21b($variant) HOME that resolves to --home is real mode: npm_config_* kept on EVERY call" "" "$(cut -f3 "$MLOGV" | grep -v 'npm_config_logs_dir' | tr '\n' ' ')"
done

# ── T22 the sandbox itself held: nothing reached a guard stub, and no case gave the caller-home a .pi ──
eq "T22 no case reached a guard-stub CLI (pi/claude/kimi/opencode/npm/npx) — the sandbox PATH held" "0" "$(hh_guard_calls)"
case "$PATH" in "$HH_SB/guardbin:"*) ok "T22 the guard stubs are still first on PATH (an order regression would otherwise make the 0 above trivial)" ;; *) nok "T22 guardbin is not first on PATH" ;; esac
eq "T22 needle: a guard stub invoked on purpose IS counted (so 0 above is an observation)" "$(( $(hh_guard_calls) + 1 ))" "$( "$HH_SB/guardbin/pi" needle >/dev/null 2>&1; hh_guard_calls )"
eq "T22 no case created a .pi tree in the sandboxed caller home" "no" "$([ -e "$SB/callerhome/.pi" ] && echo yes || echo no)"

finish
