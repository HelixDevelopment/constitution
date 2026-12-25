#!/usr/bin/env bash
# tests/context/test_consumer_setup_bytes.sh
#
# Purpose : test-first suite for the setup-bytes requirement of context-efficiency WP12 (R3-1): a consumer that
#           pins the FULL carrier (`@<path>/carriers/full/CLAUDE.full.md`, kept under the `## INHERITED FROM`
#           heading) must not be changed, flagged or "repaired" by scripts/setup.sh, and scripts/install_constitution.sh
#           must report its `claude_import` check as pass for it. Measured in review round 3 on fixtures: setup
#           reported a pin outside its block `prepended` (thin import added above the full one) and a pin inside
#           its block `replaced` (full import gone, thin left).
#           Part A (setup): a LABELLED TEST FIXTURE constitution (section 11.4.289(C)) served as a local bare repository,
#           real setup.sh piped on stdin as in the curl|bash form, both layouts. Part B (installer): the REAL
#           installer against a real local bare clone of this repository (tests/install/lib.sh).
#           Every run uses env -i with a temporary HOME; no real project or HOME is touched.
# Usage   : bash tests/context/test_consumer_setup_bytes.sh [part: A|B|all]
#           SETUP_UNDER_TEST / INSTALLER_UNDER_TEST select mutant copies (the mutation runner uses them).
# Exit    : 0 all pass | 1 a case failed | 2 environment.
# Side-effects: one sandbox, removed by tests/install/lib.sh's guarded cleanup.
# Cross-refs: docs/superpowers/plans/2026-12-24-context-efficiency.md (WP12, R3-1), §11.4.35, §11.4.224, §11.4.287.
# Classification: universal (§11.4.17).
T_NAME="consumer-setup-bytes"
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../install/lib.sh
. "$HERE/../install/lib.sh"
PART="${1:-all}"
SETUP="${SETUP_UNDER_TEST:-$REPO/scripts/setup.sh}"
INSTALLER="${INSTALLER_UNDER_TEST:-$INSTALLER}"
new_sandbox
export NO_COLOR=1
RS_ENV=""
BIN="$SB/bin"; mkdir -p "$BIN"
SAFE_PATH="$BIN:/usr/bin:/bin"
HOMEDIR="$SB/home"; mkdir -p "$HOMEDIR"
sha() { sha256sum -- "$1" | cut -d' ' -f1; }

# ── Part A: setup.sh on a fixture constitution ────────────────────────────────────────────
mk_fixture_upstream() { # builds $SB/up.git: a TEST FIXTURE constitution that carries a full-text carrier
  local w="$SB/up.work" n
  git init -q "$w" || return 1
  printf '# Helix Universal Constitution (TEST FIXTURE)\n' >"$w/Constitution.md"
  mkdir -p "$w/scripts" "$w/carriers/full"
  for n in CLAUDE AGENTS QWEN GEMINI; do
    printf '# Helix Constitution TEST FIXTURE %s.md\n' "$n" >"$w/$n.md"
    printf '# Helix Constitution TEST FIXTURE %s.md\n' "$n" >"$w/carriers/full/$n.full.md"
  done
  printf '#!/usr/bin/env bash\n# TEST FIXTURE hook installer\nexit 0\n' >"$w/scripts/setup.sh"
  printf '#!/usr/bin/env bash\n# TEST FIXTURE\nexit 0\n' >"$w/scripts/post_update_hook.sh"
  printf 'schema_version: 1\ndeps: []\n' >"$w/helix-deps.yaml"
  # the read-only consumer check setup.sh runs (WP12): the real script, and a table that says the carriers are thin (form core)
  mkdir -p "$w/scripts/context" "$w/config"; cp "$REPO/scripts/context/consumer_mode.sh" "$w/scripts/context/"
  printf 'CLAUDE.md\tcore\tcarriers/full/CLAUDE.full.md\n' >"$w/config/carrier_forms.tsv"
  git -C "$w" add -A && git -C "$w" commit -q -m "fixture constitution" || return 1
  git clone -q --bare "$w" "$SB/up.git" || return 1
}
NP=0
# newp LAYOUT — a consumer project with the fixture constitution already added as a submodule at the layout's path
newp() {
  NP=$((NP+1)); P="$SB/p$NP"; new_project "$P" >/dev/null 2>&1
  case "$1" in sub) REL=submodules/constitution ;; *) REL=constitution ;; esac
  mkdir -p "$(dirname "$P/$REL")"
  git -C "$P" -c protocol.file.allow=always submodule add -q "$SB/up.git" "$REL" >/dev/null 2>&1 || { bad_fixture=1; }
  git -C "$P" commit -q -m "add constitution" >/dev/null 2>&1
}
run_setup() { # PROJECT ARGS... -> OUT RC (the curl-pipe form)
  local p="$1"; shift
  OUT="$( cd "$p" && env -i PATH="$SAFE_PATH" HOME="$HOMEDIR" TMPDIR="$SB" GIT_CONFIG_GLOBAL="$GIT_CONFIG_GLOBAL" GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0 NO_COLOR=1 CONSTITUTION_JEV_HOOK=off $RS_ENV bash -s -- "$@" <"$SETUP" 2>&1 )"; RC=$?
}
PIN_BLOCK_B='<!-- BEGIN helix-constitution-inheritance (written by setup.sh; keep this block) -->'
PIN_BLOCK_E='<!-- END helix-constitution-inheritance -->'

part_a() {
  mk_fixture_upstream || { echo "fixture build failed" >&2; exit 2; }
  local L f before after want
  for L in sub legacy; do
    echo "== setup, layout: $L"
    # pin OUTSIDE setup's block
    newp $L; bad_fixture=0
    printf '# Mine\n\n## INHERITED FROM %s/CLAUDE.md\n\n@%s/carriers/full/CLAUDE.full.md\n\nProject rules.\n' "$REL" "$REL" >"$P/CLAUDE.md"; git -C "$P" add CLAUDE.md; git -C "$P" commit -q -m pin
    before="$(sha "$P/CLAUDE.md")"
    run_setup "$P" --repo-url "$SB/up.git" --no-index --skip-hooks
    eq "$L setup exit 0 (pin outside the block)" 0 "$RC"
    eq "$L pin outside the block: CLAUDE.md bytes identical after setup" "$before" "$(sha "$P/CLAUDE.md")"
    case "$OUT" in *"CLAUDE.md: inheritance block added"*|*"CLAUDE.md: a STALE"*) nok "$L pin outside the block reported as changed" ;; *) ok "$L pin outside the block not reported as changed" ;; esac
    eq "$L no thin import was added" 0 "$(grep -c "^@$REL/CLAUDE.md\$" "$P/CLAUDE.md")"
    # pin INSIDE setup's block
    newp $L
    printf '# Mine\n\n%s\n## INHERITED FROM %s/CLAUDE.md\n\n@%s/carriers/full/CLAUDE.full.md\n\nAll rules apply.\n%s\n\nafter\n' "$PIN_BLOCK_B" "$REL" "$REL" "$PIN_BLOCK_E" >"$P/CLAUDE.md"; git -C "$P" add CLAUDE.md; git -C "$P" commit -q -m pin
    before="$(sha "$P/CLAUDE.md")"
    run_setup "$P" --repo-url "$SB/up.git" --no-index --skip-hooks
    eq "$L setup exit 0 (pin inside the block)" 0 "$RC"
    eq "$L pin inside the block: CLAUDE.md bytes identical after setup" "$before" "$(sha "$P/CLAUDE.md")"
    eq "$L the full import is still there" 1 "$(grep -c "^@$REL/carriers/full/CLAUDE.full.md\$" "$P/CLAUDE.md")"
    s1="$(project_state "$P")"; run_setup "$P" --repo-url "$SB/up.git" --no-index --skip-hooks
    eq "$L a second run changes nothing" "$s1" "$(project_state "$P")"
    # control: a thin import stays unchanged
    newp $L; printf '# Mine\n\n## INHERITED FROM %s/CLAUDE.md\n\n@%s/CLAUDE.md\n' "$REL" "$REL" >"$P/CLAUDE.md"; git -C "$P" add CLAUDE.md; git -C "$P" commit -q -m thin
    before="$(sha "$P/CLAUDE.md")"; run_setup "$P" --repo-url "$SB/up.git" --no-index --skip-hooks
    eq "$L control: a thin-import consumer stays unchanged" "$before" "$(sha "$P/CLAUDE.md")"
    # control: a pin to a file that is NOT the carrier's own full text does not count (setup then writes its block)
    newp $L; printf '# Mine\n\n@%s/carriers/full/OTHER.full.md\n' "$REL" >"$P/CLAUDE.md"; git -C "$P" add CLAUDE.md; git -C "$P" commit -q -m wrong
    before="$(sha "$P/CLAUDE.md")"; run_setup "$P" --repo-url "$SB/up.git" --no-index --skip-hooks
    [ "$before" != "$(sha "$P/CLAUDE.md")" ] && ok "$L control: a foreign full-text import is not an inheritance (setup writes its block)" || nok "$L control: a foreign full-text import was accepted"
    # control: a pin whose path is not .../carriers/full/ (the directory is part of the rule)
    newp $L; printf '# Mine\n\n@%s/other/full/CLAUDE.full.md\n' "$REL" >"$P/CLAUDE.md"; git -C "$P" add CLAUDE.md; git -C "$P" commit -q -m wrongdir
    mkdir -p "$P/$REL/other/full"; cp "$P/$REL/carriers/full/CLAUDE.full.md" "$P/$REL/other/full/CLAUDE.full.md"
    before="$(sha "$P/CLAUDE.md")"; run_setup "$P" --repo-url "$SB/up.git" --no-index --skip-hooks
    [ "$before" != "$(sha "$P/CLAUDE.md")" ] && ok "$L control: a full-text import from another directory is not an inheritance" || nok "$L control: a pin from .../other/full/ was accepted"
    # setup reports the consumer import form (read-only): unsafe thin consumer warns with the fix command, a pinned one says ok
    newp $L; printf '# Mine\n\n## INHERITED FROM %s/CLAUDE.md\n\n@%s/CLAUDE.md\n' "$REL" "$REL" >"$P/CLAUDE.md"; git -C "$P" add CLAUDE.md; git -C "$P" commit -q -m thin
    before="$(sha "$P/CLAUDE.md")"; run_setup "$P" --repo-url "$SB/up.git" --no-index --skip-hooks
    case "$OUT" in *"consumer import form: "*"unsafe"*"pin-full"*) ok "$L setup warns about an unsafe thin consumer and names the fix command" ;; *) nok "$L setup did not warn about the unsafe thin consumer: $(printf '%s' "$OUT" | grep -i 'consumer import' | head -2)" ;; esac
    eq "$L the check wrote nothing" "$before" "$(sha "$P/CLAUDE.md")"
    newp $L; printf '# Mine\n\n## INHERITED FROM %s/CLAUDE.md\n\n@%s/carriers/full/CLAUDE.full.md\n' "$REL" "$REL" >"$P/CLAUDE.md"; git -C "$P" add CLAUDE.md; git -C "$P" commit -q -m pin2
    run_setup "$P" --repo-url "$SB/up.git" --no-index --skip-hooks
    case "$OUT" in *"consumer import form: ok: "*) ok "$L setup reports a pinned consumer as ok" ;; *) nok "$L setup did not report the pinned consumer as ok: $(printf '%s' "$OUT" | grep -i 'consumer import' | head -2)" ;; esac
    # a stalled check must not hold setup: HELIX_CTX_CHECK_TIMEOUT bounds it and setup warns that it timed out and was skipped
    newp $L; printf '#!/usr/bin/env bash\nexec sleep 40\n' >"$P/$REL/scripts/context/consumer_mode.sh"
    t0=$(date +%s); RS_ENV="HELIX_CTX_CHECK_TIMEOUT=2" run_setup "$P" --repo-url "$SB/up.git" --no-index --skip-hooks; RS_ENV=""; el=$(( $(date +%s) - t0 ))
    case "$OUT" in *"consumer import form: the check timed out and was skipped"*) ok "$L setup reports a stalled check as timed out and skipped" ;; *) nok "$L setup did not report the stalled check: $(printf '%s' "$OUT" | grep -i 'consumer import' | head -2)" ;; esac
    [ "$el" -lt 40 ] && ok "$L setup did not wait for the stalled check (${el}s)" || nok "$L setup waited ${el}s for a stalled check"
    # control: a dangling pin (the full text is absent in the checkout) does not count either
    newp $L; printf '# Mine\n\n@%s/carriers/full/CLAUDE.full.md\n' "$REL" >"$P/CLAUDE.md"
    git -C "$P/$REL" -c advice.detachedHead=false rm -q -f --cached carriers/full/CLAUDE.full.md >/dev/null 2>&1; rm -f "$P/$REL/carriers/full/CLAUDE.full.md"
    git -C "$P" add CLAUDE.md; git -C "$P" commit -q -m dangling; before="$(sha "$P/CLAUDE.md")"
    run_setup "$P" --repo-url "$SB/up.git" --no-index --skip-hooks
    [ "$before" != "$(sha "$P/CLAUDE.md")" ] && ok "$L control: a dangling pin is not an inheritance" || nok "$L control: a dangling pin was accepted"
  done
}

# ── Part B: the real installer ───────────────────────────────────────────────────────────────
part_b() {
  echo "== installer claude_import"
  mkdir -p "$SB/up" ; make_upstream "$SB/up" || { echo "make_upstream failed" >&2; exit 2; }
  local UP="$SB/up/upstream.git" P="$SB/ip1" before
  new_project "$P"
  run_installer "$P" --non-interactive --agent none --run-setup off --upstream-url "$UP" --report-json "$SB/r1.json"
  eq "installer exit 0 on a fresh project" 0 "$RC"
  eq "control: thin import -> claude_import pass" pass "$(report_field "$SB/r1.json" verify.claude_import)"
  git -C "$P" commit -qam "add constitution" >/dev/null 2>&1
  run_cm() { env -i PATH=/usr/bin:/bin HOME="$HOMEDIR" TMPDIR="$SB" bash "${CONSUMER_MODE_UNDER_TEST:-$REPO/scripts/context/consumer_mode.sh}" "$@" 2>&1; }
  pinout="$(run_cm pin-full --root "$P")"; prc=$?
  eq "consumer_mode pin-full on the installed consumer: exit 0" 0 "$prc"
  git -C "$P" commit -qam "pin full carrier" >/dev/null 2>&1
  before="$(sha "$P/CLAUDE.md")"
  run_installer "$P" --non-interactive --agent none --run-setup off --upstream-url "$UP" --report-json "$SB/r2.json"
  eq "installer exit 0 on a pinned consumer" 0 "$RC"
  eq "pinned consumer: claude_import pass" pass "$(report_field "$SB/r2.json" verify.claude_import)"
  eq "pinned consumer: CLAUDE.md bytes identical after the installer" "$before" "$(sha "$P/CLAUDE.md")"
  # negative control: the heading is present (so the installer writes nothing) but the import is a foreign file: the check must fail
  # (the report must exist and say fail: an absent report is not a pass of the control)
  printf '## INHERITED FROM submodules/constitution/CLAUDE.md\n\n@submodules/constitution/carriers/full/OTHER.full.md\n' >"$P/CLAUDE.md"; git -C "$P" commit -qam foreign >/dev/null 2>&1
  run_installer "$P" --non-interactive --agent none --run-setup off --upstream-url "$UP" --report-json "$SB/r3.json"
  eq "negative control: a foreign import fails claude_import" fail "$(report_field "$SB/r3.json" verify.claude_import 2>/dev/null || echo no-report)"
}

case "$PART" in A) part_a ;; B) part_b ;; all) part_a; part_b ;; *) echo "usage: $0 [A|B|all]" >&2; exit 2 ;; esac
finish
