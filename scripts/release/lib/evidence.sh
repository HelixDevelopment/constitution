#!/usr/bin/env bash
# scripts/release/lib/evidence.sh - the release evidence module (design note rev 5, section 2). SOURCE it; never execute it.
#
# One place that READS and WRITES release evidence: hand-maintained records, the retest record, the huge-blocker register, owed
# items, tag objects, the upstream-parity log and the report. A caller never reads one of these raw: it asks a KIND and switches on
# one of four outcomes (VALID / INVALID / ABSENT / UNREADABLE). A check that cannot run is UNREADABLE, never a pass (section 11.4.201).
#
# Public API (closed; nothing else is used by callers):
#   ev_init                              sets RUN_START_HEAD once, readonly; dies 2 when HEAD is not a commit
#   ev_require KIND REF [WANT] [MODE]    returns 0 iff VALID; otherwise prints "evidence <kind> <rel>: <OUTCOME>: <reason>" on stderr, returns 1
#   ev_probe   KIND REF [WANT] [MODE]    always returns 0; the caller MUST switch on all four outcomes
#   ev_list    KIND                      owed-items | earlier-pending-tags | all-tags -> EV_OUTCOME, EV_REASON, EV_ITEMS (array)
#   ev_write   KIND ARGS...              retest COMMIT [LOG] | owed TAG ITEM | qa-record TAG SHA REVIEWER WHAT FINDINGS; reads back its own kind
#   ev_path KIND [REF] / ev_rel KIND [REF]   path strings only, nothing is read
#   ev_show_tail KIND [REF] N            display only: the last N lines of the kind's file on STDERR; stdout empty; returns 0; EV_* untouched
#   ev_classify_dirty PATH TAG [STATUS]  guard helper: sets EV_CLASS (allowed|refused) and EV_REASON; returns 0 / 1; EV_OUTCOME untouched
# Results: EV_OUTCOME, EV_REASON, EV_ITEMS; kind fields EV_F_* and the list EV_ITEMS (both valid ONLY after VALID; both reset on entry of every probe, so EV_ITEMS is empty after any other outcome). No dynamic code evaluation anywhere.
#
# Kinds: retest, qa-record-latest, qa-record-tag, qa-record-written, qa-approval, huge-register, owed-item, owed-written,
#        changelog-entry, tag-object, tag-state, parity-log, prev-report-lines, report (path kind only).
# Tracked kinds (qa-record-tag, qa-approval, huge-register, owed-item) read the blob at RUN_START_HEAD, never the working tree or HEAD.
# A parser is ONE python3 child; git steps are checked one by one (no grep | head pipelines).
# Test seam (F10): a caller-defined function named ev__after_write_hook, when it exists, runs after every evidence write; the unit suite uses it
# to corrupt a file between write and read-back. Production callers never define it; an exported function of that name in the environment would run too.
# Needs: bash >= 4.4, git, python3, awk, cmp. Classification: universal (section 11.4.17); paths are DATA derived from PROJECT_ROOT.

if [ -z "${BASH_VERSINFO:-}" ] || [ "${BASH_VERSINFO[0]}" -lt 4 ] || { [ "${BASH_VERSINFO[0]}" -eq 4 ] && [ "${BASH_VERSINFO[1]}" -lt 4 ]; }; then
    echo "evidence.sh: bash >= 4.4 is required (this is ${BASH_VERSION:-unknown})" >&2
    return 2 2>/dev/null || exit 2
fi
if [ -z "${PROJECT_ROOT:-}" ]; then echo "evidence.sh: PROJECT_ROOT must be set before sourcing" >&2; return 2 2>/dev/null || exit 2; fi

EV_DIR_REL="docs/qa/release-evidence"
EV_REPORT_DIR_REL="docs/qa/releases"
# Paths and the pending text are DATA of this module: assigned UNCONDITIONALLY (never ${VAR:-default}), so an inherited environment
# variable cannot redirect which evidence is validated (design 2.x; section 11.4.252 fail-closed). Re-asserted by ev_init.
_ev_assign_paths() {
    RELEASE_EVIDENCE_DIR="$PROJECT_ROOT/$EV_DIR_REL"
    RETEST_EVIDENCE="$RELEASE_EVIDENCE_DIR/retest-latest.json"
    QA_EVIDENCE="$RELEASE_EVIDENCE_DIR/manual-qa-latest.confirmed"
    ENGINE_QA_APPROVAL="$RELEASE_EVIDENCE_DIR/engine-written-qa-approval.txt"
    HUGE_BLOCKER_REGISTER="$RELEASE_EVIDENCE_DIR/huge_blockers.tsv"
    QA_PENDING_TEXT="manual QA: PENDING (post-tag confirmation)"
}
_ev_assign_paths
# an inherited (exported, not readonly) RUN_START_HEAD is never trusted: only ev_init may set it
if [[ -n ${RUN_START_HEAD+x} ]]; then [[ ${RUN_START_HEAD@a} == *r* ]] || unset RUN_START_HEAD; fi   # attribute only (a glob over the declare -p text would also read the VALUE); the +x guard keeps it safe under set -u
EV_GENERATED_PATH_RE='^(docs/|CHANGELOG\.(md|html|pdf|docx)$|README\.(md|html|pdf)$|VERSION$|Stats\.(md|html|pdf)$|LICENSE$)'
EV_OUTCOME=UNREADABLE; EV_REASON="internal: not set"; EV_ITEMS=(); EV_CLASS=""
declare -A _EVF=(); _EVI=(); _EV_CONTENT=""; _EVR_OUT=""; _EVR_REASON=""; _EV_REL=""; _EV_SHA=""

# ---- the one parser child (python3 -I): reads the content on stdin, prints F / I / R / U records and EVPARSED
read -r -d '' _EV_PY <<'PYEOF' || true
import sys, re, json
kind = sys.argv[1]
a = {}
for x in sys.argv[2:]:
    k, _, v = x.partition("=")
    a[k] = v
raw = sys.stdin.buffer.read()
def done():
    print("EVPARSED\t" + kind); sys.exit(0)
def unreadable(r):
    print("U\t" + r); done()
def bad(r):
    print("R\tINVALID\t" + r); done()
try:
    text = raw.decode("utf-8")
except Exception:
    unreadable("content is not valid UTF-8")
CTRL = re.compile(r"[\x00-\x1f\x7f]")
def fld(n, v):
    if CTRL.search(v):
        unreadable("control character in field " + n)
    print("F\t%s\t%s" % (n, v))
def item(v):
    if CTRL.search(v):
        unreadable("control character in a listed line")
    print("I\t" + v)
PLACE = {"", "tbd", "todo", "unknown", "none", "n/a", "na", "-", "--"}
def placeholder(v):
    s = (v or "").strip().lower()
    return s in PLACE or s.startswith("unconfirmed") or (s.startswith("<") and s.endswith(">"))
lines = text.split("\n")
def first(key):
    for l in lines:
        m = re.match(r"^" + re.escape(key) + r":[ \t]*(.*)$", l)
        if m:
            return m.group(1).rstrip(" ")
    return None
HEX = re.compile(r"^[0-9a-f]{7,40}$")
if kind == "retest":
    def refuse(c):
        raise ValueError(c)
    try:
        d = json.loads(text, parse_constant=refuse)
    except Exception:
        bad("not strict JSON")
    if not isinstance(d, dict):
        bad("the JSON document is not an object")
    rc = d.get("rc")
    if not (type(rc) is int and rc == 0):
        bad("rc is not the integer 0")
    c = d.get("commit")
    if not (isinstance(c, str) and HEX.match(c)):
        bad("commit is missing or not a bare lowercase hex sha (7-40)")
    fld("commit", c)
elif kind == "qa-record":
    rv = first("reviewer"); wt = first("what"); cm = first("commit")
    if placeholder(rv): bad("the reviewer line is empty or a placeholder")
    if placeholder(wt): bad("the what line is empty or a placeholder")
    if cm is None or not HEX.match(cm): bad("no commit: line holding a bare lowercase hex sha (7-40)")
    tg = first("tag")
    if a.get("tag"):
        if tg is None: bad("no tag: line (the record must name its tag)")
        if tg != a["tag"]: bad("the tag: line names another tag")
    eng = "1" if any(l.startswith("engine-written:") for l in lines) else "0"
    fld("reviewer", rv); fld("what", wt); fld("commit", cm); fld("engine_written", eng)
    if tg is not None: fld("tag", tg)
    dt = first("date")
    if dt is not None: fld("date", dt)
elif kind == "approval":
    ap = first("approved-by"); dc = first("decision")
    if placeholder(ap): bad("the approved-by line is empty or a placeholder")
    if placeholder(dc): bad("the decision line is empty or a placeholder")
    d2 = dc.strip().lower()
    if d2 == "rejected": bad("operator decision: rejected")
    if d2 != "approved": bad("decision not in {approved,rejected}")
    fld("approved_by", ap); fld("decision", d2)
elif kind == "register":
    ls = lines[:]
    while ls and ls[-1] == "": ls.pop()
    if not ls: bad("the file is empty: a register needs its header line")
    if ls[0] != "id\tstatus\tsummary": bad("the header is not id<TAB>status<TAB>summary")
    n = 0; opens = []
    for i, l in enumerate(ls[1:], 2):
        f = l.split("\t")
        if l.strip() == "" or l.startswith("#"):
            if len(f) >= 3 and f[1] in ("open", "closed"): bad("line %d: a row whose id starts with # is ambiguous with a comment" % i)
            continue
        if len(f) < 3 or f[0] == "" or f[1] not in ("open", "closed"): bad("line %d: the row needs id, status (open|closed) and summary" % i)
        n += 1
        if f[1] == "open": opens.append(f[0])
    if opens: bad("open huge blocker(s): " + ", ".join(opens))
    fld("rows", str(n))
elif kind == "owed":
    key = a.get("key", "")
    items = [l for l in lines if l.startswith("- item: `")]
    tags = [l for l in lines if l.startswith("- tag: `")]
    it = [l[len("- item: `"):].split("`")[0] for l in items]
    if len(it) != 1 or it[0] == "": bad("owed item line missing, empty or duplicate")
    tg = [l[len("- tag: `"):].split("`")[0] for l in tags]
    if len(tg) != 1 or tg[0] == "": bad("owed tag line missing, empty or duplicate")
    if tg[0].replace("/", "_") != key: bad("owed file key does not match its tag")
    fld("item", it[0]); fld("tag", tg[0])
elif kind == "changelog":
    tag = a["tag"]; pend = a["pending"]
    heads = [l for l in lines if l.startswith("## " + tag + " ")]
    if len(heads) == 0: bad("no entry for " + tag)
    if len(heads) > 1: bad("duplicate entries for " + tag)
    if pend not in heads[0]: bad("the entry heading does not carry the pending text")
elif kind == "parity":
    rc = a["rc"]; sha = a["sha"]; br = a["branch"]
    RES0 = "RESULT: every upstream carries the sha -- exit 0"
    FAILW = {"BEHIND", "DIVERGED", "DIFFERS", "UNREACHABLE", "NO-BRANCH", "BAD-EXEMPTION", "CANNOT-DETERMINE"}
    if rc != "0": bad("the verifier exit code is %s, not 0" % rc)
    ne = [(i + 1, l) for i, l in enumerate(lines) if l.strip() != ""]
    if not ne: bad("the parity log is empty")
    cur = 0; ex = 0; reasons = []; headers = []
    for i, l in ne:
        w = l.split()
        if l.startswith("== "):
            headers.append((i, w)); continue
        if l.startswith("RESULT:"):
            continue
        v = w[0]
        if v in FAILW: bad("upstream line %d reports %s" % (i, v))
        elif v == "CURRENT" and len(w) >= 3:
            if w[-1] != sha: bad("line %d: CURRENT names another sha" % i)
            cur += 1
        elif v == "AHEAD" and len(w) >= 5:
            if not (w[-2] == "contains" and w[-1] == sha): bad("line %d: AHEAD does not contain the sha" % i)
            cur += 1
        elif v == "EXEMPT" and "reason:" in l:
            ex += 1; reasons.append(l.split("reason:", 1)[1].strip())
        else:
            bad("unrecognised verifier output at line %d" % i)
    res = [(i, l) for i, l in ne if l.startswith("RESULT:")]
    if len(res) != 1 or res[0][1] != RES0: bad("the log does not hold exactly one exit-0 RESULT line")
    if ne[-1][1] != RES0: bad("the last line is not the RESULT line")
    if len(headers) != 1: bad("the log does not hold exactly one header line")
    h = headers[0][1]
    hb = [x for x in h if x.startswith("branch=")]; hs = [x for x in h if x.startswith("sha=")]
    if hb != ["branch=" + br]: bad("the header branch is not " + br)
    if hs != ["sha=" + sha[:12]]: bad("the header sha is not the wanted commit")
    if cur < 1: bad("no CURRENT or AHEAD line carries the sha")
    fld("current_or_ahead", str(cur)); fld("exempt", str(ex))
    fld("verdict", "%d upstream(s) current or ahead; %d exempt%s" % (cur, ex, (" (" + "; ".join(reasons) + ")") if reasons else ""))
elif kind == "report":
    tag = a["tag"]
    if not lines or lines[0] != "# Release " + tag: bad("the report names another tag")
    for l in lines[1:]:
        if l.startswith(("- readiness", "- upstream parity", "- manual QA")):
            item(l)
else:
    unreadable("internal: unknown parser kind")
done()
PYEOF

# ---- small internals
_ev_reset() { local v; for v in "${!EV_F_@}"; do unset "$v"; done; EV_OUTCOME=UNREADABLE; EV_REASON="internal: not set"; EV_ITEMS=(); _EVF=(); _EVI=(); }
# _ev_set OUTCOME REASON: publishes fields and items ONLY on VALID; the outcome is assigned LAST
_ev_set() {
    local k
    if [ "$1" = VALID ]; then
        for k in "${!_EVF[@]}"; do printf -v "EV_F_$k" '%s' "${_EVF[$k]}"; done
        EV_ITEMS=("${_EVI[@]}")
    fi
    EV_REASON="$2"; EV_OUTCOME="$1"
}
_ev_key() { printf '%s' "${1//\//_}"; }
_ev_abs() { case "$1" in /*) printf '%s' "$1" ;; *) printf '%s/%s' "$PROJECT_ROOT" "$1" ;; esac; }
# _ev_rel_of KIND REF: sets _EV_REL (repo-relative path or ref); returns 1 for a kind without a path
_ev_rel_of() {
    local k="$1" ref="${2:-}"; local d="${RELEASE_EVIDENCE_DIR#"$PROJECT_ROOT"/}"
    case "$k" in
        retest) _EV_REL="${RETEST_EVIDENCE#"$PROJECT_ROOT"/}" ;;
        qa-record-latest) _EV_REL="${QA_EVIDENCE#"$PROJECT_ROOT"/}" ;;
        qa-approval) _EV_REL="${ENGINE_QA_APPROVAL#"$PROJECT_ROOT"/}" ;;
        huge-register) _EV_REL="${HUGE_BLOCKER_REGISTER#"$PROJECT_ROOT"/}" ;;
        qa-record-tag|qa-record-written) _EV_REL="$d/manual-qa-$(_ev_key "$ref").confirmed" ;;
        owed-item|owed-written) _EV_REL="$d/manual-qa-owed-$(_ev_key "$ref").md" ;;
        report|prev-report-lines) _EV_REL="$EV_REPORT_DIR_REL/$(_ev_key "$ref").md" ;;
        tag-object|tag-state) _EV_REL="refs/tags/$ref" ;;
        parity-log) if [ -n "$ref" ]; then _EV_REL="${ref#"$PROJECT_ROOT"/}"; else _EV_REL="${RUN_TMP:-.}/parity.log"; _EV_REL="${_EV_REL#"$PROJECT_ROOT"/}"; fi ;;
        changelog-entry) _EV_REL="${ref#"$PROJECT_ROOT"/}" ;;
        *) _EV_REL="-"; return 1 ;;
    esac
}
ev_path() {
    local r; _ev_rel_of "${1:-}" "${2:-}" || return 1; r="$_EV_REL"
    case "${1:-}" in
        tag-object|tag-state) printf '%s\n' "$r" ;;
        parity-log) if [ -n "${2:-}" ]; then printf '%s\n' "$(_ev_abs "$2")"; else printf '%s/parity.log\n' "${RUN_TMP:?RUN_TMP is not set}"; fi ;;
        *) printf '%s\n' "$(_ev_abs "$r")" ;;
    esac
}
ev_rel() {
    _ev_rel_of "${1:-}" "${2:-}" || return 1
    printf '%s\n' "$_EV_REL"
}

ev_init() {
    local h
    _ev_assign_paths
    if [[ -n ${RUN_START_HEAD+x} ]]; then [[ ${RUN_START_HEAD@a} == *r* ]] || unset RUN_START_HEAD; fi   # attribute only (a glob over the declare -p text would also read the VALUE); the +x guard keeps it safe under set -u
    if h="$(git -C "$PROJECT_ROOT" rev-parse --verify -q 'HEAD^{commit}' 2>/dev/null)" && [ -n "$h" ]; then
        if [ -n "${RUN_START_HEAD:-}" ]; then
            [ "$RUN_START_HEAD" = "$h" ] && return 0
            # only a READONLY value survives to here (a writable one was unset above) and it differs from HEAD: refuse, never run on it
            if declare -F die >/dev/null 2>&1; then die 2 "evidence: RUN_START_HEAD is readonly and differs from HEAD in $PROJECT_ROOT"; fi
            echo "evidence: RUN_START_HEAD is readonly and differs from HEAD in $PROJECT_ROOT" >&2; exit 2
        fi
        # a readonly EMPTY or valueless RUN_START_HEAD cannot be assigned: die 2 instead of printing "readonly variable" and returning 0
        if ! readonly RUN_START_HEAD="$h" 2>/dev/null; then
            if declare -F die >/dev/null 2>&1; then die 2 "evidence: RUN_START_HEAD is readonly and has no usable value in $PROJECT_ROOT"; fi
            echo "evidence: RUN_START_HEAD is readonly and has no usable value in $PROJECT_ROOT" >&2; exit 2
        fi
        return 0
    fi
    if declare -F die >/dev/null 2>&1; then die 2 "evidence: HEAD is not a commit in $PROJECT_ROOT (an unborn branch?): cannot take the run start commit"; fi
    echo "evidence: HEAD is not a commit in $PROJECT_ROOT: cannot take the run start commit" >&2; exit 2
}

# commit-field resolution: 0 resolved (_EV_SHA), 1 names no commit, 2 ambiguous, 3 unreadable
_ev_resolve() {
    local v="$1" out c t n=0 found=""
    [[ "$v" =~ ^[0-9a-f]{7,40}$ ]] || return 1
    out="$(git -C "$PROJECT_ROOT" rev-parse --disambiguate="$v" 2>/dev/null)" || return 3
    while IFS= read -r c; do
        [ -n "$c" ] || continue
        t="$(git -C "$PROJECT_ROOT" cat-file -t "$c" 2>/dev/null)" || return 3
        if [ "$t" = commit ] && [ "$c" != "$found" ]; then n=$((n+1)); found="$c"; fi
    done <<<"$out"
    [ "$n" -eq 0 ] && return 1
    [ "$n" -gt 1 ] && return 2
    _EV_SHA="$found"; return 0
}
# read helpers: set _EV_CONTENT and return 0, or set _EVR_OUT/_EVR_REASON and return 1
_ev_template_copy() { # content equal to any *.TEMPLATE of the evidence dir -> 0
    local f t
    for f in "$RELEASE_EVIDENCE_DIR"/*.TEMPLATE; do
        [ -f "$f" ] || continue
        t="$(cat -- "$f" 2>/dev/null; printf x)"; t="${t%x}"
        [ "$_EV_CONTENT" = "$t" ] && return 0
    done
    return 1
}
_ev_read_work() { # ABS_PATH
    local f="$1" sz
    if [ ! -e "$f" ] && [ ! -L "$f" ]; then _EVR_OUT=ABSENT; _EVR_REASON="no such file"; return 1; fi
    if [ ! -f "$f" ]; then _EVR_OUT=UNREADABLE; _EVR_REASON="not a regular file"; return 1; fi
    if [ ! -r "$f" ]; then _EVR_OUT=UNREADABLE; _EVR_REASON="not readable"; return 1; fi
    sz="$(stat -c %s -- "$f" 2>/dev/null)" || { _EVR_OUT=UNREADABLE; _EVR_REASON="cannot stat the file"; return 1; }
    if [ "$sz" -eq 0 ]; then _EVR_OUT=INVALID; _EVR_REASON="the file is empty (zero bytes)"; return 1; fi
    _EV_CONTENT="$(cat -- "$f" 2>/dev/null; printf x)" || { _EVR_OUT=UNREADABLE; _EVR_REASON="the read failed"; return 1; }
    _EV_CONTENT="${_EV_CONTENT%x}"
    if _ev_template_copy; then _EVR_OUT=INVALID; _EVR_REASON="the file is a copy of its TEMPLATE"; return 1; fi
    return 0
}
_ev_read_tracked() { # REL: the blob at RUN_START_HEAD, with the change-during-run check
    local rel="$1" rsh="${RUN_START_HEAD:-}" e h mode type sid hs sz
    if [ -z "$rsh" ]; then _EVR_OUT=UNREADABLE; _EVR_REASON="ev_init was not called (no RUN_START_HEAD)"; return 1; fi
    e="$(git -C "$PROJECT_ROOT" ls-tree --format='%(objectmode) %(objecttype) %(objectname)' "$rsh" -- "$rel" 2>/dev/null)" || { _EVR_OUT=UNREADABLE; _EVR_REASON="git ls-tree failed at the run start commit"; return 1; }
    h="$(git -C "$PROJECT_ROOT" ls-tree --format='%(objectmode) %(objecttype) %(objectname)' HEAD -- "$rel" 2>/dev/null)" || { _EVR_OUT=UNREADABLE; _EVR_REASON="git ls-tree failed at HEAD"; return 1; }
    if [ -z "$e" ]; then
        if [ -n "$h" ] || [ -e "$PROJECT_ROOT/$rel" ] || [ -L "$PROJECT_ROOT/$rel" ]; then
            _EVR_OUT=INVALID; _EVR_REASON="not tracked at the commit this run started from (commit it first, through the project's declared delivery path)"; return 1
        fi
        _EVR_OUT=ABSENT; _EVR_REASON="no such file at the run start commit"; return 1
    fi
    read -r mode type sid <<<"$e"
    if [ "$type" != blob ] || { [ "$mode" != 100644 ] && [ "$mode" != 100755 ]; }; then _EVR_OUT=INVALID; _EVR_REASON="not a regular file in git (mode $mode, type $type)"; return 1; fi
    if [ "$h" != "$e" ]; then _EVR_OUT=INVALID; _EVR_REASON="changed during this run (HEAD:$rel differs from the run start commit)"; return 1; fi
    git -C "$PROJECT_ROOT" diff --quiet "$rsh" -- "$rel" 2>/dev/null; hs=$?
    if [ "$hs" -eq 1 ]; then _EVR_OUT=INVALID; _EVR_REASON="changed during this run (the working tree differs from the run start commit)"; return 1; fi
    if [ "$hs" -ne 0 ]; then _EVR_OUT=UNREADABLE; _EVR_REASON="git diff failed"; return 1; fi
    sz="$(git -C "$PROJECT_ROOT" cat-file -s "$sid" 2>/dev/null)" || { _EVR_OUT=UNREADABLE; _EVR_REASON="cannot size the blob"; return 1; }
    if [ "$sz" -eq 0 ]; then _EVR_OUT=INVALID; _EVR_REASON="the file is empty (zero bytes)"; return 1; fi
    _EV_CONTENT="$(git -C "$PROJECT_ROOT" cat-file blob "$sid" 2>/dev/null; printf x)" || { _EVR_OUT=UNREADABLE; _EVR_REASON="cannot read the blob"; return 1; }
    _EV_CONTENT="${_EV_CONTENT%x}"
    if _ev_template_copy; then _EVR_OUT=INVALID; _EVR_REASON="the file is a copy of its TEMPLATE"; return 1; fi
    return 0
}
# _ev_parse PARSERKIND FIELDS... -- k=v ...: runs the ONE child over _EV_CONTENT. 0 parsed (fields in _EVF, items in _EVI),
# 1 rule failure (_EVR_REASON), 2 unreadable (_EVR_REASON). The declared field list is the words before "--".
_ev_parse() {
    local pk="$1"; shift
    local -a fields=() args=(); local seen=0
    while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do fields+=("$1"); shift; done
    [ "$#" -gt 0 ] && shift
    args=("$@")
    local out t n v after=0 rule="" unr="" f ok
    _EVF=(); _EVI=()
    out="$(printf '%s' "$_EV_CONTENT" | python3 -I -c "$_EV_PY" "$pk" "${args[@]}" 2>/dev/null)" || { _EVR_REASON="the parser failed to run"; return 2; }
    while IFS=$'\t' read -r t n v; do
        if [ "$after" -eq 1 ]; then _EVR_REASON="the parser printed lines after EVPARSED"; return 2; fi
        case "$t" in
            F) ok=0; for f in "${fields[@]}"; do [ "$f" = "$n" ] && ok=1; done
               [ "$ok" -eq 1 ] || { _EVR_REASON="the parser returned an undeclared field '$n'"; return 2; }
               _EVF[$n]="$v" ;;
            I) _EVI+=("$n${v:+$'\t'$v}") ;;
            R) [ -n "$rule" ] || rule="$v" ;;
            U) [ -n "$unr" ] || unr="$n${v:+ $v}" ;;
            EVPARSED) [ "$n" = "$pk" ] || { _EVR_REASON="wrong EVPARSED kind"; return 2; }; after=1; seen=1 ;;
            "") ;;
            *) _EVR_REASON="the parser printed an unknown record"; return 2 ;;
        esac
    done <<<"$out"
    [ "$seen" -eq 1 ] || { _EVR_REASON="the parser produced no EVPARSED record"; return 2; }
    [ -z "$unr" ] || { _EVR_REASON="$unr"; return 2; }
    [ -z "$rule" ] || { _EVR_REASON="$rule"; return 1; }
    return 0
}
_ev_parsed_result() { # after _ev_parse: translate its code into the outcome; returns 0 when parsed
    case "$1" in 0) return 0 ;; 1) _ev_set INVALID "$_EVR_REASON" ;; *) _ev_set UNREADABLE "$_EVR_REASON" ;; esac
    return 1
}
_ev_fail_read() { _ev_set "$_EVR_OUT" "$_EVR_REASON"; }
# commit freshness for hand records: resolves the commit field, ancestor of HEAD, not stale.
_ev_commit_checks() { # COMMITTEXT NOSTALE(0|1) LABEL -> 0 ok (_EV_SHA set) ; else outcome set, return 1
    local c="$1" nostale="$2" label="$3" rc a tmp meta p om nm hit changed="" cnt=0
    _ev_resolve "$c"; rc=$?
    case "$rc" in
        0) ;; 1) _ev_set INVALID "the $label names no commit in this repository ($c)"; return 1 ;;
        2) _ev_set INVALID "the $label names an ambiguous short sha ($c)"; return 1 ;;
        *) _ev_set UNREADABLE "the commit of the $label could not be resolved"; return 1 ;;
    esac
    [ "$nostale" = 1 ] && return 0
    git -C "$PROJECT_ROOT" merge-base --is-ancestor "$_EV_SHA" HEAD 2>/dev/null; a=$?
    if [ "$a" -eq 1 ]; then _ev_set INVALID "the $label names ${_EV_SHA:0:12}, which is not an ancestor of HEAD"; return 1; fi
    if [ "$a" -ne 0 ]; then _ev_set UNREADABLE "git merge-base failed"; return 1; fi
    # the SAME rule as release_all.sh non_generated_changes (CON-PENDING-V74-EVIDENCE-SH-COMMIT-CHECKS-WEAKER; a parity suite runs both):
    # `git diff --raw -z --no-renames --ignore-submodules=none` (-z: a path is compared as it is, never quoted). A path counts when
    # (1) it is outside EV_GENERATED_PATH_RE, or (2) its NEW mode is 120000 / 160000, or (3) an EXISTING file (old and new mode both
    # non-000000) changed its mode to something other than 100644. A failing diff is UNREADABLE, never "nothing changed".
    tmp="$(mktemp "${RUN_TMP:-${TMPDIR:-/tmp}}/evstale.XXXXXX")" || { _ev_set UNREADABLE "no temp file for the staleness diff"; return 1; }
    if ! git -C "$PROJECT_ROOT" diff --raw -z --no-renames --ignore-submodules=none "$_EV_SHA..HEAD" >"$tmp" 2>/dev/null; then
        rm -f -- "${tmp:?}"; _ev_set UNREADABLE "git diff failed"; return 1
    fi
    while IFS= read -r -d '' meta && IFS= read -r -d '' p; do
        om="${meta#:}"; om="${om%% *}"; nm="${meta#:* }"; nm="${nm%% *}"; hit=0
        if [[ ! "$p" =~ $EV_GENERATED_PATH_RE ]]; then hit=1
        elif [ "$nm" = 120000 ] || [ "$nm" = 160000 ]; then hit=1
        elif [ "$om" != 000000 ] && [ "$nm" != 000000 ] && [ "$nm" != 100644 ] && [ "$om" != "$nm" ]; then hit=1
        fi
        if [ "$hit" = 1 ]; then cnt=$((cnt+1)); [ "$cnt" -le 3 ] && changed="$changed ${p//[$'\n\t']/?}"; fi
    done <"$tmp"
    rm -f -- "${tmp:?}"
    if [ "$cnt" -gt 0 ]; then _ev_set INVALID "the $label is stale: the code changed since ${_EV_SHA:0:12} ($cnt path(s):$changed)"; return 1; fi
    return 0
}
# the approval core: 0 approved; 1 not (reason in _EVA_REASON, outcome in _EVA_OUT). Touches no caller _EVF.
_ev_approval_core() {
    local rel="${ENGINE_QA_APPROVAL#"$PROJECT_ROOT"/}" rc
    if ! _ev_read_tracked "$rel"; then _EVA_OUT="$_EVR_OUT"; _EVA_REASON="$_EVR_REASON"; return 1; fi
    _ev_parse approval approved_by decision --; rc=$?
    case "$rc" in 0) _EVA_APPROVED_BY="${_EVF[approved_by]}"; _EVA_DECISION="${_EVF[decision]}"; return 0 ;; 1) _EVA_OUT=INVALID ;; *) _EVA_OUT=UNREADABLE ;; esac
    _EVA_REASON="$_EVR_REASON"; return 1
}

# ---- kinds
_ev_k_retest() { local mode="${1:-}" rc c
    _ev_read_work "$RETEST_EVIDENCE" || { _ev_fail_read; return; }
    _ev_parse retest commit --; rc=$?; _ev_parsed_result "$rc" || return
    c="${_EVF[commit]}"
    _ev_commit_checks "$c" "$([ "$mode" = no-stale ] && echo 1 || echo 0)" "retest record" || return
    _EVF=([commit]="$_EV_SHA"); _ev_set VALID "ok"
}
_ev_qa_common() { # TAG(or empty): after a successful read; parses and applies the engine-written rule; sets _EVF
    local tag="$1" rc rv wt cm eng tg dt
    _ev_parse qa-record reviewer what commit engine_written tag date -- "tag=$tag"; rc=$?; _ev_parsed_result "$rc" || return 1
    rv="${_EVF[reviewer]}"; wt="${_EVF[what]}"; cm="${_EVF[commit]}"; eng="${_EVF[engine_written]}"; tg="${_EVF[tag]-}"; dt="${_EVF[date]-}"
    if [ "$eng" = 1 ]; then
        if ! _ev_approval_core; then _ev_set INVALID "the record is engine-written and needs a VALID operator approval (qa-approval: ${_EVA_OUT}: ${_EVA_REASON})"; return 1; fi
    fi
    _EVF=([reviewer]="$rv" [what]="$wt" [commit]="$cm" [engine_written]="$eng"); [ -z "$tg" ] || _EVF[tag]="$tg"; [ -z "$dt" ] || _EVF[date]="$dt"
    return 0
}
_ev_k_qa_record_latest() {
    _ev_read_work "$QA_EVIDENCE" || { _ev_fail_read; return; }
    _ev_qa_common "" || return
    _ev_commit_checks "${_EVF[commit]}" 0 "manual-QA record" || return
    _EVF[commit]="$_EV_SHA"; _ev_set VALID "ok"
}
_ev_k_qa_record_tag() { local tag="$1" want="${2:-}" rc
    [ -n "$tag" ] || { _ev_set UNREADABLE "no tag given"; return; }
    [[ "$want" =~ ^[0-9a-f]{40}$ ]] || { _ev_set UNREADABLE "WANT must be the full 40-hex peeled commit of the tag"; return; }
    _ev_rel_of qa-record-tag "$tag"; _ev_read_tracked "$_EV_REL" || { _ev_fail_read; return; }
    _ev_qa_common "$tag" || return
    _ev_resolve "${_EVF[commit]}"; rc=$?
    case "$rc" in 0) ;; 1) _ev_set INVALID "the record names no commit in this repository (${_EVF[commit]})"; return ;; 2) _ev_set INVALID "the record names an ambiguous short sha (${_EVF[commit]})"; return ;; *) _ev_set UNREADABLE "the commit could not be resolved"; return ;; esac
    if [ "$_EV_SHA" != "$want" ]; then _ev_set INVALID "the record names ${_EV_SHA:0:12}, not the tagged commit ${want:0:12}"; return; fi
    _EVF[commit]="$_EV_SHA"; _ev_set VALID "ok"
}
_ev_k_qa_record_written() { local tag="$1" want="${2:-}" which="${3:-}" rc f
    [[ "$want" =~ ^[0-9a-f]{40}$ ]] || { _ev_set UNREADABLE "WANT must be the full 40-hex commit"; return; }
    if [ "$which" = latest ]; then f="$QA_EVIDENCE"; else _ev_rel_of qa-record-written "$tag"; f="$(_ev_abs "$_EV_REL")"; fi
    _ev_read_work "$f" || { _ev_fail_read; return; }
    _ev_parse qa-record reviewer what commit engine_written tag date -- "tag=$tag"; rc=$?; _ev_parsed_result "$rc" || return
    _ev_resolve "${_EVF[commit]}"; rc=$?
    [ "$rc" -eq 0 ] || { _ev_set INVALID "the record commit does not resolve to one commit"; return; }
    [ "$_EV_SHA" = "$want" ] || { _ev_set INVALID "the record names ${_EV_SHA:0:12}, not ${want:0:12}"; return; }
    _EVF[commit]="$_EV_SHA"; _ev_set VALID "ok"
}
_ev_k_qa_approval() {
    if _ev_approval_core; then _EVF=([approved_by]="$_EVA_APPROVED_BY" [decision]="$_EVA_DECISION"); _ev_set VALID "ok"; else _ev_set "$_EVA_OUT" "$_EVA_REASON"; fi
}
_ev_k_huge_register() { local rc rows lc rel
    rel="${HUGE_BLOCKER_REGISTER#"$PROJECT_ROOT"/}"
    _ev_read_tracked "$rel" || { _ev_fail_read; return; }
    _ev_parse register rows --; rc=$?; _ev_parsed_result "$rc" || return
    rows="${_EVF[rows]}"
    lc="$(git -C "$PROJECT_ROOT" log -1 --format='%H by %an' "$RUN_START_HEAD" -- "$rel" 2>/dev/null)" || { _ev_set UNREADABLE "git log failed"; return; }
    [ -n "$lc" ] || lc="no commit"
    _EVF=([rows]="$rows" [last_change]="$lc"); _ev_set VALID "ok"
}
_ev_owed_eval() { # KEY MODE(tracked|work): sets the outcome; returns 0 iff VALID
    local key="$1" mode="$2" rel rc
    rel="${RELEASE_EVIDENCE_DIR#"$PROJECT_ROOT"/}/manual-qa-owed-$key.md"
    if [ "$mode" = tracked ]; then _ev_read_tracked "$rel" || { _ev_fail_read; return 1; }; else _ev_read_work "$PROJECT_ROOT/$rel" || { _ev_fail_read; return 1; }; fi
    _ev_parse owed item tag -- "key=$key"; rc=$?; _ev_parsed_result "$rc" || return 1
    _ev_set VALID "ok"; return 0
}
_ev_k_owed_item() { _ev_owed_eval "$(_ev_key "$1")" tracked; }
_ev_k_owed_written() { _ev_owed_eval "$(_ev_key "$1")" work; }
_ev_k_changelog_entry() { local rel="$1" tag="${2:-}" f rc
    [ -n "$rel" ] && [ -n "$tag" ] || { _ev_set UNREADABLE "changelog path and tag are required"; return; }
    f="$(_ev_abs "$rel")"
    if ! _ev_read_work "$f"; then
        if [ "$_EVR_OUT" = ABSENT ]; then _EVR_OUT=UNREADABLE; _EVR_REASON="no CHANGELOG at $rel (the caller checks that the file exists first)"; fi
        _ev_fail_read; return
    fi
    _ev_parse changelog -- "tag=$tag" "pending=$QA_PENDING_TEXT"; rc=$?; _ev_parsed_result "$rc" || return
    _ev_set VALID "ok"
}
_ev_tag_subject() { # REF -> prints the tag message's first line
    local o; o="$(git -C "$PROJECT_ROOT" cat-file tag "$1" 2>/dev/null)" || return 1
    awk 'f{print; exit} /^$/{f=1}' <<<"$o"
}
_ev_k_tag_object() { local tag="$1" want="${2:-}" mode="${3:-}" ref t peeled subj rc
    [ -n "$tag" ] || { _ev_set UNREADABLE "no tag given"; return; }
    [[ "$want" =~ ^[0-9a-f]{40}$ ]] || { _ev_set UNREADABLE "WANT must be the full 40-hex commit"; return; }
    case "$mode" in before-tag|after-tag|prerelease) ;; *) _ev_set UNREADABLE "MODE must be before-tag, after-tag or prerelease"; return ;; esac
    ref="refs/tags/$tag"
    git -C "$PROJECT_ROOT" rev-parse --verify -q "$ref" >/dev/null 2>&1; rc=$?
    [ "$rc" -eq 1 ] && { _ev_set ABSENT "no such tag"; return; }
    [ "$rc" -eq 0 ] || { _ev_set UNREADABLE "git rev-parse failed"; return; }
    t="$(git -C "$PROJECT_ROOT" cat-file -t "$ref" 2>/dev/null)" || { _ev_set UNREADABLE "git cat-file failed"; return; }
    [ "$t" = tag ] || { _ev_set INVALID "not an annotated tag object (it is a $t)"; return; }
    peeled="$(git -C "$PROJECT_ROOT" rev-parse --verify -q "$ref^{commit}" 2>/dev/null)" || { _ev_set INVALID "the tag does not peel to a commit"; return; }
    [[ "$peeled" =~ ^[0-9a-f]{40}$ ]] || { _ev_set UNREADABLE "peeled value is not a 40-hex sha"; return; }
    subj="$(_ev_tag_subject "$ref")" || { _ev_set UNREADABLE "cannot read the tag message"; return; }
    if [ "$mode" = after-tag ]; then
        [[ "$subj" == *"$QA_PENDING_TEXT"* ]] || { _ev_set INVALID "the tag message does not carry the label '$QA_PENDING_TEXT'"; return; }
    else
        [[ "$subj" != *"$QA_PENDING_TEXT"* ]] || { _ev_set INVALID "the tag message carries the pending label in mode $mode"; return; }
    fi
    [ "$peeled" = "$want" ] || { _ev_set INVALID "the tag peels to ${peeled:0:12}, not ${want:0:12}"; return; }
    _EVF=([peeled]="$peeled"); _ev_set VALID "ok"
}
_ev_k_tag_state() { local tag="$1" ref t peeled subj st rc
    [ -n "$tag" ] || { _ev_set UNREADABLE "no tag given"; return; }
    ref="refs/tags/$tag"
    git -C "$PROJECT_ROOT" rev-parse --verify -q "$ref" >/dev/null 2>&1; rc=$?
    [ "$rc" -eq 1 ] && { _ev_set ABSENT "no such tag"; return; }
    [ "$rc" -eq 0 ] || { _ev_set UNREADABLE "git rev-parse failed"; return; }
    t="$(git -C "$PROJECT_ROOT" cat-file -t "$ref" 2>/dev/null)" || { _ev_set UNREADABLE "git cat-file failed"; return; }
    peeled="$(git -C "$PROJECT_ROOT" rev-parse --verify -q "$ref^{commit}" 2>/dev/null)" || { _ev_set INVALID "the tag does not point at a commit (type $t)"; return; }
    [[ "$peeled" =~ ^[0-9a-f]{40}$ ]] || { _ev_set UNREADABLE "peeled value is not a 40-hex sha"; return; }
    case "$t" in
        commit) st=lightweight ;;
        tag) subj="$(_ev_tag_subject "$ref")" || { _ev_set UNREADABLE "cannot read the tag message"; return; }
             if [[ "$subj" == *"$QA_PENDING_TEXT"* ]]; then st=annotated-labelled; else st=annotated-unlabelled; fi ;;
        *) _ev_set INVALID "the tag points at a $t"; return ;;
    esac
    _EVF=([state]="$st" [peeled]="$peeled"); _ev_set VALID "ok"
}
_ev_k_parity_log() { local ref="$1" want="${2:-}" prc sha br f r2 rc
    [[ "$want" =~ ^[0-9]+:[0-9a-f]{40}:.+$ ]] || { _ev_set UNREADABLE "WANT must be <rc>:<sha40>:<branch>"; return; }
    prc="${want%%:*}"; r2="${want#*:}"; sha="${r2%%:*}"; br="${r2#*:}"
    if [ -n "$ref" ]; then f="$(_ev_abs "$ref")"; else f="${RUN_TMP:?RUN_TMP is not set}/parity.log"; fi
    _ev_read_work "$f" || { _ev_fail_read; return; }
    _ev_parse parity current_or_ahead exempt verdict -- "rc=$prc" "sha=$sha" "branch=$br"; rc=$?; _ev_parsed_result "$rc" || return
    _ev_set VALID "ok"
}
_ev_k_prev_report() { local tag="$1" rc
    [ -n "$tag" ] || { _ev_set UNREADABLE "no tag given"; return; }
    _ev_rel_of prev-report-lines "$tag"; _ev_read_work "$(_ev_abs "$_EV_REL")" || { _ev_fail_read; return; }
    _ev_parse report -- "tag=$tag"; rc=$?; _ev_parsed_result "$rc" || return
    _ev_set VALID "ok"
}

ev_probe() {
    local -; set +eu; set -o pipefail
    _ev_reset
    local kind="${1:-}" ref="${2:-}" want="${3:-}" mode="${4:-}"
    case "$kind" in
        retest) _ev_k_retest "$mode" ;;
        qa-record-latest) _ev_k_qa_record_latest ;;
        qa-record-tag) _ev_k_qa_record_tag "$ref" "$want" ;;
        qa-record-written) _ev_k_qa_record_written "$ref" "$want" "$mode" ;;
        qa-approval) _ev_k_qa_approval ;;
        huge-register) _ev_k_huge_register ;;
        owed-item) _ev_k_owed_item "$ref" ;;
        owed-written) _ev_k_owed_written "$ref" ;;
        changelog-entry) _ev_k_changelog_entry "$ref" "$want" ;;
        tag-object) _ev_k_tag_object "$ref" "$want" "$mode" ;;
        tag-state) _ev_k_tag_state "$ref" ;;
        parity-log) _ev_k_parity_log "$ref" "$want" ;;
        prev-report-lines) _ev_k_prev_report "$ref" ;;
        *) _ev_set UNREADABLE "unknown evidence kind '$kind'" ;;
    esac
    return 0
}
ev_require() {
    local -; set +eu
    ev_probe "$@"
    [ "$EV_OUTCOME" = VALID ] && return 0
    local rel; rel="$(ev_rel "${1:-}" "${2:-}" 2>/dev/null)" || rel="-"
    printf 'evidence %s %s: %s: %s\n' "${1:-?}" "$rel" "$EV_OUTCOME" "$EV_REASON" >&2
    return 1
}
ev_list() {
    local -; set +eu; set -o pipefail
    _ev_reset
    local kind="${1:-}" out name key ty tn tp ts dirrel base rsh k2; local -a keys=()
    case "$kind" in
        owed-items)
            rsh="${RUN_START_HEAD:-}"; [ -n "$rsh" ] || { _ev_set UNREADABLE "ev_init was not called"; return 0; }
            dirrel="${RELEASE_EVIDENCE_DIR#"$PROJECT_ROOT"/}"
            out="$(git -C "$PROJECT_ROOT" -c core.quotepath=false ls-tree --name-only "$rsh" -- "$dirrel/" 2>/dev/null)" || { _ev_set UNREADABLE "git ls-tree failed"; return 0; }
            while IFS= read -r name; do
                [ -n "$name" ] || continue
                base="${name##*/}"
                case "$base" in manual-qa-owed-*.md) ;; *) continue ;; esac
                key="${base#manual-qa-owed-}"; key="${key%.md}"
                if ! _ev_owed_eval "$key" tracked; then _ev_set "$EV_OUTCOME" "owed file $name: $EV_OUTCOME: $EV_REASON"; return 0; fi
                keys+=("$key")
            done <<<"$out"
            _EVF=(); _EVI=("${keys[@]}"); _ev_set VALID "ok" ;;
        earlier-pending-tags)
            out="$(git -C "$PROJECT_ROOT" for-each-ref --merged HEAD --format='%(objecttype)%09%(refname:lstrip=2)%09%(*objectname)%09%(contents:subject)' refs/tags 2>/dev/null)" || { _ev_set UNREADABLE "git for-each-ref failed"; return 0; }
            while IFS=$'\t' read -r ty tn tp ts; do
                [ -n "$tn" ] || continue; [ "$ty" = tag ] || continue
                case "$ts" in *"$QA_PENDING_TEXT"*) ;; *) continue ;; esac
                _EVI+=("$tn $tp")
            done <<<"$out"
            _ev_set VALID "ok" ;;
        all-tags)
            out="$(git -C "$PROJECT_ROOT" for-each-ref --format='%(refname:lstrip=2)' refs/tags 2>/dev/null)" || { _ev_set UNREADABLE "git for-each-ref failed"; return 0; }
            while IFS= read -r tn; do [ -n "$tn" ] && _EVI+=("$tn"); done <<<"$out"
            _ev_set VALID "ok" ;;
        *) _ev_set UNREADABLE "unknown list kind '$kind'" ;;
    esac
    return 0
}
ev_show_tail() {
    local -; set +eu
    local kind="${1:-}" ref="" n f
    if [ "$#" -ge 3 ]; then ref="${2:-}"; n="${3:-}"; else n="${2:-}"; fi
    case "$n" in ''|*[!0-9]*) return 0 ;; esac
    f="$(ev_path "$kind" "$ref" 2>/dev/null)" || return 0
    [ -f "$f" ] && [ -r "$f" ] || return 0
    tail -n "$n" -- "$f" >&2 2>/dev/null
    return 0
}
ev_classify_dirty() {
    local -; set +eu
    local p="${1:-}" tag="${2:-}" st="${3:-M}" d b k
    d="${RELEASE_EVIDENCE_DIR#"$PROJECT_ROOT"/}"
    EV_CLASS=allowed; EV_REASON="not release evidence"
    case "$p" in "$d"/*) ;; *) return 0 ;; esac
    b="${p#"$d"/}"
    case "$b" in */*) EV_CLASS=refused; EV_REASON="$p is under the evidence directory in a subdirectory the engine does not own"; return 1 ;; esac
    case "$b" in
        retest-latest.json|manual-qa-latest.confirmed) EV_REASON="a working record the engine does not read as tracked evidence"; return 0 ;;
        manual-qa-owed-*.md)
            k="${b#manual-qa-owed-}"; k="${k%.md}"
            if [ "$k" = "$(_ev_key "$tag")" ] && [ "${st:0:1}" != D ]; then EV_REASON="the owed file of this tag"; return 0; fi
            if [ "$k" = "$(_ev_key "$tag")" ]; then EV_CLASS=refused; EV_REASON="$p is the owed file of this tag and must not be deleted"; return 1; fi
            EV_CLASS=refused; EV_REASON="$p is a leftover owed file of tag '$k', which this run is not cutting"; return 1 ;;
    esac
    EV_CLASS=refused; EV_REASON="release evidence $p is not committed (or was removed): the engine will not commit hand-maintained evidence for you"
    return 1
}

# ---- writers
_ev_after_hook() { if declare -F ev__after_write_hook >/dev/null 2>&1; then ev__after_write_hook "$1"; fi; return 0; }
_ev_write_file() { # ABSDEST CONTENT: temp + mv in the destination directory
    local dest="$1" content="$2" dir tmp
    dir="$(dirname -- "$dest")"
    mkdir -p -- "$dir" 2>/dev/null || return 1
    tmp="$(mktemp "$dir/.ev-write.XXXXXX" 2>/dev/null)" || return 1
    if printf '%s' "$content" >"$tmp" && mv -f -- "$tmp" "$dest"; then return 0; fi
    rm -f -- "${tmp:?}" 2>/dev/null; return 1
}
_ev_wfail() { printf 'evidence write %s: %s\n' "$1" "$2" >&2; }
ev_write() {
    local -; set +eu; set -o pipefail
    local kind="${1:-}"; shift || true
    case "$kind" in
        retest)
            local commit="${1:-}" logp="${2:-}" json at
            at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
            json="$(python3 -I -c 'import json,sys
d={"commit":sys.argv[1],"rc":0,"at":sys.argv[2],"suite":"run_full_suite.sh --include-heavy"}
if sys.argv[3]: d["log"]=sys.argv[3]
print(json.dumps(d))' "$commit" "$at" "$logp")" || { _ev_wfail retest "cannot build the record"; return 1; }
            _ev_write_file "$RETEST_EVIDENCE" "$json
" || { _ev_wfail retest "cannot write ${RETEST_EVIDENCE#"$PROJECT_ROOT"/}"; return 1; }
            _ev_after_hook "$RETEST_EVIDENCE"
            ev_probe retest "" "" no-stale ;;
        owed)
            local tag="${1:-}" item="${2:-}" f
            [ -n "$tag" ] && [ -n "$item" ] || { _ev_wfail owed "TAG and ITEM are required"; return 1; }
            f="$RELEASE_EVIDENCE_DIR/manual-qa-owed-$(_ev_key "$tag").md"
            _ev_write_file "$f" "$(printf '# Owed: manual-QA confirmation for %s\n\n- item: `%s` (a PLACEHOLDER id: it is NOT yet registered in the workable-items tracker, §11.4.202)\n- tag: `%s` — %s\n- owed: the human §11.4.185 confirmation, recorded with\n  `bash scripts/release/release_all.sh --confirm-manual-qa %s --reviewer <id> --what <build and flows tested>`\n- the next --qa-after-tag production release is refused until `manual-qa-%s.confirmed` exists\n- opened by release_all.sh at %s' \
                "$tag" "$item" "$tag" "$QA_PENDING_TEXT" "$tag" "$(_ev_key "$tag")" "$(date -u +%Y-%m-%dT%H:%M:%SZ)")
" || { _ev_wfail owed "cannot write ${f#"$PROJECT_ROOT"/}"; return 1; }
            _ev_after_hook "$f"
            ev_probe owed-written "$tag" ;;
        qa-record)
            local tag="${1:-}" sha="${2:-}" rev="${3:-}" what="${4:-}" fnd="${5:-}" f content
            [ -n "$tag" ] && [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || { _ev_wfail qa-record "TAG and a full 40-hex SHA are required"; return 1; }
            case "$tag" in */*|*[[:space:]]*|.*) _ev_wfail qa-record "tag '$tag' cannot be used in a file name"; return 1 ;; esac
            if [[ "$rev$what$fnd" == *[[:cntrl:]]* ]]; then _ev_wfail qa-record "a control character in reviewer, what or findings"; return 1; fi
            f="$RELEASE_EVIDENCE_DIR/manual-qa-$tag.confirmed"
            if [ -e "$f" ] || [ -L "$f" ]; then _ev_wfail qa-record "${f#"$PROJECT_ROOT"/} already exists; a confirmation is never overwritten"; return 1; fi
            content="$(printf 'commit: %s\ntag: %s\ndate: %s\nreviewer: %s\nwhat: %s\nfindings: %s\nrecorded-by: release_all.sh --confirm-manual-qa after a yes read from a terminal\nengine-written: yes\nindependence: unverified — no independence tier of the closed set instance|model|capability is established' \
                "$sha" "$tag" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$rev" "$what" "$fnd")
"
            _ev_write_file "$f" "$content" || { _ev_wfail qa-record "cannot write ${f#"$PROJECT_ROOT"/}"; return 1; }
            if ! cp -- "$f" "$QA_EVIDENCE" 2>/dev/null; then _ev_wfail qa-record "cannot place ${QA_EVIDENCE#"$PROJECT_ROOT"/}"; return 1; fi
            _ev_after_hook "$f"; _ev_after_hook "$QA_EVIDENCE"
            ev_probe qa-record-written "$tag" "$sha"
            if [ "$EV_OUTCOME" != VALID ]; then printf 'evidence write qa-record: read-back of %s: %s: %s\n' "${f#"$PROJECT_ROOT"/}" "$EV_OUTCOME" "$EV_REASON" >&2; return 1; fi
            ev_probe qa-record-written "$tag" "$sha" latest
            if [ "$EV_OUTCOME" != VALID ]; then printf 'evidence write qa-record: read-back of %s: %s: %s\n' "${QA_EVIDENCE#"$PROJECT_ROOT"/}" "$EV_OUTCOME" "$EV_REASON" >&2; return 1; fi ;;
        *) _ev_wfail "$kind" "unknown writer"; return 1 ;;
    esac
    [ "$EV_OUTCOME" = VALID ] && return 0
    printf 'evidence write %s: read-back: %s: %s\n' "$kind" "$EV_OUTCOME" "$EV_REASON" >&2
    return 1
}
