#!/usr/bin/env bash
# cm_killpg_pgid_guard_mutation_test.sh — §1.1 paired-mutation meta-test for
# CM-KILLPG-PGID-GUARD (anchor §11.4.263).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves CM-KILLPG-PGID-GUARD is NOT a bluff gate: it must FAIL on the exact
# BOB-126 forensic shape (an unguarded process-group signal call — the literal
# defect that SIGKILLed the operator's desktop session seven times over 48h),
# and it must PASS on the anchor's own prescribed guard idiom applied across
# every language class §11.4.263(B) names, PLUS the legitimate ordinary
# single-process `kill -9 $pid` shell idiom (which MUST NEVER be flagged —
# clause 3 of the gate's header design rationale).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_killpg_pgid_guard_mutation_test.sh
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates + removes a temp fixture dir under $TMPDIR (trap-cleaned on EXIT).
#   No network, no commit, no real killpg/kill syscall ever executed — every
#   fixture is inert source TEXT the gate's scanner reads, never runs.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, the sibling gate script. Parses clean under bash -n.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1 (paired mutation), §11.4.263 (the anchor enforced), §11.4.201(1)
#   (false-positive refusal is a FAIL-bluff exactly as a false-negative pass —
#   both directions are tested here), §11.4.28 (gate driven via --root, no
#   hardcoded project path).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — gate FAILs-on-mutation AND PASSes-on-clean for every fixture pair
#       (the §1.1 proof holds).
#   1 — a fixture did not produce its expected verdict (bluff gate, or a
#       false-positive refusal).
#   2 — environment error (gate script missing).
#
# Classification: universal (§11.4.17).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${SCRIPT_DIR}/cm_killpg_pgid_guard.sh"

[ -f "$GATE" ] || { echo "META: gate script missing: $GATE" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/killpg_mut.XXXXXX")"
cleanup() { rm -rf "${TMP:?must be non-empty}"; }
trap cleanup EXIT

rc=0
expect_fail() { # $1=desc  $2=dir
    # A planted violation must end in exit 1 AND an actual FINDING line (review r5 F8 and R5-05). Exit 1 is also the
    # gate's answer for a file it could not read ("cannot read") or analyse ("cannot analyse"), and a run can exit 1
    # with no finding line at all: counting any of these as "the gate caught it" would let a crashing extractor or an
    # unreadable file satisfy every expect_fail. A finding line is one of the four site findings (the summary line
    # "N unguarded ... site(s)" is not one). Any other exit code is a setup error.
    local desc="$1" dir="$2" out grc
    out="$(bash "$GATE" --root "$dir" 2>&1)"; grc=$?
    if [ "$grc" -eq 0 ]; then
        echo "❌ META FAIL: ${desc} — gate PASSed on a planted violation (bluff gate!)"
        rc=1
    elif [ "$grc" -ne 1 ]; then
        echo "❌ META FAIL: ${desc} — gate exited ${grc}, not 1 (a setup or usage error, not a finding)"
        rc=1
    elif printf '%s\n' "$out" | grep -Eq 'FAIL — cannot (read|analyse)'; then
        echo "❌ META FAIL: ${desc} — the gate FAILed because a file could not be read or its extractor CRASHED (cannot read/analyse), not because it found the violation"
        rc=1
    elif ! printf '%s\n' "$out" | grep -Eq "$FINDING_RE"; then
        echo "❌ META FAIL: ${desc} — the gate exited 1 with no finding line (a FAIL with nothing found is not a catch)"
        rc=1
    else
        echo "✅ META OK:   ${desc} — gate correctly FAILed on the mutation"
    fi
}
# verdict <gate> <dir> : the ONE judge of a case or a mutant (review of 91356a6a, F4). 0 = PASS; 1 = FAIL that names a
# finding line; anything else is E<exit>: an exit 1 from "cannot read" / "cannot analyse" (a mutant that crashes the
# extractor) or with no finding line is neither a right verdict nor a kill.
FINDING_RE='FAIL — (UNGUARDED process-group signal call|UNGUARDABLE numeric-literal|non-call reference to killpg|string literal naming killpg)'
verdict() {
    local out r
    out="$(bash "$1" --root "$2" 2>&1)"; r=$?
    if [ "$r" -eq 0 ]; then echo 0
    elif [ "$r" -eq 1 ] && ! grep -Eq 'FAIL — cannot (read|analyse)' <<<"$out" && grep -Eq "$FINDING_RE" <<<"$out"; then echo 1
    else echo "E$r"; fi
}
# finding_ok <exit> <output> <required-substrings> : round 7 (review r6 N3). A case expected to FAIL (exit 1) counts only
# when the output carries a finding line of the gate's own form (FINDING_RE) and no "cannot read/analyse" refusal; a case
# whose required substrings name such a refusal ("cannot ") is judged by those substrings instead. So a gate that keeps
# exit 1 but loses its finding lines (reviewer mutant RV2) no longer passes the corpus and the baseline loops.
# FAILCLOSED_OK: case ids whose designed outcome is the refusal "FAIL — cannot analyse <file>" (an unterminated or
# odd-quote file the tokenizer cannot read; the gate refuses it instead of calling it clean, §11.4.201(4)). They are named
# here, not inferred, so no other case may hide behind a cannot-read line.
FAILCLOSED_OK=" p24 a02 "
failclosed_ok() { case "$FAILCLOSED_OK" in *" $1 "*) return 0 ;; *) return 1 ;; esac; }
finding_ok() {
    local r="$1" out="$2" req="$3" cid="${4:-}"
    [ "$r" -eq 1 ] || return 0
    if [ -n "$cid" ] && failclosed_ok "$cid"; then grep -Eq 'FAIL — cannot analyse' <<<"$out"; return; fi
    case "$req" in *"cannot "*) return 0 ;; esac
    ! grep -Eq 'FAIL.* — cannot (read|analyse)' <<<"$out" && grep -Eq "$FINDING_RE" <<<"$out"
}
expect_pass() { # $1=desc  $2=dir
    local desc="$1" dir="$2"
    if bash "$GATE" --root "$dir" >/dev/null 2>&1; then
        echo "✅ META OK:   ${desc} — gate correctly PASSed on clean fixture"
    else
        echo "❌ META FAIL: ${desc} — gate FAILed on a clean fixture (false-positive refusal, §11.4.201(1))"
        rc=1
    fi
}

# R5-05 self-check of expect_fail (a guard of the test's own instrument, §11.4.201): it must REFUSE an exit 1 that is no
# catch. (a) an unreadable file, (b) an exit 1 with no finding line (a stand-in gate: legal here, it tests the HELPER, not
# the gate), (c) a real finding, which it must accept.
EF="$TMP/ef"; mkdir -p "$EF/unreadable" "$EF/real"
printf 'x = 1\n' > "$EF/unreadable/a.py"; chmod 000 "$EF/unreadable/a.py"
printf 'import os\nos.killpg(os.getpgid(p), 9)\n' > "$EF/real/a.py"
printf '#!/usr/bin/env bash\nexit 1\n' > "$EF/nofinding.sh"
ef_try() { # ef_try <gate> <dir> : prints the helper's verdict word
    ( GATE="$1"; rc=0; expect_fail "ef" "$2" >/dev/null 2>&1; echo "$rc" )
}
if [ "$(id -u)" -ne 0 ]; then
    [ "$(ef_try "$GATE" "$EF/unreadable")" = 1 ] || { echo "❌ META FAIL: expect_fail accepts an unreadable file as a catch (R5-05)"; rc=1; }
else
    echo "SKIPPED: expect_fail unreadable-file self-check (running as root: chmod 000 does not hide a file; named, not passed)"
fi
[ "$(ef_try "$EF/nofinding.sh" "$EF/real")" = 1 ] || { echo "❌ META FAIL: expect_fail accepts exit 1 with no finding line as a catch (R5-05)"; rc=1; }
[ "$(ef_try "$GATE" "$EF/real")" = 0 ] || { echo "❌ META FAIL: expect_fail refuses a real finding (R5-05)"; rc=1; }
chmod 644 "$EF/unreadable/a.py"

echo "======================================================================"
echo "§1.1 paired-mutation meta-test for CM-KILLPG-PGID-GUARD (§11.4.263)"
echo "fixtures under: $TMP"
echo "======================================================================"

# ===================================================================
# 1. The literal BOB-126 shape — bare os.killpg(os.getpgid(proc.pid), ...)
# ===================================================================
MUT1="$TMP/bob126"
mkdir -p "$MUT1"
cat > "$MUT1/reaper.py" <<'PY'
import os, signal

def kill_process_tree(proc):
    # BOB-126: proc.pid was an unset AsyncMock().pid, defaulting via
    # MagicMock.__int__() to 1 -> os.getpgid(1) == 1 -> os.killpg(1, SIGKILL)
    # == kill(-1, SIGKILL) == SIGKILL every process the caller's UID owns.
    os.killpg(os.getpgid(proc.pid), signal.SIGKILL)
PY
expect_fail "BOB-126 literal shape (unguarded os.killpg)" "$MUT1"

CLEAN1="$TMP/bob126_fixed"
mkdir -p "$CLEAN1"
cat > "$CLEAN1/reaper.py" <<'PY'
import os, signal

def kill_process_tree(proc):
    pid = getattr(proc, "pid", None)
    if not isinstance(pid, int) or pid <= 1:
        raise ValueError(f"refusing to signal unsafe pid: {pid!r}")
    pgid = os.getpgid(pid)
    if not isinstance(pgid, int) or pgid <= 1:
        raise ValueError(f"refusing to signal unsafe pgid: {pgid!r}")
    os.killpg(pgid, signal.SIGKILL)
PY
expect_pass "BOB-126 fixed shape (guarded pid+pgid>1 before killpg)" "$CLEAN1"

# ===================================================================
# 2. Go — syscall.Kill(-pgid, sig) unguarded vs guarded
# ===================================================================
MUT2="$TMP/go_bad"
mkdir -p "$MUT2"
cat > "$MUT2/reaper.go" <<'GO'
package main

import "syscall"

func killTree(pgid int) {
	syscall.Kill(-pgid, syscall.SIGKILL)
}
GO
expect_fail "Go unguarded syscall.Kill(-pgid,...)" "$MUT2"

CLEAN2="$TMP/go_good"
mkdir -p "$CLEAN2"
cat > "$CLEAN2/reaper.go" <<'GO'
package main

import (
	"fmt"
	"syscall"
)

func killTree(pgid int) error {
	if pgid <= 1 {
		return fmt.Errorf("refusing to signal unsafe pgid: %d", pgid)
	}
	return syscall.Kill(-pgid, syscall.SIGKILL)
}
GO
expect_pass "Go guarded (pgid>1 checked before syscall.Kill)" "$CLEAN2"

# ===================================================================
# 3. Shell — pkill -g <pgid> unguarded vs guarded
# ===================================================================
MUT3="$TMP/sh_bad"
mkdir -p "$MUT3"
cat > "$MUT3/reaper.sh" <<'SH'
#!/usr/bin/env bash
reap_tree() {
    local pgid="$1"
    pkill -g "$pgid"
}
SH
expect_fail "shell unguarded pkill -g \$pgid" "$MUT3"

CLEAN3="$TMP/sh_good"
mkdir -p "$CLEAN3"
cat > "$CLEAN3/reaper.sh" <<'SH'
#!/usr/bin/env bash
reap_tree() {
    local pgid="$1"
    case "$pgid" in
        ''|*[!0-9]*) echo "refusing to signal non-integer pgid: $pgid" >&2; return 1 ;;
    esac
    if [ "$pgid" -le 1 ]; then
        echo "refusing to signal unsafe pgid <=1: $pgid" >&2
        return 1
    fi
    pkill -g "$pgid"
}
SH
expect_pass "shell guarded pgid (pgid>1 checked before pkill -g)" "$CLEAN3"

# ===================================================================
# 3b. Wrong-variable guard — a CORRECT `pid > 1` guard sits in the window
#     but the value actually PASSED to killpg (`pgid`) was only checked
#     `> 0`, so a pgid of 1 still reaches the disaster syscall. A gate
#     whose guard check is not scoped to the call's OWN target clears
#     this on the unrelated `pid > 1` — a false-negative PASS on the
#     exact §11.4.263 defect class.
# ===================================================================
MUT4="$TMP/wrong_variable_guard"
mkdir -p "$MUT4"
cat > "$MUT4/reaper.py" <<'PY'
import contextlib
import os
import signal


async def cleanup(proc):
    if proc.returncode is None:
        pid = proc.pid
        if isinstance(pid, int) and pid > 1:
            with contextlib.suppress(Exception):
                pgid = os.getpgid(pid)
                if isinstance(pgid, int) and pgid > 0:
                    os.killpg(pgid, signal.SIGKILL)
PY
expect_fail "wrong-variable guard (pid>1 present, target pgid only checked >0)" "$MUT4"

# ===================================================================
# 3c. Shell negated-target broadcast — `kill -9 -1` is the shell spelling
#     of the disaster syscall and MUST be flagged; a scanner that only
#     matches `kill -"$pgid"` is blind to the literal form.
# ===================================================================
MUT5="$TMP/sh_literal_broadcast"
mkdir -p "$MUT5"
cat > "$MUT5/reap_all.sh" <<'SH'
#!/usr/bin/env bash
reap_everything() {
    kill -9 -1
}
SH
expect_fail "shell literal broadcast 'kill -9 -1'" "$MUT5"

# ===================================================================
# 4. Negative control — ordinary single-process `kill -9 $pid` MUST NEVER
#    be flagged: kill(2)'s process-GROUP form requires a NEGATIVE pgid, and
#    this is the single-process form. A gate that flags this is itself a
#    §11.4.201(1) false-positive refusal (FAIL-bluff).
# ===================================================================
NEG1="$TMP/ordinary_single_kill"
mkdir -p "$NEG1"
cat > "$NEG1/tidy.sh" <<'SH'
#!/usr/bin/env bash
stop_one() {
    local pid="$1"
    kill -9 "$pid"
}
SH
expect_pass "negative control: ordinary single-process 'kill -9 \$pid' never flagged" "$NEG1"

# ===================================================================
# 5. A `def` line naming killpg, and a call to the guarded safe_killpg
#    primitive with an identifier target, are NOT unguarded signal calls
#    (negative controls); a numeric-literal safe_killpg target and an
#    unguarded raw os.killpg beside such a def are STILL caught.
# ===================================================================
NEG2="$TMP/def_and_wrapper"
mkdir -p "$NEG2"
cat > "$NEG2/w.py" <<'PY'
import os
def safe_killpg(pgid, sig):
    if isinstance(pgid, int) and pgid > 1:
        os.killpg(pgid, sig)
def reap(proc):
    safe_killpg(proc.pid, 9)
PY
expect_pass "negative control: def line + safe_killpg(identifier) wrapper call not flagged" "$NEG2"
MUT6="$TMP/wrapper_literal"
mkdir -p "$MUT6"
printf 'def reap():\n    safe_killpg(1, 9)\n' > "$MUT6/w.py"
expect_fail "safe_killpg with numeric-literal target still flagged" "$MUT6"
MUT7="$TMP/unguarded_beside_def"
mkdir -p "$MUT7"
printf 'import os\ndef safe_killpg(pgid, sig):\n    os.killpg(pgid, sig)\n' > "$MUT7/w.py"
expect_fail "raw unguarded os.killpg inside a safe_killpg def still flagged" "$MUT7"

# ===================================================================
# 6. Review round 1 (NO-GO) bypass shapes: each MUST FAIL; golden-FALSE MUST PASS.
# ===================================================================
mkfix() { # $1=name $2=file $3=content (printf %b)
    mkdir -p "$(dirname "$TMP/$1/$2")"; printf '%b' "$3" > "$TMP/$1/$2"; echo "$TMP/$1"
}
expect_fail "F1a alias '_safe_killpg = os.killpg' then call" \
    "$(mkfix f1a w.py 'import os\n_safe_killpg = os.killpg\ndef r(p):\n    _safe_killpg(p.pid, 9)\n')"
expect_fail "F1b third-party 'not_safe_killpg(p, 9)'" \
    "$(mkfix f1b w.py 'from thirdparty import not_safe_killpg\nnot_safe_killpg(p, 9)\n')"
expect_fail "F1c vendor safe_killpg with arithmetic target (p - 1)" \
    "$(mkfix f1c w.py 'from vendor_lib import safe_killpg\nsafe_killpg(p - 1, 9)\n')"
expect_fail "F1d vendor safe_killpg(pgid, 9) from a non-fc_common import" \
    "$(mkfix f1d w.py 'from vendor_lib import safe_killpg\nsafe_killpg(pgid, 9)\n')"
expect_fail "F2a wrapper call plus raw os.killpg on one line" \
    "$(mkfix f2a w.py 'import os\nimport fc_common\nfc_common.safe_killpg(pgid, 9); os.killpg(other, 9)\n')"
expect_fail "F2b one-line def with a raw os.killpg body" \
    "$(mkfix f2b w.py 'import os\ndef my_killpg(p): os.killpg(p, 9)\n')"
expect_fail "F3a heredoc python raw os.killpg(os.getpgid(proc.pid)) in a tests/*.sh" \
    "$(mkfix f3a scripts/fastcycle/tests/t.sh 'python3 - <<PY\nimport os\nproc = mock.AsyncMock(); os.killpg(os.getpgid(proc.pid), 9)\nPY\n')"
expect_fail "F3b 'bash -c \"kill -9 -1\"' string handed to a shell is code" \
    "$(mkfix f3b scripts/x.sh '#!/bin/bash\nbash -c "kill -9 -1"\n')"
expect_pass "GF1 legit fc_common.safe_killpg wrapper call" \
    "$(mkfix gf1 w.py 'import fc_common\ndef r(proc):\n    fc_common.safe_killpg(proc.pid, 9)\n')"
expect_pass "GF3 audited marker with a reason skips a deliberate test call" \
    "$(mkfix gf3 tests/w.py 'import os\nos.killpg(p, 9)  # killpg-gate:allow test hands the guard a bad pgid\n')"
expect_fail "F7 marker WITHOUT a reason does not exempt" \
    "$(mkfix f7 w.py 'import os\nos.killpg(p, 9)  # killpg-gate:allow\n')"
expect_fail "R4-reclass (strings are code-bearing now) GF2 fixture/spec strings and docstring prose are not call sites" \
    "$(mkfix gf2 scripts/fastcycle/tests/t.sh 'echo "kill -9 -1"\nspecs=("kill-wide" "#!/bin/sh\\nkill -9 -1")\ncat <<PY\nx = """\nos.killpg(p, 9)\nkillpg(1, 9)\n"""\nPY\n')"

# ===================================================================
# 7. Review round 2 (NO-GO on 9cf915e): bypasses of the string/comment blanking and the wrapper
#    exemption. Each R* MUST FAIL (the BASE gate 3ad667a, which blanked nothing, caught the
#    blanking-class ones); each GF* MUST PASS. Fixtures are inert text.
# ===================================================================
# 7.1 strings handed to a shell are code
expect_fail "R1a subprocess.run(\"kill -9 -\$PGID\", shell=True)" \
    "$(mkfix r1a w.py 'import subprocess\nsubprocess.run("kill -9 -$PGID", shell=True)\n')"
expect_fail "R1b subprocess.Popen(\"kill -TERM -\${pg}\", shell=True)" \
    "$(mkfix r1b w.py 'import subprocess\nsubprocess.Popen("kill -TERM -${pg}", shell=True)\n')"
expect_fail "R1c list form [\"sh\",\"-c\",\"kill -9 -\$pg\"]" \
    "$(mkfix r1c w.py 'import subprocess\nsubprocess.run(["sh","-c","kill -9 -$pg"])\n')"
expect_fail "R1d os.system(f\"kill -9 -\$pg\")" \
    "$(mkfix r1d w.py 'import os\nos.system(f"kill -9 -$pg")\n')"
expect_fail "R1e Go exec.Command(\"sh\",\"-c\",\"kill -9 -1\")" \
    "$(mkfix r1e w.go 'package main\nfunc f() {\n\texec.Command("sh", "-c", "kill -9 -1").Run()\n}\n')"
expect_fail "R1f shell: ssh host \"kill -9 -1\"" \
    "$(mkfix r1f w.sh '#!/bin/bash\nssh host "kill -9 -1"\n')"
expect_fail "R1g shell: sh -c 'kill -9 -\$pg'" \
    "$(mkfix r1g w.sh '#!/bin/bash\nsh -c '"'"'kill -9 -$pg'"'"'\n')"
expect_fail "R1h shell: echo \"kill -9 -1\" | sh" \
    "$(mkfix r1h w.sh '#!/bin/bash\necho "kill -9 -1" | sh\n')"
expect_fail "R1i shell: x=\"\$(kill -9 -1)\" command substitution inside double quotes" \
    "$(mkfix r1i w.sh '#!/bin/bash\nx="$(kill -9 -1)"\n')"
expect_fail "R1j shell: eval \"kill -TERM -\$pg\"" \
    "$(mkfix r1j w.sh '#!/bin/bash\neval "kill -TERM -$pg"\n')"
expect_fail "R1k shell: unknown helper given a kill string (fail closed)" \
    "$(mkfix r1k w.sh '#!/bin/bash\nrun_it "kill -9 -1"\n')"
# 7.2 triple-quote state must not leak across heredoc / raw-string / language boundaries
expect_fail "R2a .sh heredoc body with an odd triple-quote must not blank the real kill below it" \
    "$(mkfix r2a w.sh '#!/bin/bash\ncat <<EOF\nx = """\nEOF\nkill -TERM -"$pg"\n')"
expect_fail "R2b .go raw string containing a triple-quote must not blank the real Kill below it" \
    "$(mkfix r2b w.go 'package main\nfunc f(pg int) {\n\ts := `a """ b`\n\t_ = s\n\tsyscall.Kill(-pg, 9)\n}\n')"
expect_fail "R2c .sh python3 heredoc, then a real shell kill after the terminator" \
    "$(mkfix r2c w.sh '#!/bin/bash\npython3 - <<PY\nx = 1\nPY\nkill -9 -1\n')"
# 7.3 shell single quotes take NO backslash escapes
expect_fail "R3 echo 'a\\'; kill -9 -\$pg; echo 'z'" \
    "$(mkfix r3 w.sh "#!/bin/bash\necho 'a\\\\'; kill -9 -\$pg; echo 'z'\n")"
# 7.4 f-string replacement fields are code
expect_fail "R4 f-string field hides os.killpg(1, 9)" \
    "$(mkfix r4 w.py 'import os\nx = f"{os.killpg(1, 9)}"\n')"
expect_fail "R4b triple-quoted f-string field" \
    "$(mkfix r4b w.py 'import os\nx = f"""\n{os.killpg(1, 9)}\n"""\n')"
# 7.5 allow marker only in a real trailing comment, only on test paths
expect_fail "R5a marker text inside a string literal does not suppress" \
    "$(mkfix r5a w.py 'import os\ny = "killpg-gate:allow zzz"; os.killpg(1, 9)\n')"
expect_fail "R5b marker with a reason on a NON-test path does not suppress" \
    "$(mkfix r5b w.py 'import os\nos.killpg(p, 9)  # killpg-gate:allow because\n')"
# 7.6 wrapper exemption is bound to the real import
expect_fail "R6a 'import evil as fc_common' then fc_common.safe_killpg(pg, 9)" \
    "$(mkfix r6a w.py 'import evil as fc_common\nfc_common.safe_killpg(pg, 9)\n')"
expect_fail "R6b star import + token mention, then safe_killpg(pg, 9)" \
    "$(mkfix r6b w.py 'from evil import *\nx = fc_common_shim\nsafe_killpg(pg, 9)\n')"
expect_fail "R6c 'safe_killpg = evil.boom' + 'fc_common = None' then safe_killpg(pg, 9)" \
    "$(mkfix r6c w.py 'safe_killpg = evil.boom\nfc_common = None\nsafe_killpg(pg, 9)\n')"
expect_fail "R6d _safe_killpg alias bound to a foreign object" \
    "$(mkfix r6d w.py 'import fc_common\n_safe_killpg = evil.boom\n_safe_killpg(pg, 9)\n')"
expect_fail "R6e fc_common merely mentioned (not imported), then fc_common.safe_killpg(pg, 9)" \
    "$(mkfix r6e w.py 'x = "fc_common"\nfc_common.safe_killpg(pg, 9)\n')"
# 7.7 alias / reference class: any non-call reference to killpg outside the wrapper is a finding
expect_fail "R7a from os import killpg as k; k(pg, 9)" \
    "$(mkfix r7a w.py 'from os import killpg as k\nk(pg, 9)\n')"
expect_fail "R7b getattr(os, \"killpg\")" \
    "$(mkfix r7b w.py 'import os\nf = getattr(os, "killpg")\nf(pg, 9)\n')"
expect_fail "R7c k, j = os.killpg, os.kill" \
    "$(mkfix r7c w.py 'import os\nk, j = os.killpg, os.kill\nk(pg, 9)\n')"
expect_fail "R7d k = (os.killpg)" \
    "$(mkfix r7d w.py 'import os\nk = (os.killpg)\nk(pg, 9)\n')"
expect_fail "R7e dict holding os.killpg" \
    "$(mkfix r7e w.py 'import os\nd = {"k": os.killpg}\nd["k"](pg, 9)\n')"
expect_fail "R7f default argument kill=os.killpg" \
    "$(mkfix r7f w.py 'import os\ndef f(pg, kill=os.killpg):\n    kill(pg, 9)\n')"
expect_fail "R7g os.__dict__[\"killpg\"]" \
    "$(mkfix r7g w.py 'import os\nos.__dict__["killpg"](pg, 9)\n')"
# 7.8 further spellings of the group kill
expect_fail "R8a kill -9 -- -1" "$(mkfix r8a w.sh '#!/bin/bash\nkill -9 -- -1\n')"
expect_fail "R8b kill -- -1" "$(mkfix r8b w.sh '#!/bin/bash\nkill -- -1\n')"
expect_fail "R8c kill -s KILL -\"\$pg\" unguarded" "$(mkfix r8c w.sh '#!/bin/bash\nkill -s KILL -"$pg"\n')"
expect_fail "R8d kill -9 -- -\"\$pg\" unguarded" "$(mkfix r8d w.sh '#!/bin/bash\nkill -9 -- -"$pg"\n')"
expect_fail "R8e kill -9 \"-\$pg\" unguarded" "$(mkfix r8e w.sh '#!/bin/bash\nkill -9 "-$pg"\n')"
expect_fail "R8f os.kill(0 - pg, 9)" "$(mkfix r8f w.py 'import os\nos.kill(0 - pg, 9)\n')"
expect_fail "R8g Go unix.Kill(-p, 9)" "$(mkfix r8g w.go 'package main\nfunc f(p int) {\n\tunix.Kill(-p, 9)\n}\n')"
expect_fail "R8h Go syscall.Kill(0-p, 9)" "$(mkfix r8h w.go 'package main\nfunc f(p int) {\n\tsyscall.Kill(0-p, 9)\n}\n')"
expect_fail "R8i Rust kill(Pid::from_raw(-p), sig)" \
    "$(mkfix r8i w.rs 'fn f(p: i32) {\n    nix::sys::signal::kill(Pid::from_raw(-p), Signal::SIGKILL);\n}\n')"
expect_fail "R8j subprocess.run([\"kill\",\"-9\",\"-1\"])" \
    "$(mkfix r8j w.py 'import subprocess\nsubprocess.run(["kill", "-9", "-1"])\n')"
# golden-FALSE (MUST PASS)
expect_fail "R4-reclass (strings are code-bearing now) GFa python docstring prose naming os.killpg(1, 9)" \
    "$(mkfix gfa w.py 'def f():\n    """Never call os.killpg(1, 9).\n    kill -9 -1 is the disaster.\n    """\n    return 1\n')"
expect_fail "R4-reclass (strings are code-bearing now) GFb cat <<EOF body (inert consumer) names killpg(1, 9) and kill -9 -1" \
    "$(mkfix gfb w.sh '#!/bin/bash\ncat > /dev/null <<'"'"'EOF'"'"'\nos.killpg(1, 9)\nkill -9 -1\nEOF\n')"
expect_fail "R4-reclass (strings are code-bearing now) GFc printf / echo / grep / for-loop carrying kill text" \
    "$(mkfix gfc w.sh "#!/bin/bash\nprintf '%s\\\\n' 'kill -9 -1'\necho 'os.killpg(1, 9)'\ngrep -q 'kill -9 -1' /dev/null\nfor spec in 'a|os.killpg(1, 9)|b' 'c'; do :; done\n")"
expect_pass "GFd guarded shell group kills (-s KILL / -- forms)" \
    "$(mkfix gfd w.sh '#!/bin/bash\nf() {\n    local pgid="$1"\n    if [ "$pgid" -le 1 ]; then return 1; fi\n    kill -s KILL -"$pgid"\n    kill -9 -- -"$pgid"\n}\n')"
expect_fail "R4-reclass (strings are code-bearing now) GFe print()/logging strings and a benign f-string carrying kill text" \
    "$(mkfix gfe w.py 'import logging\nprint("os.killpg(1, 9)")\nlogging.info("kill -9 -1")\nx = f"{pid} killpg"\n')"
expect_pass "GFf from fc_common import safe_killpg; safe_killpg(proc.pid, 9)" \
    "$(mkfix gff w.py 'from fc_common import safe_killpg\ndef r(proc):\n    safe_killpg(proc.pid, 9)\n')"
expect_pass "GFg _safe_killpg alias bound once to fc_common.safe_killpg" \
    "$(mkfix gfg w.py 'import fc_common\n_safe_killpg = fc_common.safe_killpg\ndef r(proc):\n    _safe_killpg(proc.pid, 9)\n')"
expect_pass "GFh ordinary kill forms: kill -9 -- \"\$pid\", kill -TERM \"\$pid\", kill -0 \"\$pid\"" \
    "$(mkfix gfh w.sh '#!/bin/bash\nkill -9 -- "$pid"\nkill -TERM "$pid"\nkill -0 "$pid"\n')"
expect_fail "R4-reclass (strings are code-bearing now) GFi Go raw multi-line string naming syscall.Kill(-1, 9), no execution sink" \
    "$(mkfix gfi w.go 'package main\nvar s = `\nsyscall.Kill(-1, 9)\nkill -9 -1\n`\n')"
expect_pass "GFj audited marker on a TEST path with a reason suppresses (reported as ALLOWED)" \
    "$(mkfix gfj tests/test_w.py 'import os\nos.killpg(p, 9)  # killpg-gate:allow test hands the guard a bad pgid\n')"
expect_fail "R4-reclass (strings are code-bearing now) GFk python3 heredoc data tuple + docstring inside a tests/*.sh" \
    "$(mkfix gfk tests/t.sh 'python3 - <<PY\nspecs = [("kill-wide", "#!/bin/sh\\nkill -9 -1\\n", True)]\ndef f():\n    """doc: os.killpg(1, 9)"""\nPY\n')"
expect_pass "GFl monkeypatch X.killpg = fake; def _fake_killpg(...) double (definition/replace, no signal)" \
    "$(mkfix gfl w.py 'import os\ndef _fake_killpg(pgid, sig):\n    return None\nos.killpg = _fake_killpg\nos.killpg = lambda pg, sig: None; x = 1\n')"
expect_fail "R4-reclass (strings are code-bearing now) GFm test reporter helpers ok/bad carrying the word killpg + kill -9 -1 text" \
    "$(mkfix gfm w.sh '#!/bin/bash\nbad "B2: killpg FAILED, kill -9 -1 is the disaster"\nok "B2: killpg killed the whole group"\n')"
expect_fail "R4-reclass (strings are code-bearing now) GFn env-prefixed python3 heredoc after 2>&1 (docstring + guarded call stay inert/guarded)" \
    "$(mkfix gfn w.sh '#!/bin/bash\nR=$(FOO="$X" python3 - "$A" >"$T/o" 2>\&1 <<'"'"'PY'"'"'\ndef f():\n    """doc: os.killpg(1, 9) is the disaster"""\n    return 1\nPY\n)\n')"
expect_pass "GFo shell group kill guarded by a >1 test on a non-pid-family variable name (j)" \
    "$(mkfix gfo w.sh '#!/bin/bash\nwhile read -r j; do\n    if [ "$j" -gt 1 ]; then kill -s KILL -- "-$j"; fi\ndone\n')"
expect_fail "R9a alias on the RIGHT side of an X.killpg assignment (y = os.killpg)" \
    "$(mkfix r9a w.py 'import os\nj = os.killpg\nj(-3, 9)\n')"
expect_fail "R9b self-assignment os.killpg = os.killpg keeps the alias finding" \
    "$(mkfix r9b w.py 'import os\nos.killpg = os.killpg\n')"
expect_fail "R9c def _fake_killpg(kill=os.killpg): parameter default holds the real function" \
    "$(mkfix r9c w.py 'import os\ndef _fake_killpg(pg, kill=os.killpg):\n    kill(pg, 9)\n')"
expect_fail "R9d helper-word string that is really a shell: ok \$(kill -9 -1) command substitution" \
    "$(mkfix r9d w.sh '#!/bin/bash\nok "$(kill -9 -1)"\n')"
expect_fail "R9e >1 test on a DIFFERENT variable does not guard the killed one" \
    "$(mkfix r9e w.sh '#!/bin/bash\nj=$1; k=$2\nif [ "$j" -gt 1 ]; then kill -s KILL -- "-$k"; fi\n')"
expect_fail "R9f env-prefixed python3 heredoc after 2>&1 with a live os.killpg(1, 9) call" \
    "$(mkfix r9f w.sh '#!/bin/bash\nR=$(FOO="$X" python3 - "$A" >"$T/o" 2>\&1 <<'"'"'PY'"'"'\nimport os\nos.killpg(1, 9)\nPY\n)\n')"

# ===================================================================
# 8. Review round 3 (NO-GO on 2315d04) -> round 4 STRUCTURAL: strings are CODE-BEARING by default.
#    Any literal (except a real comment) that spells a group kill is a finding; the audited marker on a
#    test path is the only exemption. Guard comparator DIRECTION is checked. Each R4* MUST FAIL, each
#    GF4* MUST PASS.
# ===================================================================
# 8.1 F3: comparator direction (a guard must establish pgid > 1, not >= 1 and not < 1)
expect_fail "R4-F3a 'if pgid >= 1' is not a guard" \
    "$(mkfix r4f3a w.py 'import os\ndef f(pgid):\n    if pgid >= 1:\n        os.killpg(pgid, 9)\n')"
expect_fail "R4-F3b 'if pgid < 1: return' leaves pgid == 1 reachable" \
    "$(mkfix r4f3b w.py 'import os\ndef f(pgid):\n    if pgid < 1:\n        return\n    os.killpg(pgid, 9)\n')"
expect_fail "R4-F3c shell [ \"\$pg\" -ge 1 ] is not a guard" \
    "$(mkfix r4f3c w.sh '#!/bin/bash\nf() {\n    if [ "$pg" -ge 1 ]; then kill -s KILL -- "-$pg"; fi\n}\n')"
expect_fail "R4-F3d shell [ \"\$pg\" -lt 1 ] is not a guard" \
    "$(mkfix r4f3d w.sh '#!/bin/bash\nf() {\n    [ "$pg" -lt 1 ] && return\n    kill -s KILL -- "-$pg"\n}\n')"
expect_fail "R4-F3e mirrored '1 <= pgid' is not a guard" \
    "$(mkfix r4f3e w.py 'import os\ndef f(pgid):\n    if 1 <= pgid:\n        os.killpg(pgid, 9)\n')"
expect_pass "GF4-F3f guard 'pgid > 1'" \
    "$(mkfix gf4f3f w.py 'import os\ndef f(pgid):\n    if pgid > 1:\n        os.killpg(pgid, 9)\n')"
expect_pass "GF4-F3g guard 'pgid >= 2'" \
    "$(mkfix gf4f3g w.py 'import os\ndef f(pgid):\n    if pgid >= 2:\n        os.killpg(pgid, 9)\n')"
expect_pass "GF4-F3h raise-early 'pgid <= 1'" \
    "$(mkfix gf4f3h w.py 'import os\ndef f(pgid):\n    if pgid <= 1:\n        raise ValueError(pgid)\n    os.killpg(pgid, 9)\n')"
expect_pass "GF4-F3i raise-early 'pgid < 2'" \
    "$(mkfix gf4f3i w.py 'import os\ndef f(pgid):\n    if pgid < 2:\n        raise ValueError(pgid)\n    os.killpg(pgid, 9)\n')"
expect_pass "GF4-F3j mirrored '1 < pgid' and '2 > qgid'" \
    "$(mkfix gf4f3j w.py 'import os\ndef f(pgid, qgid):\n    if 1 < pgid:\n        os.killpg(pgid, 9)\n    if 2 > qgid:\n        return\n    os.killpg(qgid, 9)\n')"
expect_pass "GF4-F3k shell -gt 1 / -le 1 / -ge 2 / -lt 2 guards" \
    "$(mkfix gf4f3k w.sh '#!/bin/bash\nf() {\n    [ "$pg" -gt 1 ] && kill -s KILL -- "-$pg"\n    [ "$qg" -le 1 ] && return\n    kill -9 -- "-$qg"\n    [ "$rg" -ge 2 ] && kill -9 -"$rg"\n    [ "$sg" -lt 2 ] && return\n    kill -TERM -"$sg"\n}\n')"
# 8.2 F4: signal given as a quoted variable
expect_fail "R4-F4a kill -s \"\$sig\" -- \"-\$pg\"" \
    "$(mkfix r4f4a w.sh '#!/bin/bash\nkill -s "$sig" -- "-$pg"\n')"
expect_fail "R4-F4b kill -s \"\$sig\" \"-\$pg\"" \
    "$(mkfix r4f4b w.sh '#!/bin/bash\nkill -s "$sig" "-$pg"\n')"
expect_fail "R4-F4c kill -s \${sig} -\$pg" \
    "$(mkfix r4f4c w.sh '#!/bin/bash\nkill -s ${sig} -$pg\n')"
expect_pass "GF4-F4d single-process kill -s \"\$sig\" \"\$p\" and a >1-guarded group form" \
    "$(mkfix gf4f4d w.sh '#!/bin/bash\nkill -s "$sig" "$p"\nkill -s "$sig" -- "$p"\nf() {\n    [ "$pg" -gt 1 ] || return 1\n    kill -s "$sig" -- "-$pg"\n}\n')"
# 8.3 F5: a string comparison with the name is not an alias
expect_pass "GF4-F5a x == \"killpg\" / x != 'killpg' comparisons" \
    "$(mkfix gf4f5a w.py 'def f(x):\n    if x == "killpg":\n        return 1\n    if x != '"'"'killpg'"'"':\n        return 2\n    return 3\n')"
expect_pass "GF4-F5b x==\"killpg\" without spaces" \
    "$(mkfix gf4f5b w.py 'def f(x):\n    return x=="killpg"\n')"
expect_fail "R4-F5c getattr(os, \"killpg\") is still an alias" \
    "$(mkfix r4f5c w.py 'import os\nk = getattr(os, "killpg")\n')"
# 8.4 strings are code-bearing by default (the reversal): each spelling inside any literal is a finding
expect_fail "R4-S1 python string literal spelling a group kill" \
    "$(mkfix r4s1 w.py 'cmd = "kill -9 -1"\nrun_later(cmd)\n')"
expect_fail "R4-S2 string handed to an unknown shell wrapper" \
    "$(mkfix r4s2 w.sh '#!/bin/bash\nok() { eval "$1"; }\nok "kill -9 -1"\n')"
expect_fail "R4-S3 docstring naming os.killpg( with a numeric target" \
    "$(mkfix r4s3 w.py 'def f():\n    """calls os.killpg(1, 9) on purpose"""\n')"
expect_fail "R4-S4 non-shell callee carrying shell=True" \
    "$(mkfix r4s4 w.py 'helper("kill -9 -$pg", shell=True)\n')"
expect_fail "R4-S5 Go raw string carrying syscall.Kill(-1, 9)" \
    "$(mkfix r4s5 w.go 'package main\nvar s = `\nsyscall.Kill(-1, 9)\n`\n')"
expect_pass "GF4-S6 same literal with the audited marker on a TEST path" \
    "$(mkfix gf4s6 tests/test_w.py 'cmd = "kill -9 -1"  # killpg-gate:allow fixture text for the gate under test\n')"
expect_fail "R4-S7 same literal with the marker on a NON-test path" \
    "$(mkfix r4s7 w.py 'cmd = "kill -9 -1"  # killpg-gate:allow fixture text\n')"
# 8.5 comments are exact: '#' inside a python string does not start a comment
expect_fail "R4-C1 '#' inside a python string does not hide the call after it" \
    "$(mkfix r4c1 w.py 'import os\ns = "a # b"; os.killpg(pg, 9)\n')"
expect_pass "GF4-C2 real comments naming os.killpg(1, 9) / kill -9 -1" \
    "$(mkfix gf4c2 w.py 'import os\n# never os.killpg(1, 9); kill -9 -1 is the disaster\nx = 1  # os.killpg(pg, 9)\n')"
# 8.6 F8 mutant M2: shell '#' starts a comment only at a word start
expect_fail "R4-M2 shell 'x=a#b; kill -9 -\"\$pg\"' ('#' mid-word is not a comment)" \
    "$(mkfix r4m2 w.sh '#!/bin/bash\nx=a#b; kill -9 -"$pg"\n')"
expect_fail "R4-M2b shell \$# / \${#x} do not start a comment" \
    "$(mkfix r4m2b w.sh '#!/bin/bash\necho $# ${#x}; kill -9 -1\n')"
expect_pass "GF4-M2c shell trailing comment at a word start hides only its own text" \
    "$(mkfix gf4m2c w.sh '#!/bin/bash\nls  # kill -9 -1 would be bad\nkill -0 "$pid"\n')"
# 8.7 F8 mutant M3: a shell=True line carrying a group-kill string is never inert
expect_fail "R4-M3 unknown callee with a group-kill string and shell=True" \
    "$(mkfix r4m3 w.py 'import subprocess\nmy_helper("kill -9 -$PGID", shell=True)\n')"
expect_fail "R4-M3b shell=True on a continuation line" \
    "$(mkfix r4m3b w.py 'import subprocess\ndo(\n    "kill -9 -$PGID",\n    shell=True)\n')"
# 8.8 F6: KILLPG_GUARD_ALLOW_PATHS globs must not be expanded against the cwd
GLOBCWD="$TMP/globcwd"; mkdir -p "$GLOBCWD"; : > "$GLOBCWD/zzz_present"
GLOBFIX="$(mkfix f6 lib/w.py 'import os\nos.killpg(p, 9)  # killpg-gate:allow reviewed exception for the glob test\n')"
if (cd "$GLOBCWD" && HELIX_TEST_MODE=1 KILLPG_GUARD_ALLOW_PATHS='lib/*' bash "$GATE" --root "$GLOBFIX" >/dev/null 2>&1); then
    echo "✅ META OK:   R4-F6 allow-paths glob 'lib/*' honoured with a populated cwd (no pathname expansion)"
else
    echo "❌ META FAIL: R4-F6 allow-paths glob was expanded against the cwd (marker on lib/w.py ignored)"
    rc=1
fi
if (cd "$GLOBCWD" && HELIX_TEST_MODE=1 KILLPG_GUARD_ALLOW_PATHS='*' bash "$GATE" --root "$GLOBFIX" >/dev/null 2>&1); then
    echo "✅ META OK:   R4-F6b allow-paths '*' honoured in a non-empty cwd"
else
    echo "❌ META FAIL: R4-F6b allow-paths '*' expanded against the non-empty cwd"
    rc=1
fi
# 8.10 reclassified prose/fixture text: the audited marker (real comment, test path, reason) is the exemption
expect_pass "R4-GFa2 one-line docstring prose + audited marker on a test path" \
    "$(mkfix r4gfa2 tests/test_w.py 'def f():\n    """Never call os.killpg(1, 9)."""  # killpg-gate:allow docstring prose\n    return 1\n')"
expect_pass "R4-GFb2 sh heredoc body line carrying a marker comment (python-in-sh) on a test path" \
    "$(mkfix r4gfb2 tests/t.sh 'python3 - <<PY\ndef f():\n    return "kill -9 -1"  # killpg-gate:allow fixture text only\nPY\n')"
expect_pass "R4-GFc2 shell echo of kill text + trailing marker on a test path" \
    "$(mkfix r4gfc2 tests/t.sh '#!/bin/bash\necho "kill -9 -1"  # killpg-gate:allow reporter text\n')"
expect_pass "R4-GFi2 Go string naming syscall.Kill(-1, 9) + marker on a test path" \
    "$(mkfix r4gfi2 tests/w_test.go 'package main\nvar s = "syscall.Kill(-1, 9)" // killpg-gate:allow fixture text\n')"
expect_fail "R4-GFi3 same Go line on a NON-test path is still a finding" \
    "$(mkfix r4gfi3 w.go 'package main\nvar s = "syscall.Kill(-1, 9)" // killpg-gate:allow fixture text\n')"

expect_pass "R4-GFo2 two kills on one guarded line (group kill first, single-process kill second)" \
    "$(mkfix r4gfo2 w.sh '#!/bin/bash\nwhile read -r j; do\n    if [ "$j" -gt 1 ]; then kill -s KILL -- "-$j" 2>/dev/null; kill -s KILL "$j" 2>/dev/null; fi\ndone\n')"
expect_fail "R4-MUT-o2 same two-kill line WITHOUT the guard" \
    "$(mkfix r4muto2 w.sh '#!/bin/bash\nwhile read -r j; do\n    kill -s KILL -- "-$j" 2>/dev/null; kill -s KILL "$j" 2>/dev/null\ndone\n')"

# 8.9 the independent reviewer's 188-shape corpus: every reachable group-kill shape MUST FAIL
CORPUS_GEN="${SCRIPT_DIR}/fixtures/killpg_reviewer_corpus.py"
if [ -f "$CORPUS_GEN" ] && command -v python3 >/dev/null 2>&1; then
    CORPUS="$TMP/corpus"; mkdir -p "$CORPUS"
    python3 -I "$CORPUS_GEN" "$CORPUS"
    mapfile -t KNOWN_GAP_IDS < <(python3 -I "$CORPUS_GEN" --known-gap)
    mapfile -t BENIGN_IDS < <(python3 -I "$CORPUS_GEN" --benign)
    corpus_bad=0; corpus_n=0
    for cd_ in "$CORPUS"/*/; do
        cid="$(basename "$cd_")"
        case " ${KNOWN_GAP_IDS[*]} " in *" $cid "*) continue ;; esac
        case " ${BENIGN_IDS[*]} " in *" $cid "*)
            if ! bash "$GATE" --root "$cd_" >/dev/null 2>&1; then
                echo "❌ META FAIL: reviewer corpus benign control ${cid} (sanctioned wrapper) — gate FAILed (false-positive refusal, §11.4.201(1))"
                corpus_bad=$(( corpus_bad + 1 ))
            fi
            continue ;; esac
        corpus_n=$(( corpus_n + 1 ))
        cv="$(verdict "$GATE" "$cd_")"
        if [ "$cv" = 0 ]; then
            echo "❌ META FAIL: reviewer corpus shape ${cid} — gate PASSed on a dangerous shape (false negative)"
            corpus_bad=$(( corpus_bad + 1 ))
        elif [ "$cv" = E1 ] && failclosed_ok "${cid%.*}" && grep -Eq 'FAIL — cannot analyse' <<<"$(bash "$GATE" --root "$cd_" 2>&1)"; then
            :
        elif [ "$cv" != 1 ]; then
            echo "❌ META FAIL: reviewer corpus shape ${cid} — verdict ${cv}: the gate exited non-zero WITHOUT a finding line (not a catch)"
            corpus_bad=$(( corpus_bad + 1 ))
        fi
    done
    if [ "$corpus_bad" -eq 0 ]; then
        echo "✅ META OK:   reviewer corpus — all ${corpus_n} asserted shapes FAILed (${#KNOWN_GAP_IDS[@]} indirect shapes recorded as KNOWN_GAP, not asserted)"
    else
        echo "❌ META FAIL: reviewer corpus — ${corpus_bad}/${corpus_n} dangerous shapes were not flagged"
        rc=1
    fi
else
    echo "❌ META FAIL: reviewer corpus generator or python3 missing (${CORPUS_GEN})"
    rc=1
fi

# ===================================================================
# 8.10 ROUND 5: output integrity + shell operand grammar + python decoding + META cases.
# Every case asserts the exit status; the marker / heredoc cases ALSO assert the gate's
# OUTPUT (ALLOWED / IGNORED lines and the suppressed-site count), so a deleted echo or a
# dropped last record (marker file without trailing newline) is detected.
# ===================================================================
R5GEN="${SCRIPT_DIR}/fixtures/killpg_round5_cases.py"
if [ -f "$R5GEN" ] && command -v python3 >/dev/null 2>&1; then
    R5="$TMP/round5"; mkdir -p "$R5"
    python3 -I "$R5GEN" "$R5"
    r5_n=0; r5_bad=0
    while IFS=$'\t' read -r cid crc creq || [ -n "$cid" ]; do
        [ -n "$cid" ] || continue
        r5_n=$(( r5_n + 1 ))
        cout="$(bash "$GATE" --root "$R5/$cid" 2>&1)"; crc_got=$?
        if [ "$crc_got" -ne "$crc" ]; then
            echo "❌ META FAIL: round-5 case ${cid} — expected rc=${crc}, got rc=${crc_got}"
            r5_bad=$(( r5_bad + 1 )); continue
        fi
        if ! finding_ok "$crc_got" "$cout" "$creq" "$cid"; then
            echo "❌ META FAIL: round-5 case ${cid} — exit 1 without a finding line of the gate's own form (or with a cannot-read refusal)"
            r5_bad=$(( r5_bad + 1 )); continue
        fi
        IFS='|' read -r -a reqs <<< "$creq"
        for rq in "${reqs[@]}"; do
            [ -n "$rq" ] || continue
            if ! grep -qF -- "$rq" <<< "$cout"; then
                echo "❌ META FAIL: round-5 case ${cid} — gate output lacks '${rq}'"
                r5_bad=$(( r5_bad + 1 ))
            fi
        done
    done < "$R5/MANIFEST.tsv"
    if [ "$r5_bad" -eq 0 ]; then
        echo "✅ META OK:   round-5 cases — ${r5_n} cases hold (exit status and gate output)"
    else
        echo "❌ META FAIL: round-5 cases — ${r5_bad} assertion(s) failed of ${r5_n} cases"
        rc=1
    fi
else
    echo "❌ META FAIL: round-5 case generator or python3 missing (${R5GEN})"
    rc=1
fi

# ===================================================================
# 8.11 ROUND 6: F1 pkill option order / --pgroup, F2 argv `"-" + str(x)`, F3 kill 0 / kill(0,..),
# F4 `~pg + 1`. Control needles p00/q00/r00 (shapes the old gate already caught) prove the
# instrument sees the file class before any new shape is believed.
# ===================================================================
R6GEN="${SCRIPT_DIR}/fixtures/killpg_round6_cases.py"
if [ -f "$R6GEN" ] && command -v python3 >/dev/null 2>&1; then
    R6="$TMP/round6"; mkdir -p "$R6"
    python3 -I "$R6GEN" "$R6"
    r6_n=0; r6_bad=0
    while IFS=$'\t' read -r cid crc creq || [ -n "$cid" ]; do
        [ -n "$cid" ] || continue
        r6_n=$(( r6_n + 1 ))
        cout="$(bash "$GATE" --root "$R6/$cid" 2>&1)"; crc_got=$?
        if [ "$crc_got" -ne "$crc" ]; then
            echo "❌ META FAIL: round-6 case ${cid} — expected rc=${crc}, got rc=${crc_got}"
            r6_bad=$(( r6_bad + 1 )); continue
        fi
        if ! finding_ok "$crc_got" "$cout" "$creq" "$cid"; then
            echo "❌ META FAIL: round-6 case ${cid} — exit 1 without a finding line of the gate's own form (or with a cannot-read refusal)"
            r6_bad=$(( r6_bad + 1 )); continue
        fi
        IFS='|' read -r -a reqs <<< "$creq"
        for rq in "${reqs[@]}"; do
            [ -n "$rq" ] || continue
            if ! grep -qF -- "$rq" <<< "$cout"; then
                echo "❌ META FAIL: round-6 case ${cid} — gate output lacks '${rq}'"
                r6_bad=$(( r6_bad + 1 ))
            fi
        done
    done < "$R6/MANIFEST.tsv"
    if [ "$r6_bad" -eq 0 ]; then
        echo "✅ META OK:   round-6 cases — ${r6_n} cases hold (exit status and gate output)"
    else
        echo "❌ META FAIL: round-6 cases — ${r6_bad} assertion(s) failed of ${r6_n} cases"
        rc=1
    fi
else
    echo "❌ META FAIL: round-6 case generator or python3 missing (${R6GEN})"
    rc=1
fi

# ===================================================================
# 8.12 ROUND 6 PAIRED MUTATIONS (§1.1): each fix is reverted in a private copy of the gate and the
# cases that fix protects MUST then misbehave (dangerous shape PASSes / benign shape FAILs), asserted
# per case id. A fix whose revert changes nothing is decoration. The replacement text must exist
# exactly once in the gate (else the mutation itself is stale and the META FAILs).
# ===================================================================
r6_mut() { # $1=name  $2=old text  $3=new text  $4=wrong rc  $5=case ids
    local name="$1" old="$2" new="$3" wrongrc="$4" ids="$5" mg id got bad=0 n=0
    mg="$TMP/mut_r6_${name}.sh"
    if ! OLD="$old" NEW="$new" SRC="$GATE" DST="$mg" python3 -I -c '
import os
s = open(os.environ["SRC"]).read()
o = os.environ["OLD"]
if s.count(o) != 1:
    raise SystemExit(3)
open(os.environ["DST"], "w").write(s.replace(o, os.environ["NEW"], 1))'; then
        echo "❌ META FAIL: round-6 mutation ${name} — target text not found exactly once in the gate (stale mutation)"
        rc=1; return
    fi
    for id in $ids; do
        n=$(( n + 1 ))
        got="$(verdict "$mg" "$R6/$id")"
        if [ "$got" != "$wrongrc" ]; then
            echo "❌ META FAIL: round-6 mutation ${name} — case ${id} did not change (rc=${got}, expected ${wrongrc} once the fix is reverted)"
            bad=$(( bad + 1 ))
        fi
    done
    if [ "$bad" -eq 0 ]; then
        echo "✅ META OK:   round-6 mutation ${name} — reverting the fix flips all ${n} protected cases"
    else
        rc=1
    fi
}
# RV2 (round-6 reviewer mutant, round 7): the gate keeps exit 1 but its finding lines lose their form ("FAIL (c) — ...").
# The corpus loop and the round-5/6 baselines must then NOT accept a dangerous shape: finding_ok() is applied to one case of
# each loop, on the real gate (must accept) and on the mutant (must refuse).
RV2G="$TMP/mut_rv2.sh"
if SRC="$GATE" DST="$RV2G" python3 -I -c '
import os
s = open(os.environ["SRC"]).read()
n = 0
for o in (": FAIL — UNGUARDED process-group signal call at", ": FAIL — UNGUARDABLE numeric-literal", ": FAIL — non-call reference to killpg", ": FAIL — string literal naming killpg"):
    n += s.count(o)
    s = s.replace(o, o.replace("FAIL —", "FAIL (c) —"))
if n < 1:
    raise SystemExit(3)
open(os.environ["DST"], "w").write(s)'; then
    for rv in "$CORPUS/c01" "$R5/n06" "$R6/r05"; do
        [ -d "$rv" ] || { echo "❌ META FAIL: RV2 control case ${rv##*/tmp/} is missing (the instrument cannot see it)"; rc=1; continue; }
        for g in "$GATE" "$RV2G"; do
            rvo="$(bash "$g" --root "$rv" 2>&1)"; rvr=$?
            if finding_ok "$rvr" "$rvo" ""; then acc=accepted; else acc=refused; fi
            if [ "$g" = "$GATE" ] && [ "$acc" = accepted ] && [ "$rvr" -eq 1 ]; then echo "✅ META OK:   RV2 control ${rv##*/} — real gate: finding line present"
            elif [ "$g" = "$RV2G" ] && [ "$acc" = refused ]; then echo "✅ META OK:   RV2 mutant ${rv##*/} — finding lines stripped while exit stays ${rvr}: refused by finding_ok"
            else echo "❌ META FAIL: RV2 ${rv##*/} on $([ "$g" = "$GATE" ] && echo real || echo mutant) gate: exit ${rvr}, finding_ok ${acc}"; rc=1; fi
        done
    done
else
    echo "❌ META FAIL: RV2 mutation target text not found in the gate (stale mutation)"; rc=1
fi
if [ -d "${R6:-}" ]; then
    r6_mut zero_compl "ZERO_COMPL='(^|[^[:alnum:]_])[Kk]ill[[:space:]]*\\([[:space:]]*(0[[:space:]]*,|~)'" "ZERO_COMPL='NEVERMATCHZZ'" 0 "s01 s02 r05 r06"
    r6_mut pid0_awk 'if (t ~ /^0+$/ && !seenpid && zok)' 'if (0)' 0 "r01 r02 r03 r04 r08 r27 r28 n301 n302"
    r6_mut plus_joiner 'and cur and plus_expr(toks, i + 1, fstr_start) is not None:' 'and False:' 0 "q01 q02 q03 q04 q05 q06 q07"
    # round 6c: the structural pkill scanner (PKAWK) — one paired mutation per piece
    r6_mut pk_dequote 'if (cont ~ /[ \t]/) { nsc[depth]++;' 'if (0) { nsc[depth]++;' 1 "n101 n102 n103 n104 n105 n201 c42 c43 c44 c46"
    r6_mut pk_prose 'if (!zok) continue' 'if (0) continue' 1 "n201 c43"
    # c31 (`os.system(f"pkill -g {pg}")`) left pk_recurse in review r4: an f-string with a replacement field is now
    # blanked from the shell-operand view and read only through its own record (`pkill -g $pg`, top level), so the
    # recursion no longer reaches it; fs_lone_c31 proves the record is what catches it now.
    r6_mut pk_recurse 'scan(sc[depth, m], 1, depth + 1)' '0' 0 "c30 c34"
    r6_mut fs_lone_c31 $'        elif len(cur) == 1 and rend[0]:' $'        elif False:' 0 "c31"
    r6_mut pk_anyposition 'if (!(t == "pkill" || t ~ /\/pkill$/)) continue' 'if (!(pos == 1 && (t == "pkill" || t ~ /\/pkill$/))) continue' 0 "c01 c02 c03 c04 c05 c06 c07 c08 c09 c10 c11 n113"
    r6_mut pk_bare_operand 'if (substr(t, 1, 1) != "-" || substr(t, 2, 1) == "-") continue' 'if (substr(t, 1, 1) != "-" || substr(t, 2, 1) == "-") break' 0 "c12 c13 c14 c15 c21 c22 n110 n111 n112 c32"
    r6_mut zok_trap $'|Command|sh|bash|eval|trap)$/)\n        i = kpos + 1' $'|Command|sh|bash|eval)$/)\n        i = kpos + 1' 0 "n301 n302"
    r6_mut upper_kill_paren 'Kill[[:space:]]*\([[:space:](]*(0[[:space:]]*)?-|(^|[^[:alnum:]_])kill' 'Kill[[:space:]]*\([[:space:]]*(0[[:space:]]*)?-|(^|[^[:alnum:]_])kill' 0 "n402"
    r6_mut paren_neg 'kill[[:space:]]*\([[:space:](]*(0[[:space:]]*)?-|from_raw' 'kill[[:space:]]*\([[:space:]]*(0[[:space:]]*)?-|from_raw' 0 "n401 n403"
else
    echo "❌ META FAIL: round-6 mutation block needs the round-6 case directory"
    rc=1
fi

# ===================================================================
# LARGE-WINDOW — SIGPIPE x pipefail (§11.4.276(C) class member). The guard sits on
# an EARLY line of the call's window and a ~350 KB code line follows it. With
# `printf "$window_text" | grep -qE` under `set -o pipefail`, grep exits at the
# guard line while printf is still writing; printf takes SIGPIPE and pipefail
# turns a GUARDED call into a false "UNGUARDED" FAIL (both the GUARD_ERE
# pre-check and target_guarded read the window). Repeated: the race is
# deterministic only well above the ~131 KB knee. Paired with the same large
# window WITHOUT the guard, which must still FAIL — the PASS is the guard's.
# ===================================================================
mk_large_window() { # $1=dir  $2=guarded 1|0
    local d="$1" pad
    mkdir -p "$d"
    pad="$(head -c 350000 /dev/zero | tr '\0' 'A')"
    {
        echo 'import os, signal'
        echo 'def stop_group(pgid):'
        if [ "$2" = 1 ]; then
            echo '    if not isinstance(pgid, int) or pgid <= 1:'
            echo '        raise ValueError("refusing to signal an unsafe pgid")'
        fi
        printf '    blob = "%s"\n' "$pad"
        echo '    os.killpg(pgid, signal.SIGKILL)'
    } > "$d/large_window.py"
}
LW="$TMP/large_window"; mk_large_window "$LW" 1
lw_sz="$(wc -c < "$LW/large_window.py")"
[ "$lw_sz" -ge 300000 ] || { echo "❌ META FAIL: LARGE-WINDOW fixture is only $lw_sz bytes (needs >= 300000)"; rc=1; }
for it in 1 2 3 4 5; do
    expect_pass "LARGE-WINDOW guarded call, $lw_sz B window (SIGPIPE x pipefail) — iteration $it" "$LW"
done
LWN="$TMP/large_window_unguarded"; mk_large_window "$LWN" 0
expect_fail "LARGE-WINDOW same window WITHOUT the guard" "$LWN"

# Joined records and the audited marker (review r2 F1, 2026-12-15): a tuple of strings whose every line carries
# an audited marker is suppressed (before the fix the gate printed each line as ALLOWED and still reported the
# joined record unguarded); a record that runs on to an unmarked line stays reported, because a marker covers
# only its own line.
expect_pass "GF-J1 one-line tuple holding a call string, audited marker on that line, test path" \
    "$(mkfix gfj1 tests/test_m.py 'M = [\n    ("M32", "desc", "os.killpg(pgid, sig)", "pass"),  # killpg-gate:allow mutation anchor text\n]\n')"
expect_pass "GF-J3 tuple joined across two lines, audited marker on each of its lines, test path" \
    "$(mkfix gfj3 tests/test_m.py 'M = [\n    ("R06", "os.killpg(pgid, 9)",  # killpg-gate:allow mutation anchor text\n     "pass"),  # killpg-gate:allow mutation anchor text\n]\n')"
expect_fail "F-J2 argv joined across two lines, marker on the first line only" \
    "$(mkfix fj2 tests/test_m.py 'cmd = ["kill", "-9",  # killpg-gate:allow first line only\n       "-1"]\n')"
# Review r3 N1 fixtures (2026-12-15): every line the record spans must carry its own marker, wherever it sits.
expect_fail "P1-LAST argv joined across two lines, marker on the last line only" \
    "$(mkfix p1last tests/test_m.py 'cmd = ["kill", "-9",\n       "-1"]  # killpg-gate:allow last line only\n')"
expect_fail "P2-MID argv joined across three lines, the middle line unmarked" \
    "$(mkfix p2mid tests/test_m.py 'cmd = ["kill",  # killpg-gate:allow a\n       "-9",\n       "-1"]  # killpg-gate:allow c\n')"
expect_pass "P3-ALL3 argv joined across three lines, every line marked (golden-FALSE)" \
    "$(mkfix p3all3 tests/test_m.py 'cmd = ["kill",  # killpg-gate:allow a\n       "-9",  # killpg-gate:allow b\n       "-1"]  # killpg-gate:allow c\n')"
expect_fail "P4-HD argv joined across two lines inside a heredoc, marker on the first line only" \
    "$(mkfix p4hd tests/test_x.sh "#!/bin/bash\npython3 - <<'EOF'\ncmd = [\"kill\", \"-9\",  # killpg-gate:allow first line only\n       \"-1\"]\nEOF\n")"
expect_pass "P5-HDALL argv joined across two lines inside a heredoc, both lines marked (golden-FALSE)" \
    "$(mkfix p5hdall tests/test_x.sh "#!/bin/bash\npython3 - <<'EOF'\ncmd = [\"kill\", \"-9\",  # killpg-gate:allow a\n       \"-1\"]  # killpg-gate:allow b\nEOF\n")"
expect_fail "P6-NONTEST argv joined across two lines, both lines marked, NOT a test path (marker ignored)" \
    "$(mkfix p6nontest lib/w.py 'cmd = ["kill", "-9",  # killpg-gate:allow a\n       "-1"]  # killpg-gate:allow b\n')"
expect_fail "F-J4 last item a triple-quoted string spanning two lines (its first line can carry no comment)" \
    "$(mkfix fj4tq tests/test_m.py 'cmd = ["kill",  # killpg-gate:allow a\n       """-9\n-1"""]  # killpg-gate:allow b\n')"

# ── Review r4 (structural, §11.4.276(C)): the JOINED-RECORD SPAN class. A record runs from the line its first item
# starts on to the line its last item ends on, and an audited marker drops it only when EVERY line of that span
# carries its own marker. Every branch of joined_records that sets the span (a STRING item, an f-string item, a `+`
# non-string operand, the lone record, the heredoc offset) has a marker-first-only and a marker-last-only fixture
# (each MUST FAIL) and, where every line can carry a comment at all, an all-lines-marked golden-FALSE (MUST PASS). The
# lone record is written for an f-string with a field (SR-*) and for a string whose value differs from its text
# through a decoded escape (ES-MLAST, ES-MK in the STRING-VALUE block below). The first line of a multi-line string
# token can hold no comment (the token runs past its end), so those shapes have no all-marked twin. The raw text of an f-string with a field is blanked from the shell-operand view (the
# record carries it), and a `+` operand or a field written `{ pg` reads as a signal spec on the raw line, so these
# fixtures can FAIL only through the record whose span is under test.
expect_fail "JR-RPLUS '+' operand continued on the next line, marker on the first line only (reviewer r3 RK3 shape)" \
    "$(mkfix jr_rplus tests/test_m.py 'cmd = ["kill", "-9", "-" + str(  # killpg-gate:allow first line only\n       pg)]\n')"
expect_fail "JR-RPLUSL '+' operand continued on the next line, marker on the last line only" \
    "$(mkfix jr_rplusl tests/test_m.py 'cmd = ["kill", "-9", "-" + str(\n       pg)]  # killpg-gate:allow last line only\n')"
expect_pass "JR-RPLUSALL '+' operand continued on the next line, both lines marked (golden-FALSE)" \
    "$(mkfix jr_rplusall tests/test_m.py 'cmd = ["kill", "-9", "-" + str(  # killpg-gate:allow a\n       pg)]  # killpg-gate:allow b\n')"
expect_fail "JR-FSC3 multi-line f-string as the last item, marker inside its field on the first line only (reviewer r3 RK4 shape)" \
    "$(mkfix jr_fsc3 tests/test_m.py 'import subprocess\nsubprocess.run(["kill", "-9", f"""-{pg  # killpg-gate:allow a\n}"""])\n')"
expect_fail "JR-FSC3L multi-line f-string as the last item, marker on the last line only" \
    "$(mkfix jr_fsc3l tests/test_m.py 'import subprocess\nsubprocess.run(["kill", "-9", f"""-{ pg\n}"""])  # killpg-gate:allow b\n')"
expect_pass "JR-FSC3ALL multi-line f-string as the last item, both lines marked (golden-FALSE)" \
    "$(mkfix jr_fsc3all tests/test_m.py 'import subprocess\nsubprocess.run(["kill", "-9", f"""-{ pg  # killpg-gate:allow a\n}"""])  # killpg-gate:allow b\n')"
expect_fail "JR-FFIRST f-string as the FIRST item, marker on the first line only" \
    "$(mkfix jr_ffirst tests/test_m.py 'cmd = [f"kill", "-9",  # killpg-gate:allow a\n       "-1"]\n')"
expect_pass "JR-FFIRSTALL f-string as the first item of a one-line record after another record, line marked (golden-FALSE)" \
    "$(mkfix jr_ffirstall tests/test_m.py 'a = ["x", "y"]\ncmd = [f"kill", "-9", "-1"]  # killpg-gate:allow a\n')"
expect_fail "JR-FLAST one-line f-string as the LAST item, marker on the last line only" \
    "$(mkfix jr_flast tests/test_m.py 'cmd = ["kill", "-9",\n       f"-1"]  # killpg-gate:allow b\n')"
expect_fail "JR-FSL one-line f-string as the last item, marker on the first line only" \
    "$(mkfix jr_fsl tests/test_m.py 'cmd = ["kill", "-9",  # killpg-gate:allow a\n       f"-1"]\n')"
expect_pass "JR-FALL one-line f-string as the last item, both lines marked (golden-FALSE)" \
    "$(mkfix jr_fall tests/test_m.py 'cmd = ["kill", "-9",  # killpg-gate:allow a\n       f"-1"]  # killpg-gate:allow b\n')"
expect_fail "JR-FML multi-line f-string as the FIRST item, marker on the last line only" \
    "$(mkfix jr_fml tests/test_m.py 'cmd = [f"""kill\n""", "-9", "-1"]  # killpg-gate:allow b\n')"
expect_fail "JR-S1 multi-line plain string as the FIRST item, marker on the last line only" \
    "$(mkfix jr_s1 tests/test_m.py 'cmd = ["""kill\n-9""", "-1"]  # killpg-gate:allow b\n')"
expect_fail "JR-P4HDL argv joined across two lines inside a heredoc, marker on the last line only" \
    "$(mkfix jr_p4hdl tests/test_x.sh "#!/bin/bash\npython3 - <<'EOF'\ncmd = [\"kill\", \"-9\",\n       \"-1\"]  # killpg-gate:allow last line only\nEOF\n")"
expect_fail "SR-FIRST lone multi-line f-string with a field, marker inside the field on the first line only" \
    "$(mkfix sr_first tests/test_m.py 'import os\nos.system(f"""kill -{ pg  # killpg-gate:allow a\n}""")\n')"
expect_fail "SR-LAST lone multi-line f-string with a field, marker on the last line only" \
    "$(mkfix sr_last tests/test_m.py 'import os\nos.system(f"""kill -{ pg\n}""")  # killpg-gate:allow b\n')"
expect_pass "SR-ALL lone multi-line f-string with a field, both lines marked (golden-FALSE)" \
    "$(mkfix sr_all tests/test_m.py 'import os\nos.system(f"""kill -{ pg  # killpg-gate:allow a\n}""")  # killpg-gate:allow b\n')"

# ── Review r4 (structural): the f-string RENDER class (round-3 F1). A replacement field is read by its TOKENS: a
# plain identifier chain (in parentheses or a one-argument str/int/... call, conversion none/!s/!r/!a, format spec
# '' or 'd', no `=`) is the operand `$<chain>`, an integer literal its digits, anything else `$(?)` (never a plain
# name, so no guard clears it). Before, the field's raw source was used, so a blank or a comment inside the field
# (`f"-{ pg }"`) split the operand and the kill went unseen. The same reading spells a `+` operand (`"-" + str(pg - 1)`
# was `$pg`, the LAST name, cleared by a guard on pg). A guard names the WHOLE chain: `self.pg > 1` does not guard a
# bare `pg`, and a t-string (a template, not code) can never fake a guard.
expect_fail "FR-A argv f-string field with blanks '{ pg }', unguarded" \
    "$(mkfix fr_a lib/w.py 'import subprocess\nsubprocess.run(["kill", f"-{ pg }"])\n')"
expect_fail "FR-B the same field on a continuation line" \
    "$(mkfix fr_b lib/w.py 'import subprocess\nsubprocess.run(["kill",\n       f"-{ pg }"])\n')"
expect_fail "FR-C a comment inside a multi-line replacement field" \
    "$(mkfix fr_c lib/w.py 'import subprocess\nsubprocess.run(["kill",\n    f"""-{pg  # plain comment\n}"""])\n')"
expect_fail "FR-D dotted chain field '{ self.pg }', unguarded" \
    "$(mkfix fr_d lib/w.py 'import subprocess\nsubprocess.run(["kill", f"-{ self.pg }"])\n')"
expect_fail "FR-E lone f-string command line with shell=True, field '{ pg }'" \
    "$(mkfix fr_e lib/w.py 'import subprocess\nsubprocess.run(f"kill -{ pg }", shell=True)\n')"
expect_fail "FR-F '\"kill \" + f\"-{ pg }\"' with shell=True" \
    "$(mkfix fr_f lib/w.py 'import subprocess\nsubprocess.run("kill " + f"-{ pg }", shell=True)\n')"
expect_fail "FR-G field '{pg - 1}' although pg is guarded (an expression is never cleared)" \
    "$(mkfix fr_g lib/w.py 'import subprocess\ndef k(pg):\n    if pg > 1:\n        subprocess.run(["kill", f"-{pg - 1}"])\n')"
expect_fail "FR-H '\"-\" + str(pg - 1)' although pg is guarded" \
    "$(mkfix fr_h lib/w.py 'import subprocess\ndef k(pg):\n    if pg > 1:\n        subprocess.run(["kill", "-" + str(pg - 1)])\n')"
expect_fail "FR-I '\"-\" + str(self.pg)' with the guard on a bare pg" \
    "$(mkfix fr_i lib/w.py 'import subprocess\ndef k(self, pg):\n    if pg > 1:\n        subprocess.run(["kill", "-" + str(self.pg)])\n')"
expect_fail "FR-J a t-string spelling a comparator is a template, not a guard" \
    "$(mkfix fr_j lib/w.py 'import os\ndef k(pg):\n    x = t"pg > 1"\n    os.killpg(pg, 9)\n')"
expect_fail "FR-K field '{pg:x}' (a non-decimal spec changes the value kill receives) although pg is guarded" \
    "$(mkfix fr_k lib/w.py 'import subprocess\ndef k(pg):\n    if pg > 1:\n        subprocess.run(["kill", f"-{pg:x}"])\n')"
expect_fail "FR-M a guard on self.pg does not guard a bare pg" \
    "$(mkfix fr_m lib/w.py 'import os\ndef k(self, pg):\n    if self.pg > 1:\n        os.killpg(pg, 9)\n')"
expect_fail "FR-N a mirrored guard on pg.x does not guard a bare pg" \
    "$(mkfix fr_n lib/w.py 'import os\ndef k(pg):\n    if 1 < pg.x:\n        os.killpg(pg, 9)\n')"
expect_pass "FR-GA guarded '{ pg }' (golden-FALSE)" \
    "$(mkfix fr_ga lib/w.py 'import subprocess\ndef k(pg):\n    if pg > 1:\n        subprocess.run(["kill", f"-{ pg }"])\n')"
expect_pass "FR-GB guarded '{(pg)}' (golden-FALSE)" \
    "$(mkfix fr_gb lib/w.py 'import subprocess\ndef k(pg):\n    if pg > 1:\n        subprocess.run(["kill", f"-{(pg)}"])\n')"
expect_pass "FR-GC guarded '{pg!r}' (golden-FALSE)" \
    "$(mkfix fr_gc lib/w.py 'import subprocess\ndef k(pg):\n    if pg > 1:\n        subprocess.run(["kill", f"-{pg!r}"])\n')"
expect_pass "FR-GD guarded '{pg:d}' (golden-FALSE)" \
    "$(mkfix fr_gd lib/w.py 'import subprocess\ndef k(pg):\n    if pg > 1:\n        subprocess.run(["kill", f"-{pg:d}"])\n')"
expect_pass "FR-GE guarded dotted '{ self.pg }' (golden-FALSE)" \
    "$(mkfix fr_ge lib/w.py 'import subprocess\ndef k(self):\n    if self.pg > 1:\n        subprocess.run(["kill", f"-{ self.pg }"])\n')"
expect_pass "FR-GF guarded lone f-string command line with shell=True (golden-FALSE)" \
    "$(mkfix fr_gf lib/w.py 'import subprocess\ndef k(pg):\n    if pg > 1:\n        subprocess.run(f"kill -{ pg }", shell=True)\n')"
expect_pass "FR-GG guarded '\"-\" + str(self.pg)' (golden-FALSE)" \
    "$(mkfix fr_gg lib/w.py 'import subprocess\ndef k(self):\n    if self.pg > 1:\n        subprocess.run(["kill", "-" + str(self.pg)])\n')"
expect_pass "FR-GH guarded '\"-\" + str( pg )' (golden-FALSE)" \
    "$(mkfix fr_gh lib/w.py 'import subprocess\ndef k(pg):\n    if pg > 1:\n        subprocess.run(["kill", "-" + str( pg )])\n')"
# FR-GI / FR-GM: a comment or a line break AFTER the conversion `!r` / `!s` is what render_fstring's NL/COMMENT filter
# keeps out of render_field's `rest` (which must be empty); FR-GL (a comment right after the expression) is also covered
# by render_operand's own filter, so only the two filters together are load-bearing there (RF1X below, review r4).
# FR-GU is the control needle: the same shape unguarded must FAIL, so a PASS of FR-GI/GL/GM is a guard, not blindness.
expect_pass "FR-GI guarded field with a comment after its conversion (golden-FALSE)" \
    "$(mkfix fr_gi lib/w.py 'import subprocess\ndef k(pg):\n    if pg > 1:\n        subprocess.run(["kill",\n            f"""-{pg!r  # plain comment\n}"""])\n')"
expect_pass "FR-GM guarded field with a line break after its conversion (golden-FALSE)" \
    "$(mkfix fr_gm lib/w.py 'import subprocess\ndef k(pg):\n    if pg > 1:\n        subprocess.run(["kill",\n            f"""-{pg!s\n}"""])\n')"
expect_pass "FR-GL guarded field with a comment right after its expression (golden-FALSE)" \
    "$(mkfix fr_gl lib/w.py 'import subprocess\ndef k(pg):\n    if pg > 1:\n        subprocess.run(["kill",\n            f"""-{pg  # plain comment\n}"""])\n')"
expect_fail "FR-GU the FR-GI shape with no guard (control needle)" \
    "$(mkfix fr_gu lib/w.py 'import subprocess\ndef k(pg):\n    subprocess.run(["kill",\n        f"""-{pg!r  # plain comment\n}"""])\n')"
expect_pass "FR-GJ a t-string beside a really guarded call (golden-FALSE)" \
    "$(mkfix fr_gj lib/w.py 'import os\ndef k(pg):\n    x = t"{pg}"\n    if pg > 1:\n        os.killpg(pg, 9)\n')"
expect_fail "FR-O '\"-\" + str(int(pg))' although pg is guarded (int() truncates a float 1.5 to 1: never transparent)" \
    "$(mkfix fr_o lib/w.py 'import subprocess\ndef k(pg):\n    if pg > 1:\n        subprocess.run(["kill", "-" + str(int(pg))])\n')"
expect_fail "SR-NL lone multi-line f-string script: a line break separates commands (a probe on line 1 must not hide line 2)" \
    "$(mkfix sr_nl lib/w.py 'import os\nos.system(f"""kill -s 0 {pid}\nkill -9 -{pg}\n""")\n')"
expect_fail "FR-NL the same script as an argv item of 'sh -c'" \
    "$(mkfix fr_nl lib/w.py 'import subprocess\nsubprocess.run(["sh", "-c", f"""kill -s 0 {pid}\nkill -9 -{pg}\n"""])\n')"
expect_pass "FR-GK guarded '-9' then '{ pg }': the raw text of the f-string must not decide (golden-FALSE)" \
    "$(mkfix fr_gk lib/w.py 'import subprocess\ndef k(pg):\n    if pg > 1:\n        subprocess.run(["kill", "-9", f"-{ pg }"])\n')"

# ── Review r4 (structural): the STRING-VALUE class. A record holds what the string IS at run time, not how it is
# spelled: escape sequences decoded (\n \t \xNN \NNN \uNNNN \N{..}, a backslash-newline; a bytes literal read as
# latin-1; an f-string's literal parts likewise, unless raw), adjacent literals glued with no blank ("ki" "ll" is
# `kill`), and a `$` written inside a Python string spelled `$\x04` (it is the SHELL's expansion of the child's
# environment, never the guarded Python name of the same spelling). A string whose value differs from its text is read
# only through its record (blanked from the shell-operand view), and the Python prefilter also admits a file where
# `kill` exists only at run time (a literal ending in k/ki/kil, a letter-spelling escape). Members, each with a
# planted violation and, where the shape allows one, a golden-FALSE: escapes ES-*, adjacency AD-*, shell `$` SD-*.
expect_fail "ES-NL an escaped line break separates two commands" \
    "$(mkfix es_nl lib/w.py 'import os\nos.system("kill -s 0 1\\nkill -9 -1")\n')"
expect_fail "ES-TAB escaped tabs between kill and its operands" \
    "$(mkfix es_tab lib/w.py 'import os\nos.system("kill\\t-9\\t-1")\n')"
expect_fail "ES-HEX the command word spelled with a hex escape" \
    "$(mkfix es_hex lib/w.py 'import os\nos.system("\\x6bill -9 -1")\n')"
expect_fail "ES-OCT the command word spelled with an octal escape" \
    "$(mkfix es_oct lib/w.py 'import os\nos.system("\\153ill -9 -1")\n')"
expect_fail "ES-UNI the command word spelled with a \\u escape" \
    "$(mkfix es_uni lib/w.py 'import os\nos.system("\\u006bill -9 -1")\n')"
expect_fail "ES-NAME the command word spelled with a \\N{} escape" \
    "$(mkfix es_name lib/w.py 'import os\nos.system("\\N{LATIN SMALL LETTER K}ill -9 -1")\n')"
expect_fail "ES-CONT a backslash-newline inside a one-line string" \
    "$(mkfix es_cont lib/w.py 'import os\nos.system("kill -9 \\\n-1")\n')"
expect_fail "ES-BYTES a bytes literal with an escaped line break" \
    "$(mkfix es_bytes lib/w.py 'import os\nos.system(b"kill -s 0 1\\nkill -9 -1")\n')"
expect_fail "ES-FNL an f-string without a field, escaped line break" \
    "$(mkfix es_fnl lib/w.py 'import os\nos.system(f"kill -s 0 1\\nkill -9 -1")\n')"
expect_fail "ES-FHEX an f-string literal part spelled with a hex escape" \
    "$(mkfix es_fhex lib/w.py 'import os\nos.system(f"\\x6bill -9 -{pg}")\n')"
expect_fail "ES-ARGV the escaped script as an argv item of sh -c" \
    "$(mkfix es_argv lib/w.py 'import subprocess\nsubprocess.run(["sh", "-c", "kill -s 0 1\\nkill -9 -1"])\n')"
expect_fail "ES-MLAST multi-line string with an escape, marker on the last line only" \
    "$(mkfix es_mlast tests/test_m.py 'import os\nos.system("""kill -s 0 1\\n\nkill -9 -1""")  # killpg-gate:allow b\n')"
expect_pass "ES-MK one-line escaped string, line marked (golden-FALSE)" \
    "$(mkfix es_mk tests/test_m.py 'import os\nos.system("kill -s 0 1\\nkill -9 -1")  # killpg-gate:allow a\n')"
expect_pass "ES-GF guarded field followed by an escaped line break (golden-FALSE)" \
    "$(mkfix es_gf lib/w.py 'import os\ndef k(pg):\n    if pg > 1:\n        os.system(f"kill -9 -{pg}\\n")\n')"
expect_pass "ES-GX the raw text -\\x0a is no target: the value is read only through its record (golden-FALSE)" \
    "$(mkfix es_gx lib/w.py 'import os\nos.system("kill -9 -\\x0a")\n')"
expect_pass "ES-PROSE escaped prose with no group target (golden-FALSE)" \
    "$(mkfix es_prose lib/w.py 'import os\nprint("press\\nkill switch")\nos.system("echo kill\\tdone")\n')"
expect_fail "AD-SPLIT adjacent literals glue with no blank: the command word split in two" \
    "$(mkfix ad_split lib/w.py 'import os\nos.system("ki" "ll -9 -1")\n')"
expect_fail "AD-PLUS the same split joined by +" \
    "$(mkfix ad_plus lib/w.py 'import os\nos.system("ki" + "ll -9 -1")\n')"
expect_fail "AD-LINES adjacent literals on two lines glue the target" \
    "$(mkfix ad_lines lib/w.py 'import os\nos.system("kill -9 -"\n          "1")\n')"
expect_fail "AD-KILLPG adjacent literals spell killpg" \
    "$(mkfix ad_killpg lib/w.py 'import os\ngetattr(os, "kill" "pg")(1, 9)\n')"
expect_pass "AD-GF guarded split command word (golden-FALSE)" \
    "$(mkfix ad_gf lib/w.py 'import os\ndef k(pg):\n    if pg > 1:\n        os.system("ki" f"ll -9 -{pg}")\n')"
expect_pass "AD-PROSE adjacent prose literals (golden-FALSE)" \
    "$(mkfix ad_prose lib/w.py 'x = "desk" "top"\ny = "kill" "ing time"\n')"
# Adjacent literals on several lines are ONE record, so a marker on the literal that holds the kill does not set aside
# the lines of the other literals (the shape the repository scan found in a fastcycle test, review r4); the remedy is a
# marked constant of its own, joined with `+` (its name stays a name in the record).
expect_fail "AD-MARK1 adjacent literals on three lines, only the middle line (the kill) marked" \
    "$(mkfix ad_mark1 tests/test_m.py 'import os\nos.system("echo a\\n"\n          "kill -9 -1\\n"  # killpg-gate:allow b\n          "echo c")\n')"
expect_pass "AD-MARKALL adjacent literals on three lines, every line marked (golden-FALSE)" \
    "$(mkfix ad_markall tests/test_m.py 'import os\nos.system("echo a\\n"  # killpg-gate:allow a\n          "kill -9 -1\\n"  # killpg-gate:allow b\n          "echo c")  # killpg-gate:allow c\n')"
expect_pass "AD-CONST the kill in its own marked constant, joined by + (golden-FALSE)" \
    "$(mkfix ad_const tests/test_m.py 'import os\nK = "kill -9 -1\\n"  # killpg-gate:allow k\nos.system("echo a\\n" + K + "echo c")\n')"
expect_fail "SD-PLAIN a shell \$pg in a Python string is not the guarded Python pg" \
    "$(mkfix sd_plain lib/w.py 'import os\ndef k(pg):\n    if pg > 1:\n        os.system("kill -9 -$pg")\n')"
expect_fail "SD-BRACE \${pg} in an argv script is not the guarded Python pg" \
    "$(mkfix sd_brace lib/w.py 'import subprocess\ndef k(pg):\n    if pg > 1:\n        subprocess.run(["sh", "-c", "kill -9 -${pg}"])\n')"
expect_fail "SD-ESC \$pg in an escaped string (read through its record only)" \
    "$(mkfix sd_esc lib/w.py 'import os\ndef k(pg):\n    if pg > 1:\n        os.system("kill -9 -$pg\\n")\n')"
expect_fail "SD-PKILL pkill -g \$pg in a Python string" \
    "$(mkfix sd_pkill lib/w.py 'import os\ndef k(pg):\n    if pg > 1:\n        os.system("pkill -g $pg")\n')"
expect_pass "SD-GF the Python pg as a + operand stays guarded (golden-FALSE)" \
    "$(mkfix sd_gf lib/w.py 'import subprocess\ndef k(pg):\n    if pg > 1:\n        subprocess.run(["kill", "-9", "-" + str(pg)])\n')"

# ── Review r5 (F7, class closure): EVERY transformation step of the string / f-string / list / dotted-name pipeline has
# a discriminating fixture. Census (control-needled: `grep -c` of each step's source line returns 1, a fabricated token
# returns 0): shell_lit (every `$`, in a string and in an f-string literal part) / strval escapes + raw + bytes /
# fmid_val (raw f-string, the f-string's own quote) / adjacency glue (string-string, string-f-string, f-string-f-string)
# / `+` glue / list-item blank quoting (quoted, escaped, glued) / comma join / dotted killpg (a lone string, glued
# strings, a shell word) / NFKC of a field name. Names KR-*: each planted violation has its golden-FALSE.
expect_fail "KR1 two shell \$ in one string: every one is the shell's, never the Python pg" \
    "$(mkfix kr1 lib/w.py 'import os\ndef k(pg):\n    if pg > 1:\n        os.system("echo $a\\nkill -9 -$pg")\n')"
expect_fail "KR2 two shell \$ in an f-string literal part" \
    "$(mkfix kr2 lib/w.py 'import os\ndef k(pg):\n    if pg > 1:\n        os.system(f"echo $a; kill -9 -$pg {x}")\n')"
expect_fail "KR4 a string glued to an f-string with no blank: kill -9 -{pg}" \
    "$(mkfix kr4 lib/w.py 'import os\nos.system("kill -9 -" f"{pg}")\n')"
expect_pass "KR4G the same, guarded (golden-FALSE)" \
    "$(mkfix kr4g lib/w.py 'import os\ndef k(pg):\n    if pg > 1:\n        os.system("kill -9 -" f"{pg}")\n')"
expect_fail "KR4F an f-string glued to an f-string" \
    "$(mkfix kr4f lib/w.py 'import os\nos.system(f"kill -9 -" f"{pg}")\n')"
expect_pass "KR4FG the same, guarded (golden-FALSE)" \
    "$(mkfix kr4fg lib/w.py 'import os\ndef k(pg):\n    if pg > 1:\n        os.system(f"kill -9 -" f"{pg}")\n')"
expect_pass "KR5 a list item holding blanks is ONE argument: -f 'worker -g 1' is a pattern (golden-FALSE)" \
    "$(mkfix kr5 lib/w.py 'import subprocess\nsubprocess.run(["pkill","-f","worker -g 1"])\n')"
expect_fail "KR5B pkill -g 1 as separate list items" \
    "$(mkfix kr5b lib/w.py 'import subprocess\nsubprocess.run(["pkill","-g","1"])\n')"
expect_pass "KR5E an inner double quote of a list item is escaped: -f 'a\" -g 1 \"b' is one pattern (golden-FALSE)" \
    "$(mkfix kr5e lib/w.py 'import subprocess\nsubprocess.run(["pkill", "-f", "a\\" -g 1 \\"b"])\n')"
expect_fail "KR5J a concatenation with a blank inside is ONE list item and is not quoted: -f worker -g 1" \
    "$(mkfix kr5j lib/w.py 'import subprocess\nsubprocess.run(["pkill", "-f", "worker " + "-g 1"])\n')"
expect_fail "KR5C list items joined by a blank, spelled so the raw view cannot see them: kill -9 -1" \
    "$(mkfix kr5c lib/w.py 'import subprocess\nsubprocess.run(["kill", "\\x2d9", "\\x2d1"])\n')"
expect_fail "KR5D a \$ built by concatenation is still the shell's" \
    "$(mkfix kr5d lib/w.py 'import os\ndef k(pg):\n    if pg > 1:\n        os.system("kill -9 -" + "$" + "pg")\n')"
expect_pass "KR7 a raw f-string keeps its backslash-n: no second command (golden-FALSE)" \
    "$(mkfix kr7 lib/w.py 'import os\nos.system(rf"echo {x}\\nkill -9 -1")\n')"
expect_fail "KR7B the same non-raw f-string: a second command" \
    "$(mkfix kr7b lib/w.py 'import os\nos.system(f"echo {x}\\nkill -9 -1")\n')"
expect_pass "KR7C a raw bytes literal keeps its backslash-n (golden-FALSE)" \
    "$(mkfix kr7c lib/w.py 'import os\nos.system(rb"kill -s 0 1\\nkill -9 -1")\n')"
expect_fail "KR8 an f-string part holding double quotes inside a triple-quoted f-string is decoded in its own quote" \
    "$(mkfix kr8 lib/w.py 'import os\nos.system(f"""echo "a"\\nkill -9 -1{x}""")\n')"
expect_fail "KR12 a lone dotted killpg string" \
    "$(mkfix kr12 lib/w.py 'eval("os.killpg")(pg,9)\n')"
expect_fail "KR12B dotted killpg spelled by glued strings, so the raw view cannot see it" \
    "$(mkfix kr12b lib/w.py 'eval("os.kil" "lpg")(pg,9)\n')"
expect_fail "KR12C dotted killpg spelled by a concatenation" \
    "$(mkfix kr12c lib/w.py 'eval("os.kil" + "lpg")(pg,9)\n')"
expect_fail "KR12D dotted killpg as a shell word" \
    "$(mkfix kr12d lib/w.sh 'x="os.killpg"\neval $x\n')"
expect_pass "KR12G a comparison against the dotted string is no call (golden-FALSE)" \
    "$(mkfix kr12g lib/w.py 'x = ("os.killpg" == y)\n')"
expect_pass "KR14 a fullwidth field name is the same Python name (guarded, golden-FALSE)" \
    "$(mkfix kr14 lib/w.py 'import os\ndef k(ｐｇ):\n    if ｐｇ > 1:\n        os.system(f"kill -9 -{ｐｇ}")\n')"

# JOINED-RECORD AND RENDER PAIRED MUTATIONS (§1.1). KM3/KM4/KM6 (review r3) and RK1..RK6 (review r4, the reviewer's
# mutants of round 3 re-applied to this gate's text) are adopted verbatim; KX1..KX4 (review r3), KX5..KX14, RF1..RF23
# and RF1X (review r4) are our own. Each mutant is applied to a gate copy that lives in a REPO-SHAPED tree ($TMP/shadow_<name>/scripts/gates, the
# real scripts/lib copied beside it), so the copy resolves its libraries exactly as the real gate does (review r4: a
# copy outside such a tree loses third_party_prune / gate_env_override and changes its exit status on unrelated
# cases). The unmutated CONTROL copy runs first and must reproduce the real gate's exit status on every fixture below.
# KM8 (the string token's END line read from its START line) is recorded EQUIVALENT: the two differ only for a
# multi-line string token, and the first line of such a token can never hold a COMMENT token (a comment runs to the end
# of its line, and the string starts after any code on that line), so that line is never in `marks` and the record is
# kept either way. The equivalence is asserted on every fixture of this list (F-J4 is the multi-line-string shape).
JR_ALL="gfj1 gfj3 fj2 p1last p2mid p3all3 p4hd p5hdall p6nontest fj4tq jr_rplus jr_rplusl jr_rplusall jr_fsc3 jr_fsc3l
jr_fsc3all jr_ffirst jr_ffirstall jr_flast jr_fsl jr_fall jr_fml jr_s1 jr_p4hdl sr_first sr_last sr_all fr_a fr_b fr_c fr_d
fr_e fr_f fr_g fr_h fr_i fr_j fr_k fr_m fr_n fr_o sr_nl fr_nl fr_ga fr_gb fr_gc fr_gd fr_ge fr_gf fr_gg fr_gh fr_gi fr_gj fr_gk fr_gl fr_gm fr_gu
es_nl es_tab es_hex es_oct es_uni es_name es_cont es_bytes es_fnl es_fhex es_argv es_mlast es_mk es_gf
es_gx es_prose ad_split ad_plus ad_lines ad_killpg ad_gf ad_prose ad_mark1 ad_markall ad_const sd_plain sd_brace sd_esc sd_pkill
sd_gf kr1 kr2 kr4 kr4g kr4f kr4fg kr5 kr5b kr5e kr5j kr5c kr5d kr7 kr7b kr7c kr8 kr12 kr12b kr12c kr12d kr12g kr14"
mk_shadow_gate() { # $1=name $2=old text ('' = unmutated) $3=new text [$4=second old text $5=its new text]
    # -> prints the path of the gate copy. Each old text must occur exactly once (else exit 3: a stale mutation).
    local d="$TMP/shadow_$1"
    mkdir -p "$d/scripts/gates" "$d/scripts/lib" || return 1
    cp "$SCRIPT_DIR"/../lib/*.sh "$d/scripts/lib/" || return 1
    OLD="$2" NEW="$3" OLD2="${4:-}" NEW2="${5:-}" SRC="$GATE" DST="$d/scripts/gates/cm_killpg_pgid_guard.sh" python3 -I -c '
import os
s = open(os.environ["SRC"]).read()
for ko, kn in (("OLD", "NEW"), ("OLD2", "NEW2")):
    o = os.environ[ko]
    if o:
        if s.count(o) != 1:
            raise SystemExit(3)
        s = s.replace(o, os.environ[kn], 1)
open(os.environ["DST"], "w").write(s)' || return 1
    printf '%s\n' "$d/scripts/gates/cm_killpg_pgid_guard.sh"
}
CTL="$(mk_shadow_gate CONTROL '' '')"
ctl_bad=0
if [ -z "$CTL" ]; then
    echo "❌ META FAIL: could not build the CONTROL shadow tree"; ctl_bad=1
else
    for fx in $JR_ALL; do
        want="$(verdict "$GATE" "$TMP/$fx")"; got="$(verdict "$CTL" "$TMP/$fx")"
        if [ "$got" != "$want" ]; then
            echo "❌ META FAIL: CONTROL shadow copy differs from the real gate on ${fx} (rc ${want} -> ${got})"; ctl_bad=1
        fi
    done
fi
if [ "$ctl_bad" -eq 0 ]; then
    echo "✅ META OK:   CONTROL shadow copy (unmutated, repo-shaped tree) reproduces the real gate on every joined/render fixture"
else
    rc=1
fi
jr_mut() { # $1=name  $2=old text  $3=new text  $4="fixture:rc ..." | EQUIV
    local name="$1" old="$2" new="$3" spec="$4" mg fx want got bad=0 n=0
    if ! mg="$(mk_shadow_gate "$name" "$old" "$new" "${JR_OLD2:-}" "${JR_NEW2:-}")" || [ -z "$mg" ]; then
        echo "❌ META FAIL: mutation ${name} — target text not found exactly once in the gate (stale mutation)"
        rc=1; return
    fi
    if [ "$spec" = EQUIV ]; then
        for fx in $JR_ALL; do
            n=$(( n + 1 ))
            want="$(verdict "$GATE" "$TMP/$fx")"; got="$(verdict "$mg" "$TMP/$fx")"
            if [ "$got" != "$want" ]; then
                echo "❌ META FAIL: mutation ${name} was recorded EQUIVALENT but fixture ${fx} changed (rc ${want} -> ${got})"
                bad=$(( bad + 1 ))
            fi
        done
        [ "$bad" -eq 0 ] && echo "✅ META OK:   mutation ${name} — EQUIVALENT as recorded: none of ${n} fixtures changed"
    else
        for fx in $spec; do
            n=$(( n + 1 ))
            want="${fx##*:}"; fx="${fx%%:*}"
            got="$(verdict "$mg" "$TMP/$fx")"
            if [ "$got" != "$want" ]; then
                echo "❌ META FAIL: mutation ${name} — fixture ${fx} did not change (rc=${got}, expected ${want} under the mutant)"
                bad=$(( bad + 1 ))
            fi
        done
        [ "$bad" -eq 0 ] && echo "✅ META OK:   mutation ${name} — killed by all ${n} named fixtures"
    fi
    [ "$bad" -eq 0 ] || rc=1
}
JR='joined = [r for r in joined if not all(x in marks for x in range(r[0], r[2] + 1))]'
SFIRST=$'            if not cur:\n                first[0] = t.start[0]\n            val, dec = strval(t.string)'
FFIRST=$'            if not cur:\n                first[0] = t.start[0]\n            txt, nf, dec = render_fstring('
SLAST=$'            rend.append(dec)\n            last[0] = t.end[0]'
FLAST=$'            rend.append(nf > 0 or dec)\n            last[0] = toks[j - 1].end[0]'
PLAST=$'            rend.append(False)\n            last[0] = toks[j - 1].end[0]'
HDAPP='joined.append((idxs[0] + ln, tx, idxs[0] + end))'
LONE='recs.append((first[0], cur[0], False, last[0]))'
# the reviewer's round-3 mutants, re-applied to this text
jr_mut RK1 "$JR" 'joined = [r for r in joined if not all(x in marks for x in range(r[0] + 1, r[2] + 1))]' "p1last:0 jr_rplusl:0 jr_fsc3l:0 jr_flast:0"
jr_mut RK2 "$HDAPP" 'joined.append((idxs[0] + ln, tx, idxs[0] + end - 1))' "p4hd:0"
jr_mut RK3 "$PLAST" $'            rend.append(False)\n            last[0] = t.start[0]' "jr_rplus:0"
jr_mut RK4 "$FLAST" $'            rend.append(nf > 0 or dec)\n            last[0] = t.start[0]' "jr_fsc3:0 sr_first:0"
jr_mut RK5 "$JR" 'joined = [r for r in joined if not all((x in marks or x - 1 in marks) for x in range(r[0], r[2] + 1))]' "fj2:0 jr_rplus:0 jr_fsl:0 sr_first:0"
jr_mut RK6 "$SFIRST" $'            first[0] = t.start[0]\n            val, dec = strval(t.string)' "p1last:0 p2mid:0"
# review r3 (kept)
jr_mut KM3 "$JR" 'joined = [r for r in joined if not all(x in marks for x in (r[0], r[2]))]' "p2mid:0 fj4tq:0"
jr_mut KM4 "$JR" 'joined = [r for r in joined if not all(x in marks for x in (r[2],))]' "p1last:0 p2mid:0 fj4tq:0"
jr_mut KM6 "$HDAPP" 'joined.append((idxs[0] + ln, tx, idxs[0] + ln))' "p4hd:0"
jr_mut KM8 "$SLAST" $'            rend.append(dec)\n            last[0] = t.start[0]' EQUIV
jr_mut KX1 "$JR" 'joined = [r for r in joined if not all(x in marks for x in range(r[0], r[2]))]' "fj2:0 p4hd:0"
jr_mut KX2 "$JR" 'joined = [r for r in joined if not any(x in marks for x in range(r[0], r[2] + 1))]' "fj2:0 p1last:0 p2mid:0 p4hd:0 fj4tq:0 ad_mark1:0"
jr_mut KX3 $'        if allowok:\n            joined = [r' $'        if True:\n            joined = [r' "p6nontest:0"
jr_mut KX4 $'        if allowok:\n            joined = [r' $'        if False:\n            joined = [r' "gfj1:1 gfj3:1 p3all3:1 p5hdall:1 ad_markall:1 ad_const:1"
# review r4, own: one mutant per span setter of joined_records
jr_mut KX5 "$SLAST" '            rend.append(dec)' "fj2:0 p1last:0 ad_mark1:0"
jr_mut KX6 "$FFIRST" $'            if not cur:\n                first[0] = toks[j - 1].end[0]\n            txt, nf, dec = render_fstring(' "jr_fml:0 sr_last:0"
jr_mut KX7 "$SFIRST" $'            if not cur:\n                first[0] = t.end[0]\n            val, dec = strval(t.string)' "jr_s1:0"
jr_mut KX8 "$PLAST" '            rend.append(False)' "jr_rplus:0"
jr_mut KX9 "$FLAST" $'            rend.append(nf > 0 or dec)\n            last[0] = first[0]' "jr_fsc3:0 jr_fsl:0"
jr_mut KX10 "$HDAPP" 'joined.append((idxs[0] + end, tx, idxs[0] + end))' "jr_p4hdl:0"
jr_mut KX11 "$FFIRST" $'            first[0] = t.start[0]\n            txt, nf, dec = render_fstring(' "jr_flast:0"
jr_mut KX12 "$FFIRST" '            txt, nf, dec = render_fstring(' "jr_ffirstall:1"
jr_mut KX13 "$LONE" 'recs.append((last[0], cur[0], False, last[0]))' "sr_last:0 es_mlast:0"
jr_mut KX14 "$LONE" 'recs.append((first[0], cur[0], False, first[0]))' "sr_first:0"
# review r4, own: the f-string render class
RF1O='body = [x for x in toks[k + 1:m] if x.type not in (tokenize.NL, tokenize.COMMENT)]'
RF23O=$'    ts = [x for x in ts if x.type not in (tokenize.NL, tokenize.COMMENT)]\n'
jr_mut RF1 "$RF1O" 'body = list(toks[k + 1:m])' "fr_gi:1 fr_gm:1"
# RF23 removes render_operand's own NL/COMMENT filter. EQUIVALENT alone (review r4): render_operand has two callers,
# render_field (its expression comes from the body render_fstring already filtered) and plus_expr (its operand list
# skips NL and COMMENT before it is built), so no token the filter drops can reach it. It is kept as a second line of
# defence; RF1X shows the pair is load-bearing: with both filters gone FR-GL (a comment right after the expression)
# reaches render_operand as `pg # .. NL` and is no longer read as `$pg`.
jr_mut RF23 "$RF23O" $'    ts = list(ts)\n' EQUIV
JR_OLD2="$RF23O" JR_NEW2=$'    ts = list(ts)\n' jr_mut RF1X "$RF1O" 'body = list(toks[k + 1:m])' "fr_gl:1 fr_gi:1 fr_gm:1"
jr_mut RF2 "and ts[0].string == '(' and" "and ts[0].string == '((' and" "fr_gb:1"
jr_mut RF3 'if not (len(spec) == 0 or ok_d):' 'if False:' "fr_k:0"
jr_mut RF4 '    return render_operand(ops), j' $'    nm = [t.string for t in ops if t.type == tokenize.NAME and t.string not in _WRAP]\n    return ((\x27$\x27 + nm[-1]) if nm else render_operand(ops)), j' "fr_h:0 fr_i:0"
jr_mut RF5 $'        elif len(cur) == 1 and rend[0]:' $'        elif False:' "sr_last:0 fr_e:0 es_nl:0"
jr_mut RF6 'if (match(r2, /^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*/)) id = substr(r2, 1, RLENGTH)' 'if (match(r2, /^[A-Za-z_][A-Za-z0-9_]*/)) id = substr(r2, 1, RLENGTH)' "fr_ge:1 fr_gg:1"
jr_mut RF7 "'FSTRING_END', 'TSTRING_START', 'TSTRING_MIDDLE', 'TSTRING_END')" "'FSTRING_END')" "fr_j:0"
jr_mut RF8 "ok_d = len(spec) == 1 and spec[0].type == FS_MID and spec[0].string == 'd'" 'ok_d = False' "fr_gd:1"
jr_mut RF9 '_tg_t="(^|[^A-Za-z0-9_.])${_tg_re}${FILL_L}"' '_tg_t="(^|[^A-Za-z0-9_])${_tg_re}${FILL_L}"' "fr_m:0"
jr_mut RF10 "_tg_mr=\"\${FILL_R}\${_tg_re}\"'([^A-Za-z0-9_.]|\$)'" "_tg_mr=\"\${FILL_R}\${_tg_re}\"'([^A-Za-z0-9_]|\$)'" "fr_n:0"
jr_mut RF11 '            out.append(render_field(body))' $'            out.append(\x27{ \x27 + \x27 \x27.join(x.string for x in body) + \x27 }\x27)' "fr_a:0 fr_b:0"
jr_mut RF12 'ts[0].string in _WRAP and' 'ts[0].string in () and' "fr_gg:1 fr_gh:1"
jr_mut RF13 "_WRAP = {'str', 'repr', 'format', 'abs', 'float', 'oct', 'hex'}" "_WRAP = {'str', 'int', 'repr', 'format', 'abs', 'float', 'oct', 'hex'}" "fr_o:0"
jr_mut RF14 '            blank(shv, sr, sc, er, ec)' '            pass' "fr_gk:1"
jr_mut RF15 "txt = re.sub(r'[\r\n]+', ' ; ', txt)" 'pass' "sr_nl:0 fr_nl:0"

# STRING-VALUE class (own mutants): no escape decoding in strings / in f-string literal parts, no glue between adjacent
# literals, the old prefilter, an escaped string left in the shell-operand view, a `$` in a Python string read as the
# Python name (in the records / in the shell-operand view).
jr_mut RF16 '    return v, v != body' '    return body, False' "es_nl:0 es_tab:0 es_hex:0 es_oct:0 es_uni:0 es_name:0 es_bytes:0 es_argv:0 es_mlast:0 es_gx:1 ad_mark1:0"
jr_mut RF17 '    return v if isinstance(v, str) else mid' '    return mid' "es_fnl:0 es_fhex:0"
jr_mut RF18 $'            rend.append(dec)\n            last[0] = t.end[0]\n            plus.append(pend[0] or adj[0])' $'            rend.append(dec)\n            last[0] = t.end[0]\n            plus.append(pend[0])' "ad_split:0 ad_lines:0 ad_killpg:0"
jr_mut RF19 $'|[kK](il?)?["\'"\'"\']|\\\\(x[46]|[0-7]{3}|[uUN])\'' "'" "es_hex:0 es_oct:0 es_uni:0 es_name:0 es_fhex:0 ad_split:0 ad_plus:0"
jr_mut RF20 $'    for sr, sc, er, ec in dspans:\n        blank(shv, sr, sc, er, ec)' '    pass' "es_gx:1"
jr_mut RF21 $'    return s.replace(\'$\', \'$\\x04\')' '    return s' "sd_esc:0"
jr_mut RF22 $'                    row[c:c + 1] = [\'$\', \'\\x04\']' '                    pass' "sd_plain:0 sd_pkill:0"

# Review r5 (F7): the reviewer's mutants KRV1/KRV4/KRV5/KRV7/KRV12 re-applied (adopted verbatim in effect), one own mutant
# per remaining step of the class (KR*). KRV10 is accepted EQUIVALENT by the reviewer and not re-applied.
jr_mut KRV1 $'    return s.replace(\'$\', \'$\\x04\')' $'    return s.replace(\'$\', \'$\\x04\', 1)' "kr1:0"
jr_mut KR2 '            out.append(shell_lit(v))' '            out.append(v)' "kr2:0"
jr_mut KRV4 $'            plus.append(pend[0] or adj[0])\n            pend[0] = False\n            adj[0] = True\n            i = j' $'            plus.append(pend[0])\n            pend[0] = False\n            adj[0] = True\n            i = j' "kr4:0 kr4f:0"
jr_mut KRV5 "if glued or not re.search(r'\\s', cur[k]):" 'if True:' "kr5:1"
jr_mut KR5B 'glued = plus[k] or (k + 1 < len(cur) and plus[k + 1])' 'glued = False' "kr5j:0"
# KR5E: the item quoting escapes its inner double quote. The backslash escape (its first .replace) is pinned by round-7
# case q21 (mutant KR5F, section 8.13; it was residual R-KR5F in review r5).
read -r -d '' KR5E_OLD <<'KEOF' || true
.replace('\\', '\\\\').replace('"', '\\"')
KEOF
jr_mut KR5E "${KR5E_OLD%$'\n'}" '' "kr5e:1"
jr_mut KR5C "txt += ('' if plus[k] else ' ') + item(k)" 'txt += item(k)' "kr5c:0"
jr_mut KRV7 $'    if \'r\' in pre.lower():\n        return mid\n    q = start[len(pre):]' $'    q = start[len(pre):]' "kr7:1"
jr_mut KR8 '    q = start[len(pre):]' $'    q = \'"\'' "kr8:0"
# KR9 (`r` dropped from strval's raw test) is EQUIVALENT: ast.literal_eval of a raw literal already returns its body
# unchanged, so the decoded value equals the text; asserted on every fixture of the list, kr7c included.
jr_mut KR9 "if 'r' in pre or 'f' in pre or 't' in pre:" "if 'f' in pre or 't' in pre:" EQUIV
jr_mut KRV12 $'                if re.fullmatch(r\'(?:[A-Za-z_][A-Za-z0-9_]*\\.)*killpg\', sval):' $'                if re.fullmatch(r\'killpg\', sval):' "kr12:0"
jr_mut KR12B $'        if cat and re.fullmatch(r\'(?:[A-Za-z_][A-Za-z0-9_]*\\.)*killpg\', txt.strip()):' $'        if cat and re.fullmatch(r\'killpg\', txt.strip()):' "kr12b:0 kr12c:0"
read -r -d '' KR12D_OLD <<'KEOF' || true
STRKILL = re.compile(r'''(["'])(?:[A-Za-z_][A-Za-z0-9_]*\.)*killpg\1''')
KEOF
read -r -d '' KR12D_NEW <<'KEOF' || true
STRKILL = re.compile(r'''(["'])killpg\1''')
KEOF
jr_mut KR12D "${KR12D_OLD%$'\n'}" "${KR12D_NEW%$'\n'}" "kr12d:0"
jr_mut KR14 "'.'.join(unicodedata.normalize('NFKC', x.string) for x in ts[0::2])" "'.'.join(x.string for x in ts[0::2])" "kr14:1"

# ===================================================================
# 8.13 ROUND 7 (vehicle gates-main-structural, review r5 R5-04): the prefix-case, whitespace and quoting members of the
# string pipeline, one case per member (fixtures/killpg_round7_cases.py), and the three reviewer mutants that survived
# round 5 (MK1 prefix case, MK2 blank class, MK6 item quoting) plus R-KR5F (the backslash escape), each killed here.
# ===================================================================
R7GEN="${SCRIPT_DIR}/fixtures/killpg_round7_cases.py"
R7=""
if [ -f "$R7GEN" ] && command -v python3 >/dev/null 2>&1; then
    R7="$TMP/round7"; mkdir -p "$R7"
    python3 -I "$R7GEN" "$R7"
    r7_n=0; r7_bad=0
    while IFS=$'\t' read -r cid crc creq || [ -n "$cid" ]; do
        [ -n "$cid" ] || continue
        r7_n=$(( r7_n + 1 ))
        crc_got="$(verdict "$GATE" "$R7/$cid")"
        if [ "$crc_got" != "$crc" ]; then
            echo "❌ META FAIL: round-7 case ${cid} — expected rc=${crc}, got rc=${crc_got}"
            r7_bad=$(( r7_bad + 1 ))
        fi
    done < "$R7/MANIFEST.tsv"
    if [ "$r7_bad" -eq 0 ]; then
        echo "✅ META OK:   round-7 cases — ${r7_n} cases hold (control needle c00 included)"
    else
        echo "❌ META FAIL: round-7 cases — ${r7_bad} assertion(s) failed of ${r7_n} cases"; rc=1
    fi
else
    echo "❌ META FAIL: round-7 case generator or python3 missing (${R7GEN})"; rc=1
fi
r7_mut() { # $1=name  $2=old text  $3=new text  $4=case ids that must change to the other verdict (wrong rc = 1-want)
    local name="$1" old="$2" new="$3" ids="$4" mg id got want bad=0 n=0
    mg="$TMP/mut_r7_${name}.sh"
    if ! OLD="$old" NEW="$new" SRC="$GATE" DST="$mg" python3 -I -c '
import os
s = open(os.environ["SRC"]).read()
o = os.environ["OLD"]
if s.count(o) != 1:
    raise SystemExit(3)
open(os.environ["DST"], "w").write(s.replace(o, os.environ["NEW"], 1))'; then
        echo "❌ META FAIL: round-7 mutation ${name} — target text not found exactly once in the gate (stale mutation)"
        rc=1; return
    fi
    for id in $ids; do
        n=$(( n + 1 ))
        want="$(awk -F'\t' -v i="$id" '$1==i{print $2}' "$R7/MANIFEST.tsv")"
        got="$(verdict "$mg" "$R7/$id")"
        if [ "$got" != "$((1 - want))" ]; then
            echo "❌ META FAIL: round-7 mutation ${name} — case ${id} did not change to the other verdict (got ${got}, want verdict ${want}; E<n> is an error exit, not a kill)"
            bad=$(( bad + 1 ))
        fi
    done
    if [ "$bad" -eq 0 ]; then echo "✅ META OK:   round-7 mutation ${name} — killed by all ${n} named cases"; else rc=1; fi
}
if [ -d "$R7" ]; then
    r7_mut MK1 $'    if \'r\' in pre.lower():\n        return mid' $'    if \'r\' in pre:\n        return mid' "u12 u13 u15 u17"
    r7_mut MK2 "if glued or not re.search(r'\\s', cur[k]):" "if glued or not re.search(r' ', cur[k]):" "w10 w30"
    read -r -d '' MK6_OLD <<'KEOF' || true
return '"' + cur[k].replace('\\', '\\\\').replace('"', '\\"') + '"'
KEOF
    read -r -d '' MK6_NEW <<'KEOF' || true
return "'" + cur[k] + "'"
KEOF
    read -r -d '' KR5F_NEW <<'KEOF' || true
return '"' + cur[k].replace('"', '\\"') + '"'
KEOF
    r7_mut MK6 "${MK6_OLD%$'\n'}" "${MK6_NEW%$'\n'}" "q10"
    r7_mut KR5F "${MK6_OLD%$'\n'}" "${KR5F_NEW%$'\n'}" "q21"
fi

# scan-SCOPE test (third-party prune, hostile-manifest and prefix-collision cases + their paired mutations)
# Round 7 (review r6 N14): the self-test's output is KEPT in the suite log, not discarded, so a failure names its check.
SST_OUT="$TMP/scope_selftest.out"
if bash "$(dirname "${BASH_SOURCE[0]}")/cm_killpg_pgid_guard_scope_selftest.sh" >"$SST_OUT" 2>&1; then
    echo "✅ META OK:   scope test (cm_killpg_pgid_guard_scope_selftest.sh) passes"
else
    echo "❌ META FAIL: scope test (cm_killpg_pgid_guard_scope_selftest.sh) failed; its failing lines:"
    grep -E '^(FAIL|BAD|not ok)|❌' "$SST_OUT" | head -20 | sed 's/^/    | /'; rc=1
fi
echo "======================================================================"
if [ "$rc" -eq 0 ]; then
    echo "✅ META PASS — CM-KILLPG-PGID-GUARD FAILs-on-mutation AND PASSes-on-clean for every fixture (§1.1 proof holds)"
else
    echo "❌ META FAIL — CM-KILLPG-PGID-GUARD is a bluff gate (see findings above)"
fi
exit "$rc"
