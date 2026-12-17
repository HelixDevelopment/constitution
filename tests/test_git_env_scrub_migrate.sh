#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# test_git_env_scrub_migrate.sh - tests for scripts/validation/git_env_scrub_migrate.py (CON-653).
#
# Purpose: prove the migration tool turns UNSCRUBBED members of the git-env class into HERMETIC ones as judged
#   by the census itself (scripts/validation/git_env_class_census.py, the oracle; never the tool's own report),
#   that a migrated script really stops following an ambient GIT_DIR (sentinel repository left untouched), that a
#   second run changes nothing, and that the oracle is load-bearing: paired mutations of the tool (a short list,
#   a late insertion point) and of a migrated file (canonical line removed) MUST make the census FAIL.
# Usage: tests/test_git_env_scrub_migrate.sh   (no arguments; no network; writes only under a mktemp sandbox)
# Exit: 0 all checks pass, 1 a check failed, 2 setup could not run.
# Dependencies: bash, python3, git, coreutils. Classification: universal (§11.4.17).
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
TOOL="$REPO/scripts/validation/git_env_scrub_migrate.py"
CENSUS="$REPO/scripts/validation/git_env_class_census.py"
SB="$(mktemp -d "${TMPDIR:-/tmp}/gesm.XXXXXX")" || exit 2
SB="${SB:?mktemp returned nothing}"
case "$SB" in "${TMPDIR:-/tmp}"/gesm.*) ;; *) echo "refusing odd sandbox $SB"; exit 2 ;; esac
trap 'rm -rf -- "${SB:?}"' EXIT
pass=0; fail=0
ok() { pass=$((pass+1)); echo "PASS $1"; }
no() { fail=$((fail+1)); echo "FAIL $1"; }

[ -f "$TOOL" ] || { no "tool exists at scripts/validation/git_env_scrub_migrate.py"; echo "pass=$pass fail=$fail"; exit 1; }

# build a fixture repository: the census reads the canonical list from <root>/scripts/lib/constitution_layout.sh
mk_fixture() {  # $1 = root
  local r="${1:?}"
  mkdir -p "$r/scripts/lib" "$r/config" "$r/x" || return 1
  cp "$REPO/scripts/lib/constitution_layout.sh" "$r/scripts/lib/" || return 1
  printf '# empty exemptions\n' > "$r/config/git_env_class_exemptions.tsv"
  printf '#!/usr/bin/env bash\n# a comment with \xc2\xa7 in it\nset -eu\nmkdir -p "$1" && cd "$1" && git init -q . && git -c user.email=t@example.invalid -c user.name=t commit -q --allow-empty -m probe\n' > "$r/x/w.sh"
  printf '#!/bin/sh\nset -e\ngit rev-parse --show-toplevel\n' > "$r/x/posix.sh"
  printf '#!/usr/bin/env bash\nset -u\nfor _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT; do unset "$_ge_v"; done; unset _ge_v\ngit status >/dev/null\n' > "$r/x/superset.sh"
  printf '#!/usr/bin/env bash\nfor _ge_v in GIT_DIR GIT_WORK_TREE; do unset "$_ge_v"; done; unset _ge_v\ngit log -1 >/dev/null\n' > "$r/x/subset.sh"
  printf '#!/usr/bin/env python3\n"""doc\nstring."""\nfrom __future__ import annotations\nimport subprocess\nsubprocess.run(["git", "status"])\n' > "$r/x/p1.py"
  printf '# -*- coding: utf-8 -*-\nimport subprocess\nsubprocess.run(["git", "init", "q"])\n' > "$r/x/p2.py"
  printf 'import os\nfor _ge_v in ["GIT_DIR"]:\n    os.environ.pop(_ge_v, None)\nos.system("git status")\n' > "$r/x/p3.py"
  printf 'import os as _ge_os\nfor _ge_v in ["GIT_DIR", "GIT_WORK_TREE"]:\n    _ge_os.environ.pop(_ge_v, None)\nos_ = _ge_os\nos_.system("git status")\n' > "$r/x/p4.py"
  printf '#!/usr/bin/env bash\nset -u  # trailing \xc2\xa7 note\nfor _ge_v in %s; do unset "$_ge_v"; done; unset _ge_v\ngit status\n' "$(sed -n 's/^CL_GIT_SCRUB_VARS="\(.*\)"$/\1/p' "$r/scripts/lib/constitution_layout.sh")" > "$r/x/late.sh"
  printf '# shellcheck shell=bash\nlibfn() { git -C "$1" init -q; }\n' > "$r/x/lib.sh"
  printf '#!/usr/bin/env bash\n# shellcheck disable=SC2034  # file-wide only while it precedes every command\n# header\nUNUSED=1\ngit status\n' > "$r/x/hdr.sh"
  printf '"""Module doc\nover two lines."""\nimport subprocess\nsubprocess.run(["git", "status"])\n' > "$r/x/p5.py"
  printf '#!/usr/bin/env bash\nset -u\ngit status\n' > "$r/x/noext"
  printf "import { execFileSync } from 'node:child_process';\nexecFileSync('git', ['status']);\n" > "$r/x/j.mjs"
  printf "#!/usr/bin/env node\nimport { execFileSync } from 'node:child_process';\nexecFileSync('git', ['status']);\n" > "$r/x/j2.mjs"
  ( cd "$r" && git init -q . && git add -A && git -c user.email=t@example.invalid -c user.name=t commit -qm fixture ) || return 1
}
census() {  # $1 = root -> prints status counts line, returns census rc
  python3 "$CENSUS" --root "${1:?}" --exemptions "$1/config/git_env_class_exemptions.tsv" 2>&1 | tail -1
  return "${PIPESTATUS[0]}"
}
paths="x/w.sh x/posix.sh x/superset.sh x/subset.sh x/p1.py x/p2.py x/p3.py x/p4.py x/late.sh x/lib.sh x/hdr.sh x/j.mjs x/j2.mjs x/p5.py x/noext"

# 1. RED baseline: the fixture is UNSCRUBBED
R="$SB/red"; mk_fixture "$R" || { echo "setup failed"; exit 2; }
out="$(census "$R")"; rc=$?
[ "$rc" = 1 ] && echo "$out" | grep -q "unscrubbed=$(echo $paths | wc -w)" && ok "RED: census reports every fixture member unscrubbed before migration ($out)" || no "RED baseline (rc=$rc: $out)"

# 2. GREEN: migrate, census reports every member HERMETIC
G="$SB/green"; mk_fixture "$G" || exit 2
( cd "$G" && python3 "$TOOL" --root "$G" --apply $paths ) >"$SB/apply.out" 2>&1; arc=$?
[ "$arc" = 0 ] && ok "tool --apply exits 0" || { no "tool --apply rc=$arc"; cat "$SB/apply.out"; }
( cd "$G" && git add -A )
out="$(census "$G")"; rc=$?
[ "$rc" = 0 ] && echo "$out" | grep -q 'unscrubbed=0' && ok "GREEN: census exit 0 after migration ($out)" || no "GREEN (rc=$rc: $out)"
[ "$(head -1 "$G/x/lib.sh")" = '# shellcheck shell=bash' ] && ok "lib.sh: shellcheck shell directive stays line 1" || no "lib.sh: shell directive displaced"
d="$(grep -n '^# shellcheck disable' "$G/x/hdr.sh" | cut -d: -f1)"; c="$(grep -n '^for _ge_v in ' "$G/x/hdr.sh" | cut -d: -f1)"
[ -n "$d" ] && [ -n "$c" ] && [ "$d" -lt "$c" ] && ok "hdr.sh: file-wide shellcheck directive still precedes the first command" || no "hdr.sh: directive pushed behind the scrub (d=$d c=$c)"
# extras of a superset list are kept, outside the canonical shape
grep -q '^for _gx_v in GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT; do unset "\$_gx_v"; done; unset _gx_v' "$G/x/superset.sh" \
  && ok "superset list: extra variables kept in a _gx_v loop" || no "superset extras lost"
python3 - "$G/x/p1.py" <<'PY' && ok "p1.py: __future__ import still first statement after docstring" || no "p1.py __future__ placement"
import ast, sys
t = ast.parse(open(sys.argv[1]).read())
assert isinstance(t.body[1], ast.ImportFrom) and t.body[1].module == "__future__"
PY
for f in $paths; do case "$f" in *.sh) bash -n "$G/$f" || no "bash -n $f";; *.py) python3 -m py_compile "$G/$f" || no "py_compile $f";; esac; done
ok "migrated files parse"
python3 - "$G/x/p5.py" <<'PY' && ok "p5.py: docstring without __future__ intact and still the module docstring (block lands after it)" || no "p5.py docstring damaged"
import ast, sys
t = ast.parse(open(sys.argv[1]).read())
assert ast.get_docstring(t) == "Module doc\nover two lines." and t.body[1].lineno > t.body[0].end_lineno
PY
[ "$(head -1 "$G/x/j2.mjs")" = '#!/usr/bin/env node' ] && sed -n 2p "$G/x/j2.mjs" | grep -q '^for (const _ge_v of ' \
  && ok "j2.mjs: JavaScript shebang stays line 1, the scrub block is line 2 (node can still run it)" || no "j2.mjs: shebang displaced"
head -2 "$G/x/noext" | tail -1 | grep -q '^for _ge_v in ' && ok "noext: extensionless shebang file migrated as shell" || no "noext not migrated"
# .inc is outside the census universe (unclassified extension), so it is judged by the tool's own output on an explicit path
printf 'inc_fn() { git -C "$1" status; }\n' > "$SB/lib2.inc"; mkdir -p "$SB/incroot/scripts/lib"; cp "$REPO/scripts/lib/constitution_layout.sh" "$SB/incroot/scripts/lib/"; cp "$SB/lib2.inc" "$SB/incroot/lib2.inc"
( cd "$SB/incroot" && python3 "$TOOL" --root "$SB/incroot" --apply lib2.inc ) >/dev/null 2>&1
grep -q '^for _ge_v in ' "$SB/incroot/lib2.inc" && ok "lib2.inc: shebang-less .inc migrated as shell" || no "lib2.inc not migrated"

# dry run (no --apply) changes nothing and reports the plan; a failing path makes the exit status non-zero
D="$SB/dry"; mk_fixture "$D" || exit 2
b4="$(cd "$D" && cat $paths | sha256sum)"
( cd "$D" && python3 "$TOOL" --root "$D" $paths ) >"$SB/dry.out" 2>&1; drc=$?
a4="$(cd "$D" && cat $paths | sha256sum)"
[ "$b4" = "$a4" ] && [ "$drc" = 0 ] && grep -q '^changed' "$SB/dry.out" && ok "dry run: files byte-identical, plan printed, exit 0" || no "dry run wrote or misreported (rc=$drc)"
( cd "$D" && python3 "$TOOL" --root "$D" --apply x/does_not_exist.sh ) >/dev/null 2>&1; frc=$?
[ "$frc" = 1 ] && ok "missing file -> exit 1" || no "missing file exit was $frc (want 1)"

# 3. idempotence: a second run changes nothing
sum1="$(cd "$G" && cat $paths | sha256sum)"
( cd "$G" && python3 "$TOOL" --root "$G" --apply $paths ) >/dev/null 2>&1
sum2="$(cd "$G" && cat $paths | sha256sum)"
[ "$sum1" = "$sum2" ] && ok "second run is byte-identical" || no "second run changed files"

# 4. behaviour: an ambient GIT_DIR no longer redirects the migrated script's git init
S2="$SB/sentinel"; mkdir -p "$S2" && git -C "$S2" init -q . || exit 2
before="$(find "$S2/.git" -type f | sort | xargs sha256sum | sha256sum)"
GIT_DIR="$S2/.git" bash "$G/x/w.sh" "$SB/target" >/dev/null 2>&1
after="$(find "$S2/.git" -type f | sort | xargs sha256sum | sha256sum)"
[ "$before" = "$after" ] && [ -d "$SB/target/.git" ] && ok "migrated w.sh: sentinel untouched, target repo created" \
  || no "migrated w.sh followed ambient GIT_DIR"
# control: the UNmigrated copy DOES write into the sentinel (proves the probe can see the defect)
S3="$SB/sentinel3"; mkdir -p "$S3" && git -C "$S3" init -q . || exit 2
b3="$(find "$S3/.git" -type f | sort | xargs sha256sum | sha256sum)"
GIT_DIR="$S3/.git" bash "$R/x/w.sh" "$SB/target3" >/dev/null 2>&1
a3="$(find "$S3/.git" -type f | sort | xargs sha256sum | sha256sum)"
[ "$b3" != "$a3" ] && [ ! -d "$SB/target3/.git" ] && ok "control needle: unmigrated w.sh DOES follow ambient GIT_DIR" \
  || no "control needle: unmigrated copy did not reproduce the defect"

# 5. paired mutations: each MUST make the census FAIL
mut() {  # $1 name, $2 sed expression applied to a copy of the tool
  local M="$SB/m_$1"; mk_fixture "$M" || exit 2
  sed "$2" "$TOOL" > "$SB/tool_$1.py"
  cmp -s "$TOOL" "$SB/tool_$1.py" && { no "mutation $1 did not change the tool"; return; }
  ( cd "$M" && python3 "$SB/tool_$1.py" --root "$M" --apply $paths ) >/dev/null 2>&1
  ( cd "$M" && git add -A )
  local o; o="$(census "$M")"; local r=$?
  [ "$r" != 0 ] && ok "mutation $1 killed (census rc=$r)" || no "mutation $1 SURVIVED ($o)"
}
mut shortlist 's/return m.group(1).split()$/return m.group(1).split()[:-1]/'
mut lateshell 's/^SHELL_INSERT_AFTER_SHEBANG = True/SHELL_INSERT_AFTER_SHEBANG = False/'
mut latepy 's/^PY_INSERT_EARLY = True/PY_INSERT_EARLY = False/'
mut noshebang 's/(first.startswith("#!") and re.search(r"\\b(ba|z|k|da)?sh\\b", first))/False/'
mut docinside 's/at = body\[0\].end_lineno$/at = body[0].end_lineno - 1/'
mut seenother 's/^    seen_other = False$/    seen_other = True/'   # reviewer mutant M4
# mutations that the census cannot see: run the mutated tool and judge by observable behaviour
mutb() {  # $1 name, $2 sed expression, $3 check-command evaluated in the mutated sandbox ($M); a PASS of the check = survived
  local M="$SB/mb_$1"; mk_fixture "$M" || exit 2
  sed "$2" "$TOOL" > "$SB/toolb_$1.py"
  cmp -s "$TOOL" "$SB/toolb_$1.py" && { no "mutation $1 did not change the tool"; return; }
  eval "$3"
}
mutb noinc 's/^SHELL_EXT = (".sh", ".bash", ".zsh", ".ksh", ".inc")/SHELL_EXT = (".sh", ".bash", ".zsh", ".ksh")/' \
  'cp "$SB/lib2.inc" "$M/lib2.inc"; ( cd "$M" && python3 "$SB/toolb_noinc.py" --root "$M" --apply lib2.inc ) >/dev/null 2>&1
   grep -q "^for _ge_v in " "$M/lib2.inc" && no "mutation noinc SURVIVED" || ok "mutation noinc killed (.inc no longer migrated)"'
mutb jsshebang 's/^    at = 1 if lines and lines\[0\].startswith("#!") else 0$/    at = 0/' \
  '( cd "$M" && python3 "$SB/toolb_jsshebang.py" --root "$M" --apply x/j2.mjs ) >/dev/null 2>&1
   [ "$(head -1 "$M/x/j2.mjs")" = "#!/usr/bin/env node" ] && no "mutation jsshebang SURVIVED (reviewer mutant M7)" || ok "mutation jsshebang killed (reviewer mutant M7: block above the shebang)"'
mutb dropextras 's/extras = \[w for w in dict.fromkeys(have) if w not in words\]/extras = []/' \
  '( cd "$M" && python3 "$SB/toolb_dropextras.py" --root "$M" --apply x/superset.sh ) >/dev/null 2>&1
   grep -q "^for _gx_v in GIT_CONFIG_PARAMETERS" "$M/x/superset.sh" && no "mutation dropextras SURVIVED (reviewer mutant M8)" || ok "mutation dropextras killed (reviewer mutant M8: superset extras lost)"'
mutb pyidem 's/if lines\[i:i + 3\] == block:/if False:/' \
  '( cd "$M" && python3 "$SB/toolb_pyidem.py" --root "$M" --apply x/p2.py ) >/dev/null 2>&1; h1="$(sha256sum < "$M/x/p2.py")"
   ( cd "$M" && python3 "$SB/toolb_pyidem.py" --root "$M" --apply x/p2.py ) >/dev/null 2>&1; h2="$(sha256sum < "$M/x/p2.py")"
   [ "$h1" != "$h2" ] && ok "mutation pyidem killed (reviewer mutant M3: a second run changed the file)" || no "mutation pyidem SURVIVED (reviewer mutant M3)"'
mutb dryapply 's/^    apply = False$/    apply = True/' \
  'b="$(cd "$M" && cat $paths | sha256sum)"; ( cd "$M" && python3 "$SB/toolb_dryapply.py" --root "$M" $paths ) >/dev/null 2>&1
   a="$(cd "$M" && cat $paths | sha256sum)"; [ "$b" != "$a" ] && ok "mutation dryapply killed (dry run wrote files)" || no "mutation dryapply SURVIVED"'
mutb exitzero 's/    return 1 if bad else 0/    return 0/' \
  '( cd "$M" && python3 "$SB/toolb_exitzero.py" --root "$M" --apply x/does_not_exist.sh ) >/dev/null 2>&1; r=$?
   [ "$r" = 0 ] && ok "mutation exitzero killed (failure exit status lost; the missing-file check sees rc 0)" || no "mutation exitzero SURVIVED"'
# mutation of a migrated FILE: remove the canonical line from one member
M="$SB/m_rmline"; mk_fixture "$M" || exit 2
( cd "$M" && python3 "$TOOL" --root "$M" --apply $paths ) >/dev/null 2>&1
sed -i '/^for _ge_v in /d' "$M/x/posix.sh"; ( cd "$M" && git add -A )
o="$(census "$M")"; r=$?
[ "$r" != 0 ] && ok "removing the line from one migrated file is caught (rc=$r)" || no "line removal SURVIVED ($o)"

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
