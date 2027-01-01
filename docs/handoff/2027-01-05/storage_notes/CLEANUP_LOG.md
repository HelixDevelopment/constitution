# Cleanup log 2027-01-01T12:35:23+01:00 (first attempt rc=127: 'nice safe_rm_rf' cannot exec a function; nothing was deleted)

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

## B1-s-503893115687 (load 37.89)
df before: /dev/nvme0n1p2  1.8T  1.5T  286G  84% /
- /home/milosvasic/.cache/claude-tmp/claude-1000/s/503893115687  size=1.3G rc=0
df after: /dev/nvme0n1p2  1.8T  1.5T  287G  84% /
## B3-bump (load 37.89)
df before: /dev/nvme0n1p2  1.8T  1.5T  287G  84% /
- /home/milosvasic/.cache/claude-tmp/bump-js  size=1.4G rc=0
- /home/milosvasic/.cache/claude-tmp/bump-js-1219  size=1.4G rc=0
- /home/milosvasic/.cache/claude-tmp/bump-const  size=8.3G rc=0
df after: /dev/nvme0n1p2  1.8T  1.5T  298G  83% /
## B4-old-premove (load 35.50)
df before: /dev/nvme0n1p2  1.8T  1.5T  298G  83% /
- /home/milosvasic/.cache/claude-tmp/claude-1000/-home-milosvasic-Projects-constitution/013b6b97-2330-9750-4ee5-95de77324e46.old-premove  size=10G rc=1
df after: /dev/nvme0n1p2  1.8T  1.5T  298G  83% /
## B2-cg_safe_tests (load 36.21)
df before: /dev/nvme0n1p2  1.8T  1.5T  298G  83% /
- /home/milosvasic/.cache/claude-tmp/cg_safe_tests  size=48G rc=0
df after: /dev/nvme0n1p2  1.8T  1.4T  346G  81% /
## Skipped (not deleted)
- claude-1000/-home-milosvasic-Projects-constitution/74ce2b36-... (110 GB): 17+ clones with commits not on any remote (rev_sigpipe wt_* 7 each, idg3 6, engine_created_at_r2 4, ...); cannot prove they are duplicated elsewhere.
- .../ea8542ec-... (3.7 GB): clones with unpushed commits (adv.7T1YL7/*).
- -home-milosvasic-Projects-helix-reader (9.2 GB): hrd071/fsrun has 6 unpushed commits, const299 has 1.
- s/227234861411 (2.4 GB): rel-mut-filter / r3rev clones with 1 unpushed commit each.
- 013b6b97-2330-... (no suffix): symlink to /mnt/DATA7TB, not inventoried.
- small dirs (TestExport*, apk-*, etc.): inventory gives no exact names; not listed precisely. vasic/3d238ae2 (owner decision): untouched.
## B4 retry (2027-01-01T12:37:01+01:00): old-premove had read-only go-mod-cache dirs (first rc=1, partly removed); chmod u+w on that literal path then safe_rm_rf: removed. df: /dev/nvme0n1p2  1.8T  1.4T  355G  80% /
