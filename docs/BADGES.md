# README badge provenance

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-10-19 |
| Last modified | 2026-12-04T16:17:32Z |
| Status | active |

## Table of contents

- [Version](#version)
- [Anchors](#anchors)
- [Groups](#groups)
- [Gates](#gates)
- [Mutation](#mutation)
- [Progressive](#progressive)
- [Submodules](#submodules)
- [Twins](#twins)
- [Readiness](#readiness)

Every badge in the top-of-file row of `README.md` is computed, never
typed (§11.4.259(C)). The computer is `scripts/badges/compute_badges.sh`;
run it with `--print` for the row, `--facts` for the inputs, `--check` to
assert the README row equals the computed row, and `--selftest` for the
golden-good / golden-bad / negative-control self-validation
(§11.4.107(10)).

Static badges: a badge with no computed value or colour (for example a
link badge such as "Ask DeepWiki") is declared as DATA, one Markdown badge
per line, in `config/static_badges.list`. The computer appends those lines
verbatim after the derived row (the Readiness gauge ignores them), `--check`
requires them, and the colour and provenance gates exempt exactly the alts
declared there. A static line must be `![alt](https://...)` or
`[![alt](https://...)](https://...)` with no spaces, quotes, angle brackets,
backticks or parentheses inside the URLs, and its alt may not reuse a derived
badge alt; anything else makes the computer exit 2 (BLIND) and print no row.

Colour vocabulary is the closed set of §11.4.259(A): green, amber, red
(gray is reserved for a class that does not apply). A source that cannot
be read makes the computer exit 2 (BLIND) and print no row — a missing
source is never rendered as a green badge.

Each section heading below is the badge's alt text, and its `Source:`
line names where the value and colour come from. The gate
`CM-BADGE-MACHINE-DERIVED-SOURCE` cross-checks this file against the row.

## Version
Source: scripts/badges/compute_badges.sh (first `## ` heading of CHANGELOG.md; amber while it is `Unreleased`, green once it is a `helixconstitution-vNN` or dotted patch `helixconstitution-vNN.N[.N...]` release heading; amber again when that release heading contains `PROVISIONAL` in any letter case, so a §11.4.290 pre-release never turns the Readiness gauge green; precondition: a FINAL release heading never contains the word, otherwise it reads amber, a conservative false amber)

## Anchors
Source: scripts/badges/compute_badges.sh (count of `- id:` rows in constitution_index.yaml; red unless the index's recorded source SHA-256 equals the SHA-256 of Constitution.md)

## Groups
Source: scripts/badges/compute_badges.sh (count of `- name:` rows in constitution_index.yaml; red when zero)

## Gates
Source: scripts/badges/compute_badges.sh (`cm_*.sh` files in scripts/gates excluding `*_mutation_test.sh` and `*_selftest.sh`; paired means a `*_mutation_test.sh` or `*_selftest.sh` sibling exists; green when every gate is paired, amber up to 10 percent unpaired, red beyond)

## Mutation
Source: scripts/badges/compute_badges.sh (count of `*_mutation_test.sh` files in scripts/gates; red when fewer than the number of paired gates)

## Progressive
Source: scripts/badges/compute_badges.sh (`anchor_count` in progressive/catalog.json; red unless the catalog's recorded source SHA-256 equals the SHA-256 of Constitution.md)

## Submodules
Source: scripts/badges/compute_badges.sh (`path =` entries in .gitmodules against mode 160000 entries in `git ls-files -s`; red when they differ)

## Twins
Source: scripts/badges/compute_badges.sh (switch `formats_export` of config/formats_export.conf, read through scripts/formats_export_lib.sh; shipped `false`: the badge is gray "markdown only" and no sibling is probed, because no twin is produced or demanded and gray never moves the Readiness gauge. Switch on (`DOCS_EXPORT=1`, a repository `enabled=1` policy, or conf `true`): for Constitution, CLAUDE, AGENTS, QWEN, GEMINI, README and CHANGELOG a document is stale when its `.md` was last committed after its `.html` / `.pdf` / `.docx` sibling, or when it has no such sibling at all; amber while the Constitution.md header declares the twins stale or pending, red otherwise. The reader being absent makes the computer BLIND, exit 2)

## Readiness
Source: scripts/badges/compute_badges.sh (composite per §11.4.259(D): green only when every other badge is green, amber when any is amber and none red, red when any is red)
