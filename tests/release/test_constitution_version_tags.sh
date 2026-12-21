#!/usr/bin/env bash
# test_constitution_version_tags.sh — F3 (r3 review): both readers of "this constitution's version"
# (scripts/constitution_ext/ext_engine.py::constitution_version and wiring_ledger.py::constitution_version)
# MUST report the newest reachable RELEASE tag helixconstitution-v<REL> when the nearest tag is a
# pre-release (helixconstitution-v<REL>-pre-<N>), instead of UNKNOWN (None / "unknown").
# Hermetic: a fixture repo under a mktemp root; no network; HOME is never reassigned.
# Usage: bash tests/release/test_constitution_version_tags.sh   (exit 0 = all PASS)
# Env:   EXT_OVERRIDE=<dir>  read ext_engine.py and wiring_ledger.py from <dir> (mutation runs).
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="${EXT_OVERRIDE:-$HERE/../../scripts/constitution_ext}"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
PASS=0; FAIL=0
ok(){ PASS=$((PASS+1)); echo "PASS $1"; }
no(){ FAIL=$((FAIL+1)); echo "FAIL $1 — $2"; }
g(){ git -C "$T/r" -c user.name=t -c user.email=t@t -c commit.gpgsign=false -c tag.gpgsign=false "$@" >/dev/null 2>&1; }
mkdir -p "$T/r"; git -C "$T/r" init -q -b main
for n in 1 2 3; do echo $n >"$T/r/f"; g add f; g commit -qm c$n
  case $n in 1) g tag helixconstitution-v73.8;; 2) g tag helixconstitution-v74-pre-1;; 3) g tag helixconstitution-v74-pre-2;; esac; done
q(){ # $1 module, $2 repo -> printed value
  python3 -I - "$SRC" "$1" "$2" <<'PY'
import importlib.util, sys
src, mod, repo = sys.argv[1:4]
s = importlib.util.spec_from_file_location(mod, f"{src}/{mod}.py"); m = importlib.util.module_from_spec(s)
sys.modules[mod] = m; s.loader.exec_module(m)
print(repr(m.constitution_version(repo)))
PY
}
# control needle: on a release-tagged commit both readers already see the release (instrument can see)
g checkout -q helixconstitution-v73.8
v="$(q ext_engine "$T/r")"; [ "$v" = "'73.8'" ] && ok "K1 ext_engine on v73.8 -> 73.8 (control needle)" || no K1 "got $v"
v="$(q wiring_ledger "$T/r")"; [ "$v" = "'73.8'" ] && ok "K2 wiring_ledger on v73.8 -> 73.8 (control needle)" || no K2 "got $v"
g checkout -q main
v="$(q ext_engine "$T/r")"; [ "$v" = "'73.8'" ] && ok "F3a ext_engine on v74-pre-2 -> newest release 73.8" || no F3a "got $v"
v="$(q wiring_ledger "$T/r")"; [ "$v" = "'73.8'" ] && ok "F3b wiring_ledger on v74-pre-2 -> newest release 73.8" || no F3b "got $v"
# a later release tag on HEAD wins over the pre tags
g tag helixconstitution-v74
v="$(q ext_engine "$T/r")"; [ "$v" = "'74'" ] && ok "F3c ext_engine with v74 at HEAD -> 74" || no F3c "got $v"
v="$(q wiring_ledger "$T/r")"; [ "$v" = "'74'" ] && ok "F3d wiring_ledger with v74 at HEAD -> 74" || no F3d "got $v"
# no release tag reachable at all: still the honest UNKNOWN value, never a pre id
mkdir -p "$T/p"; git -C "$T/p" init -q -b main; echo x >"$T/p/f"
git -C "$T/p" -c user.name=t -c user.email=t@t -c commit.gpgsign=false add f >/dev/null; git -C "$T/p" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -qm c >/dev/null
git -C "$T/p" -c tag.gpgsign=false tag helixconstitution-v74-pre-1
v="$(q ext_engine "$T/p")"; [ "$v" = "None" ] && ok "F3e ext_engine with only a pre tag -> None" || no F3e "got $v"
v="$(q wiring_ledger "$T/p")"; [ "$v" = "'unknown'" ] && ok "F3f wiring_ledger with only a pre tag -> unknown" || no F3f "got $v"
# the UNKNOWN message names the release form, not "no helixconstitution-v* tag" (a pre tag IS such a tag)
grep -q 'no release tag helixconstitution-v<REL> reachable' "$SRC/ext_engine.py" && ok "F3g UNKNOWN message names the release form" || no F3g "message not updated"
echo "total: PASS=$PASS FAIL=$FAIL"; [ "$FAIL" -eq 0 ]
