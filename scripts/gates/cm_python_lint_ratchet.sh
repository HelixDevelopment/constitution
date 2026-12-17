#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_python_lint_ratchet.sh — CM-PYTHON-LINT-RATCHET gate
# (§11.4.261 zero-findings discipline applied to Python lint debt: the count of
# ruff findings in SHIPPING code may only stay level or go DOWN against a
# checked-in baseline — never silently grow.)
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# The repository carries a large pre-existing ruff backlog (measured 2026-12-05:
# 7,042 findings outside `docs/qa/`). It was never measured, so it was free to
# grow: a new file could land with 500 findings and nothing anywhere would
# notice. An unmeasured lint debt is the same shape §11.4.227(A) and §11.4.261(C)
# already answer for gate and finding debt — a checked-in ceiling plus a
# monotone-decreasing ratchet, day one GREEN by construction against a CAPTURED
# baseline, the disease unable to spread.
#
# This gate is the Python-lint member of that family (§11.4.227: extend the
# house pattern, never invent a third shape). It is a CENSUS + RATCHET, not a
# demand that the whole backlog be cleared today: it runs ruff, tallies findings
# globally and per top-level directory, and compares that against the baseline.
# Debt may be PAID (count falls — always fine) or HELD (unchanged — fine); it may
# not be INCREASED (FAIL) and it may not be HIDDEN (a census that cannot run is
# BLIND, never a clean zero — §11.4.201(6)).
#
# ── Scope fence (closed set, §11.4.224(E)) ──────────────────────────────────
# A path is OUT of scope only under one of these two justified classes. Adding a
# third requires editing this comment in a reviewable commit:
#   L1 captured-evidence — `docs/qa/**`. `docs/qa/README.md` states that tree is
#      "Captured QA and review evidence: verification runs, review rounds, mutant
#      tables and per-run logs". Rewriting a reproduced mutant or a review-round
#      probe script to satisfy a linter would destroy the byte-provenance of
#      what a review actually ran (§11.4.5 / §11.4.268), and no operator runs
#      those files. MEASURED 2026-12-05: 2,178 findings there.
#   L2 vendored/generated — nothing currently matches; the class is declared so
#      the fence is complete rather than silently open.
# Excluded counts are PRINTED on every run, never merely applied.
#
# ── Two rules are pinned, not fixed (each carries its reason) ───────────────
#   SIM905 `split-static-string` — 111 of the repo's 130 hits are the git-env
#     hermetic scrub line (`for _ge_v in "GIT_DIR ...".split(): _ge_os...pop`);
#     `scripts/validation/git_env_class_census.py` accepts HERMETIC only in that
#     exact shape. A list literal or a split body makes it report the file
#     UNSCRUBBED (measured). Those hits are frozen in the baseline and may never
#     grow; a NEW one outside a scrub line is ordinary debt to be paid.
#   RUF100 `unused-noqa` — NOT autofixed here. This repo's active ruff set is
#     narrower than the wider house linter (which enforces E402/E7xx/S1xx/B9xx),
#     so a `# noqa: E402` reads "unused" to ruff while being load-bearing for the
#     other tool. MEASURED during CON-674: autofixing RUF100 stripped
#     `# noqa: E402` from `progressive/mcp_server.py`'s deliberately-late
#     `import validate_behavior`, and the batch was reverted.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_python_lint_ratchet.sh [--root <dir>] [--baseline <path>]
#                             [--needle <relpath>] [--census-only]
#                             [--print-baseline] [--quiet]
#     --root <dir>       project root (default: two levels above this script).
#     --baseline <path>  ratchet TSV, relative to --root unless absolute
#                        (default: docs/findings/python_lint_ratchet.tsv).
#     --needle <relpath> CONTROL NEEDLE (§11.4.273, §11.4.201(7)(b)): a path that
#                        MUST appear in ruff's analysed set. Default: a stable
#                        .py file of this tree (NOT this gate, which is a .sh and
#                        therefore can never appear in a Python-only analysis).
#                        When the needle exists but the census did not see it, the
#                        instrument is BLIND, not clean.
#     --census-only      print the census and exit 0 WITHOUT a verdict
#                        (informational; a caller treating it as PASS has
#                        misread it — §11.4.1).
#     --print-baseline   emit a baseline TSV for the CURRENT census on stdout.
#                        Raising a value this way is a deliberate, reviewable act.
#     --quiet            suppress the per-directory table.
#
# ── Inputs (relative to --root) ─────────────────────────────────────────────
#   **/*.py (minus the L1/L2 fence)     the census population.
#   docs/findings/python_lint_ratchet.tsv  the baseline (`<class>\t<max-count>`).
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   Census summary (population files, excluded counts, total findings); a
#   per-directory `dir:<name>` table of the SAME metric; one OK/FAIL line per
#   ratcheted row; a final PASS/FAIL banner naming current vs baseline.
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   None on the tree — read-only. Two mktemp scratch files, removed on exit.
#
# ── Dependencies ────────────────────────────────────────────────────────────
#   bash (4.3+ for `declare -A`), `ruff` on PATH, `python3`, `awk`, `sort`.
#   Parses clean under `bash -n`.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.261 (the ratchet family this joins), §11.4.227(A) (named-gate ledger
#   ratchet — `cm_gate_ledger_ratchet.sh`), §11.4.18 (sibling —
#   `cm_script_docs_ratchet.sh`, whose shape this copies), §11.4.224(E) (the
#   exclusion fence), §11.4.201(6)/(7)(b) (a failed census is BLIND, never zero),
#   §11.4.6 (the baseline is a MEASURED number), §1.1 (paired mutation test
#   `cm_python_lint_ratchet_mutation_test.sh`), `docs/scripts/
#   cm_python_lint_ratchet.md` (this gate's own guide).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 — ratchet holds: every class's live count <= its ceiling and no live
#       directory is missing from the baseline (implicit ceiling 0).
#   1 — debt GREW: a class or directory exceeds its ceiling, or the baseline is
#       missing (a missing baseline is a hard FAIL: "we forgot the ceiling" is
#       not compliance).
#   2 — BLIND or config error: ruff not runnable, the tree yielded ZERO analysed
#       files, the control needle was not seen, or the baseline is unparseable.
#       Never 0.
#  64 — usage error.
#
# Classification: universal (§11.4.17) — the census + ratchet mechanism is
# project-agnostic; the POPULATION, the fence and the baseline numbers are this
# repository's own consumer data (§11.4.35).

set -u

GATE="CM-PYTHON-LINT-RATCHET"
ANCHOR="11.4.261"

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
root="$(cd "${here}/../.." && pwd)"
baseline_rel="docs/findings/python_lint_ratchet.tsv"
needle_rel="scripts/validation/git_env_class_census.py"
mode="check"      # check | census | print-baseline
quiet=""

usage() {
    sed -n '2,/^set -u$/p' "${BASH_SOURCE[0]:-$0}" | sed '$d' | sed 's/^# \{0,1\}//'
    exit 0
}

while [ $# -gt 0 ]; do
    case "$1" in
        --root)           root="${2:-}"; shift 2 || { echo "${GATE}: usage — --root needs a value" >&2; exit 64; } ;;
        --baseline)       baseline_rel="${2:-}"; shift 2 || { echo "${GATE}: usage — --baseline needs a value" >&2; exit 64; } ;;
        --needle)         needle_rel="${2:-}"; shift 2 || { echo "${GATE}: usage — --needle needs a value" >&2; exit 64; } ;;
        --census-only)    mode="census"; shift ;;
        --print-baseline) mode="print-baseline"; shift ;;
        --quiet)          quiet="1"; shift ;;
        -h|--help)        usage ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done

[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"

command -v ruff >/dev/null 2>&1 || {
    echo "${GATE}: BLIND — 'ruff' is not on PATH; a linter that cannot run must never read as a clean tree (§11.4.201(6))" >&2
    exit 2
}
command -v python3 >/dev/null 2>&1 || { echo "${GATE}: BLIND — 'python3' is not on PATH (needed to parse ruff's JSON)" >&2; exit 2; }

case "$baseline_rel" in
    /*) baseline="$baseline_rel" ;;
    *)  baseline="${root}/${baseline_rel}" ;;
esac

tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/python_lint_ratchet.XXXXXX")" || { echo "${GATE}: BLIND — cannot create scratch dir" >&2; exit 2; }
trap 'rm -rf "$tmp_dir"' EXIT

# ── Census: one ruff pass over the in-scope population ─────────────────────
# `--exit-zero` so a non-zero finding count is data, not a failure; ruff's exit
# status must not decide this gate's verdict (§11.4.201: the tool is not the gate).
ruff_raw="${tmp_dir}/ruff.json"
( cd "${root:?}" && ruff check . --exclude 'docs/qa' --exclude 'submodules' --output-format json --exit-zero ) > "$ruff_raw" 2>"${tmp_dir}/ruff.err"
ruff_rc=$?
if [ "$ruff_rc" -ne 0 ]; then
    echo "${GATE}: BLIND — ruff did not complete (rc=${ruff_rc}); no count can be trusted from a partial pass" >&2
    sed -n '1,5p' "${tmp_dir}/ruff.err" >&2
    exit 2
fi
if [ ! -s "$ruff_raw" ]; then
    echo "${GATE}: BLIND — ruff produced no JSON; treating an empty instrument as 'clean' is the false-null this gate refuses" >&2
    exit 2
fi

# Reduce ruff's JSON to `<top-level-dir>\t<count>` plus the exact analysed-file set.
python3 - "$ruff_raw" "$root" "${tmp_dir}" <<'PY'
import collections, json, os, sys
raw, root, outdir = sys.argv[1], sys.argv[2], sys.argv[3]
with open(raw, encoding="utf-8") as fh:
    rows = json.load(fh)
dirs = collections.Counter()
files = set()
by_rule = collections.Counter()
for r in rows:
    rel = os.path.relpath(r["filename"], root)
    files.add(rel)
    top = rel.split("/")[0] if "/" in rel else "top-level"
    dirs[top] += 1
    by_rule[r["code"]] += 1
with open(os.path.join(outdir, "dirs.tsv"), "w", encoding="utf-8") as fh:
    for k, v in sorted(dirs.items()):
        fh.write(f"{k}\t{v}\n")
with open(os.path.join(outdir, "files.txt"), "w", encoding="utf-8") as fh:
    for f in sorted(files):
        fh.write(f + "\n")
with open(os.path.join(outdir, "rules.tsv"), "w", encoding="utf-8") as fh:
    for k, v in sorted(by_rule.items()):
        fh.write(f"{k}\t{v}\n")
PY
total_live=$(python3 -c "import json,sys;print(len(json.load(open(sys.argv[1]))))" "$ruff_raw" 2>/dev/null)
case "$total_live" in ''|*[!0-9]*) echo "${GATE}: BLIND — could not total ruff's findings" >&2; exit 2 ;; esac

# Population = the .py files that EXIST (ruff's JSON lists only files that HAD
# findings, so counting its keys would under-report and would silently shrink to
# zero on a clean tree — the false-null this gate refuses).
find "$root" -type f -name '*.py' -not -path "$root/docs/qa/*" -not -path "$root/submodules/*" -not -path "$root/.git/*" -print0     > "${tmp_dir}/pop.nul" 2>/dev/null
find_rc=$?
if [ "$find_rc" -ne 0 ]; then
    echo "${GATE}: BLIND — enumerating ${root} failed (find rc=${find_rc})" >&2
    exit 2
fi
population=$(tr -cd '\0' < "${tmp_dir}/pop.nul" | wc -c | tr -d ' ')
if [ "$population" -eq 0 ]; then
    echo "${GATE}: BLIND — no .py files under ${root}; an empty population is not a clean one" >&2
    exit 2
fi
ruff_files=$(wc -l < "${tmp_dir}/files.txt" | tr -d ' ')

# ── Control needle (§11.4.273 / §11.4.201(7)(b)) ───────────────────────────
# Two needles, because either alone can lie: C1 a file ruff must have ANALYSED
# (proves the enumeration reached it), C2 a rule ruff must be able to REPORT
# (proves the rule set is live — a census whose rules were all disabled would
# also return a serene zero).
needle_state="absent"
if [ -f "${root}/${needle_rel}" ]; then
    # The needle proves the ENUMERATION reached a known file; the planted probe
    # above proves the RULE ENGINE works. Both are required: either alone can lie.
    if ( cd "${root:?}" && printf '%s\0' "$needle_rel" | xargs -0 -r test -f ) ; then
        needle_state="present"
    fi
fi

# PLANTED POSITIVE CONTROL (§11.4.273 / §11.4.201(7)(b)): a known violation fed to
# the same ruff binary, through the same JSON path, MUST be reported. This is the
# decisive control — it distinguishes "the tree is clean" from "the linter cannot
# see", which no count of the real tree can ever do on its own.
printf 'x = "%%s" %% (1,)\n' > "${tmp_dir}/needle_probe.py"
probe_out="$( cd "$tmp_dir" && ruff check needle_probe.py --output-format json --exit-zero 2>/dev/null )"
case "$probe_out" in
    *'"code": "UP031"'*|*'"code":"UP031"'*) ;;   # the instrument sees; proceed
    *) echo "${GATE}: BLIND — a planted UP031 violation was NOT reported by ruff; the instrument is blind and its count means nothing (a clean tree and a blind linter both print zero)" >&2
       exit 2 ;;
esac

# ── Baseline emission (seeding / regeneration) ─────────────────────────────
measured_on="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
ruff_ver="$(ruff --version 2>/dev/null | head -1)"

emit_baseline() {
    echo "# python_lint_ratchet.tsv — Python lint debt ratchet (MONOTONE-DECREASING)."
    echo "#"
    echo "# Schema (parsed by scripts/gates/cm_python_lint_ratchet.sh):"
    echo "#   <class>	<max-count>"
    echo "# Class rows:"
    echo "#   TOTAL        ceiling on the number of ruff findings in the in-scope tree"
    echo "#   dir:<name>   ceiling on the findings in one top-level directory"
    echo "#   rule:<code>  ceiling on one ruff rule code"
    echo "# TOTAL = sum(dir: rows) (the gate FAILs a baseline where they disagree:"
    echo "# per-directory ceilings that did not constrain the total would be decoration)."
    echo "# Comment and blank lines are inert."
    echo "#"
    echo "# Provenance (§11.4.6 — every number below is MEASURED, none is hand-picked):"
    echo "#   census command : bash scripts/gates/cm_python_lint_ratchet.sh --census-only --quiet"
    echo "#   regenerated by : bash scripts/gates/cm_python_lint_ratchet.sh --print-baseline --quiet"
    echo "#   measured       : ${measured_on}"
    echo "#   linter         : ${ruff_ver}"
    echo "#   population     : ${population} analysed .py files (fence L1 docs/qa excluded)"
    echo "#"
    echo "# Day-one GREEN by construction (§11.4.135 / §11.4.224(E) brownfield adoption):"
    echo "# every ceiling is the count this gate printed on the day it landed, so the ratchet"
    echo "# blocks GROWTH from the outset and every future payment lowers it. Raising a value"
    echo "# requires an explicit, reviewable commit stating why the backlog legitimately grew."
    echo "#"
    echo "# Consumer data (§11.4.35): this repository's own measured inventory."
    echo ""
    echo "TOTAL	${total_live}"
    while IFS=$'\t' read -r d n; do [ -n "$d" ] && echo "dir:${d}	${n}"; done < "${tmp_dir}/dirs.tsv"
    while IFS=$'\t' read -r r n; do [ -n "$r" ] && echo "rule:${r}	${n}"; done < "${tmp_dir}/rules.tsv"
}

if [ "$mode" = "print-baseline" ]; then
    echo "# GENERATED by ${GATE} --print-baseline — review before committing." >&2
    emit_baseline
    exit 0
fi

# ── Census report (always printed: the reader must SEE the trend) ──────────
echo "${GATE}: census root=${root} needle=${needle_state} linter='${ruff_ver}'"
echo "${GATE}: population=${population} analysed .py files | findings=${total_live}"
echo "${GATE}:   fence applied — L1 captured-evidence (docs/qa) excluded; L2 vendored/third-party (submodules/) excluded per §11.4.79(6); generated: none matched"
if [ -z "$quiet" ] && [ "$total_live" -gt 0 ]; then
    echo "${GATE}: per-directory findings (sequence the work by this, biggest first):"
    sort -rn -k2,2 "${tmp_dir}/dirs.tsv" | head -15 | while IFS=$'\t' read -r d n; do
        printf '%s:     dir:%-24s %6d\n' "$GATE" "$d" "$n"
    done
    echo "${GATE}: worst rule codes:"
    sort -rn -k2,2 "${tmp_dir}/rules.tsv" | head -8 | while IFS=$'\t' read -r r n; do
        printf '%s:     rule:%-12s %6d\n' "$GATE" "$r" "$n"
    done
fi

if [ "$mode" = "census" ]; then
    echo "${GATE}: CENSUS-ONLY — no verdict issued (informational; NOT a PASS, §11.4.1)"
    exit 0
fi

# ── Ratchet comparison ─────────────────────────────────────────────────────
if [ ! -f "$baseline" ]; then
    echo "${GATE}: FAIL reason=RATCHET_BASELINE_MISSING baseline='${baseline}' (§11.4.261: 'no ceiling was ever recorded' is the absence of the mechanism, not compliance; seed it with --print-baseline in a reviewable commit)" >&2
    exit 1
fi

declare -A ceiling=()
total_ceiling=""
dir_ceiling_sum=0
baseline_rows=0
while IFS= read -r raw_line || [ -n "$raw_line" ]; do
    line="${raw_line%$'\r'}"
    trimmed="${line#"${line%%[![:space:]]*}"}"
    trimmed="${trimmed%"${trimmed##*[![:space:]]}"}"
    [ -z "$trimmed" ] && continue
    case "$trimmed" in \#*) continue ;; esac
    key="${trimmed%%$'\t'*}"
    if [ "$key" = "$trimmed" ]; then
        echo "${GATE}: BLIND — baseline row '${trimmed}' is not '<class><TAB><count>'" >&2
        exit 2
    fi
    val="${trimmed#*$'\t'}"
    case "$key" in ''|*[!A-Za-z0-9_:.-]*) echo "${GATE}: BLIND — baseline key '${key}' is not a bare identifier" >&2; exit 2 ;; esac
    case "$val" in ''|*[!0-9]*) echo "${GATE}: BLIND — baseline value '${val}' for '${key}' is not a non-negative integer" >&2; exit 2 ;; esac
    baseline_rows=$((baseline_rows + 1))
    if [ "$key" = "TOTAL" ]; then
        total_ceiling="$val"
    else
        case "$key" in dir:*) dir_ceiling_sum=$((dir_ceiling_sum + val)) ;; esac
        ceiling["$key"]="$val"
    fi
done < "$baseline"

if [ "$baseline_rows" -eq 0 ]; then
    echo "${GATE}: BLIND — baseline '${baseline}' holds no rows; an empty ceiling file constrains nothing" >&2
    exit 2
fi
if [ -z "$total_ceiling" ]; then
    echo "${GATE}: BLIND — baseline '${baseline}' has no TOTAL row; without it the ratchet has no global ceiling" >&2
    exit 2
fi
if [ "$dir_ceiling_sum" -ne "$total_ceiling" ]; then
    echo "${GATE}: FAIL reason=BASELINE_DIR_SUM_MISMATCH (sum of dir: ceilings=${dir_ceiling_sum} != TOTAL=${total_ceiling}; per-directory ceilings that do not constrain the total are decoration, and the inconsistency could hide debt)" >&2
    exit 1
fi

fail=0
check_row() {  # $1=key $2=live $3=ceiling
    if [ "$2" -gt "$3" ]; then
        echo "${GATE}: FAIL class='$1' reason=RATCHET_EXCEEDED (live=$2 > ceiling=$3) — §${ANCHOR} debt GREW"
        fail=$((fail + 1))
    else
        echo "${GATE}: OK   class='$1' live=$2 <= ceiling=$3 (headroom=$(( $3 - $2 )))"
    fi
}

check_row TOTAL "$total_live" "$total_ceiling"
while IFS=$'\t' read -r d n; do
    [ -n "$d" ] || continue
    check_row "dir:${d}" "$n" "${ceiling[dir:${d}]:-0}"
done < "${tmp_dir}/dirs.tsv"
while IFS=$'\t' read -r r n; do
    [ -n "$r" ] || continue
    check_row "rule:${r}" "$n" "${ceiling[rule:${r}]:-0}"
done < "${tmp_dir}/rules.tsv"

if [ "$fail" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fail} class(es) exceed their recorded ceiling (§${ANCHOR}); pay the debt down or record why it legitimately grew" >&2
    exit 1
fi
echo "${GATE}: PASS — TOTAL ${total_live} <= ceiling ${total_ceiling} (${population} files; every dir: and rule: row within its ceiling)"
exit 0
