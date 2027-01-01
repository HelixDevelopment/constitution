#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_lumen_scoped_fresh_mutation_test.sh — §1.1 paired mutation test for CM-LUMEN-SCOPED-FRESH.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1) rather than decoration: a golden-good scope
# PASSes; each distinct DEFECT CLASS — hand-edited artifact, stale provenance stamp, a removed
# mandated exclusion class, a declared scope with no emitted artifact — makes it FAIL citing that
# class; a broken generator is BLIND rather than a pass; a project with no semantic scope is SKIP
# rather than a pass; and restoring the good state PASSes again (the gate re-evaluates live, it is
# not stuck red).
#
# Every mutation changes the CONDITION the gate asserts — never the gate, never an artefact of it.
# The generator under test is the REPOSITORY'S REAL ONE (inherited by reference, §11.4.177), so the
# "regenerates" assertion is exercised through the same code path production uses.
#
# All work happens in a disposable mktemp -d scratch tree (§11.4.84 — never the real working tree,
# §11.4.287). The real `.lumenignore` and scope DATA are only ever READ.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_lumen_scoped_fresh_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required.
#   1 — at least one sub-case did NOT behave as required (the gate is decoration).
#
# Classification: universal (§11.4.17).

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
repo_root="$(cd "$here/../.." && pwd)"
gate="${here}/cm_lumen_scoped_fresh.sh"
generator="${repo_root}/scripts/lumen/gen_lumenignore.py"

D="$(mktemp -d)"
trap 'rm -rf "$D"' EXIT
SCOPE="$D/config/lumen/scope.json"
IGNORE="$D/.lumenignore"

fail_count=0
OUT="$D/out.txt"
note() { echo "MUTATION-TEST: $*"; }
ok()   { note "OK   $*"; }
bad()  { note "BAD  $*"; fail_count=$((fail_count + 1)); }

run_gate() { bash "$gate" --root "$D" --scope "$SCOPE" --ignore "$IGNORE" --generator "$generator" --no-freshness >"$OUT" 2>&1; echo $?; }

expect() {                              # <label> <expected-rc> [<cite>]
  local label="$1" want="$2" cite="${3:-}" rc
  rc="$(run_gate)"
  if [ "$rc" -ne "$want" ]; then
    bad "$label rc=${rc} (expected ${want}) — output:"
    sed 's/^/      /' "$OUT"
    return
  fi
  if [ -n "$cite" ] && ! grep -qF "$cite" "$OUT"; then
    bad "$label rc correct but did NOT cite '$cite' — output:"
    sed 's/^/      /' "$OUT"
    return
  fi
  ok "$label (rc=${rc}${cite:+, cited '$cite'})"
}

# ---- scratch project with the real generator's inputs ----------------------
mkdir -p "$D/config/lumen" "$D/scripts/lumen"
for d in scripts tests skills actions config templates plugins progressive; do mkdir -p "$D/$d"; done
# The gate's positive control needle is '/.git/' (present in any conforming scope). The scratch
# tree must therefore BE a git root, or the needle cannot be emitted and every case reads BLIND.
git -C "$D" init -q
printf '#!/usr/bin/env bash\necho hi\n' > "$D/scripts/x.sh"
printf 'sample\n' > "$D/tests/y.txt"
cat > "$SCOPE" <<'JSON'
{
  "allow": ["scripts", "tests", "config"],
  "deny": ["**/__pycache__/", "**/*.log", "**/.env", "**/.env.*"],
  "root_files": true
}
JSON
regen() { python3 "$generator" --repo "$D" --scope "$SCOPE" --out "$IGNORE" >/dev/null 2>&1; }
regen || { echo "MUTATION-TEST: FATAL — fixture generation failed"; exit 1; }

# ---- M1 golden-good -------------------------------------------------------
expect "M1 golden-good" 0 "VERDICT: PASS"

# ---- M2 hand-edited artifact (drift) --------------------------------------
cp "$IGNORE" "$D/ignore.bak"
printf '/some/hand/added/line/\n' >> "$IGNORE"
expect "M2 hand-edited artifact" 1 "LUMEN_SCOPE regenerates FAIL"
cp "$D/ignore.bak" "$IGNORE"

# ---- M3 stale provenance stamp -------------------------------------------
cp "$IGNORE" "$D/ignore.bak"
sed -i 's/^# scope-sha256:.*/# scope-sha256: 0000000000000000000000000000000000000000000000000000000000000000/' "$IGNORE"
expect "M3 stale provenance stamp" 1 "LUMEN_SCOPE stamp FAIL"
cp "$D/ignore.bak" "$IGNORE"

# ---- M4 removed mandated exclusion class (secret class) -------------------
cp "$SCOPE" "$D/scope.bak"
python3 - "$SCOPE" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["deny"] = [x for x in d["deny"] if ".env" not in x]
json.dump(d, open(p, "w"), indent=2)
PY
regen
expect "M4 secret class removed from scope" 1 "LUMEN_SCOPE mandated-secret-env FAIL"
cp "$D/scope.bak" "$SCOPE"; regen

# ---- M5 no scope DATA at all => SKIP, never PASS --------------------------
mv "$SCOPE" "$D/scope.hidden"
expect "M5 no scope declared (latent)" 3 "VERDICT: SKIP"
mv "$D/scope.hidden" "$SCOPE"

# ---- M6 declared scope, no emitted artifact => FAIL ----------------------
mv "$IGNORE" "$D/ignore.hidden"
expect "M6 declared scope with no artifact" 1 "declared scope has no generated artifact"
mv "$D/ignore.hidden" "$IGNORE"

# ---- M7 broken generator => BLIND, never PASS ----------------------------
cat > "$D/broken_gen.py" <<'PY'
import sys
sys.stderr.write("synthetic generator failure\n")
raise SystemExit(7)
PY
rc="$(bash "$gate" --root "$D" --scope "$SCOPE" --ignore "$IGNORE" --generator "$D/broken_gen.py" --no-freshness >"$OUT" 2>&1; echo $?)"
if [ "$rc" -eq 2 ] && grep -qF "VERDICT: BLIND" "$OUT"; then
  ok "M7 broken generator is BLIND, not PASS (rc=2)"
else
  bad "M7 broken generator rc=${rc} (expected 2 BLIND) — output:"; sed 's/^/      /' "$OUT"
fi

# ---- M8 restore => PASS again (live re-evaluation, not stuck red) --------
expect "M8 restore returns to PASS" 0 "VERDICT: PASS"

# ---- M9 control-needle blindness is BLIND, not PASS ----------------------
# Blind the TRACKED artifact (the thing the instrument reads), not the generator: an artifact whose
# content cannot contain the positive needle must never yield a verdict — a zero-violation reading
# from an instrument that cannot see is exactly the false null §11.4.201(6)-(7) forbids.
cp "$IGNORE" "$D/ignore.bak"
: > "$IGNORE"
cat > "$D/empty_gen.py" <<'PY'
import sys
open(sys.argv[sys.argv.index("--out") + 1], "w").write("")
raise SystemExit(0)
PY
rc="$(bash "$gate" --root "$D" --scope "$SCOPE" --ignore "$IGNORE" --generator "$D/empty_gen.py" --no-freshness >"$OUT" 2>&1; echo $?)"
if [ "$rc" -eq 2 ] && grep -qF "positive control needle" "$OUT"; then
  ok "M9 positive control needle missed => BLIND (rc=2)"
else
  bad "M9 needle-blind artifact rc=${rc} (expected 2 BLIND) — output:"; sed 's/^/      /' "$OUT"
fi
cp "$D/ignore.bak" "$IGNORE"

# ---- M10 the real repository's own scope regenerates and PASSes ----------
# The generator lists only directory NAMES, so no file content is needed. M10 builds a skeleton root inside $D (already
# covered by the EXIT trap; no copy of the working tree, no second mktemp, §12.9/§11.4.84): the tracked .lumenignore,
# scope.json and the generator are copied, then one EMPTY directory is created per real top-level directory of the
# checkout, submodules included (symlinks skipped), and finally every "/name/" line of the tracked file that is still
# missing is materialised. Known limit (F4): that last loop creates the directory from the file under test, so a stale
# "/name/" line is masked; the lines "/*/" match nested entries too, not only top-level ones. Needs the generator to
# list names only; a generator change that reads file content must update this skeleton.
M10R="$D/m10"
mkdir -p "${M10R:?}/config/lumen" "${M10R:?}/scripts/lumen"
cp -a "${repo_root:?}/.lumenignore" "${M10R:?}/.lumenignore"
cp -a "${repo_root:?}/config/lumen/scope.json" "${M10R:?}/config/lumen/scope.json"
cp -a "${repo_root:?}/scripts/lumen/gen_lumenignore.py" "${M10R:?}/scripts/lumen/gen_lumenignore.py"
for m10_e in "${repo_root:?}"/* "${repo_root:?}"/.[!.]*; do
  [ -d "$m10_e" ] && [ ! -L "$m10_e" ] || continue
  m10_b="$(basename "$m10_e")"
  [ "$m10_b" = ".git" ] && continue
  mkdir -p "${M10R:?}/${m10_b:?}"
done
while IFS= read -r m10_l; do
  case "$m10_l" in /*/) m10_n="${m10_l%/}"; [ -d "${M10R:?}${m10_n}" ] || mkdir -p "${M10R:?}${m10_n}" ;; esac
done < "${repo_root:?}/.lumenignore"
rc="$(bash "$gate" --root "$M10R" --no-freshness >"$OUT" 2>&1; echo $?)"
rm -rf "${M10R:?}"
if [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; then
  ok "M10 real repository scope PASS or SKIP (rc=${rc}) — never a false FAIL"
else
  bad "M10 real repository rc=${rc} (expected 0 PASS or 3 SKIP) — output:"; sed 's/^/      /' "$OUT"; fail_count=$((fail_count + 1))
fi

# ---- M11 a skipped freshness check is announced ON the verdict line, never a bare PASS ------------
# An ambient XDG_DATA_HOME naming a directory with no Lumen data turns F5 into SKIP; the verdict must then say
# freshness was NOT checked (triage group 4, review F1).
XE="$(mktemp -d)"
rc="$(XDG_DATA_HOME="$XE" bash "$gate" --root "$D" --scope "$SCOPE" --ignore "$IGNORE" --generator "$generator" >"$OUT" 2>&1; echo $?)"
if [ "$rc" -eq 0 ] && grep -E '^VERDICT: PASS' "$OUT" | grep -qF "FRESHNESS NOT CHECKED"; then
  ok "M11 skipped freshness is announced on the PASS verdict line (rc=0)"
else
  bad "M11 rc=${rc}: PASS verdict line does not say freshness was not checked — output:"; sed 's/^/      /' "$OUT"
fi
rmdir "${XE:?}"

echo
if [ "$fail_count" -ne 0 ]; then
  note "RESULT: $fail_count sub-case(s) INCORRECT — CM-LUMEN-SCOPED-FRESH is decoration"
  exit 1
fi
note "RESULT: every sub-case behaved as required — CM-LUMEN-SCOPED-FRESH is load-bearing"
exit 0
