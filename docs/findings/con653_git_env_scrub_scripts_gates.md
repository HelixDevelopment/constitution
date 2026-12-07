# CON-653 — git-env class scrub, `scripts/gates/` slice (attempt 3)

**Revision:** 1
**Last modified:** 2026-12-07T00:00:00Z

Census `python3 scripts/validation/git_env_class_census.py`: **324 unscrubbed** before (task brief said 328; 324 measured at HEAD `50d373fa0c2a`).

Exemptions: `config/git_env_class_exemptions.tsv` holds 162 rows / 198 exempt files; unscrubbed = members − hermetic − exempt, so the existing rows do not cover any of the 324.

Largest unscrubbed directory: **`scripts/gates/` — 104 files** (102 shell, 2 python). Scrubbed only that directory, using the canonical form the census documents: the column-0 `for _ge_v in …; do unset "$_ge_v"; done; unset _ge_v` line in the shell preamble, and `import os as _ge_os` + the ast-detected `for _ge_v in "<list>".split(): _ge_os.environ.pop(_ge_v, None)` for python.

Census after: **220 unscrubbed**. Delta **104** — exactly the directory's count; `scripts/gates/` now reports 0.

Three files are deliberately inserted at line 2 (after the shebang) because their pre-existing scrub spanned backslash-continued lines, which the census rejects as not a single whole preamble line; the original lines were left in place, so the unset is simply performed twice.

The remaining **220** unscrubbed files outside this directory are **tracked, not fixed** — CON-653 stays open. Next-largest directories: `scripts/custody/` 53, `scripts/issue_sync/` 24, `scripts/testing/` 11.

Not mine, left untouched: 17 modified files under `docs/` (incl. `docs/Fixed_Summary.html`, `docs/Issues_Summary.html`), `README.pdf` and `docs/qa/con653_scope_2026_12_07` were already dirty in the working tree from earlier attempts.
