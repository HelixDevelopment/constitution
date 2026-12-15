# Release-tag readers — owed items not yet filed (UNFILED - owed), 2026-12-15

**Revision:** 1
**Last modified:** 2026-12-15T00:00:00Z
**Status:** UNFILED - owed. Every row is owed work found in round 4 of the `-pre-N` grammar item
(`task/release-accept-pre-n`, the class "every site that reads, validates or orders release tags disagrees with the
others"). None has a row in `docs/workable_items.db`: the collision-free id allocator (D-27) has not landed, and
minting ids by hand would repeat the CON-047 / CON-681 collisions (§11.4.54, §11.4.214). File each one through the
allocator as soon as it lands, then delete this file in the same change. The full per-site inventory is in
`docs/qa/release_pre_grammar_2026-12-09/r4/README.md`.

| # | Owed item (proposed title) | Type | Evidence (measured in round 4) |
| --- | --- | --- | --- |
| R1 | `constitution_version()` (ext_engine, wiring_ledger) reports the last RELEASE, not that the checkout is a pre-release of the next one | Task | Round 4 fixed the UNKNOWN (None / `unknown`) answer on a `-pre-N` checkout by excluding `helixconstitution-v*-*` from `git describe`; a checkout at `v74-pre-2` now reports `73.8` (`tests/release/test_constitution_version_tags.sh` F3a/F3b). Whether `requires.constitution_version` should see `74-pre-2` (and how it compares with `>=74`) is undecided; an operator decision |
| R2 | The carry-grammar awk is duplicated in two gates (`cm_version_increment_on_deploy.sh` ledger check and `cm_release_tag_carry.sh` tag check) | Task | Both implement §11.4.235(E.5) (i)/(ii)/(iii) separately; only the tag gate reads the shared table `tests/release/version_grammar_vectors.tsv`. One shared awk file (or both gates reading the table) closes the class |
| R3 | `HI_RELEASE_TAG_RE` (install/update_constitution.sh) and the `latest_local_release_tag` regex (constitution_cmd.sh:161) accept no-carry release tags (`helixconstitution-v73.10`) | Bug (minor) | The regex is `(0\|[1-9][0-9]*)(\.(0\|[1-9][0-9]*))*`; with `sort -V` `73.10` would be chosen over `73.9`. No such tag exists today (`git tag -l` measured); the carry gate FAILs it at release |
| R4 | `deriveOpenedInTag` (workable-items `version_tags.go:150`) uses an unscoped `git describe --tags --abbrev=0`, so an item opened after a `-pre-N` (or any foreign) tag reports that tag as its opening version | Bug (minor) | The call has no `--match` and no `--exclude`; whether a pre-release is the right answer for "opened in" is a decision, not a defect, until the operator rules |
