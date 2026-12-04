"""Host adapters for the Issues mirror. Each adapter builds requests (pure) and normalises responses; a transport performs I/O.

Host adapters for the Issues mirror: the package initialiser.

Purpose:
  Marks `issue_sync.adapters` as a package. Each adapter module in this directory
  builds provider requests (pure, no I/O) and normalises provider responses into the
  one normalised issue shape `{number, url, title, body, state, labels}` that the
  engine understands
  a transport object passed in by the caller performs the I/O.

Usage:
  `from issue_sync.adapters.github import GitHub` (and the siblings). No arguments and
  no CLI: this module itself exports nothing.

Inputs:
  None at import time.

Outputs:
  None at import time.

Side-effects:
  None. Importing the package does not import any adapter module, so an unused provider
  costs nothing.

Dependencies:
  Python 3 standard library. Each adapter module imports `issue_sync.adapters.base`.

Cross-references:
  docs/scripts/base.md
  docs/scripts/__init__.md
  documents the contract in
  Constitution.md 11.4.300(C) and 11.4.300(G).
"""
