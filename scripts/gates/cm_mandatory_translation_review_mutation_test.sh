#!/usr/bin/env bash
# cm_mandatory_translation_review_mutation_test.sh — §1.1 paired mutation test for
# CM-MANDATORY-TRANSLATION-REVIEW.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1). The decisive mutation is the one this
# anchor exists for: strip the reviewer's fail-closed path so an unreachable
# provider could report PASS, and the gate MUST FAIL. Every mutation changes a
# CONDITION the gate asserts (D43), never an artefact it reads. A control needle
# proves the gate is not a blanket refuser: extending the provider registry and
# adding explanatory prose must still PASS. All work is in a disposable
# `mktemp -d` scratch tree.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_mandatory_translation_review_mutation_test.sh
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : `ok N — …` / `FAIL — …`, final summary
#   exit   : 0 all cases behaved · 1 a case behaved wrongly
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils, python3
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   gate: cm_mandatory_translation_review.sh · §1.1 · §11.4.201(1) · §11.4.252
set -uo pipefail

GATE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
GATE="$GATE_DIR/cm_mandatory_translation_review.sh"
[ -x "$GATE" ] || { echo "FAIL setup — gate not executable: $GATE"; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo "SKIP — python3 unavailable (gate BLINDs without it)"; exit 0; }

pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok $pass — $1"; }
bad() { fail=$((fail+1)); echo "FAIL — $1"; }

scratch=$(mktemp -d); trap 'rm -rf "${scratch:?}"' EXIT
# This harness points the gate at a fixture translation directory and at the explicitly-disabled
# declaration (CM_TRANSLATION_DIR=-) through the environment: a guarded override
# (scripts/lib/gate_env_override.sh) is honoured only under the test switch, which is what this is.
export HELIX_TEST_MODE=1

mk_driver() {
    mkdir -p "$(dirname "$1")"
    cat > "$1" <<'EOS'
#!/usr/bin/env bash
# per-language review driver — independent reviewer, strict JSON verdict
set -uo pipefail
REVIEW_PROVIDER="${REVIEW_PROVIDER:-groq}"
exec python3 "$(dirname "$0")/review_translation.py" --provider "$REVIEW_PROVIDER" "$@"
EOS
    chmod +x "$1"
}

mk_engine() { # mk_engine <path> [providers]
    local f="$1" n="${2:-2}"
    mkdir -p "$(dirname "$f")"
    {
        printf '#!/usr/bin/env python3\n"""independent translation reviewer."""\nimport json, os, sys, argparse\n'
        printf 'PROVIDERS = {\n'
        [ "$n" -ge 1 ] && printf '    "groq": ("https://api.groq.com/openai/v1/chat/completions", "GROQ_API_KEY", "llama-3.3-70b-versatile"),\n'
        [ "$n" -ge 2 ] && printf '    "mistral": ("https://api.mistral.ai/v1/chat/completions", "MISTRAL_API_KEY", "mistral-large-latest"),\n'
        printf '}\n'
        printf 'p = argparse.ArgumentParser()\np.add_argument("--provider", default=os.environ.get("REVIEW_PROVIDER", "groq"))\na = p.parse_args()\n'
        printf 'if a.provider not in PROVIDERS:\n    print(json.dumps({"verdict": "ERROR", "error": "unknown provider"}))\n    sys.exit(1)\n'
        printf 'url, keyenv, model = PROVIDERS[a.provider]\n'
        printf 'if not os.environ.get(keyenv):\n    print(json.dumps({"verdict": "ERROR", "error": "missing " + keyenv}))\n    sys.exit(1)\n'
        printf 'scores = {"accuracy": 5, "fluency": 5, "completeness": 5, "script_ok": True}\n'
        printf 'ok = all(scores[k] >= 4 for k in ("accuracy", "fluency", "completeness")) and scores["script_ok"]\n'
        printf 'print(json.dumps(dict(scores, verdict=("PASS" if ok else "FAIL"))))\n'
    } > "$f"
}

run() {
    local want="$1" label="$2" root="$3"; shift 3
    local out rc
    out=$(env "$@" "$GATE" --root "$root" 2>&1); rc=$?
    if [ "$rc" -eq "$want" ]; then ok "$label (rc=$rc)"; else
        bad "$label — expected rc=$want, got rc=$rc"; printf '%s\n' "$out" | sed 's/^/    /'; fi
}

run 3 "SKIP when CM_TRANSLATION_DIR=- (disabled is never a PASS)" "$scratch" CM_TRANSLATION_DIR=-

t1="$scratch/t1"
mk_driver "$t1/scripts/translation/review-translations.sh"
mk_engine "$t1/scripts/translation/review_translation.py" 2
run 0 "golden-good — driver + engine, two providers, closed verdict, fail-closed" "$t1"

# CONTROL NEEDLE: a third provider and extra prose must not trigger rejection.
mk_engine "$t1/scripts/translation/review_translation.py" 2
sed -i 's|^}$|    "cohere": ("https://api.cohere.com/v1/chat", "COHERE_API_KEY", "command-r-plus"),\n}|' \
    "$t1/scripts/translation/review_translation.py"
printf '\n# reviewer must be a DIFFERENT provider than the translator (§11.4.256(a))\n' \
    >> "$t1/scripts/translation/review_translation.py"
run 0 "control needle — a third provider and an extra comment do not trigger rejection" "$t1"

# MUTATION — the anchor's own failure mode: an unavailable reviewer reporting PASS.
t2="$scratch/t2"
mk_driver "$t2/scripts/translation/review-translations.sh"
mk_engine "$t2/scripts/translation/review_translation.py" 2
sed -i '/missing " + keyenv/d' "$t2/scripts/translation/review_translation.py"
run 1 "mutation fail-closed — missing API key no longer blocks (the PASS-bluff this anchor forbids)" "$t2"

# MUTATION — independence: a single provider makes a distinct reviewer impossible.
t3="$scratch/t3"
mk_driver "$t3/scripts/translation/review-translations.sh"
mk_engine "$t3/scripts/translation/review_translation.py" 1
run 1 "mutation independence — provider registry reduced to one member" "$t3"

# MUTATION — the closed verdict vocabulary.
t4="$scratch/t4"
mk_driver "$t4/scripts/translation/review-translations.sh"
mk_engine "$t4/scripts/translation/review_translation.py" 2
sed -i 's/"verdict": "ERROR"/"verdict": "PROBLEM"/g' "$t4/scripts/translation/review_translation.py"
run 1 "mutation verdict-vocabulary — ERROR value renamed out of the closed set" "$t4"

# MUTATION — runnability: the engine does not compile.
t5="$scratch/t5"
mk_driver "$t5/scripts/translation/review-translations.sh"
mk_engine "$t5/scripts/translation/review_translation.py" 2
printf '\ndef broken(:\n' >> "$t5/scripts/translation/review_translation.py"
run 1 "mutation compiles — reviewer engine has a syntax error" "$t5"

# MUTATION — presence: a driver with no engine reviews nothing.
t6="$scratch/t6"
mk_driver "$t6/scripts/translation/review-translations.sh"
run 1 "mutation presence — reviewer engine missing" "$t6"

run 0 "restore — compliant mechanism restored, gate PASSes again" "$t1"

echo "-----"
echo "mutation test: ${pass} passed, ${fail} failed"
[ "$fail" -eq 0 ] || exit 1
exit 0
