# Storage inventory 2026-12-31 (read-only; nothing deleted or moved)

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Instruments: df, du -x (nice 15, ionice 2/7, timeout). No du/find/ls on /mnt/DATA7TB. Effort level: cannot read.

## Free space (df)
| fs | size | used | avail | use |
|---|---|---|---|---|
| / and /home (nvme0n1p2) | 1.8T | 1.1T | 620G | 65% |
| /tmp (tmpfs) | 16G | 1.3M | 16G | 1% |
| /mnt/DATA7TB (sda1) | 7.3T | 2.5T | 4.4T | 36% (df only; tree pending: disk under check) |
| /mnt/DATA1TB | ? | 90% | ~93G (conductor figure) | 90% |
§12.9 floor: a consumer-declared DATA value; not read here. UNKNOWN. Proposed working floor for the plan below: keep >=15% or >=100G free on the receiving volume (proposal, not canon).

## claude-tmp breakdown (~/.cache/claude-tmp, 523G per conductor; MEASURED part below)
Measured: claude-1000/ = 251 GB. The top-level `du` of claude-tmp timed out (300 s, host I/O-saturated), so ~270 GB outside claude-1000 is NOT yet itemised (UNKNOWN). Only partly seen: cg_safe_tests 48 GB, bump-const 8.3 GB, bump-js 1.4 GB, bump-js-1219 1.4 GB, clB.gjom ~1 GB, TestExportBesideAWriter* ~1 GB; many small dirs (HelixQA, adr*, apk-*, c-pin, c-rev ...). A second pass with `du --max-depth=1` run in background with a longer timeout is needed.

| path (under ~/.cache/claude-tmp/claude-1000) | size | newest mtime | class | action | risk |
|---|---|---|---|---|---|
| -home-milosvasic-Projects-constitution/e6360c57-1676-4907-adef-c06e287136dc | 2 MB | 2026-12-31 20:55 | LIVE (this session, pid 21054) | NEVER touch | - |
| -home-milosvasic-Projects-vasic/3d238ae2-d49c-4f10-a74d-4d1decde165b (scratchpad 112 GB; keywork 10G, um2 9G, g 3.6G, sc 3.1G) | 112.7 GB | 2026-12-31 20:53 | UNKNOWN/likely LIVE-ish (project "vasic"; sibling session 2ad8deee runs pid 24752; 3d238ae2 itself has no running process seen) | DO NOT delete; ask owner; scratch subdirs (rev/um2/keywork) probably old clones | high |
| -home-milosvasic-Projects-vasic/2ad8deee-1b2f-4f52-9807-ad9a650dbc8d | 3 MB | 2026-12-31 20:55 | LIVE (pid 24752) | never touch | - |
| -home-milosvasic-Projects-constitution/74ce2b36-bc1b-48fc-b31c-c523fed7b15e (scratchpad 110.5 GB, 290 subdirs: rev_sigpipe.* 8.2G, rev 6.3G, rev_manifest_sonar.* 6.1G, fix_manifest_sonar_r2.* 4.9G, review_sync_r5.* 3.6G, engine_created_at_r2.* 2.7G ...) | 110.6 GB | dir mtime 2026-11-28 (scratchpad 2026-11-18; the du --time shows a bogus 2033 date from a future-dated file) | ours-finished (old review/fix clones of Nov 2026; no running process references the session) | DELETE candidate, age ~43 days; verify no unpushed commits per clone first (see script) | medium: clones might hold unpushed work |
| -home-milosvasic-Projects-constitution/013b6b97-...old-premove | 10.2 GB | 2026-11-24 | ours-finished (renamed "old-premove") | delete candidate after check | low-med |
| -home-milosvasic-Projects-constitution/ea8542ec-c6e8-4bfe-9216-923c01b45c43 | 3.7 GB | 2026-12-05 | ours-finished, 26 days | delete candidate | low-med |
| -home-milosvasic-Projects-helix-reader (+4783d69d) | 9.2 GB | 2026-12-01 | ours-finished, 30 days | delete candidate | low-med |
| s/ (session scratchpads: 644871065784 = my scratchpad 6.2G dated 12-31 19:39, 227234861411 2.4G 12-17, 503893115687 1.2G 12-19) | 10 GB | mixed | 644871065784 may be LIVE (parent session); others finished | delete 227234861411 and 503893115687 (>3 days) | low |
| other small session dirs (constitution/*, vasic/*, -home-milosvasic, remember-summarizer-cwd-* x ~hundreds) | each <=1 MB, older than 3 days | various | ours-finished/regenerable | delete if older than 3 days, excluding e6360c57 | low |
| cg_safe_tests/ | 48 GB | not captured | ours-finished test scratch (name = codegraph safe-wrapper tests; regenerable by rerunning the tests) | delete candidate after confirming no running test (pgrep -af codegraph) | low |
| bump-const, bump-js, bump-js-1219 (53 subdirs each: pin-bump clones) | 8.3+1.4+1.4 GB | 12-19..12-20 | ours-finished (11 days) | delete candidate after unpushed check | medium |
| TestExportBesideAWriter*, TestConcurrentToolCalls*, TestF016Memory*, TestSyntheticPairs*, apk-*, adr*, a28, c-pin, c-rev, HelixQA, base-root, buildroot, buildah* | small to ~1 GB each | 11-03..12-26 | go test / build leftovers, regenerable | delete candidate (>3 days) | low (buildah dirs mode --x--x--x: check owner before) |
| .bun-*.so, .org.chromium.Chromium.*, .cm_gate_ledger_t*.log | <10 MB | various | regenerable | leave | none |

Safe-to-delete (finished and >3 days) measured subtotal: 74ce2b36 110.6 + old-premove 10.2 + ea8542ec 3.7 + helix-reader 9.2 + s/ two dirs 3.6 + cg_safe_tests 48 + bump-* 11.1 = ~196 GB measured, plus the unmeasured ~220 GB remainder of claude-tmp (to be itemised).
Needs owner decision: vasic/3d238ae2 112.7 GB.

## Other roots (NOT measured: the first `du` of ~/.cache did not return within the time I allowed; the later runs went to claude-tmp per the conductor's priority)
helix-work 19 GB (conductor figure): never touch const-v74-r5, s9r3, rev3-s9 or anything modified <2 h. Package caches (go, npm, pip, cargo, pub, podman), /var/tmp, ~/.claude-claude*/ non-session parts: UNKNOWN, pending a background pass (commands below).
Observed processes using DATA1TB: npm _npx cache at /mnt/DATA1TB/claude-work/npm (used by running MCP servers: leave).

## DATA7TB to DATA1TB move candidates
DATA7TB is under check elsewhere: nothing there was listed, sized or read. Sizes only from the conductor's message.
| candidate | size | source | fits in DATA1TB 93 GB less floor? |
|---|---|---|---|
| /mnt/DATA7TB/projects/helix_terminator | UNKNOWN pending disk check | conductor | unknown |
| /mnt/DATA7TB llm_catalog data dir | 8.1 GB | conductor | yes |
| /mnt/DATA7TB/helix-work | UNKNOWN | conductor | unknown |
| /mnt/DATA7TB/claude-tmp | UNKNOWN | conductor | unknown |
Budget: 93 GB free minus a proposed 15% floor of the volume (floor value itself UNKNOWN; if DATA1TB is 1 TB the floor is ~150 GB, which is MORE than the 93 GB free, so DATA1TB is already below that proposed floor and nothing should move there until DATA1TB is cleaned or the floor is declared lower by the operator). With a minimal 20 GB floor, ~73 GB is usable: llm_catalog (8.1 GB) fits, the rest cannot be judged. Note the reverse direction is easier: ~196 GB measured reclaimable on the nvme root would free it, and DATA7TB has 4.4 TB free, so moving DATA7TB-bound data is not needed for space on the NVMe.
Proposed safe move procedure (per project, one at a time, after the disk check finishes and the project is idle):
1. `df -h /mnt/DATA1TB`; refuse if avail - size < floor.
2. Confirm no process uses the source: `lsof +D SRC` / `fuser -vm SRC` (ours only).
3. `nice -n15 ionice -c2 -n7 rsync -aHAX --info=progress2 SRC/ DST/` (never --delete).
4. Verify: `rsync -aHAXn --checksum SRC/ DST/` prints nothing; compare `find -type f | wc -l` and `du -sb` both sides; for git repos run `git -C DST fsck` and `git status`.
5. Switch references (symlink SRC -> DST only after step 4, or edit config), run the project's smoke check.
6. Keep SRC until verified by the operator for >=1 day; deletion is a separate decision, with safe_rm_rf. Do not delete in this task.

## Phase B proposed commands (NOT run). Review owner/no-unpushed check first.
```bash
# source ~/Projects/constitution/scripts/lib/safe_rm.sh  (provides safe_rm_rf; refuses empty/shallow/protected paths)
. /home/milosvasic/Projects/constitution/scripts/lib/safe_rm.sh
T=/home/milosvasic/.cache/claude-tmp/claude-1000
P="$T/-home-milosvasic-Projects-constitution"
# 0. check for unpushed work in any clone first:
for g in $(find "${P:?}/74ce2b36-bc1b-48fc-b31c-c523fed7b15e/scratchpad" -maxdepth 3 -name .git 2>/dev/null); do git -C "$(dirname "$g")" log --branches --not --remotes --oneline | head -1 | sed "s|^|$g UNPUSHED: |"; done
# 1. after review:
safe_rm_rf "${P:?}/74ce2b36-bc1b-48fc-b31c-c523fed7b15e" "${P:?}/013b6b97-2330-9750-4ee5-95de77324e46.old-premove" "${P:?}/ea8542ec-c6e8-4bfe-9216-923c01b45c43"
safe_rm_rf "${T:?}/-home-milosvasic-Projects-helix-reader" "${T:?}/s/227234861411" "${T:?}/s/503893115687"
C=/home/milosvasic/.cache/claude-tmp
safe_rm_rf "${C:?}/cg_safe_tests" "${C:?}/bump-const" "${C:?}/bump-js" "${C:?}/bump-js-1219"
```
Remaining measurement commands (run in background, one at a time): `timeout 1800 nice -n15 ionice -c2 -n7 du -x --max-depth=1 -BM ~/.cache/claude-tmp | sort -rn | head -40`; same for ~/.cache, ~/go/pkg, ~/.npm, ~/.cargo, ~/.pub-cache, ~/.local/share/containers, /var/tmp, ~/.claude-claude*/ (excluding projects/).
