#!/usr/bin/env bash
# cm_release_badge_settle_mutation_test.sh — §1.1 paired mutation for
# CM-RELEASE-BADGE-SETTLE (§11.4.259, §11.4.60).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves cm_release_badge_settle.sh is a genuine guard and not a bluff, with the
# §11.4.107(10) golden-good / golden-bad / negative-control set. Each case builds
# a disposable fixture tree holding a COPY of the real release engine with one
# invariant planted as violated, then asserts the gate's verdict:
#
#   GOOD        the real engine, unchanged              -> PASS (exit 0)
#   BAD-A1      twins producer invocation removed       -> FAIL (exit 1)
#   BAD-A2      twins producer committed mode 100644    -> FAIL (exit 1)
#   BAD-B1      post-commit badge settle removed        -> FAIL (exit 1)
#   BAD-B2      the --amend fold removed                -> FAIL (exit 1)
#   BAD-B3      the settle ordered AFTER the push       -> FAIL (exit 1)
#   NEG-CTRL    a project with NO release engine        -> SKIP (exit 3)
#
# The NEG-CTRL is the §11.4.201(1) false-positive guard: a project that does not
# ship a release engine is not bound by its ORDER, so the gate MUST NOT refuse it.
# BAD-B3 is the ordering assertion — the one that keeps the fix from rewriting
# already-published history (§11.4.113).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_release_badge_settle_mutation_test.sh
#
# ── Exit ─────────────────────────────────────────────────────────────────────
#   0 all cases behaved · 1 at least one case diverged
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   the sibling cm_release_badge_settle.sh and <root>/scripts/release/release_all.sh
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   creates and removes one temp fixture dir (trap-cleaned); no network, no
#   commit, no tag, no push
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, grep, sed
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   scripts/gates/cm_release_badge_settle.sh, §1.1, §11.4.107(10), §11.4.201(1),
#   §11.4.259, §11.4.60, §11.4.113
set -uo pipefail

HERE="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd -P "$HERE/../.." && pwd)"
GATE="$HERE/cm_release_badge_settle.sh"
ENGINE="$ROOT/scripts/release/release_all.sh"

[ -f "$GATE" ] || { printf 'mutation: gate absent: %s\n' "$GATE" >&2; exit 1; }
[ -f "$ENGINE" ] || { printf 'mutation: release engine absent: %s\n' "$ENGINE" >&2; exit 1; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm-release-badge-settle.XXXXXX")" || exit 1
trap 'rm -rf "${WORK:?}"' EXIT INT TERM HUP

rc=0
check() { # label expected-exit fixture-root
    local label="$1" want="$2" root="$3" got
    bash "$GATE" --root "$root" >"$WORK/out.log" 2>&1
    got=$?
    if [ "$got" -eq "$want" ]; then
        printf 'ok   %-6s exit=%s (want %s)\n' "$label" "$got" "$want"
    else
        printf 'FAIL %-6s exit=%s (want %s): %s\n' "$label" "$got" "$want" "$(tail -1 "$WORK/out.log")"
        rc=1
    fi
}

# plant <name> -> a fixture root holding the engine, the twins producer and the gate
plant() {
    local name="$1" d="$WORK/$1"
    mkdir -p "$d/scripts/release" "$d/scripts/testing" "$d/scripts/badges" "$d/scripts/gates"
    cp "$ENGINE" "$d/scripts/release/release_all.sh"
    : >"$d/scripts/testing/sync_governance_twins.sh"; chmod +x "$d/scripts/testing/sync_governance_twins.sh"
    : >"$d/scripts/badges/compute_badges.sh"
    printf '%s' "$d"
}

# GOOD — the real engine, verbatim
check GOOD 0 "$(plant good)"

# BAD-A1 — the twins producer is never invoked
d="$(plant bad_a1)"
sed -i 's/sync_governance_twins\.sh/REMOVED_TWINS_CALL.sh/g' "$d/scripts/release/release_all.sh"
check BAD-A1 1 "$d"

# BAD-A2 — the twins producer exists but is not executable (the measured 100644 case)
d="$(plant bad_a2)"
chmod -x "$d/scripts/testing/sync_governance_twins.sh"
check BAD-A2 1 "$d"

# BAD-B1 — the post-commit settle is removed entirely
d="$(plant bad_b1)"
sed -i 's/post_commit_badges/REMOVED_SETTLE/g; s/badge row settled against the release commit//g' "$d/scripts/release/release_all.sh"
check BAD-B1 1 "$d"

# BAD-B2 — the refreshed row is written but never folded into the release commit
d="$(plant bad_b2)"
sed -i 's/--amend --no-edit/--amend-REMOVED/' "$d/scripts/release/release_all.sh"
check BAD-B2 1 "$d"

# BAD-B3 — the settle is MOVED AFTER the push (would rewrite already-published history, §11.4.113)
d="$(plant bad_b3)"
python3 - "$d/scripts/release/release_all.sh" <<'PY'
import sys
path = sys.argv[1]
lines = open(path, encoding='utf-8').read().splitlines(True)
pi = next(i for i, l in enumerate(lines) if 'push_all_upstreams' in l and '--apply' in l)
settle = next(i for i, l in enumerate(lines) if 'post_commit_badges' in l)
assert pi > settle, 'fixture precondition: the push must already follow the settle'
push_line = lines.pop(pi)
lines.insert(settle, push_line)   # push now sits BEFORE the settle marker
open(path, 'w', encoding='utf-8').writelines(lines)
PY
check BAD-B3 1 "$d"

# NEG-CTRL — a project with no release engine at all is NOT this gate's business
mkdir -p "$WORK/negctl/scripts/gates"
check NEG-CTRL 3 "$WORK/negctl"

if [ "$rc" -eq 0 ]; then
    printf 'RESULT: PASS — the gate discriminates every planted violation and does not refuse a project with no release engine\n'
else
    printf 'RESULT: FAIL — the gate does not discriminate as specified\n'
fi
exit "$rc"
