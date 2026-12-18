#!/usr/bin/env bash
# test_real_row_judged.sh -- judges test_real_upstream_fork_register.sh with the full-suite runner's own judge()
#
# Purpose
#   The full-suite row for the real register is only useful if the runner reads its outcome the way
#   the row means it. This test builds fixture repositories in the real layout (the register inputs of
#   this checkout copied by copy_slice() of test_check_upstream_fork_register.py, a fixture
#   Constitution.md, the checker, its renderer and the row under scripts/upstream_forks/), runs the row
#   in each and passes its exit code and output to judge()
#   loaded from scripts/full_suite/run_full_suite.py. Cases:
#     anchor present, register clean          row exit 0,  judge PASS
#     anchor absent, register clean           row exit 77, judge SKIP artifact_not_yet_built
#     anchor present, cited file changed     row exit 1,  judge FAIL
#     anchor absent, cited file changed      row exit 1,  judge FAIL
#     Constitution.md missing                 row exit 1,  judge FAIL
#     anchor heading present, clause (F) renamed (checker BLIND)   row exit 1, judge FAIL
#     a tracked file equal to the path-negative needle (control fails)   row exit 1, judge FAIL
#     Constitution.md mentions 11.4.305 but has no heading (real checker)   row exit 77, judge SKIP
#   and, with a checker DOUBLE in place of the checker (a fixed script that prints given lines and
#   exits with a given code; gate-logic only, section 11.4.289(C)(2)), the row's own defensive layers:
#     heading absent, exit 2, an anchor BLIND without "every other check passed"   FAIL
#     heading absent, exit 3 with the anchor-absent verdict text                 FAIL
#     heading present, PASS-OFFLINE first and FAIL last, exit 3                  FAIL
#     heading present, a "FAIL    " line with PASS-OFFLINE, exit 3               FAIL
#     heading present, the "FAIL    " line on stderr only, exit 3                FAIL
#     heading present, exit 2 with a PASS-OFFLINE verdict line                   FAIL
#     heading present, only 3 controls ok, PASS-OFFLINE exit 3                   FAIL
#     Constitution.md missing, exit 2 with the anchor-absent verdict text        FAIL
#     RX5 heading present, exit 0 with an online PASS verdict                     FAIL
#     RX6 heading absent, exit 0 with an online PASS verdict                      FAIL
#     RX2 heading absent, exit 2 'anchor unavailable' without the section wording FAIL
#   and it checks that the row's closed SKIP code set equals the set scripts/run_full_suite.sh lists.
# Usage
#   bash scripts/upstream_forks/tests/test_real_row_judged.sh
#   ROW_UNDER_TEST, CHECKER_UNDER_TEST and JUDGE_FROM override the row, the checker and the runner file
#   (used by the mutation tool).
# Outputs
#   one ok/FAIL line per case, then "SUMMARY: N passed, M failed".
# Exit
#   0 every case passed; 1 at least one case failed; 2 setup failed.
# Side-effects
#   creates a scratch directory under ${TMPDIR:-/tmp} and removes it on exit; no network.
# Dependencies
#   bash, git, python3 (standard library, sqlite3 module)
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 2
REPO=$(cd "${HERE}/../../.." && pwd) || exit 2
ROW="${ROW_UNDER_TEST:-${HERE}/test_real_upstream_fork_register.sh}"
CHECKER="${CHECKER_UNDER_TEST:-${HERE}/../check_upstream_fork_register.py}"
JUDGE="${JUDGE_FROM:-${REPO}/scripts/full_suite/run_full_suite.py}"
RUNSH="${REPO}/scripts/run_full_suite.sh"
for f in "${ROW}" "${CHECKER}" "${JUDGE}" "${RUNSH}"; do
  [ -f "${f}" ] || { echo "not found: ${f}" >&2; exit 2; }
done
W=$(mktemp -d "${TMPDIR:-/tmp}/tp_row_judged_XXXXXX") || exit 2
trap 'rm -rf -- "${W:?}"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

python3 -I - "${W}" "${ROW}" "${CHECKER}" "${JUDGE}" "${RUNSH}" "${REPO}" <<'PY'
import hashlib, importlib.util, os, re, shutil, sqlite3, subprocess, sys

W, ROW, CHECKER, JUDGE, RUNSH, REPO = sys.argv[1:7]
ENV = dict(os.environ, GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1")
for v in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE"):
    ENV.pop(v, None)

spec = importlib.util.spec_from_file_location("full_suite_runner", JUDGE)
runner = importlib.util.module_from_spec(spec)
try:
    spec.loader.exec_module(runner)
except SystemExit:
    pass

suite_spec = importlib.util.spec_from_file_location(
    "tp_suite", os.path.join(REPO, "scripts/upstream_forks/tests/test_check_upstream_fork_register.py"))
suite = importlib.util.module_from_spec(suite_spec)
suite_spec.loader.exec_module(suite)
F = suite.ANCHOR_F
SOURCE = os.environ.get("SOURCE_REPO") or REPO


def w(g, rel, text):
    p = os.path.join(g, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "w", encoding="utf-8").write(text)


def git(g, *a):
    r = subprocess.run(["git", "-C", g] + list(a), env=ENV, capture_output=True)
    if r.returncode != 0:
        sys.exit("setup: git %s failed" % " ".join(a))


def double(rc, out, err=()):
    """A checker double: prints the given lines and exits with rc (it reads nothing)."""
    return ("import sys\nsys.stdout.write(%r)\nsys.stderr.write(%r)\nsys.exit(%d)\n"
            % ("".join(l + "\n" for l in out), "".join(l + "\n" for l in err), rc))


CTRL = ["CONTROL path-positive  got=True want=True ok", "CONTROL path-negative  got=False want=False ok",
        "CONTROL db-positive    got=True want=True ok", "CONTROL db-negative    got=False want=False ok"]
ABSENT = ("VERDICT: BLIND (anchor unavailable: section 11.4.305 is not in Constitution.md; this register lands "
          "after that anchor; every other check passed (offline: upstream reachability NOT checked): 1 rows)")
PASSOFF = "VERDICT: PASS-OFFLINE (1 register rows, 0 TSV rows, 1 GitHub repositories, 0 failed checks)"


def build(name, anchor="present", checker_double=None):
    g = os.path.join(W, name)
    head = "### §11.4.305 — fixture anchor" if anchor != "renamed-heading" else "### §11.4.399 — other anchor"
    para = F if anchor != "renamed-f" else F.replace("**(F)", "**(Z)", 1)
    # the register names other sections and the checker resolves every section number it reads, so the
    # fixture carries their headings (suite.OTHER_HEADS) and a heading for 11.4.304 (the absent and mention
    # cases already have one as their own head)
    others = suite.OTHER_HEADS + "### §11.4.304 — previous anchor\n\ntext\n\n"
    if anchor in ("absent", "mention"):
        head = "### §11.4.304 — earlier anchor"
        others = suite.OTHER_HEADS
    if anchor == "mention":
        para = "Section 11.4.305 is cited here: §11.4.305 lands later.\n\n" + para
    suite.copy_slice(SOURCE, g)
    if anchor != "missing":
        w(g, "Constitution.md", "# Fixture\n\n%s%s\n\n%s\n\n%s\n\n### §11.4.306 — next\n"
          % (others, head, suite.RULE_A, para))
    os.makedirs(os.path.join(g, "scripts/upstream_forks/tests"), exist_ok=True)
    shutil.copy2(CHECKER, os.path.join(g, "scripts/upstream_forks/check_upstream_fork_register.py"))
    shutil.copy2(os.path.join(os.path.dirname(os.path.abspath(CHECKER)), "render_register.py"),
                 os.path.join(g, "scripts/upstream_forks/render_register.py"))
    shutil.copy2(ROW, os.path.join(g, "scripts/upstream_forks/tests/test_real_upstream_fork_register.sh"))
    git(g, "init", "-q")
    git(g, "add", "-A")
    if checker_double is not None:
        w(g, "scripts/upstream_forks/check_upstream_fork_register.py", checker_double)
    git(g, "add", "-A")
    return g


passed = failed = 0


def case(label, g, want_rc, want_verdict, want_reason=None):
    global passed, failed
    r = subprocess.run(["bash", os.path.join(g, "scripts/upstream_forks/tests/test_real_upstream_fork_register.sh")],
                       env=ENV, capture_output=True, text=True)
    text = r.stdout + r.stderr
    verdict, reason, _src, _counts = runner.judge(r.returncode, False, text, "bash")
    ok = r.returncode == want_rc and verdict == want_verdict and (want_reason is None or reason == want_reason)
    print("%-7s %s (row exit %d, judge %s %s; want %d %s%s)" % (
        "ok" if ok else "FAIL", label, r.returncode, verdict, reason or "-", want_rc, want_verdict,
        " " + want_reason if want_reason else ""))
    if ok:
        passed += 1
    else:
        failed += 1
        for line in text.splitlines()[-8:]:
            print("        | " + line)


case("anchor present, register clean", build("present"), 0, "PASS")
case("anchor absent, register clean", build("absent", "absent"), 77, "SKIP", "artifact_not_yet_built")
EVF = "docs/qa/third_party_register_2026_12_07/kimi_code_upstream.txt"
g = build("present_defect")
open(os.path.join(g, EVF), "a").write("changed\n")
git(g, "add", "-A")
case("anchor present, cited file changed", g, 1, "FAIL")
g = build("absent_defect", "absent")
open(os.path.join(g, EVF), "a").write("changed\n")
git(g, "add", "-A")
case("anchor absent, cited file changed", g, 1, "FAIL")
case("Constitution.md missing", build("missing", "missing"), 1, "FAIL")
case("anchor heading present, clause (F) renamed", build("renamed_f", "renamed-f"), 1, "FAIL")
g = build("needle")
w(g, "docs/findings/zz-fabricated-needle-q9.md", "planted\n")
git(g, "add", "-A")
case("a tracked file equal to the path-negative needle", g, 1, "FAIL")
case("Constitution.md mentions 11.4.305 but has no heading", build("mention", "mention"), 77, "SKIP",
     "artifact_not_yet_built")
# the row's defensive layers, pinned with checker doubles (reviewer round-4 RN3-RN7; RM5, RM7, RM8, RM10)
case("double: heading absent, anchor BLIND without 'every other check passed'",
     build("d_rn3", "absent", double(2, CTRL + ["VERDICT: BLIND (anchor unavailable: section 11.4.305 is not in "
                                                "Constitution.md; this register lands after that anchor)"])), 1, "FAIL")
case("double: heading absent, exit 3 with the anchor-absent verdict", build("d_rn4", "absent", double(3, CTRL + [ABSENT])),
     1, "FAIL")
case("double: PASS-OFFLINE first and FAIL last", build("d_rn5", "present", double(
    3, CTRL + [PASSOFF, "VERDICT: FAIL (1 register rows, 0 TSV rows, 1 GitHub repositories, 1 failed checks)"])), 1, "FAIL")
case("double: a FAIL line with PASS-OFFLINE", build("d_rn6", "present", double(3, CTRL + ["FAIL    x", PASSOFF])),
     1, "FAIL")
case("double: the FAIL line on stderr only", build("d_rn7", "present", double(3, CTRL + [PASSOFF], ["FAIL    x"])),
     1, "FAIL")
case("double: exit 2 with a PASS-OFFLINE verdict", build("d_rm5", "present", double(2, CTRL + [PASSOFF])), 1, "FAIL")
case("double: only 3 controls ok", build("d_rm8", "present", double(3, CTRL[:3] + [
    "CONTROL db-negative    got=True want=False FAILED", PASSOFF])), 1, "FAIL")
case("double: Constitution.md missing with the anchor-absent verdict",
     build("d_rm10", "missing", double(2, CTRL + [ABSENT])), 1, "FAIL")
PASS = "VERDICT: PASS (1 register rows, 0 TSV rows, 1 GitHub repositories, 0 failed checks)"
case("double RX5: heading present, exit 0 with an online PASS verdict (the row runs offline)",
     build("d_rx5", "present", double(0, CTRL + [PASS])), 1, "FAIL")
case("double RX6: heading absent, exit 0 with an online PASS verdict",
     build("d_rx6", "absent", double(0, CTRL + [PASS])), 1, "FAIL")
case("double RX2: heading absent, exit 2 'anchor unavailable' without the section-absent wording",
     build("d_rx2", "absent", double(2, CTRL + ["VERDICT: BLIND (anchor unavailable: zz other reason; every other "
                                                "check passed (offline: upstream reachability NOT checked): 1 rows)"])),
     1, "FAIL")

# the row's closed SKIP code set equals the one scripts/run_full_suite.sh lists
row_text = open(ROW, encoding="utf-8").read()
m = re.search(r'^SKIP_CODES="([^"]*)"', row_text, re.M)
row_set = set(m.group(1).split()) if m else set()
runsh = open(RUNSH, encoding="utf-8").read()
blk = re.search(r"closed section 11\.4\.69 set --(.*?)-- never FAIL", runsh, re.S)
run_set = set(re.findall(r"[a-z][a-z_]+", re.sub(r"#", " ", blk.group(1)))) if blk else set()
ok = bool(row_set) and row_set == run_set and len(run_set) >= 2
print("%-7s the row's closed SKIP code set equals scripts/run_full_suite.sh's (%d vs %d codes)" % (
    "ok" if ok else "FAIL", len(row_set), len(run_set)))
passed, failed = passed + ok, failed + (not ok)
print("SUMMARY: %d passed, %d failed" % (passed, failed))
sys.exit(0 if failed == 0 else 1)
PY
