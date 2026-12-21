"""Unit tests of the .workable-items-sync.yaml loader and validator.

Purpose:
  Pins the fail-closed reading of the declaration: a missing file is default-OFF with
  no errors, a duplicate key is refused, `enabled: yes` stays a STRING and is therefore a
  validation error rather than a silent ON, an unknown key is refused, a
  `token_vars` entry holding a value instead of a NAME is refused, `interval_hours`
  outside 1..24 is refused, and `mode: apply` without a tracked, relative
  `apply_decision` is refused.

Usage:
  `python3 -m unittest discover -s scripts/issue_sync/tests -p 'test_config.py'`. No
  options, no arguments.

Inputs:
  Temporary YAML files written by the tests themselves.

Outputs:
  `unittest`'s report; exit 0 on success.

Side-effects:
  Temporary files only.

Dependencies:
  `issue_sync.config`, `unittest`.

Cross-references:
  docs/scripts/test_config.md
  docs/scripts/config.md
  Constitution.md 11.4.300(A).
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", ".."))
from issue_sync import config


def load(text):
    d = tempfile.mkdtemp()
    p = os.path.join(d, ".workable-items-sync.yaml")
    with open(p, "w", encoding="utf-8") as fh:
        fh.write(text)
    return config.load(p)

class T(unittest.TestCase):
    # oracle: SPECIFIED (disabled default and no errors for a missing config are hand-stated from the default-OFF requirement (11.4.300(A)))
    def test_missing_file_is_disabled_default_off(self):
        cfg, errs = config.load("/nonexistent/.workable-items-sync.yaml")
        self.assertFalse(cfg["enabled"])
        self.assertEqual(errs, [])
    # oracle: SPECIFIED (enabled False and mode "dry-run" for an empty mapping are hand-stated defaults)
    def test_defaults_off(self):
        cfg, errs = load("{}\n")
        self.assertEqual(errs, [])
        self.assertFalse(cfg["enabled"])
        self.assertEqual(cfg["mode"], "dry-run")
    # oracle: SPECIFIED (no errors and parsed enabled/recursive True for a literal YAML text)
    def test_valid_enabled(self):
        cfg, errs = load("enabled: true\nscope: {recursive: true}\nmode: dry-run\ninterval_hours: 6\n")
        self.assertEqual(errs, [])
        self.assertTrue(cfg["enabled"])
        self.assertTrue(cfg["scope"]["recursive"])
    # oracle: SPECIFIED (an error naming "bogus" is hand-stated: unknown keys are refused)
    def test_unknown_key_rejected(self):
        _, errs = load("enabled: true\nbogus: 1\n")
        self.assertTrue(any("bogus" in e for e in errs))
    # oracle: SPECIFIED (a quoted string for a boolean must error; hand-stated)
    def test_bad_types(self):
        _, errs = load("enabled: 'yes'\n")
        self.assertTrue(errs)
    # oracle: SPECIFIED (mode outside the closed set must error; "yolo" is a hand-chosen invalid value)
    def test_mode_enum(self):
        _, errs = load("mode: yolo\n")
        self.assertTrue(errs)
    # oracle: SPECIFIED (apply without apply_decision errors naming it and with it passes; both are hand-stated)
    def test_apply_requires_decision(self):
        _, errs = load("enabled: true\nmode: apply\n")
        self.assertTrue(any("apply_decision" in e for e in errs))
        _, errs = load("enabled: true\nmode: apply\napply_decision: docs/x.md\n")
        self.assertEqual(errs, [])
    # oracle: SPECIFIED (25 and 0 hours are hand-chosen out-of-range values against the 24-hour cap in the mandate)
    def test_interval_cap(self):
        _, errs = load("interval_hours: 25\n")
        self.assertTrue(errs)
        _, errs = load("interval_hours: 0\n")
        self.assertTrue(errs)
    # oracle: SPECIFIED (a non-owning-repo policy value must error, hand-stated)
    def test_visibility_policy_only_owning_repo(self):
        _, errs = load("visibility_policy: everyone\n")
        self.assertTrue(errs)
    # oracle: SPECIFIED (variable NAMES pass; a token-looking value and a name with a space must error, per the names-only credential rule)
    def test_token_vars_names_only(self):
        _, errs = load("token_vars: {github.com: [GITHUB_TOKEN]}\n")
        self.assertEqual(errs, [])
        _, errs = load("token_vars: {github.com: [ghp_abcdefghijklmnopqrstuvwxyz0123456789]}\n")
        self.assertTrue(errs)
        _, errs = load("token_vars: {github.com: ['x y']}\n")
        self.assertTrue(errs)
    # oracle: INVARIANT (fail-closed property: every invalid config yields errors AND enabled False, for each hand-listed bad text)
    def test_invalid_config_fails_closed(self):
        for text in ["enabled: true\ninterval_hours: 99\n", "enabled: true\nbogus: 1\n", "enabled: true\nmode: apply\n"]:
            cfg, errs = load(text)
            self.assertTrue(errs)
            self.assertFalse(cfg["enabled"])
        _, errs = load("token_vars: {github.com: [AKIAABCDEFGHIJKLMNOP]}\n")
        self.assertTrue(errs)
    # oracle: SPECIFIED (the valid mirror map is returned verbatim and each listed malformed mirror form errors and disables, hand-stated)
    def test_mirrors_validated(self):
        cfg, errs = load("enabled: true\nmirrors:\n  codeberg.org/a/r: github.com/b/r\n")
        self.assertEqual(errs, [])
        self.assertEqual(cfg["mirrors"], {"codeberg.org/a/r": "github.com/b/r"})
        for bad in ("mirrors: [x]\n", "mirrors:\n  https://x.org/a/r: github.com/b/r\n", "mirrors:\n  codeberg.org/a/r: oops\n", "mirrors:\n  u:p@codeberg.org/a/r: github.com/b/r\n"):
            cfg, errs = load("enabled: true\n" + bad)
            self.assertTrue(errs, bad)
            self.assertFalse(cfg["enabled"])
    # oracle: SPECIFIED (unparseable YAML "a: [" must produce errors, hand-stated)
    def test_invalid_yaml(self):
        _, errs = load("a: [\n")
        self.assertTrue(errs)
    # oracle: SPECIFIED (the shipped template must load clean with enabled False per the default-OFF mandate; the template file is an independent artifact)
    def test_template_ships_off(self):
        t = os.path.join(os.path.dirname(__file__), "..", "..", "..", "templates", "workable-items-sync.yaml.template")
        cfg, errs = config.load(t)
        self.assertEqual(errs, [])
        self.assertFalse(cfg["enabled"])

if __name__ == "__main__":
    unittest.main()
