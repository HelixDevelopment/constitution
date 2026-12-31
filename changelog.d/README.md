# changelog.d

One file per change, assembled into the `## Unreleased` section of `CHANGELOG.md` by
`scripts/release/changelog_assemble.py` (guide: [`docs/scripts/changelog_assemble.md`](../docs/scripts/changelog_assemble.md)).
File name: the lowercased Item plus `.md`. Header: `Section:` and `Item:`, a blank line, then the body. Do not
edit the assembled block in `CHANGELOG.md` by hand.

The release hook is opt-in: it runs only when the marker file `changelog.d/.assemble` exists. This repository does not
have it yet (the hook stays latent), so this directory is a no-op until it is added.
