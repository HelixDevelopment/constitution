#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_commit_docs_exists_mutation_test.sh — §1.1 paired mutation test for
# cm_commit_docs_exists.sh (§11.4.22).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Prove the gate is load-bearing (§1.1): each case mutates the CONDITION — the
# lightweight wrapper's actual properties — and requires the verdict to change.
# D43: the mutations add/remove the invariant itself (a real wrapper flag, a real
# `git add -A`, a real missing guide), never a comment that merely names it.
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1 golden-EXEMPT: no wrapper at all, every invariant accepted -> PASS.
#   T2 mutate CONDITION: a wrapper EXISTS but the guiding invariant (I4 doc-set
#      enumeration below the declared minimum) is unmet and NOT in the baseline
#      -> FAIL. This is the case a count-only ratchet would miss.
#   T3 restore the enumeration -> PASS.
#   T4 mutate CONDITION: the wrapper uses `git add -A` (I5) -> FAIL on a clean
#      baseline that accepts nothing.
#   T5 --strict demands all eight -> FAIL while anything is unmet.
#   T6 BLIND: no declaration file -> rc 2, never PASS.
#   T7 SKIP: no baseline -> rc 3, never PASS.
#   T8 the full eight with a compliant wrapper -> --strict PASS.
#
# ── Usage / Side-effects / Dependencies ─────────────────────────────────────
#   bash cm_commit_docs_exists_mutation_test.sh
#   Creates and removes one mktemp -d sandbox; the real tree is never mutated.
#   bash, grep, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.22, §11.4.201(1), cm_commit_docs_exists.sh.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case behaved as required. 1 at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_commit_docs_exists.sh"
[ -x "$gate" ] || { echo "MUTATION-TEST: gate not executable: $gate" >&2; exit 1; }

scratch="$(mktemp -d)"
cleanup() { rm -rf "${scratch:?must be non-empty}"; }
trap cleanup EXIT

fail_count=0
pass=0
check() { if [ "$1" -eq 0 ]; then pass=$((pass + 1)); echo "MUTATION-TEST: $2"; else fail_count=$((fail_count + 1)); echo "MUTATION-TEST-FAIL: $2"; fi; }
expect_rc() {
    want="$1"; label="$2"; shift 2
    timeout 120 bash "$gate" "$@" >"${scratch}/out" 2>&1
    got=$?
    if [ "$got" -eq "$want" ]; then
        check 0 "${label} (rc=${got})"
    else
        check 1 "${label} — expected rc=${want}, got rc=${got}: $(tr '\n' ' ' < "${scratch}/out" | cut -c1-260)"
    fi
}

# ---- fixture: a declaration + optional wrapper
mk_fixture() { # $1 = none | compliant | shortdocset | addall
    rm -rf "${scratch}/proj"
    mkdir -p "${scratch}/proj/config" "${scratch}/proj/scripts" "${scratch}/proj/docs/scripts"
    printf 'wrapper\tscripts/commit_docs.sh\nfull_tree_wrapper\tscripts/commit_all.sh\ndelegation_flag\t--docs-only\nmin_docset_entries\t6\nexport_cmd\tscripts/sync.sh\n' \
        > "${scratch}/proj/config/doc_sync_commit.tsv"
    case "$1" in
        none) return 0 ;;
    esac
    cat > "${scratch}/proj/scripts/commit_all.sh" <<'EOF'
#!/usr/bin/env bash
# accepts --docs-only to delegate to the lightweight path
EOF
    chmod +x "${scratch}/proj/scripts/commit_all.sh"
    cat > "${scratch}/proj/scripts/sync.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    chmod +x "${scratch}/proj/scripts/sync.sh"
    {
        printf '#!/usr/bin/env bash\nset -u\n'
        printf 'flock -n /tmp/docs.lock true\n'
        printf 'scripts/sync.sh\n'
        printf 'git add docs/Issues.md docs/Issues.html docs/Issues.pdf docs/Fixed.md docs/Fixed.html docs/Fixed.pdf\n'
        printf 'if [ -z "$(git diff --cached --name-only)" ]; then exit 3; fi\n'
        printf 'exit 0\n'
    } > "${scratch}/proj/scripts/commit_docs.sh"
    if [ "$1" = "shortdocset" ]; then
        # only TWO documents: below the declared minimum of six
        sed -i 's|^git add .*|git add docs/Issues.md docs/Issues.html|' "${scratch}/proj/scripts/commit_docs.sh"
    fi
    if [ "$1" = "addall" ]; then
        sed -i 's|^git add .*|git add -A|' "${scratch}/proj/scripts/commit_docs.sh"
    fi
    chmod +x "${scratch}/proj/scripts/commit_docs.sh"
    printf '# guide\n' > "${scratch}/proj/docs/scripts/commit_docs.md"
}

# ---- T1 golden-EXEMPT: no wrapper, everything accepted -> PASS
mk_fixture none
printf '9\nI1\nI2\nI3\nI4\nI5\nI6\nI7\nI8\n' > "${scratch}/base_all.txt"
expect_rc 0 "T1 golden-EXEMPT: no wrapper, all invariants accepted -> PASS" --root "${scratch}/proj" --baseline "${scratch}/base_all.txt"

# ---- T2 mutate CONDITION: wrapper exists, doc-set too short, NOT in baseline
mk_fixture shortdocset
printf '0\n' > "${scratch}/base_none.txt"
expect_rc 1 "T2 mutate CONDITION: a wrapper with a short doc set -> FAIL (I4 outside the accepted set)" --root "${scratch}/proj" --baseline "${scratch}/base_none.txt"

# ---- T3 restore: same violation, now ACCEPTED -> PASS (the set decides, not the count)
printf '1\nI4\n' > "${scratch}/base_i4.txt"
expect_rc 0 "T3 accept I4: the same short doc set PASSes once I4 is accepted as unmet" --root "${scratch}/proj" --baseline "${scratch}/base_i4.txt"

# ---- T4 mutate CONDITION: git add -A
mk_fixture addall
printf '0\n' > "${scratch}/base_none.txt"
expect_rc 1 "T4 mutate CONDITION: 'git add -A' in the wrapper -> FAIL" --root "${scratch}/proj" --baseline "${scratch}/base_none.txt"

# ---- T5 --strict on anything unmet
mk_fixture shortdocset
expect_rc 1 "T5 --strict: any unmet invariant -> FAIL" --root "${scratch}/proj" --baseline "${scratch}/base_i4.txt" --strict

# ---- T6 BLIND: no declaration
rm -f "${scratch}/proj/config/doc_sync_commit.tsv"
expect_rc 2 "T6 BLIND: no declaration -> rc 2, never PASS" --root "${scratch}/proj" --baseline "${scratch}/base_all.txt"

# ---- T7 SKIP: no baseline
mk_fixture compliant
expect_rc 3 "T7 SKIP: no baseline -> rc 3, never PASS" --root "${scratch}/proj" --baseline "${scratch}/nope.txt"

# ---- T8 fully compliant wrapper -> --strict PASS
mk_fixture compliant
expect_rc 0 "T8 golden-GOOD: a fully compliant wrapper -> --strict PASS" --root "${scratch}/proj" --baseline "${scratch}/base_none.txt" --strict

echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=${fail_count}"
[ "$fail_count" -eq 0 ] || exit 1
exit 0
