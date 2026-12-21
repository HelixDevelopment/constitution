#!/usr/bin/env bash
# shellcheck shell=bash
# scripts/lib/constitution_rule_audits.sh — the built-in rule audits behind
# scripts/verify-all-constitution-rules.sh (§11.4.32).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.32 names six checks its post-pull sweep MUST run. Two of them are
# already landed gates in this repository and the sweep delegates to them:
#   CONST-051(C) nested-own-org chains -> scripts/gates/cm_hub_engine_no_ownorg_nesting.sh
#   the governance-cascade verifier     -> scripts/gates/covenant_propagation_suite.sh
# The other four — CONST-053 (.gitignore / no-versioned-build-artefacts),
# CONST-052 (§11.4.29 naming conformance), CONST-050(A) (§11.4.27(A)
# no fakes outside unit tests) and CONST-035 (the anti-bluff smoke) — had NO
# implementation anywhere in the tree when this file was written (measured:
# `ls scripts/gates | grep -iE 'gitignore|case|no_fakes|bluff'` -> 0 hits).
# This file is those four audits, written so the sweep can run them and so each
# one can be exercised on its own by the paired meta-test.
#
# ── Design: every audit is an INSTRUMENT that proves it can see ──────────────
# A zero is the most dangerous answer an instrument can give: a blind detector
# and a clean tree return the identical nothing (§11.4.201(7), §11.4.273). So
# each audit runs an internal NEEDLE PAIR before it reports anything:
#   positive needle — a synthetic offender MUST be flagged;
#   negative needle — a synthetic clean entry MUST NOT be flagged;
#   non-empty needle — an empty work list is BLIND, never PASS.
# If a needle pair does not behave, the audit prints BLIND and exits 2. It never
# converts an instrument failure into a PASS.
#
# ── Honest boundaries (§11.4.6) — what these audits do NOT check ─────────────
#   CONST-053: patterns are a CLOSED class list (build artefacts, caches, temp
#     files, secrets, generated logs, IDE state) per §11.4.30. A tracked path
#     that is legitimately one of those classes — captured evidence (§11.4.5/
#     §11.4.69), a test fixture, tracked tool state that code READS — is exempt
#     ONLY through a row in config/constitution_rules_sweep_exceptions.tsv with
#     a closed reason class and a written justification. An unlisted path that
#     matches is a FAIL. The audit does not judge whether a file is *content*-
#     secret; that is §11.4.10's credential scan, a different instrument.
#   CONST-052: DIRECTORY names only (§11.4.29's own subject: "Submodules and
#     directories"). The FILE-name half is NOT checked and is reported as an
#     explicit `NOT-CHECKED` gap: measured on the tree this landed against,
#     1649 tracked file names carry uppercase characters, the overwhelming
#     majority being conventional (README/CHANGELOG/AGENTS/…), language-
#     mandated, or quoted fixture names. A file-name check on that population
#     is a false-positive refusal machine — the §11.4.201(1) FAIL-bluff — so it
#     is declined VISIBLY here rather than tuned until green.
#   CONST-050(A): matches mock-family import/load text in NON-test sources. It
#     is a text instrument, not a resolver: a mock module reached through a
#     dynamic mechanism (`importlib`, `eval`, a plugin registry) is not seen.
#   CONST-035: the "anti-bluff smoke-scan" implemented here is decidable and
#     local: every gate-backed check the sweep delegates to MUST carry a paired
#     §1.1 mutation test, because an unpaired gate is a gate nobody has shown
#     able to fail (§11.4.115(F)). It does NOT audit the *content* of those
#     gates, and it does not prove a paired mutation test is any good.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   . scripts/lib/constitution_rule_audits.sh
#   cra_list                                  # audit ids, one per line
#   cra_run <audit-id> [--root DIR] [--exceptions FILE] [--max-offenders N]
#                      [--quiet]
#   cra_run const053_gitignore --root .
#   CRA_FILE_LIST=/tmp/paths cra_run const052_case --root /tmp/fixture
#
#   Standalone (the sweep calls it this way, so each audit is its own process):
#   bash scripts/lib/constitution_rule_audits.sh <audit-id> [options…]
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   --root DIR          tree to audit (default: the repository above this file)
#   --exceptions FILE   exception TSV (default: <root>/config/
#                       constitution_rules_sweep_exceptions.tsv when present)
#   --max-offenders N   cap the printed offender list (default 25; the count is
#                       always the true count, never the printed one)
#   --quiet             suppress PASS detail
#   CRA_FILE_LIST       newline-separated relative paths to audit INSTEAD of
#                       `git ls-files` (the hermetic path the meta-test uses;
#                       it never changes what the matcher does)
#   CRA_REGISTRY        registry path for const035_antibluff_pairing
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `PASS|FAIL|BLIND|SKIP <AUDIT-ID> …` verdict line, plus `FAIL: <rule> —
#   <what> at <path>` offender lines in the shape §11.4.32(3) requires, plus
#   `AUDIT|<id>|<verdict>|<n_offenders>|<n_checked>` machine lines.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only against the audited tree. Needle fixtures are built under mktemp
#   and removed on exit. Nothing is written to the host, the repository, or any
#   network location.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash 4+, coreutils, git (only to enumerate tracked paths unless
#   CRA_FILE_LIST is set), awk. No python, no network.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS   1 FAIL   2 BLIND (instrument or input unusable — never a pass)
#   3 SKIP (the declared scope resolved to nothing to inspect)
#   4 configuration error (bad args, malformed exceptions/registry file)
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.32 (this sweep), §11.4.30 / CONST-053, §11.4.29 / CONST-052,
#   §11.4.27(A) / CONST-050(A), §11.4.115(F) / CONST-035, §11.4.201(1)(7),
#   §11.4.273 (needles), §1.1 (the pairing CONST-035 measures),
#   caller: scripts/verify-all-constitution-rules.sh,
#   guide: docs/scripts/constitution_rule_audits.md
#
# Classification: universal (§11.4.17).

# Anti-bluff: this file must not be a "library" that silently does nothing when
# sourced with a broken environment. Every failure path exits non-zero.

cra__usage() {
    sed -n '1,110p' "${BASH_SOURCE[0]:-$0}" | sed -n '/^# ── Usage/,/^# ── Inputs/p'
}

cra_list() {
    cat <<'EOF'
const053_gitignore
const052_case
const050a_mock_from_production
const035_antibluff_pairing
gate_coverage
EOF
}

cra__config_error() { printf 'AUDIT-CONFIG-ERROR: %s\n' "$*" >&2; return 4; }

# cra__file_list <root> — read CRA_FILE_LIST or `git ls-files`; prints nothing
# and returns 3 when the source is unusable (caller turns that into BLIND).
cra__file_list() {
    local root="$1"
    if [ -n "${CRA_FILE_LIST:-}" ]; then
        [ -r "$CRA_FILE_LIST" ] || return 3
        cat "$CRA_FILE_LIST"
        return 0
    fi
    command -v git >/dev/null 2>&1 || return 3
    git -C "$root" ls-files 2>/dev/null || return 3
}

# cra__norm <path> — normalise a leading "./" away so patterns match.
# NOTE: returns via stdout, so it forks a subshell. NEVER call it once per path
# in a 12 000-path loop (measured: 12 660 forks = 57 s). Inline the two-line
# `while` form below instead, as the audits do.
cra__norm() { local p="$1"; while [ "${p#./}" != "$p" ]; do p="${p#./}"; done; printf '%s' "$p"; }

# ── exceptions ──────────────────────────────────────────────────────────────
# Format (TAB): check_id <TAB> glob <TAB> reason_class <TAB> justification
# glob is a bash shell pattern. reason_class is CLOSED.
CRA_EXCEPTION_CLASSES="captured-evidence fixture tooling-state vendored placeholder test-tooling"

# cra__load_exceptions <file> <check_id> — validates the WHOLE file (so one
# malformed row is a config error for every audit, not a silent skip for one)
# and prints the rows for <check_id>.
cra__load_exceptions() {
    local file="$1" check="$2"
    [ -n "$file" ] || return 0
    if [ ! -e "$file" ]; then
        printf 'AUDIT-NOTE: no exception file at %s (nothing exempt)\n' "$file" >&2
        return 0
    fi
    [ -r "$file" ] || { cra__config_error "exception file unreadable: $file"; return $?; }
    local lineno=0 id glob cls just ok=1
    while IFS=$'\t' read -r id glob cls just || [ -n "$id" ]; do
        lineno=$((lineno + 1))
        case "$id" in ''|\#*) continue ;; esac
        if [ -z "$glob" ] || [ -z "$cls" ] || [ -z "$just" ]; then
            printf 'AUDIT-CONFIG-ERROR: %s:%d — needs 4 TAB fields (check_id, glob, reason_class, justification)\n' "$file" "$lineno" >&2
            ok=0; continue
        fi
        case " $CRA_EXCEPTION_CLASSES " in
            *" $cls "*) ;;
            *) printf 'AUDIT-CONFIG-ERROR: %s:%d — reason_class "%s" is not one of: %s\n' \
                   "$file" "$lineno" "$cls" "$CRA_EXCEPTION_CLASSES" >&2; ok=0 ;;
        esac
    done < "$file"
    [ "$ok" -eq 1 ] || return 4
    awk -F'\t' -v c="$check" '$1==c && $2!="" {print $2}' "$file"
}

# cra__exempt <path> <glob-list-newline> — 0 when <path> matches any glob.
cra__exempt() {
    local p="$1" globs="$2" g
    [ -n "$globs" ] || return 1
    while IFS= read -r g; do
        [ -n "$g" ] || continue
        # shellcheck disable=SC2053  # deliberate: $g IS a pattern, unquoted RHS
        if [[ "$p" == $g ]]; then return 0; fi
    done <<< "$globs"
    return 1
}

cra__report_offender() {
    local idx="$1" max="$2" line="$3"
    if [ "$idx" -le "$max" ]; then printf '%s\n' "$line"; fi
}

# ── CONST-053 patterns (file-level: see the note inside cra_const053) ───────
C53_PATS=(
    # build artefacts
    'build/*' 'dist/*' 'target/*' '*.exe' '*.so' '*.dll' '*.dylib'
    '*.class' '*.pyc' '*.o' '*.a' '*.jar' '__pycache__/*'
    # caches
    'node_modules/*' '.gradle/*' '.terraform/*'
    # temp files + OS state
    '*.tmp' '*.swp' '*.swo' '.DS_Store'
    # secrets
    '.env' '*.env' '*.pem' '*.key' '*.p12' '*.pfx' 'id_rsa*' '.netrc'
    'secrets/*' '*secrets/*' 'api_keys.sh'
    # generated logs + coverage
    '*.log' 'coverage.out' '*coverage.out' 'htmlcov/*' '*htmlcov/*'
    # IDE personal state
    '.idea/*' '*.idea/*' '.history/*' '*.history/*'
)
C53_LABELS=(
    'a build artefact' 'a build artefact' 'a build artefact' 'a build artefact'
    'a build artefact' 'a build artefact' 'a build artefact' 'a build artefact'
    'a build artefact' 'a build artefact' 'a build artefact' 'a build artefact'
    'a build artefact' 'a cache file' 'a cache file' 'a cache file'
    'a temp file' 'a temp file' 'a temp file' 'OS/IDE personal state'
    'the main .env file' 'an environment secret file' 'a private key'
    'a private key' 'a private key' 'a private key' 'an SSH private key'
    'a credentials file' 'a secrets directory' 'a secrets directory'
    'a credentials file' 'a generated log' 'a coverage artefact'
    'a coverage artefact' 'a coverage artefact' 'a coverage artefact'
    'IDE personal state' 'IDE personal state' 'shell history state'
    'shell history state'
)

# ── CONST-053 — §11.4.30 must not version build artefacts / caches / temp /
# secrets / generated logs (§11.4.32 names it CONST-053 `.gitignore` audit).
cra_const053() {
    local root="$1" excfile="$2" max="$3" quiet="$4"
    # Shell GLOBS (bash `[[ path == pattern ]]`), never ERE. A `*` also spans
    # `/`, so one pattern covers every depth without `*/` duplicates. These are
    # FILE-LEVEL globals, not locals: an earlier version rebuilt a local array
    # through `eval` for every one of 12 660 paths and took 49 s; iterating two
    # hoisted arrays takes about a second for the same answer.
    local exc globs rc=0
    globs="$(cra__load_exceptions "$excfile" const053_gitignore)" || return 4

    # NEEDLE PAIR — the matcher must see a planted offender and clear a clean path.
    local needle_bad=0 needle_good=0
    _c53_match 'zz_needle_9x.log' && needle_bad=1
    _c53_match 'src/main.c' && needle_good=1
    if [ "$needle_bad" -ne 1 ] || [ "$needle_good" -ne 0 ]; then
        printf 'BLIND CONST-053 — needle pair failed (flagged_planted=%s flagged_clean=%s): the pattern instrument cannot be trusted\n' \
            "$needle_bad" "$needle_good"
        printf 'AUDIT|const053_gitignore|BLIND|0|0\n'
        return 2
    fi

    local list n=0 offenders=0 checked=0 path
    list="$(cra__file_list "$root")" || { printf 'BLIND CONST-053 — cannot enumerate tracked paths under %s\n' "$root"; printf 'AUDIT|const053_gitignore|BLIND|0|0\n'; return 2; }
    [ -n "$list" ] || { printf 'BLIND CONST-053 — path enumeration returned nothing; an empty tree is not a clean tree\n'; printf 'AUDIT|const053_gitignore|BLIND|0|0\n'; return 2; }

    while IFS= read -r path; do
        [ -n "$path" ] || continue
        while [ "${path#./}" != "$path" ]; do path="${path#./}"; done
        checked=$((checked + 1))
        case "$path" in *.env.example|*/.env.example|.env.example) continue ;; esac
        if _c53_hit "$path"; then
            if cra__exempt "$path" "$globs"; then continue; fi
            offenders=$((offenders + 1))
            cra__report_offender "$offenders" "$max" "FAIL: CONST-053 — $C53_LABEL tracked at $path"
        fi
    done <<< "$list"

    if [ "$offenders" -ne 0 ]; then
        printf 'FAIL CONST-053 — %d tracked path(s) violate §11.4.30 (of %d audited); exempt a legitimate class in %s with a justified reason_class\n' \
            "$offenders" "$checked" "${excfile:-<no exception file>}"
        printf 'AUDIT|const053_gitignore|FAIL|%d|%d\n' "$offenders" "$checked"
        return 1
    fi
    [ "$quiet" -eq 1 ] || printf 'PASS CONST-053 — no tracked path matches a forbidden class (%d paths audited, %d exception row(s))\n' "$checked" "$(printf '%s' "$globs" | grep -c . || true)"
    printf 'AUDIT|const053_gitignore|PASS|0|%d\n' "$checked"
    return 0
}

# _c53_match <path> — 0 when the path matches any forbidden-class pattern.
_c53_match() {
    local p="$1" pat
    for pat in "${C53_PATS[@]}"; do
        # shellcheck disable=SC2053  # deliberate: $pat IS a pattern
        [[ "$p" == $pat ]] && return 0
    done
    return 1
}

# _c53_hit <path> — 0 and sets C53_LABEL on a match.
_c53_hit() {
    local p="$1" i
    for i in "${!C53_PATS[@]}"; do
        # shellcheck disable=SC2053  # deliberate: the array holds patterns
        if [[ "$p" == ${C53_PATS[$i]} ]]; then C53_LABEL="${C53_LABELS[$i]:-a forbidden class}"; return 0; fi
    done
    return 1
}

# ── CONST-052 — §11.4.29 lowercase snake_case DIRECTORY names.
cra_const052() {
    local root="$1" excfile="$2" max="$3" quiet="$4"
    local globs rc=0
    globs="$(cra__load_exceptions "$excfile" const052_case)" || return 4

    # NEEDLE PAIR — a mixed-case directory must be flagged, a snake_case one not.
    local nb=0 ng=0
    _c52_bad 'FooBar' && nb=1
    _c52_bad 'foo_bar' && ng=1
    if [ "$nb" -ne 1 ] || [ "$ng" -ne 0 ]; then
        printf 'BLIND CONST-052 — needle pair failed (flagged_planted=%s flagged_clean=%s): the case instrument cannot be trusted\n' "$nb" "$ng"
        printf 'AUDIT|const052_case|BLIND|0|0\n'
        return 2
    fi

    local list
    list="$(cra__file_list "$root")" || { printf 'BLIND CONST-052 — cannot enumerate tracked paths under %s\n' "$root"; printf 'AUDIT|const052_case|BLIND|0|0\n'; return 2; }
    [ -n "$list" ] || { printf 'BLIND CONST-052 — path enumeration returned nothing; an empty tree is not a clean tree\n'; printf 'AUDIT|const052_case|BLIND|0|0\n'; return 2; }

    local -A seen=()
    local path d seg i offenders=0 checked=0 files=0
    while IFS= read -r path; do
        [ -n "$path" ] || continue
        while [ "${path#./}" != "$path" ]; do path="${path#./}"; done
        files=$((files + 1))
        d=""
        local -a segs
        IFS=/ read -r -a segs <<< "$path"
        local last=$(( ${#segs[@]} - 1 ))
        for ((i = 0; i < last; i++)); do
            seg="${segs[$i]}"
            d="${d:-}${d:+/}$seg"
            [ -n "${seen[$d]:-}" ] && continue
            seen[$d]=1
            checked=$((checked + 1))
            if ! _c52_bad "$seg"; then continue; fi
            cra__exempt "$d" "$globs" && continue
            offenders=$((offenders + 1))
            cra__report_offender "$offenders" "$max" "FAIL: CONST-052 — directory '$d' is not lowercase snake_case (§11.4.29; segment '$seg')"
        done
    done <<< "$list"

    # The file-name half is a DECLARED gap, reported every run (§11.4.6).
    local file_upper
    file_upper="$(awk -F/ '$NF ~ /[A-Z]| / {c++} END{print c+0}' <<< "$list")"
    printf 'NOT-CHECKED CONST-052 file-name-case — %d tracked file name(s) carry uppercase/space; the rule is applied to DIRECTORIES only, because a file-name check on this population is a false-positive refusal machine (see docs/scripts/constitution_rule_audits.md)\n' "$file_upper"

    if [ "$offenders" -ne 0 ]; then
        printf 'FAIL CONST-052 — %d directory name(s) violate §11.4.29 (of %d dirs over %d files)\n' "$offenders" "$checked" "$files"
        printf 'AUDIT|const052_case|FAIL|%d|%d\n' "$offenders" "$checked"
        return 1
    fi
    [ "$quiet" -eq 1 ] || printf 'PASS CONST-052 — every audited directory is lowercase snake_case (%d dirs over %d files)\n' "$checked" "$files"
    printf 'AUDIT|const052_case|PASS|0|%d\n' "$checked"
    return 0
}

# _c52_bad <segment> — 0 when the segment is NOT lowercase snake_case.
_c52_bad() {
    case "$1" in
        .*) return 1 ;;
        *' '*) return 0 ;;
    esac
    # Bash's own regex engine, NOT a `grep` fork: the first version forked grep
    # once per directory segment (measured 73 s over 1 632 dirs).
    [[ "$1" =~ ^[a-z0-9_][a-z0-9._-]*$ ]] && return 1
    return 0
}

# ── CONST-050(A) — §11.4.27(A): no mocks/fakes/stubs outside unit tests.
#
# ONE ERE, used by BOTH the scan and the needle pair (C50A_PATTERN below).
C50A_PATTERN='^[[:space:]]*(import|from)[[:space:]]+[A-Za-z0-9_.]*\.?(mock|MagicMock|pytest_mock|faker)([[:space:]]|$)|^[[:space:]]*from[[:space:]]+unittest[[:space:]]+import[[:space:]]+mock|require\(["'"'"'][^"'"'"']*(mock|fake)|^[[:space:]]*from[[:space:]]+["'"'"'][^"'"'"']*(mock|fake)|^[[:space:]]*"[^"]*/(mock|fake)[^"]*"[[:space:]]*$|^[[:space:]]*(\.|source)[[:space:]]+[^[:space:]]*(fake|mock|fixture)'

cra_const050a() {
    local root="$1" excfile="$2" max="$3" quiet="$4" globs
    globs="$(cra__load_exceptions "$excfile" const050a_mock_from_production)" || return 4

    local list
    list="$(cra__file_list "$root")" || { printf 'BLIND CONST-050(A) — cannot enumerate tracked paths under %s\n' "$root"; printf 'AUDIT|const050a_mock_from_production|BLIND|0|0\n'; return 2; }
    [ -n "$list" ] || { printf 'BLIND CONST-050(A) — path enumeration returned nothing; an empty tree is not a clean tree\n'; printf 'AUDIT|const050a_mock_from_production|BLIND|0|0\n'; return 2; }

    # NEEDLE PAIR against the REAL pattern (the same variable the scan uses).
    local nb=0 ng=0
    printf '%s\n' 'import mock' | grep -qE "$C50A_PATTERN" && nb=1
    printf '%s\n' 'import json' | grep -qE "$C50A_PATTERN" && ng=1
    if [ "$nb" -ne 1 ] || [ "$ng" -ne 0 ]; then
        printf 'BLIND CONST-050(A) — needle pair failed (flagged_planted=%s flagged_clean=%s): the mock-import instrument cannot be trusted\n' "$nb" "$ng"
        printf 'AUDIT|const050a_mock_from_production|BLIND|0|0\n'
        return 2
    fi
    # NEEDLE PAIR on the test-path classifier: a test path is exempt, a prod one is not.
    local tb=0 tp=0
    _c50a_is_test 'scripts/core/thing.py' && tb=1
    _c50a_is_test 'scripts/core/tests/test_thing.py' && tp=1
    if [ "$tb" -ne 0 ] || [ "$tp" -ne 1 ]; then
        printf 'BLIND CONST-050(A) — test-path classifier needle failed (prod_classified_test=%s test_classified_test=%s)\n' "$tb" "$tp"
        printf 'AUDIT|const050a_mock_from_production|BLIND|0|0\n'
        return 2
    fi

    local tmpd candidates hits
    tmpd="$(mktemp -d)" || { printf 'BLIND CONST-050(A) — mktemp failed\n'; printf 'AUDIT|const050a_mock_from_production|BLIND|0|0\n'; return 2; }
    # shellcheck disable=SC2064
    trap "rm -rf -- '$tmpd'" RETURN
    candidates="$tmpd/candidates"; hits="$tmpd/hits"
    : > "$candidates"
    local path checked=0
    while IFS= read -r path; do
        [ -n "$path" ] || continue
        while [ "${path#./}" != "$path" ]; do path="${path#./}"; done
        case "$path" in
            *.py|*.js|*.mjs|*.cjs|*.ts|*.go|*.sh) ;;
            *) continue ;;
        esac
        cra__exempt "$path" "$globs" && continue
        _c50a_is_test "$path" && continue
        [ -f "$root/$path" ] || continue
        printf '%s\n' "$path" >> "$candidates"
        checked=$((checked + 1))
    done <<< "$list"

    if [ "$checked" -eq 0 ]; then
        printf 'BLIND CONST-050(A) — no non-test source resolved to scan under %s; an empty candidate set is not a clean set\n' "$root"
        printf 'AUDIT|const050a_mock_from_production|BLIND|0|0\n'
        return 2
    fi

    # ONE batched grep over the candidate list (a per-line fork per source line
    # did not finish 12 660 files inside 300 s — measured, then replaced).
    ( cd "$root" && tr '\n' '\0' < "$candidates" | xargs -0 -r grep -nHE -- "$C50A_PATTERN" ) > "$hits" 2>/dev/null || true

    local offenders=0 hit
    while IFS= read -r hit; do
        [ -n "$hit" ] || continue
        offenders=$((offenders + 1))
        cra__report_offender "$offenders" "$max" "FAIL: CONST-050(A) — production source ${hit} loads a test double (§11.4.27(A))"
    done < "$hits"

    if [ "$offenders" -ne 0 ]; then
        printf 'FAIL CONST-050(A) — %d mock/fake load site(s) in non-test sources (of %d scanned files)\n' "$offenders" "$checked"
        printf 'AUDIT|const050a_mock_from_production|FAIL|%d|%d\n' "$offenders" "$checked"
        return 1
    fi
    [ "$quiet" -eq 1 ] || printf 'PASS CONST-050(A) — no mock/fake load site in %d non-test source(s)\n' "$checked"
    printf 'AUDIT|const050a_mock_from_production|PASS|0|%d\n' "$checked"
    return 0
}

# _c50a_is_test <path> — 0 when the path is a test/fixture source (allowed).
_c50a_is_test() {
    case "$1" in
        */tests/*|*/test/*|tests/*|test/*) return 0 ;;
        */fixtures/*|*/fixture/*|fixtures/*) return 0 ;;
        *_test.*|*_test|*.test.*|*.spec.*|test_*|*/test_*) return 0 ;;
    esac
    return 1
}

# _c50a_content is gone: the scan and the needle pair now share ONE ERE
# (C50A_PATTERN) so the instrument that is proved able to see is byte-for-byte
# the instrument that runs (§11.4.273(7)(b)).

# ── CONST-035 — anti-bluff smoke: every delegated gate carries a paired §1.1
# mutation test (a gate nobody has shown able to fail is unvalidated
# instrumentation, §11.4.115(F)).
cra_const035() {
    local root="$1" excfile="$2" max="$3" quiet="$4" globs
    local registry="${CRA_REGISTRY:-$root/config/constitution_rules_sweep.tsv}"
    globs="$(cra__load_exceptions "$excfile" const035_antibluff_pairing)" || return 4

    # NEEDLE PAIR on the classifier itself: a missing paired test must be an
    # offender, a present one must not. Synthetic rows, no filesystem needed.
    local nb=0 ng=0
    _c35_bad_row "zz_fab_gate.sh" "" && nb=1
    _c35_bad_row "zz_fab_gate.sh" "zz_fab_gate_mutation_test.sh" && ng=1
    if [ "$nb" -ne 1 ] || [ "$ng" -ne 0 ]; then
        printf 'BLIND CONST-035 — needle pair failed (flagged_unpaired=%s flagged_paired=%s)\n' "$nb" "$ng"
        printf 'AUDIT|const035_antibluff_pairing|BLIND|0|0\n'
        return 2
    fi

    [ -r "$registry" ] || { printf 'BLIND CONST-035 — registry unreadable: %s\n' "$registry"; printf 'AUDIT|const035_antibluff_pairing|BLIND|0|0\n'; return 2; }
    local rows
    rows="$(awk -F'\t' 'BEGIN{IGNORECASE=0} /^[[:space:]]*#/ || NF<5 {next} $3=="gate" {print $1"\t"$4"\t"$5}' "$registry")"
    [ -n "$rows" ] || { printf 'BLIND CONST-035 — the registry declares no gate-backed check, so there is nothing to smoke-scan (an empty set is not a pass)\n'; printf 'AUDIT|const035_antibluff_pairing|BLIND|0|0\n'; return 2; }

    local checked=0 offenders=0 id runner paired need
    while IFS=$'\t' read -r id runner paired; do
        [ -n "$runner" ] || continue
        checked=$((checked + 1))
        if [ -z "$paired" ]; then paired="${runner%.sh}_mutation_test.sh"; fi
        cra__exempt "$runner" "$globs" && continue
        if [ ! -f "$root/$paired" ]; then
            offenders=$((offenders + 1))
            cra__report_offender "$offenders" "$max" "FAIL: CONST-035 — gate-backed check '$id' has no paired §1.1 mutation test at $paired (§11.4.115(F): an unpaired gate has not been shown able to fail)"
        elif [ ! -x "$root/$paired" ]; then
            printf 'NOTE CONST-035 — %s is not executable; accepted, because this repository invokes tests as `bash <file>` (requiring +x here would be a §11.4.201(1) false-positive refusal)\n' "$paired"
        fi
    done <<< "$rows"

    if [ "$offenders" -ne 0 ]; then
        printf 'FAIL CONST-035 — %d gate-backed check(s) lack a paired mutation test (of %d)\n' "$offenders" "$checked"
        printf 'AUDIT|const035_antibluff_pairing|FAIL|%d|%d\n' "$offenders" "$checked"
        return 1
    fi
    [ "$quiet" -eq 1 ] || printf 'PASS CONST-035 — every %d gate-backed check carries a paired §1.1 mutation test\n' "$checked"
    printf 'AUDIT|const035_antibluff_pairing|PASS|0|%d\n' "$checked"
    return 0
}

# _c35_bad_row <runner> <paired> — 0 when the row is an OFFENDER (unpaired).
_c35_bad_row() {
    local runner="$1" paired="$2"
    [ -n "$runner" ] || return 1
    [ -z "$paired" ] && return 0
    return 1
}

# ── gate_coverage — §11.4.32 / §11.4.227(A): every gate script is BOUND.
# The sweep runs exactly the checks declared in its registry and does not glob
# scripts/gates/. Measured 2026-12-05: 372 gate scripts existed, 120 were
# declared — 252 gates had never run automatically, and nothing said so. A gate
# that never runs is decoration (§11.4.227(A) "worse than nothing"); an omission
# nobody can see is that plus a lie. This audit makes the partition MANDATORY:
# every gate is either registered (it runs) or declared in
# config/constitution_rules_sweep_unregistered.tsv with a closed-class reason.
# A gate in neither file is a FAIL, so the omission has to be earned.
#
# What it does NOT prove (§11.4.6): that a registered gate is correct, or that a
# recorded reason is a good one — it proves the two sets partition the tree and
# that every recorded class is a member of the closed set with a non-empty
# justification. The QUALITY of each reason is a review obligation (§11.4.142).
CRA_COVERAGE_CLASSES="needs-runtime-topology fails-on-current-tree too-slow-for-sweep side-effect-writes-tree nondeterministic-under-load unpaired-mutation-test superseded"

cra_gate_coverage() {
    local root="$1" max="$2" quiet="$3"
    local registry="${CRA_REGISTRY:-$root/config/constitution_rules_sweep.tsv}"
    local unreg="$root/config/constitution_rules_sweep_unregistered.tsv"
    [ -r "$registry" ] || { printf 'BLIND gate_coverage — registry unreadable: %s\n' "$registry"; printf 'AUDIT|gate_coverage|BLIND|0|0\n'; return 2; }

    # The gate population: depth-1 scripts/gates/*.sh minus the §1.1 paired tests.
    # DEPTH-1 IS LOAD-BEARING: scripts/gates/lib/ holds sourced helpers and
    # scripts/gates/fixtures/ holds test fixtures — neither is a gate, and a
    # recursive glob reported 44 of them as unbound (measured 2026-12-05, which
    # is also the proof that this audit can FAIL rather than always pass).
    # git ls-files keeps untracked scratch out of the census; the find fallback
    # exists for a tree git cannot read.
    local pop
    pop="$(git -C "$root" ls-files 'scripts/gates/*.sh' 2>/dev/null \
            | grep -v '_mutation_test\.sh$' | grep -E '^scripts/gates/[^/]+\.sh$' | sort -u)"
    if [ -z "$pop" ]; then
        pop="$(cd "$root" 2>/dev/null && find scripts/gates -maxdepth 1 -name '*.sh' 2>/dev/null | grep -v '_mutation_test\.sh$' | sort -u)"
    fi
    if [ -z "$pop" ]; then
        printf 'BLIND gate_coverage — found zero gate scripts under scripts/gates (an empty population is not full coverage)\n'
        printf 'AUDIT|gate_coverage|BLIND|0|0\n'
        return 2
    fi

    local registered classified
    # The ON-DEMAND registry (same layout; deliberately not in the default sweep, run by
    # `verify-all-constitution-rules.sh --registry <file>`) binds its gates too: they run, only not by default.
    local ondemand="$root/config/constitution_rules_sweep_ondemand.tsv" reg_files=("$registry")
    [ -f "$ondemand" ] && reg_files+=("$ondemand")
    registered="$(awk -F'\t' '/^[[:space:]]*#/ || NF<4 {next} $3!="gate" {next} {print $4}' "${reg_files[@]}" | sort -u)"
    classified=""
    if [ -f "$unreg" ]; then
        # Validate the file itself: 3 columns, a closed-set class, a real reason.
        local bad
        bad="$(awk -F'\t' -v cls="$CRA_COVERAGE_CLASSES" '
            /^[[:space:]]*#/ || NF==0 {next}
            { if (NF<3 || $2=="" || $3=="") { print NR": missing class or reason"; next }
              n=split(cls, a, " "); hit=0; for (i=1;i<=n;i++) if (a[i]==$2) hit=1
              if (!hit) print NR": unknown class "$2 }' "$unreg")"
        if [ -n "$bad" ]; then
            printf 'AUDIT-CONFIG-ERROR: gate_coverage — %s declares malformed rows: %s\n' "$unreg" "$(printf '%s' "$bad" | head -3 | tr '\n' ';')"
            return 4
        fi
        classified="$(awk -F'\t' '/^[[:space:]]*#/ || NF<3 {next} {print $1}' "$unreg" | sort -u)"
    fi

    # NEEDLE PAIR (this is the point of the audit — prove the instrument sees).
    # A synthetic present member must count as present, a synthetic absent one
    # must not: otherwise "zero offenders" means the matcher is blind, not clean.
    local probe_present probe_absent np na
    probe_present="$(printf '%s\n' "$pop" | head -1)"
    probe_absent="scripts/gates/zz_fabricated_coverage_probe.sh"
    np="$(printf '%s\n' "$pop" | _cvg_has "$probe_present")"
    na="$(printf '%s\n' "$pop" | _cvg_has "$probe_absent")"
    if [ "$np" != "1" ] || [ "$na" != "0" ]; then
        printf 'BLIND gate_coverage — needle pair failed (present=%s absent=%s): the census cannot tell a real gate from a fabricated one\n' "$np" "$na"
        printf 'AUDIT|gate_coverage|BLIND|0|0\n'
        return 2
    fi

    local n_pop n_reg n_cls offenders=0
    n_pop="$(printf '%s\n' "$pop" | grep -c .)"
    n_reg="$(printf '%s\n' "$registered" | grep -c .)"
    n_cls="$(printf '%s\n' "$classified" | grep -c .)"

    # (1) a gate in NEITHER file: the invisible omission this audit exists for.
    local g
    while IFS= read -r g; do
        [ -n "$g" ] || continue
        if ! printf '%s\n' "$registered" | _cvg_has "$g" >/dev/null; then
            if ! printf '%s\n' "$classified" | _cvg_has "$g" >/dev/null; then
                offenders=$((offenders + 1))
                cra__report_offender "$offenders" "$max" "FAIL: gate_coverage — $g is neither registered in the §11.4.32 sweep nor declared in config/constitution_rules_sweep_unregistered.tsv with a reason (§11.4.227(A): a gate that never runs is decoration, and an unrecorded omission is invisible)"
            fi
        fi
    done <<< "$pop"

    # (2) a declared non-registration for a file that does not exist: a stale
    # claim that narrows the census while looking like diligence.
    while IFS= read -r g; do
        [ -n "$g" ] || continue
        if ! printf '%s\n' "$pop" | _cvg_has "$g" >/dev/null; then
            offenders=$((offenders + 1))
            cra__report_offender "$offenders" "$max" "FAIL: gate_coverage — config/constitution_rules_sweep_unregistered.tsv declares '$g', which is not a gate script in this tree; the row is a stale claim and must be removed with the file it describes"
        fi
    done <<< "$classified"

    # (3) registered AND declared unregistered: a contradiction, one of the two
    # files is wrong and neither may win silently.
    local both
    both="$(comm -12 <(printf '%s\n' "$registered") <(printf '%s\n' "$classified") 2>/dev/null)"
    if [ -n "$both" ]; then
        while IFS= read -r g; do
            [ -n "$g" ] || continue
            offenders=$((offenders + 1))
            cra__report_offender "$offenders" "$max" "FAIL: gate_coverage — $g is BOTH registered and declared unregistered; one of the two files is lying"
        done <<< "$both"
    fi

    if [ "$offenders" -ne 0 ]; then
        printf 'FAIL gate_coverage — %d coverage defect(s) over %d gate scripts (%d registered, %d declared-unregistered)\n' "$offenders" "$n_pop" "$n_reg" "$n_cls"
        printf 'AUDIT|gate_coverage|FAIL|%d|%d\n' "$offenders" "$n_pop"
        return 1
    fi
    [ "$quiet" -eq 1 ] || printf 'PASS gate_coverage — all %d gate scripts are bound: %d registered in the sweep, %d declared with a closed-class reason\n' "$n_pop" "$n_reg" "$n_cls"
    printf 'AUDIT|gate_coverage|PASS|0|%d\n' "$n_pop"
    return 0
}

# _cvg_has <needle> — stdin list membership. Prints 1/0 AND exits 0 when found,
# 1 when absent, so `if ! … | _cvg_has` tests the ANSWER, not awk's exit status.
# (An earlier draft printed the answer but always exited 0, which made every
# `if !` false and the audit unable to report any offender at all — the exact
# "instrument that cannot fail" class §11.4.115(F)/§11.4.201 forbid.)
# Exact line match, so a prefix never counts as a hit (§11.4.201(7)(a)).
_cvg_has() {
    local needle="$1" found
    found="$(awk -v n="$needle" '$0==n {found=1} END{print (found?1:0)}')"
    printf '%s' "$found"
    [ "$found" = "1" ]
}

# ── dispatcher ──────────────────────────────────────────────────────────────
cra_run() {
    local id="${1:-}"
    [ -n "$id" ] || { cra__config_error "no audit id given (one of: $(cra_list | tr '\n' ' '))"; return 4; }
    shift
    local root exc max=25 quiet=0
    root="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
    exc=""
    while [ $# -gt 0 ]; do
        case "$1" in
            --root) [ $# -ge 2 ] || { cra__config_error "--root needs a value"; return 4; }; root="$2"; shift 2 ;;
            --exceptions) [ $# -ge 2 ] || { cra__config_error "--exceptions needs a value"; return 4; }; exc="$2"; shift 2 ;;
            --max-offenders) [ $# -ge 2 ] || { cra__config_error "--max-offenders needs a value"; return 4; }; max="$2"; shift 2 ;;
            --quiet) quiet=1; shift ;;
            *) cra__config_error "unknown argument: $1"; return 4 ;;
        esac
    done
    [ -d "$root" ] || { printf 'BLIND %s — root is not a directory: %s\n' "$id" "$root"; printf 'AUDIT|%s|BLIND|0|0\n' "$id"; return 2; }
    if [ -z "$exc" ] && [ -f "$root/config/constitution_rules_sweep_exceptions.tsv" ]; then
        exc="$root/config/constitution_rules_sweep_exceptions.tsv"
    fi
    case "$id" in
        const053_gitignore)              cra_const053 "$root" "$exc" "$max" "$quiet" ;;
        const052_case)                   cra_const052 "$root" "$exc" "$max" "$quiet" ;;
        const050a_mock_from_production)  cra_const050a "$root" "$exc" "$max" "$quiet" ;;
        const035_antibluff_pairing)      cra_const035 "$root" "$exc" "$max" "$quiet" ;;
        gate_coverage)                   cra_gate_coverage "$root" "$max" "$quiet" ;;
        *) cra__config_error "unknown audit id: $id (one of: $(cra_list | tr '\n' ' '))"; return 4 ;;
    esac
}

# Executable entry point: `bash constitution_rule_audits.sh <audit-id> …`
if [ "${BASH_SOURCE[0]:-$0}" = "$0" ]; then
    set -uo pipefail
    case "${1:-}" in
        --list|-l) cra_list; exit 0 ;;
        --help|-h) cra__usage; exit 0 ;;
        '') cra__config_error "no audit id given; --list shows them"; exit 4 ;;
        *) cra_run "$@" ;;
    esac
fi
