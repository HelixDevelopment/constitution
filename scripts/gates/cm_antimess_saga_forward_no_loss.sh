#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_antimess_saga_forward_no_loss.sh — CM-ANTIMESS-SAGA-FORWARD-NO-LOSS gate
# (§11.4.233(D) — a partially-applied cross-repo operation is reconciled
# COMPLETE-FORWARD: finish the remaining legs, bump the pointer, complete the
# merge with zero conflict markers and zero dropped files, fast-forward the
# lagging mirror. NEVER force-push, reset, `-s ours`, or delete a ref that still
# holds unique commits; compensation is a §9.2 backup-restore only, so the saga
# reaches fully-completed, never rolled-back-with-loss).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# The recogniser of this class was an EDGE-TRIGGERED miss: a reconciler that
# "fixes" a partially-applied state by discarding the divergent side looks
# green immediately and destroys work that §9.2 forbids losing. Nothing in the
# tree refused that shape, so the control plane could itself be the agent of the
# loss it exists to prevent.
#
# This gate scans the EXECUTABLE set of the declared anti-mess catalogue — each
# row's detector AND its paired §1.1 test, the seams that actually reconcile —
# for the destructive-reconciliation shapes that §11.4.233(D) forbids:
#   git push --force / --force-with-lease / -f
#   git reset --hard
#   git checkout --ours / --theirs
#   git merge -s ours / -X ours
#   git clean -f/-d/-x (a destructive clean)
#   git branch -D <ref> (delete without merge proof)
#   git update-ref -d / git reflog expire (history discard)
#   git commit --no-verify / hooks bypass used to land a reconcile
# Any occurrence is a FAIL naming file:line.
#
# The gate deliberately scans only the declared DETECTOR set (real-tree
# reconcilers), and states so: a mutation test's scratch repo, and an executable
# outside the catalogue, are not this clause's subject.
#
# HONEST BOUNDARY (§11.4.6): this forbids the destructive SHAPES. It does not
# prove a reconciler completes every leg (that is each saga's own §11.4.233(C)
# disposition and its §1.1 test), and it is a text scan, never a security
# boundary — an obfuscated invocation (`eval`, a variable-split flag) defeats it
# exactly as §11.4.287's guard documents for its own class.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_antimess_saga_forward_no_loss.sh [--root <dir>]
#     --root <dir>   project root to inspect (default: two levels above this file)
#     -h|--help      print this header
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   PASS banner with the scanned file count and the number of clean seams; on
#   FAIL every offending file:line with the matched shape.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only; `git` is never executed by this gate).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, grep, awk. Parses clean under `bash -n`.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS. 1 FAIL — a destructive reconciliation shape was found in the declared
#   set. 2 BLIND — the catalogue or the scanned set is unreadable / the control
#   needle saw nothing (never PASS). 3 SKIP — no catalogue (latent binding).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.233(D) (this clause), §9.2 (no commit lost; hardlinked backup first),
#   §11.4.113 (force-push forbidden), §11.4.41 (merge-first: zero markers, zero
#   dropped files), §11.4.122 (investigate before removing), §11.4.180 (liveness
#   before reaping), §11.4.201(7) (match the structure, not a carrier),
#   §11.4.287 (the sibling destructive-path guard and its honest limits), §1.1
#   (paired mutation test cm_antimess_saga_forward_no_loss_mutation_test.sh).
#
# Classification: universal (§11.4.17).

set -u

GATE="CM-ANTIMESS-SAGA-FORWARD-NO-LOSS"
ANCHOR="11.4.233(D)"
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

root=""
while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="$2"; shift 2 ;;
        -h|--help) sed -n '1,62p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done
if [ -z "$root" ]; then
    root="$(cd "${here}/../.." && pwd)"
fi
[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"

catalogue="${root}/config/antimess_invariants.tsv"
if [ ! -f "$catalogue" ]; then
    echo "${GATE}: SKIP — no anti-mess catalogue at config/antimess_invariants.tsv; no declared reconciler set to scan (§${ANCHOR}, latent binding, never PASS)"
    exit 3
fi
[ -r "$catalogue" ] || { echo "${GATE}: BLIND — ${catalogue} is unreadable" >&2; exit 2; }

# ── the declared reconciler set: every catalogue DETECTOR (the seam that acts
# on the real tree). Paired §1.1 mutation tests are deliberately OUT of scope:
# their whole job is to build a broken state in a disposable `mktemp -d` scratch
# repo, so a `git reset --hard` there IS the mutation, not a reconciliation of
# real state. Measured 2026-12-07: including them flagged
# scripts/custody/custody_sweep_mutation_test.sh:840/854, two scratch-repo
# fixtures inside a temp dir — a false positive of the WRONG-STRUCTURE kind
# (§11.4.201(7)(a)), not a real loss risk. The boundary is stated in the PASS
# banner rather than hidden: this gate covers real-tree reconciliation only.
set_files=""
while IFS=$'\t' read -r id _plane _condition detector _paired_test _reconcile _evidence; do
    case "$id" in INV-*) : ;; *) continue ;; esac
    f="$detector"
    case "$f" in ''|'-') continue ;; esac
    [ -f "${root}/${f}" ] || {
        echo "${GATE}: FAIL — ${id} declares detector ${f}, which does not exist; a reconciler the catalogue cannot read is not covered by this clause" >&2
        exit 1
    }
    set_files="${set_files} ${f}"
done < "$catalogue"

if [ -z "$set_files" ]; then
    echo "${GATE}: BLIND — the catalogue declares no detector seam, so the scan has nothing to read (§11.4.201(6) FALSE-NULL, never PASS)" >&2
    exit 2
fi
file_count=$(printf '%s\n' $set_files | sort -u | grep -c .)

# ---- control needle (§11.4.201(7)(b)): the reader must SEE a known-present
# token in the scanned set (proving it reads content at all) and must NOT see a
# fabricated one (proving the pattern is not matching everything).
pos_hits=0
for f in $(printf '%s\n' $set_files | sort -u); do
    n=$(grep -cF 'git' "${root}/${f}" 2>/dev/null || true)
    pos_hits=$((pos_hits + ${n:-0}))
done
if [ "$pos_hits" -eq 0 ]; then
    echo "${GATE}: BLIND — control needle 'git' matched zero lines across ${file_count} declared seam(s); the instrument cannot read them, so a clean verdict would be a FALSE-NULL" >&2
    exit 2
fi
neg_hits=0
for f in $(printf '%s\n' $set_files | sort -u); do
    n=$(grep -cF 'SAGA_ZZ_FORCE_NEEDLE' "${root}/${f}" 2>/dev/null || true)
    neg_hits=$((neg_hits + ${n:-0}))
done
if [ "$neg_hits" -ne 0 ]; then
    echo "${GATE}: BLIND — negative control 'SAGA_ZZ_FORCE_NEEDLE' matched ${neg_hits} line(s); the reader is too broad to certify anything" >&2
    exit 2
fi

# ---- the forbidden destructive-reconciliation shapes ----
# Each pattern matches a real destructive invocation, never its own prohibition
# prose: comments are stripped before matching (§11.4.201(7)(a) — a carrier that
# MENTIONS a shape is not the shape; measured 2026-12-07, an unstripped first
# version flagged this very gate's own header).
patterns='git[[:space:]]+push[[:space:]][^#]*--force|git[[:space:]]+push[[:space:]][^#]*[[:space:]]-f([[:space:]]|$)|git[[:space:]]+reset[[:space:]][^#]*--hard|git[[:space:]]+checkout[[:space:]][^#]*--(ours|theirs)|git[[:space:]]+merge[[:space:]][^#]*(-s[[:space:]]+ours|-X[[:space:]]+ours)|git[[:space:]]+clean[[:space:]][^#]*-[fdx]|git[[:space:]]+branch[[:space:]][^#]*-D[[:space:]]|git[[:space:]]+update-ref[[:space:]][^#]*-d|git[[:space:]]+reflog[[:space:]][^#]*expire|git[[:space:]]+commit[[:space:]][^#]*--no-verify'

fails=0
for f in $(printf '%s\n' $set_files | sort -u); do
    out="$(sed 's/#.*$//' "${root}/${f}" 2>/dev/null | grep -nE "$patterns" 2>/dev/null || true)"
    [ -z "$out" ] && continue
    while IFS= read -r line; do
        [ -z "$line" ] && continue
        fails=$((fails + 1))
        echo "${GATE}: FAIL — ${f}:${line%%:*} carries a destructive reconciliation shape: ${line#*:}"
    done <<EOF
$out
EOF
done

if [ "$fails" -ne 0 ]; then
    echo "${GATE}: FAIL — ${fails} destructive reconciliation shape(s) in the declared reconciler set; §${ANCHOR} requires the saga to converge COMPLETE-FORWARD (finish the legs, ff the mirror), never to discard the divergent side (§9.2, §11.4.113, §11.4.41)" >&2
    exit 1
fi

echo "${GATE}: PASS — ${file_count} declared real-tree reconciler seam(s) scanned (mutation-test scratch repos out of scope, stated); none force-pushes, resets, discards a side, deletes an unmerged ref or bypasses a hook, so reconciliation can only converge forward (§${ANCHOR}, §9.2)"
exit 0
