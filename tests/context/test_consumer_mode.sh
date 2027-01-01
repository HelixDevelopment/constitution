#!/usr/bin/env bash
# tests/context/test_consumer_mode.sh
#
# Purpose : test-first suite for scripts/context/consumer_mode.sh (context-efficiency WP12): the
#           consumer forms of the constitution import. Every case runs on a THROWAWAY consumer
#           fixture under one mktemp -d sandbox, with env -i and a temporary HOME; no real
#           project and no real HOME is read or written (§11.4.287).
# Usage   : bash tests/context/test_consumer_mode.sh [path-to-consumer_mode.sh]
#           (a second argument selects a mutant copy; the mutation runner uses it)
# Inputs  : the repository this file lives in (read-only), scripts/gates/cm_canonical_root_clarity.sh.
# Outputs : one "ok"/"FAIL" line per case and "RESULT: P passed, F failed".
# Exit    : 0 all pass | 1 a case failed (script absent counts as failed: RED) | 2 environment.
# Side-effects: one sandbox directory, removed by a guarded trap.
# Deps    : bash, git, jq, cmp, sha256sum, stat.
# Cross-refs: docs/superpowers/plans/2026-12-24-context-efficiency.md (WP12, R3-1), §11.4.35,
#             §11.4.224, §11.4.287, §11.4.289 (gate-logic tests on fixtures; they prove the decisions
#             of the script, not behaviour in a live agent session).
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
CM="${1:-$REPO/scripts/context/consumer_mode.sh}"
GATE="$REPO/scripts/gates/cm_canonical_root_clarity.sh"
SB="$(mktemp -d "${TMPDIR:-/tmp}/cmode.XXXXXX")" || exit 2
case "$SB" in /*/cmode.*) ;; *) echo "env error: bad sandbox" >&2; exit 2 ;; esac
trap 'chmod -R u+rwx -- "${SB:?}" 2>/dev/null; rm -rf -- "${SB:?}"' EXIT
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok   $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
eq()  { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (want '$2', got '$3')"; fi; }
sha() { sha256sum -- "$1" | cut -d' ' -f1; }
HOMEDIR="$SB/home"; mkdir -p "$HOMEDIR"

[ -f "$CM" ] || { bad "consumer_mode.sh missing: $CM"; echo "RESULT: $pass passed, $fail failed"; exit 1; }

# run_cm ARGS... -> RC, OUT (stdout+stderr). env -i, temporary HOME, no ambient configuration.
run_cm() { OUT="$(env -i PATH=/usr/bin:/bin HOME="$HOMEDIR" TMPDIR="$SB" LC_ALL=C bash "$CM" "$@" 2>&1)"; RC=$?; }
run_cm_env() { local e="$1"; shift; OUT="$(env -i PATH=/usr/bin:/bin HOME="$HOMEDIR" TMPDIR="$SB" LC_ALL=C $e bash "$CM" "$@" 2>&1)"; RC=$?; }

N=0
# mk_consumer LAYOUT(sub|legacy) FORM(full|core) -> sets R (root), REL, C (constitution dir)
mk_consumer() {
  N=$((N+1)); R="$SB/c$N"; mkdir -p "$R"
  case "$1" in sub) REL=submodules/constitution ;; *) REL=constitution ;; esac
  C="$R/$REL"; mkdir -p "$C/carriers/full" "$C/config"
  printf '# Constitution (fixture)\n\n## Overview\n' >"$C/Constitution.md"
  printf '# Canon CLAUDE.md (fixture, full text)\n\n## Overview\n' >"$C/carriers/full/CLAUDE.full.md"
  if [ "$2" = full ]; then cp "$C/carriers/full/CLAUDE.full.md" "$C/CLAUDE.md"; else printf '# thin core (fixture)\n\n## Overview\n' >"$C/CLAUDE.md"; fi
  printf '# Canon AGENTS.md (fixture)\n\n## Overview\n' >"$C/AGENTS.md"
  { printf 'CLAUDE.md\t%s\tcarriers/full/CLAUDE.full.md\n' "$2"; } >"$C/config/carrier_forms.tsv"
  git -C "$R" init -q 2>/dev/null
  printf '## INHERITED FROM %s/CLAUDE.md\n\n@%s/CLAUDE.md\n\nProject rules below.\n' "$REL" "$REL" >"$R/CLAUDE.md"
}
reg_hooks() { # root: register fixture hooks carrying the default marker in SessionStart and PreToolUse (the hook files exist)
  mkdir -p "$1/.claude" "$1/$REL/scripts/context/hooks"; : >"$1/$REL/scripts/context/hooks/session_start.sh"; : >"$1/$REL/scripts/context/hooks/pre_tool.sh"
  printf '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"bash %s/scripts/context/hooks/session_start.sh"}]}],"PreToolUse":[{"matcher":"*","hooks":[{"type":"command","command":"bash %s/scripts/context/hooks/pre_tool.sh"}]}]}}\n' "$REL" "$REL" >"$1/.claude/settings.json"
}
gate_rc() { env -i PATH=/usr/bin:/bin HOME="$HOMEDIR" TMPDIR="$SB" bash "$GATE" --const-dir "$1" --consumer-root "$2" --quiet >/dev/null 2>&1; echo $?; }

for LAYOUT in sub legacy; do
  echo "== layout: $LAYOUT"
  # ---- check ----------------------------------------------------------------------------
  mk_consumer $LAYOUT full; run_cm check --root "$R"
  eq "$LAYOUT check thin import + full constitution: exit 0" 0 "$RC"
  mk_consumer $LAYOUT core; run_cm check --root "$R"
  eq "$LAYOUT check thin import + core constitution + NO hooks: exit 1" 1 "$RC"
  case "$OUT" in *"consumer_mode.sh pin-full --root $R"*) ok "$LAYOUT check prints the fix command" ;; *) bad "$LAYOUT check fix command missing: $OUT" ;; esac
  reg_hooks "$R"; run_cm check --root "$R"
  eq "$LAYOUT check thin import + core constitution + hooks registered: exit 0" 0 "$RC"
  mk_consumer $LAYOUT core; mkdir -p "$R/.claude"
  printf '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"bash %s/scripts/context/hooks/session_start.sh"}]}]}}\n' "$REL" >"$R/.claude/settings.json"
  run_cm check --root "$R"
  eq "$LAYOUT check with only SessionStart registered (PreToolUse missing): exit 1" 1 "$RC"

  # ---- pin-full -------------------------------------------------------------------------
  mk_consumer $LAYOUT core; before="$(sha "$R/CLAUDE.md")"; mode0="$(stat -c %a "$R/CLAUDE.md")"
  eq "$LAYOUT control: the thin import is accepted by the gate" 0 "$(gate_rc "$C" "$R")"
  run_cm pin-full --root "$R"
  eq "$LAYOUT pin-full exit 0" 0 "$RC"
  want="$(printf '## INHERITED FROM %s/CLAUDE.md\n\n@%s/carriers/full/CLAUDE.full.md\n\nProject rules below.\n' "$REL" "$REL")"
  eq "$LAYOUT pin-full result bytes (heading kept, import swapped, rest kept)" "$want" "$(cat "$R/CLAUDE.md")"
  eq "$LAYOUT pinned consumer passes cm_canonical_root_clarity" 0 "$(gate_rc "$C" "$R")"
  run_cm check --root "$R"; eq "$LAYOUT check on a pinned consumer (core constitution, no hooks): exit 0" 0 "$RC"
  eq "$LAYOUT pin-full keeps the file mode" "$mode0" "$(stat -c %a "$R/CLAUDE.md")"
  p1="$(sha "$R/CLAUDE.md")"; run_cm pin-full --root "$R"
  eq "$LAYOUT pin-full again: exit 0, unchanged" 0 "$RC"; eq "$LAYOUT pin-full again leaves identical bytes" "$p1" "$(sha "$R/CLAUDE.md")"
  run_cm undo --root "$R"
  eq "$LAYOUT undo exit 0" 0 "$RC"; eq "$LAYOUT undo restores the exact original bytes" "$before" "$(sha "$R/CLAUDE.md")"
  eq "$LAYOUT undo restores the mode" "$mode0" "$(stat -c %a "$R/CLAUDE.md")"
  run_cm undo --root "$R"; eq "$LAYOUT undo with nothing to undo: exit 1" 1 "$RC"

  # import with no heading: the heading is added (the gate needs it)
  mk_consumer $LAYOUT core; printf '# Mine\n\n@%s/CLAUDE.md\n\ntail\n' "$REL" >"$R/CLAUDE.md"
  run_cm pin-full --root "$R"; eq "$LAYOUT pin-full on an import without heading: exit 0" 0 "$RC"
  eq "$LAYOUT heading added directly above the import" 1 "$(grep -c "^## INHERITED FROM $REL/CLAUDE.md\$" "$R/CLAUDE.md")"
  eq "$LAYOUT user text kept" 1 "$(grep -c '^# Mine$' "$R/CLAUDE.md")"
  eq "$LAYOUT gate passes after the heading was added" 0 "$(gate_rc "$C" "$R")"
  # negative control: the pinned import WITHOUT the heading is refused by the gate (this is why the heading is written)
  printf '# Mine\n\n## Notes\n\n@%s/carriers/full/CLAUDE.full.md\n' "$REL" >"$R/CLAUDE.md"
  eq "$LAYOUT negative control: pinned import alone FAILS the gate" 1 "$(gate_rc "$C" "$R")"
  run_cm check --root "$R"; eq "$LAYOUT check refuses a pinned import without the heading: exit 1" 1 "$RC"

  # pin to a missing full text: refused, nothing written
  mk_consumer $LAYOUT core; rm -f "$C/carriers/full/CLAUDE.full.md"; before="$(sha "$R/CLAUDE.md")"
  run_cm pin-full --root "$R"
  eq "$LAYOUT pin-full to a missing path: exit 2" 2 "$RC"; eq "$LAYOUT pin-full to a missing path leaves the file" "$before" "$(sha "$R/CLAUDE.md")"
  mk_consumer $LAYOUT core; printf '## INHERITED FROM %s/CLAUDE.md\n\n@%s/carriers/full/CLAUDE.full.md\n' "$REL" "$REL" >"$R/CLAUDE.md"; rm -f "$C/carriers/full/CLAUDE.full.md"
  run_cm check --root "$R"; eq "$LAYOUT check: a pin whose target is missing: exit 1" 1 "$RC"

  # pin inside setup's marker block: block kept, import swapped
  mk_consumer $LAYOUT core
  printf '# Mine\n\n<!-- BEGIN helix-constitution-inheritance (written by setup.sh; keep this block) -->\n## INHERITED FROM %s/CLAUDE.md\n\n@%s/CLAUDE.md\n\nAll rules apply.\n<!-- END helix-constitution-inheritance -->\n\nafter\n' "$REL" "$REL" >"$R/CLAUDE.md"
  run_cm pin-full --root "$R"; eq "$LAYOUT pin-full inside a setup block: exit 0" 0 "$RC"
  eq "$LAYOUT block markers kept" 2 "$(grep -c 'helix-constitution-inheritance' "$R/CLAUDE.md")"
  eq "$LAYOUT exactly one heading" 1 "$(grep -c "^## INHERITED FROM $REL/CLAUDE.md\$" "$R/CLAUDE.md")"
  eq "$LAYOUT the import is the pinned one, once" 1 "$(grep -c "^@$REL/carriers/full/CLAUDE.full.md\$" "$R/CLAUDE.md")"
  eq "$LAYOUT no thin import is left" 0 "$(grep -c "^@$REL/CLAUDE.md\$" "$R/CLAUDE.md")"

  # CRLF + no trailing newline survive byte for byte outside the swapped line
  mk_consumer $LAYOUT core; printf '## INHERITED FROM %s/CLAUDE.md\r\n\r\n@%s/CLAUDE.md\r\nlast line no newline' "$REL" "$REL" >"$R/CLAUDE.md"
  run_cm pin-full --root "$R"
  want="$(printf '## INHERITED FROM %s/CLAUDE.md\r\n\r\n@%s/carriers/full/CLAUDE.full.md\r\nlast line no newline' "$REL" "$REL" | od -An -tx1 | tr -d ' \n')"
  eq "$LAYOUT CRLF and missing final newline are kept" "$want" "$(od -An -tx1 <"$R/CLAUDE.md" | tr -d ' \n')"

  # undo refuses a file changed after pin-full
  mk_consumer $LAYOUT core; run_cm pin-full --root "$R"; printf 'extra\n' >>"$R/CLAUDE.md"; edited="$(sha "$R/CLAUDE.md")"
  run_cm undo --root "$R"
  eq "$LAYOUT undo of a file changed after pin-full: exit 1" 1 "$RC"; eq "$LAYOUT that refusal leaves the file alone" "$edited" "$(sha "$R/CLAUDE.md")"

  # ---- opt-in ---------------------------------------------------------------------------
  mk_consumer $LAYOUT core; run_cm pin-full --root "$R"; pinned="$(sha "$R/CLAUDE.md")"
  printf 'HELIX-CTX ACTIVE ts=%s project=%s\n' "$(date +%s)" "$R" >"$SB/live_ok.txt"; printf 'nothing here\n' >"$SB/live_bad.txt"
  run_cm opt-in --root "$R" --live-evidence "$SB/live_ok.txt"
  eq "$LAYOUT opt-in without registered hooks: exit 1" 1 "$RC"; eq "$LAYOUT that refusal leaves the pin" "$pinned" "$(sha "$R/CLAUDE.md")"
  reg_hooks "$R"
  run_cm opt-in --root "$R"
  eq "$LAYOUT opt-in without live evidence: exit 1" 1 "$RC"; eq "$LAYOUT that refusal leaves the pin" "$pinned" "$(sha "$R/CLAUDE.md")"
  run_cm opt-in --root "$R" --live-evidence "$SB/live_bad.txt"
  eq "$LAYOUT opt-in with evidence lacking the ACTIVE line: exit 1" 1 "$RC"
  run_cm opt-in --root "$R" --live-evidence "$SB/live_ok.txt"
  eq "$LAYOUT opt-in with hooks and the live line: exit 0" 0 "$RC"
  want="$(printf '## INHERITED FROM %s/CLAUDE.md\n\n@%s/CLAUDE.md\n\nProject rules below.\n' "$REL" "$REL")"
  eq "$LAYOUT opt-in points the import at the thin file, heading kept" "$want" "$(cat "$R/CLAUDE.md")"
  eq "$LAYOUT gate passes after opt-in" 0 "$(gate_rc "$C" "$R")"
  run_cm undo --root "$R"; eq "$LAYOUT undo of opt-in restores the pin" "$pinned" "$(sha "$R/CLAUDE.md")"
done

# ---- usage and refusals ----------------------------------------------------------------
run_cm; eq "no arguments: exit 2" 2 "$RC"
run_cm frobnicate --root "$SB"; eq "unknown operation: exit 2" 2 "$RC"
run_cm check; eq "no --root: exit 2" 2 "$RC"
run_cm check --root "$SB/does-not-exist"; eq "missing root: exit 2" 2 "$RC"
mkdir -p "$SB/bare"; run_cm check --root "$SB/bare"; eq "root without a constitution: exit 3 (not applicable)" 3 "$RC"
mk_consumer sub core; mv "$R/CLAUDE.md" "$R/real.md"; ln -s real.md "$R/CLAUDE.md"
run_cm pin-full --root "$R"; eq "pin-full through a symlinked CLAUDE.md: exit 2" 2 "$RC"
mk_consumer sub core; printf '# no import here\n' >"$R/CLAUDE.md"
run_cm pin-full --root "$R"; eq "pin-full with no import to pin: exit 2" 2 "$RC"
mk_consumer sub core; printf '@%s/CLAUDE.md\n@%s/CLAUDE.md\n' "$REL" "$REL" >"$R/CLAUDE.md"
run_cm pin-full --root "$R"; eq "pin-full with two thin imports (ambiguous): exit 2" 2 "$RC"
# the marker is configurable data
mk_consumer sub core; mkdir -p "$R/.claude" "$C/x/other_marker"; : >"$C/x/other_marker/a.sh"; : >"$C/x/other_marker/b.sh"
printf '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"bash submodules/constitution/x/other_marker/a.sh"}]}],"PreToolUse":[{"hooks":[{"type":"command","command":"bash submodules/constitution/x/other_marker/b.sh"}]}]}}\n' >"$R/.claude/settings.json"
run_cm_env HELIX_CTX_HOOK_MARKER=other_marker check --root "$R"; eq "a declared hook marker is honoured" 0 "$RC"
run_cm check --root "$R"; eq "the default marker does not match another marker" 1 "$RC"

echo "RESULT: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
