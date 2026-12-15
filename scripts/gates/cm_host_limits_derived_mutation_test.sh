#!/usr/bin/env bash
# cm_host_limits_derived_mutation_test.sh — paired §1.1 test for CM-HOST-LIMITS-DERIVED.
# Builds fixture git repositories in a mktemp sandbox and runs the gate (a COPY of gate + scanner) against them.
# Every fixture carries the corpus control needle line (scripts/control.sh) unless the case removes it.
#   G1  golden-FALSE  derived / override / annotated / comment-carrier lines, empty baseline        -> PASS (0)
#   G2  golden-TRUE   a new `timeout 30 ...` literal                                                -> FAIL (1), named
#   G3  baselined     the same literal listed once in the multiset baseline                         -> PASS (0)
#   G4  no reason     `sleep 5 # host-limit: constant` (annotation without a reason)                 -> FAIL (1)
#   G5  BLIND         empty corpus -> 2; missing baseline -> 2
#   G6  F6 bypass     trailing `# nproc` token                                                       -> FAIL (1)
#   G7  F6 bypass     unrelated `${_z:-}` on the line                                                -> FAIL (1)
#   G8  F6 bypass     annotation inside a string                                                     -> FAIL (1)
#   G9  F6 bypass     one-word annotation reason                                                     -> FAIL (1)
#   G10 F9 bypass     `*) timeout 30 x ;;` case arm                                                  -> FAIL (1)
#   G11 F7 copies     3 identical copies, baseline allows 1                                          -> FAIL (1)
#   G12 F7 stale      baseline row whose literal is gone                                             -> FAIL (1)
#   G13 F7 growth     baseline grew vs --base-ref (new literal + new row)                            -> FAIL (1)
#   G14 RM7           same path, a DIFFERENT literal than the baselined one                          -> FAIL (1)
#   G15 F8 control    corpus control needle absent                                                   -> BLIND (2)
#   G16 F8 unreadable a walked file cannot be read                                                   -> BLIND (2)
#   G17 F10           baseline not UTF-8                                                             -> BLIND (2)
#   G18 F10 usage     unknown option                                                                 -> 64
#   G19 r2 F-C        a literal followed by `; nproc >/dev/null` (token in ANOTHER statement)       -> FAIL (1)
#   G20 r2 F-C        `n=$(nproc); JOBS=$((n / 2))` (derived variable used by the literal's statement) -> PASS (0)
#   G21 r3 R3-C       a literal followed by `& nproc >/dev/null` (token after a background `&`)        -> FAIL (1)
#   G22 r3 R3-C       `x=$(nproc); <literal> -x` (derived name only inside an option word)            -> FAIL (1)
#   G23 r3 R3-C       `<literal> "nproc is the tool"` (token only in plain string text)               -> FAIL (1)
#   G24 r3 R3-C       `<literal> | grep nproc` (token after a pipe)                                    -> FAIL (1)
#   G25 r3 R3-C       `JOBS=$( { nproc || echo 4; } )` (the match starts in the enclosing statement)  -> PASS (0)
#   G26 r4 RV-S1      `<literal> 'nproc is not called here'` (token only in single-quoted text)        -> FAIL (1)
#   G27 r4 RV-S2      `JOBS=$((n / 2)); n=$(nproc)` (variable assigned in a LATER statement)           -> FAIL (1)
#   G28 r4 F-B        `( n=$(nproc); <literal> )` (statement list inside a ( ) group)                  -> FAIL (1)
#   G29 r4 F-B        a derived mem-fraction hit and a literal on ONE line (every match is reported)   -> FAIL (1)
#   G30 r4 F-B        the closing line of a multi-line "string" followed by a literal                  -> FAIL (1)
#   G31 r4 F-B        a heredoc body with an apostrophe, then `<literal> $(nproc)` (no quote carried)  -> PASS (0)
#   G32 r4 F-B        `n=$(nproc); ( JOBS=$((n / 2)) )` (a variable of the enclosing list derives)     -> PASS (0)
#   G33 r6 G-2        DEFAULT mode (no flag): `main` + a checked-out branch that grew the baseline     -> FAIL (1)
#   G34 r6 G-2        the same tree with --no-base-ref (so the FAIL above is the growth check)          -> PASS (0)
#   G35 r6 closed     default mode in a repository without a `main` ref                              -> BLIND (2), named
#   G36 r6 F5         --root / --baseline / --base-ref without a value, and `--root ''`               -> 64 each, never a hang
#   G37 r6 G-3        G33 with the caller's GIT_DIR pointing at the main-less repository             -> FAIL (1)
#   G38 r6 G-3        the scanner itself, run with GIT_DIR / GIT_INDEX_FILE of another repository     -> PASS (0)
#   G39 r6 SM1        `<literal> | nproc >/dev/null` (a pipe partner at its own command word)          -> FAIL (1)
#   G40 r6 R3-C       `<literal> "a; nproc"` (a command shape only inside double-quoted text)       -> FAIL (1)
#   META r6           eleven injected scanner copies, each with ONE wrong needle in one self-test table (positive,
#                     python, multi, multi-line, negative, comment, file, a derived needle that is literal, a needle
#                     another alternative also derives, an alternative without needles, a needle naming an unknown
#                     alternative) -> BLIND (2) AND the gate output names that needle's own failure (`2+`); a copy
#                     that is BLIND for another reason does not count (review r6: the r5-shaped redundant needle was
#                     BLIND only because it matched no parallelism hit, so it proved nothing about the proof it named)
#   STUBS r6 G-1/G-6  stub scanners: only exit 0 + ONE `VERDICT: PASS` and exit 1 + ONE `VERDICT: FAIL` are believed;
#                     exit 64, a contradicting or a doubled verdict, a crash are BLIND (2); a probe scanner sees no
#                     caller GIT_* variable (G-3)
# Then each mutation of the SCANNER copy (sed and exact-text mutants) MUST turn at least one case or META result wrong,
# and each mutation of the GATE copy MUST turn at least one case or STUBS result wrong (killed).
# Usage: bash scripts/gates/cm_host_limits_derived_mutation_test.sh     Exit: 0 all pass and all killed, 1 otherwise.
set -u
# hermetic: no caller GIT_* variable reaches the fixtures' git calls or the gate runs (review r6 G-3); the cases that
# test the gate's own cleanup export theirs explicitly
while IFS= read -r _v; do case "$_v" in GIT_*) unset "$_v" ;; esac; done < <(compgen -e); unset _v
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
src="$(cd "$here/../.." && pwd)"
sb="$(mktemp -d)"; [ -n "$sb" ] && [ -d "$sb" ] || { echo "no sandbox"; exit 1; }
trap 'chmod -R u+rwX "${sb:?}" 2>/dev/null; rm -rf "${sb:?}"' EXIT
ctl='# host-limit-control-needle: timeout 7 (corpus walk control)'   # host-limit: test-fixture control needle text of the fixture corpora
gc() { local d="$1"; shift; git -C "$d" -c user.email=t@t -c user.name=t "$@"; }
mkfix() { # mkfix <dir> <file-content> [no-control]
  mkdir -p "$1/scripts"; printf '%s\n' "$2" > "$1/scripts/a.sh"
  [ "${3:-}" = no-control ] || printf '%s\n' "$ctl" > "$1/scripts/control.sh"
  git -C "$1" init -q -b fixture && gc "$1" add -A && gc "$1" commit -qm f   # no `main`: --no-base-ref is load-bearing
}
clean='#!/bin/sh
J=$(( $(nproc) / 2 ))
T="${X_TIMEOUT:-30}"
# a comment that mentions time''out 30 is a carrier, not a literal
sleep 5  # host-limit: constant poll interval of the external protocol'  # host-limit: test-fixture gate fixture text (string content, r5 carry)
tl="time""out 30 curl -s http://example.invalid"   # assembled so this SOURCE line is not itself a literal
t2="time""out 45 curl -s http://example.invalid"
mkfix "$sb/f1" "$clean"
mkfix "$sb/f2" "$clean
$tl"
mkfix "$sb/f4" "$clean
sleep 5  # host-limit: constant"   # host-limit: test-fixture gate fixture text (annotation without a reason)
mkdir -p "$sb/f5"; git -C "$sb/f5" init -q
mkfix "$sb/f6" "$clean
$tl  # nproc"
mkfix "$sb/f7" "$clean
$tl \"\${_z:-}\""
mkfix "$sb/f8" "$clean
echo \"# host-limit: constant two words\"; $tl"
mkfix "$sb/f9" "$clean
$tl  # host-limit: constant x"
mkfix "$sb/f10" "$clean
case x in
  *) $tl ;;
esac"
mkfix "$sb/f11" "$clean
$tl
$tl
$tl"
mkfix "$sb/f14" "$clean
$t2"
mkfix "$sb/f17" "$clean
$tl; nproc >/dev/null"
fx18='n=$(nproc); JOBS=$((n / 2))'   # host-limit: test-fixture G20 fixture text
fx23='JOBS=$( { nproc || echo 4; } )'   # host-limit: test-fixture G25 fixture text
fx26="$tl 'nproc is not called here'"
fx27='JOBS=$((n / 2)); n=$(nproc)'   # host-limit: test-fixture G27 fixture text
fx28="( n=\$(nproc); $tl )"
fx29="MEM_PCT=\$(( total_kb * 6""0 / 100 )); $tl"
fx30="x=\"first part
nproc\"; $tl"
fx31="cat <<EOF
it's text
EOF
$tl \$(nproc)"
fx32='n=$(nproc); ( JOBS=$((n / 2)) )'   # host-limit: test-fixture G32 fixture text
mkfix "$sb/f18" "$clean
$fx18"
mkfix "$sb/f19" "$clean
$tl & nproc >/dev/null"
mkfix "$sb/f20" "$clean
x=\$(nproc); $tl -x"
mkfix "$sb/f21" "$clean
$tl \"nproc is the tool\""
mkfix "$sb/f22" "$clean
$tl | grep nproc"
mkfix "$sb/f23" "$clean
$fx23"
mkfix "$sb/f26" "$clean
$fx26"
mkfix "$sb/f27" "$clean
$fx27"
mkfix "$sb/f28" "$clean
$fx28"
mkfix "$sb/f29" "$clean
$fx29"
mkfix "$sb/f30" "$clean
$fx30"
mkfix "$sb/f31" "$clean
$fx31"
mkfix "$sb/f32" "$clean
$fx32"
# G39 / G40 (review r6): since r6 a derivation counts only at a command word, so G24 (`| grep nproc`) and G23
# (`"nproc is the tool"`) no longer tell a split statement or blanked string text apart; these two do
mkfix "$sb/f39" "$clean
$tl | nproc >/dev/null"
mkfix "$sb/f40" "$clean
$tl \"a; nproc\""
mkfix "$sb/f15" "$clean" no-control
mkfix "$sb/f16" "$clean"; printf 'x\n' > "$sb/f16/scripts/z.sh"; gc "$sb/f16" add -A; gc "$sb/f16" commit -qm z; chmod 000 "$sb/f16/scripts/z.sh"
# G13: the base commit has an empty baseline; HEAD adds a literal AND a matching baseline row
mkfix "$sb/f13" "$clean"; mkdir -p "$sb/f13/config/host_limits"; : > "$sb/f13/config/host_limits/baseline.tsv"
gc "$sb/f13" add -A; gc "$sb/f13" commit -qm base; base13="$(git -C "$sb/f13" rev-parse HEAD)"
printf '%s\n' "$clean" "$tl" > "$sb/f13/scripts/a.sh"
printf 'scripts/a.sh\ttimeout\t%s\t1\n' "$tl" > "$sb/f13/config/host_limits/baseline.tsv"
gc "$sb/f13" add -A; gc "$sb/f13" commit -qm grow
# G33/G34/G37: `main` holds an empty baseline; the checked-out branch `feat` adds a literal AND a matching baseline row
mkdir -p "$sb/f33/scripts" "$sb/f33/config/host_limits"; printf '%s\n' "$clean" > "$sb/f33/scripts/a.sh"
printf '%s\n' "$ctl" > "$sb/f33/scripts/control.sh"; : > "$sb/f33/config/host_limits/baseline.tsv"
git -C "$sb/f33" init -q -b main && gc "$sb/f33" add -A && gc "$sb/f33" commit -qm base && git -C "$sb/f33" checkout -q -b feat
printf '%s\n' "$clean" "$tl" > "$sb/f33/scripts/a.sh"
printf 'scripts/a.sh\ttimeout\t%s\t1\n' "$tl" > "$sb/f33/config/host_limits/baseline.tsv"
gc "$sb/f33" add -A; gc "$sb/f33" commit -qm grow
# G35: a repository without any `main` ref (its branch is `trunk`)
mkdir -p "$sb/f35/scripts"; printf '%s\n' "$clean" > "$sb/f35/scripts/a.sh"; printf '%s\n' "$ctl" > "$sb/f35/scripts/control.sh"
git -C "$sb/f35" init -q -b trunk && gc "$sb/f35" add -A && gc "$sb/f35" commit -qm t
# G38: another repository whose index lists a file the scanned tree does not have
mkdir -p "$sb/f38/scripts"; printf 'y=1\n' > "$sb/f38/scripts/only_in_f38.sh"
git -C "$sb/f38" init -q -b other && gc "$sb/f38" add -A && gc "$sb/f38" commit -qm o
: > "$sb/empty.tsv"
printf 'scripts/a.sh\ttimeout\t%s\t1\n' "$tl" > "$sb/base3.tsv"
printf '\377\376 not utf8\n' > "$sb/bad.tsv"
mkgate() { # mkgate <dir>
  mkdir -p "$1/scripts/gates" "$1/scripts/host_limits"
  cp "$src/scripts/gates/cm_host_limits_derived.sh" "$1/scripts/gates/"
  cp "$src/scripts/host_limits/scan_host_literals.py" "$1/scripts/host_limits/"
}
run_cases() { # run_cases <gate-dir> -> exit codes of G1..G40 (G5 and G36 have more than one)
  local g="$1/scripts/gates/cm_host_limits_derived.sh" o=""
  r() { bash "$g" --no-base-ref "$@" >/dev/null 2>&1; o="$o $?"; }
  r --root "$sb/f1" --baseline "$sb/empty.tsv"
  bash "$g" --no-base-ref --root "$sb/f2" --baseline "$sb/empty.tsv" > "$sb/g2.out" 2>&1; o="$o $?"
  r --root "$sb/f2" --baseline "$sb/base3.tsv"
  r --root "$sb/f4" --baseline "$sb/empty.tsv"
  # the BLIND cases also name their reason (each guard is checked on its own, not masked by a later one)
  bash "$g" --no-base-ref --root "$sb/f5" --baseline "$sb/empty.tsv" > "$sb/g5.out" 2>&1; o="$o $?"; grep -q 'empty corpus' "$sb/g5.out" && o="${o}e"
  r --root "$sb/f1" --baseline "$sb/nonexistent.tsv"
  r --root "$sb/f6" --baseline "$sb/empty.tsv"
  r --root "$sb/f7" --baseline "$sb/empty.tsv"
  r --root "$sb/f8" --baseline "$sb/empty.tsv"
  r --root "$sb/f9" --baseline "$sb/empty.tsv"
  r --root "$sb/f10" --baseline "$sb/empty.tsv"
  r --root "$sb/f11" --baseline "$sb/base3.tsv"
  r --root "$sb/f1" --baseline "$sb/base3.tsv"
  bash "$g" --root "$sb/f13" --base-ref "$base13" >/dev/null 2>&1; o="$o $?"
  r --root "$sb/f14" --baseline "$sb/base3.tsv"
  r --root "$sb/f15" --baseline "$sb/empty.tsv"
  r --root "$sb/f16" --baseline "$sb/empty.tsv"
  bash "$g" --no-base-ref --root "$sb/f1" --baseline "$sb/bad.tsv" > "$sb/g17.out" 2>&1; o="$o $?"; grep -q 'baseline unreadable' "$sb/g17.out" && o="${o}u"
  r --root "$sb/f1" --bogus-option
  r --root "$sb/f17" --baseline "$sb/empty.tsv"
  r --root "$sb/f18" --baseline "$sb/empty.tsv"
  r --root "$sb/f19" --baseline "$sb/empty.tsv"
  r --root "$sb/f20" --baseline "$sb/empty.tsv"
  r --root "$sb/f21" --baseline "$sb/empty.tsv"
  r --root "$sb/f22" --baseline "$sb/empty.tsv"
  r --root "$sb/f23" --baseline "$sb/empty.tsv"
  for c in 26 27 28 29 30 31 32; do r --root "$sb/f$c" --baseline "$sb/empty.tsv"; done
  bash "$g" --root "$sb/f33" >/dev/null 2>&1; o="$o $?"                         # G33 default mode, no flag
  r --root "$sb/f33"                                                             # G34
  bash "$g" --root "$sb/f35" --baseline "$sb/empty.tsv" > "$sb/g35.out" 2>&1; o="$o $?"; grep -q 'no merge-base' "$sb/g35.out" && o="${o}m"
  for a in --root --baseline --base-ref; do timeout 20 bash "$g" "$a" >/dev/null 2>&1; o="$o $?"; done   # host-limit: test-fixture hang bound of the F5 probe
  timeout 20 bash "$g" --root "" >/dev/null 2>&1; o="$o $?"   # host-limit: test-fixture hang bound of the F5 probe
  GIT_DIR="$sb/f35/.git" bash "$g" --root "$sb/f33" >/dev/null 2>&1; o="$o $?"   # G37
  GIT_DIR="$sb/f38/.git" GIT_INDEX_FILE="$sb/f38/.git/index" python3 "$1/scripts/host_limits/scan_host_literals.py" \
    --gate --root "$sb/f1" --baseline "$sb/empty.tsv" >/dev/null 2>&1; o="$o $?"   # G38
  r --root "$sb/f39" --baseline "$sb/empty.tsv"                                  # G39
  r --root "$sb/f40" --baseline "$sb/empty.tsv"                                  # G40
  printf '%s' "${o# }"
}
want="0 1 0 1 2e 2 1 1 1 1 1 1 1 1 1 2 2 2u 64 1 0 1 1 1 1 0 1 1 1 1 1 0 0 1 0 2m 64 64 64 64 1 0 1 1"
mkgate "$sb/gold"; got="$(run_cases "$sb/gold")"
fail=0
if [ "$got" = "$want" ] && grep -q 'NEW-LITERAL.*scripts/a.sh:6.*timeout' "$sb/g2.out"; then echo "GOLD  cases=$got (want $want), G2 names the line"
else echo "GOLD FAILED: cases=$got"; echo "             want=$want"; cat "$sb/g2.out"; fail=1; fi
# G13 control: the same grown tree passes WITHOUT --base-ref, so the FAIL above is the growth check and nothing else
bash "$sb/gold/scripts/gates/cm_host_limits_derived.sh" --no-base-ref --root "$sb/f13" >/dev/null 2>&1; c13=$?
if [ "$c13" -eq 0 ]; then echo "G13 control: grown tree passes without --base-ref"; else echo "G13 control FAILED ($c13)"; fail=1; fi
# Exact-text mutants (review r6): the r6 behaviours (S-*), the self-test's own proofs and the gate's verdict / env /
# usage handling. Each old text must occur exactly once in its file, or the mutant is BROKEN.
cat > "$sb/muts.py" <<'PY'
import os, sys
# (name, [(old, new), ...]) -- each old text occurs exactly once in its file, or the mutant is BROKEN
SCAN = [
    ("r6 S-2 a blank line keeps the annotation",
     [('        if not s:\n            prev_comment = ""\n', '        if not s:\n')]),
    ("r6 S-2 a code line keeps the annotation",
     [('        prev_comment = comment if pure_comment else ""', '        prev_comment = comment if pure_comment else prev_comment')]),
    ("r6 S-2 a heredoc never ends",
     [('                heredocs.pop(0)', '                pass')]),
    ("r6 <<- delimiter compared with its leading tabs",
     [('            if (full.lstrip("\\t") if tabs else full) == word:', '            if full == word:')]),
    ("r6 S-3 nproc matched as a substring (the r1..r5 shape)",
     [('("nproc-cmd", re.compile(_CMDPOS + r"nproc(?![\\w.-])"))', '("nproc-cmd", re.compile(r"nproc"))')]),
    ("r6 S-3 a capacity variable matched inside a word",
     [('("capacity-var", re.compile(r"(?<![\\w])(?:nproc', '("capacity-var", re.compile(r"(?:nproc')]),
    ("r6 S-3 any word after a blank is a command word",
     [('_CMDPOS = (r"(?:^|(?<=[(`|;&{!]))\\s*', '_CMDPOS = (r"(?:^|(?<=[(`|;&{!])|(?<=\\s))\\s*')]),
    ("r6 S-3 cpu.max matched inside a longer name",
     [('("cgroup-limit-file", re.compile(r"(?<![\\w.-])(?:cpu|memory)\\.max(?![\\w.-])"))', '("cgroup-limit-file", re.compile(r"(?:cpu|memory)\\.max"))')]),
    ("r6 S-3 a host_capacity helper matched inside a longer name",
     [('re.compile(r"(?<![\\w-])(?:hc_(?:derive|measure|cg_walk)\\w*|host_capacity)(?![\\w-])")', 're.compile(r"(?:hc_(?:derive|measure|cg_walk)\\w*|host_capacity)")')]),
    ("r6 S-3 a bare RLIMIT_NPROC derives (no getrlimit call)",
     [('("getrlimit-call", re.compile(r"(?<![\\w])getrlimit\\s*\\("))', '("getrlimit-call", re.compile(r"getrlimit|RLIMIT_NPROC"))')]),
    ("r6 S-3 a word inside a command nested in arithmetic is a use",
     [('if a0 <= p < a1 and not any(k > 0 and a0 <= h0 <= p < h1 for k, (h0, h1, _q) in enumerate(frames or ()))', 'if a0 <= p < a1')]),
    ("r6 S-7 an extension-less shell script is not shell",
     [('            return "sh"\n    return "other"', '            return "other"\n    return "other"')]),
    ("r6 S-7 an extension-less Python script is not Python",
     [('\\S*python[\\d.]*(?:\\s|$)", first):\n            return "py"', '\\S*python[\\d.]*(?:\\s|$)", first):\n            return "other"')]),
    ("r6 S-11 ${X:+N} read as an override",
     [('r"\\$\\{\\w+:?[-=][^}]*\\}|os', 'r"\\$\\{\\w+:?[-=+][^}]*\\}|os')]),
    ("r6 S-12 <<\\EOF is not a heredoc",
     [("<<-?\\s*\\\\?(['\\\"]?)", "<<-?\\s*(['\\\"]?)")]),
    ("r6 S-13 &> splits a statement",
     [('(sep == "&" and line.startswith(">", i + 1))', 'False')]),
    ("r6 S-13 >| splits a statement",
     [('line[i - 1] in "<>"', 'line[i - 1] in "<"')]),
    ("r6 S-18 ulimit -u N reads the limit",
     [('ulimit\\s+-[SH]?u(?![\\w-])(?!\\s*(?:\\d|unlimited(?!\\w)))', 'ulimit\\s+-[SH]?u(?![\\w-])')]),
    ("r6 S-5 a literal in a trailing comment is code",
     [('"comment" if (is_comment or lit >= len(code)) else "code"', '"comment" if is_comment else "code"')]),
    ("r6 annotation class read as a prefix (constants, test-fixture-ish)",
     [('(derived|override|constant|test-fixture)(?=\\s|$)', '(derived|override|constant|test-fixture)')]),
    ("r6 annotation class case-insensitive (Constant)",
     [('\\s*(\\S.*)?")   # closed set', '\\s*(\\S.*)?", re.I)   # closed set')]),
    ("r6 G-3 the scanner keeps the caller's GIT_* variables",
     [('return {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}', 'return dict(os.environ)')]),
    ("r6 self-test: the alternative-off proof dropped",
     [('            if not off or off[0]["class"] != "literal":', '            if False:')]),
    ("r6 self-test: the both-directions coverage check dropped",
     [('        if dirs != {"derived", "literal"}:', '        if False:')]),
    ("r6 self-test: positive needles not run",
     [('    for text, kind, cls in NEEDLE_POS:', '    for text, kind, cls in []:')]),
    ("r6 self-test: python needles not run",
     [('    for text, kind, cls in NEEDLE_PY:', '    for text, kind, cls in []:')]),
    ("r6 self-test: multi-hit needles not run",
     [('    for text, kind, cls in NEEDLE_MULTI:', '    for text, kind, cls in []:')]),
    ("r6 self-test: multi-line needles not run",
     [('    for lines, ln, kind, cls in NEEDLE_LINES:', '    for lines, ln, kind, cls in []:')]),
    ("r6 self-test: negative needles not run",
     [('    for text in NEEDLE_NEG:', '    for text in []:')]),
    ("r6 self-test: comment needles not run",
     [('    for text, want in NEEDLE_COMMENT:', '    for text, want in []:')]),
    ("r6 self-test: derivation needles not run",
     [('    for alt, path, text, kind, cls in DERIVED_NEEDLES:', '    for alt, path, text, kind, cls in []:')]),
    ("r6 self-test: a needle naming an unknown alternative accepted",
     [('    for a in sorted({a for a, *_r in DERIVED_NEEDLES} - set(names)):', '    for a in []:')]),
    ("r6 self-test: needle failures ignored",
     [('    return 0 if bad == 0 else 2', '    return 0')]),
    ("r6 self-test: file needles not run",
     [('    for path, lines, ln, kind, field, want in NEEDLE_FILES:', '    for path, lines, ln, kind, field, want in []:')]),
]
GATE = [
    ("r6 G-1 a scanner exit 64 passed through as a usage error",
     [('  1:FAIL) exit 1 ;;\n', '  1:FAIL) exit 1 ;;\n  64:*)   exit 64 ;;\n')]),
    ("r6 G-6 exit 0 believed without a PASS line", [('  0:PASS) exit 0 ;;', '  0:*) exit 0 ;;')]),
    ("exit 1 believed without a FAIL line", [('  1:FAIL) exit 1 ;;', '  1:*) exit 1 ;;')]),
    ("r6 G-6 the last of several VERDICT lines wins",
     [("s/^VERDICT: \\([A-Z]*\\).*/\\1/p')\"", "s/^VERDICT: \\([A-Z]*\\).*/\\1/p' | tail -n 1)\"")]),
    ("r6 G-3 the caller's GIT_* variables kept",
     [('case "$_ge_v" in GIT_*) unset "$_ge_v" ;; esac', ':')]),
    ("r6 G-3 a fixed GIT_* list (the r5 shape)",
     [('while IFS= read -r _ge_v; do case "$_ge_v" in GIT_*) unset "$_ge_v" ;; esac; done < <(compgen -e); unset _ge_v',
       'for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES '
       'GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH '
       'GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v')]),
    ("r6 G-2 default mode skips the growth check",
     [('  base_ref="$(git -C "$root" merge-base HEAD main 2>/dev/null)" || base_ref=""', '  base_ref=""'),
      ('|| blind "no merge-base', '|| echo "no merge-base')]),
    ("r6 no merge-base continues without the growth check (the r5 shape)",
     [('|| blind "no merge-base', '|| echo "no merge-base')]),
    ("r6 F5 an option value not required", [('needval() { [ $# -ge 2 ] && [ -n "$2" ] ||', 'needval() { true ||')]),
    ("r6 F5 an empty option value accepted", [('needval() { [ $# -ge 2 ] && [ -n "$2" ] ||', 'needval() { [ $# -ge 2 ] ||')]),
    ("--no-base-ref ignored", [('--no-base-ref) no_base=1; shift ;;', '--no-base-ref) shift ;;')]),
    ("--baseline value ignored", [('--baseline) needval "$@"; baseline="$2"; shift 2 ;;', '--baseline) needval "$@"; shift 2 ;;')]),
    ("--root value ignored", [('root="$(cd "$2" && pwd)" || blind', 'true "$(cd "$2" && pwd)" || blind')]),
    ("BLIND reported with exit 0", [('echo "VERDICT: BLIND ($GATE: $1)"; exit 2; }', 'echo "VERDICT: BLIND ($GATE: $1)"; exit 0; }')]),
]
INJECT = {  # META: key -> (anchor, text inserted after it, reason the self-test must print); one wrong needle per table
    'redundant-needle': ('DERIVED_NEEDLES = [  # (alternative, path, line, kind, expected) -- host-limit: test-fixture needle table below\n',
        '    ("nproc-cmd", "n.sh", "JOBS=$(( 2 * $(nproc) + $(getconf _NPROCESSORS_ONLN) ))", "parallelism", "derived"),\n',  # host-limit: test-fixture META needle text injected into a scanner copy
        'stays derived with the alternative off'),
    'unneedled-alternative': ('DERIVED_ALTS = [   # (name, regex) -- host-limit: constant classifier regex text, not a limit\n',
        '    ("zz-unneedled", re.compile(r"zz_never_called\\s*\\(")),\n',
        'derivation alternative zz-unneedled has needles []'),
    'unknown-alternative': ('DERIVED_NEEDLES = [  # (alternative, path, line, kind, expected) -- host-limit: test-fixture needle table below\n',
        '    ("zz-unknown", "n.sh", "JOBS=$(( 8 / 2 ))", "parallelism", "literal"),\n',  # host-limit: test-fixture META needle text injected into a scanner copy
        'needle names unknown alternative zz-unknown'),
    'derived-wrong': ('DERIVED_NEEDLES = [  # (alternative, path, line, kind, expected) -- host-limit: test-fixture needle table below\n',
        '    ("nproc-cmd", "n.sh", "JOBS=$(( 6 / 3 ))", "parallelism", "derived"),\n',  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL derived[nproc-cmd]: 'JOBS=$(( 6 / 3 ))' -> literal (want derived)"),  # host-limit: test-fixture META needle text injected into a scanner copy
    'positive-wrong': ('NEEDLE_POS = [  # (text, expected kind, expected class) -- host-limit: test-fixture control needle texts below\n',
        "    ('make -j 8 all', \"parallelism\", \"derived\"),\n",  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL positive: 'make -j 8 all' -> parallelism/literal (want parallelism/derived)"),  # host-limit: test-fixture META needle text injected into a scanner copy
    'python-wrong': ('NEEDLE_PY = [  # Python lines keep the lexical statement split (STMT_SEP) and the bare-name variable use\n',
        "    ('time.sleep(30)', \"sleep\", \"derived\"),\n",  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL python: 'time.sleep(30)' -> sleep/literal (want sleep/derived)"),  # host-limit: test-fixture META needle text injected into a scanner copy
    'multi-wrong': ('NEEDLE_MULTI = [  # (line, kind, class): SOME hit of the line must have this kind and class (review r4 F-B: every match is reported)\n',
        "    ('make -j 8 all', \"parallelism\", \"derived\"),\n",  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL multi: 'make -j 8 all'"),  # host-limit: test-fixture META needle text injected into a scanner copy
    'lines-wrong': ('NEEDLE_LINES = [  # (lines, line number, kind, class): quote state carries across lines in shell files (review r4 F-B)\n',
        '    (["make -j 8 all"], 1, "parallelism", "derived"),\n',  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL lines: ['make -j 8 all']:1 -> parallelism/literal (want parallelism/derived)"),  # host-limit: test-fixture META needle text injected into a scanner copy
    'negative-wrong': ('NEEDLE_NEG = [',
        "'make -j 8 all', ",  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL negative: 'make -j 8 all' matched parallelism"),  # host-limit: test-fixture META needle text injected into a scanner copy
    'comment-wrong': ('NEEDLE_COMMENT = [',
        "('# timeout 30 in prose', \"code\"), ",  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL comment: '# timeout 30 in prose' -> comment (want code)"),  # host-limit: test-fixture META needle text injected into a scanner copy
    'file-wrong': ('NEEDLE_FILES = [  # (path, lines, line number, kind, field, expected): reset rules, heredocs and languages (review r6)\n',
        '    ("n.sh", ["timeout 9999 make"], 1, "timeout", "class", "derived"),\n',  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL file: n.sh ['timeout 9999 make']:1 timeout -> literal (want class=derived)"),  # host-limit: test-fixture META needle text injected into a scanner copy
}


def edit(path, edits):
    text = open(path).read()
    for old, new in edits:
        if text.count(old) != 1:
            sys.exit(3)
        text = text.replace(old, new)
    open(path, "w").write(text)


cmd = sys.argv[1]
if cmd == "count":
    print(len({"scan": SCAN, "gate": GATE}[sys.argv[2]]))
elif cmd == "name":
    print({"scan": SCAN, "gate": GATE}[sys.argv[2]][int(sys.argv[3])][0])
elif cmd == "apply":
    edit(sys.argv[4], {"scan": SCAN, "gate": GATE}[sys.argv[2]][int(sys.argv[3])][1])
elif cmd == "inject":
    a, ins, _reason = INJECT[sys.argv[2]]
    edit(sys.argv[3], [(a, a + ins)])
elif cmd == "inject-keys":
    print(" ".join(INJECT))
elif cmd == "reason":
    print(INJECT[sys.argv[2]][2])
PY
meta_cases() { # meta_cases <gate-dir> -> per injected copy of that dir's scanner: the gate exit, then `+` when the
  # output carries that copy's OWN self-test reason (a BLIND for any other reason proves nothing about the table)
  local o="" k m r
  for k in $(python3 "$sb/muts.py" inject-keys); do
    m="$1.meta.$k"; mkdir -p "$m/scripts/gates" "$m/scripts/host_limits"
    cp "$1/scripts/gates/cm_host_limits_derived.sh" "$m/scripts/gates/"; cp "$1/scripts/host_limits/scan_host_literals.py" "$m/scripts/host_limits/"
    if python3 "$sb/muts.py" inject "$k" "$m/scripts/host_limits/scan_host_literals.py"; then
      bash "$m/scripts/gates/cm_host_limits_derived.sh" --no-base-ref --root "$sb/f1" --baseline "$sb/empty.tsv" > "$m.out" 2>&1; r=$?
      python3 "$sb/muts.py" reason "$k" > "$m.reason"
      if [ -s "$m.reason" ] && grep -qF -f "$m.reason" "$m.out"; then o="$o $r+"; else o="$o $r"; fi
    else o="$o noinject"; fi
  done
  printf '%s' "${o# }"
}
meta_want="$(python3 "$sb/muts.py" inject-keys | sed 's/[^ ][^ ]*/2+/g')"
stub_cases() { # stub_cases <gate-dir> -> the gate's exit for each stub scanner, then the env probe's GIT_* names
  local d="$1" o="" st sc="$1/scripts/host_limits/scan_host_literals.py"
  cp "$sc" "$d/scan.keep"
  for st in 'sys.exit(1)' 'sys.exit(0)' 'sys.exit(64)' 'print("VERDICT: PASS"); sys.exit(64)' 'print("VERDICT: FAIL"); sys.exit(0)' \
            'print("VERDICT: PASS"); sys.exit(1)' 'print("VERDICT: FAIL"); print("VERDICT: PASS"); sys.exit(0)' \
            'print("VERDICT: PASS"); print("VERDICT: PASS"); sys.exit(0)' 'print("VERDICT: BLIND"); sys.exit(2)' \
            'print("VERDICT: PASS"); sys.exit(0)' 'print("VERDICT: FAIL"); sys.exit(1)'; do
    printf 'import sys\n%s\n' "$st" > "$sc"
    bash "$d/scripts/gates/cm_host_limits_derived.sh" --no-base-ref --root "$sb/f1" --baseline "$sb/empty.tsv" >/dev/null 2>&1; o="$o $?"
  done
  printf '%s\n' 'import os' 'names = sorted(k for k in os.environ if k.startswith("GIT_"))' \
    'open(os.environ["HL_PROBE"], "w").write(" ".join(names) or "none")' 'print("VERDICT: PASS")' > "$sc"
  rm -f "$d/probe"
  HL_PROBE="$d/probe" GIT_CONFIG_PARAMETERS="'core.bare'='true'" GIT_CONFIG_COUNT=0 GIT_LITERAL_PATHSPECS=1 GIT_DIR="$sb/f38/.git" \
    bash "$d/scripts/gates/cm_host_limits_derived.sh" --no-base-ref --root "$sb/f1" --baseline "$sb/empty.tsv" >/dev/null 2>&1
  o="$o $?:$(cat "$d/probe" 2>/dev/null || echo missing)"
  cp "$d/scan.keep" "$sc"
  printf '%s' "${o# }"
}
stub_want="2 2 2 2 2 2 2 2 2 0 1 0:none"
mg="$(meta_cases "$sb/gold")"
if [ "$mg" = "$meta_want" ]; then echo "META  each self-test table refuses its own wrong needle, naming it: $mg"
else echo "META FAILED: $mg (want $meta_want)"; fail=1; fi
sg="$(stub_cases "$sb/gold")"
if [ "$sg" = "$stub_want" ]; then echo "STUBS cases=$sg"; else echo "STUBS FAILED: cases=$sg"; echo "             want=$stub_want"; fail=1; fi
muts=(
  "gate ignores new literals|s#        if n > base.get(k, 0):#        if False:#"
  "comments counted as code|s#        is_comment = pure_comment or#        is_comment = False and#"
  "annotation reason not required|s#return a if len(reason.split()) >= 2 else None#return a#"
  "override detection dropped|s#            elif literal_in_override(code, m):#            elif False:#"
  "empty corpus reads as clean|s#    if not files:#    if False:#"
  "trailing annotation masks next line|s#        prev_comment = comment if pure_comment else \"\"#        prev_comment = comment#"
  "F6 derived token read from the whole line|s#            elif derived_near(nostr, m, seps, ariths, frames):#            elif derived_in(line):#"
  "r2 F-C derived token read from the whole code part|s#            elif derived_near(nostr, m, seps, ariths, frames):#            elif derived_in(nostr):#"
  "r2 F-C derived variable not tracked|s#                derived_vars.update(_assigned_here(nostr, x0, x1, frames, g))#                pass#"
  "r2 F-C shell statements not split|s#^SHELL_SEPS = (.*#SHELL_SEPS = ()#"
  "r2 F-C Python statements not split|s#^STMT_SEP = re.compile(.*#STMT_SEP = re.compile(r\"(?!x)x\")#"
  "r3 SM1 a single pipe is not a separator|s#^SHELL_SEPS = (.*#SHELL_SEPS = (\"\\&\\&\", \"||\", \"|\\&\", \";\", \"\\&\")#"
  "r3 SM2 derived variable matched as a substring|s#^def uses_var(seg: str, v: str, base: int, ariths, frames=None) -> bool:#&\\n    return v in seg#"
  "r3 R3-C background & is not a separator|s#^SHELL_SEPS = (.*#SHELL_SEPS = (\"\\&\\&\", \"||\", \"|\\&\", \";\", \"|\")#"
  "r3 R3-C plain double-quoted text kept|s#^                out.append(\" \"); i += 1\$#                out.append(ch); i += 1#"
  "r3 R3-C separators split inside \${ } (a non-statement frame)|s#        if not stack or top in STMT_FRAMES:.*#        if True:#"
  "r3 R3-C redirection & splits a statement|s#            redirect = sep in .*#            redirect = False#"
  "r3 R3-C bare name outside arithmetic is a use|s#            if a0 <= p < a1 and not any(#            if True or not any(#"
  "r4 RV-S1 single-quoted text kept as code|s#^                out.append(\" \")\$#                out.append(ch)#"
  "r4 RV-S2 a derived variable from a LATER statement counts|s#            if x1 <= lim and derived_in(#            if derived_in(#"
  "r4 F-B a ( ) / \$( ) body is not its own statement list|s#        if not stack or top in STMT_FRAMES:.*#        if not stack:#"
  "r4 RV-S7 a subshell assignment escapes|s#        if k != f and k > 0 and b0 <= h0 and h1 <= b1:#        if False:#"
  "r4 F-B one hit per line|s#                dk = (\"n\", .*#                dk = (\"line\",)#"
  "r4 F-B one match per kind|s#            for m in rx.finditer(line):#            for m in list(rx.finditer(line))[:1]:#"
  "r4 F-B quote state not carried|s#            carry = carry_out if carries else None#            carry = None#"
  "r4 F-B heredoc body carries quotes|s#        body = bool(heredocs)#        body = False#"
  "r4 F-B match start in an enclosing list ignored|s#    return f_start != f_pos and _derived_at.*#    return False#"
  "F6 override anywhere on the line|s#    return any(sp.start() <= pos < sp.end() for sp in OVERRIDE_SPAN.finditer(code))#    return bool(OVERRIDE_SPAN.search(code))#"
  "F6 annotation read from the whole line|s#            ann = annotation(comment) or annotation(prev_comment)#            ann = annotation(line) or annotation(prev_comment)#"
  "F9 leading star is a comment|s#        pure_comment = not code.strip()#        pure_comment = not code.strip() or s.startswith(\"*\")#"
  "F7 baseline as a set|s#        if n > base.get(k, 0):#        if k not in base:#"
  "F7 stale rows ignored|s#        if cur.get(k, 0) < n:#        if False:#"
  "F7 base-ref growth ignored|s#                if n > old.get(k, 0):#                if False:#"
  "RM7 baseline matched by path only|s#^    return f\"{h\['path'\]}.*#    return h['path']#"
  "F8 control needle not required|s#    if not any(CONTROL in h\[\"text\"\] for h in hits):#    if False:#"
  "F8 unreadable file skipped|s#    if unreadable:#    if False:#"
  "F10 baseline decode error is a crash|s#    except (OSError, UnicodeDecodeError, ValueError) as e:#    except OSError as e:#"
)
for m in "${muts[@]}"; do
  name="${m%%|*}"; expr="${m#*|}"; d="$sb/m$RANDOM$RANDOM"
  mkgate "$d"; sed -i "$expr" "$d/scripts/host_limits/scan_host_literals.py"
  if cmp -s "$src/scripts/host_limits/scan_host_literals.py" "$d/scripts/host_limits/scan_host_literals.py"; then echo "BROKEN   $name"; fail=1; continue; fi
  g="$(run_cases "$d") | $(meta_cases "$d")"
  if [ "$g" = "$want | $meta_want" ]; then echo "SURVIVED $name ($g)"; fail=1; else echo "KILLED   $name"; fi
done
n="$(python3 "$sb/muts.py" count scan)"
for ((i = 0; i < n; i++)); do
  name="$(python3 "$sb/muts.py" name scan "$i")"; d="$sb/s$i"
  mkgate "$d"
  if ! python3 "$sb/muts.py" apply scan "$i" "$d/scripts/host_limits/scan_host_literals.py" \
     || cmp -s "$src/scripts/host_limits/scan_host_literals.py" "$d/scripts/host_limits/scan_host_literals.py"; then echo "BROKEN   $name"; fail=1; continue; fi
  g="$(run_cases "$d") | $(meta_cases "$d")"
  if [ "$g" = "$want | $meta_want" ]; then echo "SURVIVED $name ($g)"; fail=1; else echo "KILLED   $name"; fi
done
n="$(python3 "$sb/muts.py" count gate)"
for ((i = 0; i < n; i++)); do
  name="$(python3 "$sb/muts.py" name gate "$i")"; d="$sb/g$i"
  mkgate "$d"
  if ! python3 "$sb/muts.py" apply gate "$i" "$d/scripts/gates/cm_host_limits_derived.sh" \
     || cmp -s "$src/scripts/gates/cm_host_limits_derived.sh" "$d/scripts/gates/cm_host_limits_derived.sh"; then echo "BROKEN   gate: $name"; fail=1; continue; fi
  g="$(run_cases "$d") | $(stub_cases "$d")"
  if [ "$g" = "$want | $stub_want" ]; then echo "SURVIVED gate: $name ($g)"; fail=1; else echo "KILLED   gate: $name"; fi
done
[ "$fail" -eq 0 ] && echo "CM-HOST-LIMITS-DERIVED mutation test: PASS" || echo "CM-HOST-LIMITS-DERIVED mutation test: FAIL"
exit "$fail"
