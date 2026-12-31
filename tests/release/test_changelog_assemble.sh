#!/usr/bin/env bash
# Purpose:  Behavioural test + paired mutations for scripts/release/changelog_assemble.py (speed wave S7: CHANGELOG
#           fragments in changelog.d/ assembled into the Unreleased section so concurrent changes do not conflict).
# Usage:    bash tests/release/test_changelog_assemble.sh
# Inputs:   scripts/release/changelog_assemble.py, scripts/release/changelog_edit.py
# Outputs:  one PASS/FAIL line per case + a total; exit 0 iff all passed
# Side-effects: fixtures (including a throwaway git repository) in a mktemp -d removed by a trap
# Dependencies: bash, python3, git, sed, mktemp
# Cross-references: docs/scripts/changelog_assemble.md, §11.4.224, §11.4.201, §1.1
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TOOL="$REPO/scripts/release/changelog_assemble.py"
EDIT="$REPO/scripts/release/changelog_edit.py"
[ -f "$TOOL" ] || { printf 'FATAL: %s missing\n' "$TOOL"; exit 1; }
W="$(mktemp -d "${TMPDIR:-/tmp}/changelog-assemble-test.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null LC_ALL=C
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected [$3], got [$2])"; fi; }
frag() { # dir item section body
    mkdir -p "$1"; printf 'Section: %s\nItem: %s\n\n%s\n' "$3" "$2" "$4" >"$1/$(printf '%s' "$2" | tr 'A-Z' 'a-z').md"; }
mkclog() { printf '# Changelog\n\nprose\n\n## helixconstitution-v74 — 2026-12-31 — release\n\n- r\n\n## Unreleased — 2026-12-31 — development toward helixconstitution-v75\n\n- hand written pending\n\n## helixconstitution-v73 — 2026-11-01 — release\n\n- old\n' >"$1"; }

core() { # core <tool> : the behavioural checks every mutant must break at least one of; prints failures count via $CF
    local T="$1" d="$W/core.$RANDOM" r
    CF=0; f() { CF=$((CF+1)); }
    rm -rf "$d"; mkdir -p "$d"
    frag "$d/a" CON-2 Fixed "second fix"; frag "$d/a" CON-1 Added "first thing
  continued line"; frag "$d/a" CON-3 Fixed "another fix"
    python3 -I "$T" render "$d/a" >"$d/o1" 2>/dev/null; python3 -I "$T" render "$d/a" >"$d/o2" 2>/dev/null; python3 -I "$T" render "$d/a" >"$d/o3" 2>/dev/null
    cmp -s "$d/o1" "$d/o2" && cmp -s "$d/o2" "$d/o3" || f
    frag "$d/b" CON-3 Fixed "another fix"; frag "$d/b" CON-1 Added "first thing
  continued line"; frag "$d/b" CON-2 Fixed "second fix"
    python3 -I "$T" render "$d/b" 2>/dev/null | cmp -s - "$d/o1" || f
    printf '### Added\n\n- first thing\n    continued line\n\n### Fixed\n\n- second fix\n- another fix\n' >"$d/golden"
    cmp -s "$d/golden" "$d/o1" || f   # CON-2 sorts before CON-3; continuation lines get two extra spaces
    # duplicate item (different case file would collide), duplicate body, malformed -> 1
    frag "$d/dupb" CON-1 Added "same text"; frag "$d/dupb" CON-2 Added "same   text"
    python3 -I "$T" check "$d/dupb" >/dev/null 2>&1; [ $? -eq 1 ] || f
    frag "$d/dupi" CON-1 Added "x"; printf 'Section: Fixed\nItem: con-1\n\ny\n' >"$d/dupi/other.md"
    python3 -I "$T" check "$d/dupi" >/dev/null 2>&1; [ $? -eq 1 ] || f
    mkdir -p "$d/m1"; printf 'Section: Nope\nItem: X-1\n\nbody\n' >"$d/m1/x-1.md"; python3 -I "$T" check "$d/m1" >/dev/null 2>&1; [ $? -eq 1 ] || f
    mkdir -p "$d/m2"; printf 'Section: Fixed\nItem: X-1\nbody no blank\n' >"$d/m2/x-1.md"; python3 -I "$T" check "$d/m2" >/dev/null 2>&1; [ $? -eq 1 ] || f
    mkdir -p "$d/m3"; printf 'Section: Fixed\nItem: X-1\n\n\n' >"$d/m3/x-1.md"; python3 -I "$T" check "$d/m3" >/dev/null 2>&1; [ $? -eq 1 ] || f
    mkdir -p "$d/m4"; printf 'Section: Fixed\nItem: X-6\n\nbody\n' >"$d/m4/x-5.md"; python3 -I "$T" check "$d/m4" >/dev/null 2>&1; [ $? -eq 1 ] || f
    # empty set is BLIND (2), README alone too
    mkdir -p "$d/empty"; python3 -I "$T" render "$d/empty" >/dev/null 2>&1; [ $? -eq 2 ] || f
    printf 'x\n' >"$d/empty/README.md"; python3 -I "$T" apply "$d/empty" "$d/none" >/dev/null 2>&1; [ $? -eq 2 ] || f
    # apply: hand prose kept, idempotent, stale detected
    mkclog "$d/c"; python3 -I "$T" apply "$d/a" "$d/c" >/dev/null 2>&1; cp "$d/c" "$d/c1"; python3 -I "$T" apply "$d/a" "$d/c" >/dev/null 2>&1
    cmp -s "$d/c" "$d/c1" || f
    grep -q 'hand written pending' "$d/c" || f
    python3 -I "$T" check "$d/a" "$d/c" >/dev/null 2>&1 || f
    frag "$d/a" CON-9 Docs "late"; python3 -I "$T" check "$d/a" "$d/c" >/dev/null 2>&1; [ $? -eq 1 ] || f
    # no Unreleased section -> 1
    printf '# C\n\n## v1 — d\n\n- x\n' >"$d/nou"; python3 -I "$T" apply "$d/a" "$d/nou" >/dev/null 2>&1; [ $? -eq 1 ] || f
    # consume keeps a fragment that is not in the changelog
    python3 -I "$T" consume "$d/a" "$d/c" >/dev/null 2>&1; [ -f "$d/a/con-9.md" ] && [ ! -f "$d/a/con-1.md" ] || f
    r=$CF; return 0
}

core "$TOOL"; check "core behaviour (render x3 identical, any order, golden, invalid, BLIND, apply idempotent, stale, consume)" "$CF" "0"

# release tooling still works on the assembled output: promote then handover
d="$W/rel"; mkdir -p "$d"; frag "$d/f" CON-1 Added "new thing"; frag "$d/f" CON-2 Fixed "fix"
mkclog "$d/c"; python3 -I "$TOOL" apply "$d/f" "$d/c" >/dev/null
python3 "$EDIT" promote "$d/c" helixconstitution-v75 release helixconstitution-v76 2026-12-31 >/dev/null
h="$(grep -m1 '^## ' "$d/c")"; case "$h" in "## helixconstitution-v75 — "*) hv=ok;; *) hv="$h";; esac
check "promote: first heading is the tag" "$hv" "ok"
check "promote: assembled bullets land in the release section" "$(awk '/^## helixconstitution-v75/{p=1;next} /^## /{p=0} p' "$d/c" | grep -c -E '^- (new thing|fix)$')" "2"
check "promote: the hand-written pending text survives" "$(grep -c 'hand written pending' "$d/c")" "1"
before="$(sha256sum <"$d/c")"; python3 "$EDIT" handover "$d/c" helixconstitution-v76 2026-12-31 >/dev/null; python3 "$EDIT" handover "$d/c" helixconstitution-v76 2026-12-31 >/dev/null
check "handover idempotent after assembly" "$(grep -c '^## Unreleased' "$d/c")" "1"
check "assembled changelog is reapplied cleanly after the next cycle opens" "$(python3 -I "$TOOL" apply "$d/f" "$d/c" >/dev/null 2>&1; echo $?)" "0"

# interruption: apply done, consume never ran -> no fragment lost, re-run converges
d="$W/int"; mkdir -p "$d"; frag "$d/f" CON-1 Added "one"; mkclog "$d/c"; python3 -I "$TOOL" apply "$d/f" "$d/c" >/dev/null; h1="$(sha256sum <"$d/c")"
check "interruption before consume loses no fragment" "$(ls "$d/f" | wc -l)" "1"
python3 -I "$TOOL" apply "$d/f" "$d/c" >/dev/null; check "re-run after interruption is byte-identical" "$(sha256sum <"$d/c")" "$h1"

# conflict experiment on a throwaway repo: two branches each add one change
g="$W/g"; mkdir -p "$g"; cd "$g" || exit 1
git init -q -b main . && git config user.email t@t && git config user.name t
mkclog CHANGELOG.md; mkdir changelog.d; git add -A; git commit -qm base
for b in one two; do git checkout -q -b "$b" main
  printf '%s\n' "- change from $b" >>/dev/null
  python3 - "$b" <<'PY'
import sys
b=sys.argv[1]; t=open("CHANGELOG.md").read()
t=t.replace("- hand written pending\n","- hand written pending\n- change from "+b+"\n"); open("CHANGELOG.md","w").write(t)
PY
  git commit -qam "edit changelog $b"; done
git checkout -q one; git merge -q two >/dev/null 2>&1; before_conf=$(git ls-files -u | wc -l); git merge --abort 2>/dev/null
check "before: two branches editing CHANGELOG.md conflict (unmerged entries)" "$([ "$before_conf" -gt 0 ] && echo yes || echo no)" "yes"
git checkout -q main; for b in fone ftwo; do git checkout -q -b "$b" main; frag changelog.d "CON-$b" Added "change from $b"; git add -A; git commit -qm "frag $b"; done
git checkout -q fone; git merge -q ftwo >/dev/null 2>&1; after_conf=$(git ls-files -u | wc -l)
check "after: two branches each adding a fragment merge cleanly" "$after_conf" "0"
check "after: both fragments present after the merge" "$(ls changelog.d | wc -l)" "2"
cd "$REPO" || exit 1

# paired mutations: each must be caught by core()
mut() { # name sed-expr
    local m="$W/mut.py"; cp "$TOOL" "$m"; sed -i "$2" "$m"
    if cmp -s "$TOOL" "$m"; then bad "mutation $1: sed changed nothing"; return; fi
    core "$m"; if [ "$CF" -gt 0 ]; then ok "mutation $1 caught"; else bad "mutation $1 SURVIVED"; fi
}
mut "no identity checks (dup item + file name)" 's/if key in items:/if False:/;s/if name != meta\["Item"\].lower() + ".md":/if False:/'
mut "no duplicate-body check"   's/if h in bodies:/if False:/'
mut "empty set is not BLIND"    's/if not frags:/if False:/'
mut "reversed output order"     's/rows = sorted((i.lower(), i, b) for s, i, b, _ in frags if s == sec)/rows = sorted(((i.lower(), i, b) for s, i, b, _ in frags if s == sec), reverse=True)/'
mut "file name check dropped"   's/if name != meta\["Item"\].lower() + ".md":/if False:/'
mut "consume deletes everything" 's/if "\\n".join(bullet(item, body)) in cur:/if True:/'
mut "unknown section accepted"  's/if meta\["Section"\] not in SECTIONS:/if False:/'
mut "stale check disabled"      's/if apply_block(cur, frags) != cur:/if False:/'

printf 'TOTAL pass=%s fail=%s\n' "$PASS" "$FAIL"; [ "$FAIL" -eq 0 ]
