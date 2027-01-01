#!/usr/bin/env bash
# tests/release/test_evidence_validator_mutants.sh - paired mutants of scripts/release/lib/evidence.sh (pass 1a, design note rev 5 section 6.2).
#
# Each mutant is ONE textual change applied to a scratch COPY of the module (the real module is never touched); the unit suite
# tests/release/test_evidence_validator.sh is then run against the copy through EV_MODULE=. A mutant is KILLED when the suite reports
# at least one FAIL or exits non-zero; it SURVIVES when the suite stays all-green (a survivor is a hole in the suite and fails this run).
# A mutant whose target text is not found exactly once is NOT-APPLIED and also fails this run (the mutation would prove nothing).
# Sequential, nice -n 15, stdin /dev/null, one mutant at a time (host load can be high). Optional shard: MUT_SHARD=i/n runs mutants i, i+n, ...
# Prints "MUTANTS: killed=K survived=S not_applied=N" and "RESULT: pass=P fail=F". Exit 0 iff no survivor and none not-applied.
set -u
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_v"; done; unset _v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
REAL="$ROOT/scripts/release/lib/evidence.sh"; SUITE="$ROOT/tests/release/test_evidence_validator.sh"
W="$(mktemp -d "${TMPDIR:-/tmp}/evv_mut.XXXXXX")"; : "${W:?}"
cleanup(){ [ -n "${W:-}" ] && [ -d "$W" ] && . "$ROOT/scripts/lib/safe_rm.sh" 2>/dev/null && safe_rm_rf "$W" 2>/dev/null; }
trap cleanup EXIT; trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM
mkdir -p "$W/home"
pass=0; fail=0; killed=0; survived=0; notapp=0; slist=""
# name|old|new : the python helper below replaces `old` by `new` (a literal \\n is a newline), which must occur exactly once
MUTANTS=(
'skip-EV_F-reset|for v in "${!EV_F_@}"; do unset "$v"; done;|'
'read-HEAD-not-RUN_START_HEAD|rsh="${RUN_START_HEAD:-}" e h mode|rsh="HEAD" e h mode'
'drop-HEAD-entry-change-check|if [ "$h" != "$e" ]; then _EVR_OUT=INVALID|if false; then _EVR_OUT=INVALID'
# staleness diff of the hand records: a pure rename must list its source path, a non-ASCII docs path must not be quoted into a false stale
# (the staleness diff is the engine's rule: --raw -z --no-renames --ignore-submodules=none + the mode rules; CON-PENDING-V74-EVIDENCE-SH-COMMIT-CHECKS-WEAKER)
'stale-diff-renames-detected-again|diff --raw -z --no-renames --ignore-submodules=none "$_EV_SHA|diff --raw -z --ignore-submodules=none "$_EV_SHA'
'stale-diff-submodules-ignored-again|diff --raw -z --no-renames --ignore-submodules=none "$_EV_SHA|diff --raw -z --no-renames "$_EV_SHA'
'stale-diff-not-z-again|diff --raw -z --no-renames --ignore-submodules=none "$_EV_SHA|diff --raw --no-renames --ignore-submodules=none "$_EV_SHA'
'stale-symlink-mode-ignored|elif [ "$nm" = 120000 ] || [ "$nm" = 160000 ]; then hit=1|elif [ "$nm" = 160000 ]; then hit=1'
'stale-gitlink-mode-ignored|elif [ "$nm" = 120000 ] || [ "$nm" = 160000 ]; then hit=1|elif [ "$nm" = 120000 ]; then hit=1'
'stale-mode-change-ignored|elif [ "$om" != 000000 ] && [ "$nm" != 000000 ] && [ "$nm" != 100644 ] && [ "$om" != "$nm" ]; then hit=1|elif false; then hit=1'
'stale-new-file-mode-counts|elif [ "$om" != 000000 ] && [ "$nm" != 000000 ] && [ "$nm" != 100644 ] && [ "$om" != "$nm" ]; then hit=1|elif [ "$nm" != 000000 ] && [ "$nm" != 100644 ] && [ "$om" != "$nm" ]; then hit=1'
'stale-diff-failure-read-as-clean|rm -f -- "${tmp:?}"; _ev_set UNREADABLE "git diff failed"; return 1|rm -f -- "${tmp:?}"'
'drop-worktree-diff-check|if [ "$hs" -eq 1 ]; then _EVR_OUT=INVALID|if [ "$hs" -eq 99 ]; then _EVR_OUT=INVALID'
'parity-accept-RESULT-only|    if cur < 1: bad("no CURRENT or AHEAD line carries the sha")|    pass'
'parity-accept-BEHIND|if v in FAILW: bad("upstream line %d reports %s" % (i, v))|if v in FAILW: cur += 0'
'parity-drop-header-sha-check|    if hs != ["sha=" + sha[:12]]: bad("the header sha is not the wanted commit")|    pass'
'parity-drop-unknown-line-rule|            bad("unrecognised verifier output at line %d" % i)|            pass'
'tag-state-lightweight-as-labelled|commit) st=lightweight ;;|commit) st=annotated-labelled ;;'
'tag-object-ignore-MODE|if [ "$mode" = after-tag ]; then|if true; then'
'commit-resolve-first-candidate-when-ambiguous|n=$((n+1)); found="$c"; fi|n=1; [ -n "$found" ] || found="$c"; fi'
'changelog-regex-instead-of-fixed-prefix|heads = [l for l in lines if l.startswith("## " + tag + " ")]|heads = [l for l in lines if re.match("## " + tag + " ", l)]'
'owed-own-delete-allowed|if [ "$k" = "$(_ev_key "$tag")" ] && [ "${st:0:1}" != D ]; then|if [ "$k" = "$(_ev_key "$tag")" ]; then'
'set-publishes-EV_F-on-any-outcome|    if [ "$1" = VALID ]; then\n        for k in "${!_EVF[@]}"|    if true; then\n        for k in "${!_EVF[@]}"'
'work-read-template-check-off|    _EV_CONTENT="${_EV_CONTENT%x}"\n    if _ev_template_copy; then _EVR_OUT=INVALID; _EVR_REASON="the file is a copy of its TEMPLATE"; return 1; fi\n    return 0\n}\n_ev_read_tracked|    _EV_CONTENT="${_EV_CONTENT%x}"\n    if false; then _EVR_OUT=INVALID; _EVR_REASON="the file is a copy of its TEMPLATE"; return 1; fi\n    return 0\n}\n_ev_read_tracked'
'tracked-read-template-check-off|    _EV_CONTENT="${_EV_CONTENT%x}"\n    if _ev_template_copy; then _EVR_OUT=INVALID; _EVR_REASON="the file is a copy of its TEMPLATE"; return 1; fi\n    return 0\n}\n# _ev_parse|    _EV_CONTENT="${_EV_CONTENT%x}"\n    if false; then _EVR_OUT=INVALID; _EVR_REASON="the file is a copy of its TEMPLATE"; return 1; fi\n    return 0\n}\n# _ev_parse'
'work-read-zero-byte-check-off|    if [ "$sz" -eq 0 ]; then _EVR_OUT=INVALID; _EVR_REASON="the file is empty (zero bytes)"; return 1; fi\n    _EV_CONTENT="$(cat -- "$f"|    if false; then _EVR_OUT=INVALID; _EVR_REASON="the file is empty (zero bytes)"; return 1; fi\n    _EV_CONTENT="$(cat -- "$f"'
'tracked-read-zero-byte-check-off|    if [ "$sz" -eq 0 ]; then _EVR_OUT=INVALID; _EVR_REASON="the file is empty (zero bytes)"; return 1; fi\n    _EV_CONTENT="$(git -C|    if false; then _EVR_OUT=INVALID; _EVR_REASON="the file is empty (zero bytes)"; return 1; fi\n    _EV_CONTENT="$(git -C'
'evidence-dir-from-inherited-env|    RELEASE_EVIDENCE_DIR="$PROJECT_ROOT/$EV_DIR_REL"|    RELEASE_EVIDENCE_DIR="${RELEASE_EVIDENCE_DIR:-$PROJECT_ROOT/$EV_DIR_REL}"'
'huge-register-from-inherited-env|    HUGE_BLOCKER_REGISTER="$RELEASE_EVIDENCE_DIR/huge_blockers.tsv"|    HUGE_BLOCKER_REGISTER="${HUGE_BLOCKER_REGISTER:-$RELEASE_EVIDENCE_DIR/huge_blockers.tsv}"'
'qa-evidence-from-inherited-env|    QA_EVIDENCE="$RELEASE_EVIDENCE_DIR/manual-qa-latest.confirmed"|    QA_EVIDENCE="${QA_EVIDENCE:-$RELEASE_EVIDENCE_DIR/manual-qa-latest.confirmed}"'
'inherited-RUN_START_HEAD-kept-at-source|\n# an inherited (exported, not readonly) RUN_START_HEAD is never trusted: only ev_init may set it\nif [[ -n ${RUN_START_HEAD+x} ]]; then [[ ${RUN_START_HEAD@a} == *r* ]] || unset RUN_START_HEAD; fi   # attribute only (a glob over the declare -p text would also read the VALUE); the +x guard keeps it safe under set -u\n|\n'
# round 3 (N1 / N2): the attribute-only readonly check, the readonly-differs refusal and the ev_init path re-assertion
'rsh-readonly-check-reads-declare-p-value-glob|\nif [[ -n ${RUN_START_HEAD+x} ]]; then [[ ${RUN_START_HEAD@a} == *r* ]] || unset RUN_START_HEAD; fi   # attribute only (a glob over the declare -p text would also read the VALUE); the +x guard keeps it safe under set -u\n|\ncase "$(declare -p RUN_START_HEAD 2>/dev/null)" in "declare -"*r*" RUN_START_HEAD"*) ;; *) unset RUN_START_HEAD ;; esac   # attribute only: a glob over the declare -p text would also read the VALUE\n'
'ev_init-readonly-differs-returns-silently|            # only a READONLY value survives to here (a writable one was unset above) and it differs from HEAD: refuse, never run on it\n            if declare -F die >/dev/null 2>&1; then die 2 "evidence: RUN_START_HEAD is readonly and differs from HEAD in $PROJECT_ROOT"; fi\n            echo "evidence: RUN_START_HEAD is readonly and differs from HEAD in $PROJECT_ROOT" >&2; exit 2\n|            return 0\n'
'EV_ITEMS-published-on-every-outcome|    if [ "$1" = VALID ]; then\n        for k in "${!_EVF[@]}"; do printf -v "EV_F_$k" '"'"'%s'"'"' "${_EVF[$k]}"; done\n        EV_ITEMS=("${_EVI[@]}")\n    fi\n|    if [ "$1" = VALID ]; then\n        for k in "${!_EVF[@]}"; do printf -v "EV_F_$k" '"'"'%s'"'"' "${_EVF[$k]}"; done\n    fi\n    EV_ITEMS=("${_EVI[@]}")\n'
'ev_init-does-not-reassert-paths|    local h\n    _ev_assign_paths\n|    local h\n'
'preset-RUN_START_HEAD-kept-by-ev_init|    _ev_assign_paths\n    if [[ -n ${RUN_START_HEAD+x} ]]; then [[ ${RUN_START_HEAD@a} == *r* ]] || unset RUN_START_HEAD; fi   # attribute only (a glob over the declare -p text would also read the VALUE); the +x guard keeps it safe under set -u\n|    _ev_assign_paths\n'
'rsh-source-site-unguarded-under-set-u|\n# an inherited (exported, not readonly) RUN_START_HEAD is never trusted: only ev_init may set it\nif [[ -n ${RUN_START_HEAD+x} ]]; then [[ ${RUN_START_HEAD@a} == *r* ]] || unset RUN_START_HEAD; fi   # attribute only (a glob over the declare -p text would also read the VALUE); the +x guard keeps it safe under set -u\n|\n# an inherited (exported, not readonly) RUN_START_HEAD is never trusted: only ev_init may set it\n[[ ${RUN_START_HEAD@a} == *r* ]] || unset RUN_START_HEAD   # attribute only: a glob over the declare -p text would also read the VALUE\n'
'rsh-ev_init-site-unguarded-under-set-u|    _ev_assign_paths\n    if [[ -n ${RUN_START_HEAD+x} ]]; then [[ ${RUN_START_HEAD@a} == *r* ]] || unset RUN_START_HEAD; fi   # attribute only (a glob over the declare -p text would also read the VALUE); the +x guard keeps it safe under set -u\n|    _ev_assign_paths\n    [[ ${RUN_START_HEAD@a} == *r* ]] || unset RUN_START_HEAD   # attribute only: a glob over the declare -p text would also read the VALUE\n'
'ev_init-readonly-assign-failure-returns-0|        if ! readonly RUN_START_HEAD="$h" 2>/dev/null; then\n            if declare -F die >/dev/null 2>&1; then die 2 "evidence: RUN_START_HEAD is readonly and has no usable value in $PROJECT_ROOT"; fi\n            echo "evidence: RUN_START_HEAD is readonly and has no usable value in $PROJECT_ROOT" >&2; exit 2\n        fi\n        return 0\n|        readonly RUN_START_HEAD="$h"; return 0\n'
# round 2 (PR 200 review F1/F2): the docs-only allow-list is consumed through the variable, anchored and dot-escaped
'allowlist-consumer-ignores-variable|! "$p" =~ $EV_GENERATED_PATH_RE ]]|! "$p" =~ ^docs/ && "$p" != CHANGELOG.md && "$p" != README.md ]]'
'allowlist-variable-reassigned-later|EV_OUTCOME=UNREADABLE; EV_REASON="internal: not set"; EV_ITEMS=(); EV_CLASS=""\ndeclare -A _EVF|EV_GENERATED_PATH_RE='"'"'^(docs/)'"'"'; EV_OUTCOME=UNREADABLE; EV_REASON="internal: not set"; EV_ITEMS=(); EV_CLASS=""\ndeclare -A _EVF'
'allowlist-twin-dot-unescaped|CHANGELOG\.(md|CHANGELOG.(md'
)
if [ -n "${MUT_SHARD:-}" ]; then si="${MUT_SHARD%/*}"; sn="${MUT_SHARD#*/}"; else si=0; sn=1; fi
idx=0
for m in "${MUTANTS[@]}"; do
    idx=$((idx+1)); [ $(( (idx-1) % sn )) -eq "$si" ] || continue
    name="${m%%|*}"; r="${m#*|}"; old="${r%%|*}"; new="${r#*|}"
    cp -- "$REAL" "$W/mut.sh" || { echo "FAIL cannot copy the module"; fail=$((fail+1)); continue; }
    cnt="$(env -i PATH=/usr/bin:/bin HOME="$W/home" python3 -I -c '
import sys
p, old, new = sys.argv[1], sys.argv[2], sys.argv[3]
old = old.replace("\\n", "\n"); new = new.replace("\\n", "\n")  # a literal backslash-n in a mutant row is a newline (multi-line anchors)
s = open(p, encoding="utf-8").read()
n = s.count(old)
if n == 1:
    open(p, "w", encoding="utf-8").write(s.replace(old, new))
print(n)' "$W/mut.sh" "$old" "$new" </dev/null)"
    if [ "$cnt" != 1 ]; then echo "FAIL $name: NOT-APPLIED (target found $cnt times)"; notapp=$((notapp+1)); fail=$((fail+1)); continue; fi
    if cmp -s "$REAL" "$W/mut.sh"; then echo "FAIL $name: the mutation changed nothing"; notapp=$((notapp+1)); fail=$((fail+1)); continue; fi
    out="$(env -i PATH=/usr/bin:/bin HOME="$W/home" EV_MODULE="$W/mut.sh" nice -n 15 bash "$SUITE" </dev/null 2>&1)"; rc=$?
    res="$(printf '%s\n' "$out" | grep -a '^RESULT:' | tail -n1)"
    mf="${res##*fail=}"; case "$mf" in ''|*[!0-9]*) mf=-1 ;; esac
    if [ "$rc" -ne 0 ] || [ "$mf" -ne 0 ]; then
        killed=$((killed+1)); pass=$((pass+1)); echo "PASS mutant $name killed (the inner suite reported $mf red assertion(s), rc=$rc)"   # no pass=/fail= pair here: a PASS line carrying one is read by the full-suite classifier as a failing summary
    else
        survived=$((survived+1)); fail=$((fail+1)); slist="$slist $name"; echo "FAIL mutant $name SURVIVED ($res)"
    fi
done
echo "MUTANTS: killed=$killed survived=$survived not_applied=$notapp${slist:+ survivors:$slist}"
echo "RESULT: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
