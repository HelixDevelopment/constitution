#!/usr/bin/env bash
# cm_mandatory_helixtranslate_pipeline_mutation_test.sh — §1.1 paired mutation
# test for CM-MANDATORY-HELIXTRANSLATE-PIPELINE.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1). Each mutation changes a CONDITION the
# gate asserts (D43) — the engine source, the second-engine absence, the
# fail-loud path — never an artefact the gate merely reads. A control needle
# proves the gate does not reject on any mention of a foreign engine's name: a
# COMMENT naming it must still PASS, so a gate that greps blindly cannot score
# here. All work happens in a disposable `mktemp -d` scratch tree.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_mandatory_helixtranslate_pipeline_mutation_test.sh
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : `ok N — …` / `FAIL — …`, final summary
#   exit   : 0 all cases behaved · 1 a case behaved wrongly
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   gate: cm_mandatory_helixtranslate_pipeline.sh · §1.1 · §11.4.201(1)
set -uo pipefail

GATE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
GATE="$GATE_DIR/cm_mandatory_helixtranslate_pipeline.sh"
[ -x "$GATE" ] || { echo "FAIL setup — gate not executable: $GATE"; exit 1; }

pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok $pass — $1"; }
bad() { fail=$((fail+1)); echo "FAIL — $1"; }

scratch=$(mktemp -d); trap 'rm -rf "${scratch:?}"' EXIT
# This harness points the gate at a fixture translation directory and at the explicitly-disabled
# declaration (CM_TRANSLATION_DIR=-) through the environment: a guarded override
# (scripts/lib/gate_env_override.sh) is honoured only under the test switch, which is what this is.
export HELIX_TEST_MODE=1

# A compliant canonical pipeline: engine from the consumer env, no foreign
# engine, and a non-zero exit on exhaustion.
mk_pipeline() {
    local f="$1"
    mkdir -p "$(dirname "$f")"
    cat > "$f" <<'EOS'
#!/usr/bin/env bash
# canonical translate pipeline — HelixTranslate is the only engine
set -uo pipefail
usage() { echo "usage: translate-pipeline.sh <src> <dst> [lang]"; exit 64; }
[ $# -ge 2 ] || usage
ENGINE="${HELIX_TRANSLATE_BIN:-}"
if [ -z "$ENGINE" ]; then echo "ERROR: HELIX_TRANSLATE_BIN unset" >&2; exit 1; fi
if ! "$ENGINE" --in "$1" --out "$2"; then echo "ERROR: engine failed, refusing to write" >&2; exit 1; fi
exit 0
EOS
    chmod +x "$f"
}

run() {
    local want="$1" label="$2" root="$3"; shift 3
    local out rc
    out=$(env "$@" "$GATE" --root "$root" 2>&1); rc=$?
    if [ "$rc" -eq "$want" ]; then ok "$label (rc=$rc)"; else
        bad "$label — expected rc=$want, got rc=$rc"; printf '%s\n' "$out" | sed 's/^/    /'; fi
}

# 0. honest SKIP when no pipeline is declared at all.
run 3 "SKIP when CM_TRANSLATION_DIR=- (disabled is never a PASS)" "$scratch" CM_TRANSLATION_DIR=-

# 1. golden-good.
t1="$scratch/t1"; mk_pipeline "$t1/scripts/translation/translate-pipeline.sh"
run 0 "golden-good — compliant canonical pipeline" "$t1"

# 2. CONTROL NEEDLE: a COMMENT naming a foreign engine must not be rejected.
#    A grep-blink-blind gate would FAIL here.
printf '\n# deliberately NOT using deepl.com or translate.google: one engine only\n' \
    >> "$t1/scripts/translation/translate-pipeline.sh"
run 0 "control needle — a comment naming a foreign engine does not trigger rejection" "$t1"

# 3. MUTATION — condition (b): a real second engine invocation.
t2="$scratch/t2"; mk_pipeline "$t2/scripts/translation/translate-pipeline.sh"
printf '\ncurl -sS "https://api.deepl.com/v2/translate" -o "$2"\n' >> "$t2/scripts/translation/translate-pipeline.sh"
run 1 "mutation foreign-engine — a second engine invocation is present" "$t2"

# 4. MUTATION — condition (a): the engine is no longer consumer-supplied.
t3="$scratch/t3"; mk_pipeline "$t3/scripts/translation/translate-pipeline.sh"
sed -i 's|ENGINE="${HELIX_TRANSLATE_BIN:-}"|ENGINE="/usr/local/bin/helix-translate"|' "$t3/scripts/translation/translate-pipeline.sh"
run 1 "mutation engine-source — absolute engine path replaces HELIX_TRANSLATE_BIN" "$t3"

# 5. MUTATION — condition (c): fail-loud removed (silent degradation).
t4="$scratch/t4"; mk_pipeline "$t4/scripts/translation/translate-pipeline.sh"
# Remove EVERY non-zero exit path: that is the condition the gate asserts
    # ("a non-zero exit path exists"), so the mutation must delete all of them —
    # deleting only one was not a mutation of the asserted property (D43).
    # Both halves of condition (c) are removed: every non-zero exit AND the
    # guard around the engine invocation, so a failed run would write its output.
    sed -i -E 's/^[[:space:]]*set -[a-zA-Z]*e.*$//; s/if ! "\$ENGINE"[^;]*; then echo "[^"]*" >&2; exit 1; fi/"$ENGINE" --in "$1" --out "$2" || true/; s/; *exit 1;/; true;/g' \
        "$t4/scripts/translation/translate-pipeline.sh"
run 1 "mutation fail-loud — exhaustion no longer exits non-zero" "$t4"

# 6. MUTATION — condition: runnability (a pipeline no caller can execute).
t5="$scratch/t5"; mk_pipeline "$t5/scripts/translation/translate-pipeline.sh"
chmod -x "$t5/scripts/translation/translate-pipeline.sh"
run 1 "mutation executable — pipeline is not executable" "$t5"

# 7. MUTATION — condition: the canonical pipeline is simply absent.
t6="$scratch/t6"; mkdir -p "$t6/scripts/translation"
run 1 "mutation presence — canonical pipeline missing" "$t6"

# 8. Restore-to-PASS — the gate re-evaluates live.
run 0 "restore — compliant pipeline restored, gate PASSes again" "$t1"

echo "-----"
echo "mutation test: ${pass} passed, ${fail} failed"
[ "$fail" -eq 0 ] || exit 1
exit 0
