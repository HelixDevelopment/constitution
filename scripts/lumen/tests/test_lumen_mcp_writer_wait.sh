#!/usr/bin/env bash
# test_lumen_mcp_writer_wait.sh — hermetic tests of the lumen_mcp.sh concurrent-writer handling
#
# ── Purpose ─────────────────────────────────────────────────────────────
# Prove, with no real Lumen index, no embedder and no network, that scripts/lumen/lumen_mcp.sh:
#   W01 serves (rc 0, no stderr) when no writer exists                     [positive control]
#   W02 does NOT treat a non-lumen process that merely quotes `<lumen> index <root>` as a writer
#   W03 does NOT treat a non-lumen process quoting `lumen-x index <root>` as a writer
#   W04 waits for a REAL writer that is still alive after the bound, then serves with ONE warning line
#   W05 waits for a REAL writer that finishes inside the bound, then serves with ONE notice line
#   W06 LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1 serves at once, with ONE notice line
#   W07 an invalid LUMEN_MCP_WRITER_WAIT / LUMEN_MCP_WRITER_POLL is a usage error (exit 2); 0 and empty are valid
#   W08 a writer started with a RELATIVE root (`lumen index .`) is resolved against the WRITER's cwd
#   W09 a process with a matching argv whose /proc/<pid>/exe cannot be read counts as a writer
#       (conservative, §11.4.201(4)); proven with a non-dumpable process
#   W10 the wrapper never exits 5 (the exit-5 refusal was removed)
#
# ── How the fixtures work ───────────────────────────────────────────────
# The "lumen" binary is a COPY of bash named `lumen` in the scratch dir, so a writer process started
# as `<scratch>/bin/lumen index <root>` has /proc/<pid>/exe == that copy (a real lumen-named binary),
# exactly like the real indexer. bash runs the file named `index` (resp. `stdio`) in its cwd as its
# script. Carriers are python3 processes whose argv merely contains the words. The wrapper under test
# is the real script on the real /proc. These are logic tests of the wrapper with fixture processes;
# they are NOT live evidence about the real lumen indexer (§11.4.289(C)).
#
# ── Usage ───────────────────────────────────────────────────────────────
#   test_lumen_mcp_writer_wait.sh            # exit 0 iff every case passes
#   WRAP=<path> test_lumen_mcp_writer_wait.sh # run against another copy (mutation runs)
# ── Outputs ── one "Wnn PASS|FAIL <detail>" line per case; final "cases=N failed=M".
# ── Side-effects ── writes only under a mktemp -d scratch dir (removed on exit); every fixture
#    process it starts is killed by its exact pid. It never sets HOME and never touches a real index.
# ── Dependencies ── bash, python3 (stdlib), coreutils.
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
WRAP="${WRAP:-$HERE/../lumen_mcp.sh}"
SCRATCH="$(mktemp -d "${TMPDIR:-/tmp}/lumen_ww.XXXXXX")"; : "${SCRATCH:?}"
PIDS=()
cleanup() {
    local p
    for p in "${PIDS[@]:-}"; do [ -n "$p" ] && kill "$p" 2>/dev/null; done
    rm -rf -- "${SCRATCH:?}"
}
trap cleanup EXIT
FAILED=0; CASES=0
ok()  { CASES=$((CASES + 1)); echo "W$1 PASS ${2:-}"; }
bad() { CASES=$((CASES + 1)); FAILED=$((FAILED + 1)); echo "W$1 FAIL ${2:-}"; }

# ---- fixtures ----------------------------------------------------------------------------------
export XDG_DATA_HOME="$SCRATCH/xdg"; mkdir -p "$XDG_DATA_HOME/lumen/c1" "$SCRATCH/proj" "$SCRATCH/bin" "$SCRATCH/wd"
PROJ="$(cd "$SCRATCH/proj" && pwd -P)"
python3 -I - "$XDG_DATA_HOME/lumen/c1/index.db" "$PROJ" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1]); c.execute("create table projects(path text)")
c.execute("insert into projects values(?)", (sys.argv[2],)); c.commit()
PY
BIN="$SCRATCH/bin/lumen"; cp "$(command -v bash)" "$BIN"; chmod +x "$BIN"
export LUMEN_BIN="$BIN"
# writer script: lives for $WRITER_SECS; two commands so bash does not exec-optimise it away
printf 'sleep "${WRITER_SECS:-60}"\nexit 0\n' > "$SCRATCH/wd/index"
cp "$SCRATCH/wd/index" "$PROJ/index"
# serve script, run by `exec $LUMEN_BIN stdio` inside the project root
cat > "$PROJ/stdio" <<'SRV'
read -r l
printf '%s\n' '{"jsonrpc":"2.0","id":1,"result":"FAKE-SERVED"}'
exit 0
SRV
unset LUMEN_MCP_ALLOW_CONCURRENT_INDEX LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL LUMEN_MCP_PROJECT

start_writer() { # $1 secs, $2 cwd, $3 root arg -> sets WP
    ( cd "$2" && WRITER_SECS="$1" exec "$BIN" index "$3" ) >/dev/null 2>&1 &
    WP=$!; PIDS+=("$WP"); sleep 0.5
}
start_carrier() { # $@ extra argv words -> sets CP
    python3 -I -c 'import time; time.sleep(60)' "$@" >/dev/null 2>&1 &
    CP=$!; PIDS+=("$CP"); sleep 0.5
}
start_nondumpable_carrier() { # argv words follow; the process makes itself non-dumpable
    python3 -I -c 'import ctypes, time; ctypes.CDLL(None).prctl(4, 0, 0, 0, 0); time.sleep(60)' "$@" >/dev/null 2>&1 &
    CP=$!; PIDS+=("$CP"); sleep 0.5
}
stop() { kill "$1" 2>/dev/null; wait "$1" 2>/dev/null; }
run_wrap() { # serve once; sets RC OUT ERR EL (elapsed seconds)
    local t0=$SECONDS
    echo '{"jsonrpc":"2.0","id":1,"method":"ping"}' | (cd "$SCRATCH" && timeout 60 bash "$WRAP" --project "$PROJ") >"$SCRATCH/out" 2>"$SCRATCH/err"
    RC=$?; EL=$((SECONDS - t0)); OUT="$(cat "$SCRATCH/out")"; ERR="$(cat "$SCRATCH/err")"
}
served() { [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -Fq 'FAKE-SERVED'; }
lines()  { [ -z "$ERR" ] && echo 0 || printf '%s\n' "$ERR" | wc -l; }
cmd_of() { tr '\0' ' ' < "/proc/$1/cmdline" 2>/dev/null; }

# ---- W01 positive control: no writer ----------------------------------------------------------
run_wrap
if served && [ -z "$ERR" ]; then ok 01 "served, rc=0, stderr empty"; else bad 01 "rc=$RC out=[$OUT] err=[$ERR]"; fi

# ---- W02 carrier quoting the real binary path (exe = python3) ---------------------------------
start_carrier "$BIN" index "$PROJ"
needle="$(cmd_of "$CP")"
if ! printf '%s' "$needle" | grep -Fq "$BIN index $PROJ"; then
    bad 02 "control needle: carrier argv lacks the triple [$needle] (fixture blind)"
else
    run_wrap
    if served && [ -z "$ERR" ]; then ok 02 "carrier quoting '<lumen> index <root>' is not a writer"; else bad 02 "rc=$RC err=[$ERR]"; fi
fi
stop "$CP"

# ---- W03 carrier quoting lumen-x ----------------------------------------------------------------
start_carrier lumen-x index "$PROJ"
needle="$(cmd_of "$CP")"
if ! printf '%s' "$needle" | grep -Fq "lumen-x index $PROJ"; then
    bad 03 "control needle: carrier argv lacks the triple [$needle]"
else
    run_wrap
    if served && [ -z "$ERR" ]; then ok 03 "carrier quoting 'lumen-x index <root>' is not a writer"; else bad 03 "rc=$RC err=[$ERR]"; fi
fi
stop "$CP"

# ---- W04 real writer outlives the bound ----------------------------------------------------------
start_writer 60 "$SCRATCH/wd" "$PROJ"
exe="$(readlink "/proc/$WP/exe" 2>/dev/null)"
if [ "$exe" != "$BIN" ]; then
    bad 04 "control needle: writer exe is [$exe], expected [$BIN] (fixture is not a lumen binary)"
else
    export LUMEN_MCP_WRITER_WAIT=3 LUMEN_MCP_WRITER_POLL=1
    run_wrap
    if served && [ "$(lines)" -eq 1 ] && printf '%s' "$ERR" | grep -q 'WARNING' && printf '%s' "$ERR" | grep -Fq "pid $WP" && [ "$EL" -ge 3 ] && [ "$EL" -lt 15 ]; then
        ok 04 "waited ${EL}s, served, one warning naming pid $WP"
    else
        bad 04 "rc=$RC el=$EL lines=$(lines) out=[$OUT] err=[$ERR]"
    fi
    unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
fi
stop "$WP"

# ---- W05 real writer finishes inside the bound --------------------------------------------------
start_writer 3 "$SCRATCH/wd" "$PROJ"
export LUMEN_MCP_WRITER_WAIT=30 LUMEN_MCP_WRITER_POLL=1
run_wrap
if served && [ "$(lines)" -eq 1 ] && printf '%s' "$ERR" | grep -q 'finished' && ! printf '%s' "$ERR" | grep -q 'WARNING' && [ "$EL" -ge 2 ] && [ "$EL" -lt 15 ]; then
    ok 05 "waited ${EL}s for the writer to finish, served, one notice"
else
    bad 05 "rc=$RC el=$EL lines=$(lines) out=[$OUT] err=[$ERR]"
fi
unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
stop "$WP"

# ---- W06 bypass serves at once ------------------------------------------------------------------
start_writer 60 "$SCRATCH/wd" "$PROJ"
export LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1 LUMEN_MCP_WRITER_WAIT=30
run_wrap
if served && [ "$(lines)" -eq 1 ] && printf '%s' "$ERR" | grep -Fq 'LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1' && [ "$EL" -lt 5 ]; then
    ok 06 "bypass served in ${EL}s with one notice"
else
    bad 06 "rc=$RC el=$EL lines=$(lines) err=[$ERR]"
fi
unset LUMEN_MCP_ALLOW_CONCURRENT_INDEX LUMEN_MCP_WRITER_WAIT
stop "$WP"

# ---- W07 invalid configuration is a usage error -------------------------------------------------
w7=""
for v in abc -1 1.5 " 3"; do
    LUMEN_MCP_WRITER_WAIT="$v" bash "$WRAP" --project "$PROJ" --dry-run >/dev/null 2>&1; rc=$?
    [ "$rc" -eq 2 ] || w7="$w7 WAIT='$v'->$rc"
done
for v in 0 abc; do
    LUMEN_MCP_WRITER_POLL="$v" bash "$WRAP" --project "$PROJ" --dry-run >/dev/null 2>&1; rc=$?
    [ "$rc" -eq 2 ] || w7="$w7 POLL='$v'->$rc"
done
for v in 0 ""; do  # 0 = do not wait; empty = unset = the default
    LUMEN_MCP_WRITER_WAIT="$v" bash "$WRAP" --project "$PROJ" --dry-run >/dev/null 2>&1; rc=$?
    [ "$rc" -eq 0 ] || w7="$w7 WAIT='$v'->$rc(expected 0)"
done
if [ -z "$w7" ]; then ok 07 "invalid WAIT/POLL values exit 2; WAIT=0 and empty accepted"; else bad 07 "$w7"; fi

# ---- W08 relative root resolved against the writer's cwd ----------------------------------------
start_writer 60 "$PROJ" .
export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
run_wrap
if served && printf '%s' "$ERR" | grep -q 'WARNING' && printf '%s' "$ERR" | grep -Fq "pid $WP"; then
    ok 08 "'lumen index .' started in the project root is detected"
else
    bad 08 "rc=$RC err=[$ERR]"
fi
unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
stop "$WP"

# ---- W09 unreadable exe counts conservatively ---------------------------------------------------
start_nondumpable_carrier "$BIN" index "$PROJ"
if readlink "/proc/$CP/exe" >/dev/null 2>&1; then
    bad 09 "control needle: /proc/$CP/exe is readable; the non-dumpable fixture did not take effect"
else
    export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
    run_wrap
    if served && printf '%s' "$ERR" | grep -q 'WARNING' && printf '%s' "$ERR" | grep -Fq "pid $CP"; then
        ok 09 "unreadable exe with matching argv is treated as a writer"
    else
        bad 09 "rc=$RC err=[$ERR]"
    fi
    unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
fi
stop "$CP"

# ---- W10 no exit 5 anywhere -----------------------------------------------------------------------
if grep -Eq '(^|[^0-9])die 5([^0-9]|$)' "$WRAP"; then bad 10 "the wrapper still has a 'die 5' path"; else ok 10 "no exit-5 refusal path in the wrapper"; fi

echo "cases=$CASES failed=$FAILED"
[ "$FAILED" -eq 0 ]
