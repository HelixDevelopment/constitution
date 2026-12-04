#!/usr/bin/env bash
# check_deps.sh — verify PyYAML is importable before the anchors toolchain runs.
# Purpose: the generator, the link checker and the wiring audit all need PyYAML; this
#   one-line prerequisite check fails FAST and with a named reason rather than letting
#   the first real tool die on an ImportError.
# Usage: bash scripts/anchors/check_deps.sh — no arguments, no options.
# Inputs: nothing from the caller; it asks the local python3 whether `import yaml` works.
# Outputs: `PyYAML OK: <version>` on stdout when it is importable.
# Side-effects: none — it imports yaml and prints; it never installs anything.
# Dependencies: python3 with PyYAML on its path.
# Cross-references: docs/scripts/check_deps.md; contract G-005 of
#   specs/003-reorganize-constitution-yaml/contracts/generator-cli.md.
# Exit codes: 0 importable; 4 not importable (a PREREQUISITE failure, distinct from a
#   tool failure so a caller can tell "your environment is wrong" from "the corpus is
#   wrong"); `set -euo pipefail` makes any unexpected error non-zero too.
set -euo pipefail
if ! python3 -c 'import yaml' 2>/dev/null; then
  echo "FATAL: PyYAML not importable. Install with: pip3 install --user PyYAML" >&2
  echo "See: specs/003-reorganize-constitution-yaml/contracts/generator-cli.md G-005" >&2
  exit 4
fi
echo "PyYAML OK: $(python3 -c 'import yaml; print(yaml.__version__)')"
