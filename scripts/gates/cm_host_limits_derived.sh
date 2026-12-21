#!/usr/bin/env bash
# cm_host_limits_derived.sh — CM-HOST-LIMITS-DERIVED gate (operator mandate 2026-12-09; §12.6, §12.11, §12.12, §11.4.6).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# Hosts that run Constitution-driven projects range from 2 cores / 4 GiB to 128 cores / 1 TiB, so a host-dependent
# limit (memory floor or ceiling, RAM fraction, heap size, -j / worker count, thread or process limit, timeout,
# watchdog budget, sleep, load / PSI threshold, disk floor, scratch budget, retry or batch count) MUST be derived from
# capacity measured at run time (scripts/lib/host_capacity.sh), or sit behind a documented consumer override
# (§11.4.35), or carry a reviewed `host-limit: <derived|override|constant|test-fixture> <reason>` annotation.
# This gate FAILS on any NEW host-dependent literal in first-party tracked source that has none of those. Existing
# literals are listed in the ratchet baseline (config/host_limits/baseline.tsv, a multiset: one row per key with the
# count of identical lines); the gate FAILs on a new literal, on an extra copy, on a stale row (prune it in the same
# change), on a baseline that allows more than the baseline at --base-ref (default: merge-base with the remote trunk tips, see below), and on a
# baselined key whose count is higher than the number of such literal lines the file held at --base-ref (review r7 N7:
# the baseline only grandfathers literals that already existed; a literal a change adds is derived, overridden or
# annotated, never baselined). The pre-existence check runs on the first introduction of the baseline too (no baseline
# at --base-ref: growth is not checkable then, and the output says so).
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_host_limits_derived.sh [--root <dir>] [--baseline <file>] [--base-ref <ref>|--no-base-ref] [--pre-update-ref <ref>]
#   default root: the constitution checkout this script lives in; default baseline: <root>/config/host_limits/baseline.tsv
#   default base ref (review r8 F3): the merge-base of HEAD with the REMOTE trunk tips refs/remotes/<remote>/{main,master}
#   (with several remotes: with all of them, the oldest common ancestor), i.e. the last published state. `merge-base HEAD
#   main` was HEAD itself for work committed on main and compared the tree with itself. With no remote trunk ref the
#   local main/master is used only when no remote trunk ref exists. The pre-pull commit (--pre-update-ref <ref>, an explicit
#   flag passed by the update path; ORIG_HEAD; strict ancestors of HEAD only) widens the base. NO environment variable is read
#   for it: an older base ALLOWS MORE growth (the baseline only ratchets down), so an ambient value could forge a PASS (round 2 F1). No resolvable base is BLIND (exit 2): pass --base-ref
#   <ref> or, deliberately, --no-base-ref. A base that IS the HEAD commit is an empty comparison (BASE-IS-HEAD) and is
#   BLIND, never PASS (review r9 B); a scan FAIL stays FAIL.
#   Every option that takes a value needs a non-empty one; a missing value is a usage error (64), never a hang.
#
# ── Inputs / Outputs ──────────────────────────────────────────────────────
#   tracked files (git ls-files) under scripts/ tests/ progressive/ actions/ plugins/ mcp/ upstreams/ skills/
#   templates/ and top-level scripts; submodules are separate repositories and are not scanned.
#   stdout: NEEDLES line, CORPUS line, NEW-LITERAL / STALE-BASELINE / BASELINE-GREW / NOT-PRE-EXISTING lines, BASE
#   lines (what was and was not checked against --base-ref), BASELINE line, final `VERDICT:` line.
#
# ── Exit codes ────────────────────────────────────────────────────────────
#   0 PASS   no new unjustified host-dependent literal; the PASS line names what was checked and what was not
#   1 FAIL   at least one new literal, extra copy, stale row, grown baseline or baselined key that did not pre-exist at
#            --base-ref (each printed with its path)
#   2 BLIND  an in-memory needle failed, the corpus control needle was not seen through the real file walk, a walked
#            file is unreadable, the corpus is empty, the baseline is missing or unreadable, the base-ref baseline
#            cannot be read, is not UTF-8, or is malformed and not EXACTLY the legacy 3-column format (path<TAB>kind<TAB>
#            text, three non-empty fields, no repeated row; review r7 N3: a malformed base never fails open), a
#            baselined file cannot be read at --base-ref (git error, a tree where a file was expected, a short or
#            unexpected `git cat-file` answer, a changed blob over the scanner's 1 MB cap), python3 is absent, no
#            merge-base with main resolves (default mode), or the scanner did
#            not end with exactly one `VERDICT:` line that matches its exit code (0 with PASS, 1 with FAIL); ANY
#            other scanner exit, 64 included, is BLIND — the scanner's arguments come from this gate, so its usage
#            error is a gate defect, not the caller's (an unproven instrument never reports PASS — §11.4.201(6)(7))
#   64       usage error of THIS gate (unknown option, an option without its value)
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   None. Read-only; no network.
#
# ── Honest boundary (§11.4.6) ─────────────────────────────────────────────
#   The scanner is a regex classifier: it finds literal SHAPES (`timeout 30`, `-j 8`, `32 * 1048576`, ...). A
#   host-dependent number computed in an unusual way, or stored in a data file it does not read, is not seen; a
#   number in a string printed to the user is a false positive that is annotated or baselined. Derived/override
#   classification is per STATEMENT: a capacity call or read (a whole token in a call shape, one of the scanner's
#   DERIVED_ALTS) in the literal's own statement, or a variable assigned from one in an EARLIER statement of the same
#   or an enclosing statement list, credits the literal; a derivation in another statement on the same line, or on
#   the next line, is not credited. Review r7 N5 added named grammar alternatives (GRAMMAR_ALTS: option forms of the
#   `timeout` command, loop-counter bounds, `sleep .5` / `sleep 2s`, Python alarms / timers / positional waits,
#   *_THREADS variables, quoted -j, CPU affinity and quota, container and ulimit / setrlimit memory, power and shift
#   byte sizes, *_BUDGET / *_S variables, quoted duration keys), each with needles in both directions; the known
#   remaining false negatives are listed in the guide. The pre-existence check compares counts of identical lines per
#   file: a literal moved to another line of the same text, or a line deleted and an identical one added, still counts
#   as pre-existing. Runtime: see the guide (measured per review round; not in the rules sweep).
#
# host-limit-control-needle: timeout 7 — the scanner must see THIS comment line through its real file walk, or BLIND
#
# ── Cross-references ──────────────────────────────────────────────────────
#   scripts/host_limits/scan_host_literals.py (the one instrument) · scripts/lib/host_capacity.sh (the one deriver)
#   Paired mutation test: cm_host_limits_derived_mutation_test.sh · Guide: docs/scripts/cm_host_limits_derived.md
#
# Classification: universal (§11.4.17). Consumer data: the baseline file and the annotations.

# every GIT_* variable the caller exported is dropped (review r6 G-3): GIT_DIR, GIT_INDEX_FILE, GIT_CONFIG_PARAMETERS,
# GIT_CONFIG_COUNT/KEY_n/VALUE_n, pathspec switches, ... none of them may redirect what this gate reads
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
while IFS= read -r _ge_v; do case "$_ge_v" in GIT_*) unset "$_ge_v" ;; esac; done < <(compgen -e); unset _ge_v
set -uo pipefail
GATE="CM-HOST-LIMITS-DERIVED"
_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
root="$(cd "$_here/../.." && pwd)"
scanner="$root/scripts/host_limits/scan_host_literals.py"   # the instrument always comes from THIS checkout, whatever --root says
baseline=""; base_ref=""; no_base=0; pre_update_ref=""
blind() { echo "$GATE: BLIND — $1" >&2; echo "VERDICT: BLIND ($GATE: $1)"; exit 2; }
needval() { [ $# -ge 2 ] && [ -n "$2" ] || { echo "$GATE: $1 needs a non-empty value" >&2; exit 64; }; }   # review r6 F5
while [ $# -gt 0 ]; do
  case "$1" in
    --root)     needval "$@"; root="$(cd "$2" && pwd)" || blind "--root is not a directory: $2"; shift 2 ;;
    --baseline) needval "$@"; baseline="$2"; shift 2 ;;
    --base-ref) needval "$@"; base_ref="$2"; shift 2 ;;
    --pre-update-ref) needval "$@"; pre_update_ref="$2"; shift 2 ;;
    --no-base-ref) no_base=1; shift ;;
    -h|--help)  awk 'NR > 1 && /^#/ { print; next } NR > 1 { exit }' "${BASH_SOURCE[0]:-$0}"; exit 0 ;;
    *) echo "$GATE: unknown argument $1" >&2; exit 64 ;;
  esac
done
[ -n "$baseline" ] || baseline="$root/config/host_limits/baseline.tsv"
command -v python3 >/dev/null 2>&1 || { echo "$GATE: BLIND — python3 not found" >&2; echo "VERDICT: BLIND ($GATE)"; exit 2; }
[ -r "$scanner" ] || { echo "$GATE: BLIND — scanner not readable: $scanner" >&2; echo "VERDICT: BLIND ($GATE)"; exit 2; }
base_note=""
if [ "$no_base" -eq 0 ] && [ -z "$base_ref" ]; then   # fail closed (review r6): an unchecked ratchet is never a PASS
  # review r8 F3: the base is the state BEFORE the change under review. `merge-base HEAD main` is HEAD itself when the work is
  # committed on main (the §11.4.288 default), which made the growth check compare the tree with itself and PASS. The
  # reference is therefore the REMOTE trunk tips (refs/remotes/<remote>/{main,master}, the last published state); with
  # several remotes the merge-base of HEAD with ALL of them (the oldest common ancestor, so a lagging mirror widens
  # the check, never narrows it). With no remote trunk ref the local `main`/`master` is used only while it differs
  # from HEAD; a HEAD that cannot be told apart from its base is BLIND.
  _head="$(git -C "$root" rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null)" || _head=""
  [ -n "$_head" ] || blind "HEAD does not resolve in $root (pass --base-ref <ref>, or --no-base-ref to skip the growth check)"
  trunks=(); _r=""
  while IFS= read -r _r; do
    [ -n "$_r" ] || continue
    for _b in main master; do
      git -C "$root" rev-parse -q --verify "refs/remotes/$_r/$_b^{commit}" >/dev/null 2>&1 && trunks+=("refs/remotes/$_r/$_b")
    done
  done < <(git -C "$root" remote 2>/dev/null)
  _what="the remote trunk ref(s) ${trunks[*]-}"
  if [ "${#trunks[@]}" -eq 0 ]; then
    for _b in main master; do
      git -C "$root" rev-parse -q --verify "refs/heads/$_b^{commit}" >/dev/null 2>&1 || continue
      trunks+=("refs/heads/$_b"); _what="the local $_b (no remote trunk ref)"; break
    done
  fi
  # round 4 (review r3 B): after a pull the published trunk IS HEAD, so the trunk alone compares the tree with itself. The
  # commit before the update (--pre-update-ref, passed explicitly by the caller, and git's ORIG_HEAD) widens the base;
  # each is used only when it is a STRICT ancestor of HEAD (a stale or unrelated value can never narrow the check).
  pre=()
  for _b in "$pre_update_ref" ORIG_HEAD; do
    [ -n "$_b" ] || continue
    _c="$(git -C "$root" rev-parse -q --verify "$_b^{commit}" 2>/dev/null)" || continue
    [ "$_c" != "$_head" ] && git -C "$root" merge-base --is-ancestor "$_c" "$_head" 2>/dev/null && pre+=("$_c")
  done
  [ "$(( ${#trunks[@]} + ${#pre[@]} ))" -gt 0 ] || blind "no merge-base of HEAD with a remote or local main/master in $root (pass --base-ref <ref>, or --no-base-ref to skip the growth check)"
  base_ref="$(git -C "$root" merge-base --octopus HEAD ${trunks[@]+"${trunks[@]}"} ${pre[@]+"${pre[@]}"} 2>/dev/null)" || base_ref=""
  [ -n "$base_ref" ] || blind "no common ancestor of HEAD with $_what in $root (pass --base-ref <ref>, or --no-base-ref to skip the growth check)"
  base_note="BASE-SELECTION: merge-base of HEAD with $_what${pre[*]+ and the pre-update commit(s) ${pre[*]}} = $base_ref"
fi
base_is_head=0
if [ -n "$base_ref" ]; then
  _bc="$(git -C "$root" rev-parse -q --verify "$base_ref^{commit}" 2>/dev/null)" || _bc=""
  _hc="$(git -C "$root" rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null)" || _hc=""
  [ -n "$_bc" ] && [ "$_bc" = "$_hc" ] && base_is_head=1
fi
args=(--gate --root "$root" --baseline "$baseline"); [ -n "$base_ref" ] && args+=(--base-ref "$base_ref")
out="$(python3 "$scanner" "${args[@]}" 2>&1)"; rc=$?
[ -z "$base_note" ] || printf '%s\n' "$base_note"
if [ "$base_is_head" -eq 1 ] && [ "$rc" -eq 0 ]; then   # an empty comparison is never a PASS (review r3 B, §11.4.201(6))
  out="$(printf '%s\n' "$out" | sed '/^VERDICT: PASS/d')
BASE-IS-HEAD: the base cannot be told apart from HEAD, so committed changes were compared with themselves
VERDICT: BLIND ($GATE: empty comparison - the base is the HEAD commit; pass --base-ref <ref older than the change>, or run it before the change is published)"
  printf '%s\n' "$out"
  exit 2
fi
printf '%s\n' "$out"
verdict="$(printf '%s\n' "$out" | sed -n 's/^VERDICT: \([A-Z]*\).*/\1/p')"
# an exit code is believed only together with ONE matching VERDICT line: 0 with PASS, 1 with FAIL. Anything else (a
# crash, a scanner usage error 64, two verdicts, a verdict that contradicts the exit code) is BLIND (review r6 G-1, G-6)
case "$rc:$verdict" in
  0:PASS) exit 0 ;;
  1:FAIL) exit 1 ;;
  *) echo "VERDICT: BLIND ($GATE: scanner exit $rc, verdict '$(printf '%s' "${verdict:-none}" | tr '\n' ' ')')"; exit 2 ;;
esac
