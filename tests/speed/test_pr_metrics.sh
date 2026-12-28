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
SCR_BASE="${SPEED_S0_SCRATCH:-/mnt/DATA1TB/claude-tmp-work/speed_s0}"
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
cm() { GIT_AUTHOR_DATE="$1" GIT_COMMITTER_DATE="$1" git commit -q -m "$2"; }
echo base > base.txt; git add .; cm "2026-01-01T00:00:00Z" base
git checkout -q -b pr1
echo a > a.html; echo b > b.pdf; git add .; cm "2026-01-02T00:00:00Z" "twin only"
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
v = {"merge_commits": 1, "wall_h_median": 6.0}
json.dump({"values": v, "values_sha256": sha(v)}, open(w + "/base_ok.json", "w"))
json.dump({"values": v, "values_sha256": "0" * 64}, open(w + "/base_bad.json", "w"))
v2 = {"merge_commits": 0, "wall_h_median": 6.0}
json.dump({"values": v2, "values_sha256": sha(v2)}, open(w + "/base_better.json", "w"))
PY
py compare --baseline "$W/base_ok.json" --current "$W/cur.json" >/dev/null 2>&1;     eq "compare: equal is no regression" "$?" 0
py compare --baseline "$W/base_bad.json" --current "$W/cur.json" >/dev/null 2>&1;    eq "compare: hash mismatch refused"   "$?" 1
py compare --baseline "$W/base_better.json" --current "$W/cur.json" >/dev/null 2>&1; eq "compare: worse than baseline flagged" "$?" 1
py compare --baseline "$W/none.json" --current "$W/cur.json" >/dev/null 2>&1;        eq "compare: unreadable baseline is exit 2" "$?" 2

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
  eq "real history equals the frozen baseline (no regression)" "$?" 0
else
  echo "SKIP: baseline source_ref commit absent in this clone (history not available)"
fi

echo "RESULT: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
