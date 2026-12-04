"""anchors — the constitution anchor toolchain package initialiser.

Purpose:
  Marks `scripts/anchors` as a package so the tools can import `anchor_lib` and the
  tests can `sys.path.insert` their parent. The file was empty until this header was
  added; it exports nothing and has no behaviour.

Usage:
  None. Python's import machinery loads it; nothing calls it and it takes no arguments.

Inputs:
  None.

Outputs:
  None. `__doc__` only.

Side-effects:
  None. No import of the sibling modules, no file, no network.

Dependencies:
  Python 3 only.

Cross-references:
  docs/scripts/__init__.md (which covers this file and states, honestly, that the
  ratchet keys guides by BASENAME); docs/scripts/anchor_lib.md.
"""
