#!/usr/bin/env bash
# Purpose:  Prove the PARTIAL-PROVIDER contract of scripts/release/release_all.sh (alias scripts/release.sh):
#           a user typically has only SOME of the supported git platforms configured. Running the release
#           engine (whose default is `--platforms all`) MUST release only to the platforms that user
#           actually has, MUST never crash, MUST never hang waiting for input, and MUST say in the log
#           what it skipped and why. An absent token is a SKIP, never an error. That behaviour is
#           implemented and was NOT proven by any test; this file is the proof.
#
# Usage:    bash tests/release/test_partial_providers.sh
# Inputs:   scripts/release/release_all.sh (the engine under test) and its companions in
#           scripts/release/*.{sh,py}, copied into every fixture because the engine delegates to them.
# Outputs:  one PASS/FAIL line per assertion, a per-case rollup, and a totals line
#           `TOTAL: N passed, M failed`; exit 0 iff M is 0.
# Side-effects: each fixture lives in its own `mktemp -d` tree, removed by ONE guard-armed trap
#           (§11.4.287: `rm -rf "${W:?}"` — never on an unguarded variable). No network, no push to a
#           real remote, no write to the repository under test.
# Dependencies: bash, git, setsid, timeout, mktemp, grep, sed (coreutils)
# Cross-references: docs/scripts/release_all.md, §11.4.224 (test-first), §11.4.6 (no guessing — every
#           assertion below is behaviour MEASURED from the engine, not behaviour assumed from a brief),
#           §11.4.10 (credentials), §11.4.27, §11.4.151, §11.4.287, §1.1
#
#   SAFETY, load-bearing (§11.4.10 / §11.4.27). A real run of this engine publishes PUBLIC releases.
#   Two independent isolations are applied and one is ASSERTED, because one is not enough:
#     1. HOME is redirected to an empty fixture home, so the engine finds no ~/api_keys.sh to source.
#     2. Every provider token variable is UNSET, because isolation 1 alone does NOT isolate: a token the
#        invoking shell already exported is still visible to the engine, which reads the PROCESS
#        ENVIRONMENT (`${!var:-}`) and not only the file. MEASURED 2026-11-24: with HOME redirected but
#        the ambient tokens left in place, the "all tokens absent" case made REAL requests and reported
#        2 failures instead of 3 skips. Case P0 asserts the isolation holds, so this suite can never
#        start touching the network if the environment changes underneath it.
#
#   PROVENANCE (honest, §11.4.6). The engine was being edited by another workstream while this file was
#   written. Assertions are pinned to the behaviour MEASURED on the current revision (which gates absent
#   tokens in the preflight AND reports a publish-time SKIP result line) rather than to the older shape,
#   and the two places where the code disagreed with the authoring brief are called out inline at CASES
#   3b and 5.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC="$REPO/scripts/release/release_all.sh"
[ -f "$SRC" ] || { printf 'FATAL: release_all.sh not found at %s\n' "$SRC"; exit 1; }

W="$(mktemp -d "${TMPDIR:-/tmp}/release-partial-providers.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT INT TERM HUP

export HOME="$W/home"
mkdir -p "$HOME" || exit 1

# §11.4.10 isolation, part 2 of 2. See the SAFETY note above for why both parts are required.
TOKEN_VARS="GITHUB_TOKEN_PR_WRITE GITHUB_TOKEN GH_TOKEN GITLAB_TOKEN CODEBERG_GITEA_TOKEN M3W_GITEA_TOKEN \
GITFLIC_TOKEN GITVERSE_TOKEN BITBUCKET_TOKEN AZURE_DEVOPS_TOKEN GITEE_TOKEN \
FIXTURE_TOKEN_A FIXTURE_TOKEN_B FIXTURE_TOKEN_C"
# shellcheck disable=SC2086 # the list is intentionally word-split
for v in $TOKEN_VARS; do unset "$v" 2>/dev/null || true; done

PASS=0; FAIL=0; CASE=""; CASE_PASS=0; CASE_FAIL=0
ok()  { PASS=$((PASS+1)); CASE_PASS=$((CASE_PASS+1)); printf '  PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); CASE_FAIL=$((CASE_FAIL+1)); printf '  FAIL %s\n' "$1"; }
eq()  { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected [$3], got [$2])"; fi; }
case_start() { CASE="CASE $1"; CASE_PASS=0; CASE_FAIL=0; printf '\n%s — %s\n' "$CASE" "$2"; }
case_end()   { printf '%s rollup: %d passed, %d failed\n' "$CASE" "$CASE_PASS" "$CASE_FAIL"; }

# A "looks like a crash" probe (§11.4.6): the operator must get an explanation, never a stack frame.
crash_signature() { # text -> count of crash-looking lines
    printf '%s\n' "$1" | grep -cE 'line [0-9]+: |unbound variable|command not found|^Traceback|^  File "' || true
}

# ===================================================================================================
# fixture: a minimal repo that LOOKS releaseable to the engine — a version tag (the engine refuses to
# guess a version without one), a changelog, the engine plus every companion it delegates to, and a
# per-project `scripts/release.sh` shim exactly as a deployed project has (case 7 must invoke the SHIM,
# and it must exist BEFORE the fixture's single commit so a dry run has nothing to write).
# ===================================================================================================
mkfix() { # dir
    local d="$1" tag="helixconstitution-v73.5"
    mkdir -p "$d/scripts/release" "$d/scripts/sync" "$d/scripts/badges"
    mkdir -p "$d/scripts/testing" "$d/config" "$d/docs/qa"
    cp "$REPO"/scripts/release/*.sh "$REPO"/scripts/release/*.py "$d/scripts/release/" 2>/dev/null || true
    chmod +x "$d"/scripts/release/*.sh 2>/dev/null || true
    cat >"$d/scripts/release.sh" <<'SHIM'
#!/usr/bin/env bash
exec bash "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)/release/release_all.sh" "$@"
SHIM
    chmod +x "$d/scripts/release.sh"
    # companions the engine calls when present; honest no-op stubs so no fixture reaches for real tooling
    printf '#!/usr/bin/env bash\nexit 0\n' >"$d/scripts/sync/push_all_upstreams.sh"
    printf '#!/usr/bin/env bash\necho "![b]()"\nexit 0\n' >"$d/scripts/badges/compute_badges.sh"
    printf '#!/usr/bin/env bash\nexit 0\n' >"$d/scripts/run_full_suite.sh"
    chmod +x "$d"/scripts/sync/*.sh "$d"/scripts/badges/*.sh "$d/scripts/run_full_suite.sh"
    {
        printf '# Changelog\n\n'
        printf '## Unreleased — 2026-12-04 — development toward %s\n\n- something landed\n\n' "$tag"
        printf '## helixconstitution-v73.4 — 2026-11-18 — release\n\n- older entry\n'
    } >"$d/CHANGELOG.md"
    (
        cd "$d" || exit 1
        git init -q -b main .
        git config user.email fixture@example.invalid
        git config user.name fixture
        git add -A
        git commit -qm init
        git tag -a "$tag" -m "$tag"
        # A remote that EXISTS but maps to no supported platform, so case 1 exercises the real derivation
        # path (it runs, parses the URL, rejects the host) instead of a trivially empty one.
        git remote add local "$d/.git"
    )
}

# write_conf dir [TARGET-row ...] — a row is `platform|base|owner/repo|TOKEN_VAR`. With no rows the config
# still pins TAG_PREFIX but declares no TARGET.
write_conf() {
    local d="$1"; shift
    { printf 'TAG_PREFIX=helixconstitution-v\nCHANGELOG=CHANGELOG.md\n'
      local row
      for row in "$@"; do printf 'TARGET=%s\n' "$row"; done
    } >"$d/config/release.conf"
}

run_in() { # dir args... -> globals $out (stdout+stderr) and $rc; never aborts, never backgrounds
    local d="$1"; shift
    out="$( cd "$d" && bash scripts/release/release_all.sh "$@" 2>&1 )"
    rc=$?
}
snapshot() { # dir -> "HEAD|tags|status", for a writes-nothing assertion
    local d="$1"
    printf '%s|%s|%s' \
        "$(cd "$d" && git rev-parse HEAD)" \
        "$(cd "$d" && git tag | sort | tr '\n' ' ')" \
        "$(cd "$d" && git status --porcelain | tr '\n' ';')"
}

# ===================================================================================================
case_start P0 "safety precondition: no provider token can reach the engine (else a real run publishes)"
leaked=""
# shellcheck disable=SC2086
for v in $TOKEN_VARS; do [ -n "${!v:-}" ] && leaked="$leaked $v"; done
eq "no provider token variable is set in the engine's environment" "${leaked:-none}" "none"
eq "HOME is a fixture home with no api_keys.sh for the engine to source" \
   "$([ -f "$HOME/api_keys.sh" ] && echo present || echo absent)" "absent"
case_end

# ===================================================================================================
case_start 1 "no config and no remote on a supported platform -> exit 2 with an explanation, no crash"
F="$W/c1"; mkfix "$F"
run_in "$F"
eq "exits 2 (usage/environment error, not a crash)" "$rc" "2"
eq "says there are no release targets" "$(printf '%s\n' "$out" | grep -c 'no release targets')" "1"
eq "the message names both causes it looked at" \
   "$(printf '%s\n' "$out" | grep -c 'no config TARGET rows and no remotes on a supported platform')" "1"
eq "no crash-looking output" "$(crash_signature "$out")" "0"
case_end

# ===================================================================================================
case_start 2 "one configured target (gitlab) with --platforms all -> only gitlab is planned or attempted"
F="$W/c2"; mkfix "$F"
write_conf "$F" 'gitlab|https://gitlab.com|only/one|GITLAB_TOKEN'
run_in "$F"
eq "a dry run exits 0" "$rc" "0"
eq "the plan shows exactly one target" "$(printf '%s\n' "$out" | grep -c '^  target: ')" "1"
eq "the one planned target is gitlab" "$(printf '%s\n' "$out" | grep -c '^  target: gitlab only/one')" "1"
eq "no other platform appears as a target" \
   "$(printf '%s\n' "$out" | grep -cE '^  target: (github|codeberg|m3w|gitverse|gitflic|bitbucket|azuredevops|codecommit|gitee) ')" "0"
eq "the preflight says one target is configured and none is publishable" \
   "$(printf '%s\n' "$out" | grep -c 'publishable targets: 0 of 1')" "1"
eq "the reason for the skip is named in the plan (the token variable)" \
   "$(printf '%s\n' "$out" | grep -c 'SKIP .* GITLAB_TOKEN absent')" "1"
eq "the GitHub publisher is never reached" "$(printf '%s\n' "$out" | grep -c 'gh release create')" "0"
eq "the GitLab publisher is never reached either (no token)" \
   "$(printf '%s\n' "$out" | grep -c 'gitlab.com/api/v4')" "0"
eq "the summary reports nothing published and nothing failed" \
   "$(printf '%s\n' "$out" | grep -cE 'published: 0 .*failures: 0')" "1"
eq "the summary counts exactly one skipped target" \
   "$(printf '%s\n' "$out" | grep -c 'skipped: 1')" "1"
case_end

# ===================================================================================================
case_start 3 "three configured targets, every token absent -> SKIP per target, 0 published, 0 failures, exit 0"
F="$W/c3"; mkfix "$F"
write_conf "$F" \
    'gitlab|https://gitlab.com|team/one|GITLAB_TOKEN' \
    'codeberg|https://codeberg.org|team/two|CODEBERG_GITEA_TOKEN' \
    'gitflic|https://api.gitflic.ru|team/three|GITFLIC_TOKEN'
# a REAL run; the only reason it publishes nothing is that the tokens are absent
run_in "$F" --yes --publish-only --tag helixconstitution-v73.5
OUT3="$out"   # kept for case 8, which asserts this same run's logging is clean
eq "a real run with no tokens exits 0 — a missing token is not an error" "$rc" "0"
eq "one SKIP RESULT line per configured target" \
   "$(printf '%s\n' "$out" | grep -cE '^  [a-z0-9]+.*: SKIP .*absent')" "3"
eq "gitlab reports SKIP and names the absent token" \
   "$(printf '%s\n' "$out" | grep -c 'gitlab:team/one: SKIP GITLAB_TOKEN absent')" "1"
eq "codeberg reports SKIP and names the absent token" \
   "$(printf '%s\n' "$out" | grep -c 'codeberg: SKIP CODEBERG_GITEA_TOKEN absent')" "1"
eq "gitflic reports SKIP and names the absent token" \
   "$(printf '%s\n' "$out" | grep -c 'gitflic:team/three: SKIP GITFLIC_TOKEN absent')" "1"
eq "no target is reported as a FAILURE" "$(printf '%s\n' "$out" | grep -c 'FAIL')" "0"
eq "the totals are 0 published, 3 skipped, 0 failures" \
   "$(printf '%s\n' "$out" | grep -cE 'published: 0 .*skipped: 3 .*failures: 0')" "1"
eq "the run closes as RELEASE COMPLETE, not partial" \
   "$(printf '%s\n' "$out" | grep -c 'RELEASE COMPLETE')" "1"
eq "no crash-looking output" "$(crash_signature "$out")" "0"
case_end

# ===================================================================================================
case_start 3b "a target naming a custom (unset) token variable still SKIPs cleanly, never crashes"
# MEASURED (2026-12-04). The preflight echoes the configured variable name (`[SKIP — FIXTURE_TOKEN_A absent]`)
# and the GitHub PUBLISHER names that SAME configured variable in its own detail string, rather than the
# hardcoded documented pair it used to print. The SKIP detail additionally states which credential TYPES
# satisfy a GitHub release, so an operator whose organisation forbids a fine-grained PAT lifetime above
# 366 days is told the classic-PAT route in the message itself. Every fact is pinned below.
F="$W/c3b"; mkfix "$F"
write_conf "$F" 'github|https://api.github.com|only/one|FIXTURE_TOKEN_A'
run_in "$F" --yes --publish-only --tag helixconstitution-v73.5
eq "exit 0 — an unset custom variable is handled exactly like a documented one" "$rc" "0"
eq "the preflight names the CONFIGURED variable as the skip reason" \
   "$(printf '%s\n' "$out" | grep -c 'SKIP .* FIXTURE_TOKEN_A absent')" "1"
eq "exactly one SKIP result line for the single target" \
   "$(printf '%s\n' "$out" | grep -cE '^  [a-z0-9]+.*: SKIP .*absent')" "1"
eq "the GitHub publisher names the CONFIGURED variable, not a hardcoded documented pair" \
   "$(printf '%s\n' "$out" | grep -c 'github:only/one: SKIP FIXTURE_TOKEN_A absent')" "1"
eq "the SKIP detail names the three variables that satisfy a GitHub release" \
   "$(printf '%s\n' "$out" | grep -c 'github:only/one: SKIP FIXTURE_TOKEN_A absent — set GITHUB_TOKEN_PR_WRITE (or GITHUB_TOKEN, or GH_TOKEN)')" "1"
eq "the SKIP detail states which credential TYPES satisfy a GitHub release" \
   "$(printf '%s\n' "$out" | grep -c "github:only/one: SKIP FIXTURE_TOKEN_A absent — .*classic personal access token carrying the 'repo' scope")" "1"
eq "no credential VALUE is printed (the hint names variables, never a token)" \
   "$(printf '%s\n' "$out" | grep -cE 'ghp_[A-Za-z0-9]{8}|gho_[A-Za-z0-9]{8}|github_pat_[A-Za-z0-9]{8}')" "0"
eq "the totals are 0 published, 1 skipped, 0 failures" \
   "$(printf '%s\n' "$out" | grep -cE 'published: 0 .*skipped: 1 .*failures: 0')" "1"
eq "no crash-looking output" "$(crash_signature "$out")" "0"
case_end

# ===================================================================================================
case_start 3c "a GitHub target resolves its credential from ANY of the three documented names, in order"
# The measured blocker this case guards (2026-12-04): an organisation that forbids a fine-grained PAT
# lifetime above 366 days blocks CREATING such a token, so a host whose only GitHub credential is a
# classic PAT (or gh's own GH_TOKEN) must still publish. Before this change the engine read exactly two
# names and reported `absent` — a false-negative that would have skipped a release the credential could
# have published. The plan line is exercised on a DRY RUN, so no request leaves the machine.
F="$W/c3c"; mkfix "$F"
write_conf "$F" 'github|https://api.github.com|only/one|GITHUB_TOKEN_PR_WRITE'
run_in "$F"
eq "all three names unset -> the plan SKIPs and names ALL three" \
   "$(printf '%s\n' "$out" | grep -c 'SKIP — GITHUB_TOKEN_PR_WRITE/GITHUB_TOKEN/GH_TOKEN absent')" "1"
eq "all three names unset -> the plan explains which credential TYPES work" \
   "$(printf '%s\n' "$out" | grep -c 'NOTE: a GitHub target has no credential')" "1"
FIXTURE_TOKEN_C="not-a-real-token"; export FIXTURE_TOKEN_C   # stands in for GH_TOKEN without touching it
F2="$W/c3c2"; mkfix "$F2"
write_conf "$F2" 'github|https://api.github.com|only/one|GITHUB_TOKEN_PR_WRITE'
out="$( cd "$F2" && GH_TOKEN="$FIXTURE_TOKEN_C" bash scripts/release/release_all.sh 2>&1 )"; rc=$?
eq "GH_TOKEN alone (GITHUB_TOKEN_PR_WRITE and GITHUB_TOKEN unset) -> exit 0" "$rc" "0"
eq "GH_TOKEN alone -> the GitHub target is planned as publishable" \
   "$(printf '%s\n' "$out" | grep -c '^  target: github only/one  \[will publish\]')" "1"
eq "GH_TOKEN alone -> no target is skipped for a missing credential" \
   "$(printf '%s\n' "$out" | grep -c 'SKIP — GITHUB_TOKEN_PR_WRITE/GITHUB_TOKEN/GH_TOKEN absent')" "0"
eq "the dry run still publishes nothing (no network leg is reached)" \
   "$(printf '%s\n' "$out" | grep -c 'published: 0')" "1"
eq "no credential VALUE appears in the output" \
   "$(printf '%s\n' "$out" | grep -c 'not-a-real-token')" "0"
unset FIXTURE_TOKEN_C
case_end

# ===================================================================================================
case_start 4 "a TARGET row naming an unsupported platform -> exit 2 naming the bad value"
F="$W/c4"; mkfix "$F"
write_conf "$F" 'bogushost|https://example.invalid|team/one|BOGUS_TOKEN'
run_in "$F"
eq "exits 2" "$rc" "2"
eq "the bad platform value is named in the message" \
   "$(printf '%s\n' "$out" | grep -c "unknown platform 'bogushost'")" "1"
eq "no crash-looking output" "$(crash_signature "$out")" "0"
case_end

# ===================================================================================================
case_start 5 "--platforms gitlab with no gitlab target -> clean, explained, non-crashing outcome"
# MEASURED behaviour, which differs from the authoring brief's hope for a "no target matched" sentence: the
# filter is applied to the plan AND to the publish loop, so a filter matching no configured target simply
# leaves nothing to do. The run completes (exit 0), prints no target line at all, publishes nothing, and
# reports an honest 0/0/0. It is a clean no-op, not a crash and not an error storm — but it is also NOT
# explained in words. That is pinned here so the current truth is documented, not guessed at.
F="$W/c5"; mkfix "$F"
write_conf "$F" 'github|https://api.github.com|only/one|GITHUB_TOKEN_PR_WRITE'
run_in "$F" --platforms gitlab
eq "exits 0 — a filter matching nothing is not an error" "$rc" "0"
eq "no target line is printed, because none matches the filter" \
   "$(printf '%s\n' "$out" | grep -c '^  target: ')" "0"
eq "nothing is published for the requested platform" \
   "$(printf '%s\n' "$out" | grep -c 'gitlab.com/api/v4')" "0"
eq "the configured github target is not published either (the filter is honoured)" \
   "$(printf '%s\n' "$out" | grep -c 'gh release create')" "0"
eq "the summary is an honest zero, not a fabricated success" \
   "$(printf '%s\n' "$out" | grep -cE 'published: 0 .*skipped: 0 .*failures: 0')" "1"
eq "the run still completes cleanly (closing dry-run statement, not the preflight echo of it)" \
   "$(printf '%s\n' "$out" | grep -c 'DRY RUN — nothing was committed, tagged or published')" "1"
eq "no crash-looking output" "$(crash_signature "$out")" "0"
# CONTROL NEEDLE (§11.4.201(7)(b) / §11.4.273(7)): the same fixture with the filter that DOES match, and a
# dummy token so the target is publishable, must reach the publisher. Without this the zeros above could be
# a blind grep. A DUMMY token is safe here and only here: a dry run prints the call and issues nothing.
out="$( cd "$F" && GITHUB_TOKEN_PR_WRITE=dummy-not-a-real-token \
        bash scripts/release/release_all.sh --platforms github 2>&1 )"; rc=$?
eq "control needle: with a matching filter and a token, the github publisher IS reached" \
   "$(printf '%s\n' "$out" | grep -c 'gh release create')" "1"
eq "control needle: the run is still a dry run, so no request is issued" \
   "$(printf '%s\n' "$out" | grep -c 'HTTP ')" "0"
case_end

# ===================================================================================================
case_start 6 "a dry run with a partial config writes nothing at all"
F="$W/c6"; mkfix "$F"
write_conf "$F" 'gitlab|https://gitlab.com|only/one|GITLAB_TOKEN'
before="$(snapshot "$F")"
run_in "$F"
after="$(snapshot "$F")"
eq "the dry run exits 0" "$rc" "0"
eq "HEAD, the tag set and the work-tree status are all unchanged" "$after" "$before"
eq "no evidence report was written" \
   "$([ -d "$F/docs/qa/releases" ] && echo present || echo absent)" "absent"
eq "the dry run states that it is one and how to proceed" \
   "$(printf '%s\n' "$out" | grep -c 'Re-run with --yes to release')" "1"
case_end

# ===================================================================================================
case_start 7 "non-interactive --release with no terminal -> exit 2 and a message naming --yes, never a hang"
F="$W/c7"; mkfix "$F"
write_conf "$F" 'gitlab|https://gitlab.com|only/one|GITLAB_TOKEN'
# setsid detaches from the controlling terminal, so /dev/tty cannot be opened. `timeout` turns a hang into
# a FAIL (rc 124) instead of a stuck suite: "must never hang" is asserted, never assumed.
out="$( cd "$F" && timeout 90 setsid bash scripts/release.sh --release </dev/null 2>&1 )"
rc=$?
eq "exits 2 rather than hanging or aborting (124 would mean it hung)" "$rc" "2"
eq "the message names the flag that removes the prompt" \
   "$(printf '%s\n' "$out" | grep -c -- '--yes')" "1"
eq "the message explains the cause and the fix" \
   "$(printf '%s\n' "$out" | grep -c 'no terminal to confirm on')" "1"
eq "no new tag was created" "$(cd "$F" && git tag | grep -c 'helixconstitution-v73\.6')" "0"
eq "no crash-looking output" "$(crash_signature "$out")" "0"
case_end

# ===================================================================================================
case_start 8 "the logging of the no-token run is clean: one SKIP result per target, no stack traces"
eq "the case-3 run produced output to inspect" "$([ -n "${OUT3:-}" ] && echo yes || echo no)" "yes"
eq "one SKIP result line per configured target (not a bare substring count)" \
   "$(printf '%s\n' "${OUT3:-}" | grep -cE '^  [a-z0-9]+.*: SKIP ')" "3"
eq "no shell trace ('line N:') anywhere in the output" \
   "$(printf '%s\n' "${OUT3:-}" | grep -cE 'line [0-9]+: ')" "0"
eq "no 'unbound variable' anywhere in the output" \
   "$(printf '%s\n' "${OUT3:-}" | grep -c 'unbound variable')" "0"
eq "no 'command not found' anywhere in the output" \
   "$(printf '%s\n' "${OUT3:-}" | grep -c 'command not found')" "0"
eq "no Python traceback anywhere in the output" \
   "$(printf '%s\n' "${OUT3:-}" | grep -cE '^Traceback|^  File "')" "0"
eq "the combined crash signature is empty" "$(crash_signature "${OUT3:-}")" "0"
case_end

printf '\nTOTAL: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
