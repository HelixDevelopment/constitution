#!/usr/bin/env bash
# test_gate_ledger_verdict_rc.sh — one fixture per VERDICT-BEARING branch of scripts/gates/gate_ledger.sh, asserting BOTH the exit
# code AND the text (review gm_s5 class: "each verdict path is pinned by an instance fixture, not by the class of every
# verdict-bearing branch"; finding Mx: a refusal whose `exit 2` became `exit 0` survived because only the word BLIND was checked).
# The census of branches is MECHANICAL: tests/gates/gate_ledger_exit_mutants.sh derives one mutant per `exit N` line of the engine
# (outside selfcheck) and requires this test to fail on each, so a branch with no case here is a surviving mutant, not a review find.
#
# Cases (id: branch -> rc / text):
#   U1  no mode                       -> 2 usage          U2  unknown mode            -> 2 usage
#   G1  generate, no corpus file      -> 2 "requires >=1" G2  corpus unreadable       -> 2 BLIND: cannot read corpus
#   G3  impl-dir absent               -> 2 BLIND: impl-dir G4  deferrals unreadable    -> 2 BLIND: deferrals-tsv
#   G5  empty corpus (zero tokens)    -> 2 BLIND-OR-EMPTY G6  answered ledger         -> 0 IMPLEMENTED row
#   G7  git absent from PATH          -> 2 BLIND: git is not available
#   G8  impl-dir not in a repository  -> 2 BLIND: ... not inside a git repository
#   G9  mktemp fails                  -> 2 BLIND: mktemp failed
#   G10 git ls-files -z fails         -> 2 BLIND: `git ls-files` failed
#   G11 tracked path with a newline   -> 2 BLIND: a tracked path ... newline
#   G12 repo-wide probe fails         -> 2 BLIND: repository-wide
#   G13 non-gate registry unreadable  -> 2 BLIND: GATE_LEDGER_NONGATE_FILE (twice: the subshell and its caller)
#   N1  untracked dir with newline + consecutive tracked names (gm_s5 N3-R) -> phantom IMPLEMENTED refused (UNIMPLEMENTED, rc 0)
#   K1-3 nongate-entries default / override / unreadable override -> 0 / 0 / 2
#   C1  check, unreadable ledger / baseline / prev -> 2 BLIND: cannot read
#   C2  check, ledger EMPTY           -> 2 BLIND (gm_s5 CHK-EMPTY: an empty ledger is an instrument that saw nothing)
#   C3  baseline not an integer       -> 1 LEDGER-FAIL: baseline file
#   C4  unimplemented > baseline      -> 1 LEDGER-FAIL: ratchet violated
#   C5  vanished name, no citation    -> 1 LEDGER-FAIL: gate ... vanished
#   C6  vanished name with citation   -> 0 (golden-FALSE of C5)
#   C7  clean                         -> 0 LEDGER: unimplemented=
# Usage: tests/gates/test_gate_ledger_verdict_rc.sh   (GATE_LEDGER_ENGINE=<engine> to test a mutant; exit 0 all pass, 1 any fail)
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
engine="${GATE_LEDGER_ENGINE:-${here}/../../scripts/gates/gate_ledger.sh}"
[ -r "$engine" ] || { echo "SETUP: engine not found: $engine" >&2; exit 2; }
root="$(mktemp -d)" || exit 2
cleanup() { [ -n "${root:-}" ] && case "$root" in /tmp/*|/mnt/*|/var/tmp/*|"${HOME:?}"/.cache/*) rm -rf -- "${root:?}";; esac; }
trap cleanup EXIT
fails=0; total=0

# expect <id> <rc> <regex-or-"-"> <cmd...>   (stdout+stderr captured; regex is grep -E; "-" = no text assertion)
expect() {
    local id="$1" want="$2" re="$3"; shift 3
    local out rc
    total=$((total + 1))
    out="$("$@" 2>&1)"; rc=$?
    if [ "$rc" = "$want" ] && { [ "$re" = "-" ] || printf '%s\n' "$out" | grep -qE -- "$re"; }; then
        echo "PASS $id"
    else
        echo "FAIL $id — want rc=$want text=/$re/, got rc=$rc:"; printf '    %s\n' "$out" | head -8; fails=$((fails + 1))
    fi
}

# mkrepo <name>: a fixture repository with one tracked gate site declaring CM-ZA, a corpus naming CM-ZA, an empty deferral registry
mkrepo() {
    local d="${root:?}/$1"
    mkdir -p "$d/scripts/gates" && git -C "$d" init -q || return 2
    printf '#!/usr/bin/env bash\nGATE="CM-ZA"\necho "$GATE"\n' > "$d/scripts/gates/cm_za.sh"
    printf 'Gate `CM-ZA` is named here.\n' > "$d/corpus.md"
    : > "$d/def.tsv"
    git -C "$d" add -A >/dev/null 2>&1
    printf '%s' "$d"
}

expect U1 2 'gate_ledger.sh' bash "$engine"
expect U2 2 'gate_ledger.sh' bash "$engine" nosuchmode
r="$(mkrepo g)"
expect G1 2 'requires >=1' bash "$engine" generate "$r/scripts" "$r/def.tsv"
expect G2 2 'BLIND: cannot read corpus file' bash "$engine" generate "$r/scripts" "$r/def.tsv" "$r/nosuch.md"
expect G3 2 'BLIND: impl-dir' bash "$engine" generate "$r/nosuchdir" "$r/def.tsv" "$r/corpus.md"
expect G4 2 'BLIND: deferrals-tsv' bash "$engine" generate "$r/scripts" "$r/nosuch.tsv" "$r/corpus.md"
printf 'prose with no gate token at all\n' > "$r/empty_corpus.md"
expect G5 2 'BLIND-OR-EMPTY' bash "$engine" generate "$r/scripts" "$r/def.tsv" "$r/empty_corpus.md"
expect G6 0 '^CM-ZA	IMPLEMENTED	' bash "$engine" generate "$r/scripts" "$r/def.tsv" "$r/corpus.md"
# G13: an unreadable non-gate registry refuses (both the exit in the subshell and the caller's `|| exit`)
expect G13 2 'BLIND: GATE_LEDGER_NONGATE_FILE' env GATE_LEDGER_NONGATE_FILE="$r/nosuch.list" bash "$engine" generate "$r/scripts" "$r/def.tsv" "$r/corpus.md"
# G16: a registered non-gate entry matches by `/`+suffix (the `*/entry` branch of is_nongate; review gm_s5 census L260)
mkdir -p "$r/scripts/gates/sub" "${root:?}/ngd"
printf '#!/usr/bin/env bash\nGATE="CM-ZC"\n' > "$r/scripts/gates/sub/cm_zc.sh"; printf 'Gate `CM-ZC` is named here.\n' >> "$r/corpus.md"
git -C "$r" add -A >/dev/null 2>&1
printf 'cm_zc.sh\n' > "${root:?}/ngd/ng.list"
expect G16a 0 '^CM-ZC	UNIMPLEMENTED' env GATE_LEDGER_NONGATE_FILE="${root:?}/ngd/ng.list" bash "$engine" generate "$r/scripts" "$r/def.tsv" "$r/corpus.md"
# G7: PATH without git
stubbin="${root:?}/nogit"; mkdir -p "$stubbin"
for t in bash cat dirname tr wc mktemp find sort head cut grep sed awk rm mv printf env realpath readlink; do
    p="$(command -v "$t" 2>/dev/null)"; [ -n "$p" ] && ln -sf "$p" "$stubbin/$t"
done
expect G7 2 'BLIND: git is not available' env PATH="$stubbin" "$stubbin/bash" "$engine" generate "$r/scripts" "$r/def.tsv" "$r/corpus.md"
# G8: not inside a repository
mkdir -p "${root:?}/norepo/scripts"; cp "$r/scripts/gates/cm_za.sh" "${root:?}/norepo/scripts/"
expect G8 2 'not inside a git repository' env GIT_CEILING_DIRECTORIES="$root" bash "$engine" generate "${root:?}/norepo/scripts" "$r/def.tsv" "$r/corpus.md"
# G9: mktemp fails (TMPDIR names a directory that does not exist)
expect G9 2 'BLIND: mktemp failed' env TMPDIR="${root:?}/no/such/tmp" bash "$engine" generate "$r/scripts" "$r/def.tsv" "$r/corpus.md"
# G10/G12: git wrapper (a gate-logic double of an UNAVAILABLE git, §11.4.289(C)(2)) that fails the -z listing / the repo-wide probe
realgit="$(command -v git)"
gw="${root:?}/gitwrap"; mkdir -p "$gw"
cat > "$gw/git" <<GW
#!/usr/bin/env bash
case "\$*" in
    *"ls-files -z"*) [ "\${GW_FAIL:-}" = z ] && exit 1 ;;
    *"ls-files"*)    [ "\${GW_FAIL:-}" = probe ] && exit 1 ;;
esac
exec "$realgit" "\$@"
GW
chmod +x "$gw/git"
expect G10 2 'git ls-files. failed' env PATH="$gw:$PATH" GW_FAIL=z bash "$engine" generate "$r/scripts" "$r/def.tsv" "$r/corpus.md"
# G12 needs an EMPTY tracked subtree beside .sh files on disk: an untracked site in a fresh repository
r12="${root:?}/g12"; mkdir -p "$r12/scripts/gates" && git -C "$r12" init -q && cp "$r/scripts/gates/cm_za.sh" "$r12/scripts/gates/"
expect G12 2 'repository-wide' env PATH="$gw:$PATH" GW_FAIL=probe bash "$engine" generate "$r12/scripts" "$r/def.tsv" "$r/corpus.md"
expect G12ctl 0 'control needle licenses it' env PATH="$gw:$PATH" bash "$engine" generate "$r12/scripts" "$r/def.tsv" "$r/corpus.md"
# G11: a TRACKED path with a newline
r11="$(mkrepo g11)"; mkdir -p "$r11/scripts/tnl" && printf 'x\n' > "$r11/scripts/tnl/a"$'\n'"b.txt"; git -C "$r11" add -A >/dev/null 2>&1
expect G11 2 'holds a newline' bash "$engine" generate "$r11/scripts" "$r11/def.tsv" "$r11/corpus.md"
# N1 (gm_s5 N3-R): consecutive tracked names a.sh,b.sh; an UNTRACKED directory named "cm_a.sh<NL>scripts" holding gates/cm_b.sh declares the token
rn="${root:?}/n1"; mkdir -p "$rn/scripts/gates" && git -C "$rn" init -q
printf '#!/usr/bin/env bash\necho a\n' > "$rn/scripts/gates/cm_a.sh"; printf '#!/usr/bin/env bash\necho b\n' > "$rn/scripts/gates/cm_b.sh"
printf 'Gate `CM-ZFORGE` is named here.\n' > "$rn/corpus.md"; : > "$rn/def.tsv"
git -C "$rn" add -A >/dev/null 2>&1
fd="$rn/scripts/gates/cm_a.sh"$'\n'"scripts/gates"; mkdir -p "$fd" && printf '#!/usr/bin/env bash\nGATE="CM-ZFORGE"\n' > "$fd/cm_b.sh"
expect N1 0 '^CM-ZFORGE	UNIMPLEMENTED	' bash "$engine" generate "$rn/scripts" "$rn/def.tsv" "$rn/corpus.md"

# nongate-entries: the registry accessor (default list, and an override file whose comment/blank lines are dropped)
expect K1 0 'pointer_carrier.sh' bash "$engine" nongate-entries
printf '# c\n\nfoo/bar.sh\n' > "${root:?}/ng.list"
expect K2 0 '^foo/bar.sh$' env GATE_LEDGER_NONGATE_FILE="${root:?}/ng.list" bash "$engine" nongate-entries
expect K3 2 'BLIND: GATE_LEDGER_NONGATE_FILE' env GATE_LEDGER_NONGATE_FILE="${root:?}/nosuch" bash "$engine" nongate-entries

# G14 (mutant L258, the exact-equality arm of is_nongate): a RELATIVE impl-dir makes the hit path EQUAL the registered entry
printf 'scripts/gates/cm_za.sh\n' > "${root:?}/ng_eq.list"
expect G14 0 '^CM-ZA	UNIMPLEMENTED	' bash -c 'cd "$1" && GATE_LEDGER_NONGATE_FILE="$2" bash "$3" generate scripts "$1/def.tsv" "$1/corpus.md"' _ "$r" "${root:?}/ng_eq.list" "$engine"
expect G14ctl 0 '^CM-ZA	IMPLEMENTED	' bash -c 'cd "$1" && bash "$2" generate scripts "$1/def.tsv" "$1/corpus.md"' _ "$r" "$engine"
# G15 (mutant L396, the nested-repository arm of is_tracked): a gate TRACKED inside a nested repository is a tracked gate
r15="$(mkrepo g15)"; mkdir -p "$r15/scripts/sub/gates" && git -C "$r15/scripts/sub" init -q
printf '#!/usr/bin/env bash\nGATE="CM-ZN"\n' > "$r15/scripts/sub/gates/cm_zn.sh"; git -C "$r15/scripts/sub" add -A >/dev/null 2>&1
printf 'Gate `CM-ZN` is named here.\n' > "$r15/corpus_n.md"
expect G15 0 '^CM-ZN	IMPLEMENTED	' bash "$engine" generate "$r15/scripts" "$r15/def.tsv" "$r15/corpus_n.md"
# G15 golden-bad: the same nested site left UNTRACKED in its own repository stays UNIMPLEMENTED
r15b="$(mkrepo g15b)"; mkdir -p "$r15b/scripts/sub/gates" && git -C "$r15b/scripts/sub" init -q
printf '#!/usr/bin/env bash\nGATE="CM-ZN"\n' > "$r15b/scripts/sub/gates/cm_zn.sh"; printf 'Gate `CM-ZN` is named here.\n' > "$r15b/corpus_n.md"
expect G15b 0 '^CM-ZN	UNIMPLEMENTED	' bash "$engine" generate "$r15b/scripts" "$r15b/def.tsv" "$r15b/corpus_n.md"

# check mode
L="${root:?}/ck"; mkdir -p "$L"
printf 'CM-ZA\tIMPLEMENTED\tx\nCM-ZB\tUNIMPLEMENTED\t-\n' > "$L/ledger"; printf '1\n' > "$L/base"; printf 'CM-ZA\nCM-ZB\n' > "$L/prev"; : > "$L/rem"
expect C1a 2 'BLIND: cannot read' bash "$engine" check "$L/nosuch" "$L/base" "$L/prev"
expect C1b 2 'BLIND: cannot read' bash "$engine" check "$L/ledger" "$L/nosuch" "$L/prev"
expect C1c 2 'BLIND: cannot read' bash "$engine" check "$L/ledger" "$L/base" "$L/nosuch"
: > "$L/ledger_empty"
expect C2 2 'BLIND' bash "$engine" check "$L/ledger_empty" "$L/base" "$L/prev"
: > "$L/empty_prev"
expect C2c 2 'BLIND' bash "$engine" check "$L/ledger_empty" "$L/base" "$L/empty_prev"
printf 'many\n' > "$L/base_bad"
expect C3 1 'LEDGER-FAIL: baseline file' bash "$engine" check "$L/ledger" "$L/base_bad" "$L/prev"
printf '0\n' > "$L/base0"
expect C4 1 'LEDGER-FAIL: ratchet violated' bash "$engine" check "$L/ledger" "$L/base0" "$L/prev"
printf 'CM-ZA\tIMPLEMENTED\tx\n' > "$L/ledger_a"; printf '0\n' > "$L/base0"
expect C5 1 'LEDGER-FAIL: gate CM-ZB vanished' bash "$engine" check "$L/ledger_a" "$L/base0" "$L/prev" "$L/rem"
expect C5b 1 'LEDGER-FAIL: gate CM-ZB vanished' bash "$engine" check "$L/ledger_a" "$L/base0" "$L/prev"
printf 'CM-ZB\tx\n' > "$L/rem_zb"
expect C6 0 'LEDGER: unimplemented=0 baseline=0 fails=0' bash "$engine" check "$L/ledger_a" "$L/base0" "$L/prev" "$L/rem_zb"
expect C7 0 'LEDGER: unimplemented=1 baseline=1 fails=0' bash "$engine" check "$L/ledger" "$L/base" "$L/prev"

if [ "$fails" -eq 0 ]; then echo "RESULT: PASS (${total}/${total})"; exit 0; fi
echo "RESULT: FAIL ($fails of ${total})"; exit 1
