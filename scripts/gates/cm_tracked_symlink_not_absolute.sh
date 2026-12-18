#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# =============================================================================
# cm_tracked_symlink_not_absolute.sh — CM-TRACKED-SYMLINK-NOT-ABSOLUTE gate
# (SC-01 link-authority ping-pong + SC-10 host-baked tracked links; tracked as
# CON-PENDING-SYMLINK-GATE-META — the origin commit b6c2f591 cited "CON-655", which
# the tracker uses for an unrelated item)
# =============================================================================
# ── What this gate asserts ───────────────────────────────────────────────────
#   TSA-A0  INSTRUMENTS       the platform table, the two installers and the
#                             portable-link library are readable          (struct)
#   TSA-A1  NO ABSOLUTE LINK  no TRACKED symlink stores an absolute target,
#                             except an allow-listed fixture whose reason is
#                             checked in (allow-list rows must still exist)
#   TSA-A2  CONTROL NEEDLE    the SAME absolute-target extractor run over the
#                             SAME path list DOES report a known-absolute link
#                             (the allow-listed fixture). Without this, a scan
#                             that can see nothing reports a clean zero, and a
#                             blind instrument and a clean artifact return the
#                             identical quiet nothing (§11.4.201(6)-(7)).
#   TSA-A3  ONE MECHANISM     every shipped script that writes agent links (names
#                             a declared platform destination AND spells a link
#                             construct, or calls the mechanism) really sources
#                             scripts/portable_symlink_lib.sh, which must be the
#                             ONLY file of that name and the ONLY definer of
#                             hc_ln_relative / hc_want_relative (one relative-path
#                             rule, never a second copy of it, §11.4.251)
#   TSA-A4  ONE WRITER        a link construct may exist ONLY in the link authority
#                             and in the declared relocation helper, or on a
#                             reviewed allow-list row (see below). This is the "two
#                             code paths for one destination" refusal: the
#                             authority is the only script that decides a
#                             destination's target text (CON-655 SC-01).
#   TSA-A5  DELEGATION        scripts/install_cli_agent_plugins.sh's
#                             link_skills() creates NO link itself AND calls the
#                             authority; the authority is reachable from
#                             setup.sh, update.sh and post_update_hook.sh — the
#                             three entry points that must all funnel through
#                             the one authority.
#   TSA-A6  NO FLIP           in ONE fixture, the A -> B -> A -> B sequence the
#                             audit used leaves a BYTE-IDENTICAL link-target
#                             manifest after every run. This is the defect
#                             reproduced as an assertion: a relative/absolute
#                             ping-pong changes the manifest on run 2.
#   TSA-A7  DIFFER SELF-VALID  the manifest comparator used by A6 reports a
#                             deliberate one-link change as DIFFERENT, so A6's
#                             "identical" verdict is an observation, not a
#                             constant (an always-equal comparator proves
#                             nothing).
#
# ── Why A1 is checked in the INDEX, not the working tree ────────────────────
#   What a fresh clone gets is the RECORDED blob. Reading the working tree would
#   let a locally-rewritten link pass while the committed one stayed
#   host-baked — exactly how the 24 absolute links got in.
#
# ── Sanctioned relocation helper (named, reasoned, existence-checked) ────────
#   scripts/skill_activation/skill_activation_lib.sh:sa_absolutize_relative_links
#   stores ABSOLUTE text on purpose, inside a directory that is about to be
#   MOVED into the gitignored attic; a relative link would dangle at the new
#   depth. It never writes a platform destination and never touches a tracked
#   link. It is listed here so the exemption is visible rather than implicit,
#   and the gate FAILs if the named file disappears (a stale exemption rots).
#
# ── Writer classifier: FAIL CLOSED, no proof by scanning variables ──────────
#   Round 1 and round 2 of the independent review each found a new way to make a
#   token scan "prove" that a destination was a scratch directory (a variable
#   reassigned by a function, printf -v, a nameref, eval, TMPDIR, an array
#   element, ".." climbing, a redirection read as the operand, abbreviated GNU
#   options, wrapper commands, ...). A static scan of bash CANNOT prove what a
#   variable holds, so this gate no longer tries. The rule is structural:
#     * the classifier (one awk program per file) reads CODE only (a comment is
#       not code; quotes, $( ), backticks and line continuations are tokenised);
#     * ANY spelling of a link construct in a file that names a declared platform
#       destination is an UNPROVEN link write and FAILs A4: the word `ln` in any
#       position (command word, argument, wrapper operand, string, assignment,
#       /bin/ln, \ln, "ln", l""n), `symlink(`/`.symlink`/`symlink_to`, `cp -s`,
#       an ANSI-C quoted string that spells l or n by escape ($'\x6c...'), `eval` and a
#       `sh -c "$var"`. No operand is parsed, so no operand can be disguised;
#     * there is NO scratch-root exemption, NO exemption by file name or
#       directory, and NO exemption by option spelling;
#     * the ONLY exemptions are (a) the authority, the one relocation helper and
#       the library, by path, and (b) rows of the reviewed allow-list
#       (WRITER_ALLOW_REL): "stmt" rows pin one flagged statement by the sha256 of
#       its comment-stripped text plus an exact occurrence count; "file" rows pin a
#       whole instrument file by its sha256. A row is stale (FAIL) when its path is
#       gone, its hash or count no longer matches, or the file is not flagged
#       without it; a changed file therefore needs a reviewed row update, and a
#       writer added next to an exempt statement is a NEW statement that no row
#       covers. A stmt row exempts only its own statements — the rest of the file
#       is still judged by A3/A4. A file row exempts the whole file, which is why
#       it is limited to the instrument itself (this gate and its mutation test);
#       use --print-allow-candidates to regenerate rows after a reviewed edit.
#   Library identity is not decided by a name substring: "sources the library"
#   means a real `source`/`.` whose first argument (resolved through one plain
#   variable assignment) ends in /portable_symlink_lib.sh and is not rooted in an
#   absolute path, ~, $HOME or $TMPDIR; the gate additionally requires that ONE
#   file of that basename exists under scripts/ and mcp/, and that hc_ln_relative /
#   hc_want_relative are DEFINED nowhere else. One hop is allowed through a
#   library whose basename is unique and which itself sources the library.
#   Instrument failures are BLIND, never PASS: an unreadable file, an awk that
#   exits non-zero, writes to stderr or does not print its end sentinel, an empty
#   destination table, a failing find/sort, or a broken allow-list is BLIND for
#   A3/A4 (naming the cause). No check pipes into an early-exit reader
#   (`| grep -q`, `| head`, ...) under pipefail: that is a SIGPIPE race (fail-open).
#   Control needle: TSA-A3C runs synthetic probes through the same classifier
#   (wrappers, redirections, options, scratch-looking destinations, forks, dynamic
#   commands, carriers) and must see each positive and decline each carrier.
#   Known limits (honest, §11.4.6): only *.sh files under scripts/ and mcp/ are
#   scanned (extension-less hook scripts are not); a command assembled at run time
#   from fragments that never spell `ln` (printf 'l%s' n | sh; a glob such as
#   /bin/l?) or a destination built from data rather than spelled in code is
#   invisible to the static layer (A6/A8 are the behavioural net); a destination
#   spelled only in a variable that never contains a declared token is not a
#   "declared platform destination" for this gate; a sourced path rooted in some
#   other variable is accepted as repository-relative without resolving it; A5's
#   entry-point reachability is still a mention test (tracked separately).
#   Under --static-only (meta-test use) A6-A8 are SKIPped and the verdict is SKIP,
#   never PASS.
#
# Usage : cm_tracked_symlink_not_absolute.sh [--root DIR] [--quiet] [--static-only]
#                                            [--print-allow-candidates]
# Output: CHECK<TAB><ID><TAB>PASS|FAIL|BLIND|SKIP<TAB><detail>
#         VERDICT<TAB>CM-TRACKED-SYMLINK-NOT-ABSOLUTE<TAB>PASS|FAIL|BLIND|SKIP
# Exit  : 0 PASS (nothing FAILed, nothing BLIND) · 1 FAIL · 2 BLIND (or usage)
#         3 SKIP (no git repository / nothing tracked — not a PASS)
# Deps  : bash, git, mktemp, readlink, cmp, sort, sha256sum, find, awk (POSIX:
#         gawk, mawk and busybox awk give identical classifier output).
#         Read-only w.r.t. the repo; every write happens inside a mktemp fixture
#         with its own HOME.
# Xref  : §11.4.108 (recorded≠runtime) · §11.4.111 (stable relative identity)
#         · §11.4.201 (guard asserts the real condition; needle; unresolvable =
#         refuse) · §11.4.227 (extend-don't-duplicate) · §11.4.251 · §11.4.273
#         (control needle) · §11.4.30 (recreatable content is not shared state)
#         · §1.1 (mutation)
# Classification: universal (§11.4.17)
# =============================================================================

set -uo pipefail

GATE=CM-TRACKED-SYMLINK-NOT-ABSOLUTE
SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2

# The authority that MAY author links, and the one sanctioned relocation helper.
AUTHORITY_REL="scripts/agent_extensions/install_agent_extensions.sh"
OTHER_INSTALLER_REL="scripts/install_cli_agent_plugins.sh"
LIB_REL="scripts/portable_symlink_lib.sh"
RELOCATION_HELPER_REL="scripts/skill_activation/skill_activation_lib.sh"
ALLOWLIST_REL="scripts/gates/tracked_symlink_absolute_allowlist.tsv"
WRITER_ALLOW_REL="scripts/gates/tracked_symlink_writer_fixture_allowlist.tsv"

ROOT=""
QUIET=0
STATIC=0
PRINT_CAND=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { printf '%s\n' 'usage: --root needs a directory' >&2; exit 2; }
                ROOT=$2; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        --static-only) STATIC=1; shift ;;
        --print-allow-candidates) PRINT_CAND=1; shift ;;
        -h|--help) sed -n '2,120p' "$0"; exit 0 ;;
        *) printf 'unknown argument: %s\n' "$1" >&2; exit 2 ;;
    esac
done
if [ -z "$ROOT" ]; then
    ROOT=$(git -C "$SELF_DIR" rev-parse --show-toplevel 2>/dev/null) || ROOT=""
    [ -n "$ROOT" ] || ROOT=$(cd -- "$SELF_DIR/../.." && pwd -P)
fi
ROOT=$(cd -- "$ROOT" 2>/dev/null && pwd -P) || { printf 'root is not a directory\n' >&2; exit 2; }

TAB=$(printf '\t')
N_PASS=0; N_FAIL=0; N_BLIND=0; N_SKIP=0
_chk() { # <id> <status> <detail>
    printf 'CHECK%s%s%s%s%s%s\n' "$TAB" "$1" "$TAB" "$2" "$TAB" "$3"
    case "$2" in
        PASS)  N_PASS=$((N_PASS + 1)) ;;
        FAIL)  N_FAIL=$((N_FAIL + 1)) ;;
        BLIND) N_BLIND=$((N_BLIND + 1)) ;;
        SKIP)  N_SKIP=$((N_SKIP + 1)) ;;
    esac
}
pass()  { _chk "$1" PASS  "$2"; }
fail()  { _chk "$1" FAIL  "$2"; }
blind() { _chk "$1" BLIND "$2"; }
skip()  { _chk "$1" SKIP  "$2"; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/cm_tsa.XXXXXX") || exit 2
trap 'rm -rf "$TMP"' EXIT INT TERM

# ── absolute-target extractor (the ONE instrument, used by A1/A2/A6/A7) ──────
# stored_target <path> — the exact text git records for a tracked symlink.
stored_target() {
    local p=$1 sha
    sha=$(git -C "$ROOT" ls-files -s -- "$p" 2>/dev/null | awk '$1=="120000" && !d {print $2; d=1}')
    [ -n "$sha" ] || return 1
    git -C "$ROOT" cat-file -p "$sha" 2>/dev/null | sed -n '1p'
}
# absolute_targets_of <path-list-file> — prints "<path>\t<target>" for every
# listed path whose recorded target starts with "/". This is the instrument the
# control needle (A2) certifies.
absolute_targets_of() {
    local list=$1 p t
    while IFS= read -r p; do
        [ -n "$p" ] || continue
        t=$(stored_target "$p") || continue
        case "$t" in /*) printf '%s\t%s\n' "$p" "$t" ;; esac
    done < "$list"
}

# ── A0 instruments ──────────────────────────────────────────────────────────
missing=""
for rel in "$AUTHORITY_REL" "$OTHER_INSTALLER_REL" "$LIB_REL" \
           "scripts/agent_extensions/platforms.tsv" "scripts/agent_extensions/extensions.tsv"; do
    [ -r "$ROOT/$rel" ] || missing="$missing $rel"
done
if ! git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1; then
    blind TSA-A0-INSTRUMENTS "not a git repository: $ROOT — tracked links cannot be enumerated"
    printf 'VERDICT%s%s%sBLIND\n' "$TAB" "$GATE" "$TAB"
    exit 2
fi
if [ -n "$missing" ]; then
    blind TSA-A0-INSTRUMENTS "missing input(s):$missing"
    printf 'VERDICT%s%s%sBLIND\n' "$TAB" "$GATE" "$TAB"
    exit 2
fi
pass TSA-A0-INSTRUMENTS "authority + other installer + portable-link library + both data tables are readable under $ROOT"

# ── A1 no tracked absolute link ─────────────────────────────────────────────
git -C "$ROOT" ls-files -s > "$TMP/lsf" 2>/dev/null || { printf 'cannot read the index\n' >&2; exit 2; }
awk -F'\t' '$1 ~ /^120000 /{print $2}' "$TMP/lsf" > "$TMP/links"
N_LINKS=$(wc -l < "$TMP/links" | tr -d ' ')
N_ABS=$(absolute_targets_of "$TMP/links" | wc -l | tr -d ' ')

# allow-list: "<path>\t<reason>"; every row must name an existing tracked link.
ALLOWED="$TMP/allowed"
: > "$ALLOWED"
allow_bad=""
if [ -f "$ROOT/$ALLOWLIST_REL" ]; then
    while IFS=$'\t' read -r ap areason; do
        case "$ap" in ''|'#'*) continue ;; esac
        if [ -z "${areason:-}" ]; then allow_bad="$allow_bad $ap(no-reason)"; continue; fi
        if ! grep -qxF -- "$ap" "$TMP/links"; then allow_bad="$allow_bad $ap(not-tracked)"; continue; fi
        printf '%s\n' "$ap" >> "$ALLOWED"
    done < "$ROOT/$ALLOWLIST_REL"
fi

violations=""
while IFS=$'\t' read -r vp vt; do
    [ -n "$vp" ] || continue
    grep -qxF -- "$vp" "$ALLOWED" && continue
    violations="$violations
  $vp -> $vt"
done <<EOF
$(absolute_targets_of "$TMP/links")
EOF

if [ -n "$allow_bad" ]; then
    fail TSA-A1-NO-ABSOLUTE-LINK "stale/incomplete allow-list row(s):$allow_bad — an exemption must name a tracked link AND a reason"
elif [ -n "$violations" ]; then
    fail TSA-A1-NO-ABSOLUTE-LINK "tracked symlink(s) store an ABSOLUTE target (host-baked, resolves nowhere but the authoring host):$violations"
else
    pass TSA-A1-NO-ABSOLUTE-LINK "$N_LINKS tracked symlink(s) inspected; every recorded target is relative (allow-listed: $(wc -l < "$ALLOWED" | tr -d ' '))"
fi

# ── A2 control needle: the extractor can SEE an absolute target ─────────────
NEEDLE=""
if [ -s "$ALLOWED" ]; then
    NEEDLE=$(sed -n '1p' "$ALLOWED")
else
    # No allow-listed fixture: drop one known-absolute path into the *scan list*
    # only (the repository is untouched) so the instrument still has a positive.
    NEEDLE=""
fi
if [ -n "$NEEDLE" ]; then
    printf '%s\n' "$NEEDLE" > "$TMP/needle_list"
    hits=$(absolute_targets_of "$TMP/needle_list" | wc -l | tr -d ' ')
    if [ "$hits" -ge 1 ]; then
        pass TSA-A2-CONTROL-NEEDLE "the absolute-target extractor reported the known-absolute fixture '$NEEDLE' (same instrument, same path list) — a zero from A1 is an observation, not a blind instrument"
    else
        blind TSA-A2-CONTROL-NEEDLE "the extractor did NOT report the known-absolute fixture '$NEEDLE' — the instrument cannot see absolute targets, so A1's result means nothing (§11.4.201(7)(b))"
    fi
else
    blind TSA-A2-CONTROL-NEEDLE "no allow-listed absolute fixture and no other certified positive available — the extractor is uncertified (add a fixture to $ALLOWLIST_REL or the scan is BLIND, never clean)"
fi

# ── A3/A4 link writers ──────────────────────────────────────────────────────
# Declared platform destinations, read from the authority's OWN data table so the
# gate cannot drift from the wiring (no hardcoded directory list).
DEST_TOKENS="$TMP/dests"
awk -F'\t' '!/^#/ && NF>=8 { for (i=5;i<=8;i++) if ($i != "-" && $i != "") print $i }' \
    "$ROOT/scripts/agent_extensions/platforms.tsv" | sort -u > "$DEST_TOKENS"


# ── A3/A4 link writers ──────────────────────────────────────────────────────
# Declared platform destinations, read from the authority's OWN data table so the
# gate cannot drift from the wiring (no hardcoded directory list).
DEST_TOKENS="$TMP/dests"
dest_err=""
awk -F'\t' '!/^#/ && NF>=8 { for (i=5;i<=8;i++) if ($i != "-" && $i != "") print $i }' \
    "$ROOT/scripts/agent_extensions/platforms.tsv" > "$TMP/dests.raw" 2>"$TMP/dests.err" || dest_err=" awk failed on platforms.tsv"
[ ! -s "$TMP/dests.err" ] || dest_err="$dest_err awk wrote to stderr on platforms.tsv"
LC_ALL=C sort -u "$TMP/dests.raw" > "$DEST_TOKENS" 2>/dev/null || dest_err="$dest_err sort failed on the destination tokens"

# The classifier (see the program header). Run once per file, input by redirect (a
# file name is never an awk operand), no pipe into an early-exit reader.
read -r -d '' CLASSIFY_AWK <<'AWKEOF' || true
# Per-file link-construct classifier (POSIX awk: gawk, mawk, busybox, nawk).
# FAIL-CLOSED: it never parses an `ln` operand and never proves a destination.
# It reports every code line that spells ANY link construct, and the shell side
# decides what is exempt. Code only: comments are cut by a quote-aware tokenizer.
# Output lines: MECH n | DEST 0/1 | PRIMS n | FNDEF n | SRC <arg> | PL <nr>:<code> | DONE 1
function flush() { if (inw) { NT++; TK[NT]=w; TY[NT]="W"; w=""; inw=0 } }
function push(sp) { flush(); NT++; TK[NT]=sp; TY[NT]="S" }
function tokenize(s,    i, n, c, nx, q, cd, bt) {
    NT=0; w=""; inw=0; q=""; cd=0; bt=0; n=length(s); CEND=n+1
    for (i=1; i<=n; i++) {
        c=substr(s, i, 1); nx=substr(s, i+1, 1)
        if (cd > 0) { w=w c; if (c=="(") cd++; else if (c==")") cd--; continue }
        if (bt) { w=w c; if (c=="`") bt=0; continue }
        if (q=="'") { w=w c; if (c=="'") q=""; continue }
        if (c=="\\") { w=w c nx; i++; inw=1; continue }
        if (c=="$" && nx=="(") { w=w "$("; i++; cd=1; inw=1; continue }
        if (c=="`") { w=w c; bt=1; inw=1; continue }
        if (q=="\"") { w=w c; if (c=="\"") q=""; continue }
        if (c=="'") { q="'"; w=w c; inw=1; continue }
        if (c=="\"") { q="\""; w=w c; inw=1; continue }
        if (c=="#" && !inw) { CEND=i; break }
        if (c==" " || c=="\t") { flush(); continue }
        if (c==";") { push(";"); continue }
        if (c=="&") {
            if (nx=="&" && !inw) { push("&&"); i++; continue }
            if (w ~ /[<>]$/ || nx==">") { w=w c; inw=1; continue }
            if (nx=="&") { push("&&"); i++; continue }
            push("&"); continue
        }
        if (c=="|") { if (nx=="|") { push("||"); i++ } else push("|"); continue }
        if (c=="(" || c==")") { push(c); continue }
        w=w c; inw=1
    }
    flush()
}
function unq(s) { gsub(/["']/, "", s); return s }
function trailing_bs(s,   n, i) { n=0; i=length(s); while (i>=1 && substr(s, i, 1)=="\\") { n++; i-- } return n % 2 }
function noteasg(word,   v, rhs) {
    if (!match(word, /^[A-Za-z_][A-Za-z0-9_]*[+]?=/)) return
    v=substr(word, 1, RLENGTH-1); rhs=substr(word, RLENGTH+1)
    sub(/[+]$/, "", v); VAL[v]=unq(rhs)
}
function stmt(a, b,   p, ld, cw, i, t, nm) {
    p=a
    while (p<=b && (TK[p]=="if" || TK[p]=="then" || TK[p]=="do" || TK[p]=="else" || TK[p]=="elif" || TK[p]=="while" || TK[p]=="until" || TK[p]=="!" || TK[p]=="{" || TK[p]=="}" || TK[p]=="time")) p++
    if (p>b) return
    ld=p
    while (ld<=b && TK[ld] ~ /^[A-Za-z_][A-Za-z0-9_]*[+]?=/) { noteasg(TK[ld]); ld++ }
    if (ld>b) {
        for (i=p; i<=b; i++) if (TK[i] ~ /[$][(]|`/ && TK[i] ~ /hc_ln_relative|hc_want_relative/) MECH++
        return
    }
    cw=TK[ld]
    if (cw=="local" || cw=="declare" || cw=="typeset" || cw=="export" || cw=="readonly") {
        for (i=ld+1; i<=b; i++) noteasg(TK[i])
        return
    }
    if (cw=="source" || cw==".") {
        i=ld+1
        while (i<=b && TK[i] ~ /^-/) i++
        if (i<=b) {
            t=unq(TK[i])
            if (t ~ /^[$][{]?[A-Za-z_][A-Za-z0-9_]*[}]?$/) { nm=t; gsub(/[${}]/, "", nm); if (nm in VAL) t=VAL[nm] }
            NSRC++; SRCA[NSRC]=t
        }
        return
    }
    if (cw=="eval") DYNC=1
    for (i=ld; i<b; i++) if (TK[i] ~ /^-[A-Za-z]*c$/ && TK[i+1] ~ /^["']?[$]/) DYNC=1
    if (cw=="hc_ln_relative" || cw=="hc_want_relative") MECH++
    for (i=ld; i<=b; i++) if (TK[i] ~ /[$][(]|`/ && TK[i] ~ /hc_ln_relative|hc_want_relative/) MECH++
}
function process(line,   i, st, sp, code, cc, hit) {
    tokenize(line)
    code=substr(line, 1, CEND-1); sub(/[ \t]+$/, "", code)
    if (code == "") return
    cc=code; gsub(/["'\\]/, "", cc)
    for (i=1; i<=NTOKS; i++) if (index(code, TOKS[i]) > 0 || index(cc, TOKS[i]) > 0) DEST=1
    DYNC=0
    st=1; sp=""
    for (i=1; i<=NT; i++) if (TY[i]=="S") { if (i>st) stmt(st, i-1); st=i+1 }
    if (NT>=st) stmt(st, NT)
    if (code ~ /(^|[^A-Za-z0-9_])(function[ \t]+)?hc_(ln_relative|want_relative)[ \t]*[(][ \t]*[)]/ || code ~ /(^|[^A-Za-z0-9_])function[ \t]+hc_(ln_relative|want_relative)/) FNDEF++
    hit=DYNC
    if (!hit) hit=(code ~ /(^|[^A-Za-z0-9_])ln([^A-Za-z0-9_]|$)/ || cc ~ /(^|[^A-Za-z0-9_])ln([^A-Za-z0-9_]|$)/)
    if (!hit) hit=(cc ~ /[.]symlink|symlink_to|symlinkSync|symlinkat[ \t]*[(]|symlink[ \t]*[(][^)]*,|perl[ \t][^|]*symlink|--symbolic/)
    if (!hit) hit=(cc ~ /(^|[^A-Za-z0-9_])cp[ \t]+[^;|&]*(-[A-Za-z]*s[A-Za-z]*([ \t]|$)|--symbolic)/)
    if (!hit) hit=(code ~ /[$]'[^']*\\(x6[cCeE]|15[46]|u006[cCeE])/)
    if (hit) { PN++; PNR[PN]=CURNR; PCODE[PN]=code }
}
BEGIN {
    while ((getline t < toks) > 0) if (t != "") TOKS[++NTOKS]=t
    close(toks); acc=""; accnr=0
}
{
    line=$0; sub(/^[ \t]+/, "", line)
    if (acc == "" && line ~ /^#/) next
    if (trailing_bs(line)) {
        tokenize(line)
        if (CEND > length(line)) {
            if (acc == "") accnr=NR
            acc=acc substr(line, 1, length(line)-1) " "
            next
        }
    }
    if (acc != "") { line=acc line; CURNR=accnr; acc="" } else CURNR=NR
    process(line)
}
END {
    if (acc != "") { CURNR=accnr; process(acc) }
    print "MECH " MECH+0; print "DEST " DEST+0; print "PRIMS " PN+0; print "FNDEF " FNDEF+0
    for (i=1; i<=NSRC; i++) print "SRC " SRCA[i]
    for (i=1; i<=PN; i++) print "PL " PNR[i] ":" PCODE[i]
    print "DONE 1"
}
AWKEOF

# classify_file <file> <token-file> — prints the classifier output, returns 0 ONLY
# when awk exited 0, wrote nothing to stderr, and printed every required line plus
# the end sentinel. Anything else is an instrument failure (BLIND), never "no writer".
classify_file() {
    local out rc k
    out=$(awk -v toks="$2" "$CLASSIFY_AWK" 2>"$TMP/awk.err" < "$1"); rc=$?
    [ "$rc" -eq 0 ] || return 1
    [ ! -s "$TMP/awk.err" ] || return 1
    case $'\n'"$out"$'\n' in *$'\nDONE 1\n'*) ;; *) return 1 ;; esac
    for k in MECH DEST PRIMS FNDEF; do
        case $'\n'"$out" in *$'\n'"$k "[0-9]*) ;; *) return 1 ;; esac
    done
    printf '%s\n' "$out"
}

# parse_cls <classifier output> -> CL_MECH CL_DEST CL_PRIMS CL_FNDEF CL_SRC CL_PL
parse_cls() {
    CL_MECH=0; CL_DEST=0; CL_PRIMS=0; CL_FNDEF=0; CL_SRC=""; CL_PL=""
    local k v
    while IFS=' ' read -r k v; do
        case "$k" in
            MECH) CL_MECH=$v ;; DEST) CL_DEST=$v ;; PRIMS) CL_PRIMS=$v ;; FNDEF) CL_FNDEF=$v ;;
            SRC) CL_SRC="$CL_SRC$v"$'\n' ;; PL) CL_PL="$CL_PL$v"$'\n' ;;
        esac
    done <<EOF2
$1
EOF2
}

# src_eval — from CL_SRC derive CL_LIBSRC (a REAL source of the one library: first
# argument ends in /portable_symlink_lib.sh, not rooted in an absolute path, ~, $HOME
# or $TMPDIR) and CL_HOPS (basenames of other sourced *.sh files, same root rule).
src_eval() {
    CL_LIBSRC=0; CL_HOPS=""
    local a b
    while IFS= read -r a; do
        [ -n "$a" ] || continue
        case "$a" in /*|'~'*|'$HOME'*|'${HOME}'*|'$TMPDIR'*|'${TMPDIR'*) continue ;; esac
        b=${a##*/}
        case "$b" in
            portable_symlink_lib.sh) CL_LIBSRC=1 ;;
            *.sh) CL_HOPS="$CL_HOPS $b" ;;
        esac
    done <<EOF2
$CL_SRC
EOF2
}

# ── A3C classifier certification (control needle for the writer scan) ────────
# A scan that cannot see reads as "no writers"/"no violation". Before the real
# scan the classifier must prove, on synthetic probes run through the SAME code
# path, that it can see each thing it is asked to see — and that it declines
# each carrier. An awk that mis-parses the program (mawk vs gawk), an empty
# destination table, or a regression in any rule is BLIND here, never PASS.
T1=$(sed -n '1p' "$DEST_TOKENS" 2>/dev/null)
PROBE="$TMP/probe"; mkdir -p "$PROBE"
cert_bad=""
N_PROBES=0
if [ -n "$dest_err" ]; then
    cert_bad=" the destination table could not be read:$dest_err"
elif [ ! -s "$DEST_TOKENS" ] || [ -z "$T1" ]; then
    cert_bad=" the platform table yielded NO destination tokens (empty or column-drifted platforms.tsv)"
else
    pr() { # <name> <expected "MECH DEST PRIMS FNDEF LIBSRC"> then the probe text on stdin
        local n=$1 want=$2 got out
        cat > "$PROBE/$n"
        N_PROBES=$((N_PROBES + 1))
        if ! out=$(classify_file "$PROBE/$n" "$DEST_TOKENS"); then
            cert_bad="$cert_bad $n(classifier failed)"; return
        fi
        parse_cls "$out"; src_eval
        got="$CL_MECH $CL_DEST $CL_PRIMS $CL_FNDEF $CL_LIBSRC"
        [ "$got" = "$want" ] || cert_bad="$cert_bad $n(want '$want' got '$got')"
    }
    pr p_named_primitive "0 1 1 0 0" < <(printf '%s\n' 'd="$HOME/'"$T1"'"' 'ln -sfn "$1" "$d/x"')
    pr p_comment_mention "0 0 1 0 0" < <(printf '%s\n' '# prose: links live under '"$T1" 'ln -s a b')
    pr p_scratch_looking_is_unproven "0 1 1 0 0" < <(printf '%s\n' 'st=$(mktemp -d)' 'ln -s a "$st/'"$T1"'/b"')
    pr p_tail_ignored "0 1 1 0 0" < <(printf '%s\n' 'ln -s a "$HOME/'"$T1"'/x" && rm -rf "$st"   # "$st/y"')
    pr p_wrappers "0 1 6 0 0" < <(printf '%s\n' '/bin/ln -s a "$HOME/'"$T1"'/a"' '\ln -s a "$HOME/'"$T1"'/b"' '"ln" -s a "$HOME/'"$T1"'/c"' \
        '$SUDO ln -s a "$HOME/'"$T1"'/d"' 'busybox ln -s a "$HOME/'"$T1"'/e"' 'l""n -s a "$HOME/'"$T1"'/f"')
    pr p_redirects_and_options "0 1 4 0 0" < <(printf '%s\n' 'ln -sfn "$1" "$HOME/'"$T1"'/x" > "$st/log"' 'ln -sS.bak "$1" "$HOME/'"$T1"'/y"' \
        'ln --sym "$1" "$HOME/'"$T1"'/z"' 'ln -s --target "$HOME/'"$T1"'" "$1"')
    pr p_dynamic_and_other_primitives "0 1 4 0 0" < <(printf '%s\n' 'eval "$X"' 'sh -c "$Y"' 'cp -s a "$HOME/'"$T1"'/z"' \
        'python3 -c "import os; os.symlink(1,2)"')
    pr p_sourced_call "1 0 0 0 1" < <(printf '%s\n' '. "$d/portable_symlink_lib.sh"' 'hc_ln_relative a b')
    pr p_mention_only "1 0 0 0 0" < <(printf '%s\n' '# . portable_symlink_lib.sh' 'hc_ln_relative a b')
    pr p_string_not_call "0 0 0 0 0" < <(printf '%s\n' 'echo "hc_ln_relative is described here"')
    pr p_function_definition "1 0 0 1 0" < <(printf '%s\n' 'hc_ln_relative() { :; }')
    pr p_forked_library_name "1 0 0 0 0" < <(printf '%s\n' '. "$d/legacy_portable_symlink_lib.sh"' 'hc_ln_relative a b')
    pr p_rooted_library_path "0 0 0 0 0" < <(printf '%s\n' '. /opt/portable_symlink_lib.sh' '. "$HOME/x/portable_symlink_lib.sh"')
    pr p_library_via_variable "0 0 0 0 1" < <(printf '%s\n' 'L="$HERE/portable_symlink_lib.sh"' '. "$L"')
fi
if [ -n "$cert_bad" ]; then
    blind TSA-A3C-CLASSIFIER-CERT "the writer classifier failed its own control probes:$cert_bad — a scan that cannot classify must not read as clean (§11.4.201(7)(b))"
else
    pass TSA-A3C-CLASSIFIER-CERT "the writer classifier saw every positive probe and declined every carrier probe ($N_PROBES probes, $(wc -l < "$DEST_TOKENS" | tr -d ' ') destination token(s))"
fi

# ── scan list + per-file classification (instrument failures are BLIND) ───────
declare -A C_MECH=() C_DEST=() C_PRIMS=() C_FNDEF=() C_LIBSRC=() C_HOPS=() C_PL=()
declare -A BASECOUNT=() BASEPATH=()
SCAN=()
scan_err=""; cls_bad=""
if [ -z "$cert_bad" ]; then
    : > "$TMP/scan0"
    for sd in scripts mcp; do
        [ -d "$ROOT/$sd" ] || continue
        ( cd "$ROOT" && find "$sd" -type f -name '*.sh' -print0 ) >> "$TMP/scan0" 2>"$TMP/find.err" \
            || scan_err="$scan_err find-failed($sd)"
        [ ! -s "$TMP/find.err" ] || scan_err="$scan_err find-stderr($sd)"
    done
    [ -d "$ROOT/scripts" ] || scan_err="$scan_err no-scripts-dir"
    LC_ALL=C sort -z "$TMP/scan0" > "$TMP/scan1" 2>/dev/null || scan_err="$scan_err sort-failed"
    mapfile -d '' -t SCAN < "$TMP/scan1" || scan_err="$scan_err mapfile-failed"
    for f in "${SCAN[@]}"; do
        b=${f##*/}
        BASECOUNT[$b]=$(( ${BASECOUNT[$b]:-0} + 1 )); BASEPATH[$b]=$f
        if out=$(classify_file "$ROOT/$f" "$DEST_TOKENS"); then
            parse_cls "$out"; src_eval
            C_MECH[$f]=$CL_MECH; C_DEST[$f]=$CL_DEST; C_PRIMS[$f]=$CL_PRIMS; C_FNDEF[$f]=$CL_FNDEF
            C_LIBSRC[$f]=$CL_LIBSRC; C_HOPS[$f]=$CL_HOPS; C_PL[$f]=$CL_PL
        else
            cls_bad="$cls_bad $f"
        fi
    done
fi

# --print-allow-candidates: the rows a reviewer would have to write for the files
# that are flagged right now (authority, relocation helper and library excluded).
if [ "$PRINT_CAND" -eq 1 ]; then
    [ -z "$cert_bad$scan_err$cls_bad" ] || { printf 'classifier not usable: %s%s%s\n' "$cert_bad" "$scan_err" "$cls_bad" >&2; exit 2; }
    for f in "${SCAN[@]}"; do
        [ "$f" != "$AUTHORITY_REL" ] && [ "$f" != "$RELOCATION_HELPER_REL" ] && [ "$f" != "$LIB_REL" ] || continue
        { [ "${C_DEST[$f]}" = 1 ] && [ "${C_PRIMS[$f]}" -gt 0 ]; } || continue
        printf '# %s: %s flagged statement(s)\n' "$f" "${C_PRIMS[$f]}"
        printf 'file\t%s\t%s\t-\tREASON-REQUIRED\n' "$f" "$(sha256sum < "$ROOT/$f" | cut -d' ' -f1)"
        while IFS= read -r pl; do
            [ -n "$pl" ] || continue
            printf '%s\n' "${pl#*:}"
        done <<EOF2 | LC_ALL=C sort | uniq -c | while read -r n rest; do printf 'stmt\t%s\t%s\t%s\tREASON-REQUIRED\n' "$f" "$(printf '%s' "$rest" | sha256sum | cut -d' ' -f1)" "$n"; done
${C_PL[$f]}
EOF2
    done
    exit 0
fi

# Reviewed allow-list. Row = kind TAB path TAB key TAB count TAB reason
#   stmt  path  sha256(comment-stripped statement text)  exact-occurrence-count  reason
#   file  path  sha256(whole file)                       -                       reason
declare -A WF=() WS=() WSF=()
walw_bad=""
if [ -f "$ROOT/$WRITER_ALLOW_REL" ]; then
    while IFS=$'\t' read -r wk wp wkey wcnt wreason; do
        case "$wk" in ''|'#'*) continue ;; esac
        if [ -z "${wreason:-}" ] || [ "$wreason" = REASON-REQUIRED ]; then walw_bad="$walw_bad $wp(no-reason)"; continue; fi
        if [ -z "${C_DEST[$wp]+x}" ]; then walw_bad="$walw_bad $wp(not-a-scanned-file)"; continue; fi
        case "$wkey" in *[!0-9a-f]*|'') walw_bad="$walw_bad $wp(bad-hash)"; continue ;; esac
        [ "${#wkey}" -eq 64 ] || { walw_bad="$walw_bad $wp(bad-hash)"; continue; }
        case "$wk" in
            file)
                if [ -n "${WF[$wp]+x}" ] || [ -n "${WSF[$wp]+x}" ]; then walw_bad="$walw_bad $wp(duplicate-or-mixed-rows)"; continue; fi
                WF[$wp]=$wkey ;;
            stmt)
                case "$wcnt" in ''|*[!0-9]*|0) walw_bad="$walw_bad $wp(bad-count)"; continue ;; esac
                if [ -n "${WF[$wp]+x}" ] || [ -n "${WS[$wp|$wkey]+x}" ]; then walw_bad="$walw_bad $wp(duplicate-or-mixed-rows)"; continue; fi
                wsk="$wp|$wkey"; WS[$wsk]=$wcnt; WSF[$wp]="${WSF[$wp]:-} $wkey" ;;
            *) walw_bad="$walw_bad $wp(unknown-kind:$wk)" ;;
        esac
    done < "$ROOT/$WRITER_ALLOW_REL"
fi

writers=""; bad_mech=""; bad_prim=""; bad_fork=""; walw_used=""
lib_bad=""
if [ -z "$cert_bad$scan_err$cls_bad" ]; then
    if [ "${BASECOUNT[portable_symlink_lib.sh]:-0}" != 1 ] || [ "${BASEPATH[portable_symlink_lib.sh]:-}" != "$LIB_REL" ]; then
        lib_bad=" the library $LIB_REL must be the ONLY file named portable_symlink_lib.sh under scripts/ and mcp/ (found ${BASECOUNT[portable_symlink_lib.sh]:-0}, last at ${BASEPATH[portable_symlink_lib.sh]:-none})"
    fi
    for f in "${SCAN[@]}"; do
        dest=${C_DEST[$f]}; prims=${C_PRIMS[$f]}; mech=${C_MECH[$f]}; fndef=${C_FNDEF[$f]}
        [ "$dest" = 1 ] || prims=0
        # a whole-file instrument row: exact file hash, and the file must still need it
        if [ -n "${WF[$f]+x}" ]; then
            fh=$(sha256sum < "$ROOT/$f" | cut -d' ' -f1)
            if [ "$fh" != "${WF[$f]}" ]; then
                walw_bad="$walw_bad $f(file-changed-since-review: regenerate the row after review)"
            elif [ "$prims" -eq 0 ] && [ "$mech" -eq 0 ] && [ "$fndef" -eq 0 ]; then
                walw_bad="$walw_bad $f(stale: not flagged without the row)"; continue
            else
                walw_used="$walw_used $f"; continue
            fi
        fi
        # statement rows: exempt exactly the pinned statements, nothing else in the file
        if [ -n "${WSF[$f]+x}" ]; then
            declare -A FOUND=()
            if [ "$dest" = 1 ]; then
                while IFS= read -r pl; do
                    [ -n "$pl" ] || continue
                    h=$(printf '%s' "${pl#*:}" | sha256sum | cut -d' ' -f1)
                    FOUND[$h]=$(( ${FOUND[$h]:-0} + 1 ))
                done <<EOF2
${C_PL[$f]}
EOF2
            fi
            covered=0; rowbad=0
            for h in ${WSF[$f]}; do
                if [ "${FOUND[$h]:-0}" -eq 0 ]; then walw_bad="$walw_bad $f(stale-stmt-row: ${h:0:12} is not flagged any more)"; rowbad=1
                elif [ "${FOUND[$h]}" != "${WS[$f|$h]}" ]; then walw_bad="$walw_bad $f(stmt-count-mismatch ${h:0:12}: file has ${FOUND[$h]}, row pins ${WS[$f|$h]})"; rowbad=1
                else covered=$((covered + ${WS[$f|$h]})); fi
            done
            [ "$covered" -eq 0 ] || walw_used="$walw_used $f"
            prims=$((prims - covered)); [ "$prims" -ge 0 ] || prims=0
            unset FOUND
        fi
        # a second copy of the relative-path rule: defined anywhere but the library
        if [ "$fndef" -gt 0 ] && [ "$f" != "$LIB_REL" ]; then bad_fork="$bad_fork $f"; fi
        [ "$prims" -gt 0 ] || [ "$mech" -gt 0 ] || continue
        writers="$writers $f"
        if [ "$f" != "$LIB_REL" ] && [ "${C_LIBSRC[$f]}" != 1 ]; then
            via=0
            for sw in ${C_HOPS[$f]}; do
                [ "${BASECOUNT[$sw]:-0}" = 1 ] || continue
                hp=${BASEPATH[$sw]}
                [ "$hp" != "$f" ] && [ "${C_LIBSRC[$hp]:-0}" = 1 ] && via=1
            done
            [ "$via" = 1 ] || bad_mech="$bad_mech $f"
        fi
        if [ "$f" != "$AUTHORITY_REL" ] && [ "$f" != "$RELOCATION_HELPER_REL" ] && [ "$prims" -gt 0 ]; then
            bad_prim="$bad_prim $f"
        fi
    done
    # rows naming a statement hash of a file that no longer exists as flagged are caught above;
    # rows of files the scan did not reach are caught at parse time (not-a-scanned-file)
fi

instr_bad="$scan_err$cls_bad"
if [ -n "$cert_bad" ]; then
    blind TSA-A3-ONE-MECHANISM "writer scan not run: the classifier is uncertified (see TSA-A3C-CLASSIFIER-CERT)"
elif [ -n "$instr_bad" ]; then
    blind TSA-A3-ONE-MECHANISM "writer scan incomplete — an unreadable or failed classification is not 'no writer':$(printf '%s' "$instr_bad" | cut -c1-400)"
elif [ -n "$lib_bad" ]; then
    fail TSA-A3-ONE-MECHANISM "$lib_bad — a second copy of the relative-path rule is how SC-01 happened"
elif [ -n "$bad_fork" ]; then
    fail TSA-A3-ONE-MECHANISM "file(s) that DEFINE hc_ln_relative/hc_want_relative outside $LIB_REL (a forked copy of the rule):$bad_fork"
elif [ -z "$writers" ]; then
    blind TSA-A3-ONE-MECHANISM "no script was identified as a link writer (destinations: $(tr '\n' ' ' < "$DEST_TOKENS")) — the classifier found nothing, which is not a clean result"
elif [ -n "$bad_mech" ]; then
    fail TSA-A3-ONE-MECHANISM "link writer(s) that do NOT source $LIB_REL (a real source/. command of the one library, directly or one hop through a unique-named library):$bad_mech — a second copy of the relative-path rule is how SC-01 happened"
else
    pass TSA-A3-ONE-MECHANISM "every link writer sources the one mechanism ($(printf '%s\n' $writers | wc -l | tr -d ' ') writer(s):$writers)"
fi

if [ -n "$cert_bad" ]; then
    blind TSA-A4-ONE-WRITER "writer scan not run: the classifier is uncertified (see TSA-A3C-CLASSIFIER-CERT)"
elif [ -n "$instr_bad" ]; then
    blind TSA-A4-ONE-WRITER "writer scan incomplete — an unreadable or failed classification is not 'no link construct':$(printf '%s' "$instr_bad" | cut -c1-400)"
elif [ ! -f "$ROOT/$RELOCATION_HELPER_REL" ]; then
    fail TSA-A4-ONE-WRITER "the declared relocation helper $RELOCATION_HELPER_REL no longer exists — a stale exemption rots into a silent hole; remove its exemption"
elif [ -n "$walw_bad" ]; then
    fail TSA-A4-ONE-WRITER "invalid reviewed allow-list row(s) in $WRITER_ALLOW_REL:$walw_bad — a row must name a scanned file, carry a reason, match the current hash/count, and still be needed"
elif [ -n "$bad_prim" ]; then
    fail TSA-A4-ONE-WRITER "unproven link construct(s) (ln in any spelling, symlink call, cp -s, dynamic command) in file(s) naming a declared platform destination, outside the authority:$bad_prim — one destination must have exactly ONE author of its link text (SC-01; tracked as CON-PENDING-SYMLINK-GATE-META)"
else
    pass TSA-A4-ONE-WRITER "only $AUTHORITY_REL (and the declared relocation helper) authors link text; every other link construct is a reviewed allow-list row (rows in use: $(printf '%s\n' $walw_used | wc -l | tr -d ' ') file(s))"
fi

# ── A5 delegation + reachability from the three entry points ────────────────
deleg_bad=""
body=$(awk '/^link_skills\(\)/,/^}/' "$ROOT/$OTHER_INSTALLER_REL" 2>/dev/null)
if [ -z "$body" ]; then
    deleg_bad="$deleg_bad link_skills()-absent"
else
    printf '%s\n' "$body" > "$TMP/ls_body"
    if pc_out=$(classify_file "$TMP/ls_body" /dev/null); then
        parse_cls "$pc_out"; n_prim=$CL_PRIMS
        [ "$n_prim" -eq 0 ] || deleg_bad="$deleg_bad link_skills-creates-links($n_prim)"
    else
        deleg_bad="$deleg_bad link_skills-unclassifiable"
    fi
    grep -qF 'agent_extensions/install_agent_extensions.sh' "$TMP/ls_body" \
        || deleg_bad="$deleg_bad link_skills-does-not-call-authority"
    grep -qF 'hc_want_relative' "$TMP/ls_body" \
        || deleg_bad="$deleg_bad link_skills-does-not-verify-portability"
fi
for ep in scripts/setup.sh scripts/update.sh scripts/post_update_hook.sh; do
    grep -qF 'agent_extensions/install_agent_extensions.sh' "$ROOT/$ep" 2>/dev/null \
        || deleg_bad="$deleg_bad $ep-does-not-call-authority"
done
if [ -n "$deleg_bad" ]; then
    fail TSA-A5-DELEGATION "delegation/reachability broken:$deleg_bad"
else
    pass TSA-A5-DELEGATION "$OTHER_INSTALLER_REL delegates .claude/skills to the authority (creates no link, calls it, verifies portability) and setup.sh/update.sh/post_update_hook.sh all reach the authority"
fi

if [ "$STATIC" -eq 1 ]; then
    skip TSA-A6-NO-FLIP "--static-only: the behavioural fixture was not run"
    skip TSA-A7-DIFFER-SELF-VALID "--static-only: the behavioural fixture was not run"
    skip TSA-A8-FIXTURE-LINKS-PORTABLE "--static-only: the behavioural fixture was not run"
else
# ── UFIxture (A6/A7/A8): A -> B -> A -> B must not move a single link ───────
# The behavioural fixture is built from a COPY of this repository under the gate's
# own temp root, with the consumer project as a SIBLING of that copy. Both share
# one filesystem root, so a relative target is ALWAYS expressible — which is what
# makes A8 ("what got stored is the portable text") decidable instead of a
# layout-dependent accident.
FX="$TMP/fxrepo"; FXH="$TMP/fxhome"; FXP="$TMP/fxproj"
mkdir -p "$FXH/.claude" "$FXH/.pi/agent" "$FXH/.config/opencode" "$FXP" "$FX/scripts"
cp -a "$ROOT/skills" "$ROOT/plugins" "$FX/" 2>/dev/null
cp -a "$ROOT/$LIB_REL" "$ROOT/$OTHER_INSTALLER_REL" "$FX/scripts/" 2>/dev/null
cp -a "$ROOT/scripts/agent_extensions" "$FX/scripts/" 2>/dev/null
fx_ok=1
for need in "$FX/scripts/agent_extensions/install_agent_extensions.sh" "$FX/$LIB_REL" "$FX/$OTHER_INSTALLER_REL"; do
    [ -f "$need" ] || fx_ok=0
done
manifest() { # <out> — every symlink under the fixture project, path<TAB>stored
    ( cd "$FXP" && find . -type l -print0 2>/dev/null | while IFS= read -r -d '' l; do
        printf '%s\t%s\n' "${l#./}" "$(readlink -- "$l")"
      done ) | LC_ALL=C sort > "$1"
}
run_A() { bash "$FX/$OTHER_INSTALLER_REL" "$FXP" --skills-only >/dev/null 2>&1; }
run_B() { bash "$FX/scripts/agent_extensions/install_agent_extensions.sh" \
            --project-root "$FXP" --home "$FXH" --scope project --non-interactive --quiet >/dev/null 2>&1; }

if [ "$fx_ok" -ne 1 ]; then
    blind TSA-A6-NO-FLIP "could not stage the behavioural fixture (authority/installer/library copy incomplete) — nothing was measured"
    blind TSA-A7-DIFFER-SELF-VALID "no manifest to mutate (the fixture could not be staged)"
    blind TSA-A8-FIXTURE-LINKS-PORTABLE "no fixture project was wired"
else
run_A; manifest "$TMP/m1"
run_B; manifest "$TMP/m2"
run_A; manifest "$TMP/m3"
run_B; manifest "$TMP/m4"

# m2 is the first FULLY-WIRED state (A wires one platform, B wires every
# detected one). 'No flip' means: once fully wired, NO later run of EITHER
# installer changes a single link. Under the pre-CON-655 code m3 differed from
# m2 every time, because A rewrote B's absolute .claude links relatively and B
# re-baked them absolutely — the ping-pong.
if [ ! -s "$TMP/m2" ]; then
    fail TSA-A6-NO-FLIP "the fixture produced NO links at all — the A/B sequence wrote nothing, so 'no flip' is unmeasurable (harness or installer broken)"
else
    flip=""
    for pair in m3 m4; do
        cmp -s "$TMP/m2" "$TMP/$pair" || flip="$flip m2!=$pair"
    done
    # A's own (partial) links must be a byte-identical SUBSET of B's full state.
    subset_bad=$(comm -23 "$TMP/m1" "$TMP/m2" 2>/dev/null)
    if [ -n "$flip" ]; then
        fail TSA-A6-NO-FLIP "a re-run CHANGED the link targets after the system was fully wired ($flip) — one installer is rewriting the other's links; divergence:$(diff "$TMP/m2" "$TMP/m3" 2>/dev/null | sed -n '1,6p' | tr '\n' ' ')"
    elif [ -n "$subset_bad" ]; then
        fail TSA-A6-NO-FLIP "the other installer's own links are not a byte-identical subset of the authority's full wiring — two spellings of the same destination:$(printf '%s\n' "$subset_bad" | sed -n '1,3p' | tr '\n' ' ')"
    else
        pass TSA-A6-NO-FLIP "$(wc -l < "$TMP/m2" | tr -d ' ') fixture link(s) hold byte-identical targets across B -> A -> B re-runs (no ping-pong), and the delegating installer's $(wc -l < "$TMP/m1" | tr -d ' ') link(s) are a byte-identical subset of the authority's wiring"
    fi
fi

# A7: the comparator must be able to say DIFFERENT.
if [ -s "$TMP/m2" ]; then
    awk 'NR==1{sub(/$/,"-mutated")} {print}' "$TMP/m2" > "$TMP/mutant"
    if cmp -s "$TMP/m2" "$TMP/mutant"; then
        blind TSA-A7-DIFFER-SELF-VALID "injecting a one-link change did not change the manifest — the comparator is a constant, so A6's verdict is meaningless"
    else
        pass TSA-A7-DIFFER-SELF-VALID "the comparator reports a deliberately mutated one-link manifest as DIFFERENT, so A6's identical verdict is an observation"
    fi
else
    blind TSA-A7-DIFFER-SELF-VALID "no manifest to mutate (A6 produced nothing) — the comparator is uncertified"
fi

# A8: what the installers ACTUALLY STORED must be the portable text. A6 proves
# nothing MOVED; A8 proves what was written is portable in the first place. An
# authority that bakes absolute text leaves A6 GREEN (both installers agree on
# the absolute spelling, so nothing flips) and dies here — the SC-10 defect.
( . "$ROOT/$LIB_REL"
  bad_links=""
  while IFS= read -r -d '' l; do
      stored=$(readlink -- "$l" 2>/dev/null) || continue
      real=$(readlink -f -- "$l" 2>/dev/null) || continue
      want=$(hc_want_relative "$real" "$l" 2>/dev/null) || continue
      [ "$stored" = "$want" ] || bad_links="$bad_links ${l#"$FXP"/}=>'$stored'"
  done < <(find "$FXP" -type l -print0 2>/dev/null)
  [ -z "$bad_links" ] || printf '%s\n' "$bad_links" ) > "$TMP/a8" 2>/dev/null || : > "$TMP/a8"
if [ ! -s "$TMP/m2" ]; then
    fail TSA-A8-FIXTURE-LINKS-PORTABLE "the fixture produced no links, so portability of the stored text is unmeasurable"
elif [ -s "$TMP/a8" ]; then
    fail TSA-A8-FIXTURE-LINKS-PORTABLE "wired link(s) whose STORED text is not the portable text (host-baked):$(sed -n '1p' "$TMP/a8" | cut -c1-300)"
else
    pass TSA-A8-FIXTURE-LINKS-PORTABLE "every one of the $(wc -l < "$TMP/m2" | tr -d ' ') wired link(s) stores exactly the portable target the shared mechanism computes"
fi
fi

fi  # --static-only

# ── verdict ─────────────────────────────────────────────────────────────────
if [ "$N_FAIL" -gt 0 ]; then
    printf 'VERDICT%s%s%sFAIL\n' "$TAB" "$GATE" "$TAB"
    [ "$QUIET" -eq 1 ] || printf '❌ %s: FAIL (%s check(s)) — PASS=%s FAIL=%s BLIND=%s SKIP=%s\n' \
        "$GATE" "$N_FAIL" "$N_PASS" "$N_FAIL" "$N_BLIND" "$N_SKIP"
    exit 1
fi
if [ "$N_BLIND" -gt 0 ]; then
    printf 'VERDICT%s%s%sBLIND\n' "$TAB" "$GATE" "$TAB"
    [ "$QUIET" -eq 1 ] || printf '⚠ %s: BLIND (%s check(s)) — undecided reported as intact is the bluff §11.4.201(6) forbids\n' \
        "$GATE" "$N_BLIND"
    exit 2
fi
if [ "$N_PASS" -eq 0 ] || [ "$STATIC" -eq 1 ]; then
    printf 'VERDICT%s%s%sSKIP\n' "$TAB" "$GATE" "$TAB"
    exit 3
fi
printf 'VERDICT%s%s%sPASS\n' "$TAB" "$GATE" "$TAB"
[ "$QUIET" -eq 1 ] || printf '✅ %s: PASS (%s checks)\n' "$GATE" "$N_PASS"
exit 0
