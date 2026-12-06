#!/usr/bin/env bash
# record_custody_pairs.sh — write REAL §11.4.146(D3) custody chains for a small,
# declared set of items: guard-registry row + a harness-written RED+GREEN
# verdict pair on DISTINCT artifact fingerprints.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# `scripts/custody/custody_sweep.py` (Seam B) refuses to call a done-claiming
# item `complete` unless it holds the four-link chain of §11.4.146(D3)(1):
#
#   exact-id guard_registry row -> executable guard -> §11.4.115(F) machine-
#   written RED+GREEN pair on DISTINCT fingerprints -> class-matched evidence
#
# The pre-existing backlog is covered by a shrink-only ratchet, and NO item has
# ever been moved from `ratchet` to `complete` because writing that pair by hand
# is exactly what §11.4.115(F)(1) forbids ("a hand-authored verdict is
# detectable because the fingerprint/target identity must re-verify against the
# artifacts it cites"). This script is the HARNESS that writes them: it RUNS
# both polarities, records the exit codes and fingerprints it observed, and
# refuses to write anything unless the observation has the required polarity.
#
# ── What makes a pair GENUINE here (the anti-bluff core, §11.4.115(F)(3)) ────
# For each declared item the script produces THREE runs, never one:
#
#   RED   the guard run against the PRE-FIX artifact of the item's subject —
#         either the exact git blob before the fix commit, or the catalogued
#         §1.1 mutant the item names. MUST exit != 0.
#   CTL   the SAME guard run in the SAME sandbox shape against the CURRENT
#         (unmutated) subject. MUST exit 0, and its fingerprint MUST equal the
#         GREEN fingerprint. This is the control needle (§11.4.201(7)(b)) for
#         the RED: it proves the RED failure is caused by the ARTIFACT and not
#         by a missing file, a bad path or a broken sandbox. A RED without a
#         passing CTL is refused.
#   GREEN the guard in its real location, run `--iterations` times (§11.4.50).
#         Every iteration MUST exit 0 with an IDENTICAL output hash.
#
# The recorded fingerprint is the sha256 over the declared subject files'
# `<path>\t<sha256>` lines, computed identically for RED and GREEN, so the
# §11.4.115(F)(2) requirement "GREEN's fingerprint != RED's fingerprint" is
# re-verified at write time and a no-op fix is refused rather than recorded.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   bash scripts/custody/record_custody_pairs.sh [--check] [--item <ID>]…
#
#   --check          run everything, print the verdicts, write NOTHING
#                    (neither evidence files nor store rows)
#   --item <ID>      restrict to the declared items named (repeatable);
#                    default: every declared item
#
# ── Inputs ──────────────────────────────────────────────────────────────────
#   config/custody.conf            the consumer DATA — only `custody_db` is read
#                                  (the store path), so no path is hard-coded
#   the declared items below       item id, guard path, subject, pre-fix origin
#   git history / the repository   the pre-fix blobs and catalogued mutants
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   docs/qa/custody/<ID>/red.txt   both the RED and its CTL run, with the
#                                  machine fields of §11.4.115(F)(1)
#   docs/qa/custody/<ID>/green.txt the iteration-by-iteration GREEN record
#   <custody_db>                   one `guard_registry` row + one RED verdict +
#                                  one GREEN verdict per item (re-running
#                                  replaces, so the script is idempotent)
#   stdout                         one `PAIR: <ID> …` line per item and a final
#                                  `VERDICT: PASS|FAIL|WIRED=0|1|N`
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   Writes the two evidence files and the three store rows per item. Builds
#   disposable sandboxes under `mktemp -d` and removes them through
#   `safe_rm_rf` (§11.4.287); it NEVER edits the repository tree, never runs
#   git write commands, and never touches another item's rows.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3 (stdlib sqlite3/hashlib), git (read-only), and the guards and
#   subjects of the declared items. Parses clean under `bash -n` (§11.4.67).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0  every declared (or selected) item's pair was observed with the required
#      polarity and written (`--check`: observed only)
#   1  at least one item failed — a wrong polarity, an absent control needle,
#      identical fingerprints, a non-deterministic GREEN, or a store write that
#      did not land. Nothing is written for the failing item.
#   2  the instrument could not run (no python3, no safe_rm helper, unreadable
#      config) — never 0 (§11.4.201(6))
#
# ── Cross-references ────────────────────────────────────────────────────────
#   `docs/scripts/record_custody_pairs.md` (§11.4.18 guide),
#   `scripts/custody/custody_sweep.py` (the sweep these chains satisfy),
#   `scripts/custody/custody_schema.sql` (the schema written),
#   `scripts/gates/cm_status_custody_sweep.sh` (the gate path),
#   `docs/mission/v74/P4_custody_progress.md` (the measured result),
#   §11.4.146(D3), §11.4.115(F), §11.4.226, §11.4.50, §11.4.201(7)(b),
#   §11.4.273, §11.4.287, §11.4.18, §11.4.274.
#
# Classification: universal (§11.4.17) — the declared item table below is this
# repository's consumer DATA; the mechanism (three runs, polarity checks,
# fingerprint cross-validation) carries no project literal.

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "${HERE}/../.." && pwd)"

if ! command -v python3 >/dev/null 2>&1; then
    echo "VERDICT: FAIL"
    echo "CUSTODY-PAIR-BLIND: python3 is unavailable; the pair recorder cannot run (§11.4.201(6))"
    exit 2
fi
if [ ! -f "${ROOT}/scripts/lib/safe_rm.sh" ]; then
    echo "VERDICT: FAIL"
    echo "CUSTODY-PAIR-BLIND: scripts/lib/safe_rm.sh is missing (§11.4.287 requires it for scratch cleanup)"
    exit 2
fi
# shellcheck source=/dev/null
. "${ROOT}/scripts/lib/safe_rm.sh" || exit 2

CONF="${CUSTODY_CONFIG:-${ROOT}/config/custody.conf}"
EVID_REL="docs/qa/custody"
ITERATIONS=3
CHECK_ONLY=0

# The declared items. Every field is DATA for this repository; the mechanism
# below reads only these.
#   prefix_ref  the commit that LANDED the fix: its parent holds the pre-fix
#               artifact, so `prefix_ref^:<subject>` is the artifact the guard
#               never passed (§11.4.115(F)(2))
#   mutant      for an item whose fix added the coverage rather than the
#               behaviour: the catalogued §1.1 mutant the item names, verbatim
#   subject     the file(s) whose sha256 IS the recorded artifact fingerprint
#   guard       the executable guard that must fail RED and pass GREEN
declare -A ITEM_SUBJECT=(
    [CON-220]="scripts/validation/enumerate_decision_mutants.py"
    [CON-236]="tests/test_run_full_suite_mutations.sh"
    [CON-256]="scripts/fastcycle/review/review_record.py"
    [CON-260]="scripts/fastcycle/tokens/dispatch_stamp.sh"
)
declare -A ITEM_GUARD=(
    [CON-220]="scripts/validation/test_enumerate_decision_mutants_r2_regression.sh"
    [CON-236]="tests/test_run_full_suite_mutations_table.sh"
    [CON-256]="scripts/fastcycle/tests/test_review_record_store_tier_all_entries_regression.sh"
    [CON-260]="scripts/fastcycle/tokens/test_dispatch_stamp_class.sh"
)
declare -A ITEM_ORIGIN=(
    [CON-220]="prefix_ref:1c6c4f37"
    [CON-236]="prefix_ref:3eae13fc"
    [CON-256]="mutant:RVM-B-store-tier-ledger-dropped"
    [CON-260]="mutant:DSM-B-policy-precedence-swapped"
)
DECLARED=(CON-220 CON-236 CON-256 CON-260)

selected=()
while [ $# -gt 0 ]; do
    case "$1" in
        --check) CHECK_ONLY=1 ;;
        --item) shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL"; echo "usage: --item needs a value"; exit 2; }; selected+=("$1") ;;
        --item=*) selected+=("${1#--item=}") ;;
        -h|--help) sed -n '2,90p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' ; exit 0 ;;
        *) echo "VERDICT: FAIL"; echo "unknown argument: $1"; exit 2 ;;
    esac
    shift
done
if [ "${#selected[@]}" -eq 0 ]; then selected=("${DECLARED[@]}"); fi

for it in "${selected[@]}"; do
    if [ -z "${ITEM_GUARD[$it]:-}" ]; then
        echo "VERDICT: FAIL"
        echo "CUSTODY-PAIR-UNDECLARED: $it is not a declared item (declared: ${DECLARED[*]})"
        exit 2
    fi
done

# The custody store path comes from the consumer config — never hard-coded.
CUSTODY_DB="$(python3 -I - "$CONF" <<'PY'
import sys
path = sys.argv[1]
key = "custody_db"
try:
    with open(path, encoding="utf-8") as fh:
        for raw in fh:
            line = raw.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            k, _, v = line.partition("=")
            if k.strip() == key:
                print(v.strip())
                break
except OSError as exc:
    sys.exit("CUSTODY-PAIR-BLIND: cannot read %s: %s" % (path, exc))
PY
)" || exit 2
if [ -z "${CUSTODY_DB}" ]; then
    echo "VERDICT: FAIL"
    echo "CUSTODY-PAIR-BLIND: ${CONF} declares no custody_db"
    exit 2
fi
case "${CUSTODY_DB}" in /*) ;; *) CUSTODY_DB="${ROOT}/${CUSTODY_DB}" ;; esac
if [ ! -f "${CUSTODY_DB}" ]; then
    echo "VERDICT: FAIL"
    echo "CUSTODY-PAIR-BLIND: custody store absent: ${CUSTODY_DB} (run scripts/custody/apply_custody_schema.sh)"
    exit 2
fi

# ── fingerprint: sha256 over `<logical subject path>\t<sha256 of its bytes>` ─
# `$1` is the file to hash (wherever the artifact physically lives — the tree or
# a sandbox) and `$2` its repo-relative identity, so the SAME function
# fingerprints the pre-fix artifact and the current one and the two are
# comparable: they differ only if the CONTENT differs.
fingerprint() { # $1 = actual file, $2 = repo-relative subject path
    python3 -I - "$1" "$2" <<'PY'
import hashlib, sys
path, rel = sys.argv[1], sys.argv[2]
h = hashlib.sha256()
with open(path, "rb") as fh:
    for chunk in iter(lambda: fh.read(1 << 20), b""):
        h.update(chunk)
blob = ("%s\tsha256:%s\n" % (rel, h.hexdigest())).encode()
print(hashlib.sha256(blob).hexdigest())
PY
}

# ── the verdict signature: what determinism means for a suite's output ──────
# §11.4.50 asks for an IDENTICAL PASS in every iteration. A guard that prints
# the mktemp directory it created (or the evidence path it named) cannot be
# byte-identical across runs, so the compared signal is the VERDICT: the exit
# code plus, for every verdict-bearing line, its verdict token and its case id —
# never the free text after them. Raw-output hashes are still recorded per
# iteration so the claim is auditable.
verdict_signature() { # $1 = exit code, stdin = output
    local rc="$1"
    python3 -I - "$rc" <<'PY'
import hashlib, re, sys
rc = sys.argv[1]
verdicts = ("PASS", "FAIL", "NOT ok", "ok", "XPASS", "KNOWN-FAIL", "BLIND", "SKIP")
pattern = re.compile(r"^(%s)\b(.*)$" % "|".join(re.escape(v) for v in verdicts))
ident = re.compile(r"\[[^\]]{1,60}\]|:?\s*([A-Za-z][A-Za-z0-9_.-]{0,24})")
rows = []
for line in sys.stdin.read().splitlines():
    m = pattern.match(line)
    if not m:
        continue
    rest = ident.search(m.group(2))
    case_id = rest.group(0).strip(": ") if rest else ""
    rows.append("%s %s" % (m.group(1), case_id))
sig = "exit_code=%s\n%s" % (rc, "\n".join(sorted(rows)))
print(hashlib.sha256(sig.encode()).hexdigest())
PY
}

# ── sandbox construction, one case per declared item ────────────────────────
# `$2` selects the artifact: `red` materialises the PRE-fix artifact, `ctl` the
# CURRENT one in the identical layout (the control needle).
prepare() { # $1 item, $2 red|ctl, $3 sandbox dir
    local item="$1" mode="$2" sb="$3"
    case "$item" in
        CON-220)
            # The guard resolves its subject as `$HERE/enumerate_decision_mutants.py`.
            if [ "$mode" = red ]; then
                git -C "$ROOT" show "1c6c4f37^:scripts/validation/enumerate_decision_mutants.py" > "${sb}/enumerate_decision_mutants.py" || return 1
            else
                cp "${ROOT}/scripts/validation/enumerate_decision_mutants.py" "${sb}/enumerate_decision_mutants.py" || return 1
            fi
            cp "${ROOT}/${ITEM_GUARD[$item]}" "${sb}/" || return 1
            ;;
        CON-236)
            # The guard resolves `$HERE` as the repository root of the harness.
            mkdir -p "${sb}/tests" "${sb}/scripts/full_suite" "${sb}/scripts/lib" || return 1
            if [ "$mode" = red ]; then
                git -C "$ROOT" show "3eae13fc^:tests/test_run_full_suite_mutations.sh" > "${sb}/tests/test_run_full_suite_mutations.sh" || return 1
            else
                cp "${ROOT}/tests/test_run_full_suite_mutations.sh" "${sb}/tests/test_run_full_suite_mutations.sh" || return 1
            fi
            cp "${ROOT}/${ITEM_GUARD[$item]}" "${sb}/tests/" || return 1
            cp "${ROOT}/scripts/run_full_suite.sh" "${sb}/scripts/" || return 1
            cp "${ROOT}/scripts/full_suite/run_full_suite.py" "${sb}/scripts/full_suite/" || return 1
            cp "${ROOT}/scripts/lib/safe_rm.sh" "${ROOT}/scripts/lib/protected_paths.list" "${sb}/scripts/lib/" || return 1
            ;;
        CON-260)
            # The artifact is the catalogued reviewer mutant the item names
            # (DSM-B, R2-F6), applied verbatim to a copy: the guard resolves
            # `$HERE/dispatch_stamp.sh` and pins the item grammar itself.
            mkdir -p "${sb}/scripts/fastcycle/tokens" || return 1
            cp "${ROOT}/${ITEM_GUARD[$item]}" "${sb}/scripts/fastcycle/tokens/" || return 1
            if [ "$mode" = red ]; then
                python3 -I - "${ROOT}/${ITEM_SUBJECT[$item]}" "${sb}/${ITEM_SUBJECT[$item]}" <<'PY' || return 1
import sys
# The catalogued reviewer mutant, verbatim from the guard's own case M8
# (scripts/fastcycle/tokens/test_dispatch_stamp_class.sh:150-161): the policy
# precedence swapped so the project file wins over FC_DISPATCH_TIER_POLICY.
OLD = ('  if [ -n "${FC_DISPATCH_TIER_POLICY:-}" ]; then\n'
       '    pol="$FC_DISPATCH_TIER_POLICY"\n'
       '  elif [ -n "${CLAUDE_PROJECT_DIR:-}" ] && [ -f "$CLAUDE_PROJECT_DIR/docs/context/dispatch_tier_policy.tsv" ]; then\n'
       '    pol="$CLAUDE_PROJECT_DIR/docs/context/dispatch_tier_policy.tsv"\n'
       '  fi\n')
NEW = ('  if [ -n "${CLAUDE_PROJECT_DIR:-}" ] && [ -f "$CLAUDE_PROJECT_DIR/docs/context/dispatch_tier_policy.tsv" ]; then\n'
       '    pol="$CLAUDE_PROJECT_DIR/docs/context/dispatch_tier_policy.tsv"\n'
       '  elif [ -n "${FC_DISPATCH_TIER_POLICY:-}" ]; then\n'
       '    pol="$FC_DISPATCH_TIER_POLICY"\n'
       '  fi\n')
src = open(sys.argv[1], encoding="utf-8").read()
if src.count(OLD) != 1:
    sys.exit("mutant anchor count %d (want 1): the catalogued mutant no longer applies" % src.count(OLD))
open(sys.argv[2], "w", encoding="utf-8").write(src.replace(OLD, NEW, 1))
PY
            else
                cp "${ROOT}/${ITEM_SUBJECT[$item]}" "${sb}/${ITEM_SUBJECT[$item]}" || return 1
            fi
            ;;
        CON-256)
            # The artifact is the catalogued §1.1 mutant the item names, applied
            # verbatim to a copy: the guard resolves `$HERE/../review/…`.
            mkdir -p "${sb}/scripts/fastcycle/tests" "${sb}/scripts/fastcycle/review" || return 1
            cp "${ROOT}/${ITEM_GUARD[$item]}" "${sb}/scripts/fastcycle/tests/" || return 1
            if [ "$mode" = red ]; then
                python3 -I - "${ROOT}/${ITEM_SUBJECT[$item]}" "${sb}/${ITEM_SUBJECT[$item]}" <<'PY' || return 1
import sys
# The catalogued mutant, verbatim from
# scripts/fastcycle/tests/test_review_record_gate_authority_mutations.sh:151
#   RVM-B-store-tier-ledger-dropped  '    paths = [records_dir, ledger_path]'  '    paths = [records_dir]'
src = open(sys.argv[1], encoding="utf-8").read()
old = "    paths = [records_dir, ledger_path]"
new = "    paths = [records_dir]"
if src.count(old) != 1:
    sys.exit("mutant anchor count %d (want 1): the catalogued mutant no longer applies" % src.count(old))
open(sys.argv[2], "w", encoding="utf-8").write(src.replace(old, new, 1))
PY
            else
                cp "${ROOT}/${ITEM_SUBJECT[$item]}" "${sb}/${ITEM_SUBJECT[$item]}" || return 1
            fi
            ;;
        *) return 1 ;;
    esac
}

# the command that RUNS the guard inside a sandbox
sandbox_run() { # $1 item, $2 sandbox
    local item="$1" sb="$2"
    case "$item" in
        CON-220) bash "${sb}/test_enumerate_decision_mutants_r2_regression.sh" 2>&1 ;;
        CON-236) bash "${sb}/tests/test_run_full_suite_mutations_table.sh" 2>&1 ;;
        CON-256) bash "${sb}/scripts/fastcycle/tests/test_review_record_store_tier_all_entries_regression.sh" 2>&1 ;;
        CON-260) bash "${sb}/scripts/fastcycle/tokens/test_dispatch_stamp_class.sh" 2>&1 ;;
        *) return 1 ;;
    esac
}

# where the observed subject lives inside a sandbox (for the fingerprint)
sandbox_subject() { # $1 item, $2 sandbox -> prints the path of the subject file
    local item="$1" sb="$2"
    case "$item" in
        CON-220) printf '%s\n' "${sb}/enumerate_decision_mutants.py" ;;
        CON-236) printf '%s\n' "${sb}/tests/test_run_full_suite_mutations.sh" ;;
        CON-256) printf '%s\n' "${sb}/scripts/fastcycle/review/review_record.py" ;;
        CON-260) printf '%s\n' "${sb}/scripts/fastcycle/tokens/dispatch_stamp.sh" ;;
        *) return 1 ;;
    esac
}

now_utc() { date -u +%Y-%m-%dT%H:%M:%SZ; }
head_sha() { git -C "$ROOT" rev-parse HEAD 2>/dev/null || echo unknown; }

recorder_sha() { sha256sum "${BASH_SOURCE[0]}" | cut -d' ' -f1; }

fail=0
written=0
results=()

for item in "${selected[@]}"; do
    guard="${ITEM_GUARD[$item]}"
    subject="${ITEM_SUBJECT[$item]}"
    origin="${ITEM_ORIGIN[$item]}"
    guard_id="CG-${item}-1"

    # L3 precondition: the registered guard must exist and be executable.
    if [ ! -x "${ROOT}/${guard}" ]; then
        echo "PAIR: ${item} FAIL guard is not an executable file: ${guard} (§11.4.146(D3) L3)"
        fail=$((fail + 1)); results+=("${item}:FAIL-L3")
        continue
    fi

    sb_red="$(mktemp -d "${TMPDIR:-/tmp}/rcp_red.XXXXXX")" || { echo "VERDICT: FAIL"; exit 2; }
    sb_ctl="$(mktemp -d "${TMPDIR:-/tmp}/rcp_ctl.XXXXXX")" || { echo "VERDICT: FAIL"; exit 2; }

    # ── RED: the pre-fix artifact ──────────────────────────────────────────
    if ! prepare "$item" red "$sb_red"; then
        echo "PAIR: ${item} FAIL could not materialise the pre-fix artifact (${origin})"
        safe_rm_rf "${sb_red:?}" "${sb_ctl:?}" >/dev/null 2>&1
        fail=$((fail + 1)); results+=("${item}:FAIL-PREPARE-RED")
        continue
    fi
    red_out="$(sandbox_run "$item" "$sb_red")"; red_rc=$?
    red_fp="$(fingerprint "$(sandbox_subject "$item" "$sb_red")" "$subject")" || red_fp=""
    if [ -z "$red_fp" ]; then
        echo "PAIR: ${item} FAIL could not fingerprint the pre-fix artifact"
        safe_rm_rf "${sb_red:?}" "${sb_ctl:?}" >/dev/null 2>&1
        fail=$((fail + 1)); results+=("${item}:FAIL-FINGERPRINT-RED")
        continue
    fi

    # ── CTL: the same sandbox, the CURRENT artifact (control needle) ───────
    if ! prepare "$item" ctl "$sb_ctl"; then
        echo "PAIR: ${item} FAIL could not materialise the control sandbox"
        safe_rm_rf "${sb_red:?}" "${sb_ctl:?}" >/dev/null 2>&1
        fail=$((fail + 1)); results+=("${item}:FAIL-PREPARE-CTL")
        continue
    fi
    ctl_out="$(sandbox_run "$item" "$sb_ctl")"; ctl_rc=$?
    ctl_fp="$(fingerprint "$(sandbox_subject "$item" "$sb_ctl")" "$subject")" || ctl_fp=""
    safe_rm_rf "${sb_red:?}" "${sb_ctl:?}" >/dev/null 2>&1
    if [ -z "$ctl_fp" ]; then
        echo "PAIR: ${item} FAIL could not fingerprint the control artifact"
        fail=$((fail + 1)); results+=("${item}:FAIL-FINGERPRINT-CTL")
        continue
    fi

    # ── GREEN: the guard in its real location, N times ─────────────────────
    green_fp="$(fingerprint "${ROOT}/${subject}" "$subject")" || green_fp=""
    green_rcs=(); green_hashes=(); green_sigs=(); green_outs=()
    for i in $(seq 1 "$ITERATIONS"); do
        out="$(bash "${ROOT}/${guard}" 2>&1)"; rc=$?
        green_rcs+=("$rc")
        green_hashes+=("$(printf '%s' "$out" | sha256sum | cut -d' ' -f1)")
        green_sigs+=("$(printf '%s' "$out" | verdict_signature "$rc")")
        green_outs+=("$out")
    done

    # ── the four write-time refusals ───────────────────────────────────────
    problem=""
    [ "$red_rc" -ne 0 ]            || problem="RED exited 0 (the guard does not fail on the pre-fix artifact)"
    [ -z "$problem" ] && { [ "$ctl_rc" -eq 0 ] || problem="CTL exited ${ctl_rc} (the sandbox fails on the CURRENT artifact: the RED is a sandbox artefact, not the artifact's)"
    }
    [ -z "$problem" ] && { [ "$ctl_fp" = "$green_fp" ] || problem="CTL fingerprint ${ctl_fp} != GREEN fingerprint ${green_fp} (the control does not run the artifact the GREEN runs)"
    }
    [ -z "$problem" ] && { [ "$red_fp" != "$green_fp" ] || problem="RED and GREEN fingerprints are identical (${red_fp}): the fix was never in the artifact (§11.4.115(F)(2))"
    }
    if [ -z "$problem" ]; then
        for i in "${green_rcs[@]}"; do
            [ "$i" -eq 0 ] || { problem="GREEN iteration exited ${i} (want 0)"; break; }
        done
    fi
    if [ -z "$problem" ]; then
        for s in "${green_sigs[@]}"; do
            [ "$s" = "${green_sigs[0]}" ] || { problem="GREEN verdict signature differs between iterations (not deterministic, §11.4.50)"; break; }
        done
    fi
    [ -z "$problem" ] && { [ -n "$green_fp" ] || problem="could not fingerprint the current artifact"; }

    if [ -n "$problem" ]; then
        echo "PAIR: ${item} FAIL ${problem}"
        fail=$((fail + 1)); results+=("${item}:FAIL")
        continue
    fi

    at="$(now_utc)"
    head="$(head_sha)"
    rec="$(recorder_sha)"
    evid_dir="${ROOT}/${EVID_REL}/${item}"
    red_rel="${EVID_REL}/${item}/red.txt"
    green_rel="${EVID_REL}/${item}/green.txt"

    if [ "$CHECK_ONLY" -eq 1 ]; then
        echo "PAIR: ${item} OK red_rc=${red_rc} ctl_rc=${ctl_rc} green_rc=${green_rcs[0]}x${ITERATIONS} red_fp=${red_fp:0:16} green_fp=${green_fp:0:16} (check only, nothing written)"
        results+=("${item}:CHECK-OK")
        continue
    fi

    mkdir -p "$evid_dir" || { echo "VERDICT: FAIL"; exit 2; }

    cat > "${evid_dir}/red.txt" <<EOF
# §11.4.115(F) RED verdict — harness-written, never hand-authored.
# Written by: scripts/custody/record_custody_pairs.sh (sha256 ${rec})
item_id:               ${item}
guard_id:              ${guard_id}
guard_path:            ${guard}
polarity:              RED
exit_code:             ${red_rc}
artifact_fingerprint:  ${red_fp}
subject:               ${subject}
pre-fix origin:        ${origin}
target_identity:       ${origin} (read from git/the catalogued mutant at run time; source-class artefact, §11.4.226(2))
iterations:            1
evidence_class:        source
precondition_provenance: observed
written_by:            harness
at:                    ${at}
repo_head:             ${head}
command:               guard executed against the PRE-fix artifact (prepare mode "red") in a mktemp sandbox

## control needle (§11.4.201(7)(b)): the SAME guard, the SAME sandbox shape,
## against the CURRENT artifact — it must pass, proving the RED failure comes
## from the artifact and not from the sandbox.
ctl_exit_code:         ${ctl_rc}
ctl_fingerprint:       ${ctl_fp}
ctl_equals_green_fp:   yes

## RED output
${red_out}

## control output
${ctl_out}
EOF
    if [ ! -s "${evid_dir}/red.txt" ]; then
        echo "PAIR: ${item} FAIL could not write ${red_rel}"
        fail=$((fail + 1)); results+=("${item}:FAIL-EVIDENCE"); continue
    fi

    {
        cat <<EOF
# §11.4.115(F) GREEN verdict — harness-written, never hand-authored.
# Written by: scripts/custody/record_custody_pairs.sh (sha256 ${rec})
item_id:               ${item}
guard_id:              ${guard_id}
guard_path:            ${guard}
polarity:              GREEN
exit_code:             ${green_rcs[0]}
artifact_fingerprint:  ${green_fp}
subject:               ${subject}
target_identity:       git:${head} + clean working tree of the subject (source-class artefact, §11.4.226(2))
iterations:            ${ITERATIONS}
evidence_class:        source
precondition_provenance: observed
written_by:            harness
at:                    ${at}
repo_head:             ${head}
command:               bash ${guard}

## iteration records (§11.4.50: N runs with an IDENTICAL verdict, never one
## sample). \`verdict_signature\` hashes the exit code plus every verdict-bearing
## line; \`output_sha256\` is the raw output and may differ between iterations
## when the guard prints the mktemp directory it created.
verdict_signature:     ${green_sigs[0]}
EOF
        for i in "${!green_rcs[@]}"; do
            printf 'iteration_%d: exit_code=%s verdict_signature=%s output_sha256=%s\n' \
                "$((i + 1))" "${green_rcs[$i]}" "${green_sigs[$i]}" "${green_hashes[$i]}"
        done
        printf '\n## GREEN output (iteration 1)\n%s\n' "${green_outs[0]}"
    } > "${evid_dir}/green.txt"
    if [ ! -s "${evid_dir}/green.txt" ]; then
        echo "PAIR: ${item} FAIL could not write ${green_rel}"
        fail=$((fail + 1)); results+=("${item}:FAIL-EVIDENCE"); continue
    fi

    # ── the store rows (idempotent: replace this item's own chain) ─────────
    if ! python3 -I - "$CUSTODY_DB" "$guard_id" "$item" "$guard" "source" \
            "$red_rc" "$red_fp" "$red_rel" "$green_fp" "$green_rel" "$ITERATIONS" \
            "$origin" "$head" <<'PY'
import sqlite3, sys
(db, guard_id, item_id, guard_path, feature_class,
 red_rc, red_fp, red_rel, green_fp, green_rel, iters, origin, head) = sys.argv[1:14]
conn = sqlite3.connect(db)
try:
    conn.execute("DELETE FROM verdicts WHERE guard_id = ?", (guard_id,))
    conn.execute("DELETE FROM guard_registry WHERE guard_id = ?", (guard_id,))
    conn.execute(
        "INSERT INTO guard_registry (guard_id, item_id, guard_path, feature_class, registered_by)"
        " VALUES (?,?,?,?,?)",
        (guard_id, item_id, guard_path, feature_class,
         "scripts/custody/record_custody_pairs.sh"),
    )
    conn.execute(
        "INSERT INTO verdicts (guard_id, item_id, polarity, exit_code, artifact_fingerprint,"
        " evidence_class, evidence_path, iterations, precondition_provenance, target_identity)"
        " VALUES (?,?,?,?,?,?,?,?,?,?)",
        (guard_id, item_id, "RED", int(red_rc), red_fp, feature_class, red_rel, 1,
         "observed", origin),
    )
    conn.execute(
        "INSERT INTO verdicts (guard_id, item_id, polarity, exit_code, artifact_fingerprint,"
        " evidence_class, evidence_path, iterations, precondition_provenance, target_identity)"
        " VALUES (?,?,?,?,?,?,?,?,?,?)",
        (guard_id, item_id, "GREEN", 0, green_fp, feature_class, green_rel, int(iters),
         "observed", "git:" + head),
    )
    conn.commit()
    pair = conn.execute(
        "SELECT * FROM v_custody_verdict_pair WHERE guard_id = ?", (guard_id,)
    ).fetchall()
    if len(pair) != 1:
        sys.exit("the written rows do not form exactly one valid pair (rows=%d)" % len(pair))
finally:
    conn.close()
PY
    then
        echo "PAIR: ${item} FAIL the store write did not land a valid pair"
        fail=$((fail + 1)); results+=("${item}:FAIL-STORE")
        continue
    fi

    written=$((written + 1))
    echo "PAIR: ${item} OK red_rc=${red_rc} (exit!=0) ctl_rc=${ctl_rc} green_rc=${green_rcs[0]}x${ITERATIONS} red_fp=${red_fp:0:16} green_fp=${green_fp:0:16}"
    results+=("${item}:OK")
done

if [ "$fail" -ne 0 ]; then
    echo "VERDICT: FAIL ${fail} of ${#selected[@]} item(s) did not produce a genuine pair (written: ${written})"
    exit 1
fi
if [ "$CHECK_ONLY" -eq 1 ]; then
    echo "VERDICT: PASS ${#selected[@]} item(s) observed with genuine polarity (nothing written, --check)"
else
    echo "VERDICT: PASS ${written} item(s) now hold a complete custody chain"
fi
exit 0
