#!/usr/bin/env bash
# test_session_usage_mutation.sh — paired mutations for scripts/context/session_usage.py.
# Purpose  : prove test_session_usage.sh can FAIL: each mutant of the tool must make it fail.
# Usage    : bash tests/context/test_session_usage_mutation.sh
# Inputs   : the real tool; the real test (run against a mutated copy via SESSION_USAGE).
# Outputs  : one KILLED/SURVIVED line per mutant; exit 0 only if the clean copy passes and every mutant is killed.
# Side-effects: writes only inside a mktemp -d directory it removes at the end.
# Depends  : bash, python3 (stdlib only).
# See also : docs/scripts/test_session_usage_mutation.md
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
TOOL="$ROOT/scripts/context/session_usage.py"
T="$(mktemp -d)"; : "${T:?}"
trap 'rm -rf -- "${T:?}"' EXIT
survived=0; killed=0

apply() { # name old new -> writes $T/<name>.py, fails when old is not found exactly once
  python3 -I - "$TOOL" "$T/$1.py" "$2" "$3" <<'PY'
import sys
src=open(sys.argv[1]).read(); old,new=sys.argv[3],sys.argv[4]
if src.count(old)!=1:
    sys.stderr.write("mutation anchor found %d times\n"%src.count(old)); sys.exit(3)
open(sys.argv[2],"w").write(src.replace(old,new))
PY
}
# control: the unmutated copy must pass, or "killed" would mean nothing
cp "$TOOL" "$T/clean.py"
if SESSION_USAGE="$T/clean.py" nice -n 15 bash "$HERE/test_session_usage.sh" >"$T/clean.out" 2>&1; then
  echo "CONTROL clean copy passes"
else
  echo "CONTROL FAILED: clean copy does not pass"; tail -3 "$T/clean.out"; exit 1
fi
mut() {
  local name="$1"
  if ! apply "$@"; then echo "BROKEN $name (mutation anchor missing)"; survived=$((survived+1)); return; fi
  if SESSION_USAGE="$T/$name.py" nice -n 15 bash "$HERE/test_session_usage.sh" >"$T/$name.out" 2>&1; then
    echo "SURVIVED $name"; survived=$((survived+1))
  else
    echo "KILLED   $name"; killed=$((killed+1))
  fi
}
mut count-cache-read-as-zero '"cache_read": tot["cache_read"],' '"cache_read": 0,'
mut zero-fill-missing-field 'v = usage.get(api)' 'v = usage.get(api, 0)'
mut accept-no-usage 'if not order:' 'if False:'
mut double-count-repeated-id 'if not isinstance(mid, str) or not mid:' 'if True:'
mut floor-token-estimate 'return -(-nbytes // 4)' 'return nbytes // 4'
mut absent-reported-as-zero-bytes 'return {"status": "absent", "bytes": None, "est_tokens": None}' 'return {"status": "absent", "bytes": 0, "est_tokens": 0}'
mut drop-controls-from-record '        "controls": controls,
' ''
mut ignore-imports 'imp, sk = find_imports(root, [paths[k]], claimed)' 'imp, sk = {}, {"outside_root": 0, "not_a_file": 0, "already_an_item": 0}'
mut accept-duplicate-probe-id 'elif pid in ids:' 'elif False:'
mut ignore-freeze-mismatch 'if frozen != h:' 'if False:'
mut allow-model-statement-oracle 'o.get("source") not in ORACLES or' 'o.get("source") not in ORACLES + ("model_statement",) or'
mut compare-ignores-arm-mismatch 'if b[k] != c[k]:' 'if False:'
mut compare-drops-separate-fields 'fields[k] = {"before": x, "after": y, "delta": y - x,' 'fields[k] = {"before": x, "after": y, "delta": 0,'
# round-2 mutants: each guard the reviewer found unproven now has one
mut compare-ignores-cli-version 'for k in ("model", "cli_version"):' 'for k in ("model",):'
mut compare-accepts-non-usage-record 'if not isinstance(r, dict) or r.get("kind") != "usage":' 'if False:'
mut compare-unknown-model-matches 'if "unknown" in (b[k], c[k]):' 'if False:'
mut compare-missing-field-unchecked 'if k not in r:' 'if False:'
mut write-error-not-exit2 '    except OSError as e:
        sys.stderr.write("session_usage: cannot measure: %s\n" % e.__class__.__name__)' '    except ZeroDivisionError as e:
        sys.stderr.write("x")'
mut failed-control-ignored 'if not (controls["positive"]["ok"] and controls["negative"]["ok"]):' 'if False:'
mut differing-runs-ignored 'identical = len(set(results)) == 1' 'identical = True'
mut first-turn-from-last 'first = by_id[order[0]]' 'first = by_id[order[-1]]'
mut repeated-id-min-not-max 'vals = {k: max(by_id[mid][k], vals[k]) for k, _ in USAGE_FIELDS}' 'vals = {k: min(by_id[mid][k], vals[k]) for k, _ in USAGE_FIELDS}'
mut repeated-id-last-wins 'vals = {k: max(by_id[mid][k], vals[k]) for k, _ in USAGE_FIELDS}' 'pass'
mut import-escape-allowed 'if not (cand == root_real or cand.startswith(root_real + os.sep)):' 'if False:'
mut skipped-lines-not-counted '        except ValueError:
            skipped += 1' '        except ValueError:
            pass'
mut synthetic-rows-kept 'if isinstance(m, str) and m.startswith("<"):' 'if False:'
mut zero-turns-kept 'order = [i for i in order if i not in zset]' 'order = order'
mut sandbox-check-removed 'if p.get("sandbox") is not True:' 'if False:'
mut per-kind-minimum-removed 'if n < PER_KIND_MIN:' 'if False:'
mut model-statement-assert-allowed 'elif MODEL_STATEMENT_RE.search(o["assert"]):' 'elif False:'
mut carrier-anchor-check-removed 'if not re.search(r"\u00a7" + re.escape(p["rule_anchor"]) + r"(?![\d.])", txt):' 'if False:'
mut duplicate-item-accepted 'if key in [k for k, _ in extra] or key in DEFAULT_CARRIERS:' 'if False:'
mut outside-import-not-noted 'skipped["outside_root"] += 1' 'pass'
mut code-span-import-counted '(?<![\w/@`])@' '(?<![\w/@])@'
mut extras-in-every-platform '(extras if plat == "claude" else [])' '(extras if True else [])'
mut constitution-counted-as-loaded 'cls="reference" if name in UNLOADED_REFERENCE else "carrier"' 'cls="carrier"'
# round-3 mutants
mut shared-import-claimed-once 'got, _sk = find_imports(root, [paths[k]], own | set(plat_imp))' 'got, _sk = find_imports(root, [paths[k]], own | set(plat_imp) | seen_real | {i["label"] for i in imports} | {os.path.realpath(os.path.join(root, i["label"])) for i in imports})'
mut per-platform-ignores-carrier-imports 'own = {os.path.realpath(paths[k]) for k in keys}' 'own = set(seen_real)'
mut zero-detect-input-only 'zero_ids = [i for i in order if not any(by_id[i].values())]' 'zero_ids = [i for i in order if by_id[i]["input"] == 0]'
mut zero-turn-adds-version '        if any(vals.values()):
            if isinstance(m, str) and m:' '        if True:
            if isinstance(m, str) and m:'
mut compare-non-integer-accepted 'if isinstance(r[k], bool) or not isinstance(r[k], int):' 'if False:'
mut compare-first-turn-type-unchecked 'if isinstance(r["first_turn"][k], bool) or not isinstance(r["first_turn"][k], int):' 'if False:'
mut compare-first-turn-incomplete-accepted 'raise Unmeasurable("usage record first_turn incomplete")' 'pass'
mut zeroed-repeat-counted-differing 'if by_id[mid] != vals and any(vals.values()):' 'if by_id[mid] != vals:'
echo "RESULT killed=$killed survived=$survived"
[ "$survived" -eq 0 ]
