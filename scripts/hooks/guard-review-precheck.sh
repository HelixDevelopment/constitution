#!/usr/bin/env bash
# scripts/hooks/guard-review-precheck.sh -- PreToolUse guard: a REVIEWER dispatch must cite a green
# mechanical receipt for the head it is about to review (WP-S3 seam (b), review-speed plan v3).
#
# STATUS: SHIPPED, NOT REGISTERED. Registering a hook is an operator decision (D7 of the plan: after one
# week of engine-only enforcement); nothing in this repository edits any settings.json. Seam (a), the
# engine refusal in scripts/pr/lib/steps.sh (pr_precheck_gate), works without this hook; without this hook
# a review can still be STARTED without a receipt, it just cannot be recorded by the engine.
#
# CONTRACT (Claude Code PreToolUse): JSON on stdin; exit 0 allow; exit 2 block (stderr = reason).
# SCOPE: tool_name in {Agent, Task}. A dispatch is a REVIEW dispatch when its description or subagent_type
#   matches /review/i (a deliberately wide net: a false positive costs one cited receipt, a false negative
#   costs a review round). Every other tool and every non-review dispatch passes (exit 0).
# RULE: a review dispatch's prompt or description must carry the line
#     PRECHECK-RECEIPT: <path-to-receipt.json> HEAD: <40-hex sha>
#   and `precheck.sh verify --receipt <path> --head <sha>` must exit 0. A missing or unreadable payload is
#   NOT allowed through silently on a review dispatch (conservative default, 11.4.201(4)); an unparseable
#   payload for a non-agent tool passes.
# BYPASS: PRECHECK_DISPATCH_BYPASS=<reason> (audited on stderr), for a dispatch that reviews no repository head.
# HONEST BOUNDARY (11.4.6): proves a green receipt EXISTS for the cited head; not that the dispatch reviews
#   that head, and not that the receipt is unforged (it is a hash, not a signature).
# Companion: docs/guides/precheck_receipt_guide.md   Classification: universal (11.4.17)
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
PRECHECK="${PRECHECK_UNDER_TEST:-$HERE/../review/precheck.sh}"
PAYLOAD="$(cat)"
command -v python3 >/dev/null 2>&1 || { echo "guard-review-precheck: python3 not found (BLIND): review dispatch refused" >&2; exit 2; }
FIELDS="$(printf '%s' "$PAYLOAD" | python3 -I -c '
import json, sys, re
try:
    d = json.load(sys.stdin)
except Exception:
    print("UNPARSEABLE"); sys.exit(0)
t = d.get("tool_name", "")
ti = d.get("tool_input") or {}
if t not in ("Agent", "Task"):
    print("SKIP"); sys.exit(0)
hay = "%s %s" % (ti.get("description", ""), ti.get("subagent_type", ""))
if not re.search(r"review", hay, re.I):
    print("SKIP"); sys.exit(0)
text = "%s\n%s" % (ti.get("description", ""), ti.get("prompt", ""))
m = re.search(r"^PRECHECK-RECEIPT: (\S+) HEAD: ([0-9a-f]{40})\s*$", text, re.M)
print("REVIEW\t%s\t%s" % ((m.group(1), m.group(2)) if m else ("", "")))
' 2>/dev/null)"
case "$FIELDS" in
  SKIP) exit 0 ;;
  UNPARSEABLE) exit 0 ;;
  REVIEW*) ;;
  *) echo "guard-review-precheck: payload could not be classified (BLIND): refused" >&2; exit 2 ;;
esac
if [ -n "${PRECHECK_DISPATCH_BYPASS:-}" ]; then
  echo "guard-review-precheck: AUDITED BYPASS: $PRECHECK_DISPATCH_BYPASS" >&2; exit 0
fi
REC="$(printf '%s' "$FIELDS" | cut -f2)"; HEAD="$(printf '%s' "$FIELDS" | cut -f3)"
if [ -z "$REC" ] || [ -z "$HEAD" ]; then
  echo "guard-review-precheck: REFUSED: a review dispatch must carry the line 'PRECHECK-RECEIPT: <receipt.json> HEAD: <40-hex sha>'." >&2
  echo "Run scripts/review/precheck.sh run --base <base> --head <head>, fix what it names, then dispatch." >&2
  exit 2
fi
if out="$(bash "$PRECHECK" verify --receipt "$REC" --head "$HEAD" 2>&1)"; then exit 0; fi
echo "guard-review-precheck: REFUSED: $out" >&2
exit 2
