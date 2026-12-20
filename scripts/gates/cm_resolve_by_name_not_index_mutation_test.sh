#!/usr/bin/env bash
# cm_resolve_by_name_not_index_mutation_test.sh — §1.1 paired mutation test for
# CM-RESOLVE-BY-NAME-NOT-INDEX.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §1.1: the mutation must change the CONDITION the gate asserts and the gate
# must FAIL. The condition here is HOW a script selects a target, so each case
# builds a scratch tree of real shell/python files and runs the gate over it
# with `--root`. Nothing writes a ledger, registry or baseline.
#
# ── Cases ───────────────────────────────────────────────────────────────────
#   G1 by stable name  — serial lookup + list-only                 => exit 0
#   G2 positional tail — `adb devices | tail -n +2 | head -1`      => exit 1
#   G3 positional sed  — `adb devices | sed -n '2p'`               => exit 1
#   G4 positional awk  — `awk 'NR==2'` over the enumeration        => exit 1
#   G5 python index    — `[1:2]` on a parsed device list            => exit 1
#   G6 empty tree      — no scannable file (BLIND, never PASS)     => exit 2
#   G7 carrier files   — pattern only in the gate's own 2 files   => exit 0
#   G8 sibling copy    — same text at another path               => exit 1
#   G9 vendored carrier — own 2 files under constitution/scripts/gates => exit 0
#   G10 basename only  — same file name outside scripts/gates/     => exit 1
#   G11 parent dir only — same text at other/gates/<file> and at xscripts/gates/<file> => exit 1
#       (each is scanned: the carrier tail needs a whole `scripts` path segment; review r3 N7)
#   G12 carrier-path class (review r4) — the pattern at other/gates/<file>, xscripts/gates/<file>,
#       scripts/gates/x<file>, z/scripts/tools/<file>, constitution/xscripts/gates/<file> and
#       constitution/scripts/gates/x<file>, for BOTH
#       carrier file names (the gate and its mutation test) => 1. Each shape breaks one part of the tail
#       */scripts/gates/<file>: the `scripts` segment, its leading `/`, the whole file name, the `gates`
#       segment; kills CTR1 (`*/gates/<test>`) and the own mutants CTM1-CTM6 of the round (CTM4 also by G11b)
#   L1 LIVE            — the real repository                       => exit 0
#   M1 gate mutant     — the selector pattern neutered; G2 must stop failing
#
# ── Usage / Side-effects ────────────────────────────────────────────────────
#   cm_resolve_by_name_not_index_mutation_test.sh [--quiet]
#   Scratch trees under `mktemp -d`; the repository is READ only. bash, mktemp,
#   sed, python3. Parses clean under `bash -n`.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §1.1, §11.4.111, §11.4.200 (the flash-wrong-target forensic anchor),
#   §11.4.201(1), §11.4.201(6), §11.4.18 (guide:
#   docs/scripts/cm_resolve_by_name_not_index_mutation_test.md).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 every case behaved as required · 1 at least one did not.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
GATE_SRC="$HERE/cm_resolve_by_name_not_index.sh"
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1
[ -f "$GATE_SRC" ] || { echo "mutation test: gate missing at $GATE_SRC" >&2; exit 1; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_resolvename_mut.XXXXXX")" || exit 1
trap 'rm -rf -- "${WORK:?}"' EXIT

PASSN=0
FAILN=0
ok()  { PASSN=$((PASSN + 1)); [ "$QUIET" -eq 1 ] || echo "  ✅ $1"; }
bad() { FAILN=$((FAILN + 1)); echo "  ❌ $1"; }

run_gate() { # <root> [gate-path]
    local root="$1" gate="${2:-$GATE_SRC}"
    local rc=0
    "$gate" --root "$root" --quiet >"$WORK/out.txt" 2>&1 || rc=$?
    echo "$rc"
}

# ── G1 resolve by stable name ──────────────────────────────────────────────
R="$WORK/g1"; mkdir -p "$R"
cat > "$R/name.sh" <<'SH'
#!/usr/bin/env bash
adb devices
serial="$(adb devices | grep -w "$EXPECTED_SERIAL" | cut -f1)"
SH
rc="$(run_gate "$R")"
[ "$rc" = 0 ] && ok "G1 golden-good: list-only + serial-resolved selection => exit 0" \
    || bad "G1 golden-good: a lawful selection exited ${rc}, expected 0 — false-positive refusal (§11.4.201(1))"

# ── G2 positional tail|head ────────────────────────────────────────────────
R="$WORK/g2"; mkdir -p "$R"
cat > "$R/tailhead.sh" <<'SH'
#!/usr/bin/env bash
serial="$(adb devices | tail -n +2 | head -1 | cut -f1)"
SH
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G2 mutation: position 1 of the device list => exit 1" \
    || bad "G2 mutation: a positional selection exited ${rc}, expected 1 — the gate is decoration"
grep -q "tailhead.sh" "$WORK/out.txt" && ok "G2 names the offending file (tailhead.sh)" || bad "G2 did not name tailhead.sh"

# ── G3 positional sed ──────────────────────────────────────────────────────
R="$WORK/g3"; mkdir -p "$R"
cat > "$R/sedpos.sh" <<'SH'
#!/usr/bin/env bash
serial="$(adb devices | sed -n '2p' | cut -f1)"
SH
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G3 mutation: \`sed -n '2p'\` over the enumeration => exit 1" \
    || bad "G3 mutation: a sed-positional selection exited ${rc}, expected 1"

# ── G4 positional awk ──────────────────────────────────────────────────────
R="$WORK/g4"; mkdir -p "$R"
cat > "$R/awkpos.sh" <<'SH'
#!/usr/bin/env bash
serial="$(adb devices | awk 'NR==2 {print $1}')"
SH
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G4 mutation: \`awk 'NR==2'\` over the enumeration => exit 1" \
    || bad "G4 mutation: an awk-positional selection exited ${rc}, expected 1"

# ── G5 python positional index ─────────────────────────────────────────────
R="$WORK/g5"; mkdir -p "$R"
cat > "$R/pypos.py" <<'PY'
import subprocess
lines = subprocess.run(["adb", "devices"], capture_output=True, text=True).stdout.splitlines()[1:2]
target = lines[0].split("\t")[0]
PY
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G5 mutation: a python positional index over an enumeration result => exit 1 (the gate scans .py too)" \
    || bad "G5 mutation: a python positional index exited ${rc}, expected 1"

# ── G6 empty tree is BLIND ─────────────────────────────────────────────────
R="$WORK/g6"; mkdir -p "$R"
rc="$(run_gate "$R")"
[ "$rc" = 2 ] && ok "G6 empty tree: exit 2 (BLIND), never a vacuous PASS" \
    || bad "G6 empty tree: expected exit 2, got ${rc}"

# ── G7 the gate's own carrier files are set aside (golden-FALSE) ─────────────
# The gate and its paired test quote the forbidden pattern as needle/fixture
# text; a copy at exactly those two paths must not fail the gate.
R="$WORK/g7"; mkdir -p "$R/scripts/gates"
for f in cm_resolve_by_name_not_index.sh cm_resolve_by_name_not_index_mutation_test.sh; do
    printf '#!/usr/bin/env bash\nserial="$(adb devices | tail -n +2 | head -1 | cut -f1)"\n' >"$R/scripts/gates/$f"
done
printf '#!/usr/bin/env bash\nadb devices\n' >"$R/scripts/gates/other.sh"
rc="$(run_gate "$R")"
[ "$rc" = 0 ] && ok "G7 golden-FALSE: the pattern only in the gate's own two carrier files => exit 0" \
    || bad "G7 golden-FALSE: the gate's own carrier files exited ${rc}, expected 0 — self-match false refusal (§11.4.201(7)(a))"

# ── G8 the carrier exclusion is exact, not a directory or prefix ─────────────
R="$WORK/g8"; mkdir -p "$R/scripts/gates"
printf '#!/usr/bin/env bash\nserial="$(adb devices | tail -n +2 | head -1 | cut -f1)"\n' >"$R/scripts/gates/cm_resolve_by_name_not_index_copy.sh"
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G8 mutation: the same text at a sibling path => exit 1 (exclusion is exact)" \
    || bad "G8 mutation: a sibling copy of the pattern exited ${rc}, expected 1 — the carrier exclusion is too broad"

# ── G9 the carrier match also holds when the constitution is vendored ─────────
# A consumer scans its own root, where these two files sit under
# constitution/scripts/gates/ (review r2 of vehicle/gates-main F7).
R="$WORK/g9"; mkdir -p "$R/constitution/scripts/gates"
for f in cm_resolve_by_name_not_index.sh cm_resolve_by_name_not_index_mutation_test.sh; do
    printf '#!/usr/bin/env bash\nserial="$(adb devices | tail -n +2 | head -1 | cut -f1)"\n' >"$R/constitution/scripts/gates/$f"
done
printf '#!/usr/bin/env bash\necho ok\n' >"$R/other.sh"
rc="$(run_gate "$R")"
[ "$rc" = 0 ] && ok "G9 golden-FALSE: the pattern only in the gate's own two files under constitution/scripts/gates => exit 0" \
    || bad "G9 golden-FALSE: the vendored carrier files exited ${rc}, expected 0 — the carrier match is tied to one root layout"

# ── G10 a file that only shares the carrier's file name is still scanned ────
R="$WORK/g10"; mkdir -p "$R/tools"
printf '#!/usr/bin/env bash\nserial="$(adb devices | tail -n +2 | head -1 | cut -f1)"\n' >"$R/tools/cm_resolve_by_name_not_index.sh"
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G10 mutation: the same file name outside scripts/gates/ => exit 1 (the match is the path, not the name)" \
    || bad "G10 mutation: a same-named file outside scripts/gates exited ${rc}, expected 1 — the carrier match is too broad"

# ── G11 a carrier file name under a directory that is not a whole `scripts` segment is still scanned ──
# Review r3 of vehicle/gates-main (N7): the tail is */scripts/gates/<file>. Dropping the `scripts/` segment
# (CT1: */gates/<file>) or its leading `/` (CT2: *scripts/gates/<file>) would set these two copies aside.
R="$WORK/g11a"; mkdir -p "$R/other/gates"
printf '#!/usr/bin/env bash\nserial="$(adb devices | tail -n +2 | head -1 | cut -f1)"\n' >"$R/other/gates/cm_resolve_by_name_not_index.sh"
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G11a mutation: the same text at other/gates/cm_resolve_by_name_not_index.sh => exit 1 (a whole scripts/ segment is required)" \
    || bad "G11a mutation: other/gates/cm_resolve_by_name_not_index.sh exited ${rc}, expected 1 — the carrier tail matches any */gates/ directory"
R="$WORK/g11b"; mkdir -p "$R/xscripts/gates"
printf '#!/usr/bin/env bash\nserial="$(adb devices | tail -n +2 | head -1 | cut -f1)"\n' >"$R/xscripts/gates/cm_resolve_by_name_not_index.sh"
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G11b mutation: the same text at xscripts/gates/cm_resolve_by_name_not_index.sh => exit 1 (the scripts segment starts at a /)" \
    || bad "G11b mutation: xscripts/gates/cm_resolve_by_name_not_index.sh exited ${rc}, expected 1 — the carrier tail has no leading path boundary"

# ── G12 the carrier-path class: every alternative of is_carrier needs the WHOLE tail scripts/gates/<file> ──
# Review r4 of vehicle/gates-main: r3 pinned the tail for the gate's own file name only (G11), so a mutant
# that widened the mutation-test alternative alone (CTR1: */gates/<test>) survived. Each shape below is scanned.
for f in cm_resolve_by_name_not_index.sh cm_resolve_by_name_not_index_mutation_test.sh; do
    for p in "other/gates/$f" "xscripts/gates/$f" "scripts/gates/x$f" "z/scripts/tools/$f" "constitution/xscripts/gates/$f" "constitution/scripts/gates/x$f" "scripts/gates/$f.bash" "constitution/scripts/gates/$f.bash" "scripts/gates/$f.sh"; do  # review r5 F5: the END of the tail is pinned too (CRM4: a trailing * on the glob)
        k="$(printf '%s' "$p" | tr '/.' '__')"
        R="$WORK/g12_$k"; mkdir -p "$R/$(dirname "$p")"
        printf '#!/usr/bin/env bash\nserial="$(adb devices | tail -n +2 | head -1 | cut -f1)"\n' >"$R/$p"
        rc="$(run_gate "$R")"
        [ "$rc" = 1 ] && ok "G12 mutation: the pattern at $p => exit 1 (only the whole tail scripts/gates/$f is a carrier)" \
            || bad "G12 mutation: $p exited ${rc}, expected 1 — the carrier path glob for $f is too broad"
    done
done

# ── L1 LIVE ────────────────────────────────────────────────────────────────
rc=0
"$GATE_SRC" --root "$REPO" --quiet >"$WORK/live.txt" 2>&1 || rc=$?
[ "$rc" = 0 ] && ok "L1 live: the real repository PASSes (0 positional target selections)" \
    || bad "L1 live: the real repository exited ${rc}, expected 0"

# ── M1 gate mutant must be KILLED ──────────────────────────────────────────
MUT="$WORK/mutant.sh"
python3 - "$GATE_SRC" "$MUT" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
s = open(src).read()
s = s.replace('        if m and SELECTOR.search(line[m.end():]):', '        if False:')
open(dst, "w").write(s)
PY
chmod +x "$MUT"
R="$WORK/m1"; mkdir -p "$R"
cat > "$R/tailhead.sh" <<'SH'
#!/usr/bin/env bash
serial="$(adb devices | tail -n +2 | head -1 | cut -f1)"
SH
rc="$(run_gate "$R" "$MUT")"
if [ "$rc" = 2 ]; then
    ok "M1 gate mutant killed: removing the selector match trips the gate's own C0 control needle (exit 2 BLIND)"
elif [ "$rc" = 0 ]; then
    ok "M1 gate mutant killed: removing the selector match makes the planted violation pass (exit 0), so case G2 detects it"
else
    bad "M1 gate mutant: expected exit 2 (BLIND) or 0 (detected by G2), got ${rc}"
fi

echo "----------------------------------------------------------------------"
echo "SUMMARY $([ "$FAILN" -eq 0 ] && echo PASS || echo FAIL) pass=${PASSN} fail=${FAILN}"
[ "$FAILN" -eq 0 ] || exit 1
exit 0
