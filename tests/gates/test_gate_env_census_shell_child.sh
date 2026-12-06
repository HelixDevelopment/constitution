#!/usr/bin/env bash
# tests/gates/test_gate_env_census_shell_child.sh -- CON-035: a `...sh -c '...'` child program expands $NAME inside text
# the OUTER shell sees as literal, so its reads are ambient reads of the file. Before the fix the census reported NOTHING
# for every shape below (measured 2026-12-06 on the unmodified instrument: four shapes, zero rows) even though its own
# docstring listed `bash -c '...$X'` among the covered forms.
#
# Golden-TRUE (a read that MUST be reported) and golden-FALSE-with-carrier (a name that merely APPEARS in text that never
# runs as a child program, which MUST stay quiet) per §11.4.201(1). The paired §1.1 mutation is IN this test: the same
# TRUE case is re-run against a copy of the census with the shell-child scan disabled, and must go QUIET there.
#
# Purpose   : pin CON-035 (line continuation after a wrapper builtin, quote-spliced command word, string-literal carrier).
# Usage     : bash tests/gates/test_gate_env_census_shell_child.sh   (exit 0 = every case PASS, 1 = FAIL, 2 = setup error)
# Deps      : python3, mktemp, sed.
# Cross-refs: scripts/gates/lib/gate_env_census.py (RE_SH_CHILD, split_code shc, census), CON-035, §11.4.201, §1.1.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
src="$(cd "$here/../.." && pwd)"
CENSUS="$src/scripts/gates/lib/gate_env_census.py"
[ -r "$CENSUS" ] || { echo "SETUP: cannot read $CENSUS" >&2; exit 2; }
sb="$(mktemp -d)"; [ -n "$sb" ] || exit 2
trap 'rm -rf -- "${sb:?}"' EXIT
pass=0; fail=0
chk() { if [ "$1" = 0 ]; then pass=$((pass + 1)); echo "PASS $2"; else fail=$((fail + 1)); echo "FAIL $2"; fi; }

# run <census-copy> <case-name> <body...> -> rows on stdout
rows() { # census fixture -> "<file>\t<var>\t<kind>\t<line> ..."
    python3 "$1" "$2" 2>/dev/null
}
fixture() { # name -> path, body on stdin
    local p="$sb/$1.sh"; cat >"$p"; printf '%s\n' "$p"
}
seen() { # output var -> 0 when reported (any kind)
    printf '%s\n' "$1" | awk -F'\t' -v v="$2" '$2 == v { f = 1 } END { exit(f ? 0 : 1) }'
}
case_fire() { # name var body-stdin
    local p; p="$(fixture "$1")"
    local out; out="$(rows "$CENSUS" "$p")"
    seen "$out" "$2"; chk $? "$1: \$$2 reported as an ambient read of the file"
}
case_quiet() { # name var body-stdin  (var MUST NOT be reported)
    local p; p="$(fixture "$1")"
    local out; out="$(rows "$CENSUS" "$p")"
    seen "$out" "$2"; local r=$?
    [ "$r" = 1 ]; chk $? "$1: \$$2 stays quiet (golden-FALSE carrier)"
}

# 1. the plain shape the docstring already claimed
case_fire plain-child AMBIENT_PLAIN <<'X'
#!/usr/bin/env bash
bash -c 'echo "$AMBIENT_PLAIN"'
X
# 2. line continuation AFTER a wrapper builtin (the `logical` line joins the two physical lines)
case_fire builtin-continuation AMBIENT_AFTER_BUILTIN <<'X'
#!/usr/bin/env bash
builtin \
  bash -c 'echo "$AMBIENT_AFTER_BUILTIN"'
X
# 3. a quote-spliced command word: the outer shell sees `bash`, a literal matcher sees `ba""sh`
case_fire spliced-word AMBIENT_SPLICED <<'X'
#!/usr/bin/env bash
ba""sh -c 'echo "$AMBIENT_SPLICED"'
X
# 4. command position after `;`, and a POSIX `sh -c`
case_fire after-semicolon AMBIENT_SEMI <<'X'
#!/usr/bin/env bash
true; sh -c 'echo "$AMBIENT_SEMI"'
X
# 5. a leading env-prefix + sudo wrapper (wrapper run of RE_SH_CHILD)
case_fire env-prefix AMBIENT_ENVPFX <<'X'
#!/usr/bin/env bash
FOO=1 bash -c 'echo "$AMBIENT_ENVPFX"'
X
# 5b. CON-036 cast 2 (2026-12-06): a DOUBLE-quoted `sh -c` program. The outer shell does not expand `\$NAME`, the CHILD
# does, so it is an ambient read of this file's environment. MEASURED RED on HEAD (16dc0e2): quiet.
case_fire dq-child-escaped AMBIENT_DQ_CHILD <<'X'
#!/usr/bin/env bash
bash -c "echo \$AMBIENT_DQ_CHILD"
X

# --- golden-FALSE-with-carrier cases: the name appears, but nothing runs it as a child program ---
# 6. a string literal that merely MENTIONS `bash -c` (the `'` inside the double quotes opens no region)
case_quiet literal-mention AMBIENT_IN_STRING <<'X'
#!/usr/bin/env bash
echo "docs: bash -c 'echo \$AMBIENT_IN_STRING'"
X
# 7. a child program that assigns the name for itself before reading it
case_quiet child-local AMBIENT_LOCAL <<'X'
#!/usr/bin/env bash
bash -c 'AMBIENT_LOCAL=1; echo "$AMBIENT_LOCAL"'
X
# 8. no read at all
case_quiet no-read AMBIENT_NONE <<'X'
#!/usr/bin/env bash
bash -c 'echo ok'
X
# 9. a quoted heredoc body is not a `sh -c` program string
case_quiet heredoc AMBIENT_HEREDOC <<'X'
#!/usr/bin/env bash
cat <<'EOF'
bash -c 'echo $AMBIENT_HEREDOC'
EOF
X
# 10. golden-FALSE carrier for the double-quoted child program: the child's OWN single quotes suppress the expansion, so
# `bash -c "jq -n '\$ENV'"` hands jq the literal `$ENV` (a jq object, not a shell read). The census reports the jq dump
# instead (test_gate_env_census_jq_regions.sh P12); it must NOT also report a phantom `ENV` ambient read.
case_quiet dq-child-sq-suppresses ENV <<'X'
#!/usr/bin/env bash
bash -c "jq -n '\$ENV'"
X

# --- paired §1.1 mutation: disable the shell-child scan and the golden-TRUE cases must go QUIET ---
MUT="$sb/mutated_census.py"
sed 's/^    for ln, progs in enumerate(shregions, 1):/    for ln, progs in enumerate([], 1):  # MUT/' "$CENSUS" >"$MUT" || exit 2
grep -q '# MUT' "$MUT" || { echo "SETUP: the mutation did not apply (the scan's loop line moved)" >&2; exit 2; }
p="$(fixture mut-plain <<'X'
#!/usr/bin/env bash
bash -c 'echo "$AMBIENT_MUT"'
X
)"
out="$(rows "$MUT" "$p")"
seen "$out" AMBIENT_MUT; r=$?
[ "$r" = 1 ]; chk $? "MUTATION (shell-child scan disabled): \$AMBIENT_MUT goes quiet -> the case above is load-bearing"
# ...and the mutation leaves the golden-FALSE cases quiet, so the mutation is not simply crashing the instrument
p2="$(fixture mut-ctl <<'X'
#!/usr/bin/env bash
echo "$AMBIENT_CONTROL"
X
)"
out="$(rows "$MUT" "$p2")"
seen "$out" AMBIENT_CONTROL; chk $? "MUTATION control: a plain script-level read is still reported (instrument alive)"

echo "== $pass passed, $fail failed =="
[ "$fail" = 0 ]
