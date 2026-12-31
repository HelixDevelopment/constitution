#!/usr/bin/env bash
# tests/review/test_risk_tier.sh -- WP-S2: golden table, unknown=T3, BLIND, Jev=T3, determinism and
# "nothing imports it" for scripts/review/risk_tier.py. RISK_TIER / RISK_TIER_MAP select the tool and
# map under test (the mutation suite points them at a scratch copy).
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
RT="${RISK_TIER:-$ROOT/scripts/review/risk_tier.py}"
GOLD="$HERE/fixtures/risk_tier_golden.tsv"
export RISK_TIER_MAP="${RISK_TIER_MAP:-$ROOT/config/review_risk_tiers.tsv}"
fails=0
ok()  { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fails=$((fails+1)); }
run() { python3 -I "$RT" "$@"; }                      # args; stdin passes through
tier_of() { printf '%s\n' "$@" | run - 2>/dev/null | cut -f1; }
[ -f "$RT" ] || { echo "FAIL: tool missing: $RT"; exit 1; }

# 1. golden table (>= 40 historical diffs)
n=0; wrong=0
while IFS=$'\t' read -r id exp paths; do
  case "$id" in '#'*|'') continue;; esac
  n=$((n+1))
  got="$(tr ' ' '\n' <<<"$paths" | run - 2>/dev/null | cut -f1)"
  [ "$got" = "$exp" ] || { echo "  golden $id: expected $exp got ${got:-<none>}"; wrong=$((wrong+1)); }
done < "$GOLD"
[ "$n" -ge 40 ] && ok "golden table has $n rows (>=40)" || bad "golden table has only $n rows"
[ "$wrong" -eq 0 ] && ok "golden table: every row matches its label" || bad "golden table: $wrong rows differ"

# 2. unknown path => T3 (alone and mixed with a T0 path)
[ "$(tier_of 'zz_unmapped/file.bin')" = T3 ] && ok "unknown path alone is T3" || bad "unknown path alone is not T3"
[ "$(tier_of 'docs/notes.md' 'zz_unmapped/file.bin')" = T3 ] && ok "unknown path mixed with docs is T3" || bad "unknown mixed is not T3"
[ "$(tier_of 'docs/notes.md')" = T0 ] && ok "control: docs-only is T0" || bad "control: docs-only is not T0"

# 3. BLIND, never a tier
for case_ in empty blank nul dotdot abs backslash missingfile; do
  case "$case_" in
    empty)  out="$(printf '' | run - 2>&1)"; rc=$?;;
    blank)  out="$(printf '\n  \n' | run - 2>&1)"; rc=$?;;
    nul)    out="$(printf 'docs/a\0b\n' | run - 2>&1)"; rc=$?;;
    dotdot) out="$(printf 'docs/../../etc/x\n' | run - 2>&1)"; rc=$?;;
    backslash) out="$(printf 'docs\\a.md\n' | run - 2>&1)"; rc=$?;;
    abs)    out="$(printf '/etc/passwd\n' | run - 2>&1)"; rc=$?;;
    missingfile) out="$(run --paths-file /nonexistent/zz 2>&1)"; rc=$?;;
  esac
  if [ "$rc" -eq 2 ] && [[ "$out" == BLIND* ]] && ! grep -qE '^T[0-3]' <<<"$out"; then ok "BLIND on $case_"; else bad "BLIND on $case_ (rc=$rc out=$out)"; fi
done
badmap="$(mktemp)"; printf 'docs/**\tT9\tbad\n' > "$badmap"
out="$(RISK_TIER_MAP="$badmap" run - <<<'docs/a.md' 2>&1)"; rc=$?; rm -f -- "$badmap"
[ "$rc" -eq 2 ] && [[ "$out" == BLIND* ]] && ok "BLIND on malformed map" || bad "BLIND on malformed map (rc=$rc)"

pw=0
# 4. Jev decision-layer, gate, calibration, threshold, ledger, hook, release, security, host-safety => T3 even beside docs
for p in scripts/jev/bootstrap.sh tests/jev/bootstrap_x.sh scripts/jev/jev-calibrate.sh scripts/jev/systemd/jev-calibrate.timer tests/jev/test_x.sh docs/jev/a.md \
         config/jev-thresholds.json scripts/gates/cm_x.sh scripts/hooks/guard-x.sh scripts/lib/lib_calibrate_rows.sh \
         scripts/gates/gate_ledger_deferrals.tsv scripts/release/release_all.sh tests/security/t.sh \
         docs/host_limits/x.md scripts/lib/safe_rm.sh config/gate_env_allowlist.tsv docs/operator_decisions/jev-thresholds.md; do
  [ "$(tier_of 'docs/readme.md' "$p")" = T3 ] || { bad "protected path not T3: $p"; pw=$((pw+1)); }
done
[ "$pw" -eq 0 ] && ok "all protected paths are T3 beside docs"

# 5. determinism over 3 runs and order independence
h1="$(for i in 1 2 3; do while IFS=$'\t' read -r id exp paths; do case "$id" in '#'*|'') continue;; esac; tr ' ' '\n' <<<"$paths" | run -; done < "$GOLD" | sha256sum; done | sort -u | wc -l)"
[ "$h1" = 1 ] && ok "3 runs give identical output" || bad "runs differ ($h1 distinct)"
a="$(printf 'docs/a.md\nscripts/x.sh\ntests/t.sh\n' | run -)"; b="$(printf 'tests/t.sh\ndocs/a.md\nscripts/x.sh\n' | run -)"
c="$(printf 'scripts/gates/b.sh\nscripts/gates/a.sh\n' | run -)"; d="$(printf 'scripts/gates/a.sh\nscripts/gates/b.sh\n' | run -)"
[ "$a" = "$b" ] && [ "$c" = "$d" ] && ok "input order does not change output (ties included)" || bad "input order changes output"

# 6. the map and the tool are themselves T3 (a PR editing the map is judged by the base map: see guide)
[ "$(tier_of 'config/review_risk_tiers.tsv')" = T3 ] && ok "map file edit is T3" || bad "map file edit is not T3"
[ "$(tier_of 'scripts/review/risk_tier.py')" = T3 ] && ok "tool edit is T3" || bad "tool edit is not T3"

# 7. nothing else imports or calls it (unwired): only its own files may name it
refs="$(cd "$ROOT" && git grep -l -E 'risk_tier|review_risk_tiers' -- . 2>/dev/null | grep -v -E '^(scripts/review/risk_tier\.py|config/review_risk_tiers\.tsv|tests/review/(test_risk_tier|test_risk_tier_mutation)\.sh|tests/review/fixtures/risk_tier_golden\.tsv|docs/scripts/(risk_tier|test_risk_tier|test_risk_tier_mutation|README)\.md|config/full_suite_manifest\.tsv|docs/superpowers/plans/.*|CHANGELOG\..*|docs/.*)$')"
[ -z "$refs" ] && ok "no consumer references risk_tier" || bad "unexpected references: $refs"

echo "risk_tier tests: fails=$fails"
[ "$fails" -eq 0 ]
