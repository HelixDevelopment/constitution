# CON-322 obsolescence evidence (feature-removed)

| Field | Value |
| --- | --- |
| Date | 2026-12-09T13:16:12Z |
| Tree | worktree of main `7d2677ed` (PR #64 merged: Codeberg removed from the Constitution's own mirror set) |
| Item | CON-322 — Codeberg: force-push blocking cannot be read back (scope: the Codeberg mirror of the constitution and any own-org Codeberg repository the apply covers) |

CON-322's subject no longer exists in this project: the Constitution has no Codeberg mirror (operator decision 2026-12-09, `docs/forges_and_mirrors.md`), so no own-org Codeberg repository is covered by the branch-protection apply. Measured on this tree:

```text
$ ls upstreams/
gitflic.sh
github.sh
gitlab.sh
gitverse.sh
m3w.sh
vasic_digital_github.sh
vasic_digital_gitlab.sh

$ env -i PATH=/usr/bin:/bin HOME=/nonexistent KEYS_FILE=/dev/null bash scripts/security/forge_branch_protect.sh --list | cut -d"|" -f1,3
github_hd|https://api.github.com
github_vd|https://api.github.com
gitlab_hd1|https://gitlab.com/api/v4
gitlab_vd|https://gitlab.com/api/v4
m3w|https://git.m3w.org/api/v1
gitflic|https://api.gitflic.ru
gitverse|https://api.gitverse.ru

$ grep -n "^APPLY_ALLOW=" scripts/security/forge_branch_protect.sh
106:APPLY_ALLOW=(github_hd m3w)

$ grep -v '^[[:space:]]*#' config/release.conf | grep -c codeberg   # non-comment lines; positive needle: the same for gitflic on the next line
0
2

$ bash scripts/gates/cm_own_mirror_set_excludes.sh
✅ PASS C1 7 upstream recipe(s), none on an excluded host
✅ PASS C2 release.conf: 7 target(s) checked, none excluded; PUSH_REMOTES declared
✅ PASS C3 forge_branch_protect: 7 built-in target(s) checked, none excluded
✅ PASS C4 policy documented in docs/forges_and_mirrors.md
RESULT: PASS
rc=0
```

What remains is consumer-side only: a project that incorporates the Constitution and adds a Codeberg target still cannot read back force-push blocking on Forgejo. That limit is documented in `docs/guides/security_hardening_scripts.md` (section "Forgejo (Codeberg): force-push blocking is UNCONFIRMED"), and the script reports it as UNCONFIRMED with exit 6, never as a pass. It is not an own-set defect of this repository, so the item is closed as Obsolete (§11.4.90, reason `feature-removed`, superseding item `none`).
