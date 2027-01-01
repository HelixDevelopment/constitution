# RESEARCH3 — SMB file identity, change notification and move detection for LLM Catalog rescan

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Access date for every URL below: 2026-12-31. Documentation only: nothing here was built, run or tested against a real share. No secrets. The author cannot read its own effort level.
Labels: FACT = stated by the cited primary source; INFERENCE = derived from FACTs, not stated by a source; UNCONFIRMED = no primary source found. Arithmetic is marked CALC.

## 1. Stable file identity exposed by SMB

### 1.1 FACTs

1. 64-bit file ID (MS-FSCC 2.1.9): "uniquely identifies a file within a given volume ... generated and stored by the file system. The identifier SHOULD be unique to the volume and stable until the file is deleted." Unsupported: field MUST be 0. Unique id cannot be established: MUST be 0xFFFFFFFFFFFFFFFF. Both values must be ignored. https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-fscc/2d3333fe-fc98-4a6f-98a2-4bb805aff407
2. 128-bit file ID (MS-FSCC 2.1.10): same wording ("SHOULD be unique to the volume and stable until the file is deleted"); unsupported = all zero, not establishable = all 0xFF. https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-fscc/98860416-1caf-4c80-a9ab-8d61e1ccf5a5
3. The word is SHOULD, not MUST: the spec itself allows servers not to meet it. The scope is a volume, not a share, not a server.
4. FileIdAllExtdBothDirectoryInformation returns FileId (8 bytes) and FileId128 (16 bytes) per directory entry, so ids come back during a directory listing without opening each file. https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-fscc/1dbb9619-873e-4834-af01-849dcce87d7d
5. SMB2_CREATE_QUERY_ON_DISK_ID (context "QFid") returns DiskFileId (the 64-bit file id) and VolumeId (8 bytes, "assigned by the server that identifies the volume"). A Microsoft dochelp reply quoted on the Samba list says DiskFileId must match FileInternalInformation and should be unique among files sharing the same VolumeId on the server; the same thread says the value is implementation-dependent, Samba returns file id + device id padded to 32 bytes, and one non-Windows server returned a QFid different from its FileInternalInformation id. https://msdn.microsoft.com/en-us/library/gg604606.aspx ; https://lists.samba.org/archive/cifs-protocol/2019-November/003350.html
6. The volume serial / VolumeId therefore is the second half of the identity key: (server identity, VolumeId, FileId). Two shares on one server may or may not sit on the same volume; the share name is not part of the id.
7. Samba builds its internal file_id from device + inode returned by stat(); vfs_fileid makes the device part unique for clusters (algorithm fsname by default, or fsid). https://www.samba.org/samba/docs/man/manpages/vfs_fileid.8.html . The man page does not describe the SMB2 wire FileId mapping (INFERENCE: wire FileId is derived from st_ino on Samba; thread in item 5 supports "file id + device id").
8. btrfs: each subvolume has its own inode space and reports a different st_dev; Samba developers acknowledge inode duplication and point to vfs_fileid; a Samba-technical thread reports duplicate SMB file_ids poisoning Windows client caches. https://lore.kernel.org/all/[EMAIL]/T/ ; https://lwn.net/Articles/866582/ ; https://lists.samba.org/archive/samba-technical/2021-December/137051.html . Opening wire detail (whether the SMB VolumeId reflects the subvolume): UNCONFIRMED.
9. Linux cifs client: serverino = use server inode numbers instead of client-generated ones; server numbers "may persist" but are not guaranteed unique when several server-side mounts are exported under one share; noserverino numbers "vary after unmount or reboot"; serverino is now default when the server supports it. https://docs.kernel.org/admin-guide/cifs/usage.html . A 2009 patch and a Red Hat article say the client auto-disables server inodes on collision ("Autodisabling the use of server inode numbers") — secondary sources: https://access.redhat.com/solutions/5535561
10. NTFS: file reference = 48-bit MFT record number + 16-bit sequence number; deleted records are marked unused and reused with sequence number +1, so a stale reference is detectable. https://flatcap.github.io/linux-ntfs/ntfs/concepts/file_record.html . The SMB FileId on NTFS carries the MFT record number (INFERENCE); whether the 64-bit FileId includes the sequence number: UNCONFIRMED.

### 1.2 Survival matrix (INFERENCE unless a FACT number is given; none tested)

| Event | Same share/volume | Other share, same server | Other server |
|---|---|---|---|
| Rename / move in same volume (rename syscall) | id kept if the filesystem keeps the inode (FACT 1: "stable until deleted") | n/a (different path, id kept only if same volume) | n/a |
| Move across volumes (even within one share via mount points, or between shares on different volumes) | id changes (copy+delete at filesystem level) | id changes unless same volume | id changes |
| Copy then delete | new id | new id | new id |
| Restore from backup / rsync --inplace vs temp-file rename | rsync default writes a temp file and renames: new id; INFERENCE | | |
| Hard links | identical id, several paths (FACT 9 hints) | | |
| Delete then create | id may be reused (FACT 10 for NTFS; ext4 inode reuse is common knowledge, UNCONFIRMED here) | | |

Consequences: FileId can only prove a move inside one volume. It can never prove a cross-share-different-volume or cross-server move. On Samba over ext4/btrfs/ZFS the id is the inode; ZFS and ext4 detail: UNCONFIRMED (no primary source fetched). NTFS-3G: MFT number (FACT 10, wire path INFERENCE).

### 1.3 Caveats
- Reuse: ids can be recycled after deletion (FACT 1 says stable only until deleted). A "gone then present with same id" pair is not proof of identity; always check size and content signal.
- 0 and 0xFF..FF are "no id" sentinels (FACT 1, 2) and must never be stored as identities.
- 128-bit ids exist for ReFS-like filesystems; the 64-bit field may then be truncated or unique-only-with-VolumeId. Treat the pair (VolumeId, FileId64) and optional FileId128 as one opaque key; do not compare partially.
- DFS: a DFS namespace path may resolve to different servers/targets; the same logical path can land on a different volume after referral changes. Store the resolved target (server, share) with each id, not the namespace path. MS-DFSC not fetched: DFS detail UNCONFIRMED beyond this INFERENCE.
- Samba clustered or snapshotted shares may change device numbers (vfs_fileid exists to fix this for clusters; FACT 7). A changed VolumeId with unchanged FileIds must be treated as "volume changed, ids invalid" and trigger a content-based re-match, not a mass "moved".
- Hard links and reparse points give several paths per id; the catalog must allow one id to have several locations.

## 2. Change notify vs rescan

FACTs: SMB2 CHANGE_NOTIFY watches one directory handle (optionally SMB2_WATCH_TREE for the subtree) with a CompletionFilter (name, dir name, attributes, size, last write, creation, ...). The response buffer is an array of FILE_NOTIFY_INFORMATION, bounded by the client's OutputBufferLength. https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-smb2/598f395a-e7a2-4cc8-afb3-ccb30dd2df7c ; https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-smb2/14f9d050-27b2-49df-b009-54e08e8bf7b5 . The Go library hirochachacha/go-smb2 has `File.WaitForChange` (CHANGE_NOTIFY) — see 4.

UNCONFIRMED (spec page not retrieved): the exact overflow behaviour (STATUS_NOTIFY_ENUM_DIR on buffer overflow, meaning "something changed, rescan"). INFERENCE from general knowledge flagged as such: notifications are best-effort, tied to a live connection/handle, lost on disconnect, server restart, share unavailability, and cannot report changes made while the client was offline.

Implication: notify is an optimisation hint (cheap early warning), never a source of truth. Requirement RESCAN-1 (check every item every scan) and RESCAN-5 (unreachable is not missing) mean the full rescan must stay authoritative. Notify can only be used to prioritise which directories to rescan first or to shorten the interval. A catalog that is scanned on a schedule and must be correct after downtime cannot rely on it. Recommended: do not implement notify in the first milestone.

## 3. Cheap content-identity strategies (costs are CALC, rates INFERENCE)

| Strategy | Detects | Bytes over SMB per file | Failure modes |
|---|---|---|---|
| FileId + VolumeId | move inside one volume | 0 extra (comes with listing, FACT 4) | id reuse; volume change; cross-volume moves invisible |
| size + mtime | moves where tool preserved mtime | 0 extra (listing) | batch-produced model files often share size; copy tools that reset mtime; shares with 2-second or 1-second granularity (UNCONFIRMED) |
| size + sampled hash (head + middle + tail, e.g. 3 x 1 MiB) | most moves/copies | ~3 MiB (CALC) | equal-size files with identical headers/tails and differing middles; for GGUF/safetensors the header is metadata-heavy (INFERENCE) so head+tail alone are weak; middle samples at several offsets needed |
| full sha256 | identical content anywhere | whole file | I/O cost |

Full-hash cost CALC: 1 TB at an effective 100 MB/s (about 1 Gbit/s link in practice) = 10,000 s (about 2.8 h); at 1 GB/s (about 10 GbE) = 1,000 s (about 17 min); and 100 TB catalog = 10-28 days at the same rates. Therefore full hashing every file on every scan is infeasible at TB-to-PB scale and must be lazy and cached (hash only on ingest and when a candidate match needs confirmation). Sampled hash cost per file is constant (about 3 MiB), so 10,000 files = about 30 GB read per scan (CALC), still heavy; sample hash must also be cached and recomputed only when size or mtime changes.

Error rates: random collision of a full sha256 is negligible (accepted cryptographic assumption; no citation fetched). Sampled-hash collision rates are data-dependent and UNKNOWN; measure on the real corpus with the benchmark test (test matrix row "Benchmark").

## 4. Go libraries vs cifs mount

| Option | Reads FileId? | Maintenance (as seen) | Notes |
|---|---|---|---|
| github.com/hirochachacha/go-smb2 | Yes: `FileStat.FileId` (64-bit), `VolumeId` (from QFid), `SameFile`. Directory listings set FileId via FileIdBothDirectoryInformation but not VolumeId. `File.WaitForChange` for CHANGE_NOTIFY. Source: https://raw.githubusercontent.com/hirochachacha/go-smb2/master/file.go | 987 commits; SMB 2.0.2-3.1.1, NTLMv2, Kerberos, encryption, DFS, io/fs; no releases published; last commit date not visible in the fetch (UNCONFIRMED); low-level `x/protocol` marked experimental. https://github.com/hirochachacha/go-smb2 | FileInternalInformation/FileIdInformation not used; FileId128 not exposed (per source read). No 128-bit id. |
| github.com/cloudsoda/go-smb2 | Not confirmed (fork of the above) | 160 commits, BSD-2-Clause, no releases, pre-1.0.0; last commit date not visible; DFS/FileId not mentioned. https://github.com/cloudsoda/go-smb2 | Fork status and divergence UNCONFIRMED; verify before choosing. |
| Mount via kernel cifs, read st_ino | Yes with serverino (default when supported) | kernel-maintained | st_ino may be truncated or client-generated on collision (FACT 9); VolumeId not visible (st_dev is a client mount number); needs root/mount privileges; one mount per share. Not suited for a service that must tell "same volume". |

Recommendation: use go-smb2 (hirochachacha) for the scanner, read FileId + VolumeId, store them with the resolved server/share. Tradeoff: 64-bit only; library API has experimental parts. Validate against each real host type before relying on ids (see 5.3).

## 5. Recommended layered identity algorithm and deterministic test design

### 5.1 Algorithm (for operator decision; INFERENCE)

Stored per item at ingest and updated at each scan: server_id (resolved, not DFS name), share, path, VolumeId, FileId64 (null if 0 or all-F), size, mtime, sampled_hash (N fixed offsets, versioned scheme), full_sha256 (null until computed), last_seen_at.

Per scan:
1. Prove reachability per share with a sentinel read (RESCAN-5). Blind share: all its items inconclusive.
2. Enumerate with FileIdAllExtdBothDirectory-class listing; for each catalog item, look up its recorded path; present and (size, mtime) equal: `present`, no hashing.
3. Path present but size or mtime changed: re-check sampled hash; if it differs, flag `changed` (not in the closed state set: operator decision) and keep the item.
4. Path absent: candidate search among the scan's enumerated files, in this order, each a strictly stronger confirmation:
   a. same VolumeId + same FileId + same size -> candidate (move inside a volume);
   b. otherwise same size + same sampled hash across all scanned shares/servers -> candidate;
   c. candidate becomes `moved` only after a full sha256 matches the stored full hash (computed lazily at ingest or on first candidate). If no full hash is stored yet, mark `missing` with `move_candidates`, never move on sampled hash alone (RESCAN-12).
5. More than one confirmed candidate: `missing` + `move_candidates` list (or `moved-ambiguous`, decision 4).
6. No candidate and share proven reachable: `missing` after the grace count (decision 5); otherwise keep prior state with `check_failed` evidence.
Never delete rows (RESCAN-3). Apply link rewrites in a transaction with previous values recorded (RESCAN-8).

### 5.2 Control needles (§11.4.273, apply per scan and per test)
- Positive: a sentinel file with known content, size, id on each share must be found with the expected FileId and sampled hash; if not, the scan on that share is blind.
- Negative: a fabricated path/hash must not be found and a fabricated candidate must not match.
- Instrument check for ids: the sentinel is read twice via two code paths (listing and QFid/Stat); FileId64 and VolumeId must agree (FACT 5 requires QFid to equal FileInternalInformation). Disagreement marks the host `ids_untrusted`; the scan falls back to hash-only matching on that host.
- Empty result never means absent: zero files enumerated on a non-empty prior share = blind, not mass-missing.

### 5.3 Deterministic test design with a throwaway real share (needs operator decision 1)
Create a dedicated test share on a test host (never a catalog host), one per backend to cover: Samba on ext4, btrfs, ZFS, and an NTFS-3G or Windows share, so the survival matrix of 1.2 is measured instead of inferred. The test creates a corpus of generated files with known, distinct and deliberately confusable content (same size and head, differing middle; duplicates; hard links), records ground truth, and then performs controlled operations:
1. rename in folder; 2. move to another folder; 3. move to another share on the same volume; 4. move to a share on a different volume; 5. move to another server (copy+delete); 6. delete; 7. delete then create new file with the same name; 8. delete then restore the same bytes; 9. duplicate the file in a second place then delete the original; 10. rename + content edit; 11. take the share offline mid-scan (stop the service) for chaos; 12. hard link create/remove.
After each operation run the scan and compare, via a machine-written verdict, the resulting state/location against the recorded ground truth; repeat N>=3 times with identical canonical result (§11.4.50). Capture the FileId before and after each operation per backend; this produces the real survival matrix and the id-reuse rate (does a deleted-then-created file get the same id on that backend). All of it uses real SMB against a real throwaway host; no mocks or fixture servers (§11.4.289); a missing host is SKIP-with-reason. Credentials by variable name only.
Without such a share, only observation of natural drift on read-only hosts is possible; state that gap.

## 6. Implications for CON-PENDING-LC-RESCAN-*

- RESCAN-1/-5/-9/-10/-11: need no identity research beyond the reachability sentinel and the scope lock.
- RESCAN-6: id alone is insufficient (FACT 1, 3; cross-volume/server moves change ids). Confirmed move requires full-hash match; sampled hash is a candidate filter only.
- RESCAN-12 is essential: duplicates and id reuse make ambiguity real, not hypothetical.
- Store VolumeId with every FileId; never compare ids across volumes.
- A full hash at ingest for every item is a one-time TB-scale cost (3.x CALC) and should be a background, resumable, throttled job; until done, cross-host moves stay candidates.
- Notify (section 2) is out of the first milestone.
- Benchmark and Chaos test types gain concrete content: id survival matrix per backend, sampled-hash error measured on the real corpus, bandwidth per scan.

## 7. Operator decisions (adds to REQ-RESCAN section 5)

1. Approve a throwaway real SMB test host/share per backend (ext4, btrfs, ZFS, NTFS/Windows) and its credentials via variables.
2. Confirm go-smb2 (hirochachacha) as the scanner client; accept that it reads 64-bit ids only and needs verification per host.
3. Sampled-hash scheme (number of offsets, block size) and whether a full hash is required at ingest for all items or only on demand.
4. Treat a changed VolumeId with stable FileIds as "ids untrusted -> hash match only"?
5. Whether `changed` (content differs at same path) is a new state outside the closed set of RESCAN-2, or reported separately.
6. Notify: defer entirely (recommended) or later add as a hint?
7. Scan bandwidth budget (MB/s cap, off-peak window) given CALC in section 3.

## 8. Not verified (do not rely on)
MS-FSCC FileInternalInformation page (404 on attempted URL); MS-DFSC; STATUS_NOTIFY_ENUM_DIR wording; ZFS and ext4 inode reuse behaviour; Samba wire FileId derivation beyond mailing-list evidence; last-commit dates of both Go libraries; mtime granularity on Samba/NAS; all error-rate figures.
