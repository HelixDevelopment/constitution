#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_gate_reconciled_not_fake_passed.sh — CM-GATE-RECONCILED-NOT-FAKE-PASSED (§11.4.227(A)).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# §11.4.227(A) refuses silent gate debt: every `CM-*` gate named in this corpus
# is EITHER implemented (an executable gate script exists) OR covered by a
# REGISTERED DEFERRAL row that points at a tracked item. The failure this gate
# closes is the two-way lie that survives a one-way check:
#
#   (a) a deferral claims "no executable seam yet" while the seam EXISTS — the
#       ledger under-reports the corpus's real coverage and re-mints work that
#       is already done (§11.4.227(A) "re-adding a deferral re-mints a gate the
#       corpus already ships"); measured on this tree: 477 deferral rows, ONE
#       stale (CM-CLOSURE, whose scripts/gates/cm_closure.sh had shipped while
#       the row still read "no executable seam yet");
#   (b) a §11.4.32 sweep row promises to run a gate that is not there — a
#       runner or its paired §1.1 mutation test missing, non-executable, or a
#       row that no longer parses — which turns the post-pull sweep into a
#       VERDICT that proves nothing (§11.4.1 FAIL-bluff at the sweep layer).
#
# Both directions are checked because each alone is satisfiable by a lie: a
# ledger with every row deferred is "consistent" with a tree of nothing, and a
# sweep that runs nothing has no broken row either.
#
# The gate asserts, over the declared set:
#   1. RECONCILIATION — no deferral row names a gate whose implementation
#      script exists under <gates-dir>/ (a stale deferral FAILs);
#   2. every §11.4.32 sweep row with kind `gate` names a runner that exists and
#      is executable;
#   3. its paired mutation test (`-` exempt, per the declared layout) exists and
#      is executable;
#   4. every sweep row carries exactly the seven TAB-separated fields the file's
#      own layout block declares.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_gate_reconciled_not_fake_passed.sh [--root <project-root>]
#       [--gates-dir <dir>] [--ledger <file>] [--sweep <file>] [--verbose]
#   env: CM_GATE_RECONCILED_ROOT / _GATES_DIR / _LEDGER / _SWEEP  (consumer DATA)
#   default root: the enclosing git work-tree of this script
#   default gates dir: <root>/scripts/gates
#   default ledger:    <root>/scripts/gates/gate_ledger_deferrals.tsv
#   default sweep:     <root>/config/constitution_rules_sweep.tsv
#   default baseline:  <root>/config/gate_reconciliation_baseline.tsv
#
# ── Inputs ────────────────────────────────────────────────────────────────
#   the deferral ledger, the sweep declaration, and the gate tree
#
# ── Outputs ───────────────────────────────────────────────────────────────
#   stdout: one `OK …` / `FAIL … reason=…` line per obligation, a SUMMARY line
#           and a machine-readable `VERDICT: PASS|FAIL|SKIP`.
#   exit:   0 PASS · 1 FAIL · 2 BLIND (a declared input is unreadable / the
#           instrument fails its own control needles) · 3 SKIP (nothing
#           declared: no deferral rows AND no sweep gate rows)
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   none — read-only; one mktemp -d scratch directory for the control needles.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash 4+, git (root discovery only), mktemp.
#
# ── Cross-references ──────────────────────────────────────────────────────
#   Constitution.md §11.4.227(A) · §11.4.32 · §11.4.201 · §11.4.273 · §11.4.1 · §1.1
#   Paired mutation test: cm_gate_reconciled_not_fake_passed_mutation_test.sh
#   Guide: docs/scripts/cm_gate_reconciled_not_fake_passed.md
#
# Classification: universal (§11.4.17). Consumer data: root, gates directory,
# ledger path and sweep path; the four assertions are not configurable.
set -uo pipefail

GATE="CM-GATE-RECONCILED-NOT-FAKE-PASSED"
ANCHOR="11.4.227(A)"
_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# verdict-affecting ambient overrides are guarded (§11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ a temp path);
# anything else is IGNORED and the real default used (fail closed). The root, the gate tree, the deferral ledger, the sweep
# declaration and the reconciliation baseline are exactly the inputs this gate compares, so each one is a verdict knob.
_ge_lib="$_here/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set root CM_GATE_RECONCILED_ROOT "" path
cm_gate_env_set gates_dir CM_GATE_RECONCILED_GATES_DIR "" path
cm_gate_env_set ledger CM_GATE_RECONCILED_LEDGER "" path
cm_gate_env_set sweep CM_GATE_RECONCILED_SWEEP "" path
cm_gate_env_set baseline CM_GATE_RECONCILED_BASELINE "" path
cm_gate_env_set ondemand CM_GATE_RECONCILED_ONDEMAND "" path
ondemand_given=0
verbose=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)      root="${2:-}"; shift 2 ;;
        --gates-dir) gates_dir="${2:-}"; shift 2 ;;
        --ledger)    ledger="${2:-}"; shift 2 ;;
        --sweep)     sweep="${2:-}"; shift 2 ;;
        --ondemand)  ondemand="${2:-}"; ondemand_given=1; shift 2 ;;
        --baseline)  baseline="${2:-}"; shift 2 ;;
        --verbose)   verbose=1; shift ;;
        -h|--help) sed -n '2,66p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown argument '$1'" >&2; exit 2 ;;
    esac
done

[ -n "$root" ] || root="$(git -C "$_here" rev-parse --show-toplevel 2>/dev/null || true)"
if [ -z "$root" ] || [ ! -d "$root" ]; then
    echo "${GATE}: BLIND — no project root (pass --root)" >&2
    exit 2
fi
root="$(cd "$root" && pwd)"
[ -n "$gates_dir" ] || gates_dir="$root/scripts/gates"
[ -n "$ledger" ]    || ledger="$gates_dir/gate_ledger_deferrals.tsv"
[ -n "$sweep" ]     || sweep="$root/config/constitution_rules_sweep.tsv"
[ -n "$baseline" ]  || baseline="$root/config/gate_reconciliation_baseline.tsv"
# The ON-DEMAND registry (same seven-field layout) holds checks that are deliberately NOT in the default sweep
# (slow ones, run with `verify-all-constitution-rules.sh --registry <file>`). It is optional: an absent DEFAULT file
# contributes no rows; a file the caller NAMED that cannot be read is BLIND (never a silent skip).
[ -n "$ondemand" ] || { ondemand="$root/config/constitution_rules_sweep_ondemand.tsv"; [ -f "$ondemand" ] || ondemand=""; }

D="$(mktemp -d)"
trap 'rm -rf "$D"' EXIT

# S8: when the ledger is the DEFAULT registry, read it through the loader (baseline file + deferrals.d fragments);
# a path the caller named is read as given. A loader failure is BLIND (exit 2) with the loader's message on stderr.
if [ "$ledger" = "$gates_dir/gate_ledger_deferrals.tsv" ]; then
    _ldr="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)/lib/deferrals_load.sh"
    if [ -x "$_ldr" ] && "$_ldr" "$gates_dir" > "$D/gate_ledger_deferrals.tsv"; then ledger="$D/gate_ledger_deferrals.tsv"
    else echo "${GATE}: BLIND — deferral registry not loadable via ${_ldr} (see message above)" >&2; exit 2; fi
fi

# impl_script <gate-name> <gates-dir> → 0 when an implementation script that
# DECLARES this gate id exists (its `GATE=` assignment or its title line). Name
# matching alone is a proxy that produces FALSE MATCHES (§11.4.201(7)(a)): an
# unrelated gate that merely cross-references the id, or a scaffold that ships no
# paired §1.1 test, is NOT an implementation and its deferral is honest.
impl_script() {
    local name="$1" dir="$2" f
    local flat="${name//-/_}"
    f="$dir/${flat,,}.sh"
    [ -f "$f" ] || return 1
    # a scaffold that declares the id but ships no paired §1.1 mutation test is
    # NOT an implementation — three such scaffolds exist in this tree today
    # (cm_safe_rm_protected_list_equals_guard.sh, cm_item_obsolete_details.sh,
    # cm_no_force_push_absolute.sh), and their deferrals are honest.
    [ -f "${f%.sh}_mutation_test.sh" ] || return 1
    # The DECLARATION, not a MENTION (§11.4.201(7)(a)): a cross-reference such as
    # "see CM-GIT-HOOKS-SOURCE-DIR" inside an unrelated gate is a carrier, not an
    # implementation — matching the id anywhere made five such carriers look stale.
    grep -qE "^GATE=\"${name}\"" "$f" 2>/dev/null \
        || grep -qE "^#[[:space:]]*${f##*/}[[:space:]]*[—-][[:space:]]*${name}([[:space:]]|\$)" "$f" 2>/dev/null
}

# parse_clean <path> → 0 when the file exists and `bash -n` accepts it. The sweep
# invokes every runner as `bash <path>` (scripts/verify-all-constitution-rules.sh),
# so the execute bit is NOT the condition — demanding it would refuse a working
# runner (§11.4.201(1) false-positive refusal). A runner that does not parse
# cannot prove anything, which is the real property.
parse_clean() {
    [ -f "$1" ] || return 1
    bash -n "$1" 2>/dev/null
}

# ---- control needles (§11.4.201(6), §11.4.273) ---------------------------
mkdir -p "$D/needle/have" "$D/needle/none" "$D/needle/decoy"
printf '#!/usr/bin/env bash\n# cm_needle_present.sh — CM-NEEDLE-PRESENT gate (fixture).\n' > "$D/needle/have/cm_needle_present.sh"
printf '#!/usr/bin/env bash\n# cm_needle_present_mutation_test.sh — paired test fixture.\n' > "$D/needle/have/cm_needle_present_mutation_test.sh"
# decoy: the SAME file name, but the header never declares the gate id → a
# name-only resolver would call this stale and refuse correctly-deferred work.
printf '#!/usr/bin/env bash\n# unrelated helper that happens to share the file name\n' > "$D/needle/decoy/cm_needle_absent.sh"
# scaffold: declares the id but ships no paired mutation test → still deferred.
mkdir -p "$D/needle/scaffold"
printf '#!/usr/bin/env bash\n# cm_needle_scaffolded.sh — CM-NEEDLE-SCAFFOLDED gate (unfinished).\n' > "$D/needle/scaffold/cm_needle_scaffolded.sh"
if ! impl_script "CM-NEEDLE-PRESENT" "$D/needle/have"; then
    echo "${GATE}: NEEDLE-FAIL — the script resolver cannot SEE a script that declares the gate id, so every 'no stale deferral' verdict would be a FALSE-NULL"
    echo "${GATE}: BLIND — refusing a verdict from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
if impl_script "CM-NEEDLE-SCAFFOLDED" "$D/needle/scaffold"; then
    echo "${GATE}: NEEDLE-FAIL — the resolver counts an unpaired scaffold as an implementation, so unfinished gates would be reported as shipped"
    echo "${GATE}: BLIND — refusing a verdict from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
if impl_script "CM-NEEDLE-ABSENT" "$D/needle/none" || impl_script "CM-NEEDLE-ABSENT" "$D/needle/decoy"; then
    echo "${GATE}: NEEDLE-FAIL — the script resolver reports a declaring script where none exists, so every 'stale deferral' verdict would be a FALSE-MATCH"
    echo "${GATE}: BLIND — refusing a verdict from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
printf 'echo ok\n' > "$D/needle/parses.sh"
printf 'if then fi done\n' > "$D/needle/broken.sh"
if ! parse_clean "$D/needle/parses.sh" || parse_clean "$D/needle/broken.sh"; then
    echo "${GATE}: NEEDLE-FAIL — the parser cannot separate a parseable fixture from a syntactically broken one"
    echo "${GATE}: BLIND — refusing a verdict from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
echo "${GATE}: NEEDLE ok — the resolver sees a known-present declaring script, rejects a same-named script that does not declare the gate, and the parser separates a parseable fixture from a broken one (positive + negative controls)"

# ---- read the declared sets ---------------------------------------------
if [ ! -d "$gates_dir" ]; then
    echo "${GATE}: BLIND — gates directory not readable: ${gates_dir}" >&2
    exit 2
fi
if [ ! -r "$ledger" ]; then
    echo "${GATE}: BLIND — deferral ledger not readable: ${ledger}" >&2
    exit 2
fi
if [ ! -r "$sweep" ]; then
    echo "${GATE}: BLIND — §11.4.32 sweep declaration not readable: ${sweep}" >&2
    exit 2
fi
if [ -n "$ondemand" ] && [ ! -r "$ondemand" ]; then
    echo "${GATE}: BLIND — on-demand sweep declaration not readable: ${ondemand}" >&2
    exit 2
fi

fails=0
checked=0

# ---- 1. RECONCILIATION: no stale deferral row ---------------------------
deferral_rows=0
stale_rows=()
while IFS=$'\t' read -r row || [ -n "$row" ]; do
    case "$row" in ''|'#'*) continue ;; esac
    name="${row%%$'\t'*}"
    [ -n "$name" ] || continue
    deferral_rows=$((deferral_rows + 1))
    checked=$((checked + 1))
    if impl_script "$name" "$gates_dir"; then
        stale_rows+=("$name")
    fi
done < "$ledger"

# ---- 1b. RATCHET over the stale set (§11.4.62 / §11.4.135 adoption fence) -----
# The OWED-GATE-192 bulk registration of 2026-12-04 deferred ~40 gates at once;
# seven of them have since landed and were retired, ten older rows are still
# stale on this tree TODAY and are reconciled by a checked-in baseline rather
# than by an unbounded mass edit inside an unrelated change. The ratchet is
# two-sided: a NEW stale row FAILs, and a baseline row that is NO LONGER stale
# FAILs too — so the baseline can only shrink, never absorb new debt.
declare -A in_baseline=()
baseline_names=()
baseline_rows=0
if [ -r "$baseline" ]; then
    while IFS=$'\t' read -r bname _rest || [ -n "$bname" ]; do
        case "$bname" in ''|'#'*) continue ;; esac
        in_baseline["$bname"]=1
        baseline_names+=("$bname")
        baseline_rows=$((baseline_rows + 1))
    done < "$baseline"
fi
declare -A is_stale=()
for name in ${stale_rows[@]+"${stale_rows[@]}"}; do is_stale["$name"]=1; done
for name in ${stale_rows[@]+"${stale_rows[@]}"}; do
    checked=$((checked + 1))
    if [ -z "${in_baseline[$name]:-}" ]; then
        fails=$((fails + 1))
        echo "${GATE}: FAIL gate=${name} reason=NEW_STALE_DEFERRAL — the ledger claims this gate has no executable seam yet, but a script in ${gates_dir} declares it, ships its paired §1.1 test, and the row is not in the reconciliation baseline; a surviving deferral re-mints work the corpus already carries (§${ANCHOR})"
    fi
done
for name in ${baseline_names[@]+"${baseline_names[@]}"}; do
    checked=$((checked + 1))
    if [ -z "${is_stale[$name]:-}" ]; then
        fails=$((fails + 1))
        echo "${GATE}: FAIL gate=${name} reason=BASELINE_ROW_NOT_STALE — this baseline row is now reconciled (no declarative script, or its paired §1.1 test is gone), so keeping it in the baseline would freeze a resolved debt as permanent; prune it (the baseline may only shrink)"
    fi
done

# ---- 2-4. sweep rows: runner, paired test, seven fields ------------------
sweep_gate_rows=0
declare -A seen_check_id=()
# stem_of <path> — basename without `.sh` and without a trailing `_mutation_test`
stem_of() { local b="${1##*/}"; b="${b%.sh}"; printf '%s' "${b%_mutation_test}"; }
# check_sweep_file <file> — obligations 2-4 (+ round-4 pins: unique id, paired-stem match, declared arg scope)
check_sweep_file() {
    local line lineno=0 nfields id kind runner paired notes args rs ps tok
while IFS= read -r line || [ -n "$line" ]; do
    lineno=$((lineno + 1))
    case "$line" in ''|'#'*) continue ;; esac
    nfields="$(printf '%s' "$line" | awk -F'\t' '{print NF}')"
    id="$(printf '%s' "$line" | cut -f1)"
    kind="$(printf '%s' "$line" | cut -f3)"
    runner="$(printf '%s' "$line" | cut -f4)"
    paired="$(printf '%s' "$line" | cut -f5)"
    checked=$((checked + 1))
    if [ "$nfields" -ne 7 ]; then
        fails=$((fails + 1))
        echo "${GATE}: FAIL check=${id} line=${lineno} reason=ROW_MALFORMED — ${nfields} TAB field(s), the declared layout requires 7, so this row's obligations are not the ones being met"
        continue
    fi
    if [ -n "${seen_check_id[$id]:-}" ]; then
        fails=$((fails + 1))
        echo "${GATE}: FAIL check=${id} line=${lineno} reason=DUPLICATE_CHECK_ID — this id is already declared (${seen_check_id[$id]}); a repeated row runs one gate twice under one name and hides which of the two a verdict belongs to"
        continue
    fi
    seen_check_id["$id"]="line ${lineno} of ${1##*/}"
    [ "$kind" = "gate" ] || continue
    sweep_gate_rows=$((sweep_gate_rows + 1))
    checked=$((checked + 1))
    if ! parse_clean "$root/$runner"; then
        fails=$((fails + 1))
        echo "${GATE}: FAIL check=${id} reason=RUNNER_ABSENT_OR_UNPARSEABLE path=${runner} — the sweep declares a gate it cannot run (or whose body does not parse), so its verdict for this anchor proves nothing (§11.4.1)"
        continue
    fi
    checked=$((checked + 1))
    if [ "$paired" != "-" ] && ! parse_clean "$root/$paired"; then
        fails=$((fails + 1))
        echo "${GATE}: FAIL check=${id} reason=PAIRED_TEST_ABSENT_OR_UNPARSEABLE path=${paired} — an unpaired gate is decoration until its §1.1 mutation proves it can FAIL"
        continue
    fi
    # The paired test must belong to THIS runner: one stem must contain the other
    # (cm_x.sh pairs cm_x_mutation_test.sh; the two declared exceptions are
    # covenant_propagation_suite_accounting_mutation_test.sh and custody_sweep_mutation_test.sh).
    # A different gate's test would prove a different gate can fail.
    if [ "$paired" != "-" ]; then
        rs="$(stem_of "$runner")"; ps="$(stem_of "$paired")"
        case "$rs" in *"$ps"*) : ;; *) case "$ps" in *"$rs"*) : ;; *)
            fails=$((fails + 1))
            echo "${GATE}: FAIL check=${id} reason=PAIRED_TEST_STEM_MISMATCH runner=${runner} paired=${paired} — the paired §1.1 test does not belong to this runner (neither stem contains the other), so it proves another gate can fail"
            continue ;; esac ;; esac
    fi
    # A scope-narrowing argument (--no-*, --skip*, --only*, --quick, --shallow, --fast) silently shrinks what the
    # gate judges (a PASS then covers less than the row's name says): the row must say why, in its notes.
    notes="$(printf '%s' "$line" | cut -f6)"; args="$(printf '%s' "$line" | cut -f7)"
    for tok in $args; do
        case "$tok" in --no-*|--skip*|--only*|--quick|--shallow|--fast*)
            reason_txt=""; case "$notes" in *"ARGS-SCOPE-REASON:"*) reason_txt="${notes#*ARGS-SCOPE-REASON:}" ;; esac
            case "${reason_txt//[[:space:]]/}" in ?*) : ;; *)
                fails=$((fails + 1))
                echo "${GATE}: FAIL check=${id} reason=ARGS_NARROW_SCOPE_UNDECLARED arg=${tok} — the row narrows what the gate judges and its notes carry no non-empty 'ARGS-SCOPE-REASON: <why>', so its PASS covers less than its name says"
                continue 2 ;; esac ;; esac
    done
    echo "${GATE}: OK check=${id} runner=${runner} paired=${paired}"
done < "$1"
}
check_sweep_file "$sweep"
[ -z "$ondemand" ] || check_sweep_file "$ondemand"

[ "$verbose" -eq 0 ] || echo "${GATE}: verbose — root=${root} gates_dir=${gates_dir} ledger=${ledger} sweep=${sweep} ondemand=${ondemand:-none}"

if [ "$deferral_rows" -eq 0 ] && [ "$sweep_gate_rows" -eq 0 ]; then
    echo "${GATE}: SKIP — no deferral rows and no sweep gate rows: this project declares no gate ledger to reconcile"
    echo "${GATE}: VERDICT: SKIP"
    exit 3
fi

echo "${GATE}: SUMMARY deferral_rows=${deferral_rows} stale=${#stale_rows[@]} baseline_rows=${baseline_rows} sweep_gate_rows=${sweep_gate_rows} checks=${checked} fail=${fails}"
if [ "$fails" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fails}/${checked} reconciliation obligation(s) unmet over ${deferral_rows} deferral row(s) and ${sweep_gate_rows} sweep gate row(s) (§${ANCHOR})" >&2
    echo "${GATE}: VERDICT: FAIL"
    exit 1
fi
echo "${GATE}: PASS — the stale-deferral set equals the checked-in baseline (${#stale_rows[@]} reconciled debt row(s), no NEW stale row, no reconciled row left frozen in the baseline) and every declared sweep gate carries a runnable runner plus its runnable §1.1 paired test (${sweep_gate_rows} rows) (§${ANCHOR})"
echo "${GATE}: VERDICT: PASS"
exit 0
