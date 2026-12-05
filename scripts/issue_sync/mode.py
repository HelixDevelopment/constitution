#!/usr/bin/env python3
"""Effective mode of a .workable-items-sync.yaml, decided by the SAME validator the engine uses (hooks must not grep YAML).
Prints one word: off | dry-run | apply | invalid. Exit 0 for off/dry-run/apply, 2 for invalid (an invalid declaration is never ON).

Effective mode of a .workable-items-sync.yaml, decided by the SAME validator the engine uses.

Purpose:
  Answers one question for a hook or a script -- is the mirror off, in dry-run, in
  apply, or invalid -- through `config.load`, never by grepping YAML. A hook that
  greps for `enabled: true` disagrees with the engine on quoting, comments, duplicate
  keys and YAML 1.1 booleans
  this module cannot.

Usage:
  `python3 -m issue_sync.mode [PATH]` (default `.workable-items-sync.yaml`). One
  optional positional argument
  no options.

Inputs:
  The config path.

Outputs:
  Exactly one word on stdout: `off`, `dry-run`, `apply` or `invalid`.

Side-effects:
  Reads one file. Writes nothing.

Dependencies:
  `issue_sync.config`.

Cross-references:
  docs/scripts/mode.md
  docs/scripts/config.md
  Constitution.md 11.4.300(A). Exit 0 for
  off/dry-run/apply, exit 2 for invalid -- an invalid declaration is never ON.
"""
import sys

from . import config


def effective(path):
    cfg, errs = config.load(path)
    if errs:
        return "invalid", errs
    return ("off" if not cfg["enabled"] else cfg["mode"]), []


def main(argv):
    m, _errs = effective(argv[0] if argv else ".workable-items-sync.yaml")
    print(m)
    return 2 if m == "invalid" else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
