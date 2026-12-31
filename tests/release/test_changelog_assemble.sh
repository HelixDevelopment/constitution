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
    CF=0; f() { CF=$((CF+1)); [ -z "${CDEBUG:-}" ] || echo "core fail at line ${BASH_LINENO[0]}" >&2; }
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
    # empty set is BLIND (3, distinct from usage 2 and IO 4), README alone too
    mkdir -p "$d/empty"; python3 -I "$T" render "$d/empty" >/dev/null 2>&1; [ $? -eq 3 ] || f
    printf 'x\n' >"$d/empty/README.md"; python3 -I "$T" apply "$d/empty" "$d/none" >/dev/null 2>&1; [ $? -eq 3 ] || f
    python3 -I "$T" render "$d/no-such-dir" >/dev/null 2>&1; [ $? -eq 4 ] || f   # IO error is 4, never BLIND
    python3 -I "$T" bogus >/dev/null 2>&1; [ $? -eq 2 ] || f
    # apply: hand prose kept, idempotent, stale detected
    mkclog "$d/c"; python3 -I "$T" apply "$d/a" "$d/c" >/dev/null 2>&1; cp "$d/c" "$d/c1"; python3 -I "$T" apply "$d/a" "$d/c" >/dev/null 2>&1
    cmp -s "$d/c" "$d/c1" || f
    grep -q 'hand written pending' "$d/c" || f
    python3 -I "$T" check "$d/a" "$d/c" >/dev/null 2>&1 || f
    frag "$d/a" CON-9 Docs "late"; python3 -I "$T" check "$d/a" "$d/c" >/dev/null 2>&1; [ $? -eq 1 ] || f
    # no Unreleased section -> 1
    printf '# C\n\n## v1 — d\n\n- x\n' >"$d/nou"; python3 -I "$T" apply "$d/a" "$d/nou" >/dev/null 2>&1; [ $? -eq 1 ] || f
    # consume keeps a fragment that is not in the changelog
    python3 -I "$T" consume "$d/a" "$d/c" >/dev/null 2>&1; [ -f "$d/a/con-9.md" ] && [ -f "$d/a/con-1.md" ] || f   # still only inside the Unreleased block: not promoted yet, so nothing may be deleted

    # F8 reviewer mutants: body heading / marker, Item grammar, damaged / repeated markers, several Unreleased, section order
    mkdir -p "$d/h1"; printf 'Section: Fixed\nItem: H-1\n\nline\n## Sneaky heading\n' >"$d/h1/h-1.md"; python3 -I "$T" check "$d/h1" >/dev/null 2>&1; [ $? -eq 1 ] || f
    mkdir -p "$d/h2"; printf 'Section: Fixed\nItem: H-2\n\nline <!-- changelog.d:end -->\n' >"$d/h2/h-2.md"; python3 -I "$T" check "$d/h2" >/dev/null 2>&1; [ $? -eq 1 ] || f
    mkdir -p "$d/i1"; printf 'Section: Fixed\nItem: a b\n\nbody\n' >"$d/i1/a b.md"; python3 -I "$T" check "$d/i1" >/dev/null 2>&1; [ $? -eq 1 ] || f
    mkdir -p "$d/dm"; frag "$d/dm" CON-1 Fixed "x"
    printf '# C\n\n## Unreleased\n\n<!-- changelog.d:begin (generated by scripts/release/changelog_assemble.py; do not edit) -->\n\nold\n' >"$d/dmg"
    python3 -I "$T" apply "$d/dm" "$d/dmg" >/dev/null 2>&1; [ $? -eq 1 ] || f
    printf '# C\n\n## Unreleased\n\n- a\n\n## Unreleased\n\n- b\n' >"$d/two"; python3 -I "$T" apply "$d/dm" "$d/two" >/dev/null 2>&1; [ $? -eq 1 ] || f
    mkdir -p "$d/all"; for s in Added Changed Fixed Removed Security Governance "Release engine" Docs Tests; do frag "$d/all" "S-$(printf '%s' "$s" | tr -d ' ')" "$s" "t $s"; done
    printf '### Added\n\n- t Added\n\n### Changed\n\n- t Changed\n\n### Fixed\n\n- t Fixed\n\n### Removed\n\n- t Removed\n\n### Security\n\n- t Security\n\n### Governance\n\n- t Governance\n\n### Release engine\n\n- t Release engine\n\n### Docs\n\n- t Docs\n\n### Tests\n\n- t Tests\n' >"$d/allgolden"
    python3 -I "$T" render "$d/all" 2>/dev/null | cmp -s - "$d/allgolden" || f
    # F5 idempotent promote: apply, promote, apply again adds nothing; consume deletes + strips markers
    mkdir -p "$d/p"; frag "$d/p" CON-1 Added "p one"; frag "$d/p" CON-2 Fixed "p two"; mkclog "$d/pc"
    python3 -I "$T" apply "$d/p" "$d/pc" >/dev/null 2>&1; python3 "$EDIT" promote "$d/pc" helixconstitution-v75 release helixconstitution-v76 2026-12-31 >/dev/null 2>&1
    cp "$d/pc" "$d/pc1"; python3 -I "$T" apply "$d/p" "$d/pc" >/dev/null 2>&1; cmp -s "$d/pc" "$d/pc1" || f
    [ "$(grep -c '^- p one$' "$d/pc")" = 1 ] || f
    python3 -I "$T" consume "$d/p" "$d/pc" >/dev/null 2>&1; [ -z "$(ls "$d/p")" ] || f
    ! grep -q 'changelog.d:' "$d/pc" || f
    [ "$(grep -c '^- p one$' "$d/pc")" = 1 ] || f
    # F9 whole-line consume: a longer line that merely contains the bullet text must not delete the fragment
    mkdir -p "$d/w"; frag "$d/w" CON-1 Fixed "tiny"; mkclog "$d/wc"; printf '\n## Older\n\n- tiny but longer line\n' >>"$d/wc"
    python3 -I "$T" consume "$d/w" "$d/wc" >/dev/null 2>&1; [ -f "$d/w/con-1.md" ] || f
    # F10 mode preserved, no tmp file left, atomic on failure (unwritable directory: file untouched, exit 4)
    mkdir -p "$d/mc"; frag "$d/mc" CON-1 Added "mode"; mkclog "$d/mc/CHANGELOG.md"; chmod 640 "$d/mc/CHANGELOG.md"
    mkdir -p "$d/mf"; frag "$d/mf" CON-1 Added "mode"
    python3 -I "$T" apply "$d/mf" "$d/mc/CHANGELOG.md" >/dev/null 2>&1
    [ "$(stat -c %a "$d/mc/CHANGELOG.md")" = 640 ] || f
    ls "$d/mc" | grep -q 'tmp' && f
    if [ "$(id -u)" != 0 ]; then
        mkdir -p "$d/ro"; mkclog "$d/ro/CHANGELOG.md"; chmod 555 "$d/ro"; cp "$d/ro/CHANGELOG.md" "$d/ro.before"
        python3 -I "$T" apply "$d/mf" "$d/ro/CHANGELOG.md" >/dev/null 2>"$d/err4"; rc4=$?; [ "$rc4" -eq 4 ] || { f; echo "rc4=$rc4 $(cat "$d/err4")" >&2; }
        cmp -s "$d/ro/CHANGELOG.md" "$d/ro.before" || f
        chmod 755 "$d/ro"
    fi
    # N1 identity is scoped: a fragment whose body equals an OLD release bullet is still promoted and consumed
    mkdir -p "$d/n1"; frag "$d/n1" CON-7 Fixed "older"; frag "$d/n1" CON-8 Fixed "brand new"
    printf '# Changelog\n\n## helixconstitution-v74 — 2026-12-31 — release\n\n- r\n\n## Unreleased — 2026-12-31 — dev\n\n- hand\n\n## helixconstitution-v73.4 — 2026-11-01 — release\n\n- older\n' >"$d/n1c"
    python3 -I "$T" apply "$d/n1" "$d/n1c" >/dev/null 2>&1; python3 "$EDIT" promote "$d/n1c" helixconstitution-v75 release helixconstitution-v76 2026-12-31 >/dev/null 2>&1
    python3 -I "$T" consume "$d/n1" "$d/n1c" >/dev/null 2>&1
    [ "$(awk '/^## helixconstitution-v75/{p=1;next} /^## /{p=0} p' "$d/n1c" | grep -c -E '^- (older|brand new)$')" = 2 ] || f
    [ -z "$(ls "$d/n1")" ] || f
    # N1 multi-line prefix: hand text "- older" + continuation is NOT the one-line fragment "older"
    mkdir -p "$d/n2"; frag "$d/n2" CON-7 Fixed "older"
    printf '# Changelog\n\n## Unreleased\n\n- older\n  more text\n' >"$d/n2c"
    python3 -I "$T" apply "$d/n2" "$d/n2c" >/dev/null 2>&1; [ "$(grep -c '^- older$' "$d/n2c")" = 2 ] || f   # the hand bullet's first line + the fragment's own bullet
    # RM3 a multi-line bullet that differs on a later line is not a match
    mkdir -p "$d/n3"; frag "$d/n3" CON-4 Fixed "first
  second A"
    printf '# Changelog\n\n## Unreleased\n\n- hand\n\n## helixconstitution-v75 — d — release\n\n<!-- changelog.d:begin (generated by scripts/release/changelog_assemble.py; do not edit) -->\n\n### Fixed\n\n- first\n    second B\n\n<!-- changelog.d:end -->\n' >"$d/n3c"
    python3 -I "$T" consume "$d/n3" "$d/n3c" >/dev/null 2>&1; [ -f "$d/n3/con-4.md" ] || f
    # RM1 consume never strips the markers inside Unreleased
    mkdir -p "$d/n4"; frag "$d/n4" CON-1 Added "u one"; mkclog "$d/n4c"; python3 -I "$T" apply "$d/n4" "$d/n4c" >/dev/null 2>&1
    python3 -I "$T" consume "$d/n4" "$d/n4c" >/dev/null 2>&1; [ "$(grep -c 'changelog.d:' "$d/n4c")" = 2 ] || f
    # N4 stripped release section keeps a blank line before the next heading
    mkdir -p "$d/n5"; frag "$d/n5" CON-1 Added "p one"; mkclog "$d/n5c"; python3 -I "$T" apply "$d/n5" "$d/n5c" >/dev/null 2>&1
    python3 "$EDIT" promote "$d/n5c" helixconstitution-v75 release helixconstitution-v76 2026-12-31 >/dev/null 2>&1
    python3 -I "$T" consume "$d/n5" "$d/n5c" >/dev/null 2>&1
    python3 - "$d/n5c" <<'PY2' || f
import sys
L=open(sys.argv[1]).read().split("\n")
for i,l in enumerate(L):
    if l.startswith("## ") and i>0 and L[i-1]!="": sys.exit(1)
PY2
    # N4 a failed rewrite keeps every fragment and exits 4
    if [ "$(id -u)" != 0 ]; then
        mkdir -p "$d/n6" "$d/n6d"; frag "$d/n6" CON-4 Fixed "first
  second A"; printf '# Changelog\n\n## helixconstitution-v75 — d — release\n\n<!-- changelog.d:begin (generated by scripts/release/changelog_assemble.py; do not edit) -->\n\n### Fixed\n\n- first\n    second A\n\n<!-- changelog.d:end -->\n\n## older\n\n- x\n' >"$d/n6d/CHANGELOG.md"
        chmod 555 "$d/n6d"; python3 -I "$T" consume "$d/n6" "$d/n6d/CHANGELOG.md" >/dev/null 2>&1; rc6=$?; chmod 755 "$d/n6d"
        [ "$rc6" -eq 4 ] && [ -f "$d/n6/con-4.md" ] || f
    fi
    # RM2: a temp file left by a failed rename is removed (rename forced to fail: the target is a directory)
    mkdir -p "$d/rm2/CL.md"
    python3 -I -c 'import importlib.util,sys;s=importlib.util.spec_from_file_location("ca",sys.argv[1]);m=importlib.util.module_from_spec(s);s.loader.exec_module(m)
try: m.write_atomic(sys.argv[2],"x")
except BaseException: pass' "$T" "$d/rm2/CL.md" >/dev/null 2>&1
    [ "$(ls "$d/rm2" | grep -c tmp)" = 0 ] || f
    r=$CF; return 0
}

core "$TOOL"; check "core behaviour (render x3 identical, any order, golden, invalid, BLIND, apply idempotent, stale, consume)" "$CF" "0"

# RM5: the two generated-path regexes are string-equal
re1="$(grep -m1 "^GENERATED_PATH_RE=" "$REPO/scripts/release/release_all.sh")"; re1="${re1#*=}"
re2="$(grep -m1 "^EV_GENERATED_PATH_RE=" "$REPO/scripts/release/lib/evidence.sh")"; re2="${re2#*=}"
check "RM5 generated-path regexes are string-equal" "$([ -n "$re1" ] && [ "$re1" = "$re2" ] && echo eq || echo differ)" "eq"
# N2: a rename of code into a generated path must not hide (--no-renames) in both name-only diffs
g="$W/n2g"; mkdir -p "$g/scripts"; ( cd "$g" && git init -q -b main . && git config user.email t@t && git config user.name t
  printf '#!/bin/sh\necho hello world one two three four five\n' >scripts/x.sh && git add -A && git commit -qm a ) >/dev/null 2>&1
since="$(git -C "$g" rev-parse HEAD)"; ( cd "$g" && mkdir docs && git mv scripts/x.sh docs/x.sh && git commit -qm b ) >/dev/null 2>&1
PROJECT_ROOT="$g"; eval "$(grep -m1 '^GENERATED_PATH_RE=' "$REPO/scripts/release/release_all.sh")"
eval "$(awk '/^non_generated_changes\(\)/{p=1} p{print} p&&/^}/{exit}' "$REPO/scripts/release/release_all.sh")"
check "N2 non_generated_changes sees the code path removed by a rename into docs/" "$(non_generated_changes "$since" | grep -c '^scripts/x.sh$')" "1"
check "N2 evidence.sh name-only diff uses --no-renames" "$(grep -c 'diff --name-only --no-renames' "$REPO/scripts/release/lib/evidence.sh")" "1"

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
mut "consume deletes everything" 's/if present(lines, ok, bullet(item, body))\]/if True]/'
mut "unknown section accepted"  's/if meta\["Section"\] not in SECTIONS:/if False:/'
mut "stale check disabled"      's/if apply_block(cur, not_yet_released(cur, frags)) != cur:/if False:/'
mut "body heading/marker check removed" 's/if any(HEADING.match(ln) for ln in body.splitlines()) or BEGIN in body or END in body:/if False:/'
mut "damaged-marker refusal removed" 's/raise Bad("Unreleased section has damaged or repeated changelog.d markers")/pass/'
mut "non-atomic write (in place)" 's/tmp = f"{path}.tmp.{os.getpid()}"/tmp = path/'
mut "section order reversed"    's/^SECTIONS = ("Added", "Changed", "Fixed", "Removed", "Security", "Governance", "Release engine", "Docs", "Tests")/SECTIONS = ("Tests", "Docs", "Release engine", "Governance", "Security", "Removed", "Fixed", "Changed", "Added")/'
mut "several Unreleased accepted" 's/if len(unrel) != 1:/if len(unrel) < 1:/'
mut "Item grammar check removed" 's/if not ITEM.match(meta\["Item"\]):/if False:/'
mut "consume substring match"   's/if present(lines, ok, bullet(item, body))\]/if "\\n".join(bullet(item, body)) in cur]/'
mut "no already-released skip"  's/return \[f for f in frags if not present(lines, ok, bullet(f\[1\], f\[2\]))\]/return list(frags)/'
mut "match only first line (RM3)" 's/if lines\[i:i + n\] != seq or not all/if lines[i] != seq[0] or not all/'
mut "search whole changelog (N1)" 's/    ok = searchable(lines, unreleased_blocks(lines))\n    return/XX/;s/^    return ok$/    return set(range(len(lines)))/'
mut "no bullet boundary check"   's/if nxt.startswith("  "):/if False:/'
mut "strip also inside Unreleased (RM1)" 's/if i not in hid and ln == BEGIN:/if ln == BEGIN:/'
mut "unlink before rewrite (N4)" 's/^            write_atomic(argv\[3\], new)                 # rewrite first.*$/            pass/'
mut "tmp not removed on failure (RM2)" 's/            os.unlink(tmp)/            pass/'
mut "mode not preserved"        's/        shutil.copymode(path, tmp)/        pass/'
mut "IO error reported as BLIND" 's/        return 4/        return 3/'

printf 'TOTAL pass=%s fail=%s\n' "$PASS" "$FAIL"; [ "$FAIL" -eq 0 ]
