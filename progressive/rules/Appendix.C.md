## Appendix C — Multi-upstream push

This constitution submodule is hosted on multiple Git providers,
and consuming projects often are too. The submodule ships an
`install_upstreams.sh` helper (or invokes the `install_upstreams`
system command from the parent toolkit) that reads `Upstreams/*.sh`
declarations and configures all remotes locally.

Every commit to the constitution submodule MUST be pushed to ALL
configured upstreams. Use a shell helper that iterates `git remote`
and pushes one by one, OR configure `origin` with multiple push
URLs (`git remote set-url --add --push origin <url>` per remote).

---
