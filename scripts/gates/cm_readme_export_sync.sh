#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_readme_export_sync.sh — CM-README-EXPORT-SYNC gate (§11.4.59).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# §11.4.59 makes README.md a §11.4.12-class always-sync document: "HTML + PDF
# exports refresh on every update". The anchor's own gate contract is mtime
# parity — `CM-README-EXPORT-SYNC` "enforces mtime parity (README.html +
# README.pdf ≥ README.md)" — and its paired mutation "backdates HTML+PDF → gate
# FAILs". A README whose HTML/PDF are older than the Markdown is a reader being
# handed a superseded export of the project's front page.
#
# The gate asserts, for the declared README:
#   1. README.md exists (else SKIP — the project publishes no README);
#   2. when export is ENABLED for this project (consumer DATA):
#      README.html and README.pdf both exist and are readable;
#   3. each export's mtime is ≥ the Markdown's mtime (not older).
#
# Export being DISABLED is a declared configuration, never a silent pass: with
# `CM_README_EXPORT_SYNC_EXPORTS=disabled` the gate reports SKIP with the reason
# on stdout, so a project that truthfully exports nothing is distinguishable
# from one whose exports went stale. A missing export while export is enabled is
# a FAIL, not a SKIP.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_readme_export_sync.sh [--root <project-root>] [--exports enabled|disabled] [--verbose]
#   env: CM_README_EXPORT_SYNC_ROOT / ..._EXPORTS — TEST SEAMS only, honoured under
#        HELIX_TEST_MODE=1 (§11.4.201(6)-(8)): a root pointing at an empty directory
#        or an ambient `disabled` would answer a real stale-export FAIL as SKIP, so an
#        ambient value is ignored and the defaults below are used. A caller declares
#        them with --root / --exports (the sanctioned channel for that declaration).
#   default root:    the enclosing git work-tree of this script
#   default exports: enabled
#
# ── Inputs ────────────────────────────────────────────────────────────────
#   <root>/README.md, <root>/README.html, <root>/README.pdf  (names are DATA
#   via --root only; the three sibling names are the anchor's own set)
#
# ── Outputs ───────────────────────────────────────────────────────────────
#   stdout: one `OK export=…` / `FAIL export=… reason=…` line per export, a
#           SUMMARY line and a machine-readable `VERDICT: PASS|FAIL|SKIP`.
#   exit:   0 PASS · 1 FAIL · 2 BLIND (unreadable README or unproven mtime
#           instrument) · 3 SKIP (no README, or export declared disabled)
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   none — read-only; one mktemp -d scratch directory for the control needle.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash 4+, git, stat (GNU or BSD).
#
# ── Cross-references ──────────────────────────────────────────────────────
#   Constitution.md §11.4.59 · §11.4.60 · §11.4.44 · §11.4.201 · §11.4.273
#   Paired mutation test: cm_readme_export_sync_mutation_test.sh
#   Guide: docs/scripts/cm_readme_export_sync.md
#
# Classification: universal (§11.4.17). Consumer data: root, export-enabled
# declaration; the mtime-parity rule itself is not configurable. The two env reads
# are guarded test seams (§11.4.201(6)-(8)), declared with --root / --exports.
set -uo pipefail

GATE="CM-README-EXPORT-SYNC"
ANCHOR="11.4.59"
_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set root CM_README_EXPORT_SYNC_ROOT '' value
cm_gate_env_set exports CM_README_EXPORT_SYNC_EXPORTS auto value
verbose=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)    root="${2:-}"; shift 2 ;;
        --exports) exports="${2:-}"; shift 2 ;;
        --verbose) verbose=1; shift ;;
        -h|--help) sed -n '2,55p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown argument '$1'" >&2; exit 2 ;;
    esac
done

case "$exports" in
    auto|enabled|disabled) : ;;
    *) echo "${GATE}: BLIND — --exports must be 'auto', 'enabled' or 'disabled' (got '${exports}')" >&2; exit 2 ;;
esac

[ -n "$root" ] || root="$(git -C "$_here" rev-parse --show-toplevel 2>/dev/null || true)"
if [ -z "$root" ] || [ ! -d "$root" ]; then
    echo "${GATE}: BLIND — no project root (pass --root)" >&2
    exit 2
fi
root="$(cd "$root" && pwd)"

mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || true; }

D="$(mktemp -d)"
trap 'rm -rf "$D"' EXIT

# ---- control needles (§11.4.201(6), §11.4.273) ---------------------------
# (a) the mtime reader must return a number for a file it is known to have
#     written; a reader returning nothing would make every parity comparison
#     vacuously true.
printf 'needle\n' > "$D/needle.a"
n_a="$(mtime "$D/needle.a")"
if ! [ "${n_a:-}" -ge 0 ] 2>/dev/null || [ -z "${n_a:-}" ]; then
    echo "${GATE}: NEEDLE-FAIL — the mtime reader returned '${n_a:-<empty>}' for a file it is known to contain" >&2
    echo "${GATE}: BLIND — refusing a parity verdict from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
# (b) the parity comparison must DISTINGUISH stale from fresh: with a backdated
#     export it must report stale, with a newer export it must not.
sleep 1
printf 'needle newer\n' > "$D/needle.b"
newer="$(mtime "$D/needle.b")"
if ! [ "$newer" -gt "$n_a" ]; then
    echo "${GATE}: NEEDLE-FAIL — the mtime reader cannot distinguish an older from a newer file (a=${n_a} b=${newer}); the parity comparison is blind" >&2
    echo "${GATE}: BLIND — refusing a verdict from an unproven instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
echo "${GATE}: NEEDLE ok — mtime reader returns numbers and distinguishes older (${n_a}) from newer (${newer}) (positive controls)"

readme="$root/README.md"
if [ ! -e "$readme" ]; then
    echo "${GATE}: SKIP — no README at ${readme}: this project publishes no README export set"
    echo "${GATE}: VERDICT: SKIP"
    exit 3
fi
if [ ! -r "$readme" ]; then
    echo "${GATE}: BLIND — the README exists but is unreadable: ${readme}" >&2
    exit 2
fi
# WP-S5 (speed plan): with no explicit declaration the gate asks the ONE shared formats_export switch
# (scripts/formats_export_lib.sh: env DOCS_EXPORT > docs/context/doc_export.policy > config/formats_export.conf, default
# false). A project whose exports are OFF is therefore never failed for stale twins per PR; twins are rendered and
# verified at tag by the release step. An unreadable switch is BLIND, never a silent enable or disable.
_resolve_switch() {
    local lib="${_here}/../formats_export_lib.sh" ans
    [ -r "$lib" ] || { echo "blind"; return 0; }
    # shellcheck source=/dev/null
    . "$lib"
    ans="$(formats_export_resolve "$root")"
    case "$ans" in
        "1 "*) echo enabled ;;
        "0 fail-closed") echo blind ;;
        "0 "*) echo "disabled ${ans#0 }" ;;
        *) echo blind ;;
    esac
}
switch_note=""
if [ "$exports" = "auto" ]; then
    exports_switch_resolved="$(_resolve_switch)"
    case "$exports_switch_resolved" in
        blind) echo "${GATE}: BLIND — the formats_export switch is unreadable (scripts/formats_export_lib.sh or config/formats_export.conf missing): refusing to guess enabled or disabled" >&2; exit 2 ;;
        disabled*) switch_note="${exports_switch_resolved#disabled }"; exports=disabled ;;
        *) exports=enabled ;;
    esac
fi
if [ "$exports" = "disabled" ]; then
    [ -z "$switch_note" ] || echo "${GATE}: SKIP — formats_export switch is OFF (source: ${switch_note}): no exported sibling is owed per PR; twins are rendered and verified at tag (release_all.sh)"
    [ -z "$switch_note" ] || { echo "${GATE}: VERDICT: SKIP"; exit 3; }
    echo "${GATE}: SKIP — export is declared disabled for this project (CM_README_EXPORT_SYNC_EXPORTS=disabled): no exported sibling is owed"
    echo "${GATE}: VERDICT: SKIP"
    exit 3
fi

md_m="$(mtime "$readme")"
if [ -z "$md_m" ]; then
    echo "${GATE}: BLIND — cannot read the mtime of ${readme}" >&2
    exit 2
fi

fails=0
checked=0
for ext in html pdf; do
    checked=$((checked + 1))
    export_file="$root/README.${ext}"
    if [ ! -e "$export_file" ]; then
        fails=$((fails + 1)); echo "${GATE}: FAIL export=${ext} path=README.${ext} reason=ABSENT — export is enabled but the sibling was never produced"; continue
    fi
    if [ ! -r "$export_file" ]; then
        fails=$((fails + 1)); echo "${GATE}: FAIL export=${ext} path=README.${ext} reason=UNREADABLE"; continue
    fi
    ex_m="$(mtime "$export_file")"
    if [ -z "$ex_m" ]; then
        fails=$((fails + 1)); echo "${GATE}: FAIL export=${ext} path=README.${ext} reason=UNREADABLE_MTIME"; continue
    fi
    if [ "$ex_m" -lt "$md_m" ]; then
        fails=$((fails + 1)); echo "${GATE}: FAIL export=${ext} path=README.${ext} reason=STALE mtime=${ex_m} readme_mtime=${md_m} — the export predates the Markdown it claims to render"; continue
    fi
    echo "${GATE}: OK export=${ext} mtime=${ex_m} readme_mtime=${md_m}"
done

[ "$verbose" -eq 0 ] || echo "${GATE}: verbose — root=${root} exports=${exports}"
echo "${GATE}: SUMMARY exports=${checked} fail=${fails}"
if [ "$fails" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fails}/${checked} README export(s) are absent or older than README.md (§${ANCHOR})" >&2
    echo "${GATE}: VERDICT: FAIL"
    exit 1
fi
echo "${GATE}: PASS — README.html and README.pdf are both at least as new as README.md (§${ANCHOR})"
echo "${GATE}: VERDICT: PASS"
exit 0
