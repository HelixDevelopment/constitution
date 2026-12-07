#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_unchecked_throwing_call_ratchet.sh — CM-UNCHECKED-THROWING-CALL-RATCHET gate
# (§11.4.261 zero-findings discipline applied to the "unchecked throwing call"
# hardening debt: the count of unguarded file/OS calls in SHIPPING code may only
# stay level or go DOWN against a checked-in baseline — never silently grow.)
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# A lint rule flagged as "unchecked-throwing-call" (open()/json.load()/os.*
# without try/except) was ASSUMED to exist in this repository. It does not: there
# is no sgconfig.yml, no `.ast-grep/`, no rule file, no `sg`/`ast-grep` binary and
# no history of one. The only trace was a prose note in `pyrightconfig.json`. The
# class is therefore a LENS-SUPPLIED observation, not this project's standard —
# and an observation nobody measures is free to grow, which is exactly the shape
# §11.4.227(A) and §11.4.261(C) answer for gate and finding debt.
#
# MEASURED on landing (2026-12-06, control-needled, see the census below):
#   1,959 unwrapped calls across 223 .py files repo-wide; 1,395 of them in
#   shipping `scripts/`, 478 in `tests/`, 86 in `progressive/`.
# Blanket-wrapping 1,959 sites is explicitly NOT the remedy: an unguarded
# exception exits non-zero and is LOUD, while `try/except` around a site whose
# failure SHOULD abort converts a loud crash into a silent wrong answer — the
# §11.4 anti-bluff violation. So this gate does not demand the backlog be cleared
# today. It is a CENSUS + RATCHET: debt may be PAID (count falls — always fine)
# or HELD (unchanged — fine); it may not be INCREASED (FAIL) and it may not be
# HIDDEN (a census that cannot run is BLIND, never a clean zero, §11.4.201(6)).
#
# ── Why an AST census, not a regex or an ast-grep rule ─────────────────────
# A regex cannot tell `str.replace()` from `os.replace()`. The first draft of this
# census used attribute-name matching and reported 341 phantom `.replace()` sites
# that were pure string operations (§11.4.201(7)(a): a match on a CARRIER, not
# the thing). The census therefore walks Python's own AST, which is exact, and
# every call is checked for a lexically enclosing `try` body.
#
# ── Scope fence (closed set, §11.4.224(E)) ──────────────────────────────────
# The RATCHETED population is `scripts/**/*.py` only — shipping code. A path is
# OUT of scope under these justified classes; adding another requires editing
# this comment in a reviewable commit:
#   L1 captured-evidence — `docs/qa/**` (same fence and same reason as
#      `cm_python_lint_ratchet.sh` L1: rewriting a reproduced mutant or review
#      probe script would destroy the byte-provenance of what a review ran).
#   L2 vendored/third-party — `submodules/**` (§11.4.79(6)).
#   L3 not-yet-baselined — `tests/**` and `progressive/**`. MEASURED 478 and 86
#      unguarded calls. These are NOT baselined by this gate and are PRINTED on
#      every run so the gap is visible rather than implied (§11.4.118: an
#      enumerated gap, never a silent one). Baselining them is tracked work.
#
# ── What the census treats as "wrapped" ────────────────────────────────────
# A call counts CLEAN when it sits lexically inside the body of a `try`
# (or `try*/except*`) statement, so some handler could catch it. A call in an
# `except` handler body, an `else`, or a `finally` does NOT count as wrapped —
# those run outside the protected region.
# HONEST LIMIT (§11.4.6): a call inside a function DEFINED within a try body is
# counted clean although the definition itself catches nothing. This is a known,
# conservative-direction imprecision (it under-reports debt, never invents it)
# and is stated rather than hidden.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_unchecked_throwing_call_ratchet.sh [--root <dir>] [--baseline <path>]
#                                         [--needle <relpath>] [--census-only]
#                                         [--print-baseline] [--quiet]
#     --root <dir>       project root (default: two levels above this script).
#     --baseline <path>  ratchet TSV, relative to --root unless absolute
#                        (default: docs/findings/unchecked_throwing_call_ratchet.tsv).
#     --needle <relpath> CONTROL NEEDLE (§11.4.273, §11.4.201(7)(b)): a path that
#                        MUST appear in the enumerated population.
#                        Default: scripts/gates/lib/gate_env_census.py
#                        (NOT this gate, which is a .sh and can never appear in a
#                        Python-only census).
#     --census-only      print the census and exit 0 WITHOUT a verdict
#                        (informational; a caller treating it as PASS has
#                        misread it — §11.4.1).
#     --print-baseline   emit a baseline TSV for the CURRENT census on stdout.
#                        Raising a value this way is a deliberate, reviewable act.
#     --quiet            suppress the per-directory table.
#
# ── Inputs (relative to --root) ─────────────────────────────────────────────
#   scripts/**/*.py                        the ratcheted census population.
#   docs/findings/unchecked_throwing_call_ratchet.tsv   the baseline.
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   Census summary (population files, fence counts, total unguarded calls); the
#   NOT-BASELINED tests/ and progressive/ counts; a per-directory table of the
#   SAME metric; a per-kind table; one OK/FAIL line per ratcheted row; a final
#   PASS/FAIL banner naming current vs baseline.
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   None on the tree — strictly read-only. One mktemp scratch dir, removed on exit.
#
# ── Dependencies ────────────────────────────────────────────────────────────
#   bash (4.3+ for `declare -A`), `python3` (3.8+; uses ast.Try only), `awk`,
#   `sort`, `tr`. No ast-grep, no ruff, no third-party Python package.
#   Parses clean under `bash -n`.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.261 (the ratchet family this joins), §11.4.227(A) (named-gate ledger
#   ratchet — `cm_gate_ledger_ratchet.sh`), §11.4.18 (sibling —
#   `cm_python_lint_ratchet.sh`, whose shape this copies), §11.4.224(E) (the
#   exclusion fence), §11.4.201(6)/(7)(b) and §11.4.273 (a failed or unneedled
#   census is BLIND, never zero; match the thing, not a carrier), §11.4.6 (the
#   baseline is a MEASURED number), §1.1 (paired mutation test
#   `cm_unchecked_throwing_call_ratchet_mutation_test.sh`),
#   `docs/scripts/cm_unchecked_throwing_call_ratchet.md` (this gate's own guide).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 — ratchet holds: every class's live count <= its ceiling and no live
#       directory or kind is missing from the baseline (implicit ceiling 0).
#   1 — debt GREW: a class exceeds its ceiling, or the baseline is missing (a
#       missing baseline is a hard FAIL: "we forgot the ceiling" is not
#       compliance).
#   2 — BLIND or config error: python3 not runnable, the census parsed zero
#       files, the control needle was not seen, the planted positive control was
#       not detected, or the baseline is unparseable. Never 0.
#  64 — usage error.
#
# Classification: universal (§11.4.17) — the census + ratchet mechanism is
# project-agnostic; the POPULATION, the fence and the baseline numbers are this
# repository's own consumer data (§11.4.35).

set -u

GATE="CM-UNCHECKED-THROWING-CALL-RATCHET"
ANCHOR="11.4.261"

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
root="$(cd "${here}/../.." && pwd)"
baseline_rel="docs/findings/unchecked_throwing_call_ratchet.tsv"
needle_rel="scripts/gates/lib/gate_env_census.py"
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

command -v python3 >/dev/null 2>&1 || {
    echo "${GATE}: BLIND — 'python3' is not on PATH; a census that cannot run must never read as a clean tree (§11.4.201(6))" >&2
    exit 2
}

case "$baseline_rel" in
    /*) baseline="$baseline_rel" ;;
    *)  baseline="${root}/${baseline_rel}" ;;
esac

tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/uthrow_ratchet.XXXXXX")" || { echo "${GATE}: BLIND — cannot create scratch dir" >&2; exit 2; }
trap 'rm -rf "$tmp_dir"' EXIT

# ── Census engine (AST, exact) ─────────────────────────────────────────────
# Writes: total.txt, pop.txt, dirs.tsv, kinds.tsv, sighted.txt, other.tsv.
# Exits non-zero with a BLIND diagnostic rather than emitting a partial count.
census_py() {  # $1=root $2=outdir
    python3 - "$1" "$2" <<'PY'
import ast, os, sys

root, outdir = sys.argv[1], sys.argv[2]

# File/OS calls that RAISE on invalid input or a missing path. Attribute-name
# matching is deliberately avoided where a pure-stdlib method shares the name:
# `str.replace` is not `os.replace`, and `file.stat`/`file.chmod` are not
# `Path.stat`/`Path.chmod` — the first census draft counted 341 phantom
# `.replace()` string operations before this was fixed (§11.4.201(7)(a)).
THROWING_ATTR = {
    "os.makedirs", "os.remove", "os.unlink", "os.rmdir", "os.listdir", "os.stat",
    "os.chmod", "os.chown", "os.rename", "os.replace", "os.symlink", "os.readlink",
    "os.walk", "os.scandir", "os.mkdir",
    "shutil.copy", "shutil.copy2", "shutil.copyfile", "shutil.copytree",
    "shutil.move", "shutil.rmtree", "shutil.which",
    "tempfile.mkstemp", "tempfile.mkdtemp", "tempfile.NamedTemporaryFile",
    "tempfile.TemporaryDirectory", "tempfile.mktemp",
    "json.load",
}
# Bare builtins.
THROWING_BARE = {"open"}
# Methods whose receiver is always a filesystem object (str has none of these).
PATH_METHODS = {
    "read_text", "read_bytes", "write_text", "write_bytes", "mkdir", "unlink",
    "rmdir", "iterdir", "symlink_to", "touch",
}
# Anything inside these directory names is never Python we own.
SKIP_DIRS = {".git", "__pycache__", "node_modules", ".mypy_cache", ".ruff_cache",
             ".pytest_cache", ".tox", ".venv", "venv", ".eggs"}


def dotted(node):
    parts = []
    while isinstance(node, ast.Attribute):
        parts.append(node.attr)
        node = node.value
    if isinstance(node, ast.Name):
        parts.append(node.id)
        return ".".join(reversed(parts))
    return None


def classify(call):
    f = call.func
    if isinstance(f, ast.Name) and f.id in THROWING_BARE:
        return f.id
    d = dotted(f)
    if d and d in THROWING_ATTR:
        return d
    if isinstance(f, ast.Attribute) and f.attr in PATH_METHODS:
        return f.attr
    return None


class Census(ast.NodeVisitor):
    """Walks a module recording every throwing call and whether a `try` body
    lexically encloses it."""

    def __init__(self):
        self.in_try = []      # stack of bools: is this ancestor a try BODY?
        self.sites = []       # (lineno, kind, wrapped)

    # `try`/`try*` — only the BODY is protected. Handlers, else and finally run
    # outside the protected region and must not count as wrapped.
    def visit_Try(self, node):
        self.in_try.append(True)
        for s in node.body:
            self.visit(s)
        self.in_try.pop()
        for h in node.handlers:
            self.in_try.append(False)
            for s in h.body:
                self.visit(s)
            self.in_try.pop()
        self.in_try.append(False)
        for s in node.orelse + node.finalbody:
            self.visit(s)
        self.in_try.pop()

    visit_TryStar = visit_Try

    def visit_Call(self, node):
        kind = classify(node)
        if kind is not None:
            self.sites.append((node.lineno, kind, any(self.in_try)))
        self.in_try.append(False)
        self.generic_visit(node)
        self.in_try.pop()

    def generic_visit(self, node):
        self.in_try.append(False)
        super().generic_visit(node)
        self.in_try.pop()


def census(paths):
    sites, analysed, unparsable = [], [], []
    for p in paths:
        try:
            with open(p, "rb") as fh:
                src = fh.read()
            tree = ast.parse(src, filename=p)
        except (SyntaxError, ValueError):
            unparsable.append(p)
            continue
        except OSError:
            unparsable.append(p)
            continue
        analysed.append(p)
        c = Census()
        c.visit(tree)
        sites.extend((p, ln, k, w) for ln, k, w in c.sites)
    return sites, analysed, unparsable


def walk(base):
    out = []
    for dp, dn, fn in os.walk(base):
        dn[:] = sorted(d for d in dn if d not in SKIP_DIRS)
        rel = os.path.relpath(dp, root).replace(os.sep, "/")
        if rel.startswith("docs/qa") or rel.startswith("submodules"):
            dn[:] = []
            continue
        for f in sorted(fn):
            if f.endswith(".py"):
                out.append(os.path.join(dp, f))
    return out


scripts_dir = os.path.join(root, "scripts")
if not os.path.isdir(scripts_dir):
    sys.stderr.write("no scripts/ directory under %s\n" % root)
    sys.exit(3)

ratcheted = walk(scripts_dir)
sites, analysed, unparsable = census(ratcheted)
if not analysed:
    sys.stderr.write("census parsed ZERO python files under %s\n" % scripts_dir)
    sys.exit(3)

# ── PLANTED CONTROL, run through THIS classifier (§11.4.273 / §11.4.201(7)(b)) ──
# The needle must share the certified query's LOAD-BEARING FEATURES, so this
# feeds a known-unguarded and a known-guarded `open()` through the very same
# Census/classify code path the real census uses. A probe that re-implemented the
# match (the first draft did) proves nothing: it stayed green while the real
# classifier was hollowed out — caught by this gate's own mutation test, case M10.
_PROBE = '''
def _needle_positive(p):
    with open(p, "rb") as fh:
        return fh.read()


def _needle_negative(p):
    try:
        with open(p, "rb") as fh:
            return fh.read()
    except OSError:
        return None
'''
_pc = Census()
_pc.visit(ast.parse(_PROBE))
_pos = [s for s in _pc.sites if s[2] is False]
_neg = [s for s in _pc.sites if s[2] is True]
if not (len(_pos) == 1 and _pos[0][1] == "open" and len(_neg) == 1 and _neg[0][1] == "open"):
    sys.stderr.write(
        "planted control probe did not resolve to exactly one unguarded and one "
        "guarded open() (got pos=%r neg=%r); the classifier is blind and its count "
        "means nothing\n" % (_pos, _neg)
    )
    sys.exit(4)

unguarded = [s for s in sites if not s[3]]
guarded = [s for s in sites if s[3]]

# L3 (not-yet-baselined) trees — printed, never ratcheted.
other_rows = []
for tree in ("tests", "progressive"):
    base = os.path.join(root, tree)
    if not os.path.isdir(base):
        continue
    s2, a2, _ = census(walk(base))
    other_rows.append((tree, len([x for x in s2 if not x[3]]), len(a2)))

dirs = {}
kinds = {}
for _p, _ln, kind, _w in unguarded:
    rel = os.path.relpath(_p, root).replace(os.sep, "/")
    parts = rel.split("/")
    d = parts[1] if len(parts) > 2 else "scripts(top-level)"
    dirs[d] = dirs.get(d, 0) + 1
    kinds[kind] = kinds.get(kind, 0) + 1


def w(name, rows):
    with open(os.path.join(outdir, name), "w", encoding="utf-8") as fh:
        for r in rows:
            fh.write("\t".join(str(x) for x in r) + "\n")


with open(os.path.join(outdir, "total.txt"), "w", encoding="utf-8") as fh:
    fh.write("%d\n" % len(unguarded))
with open(os.path.join(outdir, "guarded.txt"), "w", encoding="utf-8") as fh:
    fh.write("%d\n" % len(guarded))
with open(os.path.join(outdir, "pop.txt"), "w", encoding="utf-8") as fh:
    fh.write("%d\n" % len(analysed))
with open(os.path.join(outdir, "unparsable.txt"), "w", encoding="utf-8") as fh:
    fh.write("%d\n" % len(unparsable))
with open(os.path.join(outdir, "sighted.txt"), "w", encoding="utf-8") as fh:
    for p in analysed:
        fh.write(os.path.relpath(p, root).replace(os.sep, "/") + "\n")
w("dirs.tsv", sorted(dirs.items()))
w("kinds.tsv", sorted(kinds.items()))
w("other.tsv", other_rows)
PY
}

census_py "$root" "$tmp_dir"
census_rc=$?
if [ "$census_rc" -eq 4 ]; then
    echo "${GATE}: BLIND — the planted control probe was NOT detected by the census classifier; the instrument is blind and its count means nothing (a clean tree and a blind census both print zero, §11.4.273 / §11.4.201(7)(b))" >&2
    exit 2
fi
if [ "$census_rc" -ne 0 ]; then
    echo "${GATE}: BLIND — the AST census did not complete (rc=${census_rc}); no count can be trusted from a partial pass (§11.4.201(6))" >&2
    exit 2
fi

# NOTE: dirs.tsv / kinds.tsv are deliberately NOT required to be non-empty — a
# tree with ZERO unguarded calls legitimately produces neither, and treating that
# as BLIND would be a §11.4.201(1) false-positive refusal against the cleanest
# possible tree (caught by this gate's own mutation harness, case M1b).
for f in total.txt guarded.txt pop.txt; do
    [ -s "${tmp_dir}/${f}" ] || { echo "${GATE}: BLIND — census produced no '${f}'; an empty instrument is the false-null this gate refuses" >&2; exit 2; }
done

total_live=$(tr -d ' \n' < "${tmp_dir}/total.txt")
guarded_live=$(tr -d ' \n' < "${tmp_dir}/guarded.txt")
population=$(tr -d ' \n' < "${tmp_dir}/pop.txt")
unparsable=$(tr -d ' \n' < "${tmp_dir}/unparsable.txt")
for v in "$total_live" "$guarded_live" "$population" "$unparsable"; do
    case "$v" in ''|*[!0-9]*) echo "${GATE}: BLIND — census emitted a non-numeric count" >&2; exit 2 ;; esac
done
[ "$population" -gt 0 ] || { echo "${GATE}: BLIND — census population is zero; an empty population is not a clean one" >&2; exit 2; }

# ── Control needles (§11.4.273 / §11.4.201(7)(b)) ──────────────────────────
# C1: the enumeration must have reached a known file.
needle_state="absent"
if [ -f "${root}/${needle_rel}" ] && grep -Fxq "$needle_rel" "${tmp_dir}/sighted.txt"; then
    needle_state="present"
fi

# C2 (DECISIVE, planted positive + planted negative) runs INSIDE the census engine
# above, through the real classifier, and BLINDs the gate when it fails. It is not
# repeated here: a second, separately-written check would be a parallel
# implementation that could pass while the census was hollowed out.

# ── Baseline emission (seeding / regeneration) ─────────────────────────────
measured_on="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
py_ver="$(python3 --version 2>&1 | head -1)"

emit_baseline() {
    echo "# unchecked_throwing_call_ratchet.tsv — unchecked-throwing-call debt ratchet (MONOTONE-DECREASING)."
    echo "#"
    echo "# Schema (parsed by scripts/gates/cm_unchecked_throwing_call_ratchet.sh):"
    echo "#   <class>	<max-count>"
    echo "# Class rows:"
    echo "#   TOTAL        ceiling on unguarded file/OS calls in scripts/**/*.py"
    echo "#   dir:<name>   ceiling on the unguarded calls in one scripts/ subdirectory"
    echo "#   kind:<call>  ceiling on one call kind (open, os_makedirs, ...)"
    echo "# TOTAL = sum(dir: rows) (the gate FAILs a baseline where they disagree:"
    echo "# per-directory ceilings that did not constrain the total would be decoration)."
    echo "# Comment and blank lines are inert."
    echo "#"
    echo "# Provenance (§11.4.6 — every number below is MEASURED, none is hand-picked):"
    echo "#   census command : bash scripts/gates/cm_unchecked_throwing_call_ratchet.sh --census-only --quiet"
    echo "#   regenerated by : bash scripts/gates/cm_unchecked_throwing_call_ratchet.sh --print-baseline --quiet"
    echo "#   measured       : ${measured_on}"
    echo "#   python         : ${py_ver}"
    echo "#   population     : ${population} analysed .py files under scripts/ (guarded ${guarded_live}, unparsable ${unparsable})"
    echo "#"
    echo "# Day-one GREEN by construction (§11.4.135 / §11.4.224(E) brownfield adoption):"
    echo "# every ceiling is the count this gate printed on the day it landed, so the ratchet"
    echo "# blocks GROWTH from the outset and every future payment lowers it. Raising a value"
    echo "# requires an explicit, reviewable commit stating why the backlog legitimately grew."
    echo "#"
    echo "# NOT BASELINED by this gate (printed every run, §11.4.118 honest gap):"
    while IFS=$'\t' read -r t n _c; do
        [ -n "$t" ] && echo "#   ${t}/ — ${n} unguarded calls (fence class L3, tracked work to baseline)"
    done < "${tmp_dir}/other.tsv"
    echo "#"
    echo "# Consumer data (§11.4.35): this repository's own measured inventory."
    echo ""
    echo "TOTAL	${total_live}"
    while IFS=$'\t' read -r d n; do [ -n "$d" ] && echo "dir:${d}	${n}"; done < "${tmp_dir}/dirs.tsv"
    while IFS=$'\t' read -r k n; do [ -n "$k" ] && echo "kind:${k}	${n}"; done < "${tmp_dir}/kinds.tsv"
}

if [ "$mode" = "print-baseline" ]; then
    echo "# GENERATED by ${GATE} --print-baseline — review before committing." >&2
    emit_baseline
    exit 0
fi

# ── Census report (always printed: the reader must SEE the trend) ──────────
echo "${GATE}: census root=${root} needle=${needle_state} python='${py_ver}'"
echo "${GATE}: population=${population} analysed .py files under scripts/ | unguarded=${total_live} guarded=${guarded_live}"
echo "${GATE}:   fence applied — L1 captured-evidence (docs/qa) excluded; L2 vendored (submodules/) excluded; L3 not-yet-baselined:"
while IFS=$'\t' read -r t n c; do
    [ -n "$t" ] && printf '%s:     L3 %-12s %6s unguarded calls in %s analysed files (NOT ratcheted)\n' "$GATE" "${t}/" "$n" "$c"
done < "${tmp_dir}/other.tsv"
[ "$unparsable" -eq 0 ] || echo "${GATE}:   NOTE ${unparsable} file(s) were unparsable and contributed no sites (listed under --census-only verbosity is not needed: a syntax error means the file is not running at all)"
if [ -z "$quiet" ] && [ "$total_live" -gt 0 ]; then
    echo "${GATE}: per-directory unguarded calls (sequence the work by this, biggest first):"
    sort -rn -k2,2 "${tmp_dir}/dirs.tsv" | head -15 | while IFS=$'\t' read -r d n; do
        printf '%s:     dir:%-24s %6d\n' "$GATE" "$d" "$n"
    done
    echo "${GATE}: worst call kinds:"
    sort -rn -k2,2 "${tmp_dir}/kinds.tsv" | head -10 | while IFS=$'\t' read -r k n; do
        printf '%s:     kind:%-20s %6d\n' "$GATE" "$k" "$n"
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
while IFS=$'\t' read -r k n; do
    [ -n "$k" ] || continue
    check_row "kind:${k}" "$n" "${ceiling[kind:${k}]:-0}"
done < "${tmp_dir}/kinds.tsv"

if [ "$fail" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fail} class(es) exceed their recorded ceiling (§${ANCHOR}); pay the debt down or record why it legitimately grew" >&2
    exit 1
fi
echo "${GATE}: PASS — TOTAL ${total_live} <= ceiling ${total_ceiling} (${population} files; every dir: and kind: row within its ceiling)"
exit 0
