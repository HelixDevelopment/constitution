# CON-034 and CON-036 — deferred with transcripts (2026-12-06, worker session, HEAD 6880453a)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T17:22:00Z |
| Status | active |
| Status summary | Evidence record; header authored retroactively for §11.4.44 |


## Table of contents

- [CON-034 — "atm1217 redirect-target class: appends to /dev/stdin or "$0" are credited by the baseline-delta check"](#con-034-atm1217-redirect-target-class-appends-to-devstdin-or-0-are-credited-by-the-baseline-delta-check)
- [CON-036 — "census blind spots: (1) sed-produced jq program run later; (2) bash -c with an inner single quote inside](#con-036-census-blind-spots-1-sed-produced-jq-program-run-later-2-bash--c-with-an-inner-single-quote-inside)


Neither item was reproduced inside its 6-minute budget. Both are left OPEN (Status Queued) with the exact commands and
observations below. No closure is claimed.

## CON-034 — "atm1217 redirect-target class: appends to /dev/stdin or "$0" are credited by the baseline-delta check"

Instrument located only by inference, not confirmed: the item's own text says "the atm1217 census … baseline-delta check
… baseline-delta was ABANDONED and the whole-file check was kept". Searches run:

```
$ grep -rln 'atm1217\|ATM-1217' --include='*.py' --include='*.sh' . | grep -v '\.git/'     # -> no hits
$ grep -rln 'baseline.delta\|baseline_delta' --include='*.py' --include='*.sh' scripts/ tests/   # -> no hits
$ grep -rln 'dev/stdin' --include='*.py' --include='*.sh' scripts/ tests/
  scripts/gates/fixtures/killpg_reviewer_corpus.py
  scripts/gates/cm_agent_type_label_mutation_test.sh
  scripts/multitrack/install_agent_label_defs.sh ...
$ find . -name 'precheck_pack*' -not -path './.git/*'
  scripts/fastcycle/review/lib/precheck_pack_run.py  (2399 lines)
$ grep -n 'baseline\|dev/stdin\|redirect' scripts/fastcycle/review/lib/precheck_pack_run.py | head
  (many --baseline-repo/--baseline-ref hits; no /dev/stdin; no "baseline-delta" check)
$ grep -n 'baseline\|dev/stdin\|\$0\|delta' scripts/fastcycle/tests/check_safepath_census.py | head
  13: SIMPLE COMMAND of baseline_replay.sh (top level, $( ), backticks, <( ), subshells, ...)
  993: before line 2 (`#!/usr/bin/env -S bash -c '...; . "$0"'`).
```

The only "baseline" + "census" pairing found is `scripts/fastcycle/tests/check_safepath_census.py`, which reads
`cycle/baseline_replay.sh` and `cycle/fc_supervisor.py` and classifies SIMPLE COMMANDs. That is the most likely "atm1217
census", but the item's "baseline-delta check" is not a string in it, so the identification is UNCONFIRMED and no fix was
attempted. Next step for the owner: name the script in the item's file-scope manifest (it currently reads
"UNKNOWN: exact script path"), then the two candidate rows to test are

```
echo "touch M" >> /dev/stdin
echo "touch M" >> "$0"
```

## CON-036 — "census blind spots: (1) sed-produced jq program run later; (2) bash -c with an inner single quote inside
double quotes; (3) per-line interpreter detection; (4) literal-path alias false-disown"

Probed `scripts/gates/lib/gate_env_census.py` directly with one fixture carrying shapes (1)-(3):

```
$ cat /tmp/d/d.sh
#!/usr/bin/env bash
P=$(echo 'env | keys' | sed 's/env/jq env/')
jq -n -f <(echo "$P")
bash -c "echo 'hi'; echo $AMBIENT_DQ_CHILD"
sed -n 1p f
awk -f "$F" in; "$cmd" "$F"
$ python3 scripts/gates/lib/gate_env_census.py /tmp/d/d.sh ; echo rc=$?
.../d.sh   AMBIENT_DQ_CHILD   ambient   4
.../d.sh   F                   ambient   6
.../d.sh   cmd                 ambient   6
rc=0
```

Observations:

- (1) REPRODUCED as described: no `jq-env` row is produced for the sed-produced program — `P=$(…sed…)` then
  `jq -n -f <(echo "$P")` stays quiet. This is a data-flow gap (a program value built by a command substitution and then
  passed to `jq -f`), the same family as the documented CON-047 known false negatives, and fixing it is a change to
  `_region_owner`/`resolve_word` data flow, not a one-line rule.
- (2) NOT reproduced in this shape: `AMBIENT_DQ_CHILD` inside `bash -c "…'…'…"` IS reported (the outer shell expands it,
  which is correct coverage). A different parse bug may be meant (inner `'` confusing the quote stack for a LATER
  construct) — needs the source review that produced the item.
- (3) NOT reproduced for the quoted shape: `awk -f "$F" in; "$cmd" "$F"` reports BOTH `F` and `cmd` at line 6. Either the
  shape has been fixed since the item was filed (the file's own comments cite CON-015/CON-047 work) or the item means a
  different arrangement.
- (4) NOT probed (no concrete case given in the item).

No fix was attempted: (1) needs a design decision about how far the census follows program values, and (3) is already
green in the probed shape.
