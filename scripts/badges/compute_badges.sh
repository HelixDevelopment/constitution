#!/usr/bin/env bash
# scripts/badges/compute_badges.sh — README quality-badge computer for the
# HelixConstitution repository itself (§11.4.259, applied to this repo).
#
# Every badge value AND colour is COMPUTED from a live source of truth in the
# working tree — nothing is typed by hand (§11.4.6). The provenance of each
# badge (alt text -> source) is declared in docs/BADGES.md, which
# CM-BADGE-MACHINE-DERIVED-SOURCE cross-checks against the README badge row.
#
# Usage:
#   compute_badges.sh [--root DIR] --print       print the badge row (one line)
#   compute_badges.sh [--root DIR] --facts       print KEY=VALUE facts the README quotes
#   compute_badges.sh [--root DIR] --check       exit 0 iff README.md's badge row equals --print
#   compute_badges.sh --selftest                 golden-good / golden-bad / negative-control run
#
# Formats-export switch (config/formats_export.conf, shipped false; operator order 2026-10-26): the Twins badge
#   judges the .html/.pdf/.docx siblings ONLY when the switch resolves to enabled (DOCS_EXPORT=1, a repository
#   enabled=1 policy, or the conf default). Switch off => Twins is GRAY "markdown only" and no sibling is probed;
#   the shared reader scripts/formats_export_lib.sh is required (absent => BLIND, exit 2).
#
# Static badges: config/static_badges.list (under --root) declares non-derived badges (e.g. a link badge) appended
#   verbatim after the derived row; see static_badges() for the strict grammar. Invalid list => exit 2, no row.
#
# Closed colour vocabulary (§11.4.259(A)): green | amber | red | gray.
#   amber is emitted with an explicit `?color=ffbf00` override because the badge
#   renderer has no named "amber"; the literal token stays in the URL path so the
#   closed-vocabulary gate can read it.
#
# Exit codes: 0 ok · 1 check mismatch / selftest failure · 2 BLIND (a source of
# truth is missing — a missing source is NEVER rendered as a green badge).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT_DEFAULT="$(cd "$HERE/../.." && pwd)"

_esc() { # shields.io static-badge escaping for a path segment
    printf '%s' "$1" | sed -e 's/-/--/g' -e 's/_/__/g' -e 's/ /_/g' -e 's#/#%2F#g'
}

_badge() { # alt label value color
    local alt="$1" label="$2" value="$3" color="$4" q=""
    [ "$color" = "amber" ] && q="?color=ffbf00"
    printf '![%s](https://img.shields.io/badge/%s-%s-%s%s)' \
        "$alt" "$(_esc "$label")" "$(_esc "$value")" "$color" "$q"
}

# compute_facts ROOT -> KEY=VALUE lines on stdout; exit 2 when a source is missing.
compute_facts() {
    local root="$1" f
    for f in Constitution.md CHANGELOG.md constitution_index.yaml progressive/catalog.json .gitmodules; do
        [ -s "$root/$f" ] || { echo "BLIND: missing source of truth: $f" >&2; return 2; }
    done
    [ -d "$root/scripts/gates" ] || { echo "BLIND: missing scripts/gates" >&2; return 2; }

    local canon_sha idx_sha idx_anchors idx_groups cat_sha cat_anchors
    canon_sha="$(sha256sum "$root/Constitution.md" | cut -d' ' -f1)"
    idx_sha="$(sed -n "s/^  source_sha256: *'\{0,1\}\([0-9a-f]\{64\}\).*/\1/p" "$root/constitution_index.yaml" | head -1)"
    idx_anchors="$(grep -c "^- id: " "$root/constitution_index.yaml")"
    idx_groups="$(grep -c "^- name: " "$root/constitution_index.yaml")"
    cat_sha="$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["source_sha256"])' "$root/progressive/catalog.json" 2>/dev/null)"
    cat_anchors="$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["anchor_count"])' "$root/progressive/catalog.json" 2>/dev/null)"
    [ -n "$idx_sha" ] && [ -n "$cat_sha" ] && [ -n "$cat_anchors" ] || { echo "BLIND: index/catalog fields unreadable" >&2; return 2; }
    # N1 (round-2 review, enumeration): python prints a JSON string verbatim, so a "\n" inside source_sha256 would print extra lines into the facts below;
    # the values are shape-checked here (a sha256 is 64 lowercase hex digits, a count is decimal digits), anything else is BLIND
    [[ "$idx_sha" =~ ^[0-9a-f]{64}$ ]] && [[ "$cat_sha" =~ ^[0-9a-f]{64}$ ]] && [[ "$cat_anchors" =~ ^[0-9]+$ ]] || { echo "BLIND: index/catalog field is not a sha256 / a decimal count" >&2; return 2; }

    # version: the first "## " heading of CHANGELOG.md
    # CON-446 N5: a markdown comment or a code fence before that heading can hide the real first heading from a renderer while this
    # line reader still takes a forged one inside it (or the reverse): refuse (BLIND) instead of guessing which line is the claim.
    if awk '/^## /{exit} /<!--/ || /^[ \t]*(```|~~~)/{bad=1} END{exit bad?0:1}' "$root/CHANGELOG.md"; then
        echo "BLIND: CHANGELOG.md holds a markdown comment or a code fence before its first '## ' heading (the version line is ambiguous)" >&2; return 2
    fi
    local head1 ver
    head1="$(grep -m1 '^## ' "$root/CHANGELOG.md" | sed 's/^## //')"
    ver="$(printf '%s' "$head1" | sed -n 's/^\(helixconstitution-v[0-9][0-9]*\(\.[0-9][0-9]*\)*\)\( .*\)\{0,1\}$/\1/p')"
    local ver_state=released
    if [ -z "$ver" ]; then ver="$(printf '%s' "$head1" | cut -d' ' -f1)"; ver_state=unreleased
    # a tagged heading that declares a PROVISIONAL pre-release (§11.4.290) is not a finished release: amber, never green
    elif printf '%s' "$head1" | grep -qi 'PROVISIONAL'; then ver_state=provisional; fi

    # gates: cm_*.sh minus mutation tests; paired = has <name>_mutation_test.sh
    #
    # PAIRING IS LOOKED FOR IN TWO LOCATIONS (fixed for CON-707, 2026-12-05). The pre-existing rule accepted only a
    # SIBLING under scripts/gates/. Measured on this tree, that reported `cm_skill_name_grammar` as UNPAIRED while a
    # real, comprehensive §1.1 mutation for it lived at tests/gates/cm_skill_name_grammar_mutation_test.sh (mutants
    # M1 capitalised name, M2 spaces, M3 underscore, M4 empty name -> BLIND, M5 no skill tree -> BLIND, M6 golden-FALSE
    # valid name -> PASS, each observed to fail). An instrument that answers "this gate has no paired mutation" while
    # one exists is a §11.4.201(6) FALSE-NULL / §11.4.201(1) false finding — the badge said "220/221 paired, amber"
    # about a tree where 221/221 genuinely are. The fix is to the INSTRUMENT, not to the truth: no second mutation test
    # was written, because duplicating a live one would be a §11.4.251 byte-identical fork and would make a real test
    # into two half-owned copies. Both locations are the project's own convention (scripts/gates: 226 mutation tests;
    # tests/gates: 1), and the count below covers the same two locations so the Mutation badge and the pairing badge
    # stay commensurable.
    local g n_gates=0 n_paired=0 n_unpaired=0 unpaired=""
    for g in "$root"/scripts/gates/cm_*.sh; do
        [ -e "$g" ] || continue
        # N1 (round-2 review): a control character (newline, tab, carriage return) in a gate file name would print extra KEY=VALUE lines into the facts
        # below (a forged GATES= line wins as the last value): refused, never counted
        case "$g" in *[[:cntrl:]]*) echo "BLIND: a gate file name holds a control character (newline, tab or carriage return): $(printf '%q' "${g##*/}")" >&2; return 2 ;; esac
        case "$g" in *_mutation_test.sh|*_selftest.sh) continue ;; esac
        # a cm_<gate>_<suffix>_test.sh whose stem extends an existing gate cm_<gate>.sh is that gate's test DRIVER (oracle,
        # reviewer-mutants, helper tests), not a gate: derived from the pairing convention, no name list (R3 N2). A
        # *_test.sh with no base gate stays a gate.
        case "$g" in *_test.sh)
            local stem="${g%_test.sh}" base drv=0
            for base in "$root"/scripts/gates/cm_*.sh; do
                case "$base" in *_test.sh|*_selftest.sh) continue ;; esac
                case "$stem" in "${base%.sh}"_*) drv=1; break ;; esac
            done
            [ "$drv" -eq 1 ] && continue ;;
        esac
        n_gates=$((n_gates + 1))
        # a gate is paired when it has a *_mutation_test.sh sibling, an OUTSIDE *_selftest.sh sibling, or a
        # *_mutation_test.sh under tests/gates/ (the project's second declared mutation-test location)
        if [ -e "${g%.sh}_mutation_test.sh" ] || [ -e "${g%.sh}_selftest.sh" ] \
           || [ -e "$root/tests/gates/$(basename "${g%.sh}")_mutation_test.sh" ]; then n_paired=$((n_paired + 1))
        else n_unpaired=$((n_unpaired + 1)); unpaired="$unpaired $(basename "$g" .sh)"; fi
    done
    local n_mut n_mut_tg=0
    n_mut="$(find "$root/scripts/gates" -maxdepth 1 -name '*_mutation_test.sh' -print0 | tr -cd '\0' | wc -c | tr -d ' ')"   # NUL-separated: a newline in a name is one file, not two
    [ -d "$root/tests/gates" ] && n_mut_tg="$(find "$root/tests/gates" -maxdepth 1 -name '*_mutation_test.sh' -print0 | tr -cd '\0' | wc -c | tr -d ' ')"
    n_mut=$((n_mut + n_mut_tg))

    # submodules: .gitmodules paths vs recorded gitlinks (mode 160000)
    local n_decl n_link
    n_decl="$(grep -c '^[[:space:]]*path = ' "$root/.gitmodules")"
    n_link="$(git -C "$root" ls-files -s 2>/dev/null | grep -c '^160000 ')"

    # formats-export switch (config/formats_export.conf, shipped `false`; operator order 2026-10-26: agents work only
    # with Markdown). The twins are produced, demanded and checked ONLY when the switch resolves to enabled; with it
    # off a twin count would be a false number either way ("7/7 current" over zero files, or "0/7 current" for a
    # sibling nobody asked for), so the Twins badge is GRAY ("markdown only", not applicable) and no twin is probed.
    # The shared reader is mandatory: a tree without it is BLIND, never a green or guessed badge.
    local fe_lib="$HERE/../formats_export_lib.sh" fe=0
    [ -r "$fe_lib" ] || { echo "BLIND: missing source of truth: scripts/formats_export_lib.sh (formats-export switch)" >&2; return 2; }
    . "$fe_lib"
    if formats_export_enabled "$root"; then fe=1; fi

    # rendered twins of the root governance documents: stale when the .md was
    # committed after its .html/.pdf/.docx sibling (never hand-regenerated here)
    local d t ext md_ct tw_ct have_tw n_tw=0 n_tw_stale=0 stale_list=""
    for d in Constitution CLAUDE AGENTS QWEN GEMINI README CHANGELOG; do
        [ "$fe" = 1 ] || break   # switch off: nothing is probed, TWIN_DOCS=0 / TWIN_DOCS_STALE=0 describe "not applicable"
        [ -e "$root/$d.md" ] || continue
        n_tw=$((n_tw + 1))
        md_ct="$(git -C "$root" log -1 --format=%ct -- "$d.md" 2>/dev/null)"
        t=0; have_tw=0
        for ext in html pdf docx; do
            [ -e "$root/$d.$ext" ] || continue
            have_tw=1
            tw_ct="$(git -C "$root" log -1 --format=%ct -- "$d.$ext" 2>/dev/null)"
            if [ -n "$md_ct" ] && [ -n "$tw_ct" ] && [ "$md_ct" -gt "$tw_ct" ]; then t=1; fi
        done
        # switch ON: a document with NO twin at all is not current (never generated / removed) -- an absent sibling
        # must not read as "current" (a missing source is never rendered green; switch OFF never reaches this loop)
        [ "$have_tw" = 1 ] || t=1
        if [ "$t" = 1 ]; then n_tw_stale=$((n_tw_stale + 1)); stale_list="$stale_list $d"; fi
    done

    # twins are "tracked" when the canon header (first 20 lines) openly declares them stale/pending
    local tw_tracked=no
    sed -n 1,20p "$root/Constitution.md" | grep -qiE 'twins.{0,80}(stale|pending)|(stale|pending).{0,80}twins' && tw_tracked=yes

    printf 'VERSION=%s\nVERSION_STATE=%s\n' "$ver" "$ver_state"
    printf 'CANON_SHA=%s\nINDEX_SHA=%s\nCATALOG_SHA=%s\n' "$canon_sha" "$idx_sha" "$cat_sha"
    printf 'INDEX_ANCHORS=%s\nINDEX_GROUPS=%s\nCATALOG_ANCHORS=%s\n' "$idx_anchors" "$idx_groups" "$cat_anchors"
    printf 'GATES=%s\nGATES_PAIRED=%s\nGATES_UNPAIRED=%s\nGATES_UNPAIRED_NAMES=%s\nMUTATION_TESTS=%s\n' \
        "$n_gates" "$n_paired" "$n_unpaired" "${unpaired# }" "$n_mut"
    printf 'SUBMODULES_DECLARED=%s\nSUBMODULES_LINKED=%s\n' "$n_decl" "$n_link"
    printf 'FORMATS_EXPORT=%s\n' "$fe"
    printf 'TWIN_DOCS=%s\nTWIN_DOCS_STALE=%s\nTWIN_DOCS_STALE_NAMES=%s\nTWIN_STALE_TRACKED=%s\n' "$n_tw" "$n_tw_stale" "${stale_list# }" "$tw_tracked"
}

# static_badges ROOT -> verbatim static (non-derived) badges, one per line, on stdout.
# Declared in ROOT/config/static_badges.list (DATA, one Markdown badge per line, `#` comments, blank lines ignored).
# A static badge carries NO computed value or colour (e.g. a "Ask DeepWiki" link badge): it is appended verbatim AFTER the
# derived badges and never takes part in the Readiness gauge. The derived-colour guarantee (§11.4.259) is untouched
# because a static line may not reuse a derived badge's alt text. Strict grammar (https only; no spaces, quotes, angle
# brackets, backticks, parentheses or brackets inside URLs/alts) so badge text can never inject markup or a second link.
# Missing file => no static badges (rc 0). Unreadable / not a regular file / invalid line / duplicate alt => rc 2, nothing printed.
STATIC_URL='https://[A-Za-z0-9._~:/?#@&+,;=%-]+'
STATIC_ALT='[A-Za-z0-9][A-Za-z0-9 ._-]*'
static_badges() {
    local root="$1" f="$root/config/static_badges.list" line n=0 alt seen="|Version|Anchors|Groups|Gates|Mutation|Progressive|Submodules|Twins|Readiness|" out=""
    [ -e "$f" ] || return 0
    if [ ! -f "$f" ] || [ ! -r "$f" ]; then echo "BLIND: static badge list is not a readable regular file: $f" >&2; return 2; fi
    while IFS= read -r line || [ -n "$line" ]; do
        n=$((n + 1))
        line="${line%$'\r'}"
        line="${line#"${line%%[![:space:]]*}"}"; line="${line%"${line##*[![:space:]]}"}"
        case "$line" in ''|'#'*) continue ;; esac
        if [[ "$line" =~ ^\!\[($STATIC_ALT)\]\($STATIC_URL\)$ ]] || [[ "$line" =~ ^\[\!\[($STATIC_ALT)\]\($STATIC_URL\)\]\($STATIC_URL\)$ ]]; then
            alt="${BASH_REMATCH[1]}"
        else
            echo "BLIND: invalid static badge at $f:$n (grammar: ![alt](https://url) or [![alt](https://img)](https://link))" >&2; return 2
        fi
        case "$seen" in *"|$alt|"*) echo "BLIND: static badge alt '$alt' at $f:$n duplicates a derived or earlier badge alt" >&2; return 2 ;; esac
        seen="$seen$alt|"
        out="${out:+$out }$line"
    done <"$f"
    [ -n "$out" ] && printf '%s\n' "$out"
    return 0
}

# row_from_facts <facts-file> [static-badges-text] -> the badge row line on stdout
row_from_facts() {
    local facts="$1" static_text="${2:-}"
    # The facts file is DATA (values come from the candidate tree: the first CHANGELOG heading, gate file names, ...). It is read
    # key by key and every value is assigned literally with printf -v; nothing is ever evaluated (CON-446 review F1: an `eval` of
    # these lines let a heading containing a quote run code and turn a drifted README into a PASS). Only the known keys are taken
    # and the keys used in arithmetic must be plain decimal numbers, otherwise the row is BLIND (rc 2): bash evaluates the text of
    # a variable inside $(( )), so a non-numeric value there would be code.
    local _fl _fk _fv _numkeys=" INDEX_ANCHORS INDEX_GROUPS CATALOG_ANCHORS GATES GATES_PAIRED GATES_UNPAIRED MUTATION_TESTS SUBMODULES_DECLARED SUBMODULES_LINKED FORMATS_EXPORT TWIN_DOCS TWIN_DOCS_STALE "
    local _strkeys=" VERSION VERSION_STATE CANON_SHA INDEX_SHA CATALOG_SHA GATES_UNPAIRED_NAMES TWIN_DOCS_STALE_NAMES TWIN_STALE_TRACKED "
    local _seen=" "
    while IFS= read -r _fl || [ -n "$_fl" ]; do
        [[ "$_fl" =~ ^([A-Z_]+)=(.*)$ ]] || continue
        _fk=${BASH_REMATCH[1]}; _fv=${BASH_REMATCH[2]}
        case "$_numkeys" in *" $_fk "*)
            [[ "$_fv" =~ ^[0-9]+$ ]] || { echo "BLIND: the facts key $_fk is not a decimal number" >&2; return 2; } ;;
        *) case "$_strkeys" in *" $_fk "*) : ;; *) continue ;; esac ;;
        esac
        case "$_seen" in *" $_fk "*) echo "BLIND: duplicate facts key $_fk (the facts file prints each key once; a second line is forged input)" >&2; return 2 ;; esac
        _seen="$_seen$_fk "
        printf -v "$_fk" '%s' "$_fv"
    done < "$facts"
    local c_ver=green c_anc=green c_grp=green c_gat=green c_mut=green c_prog=green c_sub=green c_twin=green

    [ "$VERSION_STATE" = released ] || c_ver=amber
    [ "$CANON_SHA" = "$INDEX_SHA" ] || c_anc=red
    [ "$INDEX_GROUPS" -gt 0 ] || c_grp=red
    if [ "$GATES_UNPAIRED" -eq 0 ]; then c_gat=green
    elif [ $((GATES_UNPAIRED * 10)) -le "$GATES" ]; then c_gat=amber; else c_gat=red; fi
    [ "$MUTATION_TESTS" -ge "$GATES_PAIRED" ] || c_mut=red
    [ "$CANON_SHA" = "$CATALOG_SHA" ] || c_prog=red
    [ "$SUBMODULES_DECLARED" = "$SUBMODULES_LINKED" ] || c_sub=red
    # stale twins are AMBER only while the canon header tracks them as pending regeneration; untracked staleness is RED
    # formats-export switch OFF => GRAY "markdown only" (a class that does not apply; gray never moves the Readiness gauge).
    # A facts file with no FORMATS_EXPORT key keeps the pre-switch behaviour (twins are judged) -- never a silent gray.
    local twin_val
    if [ "${FORMATS_EXPORT:-1}" = 0 ]; then c_twin=gray; twin_val="markdown only"
    else
        twin_val="$((TWIN_DOCS - TWIN_DOCS_STALE))/${TWIN_DOCS} current"
        if [ "$TWIN_DOCS_STALE" -eq 0 ]; then c_twin=green
        elif [ "$TWIN_STALE_TRACKED" = yes ]; then c_twin=amber; else c_twin=red; fi
    fi

    local gauge=green c
    for c in $c_ver $c_anc $c_grp $c_gat $c_mut $c_prog $c_sub $c_twin; do
        if [ "$c" = red ]; then gauge=red; break; fi
        [ "$c" = amber ] && gauge=amber
    done
    local gword
    case "$gauge" in green) gword=ready ;; amber) gword=attention ;; *) gword=blocked ;; esac

    local row="" b
    for b in \
        "$(_badge Version version "${VERSION#helixconstitution-}" "$c_ver")" \
        "$(_badge Anchors anchors "$INDEX_ANCHORS" "$c_anc")" \
        "$(_badge Groups groups "$INDEX_GROUPS" "$c_grp")" \
        "$(_badge Gates gates "${GATES_PAIRED}/${GATES} paired" "$c_gat")" \
        "$(_badge Mutation mutation_tests "$MUTATION_TESTS" "$c_mut")" \
        "$(_badge Progressive progressive "$CATALOG_ANCHORS rules" "$c_prog")" \
        "$(_badge Submodules submodules "${SUBMODULES_LINKED}/${SUBMODULES_DECLARED} linked" "$c_sub")" \
        "$(_badge Twins twins "$twin_val" "$c_twin")" \
        "$(_badge Readiness readiness "$gword" "$gauge")"; do
        row="${row:+$row }$b"
    done
    [ -n "$static_text" ] && row="$row $static_text"
    printf '%s\n' "$row"
}

_selftest() {
    local tmp rc=0 out
    tmp="$(mktemp -d "${TMPDIR:-/tmp}/badges_selftest.XXXXXX")" || return 2

    _mk() { # dir: build a minimal consistent fixture tree
        local d="$1" sha
        mkdir -p "$d/scripts/gates" "$d/progressive"
        printf '# C\n' >"$d/Constitution.md"
        sha="$(sha256sum "$d/Constitution.md" | cut -d' ' -f1)"
        printf '## helixconstitution-v1 — 2026-01-01 — fixture\n' >"$d/CHANGELOG.md"
        printf "generated_from:\n  source_sha256: '%s'\ngroups:\n- name: g1\nanchors:\n- id: '1.1'\n" "$sha" >"$d/constitution_index.yaml"
        printf '{"source_sha256": "%s", "anchor_count": 1}\n' "$sha" >"$d/progressive/catalog.json"
        printf '[submodule "x"]\n\tpath = x\n' >"$d/.gitmodules"
        : >"$d/scripts/gates/cm_a.sh"; : >"$d/scripts/gates/cm_a_mutation_test.sh"
        local x; for x in Constitution CHANGELOG; do : >"$d/$x.html"; : >"$d/$x.pdf"; : >"$d/$x.docx"; done   # switch-ON golden-good needs its twins present
        git -C "$d" init -q 2>/dev/null
        git -C "$d" update-index --add --cacheinfo 160000,1111111111111111111111111111111111111111,x 2>/dev/null
    }

    # the pre-existing cases below judge the twins, so they run with the formats-export switch ON (DOCS_EXPORT=1);
    # the switch-OFF behaviour (GRAY, nothing probed) is asserted separately further down.
    # golden-good: a consistent fixture must render ONLY green badges
    _mk "$tmp/good"
    DOCS_EXPORT=1 compute_facts "$tmp/good" >"$tmp/good.facts" 2>/dev/null || { echo "selftest FAIL golden-good: facts rc!=0"; rm -rf "${tmp:?must be non-empty}"; return 1; }
    out="$(row_from_facts "$tmp/good.facts")"
    case "$out" in *-red*|*-amber*) echo "selftest FAIL golden-good: non-green badge in $out"; rc=1 ;; esac
    case "$out" in *"Anchors"*"-green"*) : ;; *) echo "selftest FAIL golden-good: Anchors badge not green"; rc=1 ;; esac

    # pairing location #2 (CON-707): a gate whose §1.1 mutation lives under tests/gates/ MUST count as PAIRED.
    # Regression guard for the FALSE-NULL that made this computer report "220/221 paired, amber" about a tree where
    # 221/221 genuinely were paired (see compute_facts' two-location comment). Paired mutation for the FIX itself:
    # delete the `tests/gates` clause from compute_facts and this case fails.
    _mk "$tmp/pair2"
    : >"$tmp/pair2/scripts/gates/cm_only_in_tests.sh"
    mkdir -p "$tmp/pair2/tests/gates"
    : >"$tmp/pair2/tests/gates/cm_only_in_tests_mutation_test.sh"
    DOCS_EXPORT=1 compute_facts "$tmp/pair2" >"$tmp/pair2.facts" 2>/dev/null || { echo "selftest FAIL pair2: facts rc!=0"; rc=1; }
    grep -qx 'GATES_UNPAIRED=0' "$tmp/pair2.facts" \
        || { echo "selftest FAIL pair2: tests/gates mutation not counted as pairing (FALSE-NULL): $(grep '^GATES_UNPAIRED' "$tmp/pair2.facts") (names: $(grep '^GATES_UNPAIRED_NAMES' "$tmp/pair2.facts"))"; rc=1; }
    # …and the control: the SAME gate with its mutation REMOVED must be UNPAIRED, so the case above cannot pass by
    # counting some other file (a golden-bad paired with the golden-good, §11.4.201(7)(a)).
    _mk "$tmp/pair2bad"
    : >"$tmp/pair2bad/scripts/gates/cm_only_in_tests.sh"
    DOCS_EXPORT=1 compute_facts "$tmp/pair2bad" >"$tmp/pair2bad.facts" 2>/dev/null || { echo "selftest FAIL pair2bad: facts rc!=0"; rc=1; }
    grep -qx 'GATES_UNPAIRED=1' "$tmp/pair2bad.facts" \
        || { echo "selftest FAIL pair2bad: an unpaired gate did not report UNPAIRED=1"; rc=1; }

    # pairing exclusion #3 (R3 N2): a cm_<gate>_<suffix>_test.sh whose stem extends an EXISTING gate cm_<gate>.sh is a
    # TEST DRIVER of that gate (oracle / reviewer-mutants drivers), not a gate. Counting it published a false amber
    # 357/359 on main (§11.4.201(1)). Control: a *_test.sh with NO base gate is still a gate (unpaired here).
    _mk "$tmp/drv"
    : >"$tmp/drv/scripts/gates/cm_real.sh"
    : >"$tmp/drv/scripts/gates/cm_real_mutation_test.sh"
    : >"$tmp/drv/scripts/gates/cm_real_oracle_test.sh"
    : >"$tmp/drv/scripts/gates/cm_real_reviewer_mutants_test.sh"
    DOCS_EXPORT=1 compute_facts "$tmp/drv" >"$tmp/drv.facts" 2>/dev/null || { echo "selftest FAIL drv: facts rc!=0"; rc=1; }
    grep -qx 'GATES_UNPAIRED=0' "$tmp/drv.facts" && grep -qx 'GATES=2' "$tmp/drv.facts"         || { echo "selftest FAIL drv: test drivers counted as gates: $(grep '^GATES_' "$tmp/drv.facts" | tr '\n' ' ')"; rc=1; }
    _mk "$tmp/drvctl"
    : >"$tmp/drvctl/scripts/gates/cm_orphan_thing_test.sh"
    DOCS_EXPORT=1 compute_facts "$tmp/drvctl" >"$tmp/drvctl.facts" 2>/dev/null || { echo "selftest FAIL drvctl: facts rc!=0"; rc=1; }
    grep -qx 'GATES_UNPAIRED=1' "$tmp/drvctl.facts" \
        || { echo "selftest FAIL drvctl: a *_test.sh with no base gate was dropped (FALSE-NULL)"; rc=1; }

    # golden-bad: a drifted index digest MUST turn Anchors AND Readiness red
    _mk "$tmp/bad"
    sed -i "s/source_sha256: '[0-9a-f]*'/source_sha256: '$(printf 'f%.0s' $(seq 64))'/" "$tmp/bad/constitution_index.yaml"
    DOCS_EXPORT=1 compute_facts "$tmp/bad" >"$tmp/bad.facts" 2>/dev/null || { echo "selftest FAIL golden-bad: facts rc!=0"; rm -rf "$tmp"; return 1; }
    out="$(row_from_facts "$tmp/bad.facts")"
    case "$out" in *"[Anchors]"*"-red)"*) : ;; *) echo "selftest FAIL golden-bad: drifted index not red: $out"; rc=1 ;; esac
    case "$out" in *"[Readiness]"*"-red)"*) : ;; *) echo "selftest FAIL golden-bad: readiness gauge not red"; rc=1 ;; esac

    # CON-446 review F1 (data is never code): a facts value that is shell text must stay data. A marker file would appear if it ran.
    # Paired mutation: put the old `eval` of the facts lines back and this case fails.
    cp "$tmp/good.facts" "$tmp/inj.facts"
    sed -i "s|^VERSION=.*|VERSION=X';touch $tmp/INJECTED;'|" "$tmp/inj.facts"
    row_from_facts "$tmp/inj.facts" >/dev/null 2>&1
    [ ! -e "$tmp/INJECTED" ] || { echo "selftest FAIL injection: a facts value was executed as code"; rc=1; }
    cp "$tmp/good.facts" "$tmp/inj2.facts"
    sed -i "s|^GATES=.*|GATES=a[\$(touch $tmp/INJECTED2)]|" "$tmp/inj2.facts"
    row_from_facts "$tmp/inj2.facts" >/dev/null 2>&1; irc=$?
    [ ! -e "$tmp/INJECTED2" ] || { echo "selftest FAIL injection: a numeric facts value was evaluated in arithmetic"; rc=1; }
    [ "$irc" -eq 2 ] || { echo "selftest FAIL injection: a non-numeric numeric key is not BLIND (rc $irc)"; rc=1; }

    # provisional: a top CHANGELOG heading that declares a PROVISIONAL pre-release (§11.4.290) MUST render the Version
    # badge amber and the Readiness gauge not green (§11.4.230(E.3), §11.4.259); a pre-release is never "ready".
    _mk "$tmp/prov"
    printf '## helixconstitution-v1 — 2026-01-01 — PROVISIONAL pre-release fixture\n' >"$tmp/prov/CHANGELOG.md"
    DOCS_EXPORT=1 compute_facts "$tmp/prov" >"$tmp/prov.facts" 2>/dev/null || { echo "selftest FAIL provisional: facts rc!=0"; rc=1; }
    grep -qx 'VERSION_STATE=provisional' "$tmp/prov.facts" || { echo "selftest FAIL provisional: VERSION_STATE is not provisional"; rc=1; }
    out="$(row_from_facts "$tmp/prov.facts")"
    case "$out" in *"[Version]("*"-v1-amber?color=ffbf00)"*) : ;; *) echo "selftest FAIL provisional: Version badge not amber: $out"; rc=1 ;; esac
    case "$out" in *"[Readiness]("*"-green)"*) echo "selftest FAIL provisional: Readiness gauge green on a PROVISIONAL release: $out"; rc=1 ;; esac
    # the match is case-insensitive (fail-safe direction, review m-2): a lowercase "provisional" heading is amber too
    _mk "$tmp/provlc"
    printf '## helixconstitution-v1 — 2026-01-01 — provisional pre-release fixture\n' >"$tmp/provlc/CHANGELOG.md"
    DOCS_EXPORT=1 compute_facts "$tmp/provlc" >"$tmp/provlc.facts" 2>/dev/null || { echo "selftest FAIL provisional-lc: facts rc!=0"; rc=1; }
    grep -qx 'VERSION_STATE=provisional' "$tmp/provlc.facts" || { echo "selftest FAIL provisional-lc: VERSION_STATE is not provisional"; rc=1; }

    # negative-control: a tree with the index removed MUST be BLIND (rc 2), never a green row
    _mk "$tmp/neg"; rm -f "$tmp/neg/constitution_index.yaml"
    DOCS_EXPORT=1 compute_facts "$tmp/neg" >"$tmp/neg.facts" 2>/dev/null
    if [ $? -ne 2 ]; then echo "selftest FAIL negative-control: missing index did not return BLIND(2)"; rc=1; fi

    # formats-export switch OFF: Twins must be GRAY "markdown only" (never a green "x/y current" over files nobody asked
    # for), the Readiness gauge must stay green on the otherwise-consistent fixture, and a drifted index must still go red.
    DOCS_EXPORT=0 compute_facts "$tmp/good" >"$tmp/off.facts" 2>/dev/null || { echo "selftest FAIL switch-off: facts rc!=0"; rc=1; }
    out="$(row_from_facts "$tmp/off.facts")"
    case "$out" in *"[Twins]("*"-markdown_only-gray)"*) : ;; *) echo "selftest FAIL switch-off: Twins badge not gray markdown_only: $out"; rc=1 ;; esac
    case "$out" in *"[Readiness]("*"-ready-green)"*) : ;; *) echo "selftest FAIL switch-off: gray Twins moved the Readiness gauge: $out"; rc=1 ;; esac
    DOCS_EXPORT=0 compute_facts "$tmp/bad" >"$tmp/off_bad.facts" 2>/dev/null
    out="$(row_from_facts "$tmp/off_bad.facts")"
    case "$out" in *"[Readiness]("*"-red)"*) : ;; *) echo "selftest FAIL switch-off: gray Twins masked a red badge in the gauge: $out"; rc=1 ;; esac
    # BLIND when the shared switch reader is absent: a copy of this script with no sibling formats_export_lib.sh
    mkdir -p "$tmp/nolib/scripts/badges"; cp "${BASH_SOURCE[0]:-$0}" "$tmp/nolib/scripts/badges/compute_badges.sh"
    bash "$tmp/nolib/scripts/badges/compute_badges.sh" --root "$tmp/good" --facts >/dev/null 2>&1
    if [ $? -ne 2 ]; then echo "selftest FAIL negative-control: missing formats_export_lib.sh did not return BLIND(2)"; rc=1; fi

    # amber carries the explicit colour override and a closed-vocabulary token
    out="$(_badge T t v amber)"
    case "$out" in *"-amber?color=ffbf00)") : ;; *) echo "selftest FAIL: amber badge form wrong: $out"; rc=1 ;; esac

    rm -rf "$tmp"
    [ "$rc" -eq 0 ] && echo "SELFTEST PASS: golden-good all green, golden-bad red, negative-control BLIND, amber form ok, PROVISIONAL heading (any case) amber + gauge not green, switch-off Twins gray + gauge unmoved + lib-absent BLIND"
    return "$rc"
}

main() {
    local root="$ROOT_DEFAULT" mode=""
    while [ $# -gt 0 ]; do
        case "$1" in
            --root) root="$2"; shift 2 ;;
            --print|--facts|--check|--selftest) mode="$1"; shift ;;
            -h|--help) sed -n '2,25p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; return 0 ;;
            *) echo "unknown arg: $1" >&2; return 2 ;;
        esac
    done
    [ -n "$mode" ] || { echo "usage: compute_badges.sh [--root DIR] --print|--facts|--check|--selftest" >&2; return 2; }
    [ "$mode" = "--selftest" ] && { _selftest; return $?; }

    local tmp rc stat=""
    if [ "$mode" != "--facts" ]; then stat="$(static_badges "$root")" || return 2; fi
    tmp="$(mktemp "${TMPDIR:-/tmp}/badges_facts.XXXXXX")" || return 2
    compute_facts "$root" >"$tmp"; rc=$?
    if [ "$rc" -ne 0 ]; then rm -f "$tmp"; return "$rc"; fi
    case "$mode" in
        --facts) cat "$tmp" ;;
        --print) row_from_facts "$tmp" "$stat"; rc=$? ;;
        --check)
            local want have
            want="$(row_from_facts "$tmp" "$stat")" || { rm -f "$tmp"; return 2; }
            # CON-446 N5: the compared row is read by a line reader, so the README structure must leave no doubt which line a renderer shows:
            # the first non-empty line is the H1 (nothing, comment or fence included, precedes it), and each derived badge alt sits on exactly one line.
            local first alt cnt
            first="$(awk 'NF{print;exit}' "$root/README.md")"
            case "$first" in "# "*) : ;; *) echo "BLIND: README.md: the first non-empty line is not the '# ' heading (a comment, a fence or other text precedes it)" >&2; rm -f "$tmp"; return 2 ;; esac
            while IFS= read -r alt; do
                [ -n "$alt" ] || continue
                cnt="$(grep -c -F -- "![$alt](" "$root/README.md")"
                [ "$cnt" -le 1 ] || { echo "BLIND: README.md: the badge '![$alt](' appears on $cnt lines, it must appear on at most one (a missing badge is an ordinary mismatch)" >&2; rm -f "$tmp"; return 2; }
            done < <(printf '%s' "$want" | grep -o '!\[[^]]*\](' | sed 's/^!\[//; s/\](.*$//')
            have="$(awk 'f&&NF{print;exit} /^# /{f=1}' "$root/README.md")"
            if [ "$want" = "$have" ]; then echo "BADGES: README badge row matches the computed row"; rc=0
            else echo "BADGES: MISMATCH" >&2; echo " computed: $want" >&2; echo " readme:   $have" >&2; rc=1; fi ;;
    esac
    rm -f "$tmp"
    return "$rc"
}

main "$@"
