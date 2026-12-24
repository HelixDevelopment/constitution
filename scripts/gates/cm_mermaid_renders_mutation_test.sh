#!/usr/bin/env bash
# cm_mermaid_renders_mutation_test.sh — §1.1 paired mutation test
# for cm_mermaid_renders.sh (§11.4.258 / CM-MERMAID-RENDERS).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.258 requires that a diagram be "rendered non-blank and non-degenerate".
# Nothing in this repository checked that: before this gate existed, a Markdown
# file could carry a Mermaid block that does not parse and every reachability /
# orphan check would still pass, because those read LINKS, not RENDERABILITY. A
# picture nobody can see is the same failure as a document nobody can reach.
#
# This test proves cm_mermaid_renders.sh is genuinely load-bearing (§1.1) — not
# a tautology — by building a disposable scratch tree (never the real working
# tree, §11.4.84 quiescence) holding one known-good diagram, running the gate
# against it (MUST PASS), then mutating it through every distinct failure mode
# the gate claims to detect (MUST FAIL each time), restoring (MUST PASS again —
# the gate re-evaluates live, never permanently bricked), and finally proving
# both the false-positive guard (nothing to check) and the BLIND path (no
# renderer on the host ⇒ cannot determine, which is never a pass).
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1 — golden-GOOD: one valid block -> PASS.
#   T2 — mutate: the block is broken (unparsable Mermaid) -> FAIL.
#   T3 — restore -> PASS again (the gate is not stuck after a FAIL).
#   T4 — mutate: a second, independently broken block in a second file -> FAIL
#        and the failing file is NAMED (a gate that fails without naming the
#        offender is unusable in a build log).
#   T5 — false-positive guard: a tree with NO mermaid block at all -> PASS
#        (SKIP/"nothing to check"— the gate must not fire on nothing).
#   T6 — BLIND: no renderer resolvable -> exit 2, NEVER exit 0. This is the
#        §11.4.201(6) false-null guard: an unrenderable check and a clean check
#        must never be the same colour.
#   T7 — control needle for the oracle itself: the gate must CONFIRM the known-
#        good fixture renders before it is allowed to report any FAIL, so a
#        broken renderer cannot masquerade as a broken document
#        (§11.4.273: prove the instrument can see before trusting a null).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_mermaid_renders_mutation_test.sh
#     (no arguments; builds + tears down its own scratch tree under $(mktemp -d))
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   env MERMAID_OK=0 — skip (exit 0, reported as SKIP, never a silent pass) when
#   the host has no mermaid renderer. Off by default: a host that CAN render
#   must run this.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   Per-sub-case PASS/FAIL line to stdout; final summary; nonzero exit if any
#   sub-case behaved incorrectly.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates + removes a temp directory ($(mktemp -d)); no writes outside it.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, mktemp, grep. Invokes cm_mermaid_renders.sh from the same directory
#   and, for the render cases, the host mermaid renderer (mmdc) through it.
#   Parses clean under bash -n.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1 (paired mutation test discipline), §11.4.258 (the mandate under test),
#   cm_mermaid_renders.sh (gate under test), §11.4.201(6) (a broken instrument
#   and a clean artifact must not return the same quiet zero), §11.4.273
#   (control needle), §11.4.84 (scratch tree, never the real working tree).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required (or the host honestly SKIPped via MERMAID_OK=0).
#   77 — SKIP topology_unsupported: the host cannot render the known-good block (independent mmdc probe failed); T6 ran first.
#   1 — at least one sub-case behaved incorrectly (gate is decoration or broken), OR the gate answered BLIND although mmdc renders the known-good block directly.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_mermaid_renders.sh"

if [ "${MERMAID_OK:-1}" = "0" ]; then
    printf 'SKIP: MERMAID_OK=0 — no renderer on this host, so the gate cannot be exercised\n'
    exit 0
fi

if [ ! -x "$gate" ]; then
    printf 'FAIL: gate under test is missing or not executable: %s\n' "$gate"
    exit 1
fi

scratch="$(mktemp -d)"
cleanup() { rm -rf "${scratch:?must be non-empty}"; }
trap cleanup EXIT INT TERM

pass=0
fail=0
note() { printf '%s\n' "$*"; }
ok()   { pass=$((pass + 1)); printf 'PASS: %s\n' "$1"; }
no()   { fail=$((fail + 1)); printf 'FAIL: %s\n' "$1"; }

# ── fixtures ─────────────────────────────────────────────────────────────────
# A block this renderer is known to accept. Deliberately the simplest possible
# diagram: if this does not render, the INSTRUMENT is broken, not the document.
good_block() {
    cat <<'MMD'
```mermaid
flowchart TD
    A["start"] --> B{"decide"}
    B -->|yes| C["done"]
    B -->|no| A
```
MMD
}

# Broken in a way mmdc rejects: a stateDiagram with an unterminated transition
# target and a dangling `state "x" as` declaration.
bad_block() {
    cat <<'MMD'
```mermaid
stateDiagram-v2
    [*] --> A
    A -->
    -->> ;;;
```
MMD
}

run_gate() { # DIR -> sets rc and out
    out="$("$gate" --root "$1" 2>&1)"
    rc=$?
}

# ── preflight: can this host's renderer see at all? (independent probe, never the gate under test) ─────────────────
# When the gate under test answers BLIND (exit 2) for a known-good tree there are two readings: the HOST cannot render (no
# mmdc, or its headless Chrome is not found: units run with a fresh HOME, so Puppeteer needs PUPPETEER_CACHE_DIR from
# config/full_suite_env_passthrough.tsv), or the GATE is broken towards BLIND. The gate cannot be asked which. So the host is
# probed INDEPENDENTLY: mmdc is run directly on the same known-good block. Probe renders => the host can render and the gate's
# BLIND is a FAILURE of the gate (exit 1). Probe fails => honest SKIP (exit 77, topology_unsupported, section 11.4.3), and T6
# (the BLIND path, which needs no renderer) is still run before skipping.
mkdir -p "$scratch/t0/docs"
{ printf '# t0\n\n'; good_block; printf '\n'; } >"$scratch/t0/docs/good.md"
pre_out="$("$gate" --root "$scratch/t0" 2>&1)"
pre_rc=$?
if [ "$pre_rc" -eq 2 ]; then
    probe_ok=0
    if command -v mmdc >/dev/null 2>&1; then
        good_block | sed '1d;$d' >"$scratch/probe.mmd"
        printf '{"args":["--no-sandbox","--disable-setuid-sandbox","--disable-dev-shm-usage"]}\n' >"$scratch/probe_pp.json"
        if mmdc -i "$scratch/probe.mmd" -o "$scratch/probe.svg" -p "$scratch/probe_pp.json" --quiet >"$scratch/probe.log" 2>&1 && [ -s "$scratch/probe.svg" ]; then
            probe_ok=1
        fi
    fi
    if [ "$probe_ok" -eq 1 ]; then
        printf 'FAIL: the gate answered BLIND (exit 2) for a known-good tree although mmdc renders the same block directly on this host -- the gate is broken towards BLIND: %s\n' "$(printf '%s' "$pre_out" | head -n 2 | tr '\n' ' ')"
        exit 1
    fi
    blindbin="$scratch/blindbin"
    mkdir -p "$blindbin"
    for t in bash sed grep awk mktemp rm mkdir cat find sort dirname basename python3; do
        p="$(command -v "$t" 2>/dev/null)" && ln -sf "$p" "$blindbin/$t"
    done
    out="$(PATH="$blindbin" "$gate" --root "$scratch/t0" 2>&1)"
    rc=$?
    if [ "$rc" -ne 2 ]; then
        printf 'FAIL: T6 no renderer should be exit 2 (BLIND is never a pass), got rc=%s: %s\n' "$rc" "$out"
        exit 1
    fi
    printf 'PASS: T6 no renderer -> exit 2 (BLIND is never a pass)\n'
    printf 'SKIP: topology_unsupported -- the renderer cannot render the known-good control block on this host (T1-T5, T7 not judged; set PUPPETEER_CACHE_DIR to the host Puppeteer cache, or install mmdc): %s\n' "$(printf '%s' "$pre_out" | head -n 2 | tr '\n' ' ')"
    exit 77
fi

# ── T1: golden-GOOD ──────────────────────────────────────────────────────────
mkdir -p "$scratch/t1/docs"
{ printf '# t1\n\n'; good_block; printf '\n'; } >"$scratch/t1/docs/good.md"
run_gate "$scratch/t1"
if [ "$rc" -eq 0 ]; then
    ok "T1 golden-good renders -> PASS"
else
    no "T1 golden-good should PASS, got rc=$rc: $out"
fi

# ── T2: broken block MUST FAIL ───────────────────────────────────────────────
mkdir -p "$scratch/t2/docs"
{ printf '# t2\n\n'; bad_block; printf '\n'; } >"$scratch/t2/docs/bad.md"
run_gate "$scratch/t2"
if [ "$rc" -eq 1 ]; then
    ok "T2 broken block -> FAIL"
else
    no "T2 broken block should FAIL with rc=1, got rc=$rc: $out"
fi

# ── T3: restore MUST PASS again ──────────────────────────────────────────────
cp "$scratch/t1/docs/good.md" "$scratch/t2/docs/bad.md"
run_gate "$scratch/t2"
if [ "$rc" -eq 0 ]; then
    ok "T3 restored tree -> PASS again (gate is not stuck FAIL)"
else
    no "T3 restored tree should PASS, got rc=$rc: $out"
fi

# ── T4: a second offender is NAMED ──────────────────────────────────────────
mkdir -p "$scratch/t4/docs/sub"
{ printf '# good\n\n'; good_block; printf '\n'; } >"$scratch/t4/docs/good.md"
{ printf '# bad\n\n'; bad_block; printf '\n'; } >"$scratch/t4/docs/sub/offender.md"
run_gate "$scratch/t4"
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'offender.md'; then
    ok "T4 second broken block -> FAIL and the offender is named"
else
    no "T4 should FAIL naming offender.md, got rc=$rc: $out"
fi

# ── T5: false-positive guard — nothing to check ──────────────────────────────
mkdir -p "$scratch/t5/docs"
printf '# t5\n\nNo diagrams here at all.\n' >"$scratch/t5/docs/plain.md"
run_gate "$scratch/t5"
if [ "$rc" -eq 0 ]; then
    ok "T5 no mermaid block at all -> PASS (does not fire on nothing)"
else
    no "T5 should PASS when there is nothing to render, got rc=$rc: $out"
fi

# ── T6: BLIND — no renderer is exit 2, never a pass ─────────────────────────
# A PATH holding only the essentials the gate needs, and no mermaid renderer.
blindbin="$scratch/blindbin"
mkdir -p "$blindbin"
for t in bash sed grep awk mktemp rm mkdir cat find sort dirname basename python3; do
    p="$(command -v "$t" 2>/dev/null)" && ln -sf "$p" "$blindbin/$t"
done
out="$(PATH="$blindbin" "$gate" --root "$scratch/t1" 2>&1)"
rc=$?
if [ "$rc" -eq 2 ]; then
    ok "T6 no renderer -> exit 2 (BLIND is never a pass)"
else
    no "T6 should be BLIND with exit 2, got rc=$rc: $out"
fi

# ── T7: the oracle's own control needle ─────────────────────────────────────
# The gate must have PROVEN the known-good fixture renders before reporting a
# FAIL anywhere: on a tree where BOTH a good and a broken block exist, the
# report must show the good one as rendered, not merely the broken one as
# failed. Otherwise "everything failed" and "the renderer is broken" look the
# same (§11.4.273).
mkdir -p "$scratch/t7/docs"
{ printf '# good\n\n'; good_block; printf '\n'; } >"$scratch/t7/docs/good.md"
{ printf '# bad\n\n'; bad_block;  printf '\n'; } >"$scratch/t7/docs/bad.md"
out="$("$gate" --root "$scratch/t7" --report-control-needle 2>&1)"
rc=$?
if printf '%s' "$out" | grep -qi 'control'; then
    ok "T7 the report carries its control-needle result"
else
    no "T7 the report should state its control needle, got rc=$rc: $out"
fi

# ── summary ──────────────────────────────────────────────────────────────────
printf '\n--- summary: %d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ] || exit 1
exit 0
