# scripts/catalog-engine — universal test catalog component

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Entry points](#entry-points)
- [Usage](#usage)
- [Inputs and outputs](#inputs-and-outputs)
- [Tests](#tests)
- [Honest limits](#honest-limits)
- [Related guides](#related-guides)

## Overview

`scripts/catalog-engine/` is the universal test-catalog engine (BG-006). It scans test roots that the caller
injects, derives one record per source file, annotates git created and updated dates and a taxonomy cluster
and component, and emits `catalog.json`, a hierarchical Markdown catalog and a self-contained interactive
HTML page. Nothing project-specific is built in: roots and taxonomy are passed at run time (§11.4.28).

## Entry points

| Path | Role |
| --- | --- |
| `generate_catalog.py` | entry point ([guide](generate_catalog.md)) |
| `lib/scan.py` | walks the roots and dispatches each file to its parser ([guide](scan.md)) |
| `lib/parse_shell.py`, `lib/parse_gate.py`, `lib/parse_mutation.py`, `lib/parse_helixqa.py` | per-type parsers ([shell](parse_shell.md), [gate](catalog_engine_parse_gate.md), [mutation](parse_mutation.md), [HelixQA](parse_helixqa.md)) |
| `lib/derive.py` | taxonomy cluster and component ([guide](derive.md)) |
| `lib/gitmeta.py` | created and updated dates from one git history pass ([guide](gitmeta.md)) |
| `lib/render.py` | Markdown and HTML rendering ([guide](render.md)) |
| `validators/validate_catalog.py` | golden-good / golden-bad self-validation ([guide](validate_catalog.md)) |
| `taxonomy/*.yaml`, `fixtures/*.sh` | example taxonomy and roots files, and the two golden fixtures |

## Usage

```bash
python3 scripts/catalog-engine/generate_catalog.py --roots <yaml|json> --taxonomy <yaml> \
    --git-repo <path> --out <dir> [--title <str>] [--check-only]
python3 scripts/catalog-engine/validators/validate_catalog.py     # exit 0 = GREEN
```

## Inputs and outputs

- Inputs: `--roots` (a list of root specs, JSON or a flat YAML list; see below), `--taxonomy`, `--git-repo`,
  `--out`; `--title` (default `tests`) and `--check-only` are optional. `--print-fingerprint` prints only the
  corpus fingerprint (sorted source paths, sha256) and exits.
- Root specs: `lib/scan.py` dispatches on the spec's `parser` key (default `shell`; the other values are
  `gate`, `mutation` and `helixqa`). `gate` and `mutation` specs name one source with `file:`; the glob parsers
  (`shell`, `helixqa`) take `root:`, an optional `glob:` (default `test_*.sh`) and an optional `maxdepth:`.
  `type:` (default `on_device`) is a label copied onto the records, not a dispatch key.
- Outputs under `--out`: `catalog.json`, `Catalog.md`, `index.html`, and nothing else:
  `generate_catalog.py` never calls an exporter. `Catalog.html` / `.pdf` come from the separate shared
  `sync_all_markdown_exports.sh` run on `Catalog.md`, and only while the formats-export switch is ON (default
  OFF); the summary says so in `note_pdf_docx`. It writes only under `--out`.

## Tests

`tests/test_parse_mutation.sh` ([guide](test_parse_mutation.md)) and `tests/test_parse_gate_wrappers.sh`
([guide](test_parse_gate_wrappers.md)) are default-tier entries in the full-suite manifest.
`validators/validate_catalog.py` runs the shell parser on both golden fixtures and fails if the golden-bad one
is judged bluff-proof (§11.4.107(10)).

## Honest limits

- Records and clusters are derived from file structure and a keyword taxonomy; a record the taxonomy does not
  match is `uncategorised`, which is a statement of no match, not a quality verdict.
- The example taxonomy and roots files are ATMOSphere-specific samples (the HelixQA parser targets those
  project-owned banks); another project supplies its own.

## Related guides

- [Script guides index](README.md); the script header cites design notes under
  `docs/research/test_catalog/`; that directory does not exist in this tree.
