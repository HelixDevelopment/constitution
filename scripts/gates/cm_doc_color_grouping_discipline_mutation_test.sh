#!/usr/bin/env bash
# cm_doc_color_grouping_discipline_mutation_test.sh — §1.1 paired mutation test
# for cm_doc_color_grouping_discipline.sh (§11.4.23).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Prove the gate is load-bearing (§1.1). The load-bearing mutation §11.4.23
# names is "strips a Status class literal from CSS -> gate FAILs"; the rest of the
# cases mutate the other conditions the gate asserts. D43: every mutation removes
# or adds the ARTEFACT property itself, never a comment about it.
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1 golden-GOOD: every invariant holds -> --strict PASS.
#   T2 mutate CONDITION: a class literal is stripped from the class source ->
#      FAIL (§11.4.23's own named mutation).
#   T3 restore -> PASS.
#   T4 mutate CONDITION: print fidelity removed -> FAIL.
#   T5 mutate CONDITION: the sync wrapper stops invoking the post-processor -> FAIL.
#   T6 mutate CONDITION: the rendered export carries NO class attribute (the words
#      appear only as ordinary cell text) -> FAIL. This is the FALSE-PASS the
#      anchor's "stub post-processor" clause anticipates.
#   T7 mutate CONDITION: the engine binary is missing for an engine-module
#      post-processor -> FAIL.
#   T8 BLIND: no declaration -> rc 2, never PASS.
#   T9 SKIP: no baseline -> rc 3, never PASS.
#
# ── Usage / Side-effects / Dependencies ─────────────────────────────────────
#   bash cm_doc_color_grouping_discipline_mutation_test.sh
#   Creates and removes one mktemp -d sandbox; the real tree is never mutated.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.23, cm_doc_color_grouping_discipline.sh.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case behaved as required. 1 at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_doc_color_grouping_discipline.sh"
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

mk_fixture() {
    rm -rf "${scratch}/proj"
    mkdir -p "${scratch}/proj/config" "${scratch}/proj/css" "${scratch}/proj/bin" "${scratch}/proj/out"
    cat > "${scratch}/proj/css/colors.css" <<'EOF'
.bug { background: #fee; }
.task { background: #eef; }
.feature { background: #ffc; }
.queued { background: #fff; }
.fixed { background: #efe; }
.in-progress { background: #efe; }
.reopened { background: #fee; }
.blocker { background: #f00; }
@media print { * { print-color-adjust: exact; } }
EOF
    printf '#!/usr/bin/env bash\nexit 0\n' > "${scratch}/proj/bin/post.sh"
    chmod +x "${scratch}/proj/bin/post.sh"
    printf '#!/usr/bin/env bash\nbin/post.sh\n' > "${scratch}/proj/bin/sync.sh"
    chmod +x "${scratch}/proj/bin/sync.sh"
    cat > "${scratch}/proj/out/Issues.html" <<'EOF'
<h2>Items by status</h2>
<table><tr><td class="type-bug status-fixed">x</td></tr></table>
EOF
    printf 'class_source\tcss/colors.css\npostprocessor\tbin/post.sh\npostprocessor_kind\texecutable\nsync_wrapper\tbin/sync.sh\nrendered_html\tout/Issues.html\nclasses\tbug,task,feature,queued,fixed,in-progress,reopened,blocker\ngrouping_heading\tItems by status\n' \
        > "${scratch}/proj/config/doc_color_groups.tsv"
    printf '0\n' > "${scratch}/base0.txt"
}

# ---- T1 golden-GOOD
mk_fixture
expect_rc 0 "T1 golden-GOOD: every colour/grouping invariant holds -> --strict PASS" --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T2 strip a Status class literal (the anchor's own named mutation)
mk_fixture
sed -i '/^\.reopened/d' "${scratch}/proj/css/colors.css"
expect_rc 1 "T2 mutate CONDITION: a Status class literal stripped from the class source -> FAIL" --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T3 restore
mk_fixture
expect_rc 0 "T3 restore the class literal -> PASS again" --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T4 print fidelity removed
mk_fixture
sed -i '/print-color-adjust/d' "${scratch}/proj/css/colors.css"
expect_rc 1 "T4 mutate CONDITION: print-color-adjust removed -> FAIL (PDF would strip the backgrounds)" --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T5 the wrapper stops invoking the post-processor
mk_fixture
printf '#!/usr/bin/env bash\ntrue\n' > "${scratch}/proj/bin/sync.sh"
expect_rc 1 "T5 mutate CONDITION: the sync wrapper no longer invokes the post-processor -> FAIL" --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T6 the rendered export has the words but NO class attribute
mk_fixture
cat > "${scratch}/proj/out/Issues.html" <<'EOF'
<h2>Items by status</h2>
<table><tr><td>bug fixed reopened blocker</td></tr></table>
EOF
expect_rc 1 "T6 false-PASS guard: classes present only as cell TEXT do not prove colouring -> FAIL" --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T7 engine-module without its binary
mk_fixture
printf '#!/bin/bash\n' > /dev/null
printf 'class_source\tcss/colors.css\npostprocessor\tcss/colors.css\npostprocessor_kind\tengine-module\nengine_binary\tbin/engine\nsync_wrapper\tbin/sync.sh\nrendered_html\tout/Issues.html\nclasses\tbug,task,feature,queued,fixed,in-progress,reopened,blocker\ngrouping_heading\tItems by status\n' \
    > "${scratch}/proj/config/doc_color_groups.tsv"
expect_rc 1 "T7 mutate CONDITION: engine-module post-processor with no engine binary -> FAIL" --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T8 BLIND: no declaration
mk_fixture
rm -f "${scratch}/proj/config/doc_color_groups.tsv"
expect_rc 2 "T8 BLIND: no declaration -> rc 2, never PASS" --root "${scratch}/proj" --baseline "${scratch}/base0.txt"

# ---- T9 SKIP: no baseline
mk_fixture
expect_rc 3 "T9 SKIP: no baseline -> rc 3, never PASS" --root "${scratch}/proj" --baseline "${scratch}/nope.txt"

echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=${fail_count}"
[ "$fail_count" -eq 0 ] || exit 1
exit 0
