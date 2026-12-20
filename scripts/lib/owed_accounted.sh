#!/usr/bin/env bash
# owed_accounted.sh — shared check: is a deferred gate of an anchor accounted for (§11.4.227(A))?
#
# Source it; it defines two functions and has no side effect.
#
#   owed_accounted <OWED-id> <deferrals-tsv> <canon-block-file> <root>
#     exit 0 when EITHER
#       (a) exactly one row of <deferrals-tsv> has <OWED-id> in field 2, its field 1 is a CM-* name, and the
#           canon block names that gate as a whole token; OR
#       (b) no row has <OWED-id>, and a retirement record
#             "#   <CM-name> -> scripts/gates/<file>.sh ... (was <OWED-id>) ..."
#           exists in <deferrals-tsv>, the canon block names <CM-name>, <root>/scripts/gates/<file>.sh and its
#           paired <file>_mutation_test.sh exist, and the script names <CM-name> (all as whole tokens).
#     exit 1 otherwise (two rows, no row and no record, a record whose gate is not named or not declared).
#
#   owed_token_in <CM-name> <file>
#     exit 0 when <file> contains <CM-name> as a whole token: not preceded or followed by [A-Za-z0-9_-] (the shared
#     boundary of gate_name_boundary.sh, review round 5 F2). A name
#     outside the closed character set CM-[A-Z0-9][A-Z0-9-]* never matches (it would be a regex, not a name).
#
# Why: cm_repro_first_anchor_wired.sh and cm_state_fields_anchor_wired.sh carried byte-identical copies of
# this check (review r2 of vehicle/gates-main, F6, §11.4.251) that matched names with `grep -F`, a substring:
# a block naming only CM-FOO-BAR accounted for a deferral row CM-FOO. Test: tests/gates/test_owed_accounted_lib.sh.
# owed_token_in is also the name match of the anchor-wired gates of §11.4.295/.296/.297/.298, which used the same
# `grep -F` substring until review round 4 of vehicle/gates-main (their mutation tests carry the -WIDER/X-prefix cases).
#
# Dependencies: bash, awk, grep -E, sed. Read-only. Target shell: bash only (process substitution; §11.4.67
# parse check is `bash -n`, not `sh -n`).
# Classification: universal (§11.4.17).

# shellcheck source=gate_name_boundary.sh
. "$(dirname "${BASH_SOURCE[0]}")/gate_name_boundary.sh"

owed_token_in() {
    local name="$1" file="$2"
    case "$name" in CM-[A-Z0-9]*) ;; *) return 1 ;; esac
    case "$name" in *[!A-Z0-9-]*) return 1 ;; esac
    [ -r "$file" ] || return 1
    LC_ALL=C grep -E -q -- "$(gate_name_ere "$name")" "$file"
}

owed_accounted() {
    local o="$1" def="$2" blk="$3" root="$4" n dg cm sc oq
    [ -n "$o" ] && [ -r "$def" ] && [ -r "$blk" ] && [ -d "$root" ] || return 1
    n="$(awk -F '\t' -v o="$o" '$2 == o' "$def" | wc -l | tr -d ' ')"
    if [ "$n" = 1 ]; then
        dg="$(awk -F '\t' -v o="$o" '$2 == o { print $1; exit }' "$def")"
        owed_token_in "$dg" "$blk"
        return
    fi
    [ "$n" = 0 ] || return 1
    # The id is a literal inside the record pattern, never a regex: escape every ERE metacharacter and the
    # `/` delimiter (an unescaped `.` let a record for OWED-GATE-9X0 account for OWED-GATE-9.0; review r3).
    oq="$(printf '%s\n' "$o" | LC_ALL=C sed -e 's/[][\/.*^$|(){}?+]/\\&/g')"
    while read -r cm sc; do
        [ -n "$cm" ] && [ -n "$sc" ] || continue
        owed_token_in "$cm" "$blk" || continue
        [ -f "$root/$sc" ] && [ -f "$root/${sc%.sh}_mutation_test.sh" ] || continue
        owed_token_in "$cm" "$root/$sc" && return 0
    done < <(LC_ALL=C sed -n -E 's/^#[[:space:]]+(CM-[A-Z0-9][A-Z0-9-]*)[[:space:]]+->[[:space:]]+(scripts\/gates\/cm_[a-z0-9_]+\.sh)[[:space:]].*\(was '"$oq"'\).*$/\1 \2/p' "$def")
    return 1
}
