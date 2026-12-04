"""Workable-items Issues mirror (anchor 11.4.300). Pure-stdlib plus PyYAML. See docs/manuals/issue_sync_manual.md.

Workable-items Issues mirror (anchor 11.4.300)
the package root.

Purpose:
  Names the `issue_sync` package: the default-OFF engine that mirrors workable items
  from the SQLite workable-items DB into the Issues of every declared upstream, and
  that turns tracker-side edits into reviewable proposal files. Importing this module
  has no side effects and pulls in nothing else
  every submodule is imported by the
  caller that needs it.

Usage:
  `import issue_sync` adds no CLI and no arguments. The operator-facing entry points
  are the `issue_sync.sh` wrapper (CLI) and `scripts/issues_sync_pipeline.sh` (facade);
  the scripts in this package are libraries and one-shot self-tests, never commands on
  their own, except the three modules that carry a `main(argv)`.

Inputs:
  None at import time.

Outputs:
  None at import time. `__doc__` only.

Side-effects:
  None. Importing this module opens no database, reads no config and touches no network.

Dependencies:
  Python 3 standard library
  PyYAML is needed only by `config`.

Cross-references:
  docs/manuals/issue_sync_manual.md
  docs/scripts/__init__.md
  Constitution.md 11.4.300
  docs/scripts/issues_sync_pipeline.md.
"""
