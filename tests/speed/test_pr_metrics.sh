#!/usr/bin/env bash
# tests/speed/test_pr_metrics.sh -- WP-S0 acceptance for scripts/speed/pr_metrics.py.
# Golden fixture repo with known numbers, negative control (mixed twin+source commit is not
# twin-only), UNKNOWN-not-zero, closed event set, journal outside the tree, BLIND on empty range,
# baseline hash check, and a reproduction on the real history (SKIP when that history is absent).
# Override the program under test with PR_METRICS=<path> (used by the mutation test).
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
PM="${PR_METRICS:-$ROOT/scripts/speed/pr_metrics.py}"
BASELINE="$ROOT/config/speed_baseline_2026_12.json"
SCR_BASE="${SPEED_S0_SCRATCH:-${TMPDIR:-/tmp}/speed_s0}"
mkdir -p "${SCR_BASE:?}"
W="$(mktemp -d "${SCR_BASE:?}/t.XXXXXX")" || exit 2
case "$W" in "${SCR_BASE:?}"/t.*) ;; *) echo "bad scratch"; exit 2;; esac
trap 'rm -rf -- "${W:?}"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS: $1"; }
bad() { fail=$((fail+1)); echo "FAIL: $1"; }
eq()  { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected '$3', got '$2')"; fi; }
py()  { python3 -I "$PM" "$@"; }

# ---- fixture: PR1 = twin-only + mixed + base merge + source; PR2 = one source commit
R="$W/repo"; git init -q -b main "$R" && cd "$R" || exit 2
git config user.email t@example.invalid; git config user.name t
cm() { GIT_AUTHOR_DATE="$1" GIT_COMMITTER_DATE="${3:-$1}" git commit -q -m "$2"; }
echo base > base.txt; git add .; cm "2026-01-01T00:00:00Z" base
git checkout -q -b pr1
echo a > a.html; echo b > b.pdf; git add .; cm "2026-01-02T00:00:00Z" "twin only" "2026-01-02T06:30:00Z"
echo m > m.html; echo s > s.sh; git add .; cm "2026-01-02T01:00:00Z" "mixed twin and source"
git checkout -q main; echo x > other.txt; git add .; cm "2026-01-02T02:00:00Z" "main moves"
git checkout -q pr1
GIT_AUTHOR_DATE="2026-01-02T03:00:00Z" GIT_COMMITTER_DATE="2026-01-02T03:00:00Z" git merge -q --no-edit main
echo c > c.sh; git add .; cm "2026-01-02T04:00:00Z" "source only"
git checkout -q main
GIT_AUTHOR_DATE="2026-01-02T10:00:00Z" GIT_COMMITTER_DATE="2026-01-02T10:00:00Z" git merge -q --no-ff -m "Merge pull request #1 from x/pr1" pr1
git checkout -q -b pr2; echo d > d.sh; git add .; cm "2026-01-03T00:00:00Z" "pr2 source"
git checkout -q main
GIT_AUTHOR_DATE="2026-01-03T02:00:00Z" GIT_COMMITTER_DATE="2026-01-03T02:00:00Z" git merge -q --no-ff -m "Merge pull request #2 from x/pr2" pr2
cd "$ROOT" || exit 2

rep() { py report --repo "$R" --ref main --json "$@"; }
# eval only on this test's own JSON output with literal expressions (test-local helper)
jq1() { python3 -I -c "import json,sys;d=json.load(sys.stdin);print(eval(sys.argv[1]))" "$1"; }

OUT="$(rep)"
eq "golden: merged PRs"            "$(echo "$OUT" | jq1 "d['summary']['merged_prs']")" 2
eq "golden: non-merge commits"     "$(echo "$OUT" | jq1 "d['summary']['non_merge_commits']")" 4
eq "golden: base merge commits"    "$(echo "$OUT" | jq1 "d['summary']['merge_commits']")" 1
eq "golden: twin-only commits"     "$(echo "$OUT" | jq1 "d['summary']['twin_only_commits']")" 1
eq "golden: twin-touching commits" "$(echo "$OUT" | jq1 "d['summary']['twin_touch_commits']")" 2
eq "golden: PR1 wall hours"        "$(echo "$OUT" | jq1 "d['per_pr']['1']['wall_h']")" 10.0
eq "golden: PR2 wall hours"        "$(echo "$OUT" | jq1 "d['per_pr']['2']['wall_h']")" 2.0
eq "golden: median wall"           "$(echo "$OUT" | jq1 "d['summary']['wall_h_median']")" 6.0
# negative control: the mixed commit (twin + source) must NOT count as twin-only (PR1 has exactly 1)
eq "negative control: mixed commit not twin-only" "$(echo "$OUT" | jq1 "d['per_pr']['1']['twin_only_commits']")" 1
# missing events print UNKNOWN, never 0
eq "no journal: harness UNKNOWN"    "$(echo "$OUT" | jq1 "d['summary']['harness_h_total']")" UNKNOWN
eq "no journal: per-PR fix UNKNOWN" "$(echo "$OUT" | jq1 "d['per_pr']['1']['fix_h']")" UNKNOWN

# ---- record + journal
J="$W/journal/events.jsonl"
rc() { py record --journal "$J" --pr 1 --item CON-PENDING-X --round 1 --head abc "$@"; }
rc --event harness_start --t 2026-01-02T05:00:00Z >/dev/null; rc --event harness_end --t 2026-01-02T07:00:00Z >/dev/null
rc --event review_start --t 2026-01-02T07:00:00Z >/dev/null;  rc --event review_end --t 2026-01-02T08:00:00Z >/dev/null
rc --event queue_wait --seconds 1800 >/dev/null
eq "journal appended 5 lines" "$(wc -l < "$J")" 5
OUT2="$(rep --journal "$J")"
eq "journal: harness hours"   "$(echo "$OUT2" | jq1 "d['per_pr']['1']['harness_h']")" 2.0
eq "journal: review hours"    "$(echo "$OUT2" | jq1 "d['per_pr']['1']['review_h']")" 1.0
eq "journal: queue hours"     "$(echo "$OUT2" | jq1 "d['per_pr']['1']['queue_h']")" 0.5
eq "journal: unrecorded fix stays UNKNOWN" "$(echo "$OUT2" | jq1 "d['per_pr']['1']['fix_h']")" UNKNOWN
eq "journal: other PR queue stays UNKNOWN" "$(echo "$OUT2" | jq1 "d['per_pr']['2']['queue_h']")" UNKNOWN
eq "journal: other PR stays UNKNOWN" "$(echo "$OUT2" | jq1 "d['per_pr']['2']['harness_h']")" UNKNOWN
rc --event not_an_event >/dev/null 2>&1; eq "record: event outside closed set refused" "$?" 2
eq "record: refused event wrote nothing" "$(wc -l < "$J")" 5
py record --journal "$R/inside.jsonl" --pr 1 --item X --round 1 --head h --event merged >/dev/null 2>&1
eq "record: journal inside work tree refused" "$?" 2
[ ! -e "$R/inside.jsonl" ] && ok "record: nothing written inside the tree" || bad "record: file written inside the tree"
rc --event queue_wait >/dev/null 2>&1; eq "record: queue_wait without seconds refused" "$?" 2

# ---- BLIND on an empty range (never "0 PRs")
py report --repo "$R" --ref main --pr-min 500 --pr-max 600 >/dev/null 2>&1
eq "empty PR range is BLIND (exit 2)" "$?" 2

# ---- reviews dir: one definition of rounds and verdict
mkdir -p "$W/rv/pr1"; printf 'Verdict: NO-GO\nx\n' > "$W/rv/pr1/report1.md"; printf 'Review\nverdict: GO-with-follow-ups\n' > "$W/rv/pr1/report2.md"
OUT3="$(rep --reviews-dir "$W/rv")"
eq "reviews: rounds = report files" "$(echo "$OUT3" | jq1 "d['per_pr']['1']['review_rounds']")" 2
eq "reviews: NO-GO counted once"    "$(echo "$OUT3" | jq1 "d['per_pr']['1']['review_no_go']")" 1
eq "reviews: PR without dir UNKNOWN" "$(echo "$OUT3" | jq1 "d['per_pr']['2']['review_rounds']")" UNKNOWN

# ---- compare + baseline integrity
rep > "$W/cur.json"
python3 -I - "$W" <<'PY'
import hashlib, json, sys
w = sys.argv[1]
sha = lambda x: hashlib.sha256(json.dumps(x, sort_keys=True, separators=(",", ":")).encode()).hexdigest()
META = {"schema": 1, "name": "t", "frozen": "x", "pr_range": [1, 2], "source_ref": "r", "source_hashes": {"a": "sha256:1"}}
def mk(name, v, **over):
    d = dict(META); d.update({"values": v, "values_sha256": sha(v), "meta_sha256": sha(META)}); d.update(over)
    json.dump(d, open(w + "/" + name + ".json", "w"))
v = {"merge_commits": 1, "wall_h_median": 6.0}
mk("base_ok", v)
mk("base_bad", v, values_sha256="0" * 64)
mk("base_better", {"merge_commits": 0, "wall_h_median": 6.0}, values_sha256=sha({"merge_commits": 0, "wall_h_median": 6.0}))
mk("base_wall", {"wall_h_median": 1.0})
mk("base_meta_ref", v, source_ref="other")
mk("base_meta_range", v, pr_range=[1, 3])
mk("base_meta_hashes", v, source_hashes={"a": "sha256:2"})
mk("base_empty", {}, values_sha256=sha({}))
mk("base_nolower", {"twin_touch_commits": 2})
mk("base_extra", {"merge_commits": 1, "twin_touch_commits": 2})
mk("base_q_ok", v, quoted={"x": 1}, quoted_sha256=sha({"x": 1}))
mk("base_q_missing", v, quoted_sha256=sha({"x": 1}))
mk("base_q_edit", v, quoted={"x": 2}, quoted_sha256=sha({"x": 1}))
mk("base_nometa", v, meta_sha256=None)
PY
py compare --baseline "$W/base_ok.json" --current "$W/cur.json" >/dev/null 2>&1;     eq "compare: equal is no regression" "$?" 0
py compare --baseline "$W/base_bad.json" --current "$W/cur.json" >/dev/null 2>&1;    eq "compare: hash mismatch refused"   "$?" 1
py compare --baseline "$W/base_better.json" --current "$W/cur.json" >/dev/null 2>&1; eq "compare: worse than baseline flagged" "$?" 1
py compare --baseline "$W/none.json" --current "$W/cur.json" >/dev/null 2>&1;        eq "compare: unreadable baseline is exit 2" "$?" 2
py compare --baseline "$W/base_empty.json" --current "$W/cur.json" >/dev/null 2>&1;   eq "compare: empty baseline is BLIND (2)" "$?" 2
py compare --baseline "$W/base_meta_ref.json" --current "$W/cur.json" >/dev/null 2>&1;    eq "compare: edited source_ref refused" "$?" 1
py compare --baseline "$W/base_meta_range.json" --current "$W/cur.json" >/dev/null 2>&1;  eq "compare: edited pr_range refused" "$?" 1
py compare --baseline "$W/base_meta_hashes.json" --current "$W/cur.json" >/dev/null 2>&1; eq "compare: edited source_hashes refused" "$?" 1
py compare --baseline "$W/base_nometa.json" --current "$W/cur.json" >/dev/null 2>&1;      eq "compare: missing meta hash refused" "$?" 1
py compare --baseline "$W/base_q_ok.json" --current "$W/cur.json" >/dev/null 2>&1;        eq "compare: intact quoted block passes" "$?" 0
py compare --baseline "$W/base_q_missing.json" --current "$W/cur.json" >/dev/null 2>&1;   eq "compare: deleted quoted block refused" "$?" 1
py compare --baseline "$W/base_q_edit.json" --current "$W/cur.json" >/dev/null 2>&1;      eq "compare: edited quoted block refused" "$?" 1
# F1: nothing compared is never success
py compare --baseline "$W/base_nolower.json" --current "$W/cur.json" >/dev/null 2>&1; eq "compare: no lower-better key in baseline is exit 2" "$?" 2
echo '{}' > "$W/empty.json"; echo '[]' > "$W/arr.json"
py compare --baseline "$W/base_ok.json" --current "$W/empty.json" >/dev/null 2>&1; eq "compare: empty current report is exit 2" "$?" 2
py compare --baseline "$W/base_ok.json" --current "$W/arr.json" >/dev/null 2>&1;   eq "compare: non-object report is exit 2" "$?" 2
py compare --baseline "$W/base_ok.json" --current "$W/cur.json" --lower-better wall_median >/dev/null 2>&1; eq "compare: unknown --lower-better name is exit 2" "$?" 2
echo '{"summary":{"merge_commits":1,"wall_h_median":99}}' > "$W/slow.json"
py compare --baseline "$W/base_ok.json" --current "$W/slow.json" >/dev/null 2>&1; eq "compare: wall_h_median worse flagged by default" "$?" 1
echo '{"summary":{"wall_h_median":6.0}}' > "$W/nomc.json"
py compare --baseline "$W/base_ok.json" --current "$W/nomc.json" >/dev/null 2>&1; eq "compare: lower-better key UNKNOWN in current is exit 2" "$?" 2
CO="$(py compare --baseline "$W/base_extra.json" --current "$W/cur.json" --lower-better merge_commits 2>&1)"
case "$CO" in *"twin_touch_commits"*"current=UNKNOWN"*) bad "compare: non-lower key printed UNKNOWN unexpectedly";; *) ok "compare: present non-lower key not UNKNOWN";; esac
echo '{"summary":{"merge_commits":1}}' > "$W/nottwin.json"
CO="$(py compare --baseline "$W/base_extra.json" --current "$W/nottwin.json" --lower-better merge_commits 2>&1)"
case "$CO" in *"twin_touch_commits"*"current=UNKNOWN"*) ok "compare: UNKNOWN line printed for missing non-lower key";; *) bad "compare: UNKNOWN line dropped";; esac

# ---- shipped baseline: hash intact and reproduction on the real history
py compare --baseline "$BASELINE" --current "$W/cur.json" >/dev/null 2>&1; rcb=$?
[ "$rcb" -ne 2 ] && ok "shipped baseline readable (rc=$rcb)" || bad "shipped baseline unreadable/blind"
python3 -I - "$BASELINE" "$W/tamper.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["values"]["merge_commits"] += 1
json.dump(d, open(sys.argv[2], "w"))
PY
py compare --baseline "$W/tamper.json" --current "$W/cur.json" >/dev/null 2>&1
eq "shipped baseline: an edited value is refused" "$?" 1
REF="$(python3 -I -c "import json,sys;print(json.load(open(sys.argv[1]))['source_ref'])" "$BASELINE" 2>/dev/null)"
if [ -n "$REF" ] && git -C "$ROOT" cat-file -e "$REF^{commit}" 2>/dev/null; then
  RO="$(py report --repo "$ROOT" --ref "$REF" --pr-min 120 --pr-max 161 --json)"
  eq "real history #120-161: merged PRs"      "$(echo "$RO" | jq1 "d['summary']['merged_prs']")" 33
  eq "real history: non-merge commits"        "$(echo "$RO" | jq1 "d['summary']['non_merge_commits']")" 206
  eq "real history: twin-only commits"        "$(echo "$RO" | jq1 "d['summary']['twin_only_commits']")" 18
  eq "real history: base merge commits"       "$(echo "$RO" | jq1 "d['summary']['merge_commits']")" 48
  echo "$RO" > "$W/real.json"
  py compare --baseline "$BASELINE" --current "$W/real.json" >/dev/null 2>&1
  eq "real history is no worse than the frozen baseline" "$?" 0
  eq "real history: every frozen value exactly equals the recomputed report" "$(python3 -I - "$BASELINE" "$W/real.json" <<'PY'
import json, sys
b = json.load(open(sys.argv[1]))["values"]; c = json.load(open(sys.argv[2]))["summary"]
print("yes" if b and all(c.get(k) == v for k, v in b.items()) else "no: " + str({k: (v, c.get(k)) for k, v in b.items() if c.get(k) != v}))
PY
)" yes
else
  echo "SKIP: baseline source_ref commit absent in this clone (history not available)"
fi

# ---- pinned frozen values (a loosened baseline plus a recomputed hash must still fail here)
eq "baseline pinned: values" "$(python3 -I - "$BASELINE" <<'PY'
import json, sys
print(json.dumps(json.load(open(sys.argv[1]))["values"], sort_keys=True))
PY
)" '{"merge_commits": 48, "merged_prs": 33, "non_merge_commits": 206, "prs_with_base_merge": 25, "twin_only_commits": 18, "twin_touch_commits": 58, "wall_h_median": 3.54, "wall_h_p75": 6.92}'
eq "baseline pinned: round-definition result" "$(python3 -I - "$BASELINE" <<'PY'
import json, sys
q = json.load(open(sys.argv[1]))["quoted"]
print(q.get("review_reports_round_definition_result"), q.get("review_no_go_round_definition_result"), q.get("reopen_or_escape_rate"))
PY
)" "84 55 UNKNOWN"
RV="${SPEED_S0_REVIEWS:-/mnt/DATA7TB/claude-tmp/reviews}"
if [ -n "${REF:-}" ] && [ -n "${SPEED_S0_REVIEWS:-}" ] && [ -d "$RV" ] && git -C "$ROOT" cat-file -e "$REF^{commit}" 2>/dev/null; then
  RR="$(py report --repo "$ROOT" --ref "$REF" --pr-min 120 --pr-max 161 --reviews-dir "$RV" --json)"
  eq "round definition on real reviews: reports" "$(echo "$RR" | jq1 "d['summary']['review_reports']")" 84
  eq "round definition on real reviews: NO-GO"   "$(echo "$RR" | jq1 "d['summary']['review_no_go']")" 55
else
  echo "SKIP: real review reports not requested (set SPEED_S0_REVIEWS) or history absent"
fi

# ---- F2: journal pairing in time order, unpaired events counted
J2="$W/j2.jsonl"
r2() { py record --journal "$J2" --pr 1 --item X --round "${R2:-1}" --head h "$@" >/dev/null; }
r2 --event harness_start --t 2026-01-02T05:00:00Z; r2 --event harness_start --t 2026-01-02T09:00:00Z; r2 --event harness_end --t 2026-01-02T10:00:00Z
O="$(rep --journal "$J2")"
eq "pairing: dead start does not stretch the interval" "$(echo "$O" | jq1 "d['per_pr']['1']['harness_h']")" 1.0
eq "pairing: unpaired start counted" "$(echo "$O" | jq1 "d['per_pr']['1']['harness_unpaired']")" 1
eq "pairing: summary unpaired events" "$(echo "$O" | jq1 "d['summary']['unpaired_events']")" 1
# R1: back-to-back runs sharing a timestamp (end of one = start of the next) keep journal order
J5="$W/j5.jsonl"
r5() { py record --journal "$J5" --pr 1 --item X --round 1 --head h "$@" >/dev/null; }
r5 --event harness_start --t 2026-12-01T05:00:00Z; r5 --event harness_end --t 2026-12-01T06:00:00Z
r5 --event harness_start --t 2026-12-01T06:00:00Z; r5 --event harness_end --t 2026-12-01T07:00:00Z
O="$(rep --journal "$J5")"
eq "pairing: back-to-back shared timestamp sums both runs" "$(echo "$O" | jq1 "d['per_pr']['1']['harness_h']")" 2.0
eq "pairing: back-to-back shared timestamp has no unpaired" "$(echo "$O" | jq1 "d['per_pr']['1']['harness_unpaired']")" 0
J3="$W/j3.jsonl"
py record --journal "$J3" --pr 1 --item X --round 1 --head h --event fix_start --t 2026-01-02T05:00:00Z >/dev/null
py record --journal "$J3" --pr 1 --item X --round 2 --head h --event fix_end --t 2026-01-02T06:00:00Z >/dev/null
O="$(rep --journal "$J3")"
eq "pairing: start and end in different rounds do not pair" "$(echo "$O" | jq1 "d['per_pr']['1']['fix_h']")" UNKNOWN
eq "pairing: both ends counted unpaired" "$(echo "$O" | jq1 "d['per_pr']['1']['fix_unpaired']")" 2
J4="$W/j4.jsonl"
py record --journal "$J4" --pr 1 --item X --round 1 --head h --event review_end --t 2026-01-02T06:00:00Z >/dev/null
O="$(rep --journal "$J4")"
eq "pairing: lone end is UNKNOWN, not a duration" "$(echo "$O" | jq1 "d['per_pr']['1']['review_h']")" UNKNOWN

# ---- F5: malformed journal rows are exit 2
bj() { printf '%s\n' "$1" > "$W/bj.jsonl"; py report --repo "$R" --ref main --journal "$W/bj.jsonl" >/dev/null 2>&1; eq "journal row refused ($2)" "$?" 2; }
bj '[]' "array row"
bj '{"event":"merged"}' "no pr"
bj '{"event":"merged","pr":"1","t":"2026-01-02T00:00:00Z","round":1}' "pr not int"
bj '{"event":"merged","pr":1,"round":1}' "no t"
bj '{"event":"merged","pr":1,"t":"garbage","round":1}' "bad t"
bj '{"event":"merged","pr":1,"t":"2026-01-02T00:00:00Z"}' "no round"
bj '{"event":"queue_wait","pr":1,"t":"2026-01-02T00:00:00Z","round":1}' "queue_wait no seconds"
bj '{"event":"queue_wait","pr":1,"t":"2026-01-02T00:00:00Z","round":1,"seconds":-5}' "negative seconds"
bj '{"event":"bogus","pr":1,"t":"2026-01-02T00:00:00Z","round":1}' "event outside closed set"
py record --journal "$W/neg.jsonl" --pr 1 --item X --round 1 --head h --event queue_wait --seconds -5 >/dev/null 2>&1; eq "record: negative seconds refused" "$?" 2
py record --journal "$W/neg2.jsonl" --pr 1 --item X --round 1 --head h --event merged --seconds -5 >/dev/null 2>&1; eq "record: negative seconds refused for any event" "$?" 2

# ---- F4: journal path checks use the target directory
O2="$W/other"; git init -q "$O2"
py record --journal "$O2/new/sub/j" --pr 1 --item X --round 1 --head h --event merged >/dev/null 2>&1
eq "record: missing dir inside another work tree refused" "$?" 2
[ ! -e "$O2/new" ] && ok "record: no directory created inside the other tree" || bad "record: directory created inside the other tree"
mkdir -p "$W/plain/.git"
py record --journal "$W/plain/.git/j" --pr 1 --item X --round 1 --head h --event merged >/dev/null 2>&1
eq "record: path under .git refused" "$?" 2
py record --journal "$W/fresh/dir/j" --pr 1 --item X --round 1 --head h --event merged >/dev/null 2>&1
eq "record: new directory outside any tree allowed" "$?" 0

# ---- F7: unparsed verdicts and PRs without a folder are counted
mkdir -p "$W/rv2/pr1"; echo hello > "$W/rv2/pr1/report.md"
O="$(rep --reviews-dir "$W/rv2")"
eq "reviews: unparsed report counted" "$(echo "$O" | jq1 "d['summary']['review_unparsed']")" 1
eq "reviews: unparsed report is not NO-GO" "$(echo "$O" | jq1 "d['summary']['review_no_go']")" 0
eq "reviews: PRs without folder counted" "$(echo "$O" | jq1 "d['summary']['review_prs_without_folder']")" 1
eq "reviews: PRs with folder counted" "$(echo "$O" | jq1 "d['summary']['review_prs_with_folder']")" 1

# ---- F10: non-ASCII twin names are recognised
R3="$W/r3"; git init -q -b main "$R3"; cd "$R3" || exit 2
git config user.email t@example.invalid; git config user.name t
echo b > b.txt; git add .; GIT_AUTHOR_DATE=2026-01-01T00:00:00Z GIT_COMMITTER_DATE=2026-01-01T00:00:00Z git commit -q -m base
git checkout -q -b p7; echo x > "é.html"; git add .; GIT_AUTHOR_DATE=2026-01-01T01:00:00Z GIT_COMMITTER_DATE=2026-01-01T01:00:00Z git commit -q -m "twin"
git checkout -q main; GIT_AUTHOR_DATE=2026-01-01T02:00:00Z GIT_COMMITTER_DATE=2026-01-01T02:00:00Z git merge -q --no-ff -m "Merge pull request #7 from x/p7" p7
cd "$ROOT" || exit 2
eq "non-ASCII twin file is twin-only" "$(py report --repo "$R3" --ref main --json | jq1 "d['summary']['twin_only_commits']")" 1

echo "RESULT: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
