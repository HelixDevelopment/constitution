## Appendix B — Recursive inheritance & path-independence

Projects that include this constitution submodule MUST tolerate
**arbitrary submodule depth**. Between the main project root and
any consuming submodule there may be N intermediate levels. To
locate this constitution submodule from any depth, every project
SHOULD provide a helper that walks up parents until it finds
`constitution/Constitution.md` (the file you are reading right
now) OR follows `git rev-parse --show-superproject-working-tree`
recursively. The constitution submodule ships
`find_constitution.sh` for exactly this purpose; nested submodules
can source it without knowing their own depth.
