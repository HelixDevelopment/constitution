# README Badge Row Manual — `scripts/badges/`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:39:28Z |
| Status | active |
| Status summary | Reference for the computed README badge row: the nine derived badges, the three colour rules, the static-badge list, the formats-export switch, the four modes, and the exit codes. |
| Authority | The scripts govern. §11.4.259 (the badge mandate this implements), §11.4.6 (no guessing — no hand-typed colour), §11.4.107(10) (self-validated analyzer), §11.4.201 (a missing source must never read as green), §11.4.212 (reachability), §11.4.290 (a provisional release never turns the gauge green), §11.4.106(E) (honest staleness). Where this document and a script disagree, the script is right and this document is wrong. |
| Scope | This repository's own README (`§11.4.259` applied to the constitution itself). A consumer project computes its own row from its own sources; the shape is universal, the badge set is not. |
| Measured | 2026-12-04, read off `scripts/badges/compute_badges.sh`, `docs/BADGES.md`, `config/static_badges.list`, `config/formats_export.conf`. No value below is recalled from prose that the code contradicts. |
| Twins | `.html` / `.pdf` not produced: the formats-export switch ships `false` (`config/formats_export.conf`), so only `.md` documents exist (§11.4.106(E) — announced, not silent). |

## Table of contents

- [Purpose](#purpose)
- [The pieces](#the-pieces)
- [The four modes](#the-four-modes)
- [The nine derived badges](#the-nine-derived-badges)
- [Static badges](#static-badges)
- [The formats-export switch](#the-formats-export-switch)
- [Exit codes](#exit-codes)
- [Self-validation](#self-validation)
- [Contracts](#contracts)
- [Companion documents](#companion-documents)


## Purpose

`README.md` carries a row of quality badges immediately below the H1. Every value and every
colour in that row is **computed from a live source of truth in the working tree**. Nothing is
typed by hand — that is the whole point of §11.4.259(C). A hand-typed green badge is a claim with
no instrument behind it, which is the bluff class the Constitution forbids (§11.4.6).

The computer is `scripts/badges/compute_badges.sh`. It reads the tree, derives a set of
`KEY=VALUE` facts, turns the facts into a badge row, and can be asked to prove the committed row
still equals the computed one.

## The pieces

| Piece | Role |
| --- | --- |
| `scripts/badges/compute_badges.sh` | The engine. Computes facts, renders the row or the facts, checks `README.md`, self-tests. |
| `config/static_badges.list` | DATA: badges that carry no computed value (a link badge). Appended verbatim after the derived row. |
| `config/formats_export.conf` | DATA: THE single owner of the formats-export switch. Ships `formats_export=false`. |
| `scripts/formats_export_lib.sh` | The only reader of that switch. Absent ⇒ the computer is BLIND (exit 2). |
| `docs/BADGES.md` | Human provenance: one section per badge, each naming its `Source:`. `CM-BADGE-MACHINE-DERIVED-SOURCE` cross-checks it against the row. |
| `README.md` | The row itself, below the H1. |
| `scripts/badges/test_static_badges.sh` | Suite for the static-badge path. |
| `scripts/badges/test_twins_badge_formats_switch.sh` | Suite for the switch path. |

## The four modes

```text
compute_badges.sh [--root DIR] --print       # the badge row, one line
compute_badges.sh [--root DIR] --facts       # KEY=VALUE facts the row is built from
compute_badges.sh [--root DIR] --check       # exit 0 iff README.md's row equals --print
compute_badges.sh --selftest                 # golden-good / golden-bad / negative-control
```

`--root` defaults to the tree the script lives in (two levels up from `scripts/badges/`).
`--facts` is the mode to use when a badge looks wrong: it shows the inputs before any colour
decision was made.

## The nine derived badges

Emitted in this order, then any static lines.

| Badge (alt) | Value shown | Source of the value | Colour rule |
| --- | --- | --- | --- |
| `Version` | first `## ` heading of `CHANGELOG.md`, `helixconstitution-` stripped | `CHANGELOG.md` | green when the heading is a release (`helixconstitution-vNN` or dotted patch); **amber** while it is `Unreleased`, and **amber** again when the release heading contains `PROVISIONAL` in any case |
| `Anchors` | count of `- id:` rows in `constitution_index.yaml` | `constitution_index.yaml` | red unless the index's recorded source SHA-256 equals the SHA-256 of `Constitution.md` |
| `Groups` | count of `- name:` rows in the index | `constitution_index.yaml` | red at zero |
| `Gates` | `<paired>/<total> paired` | `cm_*.sh` in `scripts/gates`, excluding `*_mutation_test.sh` and `*_selftest.sh`; a gate is *paired* when such a sibling exists | green when every gate is paired; amber while unpaired×10 ≤ total (up to 10 %); red beyond |
| `Mutation` | count of `*_mutation_test.sh` | `scripts/gates` | red when the count is fewer than the number of paired gates |
| `Progressive` | `anchor_count` from `progressive/catalog.json` | `progressive/catalog.json` | red unless the catalog's recorded source SHA-256 equals the SHA-256 of `Constitution.md` |
| `Submodules` | `<linked>/<declared> linked` | `path =` entries in `.gitmodules` vs mode-160000 entries in `git ls-files -s` | red when the two counts differ |
| `Twins` | `N/M current`, or `markdown only` | the formats-export switch, read through `scripts/formats_export_lib.sh` | **gray** `markdown only` when the switch is off (a class that does not apply); green at zero stale; amber while the canon header tracks the staleness as pending; red otherwise |
| `Readiness` | `ready` / `attention` / `blocked` | composite | green only when every other badge is green; amber when any is amber and none red; red when any is red |

Two consequences worth stating plainly, because they are the ones people get wrong:

- **gray never moves the gauge.** A class that does not apply is not a failure and not a pass.
- **amber is a real state, not a soft green.** `amber` is emitted with an explicit
  `?color=ffbf00` override, because the badge renderer has no named "amber". The literal token
  stays in the URL path so the closed-vocabulary gate can read it.

Colour vocabulary is the closed set of §11.4.259(A): **green | amber | red | gray**. There is no
fifth colour and no free-text state word.

## Static badges

`config/static_badges.list` declares badges with no computed value or colour — today, the
"Ask DeepWiki" link badge. One Markdown badge per line, `#` comments allowed. The grammar is
strict:

- `![alt](https://url)` or `[![alt](https://url)](https://link)`
- no spaces, quotes, angle brackets, backticks or parentheses inside the URLs
- the alt must not reuse a derived badge's alt, nor an earlier static line's alt

The computer appends the lines verbatim after the derived row. The Readiness gauge ignores them.
`--check` requires them to be present. The colour and provenance gates exempt exactly the alts
declared here. Anything outside the grammar makes the computer exit 2 (BLIND) and print no row.

## The formats-export switch

`config/formats_export.conf` owns whether any exporter may produce `.html` / `.pdf` / `.docx`
siblings from Markdown. It ships `false`. Resolution order, all explicit:

1. one run: `DOCS_EXPORT=1 <command>` (or `DOCS_EXPORT=0` to force off for one run)
2. repository: `docs/context/doc_export.policy` containing a line `enabled=1`
3. everywhere: change the value in `config/formats_export.conf` — a constitution-level decision

A missing file, a missing key or an unparsable value means **false**. Fail-closed: when in doubt,
produce nothing. With the switch off, `Twins` is gray `markdown only` and **no sibling is probed**
— there is nothing to be stale about.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | the requested mode succeeded (`--check` found the row equal; `--selftest` passed) |
| `1` | `--check` mismatch, or `--selftest` failure |
| `2` | **BLIND** — a source of truth is missing or unreadable, and **no row is printed** |

Exit 2 is the load-bearing one. A missing source is never rendered as a green badge and never
rendered as a guessed one (§11.4.201). The distinct code exists so a caller cannot mistake
"could not compute" for "computed and fine".

## Self-validation

`--selftest` runs the golden-good / golden-bad / negative-control triple required by
§11.4.107(10):

- **golden-good** — a tree whose every badge is genuinely green
- **golden-bad** — a seeded defect that must turn a badge red
- **negative-control** — a tree with the index removed MUST return BLIND (2), not a green row;
  and a copy of the script with no sibling `formats_export_lib.sh` MUST also return BLIND (2)

It also checks the amber form and that a `PROVISIONAL` release heading reads amber with the gauge
held off green (§11.4.290). A comparator that passed its golden-bad case would itself be the
defect; the code asserts the failure direction, not only the success direction.

## Contracts

- **`--print` is the definition of the row.** `--check` is `--print` compared to the file. If the
  two ever disagree and the tree is healthy, the README is stale, not the computer.
- **`docs/BADGES.md` is the provenance contract.** Every badge alt in the row must have a section
  there naming its source, and `CM-BADGE-MACHINE-DERIVED-SOURCE` enforces the correspondence.
  Adding a badge means adding a section.
- **No hand edits to the row.** The row is generated output. A hand edit is caught by `--check`
  and by `CM-BADGE-MACHINE-DERIVED-SOURCE`.
- **Git-environment hermeticity.** The script clears the caller's repository-locating `GIT_*`
  variables before running, so a `--root` pointed elsewhere is measured in that tree, not in
  whatever repository the calling shell happened to be inside.

## Companion documents

Task-oriented walkthrough: [`../guides/badge_row_guide.md`](../guides/badge_row_guide.md).
Real questions: [`../faq/badge_row_faq.md`](../faq/badge_row_faq.md).
Per-badge provenance: [`../BADGES.md`](../BADGES.md).
