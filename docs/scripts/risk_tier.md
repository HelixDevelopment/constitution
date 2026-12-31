# scripts/review/risk_tier.py

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T20:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [Tier definitions](#tier-definitions)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)

## Overview
WP-S2 of the speed plan (`docs/superpowers/plans/2026-12-30-speed-waves-post-v74.md`): computes a risk tier T0 to T3 from the changed paths of a diff and the tracked map `config/review_risk_tiers.tsv`. It is UNWIRED: it only prints a tier, no review, landing or release path consumes it, and it relaxes nothing.

## Usage
- Exactly ONE input source: `risk_tier.py -` reads one path per line from stdin; `--paths-file F` reads them from a file; `--diff A B` first resolves both arguments with `git rev-parse --verify --end-of-options <x>^{commit}` (a path, an exclusion such as `^HEAD~2`, a tree or an unknown name is BLIND, never read as a path) and then runs `git diff --name-only -z --no-renames --no-relative --ignore-submodules=none <sha> <sha> --` with every `GIT_*` variable removed and the system and global git config ignored, so neither the ambient environment nor repository settings such as `diff.relative` or `diff.ignoreSubmodules` change the listing. Refs that start with `-` are BLIND. No input source, several input sources, a positional argument other than `-`, and any empty flag value (`--map ""`, `--map-from-git ""`, `--paths-file ""`, an empty `--diff` ref) are usage errors (64), never a silent fallback; an empty `RISK_TIER_MAP` is BLIND.
- Map: `--map F` or `--map-from-git REF` (the BASE map via `git cat-file blob REF:config/review_risk_tiers.tsv`, so a diff that edits the map is judged by the map it started from); the two flags are mutually exclusive (usage error, exit 64). With neither flag, the `RISK_TIER_MAP` env var, else `config/review_risk_tiers.tsv` next to the tool. An explicit flag always beats the env var.
- Output on success: `<tier>` TAB `<path count>` TAB `<deciding path>` TAB `<reason>`. Output is deterministic and independent of input order.

## Exit codes
0 = a tier was printed. 2 = `BLIND`: empty or blank diff, a path that is absolute, contains `..`, `.`, an empty segment, a backslash, NUL or leading or trailing whitespace (CR included), an unreadable input or map, a map with no rules or a malformed map, or a git failure. A path containing a newline or CR is BLIND, and any unexpected internal failure is BLIND (fail closed). A BLIND result prints no tier. Non-UTF-8 paths are read as bytes (surrogateescape), classified and printed with backslash escapes; they never crash the tool. 64 = usage error (unknown flag, `--map` together with `--map-from-git`, an empty flag value, not exactly one input source); it is distinct from BLIND.

## Tier definitions
A path takes the highest tier of all matching map globs; a diff takes the highest tier of its paths; a path matching no glob is T3. T0 = non-binding prose and generated twins, by file extension only (`docs/**/*.md` and the like; the rest of `docs/` is not prose: executables and data there are at least T2, databases, ratchets and `docs/qa/release-evidence/**` are T3); T1 = tests only and binding records (qa evidence, operator decisions, requests, continuation); T2 = ordinary scripts, plugins and non-critical config; T3 = gates, the Jev decision layer and calibration (thresholds, ledgers, hooks, timers), release seam, security, host safety, governance text, review and landing machinery, full-suite manifests, the map and this tool, and anything unknown. The map file and the tool are T3 themselves.

## Honest boundary
The golden table `tests/review/fixtures/risk_tier_golden.tsv` (48 diffs of merged PRs) was first labelled by the implementer; an independent reviewer relabelled it and the differences are resolved row by row in comment lines of that file (two disagreements, rows a4042bad9 and d7e6c88dd, are kept and recorded, not resolved). Hook-related label-sync and skill-activation files (`scripts/label-sync/labelctl.sh`, `bincache.sh`, `install_label_sync.sh`, `adapters/install_adapters.sh`, `scripts/skill_activation/skill_activate.sh` and its `settings.session-init.fragment.json`) are T3 by name: the label-sync hooks call the first two, `scripts/agent_extensions/hooks.tsv` names the installers, and `scripts/context/settings.fragment.json` registers `skill_activate.sh`. Other files in those two directories stay T2; whether any of them is also hook-reachable by a run-time computed path is UNCONFIRMED. Judgement calls made conservatively as T3: the workable-items engine (`scripts/workable-items/**`) and `scripts/{setup,update,install}*.sh`. Highest matching tier wins, so adding a row can only raise a path that an existing row already rates, but a new lower row can rate a path that no row matched (T3 by default) below T3: the guarantees are the tests (every T3 row has a generated T3 representative, lowering any live T3 row fails the suite, hook dependencies are T3) and a diff that edits the map is judged by the base map. T3 rows also match case-insensitively (`Gates/`, `Safe_rm`); T0 and T2 rows match case-sensitively only, so an unlisted spelling is T3. Root `README` and `CHANGELOG` are prose only with a prose extension (`.md .txt .rst .adoc .html .pdf .docx`). Judgement calls made T3 (round 3): `scripts/context/**` and `config/context/**` (context router, hook limits, blocking table), `scripts/issue_sync/**`, `scripts/multitrack/multitrack_cwd_hook.sh`, `scripts/anchors/constitution_generate.py`, `scripts/testing/sync_governance_twins.sh`, `scripts/audit/zero_findings_sweep.sh`, `scripts/deps_manifest/override_guard.sh` and the other files the registered hooks name (see below), because they enforce or feed critical surfaces. Hook dependencies are DERIVED by the test (depth 1: every repo-relative file token that `scripts/hooks/*` and `scripts/context/context_hook.*` name, 38 files at this head) and each must be T3. UNCONFIRMED: dependencies a hook builds at run time (computed names, `eval`, files named only in a variable or a registered settings file outside those sources) and dependencies of dependencies beyond depth 1 are not derived; the derivation is a heuristic token scan, not a call graph. The test also lists the 12 T3 rows that no single path can distinguish (shadowed by a broader T3 row) in `tests/review/fixtures/risk_tier_shadowed_rows.txt`; they are redundant, not untested by accident. The tiers are a proposal for the speed plan, not an approved protocol.

## Related scripts
[test_risk_tier.md](test_risk_tier.md), [test_risk_tier_mutation.md](test_risk_tier_mutation.md).
