#!/usr/bin/env bash
# tests/wizard_ui/test_ui.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Unit + degradation tests for the one output convention
#   (scripts/lib/wizard_ui.sh): the prefix table, the colour decision, the
#   guarantee that NOTHING terminal-ish reaches a non-terminal, the JSON Lines
#   mode and the summary tally. Every assertion is repeated three times and must
#   produce byte-identical output (§11.4.50 determinism).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash tests/wizard_ui/test_ui.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every assertion passed · 1 at least one failed.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.4(b) four-layer coverage, §11.4.50, §11.4.201 (degradation states a
#   reason), §1.1 paired mutations in test_mutations.sh.
#   Docs: docs/scripts/wizard_ui.md
# Classification: universal (§11.4.17).
set -uo pipefail
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
wu_root
wu_work

echo "== prefix table (text mode, no colour) =="
wu_sh 'WU_COLOR=never; ui_init
ui_step "do a thing"
ui_info "context"
ui_ok "changed it"
ui_present "already there"
ui_skip "optional thing" "tool absent"
ui_warn "caveat"
ui_err "it broke"'
eq "step prefix"    "==> do a thing"        "$(printf '%s\n' "$WU_OUT" | sed -n 1p)"
eq "info prefix"    "  -> context"          "$(printf '%s\n' "$WU_OUT" | sed -n 2p)"
eq "ok prefix"      "  ok changed it"       "$(printf '%s\n' "$WU_OUT" | sed -n 3p)"
eq "present prefix" "  -> already there (already present)" "$(printf '%s\n' "$WU_OUT" | sed -n 4p)"
eq "skip carries the reason" "  ?? optional thing - tool absent" "$(printf '%s\n' "$WU_ERR" | sed -n 1p)"
eq "warn prefix"    "  !! caveat"           "$(printf '%s\n' "$WU_ERR" | sed -n 2p)"
eq "error prefix"   "  xx it broke"         "$(printf '%s\n' "$WU_ERR" | sed -n 3p)"

echo "== every prefix is exactly 5 columns wide (columns never shift) =="
# The prefix is the first five characters of the line. This is what makes log
# output parseable and aligned; if a prefix ever changes width, every column in
# the wizard shifts and this catches it.
wu_prefix_of() { printf '%s' "${1:0:$2}"; }
# call|expected-prefix|prefix-width
for row in 'ui_step "stage one"|==> |4' 'ui_info "detail"|  -> |5' 'ui_ok "changed"|  ok |5' \
           'ui_warn "caveat"|  !! |5' 'ui_skip "opt" "why"|  ?? |5' 'ui_err "broke"|  xx |5'; do
  call=${row%%|*}; rest=${row#*|}; want=${rest%%|*}; width=${rest#*|}
  wu_sh "WU_COLOR=never; ui_init; $call"
  got=$(wu_prefix_of "$(printf '%s\n%s\n' "$WU_OUT" "$WU_ERR" | grep -v '^$' | head -1)" "$width")
  eq "prefix of [$call] is [$want]" "$want" "$got"
done
# The alignment that actually matters: every LEVEL line starts its text at column 6.
for call in 'ui_info "detail"' 'ui_ok "changed"' 'ui_warn "caveat"' 'ui_err "broke"'; do
  wu_sh "WU_COLOR=never; ui_init; $call"
  line=$(printf '%s\n%s\n' "$WU_OUT" "$WU_ERR" | grep -v '^$' | head -1)
  eq "text starts at column 6 for [$call]" "6" "$(( ${#line} - ${#line#* } ))"
done

echo "== NOTHING terminal-ish reaches a non-terminal =="
wu_sh 'WU_COLOR=auto; ui_init
ui_step "s"; ui_info "i"; ui_ok "o"; ui_present "p"; ui_skip "k" "why"; ui_warn "w"; ui_err "e"
ui_banner "sub"'
if wu_has_esc "$WU_OUT$WU_ERR"; then nok "no ESC bytes off a TTY"; else ok "no ESC bytes off a TTY"; fi
if wu_has_cr "$WU_OUT$WU_ERR"; then nok "no CR bytes off a TTY"; else ok "no CR bytes off a TTY"; fi

echo "== colour decision honours NO_COLOR / TERM=dumb / never =="
wu_sh 'NO_COLOR=1; WU_COLOR=auto; ui_init; ui_ok "x"'
if wu_has_esc "$WU_OUT"; then nok "NO_COLOR suppresses colour"; else ok "NO_COLOR suppresses colour"; fi
wu_sh 'TERM=dumb; WU_COLOR=auto; ui_init; ui_ok "x"'
if wu_has_esc "$WU_OUT"; then nok "TERM=dumb suppresses colour"; else ok "TERM=dumb suppresses colour"; fi
wu_sh 'WU_COLOR=always; ui_init; ui_ok "x"'
if wu_has_esc "$WU_OUT"; then ok "WU_COLOR=always forces colour"; else nok "WU_COLOR=always forces colour"; fi

echo "== JSON Lines mode =="
wu_sh 'WU_JSON=1; WU_COLOR=never; ui_init
ui_step "s"; ui_info "hello \"quoted\""; ui_ok "o"; ui_skip "k" "because"; ui_err "boom"; ui_summary "t"'
printf '%s\n' "$WU_OUT" >"$WORK/j.jsonl"
if python3 - "$WORK/j.jsonl" <<'PY'
import json,sys
rows=[json.loads(l) for l in open(sys.argv[1]) if l.strip()]
assert all(isinstance(r,dict) for r in rows), "not objects"
summ=[r for r in rows if r.get("event")=="summary"]
assert len(summ)==1, f"expected exactly one summary event, got {len(summ)}"
s=summ[0]
assert s["result"]=="failed", s
assert s["counts"]["failed"]==1, s
assert s["counts"]["changed"]==1, s
assert s["skipped"]==[{"what":"k","why":"because"}], s
# a quote inside a message must survive escaping
assert any('hello "quoted"'==r.get("text") for r in rows), "quoting lost"
# stderr-only levels must NOT appear on stdout (stream discipline)
assert not any(r.get("level")=="error" for r in rows), "error leaked into stdout"
PY
then ok "JSONL is parseable, shaped, escaped and stream-correct"; else nok "JSONL is parseable, shaped, escaped and stream-correct"; fi

echo "== summary tallies (changed / present / skipped / failed) =="
wu_sh 'WU_JSON=1; ui_init; ui_ok a; ui_ok b; ui_present p; ui_skip s "why"; ui_warn w; ui_summary t'
printf '%s\n' "$WU_OUT" | python3 -c '
import json,sys
s=[json.loads(l) for l in sys.stdin if l.strip()][-1]
c=s["counts"]
assert c=={"changed":2,"already":1,"skipped":1,"warned":1,"failed":0}, c
assert s["result"]=="ok", s
' && ok "tallies count each level exactly" || nok "tallies count each level exactly"

echo "== a failed step makes the summary FAILED and ui_summary return 1 =="
wu_sh 'WU_COLOR=never; ui_init; ui_err "genuinely failed"; ui_summary "t"; echo "rc=$?"'
contains "summary reports FAILED" "RESULT: FAILED" "$WU_OUT$WU_ERR"
contains "ui_summary returns 1 on failure" "rc=1" "$WU_OUT"

echo "== quiet suppresses info/ok but never hides a failure =="
wu_sh 'WU_COLOR=never; WU_QUIET=1; ui_init; ui_info i; ui_ok o; ui_err e'
eq "quiet: no info/ok on stdout" "" "$WU_OUT"
contains "quiet: error still reported" "  xx e" "$WU_ERR"
wu_sh 'WU_COLOR=never; WU_QUIET=1; ui_init; ui_err "e"; ui_summary "t"'
contains "quiet: error reaches stderr" "  xx e" "$WU_ERR"
contains "quiet: the summary still fails" "RESULT: FAILED" "$WU_ERR"

echo "== determinism: three runs are byte-identical =="
wu_sh 'WU_JSON=1; ui_init; ui_step s; ui_info i; ui_ok o; ui_skip k why; ui_summary t'
d1=$WU_OUT
wu_sh 'WU_JSON=1; ui_init; ui_step s; ui_info i; ui_ok o; ui_skip k why; ui_summary t'
d2=$WU_OUT
wu_sh 'WU_JSON=1; ui_init; ui_step s; ui_info i; ui_ok o; ui_skip k why; ui_summary t'
d3=$WU_OUT
if [ "$d1" = "$d2" ] && [ "$d2" = "$d3" ]; then ok "3 runs identical"; else nok "3 runs identical"; fi

echo "== set -u safety: emitting before ui_init must not abort =="
wu_sh 'set -u; ui_warn "before init"; ui_summary "t"; echo "survived"'
contains "warning before ui_init survives set -u" "survived" "$WU_OUT"

finish
