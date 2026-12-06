#!/usr/bin/env bash
# cm_constitution_auto_propagation_mutation_test.sh — paired §1.1 meta-test for
# cm_constitution_auto_propagation.sh (CM-CONSTITUTION-AUTO-PROPAGATION, §11.4.164).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves each check of the gate can FAIL, against fixtures built from the REAL
# hook and the REAL pull seam (copied into a scratch root, then broken in exactly
# one documented way). The real files are never modified (§11.4.84).
#
# Cases (golden):
#   G1 the shipped hook + seam, unmodified                    -> exit 0
#   G2 the hook is missing                                    -> exit 1
#   G3 the hook is not executable                             -> exit 1
#   G4 the hook does not parse                                -> exit 1
#   G5 the seam never invokes the hook (binding kept)         -> exit 1
#   G6 the seam discards the invocation's status              -> exit 1
#   G7 the pull seam is missing                               -> exit 1
#   G8 the hook loses its HELIX_HOOK_CAPABILITIES marker      -> exit 1
#   G9 the seam invokes but never binds HOOK                  -> exit 1
#
# Paired mutations (one-place mutant copies of the gate):
#   GM0 identity control                   -> every case passes unchanged
#   GM1 invocation check disabled          -> G5 must be caught
#   GM2 status-capture check disabled      -> G6 must be caught
#   GM3 exec-bit check disabled            -> G3 must be caught
#   GM4 binding check disabled             -> G9 must be caught
#   GM5 capability-marker check disabled   -> G8 must be caught
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_constitution_auto_propagation_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   CM_AUTO_PROP_GATE_UNDER_TEST  optional gate-path override (mutants only).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `PASS:` / `FAIL:` lines, then `SUMMARY pass=N fail=M`.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   A private `mktemp -d` (removed on exit). Read-only w.r.t. the repository.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp, grep, sed, cp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.164, §11.4.205, §11.4.108, §11.4.201(1)/(7)(b),
#   §11.4.18 (guide: docs/scripts/cm_constitution_auto_propagation.md).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or a mutation
#   failed · 2 environment error.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_AUTO_PROP_GATE_UNDER_TEST:-$HERE/cm_constitution_auto_propagation.sh}"
ROOT_REAL="$(cd "$HERE/../.." && pwd)"
HOOK_SRC="$ROOT_REAL/scripts/post_update_hook.sh"
SEAM_SRC="$ROOT_REAL/scripts/hooks/constitution-submodule-post-checkout"
command -v python3 >/dev/null 2>&1 || { echo "BLIND: python3 is required" >&2; exit 2; }
for f in "$GATE" "$HOOK_SRC" "$SEAM_SRC"; do
    [ -r "$f" ] || { echo "BLIND: required input not readable: $f" >&2; exit 2; }
done

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_auto_prop_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

base() { # base <dir> : the shipped hook + seam, unmodified
    local d="$1"
    mkdir -p "$d/scripts/hooks"
    cp "$HOOK_SRC" "$d/scripts/post_update_hook.sh"
    cp "$SEAM_SRC" "$d/scripts/hooks/constitution-submodule-post-checkout"
    chmod +x "$d/scripts/post_update_hook.sh"
}

# drop_line <file> <fixed-substring> : remove the first line containing the substring
drop_line() {
    python3 - "$1" "$2" <<'PY'
import sys
p, needle = sys.argv[1], sys.argv[2]
lines = open(p, encoding="utf-8", errors="surrogateescape").read().splitlines(keepends=True)
out, dropped = [], False
for ln in lines:
    if not dropped and needle in ln:
        dropped = True
        continue
    out.append(ln)
if not dropped:
    sys.stderr.write("needle not found: %r\n" % needle)
    sys.exit(2)
open(p, "w", encoding="utf-8", errors="surrogateescape").write("".join(out))
PY
}

fixture() { # fixture <dir> <mode>
    local d="$1" mode="$2"
    mkdir -p "$d"
    case "$mode" in
        shipped)   base "$d" ;;
        no-hook)   base "$d"; rm -f "$d/scripts/post_update_hook.sh" ;;
        no-exec)   base "$d"; chmod -x "$d/scripts/post_update_hook.sh" ;;
        bad-parse) base "$d"; printf 'if [\n' >> "$d/scripts/post_update_hook.sh" ;;
        no-invoke)
            base "$d"
            drop_line "$d/scripts/hooks/constitution-submodule-post-checkout" 'bash "$HOOK"' \
                || { bad "fixture no-invoke: invocation line not found"; return 1; }
            ;;
        no-status-capture)
            base "$d"
            drop_line "$d/scripts/hooks/constitution-submodule-post-checkout" '_rc=$?' \
                || { bad "fixture no-status-capture: capture line not found"; return 1; }
            ;;
        no-seam)   base "$d"; rm -f "$d/scripts/hooks/constitution-submodule-post-checkout" ;;
        no-marker)
            base "$d"
            drop_line "$d/scripts/post_update_hook.sh" 'HELIX_HOOK_CAPABILITIES:' \
                || { bad "fixture no-marker: marker line not found"; return 1; }
            ;;
        no-binding)
            base "$d"
            drop_line "$d/scripts/hooks/constitution-submodule-post-checkout" 'scripts/post_update_hook.sh"' \
                || { bad "fixture no-binding: binding line not found"; return 1; }
            ;;
        *) echo "BLIND: unknown fixture mode $mode" >&2; exit 2 ;;
    esac
}

expect() { # expect <case-id> <expected-rc> <mode> <gate>
    local id="$1" want="$2" mode="$3" gate="$4" d out rc
    d="$TMP/case_${id}_$(basename "$gate" .sh)"
    fixture "$d" "$mode" || { bad "${id}: fixture setup failed"; return; }
    out="$(bash "$gate" --root "$d" --quiet 2>&1)"; rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "${id} -> exit ${rc} as expected"
    else
        bad "${id} -> exit ${rc}, expected ${want} | out=[$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-200)]"
    fi
}

run_cases() {
    expect G1 0 shipped           "$1"
    expect G2 1 no-hook           "$1"
    expect G3 1 no-exec           "$1"
    expect G4 1 bad-parse         "$1"
    expect G5 1 no-invoke         "$1"
    expect G6 1 no-status-capture "$1"
    expect G7 1 no-seam           "$1"
    expect G8 1 no-marker         "$1"
    expect G9 1 no-binding        "$1"
}

echo "== the real gate =="
run_cases "$GATE"

echo "== paired mutations =="
mutate() { # mutate <name> <old> <new>  (old/new are short unique prefixes)
    local name="$1" old="$2" new="$3" m
    m="$TMP/mut_${name}.sh"
    if ! python3 - "$GATE" "$m" "$old" "$new" <<'PY'
import sys
src, dst, old, new = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
n = t.count(old)
if n != 1:
    sys.stderr.write("target occurs %d times (need exactly 1)\n" % n)
    sys.exit(2)
open(dst, "w", encoding="utf-8").write(t.replace(old, new))
PY
    then
        bad "mutation ${name} could not be applied"; return
    fi
    chmod +x "$m"
    local p0=$PASS f0=$FAIL
    run_cases "$m" > "$TMP/mut_${name}.out" 2>&1
    PASS=$p0; FAIL=$f0
    local mf
    mf="$(grep -c '^FAIL' "$TMP/mut_${name}.out" || true)"
    if [ "$name" = GM0_identity ]; then
        if [ "${mf:-0}" -eq 0 ]; then ok "GM0 identity control: an unmodified copy passes every case"
        else bad "GM0 identity control failed a case ($(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-140))"; fi
    elif [ "${mf:-0}" -gt 0 ]; then
        ok "MUTATION ${name} caught — ${mf} case(s) FAIL, first: $(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-140)"
    else
        bad "MUTATION ${name} SURVIVED — the check it disables is decorative"
    fi
}

mutate GM0_identity 'set -uo pipefail' 'set -uo pipefail'
mutate GM1_invocation_check_disabled 'fail "C7 the seam names' ': "C7 the seam names'
mutate GM2_status_capture_check_disabled '*) fail "C8 the line after' '*) : "C8 the line after'
mutate GM3_execbit_check_disabled 'fail "C2 scripts/post_update_hook.sh is not executable' ': "C2 scripts/post_update_hook.sh is not executable'
mutate GM4_binding_check_disabled 'fail "C6 the seam does not bind' ': "C6 the seam does not bind'
mutate GM5_marker_check_disabled 'fail "C4b scripts/post_update_hook.sh carries no' ': "C4b scripts/post_update_hook.sh carries no'

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
exit 1
