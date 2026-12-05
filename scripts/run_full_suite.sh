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
#   (PATH LANG LC_ALL LC_CTYPE TERM USER LOGNAME TZ + --env-extra NAMEs), fresh HOME /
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
#                          --allow-unvalidated-recent-work runs anyway and labels the run
#                          PARTIAL-RECENT-WORK (the decision is announced, recorded in the RESULT
#                          line and never counted as a section 11.4.40 full retest).
#   Exits 4-8, 10, 11, 12 end with "-- not a section 11.4.40 full retest". Only exit 0 of a run with
#   --include-heavy is a section 11.4.40 retest.
# USAGE  run_full_suite.sh [--root DIR] [--out DIR] [--timeout SEC] [--include-heavy]
#          [--known FILE] [--manifest FILE] [--rerun-nonpass] [--only REGEX]
#          [--log-cap-mb N] [--env-extra NAME]... [--list] [--allow-topology-gaps]
#          [--allow-unvalidated-recent-work]
#          [--verify-manifest [--accept-excluded-change WHO]] [--sync-guide]
#          [--generate-manifest [--write]] [--check-known-open [--known FILE] [--db FILE]]
#   --timeout: positive integer seconds per unit (default 900; run_all and Go units 2x).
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
rws_run=1 root_opt="" allow_rw=0
rws_prev=""
for a in "$@"; do
    case "$a" in
        --list|--verify-manifest|--sync-guide|--generate-manifest|--check-known-open|-h|--help) rws_run=0 ;;
        --allow-unvalidated-recent-work) allow_rw=1 ;;
    esac
    [ "$rws_prev" = "--root" ] && root_opt="$a"
    rws_prev="$a"
done
unset rws_prev
if [ "$rws_run" -eq 1 ]; then
    rws_root="${root_opt:-$(cd "$HERE/.." && pwd)}"
    if [ -f "$rws_root/docs/Issues.md" ] || [ -f "$rws_root/docs/Fixed.md" ]; then
        rws_out="$(bash "$HERE/testing/recent_work_validate.sh" --check --root "$rws_root" 2>&1)"
        rws_rc=$?
        if [ "$rws_rc" -ne 0 ] && [ "$allow_rw" -eq 0 ]; then
            printf '%s\n' "$rws_out" >&2
            printf 'run_full_suite: RESULT: REFUSED-RECENT-WORK (exit 12) -- section 11.4.46 requires the RECENT work to be validated before a full-suite run, and no fresh artefact covers this tree (HEAD + working-tree state). NOTHING WAS RUN.\n' >&2
            printf '  Remedy: bash %s/testing/recent_work_validate.sh --write --root %s\n' "$HERE" "$rws_root" >&2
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
# announced above. Everything else is forwarded to the engine verbatim.
rws_argv=()
for a in "$@"; do
    [ "$a" = "--allow-unvalidated-recent-work" ] || rws_argv+=("$a")
done
unset a

exec python3 -I -B "$HERE/full_suite/run_full_suite.py" "${rws_argv[@]+"${rws_argv[@]}"}"
