#!/usr/bin/env bash
# scripts/run_full_suite.sh -- section 11.4.40 full-suite retest runner (wrapper; engine:
# scripts/full_suite/run_full_suite.py, one file, run with python3 -I).
# Full documentation: docs/guides/full_suite_runner_guide.md.
#
# WHAT IS COVERED  Every test entry point of this repository, outside submodule paths, that
#   the manifest config/full_suite_manifest.tsv declares. The CENSUS takes every tracked or
#   untracked-not-ignored file that is named test_*.sh, *_test.sh, *selftest*.sh,
#   run_all.sh, test_*.py, *_test.py, *_test.go, test_*.js, *.test.js, *_test.js, *.spec.js
#   (.mjs/.cjs too) or *.bats, or that is a script (.sh/.bash/.py in any letter case, or no
#   extension with a shell/python shebang, e.g. a smoke check) under a tests/ or test/
#   directory or whose name contains test|mutant|mutation|smoke|selftest (any case), or a
#   .js under a test directory with one of those words. A Go file counts toward its nearest
#   go.mod module (`go test -count=1 ./...`). Every census file needs exactly one manifest
#   row of class entry | member | fixture | excluded. A file without a row, a stale row, a
#   broken rule, a file name with a TAB or a control/line-separator character (CR, NEL, LS, ...), not UTF-8 or
#   starting with `#`, a dangling symlink outside fixtures/, an
#   empty ls-files (blind census) or a failed census needle => exit 3, nothing runs.
#   NOT covered: submodule contents.
# EXCLUDED  note `reason: <category>: <why>`, category in helper|library|oracle|fake|gate|
#   tool|data (`helper: sourced by <path>`, checked by the shell model); a test-named file
#   needs `override:`. The set is pinned by config/full_suite_excluded.lock; a change is
#   accepted with --verify-manifest --accept-excluded-change WHO (appended, never replaced, chained);
#   WHO must be an id of the committed config/full_suite_operators.roster, else refused (exit 3).
#   A set last accepted by an id not on that roster ends a run PARTIAL-EXCLUSIONS-UNACCEPTED.
#   Every run lists excluded rows in summary.txt and counts them in the RESULT line.
#   RATCHET (R-05): the number of excluded rows may only SHRINK. config/
#   full_suite_excluded_ratchet_baseline.txt declares `ceiling=<n>` (the most rows allowed; raising it is
#   an explicit reviewed commit, never a silent bump) and `adopted_rows=<n>` (the fixed count at adoption);
#   an absent or half-declared file is refused, never read as "no limit". A row ADDED since the accepted
#   review needs its own line in config/full_suite_excluded_items.tsv (path TAB tracked-item-id TAB reason
#   a reviewer can falsify — a placeholder id or reason is refused), and an acceptance that grows the set
#   past the adopted count must name that tracked item with --accept-excluded-item. An acceptance line in
#   force may carry no free-text parenthetical: "accepted_by=<who> (pending review)" is not a review.
# MEMBERSHIP  a member must be run by its covered_by entry according to a shell model
#   (lexer + parser + abstract interpreter over executable code; comments, heredoc bodies
#   and quoted text are not code). The model also tracks whether each invocation's exit
#   status reaches a decision (script status, if/while, a reacting && / ||, $? / PIPESTATUS
#   that is used, set -e / pipefail); `! cmd`, an if with only true/:/echo/printf branches and a
#   status only printed or stored unused throw it away; such a member is also run ALONE.
#   Heavy names (mutation mutant mutate chaos stress perf meta_test smoke) are tier heavy
#   unless `override:`; members of heavy entries are heavy.
# RUN_ALL  runall-whole (run once) | runall-quick (default --quick, full without; members
#   that --quick drops are listed SKIPPED-heavy "dropped by --quick of X") | runall-members
#   (default: its default members run alone; full: the run_all once).
# TOPOLOGY  `git submodule status --recursive` is read first; an uninitialised, conflicted,
#   drifted (+) or missing-commit submodule, an unknown flag, an unparseable status line, or a failing status
#   command, is a gap: exit 9 REFUSED-TOPOLOGY, nothing runs, unless
#   --allow-topology-gaps (then PARTIAL-TOPOLOGY, exit 8). Paths are never cut out of the status
#   text (git prints them unquoted): they come from `git ls-files -s -z` (recursive, read as the bytes git
#   gave), and a status line that does not name exactly one of them is the gap "unparseable git submodule
#   status line"; a path containing a newline (git prints it across lines) and a path named by two status
#   lines are gaps of their own. See the guide for preparing a
#   checkout cheaply with `git clone --shared` and local submodule urls.
# IDENTITY  head=<sha12> subs=<hash> dirty=<clean|hash|unknown> is printed, stored in every
#   record and in every RESULT line; a non-empty git status (root or any submodule, untracked
#   included) ends the run PARTIAL-DIRTY-TREE (exit 10), never PASS-FULL.
#   The identity (HEAD of root and submodules, root status) is re-checked before every unit and
#   at the end; any change stops the run and ends FAIL (exit 1). Roster and lock: no symlinks.
# CACHE  --cache {off,shadow,verify} [--cache-dir DIR] (default off). shadow records, next to each REAL result, whether the unit's input-hash key
#   would have been a verdict-cache hit; verify also fails the run (exit 1) when a would-hit's cached result differs from the fresh one
#   or the store is tampered. NO verdict is ever reused (section 11.4.40); `--cache use` is refused. docs/guides/full_suite_verdict_cache_adapter.md.
#   --affected-base REF (needs --cache shadow|verify) adds a second observation: per unit, whether an affected-set selector would have skipped it
#   (declared inputs, own script and mutants all untouched since REF); a would-skip unit that FAILs fresh is a disagreement. Nothing is skipped.
#   The release path (--include-heavy) refuses --cache and --affected-base (exit 2); --affected-base with --snapshot is refused too (exit 2).
# SNAPSHOT  --snapshot runs the SAME suite against a FROZEN COPY of the tracked tree instead of the
#   live checkout, so a concurrent writer can no longer invalidate the run mid-flight. The freeze is
#   `git archive HEAD` extracted into
#   ${FULL_SUITE_SNAPSHOT_DIR:-${TMPDIR:-/tmp}}/full_suite_snapshot.<repo>-<source head12> and
#   committed into its own throwaway git work tree with a FIXED identity and the source commit's own
#   date, so the SAME source HEAD always yields the SAME snapshot commit (deterministic: measured
#   twice on this repository, both 38e536b7f1d772ad9cf2640a48a7d13c45310fb2 for head f489be50f2d6).
#   Everything then runs THERE: the section 11.4.46 recent-work validator and the engine are the
#   SNAPSHOT's OWN copies, the engine's --root is the snapshot, and the recent-work artefact therefore
#   keys to the SNAPSHOT's fingerprint (its own HEAD + its own clean tree) instead of a HEAD that
#   writers keep moving. WHAT THE FREEZE CONTAINS: the tracked files only (measured 13,627 of this
#   repository's 13,656 `git ls-files` entries; the 29 absent are submodule gitlinks, whose working
#   trees are NOT copied, so the engine sees no submodules and a unit that needs one reports through
#   the section 11.4.69 vocabulary instead of a fabricated pass). The freeze is VERIFIED before it is
#   trusted: the file sets must be equal and the snapshot must commit clean, else exit 2.
#   WHAT IT IS NOT: not a weaker run. The section 11.4.46 refusal is unchanged -- the snapshot must
#   carry a fresh artefact -- so --snapshot WRITES that artefact inside the freeze (the recent-work
#   tests really run, there) and still refuses with exit 12 when the verdict is not PASS, unless
#   --allow-unvalidated-recent-work is given (announced, PARTIAL). Because the snapshot head is
#   deterministic, its artefact is REUSED by a later run of the same source HEAD within --ttl-hours
#   (the live path's own freshness rule), so a re-run does not redo the recent-work tests.
#   LIMITS, stated rather than discovered: the freeze has ONE commit, so `git blame` on docs/Fixed.md
#   collapses to that commit's date and the recent window becomes a SUPERSET, capped by --max-items
#   and reported by the validator, never silent; the snapshot is removed on exit unless
#   --snapshot-keep; an existing snapshot directory is refused rather than overwritten, and
#   --snapshot-refresh rebuilds it (a killed run leaves one behind); writes inside the freeze are
#   discarded with it. Free space on the receiving volume is measured FIRST and the mode refuses
#   below ${FULL_SUITE_SNAPSHOT_MIN_FREE_MB:-4096} (section 12.9; the measured cost of this
#   repository's freeze is ~350 MB -- a 209 MB extracted tree plus its git objects).
# VERDICTS  PASS | FAIL | SKIP(reason) | TIMEOUT | ERROR | SKIPPED-heavy | NOT-RUN.
#   TIMEOUT only from the runner's own timer; 124/137/signal deaths are ERROR. rc 77 is
#   SKIP; a node/bats unit with no such runner installed is SKIP runner_not_installed.
#   TOPOLOGY-ABSENT units: a unit whose REQUIRED topology is absent (a device, a mount, a network
#   path, a prepared index/DB, a credential, an optional external tool) reports SKIP with a code
#   from the closed section 11.4.69 set -- geo_restricted, operator_attended, hardware_not_present,
#   topology_unsupported, network_unreachable_external, feature_disabled_by_config,
#   artifact_not_yet_built -- never FAIL: a FAIL there makes a green full suite impossible on a
#   clean host and trains people to ignore red. The unit prints `SKIP reason=<code>` as its last
#   non-empty line and exits 77 (that is the ONLY way in: any other non-zero status is FAIL). The
#   runner does not police the code, so the unit validates it against the closed set itself and
#   carries a self-check proving that a skip never hides a real failure (section 11.4.201); see
#   the guide's "Topology the units need" section and the t_skip precedent in
#   scripts/codegraph/tests/lib_test.sh.
#   A go-test unit ALWAYS runs. A FAIL (rc 1, output complete, no vendor/, run with the
#   runner's GOPROXY=off + GOFLAGS=-mod=readonly) whose every output line is in the closed
#   "needs network" grammar (go: downloading / module lookup disabled by GOPROXY=off /
#   [setup failed] / ok / no test files) is SKIP network_unreachable_external,
#   verdict_source go-test-output (go_test_needs_network named; see guide). Any other line
#   (a test failure, missing go.sum entry, go.mod requires go >=) keeps it FAIL.
#   rc 0: a structural parser over the last 12 non-empty DISPLAY lines (CR overwrites, ANSI
#   CSI/OSC and control bytes removed). Lines are classified by grammar: summary (whole line
#   covered by counter items, status words, filler, label, trailing comment), TAP `not ok`,
#   headed failure (RESULT|VERDICT|SUMMARY|STATUS|OVERALL|RUN_ALL|TOTAL with a fail word),
#   fail signal (any other fail word), description. TAP / headed failure => FAIL; the LAST
#   summary decides (failed>0, NOT ok N>0, FAIL word => FAIL); a disagreeing earlier summary
#   or a fail signal after it => ERROR; zero tests, inconsistent counts => ERROR; only skips
#   => SKIP; no summary + fail signal => ERROR unparsed_fail_signal; no summary, no signal
#   => PASS verdict_source=exit-code-only (counted and named). A fail word never yields PASS.
#   Crash text (AssertionError, Segmentation fault, command not found, core dumped, Permission
#   denied, Killed) is a fail signal; so is a fail word painted over by a CR progress update.
#   Output over --log-cap-mb (default 64) => ERROR log_overflow; streamed, 1 MiB tail kept.
# ISOLATION  `nice -n 15 ionice -c3`, own session, stdin /dev/null, clean environment
#   (PATH LANG LC_ALL LC_CTYPE TERM USER LOGNAME TZ + --env-extra NAMEs + the operator-declared
#   passthrough file config/full_suite_env_passthrough.tsv or --env-passthrough FILE: var/tool/searchdir
#   rows, secret-looking names refused; see the runner guide), fresh HOME /
#   TMPDIR / XDG_* per unit, per-unit token; leaked token-holding processes are killed and
#   counted; process-group signals assert pgid > 1 (section 11.4.263); per-unit dirs are
#   removed with safe_rm_rf (section 11.4.287).
# KNOWN  config/full_suite_known_failures.tsv: exact path + signature; recomputed at every
#   report from the current table and the log (sha256 checked). Signature `reason:<code>+tracked`
#   also needs every "[tracked <id>]" token in the log to name the row's id (at least one).
#   --check-known-open [--db FILE]: exit 1 names a row whose tracked item is closed or unknown in
#   the workable-items DB (default docs/workable_items.db), 2 when the DB is absent or empty.
# RESULTS + RESUME  <out>/results.jsonl (schema fsr/4, hash-chained, seq numbered; a break
#   is exit 2, a torn last line is dropped with a WARN), one log per record, an exclusive
#   lock on <out>/.lock. Reuse key: unit (the structure path + args), HEAD sha, tree hash (status, diff, untracked,
#   submodule status+diff recursive, ignored files of the root except __pycache__ *.pyc .pytest_cache
#   qa-results/), runner hash, context hash (manifest + known table + excluded lock bytes).
#   Disagreeing records of one key => NONDETERMINISTIC (worst verdict counts); a resume never
#   upgrades. The chain has no external anchor: a forged record with a recomputed chain is
#   not detected (section 11.4.268(C)). Governance files are read by one reader (split on LF only, CRLF kept
#   readable, any other line-breaking character refused); every output line is escaped (no forged lines).
# OUTPUT  default ${XDG_CACHE_HOME:-$HOME/.cache}/full_suite_runner/<repo>-<sha12>-<tree12>;
#   an --out inside the repository is refused.
# EXIT / RESULT line
#   0 PASS-FULL             every unit run, none skipped, nothing unexplained, no KNOWN
#   1 FAIL                  unexplained FAIL/TIMEOUT/ERROR/NONDETERMINISTIC, tree or identity changed
#   2                       usage, configuration, results-integrity or lock error
#   3 MANIFEST-MISMATCH     census/manifest/rule/excluded-lock problem, blind census, needle
#   4 PARTIAL-NOT-RUN       some units not run (--only, interrupted)
#   5 PARTIAL-DEFAULT-SET   default set clean, heavy units NOT run
#   6 PARTIAL-SKIPS         nothing failed but >=1 unit SKIPPED (listed in summary.txt)
#   7 PASS-FULL-WITH-KNOWN  every unit run, none skipped, every failure matched a KNOWN row
#   8 PARTIAL-TOPOLOGY      run with submodule gaps (--allow-topology-gaps)
#   9 REFUSED-TOPOLOGY      submodule gaps, no --allow-topology-gaps; nothing run
#  10 PARTIAL-DIRTY-TREE    the tree differs from HEAD / the recorded submodule commits
#  11 PARTIAL-EXCLUSIONS-UNACCEPTED  excluded set not accepted by a rostered operator
#  12 REFUSED-RECENT-WORK   section 11.4.46 precondition: this root carries a workable-items tracker
#                          (docs/Issues.md or docs/Fixed.md) and NO FRESH recent-work validation
#                          artefact covers this exact tree (HEAD + working-tree state). Nothing was
#                          run. Remedy: scripts/testing/recent_work_validate.sh --write, then re-run.
#                          Under --snapshot the same refusal applies to the SNAPSHOT's fingerprint,
#                          after the validator has been RUN there (its artefact covers the freeze, not
#                          the live tree, so a concurrent writer cannot stale it).
#                          --allow-unvalidated-recent-work runs anyway and labels the run
#                          PARTIAL-RECENT-WORK (the decision is announced, recorded in the RESULT
#                          line and never counted as a section 11.4.40 full retest).
#  13 PASS-FULL-WITH-TOPOLOGY-GAPS  every unit run, every SKIP is a member of the reviewed topology map
#                          config/full_suite_topology_skips.tsv with its reported reason (section 11.4.135); gaps are
#                          printed as TOPOLOGY-SKIP lines; one unmapped SKIP keeps exit 6. --topology-map FILE.
#   Exits 4-8, 10, 11, 12 end with "-- not a section 11.4.40 full retest". Exit 0 of a run with
#   --include-heavy is a section 11.4.40 retest; exit 13 is the same full run with honest, listed topology gaps
#   (every unit run, the SKIP members named): release_all.sh records it as rc 13 and the release changelog must list every gap.
# USAGE  run_full_suite.sh [--root DIR] [--out DIR] [--timeout SEC] [--include-heavy] [--preflight]
#   --preflight: run only the cheap refusals (recent-work artefact exit 12, manifest classification exit 3), no unit.
#          [--known FILE] [--manifest FILE] [--rerun-nonpass] [--only REGEX]
#          [--jobs auto|N] [--log-cap-mb N] [--env-extra NAME]... [--env-passthrough FILE] [--list] [--allow-topology-gaps]
#          [--allow-unvalidated-recent-work]
#          [--verify-manifest [--accept-excluded-change WHO [--accept-excluded-item ID]]]] [--sync-guide]
#          [--generate-manifest [--write]] [--check-known-open [--known FILE] [--db FILE]]
#          [--snapshot [--snapshot-refresh] [--snapshot-keep]]
#   --snapshot: run against a frozen copy of the tracked tree (see SNAPSHOT above). --root then names
#   the SOURCE tree to freeze, not the tree to test.
#   --snapshot-refresh: rebuild an existing snapshot directory instead of refusing it.
#   --snapshot-keep: leave the snapshot on disk when the run ends (its path is printed), for a re-run
#   or a post-mortem.
#   --timeout: positive integer seconds per unit (default 900; run_all and Go units 2x). A unit listed in
#   config/full_suite_unit_timeouts.tsv (path, seconds, evidence) gets max(that default, its row): the table only raises.
#   Scratch for per-unit homes: $FULL_SUITE_TMPDIR, else $TMPDIR, else /tmp.
# SELFTEST  bash tests/test_run_full_suite.sh ; paired mutations:
#   bash tests/test_run_full_suite_mutations.sh [ID ...]
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 2

# ── section 11.4.46 precondition: the RECENT work must be validated before the full suite runs ──
# The anchor makes this binding: "full suite runs ONLY after" the recent work is re-validated, and
# the suite must REFUSE to start without the artefact that proves it. The audit at
# docs/qa/mandated_artefact_audit_2026-12-05/AUDIT.md recorded the mandated helper as a silent gap;
# this block is the seam that makes the rule real on the only path a full retest is started from.
#
# Scope, stated so the refusal can never be a section 11.4.201(1) false positive:
#   * RUN modes only. --list, --verify-manifest, --sync-guide, --generate-manifest,
#     --check-known-open and --help/-h inspect configuration and run no unit, so they stay usable on
#     a tree with no artefact (the runner's own self-test and CI manifest checks depend on that).
#   * ROOTS THAT CARRY A TRACKER only. The precondition is defined over docs/Issues.md, docs/Fixed.md
#     and docs/CONTINUATION.md; a fixture repository with no tracker has no recent work to validate.
#   * AN EXPLICIT, ANNOUNCED OVERRIDE (--allow-unvalidated-recent-work) is recorded, never silent.
#   * THE TREE THAT IS VALIDATED IS THE TREE THAT RUNS. Under --snapshot both are the freeze, because
#     the validator is invoked with --root <snapshot>: the artefact binds to the snapshot's own HEAD and
#     tree state, which no concurrent writer can move.
affected_opt=0 rws_run=1 root_opt="" allow_rw=0 snap_mode=0 snap_refresh=0 snap_keep=0 help_opt=0 preflight=0
rws_prev=""
for a in "$@"; do
    case "$a" in
        --list|--verify-manifest|--sync-guide|--generate-manifest|--check-known-open) rws_run=0 ;;
        -h|--help) rws_run=0; help_opt=1 ;;
        --allow-unvalidated-recent-work) allow_rw=1 ;;
        --snapshot) snap_mode=1 ;;
        --preflight) preflight=1 ;;
        --snapshot-refresh) snap_refresh=1 ;;
        --snapshot-keep) snap_keep=1 ;;
        --affected-base|--affected-base=*) affected_opt=1 ;;
    esac
    [ "$rws_prev" = "--root" ] && root_opt="$a"
    rws_prev="$a"
done
unset rws_prev
# F1 (review): --preflight answers "the recent-work check and the manifest check pass"; a mode that skips the
# recent-work check (rws_run=0) would make that claim without running it, so the combination is refused.
if [ "$preflight" -eq 1 ] && [ "$rws_run" -eq 0 ]; then
    printf 'run_full_suite: --preflight cannot be combined with --list, --verify-manifest, --sync-guide, --generate-manifest, --check-known-open or --help (those skip the recent-work check, so an OK answer would be false).\n' >&2
    exit 2
fi

# ── --snapshot: run the same suite against a FROZEN copy of the tracked tree (section 11.4.40) ──
# WHY, as measured (2026-12-06): the section 11.4.46 marker binds to `HEAD + working-tree status`
# (scripts/testing/recent_work_validate.py: fingerprint()), so ANY writer that touched the live
# checkout after the artefact was written turns a correct artefact into `RECENT-WORK: STALE` and the
# full retest into `REFUSED-RECENT-WORK (exit 12)`. Measured on this repository: `--check` answered
# `RECENT-WORK: MISSING` for head f489be50f2d6 and the wrapper exited 12 with nothing run.
# The refusal itself is CORRECT and STAYS -- a live-tree retest must prove the tree it tests. What was
# missing is a TARGET THAT CANNOT MOVE UNDER THE RUN, which --snapshot supplies; the marker then keys
# to the snapshot's fingerprint because the validator runs with --root <snapshot>.
if [ "$preflight" -eq 1 ] && [ "$snap_mode" -eq 1 ]; then
    printf 'run_full_suite: --preflight inspects the live tree and cannot be combined with --snapshot (the snapshot validates its own freeze).\n' >&2
    exit 2
fi
if [ "$affected_opt" -eq 1 ] && [ "$snap_mode" -eq 1 ]; then
    printf 'run_full_suite: --affected-base cannot be combined with --snapshot (the ref would resolve inside the fresh one-commit snapshot repository, not the source repository).\n' >&2
    exit 2
fi
if [ "$snap_refresh" -eq 1 ] && [ "$snap_mode" -eq 0 ]; then
    printf 'run_full_suite: --snapshot-refresh needs --snapshot.\n' >&2
    exit 2
fi
if [ "$snap_keep" -eq 1 ] && [ "$snap_mode" -eq 0 ]; then
    printf 'run_full_suite: --snapshot-keep needs --snapshot.\n' >&2
    exit 2
fi

snap_root="" rws_root="" rws_validator="$HERE/testing/recent_work_validate.sh"
snap_drop() {
    [ -n "${snap_root:-}" ] || return 0
    # The snapshot lives under the temp root, so hand safe_rm_rf that temp root as TMPDIR: the depth
    # bonus it grants there is what lets a one-component directory under /tmp be removed at all.
    if TMPDIR="$(dirname "$snap_root")" safe_rm_rf "${snap_root:?}" >/dev/null 2>&1; then return 0; fi
    printf 'run_full_suite: WARNING -- the snapshot could not be removed: %s\n' "$snap_root" >&2
    printf '  Remove it by hand, or re-run with --snapshot --snapshot-refresh.\n' >&2
}
if [ "$snap_mode" -eq 1 ] && [ "$help_opt" -eq 0 ]; then
    if [ -n "$root_opt" ]; then
        snap_src="$(cd "$root_opt" 2>/dev/null && pwd)" || snap_src=""
    else
        snap_src="$(cd "$HERE/.." && pwd)" || snap_src=""
    fi
    [ -n "$snap_src" ] || {
        printf 'run_full_suite: --snapshot: no such --root %s\n' "${root_opt:-<default>}" >&2
        exit 2
    }
    if ! git -C "$snap_src" rev-parse --git-dir >/dev/null 2>&1; then
        printf 'run_full_suite: --snapshot needs a git work tree (the freeze is `git archive HEAD`); %s is not one.\n' "$snap_src" >&2
        exit 2
    fi
    snap_src_head="$(git -C "$snap_src" rev-parse HEAD 2>/dev/null | tr -d '[:space:]')"
    [ -n "$snap_src_head" ] || {
        printf 'run_full_suite: --snapshot: %s has no HEAD commit to freeze.\n' "$snap_src" >&2
        exit 2
    }
    snap_src12="$(printf '%s' "$snap_src_head" | cut -c1-12)"
    # The freeze takes the SOURCE COMMIT'S OWN DATE, never "now": that is what makes the snapshot
    # commit reproducible, and a reproducible commit is what lets a later run of the same source HEAD
    # reuse the artefact the earlier one wrote.
    snap_date="$(git -C "$snap_src" log -1 --format=%cI "$snap_src_head" 2>/dev/null | tr -d '[:space:]')"
    [ -n "$snap_date" ] || snap_date="@{0} +0000"
    snap_name="$(basename "$snap_src" | sed 's/[^A-Za-z0-9._-]/-/g')"
    snap_parent="${FULL_SUITE_SNAPSHOT_DIR:-${TMPDIR:-/tmp}}"
    snap_need_mb="${FULL_SUITE_SNAPSHOT_MIN_FREE_MB:-4096}"
    case "$snap_need_mb" in ''|*[!0-9]*)
        printf 'run_full_suite: FULL_SUITE_SNAPSHOT_MIN_FREE_MB must be a whole number of MiB, got %s\n' "$snap_need_mb" >&2
        exit 2 ;;
    esac
    mkdir -p "$snap_parent" 2>/dev/null || {
        printf 'run_full_suite: --snapshot: cannot create %s\n' "$snap_parent" >&2
        exit 2
    }
    snap_free_mb="$(df -Pk "$snap_parent" 2>/dev/null | awk 'NR==2 {print int($4 / 1024)}')"
    case "$snap_free_mb" in ''|*[!0-9]*)
        printf 'run_full_suite: --snapshot: cannot measure free space on %s (section 12.9 fails closed)\n' "$snap_parent" >&2
        exit 2 ;;
    esac
    if [ "$snap_free_mb" -lt "$snap_need_mb" ]; then
        printf 'run_full_suite: --snapshot REFUSED (section 12.9): %s MiB free on %s, the declared floor is %s MiB.\n' \
            "$snap_free_mb" "$snap_parent" "$snap_need_mb" >&2
        printf '  Lower the floor with FULL_SUITE_SNAPSHOT_MIN_FREE_MB, or point FULL_SUITE_SNAPSHOT_DIR at a roomier volume.\n' >&2
        exit 2
    fi
    . "$HERE/lib/safe_rm.sh" 2>/dev/null || {
        printf 'run_full_suite: --snapshot needs scripts/lib/safe_rm.sh (section 11.4.287) beside this script.\n' >&2
        exit 2
    }
    snap_root="$snap_parent/full_suite_snapshot.$snap_name-$snap_src12"
    if [ -e "$snap_root" ]; then
        if [ "$snap_refresh" -eq 0 ]; then
            printf 'run_full_suite: --snapshot: %s already exists (a killed run leaves one behind).\n' "$snap_root" >&2
            printf '  Rebuild it: --snapshot --snapshot-refresh\n' >&2
            exit 2
        fi
        TMPDIR="$snap_parent" safe_rm_rf "${snap_root:?}" >/dev/null 2>&1 || {
            printf 'run_full_suite: --snapshot: cannot clear the stale snapshot %s (section 11.4.287 refused).\n' "$snap_root" >&2
            exit 2
        }
    fi
    mkdir -p "$snap_root" || { printf 'run_full_suite: --snapshot: cannot create %s\n' "$snap_root" >&2; exit 2; }
    trap snap_drop EXIT
    # pipefail inside a subshell: `git archive` and `tar` are one operation, and either half failing
    # must refuse the freeze (a half-extracted tree read as a full one is the section 11.4.201 false pass).
    # The COMMIT IS THE CAPTURED SHA, never the symbolic `HEAD`: `HEAD` is what a concurrent writer
    # moves, so `archive HEAD` could freeze the NEW commit while this run still labels the freeze with
    # the OLD `source_head` -- a snapshot whose reported fingerprint names bytes it does not hold. A
    # bare sha is immutable, so the freeze and the label are the same tree by construction.
    if ! ( set -o pipefail; git -C "$snap_src" archive --format=tar "$snap_src_head" | tar -x -C "$snap_root" ); then
        printf 'run_full_suite: --snapshot: extracting `git archive` of %s failed.\n' "$snap_src_head" >&2
        exit 2
    fi
    # The freeze becomes its own git work tree because the engine's census, topology and identity all
    # read git (scripts/full_suite/run_full_suite.py: `rev-parse --git-dir`, `ls-files`, `submodule
    # status`); a bare extracted directory is refused by the engine ("census impossible ... not a git
    # work tree"). Config is pinned away from the host so a global template, hook or gpg setting cannot
    # change the result, and `add -A -f` is deliberate: every extracted file IS a tracked file, so an
    # ignore rule must not drop it from the freeze.
    snap_git() {
        GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
        GIT_AUTHOR_NAME=full-suite-snapshot GIT_AUTHOR_EMAIL=snapshot@constitution.invalid \
        GIT_COMMITTER_NAME=full-suite-snapshot GIT_COMMITTER_EMAIL=snapshot@constitution.invalid \
        GIT_AUTHOR_DATE="$snap_date" GIT_COMMITTER_DATE="$snap_date" \
        git -C "$snap_root" -c commit.gpgsign=false -c core.autocrlf=false "$@"
    }
    if ! snap_git init -q -b main >/dev/null 2>&1; then
        if ! snap_git init -q >/dev/null 2>&1; then
            printf 'run_full_suite: --snapshot: cannot initialise a git work tree in %s\n' "$snap_root" >&2
            exit 2
        fi
        snap_git symbolic-ref HEAD refs/heads/main >/dev/null 2>&1 || true
    fi
    if ! snap_git add -A -f >/dev/null 2>&1; then
        printf 'run_full_suite: --snapshot: staging the freeze failed in %s\n' "$snap_root" >&2
        exit 2
    fi
    if ! snap_git commit -q --allow-empty -m "full-suite snapshot of $snap_src_head (tracked tree; no submodule working trees)" >/dev/null 2>&1; then
        printf 'run_full_suite: --snapshot: committing the freeze failed in %s\n' "$snap_root" >&2
        exit 2
    fi
    snap_head="$(git -C "$snap_root" rev-parse HEAD 2>/dev/null | tr -d '[:space:]')"
    snap_dirty="$(git -C "$snap_root" status --porcelain 2>/dev/null | wc -l | tr -d '[:space:]')"
    snap_files="$(git -C "$snap_root" ls-files 2>/dev/null | wc -l | tr -d '[:space:]')"
    # The expectation is counted from the PINNED COMMIT's tree, never from the index: `git ls-files`
    # reads the INDEX, which a concurrent `git add` mutates without touching any commit, so a writer
    # that merely STAGED one file made this freeze REFUSE a tree it had extracted correctly (measured:
    # files=11 source-files=12, exit 2 -- the section 11.4.201(1) false refusal). `ls-tree -r` of an
    # immutable sha cannot move under the run. KNOWN LIMIT, stated not hidden: `git archive` honours
    # `export-ignore` attributes, so a repository that declares them counts higher here and would be
    # refused; this tree declares none, and the refusal message prints both counts so it is diagnosable.
    snap_src_files="$(git -C "$snap_src" ls-tree -r "$snap_src_head" 2>/dev/null | awk '$1 != "160000"' | wc -l | tr -d '[:space:]')"
    # CONTROL NEEDLES (section 11.4.273): a snapshot that silently lost files, or that does not commit
    # clean, would make every later PASS describe bytes nobody reviewed. Both must hold before the
    # freeze is trusted; a missing gitlink COUNT is not a defect (submodule working trees are not copied
    # by design), so the comparison is against non-gitlink entries.
    if [ -z "$snap_head" ] || [ "$snap_dirty" != "0" ] || [ "$snap_files" != "$snap_src_files" ] \
        || [ "$snap_files" = "0" ]; then
        printf 'run_full_suite: --snapshot: the freeze did not verify (head=%s dirty=%s files=%s source-files=%s); refusing.\n' \
            "${snap_head:-none}" "$snap_dirty" "$snap_files" "$snap_src_files" >&2
        exit 2
    fi
    printf 'run_full_suite: SNAPSHOT source_head=%s snapshot_head=%s snapshot_tree=clean files=%s root=%s\n' \
        "$snap_src12" "$(printf '%s' "$snap_head" | cut -c1-12)" "$snap_files" "$snap_root"
    rws_root="$snap_root"
    # Run the freeze's OWN validator, so the rule and the tree being certified are the same bytes.
    if [ -f "$snap_root/scripts/testing/recent_work_validate.sh" ]; then
        rws_validator="$snap_root/scripts/testing/recent_work_validate.sh"
    fi
    if [ "$snap_keep" -eq 1 ]; then
        printf 'run_full_suite: SNAPSHOT kept at %s (a later --snapshot of the same source head will reuse it).\n' "$snap_root"
        # --snapshot-keep is a PROMISE made here, once the freeze has VERIFIED, so it must hold on EVERY
        # exit path from this point -- not only on the one that reaches the engine launch (which was the
        # sole disarm). Measured 2026-12-07: a real run printed "SNAPSHOT kept at ..." and then exited 12
        # at the section 11.4.46 gate, and the EXIT trap deleted the freeze anyway; the same drop was
        # reproduced on a 3-file fixture exiting 2 at "the freeze carries no engine". The copy
        # contradicted itself and the extraction was thrown away (section 11.4.6). A freeze that FAILED
        # verification is still dropped: nothing is promised for it, and --snapshot-refresh clears a
        # leftover from a killed run.
        trap - EXIT
    fi
fi
if [ "$rws_run" -eq 1 ]; then
    [ -n "$rws_root" ] || rws_root="${root_opt:-$(cd "$HERE/.." && pwd)}"
    if [ -f "$rws_root/docs/Issues.md" ] || [ -f "$rws_root/docs/Fixed.md" ]; then
        rws_out="$(bash "$rws_validator" --check --root "$rws_root" 2>&1)"
        rws_rc=$?
        # A snapshot is EPHEMERAL: nobody can write its artefact out of band, so the mode runs the
        # validator in place first (the recent-work tests really execute against the freeze) and only
        # then applies the unchanged freshness rule. A re-run of the same source head finds the earlier
        # artefact FRESH -- the deterministic snapshot head is what makes that reuse correct.
        if [ "$rws_rc" -ne 0 ] && [ -n "$snap_root" ]; then
            printf 'run_full_suite: SNAPSHOT recent-work artefact missing/stale for %s -- writing it inside the freeze (the validator\x27s own tests run there).\n' \
                "$(printf '%s' "$snap_head" | cut -c1-12)" >&2
            # STREAM the validator's own progress to stderr. The recent-work tests can take many minutes,
            # and a long op that prints nothing is indistinguishable from a hung one (section 11.4.232(C));
            # the log is also kept so the verdict line can be re-read. pipefail inside the subshell keeps
            # the VALIDATOR's status (a bare pipeline would report tee's).
            rws_write_log="$(dirname "$snap_root")/.recent_work_write.$$.log"
            rws_write_rc=0
            ( set -o pipefail; bash "$rws_validator" --write --root "$rws_root" 2>&1 | tee "$rws_write_log" >&2 ) \
                || rws_write_rc=$?
            printf 'run_full_suite: SNAPSHOT recent-work --write rc=%s last: %s\n' "$rws_write_rc" \
                "$(tail -n 1 "$rws_write_log" 2>/dev/null)" >&2
            rm -f "${rws_write_log:?}"
            rws_out="$(bash "$rws_validator" --check --root "$rws_root" 2>&1)"
            rws_rc=$?
        fi
        if [ "$rws_rc" -ne 0 ] && [ "$allow_rw" -eq 0 ]; then
            printf '%s\n' "$rws_out" >&2
            printf 'run_full_suite: RESULT: REFUSED-RECENT-WORK (exit 12) -- section 11.4.46 requires the RECENT work to be validated before a full-suite run, and no fresh artefact covers this tree (HEAD + working-tree state). NOTHING WAS RUN.\n' >&2
            if [ -n "$snap_root" ]; then
                printf '  The tree this run would certify is the snapshot %s.\n' "$snap_root" >&2
                printf '  Its validator was already run there; a non-PASS verdict is the reason for this refusal.\n' >&2
            else
                printf '  Remedy: bash %s/testing/recent_work_validate.sh --write --root %s\n' "$HERE" "$rws_root" >&2
            fi
            printf '  Override (announced, never a section 11.4.40 retest): --allow-unvalidated-recent-work\n' >&2
            exit 12
        fi
        if [ "$rws_rc" -ne 0 ]; then
            printf 'run_full_suite: RECENT-WORK OVERRIDDEN (--allow-unvalidated-recent-work) -- this run is PARTIAL-RECENT-WORK, NOT a section 11.4.40 full retest.\n' >&2
            printf '%s\n' "$rws_out" >&2
        else
            printf 'run_full_suite: %s\n' "$rws_out"
        fi
    fi
fi

# Strip the section 11.4.46 flag: the engine does not take it, and the decision it records has been
# announced above. In --snapshot mode the snapshot flags and the caller's --root also have to go: the
# ONLY root the engine may see is the freeze, else a caller could freeze one tree and test another
# (the section 11.4.108 artifact-layer rule applied to the retest target itself). Everything else is
# forwarded to the engine verbatim.
rws_argv=()
if [ -n "$snap_root" ]; then
    rws_skip=0
    for a in "$@"; do
        if [ "$rws_skip" -eq 1 ]; then rws_skip=0; continue; fi
        case "$a" in
            --root) rws_skip=1; continue ;;
            --snapshot|--snapshot-refresh|--snapshot-keep|--allow-unvalidated-recent-work) continue ;;
        esac
        rws_argv+=("$a")
    done
    unset rws_skip
    rws_argv=(--root "$snap_root" "${rws_argv[@]+"${rws_argv[@]}"}")
else
    for a in "$@"; do
        [ "$a" = "--allow-unvalidated-recent-work" ] || [ "$a" = "--preflight" ] || rws_argv+=("$a")
    done
fi
unset a

# --preflight (CON-PENDING-CYCLE-TIME): the two cheap refusals of a multi-hour retest, answered in seconds and
# BEFORE any unit runs: the section 11.4.46 recent-work artefact (exit 12, checked above) and the manifest
# classification (--verify-manifest of the engine: census, manifest, excluded lock, plan in both modes; exit 3).
# It weakens nothing: the real run repeats both checks unchanged. Exit 0 prints PREFLIGHT-OK and means only
# "these two refusals will not fire now" -- never that the retest would pass.
if [ "$preflight" -eq 1 ]; then
    python3 -I -B "$HERE/full_suite/run_full_suite.py" --verify-manifest "${rws_argv[@]+"${rws_argv[@]}"}"
    pf_rc=$?
    if [ "$pf_rc" -eq 0 ] && [ "$allow_rw" -eq 1 ]; then
        printf 'run_full_suite: PREFLIGHT-OVERRIDDEN -- the manifest classification passes, but the recent-work check was SKIPPED by --allow-unvalidated-recent-work; this is NOT a pass of the recent-work precondition; no unit was run.\n'
    elif [ "$pf_rc" -eq 0 ]; then
        printf 'run_full_suite: PREFLIGHT-OK -- recent-work precondition and manifest classification pass; no unit was run (the retest itself is unchanged).\n'
    else
        printf 'run_full_suite: PREFLIGHT REFUSED (exit %s) -- NOTHING WAS RUN; fix this before starting the multi-hour retest.\n' "$pf_rc" >&2
    fi
    exit "$pf_rc"
fi

if [ -n "$snap_root" ]; then
    # The freeze's OWN engine, so the retest exercises the snapshot's code, not the live checkout's.
    snap_engine="$snap_root/scripts/full_suite/run_full_suite.py"
    if [ ! -f "$snap_engine" ]; then
        printf 'run_full_suite: --snapshot: the freeze carries no engine at scripts/full_suite/run_full_suite.py\n' >&2
        exit 2
    fi
    # NOT `exec` here: exec REPLACES the shell and the EXIT trap would never run, leaving the freeze on
    # disk silently. Run the engine as a child and re-raise its status, so cleanup happens and the
    # engine's exit code still reaches the caller byte for byte. --snapshot-keep disarms the trap.
    if [ "$snap_keep" -eq 1 ]; then trap - EXIT; fi
    python3 -I -B "$snap_engine" "${rws_argv[@]+"${rws_argv[@]}"}"
    exit $?
fi

exec python3 -I -B "$HERE/full_suite/run_full_suite.py" "${rws_argv[@]+"${rws_argv[@]}"}"
