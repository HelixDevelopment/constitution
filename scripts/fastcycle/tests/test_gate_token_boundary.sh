#!/usr/bin/env bash
# R5-08 + review of 91356a6a (F3): every CM-* tokenizer follows the one boundary rule of
# scripts/lib/gate_name_boundary.sh on BOTH sides and at a printf escape (`\t`, `\n`, `\r`). Tokenizers:
# gate_audit.py, plan_struct_check.py, generate_status_summary.py and the check extractor / name lookup of
# cm_no_gate_lost_on_hook_disconnect.sh (gate_ledger.sh has its own suites). Each case is compared with the
# library's own gate_name_ere run through grep -E, so a copy of the rule that drifts fails here.
# gate_audit's wrapped-line join never reaches into a following CM- name.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
R="$(cd "$(dirname "$0")/../../.." && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/gate_tok.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
rc=0
python3 - "$R" <<'PY' || rc=1
import importlib.util, subprocess, sys
R = sys.argv[1]
def load(rel, name):
    sys.path.insert(0, R + "/" + rel.rsplit("/", 1)[0])
    spec = importlib.util.spec_from_file_location(name, R + "/" + rel)
    m = importlib.util.module_from_spec(spec); sys.modules[name] = m; spec.loader.exec_module(m); return m
ga = load("scripts/fastcycle/gates/gate_audit.py", "ga")
ps = load("scripts/fastcycle/verify/plan_struct_check.py", "ps")
gs = load("scripts/testing/generate_status_summary.py", "gs")
TOKENIZERS = {
    "gate_audit": lambda t: set(ga.extract_corpus_token_counts(t)),
    "plan_struct_check": lambda t: set(ps.extract_cm_tokens(t)),
    "generate_status_summary": lambda t: set(gs.GATE_RE.findall(t)),
}
def library_says(text, name):
    p = subprocess.run(["bash", "-c", '. "$1/scripts/lib/gate_name_boundary.sh"; grep -qE -- "$(gate_name_ere "$2")"',
                        "x", R, name], input=text + "\n", text=True)
    assert p.returncode in (0, 1), p.returncode
    return p.returncode == 0
fails = 0
def check(label, got, want):
    global fails
    if got == want: print("ok   " + label)
    else: fails += 1; print("NOT ok %s: got %r want %r" % (label, got, want))
N = "CM-AB"
FOUND = {  # label -> text in which CM-AB IS a name
    "plain": "x CM-AB y", "line start/end": "CM-AB", "parens": "(CM-AB)", "comma": "CM-AB,CM-AB.",
    "escape \\t": "printf 'WV-001\\tCM-AB\\t'", "escape \\n": "a\\nCM-AB b", "escape \\r": "a\\rCM-AB b",
    "equals/quote": "GATE=\"CM-AB\"",
}
NOT_FOUND = {  # label -> text in which CM-AB is NOT a name
    "left letter": "XCM-AB", "left lower": "xCM-AB", "left underscore": "_CM-AB", "left dash": "PRE-CM-AB",
    "left digit": "1CM-AB", "right lower": "CM-ABx", "right underscore": "CM-AB_v2", "right dash-name": "CM-AB-x",
    "right double dash": "CM-AB--x", "other escape": "a\\qCM-AB", "escape letter without backslash": "tCM-AB",
}
for label, text in list(FOUND.items()) + list(NOT_FOUND.items()):
    want = label in FOUND
    check("library: " + label, library_says(text, N), want)
    for tname, fn in TOKENIZERS.items():
        got = fn(text)
        check("%s: %s" % (tname, label), (N in got) if want else sorted(got), True if want else [])
check("gate_audit wrap rejoined", set(ga.extract_corpus_token_counts("# CM-AF-RECENTS-\n# CLEAR-ALL x")), {"CM-AF-RECENTS-CLEAR-ALL"})
check("gate_audit no join into a CM- name", set(ga.extract_corpus_token_counts("# CM-A-\n# CM-B")), {"CM-A", "CM-B"})
sys.exit(1 if fails else 0)
PY

# cm_no_gate_lost_on_hook_disconnect.sh: the extractor (hook side) and the lookup (script side)
nolost() { # nolost <label> <want-rc> <hook line> <script line>
    local d="$TMP/n" out got
    mkdir -p "$d/scripts/hooks"
    printf '#!/bin/sh\n%s\n' "$3" > "$d/scripts/hooks/pre-push"
    printf '#!/bin/sh\n%s\n' "$4" > "$d/scripts/commit-push-all.sh"
    out="$(bash "$R/scripts/gates/cm_no_gate_lost_on_hook_disconnect.sh" --root "$d" 2>&1)"; got=$?
    if [ "$got" = "$2" ]; then echo "ok   no_gate_lost: $1"
    else echo "NOT ok no_gate_lost: $1: exit $got want $2: $(printf '%s' "$out" | tr '\n' ' ' | cut -c1-300)"; rc=1; fi
}
nolost "name run by the script" 0 'gate CM-AB' 'gate CM-AB'
nolost "lost name" 1 'gate CM-AB' 'gate CM-CD'
nolost "right boundary: only a longer name runs" 1 'gate CM-AB' 'gate CM-AB-LONG'
nolost "right boundary: only a suffixed name runs" 1 'gate CM-AB' 'gate CM-AB_v2'
nolost "left boundary: only a prefixed name runs" 1 'gate CM-AB' 'gate PRE-CM-AB'
nolost "deferral of a longer name is not a deferral" 1 'gate CM-AB' '# DEFERRED: CM-AB-LONG -> tag gate'
nolost "deferral by name" 0 'gate CM-AB' '# DEFERRED: CM-AB -> tag gate'
nolost "escape before the name, hook side" 1 "printf 'x\\tCM-AB\\n'" 'true'
nolost "escape before the name, script side" 0 'gate CM-AB' "printf 'x\\tCM-AB\\n'"
nolost "glued on the left in the hook is no check" 0 'echo xCM-AB' 'true'
nolost "glued on the right in the hook is no check" 0 'echo CM-AB_c' 'true'
# round 7 (review r6 N4/N5): script PATHS are matched as path tokens, and the bash CM- name boundary does not depend on the locale
nolost "path: only check.sh.disabled runs" 1 'bash scripts/gates/check.sh' 'bash scripts/gates/check.sh.disabled'
nolost "path: only a deeper prefix runs" 1 'bash scripts/gates/check.sh' 'bash constitution/scripts/gates/check.sh'
nolost "path: only pre_run_tests.sh runs" 1 './run_tests.sh' 'bash ci/pre_run_tests.sh'
nolost "path: only a.sh.bak runs" 1 'bash gates/a.sh' 'bash gates/a.sh.bak'
nolost "path: the same path runs" 0 'bash scripts/gates/check.sh' 'bash scripts/gates/check.sh'
nolost "path: run through a variable root" 0 'bash scripts/gates/check.sh' 'bash "$ROOT"/scripts/gates/check.sh'
nolost "path: run through ./" 0 'bash scripts/gates/check.sh' 'bash ./scripts/gates/check.sh'
nolost "path: followed by a semicolon" 0 'bash scripts/gates/check.sh' 'bash scripts/gates/check.sh; true'
nolost "path: followed by a full stop in prose" 0 'bash scripts/gates/check.sh' 'echo run scripts/gates/check.sh. now'
# review gm_s1 G2: a path written behind the repository root is the SAME repo-relative check (510 tracked scripts use "$ROOT/scripts/..."),
# in the stage script AND in the hook; a LITERAL directory before it (constitution/, ~/) is another file.
nolost "path: \"\$ROOT/...\" in the script" 0 'bash scripts/gates/check.sh' 'bash "$ROOT/scripts/gates/check.sh"'
nolost "path: \$ROOT/... unquoted in the script" 0 'bash scripts/gates/check.sh' 'bash $ROOT/scripts/gates/check.sh'
nolost "path: \"\${ROOT}/...\" in the script" 0 'bash scripts/gates/check.sh' 'bash "${ROOT}/scripts/gates/check.sh"'
nolost "path: \"\$ROOT\"/... in the script" 0 'bash scripts/gates/check.sh' 'bash "$ROOT"/scripts/gates/check.sh'
nolost "path: \"\$(git rev-parse --show-toplevel)/...\" in the script" 0 'bash scripts/gates/check.sh' 'bash "$(git rev-parse --show-toplevel)/scripts/gates/check.sh"'
nolost "path: \$(pwd)/... in the script" 0 'bash scripts/gates/check.sh' 'bash $(pwd)/scripts/gates/check.sh'
# review gm_s4 F34-M: the `./` fold after each root form (one case per form), and the control that other/./ is another file
nolost "path: \$ROOT/./... (variable root, then ./)" 0 'bash scripts/gates/check.sh' 'bash $ROOT/./scripts/gates/check.sh'
nolost "path: \"\$(git rev-parse --show-toplevel)/./...\" (then ./)" 0 'bash scripts/gates/check.sh' 'bash "$(git rev-parse --show-toplevel)/./scripts/gates/check.sh"'
nolost "path: \$(pwd)/./... (then ./)" 0 'bash scripts/gates/check.sh' 'bash $(pwd)/./scripts/gates/check.sh'
nolost "path: \$(pwd)/other/./... is another file" 1 'bash scripts/gates/check.sh' 'bash $(pwd)/other/./scripts/gates/check.sh'
nolost "path: \"\$ROOT/run_tests.sh\" for ./run_tests.sh" 0 './run_tests.sh' 'bash "$ROOT/run_tests.sh"'
nolost "path: python through \"\$ROOT/...\"" 0 'python3 scripts/gates/check.py' 'python3 "$ROOT/scripts/gates/check.py"'
nolost "path, hook side: \"\$ROOT/...\" in the hook, plain in the script" 0 'bash "$ROOT/scripts/gates/check.sh"' 'bash scripts/gates/check.sh'
# round 3 (review gm_s2): path boundaries, `../`, comments
nolost "X1: checkXsh is not check.sh" 1 'bash scripts/gates/check.sh' 'bash scripts/gates/checkXsh'
nolost "X2: a hook ../ path is not the in-root path" 1 'bash "$ROOT/../scripts/x.sh"' 'bash scripts/x.sh'
nolost "X2b: a hook ./ path is the in-root path" 0 'bash ./scripts/x.sh' 'bash scripts/x.sh'
nolost "L13: ../scripts/x.sh in the script is not ./scripts/x.sh" 1 'bash ./scripts/x.sh' 'bash ../scripts/x.sh'
nolost "X10: a whole-line hook comment names no check" 0 '# gate CM-AB' 'true'
nolost "trailing comment in the hook names no check" 0 'true # gate CM-AB' 'true'
nolost "trailing comment in the script is no run" 1 'gate CM-AB' 'true # gate CM-AB'
nolost "trailing comment in the script is no run (path)" 1 'bash scripts/gates/check.sh' 'true # bash scripts/gates/check.sh'
nolost "a # inside quotes is not a comment" 0 'gate CM-AB' 'echo "a #b"; gate CM-AB'
nolost "a \$# is not a comment" 0 'gate CM-AB' 'n=$#; gate CM-AB'
nolost "path, hook side: \${ROOT}/... in the hook, \"\$ROOT/...\" in the script" 0 'bash ${ROOT}/scripts/gates/check.sh' 'bash "$ROOT/scripts/gates/check.sh"'
nolost "path: ~/scripts/... is another file" 1 'bash scripts/gates/check.sh' 'bash ~/scripts/gates/check.sh'
nolost "path: \"\$ROOT/constitution/scripts/...\" is another file" 1 'bash scripts/gates/check.sh' 'bash "$ROOT/constitution/scripts/gates/check.sh"'
nolost "path: \"\$ROOT/scripts/....sh.disabled\" is another file" 1 'bash scripts/gates/check.sh' 'bash "$ROOT/scripts/gates/check.sh.disabled"'
nolost "path: \$(dirname \"\$0\")/gates/... names no repo-relative path" 1 'bash scripts/gates/check.sh' 'bash "$(dirname "$0")/gates/check.sh"'
nolost "path: a lost check behind \"\$ROOT/\" in the hook is still lost" 1 'bash "$ROOT/scripts/gates/check.sh"' 'true'
# locale: the same non-ASCII neighbour must give the same answer under en_US.UTF-8 and C (a name touched by a letter is not that name)
for loc in C C.UTF-8 en_US.UTF-8; do
    for txt in "éCM-AB" "CM-ABé" "ÉCM-AB"; do
        got="$(printf '%s\n' "$txt" | LC_ALL="$loc" bash -c '. "$1/scripts/lib/gate_name_boundary.sh"; LC_ALL=C grep -qE -- "$(gate_name_ere CM-AB)"; echo $?' x "$R")"
        if [ "$got" = 0 ]; then echo "ok   locale $loc: '$txt' holds CM-AB (byte boundary)"; else echo "NOT ok locale $loc: '$txt' does not hold CM-AB (got $got)"; rc=1; fi
    done
done
nolost_loc() { # the gate itself under each locale
    local loc d="$TMP/nl"; mkdir -p "$d/scripts/hooks"
    printf '#!/bin/sh\ngate CM-AB\n' > "$d/scripts/hooks/pre-push"; printf '#!/bin/sh\ngate éCM-AB\n' > "$d/scripts/commit-push-all.sh"
    for loc in C C.UTF-8 en_US.UTF-8; do
        LC_ALL="$loc" bash "$R/scripts/gates/cm_no_gate_lost_on_hook_disconnect.sh" --root "$d" >/dev/null 2>&1; got=$?
        if [ "$got" = 0 ]; then echo "ok   no_gate_lost under $loc: a non-ASCII left neighbour is a boundary"; else echo "NOT ok no_gate_lost under $loc: exit $got"; rc=1; fi
    done
}
nolost_loc
# G3 (review gm_s1): the HOOK-side extraction is locale independent too: `éCM-AB` in the hook is no check under C, so a lost check
# is reported (or not) the same under every locale. Hook `gate éCM-AB gate CM-CD`: by bytes `é` is a boundary, so CM-AB is a check too;
# both CM-AB and CM-CD are lost (exit 1) under every locale.
nolost_hook_loc() {
    local loc d="$TMP/nh"; mkdir -p "$d/scripts/hooks"
    printf '#!/bin/sh\ngate éCM-AB gate CM-CD\n' > "$d/scripts/hooks/pre-push"; printf '#!/bin/sh\ntrue\n' > "$d/scripts/commit-push-all.sh"
    for loc in C C.UTF-8 en_US.UTF-8; do
        out="$(LC_ALL="$loc" bash "$R/scripts/gates/cm_no_gate_lost_on_hook_disconnect.sh" --root "$d" 2>&1)"; got=$?
        # CM-CD is lost under every locale; éCM-AB must not be reported (as a bytes-boundary name it IS CM-AB: reported as lost too)
        if [ "$got" = 1 ] && grep -q "'CM-AB'" <<<"$out" && grep -q "'CM-CD'" <<<"$out"; then echo "ok   no_gate_lost hook side under $loc: éCM-AB and CM-CD both reported lost"
        else echo "NOT ok no_gate_lost hook side under $loc: exit $got: $(tr '\n' ' ' <<<"$out" | cut -c1-300)"; rc=1; fi
    done
}
nolost_hook_loc
# G4 (review gm_s1, kills NG1: the script-side PATH lookup without LC_ALL=C): a non-ASCII letter before the path is a boundary by bytes
nolost_path_loc() {
    local loc d="$TMP/np"; mkdir -p "$d/scripts/hooks"
    printf '#!/bin/sh\nbash scripts/gates/check.sh\n' > "$d/scripts/hooks/pre-push"; printf '#!/bin/sh\nbash éscripts/gates/check.sh\n' > "$d/scripts/commit-push-all.sh"
    for loc in C C.UTF-8 en_US.UTF-8; do
        LC_ALL="$loc" bash "$R/scripts/gates/cm_no_gate_lost_on_hook_disconnect.sh" --root "$d" >/dev/null 2>&1; got=$?
        if [ "$got" = 0 ]; then echo "ok   no_gate_lost path under $loc: a non-ASCII left neighbour of a path is a boundary"; else echo "NOT ok no_gate_lost path under $loc: exit $got"; rc=1; fi
    done
}
nolost_path_loc
# status summary: CM-AB is not named by CM-AB--x
python3 - "$R" <<'PY' || rc=1
import importlib.util, sys
R = sys.argv[1]
spec = importlib.util.spec_from_file_location("gs2", R + "/scripts/testing/generate_status_summary.py")
m = importlib.util.module_from_spec(spec); sys.modules["gs2"] = m; spec.loader.exec_module(m)
bad = 0
for text, want in (("CM-AB--x", []), ("CM-AB_x", []), ("see CM-AB-- here", []), ("CM-AB, CM-CD", ["CM-AB", "CM-CD"])):
    got = m.GATE_RE.findall(text)
    if got != want: bad += 1; print("NOT ok status-summary %r: got %r want %r" % (text, got, want))
    else: print("ok   status-summary %r" % text)
sys.exit(1 if bad else 0)
PY
exit $rc
