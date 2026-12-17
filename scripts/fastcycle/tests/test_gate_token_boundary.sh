#!/usr/bin/env bash
# R5-08 + review of 91356a6a (F3): every CM-* tokenizer follows the one boundary rule of
# scripts/lib/gate_name_boundary.sh on BOTH sides and at a printf escape (`\t`, `\n`, `\r`). Tokenizers:
# gate_audit.py, plan_struct_check.py, generate_status_summary.py and the check extractor / name lookup of
# cm_no_gate_lost_on_hook_disconnect.sh (gate_ledger.sh has its own suites). Each case is compared with the
# library's own gate_name_ere run through grep -E, so a copy of the rule that drifts fails here.
# gate_audit's wrapped-line join never reaches into a following CM- name.
set -uo pipefail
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
    "other escape": "a\\qCM-AB", "escape letter without backslash": "tCM-AB",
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
exit "$rc"
