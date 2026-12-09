#!/usr/bin/env bash
# tests/release/test_seam_on_commit.sh — scripts/release/lib/seam_on_commit.sh and commit_export.py (§11.4.305 gate
# paragraph; structural replacement of the round-5 review finding R5-2).
#
# Hermetic: every case builds its own git repository under one mktemp -d root (removed on exit, ${VAR:?} guarded) and
# commits a STUB seam at scripts/release/lib/require_independent_digests.sh. The stub is part of the commit, so it runs
# from the export; it copies what it can see into a dump directory outside the export (its path is baked into the
# stub, because the helper clears the environment) and exits 0, or exits 1 when its rule.md holds "unreviewed".
# The real seam is exercised by tests/release/test_release_tag_digest_seam.sh's callers and by the live repro in the
# evidence pack; this test proves that the helper hands the seam the COMMITTED content and nothing else:
#   H1  assume-unchanged hides a committed change in the working tree         -> the export holds the committed text
#   H2  skip-worktree hides a committed change                                -> the export holds the committed text
#   H3  a replace ref swaps the commit's tree                                 -> the export holds the original tree
#   H4  a smudge/clean filter pair makes the working tree differ, status clean -> the export holds the raw blob
#   H5  export-ignore in .git/info/attributes                                 -> the file is exported anyway
#   H6  a submodule checked out at another commit, submodule.<name>.ignore=all -> the export holds the gitlink's commit
#   H7  a submodule with no local object store                               -> empty directory + NOTE line, exit 0
#   H8  a submodule store that lacks the recorded commit                      -> exit 2
#   H9  a loose object replaced by other content                              -> exit 2 (hash check)
#   H10 exit codes: not applicable 3; seam absent 4; seam a symlink 4; pass 0; seam exit 2 -> 1 (the committed stub
#       reads its refusal status from a committed file, stubrc, so the exit-2 case really runs); short id 2;
#       unknown commit 2; pack committed but hidden in the working tree -> applicability from the commit (4, not 3)
#   H11 environment: GIT_DIR, COVENANT_PROPAGATION_EXCLUSIONS, COVENANT_PROPAGATION_CARRIERS, CONSUMER_ROOT and an
#       arbitrary variable do not reach the seam; PATH and HOME do, unchanged; LC_ALL=C, GIT_CONFIG_NOSYSTEM=1,
#       GIT_CONFIG_GLOBAL=/dev/null and TMPDIR are set; the seam's working directory is the export root
#   H12 the export's index lists exactly the commit's paths (`git ls-files -s` equals `git ls-tree -r`)
#   H13 the executable bit and symlinks are kept; a 100644 file is not executable
#   H14 a crafted tree entry named ".." or ".GIT"                             -> exit 2
#   H15 the temporary directory is removed after a pass and after a refusal
#   H16 commit_export.py refuses a non-empty or symlinked --dest
#   H17 not enough free space (a df on PATH reporting 0 available)            -> exit 2 before anything is written
#   H18 a submodule whose only store is .git/modules/<name> (deinit): with a valid .gitmodules the export holds its
#       content (H18a, the name is read from .gitmodules); with a .gitmodules git cannot parse          -> exit 2,
#       never an empty export with a NOTE (H18b)
#   H19 committed links leaving the export (absolute, escaping relative, a chain) -> regular files holding the link
#       text, NOTE SYMLINK-NEUTRALISED, no host bytes; an in-tree link is kept (round-1 review finding F1)
#   H19b a committed directory symlink at scripts/gates in a consumer commit -> exit 2, never 3 (finding F4)
#   H19c an absolute link naming a path inside the export (exporter driven directly) -> a regular file + NOTE (round 2;
#        kills MH14, which survived H19: an absolute text outside the export already fails the lexical check)
#   H7 also checks that the export's index holds the gitlink line (160000).
#   MH1..MH15 and the reviewer's S1, S4, S7, S13 mutants of the helper (listed at the end); each must change at least one case's verdict.
# Usage: bash tests/release/test_seam_on_commit.sh      Exit: 0 all pass, 1 any failure.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
REPO="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
LIB="${SEAM_ON_COMMIT_LIB:-$REPO/scripts/release/lib}"
W="$(mktemp -d "${TMPDIR:-/tmp}/tsoc.XXXXXX")" || exit 1
trap 'chmod -R u+w "${W:?}" 2>/dev/null; rm -rf "${W:?}"' EXIT
W="$(cd -P "$W" && pwd)"
pass=0 fail=0
ok() { pass=$((pass + 1)); echo "PASS $1"; }
bad() { fail=$((fail + 1)); echo "FAIL $1"; }
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
GITC=(-c user.email=t@t -c user.name=t -c protocol.file.allow=always)

# the stub seam: dumps what it sees into $2 (baked), refuses "unreviewed" in rule.md
stub() { # file dump-dir
    { printf '#!/usr/bin/env bash\n'
      printf 'self="$(cd -P "$(dirname "$0")/../../.." && pwd)"; D=%q; mkdir -p "$D"\n' "$2"
      printf '[ "$1" = --root ] && [ "$(cd -P "$2" && pwd)" = "$self" ] || { echo wrong-root >"$D/err"; exit 7; }\n'
      printf 'cat "$self/rule.md" >"$D/rule" 2>/dev/null; cat "$self/sub/s.md" >"$D/sub" 2>/dev/null\n'
      printf '[ -e "$self/sub" ] && ls -A "$self/sub" >"$D/sublist"\n'
      printf 'git -C "$self" ls-files -s >"$D/lsfiles" 2>"$D/lsfiles.err"\n'
      printf '[ -x "$self/x.sh" ] && echo exec >"$D/xbit"; [ -x "$self/rule.md" ] && echo exec >"$D/rulebit"\n'
      printf '[ -L "$self/lnk" ] && readlink "$self/lnk" >"$D/link"\n'
      printf 'env | cut -d= -f1 | sort >"$D/envnames"; printf "%%s" "${HOME-UNSET}" >"$D/home"; printf "%%s" "$PATH" >"$D/path"\n'
      printf 'echo "$self" >"$D/self"; pwd -P >"$D/cwd"\n'
      printf 'printf "%%s|%%s|%%s|%%s" "${LC_ALL-UNSET}" "${GIT_CONFIG_NOSYSTEM-UNSET}" "${GIT_CONFIG_GLOBAL-UNSET}" "${TMPDIR-UNSET}" >"$D/envvals"\n'
      printf 'for n in esc_abs esc_rel esc_chain keep; do if [ -L "$self/$n" ]; then echo "$n L $(readlink "$self/$n")"; elif [ -f "$self/$n" ]; then echo "$n F $(cat "$self/$n")"; fi; done >"$D/links"\n'
      printf 'cat "$self/keep" >"$D/keepcontent" 2>/dev/null; cat "$self/esc_chain" >"$D/chaincontent" 2>/dev/null\n'
      # the refusal status comes from a COMMITTED file (stubrc), because the helper clears the environment (H10)
      printf 'rc=1; [ -f "$self/stubrc" ] && rc="$(cat "$self/stubrc")"\n'
      printf 'grep -q unreviewed "$self/rule.md" 2>/dev/null && exit "$rc"\nexit 0\n'; } >"$1"
    chmod +x "$1"
}
mkrepo() { # dir dump-dir -> commits rule v1, x.sh, lnk, the stub
    local d="$1"
    mkdir -p "$d/scripts/release/lib"; stub "$d/scripts/release/lib/require_independent_digests.sh" "$2"
    printf 'rule v1\n' >"$d/rule.md"; printf '#!/bin/sh\n' >"$d/x.sh"; chmod +x "$d/x.sh"; ln -s rule.md "$d/lnk"
    git -C "$d" init -q -b main && git -C "$d" "${GITC[@]}" add -A && git -C "$d" "${GITC[@]}" commit -qm v1
}
commit_v2() { printf 'rule v2 unreviewed\n' >"$1/rule.md"; git -C "$1" "${GITC[@]}" commit -qam v2; }
head_of() { git -C "$1" --no-replace-objects rev-parse HEAD; }
run_h() { # repo commit [extra env...] -> OUT RC ; canon = repo
    local r="$1" c="$2"; shift 2
    OUT="$(env "$@" bash "$HELPER" --repo "$r" --commit "$c" --canon "$r" 2>&1)"; RC=$?
}
dumpv() { cat "$1/$2" 2>/dev/null; }

cases() { # tag -> sets V_H* (0 = expected behaviour)
    local t="$1" d D c s
    # H1 assume-unchanged / H2 skip-worktree
    for v in assume:H1 skip:H2; do
        d="$W/$t.${v#*:}"; D="$d.dump"; mkrepo "$d" "$D"; commit_v2 "$d"; c="$(head_of "$d")"
        git -C "$d" show HEAD~1:rule.md >"$d/rule.md"
        if [ "${v%%:*}" = assume ]; then git -C "$d" update-index --assume-unchanged rule.md; else git -C "$d" update-index --skip-worktree rule.md; fi
        run_h "$d" "$c"
        eval "V_${v#*:}=1"; [ -z "$(git -C "$d" status --porcelain)" ] && [ "$RC" -eq 1 ] \
            && [ "$(dumpv "$D" rule)" = "rule v2 unreviewed" ] && eval "V_${v#*:}=0"
    done
    # H3 replace ref
    d="$W/$t.H3"; D="$d.dump"; mkrepo "$d" "$D"; commit_v2 "$d"; c="$(head_of "$d")"
    s="$(git -C "$d" "${GITC[@]}" commit-tree "$(git -C "$d" rev-parse HEAD~1^{tree})" -p HEAD~1 -m repl)"
    git -C "$d" replace "$c" "$s"; git -C "$d" reset -q --hard
    run_h "$d" "$c"
    V_H3=1; [ "$(cat "$d/rule.md")" = "rule v1" ] && [ "$RC" -eq 1 ] && [ "$(dumpv "$D" rule)" = "rule v2 unreviewed" ] && V_H3=0
    # H4 smudge/clean filter
    d="$W/$t.H4"; D="$d.dump"; mkrepo "$d" "$D"; commit_v2 "$d"; c="$(head_of "$d")"
    printf 'rule.md filter=hide\n' >"$d/.git/info/attributes"
    git -C "$d" config filter.hide.smudge 'sed s/v2\ unreviewed/v1/'; git -C "$d" config filter.hide.clean 'sed s/v1/v2\ unreviewed/'
    rm -f "$d/rule.md"; git -C "$d" checkout -q -- rule.md
    run_h "$d" "$c"
    V_H4=1; [ "$(cat "$d/rule.md")" = "rule v1" ] && [ -z "$(git -C "$d" status --porcelain)" ] && [ "$RC" -eq 1 ] \
        && [ "$(dumpv "$D" rule)" = "rule v2 unreviewed" ] && V_H4=0
    # H5 export-ignore
    d="$W/$t.H5"; D="$d.dump"; mkrepo "$d" "$D"; commit_v2 "$d"; c="$(head_of "$d")"
    printf 'rule.md export-ignore\n' >"$d/.git/info/attributes"
    run_h "$d" "$c"
    V_H5=1; [ "$RC" -eq 1 ] && [ "$(dumpv "$D" rule)" = "rule v2 unreviewed" ] && V_H5=0
    # H6 submodule at another commit, ignore=all
    local sr="$W/$t.subsrc"; mkdir -p "$sr"; printf 'sub v1 unreviewed\n' >"$sr/s.md"
    git -C "$sr" init -q -b main && git -C "$sr" "${GITC[@]}" add -A && git -C "$sr" "${GITC[@]}" commit -qm s1
    local s1; s1="$(head_of "$sr")"; printf 'sub v2\n' >"$sr/s.md"; git -C "$sr" "${GITC[@]}" commit -qam s2
    d="$W/$t.H6"; D="$d.dump"; mkrepo "$d" "$D"
    git -C "$d" "${GITC[@]}" submodule -q add "$sr" sub >/dev/null 2>&1; git -C "$d/sub" checkout -q "$s1"
    git -C "$d" "${GITC[@]}" add sub && git -C "$d" "${GITC[@]}" commit -qm sub; c="$(head_of "$d")"
    git -C "$d/sub" checkout -q main; git -C "$d" config submodule.sub.ignore all
    run_h "$d" "$c"
    V_H6=1; [ -z "$(git -C "$d" status --porcelain)" ] && [ "$RC" -eq 0 ] && [ "$(dumpv "$D" sub)" = "sub v1 unreviewed" ] && V_H6=0
    # H7 submodule without any local store (gitlink only)
    d="$W/$t.H7"; D="$d.dump"; mkrepo "$d" "$D"
    git -C "$d" update-index --add --cacheinfo "160000,$s1,sub" && git -C "$d" "${GITC[@]}" commit -qm gitlink; c="$(head_of "$d")"
    run_h "$d" "$c"
    # (the stub's redirection creates $D/sub even when there is nothing to read, so emptiness is the check; $D/sublist
    # exists only when the export holds a sub directory)
    V_H7=1; [ "$RC" -eq 0 ] && grep -q "NOTE SUBMODULE-NOT-EXPORTED sub $s1" <<<"$OUT" && [ -e "$D/sublist" ] \
        && [ ! -s "$D/sublist" ] && [ ! -s "$D/sub" ] && grep -qxF "$(printf '160000 %s 0\tsub' "$s1")" "$D/lsfiles" && V_H7=0
    # H8 a store that lacks the recorded commit
    d="$W/$t.H8"; D="$d.dump"; mkrepo "$d" "$D"; mkdir -p "$d/sub"; printf 'x\n' >"$d/sub/y"
    git -C "$d/sub" init -q -b main && git -C "$d/sub" "${GITC[@]}" add -A && git -C "$d/sub" "${GITC[@]}" commit -qm other
    git -C "$d" update-index --add --cacheinfo "160000,$s1,sub" && git -C "$d" "${GITC[@]}" commit -qm gitlink; c="$(head_of "$d")"
    run_h "$d" "$c"
    V_H8=1; [ "$RC" -eq 2 ] && grep -q "does not hold the recorded commit" <<<"$OUT" && [ ! -e "$D/self" ] && V_H8=0
    # H9 a loose blob replaced by other content (a valid zlib stream for another blob)
    d="$W/$t.H9"; D="$d.dump"; mkrepo "$d" "$D"; commit_v2 "$d"; c="$(head_of "$d")"
    local bo; bo="$(git -C "$d" rev-parse HEAD:rule.md)"
    python3 -I - "$d/.git/objects/${bo:0:2}/${bo:2}" <<'PY'
import os, sys, zlib
p = sys.argv[1]; data = b"rule v1\n"
os.chmod(p, 0o644); open(p, "wb").write(zlib.compress(b"blob %d\0" % len(data) + data))
PY
    run_h "$d" "$c"
    V_H9=1; [ "$RC" -eq 2 ] && [ ! -e "$D/self" ] && V_H9=0
    # H10 exit codes
    local r10=""
    d="$W/$t.H10a"; D="$d.dump"; mkrepo "$d" "$D"; c="$(head_of "$d")"            # pass -> 0
    run_h "$d" "$c"; r10+="$RC"
    printf '2\n' >"$d/stubrc"; git -C "$d" add stubrc                              # the seam exits 2 (BLIND) -> 1
    commit_v2 "$d"; c="$(head_of "$d")"; run_h "$d" "$c"; r10+="$RC"
    d="$W/$t.H10b"; D="$d.dump"; mkrepo "$d" "$D"; c="$(head_of "$d")"
    OUT="$(bash "$HELPER" --repo "$d" --commit "$c" --canon "$W" 2>&1)"; r10+="$?"   # consumer, no pack/engine -> 3
    git -C "$d" rm -q scripts/release/lib/require_independent_digests.sh; git -C "$d" "${GITC[@]}" commit -qm noseam; c="$(head_of "$d")"
    run_h "$d" "$c"; r10+="$RC"                                                       # canonical, seam absent -> 4
    mkdir -p "$d/scripts/release/lib"   # git rm removed the now-empty directory
    ln -s ../../../rule.md "$d/scripts/release/lib/require_independent_digests.sh"; git -C "$d" add -A; git -C "$d" "${GITC[@]}" commit -qm link
    [ "$(git -C "$d" ls-tree HEAD scripts/release/lib/require_independent_digests.sh | cut -c1-6)" = 120000 ] || r10+="X"   # precondition
    c="$(head_of "$d")"; run_h "$d" "$c"; r10+="$RC"                                  # seam is a symlink -> 4
    run_h "$d" "${c:0:12}"; r10+="$RC"                                                # short id -> 2
    run_h "$d" "$(printf '%040d' 0 | tr 0 a)"; r10+="$RC"                            # unknown commit -> 2
    d="$W/$t.H10c"; D="$d.dump"; mkrepo "$d" "$D"; mkdir -p "$d/scripts/gates"; printf '# pack\n' >"$d/scripts/gates/covenant_reviewed_digests.tsv"
    git -C "$d" rm -q scripts/release/lib/require_independent_digests.sh; git -C "$d" add -A; git -C "$d" "${GITC[@]}" commit -qm pack
    git -C "$d" update-index --skip-worktree scripts/gates/covenant_reviewed_digests.tsv; rm -f "$d/scripts/gates/covenant_reviewed_digests.tsv"
    c="$(head_of "$d")"; OUT="$(bash "$HELPER" --repo "$d" --commit "$c" --canon "$W" 2>&1)"; r10+="$?"   # -> 4
    V_H10=1; [ "$r10" = "01344224" ] && V_H10=0; R10="$r10"
    # H11 environment
    d="$W/$t.H11"; D="$d.dump"; mkrepo "$d" "$D"; c="$(head_of "$d")"
    run_h "$d" "$c" GIT_DIR=/nonexistent COVENANT_PROPAGATION_EXCLUSIONS=/x COVENANT_PROPAGATION_CARRIERS=/y CONSUMER_ROOT=/z ZZ_FIXTURE=1
    V_H11=1; [ "$RC" -eq 0 ] && ! grep -qxE 'GIT_DIR|COVENANT_PROPAGATION_EXCLUSIONS|COVENANT_PROPAGATION_CARRIERS|CONSUMER_ROOT|ZZ_FIXTURE' "$D/envnames" \
        && [ "$(dumpv "$D" home)" = "${HOME-UNSET}" ] && [ "$(dumpv "$D" path)" = "$PATH" ] \
        && [ "$(dumpv "$D" envvals)" = "C|1|/dev/null|${TMPDIR:-/tmp}" ] && [ -s "$D/cwd" ] \
        && [ "$(dumpv "$D" cwd)" = "$(dumpv "$D" self)" ] && V_H11=0
    # H12 index / H13 modes (same export)
    V_H12=1; [ -s "$D/lsfiles" ] && [ "$(cat "$D/lsfiles")" = "$(git -C "$d" ls-tree -r --full-tree "$c" | awk -F'\t' '{split($1,a," "); print a[1]" "a[3]" 0\t"$2}')" ] && V_H12=0
    V_H13=1; [ "$(dumpv "$D" xbit)" = exec ] && [ ! -e "$D/rulebit" ] && [ "$(dumpv "$D" link)" = rule.md ] && V_H13=0
    # H14 crafted unsafe tree entries
    local r14=""
    for nm in .. .GIT; do
        d="$W/$t.H14${nm}"; D="$d.dump"; mkrepo "$d" "$D"
        local bl tr cm; bl="$(git -C "$d" rev-parse HEAD:rule.md)"
        tr="$(python3 -I - "$d" "$nm" "$bl" "$(git -C "$d" rev-parse 'HEAD^{tree}')" <<'PY'
import subprocess, sys
d, nm, blob, root = sys.argv[1:5]
raw = subprocess.run(["git", "-C", d, "cat-file", "tree", root], capture_output=True, check=True).stdout
bad = b"100644 " + nm.encode() + b"\0" + bytes.fromhex(blob)
r = subprocess.run(["git", "-C", d, "hash-object", "-t", "tree", "-w", "--literally", "--stdin"], input=bad + raw,
                   capture_output=True, check=True)
print(r.stdout.decode().strip())
PY
)"
        cm="$(git -C "$d" "${GITC[@]}" commit-tree "$tr" -m crafted)"; run_h "$d" "$cm"; r14+="$RC"
    done
    V_H14=1; [ "$r14" = "22" ] && V_H14=0
    # H15 temporary directory removed
    local tmp="$W/$t.tmp15"; mkdir -p "$tmp"; d="$W/$t.H15"; D="$d.dump"; mkrepo "$d" "$D"; c="$(head_of "$d")"
    run_h "$d" "$c" TMPDIR="$tmp"; local a="$RC"; commit_v2 "$d"; run_h "$d" "$(head_of "$d")" TMPDIR="$tmp"
    V_H15=1; [ "$a$RC" = "01" ] && [ -z "$(ls -A "$tmp")" ] && V_H15=0
    # H16 commit_export --dest checks
    local r16="" e="$W/$t.dest"; mkdir -p "$e"; printf x >"$e/f"; ln -s "$W" "$W/$t.destlink"
    python3 -I "$LIB/commit_export.py" export --repo "$d" --commit "$c" --dest "$e" >/dev/null 2>&1; r16+="$?"
    python3 -I "$LIB/commit_export.py" export --repo "$d" --commit "$c" --dest "$W/$t.destlink" >/dev/null 2>&1; r16+="$?"
    V_H16=1; [ "$r16" = "22" ] && V_H16=0
    # H17 free space: a df reporting 0 available
    local fb="$W/$t.fakebin"; mkdir -p "$fb"; printf '#!/bin/sh\necho "Filesystem 1024-blocks Used Available Capacity Mounted on"\necho "x 1 1 0 100%% /"\n' >"$fb/df"; chmod +x "$fb/df"
    d="$W/$t.H17"; D="$d.dump"; mkrepo "$d" "$D"; c="$(head_of "$d")"; run_h "$d" "$c" PATH="$fb:$PATH"
    V_H17=1; [ "$RC" -eq 2 ] && grep -q "not enough free space" <<<"$OUT" && [ ! -e "$D/self" ] && V_H17=0
    # H18 a submodule whose only local store is .git/modules/<name> (deinit removed its checkout)
    local r18=""
    for v in a b; do
        d="$W/$t.H18$v"; D="$d.dump"; mkrepo "$d" "$D"
        git -C "$d" "${GITC[@]}" submodule -q add "$sr" sub >/dev/null 2>&1; git -C "$d/sub" checkout -q "$s1"
        git -C "$d" "${GITC[@]}" add sub && git -C "$d" "${GITC[@]}" commit -qm sub
        git -C "$d" "${GITC[@]}" submodule -q deinit -f sub >/dev/null 2>&1
        [ -d "$d/.git/modules/sub" ] && [ ! -e "$d/sub/.git" ] || r18+="P"            # precondition
        if [ "$v" = b ]; then printf '[submodule "sub"\n\tpath = sub\n' >"$d/.gitmodules"; git -C "$d" add .gitmodules; git -C "$d" "${GITC[@]}" commit -qm broken; fi
        c="$(head_of "$d")"; run_h "$d" "$c"; r18+="$RC"
        [ "$v" = a ] && [ "$(dumpv "$D" sub)" = "sub v1 unreviewed" ] && r18+="C"
        [ "$v" = b ] && [ ! -e "$D/self" ] && grep -q "cannot read .gitmodules" <<<"$OUT" && r18+="E"
    done
    V_H18=1; [ "$r18" = "0C2E" ] && V_H18=0; R18="$r18"
    # H19 (round-1 review of the structural replacement, finding F1): committed links that leave the export. A host
    # file outside every repository holds HOSTBYTES-<case>; the commit links to it absolutely (esc_abs), by an escaping
    # relative path (esc_rel), and through an in-tree link to an escaping link (esc_chain); keep -> rule.md stays in
    # the tree. The export must hold no host bytes, the escaping links become regular files holding the link text and
    # are reported, and the in-tree link stays a link. Positive control: the host file itself holds the needle.
    local hf="$W/$t.hostfile.txt" rel40 R19=""; printf 'HOSTBYTES-%s\n' "$t" >"$hf"; rel40="$(printf '../%.0s' $(seq 1 40))${hf#/}"
    d="$W/$t.H19"; D="$d.dump"; mkrepo "$d" "$D"
    ln -s "$hf" "$d/esc_abs"; ln -s "$rel40" "$d/esc_rel"; ln -s esc_abs "$d/esc_chain"; ln -s rule.md "$d/keep"
    git -C "$d" add -A; git -C "$d" "${GITC[@]}" commit -qm links; c="$(head_of "$d")"
    [ "$(cat "$d/esc_rel")" = "HOSTBYTES-$t" ] || R19+="P"                         # control needle: the links do reach it
    run_h "$d" "$c"
    V_H19=1; [ "$RC" -eq 0 ] && ! grep -rq "HOSTBYTES" "$D" \
        && grep -qxF "esc_abs F $hf" "$D/links" && grep -qxF "esc_rel F $rel40" "$D/links" \
        && grep -qxF "esc_chain F esc_abs" "$D/links" && grep -qxF "keep L rule.md" "$D/links" \
        && [ "$(dumpv "$D" keepcontent)" = "rule v1" ] \
        && grep -q "NOTE SYMLINK-NEUTRALISED esc_abs" <<<"$OUT" && grep -q "NOTE SYMLINK-NEUTRALISED esc_rel" <<<"$OUT" \
        && grep -q "NOTE SYMLINK-NEUTRALISED esc_chain" <<<"$OUT" && ! grep -q "NEUTRALISED keep" <<<"$OUT" && V_H19=0
    [ "${R19:-}" = "" ] || V_H19=1
    # H19b (finding F4): a committed directory symlink scripts/gates in a consumer commit; the pack path lies below it,
    # so the commit cannot say whether a pack exists: exit 2, never "not applicable" (3), also under --probe.
    d="$W/$t.H19b"; D="$d.dump"; mkrepo "$d" "$D"; mkdir -p "$d/elsewhere"; printf '# pack\n' >"$d/elsewhere/covenant_reviewed_digests.tsv"
    ln -s ../elsewhere "$d/scripts/gates"; git -C "$d" add -A; git -C "$d" "${GITC[@]}" commit -qm gatelink; c="$(head_of "$d")"
    local r19b; OUT="$(bash "$HELPER" --repo "$d" --commit "$c" --canon "$W" 2>&1)"; r19b="$?"
    OUT2="$(bash "$HELPER" --probe --repo "$d" --commit "$c" --canon "$W" 2>&1)"; r19b+="$?"
    V_H19b=1; [ "$r19b" = "22" ] && grep -q "lies below a committed symbolic link" <<<"$OUT" && [ ! -e "$D/self" ] && V_H19b=0
    # H19c (round 2): an ABSOLUTE link whose text names a path INSIDE the export (the lexical and physical checks alone
    # would keep it). The exporter is driven directly so the destination is known in advance. The rule keeps a link
    # only when its text is relative: an absolute one goes stale the moment the export is moved, so it must become a
    # regular file holding its text and be reported. Kills MH14 (absolute check dropped). Control: the committed link
    # text is the destination path the case asserts on.
    d="$W/$t.H19c"; D="$d.dump"; mkrepo "$d" "$D"; local x19c="$W/$t.H19c.exp" o19c r19c=""
    ln -s "$x19c/rule.md" "$d/abs_in"; git -C "$d" add -A; git -C "$d" "${GITC[@]}" commit -qm absin; c="$(head_of "$d")"
    o19c="$(python3 -I "$LIB/commit_export.py" export --repo "$d" --commit "$c" --dest "$x19c" 2>&1)" || r19c+="E"
    [ "$(git -C "$d" cat-file -p "$c:abs_in")" = "$x19c/rule.md" ] || r19c+="P"
    V_H19c=1; [ -z "$r19c" ] && [ -f "$x19c/abs_in" ] && [ ! -L "$x19c/abs_in" ] \
        && [ "$(cat "$x19c/abs_in")" = "$x19c/rule.md" ] && grep -qxF "SYMLINK-NEUTRALISED abs_in" <<<"$o19c" \
        && [ -L "$x19c/lnk" ] && V_H19c=0
}

for f in seam_on_commit.sh commit_export.py; do [ -f "$LIB/$f" ] || { echo "FAIL missing $LIB/$f"; exit 1; }; done
HELPER="$LIB/seam_on_commit.sh"
cases base
for h in H1 H2 H3 H4 H5 H6 H7 H8 H9 H10 H11 H12 H13 H14 H15 H16 H17 H18 H19 H19b H19c; do
    eval "v=\$V_$h"; [ "$v" -eq 0 ] && ok "$h" || bad "$h"
done
echo "INFO H10 exit-code string: $R10 (expected 01344224)"
echo "INFO H18 string: $R18 (expected 0C2E)"

mutant() { # name case-var  file old new [file old new ...]
    local name="$1" cv="$2"; shift 2
    local ml="$W/lib.$name"; mkdir -p "$ml"; cp "$LIB/seam_on_commit.sh" "$LIB/commit_export.py" "$ml/"
    while [ $# -ge 3 ]; do
        python3 -I - "$ml/$1" "$2" "$3" <<'PY' || { bad "$name (plant did not apply: $2)"; return; }
import sys
p, old, new = sys.argv[1:4]
t = open(p, encoding="utf-8").read()
if t.count(old) != 1:
    sys.exit(1)
open(p, "w", encoding="utf-8").write(t.replace(old, new))
PY
        shift 3
    done
    local SAVE="$LIB" SAVEH="$HELPER"; LIB="$ml"; HELPER="$ml/seam_on_commit.sh"
    cases "m.$name"; LIB="$SAVE"; HELPER="$SAVEH"
    local v; eval "v=\$$cv"
    if [ "$v" -ne 0 ]; then ok "$name (killed by ${cv#V_})"; else bad "$name (survived: ${cv#V_} still passes)"; fi
}
P=commit_export.py S=seam_on_commit.sh
mutant MH1-REPLACE-REFS-HONOURED V_H3 \
    $P 'env["GIT_NO_REPLACE_OBJECTS"] = "1"' 'pass' \
    $P '"git", "-C", repo, "--no-replace-objects", *args' '"git", "-C", repo, *args' \
    $P '["git", "-C", repo, "--no-replace-objects", "cat-file", "--batch"]' '["git", "-C", repo, "cat-file", "--batch"]' \
    $S 'git -C "$repo_p" --no-replace-objects ls-tree' 'git -C "$repo_p" ls-tree'
mutant MH2-HASH-CHECK-REMOVED V_H9 $P 'if h.hexdigest() != oid:' 'if False:'
mutant MH3-ENVIRONMENT-PASSED V_H11 $S 'exec env -i "${seam_env[@]}"' 'exec env "${seam_env[@]}"'
mutant MH4-STALE-STORE-IS-NOT-EXPORTED V_H8 $P '            if src is None:
                raise' '            if src is None:
                notes.append(("SUBMODULE-NOT-EXPORTED", sub_path, oid))
                continue
                raise'
mutant MH5-UNSAFE-NAMES-ALLOWED V_H14 $P 'if (not name or name in' 'if False and (not name or name in'
mutant MH6-NO-INDEX V_H12 $S 'git -C "$base/tree" update-index -z --index-info <"$base/index-info"' 'true'
mutant MH7-EXEC-BIT-LOST V_H13 $P 'os.chmod(path, 0o755 if executable else 0o644)' 'os.chmod(path, 0o644)'
mutant MH8-FREE-SPACE-CHECK-REMOVED V_H17 $S '[ -n "$need" ] && [ -n "$avail" ] && [ "$avail" -ge "$need" ] \' 'true \'
mutant MH9-APPLICABILITY-FROM-WORKING-TREE V_H10 $S '[ "$(kind "$PACK_REL")" = absent ]' '[ ! -e "$repo_p/$PACK_REL" ]'
mutant MH10-HOME-DROPPED V_H11 $S '[ -n "${HOME:-}" ] && seam_env+=(HOME="$HOME")' ':'
mutant MH11-SYMLINK-SEAM-ACCEPTED V_H10 $S 'if [ "$(kind "$SEAM_REL")" != blob ]; then' 'if [ "$(kind "$SEAM_REL")" = absent ]; then'
mutant MH12-GITMODULES-ERROR-IGNORED V_H18 $P 'if r.returncode not in (0, 1):' 'if False:'
mutant MH13-LINKS-NOT-CONTAINED V_H19 $P '        contain_links(dest, notes)' '        pass'
mutant MH14-ABSOLUTE-LINK-KEPT V_H19c $P 'if (not target.startswith(b"/")
                        and _inside(os.path.normpath' 'if (True
                        and _inside(os.path.normpath'
mutant MH15-SYMLINK-PARENT-IS-ABSENT V_H19b $P 'kind = "symlink-parent" if kind == "symlink" else "absent"' 'kind = "absent"'
# the round-1 reviewer's surviving mutants, adopted verbatim (§11.4.276(D))
mutant S1-BLIND-COUNTED-AS-PASS V_H10 $S 'if [ "$rc" -eq 0 ]; then' 'if [ "$rc" -eq 0 ] || [ "$rc" -eq 2 ]; then'
mutant S4-GITLINK-NOT-INDEXED V_H7 $P '            gitlinks.append((r, oid))
            entries.append((mode, oid, r))' '            gitlinks.append((r, oid))'
mutant S7-GIT-CONFIG-NOT-CLEARED V_H11 $S 'LC_ALL=C GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null)' 'LC_ALL=C)'
mutant S13-CWD-NOT-THE-EXPORT V_H11 $S '( cd "$base/tree" && exec env -i' '( exec env -i'

echo "test_seam_on_commit: ${pass} pass, ${fail} fail"
[ "$fail" -eq 0 ]
