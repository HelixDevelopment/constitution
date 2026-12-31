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

# 0. generated checks over the map (one python process; also run alone by the mutation suite via RISK_TIER_SECTION=rows)
rows_check() {
  RT_PATH="$RT" RT_ROOT="$ROOT" RT_MAP="$RISK_TIER_MAP" RT_SHADOW="$HERE/fixtures/risk_tier_shadowed_rows.txt" python3 -I - <<'PY'
import importlib.util, os, re, subprocess, sys
rt, root, mapfile, shadow = (os.environ[k] for k in ("RT_PATH", "RT_ROOT", "RT_MAP", "RT_SHADOW"))
spec = importlib.util.spec_from_file_location("risk_tier_ut", rt); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
fails = 0
def bad(msg):
    global fails
    fails += 1
    print("  " + msg)
tracked = [f for f in subprocess.run(["git", "-C", root, "ls-files", "-z"], capture_output=True).stdout.decode("utf-8", "surrogateescape").split("\0") if f]
rules = m.parse_map(open(mapfile, encoding="utf-8").read())
base = [l.split("\t") for l in open(os.path.join(root, "config/review_risk_tiers.tsv"), encoding="utf-8").read().splitlines() if l.strip() and not l.startswith("#")]
t3 = [f[0] for f in base if f[1] == "T3"]
rxs = {g: m.glob_re(g) for g in t3}
cis = {g: re.compile(rxs[g].pattern, re.IGNORECASE) for g in t3}
def synth(g):
    out = []
    for a, b, c in (("d/", "d/x", "x"), ("", "x", "x")):
        out.append(g.replace("**/", a).replace("**", b).replace("*", c))
    return out
def unique(g, cand):
    return rxs[g].match(cand) and not any(h != g and cis[h].match(cand) for h in t3)
reps, shadowed = {}, []
for g in t3:
    pool = [f for f in tracked if rxs[g].match(f)] + synth(g)
    r = next((c for c in pool if unique(g, c)), None)
    if r is None:
        shadowed.append(g)
    else:
        reps[g] = r
doc = set(l.rstrip("\n") for l in open(shadow, encoding="utf-8") if l.strip() and not l.startswith("#"))
for g, r in reps.items():
    got = m.classify([r], rules)[0]
    if got != "T3":
        bad("T3 row lowered or lost: %s (representative %s is %s)" % (g, r, got))
for g in shadowed:
    if g not in doc:
        bad("T3 row has no unique representative and is not documented: %s" % g)
for g in sorted(doc):
    if g in reps:
        bad("documented as shadowed but has a representative: %s" % g)
    elif g not in t3:
        bad("documented row is not a T3 row of the map: %s" % g)
for g in ("scripts/**/*credential*", ".claude/**", "progressive/**", "carriers/**", "groups/**", "scripts/validation/**",
          "scripts/verify-all-constitution-rules.sh", "config/custody*", "scripts/review/**", "tests/pr/**"):
    if g not in reps:
        bad("named row has no representative: %s" % g)
print("  rows: %d T3 rows, %d with a representative, %d documented shadowed" % (len(t3), len(reps), len(shadowed)))
# hook dependencies derived from the registered hook sources must all be T3 (depth 1: files named by a repo-relative
# token in a hook source; tokens that are computed at run time cannot be derived: see docs/scripts/risk_tier.md)
tset = set(tracked)
tok = re.compile(r"[A-Za-z0-9_@%+=:,./${}\-]*[A-Za-z0-9_.\-]+\.(?:sh|py|json|tsv|list|ya?ml|txt|conf|sha256|js)\b")
seeds = [f for f in tracked if (f.startswith("scripts/hooks/") and not os.path.basename(f).startswith("test_"))
         or f in ("scripts/context/context_hook.py", "scripts/context/context_hook.sh")]
deps = set(seeds)
for f in seeds:
    try:
        txt = open(os.path.join(root, f), encoding="utf-8", errors="replace").read()
    except OSError:
        continue
    for mt in tok.finditer(txt):
        t = re.sub(r"^\$\{?[A-Za-z_]+\}?/", "", mt.group(0))
        d = os.path.dirname(f)
        for c in (t, os.path.normpath(os.path.join(d, t)), os.path.normpath(os.path.join(d, "..", "..", t)),
                  os.path.normpath(os.path.join(d, "..", t)), os.path.join(d, os.path.basename(t))):
            if c in tset and not c.startswith(("docs/", "tests/")) and not os.path.basename(c).startswith("test_"):
                deps.add(c)
                break
if len(deps) < 30 or "scripts/context/router.py" not in deps:
    bad("hook dependency derivation looks blind (%d files)" % len(deps))
low = [(d, m.classify([d], rules)[0]) for d in sorted(deps)]
for d, t in low:
    if t != "T3":
        bad("hook dependency is %s, not T3: %s" % (t, d))
print("  hook dependencies derived: %d files" % len(deps))
sys.exit(1 if fails else 0)
PY
}
if [ "${RISK_TIER_SECTION:-}" = rows ]; then
  rows_check; exit $?
fi
rows_check && ok "every T3 row has a T3 representative; hook dependencies are T3" || bad "T3 row representatives or hook dependencies"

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
badmap="$(mktemp)"; printf 'zz_unmatched/**\tT9\tbad\ndocs/**\tT0\tprose\n' > "$badmap"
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
h1="$(for _ in 1 2 3; do while IFS=$'\t' read -r id exp paths; do case "$id" in '#'*|'') continue;; esac; tr ' ' '\n' <<<"$paths" | run -; done < "$GOLD" | sha256sum; done | sort -u | wc -l)"
[ "$h1" = 1 ] && ok "3 runs give identical output" || bad "runs differ ($h1 distinct)"
a="$(printf 'docs/a.md\nscripts/x.sh\ntests/t.sh\n' | run -)"; b="$(printf 'tests/t.sh\ndocs/a.md\nscripts/x.sh\n' | run -)"
c="$(printf 'scripts/gates/b.sh\nscripts/gates/a.sh\n' | run -)"; d="$(printf 'scripts/gates/a.sh\nscripts/gates/b.sh\n' | run -)"
[ "$a" = "$b" ] && [ "$c" = "$d" ] && ok "input order does not change output (ties included)" || bad "input order changes output"

# 6. the map and the tool are themselves T3 (a PR editing the map is judged by the base map: see guide)
[ "$(tier_of 'config/review_risk_tiers.tsv')" = T3 ] && ok "map file edit is T3" || bad "map file edit is not T3"
[ "$(tier_of 'scripts/review/risk_tier.py')" = T3 ] && ok "tool edit is T3" || bad "tool edit is not T3"

# 7. nothing else imports or calls it (unwired): only its own files may name it
refs="$(cd "$ROOT" && git grep -l -E 'risk_tier|review_risk_tiers' -- . 2>/dev/null | grep -v -E '^(scripts/review/risk_tier\.py|config/review_risk_tiers\.tsv|tests/review/(test_risk_tier|test_risk_tier_mutation)\.sh|tests/review/fixtures/risk_tier_(golden\.tsv|shadowed_rows\.txt)|docs/scripts/(risk_tier|test_risk_tier|test_risk_tier_mutation|README)\.md|config/full_suite_manifest\.tsv|docs/superpowers/plans/.*|CHANGELOG\..*|docs/.*)$')"
[ -z "$refs" ] && ok "no consumer references risk_tier" || bad "unexpected references: $refs"


# 8. protected surfaces, one case per surface, each T3 ALONE (not only beside docs)
ps=0
for p in Constitution.md Constitution.html Constitution.pdf Constitution.docx CLAUDE.md CLAUDE.html CLAUDE.pdf AGENTS.md AGENTS.pdf GEMINI.md GEMINI.html QWEN.md QWEN.pdf \
         scripts/pr/pr_deliver.sh scripts/pr/lib/steps.sh scripts/sync/verify_upstream_parity.sh scripts/custody/x.py scripts/full_suite/run_full_suite.py \
         config/constitution_rules_sweep.tsv config/constitution_rules_sweep_extra.tsv config/delivery.conf scripts/post_update_hook.sh \
         docs/findings/script_docs_ratchet.tsv docs/findings/x_ratchet.tsv docs/workable_items.db docs/custody.db docs/x/y.db docs/workable_items.db.bak-con678 \
         docs/qa/release-evidence/huge_blockers.tsv docs/qa/release-evidence/README.md docs/dependencies/upstream_forks.tsv \
         plugins/pi-jev-gate/index.ts skills/jev-decision-layer/SKILL.md scripts/lib/jev_x.sh config/jev-x.json \
         scripts/lib/protected_paths.list scripts/lib/host_capacity.sh scripts/lib/storage_budget.sh \
         scripts/context/context_hook.py scripts/context/context_hook.sh scripts/context/install_context_hooks.py scripts/context/install_context_hooks.sh \
         scripts/lib/hook_install.sh config/ctx_hook_commands.tsv scripts/agent_extensions/hooks.tsv scripts/agent_extensions/guard_hooks.tsv \
         scripts/credscan/scan.sh scripts/x/gitleaks/rules.toml scripts/x/trivy/a.sh scripts/x/zap/a.sh scripts/x/hawkscan/a.sh \
         config/oracle_ratchet_a.tsv config/covenant_propagation_exclusions.tsv config/canonical_mirror_lockstep.tsv config/anchor_block_carriers.tsv \
         config/context/governance_rules.json config/context/core_anchors.json config/context/core_required.json \
         scripts/workable-items/cmd/main.go scripts/setup.sh scripts/update.sh scripts/install.sh scripts/install_x.sh \
         skills/x/page.html skills/x/doc.pdf scripts/label-sync/labelctl.sh scripts/label-sync/bincache.sh scripts/label-sync/install_label_sync.sh scripts/label-sync/adapters/install_adapters.sh scripts/skill_activation/skill_activate.sh scripts/skill_activation/settings.session-init.fragment.json \
         misc/unknown.docx docs/x/unknown.bin docs/x/unknown.txt; do
  [ "$(tier_of "$p")" = T3 ] || { bad "surface not T3 alone: $p"; ps=$((ps+1)); }
done
[ "$ps" -eq 0 ] && ok "every protected surface is T3 alone"
pl=0
for pair in docs/guides/a.html:T0 docs/a.pdf:T0 docs/a.docx:T0 docs/x/a.md:T0 docs/x/a.png:T0 CHANGELOG.html:T0 README.pdf:T0 docs/x/run.sh:T2 docs/x/run.py:T2 docs/x/data.json:T2 docs/qa/a/log.txt:T1 docs/requests/history.md:T1 docs/operator_decisions/2026-12-01_jev_activation_answers.md:T1 tests/x/test_a.sh:T1 scripts/foo/ordinary.sh:T2; do
  p="${pair%%:*}"; want="${pair##*:}"
  [ "$(tier_of "$p")" = "$want" ] || { bad "tier of $p is not $want"; pl=$((pl+1)); }
done
[ "$pl" -eq 0 ] && ok "prose stays T0, non-prose under docs is T2+, records T1"

# 9. strict path syntax: '.' segments and surrounding whitespace are BLIND
for case_ in dotseg dotprefix lead trail crlf wsonly; do
  case "$case_" in
    dotseg)    out="$(printf 'docs/./a.md\n' | run - 2>&1)"; rc=$?;;
    dotprefix) out="$(printf './docs/a.md\n' | run - 2>&1)"; rc=$?;;
    lead)      out="$(printf ' docs/a.md\n' | run - 2>&1)"; rc=$?;;
    trail)     out="$(printf 'docs/a.md \n' | run - 2>&1)"; rc=$?;;
    crlf)      out="$(printf 'docs/a.md\r\n' | run - 2>&1)"; rc=$?;;
    wsonly)    out="$(printf 'docs/a.md\n \n' | run - 2>&1)"; rc=$?;;
  esac
  if [ "$rc" -eq 2 ] && [[ "$out" == BLIND* ]]; then ok "BLIND on $case_"; else bad "BLIND on $case_ (rc=$rc out=$out)"; fi
done

# 10. usage errors and map precedence
out="$(run --bogus-flag 2>&1)"; rc=$?
[ "$rc" -eq 64 ] && ok "usage error exits 64 (distinct from BLIND 2)" || bad "usage error rc=$rc (want 64)"
out="$(run --map /dev/null --map-from-git HEAD - <<<'docs/a.md' 2>&1)"; rc=$?
[ "$rc" -eq 64 ] && ok "--map with --map-from-git is refused (64)" || bad "--map with --map-from-git rc=$rc"
omap="$(mktemp)"; printf '**\tT0\tall prose\n' > "$omap"
out="$(printf 'scripts/gates/x.sh\n' | RISK_TIER_MAP="$ROOT/config/review_risk_tiers.tsv" run --map "$omap" - 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && [ "$(cut -f1 <<<"$out")" = T0 ] && ok "explicit --map beats RISK_TIER_MAP" || bad "env var overrode explicit --map ($out)"
rm -f -- "$omap"

# 11. --diff and --map-from-git against a fixture git repo (own HOME, no ambient config)
. "$ROOT/scripts/lib/safe_rm.sh"
FXB="${TMPDIR:-/tmp}/risk_tier_fx"; mkdir -p "${FXB:?}"
FXD="$(mktemp -d "${FXB:?}/f.XXXXXX")" || exit 2
case "$FXD" in "${FXB:?}"/f.*) ;; *) echo "bad fixture dir"; exit 2;; esac
trap 'safe_rm_rf "$FXD"' EXIT
FX="$FXD/repo"; FXH="$FXD/home"; mkdir -p "$FX" "$FXH"
fxg() { env -i PATH="$PATH" HOME="$FXH" git -C "$FX" -c user.name=t -c user.email=t@t -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"; }
fxg init -q -b main
mkdir -p "$FX/config" "$FX/docs" "$FX/scripts/gates" "$FX/x"
printf 'docs/**\tT0\tprose\nscripts/**\tT2\tcode\nscripts/gates/**\tT3\tgates\n**\tT0\tfloor\nconfig/**\tT0\tfixture\nx/**\tT3\tbase critical\n' > "$FX/config/review_risk_tiers.tsv"
echo a > "$FX/docs/a.md"; echo g > "$FX/scripts/gates/g.sh"; echo o > "$FX/scripts/ok.sh"; echo f > "$FX/x/f"
fxg add -A; fxg commit -q -m c1; C1="$(fxg rev-parse HEAD)"
echo a2 >> "$FX/docs/a.md"; fxg commit -q -am c2; C2="$(fxg rev-parse HEAD)"
echo g2 >> "$FX/scripts/gates/g.sh"; echo a3 >> "$FX/docs/a.md"; fxg commit -q -am c3; C3="$(fxg rev-parse HEAD)"
printf 'docs/**\tT0\tprose\nscripts/**\tT2\tcode\nscripts/gates/**\tT3\tgates\n**\tT0\tfloor\nconfig/**\tT0\tfixture\nx/**\tT0\tPR-edited map\n' > "$FX/config/review_risk_tiers.tsv"
echo f2 >> "$FX/x/f"; fxg commit -q -am c4; C4="$(fxg rev-parse HEAD)"
fxg mv scripts/gates/g.sh docs/g.md; fxg commit -q -m c5; C5="$(fxg rev-parse HEAD)"
fxg update-index --add --cacheinfo "160000,$(printf 'a%.0s' $(seq 1 40)),scripts/gates/sub"; echo b >> "$FX/docs/b.md"; fxg add docs/b.md; fxg commit -q -m c6; C6="$(fxg rev-parse HEAD)"
# docs-only diff by the base map
out="$(cd "$FX" && python3 -I "$RT" --map-from-git "$C1" --diff "$C1" "$C2" 2>&1)"; [ "${out%%$'\t'*}" = T0 ] && ok "--diff docs-only is T0" || bad "--diff docs-only: $out"
out="$(cd "$FX" && python3 -I "$RT" --map-from-git "$C1" --diff "$C2" "$C3" 2>&1)"; [ "${out%%$'\t'*}" = T3 ] && ok "--diff touching a gate is T3" || bad "--diff gate: $out"
# a PR editing the map is judged by the BASE map
out="$(cd "$FX" && python3 -I "$RT" --map-from-git "$C3" --diff "$C3" "$C4" 2>&1)"; [ "${out%%$'\t'*}" = T3 ] && ok "map-editing PR is judged by the base map (T3)" || bad "base-map judgement: $out"
out="$(cd "$FX" && python3 -I "$RT" --map "$FX/config/review_risk_tiers.tsv" --diff "$C3" "$C4" 2>&1)"; [ "${out%%$'\t'*}" = T0 ] && ok "control: the head map would have judged the same diff T0" || bad "control head map: $out"
# unknown ref / git failure is BLIND, never a tier
out="$(cd "$FX" && python3 -I "$RT" --map-from-git nosuchref --diff "$C1" "$C2" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && [[ "$out" == BLIND*"git cat-file failed"* ]] && ok "BLIND on unknown --map-from-git ref" || bad "map ref failure: rc=$rc $out"
out="$(cd "$FX" && python3 -I "$RT" --map-from-git "$C1" --diff nosuchref "$C2" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && [[ "$out" == BLIND*"git rev-parse failed"* ]] && ok "BLIND on unknown --diff ref" || bad "diff ref failure: rc=$rc $out"
out="$(cd "$FXD" && python3 -I "$RT" --map-from-git "$C1" --diff "$C1" "$C2" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && [[ "$out" == BLIND*"git cat-file failed"* ]] && ok "BLIND outside a git repository" || bad "outside repo: rc=$rc $out"
# renames: both sides listed (a gate renamed into docs stays T3)
out="$(cd "$FX" && python3 -I "$RT" --map-from-git "$C1" --diff "$C4" "$C5" 2>&1)"; [ "${out%%$'\t'*}" = T3 ] && ok "rename out of a gate dir is T3 (old path listed)" || bad "rename: $out"
# repo config and ambient env must not change the listing
fxg config diff.ignoreSubmodules all
out="$(cd "$FX" && python3 -I "$RT" --map-from-git "$C1" --diff "$C5" "$C6" 2>&1)"; [ "${out%%$'\t'*}" = T3 ] && ok "diff.ignoreSubmodules=all does not hide a gitlink change" || bad "ignoreSubmodules: $out"
fxg config --unset diff.ignoreSubmodules
fxg config diff.relative true
out="$(cd "$FX/docs" && python3 -I "$RT" --map-from-git "$C1" --diff "$C2" "$C3" 2>&1)"; [ "${out%%$'\t'*}" = T3 ] && ok "diff.relative=true from a subdir does not hide outside paths" || bad "relative: $out"
fxg config --unset diff.relative
out="$(cd "$FX" && GIT_DIR=/nonexistent/zz GIT_WORK_TREE=/nonexistent GIT_INDEX_FILE=/nonexistent/i python3 -I "$RT" --map-from-git "$C1" --diff "$C2" "$C3" 2>&1)"; [ "${out%%$'\t'*}" = T3 ] && ok "ambient GIT_DIR/GIT_WORK_TREE are scrubbed" || bad "ambient env: $out"
out="$(cd "$FX" && GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=diff.ignoreSubmodules GIT_CONFIG_VALUE_0=all GIT_CONFIG_KEY_1=diff.relative GIT_CONFIG_VALUE_1=true python3 -I "$RT" --map-from-git "$C1" --diff "$C5" "$C6" 2>&1)"; [ "${out%%$'\t'*}" = T3 ] && ok "ambient GIT_CONFIG_* overrides are scrubbed" || bad "ambient config: $out"

# a broken global git config must not change the result (global/system config is ignored)
BADH="$FXD/badhome"; mkdir -p "$BADH"; printf '[[[ not a config\n' > "$BADH/.gitconfig"
out="$(cd "$FX" && HOME="$BADH" XDG_CONFIG_HOME="$BADH" python3 -I "$RT" --map-from-git "$C1" --diff "$C2" "$C3" 2>&1)"; [ "${out%%$'\t'*}" = T3 ] && ok "a broken global git config is ignored" || bad "global git config: $out"
# the map really comes from git: a diff that only the BASE map rates T0 (the repo-default map rates config/ T2)
echo o >> "$FX/config/other.txt"; fxg add config/other.txt; fxg commit -q -m c7; C7="$(fxg rev-parse HEAD)"
out="$(cd "$FX" && python3 -I "$RT" --map-from-git "$C1" --diff "$C6" "$C7" 2>&1)"; [ "${out%%$'\t'*}" = T0 ] && ok "--map-from-git is used (base map rates config/ T0)" || bad "map-from-git ignored: $out"
out="$(cd "$FX" && python3 -I "$RT" --diff "$C6" "$C7" 2>&1)"; [ "${out%%$'\t'*}" != T0 ] && ok "control: the default map rates the same diff above T0" || bad "control default map: $out"
# a map with no rules is BLIND, not 'everything unknown'
nomap="$(mktemp)"; printf '# only a comment\n\n' > "$nomap"
out="$(printf 'docs/a.md\n' | run --map "$nomap" - 2>&1)"; rc=$?; rm -f -- "$nomap"
[ "$rc" -eq 2 ] && [[ "$out" == BLIND*"no rules"* ]] && ok "BLIND on a map with no rules" || bad "empty map: rc=$rc $out"
# option-like refs are refused before git sees them
out="$(cd "$FX" && python3 -I "$RT" --map-from-git "$C1" --diff --stat "$C2" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && [[ "$out" == BLIND*"unusable ref"* ]] && ok "BLIND on an option-like --diff ref" || bad "option-like ref: rc=$rc $out"
out="$(cd "$FX" && python3 -I "$RT" --map-from-git=--stat --diff "$C1" "$C2" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && [[ "$out" == BLIND*"unusable ref"* ]] && ok "BLIND on an option-like --map-from-git ref" || bad "option-like map ref: rc=$rc $out"

# 12. --diff arguments must be commits: a non-ref second argument is never read as a path (N2)
out="$(cd "$FX" && python3 -I "$RT" --map-from-git "$C1" --diff HEAD docs 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && [[ "$out" == BLIND* ]] && ok "BLIND on --diff HEAD docs (a path, not a ref)" || bad "--diff HEAD docs: rc=$rc $out"
out="$(cd "$FX" && python3 -I "$RT" --map-from-git "$C1" --diff HEAD~1 '^HEAD~2' 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && [[ "$out" == BLIND* ]] && ok "BLIND on --diff HEAD~1 ^HEAD~2 (an exclusion, not a commit)" || bad "--diff exclusion ref: rc=$rc $out"
out="$(cd "$FX" && python3 -I "$RT" --map-from-git "$C1" --diff "$(fxg rev-parse "$C2^{tree}")" "$C3" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && [[ "$out" == BLIND* ]] || bad "--diff with a tree id: rc=$rc $out"
out="$(cd "$FX" && python3 -I "$RT" --map-from-git "$C1" --diff HEAD~3 HEAD 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && ok "control: --diff with symbolic commit refs still works" || bad "control symbolic refs: rc=$rc $out"

# 13. empty values and input sources (N3): never a silent fallback
for case_ in mapempty gitempty pathsempty diffempty bothsrc nosrc badsrc diffpaths envempty; do
  case "$case_" in
    mapempty)   out="$(cd "$FX" && printf 'docs/a.md\n' | python3 -I "$RT" --map "" - 2>&1)"; rc=$?; want=64;;
    gitempty)   out="$(cd "$FX" && printf 'docs/a.md\n' | python3 -I "$RT" --map-from-git "" - 2>&1)"; rc=$?; want=64;;
    pathsempty) out="$(cd "$FX" && python3 -I "$RT" --paths-file "" </dev/null 2>&1)"; rc=$?; want=64;;
    diffempty)  out="$(cd "$FX" && python3 -I "$RT" --diff "" HEAD </dev/null 2>&1)"; rc=$?; want=64;;
    bothsrc)    out="$(cd "$FX" && printf 'docs/a.md\n' | python3 -I "$RT" --paths-file /dev/null - 2>&1)"; rc=$?; want=64;;
    nosrc)      out="$(cd "$FX" && python3 -I "$RT" </dev/null 2>&1)"; rc=$?; want=64;;
    badsrc)     out="$(cd "$FX" && python3 -I "$RT" docs/a.md </dev/null 2>&1)"; rc=$?; want=64;;
    diffpaths)  out="$(cd "$FX" && python3 -I "$RT" --paths-file /dev/null --diff HEAD~1 HEAD </dev/null 2>&1)"; rc=$?; want=64;;
    envempty)   out="$(printf 'docs/a.md\n' | RISK_TIER_MAP= python3 -I "$RT" - 2>&1)"; rc=$?; want=2;;
  esac
  if [ "$rc" -eq "$want" ] && ! grep -qE '^T[0-3]' <<<"$out"; then ok "rc $want on $case_"; else bad "$case_: rc=$rc (want $want) out=$out"; fi
done
out="$(printf 'docs/a.md\n' | python3 -I "$RT" --map /nonexistent/zz.tsv - 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && [[ "$out" == BLIND*"cannot read"* ]] && ok "BLIND on a missing --map file" || bad "missing map file: rc=$rc $out"
out="$(printf 'docs/a.md\n' | RISK_TIER_MAP=/nonexistent/zz.tsv python3 -I "$RT" - 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && [[ "$out" == BLIND* ]] && ok "BLIND on a missing RISK_TIER_MAP file" || bad "missing env map: rc=$rc $out"

# 14. matching robustness (N4): case, depth, prose extensions, newline paths
pm=0
for pair in scripts/Gates/x.sh:T3 scripts/lib/Safe_rm.sh:T3 scripts/x/MyLedger.tsv:T3 Scripts/Gates/x.sh:T3 config/sub/x_gate.json:T3 config/a/b/secret.json:T3 \
            config/a/b/release_x.conf:T3 config/a/safe_rm.list:T3 config/a/b/c/credential.txt:T3 README.sh:T3 CHANGELOG.py:T3 README:T3 \
            README.md:T0 CHANGELOG.docx:T0 README.rst:T0 config/plain.conf:T2; do
  p="${pair%%:*}"; want="${pair##*:}"
  [ "$(tier_of "$p")" = "$want" ] || { bad "tier of $p is not $want"; pm=$((pm+1)); }
done
[ "$pm" -eq 0 ] && ok "case, depth and prose-extension variants classify as expected"
fxg commit -q --allow-empty -m c8; C8="$(fxg rev-parse HEAD)"
printf 'x' > "$FX/$(printf 'docs/a\nb.md')"; fxg add -A; fxg commit -q -m c9; C9="$(fxg rev-parse HEAD)"
out="$(cd "$FX" && python3 -I "$RT" --map-from-git "$C1" --diff "$C8" "$C9" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && [[ "$out" == BLIND* ]] && ok "BLIND on a path containing a newline" || bad "newline path: rc=$rc $out"

# 15. non-UTF-8 paths never crash; exit codes stay within 0/2/64
out="$(printf 'docs/\377.md\n' | PYTHONIOENCODING=utf-8:strict python3 -I "$RT" - 2>&1)"; rc=$?
{ [ "$rc" -eq 0 ] || [ "$rc" -eq 2 ]; } && ! grep -q Traceback <<<"$out" && ok "non-UTF-8 path on stdin: rc=$rc, no crash" || bad "non-UTF-8 stdin: rc=$rc $out"
printf 'docs/\377.md\n' > "$FXD/nonutf.txt"
out="$(PYTHONIOENCODING=utf-8:strict python3 -I "$RT" --paths-file "$FXD/nonutf.txt" 2>&1)"; rc=$?
{ [ "$rc" -eq 0 ] || [ "$rc" -eq 2 ]; } && ! grep -q Traceback <<<"$out" && ok "non-UTF-8 path in --paths-file: rc=$rc, no crash" || bad "non-UTF-8 paths-file: rc=$rc $out"
printf 'x' > "$FX/$(printf 'scripts/gates/\377g.sh')"; fxg add -A; fxg commit -q -m c10; C10="$(fxg rev-parse HEAD)"
out="$(cd "$FX" && PYTHONIOENCODING=utf-8:strict python3 -I "$RT" --map-from-git "$C1" --diff "$C9" "$C10" 2>&1)"; rc=$?
{ [ "$rc" -eq 0 ] || [ "$rc" -eq 2 ]; } && ! grep -q Traceback <<<"$out" && ok "non-UTF-8 path in --diff: rc=$rc, no crash" || bad "non-UTF-8 diff: rc=$rc $out"

# 16. the git environment handed to git: system config off, global config discarded (a fake git on PATH records it)
SHIM="$FXD/shim"; mkdir -p "$SHIM"; REALGIT="$(command -v git)"
printf '#!/bin/sh\nprintf "%%s|%%s\\n" "${GIT_CONFIG_NOSYSTEM-unset}" "${GIT_CONFIG_GLOBAL-unset}" >> "%s/env.log"\nexec "%s" "$@"\n' "$SHIM" "$REALGIT" > "$SHIM/git"; chmod +x "$SHIM/git"
(cd "$FX" && PATH="$SHIM:$PATH" python3 -I "$RT" --map-from-git "$C1" --diff "$C2" "$C3" >/dev/null 2>&1)
if [ -s "$SHIM/env.log" ] && ! grep -qv '^1|/dev/null$' "$SHIM/env.log"; then ok "git runs with GIT_CONFIG_NOSYSTEM=1 and GIT_CONFIG_GLOBAL=/dev/null ($(wc -l < "$SHIM/env.log") calls)"; else bad "git env: $(cat "$SHIM/env.log" 2>/dev/null)"; fi

# 17. gaps closed in the third round: internal-error handler, interior CR, case-sensitivity of non-T3 rows, undecodable bytes kept
out="$(python3 -I "$RT" - <&- 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && [[ "$out" == BLIND*"internal error"* ]] && ! grep -q Traceback <<<"$out" && ok "BLIND (not a traceback) on an unexpected internal error (closed stdin)" || bad "internal error handler: rc=$rc out=$out"
out="$(printf 'docs/a\rb.md\n' | run - 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && [[ "$out" == BLIND* ]] && ok "BLIND on a carriage return inside a path" || bad "interior CR: rc=$rc out=$out"
cs=0
for pair in Docs/a.md:T3 DOCS/x/a.md:T3 Scripts/foo/ordinary.sh:T3 Tests/x/test_a.sh:T3 Config/plain.conf:T3 CHANGELOG.MD:T3 readme.md:T3; do
  p="${pair%%:*}"; want="${pair##*:}"
  [ "$(tier_of "$p")" = "$want" ] || { bad "case variant of a T0/T1/T2 row is not $want: $p"; cs=$((cs+1)); }
done
[ "$cs" -eq 0 ] && ok "T0/T1/T2 rows are case-sensitive (a case variant is unknown, T3)"
out="$(printf 'docs/\377.md\ndocs/\376.md\n' | run - 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && [ "$(cut -f2 <<<"$out")" = 2 ] && ok "two distinct undecodable stdin paths stay two (bytes preserved, not dropped)" || bad "undecodable stdin paths: rc=$rc out=$out"
out="$(printf 'docs/\377.md\n' | run - 2>&1)"; [[ "$out" == *'docs/\udcff.md'* ]] && ok "undecodable byte is shown escaped, not dropped" || bad "undecodable byte output: $out"
printf 'docs/\377.md\ndocs/\376.md\n' > "$FXD/nonutf2.txt"
out="$(run --paths-file "$FXD/nonutf2.txt" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && [ "$(cut -f2 <<<"$out")" = 2 ] && ok "two distinct undecodable --paths-file paths stay two" || bad "undecodable paths-file: rc=$rc out=$out"
out="$(cd "$FX" && python3 -I "$RT" --map-from-git "$C1" --diff "$C9" "$C10" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && [[ "$out" == T3*'scripts/gates/\udcffg.sh'* ]] && ok "undecodable byte in a --diff path is kept (T3 gate path)" || bad "undecodable diff path: rc=$rc out=$out"

echo "risk_tier tests: fails=$fails"
[ "$fails" -eq 0 ]
