# verify_readme_badge_images.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:20:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Two layers](#two-layers)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Verifies that every badge **image** referenced by `README.md` is something a browser can actually render.

Every other badge check in this repository compares **text**. `compute_badges.sh --check` answers "does the
rendered row match the row we would compute", and it does that well — but it never opens the URL the row
points at. So a badge pointing at an address that serves an HTML error page looked perfectly healthy to every
automated check and arrived in front of the operator as a **broken picture**.

That is not hypothetical. On 2026-12-04 the README carried:

```markdown
[![Ask DeepWiki](https://deepwiki.com/badge.svg)](https://deepwiki.com/HelixDevelopment/constitution)
```

`curl https://deepwiki.com/badge.svg` answers:

```
HTTP 429
content-type: text/html
<body>… bot-protection page with obfuscated JS and mouse-motion probes …</body>
```

It is not an image endpoint. GitHub rendered a broken image, exactly as reported. The control needle that
proved the probe itself was sound: the `img.shields.io` badges in the **same row** answered
`200 image/svg+xml`.

## Two layers

| Layer | Runs | What it proves |
| --- | --- | --- |
| 1. Declared host / existing asset | always, **no network** | the badge points somewhere that can serve an image at all |
| 2. Live image bytes | unless `--offline` | the URL really returns an image, not a 200 that is an HTML page |

Layer 1 is the one that gates a release, because it is **deterministic and offline**: a badge image must come
from a host listed in `config/badge_image_hosts.list` (shipped with `img.shields.io`) or from a vendored asset
that exists on disk with an image extension. Any other host is refused **by name**, with the reason. Adding a
legitimate host is therefore a reviewed data change, not a silent widening of what may render.

Layer 2 additionally rejects: a non-2xx status, a non-`image/*` content-type, an unreachable host (reported as
UNREACHABLE — never as a pass), and a degenerate body under 200 bytes.

## Prerequisites

- `bash`, `python3` (parsing the README), `curl` + `file` (layer 2 only)
- No network is required for layer 1.

## Usage examples

```bash
# the release-gating check: deterministic, no network
bash scripts/testing/verify_readme_badge_images.sh --offline

# full check, including live image bytes for every badge
bash scripts/testing/verify_readme_badge_images.sh

# check a different checkout
bash scripts/testing/verify_readme_badge_images.sh --root /path/to/repo --offline
```

Exit codes: `0` PASS, `1` FAIL (at least one badge cannot render), `2` usage or root error.

## Edge cases

- **A README with no badges** passes: there is nothing to verify, and that is not an error.
- **An absolute local path** (`/assets/x.svg`) is refused: badge assets must be repository-relative so the
  README renders correctly from a clone.
- **A vendored asset that is missing or 0 bytes** is refused, naming the resolved path.
- **Network absent in layer 2** produces an explicit UNREACHABLE failure, not a silent pass — an unverified
  badge is never reported as verified (§11.4.6).
- **A host that answers 200 with HTML** (the DeepWiki shape) fails on content-type even though the status
  looked healthy.

## Internal behaviour

1. Extracts every `![alt](url)` reference from `README.md` with a python regex (both plain images and linked
   images `[![alt](url)](target)`).
2. For remote URLs: resolves the host, checks it against `config/badge_image_hosts.list`, then (unless
   `--offline`) fetches the URL and inspects status, MIME type, size and magic bytes.
3. For relative URLs: resolves against `--root`, requires a regular non-empty file with an image extension.
4. Prints one line per badge; every refusal names the offending URL **and** why.

## Related scripts

- `scripts/badges/compute_badges.sh` — computes the derived badge **row text** and its colours.
- `scripts/testing/update_readme_badges.sh` — writes the computed row into `README.md`, appending
  `config/static_badges.list` verbatim.
- `scripts/testing/verify_readme_logo.sh` — the same "open the artifact" discipline applied to the README logo.
- `config/static_badges.list` — the static (non-derived) badges, including the `Ask DeepWiki` one this script
  was written to stop breaking.
- `config/badge_image_hosts.list` — the declared image-capable hosts.

## Last verified

2026-12-04 — `bash tests/testing/test_verify_readme_badge_images.sh` → `total: PASS=8 FAIL=0`, with
golden-GOOD, golden-BAD (the exact DeepWiki URL), a missing-asset case, a no-badge case, and a paired mutation
that reintroduces the broken URL and confirms it is caught.
