#!/usr/bin/env bash
# cm_extension_declaration_complete_mutation_test.sh — §1.1 paired mutation test
# for CM-EXTENSION-DECLARATION-COMPLETE.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Proves the extension-declaration gate is LOAD-BEARING rather than decoration
#   (§1.1). A gate whose mutants all survive is a wish, not an enforcement: each
#   invariant the gate claims must be observably DESTROYED by a mutation of the
#   thing it guards, and the gate must otherwise not fire (a guard that fails
#   everything is the §11.4.201(1) false-positive FAIL-bluff).
#
#   The cases, one mutant each, in the gate's own vocabulary:
#     T1  golden-GOOD, nothing mutated                 → PASS  (exit 0)
#     T2  a REQUIRED package physically removed        → DECLARED-NOT-INSTALLED
#     T3  an installed package's declaration removed   → INSTALLED-NOT-DECLARED
#     T4  the in-tree extension un-wired               → IN-TREE-EXTENSION-NOT-WIRED
#     T5  an exemption whose reason is stripped        → UNEARNED-EXEMPTION
#     T6  a group whose only member is an uninstalled alternate → GROUP-UNSATISFIED
#     T7  the npm manifest deleted, node_modules kept  → BLIND (exit 2, not 0)
#     T8  settings.json malformed                      → BLIND (exit 2, not 0)
#     T9  the in-tree source directory removed         → PASS  (nothing owed — the
#         latent-binding false-positive guard: a host with no in-tree extension must
#         NOT be failed for it)
#     T10 no Pi at all under the fixture home          → SKIP  (exit 3, never 0)
#     T11 restore the golden fixture                   → PASS  (the gate re-reads
#         the live state; it is not stuck on a previous verdict)
#     T12 an `external` package absent WITH its reason → PASS  (the exemption guard)
#     T13 nothing installed at all, so no needle exists      → BLIND (exit 2: an
#         absence with no needle is a FALSE-NULL, never a clean zero)
#     T14 a declared `optional` package absent              → PASS  (the class
#         tolerates a package whose installable form is still landing)
#     T15 a declared PATH source whose directory is absent  → PASS  citing
#         `source-absent` (the declaration is complete before the source lands)
#     T16 a declared PATH source present but un-wired       → IN-TREE-EXTENSION-NOT-WIRED
#         (the pi-msub shape: the source is in the tree, the host loads it from nowhere)
#
#   Why a fixture tree and not the real host: the mutants destroy an install tree,
#   a settings file and a declaration. Doing that to the operator's real ~/.pi is
#   forbidden (§11.4.287), and a test that mutated the real declaration would be a
#   second, drifting source of truth. Every case runs in a disposable mktemp -d
#   (§11.4.84 — never the working tree) and the gate is pointed at it with
#   --home/--root/--required-file/--packages-file, which is exactly how a consumer
#   overrides DATA (§11.4.35).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/gates/cm_extension_declaration_complete_mutation_test.sh
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `MUTATION-TEST: ...` per case; a `MUTATION-TEST: RESULT killed=K survived=S`
#   summary; the gate's own output for any case that behaved unexpectedly.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0  every case behaved as required — every mutant killed, no false refusal
#   1  at least one case did NOT behave as required (the gate is decoration)
#   2  the gate under test is missing (a paired test with no gate proves nothing)
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   one mktemp -d scratch tree, removed on exit; nothing outside it is written.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash >= 4.2, coreutils, python3 (for the JSON fixtures the gate reads).
#   Parses clean under `bash -n` (§11.4.67).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   scripts/gates/cm_extension_declaration_complete.sh (the gate under test) ·
#   §1.1 (mutation-paired gates) · §11.4.201(1) (a false refusal is a bluff too,
#   hence T9/T12) · §11.4.201(6) (a blind instrument is never a pass, hence T7/T8/T13)
#   · §11.4.273 (the gate's own control needles are exercised incidentally: every
#   FAIL case also proves the needles fired, because a needle-blind run exits 2
#   with VERDICT:BLIND and would not cite the expected reason) · §11.4.287 (never
#   mutate the real home).
#   Docs: docs/scripts/cm_extension_declaration_complete_mutation_test.md
# Classification: universal (§11.4.17).
set -uo pipefail

SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
GATE="$SELF_DIR/cm_extension_declaration_complete.sh"

[ -f "$GATE" ] || { echo "MUTATION-TEST: the gate under test is missing: $GATE" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "MUTATION-TEST: python3 is required to build the JSON fixtures" >&2; exit 2; }

SCRATCH=$(mktemp -d) || { echo "MUTATION-TEST: cannot create a scratch tree" >&2; exit 2; }
trap 'rm -rf -- "${SCRATCH:?}"' EXIT

KILLED=0
SURVIVED=0
OUT="$SCRATCH/gate.out"
TAB=$(printf '\t')

note() { printf 'MUTATION-TEST: %s\n' "$*"; }

# ── the golden-GOOD fixture ─────────────────────────────────────────────────
# A self-consistent host: two declared packages installed and registered, one
# reasoned `external` row for a package that is absent, one in-tree extension
# wired as a Pi package. Nothing here is a stub of the SYSTEM under test — the
# gate reads real files, a real directory tree and real JSON (§11.4.289).
build_fixture() {
    rm -rf -- "${SCRATCH:?}/home" "${SCRATCH:?}/root"
    mkdir -p "$SCRATCH/home/.pi/agent/npm/node_modules" \
             "$SCRATCH/home/.pi/agent/extensions" \
             "$SCRATCH/root/scripts/agent_extensions"

    # installed tree: two packages present, matching the declaration below
    mkdir -p "$SCRATCH/home/.pi/agent/npm/node_modules/@pi-plugins/no-spinner" \
             "$SCRATCH/home/.pi/agent/npm/node_modules/pi-msub-fixture"
    printf '{"name":"@pi-plugins/no-spinner","version":"0.1.0"}\n' \
        > "$SCRATCH/home/.pi/agent/npm/node_modules/@pi-plugins/no-spinner/package.json"
    printf '{"name":"pi-msub-fixture","version":"1.0.0"}\n' \
        > "$SCRATCH/home/.pi/agent/npm/node_modules/pi-msub-fixture/package.json"

    # (b) the npm manifest: the direct-dependency set
    cat > "$SCRATCH/home/.pi/agent/npm/package.json" <<'JSON'
{
  "name": "pi-extensions",
  "private": true,
  "dependencies": {
    "@pi-plugins/no-spinner": "^0.1.0"
  }
}
JSON

    # (c) the registered surface
    cat > "$SCRATCH/home/.pi/agent/settings.json" <<'JSON'
{
  "theme": "dark",
  "packages": [
    "npm:@pi-plugins/no-spinner",
    "npm:pi-msub-fixture"
  ]
}
JSON

    # (a) the declarations
    cat > "$SCRATCH/root/scripts/agent_extensions/pi_required_packages.tsv" <<TSV
# fixture: required-package declaration
npm:@pi-plugins/no-spinner${TAB}required${TAB}working-indicator${TAB}fixture-defect${TAB}fixture reason: this required row is the golden-good baseline
TSV
    cat > "$SCRATCH/root/scripts/agent_extensions/host_pi_packages.tsv" <<TSV
# fixture: package inventory declaration
npm:pi-msub-fixture${TAB}multi-subscription${TAB}authoritative${TAB}-${TAB}fixture reason: the in-tree extension under test, wired as a Pi package
npm:absent-external${TAB}-${TAB}external${TAB}-${TAB}fixture reason: consumer-owned and legitimately absent on this host
TSV

    # an in-tree extension SOURCE the host loads as a package (pi-msub-fixture)
    mkdir -p "$SCRATCH/root/scripts/agent_extensions/pi-msub-fixture"
    printf '{"name":"pi-msub-fixture","version":"1.0.0"}\n' \
        > "$SCRATCH/root/scripts/agent_extensions/pi-msub-fixture/package.json"
}

run_gate() {
    bash "$GATE" \
        --root "$SCRATCH/root" \
        --home "$SCRATCH/home" \
        --settings "$SCRATCH/home/.pi/agent/settings.json" \
        --npm-manifest "$SCRATCH/home/.pi/agent/npm/package.json" \
        --node-modules "$SCRATCH/home/.pi/agent/npm/node_modules" \
        --extensions-dir "$SCRATCH/home/.pi/agent/extensions" \
        --required-file "$SCRATCH/root/scripts/agent_extensions/pi_required_packages.tsv" \
        --packages-file "$SCRATCH/root/scripts/agent_extensions/host_pi_packages.tsv" \
        --in-tree-dir "$SCRATCH/root/scripts/agent_extensions" >"$OUT" 2>&1
}

# expect_exit <label> <expected-code> [<cited-reason>]
# A case is KILLED when the gate returns exactly <expected-code> and (when a
# reason is named) cites it. A mutation that leaves the gate green SURVIVED; a
# gate that fires for the wrong reason is not load-bearing either.
expect_exit() {
    local label=$1 want=$2 cite=${3:-} got
    run_gate; got=$?
    if [ "$got" -ne "$want" ]; then
        note "$label SURVIVED — expected exit $want, got $got — gate output:"
        sed 's/^/    | /' "$OUT"
        SURVIVED=$((SURVIVED + 1))
        return 1
    fi
    if [ -n "$cite" ] && ! grep -qF -- "$cite" "$OUT"; then
        note "$label SURVIVED — exit $want but did NOT cite '$cite' — gate output:"
        sed 's/^/    | /' "$OUT"
        SURVIVED=$((SURVIVED + 1))
        return 1
    fi
    note "$label killed (exit $want${cite:+, cited $cite})"
    KILLED=$((KILLED + 1))
    return 0
}

# ── T1: golden-GOOD ─────────────────────────────────────────────────────────
build_fixture
expect_exit "T1 golden-GOOD (declared = installed = registered, in-tree wired)" 0

# ── T2: a REQUIRED package is removed from the INSTALL ──────────────────────
# The declaration still promises it; the host no longer carries it. This is the
# capability-absent state the declaration exists to prevent.
rm -rf -- "${SCRATCH:?}/home/.pi/agent/npm/node_modules/@pi-plugins/no-spinner"
expect_exit "T2 mutant (required package physically uninstalled)" 1 "DECLARED-NOT-INSTALLED"
build_fixture

# ── T3: an INSTALLED package is removed from the DECLARATION ────────────────
# The direction a prior audit found missing: installed, loadable, recorded
# nowhere — how lumen-pi-extension and @juicesharp/rpiv-todo stayed invisible.
grep -v '^npm:pi-msub-fixture' "$SCRATCH/root/scripts/agent_extensions/host_pi_packages.tsv" \
    > "$SCRATCH/host.tmp" && mv "$SCRATCH/host.tmp" "$SCRATCH/root/scripts/agent_extensions/host_pi_packages.tsv"
expect_exit "T3 mutant (installed package's declaration row removed)" 1 "INSTALLED-NOT-DECLARED"
build_fixture

# ── T4: the in-tree extension is un-wired ───────────────────────────────────
# Source ships in the Constitution, host loads it from nowhere (§11.4.108).
python3 - "$SCRATCH/home/.pi/agent/settings.json" <<'PY'
import json,sys
p=sys.argv[1]
d=json.load(open(p))
d["packages"]=[x for x in d["packages"] if "pi-msub-fixture" not in x]
json.dump(d,open(p,"w"),indent=2)
PY
expect_exit "T4 mutant (in-tree extension un-wired from settings.json)" 1 "IN-TREE-EXTENSION-NOT-WIRED"
build_fixture

# ── T5: an exemption whose reason is stripped ───────────────────────────────
# An `external` row may be absent ONLY because the row says why (§11.4.201: the
# exemption is a real condition, not a silent hole). Blank the reason and the
# absence becomes unexplained.
python3 - "$SCRATCH/root/scripts/agent_extensions/host_pi_packages.tsv" <<'PY'
import sys
p=sys.argv[1]
rows=[l.rstrip("\n") for l in open(p)]
out=[]
for r in rows:
    if r.startswith("npm:absent-external"):
        f=r.split("\t"); f[4]=""          # strip the reason, keep the row
        r="\t".join(f)
    out.append(r)
open(p,"w").write("\n".join(out)+"\n")
PY
expect_exit "T5 mutant (exemption reason stripped)" 1 "UNEARNED-EXEMPTION"
build_fixture

# ── T6: a group satisfied only by an absent alternate ───────────────────────
# `alternate` is never independently required, but the GROUP must have an
# installed member — otherwise the remedy the declaration records does not exist.
cat >> "$SCRATCH/root/scripts/agent_extensions/pi_required_packages.tsv" <<TSV
npm:never-installed-alternate${TAB}alternate${TAB}orphan-group${TAB}fixture-defect${TAB}fixture reason: an alternate whose group has no installed member
TSV
expect_exit "T6 mutant (alternate-only group with no installed member)" 1 "GROUP-UNSATISFIED"
build_fixture

# ── T7: the npm manifest is gone while the install tree exists ──────────────
# The direct-dependency set cannot be enumerated. Absence of evidence must never
# read as a clean surface: BLIND, never 0 (§11.4.201(4)/(6)).
rm -f -- "$SCRATCH/home/.pi/agent/npm/package.json"
expect_exit "T7 mutant (npm manifest deleted, node_modules kept)" 2 "VERDICT:BLIND"
build_fixture

# ── T8: settings.json is malformed ──────────────────────────────────────────
printf '{ not json\n' > "$SCRATCH/home/.pi/agent/settings.json"
expect_exit "T8 mutant (settings.json malformed)" 2 "VERDICT:BLIND"
build_fixture

# ── T9: no in-tree extension source at all ──────────────────────────────────
# FALSE-POSITIVE GUARD (§11.4.201(1)): a host that ships no custom extension has
# nothing to wire, and failing it would be a FAIL-bluff. The discovery needle is
# what makes this zero trustworthy.
rm -rf -- "${SCRATCH:?}/root/scripts/agent_extensions/pi-msub-fixture"
python3 - "$SCRATCH/home/.pi/agent/settings.json" <<'PY'
import json,sys
p=sys.argv[1]
d=json.load(open(p))
d["packages"]=[x for x in d["packages"] if "pi-msub-fixture" not in x]
json.dump(d,open(p,"w"),indent=2)
PY
grep -v '^npm:pi-msub-fixture' "$SCRATCH/root/scripts/agent_extensions/host_pi_packages.tsv" \
    > "$SCRATCH/host.tmp" && mv "$SCRATCH/host.tmp" "$SCRATCH/root/scripts/agent_extensions/host_pi_packages.tsv"
expect_exit "T9 no in-tree extension source (must NOT be failed for it)" 0
build_fixture

# ── T10: no Pi install on this host at all ──────────────────────────────────
# LATENT BINDING (§11.4.96): SKIP, and a SKIP is never a pass (exit 3, not 0).
rm -rf -- "${SCRATCH:?}/home/.pi"
expect_exit "T10 no Pi install under the home (latent binding)" 3 "VERDICT:SKIP"
build_fixture

# ── T11: restore ────────────────────────────────────────────────────────────
expect_exit "T11 restore golden-GOOD (the gate re-reads live state)" 0

# ── T12: an EXTERNAL package absent WITH its reason ─────────────────────────
# FALSE-POSITIVE GUARD (§11.4.201(1)): a declared consumer-owned package that is
# legitimately absent must NOT fail the gate — the exemption has to be real, or
# the gate blocks work it has no business blocking.
expect_exit "T12 external package absent with its reason (must NOT fail)" 0

# ── T13: nothing installed at all — so an absence has no needle ─────
# CONTROL-NEEDLE GUARD (§11.4.273 (7)(b), the gate's requirement 6): with an
# intact manifest and an EMPTY install tree there is no known-present package to
# prove the reader can see, and "nothing is installed" is bit-for-bit the same
# reading as "the reader is blind". The gate MUST say BLIND rather than report a
# clean zero — and it must not silently downgrade to a confident
# DECLARED-NOT-INSTALLED verdict either, because with no needle installation is
# simply not determinable by this instrument (§11.4.201(6)).
build_fixture
rm -rf -- "${SCRATCH:?}/home/.pi/agent/npm/node_modules/@pi-plugins/no-spinner" \
         "${SCRATCH:?}/home/.pi/agent/npm/node_modules/pi-msub-fixture"
expect_exit "T13 nothing installed (no needle available — absence unprovable)" 2 "B1 NEEDLE-OR-SOURCE-BLIND"
build_fixture

# ── T14: a declared `optional` package that is absent ─────────────────
# The class exists for a package that must ship with the Constitution while its
# installable form is still landing. Counting it required would be the
# §11.4.201(1) false refusal the class exists to prevent — and this case fails the
# moment that de-escalation stops being honoured.
build_fixture
cat >> "$SCRATCH/root/scripts/agent_extensions/pi_required_packages.tsv" <<TSV
npm:optional-not-yet-installable${TAB}optional${TAB}landing-form${TAB}fixture-defect${TAB}fixture reason: an optional package whose installable form is still landing
TSV
expect_exit "T14 declared optional package absent (must NOT fail)" 0
build_fixture

# ── T15: a declared PATH source whose directory is not in this checkout ────
# §11.4.3 SKIP-with-reason: the declaration is COMPLETE before the source lands,
# and it must say so (`source-absent`), not fail and not stay silent.
cat >> "$SCRATCH/root/scripts/agent_extensions/pi_required_packages.tsv" <<TSV
scripts/agent_extensions/not-yet-landed${TAB}required${TAB}landing-source${TAB}fixture-defect${TAB}fixture reason: a declared source directory that has not landed yet
TSV
expect_exit "T15 declared path source absent (SKIP source-absent, not FAIL)" 0 "source-absent"
build_fixture

# ── T16: a declared PATH source that is PRESENT but un-wired ───────────────
# The pi-msub shape, and the reason `optional` must not excuse it: the source is
# in the tree, so "the installable form is still landing" is no longer true — the
# host loading it from nowhere is §11.4.108 source-present-runtime-absent.
python3 - "$SCRATCH/root/scripts/agent_extensions/host_pi_packages.tsv" <<'PY'
import sys
p=sys.argv[1]
out=[]
for r in open(p):
    if r.startswith("npm:pi-msub-fixture"):
        f=r.rstrip("\n").split("\t")
        f[0]="scripts/agent_extensions/pi-msub-fixture"   # npm row -> PATH row
        r="\t".join(f)+"\n"
    out.append(r)
open(p,"w").write("".join(out))
PY
python3 - "$SCRATCH/home/.pi/agent/settings.json" <<'PY'
import json,sys
p=sys.argv[1]
d=json.load(open(p))
d["packages"]=[x for x in d["packages"] if "pi-msub-fixture" not in x]
json.dump(d,open(p,"w"),indent=2)
PY
expect_exit "T16 declared path source present but un-wired" 1 "IN-TREE-EXTENSION-NOT-WIRED"
build_fixture

# ── summary ─────────────────────────────────────────────────────────────────
note "RESULT killed=$KILLED survived=$SURVIVED"
if [ "$SURVIVED" -ne 0 ]; then
    note "the gate is DECORATION for $SURVIVED case(s) — a surviving mutant is a bluff gate (§1.1)"
    exit 1
fi
if [ "$KILLED" -lt 16 ]; then
    note "only $KILLED/16 cases ran — an incomplete suite is not a passing one"
    exit 1
fi
note "every mutant killed; the gate refuses the real drift and does not refuse a clean host"
exit 0
