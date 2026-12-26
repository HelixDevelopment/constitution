#!/usr/bin/env bash
# operator_trims.sh — measure, apply and undo the WP11 operator-configuration trims (context-efficiency plan).
# Purpose  : plan = read-only measurement of what the trims would remove; apply = guarded write with a verified backup;
#            undo = restore from a named backup; list = show backups.  Targets: the user-scope CLAUDE.md anchor list,
#            plugin enablement in per-alias settings.json, and (report only) hook text lengths.
# Usage    : operator_trims.sh plan  [--project-root DIR] [--json] [--save FILE] [--home DIR]
#            operator_trims.sh apply [--claude-md] [--plugins (--alias A ... | --all-aliases) --disable-plugin NAME@MKT ...]
#                                    [--expect-plan FILE] [--project-root DIR] [--home DIR]
#            operator_trims.sh undo --backup ID [--home DIR]      operator_trims.sh list [--home DIR]
# Inputs   : HOME (or --home): ~/.claude and ~/.claude-*/ config dirs (CLAUDE.md, settings.json, plugins/).
#            HELIX_TRIMS_BACKUP_ROOT overrides the backup root (default $HOME/.helix-operator-trims).
# Outputs  : text or --json on stdout. Never prints file content or setting values; counts, paths and names only.
# Exit     : 0 ok / nothing to do; 1 refused (doubt, changed file, bad backup, unknown name); 2 could not measure or bad usage.
# Side-effects: plan and list write nothing (plan --save writes the one file named). apply writes a backup directory
#            (mode 0700, files 0600) first, then replaces each target through a temp file and a rename.
# Depends  : bash, python3 (stdlib only).  OPERATOR_TRIMS_PY selects another copy of the engine (used by mutation tests).
# See also : docs/scripts/operator_trims.md, tests/context/test_operator_trims.sh
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PY="${OPERATOR_TRIMS_PY:-$HERE/operator_trims.py}"
[ -r "$PY" ] || { echo "operator_trims: engine not found: $PY" >&2; exit 2; }
exec python3 -I "$PY" "$@"
