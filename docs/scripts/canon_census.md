# canon_census.py

**Revision:** 2
**Last modified:** 2026-12-27T16:30:00Z

Independent census of the canon for the progressive layers. It reads `Constitution.md` as raw lines and shares no parser with `progressive/generate_split.py`.

Usage: `python3 scripts/context/canon_census.py --canon Constitution.md --manifest progressive/rules_manifest.json [--rules-dir DIR] [--needle-present §1] [--needle-absent §11.4.999]`

Exit codes: 0 consistent, 1 a check failed, 2 the instrument is blind (control needle not behaving, or unreadable input).

Checks: C1 every heading-shaped line has a manifest id and the reverse; C2 the clause line ranges tile the canon after the preamble (lines 1 to 132); C3 each rule file equals its canon line range; C4 the non-blank line sum matches; C5 the control needle that must be present is found; C6 the needle that must be absent is not found; C7 the preamble before the first heading starts with the `# ` title and is at most `--max-preamble` lines (default 200; real: 132).

Last real run: 332 heading-shaped lines, 332 ids, preamble 132, non-blank lines 9752 equal 9752.
