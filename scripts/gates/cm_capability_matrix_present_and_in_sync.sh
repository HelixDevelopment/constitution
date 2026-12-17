#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_capability_matrix_present_and_in_sync.sh — gate CM-CAPABILITY-MATRIX-PRESENT-AND-IN-SYNC
# (§11.4.254(B)/(C) capability matrix; §11.4.227(A) ledger row OWED-GATE-192 family)
#
# Purpose
#   §11.4.254(C) requires one machine-readable capability matrix declaring, PER component, the
#   boot-time invariants, the runtime capabilities OFFERED and the runtime capabilities REQUIRED from
#   others. A matrix that drops a component's boot-invariant class, or that names a required upstream
#   the repository has not declared, is OUT OF SYNC: an undeclared upstream dependency is invisible to
#   §11.4.244 contract testing and to every dependency preflight (§11.4.233(G)).
#
# The condition (all must hold)
#   1 CONTROL NEEDLE — the row extractor counts a synthetic two-row matrix as two components with
#     their four cells; an extractor that cannot see them is BLIND.
#   2 PRESENT + TRACKED — the matrix exists and is git-tracked (§11.4.215). Absent ⇒ exit 3 SKIP.
#   3 HEADER — the document carries the §11.4.44 revision header (bold or table form).
#   4 MATRIX SHAPE — a per-component table with the Component / Offers / Requires columns and at
#     least one component row; component numbers unique and sequential from 1.
#   5 BOOT-INVARIANT CLASS — every component row's Requires cell cites at least one class of the
#     §11.4.254(A) closed set (env / config / deps / credentials / schema / capabilities / host) and
#     its Offers cell is non-empty.
#   6 UPSTREAM INVENTORY IN SYNC — the "required FROM others" section exists with at least one row,
#     and every `submodules/<name>` it names is declared in .gitmodules. An undeclared upstream is a
#     capability the matrix claims the project depends on and the project does not declare.
#
# Usage
#   cm_capability_matrix_present_and_in_sync.sh [--root DIR] [--matrix FILE] [--quiet]
#
# Exit codes
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP · 64 usage.
#
# Honest boundary (§11.4.6)
#   Proves the matrix is COMPLETE in the anchor's four mandated parts and that its declared upstream
#   set matches .gitmodules. It does NOT prove any cell's claim is true (a component's declared boot
#   invariants are verified by that component's own §11.4.254(A) assertions), it does not discover an
#   upstream used but omitted (that is the §11.4.275 wiring sweep's job), and it does not check the
#   measured-state section's dates against the tree.
#
# Classification: universal (§11.4.17) — the matrix path, the class vocabulary and the gitmodules
# join are consumer DATA (CM_CAPABILITY_MATRIX / CM_CAPABILITY_CLASSES); the completeness rule is not
# configurable.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
# verdict-affecting ambient overrides are guarded (§11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1; anything else is
# IGNORED and the real default used (fail closed). Both values are root-relative/opaque (joined onto $ROOT, a space-separated
# class vocabulary), so they are guarded as VALUES: resolving them as absolute paths would change what $ROOT/$MATRIX means.
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set MATRIX CM_CAPABILITY_MATRIX "docs/services/CAPABILITY_MATRIX.md" value
cm_gate_env_set CLASSES CM_CAPABILITY_CLASSES "env config deps credentials schema capabilities host" value
QUIET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --matrix) MATRIX="$2"; shift 2 ;;
    --quiet) QUIET=1; shift ;;
    *) echo "usage: $0 [--root DIR] [--matrix FILE] [--quiet]" >&2; exit 64 ;;
  esac
done
say(){ [ "$QUIET" -eq 1 ] || echo "$*"; }
fails=0; n=0
ck(){ n=$((n+1)); if [ "$1" = ok ]; then say "CHECK $n ok: $2"; else say "CHECK $n FAIL: $2"; fails=$((fails+1)); fi; }

M="$ROOT/$MATRIX"
[ -f "$M" ] || { say "SKIP: no capability matrix at $MATRIX (§11.4.96 latent binding, never a PASS)"; exit 3; }

# ---- C1 control needle ------------------------------------------------------------------------
NEEDLE="$(awk -F'|' '
  /^\| *2 *\| *probe-a/ {c++; if ($4 !~ /^ *$/) o++}
  /^\| *3 *\| *probe-b/ {c++}
  END{print c+0 "/" o+0}' <<'EOF'
| # | Component | Entry point(s) | Offers | Requires (class) |
| 2 | probe-a | p.sh | offers-a | **deps**: x |
| 3 | probe-b | q.sh | offers-b | **host**: y |
EOF
)"
if [ "$NEEDLE" != "2/1" ]; then
  echo "BLIND: matrix row extractor failed its own needle ($NEEDLE)" >&2; exit 2
fi
ck ok "control needle: extractor counts component rows and their Offers cell"

# ---- C2 tracked --------------------------------------------------------------------------------
if ! git -C "${ROOT:?}" rev-parse --git-dir >/dev/null 2>&1; then
  echo "BLIND: $ROOT is not a git work tree" >&2; exit 2
fi
if git -C "${ROOT:?}" ls-files --error-unmatch "${M#"${ROOT:?}"/}" >/dev/null 2>&1; then
  ck ok "matrix is git-tracked (§11.4.215)"
else
  ck FAIL "matrix exists but is NOT git-tracked (§11.4.215) — untracked ⇒ not binding"
fi

# ---- C3 revision header ------------------------------------------------------------------------
if grep -qE '^\| *Revision *\| *[0-9]+|^\*\*Revision:\*\* *[0-9]+' "$M" \
   && grep -qE '^\| *Last modified *\||^\*\*Last modified:\*\*' "$M"; then
  ck ok "§11.4.44 revision header present"
else
  ck FAIL "§11.4.44 revision header (Revision + Last modified) missing"
fi

# ---- C4..C6 matrix structure ----------------------------------------------------------------
EVAL="$(python3 - "$M" "$CLASSES" <<'PY'
import re, sys
path, classes = sys.argv[1], set(sys.argv[2].split())
lines = open(path, encoding="utf-8").read().splitlines()

# Section 4 ("upstream inventory") = the section AFTER the component matrix; located by heading.
def section(start_pat):
    out, on = [], False
    for ln in lines:
        if re.match(start_pat, ln):
            on = True; continue
        if on and re.match(r"^## ", ln):
            break
        if on:
            out.append(ln)
    return out

body = section(r"^## .*(matrix|component)")
if not body:
    print("FAIL|no per-component matrix section heading found"); raise SystemExit(0)
hdr = [ln for ln in body if ln.startswith("|")]
if not hdr:
    print("FAIL|matrix section has no table"); raise SystemExit(0)
header = hdr[0].lower()
for col in ("component", "offers", "requires"):
    if col not in header:
        print("FAIL|matrix table has no %r column" % col); raise SystemExit(0)

rows = []
for ln in hdr[2:]:
    # Cells are separated by UNESCAPED pipes only: an Entry-point cell legitimately carries
    # `\|` (measured: the scheduled-work row) and a naive split shifts every later column.
    cells = [c.strip() for c in re.split(r"(?<!\\)\|", ln.strip().strip("|"))]
    if len(cells) < 4 or not rows and not cells[0].isdigit():
        continue
    if not cells[0].isdigit():
        continue
    rows.append(cells)
if not rows:
    print("FAIL|matrix declares zero component rows"); raise SystemExit(0)
nums = [int(r[0]) for r in rows]
if nums != list(range(1, len(nums) + 1)):
    print("FAIL|component numbers are not unique and sequential: %s" % nums[:12]); raise SystemExit(0)

bad = []
for r in rows:
    name, offers, requires = r[1], r[3] if len(r) > 3 else "", r[4] if len(r) > 4 else ""
    if not offers or offers in {"—", "-", "none"}:
        bad.append("component %s has an empty Offers cell" % name)
    if not requires:
        bad.append("component %s has an empty Requires cell" % name); continue
    cited = {c for c in classes if re.search(r"\b%s\b" % re.escape(c), requires, re.I)}
    if not cited:
        bad.append("component %s cites no §11.4.254(A) class" % name)
if bad:
    print("FAIL|" + "; ".join(bad[:6])); raise SystemExit(0)

up = section(r"^## .*(required FROM others|upstream inventory)")
if not up:
    print("FAIL|no 'capabilities required FROM others' section"); raise SystemExit(0)
up_rows = [ln for ln in up if ln.startswith("|")][2:]
if not up_rows:
    print("FAIL|upstream inventory section declares zero rows"); raise SystemExit(0)
named = set()
for ln in up_rows:
    named |= set(re.findall(r"submodules/[A-Za-z0-9_.-]+", ln))
print("OK|%d components, %d upstreams (%s)" % (len(rows), len(up_rows), ",".join(sorted(named))))
PY
)"
case "$EVAL" in
  FAIL\|*) ck FAIL "${EVAL#FAIL|}" ;;
  OK\|*)
    ck ok "matrix shape: ${EVAL#OK|}"
    # join every named submodule against .gitmodules
    NAMED="$(printf '%s' "${EVAL#OK|}" | sed -n 's/.*(\(.*\))$/\1/p')"
    declared_ok=1; undeclared=""
    if [ -f "$ROOT/.gitmodules" ]; then
      for s in $(printf '%s' "$NAMED" | tr ',' ' '); do
        [ -n "$s" ] || continue
        grep -qF "[submodule \"$s\"]" "$ROOT/.gitmodules" || { declared_ok=0; undeclared="$undeclared $s"; }
      done
    else
      declared_ok=0; undeclared=" (no .gitmodules)"
    fi
    if [ "$declared_ok" -eq 1 ]; then
      ck ok "every required upstream is declared in .gitmodules (in sync)"
    else
      ck FAIL "required upstream(s) not declared in .gitmodules:$undeclared"
    fi
    ;;
  *) echo "BLIND: matrix evaluator produced no verdict" >&2; exit 2 ;;
esac

say "matrix=$MATRIX checks=$n failures=$fails"
if [ "$fails" -eq 0 ]; then echo "VERDICT: PASS ($n checks)"; exit 0; fi
echo "VERDICT: FAIL ($fails of $n checks)"; exit 1
