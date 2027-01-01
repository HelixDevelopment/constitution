#!/usr/bin/env bash
# scripts/custody/guards/con496_pr_delivery_declared_live.sh
#
# Purpose : LIVE regression guard for CON-496 — this repository had to DECLARE
#           pull-request delivery (§11.4.297(A)) by a recorded operator decision
#           (2026-11-16): a tracked `config/delivery.conf` with `mode=pr` and
#           every §11.4.297(A) key. Without the declaration §11.4.288 applies as
#           written (direct landing), so the defect is the declaration's
#           absence or a value that re-declares `direct`. The guard reads the
#           declaration it is handed with the same `key=value` grammar the
#           account-name gate reads (scripts/gates/cm_pr_delivery_account_name_free.sh),
#           and grades it.
#           Host-only, source-class evidence: a Task whose acceptance is the
#           content of one DATA file (§11.4.226(1)).
#
#           Assertions: every required key is present and non-empty where the
#           rule needs a value (A0..), `mode` is exactly `pr`, `landing_form`
#           is in {ff-only, merge-commit}, `merger` in {author-agent, human},
#           `direct_push_guard` in {off, expected, enforced}, `pr_reviewers`
#           holds at least one account.
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             E0  identity needle: the artifact carries >= 10 key=value lines, so
#                 it is a declaration file and not an empty or foreign file;
#             N0  instrument needle: the known-present key `base` is read back
#                 (a reader that sees nothing cannot certify an absence);
#             N1  negative needle: the fabricated key `no_such_key` reads back
#                 as absent (the reader is not matching everything);
#             N2  determinism: two parses agree (§11.4.50).
# Usage   : con496_pr_delivery_declared_live.sh [--artifact <delivery.conf>]
#           --artifact  the declaration under test; default: this repository's
#                       config/delivery.conf.
# Inputs  : the artifact; python3 (3.9+).
# Outputs : PASS/FAIL line per assertion and a final VERDICT: line.
# Exit    : 0 pass | 1 an assertion failed | 2 artifact absent/unreadable or
#           python3 missing.
# Side-effects: none (read-only; no temporary files).
# Deps    : bash, python3.
# Cross-refs: CON-496; config/delivery.conf; docs/guides/pr_delivery_landing_guide.md;
#           docs/scripts/con496_pr_delivery_declared_live.md (§11.4.18 guide);
#           §11.4.297(A), §11.4.288, §11.4.115(F), §11.4.50, §11.4.273.
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value and it is a parameter.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ARTIFACT="$(cd "$HERE/../../.." && pwd)/config/delivery.conf"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,40p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing"; exit 2; }

python3 -I - "$ARTIFACT" <<'PY'
import re
import sys

path = sys.argv[1]
try:
    with open(path, encoding="utf-8", errors="strict") as handle:
        text = handle.read()
except (OSError, UnicodeDecodeError) as exc:
    print("VERDICT: FAIL cannot read the artifact as text: %s" % exc)
    raise SystemExit(2)

pass_n = 0
fail_n = 0


def ok(case):
    global pass_n
    pass_n += 1
    print("PASS %s" % case)


def bad(case, why):
    global fail_n
    fail_n += 1
    print("FAIL %s | %s" % (case, why))


def parse(body):
    kv = {}
    for raw in body.splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        m = re.match(r"^([a-z_][a-z0-9_]*)=(.*)$", line)
        if m:
            kv[m.group(1)] = m.group(2).strip()
    return kv


kv = parse(text)

if len(kv) >= 10:
    ok("E0: identity needle -- the artifact carries %s key=value lines, so it is a declaration file" % ("at least 10"))
else:
    bad("E0: the artifact carries %d key=value line(s), fewer than 10" % len(kv), "not a delivery declaration")

if "base" in kv:
    ok("N0: instrument needle -- the known-present key `base` is read back")
else:
    bad("N0: the known-present key `base` is not read back", "a reader that sees nothing cannot certify an absence")

if "no_such_key" not in kv:
    ok("N1: negative needle -- the fabricated key `no_such_key` reads back as absent")
else:
    bad("N1: the fabricated key reads back as present", "the reader matches everything")

# §11.4.297(A): every declaration key named by the rule. Value-less keys are
# legal for the list/path keys that may be empty by decision.
required_nonempty = ["mode", "base", "pr_remote", "branch_prefix", "pr_reviewers",
                     "landing_form", "merger", "protected_branches",
                     "direct_push_guard", "shared_single_files", "evidence_dir",
                     "merge_window_hours"]
required_present = ["tool_written_paths"]
for key in required_nonempty:
    if kv.get(key, ""):
        ok("A0: key %s is declared" % key)
    else:
        bad("A0: key %s is missing or empty" % key, "§11.4.297(A) names it as part of the declaration")
for key in required_present:
    if key in kv:
        ok("A0: key %s is declared (may be empty by decision)" % key)
    else:
        bad("A0: key %s is missing" % key, "§11.4.297(A) names it as part of the declaration")

mode = kv.get("mode", "")
if mode == "pr":
    ok("A1: mode is exactly `pr` -- pull-request delivery is declared")
else:
    bad("A1: mode is %r, not `pr`" % mode, "the repository has not declared pull-request delivery; §11.4.288 direct landing applies")

lf = kv.get("landing_form", "")
if lf in ("ff-only", "merge-commit"):
    ok("A2: landing_form is in the closed set")
else:
    bad("A2: landing_form %r is not ff-only or merge-commit" % lf, "§11.4.297(A) closed set")

mg = kv.get("merger", "")
if mg in ("author-agent", "human"):
    ok("A3: merger is in the closed set")
else:
    bad("A3: merger %r is not author-agent or human" % mg, "§11.4.297(A) closed set")

dg = kv.get("direct_push_guard", "")
if dg in ("off", "expected", "enforced"):
    ok("A4: direct_push_guard is in the closed set")
else:
    bad("A4: direct_push_guard %r is not off, expected or enforced" % dg, "§11.4.297(A) closed set")

revs = [r for r in kv.get("pr_reviewers", "").split(",") if r.strip()]
if revs:
    ok("A5: pr_reviewers lists at least one account")
else:
    bad("A5: pr_reviewers is empty", "§11.4.297(D): the reviewer list is never empty")

if parse(text) == kv:
    ok("N2: the observation is repeatable (two parses agree)")
else:
    bad("N2: two parses disagree", "a verdict that moves is not a verdict (§11.4.50)")

print("")
if fail_n == 0:
    print("VERDICT: PASS (%d assertions; the pull-request delivery declaration was graded)" % pass_n)
    raise SystemExit(0)
print("VERDICT: FAIL (%d of %d assertions failed)" % (fail_n, pass_n + fail_n))
raise SystemExit(1)
PY
exit $?
