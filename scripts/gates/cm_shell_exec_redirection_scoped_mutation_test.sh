#!/usr/bin/env bash
# cm_shell_exec_redirection_scoped_mutation_test.sh — §1.1 paired mutation test
# for CM-SHELL-EXEC-REDIRECTION-SCOPED.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §1.1: the mutation must change the CONDITION the gate asserts and the gate
# must then FAIL. The condition here is the SHAPE OF SHELL CODE, so every case
# builds a scratch tree of real shell files and runs the gate over it with
# `--root`. Nothing writes a ledger, registry or baseline: what moves is the
# code the assertion is about.
#
# ── Cases ───────────────────────────────────────────────────────────────────
#   G1 lawful forms only — brace-scoped, exec-with-command, stdout-only  => 0
#   G2 bare stderr discard — `exec 9>>"$f" 2>/dev/null`                  => 1
#   G3 pure stderr discard — `exec 2>/dev/null`                          => 1
#   G4 brace-scoped control — the SAME fd open, correctly scoped        => 0
#   G5 exec-with-command control — redirections belong to the new proc  => 0
#   G6 empty tree — no shell file at all (BLIND, never a vacuous PASS)  => 2
#   G7 carrier files — the form only in the gate's own 2 files       => 0
#   G8 sibling copy — the same text at another path                 => 1
#   G9 vendored carrier — own 2 files under constitution/scripts/gates => 0
#   G10 basename only — the same file name outside scripts/gates/     => 1
#   G11 parent dir only — same text at other/gates/<file> and at xscripts/gates/<file> => 1
#       (each is scanned: the carrier tail needs a whole `scripts` path segment; review r3 N7)
#   G12 carrier-path class (review r4) — the pattern at other/gates/<file>, xscripts/gates/<file>,
#       scripts/gates/x<file>, z/scripts/tools/<file>, constitution/xscripts/gates/<file> and
#       constitution/scripts/gates/x<file>, for BOTH
#       carrier file names (the gate and its mutation test) => 1. Each shape breaks one part of the tail
#       */scripts/gates/<file>: the `scripts` segment, its leading `/`, the whole file name, the `gates`
#       segment; kills CTR1 (`*/gates/<test>`) and the own mutants CTM1-CTM6 of the round (CTM4 also by G11b)
#   L1 LIVE — the real repository                                    => 0
#   M1 gate mutant — detector's stderr check deleted; G2 must stop failing
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_shell_exec_redirection_scoped_mutation_test.sh [--quiet]
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   Scratch trees under `mktemp -d`; the repository is only READ. bash, mktemp,
#   sed. Parses clean under `bash -n`.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §1.1, §11.4.67(6), §11.4.201(1), §11.4.201(6), §11.4.18 (guide:
#   docs/scripts/cm_shell_exec_redirection_scoped_mutation_test.md).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 every case behaved as required · 1 at least one did not.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
GATE_SRC="$HERE/cm_shell_exec_redirection_scoped.sh"
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1
[ -f "$GATE_SRC" ] || { echo "mutation test: gate missing at $GATE_SRC" >&2; exit 1; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_execscope_mut.XXXXXX")" || exit 1
trap 'rm -rf -- "${WORK:?}"' EXIT

PASSN=0
FAILN=0
ok()  { PASSN=$((PASSN + 1)); [ "$QUIET" -eq 1 ] || echo "  ✅ $1"; }
bad() { FAILN=$((FAILN + 1)); echo "  ❌ $1"; }

make_tree() { # <name> -> prints the root
    local d="$WORK/$1"
    mkdir -p "$d"
    printf '%s' "$d"
}

run_gate() { # <root> [gate-path]
    local root="$1" gate="${2:-$GATE_SRC}"
    local rc=0
    "$gate" --root "$root" --quiet >"$WORK/out.txt" 2>&1 || rc=$?
    echo "$rc"
}

# ── G1 lawful forms only ───────────────────────────────────────────────────
R="$(make_tree g1)"
cat > "$R/lib_lawful.sh" <<'SH'
#!/usr/bin/env bash
lock() {
    { exec 9>>"$1"; } 2>/dev/null
}
run() {
    exec "$@" 2>/dev/null
}
out() {
    exec 3>"$1"
}
SH
rc="$(run_gate "$R")"
[ "$rc" = 0 ] && ok "G1 golden-good: brace-scoped, exec-with-command and stdout-only forms => exit 0" \
    || bad "G1 golden-good: lawful forms exited ${rc}, expected 0 — false-positive refusal (§11.4.201(1))"

# ── G2 the condition: a bare stderr discard ────────────────────────────────
R="$(make_tree g2)"
cat > "$R/lib_bad.sh" <<'SH'
#!/usr/bin/env bash
lock() {
    exec 9>>"$1" 2>/dev/null
}
SH
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G2 mutation: \`exec 9>>file 2>/dev/null\` => exit 1" \
    || bad "G2 mutation: a bare stderr discard exited ${rc}, expected 1 — the gate is decoration"
grep -q "lib_bad.sh" "$WORK/out.txt" && ok "G2 names the offending file (lib_bad.sh)" || bad "G2 did not name lib_bad.sh"

# ── G3 pure stderr discard without an fd open ──────────────────────────────
R="$(make_tree g3)"
cat > "$R/quiet.sh" <<'SH'
#!/usr/bin/env bash
exec 2>/dev/null
echo never seen
SH
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G3 mutation: a command-less \`exec 2>/dev/null\` => exit 1" \
    || bad "G3 mutation: a pure stderr discard exited ${rc}, expected 1"

# ── G4 the brace-scoped form of the SAME fd open is lawful ─────────────────
R="$(make_tree g4)"
cat > "$R/lib_scoped.sh" <<'SH'
#!/usr/bin/env bash
lock() {
    { exec 9>>"$1"; } 2>/dev/null
}
SH
rc="$(run_gate "$R")"
[ "$rc" = 0 ] && ok "G4 control: the brace-scoped form of the same fd open => exit 0 (the fix is accepted, not just the defect detected)" \
    || bad "G4 control: the brace-scoped fix exited ${rc}, expected 0"

# ── G5 exec WITH a command is out of the class ─────────────────────────────
R="$(make_tree g5)"
cat > "$R/handoff.sh" <<'SH'
#!/usr/bin/env bash
exec "$BIN" "$@" 2>/dev/null
SH
rc="$(run_gate "$R")"
[ "$rc" = 0 ] && ok "G5 control: \`exec <command> 2>/dev/null\` => exit 0 (the redirection belongs to the new process)" \
    || bad "G5 control: exec-with-command exited ${rc}, expected 0"

# ── G6 empty tree is BLIND, never a vacuous PASS ───────────────────────────
R="$(make_tree g6)"
rc="$(run_gate "$R")"
[ "$rc" = 2 ] && ok "G6 empty tree: exit 2 (BLIND), never 0" \
    || bad "G6 empty tree: expected exit 2, got ${rc}"

# ── G7 the gate's own carrier files are set aside (golden-FALSE) ─────────────
R="$(make_tree g7)"; mkdir -p "$R/scripts/gates"
for f in cm_shell_exec_redirection_scoped.sh cm_shell_exec_redirection_scoped_mutation_test.sh; do
    printf '#!/usr/bin/env bash\nlock() {\n    exec 9>>"$1" 2>/dev/null\n}\n' >"$R/scripts/gates/$f"
done
printf '#!/usr/bin/env bash\nrun() { exec "$@" 2>/dev/null; }\n' >"$R/scripts/gates/other.sh"
rc="$(run_gate "$R")"
[ "$rc" = 0 ] && ok "G7 golden-FALSE: the form only in the gate's own two carrier files => exit 0" \
    || bad "G7 golden-FALSE: the gate's own carrier files exited ${rc}, expected 0 — self-match false refusal (§11.4.201(7)(a))"

# ── G8 the carrier exclusion is exact, not a directory or prefix ─────────────
R="$(make_tree g8)"; mkdir -p "$R/scripts/gates"
printf '#!/usr/bin/env bash\nlock() {\n    exec 9>>"$1" 2>/dev/null\n}\n' >"$R/scripts/gates/cm_shell_exec_redirection_scoped_copy.sh"
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G8 mutation: the same text at a sibling path => exit 1 (exclusion is exact)" \
    || bad "G8 mutation: a sibling copy of the form exited ${rc}, expected 1 — the carrier exclusion is too broad"

# ── G9 the carrier match also holds when the constitution is vendored ─────────
# A consumer scans its own root, where these two files sit under
# constitution/scripts/gates/ (review r2 of vehicle/gates-main F7).
R="$(make_tree g9)"; mkdir -p "$R/constitution/scripts/gates"
for f in cm_shell_exec_redirection_scoped.sh cm_shell_exec_redirection_scoped_mutation_test.sh; do
    printf '#!/usr/bin/env bash\nlock() {\n    exec 9>>"$1" 2>/dev/null\n}\n' >"$R/constitution/scripts/gates/$f"
done
printf '#!/usr/bin/env bash\necho ok\n' >"$R/other.sh"
rc="$(run_gate "$R")"
[ "$rc" = 0 ] && ok "G9 golden-FALSE: the form only in the gate's own two files under constitution/scripts/gates => exit 0" \
    || bad "G9 golden-FALSE: the vendored carrier files exited ${rc}, expected 0 — the carrier match is tied to one root layout"

# ── G10 a file that only shares the carrier's file name is still scanned ────
R="$(make_tree g10)"; mkdir -p "$R/tools"
printf '#!/usr/bin/env bash\nlock() {\n    exec 9>>"$1" 2>/dev/null\n}\n' >"$R/tools/cm_shell_exec_redirection_scoped.sh"
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G10 mutation: the same file name outside scripts/gates/ => exit 1 (the match is the path, not the name)" \
    || bad "G10 mutation: a same-named file outside scripts/gates exited ${rc}, expected 1 — the carrier match is too broad"

# ── G11 a carrier file name under a directory that is not a whole `scripts` segment is still scanned ──
# Review r3 of vehicle/gates-main (N7): the tail is */scripts/gates/<file>. Dropping the `scripts/` segment
# (CT1: */gates/<file>) or its leading `/` (CT2: *scripts/gates/<file>) would set these two copies aside.
R="$(make_tree g11a)"; mkdir -p "$R/other/gates"
printf '#!/usr/bin/env bash\nlock() {\n    exec 9>>"$1" 2>/dev/null\n}\n' >"$R/other/gates/cm_shell_exec_redirection_scoped.sh"
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G11a mutation: the same text at other/gates/cm_shell_exec_redirection_scoped.sh => exit 1 (a whole scripts/ segment is required)" \
    || bad "G11a mutation: other/gates/cm_shell_exec_redirection_scoped.sh exited ${rc}, expected 1 — the carrier tail matches any */gates/ directory"
R="$(make_tree g11b)"; mkdir -p "$R/xscripts/gates"
printf '#!/usr/bin/env bash\nlock() {\n    exec 9>>"$1" 2>/dev/null\n}\n' >"$R/xscripts/gates/cm_shell_exec_redirection_scoped.sh"
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G11b mutation: the same text at xscripts/gates/cm_shell_exec_redirection_scoped.sh => exit 1 (the scripts segment starts at a /)" \
    || bad "G11b mutation: xscripts/gates/cm_shell_exec_redirection_scoped.sh exited ${rc}, expected 1 — the carrier tail has no leading path boundary"

# ── G12 the carrier-path class: every alternative of is_carrier needs the WHOLE tail scripts/gates/<file> ──
# Review r4 of vehicle/gates-main: r3 pinned the tail for the gate's own file name only (G11), so a mutant
# that widened the mutation-test alternative alone (CTR1: */gates/<test>) survived. Each shape below is scanned.
for f in cm_shell_exec_redirection_scoped.sh cm_shell_exec_redirection_scoped_mutation_test.sh; do
    for p in "other/gates/$f" "xscripts/gates/$f" "scripts/gates/x$f" "z/scripts/tools/$f" "constitution/xscripts/gates/$f" "constitution/scripts/gates/x$f" "scripts/gates/$f.bash" "constitution/scripts/gates/$f.bash" "scripts/gates/$f.sh"; do  # review r5 F5: the END of the tail is pinned too (CRM4: a trailing * on the glob)
        k="$(printf '%s' "$p" | tr '/.' '__')"
        R="$(make_tree "g12_$k")"; mkdir -p "$R/$(dirname "$p")"
        printf '#!/usr/bin/env bash\nlock() {\n    exec 9>>"$1" 2>/dev/null\n}\n' >"$R/$p"
        rc="$(run_gate "$R")"
        [ "$rc" = 1 ] && ok "G12 mutation: the pattern at $p => exit 1 (only the whole tail scripts/gates/$f is a carrier)" \
            || bad "G12 mutation: $p exited ${rc}, expected 1 — the carrier path glob for $f is too broad"
    done
done

# ── L1 LIVE ────────────────────────────────────────────────────────────────
rc=0
"$GATE_SRC" --root "$REPO" --quiet >"$WORK/live.txt" 2>&1 || rc=$?
[ "$rc" = 0 ] && ok "L1 live: the real repository PASSes (no false-positive refusal on a correct tree)" \
    || bad "L1 live: the real repository exited ${rc}, expected 0"

# ── M1 gate mutant must be KILLED ──────────────────────────────────────────
MUT="$WORK/mutant.sh"
sed 's|^    if any(stderr_discarded(t) for t in toks):|    if False:|' "$GATE_SRC" > "$MUT"
chmod +x "$MUT"
R="$(make_tree m1)"
cat > "$R/lib_bad.sh" <<'SH'
#!/usr/bin/env bash
lock() {
    exec 9>>"$1" 2>/dev/null
}
SH
rc="$(run_gate "$R" "$MUT")"
if [ "$rc" = 2 ]; then
    ok "M1 gate mutant killed: deleting the stderr check trips the gate's own C0 control needle (exit 2 BLIND), so a broken instrument cannot report compliance"
elif [ "$rc" = 0 ]; then
    ok "M1 gate mutant killed: deleting the stderr check makes the planted violation pass (exit 0), so case G2 detects it"
else
    bad "M1 gate mutant: expected exit 2 (BLIND) or 0 (detected by G2), got ${rc}"
fi

echo "----------------------------------------------------------------------"
echo "SUMMARY $([ "$FAILN" -eq 0 ] && echo PASS || echo FAIL) pass=${PASSN} fail=${FAILN}"
[ "$FAILN" -eq 0 ] || exit 1
exit 0
