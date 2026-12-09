#!/usr/bin/env bash
# tests/release/test_release_tag_digest_seam.sh — the reviewed-digest seam step of scripts/release_tag.sh
# (§11.4.305 gate paragraph, §11.4.240; round-3 review of the §11.4.305 third structural round, finding R3-6).
#
# Hermetic: every case builds its own git repository under one mktemp -d root (removed on exit, ${VAR:?} guarded),
# copies scripts/release_tag.sh and scripts/release_prefix.sh into it, and puts a STUB seam (an honest no-op or an
# honest refusal, never the real seam) at scripts/release/lib/require_independent_digests.sh. The real seam is tested
# by scripts/gates/covenant_reviewed_digests_mutation_test.sh; this test proves only the step's decision:
#   T1 canonical repository, seam passes          -> tag created, "ok"
#   T2 canonical repository, seam missing         -> exit 1, no tag
#   T3 canonical repository, seam refuses (exit 1)-> exit 1, no tag
#   T4 consumer root, no pack, no engine          -> "not applicable", tag created (the script lives elsewhere)
#   T5 consumer root WITH a digest pack, no seam  -> exit 1, no tag
#   M1 mutant: the canonical-repository condition always false (reviewer mutant RN11's shape) -> T2 must change
#   M2 mutant: the seam's refusal ignored (reviewer mutant RN10's shape)                     -> T3 must change
# Usage: bash tests/release/test_release_tag_digest_seam.sh      Exit: 0 all pass, 1 any failure.
set -u
REPO="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC="${RELEASE_TAG_SCRIPT:-$REPO/scripts/release_tag.sh}"
W="$(mktemp -d "${TMPDIR:-/tmp}/rtds.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT
pass=0 fail=0
ok() { pass=$((pass + 1)); echo "PASS $1"; }
bad() { fail=$((fail + 1)); echo "FAIL $1"; }
export HELIX_RELEASE_PREFIX=fixture GIT_CONFIG_NOSYSTEM=1

mkrepo() { # dir  seam(pass|refuse|none)  [script_src]
    local d="$1" seam="$2" src="${3:-$SRC}"
    mkdir -p "$d/scripts/release/lib"
    cp "$src" "$d/scripts/release_tag.sh"; cp "$REPO/scripts/release_prefix.sh" "$d/scripts/"
    case "$seam" in
        pass)   printf '#!/usr/bin/env bash\necho "stub seam: pass"\nexit 0\n' >"$d/scripts/release/lib/require_independent_digests.sh" ;;
        refuse) printf '#!/usr/bin/env bash\necho "stub seam: refuse"\nexit 1\n' >"$d/scripts/release/lib/require_independent_digests.sh" ;;
        none)   : ;;
    esac
    chmod +x "$d"/scripts/*.sh "$d"/scripts/release/lib/*.sh 2>/dev/null
    ( cd "$d" && git init -q -b main . && git config user.email t@t && git config user.name t && git add -A && git commit -qm init )
}
hastag() { ( cd "$1" && git rev-parse -q --verify "refs/tags/fixture-1.0.0" >/dev/null ); }
run_in() { # dir script -> OUT RC (run from dir)
    OUT="$(cd "$1" && bash "$2" 1.0.0 2>&1)"; RC=$?
}
cases() { # script-source -> sets T1..T5 verdicts in V_* (0 = expected behaviour seen)
    local src="$1" d
    d="$W/t1.$2"; mkrepo "$d" pass "$src"; run_in "$d" "$d/scripts/release_tag.sh"
    V_T1=1; [ "$RC" -eq 0 ] && hastag "$d" && grep -q "independent-review digests: ok" <<<"$OUT" && V_T1=0
    d="$W/t2.$2"; mkrepo "$d" none "$src"; run_in "$d" "$d/scripts/release_tag.sh"
    V_T2=1; [ "$RC" -eq 1 ] && ! hastag "$d" && grep -q "require_independent_digests.sh missing" <<<"$OUT" && V_T2=0
    d="$W/t3.$2"; mkrepo "$d" refuse "$src"; run_in "$d" "$d/scripts/release_tag.sh"
    V_T3=1; [ "$RC" -eq 1 ] && ! hastag "$d" && grep -q "the seam refused" <<<"$OUT" && V_T3=0
    # T4: the script lives in a separate "constitution" directory; the project root has no pack and no engine
    local c="$W/canon4.$2"; mkdir -p "$c/scripts"; cp "$src" "$c/scripts/release_tag.sh"; cp "$REPO/scripts/release_prefix.sh" "$c/scripts/"
    d="$W/t4.$2"; mkrepo "$d" none "$src"; run_in "$d" "$c/scripts/release_tag.sh"
    V_T4=1; [ "$RC" -eq 0 ] && hastag "$d" && grep -q "independent-review digests: not applicable" <<<"$OUT" && V_T4=0
    # T5: same consumer layout, but the project root carries a digest pack and no seam
    d="$W/t5.$2"; mkrepo "$d" none "$src"; mkdir -p "$d/scripts/gates"; printf '# pack\n' >"$d/scripts/gates/covenant_reviewed_digests.tsv"
    ( cd "$d" && git add -A && git commit -qm pack )
    run_in "$d" "$c/scripts/release_tag.sh"
    V_T5=1; [ "$RC" -eq 1 ] && ! hastag "$d" && V_T5=0
}

[ -f "$SRC" ] || { echo "FAIL the script under test is missing: $SRC"; exit 1; }
cases "$SRC" base
[ "$V_T1" -eq 0 ] && ok "T1 canonical repository, seam passes: tag created, 'ok' printed" || bad "T1 canonical repository, seam passes"
[ "$V_T2" -eq 0 ] && ok "T2 canonical repository, seam missing: refused, no tag" || bad "T2 canonical repository, seam missing"
[ "$V_T3" -eq 0 ] && ok "T3 canonical repository, seam refuses: refused, no tag" || bad "T3 canonical repository, seam refuses"
[ "$V_T4" -eq 0 ] && ok "T4 consumer root without pack or engine: 'not applicable', tag created" || bad "T4 consumer root without pack or engine"
[ "$V_T5" -eq 0 ] && ok "T5 consumer root with a pack and no seam: refused, no tag" || bad "T5 consumer root with a pack and no seam"

mutant() { # name old new case-var
    local m="$W/release_tag.$1.sh"
    python3 -I - "$SRC" "$m" "$2" "$3" <<'PY' || { bad "$1 (plant did not apply)"; return; }
import sys
src, dst, old, new = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
if t.count(old) != 1:
    sys.exit(1)
open(dst, "w", encoding="utf-8").write(t.replace(old, new))
PY
    cases "$m" "$1"
    local v; eval "v=\$$4"
    if [ "$v" -ne 0 ]; then ok "$1 (killed by ${4#V_})"; else bad "$1 (survived: ${4#V_} still passes)"; fi
}
mutant M1-CANON-CONDITION-NEVER 'if [ "$proot" != "$canon" ] &&' 'if true &&' V_T2
mutant M2-SEAM-REFUSAL-IGNORED '>/dev/null 2>&1 \
    || {' '>/dev/null 2>&1 || true \
    || {' V_T3

echo "test_release_tag_digest_seam: ${pass} pass, ${fail} fail"
[ "$fail" -eq 0 ]
