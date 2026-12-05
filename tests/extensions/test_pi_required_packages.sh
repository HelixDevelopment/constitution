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
eq "T2 the package really landed in settings.json" "npm:@pi-plugins/no-spinner" "$(pkgs_of "$S" | tail -n 1)"
after1=$(sha256sum "$S" | cut -d' ' -f1)
run_engine "$H"
eq "T3 a SECOND run is a no-op (exit 0)" 0 "$RC"
has "T3 the second run reports present, not installed" "RESULT npm:@pi-plugins/no-spinner present" "$OUT"
eq "T3 the second run leaves settings byte-identical (idempotent)" "$after1" "$(sha256sum "$S" | cut -d' ' -f1)"
eq "T3 nothing was appended twice" "3" "$(pkgs_of "$S" | wc -l | tr -d ' ')"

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
python3 - "$S" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p, encoding="utf-8"))
d["packages"].append("npm:pi-static-working-indicator")
json.dump(d, open(p, "w", encoding="utf-8"), indent=2)
PY
run_engine "$H" --check
eq "T8 the ALTERNATE member satisfies the group (nothing missing)" 0 "$RC"
has "T8 the group is satisfied by the alternate, not both" "satisfied=1" "$OUT"
hasnt "T8 the authoritative package is not demanded on top" "missing=1" "$OUT"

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

finish
