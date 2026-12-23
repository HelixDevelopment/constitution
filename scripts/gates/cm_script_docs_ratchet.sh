#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_script_docs_ratchet.sh — CM-SCRIPT-DOCS-RATCHET gate
# (§11.4.18 documentation debt is MEASURED and MONOTONE-DECREASING: the count
# of `scripts/**` tools that lack either their in-source documentation block
# or their `docs/scripts/<name>.md` companion guide may only stay level or go
# DOWN against a checked-in baseline — never silently grow.)
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.18 requires EVERY Bash / shell / POSIX-sh script (and, by the same
# discipline, its Python siblings) under `scripts/` to carry BOTH an in-source
# documentation block AND an external user guide at `docs/scripts/<name>.md`,
# both kept in sync. The repository has never measured that debt, so it was
# free to grow: a script could land with no guide and nothing anywhere would
# notice. An unmeasured §11.4.18 debt is the exact shape §11.4.227(A) and
# §11.4.261(C) already answer for gate debt and finding debt — a checked-in
# ceiling plus a monotone-decreasing ratchet, day one GREEN by construction
# against a CAPTURED baseline, the disease unable to spread.
#
# This gate is the §11.4.18 member of that family (§11.4.227: extend the house
# pattern, never invent a third shape). It is a CENSUS + RATCHET, not a
# demand that the whole backlog be written today: it enumerates the tree,
# decides per script whether it is fully documented, tallies the shortfall
# globally and per directory, and compares that against the baseline. Debt may
# be PAID (count falls — always fine) or HELD (count unchanged — fine); it may
# not be INCREASED (count rises — FAIL) and it may not be HIDDEN (a census that
# cannot run is BLIND, never a clean zero — §11.4.201(6)).
#
# ── What counts as "documented" (the two floors, calibrated) ─────────────────
# IN-SOURCE BLOCK FLOOR — the script's LEADING header documentation block
# carries at least MIN_HEADER_LINES (5) NON-BLANK content lines, where the
# block is: an optional shebang, then either a Python module docstring or a run
# of `#` comment lines, blank lines inside the block tolerated. The measure is
# deliberately CONTENT-AGNOSTIC about which §11.4.18 field names appear: the
# mandated field set (Purpose / Usage / Inputs / Outputs / Side-effects /
# Dependencies / Cross-references) is honoured in several real house styles —
# `# ── Purpose ──` dash-banners, `# Purpose` hash headings, and plain
# `Purpose   ...` columns inside a Python docstring all exist in this tree and
# all document their tool honestly. A marker-name test would have scored 19
# already-documented scripts (hooks and `scripts/codegraph/runner_patches/*.py`)
# as undocumented — a §11.4.201(1) false-positive refusal — while a prose
# QUALITY test is not mechanically decidable at all (§11.4.6). A 5-line header
# floor passes every script that already carries a real guide (calibration:
# measured 2026-12-04, the only guided script below the floor was a test
# fixture, which the exclusion fence below removes from scope anyway) and
# rejects a bare script with no header.
#
# GUIDE FLOOR — `docs/scripts/<basename-without-extension>.md` exists as a
# regular file, carries at least MIN_GUIDE_LINES (15) non-blank lines, and
# contains at least one `# ` H1 heading. This is the anti-bluff floor: 1283
# empty stub files would otherwise "pay" the debt in one commit, which is
# precisely the bluff §11.4 forbids and would make the ratchet reward the wrong
# thing. Calibration: every one of the 72 guides present on 2026-12-04 clears
# both conditions, so the floor refuses no real guide.
#
# `docs/scripts/README.md` is the directory INDEX, not a script guide, and is
# excluded from the guide set by name (otherwise a script literally named
# `README` would appear documented by the index).
#
# ── Exclusion fence (closed set, §11.4.224(E)) ──────────────────────────────
# A file under `scripts/` is OUT of scope only under one of these five
# justified classes. Every exclusion is named in no other place, and adding a
# sixth class requires editing this comment in a reviewable commit — the same
# fence discipline §11.4.224(E) applies to a coverage corpus:
#   E1 non-shipping-fixtures-and-golden-assets — any path with a `fixtures`,
#      `fixture`, `testdata` or `golden` segment. These are synthetic inputs
#      and decoy payloads the real gates consume (§11.4.289 fixture-INPUT
#      class): nobody runs them, they ship to no operator, and documenting them
#      would add nothing a reader could use.
#   E2 generated-code — a file whose first five lines carry a generated-file
#      banner (`Code generated ... DO NOT EDIT`, `@generated`,
#      `THIS FILE IS GENERATED`). Its documentation belongs to its generator
#      (§11.4.77), never to the emitted file. MEASURED at 0 in this tree on
#      2026-12-04 — the class is declared because the fence must be complete,
#      not because it currently hides anything.
#   E3 vendored-third-party — any path under a `third_party/` segment. Third-
#      party code is not ours to document (§11.4.28). MEASURED at 0 here.
#   E4 symlink-shim — a symbolic link. `find -type f` never yields one, so a
#      one-line forwarding shim (for example `scripts/release.sh` ->
#      `scripts/release/release_all.sh`) is judged by the real script it points
#      at, which stays in scope. MEASURED at 2 here.
#   E5 disposable-test-residue — a path whose BASENAME begins with `.`. A
#      mutation test snapshots the script under test to a pid-suffixed temp copy
#      (for example `scripts/fastcycle/tests/.con097_mut_$$.sh`) and removes it
#      from a `trap ... EXIT`; a SIGKILLed or timed-out run cannot run that trap,
#      so the copy survives as debris. Such a file is never an authored project
#      script — it is a runtime artefact of a tool, the §11.4.30 "build
#      derivative" class — and counting it charged the ratchet for a test run
#      that was killed rather than for documentation debt, which is exactly the
#      §11.4.201(1) false-positive REFUSAL that blocks an unrelated build.
#      CALIBRATION (measured 2026-12-06): zero dot-prefixed `.sh`/`.py`/`.bash`/
#      `.zsh` basenames are TRACKED under `scripts/` in this tree
#      (`git ls-files scripts/ | grep -cE '/\.[^/]+\.(sh|py|bash|zsh)$'` = 0),
#      so this class excludes nothing an author ever wrote: hidden files under
#      `scripts/` are, by house convention, never project scripts. A NEW script
#      an author adds is not dot-prefixed and stays fully in scope, so the
#      pre-commit value of the census (catch an undocumented script the moment
#      it lands) is preserved.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_script_docs_ratchet.sh [--root <dir>] [--baseline <path>]
#                             [--needle <relpath>] [--min-header-lines <n>]
#                             [--min-guide-lines <n>]
#                             [--census-only] [--list-missing] [--print-baseline]
#                             [--quiet]
#     --root <dir>              project root holding `scripts/` and
#                               `docs/scripts/` (default: two levels above this
#                               script, i.e. this constitution checkout; the
#                               paired §1.1 mutation test points it at a
#                               disposable scratch tree through this flag).
#     --baseline <path>         ratchet-baseline TSV, relative to --root unless
#                               absolute (default:
#                               docs/findings/script_docs_ratchet.tsv).
#     --needle <relpath>        CONTROL NEEDLE (§11.4.273, §11.4.201(7)(b)): a
#                               path that MUST appear in the enumeration. When
#                               it exists under --root but the census did not
#                               see it, the instrument is BLIND, not clean.
#                               Default: this gate's own path under the root.
#     --min-header-lines <n>    in-source block floor (default 5).
#     --min-guide-lines <n>     guide floor (default 15).
#     --census-only             print the census and exit 0 WITHOUT a verdict.
#                               Informational only; a caller that treats this
#                               as a PASS has misread it (§11.4.1).
#     --list-missing            print the IDENTITY of every not-fully-documented
#                               script — `<project-relative path><TAB><kind>`,
#                               kind in `missing_insource|missing_guide|missing_both`
#                               — sorted by path, and exit 0 WITHOUT a verdict.
#                               The census reports COUNTS; a count cannot be
#                               acted on, so without this every operator who
#                               wanted to pay the debt had to rebuild the
#                               enumeration by hand — and a hand-rolled scan
#                               diverges from this one on exactly the shapes
#                               that matter (scripts one directory deeper, the
#                               `.py` population, the E1–E5 fence), silently
#                               missing files (§11.4.274: mechanical work
#                               belongs in the tool, never re-derived by hand;
#                               §11.4.273: an unauditable census is not
#                               evidence). Informational only — never a PASS.
#     --print-baseline          emit a baseline TSV for the CURRENT census on
#                               stdout. Used once to seed the checked-in file
#                               and to regenerate it after genuine debt is paid.
#                               Raising a value this way is a deliberate,
#                               reviewable act — the sibling ratchets' rule.
#     --quiet                   suppress the per-directory table.
#
# ── Inputs (relative to --root) ─────────────────────────────────────────────
#   scripts/**                                  the census population.
#   docs/scripts/*.md                           the guide set.
#   docs/findings/script_docs_ratchet.tsv       the checked-in baseline
#                                               (`<class>\t<max-count>`,
#                                               `#`-comments and blank lines
#                                               inert; see the file's own
#                                               provenance header).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   A census summary (population size, excluded counts per class, missing
#   counts for `missing_insource` / `missing_guide` / `missing_both`, and the
#   `TOTAL` not-fully-documented count); a per-directory `dir:<name>` table of
#   the SAME TOTAL metric so the backlog can be sequenced deliberately rather
#   than alphabetically; one OK/FAIL line per ratcheted row; and a final
#   PASS/FAIL banner naming current vs baseline.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None on the tree — read-only. Two `mktemp` scratch files, removed on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash (4.3+ for `declare -A`), `find`, `awk`, `sort`. No shared lib, no git.
#   Parses clean under `bash -n`.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.18 (this gate's mandate), §11.4.227(A) (the named-gate ledger ratchet
#   whose shape this copies — `cm_gate_ledger_ratchet.sh` +
#   `scripts/gates/gate_ledger_baseline.txt`), §11.4.261(C) (the zero-findings
#   per-class + TOTAL ratchet — `cm_zero_findings_monotone_ratchet.sh` +
#   `docs/findings/zero_findings_ratchet.tsv`), §11.4.224(E) (the exclusion
#   fence), §11.4.201(6)/(7)(b) (a failed census is BLIND, never zero; the
#   census carries a control needle), §11.4.6 (no-guessing: the baseline is a
#   MEASURED number), §1.1 (paired mutation test
#   `cm_script_docs_ratchet_mutation_test.sh`), `docs/scripts/
#   cm_script_docs_ratchet.md` (this gate's own guide).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — ratchet holds: every class's live count is <= its baseline ceiling and
#       no live directory is missing from the baseline (implicit ceiling 0).
#   1 — the §11.4.18 debt GREW: at least one class or directory exceeds its
#       ceiling, or the baseline file itself is missing (a missing baseline is
#       a hard FAIL — "we forgot to record the ceiling" is not compliance).
#   2 — BLIND or config error: the root/`scripts/` tree is unreadable, the tree
#       yielded ZERO in-scope scripts (an instrument that cannot see must never
#       read as a clean tree, §11.4.201(6)), the control needle is missing from
#       the enumeration, a path cannot be represented (tab/newline in a name),
#       or the baseline file is unparseable (non-numeric or duplicate key).
#       Never 0.
#  64 — usage error.
#
# Classification: universal (§11.4.17) — the census + ratchet mechanism is
# project-agnostic; the POPULATION (`scripts/`), the guide directory
# (`docs/scripts/`), the exclusion fence and the baseline numbers are this
# repository's own consumer data (§11.4.35).

set -u

GATE="CM-SCRIPT-DOCS-RATCHET"
ANCHOR="11.4.18"

MIN_HEADER_LINES=5
MIN_GUIDE_LINES=15

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
root="$(cd "${here}/../.." && pwd)"
baseline_rel="docs/findings/script_docs_ratchet.tsv"
needle_rel="scripts/gates/cm_script_docs_ratchet.sh"
mode="check"      # check | census | list-missing | print-baseline
quiet=""

usage() {
    # Print the leading header comment block only, however long it grows: from
    # line 2 up to the `set -u` line that opens the code, minus that last line.
    sed -n '2,/^set -u$/p' "${BASH_SOURCE[0]:-$0}" | sed '$d' | sed 's/^# \{0,1\}//'
    exit 0
}

while [ $# -gt 0 ]; do
    case "$1" in
        --root)             root="${2:-}"; shift 2 || { echo "${GATE}: usage — --root needs a value" >&2; exit 64; } ;;
        --baseline)         baseline_rel="${2:-}"; shift 2 || { echo "${GATE}: usage — --baseline needs a value" >&2; exit 64; } ;;
        --needle)           needle_rel="${2:-}"; shift 2 || { echo "${GATE}: usage — --needle needs a value" >&2; exit 64; } ;;
        --min-header-lines) MIN_HEADER_LINES="${2:-}"; shift 2 || { echo "${GATE}: usage — --min-header-lines needs a value" >&2; exit 64; } ;;
        --min-guide-lines)  MIN_GUIDE_LINES="${2:-}"; shift 2 || { echo "${GATE}: usage — --min-guide-lines needs a value" >&2; exit 64; } ;;
        --census-only)      mode="census"; shift ;;
        --list-missing)     mode="list-missing"; shift ;;
        --print-baseline)   mode="print-baseline"; shift ;;
        --quiet)            quiet="1"; shift ;;
        -h|--help)          usage ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done

for _n in "$MIN_HEADER_LINES" "$MIN_GUIDE_LINES"; do
    case "$_n" in ''|*[!0-9]*) echo "${GATE}: BLIND — floor '${_n}' is not a non-negative integer" >&2; exit 2 ;; esac
done

[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"

scripts_dir="${root}/scripts"
docs_scripts_dir="${root}/docs/scripts"

[ -d "$scripts_dir" ] || { echo "${GATE}: BLIND — no 'scripts/' tree under ${root}; the census population does not exist, which is not the same as a documented tree" >&2; exit 2; }

case "$baseline_rel" in
    /*) baseline="$baseline_rel" ;;
    *)  baseline="${root}/${baseline_rel}" ;;
esac

tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/script_docs_ratchet.XXXXXX")" || { echo "${GATE}: BLIND — cannot create scratch dir" >&2; exit 2; }
trap 'rm -rf "$tmp_dir"' EXIT

census_tsv="${tmp_dir}/census.tsv"
awk_prog="${tmp_dir}/header_block.awk"

# ── The header-block instrument (one awk pass over the whole population) ─────
# Emits `<path>\t<non-blank header doc lines>\t<generated-banner flag>`.
# Deliberately ONE process for the entire tree: a per-file subprocess fork per
# script (2 x 1353) is the shell-instrument footgun of running the measurement
# itself into the ground (§11.4.273), and this gate runs on every pre-build.
cat > "$awk_prog" <<'AWK_EOF'
function flush() { if (cur != "") printf "%s\t%d\t%d\n", cur, n, gen }
FNR == 1 {
    flush()
    cur = FILENAME; n = 0; seen = 0; done = 0; mode = ""; q = ""; gen = 0; sc = 0
    if ($0 ~ /^#!/) next
}
FNR <= 5 && ($0 ~ /Code generated .* DO NOT EDIT/ || $0 ~ /@generated/ || $0 ~ /THIS FILE IS GENERATED/) { gen = 1 }
done { next }
{
    line = $0
    gsub(/^[ \t]+/, "", line); gsub(/[ \t]+$/, "", line)
    if (!seen) {
        if (line == "") next
        # A Python module docstring may carry a string PREFIX: `r"""` (raw, used
        # for regex-heavy prose such as scripts/constitution_ext/ext_yaml.py),
        # `u"""`, `b"""`, `rb"""`, `'''` variants and their upper-case forms. The
        # prefix is not documentation-invisible: strip up to two prefix letters
        # before the triple-quote test, otherwise a fully documented module reads
        # as having NO header block at all — the §11.4.201(1) false-positive
        # refusal this gate must never produce (measured 2026-12-06: exactly one
        # such file in the tree, and it is documented in nine lines).
        pl = line
        sub(/^[rRuUbB][rRuUbB]?/, "", pl)
        if (pl ~ /^"""/ || pl ~ /^'''/) {
            mode = "py"; q = substr(pl, 1, 3); seen = 1
            if (pl ~ /^""".*"""$/ || pl ~ /^'''.*'''$/) { done = 1; next }
            if (pl != q) n++
            next
        }
        if (line ~ /^#/) { mode = "sh"; seen = 1; n++; next }
        # CON-653 git-env scrub: the generated one-line `for _ge_v in GIT_DIR ...; done` guard sits between the
        # shebang and the header block of ~235 scripts; it is code, not documentation, but it must not end the
        # header search (measured: without this skip 203 documented scripts read as having no header block).
        if (!sc && line ~ /^for _ge_v in GIT_DIR /) { sc = 1; next }
        done = 1; next
    }
    if (mode == "py") { if (index(line, q) > 0) { done = 1; next } if (line != "") n++; next }
    if (line == "") next
    if (line ~ /^#/) { n++; next }
    done = 1
}
END { flush() }
AWK_EOF

# ── Enumerate the population, excluding the declared fence (E1–E3 and E5 at
# find time; E4 is structural — `-type f` never yields a symlink) ────────────
find "$scripts_dir" -type f \
    \( -name '*.sh' -o -name '*.py' -o -name '*.bash' -o -name '*.zsh' \) \
    -not -path '*/fixtures/*' -not -path '*/fixture/*' \
    -not -path '*/testdata/*' -not -path '*/golden/*' \
    -not -path '*/third_party/*' \
    -not -name '.*' \
    -print0 > "${tmp_dir}/population.nul"
find_rc=$?
if [ "$find_rc" -ne 0 ]; then
    echo "${GATE}: BLIND — enumerating ${scripts_dir} failed (find rc=${find_rc}); an unreadable tree is not a documented tree" >&2
    exit 2
fi

# A path holding a tab or a newline cannot be carried through this TSV pipe;
# refuse loudly rather than silently mis-pair a row with a name (§11.4.6).
if tr '\0' '\n' < "${tmp_dir}/population.nul" | grep -qE $'\t|^\r$'; then
    echo "${GATE}: BLIND — a script path under ${scripts_dir} contains a tab or CR, which this census cannot represent; refusing a silently mis-parsed count" >&2
    exit 2
fi

# Count the exclusions that `find` applied structurally, so the fence is
# REPORTED rather than merely applied (§11.4.224(E): enumerated, never silent).
excl_fixtures=0; excl_third_party=0; excl_symlink=0; excl_dotfile=0
while IFS= read -r -d '' p; do
    excl_fixtures=$((excl_fixtures + 1))
done < <(find "$scripts_dir" -type f \( -name '*.sh' -o -name '*.py' -o -name '*.bash' -o -name '*.zsh' \) \
            \( -path '*/fixtures/*' -o -path '*/fixture/*' -o -path '*/testdata/*' -o -path '*/golden/*' \) -print0 2>/dev/null)
while IFS= read -r -d '' p; do
    excl_third_party=$((excl_third_party + 1))
done < <(find "$scripts_dir" -type f \( -name '*.sh' -o -name '*.py' -o -name '*.bash' -o -name '*.zsh' \) \
            -path '*/third_party/*' -print0 2>/dev/null)
while IFS= read -r -d '' p; do
    excl_symlink=$((excl_symlink + 1))
done < <(find "$scripts_dir" -type l -print0 2>/dev/null)
while IFS= read -r -d '' p; do
    excl_dotfile=$((excl_dotfile + 1))
done < <(find "$scripts_dir" -type f \( -name '*.sh' -o -name '*.py' -o -name '*.bash' -o -name '*.zsh' \) \
            -name '.*' -print0 2>/dev/null)

xargs -0 -r awk -f "$awk_prog" < "${tmp_dir}/population.nul" > "$census_tsv"
awk_rc=$?
if [ "$awk_rc" -ne 0 ]; then
    echo "${GATE}: BLIND — the header-block instrument failed (awk rc=${awk_rc}); no count can be trusted from a partial pass" >&2
    exit 2
fi

population=$(wc -l < "$census_tsv" | tr -d ' ')

# ── JOIN the instrument's counts back onto the ENUMERATION ──────────────────
# An awk pass emits NO record at all for a ZERO-BYTE file (awk never enters its
# body, so its name is never set). Measured 2026-12-04: exactly one such file
# exists in this tree (`scripts/anchors/__init__.py`, 0 bytes), and the raw pass
# therefore reported 1224 in-scope scripts where `find` enumerated 1225 — an
# instrument that silently DROPS a file is precisely the §11.4.201(6)
# false-null this gate exists to refuse. So the census is rebuilt from the
# AUTHORITATIVE enumeration: every enumerated path gets a row, and a path the
# instrument was silent about is recorded with 0 header-doc lines (a file with
# no bytes has no header block, by definition) and counted as
# `instrument-silent` in the exclusions line, so the drop is VISIBLE rather
# than silently patched away.
join_census() {
    declare -A _n=() _g=()
    local p n g
    while IFS=$'\t' read -r p n g; do
        [ -n "$p" ] || continue
        _n["$p"]="$n"; _g["$p"]="$g"
    done < "$census_tsv"
    : > "${tmp_dir}/census.full"
    while IFS= read -r -d '' p; do
        if [ -n "${_n[$p]+set}" ]; then
            printf '%s\t%s\t%s\n' "$p" "${_n[$p]}" "${_g[$p]}" >> "${tmp_dir}/census.full"
        else
            printf '%s\t0\t0\n' "$p" >> "${tmp_dir}/census.full"
        fi
    done < "${tmp_dir}/population.nul"
}
join_census
mv "${tmp_dir}/census.full" "$census_tsv"

joined=$(wc -l < "$census_tsv" | tr -d ' ')
enumerated=$(tr -cd '\0' < "${tmp_dir}/population.nul" | wc -c | tr -d ' ')
if [ "$joined" -ne "$enumerated" ]; then
    echo "${GATE}: BLIND — the census holds ${joined} rows for ${enumerated} enumerated scripts; a census that loses files cannot measure the debt (§11.4.201(6))" >&2
    exit 2
fi
instrument_silent=$((joined - population))
population="$joined"

if [ "${population:-0}" -eq 0 ]; then
    echo "${GATE}: BLIND — the census enumerated ZERO in-scope scripts under ${scripts_dir} while the directory exists; a blind instrument must never read as a fully-documented (or fully-undocumented) tree (§11.4.201(6))" >&2
    exit 2
fi

# ── Control needle (§11.4.273 / §11.4.201(7)(b)): the enumeration must be able
# to see a file KNOWN to be present. A zero that no needle has certified is not
# evidence of anything. Default needle is this gate itself, which is always a
# member of the population on a real run. ────────────────────────────────────
if [ -n "$needle_rel" ] && [ -f "${root}/${needle_rel}" ]; then
    if ! cut -f1 "$census_tsv" | grep -Fxq "${root}/${needle_rel}"; then
        echo "${GATE}: BLIND — control needle '${needle_rel}' exists under ${root} but the census did not enumerate it; the instrument is blind, so its numbers mean nothing" >&2
        exit 2
    fi
    needle_state="present:${needle_rel}"
else
    needle_state="absent-under-root(no-needle)"
fi

# ── Derive the E2 generated-code exclusions from the same pass ──────────────
excl_generated=$(awk -F'\t' '$3==1' "$census_tsv" | wc -l | tr -d ' ')
if [ "$excl_generated" -gt 0 ]; then
    population=$((population - excl_generated))
fi

# ── The guide set: validate each candidate guide ONCE (72 files), then the
# per-script test is a hash lookup rather than another few thousand forks ────
declare -A guide_ok=()
guide_total=0
if [ -d "$docs_scripts_dir" ]; then
    while IFS= read -r -d '' g; do
        base="$(basename "$g")"
        [ "$base" = "README.md" ] && continue          # the index, not a guide
        guide_total=$((guide_total + 1))
        nb=$(awk 'NF{n++} END{print n+0}' "$g" 2>/dev/null)
        [ -n "$nb" ] || nb=0
        if [ "$nb" -ge "$MIN_GUIDE_LINES" ] && grep -q '^# ' "$g" 2>/dev/null; then
            guide_ok["${base%.md}"]=1
        fi
    done < <(find "$docs_scripts_dir" -maxdepth 1 -type f -name '*.md' -print0 | sort -z)
fi

# ── Census per script ───────────────────────────────────────────────────────
missing_insource=0
missing_guide=0
missing_both=0
fully=0
missing_rows=()
declare -A dir_missing=()
declare -A dir_pop=()
while IFS=$'\t' read -r path header_lines gen_flag; do
    [ -n "$path" ] || continue
    # E2 generated-code: its documentation belongs to its generator (§11.4.77).
    [ "$gen_flag" = "1" ] && continue
    rel="${path#"${root}/"}"
    name="$(basename "$path")"; name="${name%.*}"
    # A script directly under scripts/ has no subdirectory of its own; it is
    # filed under the literal `top-level` pseudo-directory so the per-directory
    # ceilings still cover it (no file is ever outside the ratchet).
    rest="${rel#scripts/}"
    case "$rest" in
        */*) dir="${rest%%/*}" ;;
        *)   dir="top-level" ;;
    esac
    ins=1
    [ "$header_lines" -ge "$MIN_HEADER_LINES" ] || ins=0
    gd=0
    [ -n "${guide_ok[$name]:-}" ] && gd=1
    dir_pop["$dir"]=$(( ${dir_pop["$dir"]:-0} + 1 ))
    if [ "$ins" -eq 1 ] && [ "$gd" -eq 1 ]; then
        fully=$((fully + 1))
        continue
    fi
    [ "$ins" -eq 1 ] || missing_insource=$((missing_insource + 1))
    [ "$gd" -eq 1 ]  || missing_guide=$((missing_guide + 1))
    [ "$ins" -eq 1 ] || [ "$gd" -eq 1 ] || missing_both=$((missing_both + 1))
    dir_missing["$dir"]=$(( ${dir_missing["$dir"]:-0} + 1 ))
    # Identity, not just the count — see the `--list-missing` usage note.
    if [ "$ins" -eq 0 ] && [ "$gd" -eq 0 ]; then kind="missing_both"
    elif [ "$ins" -eq 0 ]; then kind="missing_insource"
    else kind="missing_guide"; fi
    missing_rows+=("${rel}"$'\t'"${kind}")
done < "$census_tsv"

total_missing=$(( missing_insource + missing_guide - missing_both ))
# One decimal place, integer arithmetic only (no bc/awk dependency for a number
# that is printed, never compared).
if [ "$population" -gt 0 ]; then
    pct_of_population=$(( (total_missing * 1000 + population / 2) / population ))
    pct_of_population="$(( pct_of_population / 10 )).$(( pct_of_population % 10 ))%"
else
    pct_of_population="n/a"
fi

# ── Baseline emission (seeding / regeneration) ──────────────────────────────
measured_on="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
pop_extra="excluded: fixtures/golden ${excl_fixtures}, third_party ${excl_third_party}, generated ${excl_generated}, symlink-shim ${excl_symlink}, dot-prefixed-residue ${excl_dotfile}; instrument-silent(zero-byte) ${instrument_silent}"

emit_baseline() {
    echo "# script_docs_ratchet.tsv — §11.4.18 script-documentation debt ratchet (MONOTONE-DECREASING)."
    echo "#"
    echo "# Schema (parsed by scripts/gates/cm_script_docs_ratchet.sh):"
    echo "#   <class>	<max-count>"
    echo "# Class rows:"
    echo "#   TOTAL            ceiling on the SUM metric below"
    echo "#   missing_insource ceiling on scripts with no in-source header block (>= ${MIN_HEADER_LINES} non-blank lines)"
    echo "#   missing_guide    ceiling on scripts with no valid docs/scripts/<name>.md (>= ${MIN_GUIDE_LINES} non-blank lines + an H1)"
    echo "#   missing_both     ceiling on scripts missing BOTH (a subset of each of the two above)"
    echo "#   dir:<name>       ceiling on TOTAL, restricted to one top-level directory under scripts/"
    echo "# TOTAL = |missing_insource ∪ missing_guide| = missing_insource + missing_guide - missing_both."
    echo "# The dir: rows MUST sum to TOTAL (the gate FAILs a baseline where they do not):"
    echo "# per-directory ceilings that did not constrain the total would be decoration."
    echo "# Comment and blank lines are inert."
    echo "#"
    echo "# Provenance (§11.4.6 — every number below is MEASURED, none is hand-picked):"
    echo "#   census command : bash scripts/gates/cm_script_docs_ratchet.sh --census-only --quiet"
    echo "#   regenerated by : bash scripts/gates/cm_script_docs_ratchet.sh --print-baseline --quiet"
    echo "#   measured       : ${measured_on}"
    echo "#   population     : ${population} in-scope scripts (${pop_extra})"
    echo "#   guide set      : ${guide_total} docs/scripts/*.md files on disk (README.md excluded as the index)"
    echo "#"
    echo "# Day-one GREEN by construction (§11.4.135 / §11.4.224(E) brownfield adoption):"
    echo "# every ceiling below is the count this gate printed on the day it landed, so the"
    echo "# ratchet blocks GROWTH from the outset and every future payment of the debt lowers"
    echo "# it. Raising any value requires an explicit, reviewable commit that states why the"
    echo "# §11.4.18 backlog legitimately grew; lowering it (debt paid) is the intended direction."
    echo "#"
    echo "# Consumer data (§11.4.35): this repository's own measured inventory. A consuming"
    echo "# project regenerates the file from ITS OWN census — it is never copied from here."
    echo ""
    echo "TOTAL	${total_missing}"
    echo "missing_insource	${missing_insource}"
    echo "missing_guide	${missing_guide}"
    echo "missing_both	${missing_both}"
    for d in $(printf '%s\n' "${!dir_missing[@]}" | sort); do
        echo "dir:${d}	${dir_missing[$d]}"
    done
}


if [ "$mode" = "print-baseline" ]; then
    echo "# GENERATED by ${GATE} --print-baseline — review before committing." >&2
    emit_baseline
    exit 0
fi

# ── Census report (always printed: the reader must SEE the trend) ───────────
echo "${GATE}: census root=${root} needle=${needle_state}"
echo "${GATE}: population=${population} scripts | fully-documented=${fully} | NOT fully documented=${total_missing} (${pct_of_population})"
echo "${GATE}:   missing_insource=${missing_insource}  missing_guide=${missing_guide}  missing_both=${missing_both}"
echo "${GATE}:   exclusions applied — E1 fixtures/golden=${excl_fixtures} E2 generated=${excl_generated} E3 third_party=${excl_third_party} E4 symlink-shim=${excl_symlink} E5 dot-prefixed-residue=${excl_dotfile}; instrument-silent(zero-byte)=${instrument_silent}"
echo "${GATE}:   floors — in-source block >= ${MIN_HEADER_LINES} non-blank header lines; guide >= ${MIN_GUIDE_LINES} non-blank lines + an H1 (${guide_total} guide files on disk)"
if [ -z "$quiet" ] && [ "$total_missing" -gt 0 ]; then
    echo "${GATE}: per-directory debt (TOTAL metric — sequence the work by this, biggest first):"
    while IFS=$'\t' read -r cnt d; do
        printf '%s:     dir:%-26s %5d of %5d missing\n' "$GATE" "$d" "$cnt" "${dir_pop[$d]:-0}"
    done < <(for d in "${!dir_missing[@]}"; do printf '%s\t%s\n' "${dir_missing[$d]}" "$d"; done | sort -rn -k1,1)
fi

if [ "$mode" = "list-missing" ]; then
    # The audit trail behind the counts above. Sorted for a stable signature;
    # the row count is asserted against TOTAL so the list and the tally can
    # never drift apart (a list that disagrees with the count it explains is
    # the very ambiguity this mode exists to remove).
    if [ "${#missing_rows[@]}" -gt 0 ]; then
        printf '%s\n' "${missing_rows[@]}" | sort
    fi
    listed=${#missing_rows[@]}
    if [ "$listed" -ne "$total_missing" ]; then
        echo "${GATE}: BLIND — --list-missing produced ${listed} rows for a TOTAL of ${total_missing}; the listing and the census disagree" >&2
        exit 2
    fi
    echo "${GATE}: LIST-MISSING — ${listed} row(s) above (informational; this exit is NOT a PASS, §11.4.1)" >&2
    exit 0
fi

if [ "$mode" = "census" ]; then
    echo "${GATE}: CENSUS-ONLY — no verdict issued (this exit is informational; it is NOT a PASS, §11.4.1)"
    exit 0
fi

# ── Ratchet comparison ──────────────────────────────────────────────────────
if [ ! -f "$baseline" ]; then
    echo "${GATE}: FAIL reason=RATCHET_BASELINE_MISSING baseline='${baseline}' (§11.4.18: 'no ceiling was ever recorded' is the absence of the mechanism, not compliance; seed it with --print-baseline in a reviewable commit)" >&2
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
        case "$key" in
            dir:*) dir_ceiling_sum=$((dir_ceiling_sum + val)) ;;
        esac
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

check_row TOTAL "$total_missing" "$total_ceiling"
check_row missing_insource "$missing_insource" "${ceiling[missing_insource]:-0}"
check_row missing_guide    "$missing_guide"    "${ceiling[missing_guide]:-0}"
check_row missing_both     "$missing_both"     "${ceiling[missing_both]:-0}"

for d in $(printf '%s\n' "${!dir_missing[@]}" | sort); do
    check_row "dir:${d}" "${dir_missing[$d]}" "${ceiling[dir:${d}]:-0}"
done

# A ratcheted directory that no longer holds debt is fine (0 <= ceiling); say so
# rather than leaving the reader to infer it from silence.
for key in $(printf '%s\n' "${!ceiling[@]}" | sort); do
    case "$key" in
        dir:*)
            d="${key#dir:}"
            [ -n "${dir_missing[$d]:-}" ] && continue
            echo "${GATE}: OK   class='${key}' live=0 <= ceiling=${ceiling[$key]} (this directory now holds no §${ANCHOR} debt)"
            ;;
    esac
done

echo "${GATE}: SUMMARY current=${total_missing} baseline=${total_ceiling} delta=$(( total_missing - total_ceiling )) failures=${fail}"

if [ "$fail" -gt 0 ]; then
    echo "${GATE}: FAIL — the §${ANCHOR} documentation debt grew beyond its checked-in ratchet. Either write the guide + in-source block for the new script(s) (the debt goes back DOWN), or raise the ceiling in ${baseline} in an explicit commit that states why — never a silent bump." >&2
    exit 1
fi

if [ "$total_missing" -lt "$total_ceiling" ]; then
    echo "${GATE}: PASS — §${ANCHOR} debt is ${total_missing}, DOWN from the checked-in ceiling ${total_ceiling}. Lower the ceiling in ${baseline} (same commit) so the gain is locked in and cannot be re-spent."
else
    echo "${GATE}: PASS — §${ANCHOR} debt holds at the checked-in ceiling ${total_ceiling} (no growth; no payment this run)"
fi
exit 0
