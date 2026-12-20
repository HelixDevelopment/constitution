#!/usr/bin/env bash
# test_gate_ledger_wrapped_name.sh — regression test for the gate-ledger name extractor
# (scripts/gates/gate_ledger.sh, extract_names), §11.4.227(A).
#
# Defect (found 2026-12-09, gates failing on main 7d2677ed): Constitution.md wraps a gate name
# inside an indented list item, e.g.
#       `anti_bluff.sh` via targeted sed → `CM-AF-RELIABILITY-CHECK-
#       WIRED` MUST FAIL.
# The line-wrap join appended the next line WITH its leading indentation, so the token stopped at
# the spaces, the dangling dash was stripped after the prefix filter, and a phantom
# CM-AF-RELIABILITY-CHECK was counted UNIMPLEMENTED (CM-GATE-LEDGER-RATCHET: unimplemented=2 > 0).
#
# Cases (each a fresh fixture git repository under a mktemp root; nothing outside it is written):
#   W1  indented continuation line            -> the full name is IMPLEMENTED, no stem row at all
#   W2  continuation with a tab               -> same
#   W3  unwrapped name (golden-FALSE control) -> IMPLEMENTED, no stem row (must stay green)
#   W4  a genuinely unimplemented wrapped name (no gate site) -> the FULL name is UNIMPLEMENTED,
#       never silently dropped (the fix must not hide real debt)
#   P1  a gate site declares a name that is a dash-prefix of another name -> still IMPLEMENTED
#   P2  a registered deferral whose name ends in digits -> still DEFERRED
#   P3  golden-FALSE: bare stems with no gate file and no deferral stay dropped as phantoms, even
#       when a tracked carrier script mentions them in a comment (§11.4.201(7)(a))
#   P4  a new digit-ending name with no gate file and no deferral -> UNIMPLEMENTED, never dropped
#   R1  reviewer fixture (r2 RM1): an UNTRACKED cm_zq.sh never makes the dash-prefix candidate CM-ZQ
#       IMPLEMENTED (the candidate branch must apply is_tracked)
#   R2  reviewer fixture (r2 RM2): a deferral row for CM-ZQ-LONG only never makes CM-ZQ DEFERRED (the
#       candidate branch matches deferral names exactly, never as a substring)
#   R3  reviewer fixture (r2 RM4): a wildcard `CM-ZQ-*` / `CM-COVENANT-114-7-*` is stripped BEFORE the
#       prefix test: the anchor stem stays dropped, and CM-ZQ is decided by the candidate rule (a carrier
#       comment naming CM-ZQ never makes it IMPLEMENTED)
#   R4  reviewer fixture (r2 F5): a genuinely new gate CM-ZQ that is a dash-prefix of an existing
#       CM-ZQ-LONG, with no gate file and no deferral, is UNIMPLEMENTED, never silently dropped. Only an
#       anchor stem CM-...-<digits> whose <stem>-PROPAGATION is also named is dropped as a reference.
#   R5  reviewer fixture (r3 N6): CM-FOO and CM-FOO-PROPAGATION are both named and neither has a gate site
#       or a deferral -> CM-FOO is UNIMPLEMENTED, never dropped. The anchor-reference drop needs BOTH a
#       digit-ending stem AND its <stem>-PROPAGATION; a non-digit stem next to its -PROPAGATION is real debt
#       (kills GL-N, which keeps `(t + "-PROPAGATION") in _names` without the `-[0-9]+$` precondition)
#   R6  same, with a gate site for CM-FOO-PROPAGATION only -> CM-FOO is still UNIMPLEMENTED
#   R7  own mutant of round 3 (GL-K survived R1-R6): CM-ZQ and CM-ZQX are named, a tracked script with a
#       NON-canonical name (cm_zq_impl.sh) declares CM-ZQ -> CM-ZQ is IMPLEMENTED. CM-ZQ is not a dash-prefix
#       of CM-ZQX, so it is no candidate and needs no canonical file (kills `b.startswith(a)` without "-")
#   R8  own mutant of round 3 (GL-J survived R1-R6): candidate CM-ZQ (dash-prefix of CM-ZQ-LONG) whose tracked
#       canonical file cm_zq.sh is a REGISTERED non-gate (GATE_LEDGER_NONGATE_FILE) -> CM-ZQ is UNIMPLEMENTED
#       (the candidate branch must skip non-gate entries)
#   Review round 4 (the token-shape class, §11.4.276(C)). Every token-shape match in gate_ledger.sh, each with a
#   case at the boundary it guards: the wrap join (W1, W2), EXPAND and TOKEN (R11), the trailing-punctuation strip
#   (R3), the dash-prefix test (R7), the anchor-stem test `-[0-9]+$` (R9, P3, R4), the candidate file and deferral
#   lookups (R1, R2, R8), the gate-site grep (R12, R12b) and the non-candidate deferral lookup (R13):
#   R9  CM-ZQ2 and CM-ZQ2-PROPAGATION are named; CM-ZQ2 ends in a digit but has no `-<digits>` suffix, so it is no
#       anchor stem -> UNIMPLEMENTED (kills GLR1, `-[0-9]+$` -> `[0-9]+$`, which dropped it silently)
#   R10 golden-FALSE of R9: CM-ZQ-2 and CM-ZQ-2-PROPAGATION -> CM-ZQ-2 is an anchor stem, ABSENT
#   R11 a name glued behind another word (`PRE-CM-ZQP`) is no CM-* name -> ABSENT (the TOKEN and EXPAND start
#       boundary is "not after [A-Za-z0-9_-]"; `\b` admitted it after a dash)
#   R12 corpus names CM-ZQM; the only gate site declares XCM-ZQM -> UNIMPLEMENTED (leading site-grep boundary)
#   R12b corpus names CM-ZQM; the only gate site declares CM-ZQM-LONG -> UNIMPLEMENTED (trailing boundary)
#   R13 corpus names CM-ZQD (no longer name in the corpus); only a deferral row CM-ZQD-LONG -> UNIMPLEMENTED
#       (the non-candidate deferral lookup is exact, `grep -qx`)
# Every expected state also requires the name to have EXACTLY ONE ledger row (a fall-through that prints
# a second row for the same name is a defect).
# Usage: tests/gates/test_gate_ledger_wrapped_name.sh   (exit 0 all pass, 1 any fail, 2 setup error)
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
engine="${GATE_LEDGER_ENGINE:-${here}/../../scripts/gates/gate_ledger.sh}"
[ -r "$engine" ] || { echo "SETUP: engine not found: $engine" >&2; exit 2; }
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR; do unset "$_v"; done

root="$(mktemp -d)" || exit 2
# The arms list the temp roots mktemp can return here; "${HOME:?}"/.cache/* covers a TMPDIR under the
# user's cache (review r3 N8: without that arm every run under such a TMPDIR left its fixture root behind).
cleanup() { [ -n "${root:-}" ] && case "$root" in /tmp/*|/mnt/*|/var/tmp/*|"${HOME:?}"/.cache/*) rm -rf -- "${root:?}";; esac; }
trap cleanup EXIT

fails=0; total=0
# run_case <id> <corpus-text> <site-gate-or-empty> <deferral-gate-or-empty> <NAME=STATE>...
#   STATE is IMPLEMENTED, DEFERRED, UNIMPLEMENTED, or ABSENT (no row at all).
#   Optional, set for one call only: CASE_UNTRACKED_SITE=<gate name> writes cm_<name>.sh AFTER `git add`
#   (an untracked file); CASE_CARRIER_EXTRA=<text> appends one more comment line to the carrier script;
#   CASE_SITE_FILE=<file name> names the site's script instead of cm_<name>.sh; CASE_NONGATE=<path suffix>
#   registers one non-gate entry through GATE_LEDGER_NONGATE_FILE; CASE_ALIAS=<alias TAB canonical> writes one
#   scripts/gates/gate_ledger_aliases.tsv row (review gm_s2 GL2).
run_case() {
    local id="$1" text="$2" site="$3" defer="$4"; shift 4
    local d="${root:?}/${id}"
    total=$((total + 1))
    mkdir -p "$d/scripts/gates" || return 2
    git -C "$d" init -q || return 2
    # A carrier: a tracked script that only MENTIONS names in a comment (it declares no gate).
    printf '#!/usr/bin/env bash\n# prose: CM-COVENANT-114-239 and CM-AF-UI-DRIVEN are stems, not gates\n# %s\necho unrelated\n' "${CASE_CARRIER_EXTRA:-}" > "$d/scripts/gates/unrelated.sh"
    if [ -n "$site" ]; then
        local fn; fn="${CASE_SITE_FILE:-cm_$(printf '%s' "${site#CM-}" | tr 'A-Z-' 'a-z_').sh}"
        printf '#!/usr/bin/env bash\nGATE="%s"\necho "$GATE"\n' "$site" > "$d/scripts/gates/${fn}"
    fi
    if [ -n "$defer" ]; then printf '%s\tOWED-GATE-999\tfixture\n' "$defer"; fi > "$d/scripts/gates/gate_ledger_deferrals.tsv"
    printf '%b' "$text" > "$d/Constitution.md"
    if [ -n "${CASE_ALIAS:-}" ]; then printf '%s\n' "$CASE_ALIAS" > "$d/scripts/gates/gate_ledger_aliases.tsv"; fi
    if [ -n "${CASE_TRACKED_NL:-}" ]; then mkdir -p "$d/scripts/tnl" && printf 'x\n' > "$d/scripts/tnl/a"$'\n'"b.txt" || return 2; fi
    git -C "$d" add -A >/dev/null 2>&1 || return 2
    if [ -n "${CASE_NL_FORGE:-}" ]; then
        # an UNTRACKED directory whose name holds a newline followed by the absolute path of a TRACKED file that never
        # names the token (review gm_s4 N3): under a newline-split grep list that second line is a "tracked hit"
        local fd; fd="$d/scripts/u"$'\n'"$d/scripts/gates"
        mkdir -p "$fd" && printf '#!/usr/bin/env bash\nGATE="%s"\necho "$GATE"\n' "$CASE_NL_FORGE" > "$fd/unrelated.sh" || return 2
    fi
    if [ -n "${CASE_UNTRACKED_SITE:-}" ]; then
        local ufn; ufn="cm_$(printf '%s' "${CASE_UNTRACKED_SITE#CM-}" | tr 'A-Z-' 'a-z_').sh"
        printf '#!/usr/bin/env bash\nGATE="%s"\necho "$GATE"\n' "$CASE_UNTRACKED_SITE" > "$d/scripts/gates/${ufn}"
    fi
    local out ok=1 a name state
    if [ -n "${CASE_NONGATE:-}" ]; then
        printf '%s\n' "$CASE_NONGATE" > "$d/nongate.list"
        out="$(GATE_LEDGER_NONGATE_FILE="$d/nongate.list" bash "$engine" generate "$d/scripts" "$d/scripts/gates/gate_ledger_deferrals.tsv" "$d/Constitution.md" 2>&1)"
    else
        out="$(bash "$engine" generate "$d/scripts" "$d/scripts/gates/gate_ledger_deferrals.tsv" "$d/Constitution.md" 2>&1)"
    fi
    for a in "$@"; do
        name="${a%%=*}"; state="${a#*=}"
        if [ "$name" = BLIND ]; then   # BLIND=PRESENT: the engine refused (a BLIND message) rather than answering
            printf '%s\n' "$out" | grep -q 'BLIND' || ok=0
        elif [ "$state" = ABSENT ]; then
            printf '%s\n' "$out" | grep -qP "^\Q${name}\E\t" && ok=0
        else
            printf '%s\n' "$out" | grep -qP "^\Q${name}\E\t${state}\t" || ok=0
            [ "$(printf '%s\n' "$out" | grep -cP "^\Q${name}\E\t")" = 1 ] || ok=0
        fi
    done
    if [ "$ok" = 1 ]; then echo "PASS $id"; else echo "FAIL $id — expected $* — ledger was:"; printf '    %s\n' "$out"; fails=$((fails+1)); fi
}

W='- Rename it via sed → `CM-FOO-BAR-'
run_case W1 "${W}\n  WIRED\` MUST FAIL.\n" CM-FOO-BAR-WIRED '' CM-FOO-BAR-WIRED=IMPLEMENTED CM-FOO-BAR=ABSENT
run_case W2 "${W}\n\tWIRED\` MUST FAIL.\n" CM-FOO-BAR-WIRED '' CM-FOO-BAR-WIRED=IMPLEMENTED CM-FOO-BAR=ABSENT
run_case W3 '- Rename it via sed → `CM-FOO-BAR-WIRED` MUST FAIL.\n' CM-FOO-BAR-WIRED '' CM-FOO-BAR-WIRED=IMPLEMENTED CM-FOO-BAR=ABSENT
run_case W4 "${W}\n  WIRED\` MUST FAIL.\n" '' '' CM-FOO-BAR-WIRED=UNIMPLEMENTED CM-FOO-BAR=ABSENT
# P1: a real gate whose name is a dash-prefix of ANOTHER gate name (CM-CLOSURE vs
#     CM-CLOSURE-VOCAB-TYPE-AWARE) is still a gate when a gate site declares it.
run_case P1 'Gate `CM-CLOSURE` exists. Also `CM-CLOSURE-VOCAB-TYPE-AWARE`.\n' CM-CLOSURE '' CM-CLOSURE=IMPLEMENTED CM-CLOSURE-VOCAB-TYPE-AWARE=UNIMPLEMENTED
# P2: a registered deferral whose name ends in digits (CM-EVIDENCE-LAYER-MATCH-108) is a gate name.
run_case P2 'Gates `CM-NO-NARRATIVE-ONLY-PASS` + `CM-EVIDENCE-LAYER-MATCH-108` + paired mutations.\n' '' CM-EVIDENCE-LAYER-MATCH-108 CM-EVIDENCE-LAYER-MATCH-108=DEFERRED
# P3 (golden-FALSE for P1/P2): an anchor stem (CM-...-<digits>) whose -PROPAGATION name is also written
#     stays a dropped reference, although unrelated.sh (a carrier) mentions it; a NON-anchor prefix such as
#     CM-AF-UI-DRIVEN is never made IMPLEMENTED by that carrier mention. Since review r2 (F5) such a prefix
#     is UNIMPLEMENTED (visible), no longer dropped: a silent drop hid real debt (R4).
run_case P3 'Gates CM-COVENANT-114-239 through CM-COVENANT-114-254; `CM-COVENANT-114-239-PROPAGATION`, `CM-COVENANT-114-254-PROPAGATION`; `CM-AF-UI-DRIVEN-VIDEO-COVERAGE` and `CM-AF-UI-DRIVEN`.\n' '' '' CM-COVENANT-114-239=ABSENT CM-COVENANT-114-254=ABSENT CM-AF-UI-DRIVEN=UNIMPLEMENTED CM-AF-UI-DRIVEN-VIDEO-COVERAGE=UNIMPLEMENTED
# P4: a NEW name ending in digits with no gate file and no deferral is real debt: it is counted
#     UNIMPLEMENTED, never dropped as an "anchor reference" (the hole the ratchet's own paired
#     mutation T2 exposed: its probe name ends in a pid and was silently ignored).
run_case P4 'New gate `CM-BRAND-NEW-CHECK-2528217` is named here.\n' '' '' CM-BRAND-NEW-CHECK-2528217=UNIMPLEMENTED
# R1-R4: reviewer fixtures of review round 2 (2026-12-15), adopted; R1-R3 kill RM1, RM2, RM4.
ZQ='Gates `CM-ZQ` and `CM-ZQ-LONG` are named here.\n'
CASE_UNTRACKED_SITE=CM-ZQ run_case R1 "$ZQ" CM-ZQ-LONG '' CM-ZQ=UNIMPLEMENTED CM-ZQ-LONG=IMPLEMENTED
run_case R2 "$ZQ" '' CM-ZQ-LONG CM-ZQ=UNIMPLEMENTED CM-ZQ-LONG=DEFERRED
CASE_CARRIER_EXTRA='CM-ZQ is mentioned by this carrier only' run_case R3 'Wildcards `CM-ZQ-*` and `CM-COVENANT-114-7-*`; gates `CM-ZQ-LONG` and `CM-COVENANT-114-7-PROPAGATION`.\n' CM-ZQ-LONG '' CM-ZQ=UNIMPLEMENTED CM-COVENANT-114-7=ABSENT CM-ZQ-LONG=IMPLEMENTED
# R4 also pins the anchor rule's second half: a digit-ending prefix (CM-ZQ-9) whose <stem>-PROPAGATION is
# NOT named is not an anchor reference, so it is UNIMPLEMENTED too.
run_case R4 'Gates `CM-ZQ`, `CM-ZQ-LONG`, `CM-ZQ-9` and `CM-ZQ-9-LONG` are named here.\n' CM-ZQ-LONG '' CM-ZQ=UNIMPLEMENTED CM-ZQ-LONG=IMPLEMENTED CM-ZQ-9=UNIMPLEMENTED CM-ZQ-9-LONG=UNIMPLEMENTED
# R5-R6: reviewer fixture of review round 3 (N6), adopted; kills GL-N.
run_case R5 'Gates `CM-FOO` and `CM-FOO-PROPAGATION` are named here.\n' '' '' CM-FOO=UNIMPLEMENTED CM-FOO-PROPAGATION=UNIMPLEMENTED
run_case R6 'Gates `CM-FOO` and `CM-FOO-PROPAGATION` are named here.\n' CM-FOO-PROPAGATION '' CM-FOO=UNIMPLEMENTED CM-FOO-PROPAGATION=IMPLEMENTED
# R7-R8: own mutants of review round 3 (GL-K, GL-J), adopted.
CASE_SITE_FILE=cm_zq_impl.sh run_case R7 'Gates `CM-ZQ` and `CM-ZQX` are named here.\n' CM-ZQ '' CM-ZQ=IMPLEMENTED CM-ZQX=UNIMPLEMENTED
CASE_NONGATE=gates/cm_zq.sh run_case R8 "$ZQ" CM-ZQ '' CM-ZQ=UNIMPLEMENTED CM-ZQ-LONG=UNIMPLEMENTED
# R9-R13: review round 4, the token-shape class (see the header).
run_case R9 'Gates `CM-ZQ2` and `CM-ZQ2-PROPAGATION` are named here.\n' '' '' CM-ZQ2=UNIMPLEMENTED CM-ZQ2-PROPAGATION=UNIMPLEMENTED
run_case R10 'Gates `CM-ZQ-2` and `CM-ZQ-2-PROPAGATION` are named here.\n' '' '' CM-ZQ-2=ABSENT CM-ZQ-2-PROPAGATION=UNIMPLEMENTED
run_case R11 'Prose `PRE-CM-ZQP` and `PRE-CM-ZQP-1/2-X` and the gate `CM-ZQR` are written here.\n' '' '' CM-ZQP=ABSENT CM-ZQP-1-X=ABSENT CM-ZQR=UNIMPLEMENTED
CASE_SITE_FILE=cm_zqm_impl.sh run_case R12 'Gate `CM-ZQM` is named here.\n' XCM-ZQM '' CM-ZQM=UNIMPLEMENTED
CASE_SITE_FILE=cm_zqm_impl.sh run_case R12b 'Gate `CM-ZQM` is named here.\n' CM-ZQM-LONG '' CM-ZQM=UNIMPLEMENTED
run_case R13 'Gate `CM-ZQD` is named here.\n' '' CM-ZQD-LONG CM-ZQD=UNIMPLEMENTED
# L2/L2c (review gm_s2 GL2): the alias fold's canonical-name lookup is byte-wise under every locale. The corpus names
# CM-ZQM-ALIAS; the alias row maps it to CM-ZQM; the only declaration of CM-ZQM is glued behind a non-ASCII letter
# (`éCM-ZQM`), a boundary by bytes -> IMPLEMENTED (alias->) under C and under en_US.UTF-8 alike.
for _loc in C en_US.UTF-8; do
    LC_ALL="$_loc" CASE_SITE_FILE=cm_zqm_alias.sh CASE_ALIAS="$(printf 'CM-ZQM-ALIAS\tCM-ZQM')" run_case "L2_${_loc%%.*}" 'Gate `CM-ZQM-ALIAS` is named here.\n' 'éCM-ZQM' '' CM-ZQM-ALIAS=IMPLEMENTED
done

# Review round 5 (F1 and F2, the join and boundary class). Join: a line that ends in a name HELD and joined to the next
# line only when that line starts with [A-Z0-9] and not `CM-`; the name must start at a boundary. Boundary: ONE class
# (scripts/lib/gate_name_boundary.sh, no [A-Za-z0-9_-] on either side) for the extraction, the join and the site grep.
#   J1 `PRE-CM-ZQX-` ends in no name: the next line's CM-ZQR is its own name (reviewer V4b; it vanished before)
#   J1b `xCM-ZQX-` and `_CM-ZQY-` likewise
#   J2 a name that ends in a dash followed by a line that starts with `CM-` is two names
#   J3 followed by prose in lowercase: the name stays, nothing is glued to it
#   J4 a chain of wraps (indented, each ending in a dash) is one name
#   J5 a blank line stops the join
#   J6 the name ends the file with no newline
#   J7 the continuation starts with a digit
#   J8 golden-FALSE of J1: the same wrap with a boundary before the name joins (W1 shape, prose before it)
#   B1..B4 a gate site that holds `x_CM-ZQM`, `xCM-ZQM`, `CM-ZQMx`, `CM-ZQM_v2` is no site of CM-ZQM (reviewer R5/R6)
#   B5 a corpus name followed by a letter or underscore is no name; B6 golden-FALSE: in parentheses it is one
run_case J1 'Prose PRE-CM-ZQX-\nCM-ZQR is a gate.\n' '' '' CM-ZQR=UNIMPLEMENTED CM-ZQX=ABSENT CM-ZQX-CM-ZQR=ABSENT
run_case J1b 'Prose xCM-ZQX-\nCM-ZQR and _CM-ZQY-\nCM-ZQS here.\n' '' '' CM-ZQR=UNIMPLEMENTED CM-ZQS=UNIMPLEMENTED CM-ZQX=ABSENT CM-ZQY=ABSENT
run_case J2 'Gate CM-ZQX-\nCM-ZQR next.\n' '' '' CM-ZQX=UNIMPLEMENTED CM-ZQR=UNIMPLEMENTED CM-ZQX-CM-ZQR=ABSENT
run_case J3 'Gate CM-ZQX-\nand then prose.\n' '' '' CM-ZQX=UNIMPLEMENTED CM-ZQX-AND=ABSENT
run_case J4 'Gate CM-ZQA-\n  ZQB-\n\tZQC ok\n' '' '' CM-ZQA-ZQB-ZQC=UNIMPLEMENTED CM-ZQA=ABSENT CM-ZQA-ZQB=ABSENT
run_case J5 'Gate CM-ZQX-\n\nCM-ZQR here.\n' '' '' CM-ZQX=UNIMPLEMENTED CM-ZQR=UNIMPLEMENTED
run_case J6 'Gate CM-ZQX-' '' '' CM-ZQX=UNIMPLEMENTED
run_case J7 'Gate CM-ZQ-\n7-LONG end\n' '' '' CM-ZQ-7-LONG=UNIMPLEMENTED CM-ZQ=ABSENT
run_case J8 'Prose `CM-ZQX-\n  WIRED` end\n' CM-ZQX-WIRED '' CM-ZQX-WIRED=IMPLEMENTED CM-ZQX=ABSENT
CASE_SITE_FILE=cm_zqm_impl.sh run_case B1 'Gate `CM-ZQM` is named here.\n' x_CM-ZQM '' CM-ZQM=UNIMPLEMENTED
CASE_SITE_FILE=cm_zqm_impl.sh run_case B2 'Gate `CM-ZQM` is named here.\n' xCM-ZQM '' CM-ZQM=UNIMPLEMENTED
CASE_SITE_FILE=cm_zqm_impl.sh run_case B3 'Gate `CM-ZQM` is named here.\n' CM-ZQMx '' CM-ZQM=UNIMPLEMENTED
CASE_SITE_FILE=cm_zqm_impl.sh run_case B4 'Gate `CM-ZQM` is named here.\n' CM-ZQM_v2 '' CM-ZQM=UNIMPLEMENTED
CASE_SITE_FILE=cm_zqm_impl.sh run_case B4b 'Gate `CM-ZQM` is named here.\n' CM-ZQM '' CM-ZQM=IMPLEMENTED
# B7: a printf escape right before the name is a boundary (scripts/lib/critical_blocker_gate.sh writes 'WV-001\tCM-NAME');
# B8: the same in the corpus; B9: ... and a wrapped name behind it joins.
CASE_SITE_FILE=cm_zqm_impl.sh run_case B7 'Gate `CM-ZQM` is named here.\n' 'WV-001\tCM-ZQM\tx' '' CM-ZQM=IMPLEMENTED
run_case B8 'Row WV-001\\tCM-ZQN\\tx names it.\n' '' '' CM-ZQN=UNIMPLEMENTED
run_case B9 'Row WV-001\\tCM-ZQN-\n  WIRED ok\n' '' '' CM-ZQN-WIRED=UNIMPLEMENTED CM-ZQN=ABSENT
run_case B5 'Gates CM-ZQMx and CM-ZQN_v2 and xCM-ZQO are written here.\n' '' '' CM-ZQM=ABSENT CM-ZQMX=ABSENT CM-ZQN=ABSENT CM-ZQO=ABSENT
run_case B6 'See (CM-ZQM), then CM-ZQN. And "CM-ZQO".\n' '' '' CM-ZQM=UNIMPLEMENTED CM-ZQN=UNIMPLEMENTED CM-ZQO=UNIMPLEMENTED
# L1 (review gm_s1 G4, kills GL1: the gate-site grep without LC_ALL=C): a non-ASCII letter next to the name is a boundary BY BYTES
# (the boundary class is ASCII); under a UTF-8 locale a locale-dependent grep would read it as a name character and miss the site.
CASE_SITE_FILE=cm_zqm_impl.sh LC_ALL=en_US.UTF-8 run_case L1 'Gate `CM-ZQM` is named here.\n' 'éCM-ZQM' '' CM-ZQM=IMPLEMENTED
CASE_SITE_FILE=cm_zqm_impl.sh LC_ALL=C run_case L1c 'Gate `CM-ZQM` is named here.\n' 'éCM-ZQM' '' CM-ZQM=IMPLEMENTED
# B10: a numeric-variant group followed by a class character is no expansion (the TOKEN boundary applies to EXPAND too:
# review r5 own mutant GLM7); B10g golden-FALSE: the same group followed by a boundary expands.
run_case B10 'Gate CM-ZQ-1/2-ENDx here.\n' '' '' CM-ZQ-1=UNIMPLEMENTED CM-ZQ-1-END=ABSENT CM-ZQ-2-END=ABSENT
run_case B10g 'Gate CM-ZQ-1/2-END here.\n' '' '' CM-ZQ-1-END=UNIMPLEMENTED CM-ZQ-2-END=UNIMPLEMENTED
# Recorded EQUIVALENT (review r5, own mutant GLM3: ends_name without the start boundary): a held line that the
# boundary would not hold only changes WHICH lines are joined, and the TOKEN/EXPAND extraction that reads the joined
# text applies the same start boundary, so no name is gained or lost; J1/J1b pin the guard that does matter (a CM- start).

# Review gm_s3 F2: every grep of the ledger engine is byte-wise (LC_ALL=C), the tracked set is read NUL-separated, and the alias fold
# applies the primary pass filters. F2a/F2a-en: a site whose line holds an INVALID UTF-8 byte before the name (a lone 0xE9) is a site under
# C and under en_US.UTF-8 alike (a locale grep would call the file binary). F2b: a tracked non-ASCII FILE NAME is a tracked gate file
# (a quoted path from `ls-files` without -z and core.quotePath=false would never match). F2c: an alias is NOT credited by an UNTRACKED
# declaration of the canonical name; F2d: nor by a registered non-gate file; F2e golden-FALSE: a tracked declaration credits it.
for _loc in C en_US.UTF-8; do
    LC_ALL="$_loc" CASE_SITE_FILE=cm_zqm_bad.sh run_case "F2a_${_loc%%.*}" 'Gate `CM-ZQM` is named here.\n' "$(printf '\351')CM-ZQM" '' CM-ZQM=IMPLEMENTED
    LC_ALL="$_loc" CASE_SITE_FILE="cm_zqm_$(printf '\351').sh" run_case "F2f_${_loc%%.*}" 'Gate `CM-ZQM` is named here.\n' CM-ZQM '' CM-ZQM=IMPLEMENTED   # a non-UTF-8 FILE NAME: the filter greps run on it too
    LC_ALL="$_loc" CASE_SITE_FILE="cm_zqm_$(printf '\303\251').sh" run_case "F2b_${_loc%%.*}" 'Gate `CM-ZQM` is named here.\n' CM-ZQM '' CM-ZQM=IMPLEMENTED
done
CASE_UNTRACKED_SITE=CM-ZQM CASE_ALIAS="$(printf 'CM-ZQM-ALIAS\tCM-ZQM')" run_case F2c 'Gate `CM-ZQM-ALIAS` is named here.\n' '' '' CM-ZQM-ALIAS=UNIMPLEMENTED
CASE_NONGATE=gates/cm_zqm_alias.sh CASE_SITE_FILE=cm_zqm_alias.sh CASE_ALIAS="$(printf 'CM-ZQM-ALIAS\tCM-ZQM')" run_case F2d 'Gate `CM-ZQM-ALIAS` is named here.\n' CM-ZQM '' CM-ZQM-ALIAS=UNIMPLEMENTED
CASE_SITE_FILE=cm_zqm_alias.sh CASE_ALIAS="$(printf 'CM-ZQM-ALIAS\tCM-ZQM')" run_case F2e 'Gate `CM-ZQM-ALIAS` is named here.\n' CM-ZQM '' CM-ZQM-ALIAS=IMPLEMENTED
# Review gm_s4 F2-M / N3: the survivors of the reviewer's mutants Ma and Mb, and the newline phantom.
# F2g (kills Ma, the newline BLIND check deleted): a TRACKED path holding a newline makes the tracked set unlistable; the engine must
# refuse (BLIND), and an untracked cm_zph.sh declaring CM-ZPH must not be credited meanwhile. F2g-ctl golden-FALSE: the same fixture
# without the newline path credits nothing either (untracked) but does not refuse.
CASE_TRACKED_NL=1 CASE_UNTRACKED_SITE=CM-ZPH run_case F2g 'Gate `CM-ZPH` is named here.\n' '' '' BLIND=PRESENT CM-ZPH=ABSENT
CASE_UNTRACKED_SITE=CM-ZPH run_case F2g_ctl 'Gate `CM-ZPH` is named here.\n' '' '' CM-ZPH=UNIMPLEMENTED
# F2h (kills Mb, the alias fold's _mutation_test filter dropped): the canonical name is declared ONLY inside a mutation test.
CASE_SITE_FILE=cm_zal_mutation_test.sh CASE_ALIAS="$(printf 'CM-ZAL2\tCM-ZAL')" run_case F2h 'Gate `CM-ZAL2` is named here.\n' CM-ZAL '' CM-ZAL2=UNIMPLEMENTED
CASE_SITE_FILE=cm_zal.sh CASE_ALIAS="$(printf 'CM-ZAL2\tCM-ZAL')" run_case F2h_ctl 'Gate `CM-ZAL2` is named here.\n' CM-ZAL '' CM-ZAL2=IMPLEMENTED
# F2h2 (kills Mb1, the PRIMARY pass's _mutation_test filter dropped): the gate itself is declared ONLY inside a mutation test.
CASE_SITE_FILE=cm_zpr_mutation_test.sh run_case F2h2 'Gate `CM-ZPR` is named here.\n' CM-ZPR '' CM-ZPR=UNIMPLEMENTED
CASE_SITE_FILE=cm_zpr.sh run_case F2h2_ctl 'Gate `CM-ZPR` is named here.\n' CM-ZPR '' CM-ZPR=IMPLEMENTED
# F2i (N3, kills the newline-split hit list): the forging path of the reviewer's probe; CM-ZFORGE has no implementation.
CASE_NL_FORGE=CM-ZFORGE run_case F2i 'Gates `CM-ZQA` and `CM-ZFORGE` are named here.\n' CM-ZQA '' CM-ZQA=IMPLEMENTED CM-ZFORGE=UNIMPLEMENTED
CASE_NL_FORGE=CM-ZFORGE run_case F2j 'Gates `CM-ZFORGE-ALIAS` and `CM-ZQA` are named here.\n' CM-ZQA '' CM-ZQA=IMPLEMENTED CM-ZFORGE-ALIAS=UNIMPLEMENTED
CASE_NL_FORGE=CM-ZFORGE CASE_ALIAS="$(printf 'CM-ZFORGE-ALIAS\tCM-ZFORGE')" run_case F2k 'Gates `CM-ZFORGE-ALIAS` and `CM-ZQA` are named here.\n' CM-ZQA '' CM-ZQA=IMPLEMENTED CM-ZFORGE-ALIAS=UNIMPLEMENTED

if [ "$fails" -eq 0 ]; then echo "RESULT: PASS (${total}/${total})"; exit 0; fi
echo "RESULT: FAIL ($fails of ${total})"; exit 1
