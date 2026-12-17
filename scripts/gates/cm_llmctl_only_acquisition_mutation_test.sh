#!/usr/bin/env bash
# §1.1 paired mutation test for cm_llmctl_only_acquisition.sh (§11.4.277(C)).
# Each case mutates the CONDITION the gate asserts (an invocation exists / does not)
# inside a temp scan-root; the gate's own text is never edited.
set -uo pipefail
GATE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/cm_llmctl_only_acquisition.sh"
TMP="$(mktemp -d)"; trap 'rm -rf "${TMP:?}"' EXIT
pass=0; fail=0
check() { # name expected_rc dir
    local name="$1" want="$2" dir="$3" out rc
    out="$(bash "$GATE" --scan-root "$dir" 2>&1)"; rc=$?
    if [ "$rc" = "$want" ]; then pass=$((pass+1)); printf 'ok   %-42s rc=%s | %s\n' "$name" "$rc" "$(printf '%s' "$out" | tail -1)"
    else fail=$((fail+1)); printf 'FAIL %-42s rc=%s want=%s\n%s\n' "$name" "$rc" "$want" "$out"; fi
}
mk() { mkdir -p "$TMP/$1"; }

mk c1; printf '#!/bin/bash\nllmctl start vision\n' > "$TMP/c1/ok.sh"
check "llmctl-only launch (PASS baseline)" 0 "$TMP/c1"

mk c2; printf '#!/bin/bash\nllama-server -m /models/x.gguf\n' > "$TMP/c2/bad.sh"
check "ad-hoc llama-server launch -> FAIL" 1 "$TMP/c2"

mk c3; printf '#!/usr/bin/env python3\nimport subprocess\nsubprocess.run(["llama-cli","-m","m.gguf"])\n' > "$TMP/c3/bad.py"
check "launcher as subprocess argv -> FAIL" 1 "$TMP/c3"

mk c4; printf '#!/bin/bash\ncurl -LO https://example.invalid/model.gguf\n' > "$TMP/c4/dl.sh"
check "manual model download -> FAIL" 1 "$TMP/c4"

mk c5
printf '#!/bin/bash\necho "llama-server is forbidden outside llmctl"\n' > "$TMP/c5/carrier.sh"
printf '#!/usr/bin/env python3\nNOTE = "never call llama-cli directly"\n' > "$TMP/c5/carrier.py"
check "golden-FALSE mentions only (carrier)" 0 "$TMP/c5"

mk c6
check "empty tree -> SKIP not PASS" 3 "$TMP/c6"

mk c7/submodules/llmctl; printf '#!/bin/bash\nllama-server -m m.gguf\n' > "$TMP/c7/submodules/llmctl/run.sh"
printf '#!/bin/bash\nllmctl start vision\n' > "$TMP/c7/ok.sh"
check "vendored llmctl exempt" 0 "$TMP/c7"

mk c8; printf '#!/bin/bash\nprintf %s\\n '"'"'subprocess.run(["llama-cli","-m","x"])'"'"' > /tmp/fixture.py\n' > "$TMP/c8/gen.sh"
check "printf payload writing a fixture (carrier)" 0 "$TMP/c8"

printf '\n%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
