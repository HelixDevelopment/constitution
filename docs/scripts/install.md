# install.sh

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-04 |
| Last modified | 2026-12-20T18:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Trust boundary (CON-650)](#trust-boundary-con-650)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A ~150-line **forwarder**, not an installer in its own right. It exists because many tools are installed with
`curl -fsSL .../install.sh | bash`. Since CON-650 that convention works only in its pinned form: from a release tag
whose `install.sh` carries the check (only tags cut after this change; older tags do not verify), with that tag's
`setup.sh` digest (`HELIX_SETUP_SHA256`) and base URL (`HELIX_SETUP_BASE_URL`), see [Usage examples](#usage-examples).
The copy on `main` refuses with exit 68 (operator decision). `scripts/setup.sh` stays the single implementation of the
install (`docs/guides/setup_script.md`).

Run it when:

- you want the pinned one-line `curl … | bash` install from a release tag (see [Usage examples](#usage-examples)), or
- you already have a checkout and want to reach bootstrap mode by its published entry-point name.

Do **not** look for install logic here. Everything it does is locate `setup.sh`, then run
that `setup.sh` with `HELIX_SETUP_INTERNAL_MODE=bootstrap` in its environment.

## Prerequisites

- `bash` (uses `BASH_SOURCE`, arrays, `trap`).
- `curl` **or** `wget` — required only on the download path (no `setup.sh` beside the script). Neither present and a
  usable pin → exit `66`; with no usable pin the exit is `68`, returned first, before any download.
- `git` and whatever `setup.sh` itself needs; this script adds no requirements of its own.
- Env vars (NAMES only):
  - `HELIX_SETUP_BASE_URL` — directory URL serving `setup.sh`. In the tagged one-liner set it to the SAME tag's raw
    `scripts/` URL: a piped `install.sh` cannot know where it came from, and the default is
    `https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts`, whose `setup.sh` differs from the tag's (digest mismatch, exit `68`). `file://` URLs
    work, which is how the tests and mirrors drive it.
  - `HELIX_SETUP_SHA256` — 64-hex sha256 pin for a DOWNLOADED `setup.sh` (CON-650). Overrides the built-in constant
    `HI_SETUP_SHA256` (set by the release engine at tag time; `UNPINNED` on a branch). No usable pin → exit `68`, before
    any download. Not used for a `setup.sh` that sits next to the script.
  - `HELIX_INSTALL_NO_RUN=1` — load the file (functions defined, traps set) and execute **nothing**. This is the
    test seam; it is checked at the last line, before the forwarder is called.
  - `HELIX_SETUP_INTERNAL_MODE` — **set by this script** to `bootstrap`, not by you.

## Trust boundary (CON-650)

- The pin is **only as strong as the channel `install.sh` itself arrives by**. The one-liner fetches `install.sh` and
  `setup.sh` from the same raw host, so someone who controls that host (or the DNS/CDN path to it) can serve an
  `install.sh` with their own pin or no check. The pin protects a `install.sh` obtained from a more trusted channel
  (a checkout, a verified copy, a tag URL with a digest read out-of-band) against a substituted `setup.sh`.
- `HELIX_SETUP_SHA256`, `HELIX_SETUP_BASE_URL`, `PATH` and `BASH_ENV` are **trusted inputs**: a caller who controls them
  already controls the process (an attacker digest in the environment runs the attacker file).
- A `setup.sh` sitting next to `install.sh` is run **without** a pin (it came with it). A planted neighbour is therefore
  run; follow-up CON-PENDING-INSTALLSH-NEIGHBOUR (placeholder id, not yet filed; mint before landing).
- CON-650 is **not** fixed by this change alone: a trusted, pinned channel needs the release engine to write the digest
  at tag time (follow-up CON-PENDING-INSTALLSH-RELEASE-PIN, placeholder id, owed). Stale statements in
  `docs/security/SLSA_LEVEL.md` §3.4 and the CON-650 file-scope are tracked as CON-PENDING-INSTALLSH-DOCS-STALE
  (placeholder id).
- Follow-ups from the round-3 review (placeholder names only; no id is minted by hand, mint through the allocator):
  CON-PENDING-INSTALLSH-R3-2 (remaining "same base URL" statements in the `install.sh` header and `setup_script.md`),
  CON-PENDING-INSTALLSH-R3-3 (older-tag wording: whose `setup.sh` runs unverified),
  CON-PENDING-INSTALLSH-R3-4 (`main` with an explicit env pin downloads and refuses on mismatch, it does not refuse before download),
  CON-PENDING-INSTALLSH-R3-5 (stale cross-references: this bullet's SLSA mention, `PRODUCTION_READINESS.md:134`, `CAPABILITY_MATRIX.md:67`),
  CON-PENDING-INSTALLSH-R3-6 (`setup_script.md` Status summary stops at revision 10),
  CON-PENDING-INSTALLSH-R3-7 (surviving reviewer mutants X1, X4, X5, X8: assert `LEFT=0` on c1/c4/c5, match every `curl ... install.sh |` command in the doc check, assert the older-tag sentence and stderr in c16; X9 and X10 are prose and need no test),
  CON-PENDING-INSTALLSH-R3-8 (c19 reports FAIL, not SKIP, when `shasum`/`openssl` is absent and then counts every mutant as killed; record a closed-set SKIP outside the kill count),
  CON-PENDING-INSTALLSH-R3-9 (nits: unused `MAINBASE` SC2034, stderr noise in mutant M7, refusal message wording "main/branch copy", a tag with no `install.sh` makes the documented command exit 0 silently).

## Usage examples

```bash
# Tagged one-liner (downloads setup.sh from HELIX_SETUP_BASE_URL, verifies its sha256, then runs it).
# <TAG> = a release tag cut AFTER CON-650 landed (the first such tag is not cut yet); <DIGEST> = the sha256 of that tag's
# scripts/setup.sh, published with the release (none is published yet). BOTH the install.sh URL and HELIX_SETUP_BASE_URL
# name the same <TAG>: the base defaults to main, whose setup.sh differs, so the pin alone would exit 68.
curl -fsSL https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/<TAG>/scripts/install.sh \
  | HELIX_SETUP_BASE_URL=https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/<TAG>/scripts HELIX_SETUP_SHA256=<DIGEST> bash

# Same, forwarding flags to setup.sh
curl -fsSL https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/<TAG>/scripts/install.sh \
  | HELIX_SETUP_BASE_URL=https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/<TAG>/scripts HELIX_SETUP_SHA256=<DIGEST> bash -s -- --dry-run

# Every OLDER tag (and every tag until the first pinned one exists): its install.sh has no check, ignores HELIX_SETUP_SHA256
# and runs main's setup.sh unverified. Until a tag with the check and a published digest exists there is no verified
# one-liner: use a checkout (bash scripts/install.sh), or download setup.sh, read it and run it locally.

# NOT supported: the same URL with `main` instead of <TAG>. That copy is UNPINNED and exits 68 with a message
# naming the tagged form; nothing is downloaded or run.

# From a checkout: uses the setup.sh sitting next to this file — no download at all
bash scripts/install.sh --dry-run

# Point at a mirror or a local directory instead of GitHub raw. Inside a checkout the neighbouring setup.sh wins and the base URL is
# ignored; outside one (a copy of install.sh alone) a pin is required too, otherwise exit 68:
HELIX_SETUP_BASE_URL=file:///srv/mirror/scripts HELIX_SETUP_SHA256=<DIGEST> bash /path/to/install.sh --dry-run
```

What you should see: whatever `setup.sh` prints. This script adds no banner, no progress line and no summary. On
the download path it prints nothing itself on success — the first output you see comes from `setup.sh`.

There is **no `--help`**: flags are passed through verbatim to `setup.sh`. `bash scripts/setup.sh --help` is the
place to read them (`docs/scripts/setup.md`).

## Exit codes

Pass-through plus its own four:

| Code | Meaning |
| --- | --- |
| `0` | `setup.sh` succeeded |
| `1` | `setup.sh` failed |
| `2` | `setup.sh` usage error |
| `3` | `setup.sh` blocked on a precondition |
| `5` | `setup.sh` verification failed (including a failing hook installer) |
| `64` | The entry sentinel is missing — a **truncated** download of `install.sh` itself. Nothing was run. |
| `66` | Neither `curl` nor `wget` is available, and no local `setup.sh` was found |
| `67` | The `setup.sh` download failed, is empty, is incomplete, or does not parse |
| `68` | No usable `setup.sh` pin (UNPINNED copy, empty or not 64 hex), no sha256 tool, or the downloaded `setup.sh`'s sha256 differs from the pin (CON-650). Nothing was run. |
| `130` / `143` | `INT` / `TERM` reached this script and was forwarded to the child |

The `0/1/2/3/5` rows are `setup.sh`'s own contract (`docs/scripts/setup.md`); this script returns the child's
status unmodified.

## Edge cases

- **Truncated `install.sh`.** Everything lives in functions and the last line calls the entry point with a sentinel
  argument (`__HELIX_INSTALL_RUN__`). A cut file either fails to parse or never reaches the call, so a partial
  download executes nothing and exits `64` if it does reach `hi_forward_main` without the sentinel.
- **No `setup.sh` beside the script.** Falls to the download path. The download must satisfy three structural checks before
  anything runs: non-empty, **last line** literally `# __HELIX_SETUP_SH_END__`, and `bash -n` parses. Any failure →
  exit `67`, temp directory removed. A fourth check follows: its sha256 must equal the pin (mismatch → exit `68`).
- **`$0` is a bare shell name.** A stdin-fed shell may report `bash`, `sh`, `dash`, `-bash` or `-sh`. Those are
  blanked so a *file literally named `bash`* in the current directory is never mistaken for this script.
- **The private temp directory** (`${TMPDIR:-/tmp}/helix-setup.XXXXXX`) is removed on every exit path including
  signals: the signal trap signals the child (only when it is a plain pid greater than 1), waits, cleans, then
  exits.
- **`INT` / `TERM`.** Forwarded to the running `setup.sh` — the child is started in the background and `wait`ed so a
  signal can reach it. The signal handler disables further `INT`/`TERM` while it works.
- **Piped input left unread.** When this script arrived on a pipe (not a terminal, not a file), the unread remainder
  of stdin is drained with a 2-second `timeout` so the writing `curl` is not left with a broken pipe.
- **`timeout` absent.** The stdin drain is skipped; nothing else changes.

## Internal behaviour

1. If an argument list arrives without the sentinel `__HELIX_INSTALL_RUN__`, print a refusal and return `64`.
2. Install `INT`→130 and `TERM`→143 traps.
3. Normalise `$BASH_SOURCE`: blank it when it looks like a bare shell name; otherwise resolve its directory.
4. **Local path** — if `<that dir>/setup.sh` exists, run it as a waited-for child with
   `HELIX_SETUP_INTERNAL_MODE=bootstrap`, stdin from `/dev/null`, and return its status.
5. **Download path** — resolve `HELIX_SETUP_BASE_URL` (trailing slash stripped), `mktemp -d`, then `curl -fsSL
   --retry 2 --connect-timeout 15` or `wget -q -O` into `<tmp>/setup.sh`.
   The pin (`HELIX_SETUP_SHA256`, else the built-in `HI_SETUP_SHA256`) is resolved **before** the download; missing or
   not 64 hex → return `68`, nothing downloaded or run.
6. Validate the download (non-empty, end marker, `bash -n`); on failure clean up and return `67`. Then lock the file
   `0400` (inside the private `0700` temp dir) and compare its sha256 with the pin; mismatch or no sha256 tool
   (`sha256sum`, `shasum`, `openssl`) → clean up, return `68`, nothing runs.
7. Run the verified downloaded file (the same bytes that were hashed; no second download) through the same child/`wait` path, clean up, return the child's status.
8. Drain unread stdin when this script came in on a pipe and `timeout` exists; exit with the forwarded status.

## Related scripts

- `scripts/setup.sh` — **the** implementation. Two modes: hook mode (run inside an installed checkout) and bootstrap
  mode (this script always selects bootstrap).
- `scripts/update.sh` — updates a constitution checkout and every submodule, rebase-based. Different job.
- `scripts/install_constitution.sh` — the richer installer (upstream table, agent wiring, backups, `--restore`). If
  you want flags like `--upstream`, `--agent`, `--dry-run` with a printed plan, that is the script; `install.sh`
  only ever reaches `setup.sh`.
- `docs/scripts/setup.md`, `docs/scripts/install_constitution.md`, `docs/guides/setup_script.md`.

## Last verified

2026-12-04 (re-read for the CON-650 revisions on 2026-12-20), in this checkout — script presence, parse cleanliness and the flag/exit-code contract read from source;
the script was **not executed** (it runs an installer):

```bash
$ bash -n scripts/install.sh && echo PARSE-OK
PARSE-OK

$ grep -c 'HELIX_SETUP_INTERNAL_MODE=bootstrap' scripts/install.sh
1
```

A reader can reproduce the parse check with the `bash -n` line above. Reproducing a real run requires network
access to `HELIX_SETUP_BASE_URL` (or a checkout containing `setup.sh`) and **installs into a project** — treat it
as a mutating command and run it only where you intend to install.
