# README seal — deterministic visual verification

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-03 |
| Last modified | 2026-12-03T23:32:17Z |
| Status | active |
| Tree | `207f9c77` |

## Table of contents

- [Result](#result)
- [What was verified](#what-was-verified)
- [Honest limit](#honest-limit)


## Result

**PASS 23 / FAIL 0**

## What was verified

- artefacts: 2048x2048 (RGBA, square, transparent corners, opaque centre, transparent fraction 57.1%)
- README-size: 512x512; structurally faithful to the master (mean channel delta 0.45, geometry delta 0.0041)
- composition: 6 renders (360/768/1440 x light/dark) from the real artefact at the real display width; seal centred within 3px and never touching an edge
- determinism: a repeated render is byte-identical; the 512 render is a faithful downscale
- delivery: served over loopback HTTP as `image/png`, bytes identical to the committed file, path and width referenced by README, block below the badges

## Honest limit

No browser render was possible on this host: the snap Chromium cannot create its profile/socket (`Failed to create a ProcessSingleton`), there is no Xvfb, and no surf CLI on PATH — an attempt produced no screenshot at all. The composition is therefore rendered with ImageMagick **from the real artefacts at the real widths**, which is deterministic and reproducible, and the delivery path is proven over real HTTP. What is NOT verified here is GitHub's own CSS rendering of the `<p align=center>` block.
