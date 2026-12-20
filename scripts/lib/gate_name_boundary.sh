#!/usr/bin/env bash
# gate_name_boundary.sh — the ONE definition of where a CM-* gate name begins and ends (§11.4.227(A), §11.4.273).
#
# Source it; it defines one variable and one function and has no side effect.
#
#   GATE_NAME_BOUND_CLASS   the characters that may NOT touch a name on either side: [A-Za-z0-9_-].
#                           A name is a run of CM-[A-Z0-9][A-Z0-9-]* that is neither preceded nor followed by one
#                           of them (or by the start / end of the line). So `XCM-FOO`, `xCM-FOO`, `_CM-FOO`,
#                           `PRE-CM-FOO`, `CM-FOOx`, `CM-FOO_v2` and `CM-FOO-LONG` (for CM-FOO) are not CM-FOO.
#   GATE_NAME_ESCAPE_PRE    a printf / echo escape written right before a name (`\t`, `\n`, `\r`: the letter belongs to
#                           the escape, not to the name) is a boundary too: scripts/lib/critical_blocker_gate.sh
#                           writes a record as 'WV-001\tCM-NAME\t...' and the ledger counted it (measured on the real
#                           corpus, review round 5: the strict class alone dropped that site).
#   gate_name_ere <NAME>    prints the ERE (for grep -E) that finds NAME as a whole token.
#
# Three readers used three different rules before review round 5 of vehicle/gates-main (F2): the extraction regex
# (`(?<![A-Za-z0-9_-])`, no trailing rule), the gate-site grep (`[^A-Z0-9-]` both sides) and owed_token_in
# (`[^A-Z0-9-]`). They now all take the class from here: gate_ledger.sh (extraction, its wrap join, the gate-site
# grep) and owed_accounted.sh (owed_token_in). gate_ledger.sh carries an identical inline fallback for a fake
# constitution tree that holds only that one script; tests/gates/test_owed_accounted_lib.sh pins the two equal.
# Classification: universal (§11.4.17).
GATE_NAME_BOUND_CLASS='A-Za-z0-9_-'
GATE_NAME_ESCAPE_PRE='\\[nrt]'
gate_name_ere() {
    printf '(^|[^%s]|%s)%s([^%s]|$)' "$GATE_NAME_BOUND_CLASS" "$GATE_NAME_ESCAPE_PRE" "$1" "$GATE_NAME_BOUND_CLASS"
}
