#!/usr/bin/env bash
# §1.1 paired mutation test for cm_constitution_extensions_auto_wired.sh (§11.4.228(D)).
# Each case mutates the ASSERTED CONDITION — is the platform skill wired BY REFERENCE —
# in a temp repo tree; the gate source is never edited.
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="$G/cm_constitution_extensions_auto_wired.sh"
TMP="$(mktemp -d)"; trap 'rm -rf "${TMP:?}"' EXIT
pass=0; fail=0
build() { local d="$1"
    mkdir -p "$d/skills/alpha" "$d/.claude/skills" "$d/.opencode/skills"
    printf -- '---\nname: alpha\n---\n' > "$d/skills/alpha/SKILL.md"
    ln -sfn "$(cd "$d" && pwd)/skills/alpha" "$d/.claude/skills/alpha"
    ln -sfn ../../skills/alpha "$d/.opencode/skills/alpha"; }
check() { local name="$1" want="$2" root="$3" out rc
    out="$(bash "$GATE" --root "$root" 2>&1)"; rc=$?
    if [ "$rc" = "$want" ]; then pass=$((pass+1)); printf 'ok   %-46s rc=%s | %s\n' "$name" "$rc" "$(printf '%s' "$out" | tail -1)"
    else fail=$((fail+1)); printf 'FAIL %-46s rc=%s want=%s\n%s\n' "$name" "$rc" "$want" "$out"; fi; }

build "$TMP/a"; check "by-reference wiring (PASS baseline)" 0 "$TMP/a"

build "$TMP/b"; rm "$TMP/b/.claude/skills/alpha"; cp -r "$TMP/b/skills/alpha" "$TMP/b/.claude/skills/alpha"
check "copy instead of symlink -> FAIL" 1 "$TMP/b"

build "$TMP/c"; rm "$TMP/c/.opencode/skills/alpha"
check "skill not exposed to platform -> FAIL" 1 "$TMP/c"

build "$TMP/d"; mkdir -p "$TMP/d/other"; ln -sfn "$TMP/d/other" "$TMP/d/.claude/skills/alpha"
check "symlink to wrong source -> FAIL" 1 "$TMP/d"

build "$TMP/e"; ln -sfn "$TMP/e/nonexistent" "$TMP/e/.claude/skills/alpha"
check "dangling symlink -> FAIL" 1 "$TMP/e"

mkdir -p "$TMP/f"; printf 'VERDICT\n' >/dev/null
check "no platform skills dir -> SKIP" 3 "$TMP/f"
printf '\n%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
