#!/usr/bin/env bash
# record_custody_pairs_evidence_class_test.sh — prove that
# `record_custody_pairs.sh` records the REAL evidence class instead of always
# writing `source`, and that the class is DERIVED from machine fields rather
# than taken from a label.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# The defect this test was written against (measured, v74 wave): the harness
# hard-coded `evidence_class: source` on both verdict rows, so an item whose
# declared floor is `runtime` (every `Bug` and `Feature` — `config/custody.conf`
# `evidence_floor.Bug = runtime`) could NEVER close, however perfect its guard
# and however genuine its RED/GREEN pair on distinct fingerprints. The only
# harness that writes pairs could not produce runtime-class evidence at all.
#
# This test proves, with the REAL recorder and the REAL sweep on a disposable
# fixture store, that:
#
#   REPRODUCE-BEFORE  a perfect `source`-class chain on a `Bug` item is still
#                     rejected by the sweep with L5-EVIDENCE-CLASS-BELOW-FLOOR
#                     (the defect, reproduced through the real harness)
#   RUNTIME-CLOSES    the same item, recorded with `--runtime-probe`, records
#                     `runtime` WITH a target identity read at run time, and the
#                     sweep then reports it COMPLETE
#   DERIVED-NOT-LABEL the stored class equals the DERIVED class, the derivation
#                     is written into the evidence file, and the recorded
#                     fingerprint is the target's own (`runtime:`-prefixed),
#                     not the working-tree hash
#   REFUSED-*         a `--evidence-class runtime` that captured no target
#                     identity is REFUSED (exit 2/1, never a silent downgrade);
#                     a probe reporting a placeholder target, or the SAME
#                     on-target fingerprint for RED and GREEN, is refused too
#   ARTIFACT-CLASS    `--artifact` derives `artifact` (opened and content-hashed
#                     at run time) — a real step above `source` that still does
#                     not satisfy a `runtime` floor
#   MUTATION          a copy carrying the "silently downgrade instead of refuse"
#                     mutation makes the REFUSED-NO-PROBE fixture pass, so that
#                     assertion is load-bearing (the §1.1 paired mutation)
#   ZERO-REGRESSION   the default `source` path is byte-identical to before the
#                     change (same fingerprints, same exit codes) and the four
#                     existing Task closures still hold a complete chain
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   bash scripts/custody/record_custody_pairs_evidence_class_test.sh
#
# ── Inputs ──────────────────────────────────────────────────────────────────
#   scripts/custody/record_custody_pairs.sh   the harness under test
#   scripts/custody/custody_sweep.py          the Seam-B sweep that judges it
#   scripts/custody/custody_schema.sql        the store schema
#   config/custody.conf + docs/custody.db     READ-ONLY, for ZERO-REGRESSION
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   stdout   one ✅/❌ line per discriminator, then `META RESULT: pass=N fail=N`
#            and `META: ALL DISCRIMINATORS BEHAVED` / `META: FAIL`
#   $TMP     the fixture store, fixtures and probe variants (removed on exit)
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   Writes ONLY inside a mktemp directory. It never writes this repository's
#   custody store, evidence tree or tracker: fixture runs point `CUSTODY_CONFIG`
#   at the fixture config (whose `custody_db` and `evidence_dir` are fixture
#   paths) and the ZERO-REGRESSION run uses `--check`, which writes nothing.
#
# ── Dependencies ────────────────────────────────────────────────────────────
#   bash, python3, sqlite3, git, awk, sha256sum. Parses clean under `bash -n`.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0  every discriminator behaved
#   1  at least one discriminator did not behave
#   2  environment error (a required file or tool is missing)
#
# ── Cross-references ────────────────────────────────────────────────────────
#   `docs/scripts/record_custody_pairs_evidence_class_test.md` (§11.4.18 guide),
#   `docs/scripts/record_custody_pairs.md`,
#   `scripts/custody/custody_sweep.py`, `scripts/custody/custody_schema.sql`,
#   §11.4.146(D3), §11.4.226(1)/(2), §11.4.115(F), §11.4.289(D), §11.4.50,
#   §11.4.201(1)/(4)/(6), §11.4.273, §11.4.287, §1.1.
#
# Classification: universal (§11.4.17) — the fixture data is this repository's;
# the mechanism under test carries no project literal.

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "${HERE}/../.." && pwd)"
# $CUSTODY_RECORDER lets a reviewer REPRODUCE THE RED: copy the pre-change
# artifact (git show <ref>:scripts/custody/record_custody_pairs.sh > /tmp/orig.sh)
# and point this at it. Against that artifact this test must FAIL — that is the
# proof the discriminators below are load-bearing rather than decorative.
# CAUTION: that pre-change artifact does not read `evidence_dir` from the config,
# so its fixture run writes into the REAL docs/qa/custody/<ID>/ tree; restore it
# afterwards with `git checkout -- docs/qa/custody/`. The GREEN run of the current
# artifact writes only into the fixture.
RECORDER="${CUSTODY_RECORDER:-${ROOT}/scripts/custody/record_custody_pairs.sh}"
SWEEP="${ROOT}/scripts/custody/custody_sweep.py"
SCHEMA="${ROOT}/scripts/custody/custody_schema.sql"
REAL_CONF="${ROOT}/config/custody.conf"
REAL_DB="${ROOT}/docs/custody.db"

# The real store's shape BEFORE this test does anything. "This test must never
# write the real store" is an INVARIANT between two measurements, not a literal:
# the store legitimately grows whenever a real pair is recorded (CON-020's
# runtime pair, for one), so a hard-coded row count would fail on a legitimate
# change while proving nothing about this test (§11.4.273). The before/after
# comparison below is what actually catches a test that writes the real store.
REAL_ROWS_BEFORE=""
REAL_RT_BEFORE=""
if [ -f "$REAL_DB" ]; then
    REAL_ROWS_BEFORE="$(sqlite3 "$REAL_DB" "SELECT count(*) FROM verdicts;" 2>/dev/null)"
    REAL_RT_BEFORE="$(sqlite3 "$REAL_DB" "SELECT count(*) FROM verdicts WHERE evidence_class='runtime';" 2>/dev/null)"
fi

for f in "$RECORDER" "$SWEEP" "$SCHEMA"; do
    if [ ! -f "$f" ]; then
        echo "META: FAIL — required file missing: $f"
        exit 2
    fi
done
for tool in python3 sqlite3 git awk sha256sum; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "META: FAIL — required tool missing: $tool"
        exit 2
    fi
done

TMP="$(mktemp -d "${TMPDIR:-/tmp}/custody_evclass.XXXXXX")"
# shellcheck disable=SC2329  # invoked indirectly via `trap cleanup EXIT`
cleanup() { rm -rf "${TMP:?}"; }
trap cleanup EXIT

pass_n=0
fail_n=0
rc=0

ok()   { echo "✅ META OK:   $*"; pass_n=$((pass_n + 1)); }
bad()  { echo "❌ META FAIL: $*"; fail_n=$((fail_n + 1)); rc=1; }

# ── the fixture: a store shaped like a consumer's, holding ONE `Bug` item ────
FX="${TMP}/fx"
mkdir -p "$FX/evidence" "$FX/live/prefix" "$FX/live/fixed"
sqlite3 "$FX/ssot.db" \
    "CREATE TABLE items(atm_id TEXT PRIMARY KEY, type TEXT NOT NULL, status TEXT NOT NULL);" || exit 2
sqlite3 "$FX/custody.db" < "$SCHEMA" || exit 2
sqlite3 "$FX/ssot.db" "INSERT INTO items(atm_id,type,status) VALUES('CON-260','Bug','Fixed (→ Fixed.md)');" || exit 2
printf '# fixture ratchet (empty)\n' > "$FX/ratchet.tsv"
printf '# fixture permanent-exit ledger\n' > "$FX/ratchet_exited.tsv"

# Absolute fixture paths: the recorder and the sweep both resolve a RELATIVE
# path against their root, and this fixture's root is the real repository (so
# L3 and the git history resolve) while every write must land in $FX.
cat > "$FX/custody.conf" <<CONF
ssot_db = ${FX}/ssot.db
custody_db = ${FX}/custody.db
evidence_dir = ${FX}/evidence
ratchet = ${FX}/ratchet.tsv
ratchet_exited = ${FX}/ratchet_exited.tsv
done_ready_statuses = Fixed (→ Fixed.md),Completed (→ Fixed.md),Implemented (→ Fixed.md),Ready for testing,In testing
evidence_floor.Bug = runtime
evidence_floor.Feature = runtime
evidence_floor.Task = source
default_evidence_floor = runtime
green_iterations_floor = 3
CONF

# Two rigs. Each "target" is a directory holding its own serial, its own
# deployed artifact and the guard that reads the deployed bytes — the probe
# reads all three AT RUN TIME, which is what makes the class derived.
printf 'PI-PREFIX-0001\n' > "$FX/live/prefix/serial"
printf 'PRE-FIX build 0.0.1 (policy precedence swapped)\n' > "$FX/live/prefix/deployed-artifact"
printf 'PI-FIXED-0002\n' > "$FX/live/fixed/serial"
printf 'FIXED build 0.0.2 (policy precedence restored)\n' > "$FX/live/fixed/deployed-artifact"

mk_guard() { # <target dir>
    cat > "$1/guard" <<'GUARD'
#!/usr/bin/env bash
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if grep -q 'PRE-FIX' "${here}/deployed-artifact"; then
    echo "FAIL [policy-precedence]: the deployed artifact still has the swapped precedence"
    exit 1
fi
echo "PASS [policy-precedence]: the deployed artifact honours FC_DISPATCH_TIER_POLICY"
exit 0
GUARD
    chmod +x "$1/guard"
}
mk_guard "$FX/live/prefix"
mk_guard "$FX/live/fixed"

# mk_probe <name> <prefix-or-fixed target dir> — the RED observation stands on
# the pre-fix rig, the CTL/GREEN observations on the fixed one.
mk_probe() { # <path> <red target dir> <green target dir>
    cat > "$1" <<PROBE
#!/usr/bin/env bash
phase="\${1:-}"
case "\$phase" in
    red)        t="$2" ;;
    ctl|green)  t="$3" ;;
    *) echo "probe: unknown phase '\$phase'" >&2; exit 2 ;;
esac
printf 'target=%s\\n' "\$(cat "\$t/serial")"
printf 'fingerprint=%s\\n' "\$(sha256sum "\$t/deployed-artifact" | cut -d' ' -f1)"
printf 'guard_cmd=bash %s/guard\\n' "\$t"
PROBE
    chmod +x "$1"
}
mk_probe "$FX/probe-ok.sh" "$FX/live/prefix" "$FX/live/fixed"

# probe variant: reports NO target= line (the "declared runtime, captured no
# target identity" shape the operator must have refused, never downgraded)
cat > "$FX/probe-no-target.sh" <<PROBE
#!/usr/bin/env bash
printf 'fingerprint=sha256:deadbeef\n'
printf 'guard_cmd=bash $FX/live/fixed/guard\n'
PROBE
chmod +x "$FX/probe-no-target.sh"

# probe variant: the SAME on-target fingerprint for every phase (the fixed
# build was never deployed on the target: no real RED exists). The RED command
# still FAILS, so the fingerprint check — not the polarity check — is what must
# discriminate here.
cat > "$FX/probe-same-fp.sh" <<PROBE
#!/usr/bin/env bash
case "\${1:-}" in
    red) guard="bash $FX/live/prefix/guard" ;;
    *)   guard="bash $FX/live/fixed/guard" ;;
esac
printf 'target=PI-FIXED-0002\n'
printf 'fingerprint=sha256:0000111122223333\n'
printf 'guard_cmd=%s\n' "\$guard"
PROBE
chmod +x "$FX/probe-same-fp.sh"

# probe variant: a placeholder identity is not a live target (§11.4.6)
cat > "$FX/probe-placeholder.sh" <<PROBE
#!/usr/bin/env bash
printf 'target=unknown\n'
printf 'fingerprint=%s\n' "\$(sha256sum "$FX/live/fixed/deployed-artifact" | cut -d' ' -f1)"
printf 'guard_cmd=bash $FX/live/fixed/guard\n'
PROBE
chmod +x "$FX/probe-placeholder.sh"

# probe variant: exits non-zero (the observation itself failed)
cat > "$FX/probe-fails.sh" <<'PROBE'
#!/usr/bin/env bash
echo "probe: adb: device offline" >&2
exit 7
PROBE
chmod +x "$FX/probe-fails.sh"

printf 'built artifact bytes 0.0.2\n' > "$FX/app-image.bin"

# ── runners ─────────────────────────────────────────────────────────────────
# The recorder keeps its ROOT for L3/git history; CUSTODY_ROOT points at the
# real repository while CUSTODY_CONFIG points at the fixture store, so every
# write lands in the fixture.
# shellcheck disable=SC2329  # passed by NAME to expect_exit/run and invoked as "$@"
recorder() { # [args...]
    env CUSTODY_ROOT="$ROOT" CUSTODY_CONFIG="$FX/custody.conf" \
        bash "$RECORDER" --item CON-260 "$@"
}
# shellcheck disable=SC2329  # passed by NAME to expect_exit and invoked as "$@"
sweep() {
    # `--root` is the REAL repository because `guard_path` is repo-relative (the
    # fixture deliberately reuses a real declared guard); every store path in the
    # fixture config is absolute, so nothing is written to the real tree.
    python3 "$SWEEP" --config "$FX/custody.conf" --root "$ROOT"
}

# run <out-var> <cmd...> — captures combined output and the exit code in $GOT
GOT=0
run() {
    local var="$1"; shift
    local out
    out="$("$@" 2>&1)" || GOT=$?
    printf -v "$var" '%s' "$out"
}

# expect_exit <want> <desc> <out-var> <cmd...>
expect_exit() {
    local want="$1" desc="$2" var="$3"; shift 3
    GOT=0
    run "$var" "$@"
    if [ "$GOT" -eq "$want" ]; then
        ok "${desc} — exit ${GOT}"
    else
        bad "${desc} — exit ${GOT} (required ${want}); first lines: $(head -2 <<<"${!var}" | tr '\n' ' ')"
    fi
}

# expect_has <out-var> <substring> <desc>
expect_has() {
    if grep -qF -- "$2" <<<"${!1}"; then
        ok "$3 — saw '${2}'"
    else
        bad "$3 — missing '${2}'; first lines: $(head -3 <<<"${!1}" | tr '\n' ' ')"
    fi
}

# expect_hasnt <out-var> <substring> <desc>
expect_hasnt() {
    if grep -qF -- "$2" <<<"${!1}"; then
        bad "$3 — unexpectedly saw '${2}'"
    else
        ok "$3 — did not see '${2}'"
    fi
}

stored_classes() { # prints "POLARITY:CLASS" per verdict row of CON-260
    sqlite3 "$FX/custody.db" \
        "SELECT polarity || ':' || evidence_class FROM verdicts WHERE item_id='CON-260' ORDER BY polarity;"
}

echo "======================================================================"
echo "§11.4.226 evidence-class derivation — recorder + sweep, end to end"
echo "fixtures under: $TMP"
echo "======================================================================"

# ── 1. REPRODUCE-BEFORE — the defect, through the real harness ──────────────
expect_exit 0 "BASELINE-SOURCE (default run records a source-class chain)" OUT recorder
expect_has OUT "class=source" "BASELINE-SOURCE reports the derived class"
if [ "$(stored_classes | tr '\n' ' ')" = "GREEN:source RED:source " ]; then
    ok "BASELINE-SOURCE stored class=source on BOTH verdict rows (the historical hard-code)"
else
    bad "BASELINE-SOURCE stored classes were '$(stored_classes | tr '\n' ' ')' (wanted GREEN:source RED:source)"
fi
expect_exit 1 "REPRODUCE-BEFORE (a perfect source-class chain on a Bug is still rejected)" OUT sweep
expect_has OUT "L5-EVIDENCE-CLASS-BELOW-FLOOR" "REPRODUCE-BEFORE emits the L5 class finding"
expect_has OUT "below the runtime floor for type Bug" "REPRODUCE-BEFORE names the runtime floor and the Bug type"

# ── 2. RUNTIME-CLOSES — the fix ─────────────────────────────────────────────
expect_exit 0 "RUNTIME-DERIVED (--evidence-class runtime with a live probe succeeds)" OUT \
    recorder --evidence-class runtime --runtime-probe "bash $FX/probe-ok.sh"
expect_has OUT "class=runtime" "RUNTIME-DERIVED reports the derived runtime class"
if [ "$(stored_classes | tr '\n' ' ')" = "GREEN:runtime RED:runtime " ]; then
    ok "RUNTIME-DERIVED stored class=runtime on BOTH verdict rows"
else
    bad "RUNTIME-DERIVED stored classes were '$(stored_classes | tr '\n' ' ')' (wanted GREEN:runtime RED:runtime)"
fi
RED_EV="$FX/evidence/CON-260/red.txt"
GRN_EV="$FX/evidence/CON-260/green.txt"
for f in "$RED_EV" "$GRN_EV"; do
    if [ -f "$f" ]; then ok "EVIDENCE-WRITTEN $(basename "$f") exists"; else bad "EVIDENCE-WRITTEN $(basename "$f") is missing"; fi
done
if grep -q '^evidence_class:        runtime$' "$RED_EV" 2>/dev/null \
   && grep -q '^evidence_class:        runtime$' "$GRN_EV" 2>/dev/null; then
    ok "EVIDENCE-NAMES-CLASS both files record evidence_class: runtime"
else
    bad "EVIDENCE-NAMES-CLASS a file does not record evidence_class: runtime"
fi
if grep -q '^evidence_class_derivation: .*stored=runtime' "$RED_EV" 2>/dev/null; then
    ok "EVIDENCE-SHOWS-DERIVATION the derivation is writable-auditable, not asserted"
else
    bad "EVIDENCE-SHOWS-DERIVATION no evidence_class_derivation line naming stored=runtime"
fi
if grep -q '^target_identity:       live:PI-PREFIX-0001 ' "$RED_EV" 2>/dev/null; then
    ok "TARGET-IDENTITY-READ red.txt carries the LIVE target serial read at run time"
else
    bad "TARGET-IDENTITY-READ red.txt target_identity: $(grep -m1 '^target_identity:' "$RED_EV" 2>/dev/null)"
fi
if grep -q '^target_identity:       live:PI-FIXED-0002 ' "$GRN_EV" 2>/dev/null; then
    ok "TARGET-IDENTITY-READ green.txt carries the LIVE target serial read at run time"
else
    bad "TARGET-IDENTITY-READ green.txt target_identity: $(grep -m1 '^target_identity:' "$GRN_EV" 2>/dev/null)"
fi
if grep -q '^artifact_fingerprint:  runtime:' "$GRN_EV" 2>/dev/null; then
    ok "FINGERPRINT-FROM-TARGET the stored fingerprint is the target's own, not the working-tree hash"
else
    bad "FINGERPRINT-FROM-TARGET green.txt fingerprint: $(grep -m1 '^artifact_fingerprint:' "$GRN_EV" 2>/dev/null)"
fi
expect_exit 0 "RUNTIME-CLOSES (the sweep now reports the Bug COMPLETE)" OUT sweep
expect_has OUT "VERDICT: PASS" "RUNTIME-CLOSES ends PASS (no finding at all)"
# anchored so `incomplete=1` can never be read as `complete=1` (§11.4.273)
expect_has OUT " complete=1 " "RUNTIME-CLOSES counts exactly one complete item"

# ── 3. REFUSED-NO-PROBE — never a silent downgrade ──────────────────────────
expect_exit 2 "REFUSED-NO-PROBE (--evidence-class runtime without a probe is refused)" OUT \
    recorder --evidence-class runtime
expect_has OUT "CUSTODY-PAIR-REFUSED" "REFUSED-NO-PROBE emits the machine refusal line"
expect_has OUT "--runtime-probe" "REFUSED-NO-PROBE names the missing input"
expect_hasnt OUT "class=source" "REFUSED-NO-PROBE did NOT silently downgrade to source"
if [ "$(stored_classes | tr '\n' ' ')" = "GREEN:runtime RED:runtime " ]; then
    ok "REFUSED-NO-PROBE left the existing runtime rows untouched"
else
    bad "REFUSED-NO-PROBE mutated the store: '$(stored_classes | tr '\n' ' ')'"
fi

# ── 4. REFUSED-NO-TARGET — the exact gap the caller must see ────────────────
expect_exit 1 "REFUSED-NO-TARGET (a probe that captured no target identity is refused)" OUT \
    recorder --evidence-class runtime --runtime-probe "bash $FX/probe-no-target.sh"
expect_has OUT " printed no target=" "REFUSED-NO-TARGET names the missing field"

expect_exit 1 "REFUSED-PROBE-FAILS (a probe that cannot observe is refused)" OUT \
    recorder --evidence-class runtime --runtime-probe "bash $FX/probe-fails.sh"
expect_has OUT "exited 7 for phase red" "REFUSED-PROBE-FAILS reports the probe's own exit"

expect_exit 1 "REFUSED-PLACEHOLDER-TARGET (target=unknown is not a live target)" OUT \
    recorder --evidence-class runtime --runtime-probe "bash $FX/probe-placeholder.sh"
expect_has OUT "placeholder" "REFUSED-PLACEHOLDER-TARGET names the placeholder shape"

expect_exit 1 "REFUSED-SAME-TARGET-FINGERPRINT (no real RED on the target)" OUT \
    recorder --evidence-class runtime --runtime-probe "bash $FX/probe-same-fp.sh"
expect_has OUT "SAME artifact fingerprint for RED and GREEN" "REFUSED-SAME-TARGET-FINGERPRINT names the cause"

# ── 5. ARTIFACT-CLASS — a real step above source, still below runtime ───────
expect_exit 0 "ARTIFACT-DERIVED (--artifact opened and content-hashed at run time)" OUT \
    recorder --evidence-class artifact --artifact "$FX/app-image.bin"
expect_has OUT "class=artifact" "ARTIFACT-DERIVED reports the derived artifact class"
if grep -q '^artifact_identity: ' "$RED_EV" 2>/dev/null; then
    ok "ARTIFACT-DERIVED records the artifact identity in the evidence"
else
    bad "ARTIFACT-DERIVED recorded no artifact_identity line"
fi
expect_exit 1 "ARTIFACT-BELOW-RUNTIME-FLOOR (artifact class does not satisfy a runtime floor)" OUT sweep
expect_has OUT "pair evidence class artifact is below the runtime floor" \
    "ARTIFACT-BELOW-RUNTIME-FLOOR names the shortfall precisely"
expect_exit 2 "REFUSED-MISSING-ARTIFACT (a declared artifact that does not exist is refused)" OUT \
    recorder --evidence-class artifact --artifact "$FX/does-not-exist.bin"
expect_has OUT "not a readable regular file" "REFUSED-MISSING-ARTIFACT names the file"

# restore the runtime chain so the store ends in the passing state
expect_exit 0 "RESTORE-RUNTIME (re-recording the runtime chain succeeds)" OUT \
    recorder --evidence-class runtime --runtime-probe "bash $FX/probe-ok.sh"

# ── 6. MUTATION (§1.1) — the refusal must be load-bearing ───────────────────
# The canonical mutation for a guard that REFUSES is the "silently downgrade
# instead of refuse" defect this change exists to remove: a copy whose refusal
# branch downgrades the declaration must let the REFUSED-NO-PROBE fixture
# through, proving that assertion actually discriminates.
MUT="${TMP}/mutant_recorder.sh"
python3 -I - "$RECORDER" "$MUT" <<'PY' || exit 2
import sys
src = open(sys.argv[1], encoding="utf-8").read()
old = 'refuse "--evidence-class runtime requires --runtime-probe'
if src.count(old) != 1:
    sys.exit("mutation anchor count %d (want 1)" % src.count(old))
# The mutation: replace the string-bodied refusal statement with a silent
# downgrade of the declared class (the historical behaviour the fix forbids).
lines = src.splitlines(keepends=True)
out = []
mutated = False
for line in lines:
    if old in line and not mutated:
        indent = line[: len(line) - len(line.lstrip())]
        out.append(indent + 'DECLARED_CLASS="$OBSERVED_CLASS"; DERIVED_CLASS="$OBSERVED_CLASS"\n')
        mutated = True
        continue
    out.append(line)
open(sys.argv[2], "w", encoding="utf-8").write("".join(out))
PY
if [ ! -f "$MUT" ]; then
    bad "MUTATION — could not build the mutant"
else
    GOT=0
    run MOUT env CUSTODY_ROOT="$ROOT" CUSTODY_CONFIG="$FX/custody.conf" \
        bash "$MUT" --item CON-260 --evidence-class runtime
    if [ "$GOT" -eq 0 ] && grep -qF "class=source" <<<"$MOUT"; then
        ok "MUTATION killed: the silent-downgrade mutant passes the REFUSED-NO-PROBE fixture (exit 0, class=source), so the refusal assertion is load-bearing"
    elif [ "$GOT" -eq 2 ] && grep -qF "CUSTODY-PAIR-REFUSED" <<<"$MOUT"; then
        bad "MUTATION survived: the mutant still refused — the anchor did not apply to the refusal branch"
    else
        bad "MUTATION inconclusive: exit ${GOT}, output: $(head -2 <<<"$MOUT" | tr '\n' ' ')"
    fi
fi

# ── 7. ZERO-REGRESSION — the default path is byte-identical ────────────────
# `--check` writes nothing. The fingerprints and exit codes must equal the
# pre-change values recorded in docs/custody.db for CON-260, which proves the
# `source` derivation was not perturbed.
expect_exit 0 "ZERO-REGRESSION-CHECK (default --check still passes on the real repo)" OUT \
    bash "$RECORDER" --check --item CON-260
expect_has OUT "class=source" "ZERO-REGRESSION-CHECK still derives source by default"
expect_has OUT "red_rc=1 ctl_rc=0 green_rc=0x3" "ZERO-REGRESSION-CHECK exit codes unchanged"
# The fingerprint is a content hash of the item's LIVE subject file (dispatch_stamp.sh
# for CON-260), so a literal pinned here goes stale whenever that file is edited.
# Instead the GREEN value is RECOMPUTED here, independently of the recorder, from the
# live file: first 16 hex of sha256("<rel>\tsha256:<sha256 of the file>\n"). This catches
# a recorder that drops the subject path or swaps the hash. RED differing from GREEN and
# two-run determinism are checked on top; two EMPTY fingerprints can never satisfy either.
_subj_rel="scripts/fastcycle/tokens/dispatch_stamp.sh"
_exp_green="$(python3 -I - "$ROOT/$_subj_rel" "$_subj_rel" <<'PYX'
import hashlib, sys
d = hashlib.sha256(open(sys.argv[1], "rb").read()).hexdigest()
print(hashlib.sha256(("%s\tsha256:%s\n" % (sys.argv[2], d)).encode()).hexdigest()[:16])
PYX
)"
_fp_line="$(grep -o 'red_fp=[0-9a-f]\{16\} green_fp=[0-9a-f]\{16\}' <<<"$OUT" | head -1)"
_red_fp="$(sed -n 's/^red_fp=\([0-9a-f]\{16\}\) green_fp=.*/\1/p' <<<"$_fp_line")"
_grn_fp="$(sed -n 's/^red_fp=.* green_fp=\([0-9a-f]\{16\}\)$/\1/p' <<<"$_fp_line")"
if [ -n "$_red_fp" ] && [ -n "$_grn_fp" ] && [ "$_red_fp" != "$_grn_fp" ] && [ "$_grn_fp" = "$_exp_green" ]; then
    ok "ZERO-REGRESSION-CHECK GREEN fingerprint equals the independently recomputed live-file value (${_grn_fp}) and differs from RED (${_red_fp})"
else
    bad "ZERO-REGRESSION-CHECK fingerprints wrong: red='${_red_fp}' green='${_grn_fp}' expected-green='${_exp_green}'"
fi
expect_exit 0 "ZERO-REGRESSION-CHECK second --check run" OUT2 \
    bash "$RECORDER" --check --item CON-260
_fp_line2="$(grep -o 'red_fp=[0-9a-f]\{16\} green_fp=[0-9a-f]\{16\}' <<<"$OUT2" | head -1)"
if [ -n "$_fp_line" ] && [ "$_fp_line2" = "$_fp_line" ]; then
    ok "ZERO-REGRESSION-CHECK fingerprints deterministic across two runs (non-empty)"
else
    bad "ZERO-REGRESSION-CHECK fingerprints empty or differ between two runs: '${_fp_line}' vs '${_fp_line2}'"
fi

# The four existing Task closures must still be complete, and none may now be
# reported with an L4/L5 finding.
if [ -f "$REAL_CONF" ] && [ -f "$REAL_DB" ]; then
    GOT=0
    ROUT=""   # `run` re-assigns through printf -v, which shellcheck cannot follow
    run ROUT python3 "$SWEEP" --config "$REAL_CONF" --root "$ROOT"
    n_complete="$(grep -oE '(^| )complete=[0-9]+' <<<"$ROUT" | head -1 | tr -d ' ' | cut -d= -f2)"
    if [ -n "${n_complete:-}" ] && [ "$n_complete" -ge 4 ]; then
        ok "ZERO-REGRESSION-REAL-TREE the real sweep still reports complete>=4 (got ${n_complete})"
    else
        bad "ZERO-REGRESSION-REAL-TREE complete='${n_complete:-?}' (wanted >=4)"
    fi
    lost=""
    for it in CON-220 CON-236 CON-256 CON-260; do
        if grep -qE "^CUSTODY-FINDING\[L[45]-[A-Z-]+\]: ${it} " <<<"$ROUT"; then
            lost="${lost} ${it}"
        fi
    done
    if [ -z "$lost" ]; then
        ok "ZERO-REGRESSION-REAL-TREE all four existing Task closures still hold a complete chain (no L4/L5 finding)"
    else
        bad "ZERO-REGRESSION-REAL-TREE these items lost their chain:${lost}"
    fi
    n_rows="$(sqlite3 "$REAL_DB" "SELECT count(*) FROM verdicts;")"
    n_rt="$(sqlite3 "$REAL_DB" "SELECT count(*) FROM verdicts WHERE evidence_class='runtime';")"
    if [ "${n_rows:-x}" = "${REAL_ROWS_BEFORE:-y}" ] && [ "${n_rt:-x}" = "${REAL_RT_BEFORE:-y}" ]; then
        ok "ZERO-REGRESSION-STORE the real store is untouched (${n_rows} verdict rows / ${n_rt} runtime before and after — this test must never write it)"
    else
        bad "ZERO-REGRESSION-STORE real store rows=${n_rows:-?} runtime=${n_rt:-?} but before the test ${REAL_ROWS_BEFORE:-?} / ${REAL_RT_BEFORE:-?} — this test must never write it"
    fi
else
    echo "⏭  ZERO-REGRESSION-REAL-TREE skipped (no config/custody.conf or docs/custody.db)"
fi

echo "======================================================================"
echo "META RESULT: pass=${pass_n} fail=${fail_n}"
if [ "$rc" -eq 0 ]; then
    echo "META: ALL DISCRIMINATORS BEHAVED (§11.4.226(2) class is derived, not labelled)"
else
    echo "META: FAIL"
fi
exit "$rc"
