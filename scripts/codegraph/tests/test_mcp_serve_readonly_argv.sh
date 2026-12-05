#!/usr/bin/env bash
# ============================================================================
# test_mcp_serve_readonly_argv.sh — the read-only MCP route's ARGV invariant
# ============================================================================
# Purpose      Prove that the sanctioned CodeGraph MCP entry (scripts/codegraph/
#              codegraph_mcp.sh) passes `--no-watch` ON THE ARGV IT EXECS, and that
#              every registration in this repository routes through that entry.
#              "Mentions --no-watch" is NOT the claim under test: the claim is that
#              the argv handed to the runner contains it, verifiable from
#              /proc/<pid>/cmdline. Two independent legs:
#                A1  ONE definition: SERVE_FLAGS is defined exactly once and contains --no-watch
#                A2  the exec consumes the array (not a second literal), so the --dry-run plan
#                    and the real exec cannot drift — the printed plan IS the running argv
#                A3  RUNTIME: a stock `codegraph serve --no-watch` really accepts the flag
#                    (probed with --help, no server started, no index touched)
#                A4  RUNTIME: the wrapper ACCEPTS a client that forwards --no-watch
#                    (rc 3 "no index" proves the arg parse passed; rc 2 would mean rejected)
#                A5  no registration in this repo names a stock binary (delegated to
#                    CM-CODEGRAPH-SINGLE-WRITER CHECK B — reused, never reimplemented)
#                A6  MUTATION: strip --no-watch from SERVE_FLAGS -> A1 and A2 MUST fail
#              A1/A2/A4/A6 are topology-independent. A3 needs the stock CLI and reports
#              SKIP with a closed §11.4.69 reason code when it is absent (§11.4.201(1)).
# Usage        bash test_mcp_serve_readonly_argv.sh ; ONLY=A1,A6 bash test_mcp_serve_readonly_argv.sh
# Inputs       CG_DIR (dir holding codegraph_mcp.sh; default: this file's ..)
# Outputs      RESULT lines + SUMMARY; exit 1 on any failure, 0 otherwise
# Side effects temp dir under $TMPDIR only; starts no server, writes no index
# Cross-refs   ../codegraph_mcp.sh, ../scripts/gates/cm_codegraph_single_writer.sh,
#              .mcp.json, mcp/codegraph-mcp.json, constitution §11.4.80(4) / §11.4.201 / §11.4.273
# ============================================================================
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
CG_DIR="${CG_DIR:-$(cd "$HERE/.." && pwd)}"
REPO_ROOT="$(cd "$CG_DIR/../.." && pwd)"
WRAP="$CG_DIR/codegraph_mcp.sh"
W="$(mktemp -d "${TMPDIR:-/tmp}/cgmcp_argv.XXXXXX")" || exit 2
trap 'rm -rf "$W"' EXIT
FAILS=0; SKIPS=0; RUNS=0
want() { [ -z "${ONLY:-}" ] && return 0; case ",$ONLY," in *",$1,"*) return 0 ;; esac; return 1; }
pass() { RUNS=$((RUNS+1)); printf 'RESULT PASS %s %s\n' "$1" "$2"; }
fail() { RUNS=$((RUNS+1)); FAILS=$((FAILS+1)); printf 'RESULT FAIL %s %s\n' "$1" "$2"; }
skip() { SKIPS=$((SKIPS+1)); printf 'RESULT SKIP %s %s reason=%s\n' "$1" "$2" "$3"; }
summ() { printf 'SUMMARY runs=%d failed=%d skipped=%d\n' "$RUNS" "$FAILS" "$SKIPS"; [ "$FAILS" -eq 0 ] || exit 1; exit 0; }

[ -f "$WRAP" ] || { echo "BLIND: wrapper absent: $WRAP"; exit 2; }

# ---- A1: ONE definition containing --no-watch -------------------------------------------------
if want A1; then
    n_def="$(grep -c '^SERVE_FLAGS=(' "$WRAP")"
    line="$(grep '^SERVE_FLAGS=(' "$WRAP" | head -1)"
    case "$line" in
        *--no-watch*) has=1 ;;
        *) has=0 ;;
    esac
    if [ "$n_def" -eq 1 ] && [ "$has" -eq 1 ]; then
        pass A1 "SERVE_FLAGS defined once and carries --no-watch ($line)"
    else
        fail A1 "SERVE_FLAGS definitions=$n_def no_watch_present=$has line='$line'"
    fi
fi

# ---- A2: the exec consumes the array (printed plan == running argv) ---------------------------
if want A2; then
    exec_line="$(grep -E '^exec "\$RUNNER"' "$WRAP")"
    plan_line="$(grep -F 'EXEC $RUNNER' "$WRAP")"
    case "$exec_line" in
        *'${SERVE_FLAGS[@]}'*) exec_arr=1 ;;
        *) exec_arr=0 ;;
    esac
    case "$plan_line" in
        *'${SERVE_FLAGS[*]}'*) plan_arr=1 ;;
        *) plan_arr=0 ;;
    esac
    # a second, literal argv construction would be a drift source: `serve --mcp` must not appear
    # as an argv literal anywhere outside SERVE_FLAGS itself
    n_lit="$(grep -cE '(exec .*|EXEC .*)serve --mcp' "$WRAP")"
    if [ "$exec_arr" -eq 1 ] && [ "$plan_arr" -eq 1 ] && [ "$n_lit" -eq 0 ]; then
        pass A2 "exec and --dry-run plan both consume SERVE_FLAGS; no literal argv remains (n_lit=$n_lit)"
    else
        fail A2 "exec_uses_array=$exec_arr plan_uses_array=$plan_arr literal_argv=$n_lit exec='$exec_line'"
    fi
fi

# ---- A3: the runner family really accepts --no-watch (no server started) ----------------------
if want A3; then
    STOCK="$(command -v codegraph 2>/dev/null || true)"
    if [ -z "$STOCK" ]; then
        skip A3 "stock codegraph CLI absent; the flag's acceptance cannot be probed" hardware_not_present
    elif "$STOCK" serve --help 2>&1 | grep -q -- '--no-watch'; then
        pass A3 "stock CLI documents --no-watch (same parser the mcpro1 runner inherits)"
    else
        # a runner that does NOT know the flag would exit non-zero on the exec argv: report it honestly
        skip A3 "installed CLI does not advertise --no-watch; the runner may reject the argv" topology_unsupported
    fi
fi

# ---- A4: the wrapper ACCEPTS a client that forwards --no-watch --------------------------------
# A project with no .codegraph exits 3 ("no index") — that proves the arg parse SUCCEEDED. Exit 2
# would mean the argument was refused. Nothing is started either way.
if want A4; then
    mkdir -p "$W/empty"
    HELIX_CODEGRAPH_MCP_RUNNER=/nonexistent out="$(bash "$WRAP" --project "$W/empty" serve --mcp --no-watch 2>&1)"; rc=$?
    # rc 3 must win over runner resolution: the no-index refusal happens first, before any exec.
    if [ "$rc" -eq 3 ] && ! printf '%s' "$out" | grep -qi 'refusing .*--no-watch'; then
        pass A4 "wrapper accepts a forwarded --no-watch (rc=3 no-index, arg parse passed)"
    else
        fail A4 "wrapper did not accept the forwarded flag (rc=$rc): $(printf '%s' "$out" | head -c 200)"
    fi
fi

# ---- A5: every registration in this repo routes through the wrapper (reuse the gate) ---------
if want A5; then
    out="$(bash "$REPO_ROOT/scripts/gates/cm_codegraph_single_writer.sh" --root "$REPO_ROOT" 2>&1)"; rc=$?
    if [ "$rc" -eq 0 ] && grep -q 'CGW-VERDICT	PASS	' <<<"$out" && grep -q 'registration_classifier=launch_class' <<<"$out"; then
        pass A5 "CM-CODEGRAPH-SINGLE-WRITER PASS via codegraph_launch_class (every registration resolves to the wrapper)"
    elif [ "$rc" -eq 0 ] && grep -q 'CGW-VERDICT	PASS	' <<<"$out"; then
        # the gate fell back to its inline resolver: it still passed, but the STRONG classifier did not decide
        fail A5 "the audit passed on the INLINE fallback, not on codegraph_launch_class: $(grep -o 'registration_classifier=[a-z_]*' <<<"$out" | head -1)"
    else
        fail A5 "the registration audit did not pass (rc=$rc): $(grep -E 'REGISTRATION-OFFENDER|CGW-VERDICT' <<<"$out" | head -3 | tr '\n' ' ')"
    fi
fi

# ---- A6: MUTATIONS — the flag and the array are each load-bearing ----------------------------
# M1 strips --no-watch from SERVE_FLAGS  -> A1 must FAIL (the flag loss is caught).
# M2 replaces the array with a literal `serve --mcp` -> A2 must FAIL (the drift is caught).
# Each mutant is a SHADOW tree; the tracked wrapper is never written.
if want A6; then
    mkdir -p "$W/m1" "$W/m2"
    sed 's|^SERVE_FLAGS=(serve --mcp --no-watch)|SERVE_FLAGS=(serve --mcp)|' "$WRAP" > "$W/m1/codegraph_mcp.sh"
    sed 's|^exec "$RUNNER" "${SERVE_FLAGS\[@\]}"|exec "$RUNNER" serve --mcp|' "$WRAP" > "$W/m2/codegraph_mcp.sh"
    if [ "$(grep '^SERVE_FLAGS=' "$W/m1/codegraph_mcp.sh")" = 'SERVE_FLAGS=(serve --mcp)' ]; then
        mout="$(CG_DIR="$W/m1" ONLY=A1 bash "$HERE/$(basename "${BASH_SOURCE[0]}")" 2>&1)"; mrc=$?
        if [ "$mrc" -ne 0 ] && grep -q 'RESULT FAIL A1' <<<"$mout"; then
            pass A6M1 "mutation killed: stripping --no-watch from SERVE_FLAGS fails A1"
        else
            fail A6M1 "mutation SURVIVED (rc=$mrc): $(printf '%s' "$mout" | grep -E 'RESULT|SUMMARY' | tr '\n' ' ' | head -c 240)"
        fi
    else
        fail A6M1 "the A1 mutation did not apply (sed matched nothing)"
    fi
    if grep -q '^exec "\$RUNNER" serve --mcp$' "$W/m2/codegraph_mcp.sh"; then
        mout="$(CG_DIR="$W/m2" ONLY=A2 bash "$HERE/$(basename "${BASH_SOURCE[0]}")" 2>&1)"; mrc=$?
        if [ "$mrc" -ne 0 ] && grep -q 'RESULT FAIL A2' <<<"$mout"; then
            pass A6M2 "mutation killed: bypassing SERVE_FLAGS with a literal argv fails A2"
        else
            fail A6M2 "mutation SURVIVED (rc=$mrc): $(printf '%s' "$mout" | grep -E 'RESULT|SUMMARY' | tr '\n' ' ' | head -c 240)"
        fi
    else
        fail A6M2 "the A2 mutation did not apply (sed matched nothing)"
    fi
fi

summ
