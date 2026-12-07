# `verify_readme_logo.sh` — user guide

| Field | Value |
| --- | --- |
| Revision | 9 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T14:04:25Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Honest limit](#honest-limit)
- [Last verified](#last-verified)


## Overview

Deterministic visual validation of the README seal. The operator's requirement was explicit: the logo must "fit
nicely and look pleasing", verified "FULL VISUAL full LIVE … FULLY DETERMINISTICALLY". "Looks fine" is not a
verification, so this script turns the subjective requirement into numbers that either pass or fail:

1. **Artefacts** — both PNGs exist, are square, carry an alpha channel, have fully transparent corners, a fully
   opaque centre, a plausible transparent fraction, and the 512 px render is structurally faithful to the 2048 px
   master.
2. **Composition** — the header is rendered exactly as the README shows it (H1, badge band, then the seal at its
   real display width) at 360/768/1440 px on **light and dark** backgrounds, from the real artefact. Geometry is
   then asserted: the seal is horizontally centred within 3 px of the page centre, never touches an edge, and
   keeps its colour on both backgrounds.
3. **Determinism** — a repeated render must be byte-identical, and the 512 px render must match the master's
   geometry within 1 %.
4. **Delivery** — the file is served over real loopback HTTP, must return 200 with `image/png`, and the served
   bytes must be identical to the committed file; the README must reference that path, pin a display width, and
   place the block below the badge row.

## Prerequisites

- `python3` with **Pillow**, `ImageMagick 7` (`magick`), `curl`, and a shell.
- `assets/helix-seal.png` (2048×2048 RGBA) and `assets/helix-seal-512.png`.
- No browser is required — see the honest limit below.

## Usage examples

```bash
# full run; writes the report and 6 renders under docs/qa/logo-2026-12-04/
bash scripts/testing/verify_readme_logo.sh

# quiet mode (only failures print), custom output directory
bash scripts/testing/verify_readme_logo.sh --quiet --out /mnt/DATA7TB/helix-work/logo-check
```

Exit codes: `0` every check passed · `1` at least one check failed · `2` usage/prefix error.

## Edge cases

- **A seal that is off-centre** — the geometry check fails (`composition geometry failed`) with the drift in pixels.
  This is the script's paired mutation: drawing the seal from a fixed corner instead of the centre makes it fail,
  which is how we know the check is load-bearing rather than decorative.
- **A logo whose background removal failed** — the corner-alpha check fails with the measured corner values.
- **A re-exported 512 that no longer matches the master** — the structural-fidelity check fails on either the mean
  channel delta (> 8) or the geometry delta (> 1 %). A per-pixel equality test is deliberately NOT used: ImageMagick
  and Pillow resample with different kernels, so byte equality would fail on correct files.
- **A README that points at a missing or renamed asset** — the delivery section fails at the fetch or the byte
  comparison.
- **A host with a broken browser** — the run does not depend on one; the limit is recorded in the report instead.

## Internal behaviour

Artifact statistics are computed by an embedded Pillow program; the composition is rendered by `magick` with
`-define png:exclude-chunk=date,time -strip` so a timestamp chunk cannot make two identical runs differ; the HTTP
delivery proof starts `python3 -m http.server` on a random high port bound to `127.0.0.1`, waits for it, fetches,
compares bytes, and kills the server via a `trap` on exit. The report is written to `<out>/report.md`.

## Related

- `docs/qa/logo-2026-12-04/report.md` — the run that accompanied the release.
- `docs/scripts/compute_badges.md` — the badge row the seal sits under (§11.4.259).
- `docs/scripts/update_readme_doc_links.md` — the other README generator (§11.4.57).
- §11.4.170 (device-independent visual proof), §11.4.259 (machine-derived README surfaces), §11.4.212 (README as
  entry point), §1.1 (paired mutation).

## Honest limit

No browser render was possible on this host: the snap Chromium cannot create its profile/socket
(`Failed to create a ProcessSingleton for your profile directory`), there is no Xvfb, and no `surf` CLI is on
`PATH`; an attempt produced no screenshot at all. The composition is therefore rendered with ImageMagick from the
real artefacts at the real widths — deterministic and reproducible — and the delivery path is proven over real
HTTP. What is **not** verified here is GitHub's own CSS rendering of the `<p align=center>` block.

## Last verified

2026-12-04 — `bash scripts/testing/verify_readme_logo.sh` → `PASS=23 FAIL=0`, and its paired mutation
(seal drawn from a corner) → `rc=1`, `FAIL composition geometry failed`.
