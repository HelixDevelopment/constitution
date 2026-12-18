#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# =============================================================================
# cm_tracked_symlink_not_absolute.sh — CM-TRACKED-SYMLINK-NOT-ABSOLUTE gate
# (CON-655: SC-01 link-authority ping-pong + SC-10 host-baked tracked links)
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
#   TSA-A3  ONE MECHANISM     every shipped, non-test script that writes agent
#                             links (calls a link primitive AND names a declared
#                             platform destination) sources
#                             scripts/portable_symlink_lib.sh — one relative-path
#                             rule, never a second copy of it (§11.4.251)
#   TSA-A4  ONE WRITER        a bare `ln -s*` primitive may exist ONLY in the
#                             link authority and in the declared relocation
#                             helper. This is the "two code paths for one
#                             destination" refusal: the authority is the only
#                             script that decides a destination's target text
#                             (CON-655 SC-01).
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
#   TSA-A8  FIXTURE LINKS     every link the fixture runs wrote stores exactly the
#           PORTABLE          portable target text the shared mechanism computes
#   TSA-A9  NO HOME LEAK      the fixture runs wrote nothing outside the fixture.
#                             Measured: a before/after content/target snapshot of
#                             the user-scope paths platforms.tsv declares (cols
#                             6/8/11), the fixed config files, and PI_CODING_AGENT_DIR
#                             / CLAUDE_CONFIG_DIR when exported; plus a search of
#                             those paths for the fixture root. A file naming the
#                             fixture root = FAIL; a change that does not = BLIND
#                             (unattributed, probably a concurrent writer). Not
#                             measured: any path outside the watch list.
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
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
#   A3/A4 are STATIC: they decide which shipped scripts may author a link, from
#   the presence of a link primitive and a declared destination. They do not
#   prove the authority's algorithm is right — A6 does that behaviourally, for
#   the two installers the entry points actually run. A writer reachable only
#   outside those entry points (a hand-run script) is covered by A3/A4, not A6.
#
# Usage : cm_tracked_symlink_not_absolute.sh [--root DIR] [--quiet]
# Output: CHECK<TAB><ID><TAB>PASS|FAIL|BLIND|SKIP<TAB><detail>
#         VERDICT<TAB>CM-TRACKED-SYMLINK-NOT-ABSOLUTE<TAB>PASS|FAIL|BLIND|SKIP
# Exit  : 0 PASS (nothing FAILed, nothing BLIND) · 1 FAIL · 2 BLIND
#         3 SKIP (no git repository / nothing tracked — not a PASS)
# Deps  : bash, git, mktemp, readlink, cmp, sort. Read-only w.r.t. the repo;
#         every write happens inside a mktemp fixture with its own HOME.
# Xref  : §11.4.108 (recorded≠runtime) · §11.4.111 (stable relative identity)
#         · §11.4.201 (guard asserts the real condition; needle) · §11.4.227
#         (extend-don't-duplicate) · §11.4.251 · §11.4.273 (control needle)
#         · §11.4.30 (recreatable content is not shared state) · §1.1 (mutation)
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

ROOT=""
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) ROOT=${2:-}; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '2,60p' "$0"; exit 0 ;;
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
    sha=$(git -C "$ROOT" ls-files -s -- "$p" 2>/dev/null | awk '$1=="120000"{print $2; exit}')
    [ -n "$sha" ] || return 1
    git -C "$ROOT" cat-file -p "$sha" 2>/dev/null | head -n 1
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
    NEEDLE=$(head -n 1 "$ALLOWED")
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

# link_primitive_lines <file> — prints "<lineno>:<line>" for every NON-comment
# line whose command word is `ln -s*` (after start-of-line, &&, ;, |, (, then, do).
link_primitive_lines() {
    awk '
        { line=$0; sub(/^[ \t]+/, "", line) }
        line ~ /^#/ { next }
        {
            if (line ~ /(^|&&|\|\||;|\||\(|then|do)[ \t]*ln[ \t]+-s/) print NR":"$0
        }' "$1"
}

writers=""; bad_mech=""; bad_prim=""
for f in $(cd "$ROOT" && find scripts mcp -type f -name '*.sh' 2>/dev/null | sort); do
    case "$f" in
        scripts/gates/*|*/test_*|*/tests/*|*/fixtures/*) continue ;;
    esac
    grep -qF -f "$DEST_TOKENS" "$ROOT/$f" 2>/dev/null || continue
    prims=$(link_primitive_lines "$ROOT/$f" | wc -l | tr -d ' ')
    mech=$(grep -cE 'hc_ln_relative|hc_want_relative' "$ROOT/$f" 2>/dev/null || true)
    [ "${prims:-0}" -gt 0 ] || [ "${mech:-0}" -gt 0 ] || continue
    writers="$writers $f"
    if ! grep -qF 'portable_symlink_lib.sh' "$ROOT/$f"; then
        bad_mech="$bad_mech $f"
    fi
    if [ "$f" != "$AUTHORITY_REL" ] && [ "$f" != "$RELOCATION_HELPER_REL" ] && [ "${prims:-0}" -gt 0 ]; then
        bad_prim="$bad_prim $f"
    fi
done

if [ -z "$writers" ]; then
    blind TSA-A3-ONE-MECHANISM "no script was identified as a link writer (destinations: $(tr '\n' ' ' < "$DEST_TOKENS")) — the classifier found nothing, which is not a clean result"
elif [ -n "$bad_mech" ]; then
    fail TSA-A3-ONE-MECHANISM "link writer(s) that do NOT go through $LIB_REL:$bad_mech — a second copy of the relative-path rule is how SC-01 happened"
else
    pass TSA-A3-ONE-MECHANISM "every link writer sources the one mechanism ($(echo $writers | tr ' ' '\n' | wc -l | tr -d ' ') writer(s):$(echo $writers))"
fi

if [ ! -f "$ROOT/$RELOCATION_HELPER_REL" ]; then
    fail TSA-A4-ONE-WRITER "the declared relocation helper $RELOCATION_HELPER_REL no longer exists — a stale exemption rots into a silent hole; remove its exemption"
elif [ -n "$bad_prim" ]; then
    fail TSA-A4-ONE-WRITER "bare ln -s primitive(s) outside the authority$bad_prim — one destination must have exactly ONE author of its link text (CON-655 SC-01)"
else
    pass TSA-A4-ONE-WRITER "only $AUTHORITY_REL (and the declared relocation helper) authors link text; no other shipped script hand-rolls a link"
fi

# ── A5 delegation + reachability from the three entry points ────────────────
deleg_bad=""
body=$(awk '/^link_skills\(\)/,/^}/' "$ROOT/$OTHER_INSTALLER_REL" 2>/dev/null)
if [ -z "$body" ]; then
    deleg_bad="$deleg_bad link_skills()-absent"
else
    printf '%s\n' "$body" > "$TMP/ls_body"
    n_prim=$(link_primitive_lines "$TMP/ls_body" | wc -l | tr -d ' ')
    [ "$n_prim" -eq 0 ] || deleg_bad="$deleg_bad link_skills-creates-links($n_prim)"
    printf '%s\n' "$body" | grep -qF 'agent_extensions/install_agent_extensions.sh' \
        || deleg_bad="$deleg_bad link_skills-does-not-call-authority"
    printf '%s\n' "$body" | grep -qF 'hc_want_relative' \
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
# Both runs get an explicit --home AND a redirected $HOME (belt and braces): a run
# of this gate must never write outside its fixture (it once wrote fixture paths
# into the operator's real ~/.pi/agent/settings.json). Verified by TSA-A9.
# fx_env: HOME pinned to the fixture; the variables the installers or the CLIs they could
# call use to choose where to write are unset (PI_CODING_AGENT_DIR beats HOME in pi, the XDG
# location variables, the CLI config dirs, and the four npm prefix/userconfig/cache keys in both
# spellings; other npm_config_* keys are NOT scrubbed here because PI_REQUIRED_PACKAGES=off means
# no npm runs at all, and the engine's own pi_env scrubs the whole class in fixture mode);
# the HELIX_AGENT_* / HELIX_GUARD_HOOKS_FILE overrides are scrubbed (a caller opt-out such as
# HELIX_AGENT_EXTENSIONS=off must not change what the fixture wires); PI_REQUIRED_PACKAGES=off so the fixture run never runs a pi install at all (A6-A8 need none).
fx_env() { env -u PI_CODING_AGENT_DIR -u CLAUDE_CONFIG_DIR -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_CACHE_HOME \
        -u XDG_STATE_HOME -u OPENCODE_CONFIG -u OPENCODE_CONFIG_DIR -u CODEX_HOME -u GEMINI_CLI_HOME \
        -u HELIX_AGENT_EXTENSIONS -u HELIX_AGENT_PLATFORMS_FILE -u HELIX_AGENT_EXTENSIONS_FILE \
        -u HELIX_AGENT_HOOKS_FILE -u HELIX_GUARD_HOOKS_FILE -u NPM_CONFIG_PREFIX -u npm_config_prefix -u NPM_CONFIG_USERCONFIG -u NPM_CONFIG_CACHE \
        HOME="$FXH" PI_REQUIRED_PACKAGES=off "$@"; }
run_A() { fx_env bash "$FX/$OTHER_INSTALLER_REL" "$FXP" --skills-only --home "$FXH" >/dev/null 2>&1; }
run_B() { fx_env bash "$FX/scripts/agent_extensions/install_agent_extensions.sh" \
            --project-root "$FXP" --home "$FXH" --scope project --non-interactive --quiet >/dev/null 2>&1; }
# ── A9 instrument: the user-scope destinations ANY of the installers can write ──
# REAL_HOME is assigned before use and has no default: an empty home makes A9 BLIND.
REAL_HOME=${HOME-}   # no default: an unset or empty HOME makes A9 BLIND (never aborts the gate)
# The attribution needle is the UNIQUE mktemp basename of the fixture root, not its absolute path:
# real tools store RELATIVE spellings (pi stores a local package relative to its agent dir, the
# authority writes relative link text), and the relative text keeps only the basename when the
# temp root sits under HOME. Every spelling of a path into the fixture contains it.
A9_NEEDLE=${TMP##*/}
# Watched = the fixed config files + every user-scope destination platforms.tsv declares
# (columns 6/8/11) + the pi agent dir and claude config dir when the caller exports them.
# Reading order: the declared table is the authority, the fixed list is the floor.
WATCH=()
add_watch() { case "$1" in ''|-) ;; *) WATCH+=("$1") ;; esac; }
for f in .pi/agent/settings.json .pi/agent/provider-failover.json .pi/agent/mcp.json .claude/settings.json .claude/skills .config/opencode/opencode.json; do
    add_watch "$REAL_HOME/$f"
done
PLAT_TSV="$ROOT/scripts/agent_extensions/platforms.tsv"
[ -r "$PLAT_TSV" ] || PLAT_TSV="$SELF_DIR/../agent_extensions/platforms.tsv"
if [ -r "$PLAT_TSV" ]; then
    while IFS=$'\t' read -r _p _c2 _c3 _c4 _c5 u_skills _c7 u_ext _c9 _c10 u_mcp _rest; do
        case "$_p" in ''|\#*) continue ;; esac
        for _u in "$u_skills" "$u_ext" "$u_mcp"; do
            _u=${_u#\~/}
            case "$_u" in ''|-) continue ;; /*) add_watch "$_u" ;; *) add_watch "$REAL_HOME/$_u" ;; esac
        done
    done < "$PLAT_TSV"
fi
for _d in "${PI_CODING_AGENT_DIR:-}" ; do
    [ -z "$_d" ] || for f in settings.json provider-failover.json mcp.json extensions skills; do add_watch "$_d/$f"; done
done
[ -z "${CLAUDE_CONFIG_DIR:-}" ] || for f in settings.json skills plugins; do add_watch "$CLAUDE_CONFIG_DIR/$f"; done
real_home_snap() { # path<TAB>kind<TAB>content-id for every file/link under every watched path
    local p f
    for p in "${WATCH[@]}"; do
        if [ ! -e "$p" ] && [ ! -L "$p" ]; then printf '%s\tabsent\t-\n' "$p"; continue; fi
        find "$p" -maxdepth 3 \( -type f -o -type l \) -print0 2>/dev/null | sort -z | while IFS= read -r -d '' f; do
            if [ -L "$f" ]; then printf '%s\tL\t%s\n' "$f" "$(readlink -- "$f")"
            elif [ "$(stat -c %s -- "$f" 2>/dev/null || echo 0)" -gt 8388608 ]; then printf '%s\tF\tsize:%s\n' "$f" "$(stat -c %s -- "$f")"
            else printf '%s\tF\t%s\n' "$f" "$(sha256sum < "$f" 2>/dev/null | cut -d' ' -f1)"; fi
        done
    done
}
real_home_mentions() { # every watched file/link whose CONTENT or TARGET names the fixture root
    local p
    for p in "${WATCH[@]}"; do
        [ -e "$p" ] || [ -L "$p" ] || continue
        find "$p" -maxdepth 3 -type f -size -8192k -exec grep -lIF -- "$A9_NEEDLE" {} + 2>/dev/null
        find "$p" -maxdepth 3 -type l -lname "*$A9_NEEDLE*" -print 2>/dev/null
    done | LC_ALL=C sort -u
}
real_snap_before=$(real_home_snap)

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
        fail TSA-A6-NO-FLIP "a re-run CHANGED the link targets after the system was fully wired ($flip) — one installer is rewriting the other's links; divergence:$(diff "$TMP/m2" "$TMP/m3" 2>/dev/null | head -n 6 | tr '\n' ' ')"
    elif [ -n "$subset_bad" ]; then
        fail TSA-A6-NO-FLIP "the other installer's own links are not a byte-identical subset of the authority's full wiring — two spellings of the same destination:$(printf '%s' "$subset_bad" | head -n 3 | tr '\n' ' ')"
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
    fail TSA-A8-FIXTURE-LINKS-PORTABLE "wired link(s) whose STORED text is not the portable text (host-baked):$(head -n 1 "$TMP/a8" | cut -c1-300)"
else
    pass TSA-A8-FIXTURE-LINKS-PORTABLE "every one of the $(wc -l < "$TMP/m2" | tr -d ' ') wired link(s) stores exactly the portable target the shared mechanism computes"
fi
fi

# A9: the fixture runs must not have written outside the fixture. Attribution is by
# CONTENT, not by timing: a changed watched file is blamed on the fixture only when it
# names the fixture root; a change that does not is reported as unattributed (a concurrent
# writer on the host), BLIND, never a false FAIL (the gate cannot tell who wrote it).
real_snap_after=$(real_home_snap)
a9_mentions=$(real_home_mentions)
a9_changed=$(diff <(printf '%s\n' "$real_snap_before") <(printf '%s\n' "$real_snap_after") | sed -n 's/^[<>] \([^\t]*\)\t.*/\1/p' | LC_ALL=C sort -u)
if [ -z "$REAL_HOME" ]; then
    blind TSA-A9-NO-HOME-LEAK "HOME is empty: the real-home snapshot cannot be taken"
elif [ -n "$a9_mentions" ]; then
    fail TSA-A9-NO-HOME-LEAK "a user-scope file outside the fixture NAMES the fixture root (the fixture runs wrote it): $(printf '%s' "$a9_mentions" | head -n 3 | tr '\n' ' ')"
elif [ -n "$a9_changed" ]; then
    blind TSA-A9-NO-HOME-LEAK "UNATTRIBUTED change under the watched user-scope paths (none names the fixture root, so it is probably a concurrent writer, not this gate): $(printf '%s' "$a9_changed" | head -n 3 | tr '\n' ' ')"
else
    pass TSA-A9-NO-HOME-LEAK "${#WATCH[@]} watched user-scope path(s) (platforms.tsv user dirs/MCP configs + fixed config files + PI_CODING_AGENT_DIR/CLAUDE_CONFIG_DIR when exported) are unchanged by content/target, and none contains the fixture root's unique name in any spelling (absolute or relative); NOT measured: any path outside that watch list"
fi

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
if [ "$N_PASS" -eq 0 ]; then
    printf 'VERDICT%s%s%sSKIP\n' "$TAB" "$GATE" "$TAB"
    exit 3
fi
printf 'VERDICT%s%s%sPASS\n' "$TAB" "$GATE" "$TAB"
[ "$QUIET" -eq 1 ] || printf '✅ %s: PASS (%s checks)\n' "$GATE" "$N_PASS"
exit 0
