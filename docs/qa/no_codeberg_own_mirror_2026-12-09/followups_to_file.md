# Items to file (not yet in the tracker)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T18:00:00Z |
| Status | active |

These two items come out of the independent review of the no-Codeberg follow-ups
(round 1, findings R1-1 and R1-5). They are recorded here instead of in the
workable-items database because this change runs in a worktree, beside other
work that allocates ids; minting ids here could collide with it. The conductor
files them through the workable-items engine (§11.4.202, §11.4.302) and the next
commit on this work names the ids it gets. No existing id is renumbered.

## 1. Bug: `install_upstreams.sh` misreads hosts that git and curl read differently

- **What:** `url_host` in `install_upstreams.sh` is a lexical reader. It does
  not stop the authority at `#` or `?` and does not percent-decode. For
  `https://codeberg.org#@github.com/H/c.git` and
  `https://codeberg.org?@github.com/H/c.git` it reads `github.com` and names
  the remote `github`, while curl (inside git) connects to codeberg.org. For
  `https://codeberg%2eorg/H/c.git` it reads `codeberg%2eorg` (remote
  `codeberg_2eorg`); git and curl decode it to codeberg.org. The installer then
  adds such a URL to `origin`'s push set under a misleading name.
- **Scope:** `install_upstreams.sh` (`url_host`, and the names built from it).
- **Reproduction:** `census_red_oldgate.txt` in this directory, rows F01, Q01,
  P01-P04 (columns `git_target` and `installer_host`), run without a network
  through git 2.53.0, curl 8.18.0 and OpenSSH 10.2p1.
- **Not affected:** this repository's own mirror set. The gate
  `CM-OWN-MIRROR-SET-EXCLUDES` now refuses every such URL before the installer's
  reading is used, so no declared own URL can reach Codeberg this way.
- **Acceptance:** the installer refuses (or reads correctly) every shape the
  census marks as divergent; the census run against the installer alone shows
  no divergence. `UNKNOWN:` whether consumers rely on any of these shapes.

## 2. Task: Roadmap item for removing Codeberg from the Constitution's own mirror set

- **What:** the work in commits `a1580972`, `d1f15904`, `94afc6d4` and the
  follow-ups round after them has no Roadmap item of its own (§11.4.293(A)).
  `CON-322` is the item that work closed, not the item for it.
- **Scope:** `config/own_mirror_policy.conf`, the gate
  `scripts/gates/cm_own_mirror_set_excludes.sh` and its paired test,
  `docs/forges_and_mirrors.md`, the URL census in this directory.
- **Acceptance:** the item exists, carries this work, and reaches its terminal
  state after the independent review returns GO.
