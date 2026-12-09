#!/usr/bin/env bash
# tests/pr/test_pr_mutations.sh -- paired mutation tests (section 1.1) of the delivery engine.
# CLASS (section 11.4.289(C)(2)): gate-logic / unit. Every case runs TWICE against the same replay fixture:
#   * the REAL engine, which must refuse; and
#   * a MUTANT copy in which exactly one load-bearing assertion is removed, which must then do the wrong thing.
# A mutation that the engine survives proves the assertion was decoration; a mutation the engine dies on proves
# it was load-bearing. Nothing here contacts a provider and nothing leaves the sandbox.
# Run: bash tests/pr/test_pr_mutations.sh
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=tests/pr/lib.sh
. "$HERE/lib.sh"
pt_init
pt_base_conf
pt_repo
branch_of() { printf 'task/%s-%s' "$1" "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -e 's/[^a-z0-9]\+/-/g' -e 's/^-*//' -e 's/-*$//')"; }
reset_state() { rm -f "$PT_SBX/created.txt" "$PT_SBX/merged.txt" "$PT_SBX/reviews.txt" "$PT_SBX/comments.txt" "$PT_SBX/merge_commit"; }
verdict() { printf 'VERDICT: PASS\nHEAD: %s\nREVIEWER: %s\nSUBSTRATE: opus-xhigh\nFINDINGS: 0\n---\n' "$1" "$2" >"$3"; }

# mutate NAME PYFILE: build a copy of scripts/pr with one python patch applied; prints the copy's root
mutate() {
  local patch="$2" root="$PT_SBX/mutants/$1"
  rm -rf "${root:?must be non-empty}"; mkdir -p "$root/scripts" "$root/config"
  cp -a "$PT_ROOT/scripts/pr" "$root/scripts/pr"
  if [ -d "$PT_ROOT/config/forge" ]; then cp -a "$PT_ROOT/config/forge" "$root/config/forge"; fi
  if [ -d "$PT_ROOT/scripts/sync" ]; then mkdir -p "$root/scripts"; cp -a "$PT_ROOT/scripts/sync" "$root/scripts/sync"; fi
  python3 - "$root" "$patch" <<'PY'
import sys
root, patch = sys.argv[1], sys.argv[2]
# each patch names the file and the exact replacement it makes
spec = eval(patch)          # test-local data: one (relpath, old, new) triplet, or a list of them
if isinstance(spec, tuple) and all(isinstance(x, str) for x in spec):
    spec = [spec]
for rel, old, new in spec:
    p = f"{root}/{rel}"
    s = open(p).read()
    assert old in s, f"mutation target not found in {rel}: {old[:60]!r}"
    open(p, "w").write(s.replace(old, new, 1))
import subprocess
for f in (f"{root}/scripts/pr/pr_deliver.sh",
          *[f"{root}/scripts/pr/lib/{n}" for n in __import__("os").listdir(f"{root}/scripts/pr/lib")]):
    r = subprocess.run(["bash", "-n", f], capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit(f"mutant is not valid bash: {f}: {r.stderr.strip()[:200]}")
print(f"{root}/scripts/pr/pr_deliver.sh")
PY
}

# ------------------------- M1: preflight must gate the flow ---------------------------------------------
# Mutant: `create` no longer runs preflight. The real engine must refuse on a repository whose credentials are
# refused; the mutant must proceed and open a pull request.
M1='("scripts/pr/lib/steps.sh","  pr_preflight_run --for create\n  local rc=$?","  local rc=0")'
MUT1="$(mutate m1 "$M1")"
pt_scenario_file gh_creds_all_refused; reset_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'm1\n' >"$PT_WORK/m1.txt"
pt_setenv "GITHUB_TOKEN=refused-token-aaaaaaaaaaaa"
pt_run create --task M1 --roadmap-item M1
pt_ok "M1 the REAL engine refuses without a credential" "$PT_RC" 3
pt_no "M1 the REAL engine opened nothing" "$(pt_called gh 'pr create' && echo 1 || echo 0)"
pt_no "M1 the REAL engine created no task branch" \
  "$(git -C "$PT_WORK" ls-remote --heads pr_remote "refs/heads/$(branch_of M1)" | wc -l | tr -d ' ')"
: >"$PT_SBX/requests.log"
PT_UNDER_TEST="$MUT1" pt_run create --task M1 --roadmap-item M1
unset PT_UNDER_TEST
# the mutant starts the flow (it creates a task branch) on a repository the real engine refuses to touch:
# that is exactly the "opens a pull request it cannot merge" class, made observable at its first step
pt_ok "M1 the MUTANT starts the flow it was refused" \
  "$(git -C "$PT_WORK" ls-remote --heads pr_remote "refs/heads/$(branch_of M1)" | wc -l | tr -d ' ')" 1
pt_unsetenv

# ------------------------- M2: a merge needs a verified review ------------------------------------------
# Mutant: the GO-record condition is dropped, so the merge runs with no independent review at all.
M2='[("scripts/pr/lib/steps.sh","  go=\"$(pr_go_record_for \"$n\" \"$head\")\"\n  if [ -z \"$go\" ]; then","  go=\"$(pr_go_record_for \"$n\" \"$head\")\"\n  go=\"${go:-0}\"\n  if [ -z \"$go\" ]; then"), ("scripts/pr/lib/steps.sh","  if [ \"$count\" -lt \"$min\" ]; then\n    pr_out \"RESULT: REFUSED\"; pr_out \"REASON: review_quorum_unmet:$count/$min\"","  if false; then\n    pr_out \"RESULT: REFUSED\"; pr_out \"REASON: review_quorum_unmet:$count/$min\"")]'
MUT2="$(mutate m2 "$M2")"
pt_base_conf; pt_scenario_file gh_lifecycle; reset_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'm2\n' >"$PT_WORK/m2.txt"
pt_run create --task M2 --roadmap-item M2 --message "M2: no review at all"
pt_run merge --task M2
pt_ok "M2 the REAL engine refuses a merge with no review" "$PT_RC" 3
pt_has "M2 the reason is the GO record" "$PT_OUT" "REASON: go_record_absent"
pt_no "M2 the REAL engine issued no merge" "$(pt_called gh 'pr merge' && echo 1 || echo 0)"
: >"$PT_SBX/requests.log"
PT_UNDER_TEST="$MUT2" pt_run merge --task M2
unset PT_UNDER_TEST
pt_ok "M2 the MUTANT merges WITHOUT any review" "$(pt_called gh 'pr merge' && echo 1 || echo 0)" 1

# ------------------------- M3: the review POST's exit code is not proof --------------------------------
# Mutant: the read-back of the posted review is skipped, so a review that never landed is believed.
M3='("scripts/pr/lib/steps.sh","  if [ -z \"$got\" ]; then","  if false; then")'
MUT3="$(mutate m3 "$M3")"
pt_base_conf; pt_scenario_file gh_lifecycle; reset_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'm3\n' >"$PT_WORK/m3.txt"
pt_run create --task M3 --roadmap-item M3 --message "M3: phantom review"
python3 - "$PT_SBX/scenario.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
for r in d["rules"]:
    if r.get("record_review_to"):
        r.pop("record_review_to")     # the POST "succeeds" and records nothing: the review never lands
        r["stdout"] = "{}"
json.dump(d, open(p, "w"), indent=2)
PY
rm -f "$PT_SBX/scenario.json.counters"; : >"$PT_SBX/requests.log"
verdict "$(git -C "$PT_WORK" rev-parse HEAD)" reviewer-one "$PT_SBX/v.txt"
pt_run review --task M3 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one
pt_ok "M3 the REAL engine refuses a review it cannot find again" "$PT_RC" 1
pt_has "M3 the reason says it did not land" "$PT_OUT" "REASON: review_not_landed:reviewer-one"
pt_lacks "M3 the REAL engine does not report a recorded review" "$PT_OUT" "REVIEW: reviewer-one PASS"
PT_UNDER_TEST="$MUT3" pt_run review --task M3 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one
unset PT_UNDER_TEST
pt_has "M3 the MUTANT believes the review landed" "$PT_OUT" "REVIEW: reviewer-one PASS"

# ------------------------- M4: the merge is pinned to the reviewed head --------------------------------
# Mutant: --match-head-commit is dropped from the merge call, so a head that moved can be merged anyway.
M4='("scripts/pr/lib/provider_github.sh","--merge --match-head-commit \"$head\"","--merge")'
MUT4="$(mutate m4 "$M4")"
pt_base_conf; pt_scenario_file gh_lifecycle; reset_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'm4\n' >"$PT_WORK/m4.txt"
pt_run create --task M4 --roadmap-item M4 --message "M4: head pin"
for r in one two; do verdict "$(git -C "$PT_WORK" rev-parse HEAD)" "reviewer-$r" "$PT_SBX/v.txt"; pt_run review --task M4 --verdict-file "$PT_SBX/v.txt" --reviewer "reviewer-$r" >/dev/null; done
MC="$(git -C "$PT_WORK" commit-tree "$(git -C "$PT_WORK" rev-parse 'HEAD^{tree}')" -p "$(git -C "$PT_WORK" rev-parse refs/remotes/pr_remote/main)" -p "$(git -C "$PT_WORK" rev-parse HEAD)" -m merge)"
printf '%s' "$MC" >"$PT_SBX/merge_commit"
printf 'parity_before_retire=off\n' >>"$PT_CFG"
: >"$PT_SBX/requests.log"
pt_run merge --task M4
pt_ok "M4 the REAL engine pins the merge to the head" "$(pt_called gh '--match-head-commit' && echo 1 || echo 0)" 1
: >"$PT_SBX/requests.log"
PT_UNDER_TEST="$MUT4" pt_run merge --task M4
unset PT_UNDER_TEST
pt_ok "M4 the MUTANT merges without the pin" "$(pt_called gh '--match-head-commit' && echo 1 || echo 0)" 0

# ------------------------- M5: a branch is never retired before parity ---------------------------------
# Mutant: the parity proof is skipped, so the branch is deleted while the merged commit is not on every upstream.
M5='("scripts/pr/lib/steps.sh","  if [ \"$(pr_cfg_get parity_before_retire)\" = \"on\" ]; then","  if false; then")'
MUT5="$(mutate m5 "$M5")"
pt_base_conf; pt_scenario_file gh_lifecycle; reset_state
sed -i.bak 's/^review_fanout_min=2$/review_fanout_min=2\nparity_before_retire=on/' "$PT_CFG"
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'm5\n' >"$PT_WORK/m5.txt"
pt_run create --task M5 --roadmap-item M5 --message "M5: parity gate"
for r in one two; do verdict "$(git -C "$PT_WORK" rev-parse HEAD)" "reviewer-$r" "$PT_SBX/v.txt"; pt_run review --task M5 --verdict-file "$PT_SBX/v.txt" --reviewer "reviewer-$r" >/dev/null; done
# the provider reports a merge commit that is NOT on this repository's remote yet: parity cannot hold
MC5="$(git -C "$PT_WORK" commit-tree "$(git -C "$PT_WORK" rev-parse 'HEAD^{tree}')" -p "$(git -C "$PT_WORK" rev-parse refs/remotes/pr_remote/main)" -p "$(git -C "$PT_WORK" rev-parse HEAD)" -m merge)"
printf '%s' "$MC5" >"$PT_SBX/merge_commit"
pt_run merge --task M5
pt_ok "M5 the REAL engine keeps the branch when parity is not proven" "$PT_RC" 4
pt_has "M5 the reason names the mirror lag" "$PT_OUT" "REASON: mirror_lag"
pt_ok "M5 the branch still exists after the REAL run" \
  "$(git -C "$PT_WORK" ls-remote --heads pr_remote "refs/heads/$(branch_of M5)" | wc -l | tr -d ' ')" 1
: >"$PT_SBX/requests.log"
PT_UNDER_TEST="$MUT5" pt_run merge --task M5
unset PT_UNDER_TEST
pt_ok "M5 the MUTANT retires the branch with parity unproven" \
  "$(git -C "$PT_WORK" ls-remote --heads pr_remote "refs/heads/$(branch_of M5)" | wc -l | tr -d ' ')" 0

# ------------------------- M6: `create` does not believe its own report --------------------------------
# Mutant: the created pull request's head is not read back, so a pull request that reports the wrong head is
# adopted as if it were the one just opened.
M6='("scripts/pr/lib/steps.sh","  case \"$view\" in\n    *\"head=$head\"*) : ;;\n    *) pr_out \"RESULT: FAIL\"; pr_out \"REASON: pr_create_unverified:head\"; pr_journal_append failed \"reason=pr_create_unverified\"; return 1 ;;\n  esac","  :")'
MUT6="$(mutate m6 "$M6")"
pt_base_conf; pt_scenario_file gh_lifecycle; reset_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'm6\n' >"$PT_WORK/m6.txt"
python3 - "$PT_SBX/scenario.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
for r in d["rules"]:
    if r.get("match") == "pr view":
        r.pop("stdout_if_file", None)
        r["stdout"] = "number=42 state=OPEN head=9999999999999999999999999999999999999999 base=main draft=false mergeable=MERGEABLE merge_state=CLEAN merge_commit= url=u"
json.dump(d, open(p, "w"), indent=2)
PY
rm -f "$PT_SBX/scenario.json.counters"; : >"$PT_SBX/requests.log"
pt_run create --task M6 --roadmap-item M6 --message "M6: wrong head"
pt_ok "M6 the REAL engine refuses a pull request with the wrong head" "$PT_RC" 1
pt_has "M6 the reason" "$PT_OUT" "REASON: pr_create_unverified:head"
: >"$PT_SBX/requests.log"
PT_UNDER_TEST="$MUT6" pt_run create --task M6 --roadmap-item M6 --message "M6: wrong head"
unset PT_UNDER_TEST
pt_ok "M6 the MUTANT adopts the wrong-headed pull request as its own" "$PT_RC" 0

# ------------------------- M7: the reason vocabulary is closed ----------------------------------------
# Mutant: an uninventoried reason code is used. The engine must make that visible rather than pass it through.
# Every `REASON: <code>` literal the engine can print must come from the closed inventory. This is a static
# check over the sources, so it also covers the codes that only appear on a rare branch.
reason_codes() { # reason_codes ENGINE_ROOT -> the codes the engine can print, one per line
  local root="$1"
  # comment lines are dropped first: the prose in a header block mentions `REASON: config_*` and would otherwise
  # be read as a code (a carrier, not the thing -- the same class the measurement rules warn about)
  grep -hv '^[[:space:]]*#' "$root"/scripts/pr/lib/*.sh "$root"/scripts/pr/pr_deliver.sh 2>/dev/null \
    | grep -oE 'REASON: [a-z][a-z0-9_]*' | sed -e 's/^REASON: //' | sort -u
}
uninventoried() { # uninventoried ENGINE_ROOT -> the codes that are NOT in lib/common.sh PR_REASONS
  local root="$1" c out=""
  local inv
  inv="$(sed -n '/^PR_REASONS="/,/^"$/p' "$root/scripts/pr/lib/common.sh" | tr -d '"' | tr '\n' ' ')"
  for c in $(reason_codes "$root"); do
    case " $inv " in *" $c "*) : ;; *) out="$out MISSING:$c" ;; esac
  done
  printf '%s' "${out# }"
}
M7='("scripts/pr/lib/steps.sh","REASON: pr_create_unverified:head","REASON: something_invented_on_the_spot")'
mutate m7 "$M7" >/dev/null
pt_ok "M7 the REAL engine invents no reason code (paired mutation: REASON_LITERAL_INVENTORY)" \
  "$(uninventoried "$PT_ROOT")" ""
pt_ok "M7 the MUTANT is caught: it prints an uninventoried code" \
  "$(uninventoried "$PT_SBX/mutants/m7")" "MISSING:something_invented_on_the_spot"

# ------------------------- M9: a review by the AUTHOR is refused -------------------------------------
# Mutant: the independence check in `review` is removed, so a self-review is posted and read back as if an
# independent reviewer had filed it -- the self-certification the engine exists to prevent (11.4.240).
M9='("scripts/pr/lib/steps.sh","  if [ -n \"${PR_REVIEWER:-}\" ] && [ \"$PR_REVIEWER\" = \"$author\" ]; then","  if false; then")'
MUT9="$(mutate m9 "$M9")"
plant_self() { # plant_self REVIEWS COMMENTS HEAD REVIEWER
  : >"$1"; : >"$2"
  printf 'id=1 state=COMMENT commit=%s user=%s verdict=PASS marker=PR-VERDICT|v=1|head=%s|verdict=PASS|reviewer=%s|substrate=opus-xhigh|findings=0|digest=deadbeef\n' \
    "$3" "$4" "$3" "$4" >"$1"
  printf 'id=2 marker=PR-GO|v=1|head=%s|reviews=1|reviewers=%s|substrate=opus-xhigh\n' "$3" "$4" >"$2"
}
pt_base_conf; pt_scenario_file gh_lifecycle; reset_state
rm -f "$PT_SBX/comments.txt"
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'm9\n' >"$PT_WORK/m9.txt"
pt_run create --task M9 --roadmap-item M9 --message "M9: self review"
M9_HEAD="$(git -C "$PT_WORK" rev-parse HEAD)"
verdict "$M9_HEAD" author-agent "$PT_SBX/v9.txt"
: >"$PT_SBX/requests.log"
pt_run review --task M9 --verdict-file "$PT_SBX/v9.txt" --reviewer author-agent
pt_ok "M9 the REAL engine refuses a review by the author" "$PT_RC" 3
pt_has "M9 the reason names the identity" "$PT_OUT" "REASON: reviewer_is_author:author-agent"
pt_ok "M9 the REAL engine posted nothing" "$(pt_called gh '-X POST' && echo 1 || echo 0)" 0
: >"$PT_SBX/requests.log"
PT_UNDER_TEST="$MUT9" pt_run review --task M9 --verdict-file "$PT_SBX/v9.txt" --reviewer author-agent
unset PT_UNDER_TEST
pt_has "M9 the MUTANT records the author's own review as independent" "$PT_OUT" "REVIEW: author-agent PASS"
pt_ok "M9 the MUTANT really posted it" "$(pt_called gh '-X POST' && echo 1 || echo 0)" 1

# ------------------------- M10: a self-review never counts toward the merge quorum --------------------
# Mutant: the merge counts EVERY PASS verdict, so one self-review satisfies the quorum by itself.
M10='("scripts/pr/lib/steps.sh","  count=\"$(printf '\''%s'\'' \"$allpass\" | sed '\''/^$/d'\'' | awk -F'\''|'\'' -v a=\"$author\" '\''$2 != a'\'' | cut -d'\''|'\'' -f2 | sort -u | wc -l | tr -d '\'' '\'')\"","  count=\"$(printf '\''%s'\'' \"$allpass\" | sed '\''/^$/d'\'' | cut -d'\''|'\'' -f2 | sort -u | wc -l | tr -d '\'' '\'')\"")'
MUT10="$(mutate m10 "$M10")"
pt_base_conf; pt_scenario_file gh_lifecycle; reset_state
sed -i.bak 's/^review_fanout_min=2$/review_fanout_min=1/' "$PT_CFG"
printf 'parity_before_retire=off\n' >>"$PT_CFG"
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'm10\n' >"$PT_WORK/m10.txt"
pt_run create --task M10 --roadmap-item M10 --message "M10: self review only"
M10_HEAD="$(git -C "$PT_WORK" rev-parse HEAD)"
plant_self "$PT_SBX/reviews.txt" "$PT_SBX/comments.txt" "$M10_HEAD" author-agent
MC10="$(git -C "$PT_WORK" commit-tree "$(git -C "$PT_WORK" rev-parse 'HEAD^{tree}')" -p "$(git -C "$PT_WORK" rev-parse refs/remotes/pr_remote/main)" -p "$M10_HEAD" -m merge)"
printf '%s' "$MC10" >"$PT_SBX/merge_commit"
: >"$PT_SBX/requests.log"
pt_run merge --task M10
pt_ok "M10 the REAL engine refuses a merge on self-reviews alone" "$PT_RC" 3
pt_has "M10 the reason says the record is not independent" "$PT_OUT" "REASON: review_not_independent:author-agent"
pt_ok "M10 the REAL engine issued no merge" "$(pt_called gh 'pr merge' && echo 1 || echo 0)" 0
: >"$PT_SBX/requests.log"
PT_UNDER_TEST="$MUT10" pt_run merge --task M10
unset PT_UNDER_TEST
pt_ok "M10 the MUTANT merges on the author's own review" "$(pt_called gh 'pr merge' && echo 1 || echo 0)" 1

# ------------------------- M11: --dry-run posts nothing ------------------------------------------------
# Mutant: the dry-run guard is dropped, so a `--dry-run` invocation posts the review for real -- the rehearsal
# would become the write it was supposed to preview.
M11='("scripts/pr/lib/steps.sh","  if [ \"$PR_DRY_RUN\" -eq 1 ]; then\n    pr_out \"DRY-RUN: would post a $event review","  if false; then\n    pr_out \"DRY-RUN: would post a $event review")'
MUT11="$(mutate m11 "$M11")"
pt_base_conf; pt_scenario_file gh_lifecycle; reset_state
rm -f "$PT_SBX/comments.txt"
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'm11\n' >"$PT_WORK/m11.txt"
pt_run create --task M11 --roadmap-item M11 --message "M11: dry run"
M11_HEAD="$(git -C "$PT_WORK" rev-parse HEAD)"
verdict "$M11_HEAD" reviewer-two "$PT_SBX/v11.txt"
: >"$PT_SBX/requests.log"
pt_run review --task M11 --verdict-file "$PT_SBX/v11.txt" --reviewer reviewer-two --dry-run
pt_has "M11 the REAL engine shows the payload" "$PT_OUT" "DRY-RUN-PAYLOAD-BEGIN"
pt_ok "M11 the REAL engine posted nothing" "$(pt_called gh '-X POST' && echo 1 || echo 0)" 0
: >"$PT_SBX/requests.log"
PT_UNDER_TEST="$MUT11" pt_run review --task M11 --verdict-file "$PT_SBX/v11.txt" --reviewer reviewer-two --dry-run
unset PT_UNDER_TEST
pt_ok "M11 the MUTANT posts during a dry run" "$(pt_called gh '-X POST' && echo 1 || echo 0)" 1

# ------------------------- M8: the control needle ------------------------------------------------------
pt_base_conf; pt_scenario_file gh_healthy
pt_run preflight
pt_has "M8 control needle: a fixture-only value reached the output" "$PT_OUT" "identity=author-agent"

pt_done "test_pr_mutations"
