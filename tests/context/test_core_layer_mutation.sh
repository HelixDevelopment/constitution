#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done
# test_core_layer_mutation.sh — paired mutants for the L0 core part of scripts/context/build_layers.py (WP2).
# Purpose  : prove tests/context/test_core_layer.sh can FAIL: each mutant of the core generation must make it fail.
# Usage    : bash tests/context/test_core_layer_mutation.sh        (one suite run per mutant)
# Inputs   : the real generator, copied into a scratch tree whose other entries are symlinks to the real tree.
# Outputs  : one KILLED/SURVIVED/BROKEN line per mutant; exit 0 only if the clean copy passes and every mutant is killed.
# Side-effects: writes only inside a mktemp -d directory it removes at the end; no tracked file is edited.
# Depends  : bash, python3 (stdlib only).
# See also : docs/scripts/test_core_layer_mutation.md
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
T="$(mktemp -d)"; : "${T:?}"
trap 'chmod -R u+rwx "${T:?}" 2>/dev/null; rm -rf -- "${T:?}"' EXIT
killed=0; survived=0
mkcopy() { local d="$T/$1"; mkdir -p "$d/scripts/context" "$d/scripts/anchors" "$d/progressive" "$d/config"
  cp "$ROOT/scripts/context/build_layers.py" "$d/scripts/context/"; cp "$ROOT/scripts/anchors/anchor_lib.py" "$d/scripts/anchors/"
  cp "$ROOT/progressive/generate_split.py" "$d/progressive/"
  ln -s "$ROOT/Constitution.md" "$d/Constitution.md"; ln -s "$ROOT/config/context" "$d/config/context"
  local e; for e in "$ROOT"/progressive/*; do case "$(basename "$e")" in generate_split.py) ;; *) ln -s "$e" "$d/progressive/$(basename "$e")";; esac; done; }
runtest() { BUILD="$T/$1/scripts/context/build_layers.py" nice -n 15 bash "$HERE/test_core_layer.sh" >"$T/$1.out" 2>&1; }
mkcopy clean
if runtest clean; then echo "CONTROL clean copy passes"; else echo "CONTROL FAILED: clean copy does not pass"; tail -5 "$T/clean.out"; exit 1; fi
mut() { local n="$1"; shift; mkcopy "$n"
  if ! python3 -I - "$T/$n/scripts/context/build_layers.py" "$@" <<'PY'
import sys
p=sys.argv[1]; a=sys.argv[2:]; s=open(p).read()
for old,new in zip(a[0::2],a[1::2]):
    if s.count(old)!=1:
        sys.stderr.write("mutation anchor found %d times: %r\n"%(s.count(old),old[:60])); sys.exit(3)
    s=s.replace(old,new)
open(p,"w").write(s)
PY
  then echo "BROKEN   $n (anchor missing)"; survived=$((survived+1)); return; fi
  if runtest "$n"; then echo "SURVIVED $n"; survived=$((survived+1)); else echo "KILLED   $n"; killed=$((killed+1)); fi; }
mut date-in-data-allowed 'if DATE_RE.search(blob) or HOST_PATH_RE.search(blob):' 'if False:'
mut l0-budget-ignored 'if n > L0_BUDGET:
        raise Fatal(f"L0 core is' 'if False:
        raise Fatal(f"L0 core is'
mut duplicate-anchor-allowed 'if r["anchor"] in seen:' 'if False:'
mut empty-status-check-allowed 'for k in ("status_check", "pointers"):' 'for k in ("pointers",):'
mut core-not-compared-in-check 'for rel in ("catalog.json", "rules_manifest.json", "index.md", "cards.json", "core.md"):' 'for rel in ("catalog.json", "rules_manifest.json", "index.md", "cards.json"):'
mut span-verbatim-not-checked 'vp = verbatim_problem(text, rb.decode("utf-8"))
            if vp:
                raise Fatal(f"core rule {a}: {vp}")' 'pass'
mut reviewed-sha-not-checked 'if r["reviewed_sha"] != sha256_bytes(rb)[:SHA_LEN]:' 'if False:'
mut l0-bytes-wrong-in-limits '"l0_bytes": l0,' '"l0_bytes": l0 + 1,'
mut core-form-limit-wrong '"core_form_limit_bytes": CORE_FORM_LIMIT,' '"core_form_limit_bytes": CORE_FORM_LIMIT + 1,'
mut missing-core-data-passes 'except OSError as e:
        raise Fatal(f"cannot read {p}: {e}", 2)' 'except OSError as e:
        raise Fatal(f"cannot read {p}: {e}", 0)'
mut host-path-in-data-allowed 'if DATE_RE.search(blob) or HOST_PATH_RE.search(blob):' 'if DATE_RE.search(blob):'
mut generated-core-scan-dropped 'if DATE_RE.search(out) or HOST_PATH_RE.search(out) or "docs/accesses" in out:' 'if False:'
mut invalid-json-exits-0 'raise Fatal(f"{p} is not valid JSON: {e}", 2)' 'raise Fatal(f"{p} is not valid JSON: {e}", 0)'
mut date-refusal-iso-only 'DATE_RE = re.compile(r"\d{4}[-/.]\d{1,2}[-/.]\d{1,2}|' 'DATE_RE = re.compile(r"\d{4}-\d{2}-\d{2}|'
mut path-refusal-narrow 'var|opt|srv)/|~/)")' 'var)/)")'
# core-form-limit in build/check: with L0 <= 6144 and L1 <= 6144 the sum cannot pass 12288, so removing that check is an equivalent mutant (the per-layer budgets already bound it).
# unknown-anchor: the early check in render_core and the later one in build_into name the same condition; removing one is an equivalent mutant (defence in depth), so it is not listed.
echo "killed $killed, survived $survived"
[ "$survived" -eq 0 ]
