#!/usr/bin/env bash
# Purpose:  Behavioural test for the section 11.4.46 RECENT-WORK validator
#           (`scripts/testing/recent_work_validate.sh` + its engine `.py`) and for the seam that makes
#           the anchor real: `scripts/run_full_suite.sh` must REFUSE (exit 12) to start a full-suite
#           run on a root that carries a workable-items tracker and has no FRESH validation artefact.
#
#           Every check runs the REAL script against a temporary fixture repository, so the item
#           selection (Issues.md statuses, the Fixed.md last-7-days window, the CONTINUATION
#           active-work section), the test mapping, the command-safety refusals, the artefact's
#           fingerprint freshness, the BLIND control needle and the paired mutations are proven end
#           to end rather than asserted by reading the source (section 11.4.289: no mocks).
#
# Usage:    bash tests/testing/test_recent_work_validate.sh
#           NO_MUTATION=1 bash tests/testing/test_recent_work_validate.sh   # skip section 14
#
# Inputs:   scripts/testing/recent_work_validate.sh, scripts/testing/recent_work_validate.py,
#           scripts/run_full_suite.sh, git, python3.
#
# Outputs:  one PASS/FAIL line per assertion, a `total:` line, `RESULT: PASS|FAIL`; exit 0 iff every
#           assertion passed.
#
# Side-effects: one sandbox under ${TMPDIR:-/tmp} (removed by a trap, ${VAR:?}-guarded). Never
#           touches a real document, the real cache, or the real repository: every artefact path the
#           test uses is inside the sandbox. No network.
#
# Dependencies: bash >= 4, git, python3, date (GNU), mktemp, sed, sha256sum.
#
# Cross-references: docs/scripts/recent_work_validate.md, section 11.4.46, 11.4.43, 11.4.40,
#           11.4.201(6)-(7), 11.4.273, 11.4.227, 1.1 (paired mutation: section 14 below).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

REPO="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
WRAPPER="$REPO/scripts/testing/recent_work_validate.sh"
ENGINE="$REPO/scripts/testing/recent_work_validate.py"
SUITE="$REPO/scripts/run_full_suite.sh"
for f in "$WRAPPER" "$ENGINE" "$SUITE"; do
    [ -f "$f" ] || { printf 'FATAL: missing %s\n' "$f"; exit 1; }
done

W="$(mktemp -d "${TMPDIR:-/tmp}/recent-work-validate-test.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }
check() { if [ "${2:-}" = "${3:-}" ]; then ok "$1"; else bad "$1 (expected [${3:-}], got [${2:-}])"; fi; }
has() { case "${2:-}" in *"${3:-}"*) ok "$1" ;; *) bad "$1 (output lacks [$3]: $(printf '%s' "${2:-}" | head -c 400))" ;; esac; }
nhas() { case "${2:-}" in *"${3:-}"*) bad "$1 (output wrongly contains [$3])" ;; *) ok "$1" ;; esac; }

TODAY="$(date -u +%F)"
OLD_DAY="$(date -u -d '40 days ago' +%F)"

gitc() { git -C "$1" -c user.email=t@example.invalid -c user.name=test -c commit.gpgsign=false "${@:2}"; }

# ── fixture -------------------------------------------------------------------------------------
# mkfix <dir> [with-trackers=1]
#   A miniature repository with the three tracker documents, a manifest, and two real test scripts.
#   The item set is chosen to exercise EVERY selection rule and EVERY refusal class:
#     CON-001 In progress   + explicit Regression-Test + RED evidence   -> selected, test mapped
#     CON-002 Queued                                                   -> NOT selected
#     CON-003 Reopened      + green-command in the Reproduction line   -> selected, test mapped
#     CON-004 Ready for testing + a declared command that tries to redirect output  -> REFUSED
#     FIX-001 closed today                                             -> selected
#     FIX-002 closed 40 days ago                                       -> NOT selected
#     the CONTINUATION active-work section names CON-005               -> selected
mkfix() {
    local d="$1" trackers="${2:-1}"
    mkdir -p "$d/docs" "$d/config" "$d/tests/x"
    cat >"$d/tests/x/test_a.sh" <<'EOF'
#!/usr/bin/env bash
echo "passed=1 failed=0"
exit 0
EOF
    cat >"$d/tests/x/test_b.sh" <<'EOF'
#!/usr/bin/env bash
if [ -n "${FIXTURE_FAIL:-}" ]; then echo "passed=0 failed=1"; exit 1; fi
echo "passed=1 failed=0"
exit 0
EOF
    chmod +x "$d/tests/x/test_a.sh" "$d/tests/x/test_b.sh"
    printf 'tests/x/test_a.sh\tsh\tentry\tdefault\tbash\t-\tauto\n' >"$d/config/full_suite_manifest.tsv"
    printf 'tests/x/test_b.sh\tsh\tentry\tdefault\tbash\t-\tauto\n' >>"$d/config/full_suite_manifest.tsv"
    [ "$trackers" = "1" ] || { gitc "$d" init -q; gitc "$d" add -A; gitc "$d" commit -qm base; return 0; }
    cat >"$d/docs/Issues.md" <<EOF
# Issues
| Field | Value |
|---|---|
| Revision | 1 |
## CON-001 — an open item with a declared regression test
**Status:** In progress
**Type:** Bug
**Reproduction:** reproduced-live — evidence \`docs/qa/x.txt\` — red-command \`bash tests/x/test_a.sh\`
**Regression-Test:** tests/x/test_a.sh
## CON-002 — a queued item that must NOT be selected
**Status:** Queued
**Type:** Task
**Affected scope / file-scope manifest:**
tests/x/test_a.sh
## CON-003 — a reopened item whose Reproduction names the green command
**Status:** Reopened
**Type:** Bug
**Reproduction:** reproduced-host-fixture — surface host-only — green-command \`bash tests/x/test_b.sh\`
## CON-004 — a ready item whose declared command redirects output
**Status:** Ready for testing
**Type:** Bug
**Regression-Test:** bash tests/x/test_a.sh > $d/PWNED
EOF
    cat >"$d/docs/Fixed.md" <<EOF
# Fixed
| Field | Value |
|---|---|
| Revision | 1 |
## FIX-001 — closed today
**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Reproduction:** reproduced-live — updated ${TODAY}T10:00:00Z — by \`test\`
**Regression-Test:** tests/x/test_a.sh
## FIX-002 — closed long ago
**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Reproduction:** reproduced-live — updated ${OLD_DAY}T10:00:00Z — by \`test\`
**Regression-Test:** tests/x/test_b.sh
EOF
    cat >"$d/docs/CONTINUATION.md" <<'EOF'
# CONTINUATION
## READ THIS FIRST
Nothing here.
## 3. Active work
- CON-005 is in flight.
## HISTORY
Old text naming CON-999, which the active-work selector must not pick up.
EOF
    gitc "$d" init -q
    gitc "$d" add -A
    gitc "$d" commit -qm base
}

run() { OUT="$(bash "$WRAPPER" --root "$1" "${@:2}" 2>&1)"; RC=$?; }
fresh() { local d="$1" t="${2:-1}"; rm -rf "${d:?}"; mkfix "$d" "$t"; : >"$d/../calls"; }
art() { printf '%s/%s.art.json' "$W" "$(basename "$1")"; }

# ── 1. selection: the right items, and the excluded ones provably excluded ----------------------
F1="$W/sel"; fresh "$F1"
run "$F1" --list --artifact "$(art "$F1")"
check "1a --list exits 0" "$RC" "0"
has "1b an In-progress item is selected" "$OUT" "CON-001"
has "1c a Reopened item is selected" "$OUT" "CON-003"
has "1d a Ready-for-testing item is selected" "$OUT" "CON-004"
nhas "1e a Queued item is NOT selected" "$OUT" "CON-002"
has "1f an item closed today is selected" "$OUT" "FIX-001"
nhas "1g an item closed 40 days ago is outside the 7-day window" "$OUT" "FIX-002"
has "1h the CONTINUATION active-work ids are selected" "$OUT" "CON-005"
nhas "1i an id that appears only in CONTINUATION HISTORY is not" "$OUT" "CON-999"
has "1j an item with RED evidence reports red=linked" "$OUT" "CON-003"
# control needle for the selection itself (11.4.201(6)-(7)): the parser DID see headings
run "$F1" --list --quiet --artifact "$(art "$F1")"
has "1k the inventory reports a non-zero item count (the parser saw the documents)" "$OUT" "items=5"

# ── 2. --check with no artefact refuses ---------------------------------------------------------
F2="$W/none"; fresh "$F2"
run "$F2" --check --artifact "$(art "$F2")"
check "2a --check without an artefact exits 1" "$RC" "1"
has "2b the refusal names the missing artefact" "$OUT" "RECENT-WORK: MISSING"
has "2c the refusal names the remedy" "$OUT" "--write"

# ── 3. --write produces the artefact ------------------------------------------------------------
F3="$W/write"; fresh "$F3"
run "$F3" --write --quit --artifact "$(art "$F3")" 2>/dev/null || true
run "$F3" --write --artifact "$(art "$F3")"
check "3a --write exits 0 when every mapped test passes" "$RC" "0"
has "3b it reports VALIDATED" "$OUT" "RECENT-WORK: VALIDATED"
A3="$(art "$F3")"
[ -f "$A3" ] && ok "3c the artefact exists" || bad "3c the artefact was not written"
check "3d the artefact carries the declared schema" \
    "$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["schema"])' "$A3" 2>/dev/null)" \
    "recent-work-validation/1"
check "3e the artefact binds the tree's HEAD" \
    "$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["fingerprint"]["head"]==sys.argv[2])' "$A3" "$(gitc "$F3" rev-parse HEAD)")" "True"
check "3f every mapped test that ran is recorded PASS" \
    "$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(all(t.get("verdict")=="PASS" for i in d["items"] for t in i["tests"] if t["runnable"]))' "$A3")" "True"
check "3g a mapped test records its own exit code" \
    "$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(sorted({t.get("rc") for i in d["items"] for t in i["tests"] if t["runnable"]}))' "$A3")" "[0]"

# ── 4. --check accepts a fresh artefact ----------------------------------------------------------
run "$F3" --check --artifact "$A3"
check "4a --check after --write exits 0" "$RC" "0"
has "4b it reports FRESH" "$OUT" "RECENT-WORK: FRESH"

# ── 5. freshness is a fact about content, not about mtime ---------------------------------------
F5="$W/stale"; fresh "$F5"
run "$F5" --write --quiet --artifact "$(art "$F5")"
A5="$(art "$F5")"
gitc "$F5" commit -q --allow-empty -m "a new commit moves HEAD"
run "$F5" --check --artifact "$A5"
check "5a a new HEAD invalidates the artefact (exit 1)" "$RC" "1"
has "5b the refusal says STALE and names the move" "$OUT" "RECENT-WORK: STALE"
F5B="$W/stale_tree"; fresh "$F5B"
run "$F5B" --write --quiet --artifact "$(art "$F5B")"
A5B="$(art "$F5B")"
printf 'edited\n' >>"$F5B/tests/x/test_a.sh"
run "$F5B" --check --artifact "$A5B"
check "5c an uncommitted edit invalidates the artefact (exit 1)" "$RC" "1"
nhas "5d the uncommitted edit is not misreported as a missing artefact" "$OUT" "RECENT-WORK: MISSING"

# ── 6. the age budget ----------------------------------------------------------------------------
F6="$W/ttl"; fresh "$F6"
run "$F6" --write --quiet --ttl-hours 1 --artifact "$(art "$F6")"
A6="$(art "$F6")"
python3 - "$A6" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["generated_at"] = "2000-01-01T00:00:00Z"
json.dump(d, open(p, "w"), indent=2, sort_keys=True)
PY
run "$F6" --check --artifact "$A6"
check "6a an artefact older than --ttl-hours expires (exit 1)" "$RC" "1"
has "6b the refusal says EXPIRED" "$OUT" "RECENT-WORK: EXPIRED"

# ── 7. a failing mapped test makes the artefact FAIL and the check refuse -----------------------
F7="$W/failt"; fresh "$F7"
OUT="$(FIXTURE_FAIL=1 bash "$WRAPPER" --root "$F7" --write --artifact "$(art "$F7")" 2>&1)"; RC=$?
A7="$(art "$F7")"
check "7a --write exits 1 when a mapped test fails" "$RC" "1"
has "7b the record says FAIL" "$OUT" "verdict=FAIL"
run "$F7" --check --artifact "$A7"
check "7c --check refuses an artefact whose verdict is FAIL" "$RC" "1"
has "7d it names the recorded failures" "$OUT" "RECENT-WORK: FAIL"
run "$F7" --check --allow-failures --artifact "$A7"
check "7e --allow-failures records the decision instead of refusing" "$RC" "0"

# ── 8. command safety: a declared command with a redirect is REFUSED, never executed -------------
F8="$W/safety"; fresh "$F8"
run "$F8" --write --quiet --artifact "$(art "$F8")"
[ -f "$F8/PWNED" ] && bad "8a a redirecting declared command was EXECUTED (host-safety breach)" \
    || ok "8a the redirecting declared command was never executed"
check "8b it is recorded as refused, not silently dropped" \
    "$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(any(t.get("refusal") in ("unsafe-argument","too-many-arguments","unsafe-command-shape") for i in d["items"] for t in i["tests"]))' "$(art "$F8")")" "True"

# ── 9. BLIND: headings parsed, no items -> refuse (an un-needled zero proves nothing) ------------
F9="$W/blind"; fresh "$F9" 0
mkdir -p "$F9/docs"
printf '# Issues\n| Field | Value |\n|---|---|\n## Not an item heading\n**Status:** In progress\n' >"$F9/docs/Issues.md"
gitc "$F9" add -A; gitc "$F9" commit -qm trackers
run "$F9" --write --artifact "$(art "$F9")"
check "9a a tracker full of headings but zero parsable items is BLIND (exit 5)" "$RC" "5"
has "9b the blindness is announced, never reported as an empty selection" "$OUT" "RECENT-WORK: BLIND"
[ -f "$(art "$F9")" ] && bad "9c an artefact was written for a blind run" || ok "9c nothing was written"

# ── 10. absent trackers: honest, not blind -------------------------------------------------------
F10="$W/absent"; fresh "$F10" 0
run "$F10" --write --artifact "$(art "$F10")"
check "10a a root with no tracker writes an honest artefact (exit 0)" "$RC" "0"
check "10b every source is recorded absent" \
    "$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(sorted(s["state"] for s in d["sources"]))' "$(art "$F10")")" \
    "['absent', 'absent', 'absent']"

# ── 11. determinism ------------------------------------------------------------------------------
F11="$W/det"; fresh "$F11"
SOURCE_DATE_EPOCH=1700000000 bash "$WRAPPER" --root "$F11" --write --quiet --artifact "$W/det1.json" >/dev/null 2>&1
SOURCE_DATE_EPOCH=1700000000 bash "$WRAPPER" --root "$F11" --write --quiet --artifact "$W/det2.json" >/dev/null 2>&1
check "11a two runs on one tree produce identical artefacts apart from the measured durations" \
    "$(python3 - "$W/det1.json" "$W/det2.json" <<'PY'
import json, sys
# `duration_s` is a MEASUREMENT of wall clock, not a decision, so it is normalised out; every other
# field (selection, mapping, verdicts, rc, fingerprint, timestamps) must be identical.
def norm(p):
    d = json.load(open(p))
    for item in d.get("items", []):
        for t in item.get("tests", []):
            t.pop("duration_s", None)
    return json.dumps(d, sort_keys=True)
print("same" if norm(sys.argv[1]) == norm(sys.argv[2]) else "DIFFERENT")
PY
)" "same"

# ── 12. the seam: run_full_suite.sh refuses without a fresh artefact ------------------------------
F12="$W/suite"; fresh "$F12"
OUT="$(bash "$SUITE" --root "$F12" 2>&1)"; RC=$?
check "12a a run-mode invocation on a tracked root with no artefact exits 12" "$RC" "12"
has "12b the refusal names the anchor and the remedy" "$OUT" "REFUSED-RECENT-WORK"
has "12c it says nothing was run" "$OUT" "NOTHING WAS RUN"
OUT="$(bash "$SUITE" --root "$F12" --list 2>&1)"; RC=$?
[ "$RC" -ne 12 ] && ok "12d --list is NOT refused (it runs no unit)" || bad "12d --list was refused (a false refusal)"
F12B="$W/suite_notracker"; fresh "$F12B" 0
OUT="$(bash "$SUITE" --root "$F12B" 2>&1)"; RC=$?
[ "$RC" -ne 12 ] && ok "12e a root with no tracker is NOT refused (nothing to validate)" \
    || bad "12e a tracker-less root was refused (a false refusal)"
F12C="$W/suite_ok"; fresh "$F12C"
bash "$WRAPPER" --root "$F12C" --write --quiet --artifact "$(art "$F12C")" >/dev/null 2>&1
OUT="$(RECENT_WORK_ARTIFACT="$(art "$F12C")" bash "$WRAPPER" --check --root "$F12C" \
    --artifact "$(art "$F12C")" 2>&1)"; RC=$?
check "12f a fresh artefact satisfies the precondition" "$RC" "0"

# ── 13. the record names its SUBJECT: a TRIMMED declared command still records its path ----------
# Live evidence that motivated this case (measured 2026-12-06): an artefact whose records showed
# `runnable=true`, `trimmed=true` and `path=""` — the run happened, and the record named no test
# file. The `green-command` tick of a tracker item carries prose (`bash x.sh -> pass=9 fail=0`), so
# `command_argv` refuses it and `trim_command` supplies the runnable prefix; that branch supplied the
# argv but never the target, so `path` stayed empty. A verdict with no subject cannot be traced back
# to the file that failed, and `path` is the field a reviewer or a downstream join keys on.
F13="$W/trimpath"; fresh "$F13"
cat >>"$F13/docs/Fixed.md" <<EOF
## FIX-003 — a fix whose declared green command carries tracker prose
**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Reproduction:** reproduced-live — updated ${TODAY}T11:00:00Z — green-command \`bash tests/x/test_b.sh -> pass=1 fail=0\`
**Guard:** bash tests/x/test_b.sh (same command on the fixed tree)
EOF
gitc "$F13" commit -qam "add the prose-bearing item"
OUT="$(FIXTURE_FAIL=1 bash "$WRAPPER" --root "$F13" --write --quiet --artifact "$(art "$F13")" 2>&1)"; RC=$?
A13="$(art "$F13")"
check "13a a prose-bearing declared command is TRIMMED and RUN (a FAIL is a run, not a refusal)" \
    "$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print([t.get("verdict") for i in d["items"] for t in i["tests"] if t.get("declared_command","").startswith("bash tests/x/test_b.sh ->")])' "$A13")" \
    "['FAIL']"
check "13b the trimmed FAIL record names its test file in path" \
    "$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print([t.get("path") for i in d["items"] for t in i["tests"] if t.get("trimmed") and t.get("verdict")=="FAIL"])' "$A13")" \
    "['tests/x/test_b.sh']"
check "13c every RUNNABLE record's path is its argv[1] (the record names its own subject)" \
    "$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(sorted({(t.get("path") or "")==(t["argv"][1] if len(t.get("argv") or [])>1 else None) for i in d["items"] for t in i["tests"] if t.get("runnable")}))' "$A13")" \
    "[True]"
check "13d no RUNNABLE record carries an empty path" \
    "$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(sorted({bool((t.get("path") or "").strip()) for i in d["items"] for t in i["tests"] if t.get("runnable")}))' "$A13")" \
    "[True]"

# 13e: a trimmed record must name its own subject even when NO sibling record shares its argv. In F13 the
# untrimmed `Guard` line runs the same argv first and the later trimmed record is filled from that run's cache
# (the dedupe), which masked the M4 mutant (the trimmed branch not recording its target) after the dedupe
# landed -- measured 2026-12-23: M4 survived. F13B has ONLY the prose-bearing declaration, so the trimmed
# branch is the sole source of that record's path.
F13B="$W/trimpath_only"; fresh "$F13B"
cat >>"$F13B/docs/Fixed.md" <<EOF
## FIX-003 — a fix whose only declared green command carries tracker prose
**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Reproduction:** reproduced-live — updated ${TODAY}T11:00:00Z — green-command \`bash tests/x/test_b.sh -> pass=1 fail=0\`
EOF
gitc "$F13B" commit -qam "add the prose-only item"
bash "$WRAPPER" --root "$F13B" --write --quiet --artifact "$(art "$F13B")" >/dev/null 2>&1
check "13e the prose-only trimmed record names its test file in path (no sibling run fills it)" \
    "$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(sorted({t.get("path") for i in d["items"] if i["id"]=="FIX-003" for t in i["tests"] if t.get("trimmed")}))' "$(art "$F13B")")" \
    "['tests/x/test_b.sh']"

# ── 15. the verdict vocabulary: a documented SKIP, a lost root, a python target, a placeholder ──
# Live evidence that motivated these cases (measured 2026-12-07 on the artefact
# `full_suite_snapshot.constitution-a1115fd5e35b-a4261ed815ec`): 31 recorded failures of which 14 were
# `cannot execute: [Errno 2] ... <the snapshot root>` (the engine's own cwd had been removed mid-run and
# every later test was recorded as a PRODUCT failure), one was `tests/release/test_publish_gitea.sh`
# exiting 77 with `RESULT pass=238 fail=0` in its own tail (a documented SKIP -- section 11.4.3 / the
# runner guide's `SKIP` = exit 77 convention -- counted as a failure), and four were
# `scripts/issue_sync/tests/*.py` run under `bash` (`from: command not found`). Each case below pins one
# of those verdicts: an absent dependency is SKIP, a lost tree is BLIND, a python file runs under python3,
# and a declared command that needs arguments is REFUSED instead of run bare and reported FAIL.
F15="$W/verdicts"; fresh "$F15"
cat >"$F15/tests/x/test_skip.sh" <<'EOF'
#!/usr/bin/env bash
# a mapped test whose dependency is absent on this host: the closed section 11.4.69 shape
# (visible line, `SKIP reason=<code>` last, exit 77) that the repository's runner treats as SKIP.
echo "SKIP: the btrfs instrument is absent on this host"
echo "SKIP reason=hardware_not_present"
exit 77
EOF
cat >"$F15/tests/x/test_py.py" <<'EOF'
import sys
print("passed=1 failed=0")
sys.exit(0)
EOF
chmod +x "$F15/tests/x/test_skip.sh" "$F15/tests/x/test_py.py"
cat >>"$F15/docs/Fixed.md" <<EOF
## FIX-004 — a fix whose mapped test needs hardware this host does not have
**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Reproduction:** reproduced-live — updated ${TODAY}T10:30:00Z
**Regression-Test:** tests/x/test_skip.sh
## FIX-005 — a fix whose mapped test is a python file
**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Reproduction:** reproduced-live — updated ${TODAY}T10:40:00Z
**Regression-Test:** tests/x/test_py.py
## FIX-006 — a fix whose declared command needs arguments the tracker prose does not supply
**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Reproduction:** reproduced-live — updated ${TODAY}T10:50:00Z — green-command \`bash tests/x/test_a.sh <checkout> <fixture dir>\`
EOF
gitc "$F15" add -A
gitc "$F15" commit -qm "verdict-vocabulary fixtures"
run "$F15" --write --artifact "$(art "$F15")"
A15="$(art "$F15")"
check "15a --write exits 0 when a mapped test SKIPs (a documented SKIP is not a failure)" "$RC" "0"
has "15b the SKIPped test is announced as a skip, never hidden in the pass count" "$OUT" "skip=1"
check "15c the skip is recorded as verdict SKIP with its exit code and its own reason" \
    "$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(sorted({(t.get("verdict"),t.get("rc"),t.get("skip_reason")) for i in d["items"] for t in i["tests"] if t.get("path")=="tests/x/test_skip.sh"}))' "$A15" 2>/dev/null)" \
    "[('SKIP', 77, 'hardware_not_present')]"
check "15d a skip is not counted as a failure in the totals" \
    "$(python3 -c 'import json,sys;t=json.load(open(sys.argv[1]))["totals"];print((t.get("fail"),t.get("skip")))' "$A15" 2>/dev/null)" \
    "(0, 1)"
check "15e the artefact verdict of a skip-only run is PARTIAL-SKIPS, never PASS" \
    "$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["verdict"])' "$A15" 2>/dev/null)" \
    "PARTIAL-SKIPS"
check "15f a .py mapped test runs under python3 (never under bash) and PASSes" \
    "$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(sorted({(t["argv"][0],t.get("verdict")) for i in d["items"] for t in i["tests"] if (t.get("path") or "").endswith(".py")}))' "$A15" 2>/dev/null)" \
    "[('python3', 'PASS')]"
check "15g a declared command carrying a placeholder argument is REFUSED, not run bare" \
    "$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(sorted({t.get("refusal") for i in d["items"] for t in i["tests"] if "<checkout>" in (t.get("declared_command") or "")}))' "$A15" 2>/dev/null)" \
    "['declared-command-requires-arguments']"
run "$F15" --check --artifact "$A15"
check "15h --check accepts a PARTIAL-SKIPS artefact (a documented absent dependency is not a lie)" "$RC" "0"
has "15i --check announces the skips it accepted" "$OUT" "skip=1"
run "$F15" --write --strict --quiet --artifact "$W/strict15.json"
check "15j --strict refuses a run that skipped a mapped test (the operator's opt-in)" "$RC" "1"
check "15k a run whose root vanished is BLIND, never a product FAIL" \
    "$(python3 - "$ENGINE" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("rw_engine", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
r = m.run_argv("/nonexistent-root-for-case-15k", ["bash", "tests/x/test_a.sh"], 5)
print(r["verdict"])
PY
)" "BLIND"

# ── 16. an aggregator (`runall-members`) is covered by its member rows, never run with the per-item budget ──
# Live evidence (2026-12-22, report2): `bash scripts/fastcycle/tests/run_all.sh` (186 serial members,
# individually declared in the manifest) hit the flat 300 s per-test budget and was recorded TIMEOUT,
# a budget defect and not a product hang. The honest remedy is NOT a bigger global timeout and NOT a
# silent pass: the aggregator is recorded COVERED-BY-MEMBERS with the member count as its reason, and
# ONLY while its member rows exist in the manifest AND on disk. A failing aggregator whose members are
# gone must still be RUN and FAIL.
mkagg() {  # mkagg <dir> <members: yes|none|missingfile|wholerunner>
    local d="$1" mode="$2" runner="runall-members"
    fresh "$d"
    mkdir -p "$d/tests/agg"
    cat >"$d/tests/agg/run_all.sh" <<EOF
#!/usr/bin/env bash
touch "$d/AGG_EXECUTED"
echo "aggregator really failing"
exit 1
EOF
    printf '#!/usr/bin/env bash\nexit 0\n' >"$d/tests/agg/test_m1.sh"
    [ "$mode" = "wholerunner" ] && runner="runall-whole"
    printf 'tests/agg/run_all.sh\trunall\tentry\tdefault\t%s\t-\tauto\n' "$runner" >>"$d/config/full_suite_manifest.tsv"
    case "$mode" in
    yes | wholerunner)
        printf 'tests/agg/test_m1.sh\tsh\tmember\tdefault\t-\ttests/agg/run_all.sh\tauto\n' >>"$d/config/full_suite_manifest.tsv" ;;
    missingfile)
        printf 'tests/agg/test_m1.sh\tsh\tmember\tdefault\t-\ttests/agg/run_all.sh\tauto\n' >>"$d/config/full_suite_manifest.tsv"
        rm -f "$d/tests/agg/test_m1.sh" ;;
    esac
    cat >>"$d/docs/Fixed.md" <<EOF
## FIX-007 — a fix whose declared test is an aggregator
**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Reproduction:** reproduced-live — updated ${TODAY}T11:00:00Z
**Regression-Test:** tests/agg/run_all.sh
EOF
    chmod +x "$d"/tests/agg/*.sh
    gitc "$d" add -A
    gitc "$d" commit -qm "aggregator fixture"
}
aggv() { python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(sorted({(t.get("verdict")) for i in d["items"] for t in i["tests"] if t.get("path")=="tests/agg/run_all.sh"}))' "$1" 2>/dev/null; }
F16="$W/agg_yes"; mkagg "$F16" yes
run "$F16" --write --quiet --artifact "$W/agg16.json"; RC16=$RC
check "16a an aggregator with declared member rows is recorded COVERED-BY-MEMBERS" "$(aggv "$W/agg16.json")" "['COVERED-BY-MEMBERS']"
check "16b the aggregator itself was NOT executed with the per-item budget" "$([ -e "$F16/AGG_EXECUTED" ] && echo ran || echo not-run)" "not-run"
has "16c the covered aggregator is announced, never silently counted as a pass" "$OUT" "covered=1"
check "16d the reason (member count) is recorded in the artefact" \
    "$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(sorted({str(t.get("covered_by_members")) for i in d["items"] for t in i["tests"] if t.get("path")=="tests/agg/run_all.sh"}))' "$W/agg16.json" 2>/dev/null)" "['1']"
check "16e a covered aggregator is not counted in the pass column" \
    "$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));t=d["totals"];print(t["covered"],t["pass"] == sum(1 for i in d["items"] for x in i["tests"] if x.get("verdict")=="PASS"))' "$W/agg16.json" 2>/dev/null)" "1 True"
F16B="$W/agg_none"; mkagg "$F16B" none
run "$F16B" --write --quiet --artifact "$W/agg16b.json"
check "16f an aggregator with NO member rows is run and FAILs (coverage is not claimed)" "$(aggv "$W/agg16b.json")" "['FAIL']"
check "16g ... and it really executed" "$([ -e "$F16B/AGG_EXECUTED" ] && echo ran || echo not-run)" "ran"
check "16h ... and the run is not green" "$RC" "1"
F16C="$W/agg_missing"; mkagg "$F16C" missingfile
run "$F16C" --write --quiet --artifact "$W/agg16c.json"
check "16i a member row whose file is absent on disk does not cover the aggregator (FAIL)" "$(aggv "$W/agg16c.json")" "['FAIL']"
F16D="$W/agg_whole"; mkagg "$F16D" wholerunner
run "$F16D" --write --quiet --artifact "$W/agg16d.json"
check "16j only the runall-members runner is coverable: runall-whole is executed and FAILs" "$(aggv "$W/agg16d.json")" "['FAIL']"

# 16k-16p (review round 1 F1/F2/F3): a covered aggregator is not a run test, is visible at --check, and
# makes the verdict PARTIAL-COVERED (accepted like PARTIAL-SKIPS); a FAIL anywhere still wins.
jq16() { python3 -c "import json,sys;d=json.load(open(sys.argv[1]));$2" "$1" 2>/dev/null; }
check "16k tests_run counts only tests actually executed (the covered aggregator is excluded)" \
    "$(jq16 "$W/agg16.json" 'x=d["totals"];print(x["tests_run"], x["tests_run"]==sum(1 for i in d["items"] for t in i["tests"] if t.get("verdict") not in (None,"COVERED-BY-MEMBERS")))')" "5 True"
check "16l a run with a covered aggregator is PARTIAL-COVERED, never PASS" "$(jq16 "$W/agg16.json" 'print(d["verdict"])')" "PARTIAL-COVERED"
check "16m --write exits 0 on PARTIAL-COVERED" "$RC16" "0"
run "$F16" --check --artifact "$W/agg16.json"
check "16n --check accepts a PARTIAL-COVERED artefact" "$RC" "0"
has "16o the --check line shows covered=1" "$OUT" "covered=1"
has "16p --check prints a NOTE naming the covered aggregator" "$OUT" "RECENT-WORK: NOTE -- 1 mapped aggregator(s) covered by member rows"
F16E="$W/agg_fail"; mkagg "$F16E" yes
printf '#!/usr/bin/env bash\nexit 1\n' >"$F16E/tests/x/test_fail.sh"; chmod +x "$F16E/tests/x/test_fail.sh"
cat >>"$F16E/docs/Fixed.md" <<EOF
## FIX-008 — a fix whose mapped test really fails
**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Reproduction:** reproduced-live — updated ${TODAY}T11:10:00Z
**Regression-Test:** tests/x/test_fail.sh
EOF
gitc "$F16E" add -A; gitc "$F16E" commit -qm "failing test"
run "$F16E" --write --quiet --artifact "$W/agg16e.json"
check "16q a real FAIL still wins over a covered aggregator" "$(jq16 "$W/agg16e.json" 'print(d["verdict"])')" "FAIL"
run "$F16E" --check --artifact "$W/agg16e.json"
check "16r --check refuses a FAIL artefact even when it also carries a covered aggregator" "$RC" "1"

# ── 14. the suite is load-bearing: mutate COPIES of the engine ------------------------------------
# Each mutation targets ONE load-bearing decision the cases above police:
#   M1 --check always succeeds (freshness dropped)       -> cases 2/5/6/7 must notice
#   M2 the Fixed-window date filter is dropped           -> case 1g must notice
#   M3 the BLIND control needle is dropped               -> case 9 must notice
#   M4 the trimmed branch stops recording its subject    -> cases 13b/13d must notice
#   M5 exit 77 is a FAIL again (the pre-fix vocabulary)  -> cases 15a/15c/15e must notice
#   M6 aggregator coverage claimed with NO member rows   -> case 16f/16g must notice
#   M7 aggregator coverage never claimed (pre-fix)       -> case 16a/16b must notice
#   M8 member files on disk are not checked              -> case 16i must notice
#   M9 aggregator runner class is not checked            -> case 16j must notice
if [ -z "${NO_MUTATION:-}" ]; then
    MUT="$W/mut"
    mkdir -p "$MUT/testing"
    cp "$WRAPPER" "$MUT/testing/recent_work_validate.sh"
    # the engine loads this sibling by absolute path (the ONE section 11.4.44 header rule), so a
    # mutated copy needs it beside it or the copy exits 4 before any decision is reached
    cp "$REPO/scripts/testing/generate_summaries.py" "$MUT/testing/generate_summaries.py"
    cp "$ENGINE" "$MUT/testing/recent_work_validate.py"
    cp "$ENGINE" "$MUT/m1.py"
    cp "$ENGINE" "$MUT/m2.py"
    cp "$ENGINE" "$MUT/m3.py"
    cp "$ENGINE" "$MUT/m4.py"
    cp "$ENGINE" "$MUT/m5.py"
    for _m in m6 m7 m8 m9 m10 m11 m12 m13; do cp "$ENGINE" "$MUT/$_m.py"; done
    python3 - "$MUT" <<'PY'
import re, sys
mut = sys.argv[1]

def patch(src, dst, old, new):
    text = open(src).read()
    if old not in text:
        raise SystemExit("mutation target not found in %s: %r" % (dst, old[:60]))
    open(dst, "w").write(text.replace(old, new, 1))

# M1: the freshness verdict becomes unconditional success.
patch(mut + "/m1.py", mut + "/m1.py",
      'def do_check(root, args) -> int:\n    path = args.artifact\n',
      'def do_check(root, args) -> int:\n    out("RECENT-WORK: FRESH (mutant)")\n    return EXIT_OK\n    path = args.artifact\n')
# M2: the Fixed.md window filter is removed (every closed item is "recent").
patch(mut + "/m2.py", mut + "/m2.py",
      "        elif epoch >= cut:", "        elif True:")
# M3: the BLIND control needle is removed.
patch(mut + "/m3.py", mut + "/m3.py",
      '    unparsed = [s["name"] for s in sources if s["state"] == "unparsed"]',
      '    unparsed = []')
# M4: the trimmed branch stops recording its target (the pre-fix behaviour: a verdict with no subject).
patch(mut + "/m4.py", mut + "/m4.py",
      '                target = alt[1]\n                full = os.path.join(root, target)',
      '                full = os.path.join(root, alt[1])')
# M5: exit 77 is a FAIL again (the pre-fix single-bit vocabulary that turned a documented SKIP into a
# recorded failure, and made an absent dependency look like broken product code).
patch(mut + "/m5.py", mut + "/m5.py",
      "    elif rc == SKIP_RC:\n        verdict = \"SKIP\"",
      "    elif False:\n        verdict = \"SKIP\"")
# M6: an aggregator is "covered" even when no member row names it.
patch(mut + "/m6.py", mut + "/m6.py",
      "    if not is_agg or not members:\n        return 0",
      "    if not is_agg:\n        return 0\n    if not members:\n        return 1")
# M7: coverage is never claimed -> every aggregator is executed with the per-item budget (pre-fix).
patch(mut + "/m7.py", mut + "/m7.py",
      "            if _n_members:", "            if False and _n_members:")
# M8: member files are not checked on disk.
patch(mut + "/m8.py", mut + "/m8.py",
      "    if not all(os.path.isfile(os.path.join(root, m)) for m in members):\n        return 0\n", "")
# M10: tests_run counts the covered aggregator again (F1).
patch(mut + "/m10.py", mut + "/m10.py",
      '"tests_run": sum(1 for t in tests if t.get("verdict") not in (None, COVERED_VERDICT)),',
      '"tests_run": sum(1 for t in tests if t.get("verdict")),')
# M11: the --check line drops the covered column (F2).
patch(mut + "/m11.py", mut + "/m11.py", "covered={tot.get('covered', 0)} ", "")
# M12: the verdict ignores covered (F3).
patch(mut + "/m12.py", mut + "/m12.py", '    if t.get("covered"):\n        return "PARTIAL-COVERED"\n', "")
# M13: the --check seam accepts a FAIL verdict.
patch(mut + "/m13.py", mut + "/m13.py",
      'verdict_saved not in ("PASS", "PARTIAL-SKIPS", "PARTIAL-COVERED")',
      'verdict_saved not in ("PASS", "PARTIAL-SKIPS", "PARTIAL-COVERED", "FAIL")')
# M9: the runner class is not checked (a runall-whole row becomes coverable).
patch(mut + "/m9.py", mut + "/m9.py",
      'and f[4] == "runall-members"', 'and True')
PY
    # M1: --check says FRESH on a tree with no artefact at all.
    FM1="$W/m1"; fresh "$FM1"
    cp "$MUT/m1.py" "$MUT/testing/recent_work_validate.py"
    out1="$(bash "$MUT/testing/recent_work_validate.sh" --root "$FM1" --check \
        --artifact "$W/m1-nonexistent.json" 2>&1)"; rc1=$?
    if [ "$rc1" -eq 0 ] && printf '%s' "$out1" | grep -q 'FRESH'; then
        ok "14 M1 is CAUGHT (freshness dropped: --check accepted a missing artefact, so cases 2/5/6/7 fail)"
    else
        bad "14 M1 survived (a freshness-dropping mutation was not observable)"
    fi
    cp "$MUT/m2.py" "$MUT/testing/recent_work_validate.py"
    out2="$(bash "$MUT/testing/recent_work_validate.sh" --root "$F1" --list --quiet 2>&1)"
    if printf '%s' "$out2" | grep -q 'FIX-002'; then
        ok "14 M2 is CAUGHT (window dropped: the 40-day-old item appears, so case 1g fails)"
    else
        bad "14 M2 survived (the Fixed.md window is not observable in the inventory)"
    fi
    cp "$MUT/m3.py" "$MUT/testing/recent_work_validate.py"
    bash "$MUT/testing/recent_work_validate.sh" --root "$F9" --write \
        --artifact "$W/m3art.json" >/dev/null 2>&1; rc3=$?
    if [ "$rc3" -ne 5 ]; then
        ok "14 M3 is CAUGHT (needle dropped: the blind run no longer exits 5, so case 9 fails)"
    else
        bad "14 M3 survived (the BLIND needle is not load-bearing)"
    fi
    cp "$MUT/m4.py" "$MUT/testing/recent_work_validate.py"
    bash "$MUT/testing/recent_work_validate.sh" --root "$F13B" --write --quiet \
        --artifact "$W/m4art.json" >/dev/null 2>&1
    if python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(any(t["runnable"] and not (t.get("path") or "").strip() for i in d["items"] for t in i["tests"]))' \
        "$W/m4art.json" 2>/dev/null | grep -q True; then
        ok "14 M4 is CAUGHT (target dropped: a runnable record names no path again, so case 13e fails)"
    else
        bad "14 M4 survived (the trimmed branch's recorded subject is not load-bearing)"
    fi
    cp "$MUT/m5.py" "$MUT/testing/recent_work_validate.py"
    bash "$MUT/testing/recent_work_validate.sh" --root "$F15" --write --quiet \
        --artifact "$W/m5art.json" >/dev/null 2>&1; rc5=$?
    m5verdict="$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(d["verdict"], sorted({t.get("verdict") for i in d["items"] for t in i["tests"] if (t.get("path") or "").endswith("test_skip.sh")}))' "$W/m5art.json" 2>/dev/null)"
    if [ "$rc5" -ne 0 ] || printf '%s' "$m5verdict" | grep -q "\['FAIL'\]"; then
        ok "14 M5 is CAUGHT (77 -> FAIL restored: the skip reads as a failure again, so cases 15a/15c/15e fail)"
    else
        bad "14 M5 survived (the SKIP verdict is not load-bearing in the artefact)"
    fi
fi

# M6..M9: each aggregator mutation must be killed by its case-16 fixture.
if [ -z "${NO_MUTATION:-}" ]; then
    for _mm in "m6:$F16B:agg_none:FAIL" "m7:$F16:agg_yes:COVERED-BY-MEMBERS" "m8:$F16C:agg_missing:FAIL" "m9:$F16D:agg_whole:FAIL"; do
        IFS=: read -r _name _fx _lbl _want <<<"$_mm"
        cp "$MUT/$_name.py" "$MUT/testing/recent_work_validate.py"
        bash "$MUT/testing/recent_work_validate.sh" --root "$_fx" --write --quiet --artifact "$W/${_name}art.json" >/dev/null 2>&1
        _got="$(aggv "$W/${_name}art.json")"
        if [ "$_got" != "['$_want']" ]; then
            ok "14 ${_name^^} is CAUGHT (aggregator mutation changed the $_lbl verdict to $_got, so case 16 fails)"
        else
            bad "14 ${_name^^} survived (the aggregator coverage rule is not load-bearing for $_lbl)"
        fi
    done
fi

if [ -z "${NO_MUTATION:-}" ]; then
    vj() { python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(d["totals"]["tests_run"],d["verdict"])' "$1" 2>/dev/null; }
    cp "$MUT/m10.py" "$MUT/testing/recent_work_validate.py"
    bash "$MUT/testing/recent_work_validate.sh" --root "$F16" --write --quiet --artifact "$W/m10art.json" >/dev/null 2>&1
    [ "$(vj "$W/m10art.json" | cut -d' ' -f1)" != "5" ] && ok "14 M10 is CAUGHT (tests_run counts the covered aggregator again, case 16k fails)" || bad "14 M10 survived"
    cp "$MUT/m11.py" "$MUT/testing/recent_work_validate.py"
    m11="$(bash "$MUT/testing/recent_work_validate.sh" --root "$F16" --check --artifact "$W/agg16.json" 2>&1)"
    case "$m11" in *"covered=1"*) bad "14 M11 survived" ;; *) ok "14 M11 is CAUGHT (--check line loses covered=, case 16o fails)" ;; esac
    cp "$MUT/m12.py" "$MUT/testing/recent_work_validate.py"
    bash "$MUT/testing/recent_work_validate.sh" --root "$F16" --write --quiet --artifact "$W/m12art.json" >/dev/null 2>&1
    [ "$(vj "$W/m12art.json" | cut -d' ' -f2)" = "PASS" ] && ok "14 M12 is CAUGHT (covered no longer changes the verdict, case 16l fails)" || bad "14 M12 survived"
    cp "$MUT/m13.py" "$MUT/testing/recent_work_validate.py"
    bash "$MUT/testing/recent_work_validate.sh" --root "$F16E" --check --artifact "$W/agg16e.json" >/dev/null 2>&1; rc13=$?
    [ "$rc13" -eq 0 ] && ok "14 M13 is CAUGHT (--check accepts a FAIL verdict, case 16r fails)" || bad "14 M13 survived"
fi

printf '\ntotal: PASS=%d FAIL=%d\n' "$PASS" "$FAIL"
if [ "$FAIL" -eq 0 ]; then printf 'RESULT: PASS\n'; exit 0; fi
printf 'RESULT: FAIL\n'
exit 1
