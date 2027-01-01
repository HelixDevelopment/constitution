#!/usr/bin/env bash
# scripts/gates/prove_thin_carrier_matrix.sh
#
# Purpose : evidence for context-efficiency WP5a: run the carrier-reading gates against a
#           scratch copy of a tree in three carrier states (all full, all thin, mixed) and
#           print one TSV line per gate and state. Used twice: against the tree BEFORE the
#           change (the RED matrix: gates that cannot read a thin carrier) and AFTER it (the
#           GREEN matrix: the verdict with thin carriers equals the all-full verdict).
# Usage   : bash scripts/gates/prove_thin_carrier_matrix.sh --src DIR [--label TEXT]
#           --src DIR: a tree with scripts/, config/ and the root *.md files (the real tree or
#           a `git archive` export); the default is the tree this script lives in. carrier_forms.tsv and carriers/full links are created in
#           the scratch copy when the source has none.
# Inputs  : the source tree (read-only).
# Outputs : TSV on stdout: label, state, gate, exit code, first verdict line.
# Exit    : 0 matrix printed and every gate exited 0 in every state | 1 a gate did not exit 0 in a
#           state (the matrix is still printed) | 2 environment.
# Side-effects: a scratch copy (several hundred MB at most) under mktemp, removed on exit.
# Deps    : bash, cp, python3, the gates themselves.
# Cross-refs: docs/superpowers/plans/2026-12-24-context-efficiency.md (WP5a), §11.4.201,
#             docs/scripts/prove_thin_carrier_matrix.md.
# Classification: universal (§11.4.17).
set -uo pipefail
SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$(cd "$SELF/../.." && pwd)"; LABEL="matrix"
while [ $# -gt 0 ]; do
  case "$1" in
    --src) SRC="$2"; shift 2 ;;
    --label) LABEL="$2"; shift 2 ;;
    *) echo "unknown argument $1" >&2; exit 2 ;;
  esac
done
[ -d "$SRC/scripts/gates" ] || { echo "need --src with scripts/gates" >&2; exit 2; }
W="$(mktemp -d "${TMPDIR:-/tmp}/thinmx.XXXXXX")" || exit 2
trap 'rm -rf "${W:?}"' EXIT
GATES="cm_canonical_mirror_body_lockstep cm_gemini_md_lockstep cm_anchor_block_integrity cm_repro_first_anchor_wired cm_state_fields_anchor_wired cm_provisional_done_anchor_wired cm_scope_and_image_noworse_anchor_wired cm_pr_delivery_anchor_wired cm_release_gate_anchor_wired cm_geo_substitute_anchor_wired cm_github_issues_source_anchor_wired cm_covenant_114_230_propagation cm_covenant_114_286_propagation"

build() { # build <dir> <state>  state: full | thin | mixed
  local d="$1" st="$2" n
  mkdir -p "$d"
  # everything the gates read except the big trees they never touch
  for n in "$SRC"/* "$SRC"/.[!.]*; do
    case "${n##*/}" in docs|submodules|specs|assets|tests|.git|*.pdf|*.html) continue ;; esac
    [ -e "$n" ] && cp -aL "$n" "$d/" 2>/dev/null
  done
  mkdir -p "$d/carriers/full"
  : > "$d/config/carrier_forms.tsv"
  for n in CLAUDE AGENTS GEMINI QWEN; do
    local form=full
    case "$st" in thin) form=core ;; mixed) [ "$n" = CLAUDE ] && form=core ;; esac
    if [ "$form" = full ]; then
      rm -f "$d/carriers/full/$n.full.md"; ln -s "../../$n.md" "$d/carriers/full/$n.full.md"
    else
      cp -L "$d/$n.md" "$d/carriers/full/$n.full.md"
      { head -n 30 "$d/$n.md"; echo; echo "<!-- thin carrier: full text at carriers/full/$n.full.md -->"; } > "$d/$n.md.thin"
      mv "$d/$n.md.thin" "$d/$n.md"
    fi
    printf '%s.md\t%s\tcarriers/full/%s.full.md\n' "$n" "$form" "$n" >> "$d/config/carrier_forms.tsv"
  done
}
BAD=0
for st in full thin mixed; do
  D="$W/$st"; build "$D" "$st"
  for g in $GATES; do
    f="$D/scripts/gates/$g.sh"
    [ -f "$f" ] || { printf '%s\t%s\t%s\t-\tABSENT\n' "$LABEL" "$st" "$g"; continue; }
    opt="--root"; [ "$g" = cm_canonical_mirror_body_lockstep ] && opt="--repo"
    # host-limit: test-fixture per-command wall-clock cap of 600 s on this invocation so a hang fails the test, not the suite
    out="$(cd "$D" && nice -n 15 timeout -k 5 600 bash "$f" $opt "$D" 2>&1 </dev/null)"; rc=$?
    line="$(printf '%s\n' "$out" | grep -E 'PASS|FAIL|BLIND|SKIP' | tail -n 1 | tr '\t' ' ' | cut -c1-110)"
    printf '%s\t%s\t%s\t%s\t%s\n' "$LABEL" "$st" "$g" "$rc" "${line:-no verdict line}"
    [ "$rc" = 0 ] || BAD=1
  done
done
exit "$BAD"
