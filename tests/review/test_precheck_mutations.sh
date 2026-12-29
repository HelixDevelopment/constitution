#!/usr/bin/env bash
# shellcheck disable=SC2016 # literal mutation patterns, not expansions to evaluate
# tests/review/test_precheck_mutations.sh -- WP-S3 paired mutations (1.1): every check, the receipt verifier,
# the engine seam and the dispatch hook each have a mutation that the suite MUST notice.
# For each mutation: copy the code under test into a scratch root, apply ONE sed substitution (and prove it
# changed the copy), run the real suite against the copy, and require (a) a non-zero exit and (b) the named
# FAIL label in its output. A mutation that survives, or that did not apply, is a failure of THIS suite.
# CLASS (11.4.289(C)(2)): gate-logic / unit. Run: bash tests/review/test_precheck_mutations.sh
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PASS=0; FAIL=0
SBX="$(mktemp -d "${TMPDIR:-/tmp}/pcmut.XXXXXX")" || exit 3
: "${SBX:?}"; trap 'case "$SBX" in */pcmut.??????) rm -rf -- "${SBX:?}" ;; esac' EXIT
RUNPY=scripts/review/lib/precheck_run.py

# fresh scratch root: scripts/ is a symlink farm except the directories under mutation
mkroot() { # mkroot NAME
  local r="$SBX/$1" e
  mkdir -p "$r/scripts" "$r/config" "$r/tests"
  for e in "$ROOT"/scripts/*; do
    case "$(basename "$e")" in review|pr|hooks) ;; *) ln -s "$e" "$r/scripts/$(basename "$e")" ;; esac
  done
  cp -a "$ROOT/scripts/review" "$ROOT/scripts/pr" "$r/scripts/"
  mkdir -p "$r/scripts/hooks"; cp -a "$ROOT"/scripts/hooks/. "$r/scripts/hooks/"
  cp -a "$ROOT"/config/. "$r/config/"
  ln -s "$ROOT/tests/pr" "$r/tests/pr_real"
  printf '%s' "$r"
}
# mutate FILE FROM TO : python literal replace; exit 1 when FROM is absent (the mutation must apply)
mutate() { python3 -I - "$1" "$2" "$3" <<'PY'
import sys
p, a, b = sys.argv[1:4]
s = open(p).read()
if a not in s:
    sys.exit(1)
open(p, "w").write(s.replace(a, b, 1))
PY
}
verdict() { # verdict ID RC OUT LABEL
  if [ "$2" -ne 0 ] && case "$3" in *"FAIL $4"*) true ;; *) false ;; esac; then PASS=$((PASS+1)); echo "killed   $1 ($4)"
  else FAIL=$((FAIL+1)); echo "SURVIVED $1 (rc=$2, wanted a FAIL line starting 'FAIL $4')"; fi
}
mut_py() { # mut_py ID FROM TO LABEL [PACK]
  local id="$1" r out rc
  r="$(mkroot "$id")"
  mutate "$r/$RUNPY" "$2" "$3" || { FAIL=$((FAIL+1)); echo "NOT-APPLIED $id (pattern absent)"; return; }
  out="$(PC_UNDER_TEST="$r" PC_SKIP_PACK="${5:-1}" bash "$ROOT/tests/review/test_precheck.sh" 2>&1)"; rc=$?
  verdict "$id" "$rc" "$out" "$4"
}
mut_py M01-trailer-adjacency 'if not TRAILER_RE.match(l):' 'if False:' "D02"
mut_py M02-trailer-missing 'if not idx:' 'if False:' "D01"
mut_py M03-revision-unchanged 'if mo.group(1) == mn.group(1):' 'if False:' "D06"
mut_py M04-stated-count 'if int(m.group(1)) != real:' 'if False:' "D08"
mut_py M05-orphan-doc 'orph = [p for p in docs if p not in reach]' 'orph = []' "D10"
mut_py M06-shared-row 'elif not any(line.split("\t", 1)[0] == p for line in text.splitlines()):' 'elif False:' "D12"
mut_py M07-size 'total > target' 'total > target * 1000' "D14"
mut_py M08-v3-path 'elif not path:' 'elif False:' "D15"
mut_py M09-verify-head 'if rec.get("head") != a.head:' 'if False:' "R3"
mut_py M10-verify-sha 'if rec.get("sha256") != want:' 'if False:' "R4"
mut_py M11-verify-derived 'if overall(rec["checks"]) != rec.get("result"):' 'if False:' "R5"
mut_py M12-blind-shellcheck 'return res("shellcheck_pack", "BLIND", "shellcheck_not_found")' 'return res("shellcheck_pack", "PASS", "shellcheck_not_found")' "D19" 0
mut_py M13-overall-never-red 'return "RED" if "FAIL" in rs else "GREEN"' 'return "GREEN"' "D01"
# round 2: reviewer mutants (C, D) adopted verbatim in effect, then mutants the reviewer did not write
mut_py M15-blind-receipt-accepted 'if rec["result"] != "GREEN":' 'if rec["result"] == "RED":' "R9"
mut_py M16-unreadable-rules-not-blind 'raise Blind("%s_file_named_but_absent:%s" % (what, path))' 'return None' "E7b"
mut_py M17-empty-range-accepted 'if ncommits == 0:' 'if False:' "E1"
mut_py M18-pack-off-with-shell 'if shell:
            return res("shellcheck_pack", "BLIND", "pack_off_with_' 'if False:
            return res("shellcheck_pack", "BLIND", "pack_off_with_' "E2"
mut_py M19-exception-any-check 'if echeck == check and sha.startswith(esha):' 'if sha.startswith(esha):' "E4b"
mut_py M20-two-dot-diff 'mb = mbp.stdout.strip()' 'mb = base' "E6"
mut_py M21-pack-blind-as-fail 'if blind:  # the pack says BLIND' 'if False:  # the pack says BLIND' "F9"
mut_py M22-tool-not-bound 'if rec.get("tool") != tool_hash():' 'if False:' "R10"
mut_py M23-paths-not-nul-separated 't = gitz(repo, "diff", "--name-status", "-z", "--no-renames", a, b)' 't = gitz(repo, "diff", "--name-status", "--no-renames", a, b)' "E8"
mut_py M24-merge-base-not-checked 'if mbp.returncode != 0 or mbp.stdout.strip() != rec["merge_base"]:' 'if False:' "R11"
mut_py M14-skip-counts-as-red 'return res("stated_counts", "SKIP", "no_stated_counts_in_range")' 'return res("stated_counts", "FAIL", "x")' "clean twin"

# round 3: reviewer mutants RD, RE, RF adopted; M25-M28 are our own (review N1, N3, N5, F9b)
mut_py M25-renames-not-disabled '"diff", "--name-only", "-z", "--no-renames"' '"diff", "--name-only", "-z"' "N1"
mut_py M26-exception-any-commit 'if echeck == check and sha.startswith(esha):' 'if echeck == check:' "N2"
mut_py M27-shell-added-only 'changed_names(repo, mb, head, "AMT")' 'changed_names(repo, mb, head, "A")' "N1b"
mut_py M28-range-fields 'return seal({"schema": SCHEMA, "head": head, "base": base, "merge_base": merge_base,
                 "range_commits": range_commits,' 'return seal({"schema": SCHEMA, "head": head, "base": base, "merge_base": merge_base,
                 "range_commits": 0,' "N1c"
mut_py M29-size-limit-ignored 'if total <= lim:' 'if True:' "N3"
mut_py M30-size-exception-any-pr 'if any(r.startswith(sha) for r in rng):' 'if True:' "N3"
mut_py M31-stated-count-two-dot 'changed_names(repo, (git(repo, "merge-base", mb, sha, check=False).strip() or mb), sha)' 'changed_names(repo, mb, sha)' "N5"
mut_py M32-unwritable-dir-red 'return usage("receipt_dir_unwritable:%s" % (e.strerror or "oserror"))' 'return 1' "F9b"

# round 4 (narrow confirmation of review round 3: R3-1, R3-2, R3-3 with reviewer mutant RG, R3-6)
mut_py M33-typechange-skipped 'changed_names(repo, mb, head, "AMT")' 'changed_names(repo, mb, head, "AM")' "R3-1"
mut_py M34-merge-base-crash '(git(repo, "merge-base", mb, sha, check=False).strip() or mb)' 'git(repo, "merge-base", mb, sha).strip()' "R3-2"
mut_py M35-size-row-from-whole-history 'rng = [c[0] for c in commits(repo, mb, head)]' 'rng = git(repo, "rev-list", head).split()' "R3-3"
mut_py M36-unicode-digit-accepted 'not re.fullmatch(r"[0-9]+", lim) or' 'not lim.isdigit() or' "R3-6"

# ---- engine seam ------------------------------------------------------------------------------------
engine_mut() { # engine_mut ID FILE FROM TO LABEL
  local r out rc
  r="$(mkroot "$1")"
  mutate "$r/$2" "$3" "$4" || { FAIL=$((FAIL+1)); echo "NOT-APPLIED $1 (pattern absent)"; return; }
  out="$(PT_UNDER_TEST="$r/scripts/pr/pr_deliver.sh" bash "$ROOT/tests/pr/test_pr_precheck.sh" 2>&1)"; rc=$?
  verdict "$1" "$rc" "$out" "$5"
}
engine_mut E01-gate-not-called scripts/pr/lib/steps.sh '  pr_precheck_gate "$head" || return $?' '  :' "P1"
engine_mut E03-verify-result-ignored scripts/pr/lib/steps.sh '  if [ "$rc" -ne 0 ]; then
    pr_out "RESULT: REFUSED"
    case' '  if false; then
    pr_out "RESULT: REFUSED"
    case' "P2"
engine_mut E04-default-off scripts/pr/lib/config.sh '_pr_cfg_set precheck_required "on"' '_pr_cfg_set precheck_required "off"' "P9"
engine_mut E09-fetch-failure-ignored scripts/pr/lib/steps.sh '  if ! pr_fetch_remote "$remote"; then  # a base ref' '  if false; then  # a base ref' "P15"
engine_mut E10-size-target-not-passed scripts/pr/lib/steps.sh ' --size-target "$(pr_cfg_get precheck_size_target)"' '' "P14"
# E05 (verify of the engine's own receipt skipped) is a KNOWN EQUIVALENT mutant: the engine overwrites the receipt by running the
# check in the same call, so the verify step is a defensive second look (tool hash, merge base) that no engine-level test can
# separate; the module-level mutants M10, M22 and M24 kill the same checks where they can be driven.
engine_mut E06-base-is-head scripts/pr/lib/steps.sh '--base "$bref" --head "$head" --out-dir' '--base "$head" --head "$head" --out-dir' "P1"
engine_mut E07-skip-journalled-as-state scripts/pr/lib/steps.sh 'pr_journal_append "$cur" "event=precheck_skipped"' 'pr_journal_append precheck_skipped "event=precheck_skipped"' "P6"
engine_mut E08-dry-run-journals scripts/pr/lib/steps.sh 'if [ "$PR_DRY_RUN" -eq 1 ]; then
      pr_out "PRECHECK: skipped' 'if false; then
      pr_out "PRECHECK: skipped' "P6b"
# ---- dispatch hook ----------------------------------------------------------------------------------
r="$(mkroot H01)"; mutate "$r/scripts/hooks/guard-review-precheck.sh" 'if out="$(bash "$PRECHECK" verify' 'if true || out="$(bash "$PRECHECK" verify' || { FAIL=$((FAIL+1)); echo "NOT-APPLIED H01"; }
out="$(GRP_UNDER_TEST="$r/scripts/hooks/guard-review-precheck.sh" bash "$ROOT/scripts/hooks/test_guard_review_precheck.sh" 2>&1)"; rc=$?; verdict H01-verify-skipped "$rc" "$out" "G3"
r="$(mkroot H02)"; mutate "$r/scripts/hooks/guard-review-precheck.sh" 'if [ -z "$REC" ] || [ -z "$HEAD" ]; then' 'if false; then' || { FAIL=$((FAIL+1)); echo "NOT-APPLIED H02"; }
out="$(GRP_UNDER_TEST="$r/scripts/hooks/guard-review-precheck.sh" bash "$ROOT/scripts/hooks/test_guard_review_precheck.sh" 2>&1)"; rc=$?; verdict H02-line-not-required "$rc" "$out" "G1"
echo "precheck mutations: killed=$PASS survived_or_failed=$FAIL"
[ "$FAIL" -eq 0 ]
