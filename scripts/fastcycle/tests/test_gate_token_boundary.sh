#!/usr/bin/env bash
# R5-08: the CM-* tokenizers of gate_audit.py, plan_struct_check.py and generate_status_summary.py share the left
# boundary of scripts/lib/gate_name_boundary.sh, and gate_audit's wrapped-line join never reaches into a following
# CM- name. Needles: a plain name must be found (positive control), a glued name must not.
set -uo pipefail
R="$(cd "$(dirname "$0")/../../.." && pwd)"
python3 - "$R" <<'PY'
import importlib.util, re, sys
R = sys.argv[1]
def load(rel, name):
    sys.path.insert(0, R + "/" + rel.rsplit("/", 1)[0])
    spec = importlib.util.spec_from_file_location(name, R + "/" + rel)
    m = importlib.util.module_from_spec(spec); sys.modules[name] = m; spec.loader.exec_module(m); return m
ga = load("scripts/fastcycle/gates/gate_audit.py", "ga")
ps = load("scripts/fastcycle/verify/plan_struct_check.py", "ps")
gs = load("scripts/testing/generate_status_summary.py", "gs")
TEXT = "XCM-A1 xCM-B1 _CM-C1 PRE-CM-D1 CM-OK-ONE (CM-OK-TWO)"
WANT = {"CM-OK-ONE", "CM-OK-TWO"}
fails = 0
def check(label, got, want):
    global fails
    if got == want: print("ok   " + label)
    else: fails += 1; print("NOT ok %s: got %r want %r" % (label, got, want))
check("gate_audit boundary", set(ga.extract_corpus_token_counts(TEXT)), WANT)
check("plan_struct_check boundary", set(ps.extract_cm_tokens(TEXT)), WANT)
check("generate_status_summary boundary", set(gs.GATE_RE.findall(TEXT)), WANT)
check("generate_status_summary trailing", gs.GATE_RE.findall("CM-AB_c CM-AB-x"), [])
check("gate_audit wrap rejoined", set(ga.extract_corpus_token_counts("# CM-AF-RECENTS-\n# CLEAR-ALL x")), {"CM-AF-RECENTS-CLEAR-ALL"})
check("gate_audit no join into a CM- name", set(ga.extract_corpus_token_counts("# CM-A-\n# CM-B")), {"CM-A", "CM-B"})
sys.exit(1 if fails else 0)
PY
