# Workable-item id allocator guide

| Field | Value |
| --- | --- |
| Revision | 20 |
| Created | 2026-12-09 |
| Last modified | 2026-12-19 |
| Status | active (PROVISIONAL: not yet wired into the engine or `report_item.sh`) |
| Tool | `scripts/workable-items/id_allocator.py` |
| Item | D-27 of the 2026-12-09 filing list; the tracker id is minted by this tool once it lands |

## Table of contents

- [Why](#why)
- [Rule](#rule)
- [Commands](#commands)
- [Reservations](#reservations)
- [Scan cache and time budget](#scan-cache-and-time-budget)
- [Audit](#audit)
- [Membership and id domain](#membership-and-id-domain)
- [Content views](#content-views)
- [Read side effects](#read-side-effects)
- [Departures from the D-27 text](#departures-from-the-d-27-text)
- [Tests](#tests)
- [Limits](#limits)
- [Reflogs](#reflogs-review-s3)
- [Review s4](#review-s4-class-rules-sha-256-the-tools-own-reservation)
- [Coverage table (generated)](#coverage-table-generated)

## Why

The engine allocates an id as `max + 1` over ONE database, the working-tree copy
(`nextID` in `scripts/workable-items/cmd/workable-items/crud.go`). Two vehicles that branch
from one base therefore mint the same numbers. Measured on 2026-12-09: CON-679..682 name items on
`main` while vehicles used the same numbers for other work in commit messages, vehicles minted
CON-695..715 in commit messages, and `audit` finds CON-047 naming two different items in two
database copies on refs.

## Rule

```
candidate = 1 + max( ids of every item in every database copy , reserved ids )
while candidate is MENTIONED anywhere: candidate += 1
```

Tips: the object of every ref (branches, remote-tracking refs, tags, notes; each tip is peeled, so
an annotated tag counts, and a ref or tag that names a tree or a blob is read as text), every
stash entry (the whole `refs/stash` reflog, with each entry's index and untracked commits), every commit that a
reflog of any git directory names (`old` and `new` of each entry: see [Reflogs](#reflogs-review-s3)), and
the HEAD of every registered worktree, this one included, also when the worktree is `prunable` or
`locked` (a detached HEAD is on no ref; revision 4, review round 3 F1b).
Database copies: `docs/workable_items.db` (or `--db-path`) in the tree of every tip that names a
commit or a tree (an annotated tag on a tree counts), plus the working-tree copy of this worktree
and of every MEMBER worktree (see [Membership](#membership-and-id-domain), so another vehicle's
uncommitted items count), plus every `--db FILE` (explicit, read by design wherever it is). A
working-tree or `--db` path that is a symbolic link to a file is read at its TARGET: the `-wal` and
`-journal` are read next to the target, where sqlite keeps them (revision 11, review r6 F2: revision
10 looked for them next to the link and missed a row that was only in the `-wal`). The
database path in a tree is looked up with `git ls-tree` for the exact path: a symbolic link there
is BLIND, a directory or submodule there is not a database. Mentions: every database id, every
`CON-N` in a commit object (message and headers, read raw, so a NUL byte or `\x01` in a message
does not end it) reachable from a tip, every `CON-N` in EVERY blob of a tip tree whatever its bytes
(each distinct blob read once; see [Content views](#content-views)), every `CON-N` in an annotated
tag object (tag chains followed), every `CON-N` in a ref name (`feat/CON-0611-x` blocks 611; a name under
`refs/workable-items/reserved/` that is not exactly `<PREFIX>-<N>`, such as `CON-0540.bak`, is
read as a ref name too), every reservation. A number is
matched only when it is not preceded by a letter, digit or `_` and not followed by a digit, so
`XCON-500` is not `CON-500`; a letter suffix (`CON-5000x`) counts as the number (the engine
tolerates suffixes such as `CON-014b`), which only blocks more numbers.

## Commands

```
id_allocator.py next    [--repo DIR] [--prefix CON] [--db-path REL] [--db FILE ...] [--json]
                        [--time-budget SECONDS] [--no-cache] [--no-tree-scan --allow-partial]
id_allocator.py reserve [same] [--purpose TEXT] [--id ID]
id_allocator.py check   ID [same]          (or: check --id ID)
id_allocator.py audit   [same]
```

An argument a command does not take is a usage error (exit 64), never silently ignored
(revision 5, review round 4 N7): a positional `ID` on `next`, `audit` or `reserve` (reserve takes
`--id ID`), `--id` on `next` or `audit`, `--purpose` on anything but `reserve`. An empty id
(`--id ""`, `--id=`, `check ""`) is a usage error, never "no id given" (N3: `reserve --id ""` used
to reserve the next free id).

`next --no-tree-scan` does not read tracked text, so its answer is partial and needs
`--allow-partial`; without it, and with `--allow-partial` on any other command, it is a usage
error (exit 64). Before 2026-12-17 it answered 0 without the flag (review finding: rc 0 while 920
mentions had not been read).

`next` does NOT reserve: its answer is advisory, and another allocator may take the number before
you use it. Only `reserve` makes a number yours.

Exit codes, by command:

| Exit | `next` | `reserve` | `check ID` | `audit` |
| --- | --- | --- | --- | --- |
| 0 | an id printed | an id reserved and printed | the id is free and every source was read | no collision and every source was read |
| 1 | (never) | `--id`: the id is used, or its ref exists; or the id came into use while it was being reserved | the id is used or reserved | a collision |
| 2 | cannot determine (below) | cannot determine (below) | not found, but a source was not read (`--no-tree-scan`, a worktree that cannot be told, or a container that cannot be read) | no collision found, but a worktree cannot be told or a container cannot be read (`audit --no-tree-scan` is not partial: audit reads only database copies, so it gives 0 or 1) |
| 64 | usage, including `--no-tree-scan` without `--allow-partial` | usage, or `--no-tree-scan` | usage | usage |

Cannot determine (exit 2, never a pass): not a git repository; a git command failed; an object
missing in a partial clone (nothing is fetched); a database copy that cannot be read or has no
`items.atm_id` column; a working-tree database path that is a dangling symbolic link, a directory
or cannot be examined (permissions); a working-tree or `--db` path that cannot be resolved (a link
loop); a part of a copy (the file, its `-wal` or its `-journal`) that is not a regular file (a FIFO,
a device, a directory), cannot be read, or is larger than `MemAvailable // 16` (see
[Read side effects](#read-side-effects)); a `-journal` that names a super-journal; a database path
in a tree that is a symbolic link; an id
above 2^63-1 in a database copy or a reservation ref; no free id left below 2^63-1; `reserve`
lost 50 reservation races in total; a registered worktree that cannot be told member or not (see
[Membership](#membership-and-id-domain)); a blob that is a container whose content cannot be
expanded (see [Content views](#content-views)); any other failure while reading (`BLIND: internal
error`). Usage (exit 64): a bad prefix; a given id that is not `<PREFIX>-<digits>` or is outside
1 .. 2^63-1 (a run of any length is decided, leading zeros dropped); a `--db-path` that is empty,
absolute, or has an empty, `.` or `..` part. A digit run in a commit message, file, tag or ref
name is never a usage error, whatever its length.

`--no-tree-scan` skips tracked text: `next` labels its answer `PARTIAL` (`"partial": true` in
`--json`), `reserve` refuses it, and `check` of a number that the partial scan did not find answers
`UNKNOWN ... (PARTIAL: --no-tree-scan)` with exit 2, never `free` with exit 0 (a number found in a
scanned source is still `USED`, exit 1). `"partial"` is also true when a worktree cannot be told
or a container cannot be read; `"worktrees_unknown"` and `"contents_unreadable"` list each with
its reason.

Every git command runs with the caller's repository-locating variables cleared (`GIT_DIR`,
`GIT_WORK_TREE`, `GIT_INDEX_FILE` and the rest of `CL_GIT_SCRUB_VARS`), so under a git hook the
tool reads and reserves in `--repo`, never in the repository the hook belongs to.

Typical vehicle use:

```
id=$(scripts/workable-items/id_allocator.py reserve --purpose "D-27 allocator")
scripts/workable-items/bin/workable-items add --id "$id" ...
```

## Reservations

`reserve` stores a JSON note (id, purpose, tool) as a git blob and creates
`refs/workable-items/reserved/<ID>` with `git update-ref --stdin` `create`. Git refuses `create`
when the ref exists, so two allocators that pick one number cannot both win; the loser moves to
the next number and never overwrites the winner's ref. Only a LOST RACE spends the retry budget
(50); skipping a number that is already used or mentioned costs nothing (review round 2, S6: a
lost race followed by a run of mentioned numbers used to exhaust the budget). Running out of the
budget is contention, exit 2 (`BLIND: contention: lost 50 reservation races; nothing reserved`;
the count is the total of lost races in one run, not consecutive ones), not a refusal. Refs live in the repository's common
directory, so every worktree of one repository sees every reservation. Reservations are never
released (ids are never reused, §11.4.54).

Since 2026-12-17 (review of structural v2, round 1):

- the first scan can take long, so every source is read again right before the ref is created (an
  id seen by either read stays used) and once more right after it. An id that came into use
  meanwhile is refused: exit 1, nothing on stdout, the reservation ref stays. A re-check that
  cannot be completed is BLIND (exit 2). A writer that ignores reservations and takes the id after
  that last read is still not prevented (see Departures: the engine is not wired yet);
- a failed `git update-ref` with no ref there is never read as a reservation: another process's
  lock is waited for (about 3 s), then the answer is BLIND naming the `<ref>.lock` file.

## Scan cache and time budget

A cold scan reads every tracked blob and costs tens of CPU minutes in a large repository. The
result of each blob that was read completely is kept in
`<git common dir>/workable-items-scan-cache/<key>.blobs` (never tracked). What is read is not
reduced: every view of every new blob is still produced.

| Property | Behaviour |
| --- | --- |
| key of the file | the bytes of the tool, the interpreter, zlib, zstd and the prefix; any change reads every blob again (the liblzma, libbz2 and libzstd versions are not in the key: Python reports none of them for lzma and bz2) |
| key of an entry | the blob name; blob content never changes |
| damaged, foreign, cut or unreadable file or line | the blob is read again; no entry ever means "holds nothing" by default |
| a blob with anything CANNOT READ | never cached |
| cache cannot be written | a note; the next run is slow again |
| forgery | the checksum detects damage only; a writer of the git directory can forge it, and can also delete reservation refs |
| cleanup | old files are not removed; deleting the directory is always safe |
| `--no-cache` | neither read nor written |

`--time-budget SECONDS` (default 1800): no unread blob is started after it. The answer is then
BLIND (exit 2), never a smaller one, and the finished blobs stay cached, so the next run goes on
from there. It bounds the blob reads only (the other sources take seconds) and can be passed by
one blob.

## Audit

`audit` groups the rows of one id across every database copy. Two rows are the same item when
their titles are equal after removing trailing parenthesised notes (for example
`(implemented, PROVISIONAL-DONE)`) and folding ASCII whitespace (space, tab, line feed, carriage
return, vertical tab, form feed; revision 10, review r5 F7: a character Python counts as
whitespace but ASCII does not, such as `\x1c`-`\x1f`, `\xa0` or U+3000, is NOT folded, so two
titles that differ only in it stay two titles, case table row ADV12), or when they carry one `created_at`
that is unique within each row's copy. A `created_at` that several rows of ONE copy carry is a
batch stamp and never an identity (measured by the round-2 reviewer: one `created_at` shared by 5
different items in one copy). The relation is closed transitively (union-find), so the verdict
does not depend on the order of the copies. More than one group is a collision, exit 1.

Over-merge (review round 2, S5): an equal `created_at` can still join two different items that
were created in the same second, and transitively bridge a third. Such a merge is never silent:
every id whose identity rests on a `created_at`-only link between different titles is printed as
`ADVISORY <id>: one item only by an equal created_at: 'a' ~ 'b'` (`"advisories"` in `--json`),
and does not change the exit code. Measured by the reviewer on 2026-12-09: CON-624 and CON-640
were merged only by `created_at`; CON-624's stamp is shared by 5 items in one copy, so revision 3
reports it as a collision instead (re-measurement on the real repository is owed, see Limits).
A genuinely different item that shares a title is still reported as the same item (UNCONFIRMED
whether any such pair exists).

Different trailing notes (review of revision 6, F3): removing trailing notes also makes two titles
equal when they carry DIFFERENT notes (`Port the agent (Linux)` and `Port the agent (Windows)`).
That can be one item whose status note changed (measured live shape: CON-043,
`... (implemented, PROVISIONAL-DONE)` ~ `... (OPERATOR DECISION PENDING)`) or two items told apart
only by the note, and the tool cannot tell which. It keeps them as one item (so the live CON-043
merge stays) but never silently: such a merge is printed as
`ADVISORY <id>: one item only after removing different trailing notes: 'a' ~ 'b'`
(`"merged_by_different_notes_only"` in `--json`), and the exit code does not change. A title that
is the other one with notes appended (CON-015, CON-016) is not an advisory. When the two rows
also carry one `created_at` that is unique within each copy, that stamp already joins them and no
notes advisory is printed; a batch stamp joins nothing, so the advisory is printed.

Output (revision 8, answer to review r2 G8): each unordered pair of titles is printed once, also
when three or more copies hold the id. `--json` carries the full titles (no cut) and, for a notes
advisory, a `"notes"` field with the two trailing notes. The text output prints each title as a
one-line view cut around the first place where the titles differ (widened when they differ in
more than one place), so two different titles never print as the same string; a notes advisory
prints the shared title once and then the two notes (`'<title>': '(Linux)' ~ '(Windows)'`).

The whole decision is one case table, `ADVISORY_DECISION` in the test file (ADV01 to ADV10),
one test per row, read in both copy orders.

## Membership and id domain

Membership has THREE outcomes (revision 4, review round 3 F1). For every entry of
`git worktree list --porcelain -z` other than this worktree (paths are read NUL-separated and
decoded with `os.fsdecode`, so a path may hold a newline or bytes that are not UTF-8):

| Outcome | When | What the tool does |
| --- | --- | --- |
| member | git, run inside the listed path, reports this repository's common directory, a git directory that is THIS repository's registration of that path (its `gitdir` file names the path and the path's `.git` names the registration), and that path as the top level | its working-tree database copy is read |
| not a member (proven) | a bare entry ONLY (it has no working tree at all). Nothing else is proof of non-membership (review s1, operator decision 2026-12-18: fail closed): what git finds at a registered path is about that path, not about the registration | counted in `sources.worktrees_not_members`, named on stderr (`note: worktree ... is not a member`), never opened |
| cannot tell | git at the registered path reports another repository, no `.git` entry there (git would walk up to an enclosing repository), a `.git` file that names another registration, `core.worktree` (in the config or `config.worktree`) pointing elsewhere, a registration entry that is a symbolic link, `<common>/worktrees` that is a dangling link, a dangling or unexaminable component on the path of a database file; a registered entry whose path is absent, `prunable` or not (review round 5 R5-1, operator decision 2026-12-18: a worktree moved by hand with `mv`, or one whose parent directory sits on a volume that is not mounted, leaves exactly this and its live copy may hold uncommitted rows; the tool is BLIND naming the path and telling you to run `git worktree prune` when it is gone or `git worktree repair <new path>` when it moved; a `locked` worktree on a drive that is not mounted is the same); a `prunable` entry whose path is PRESENT but holds no `.git` link (revision 5, review round 4 N4: `git worktree repair` can revive it; see below); a path or its `.git` link that cannot be examined (permissions; git also marks a directory it cannot enter `prunable`, so `prunable` alone is no proof); git failing inside the path (dubious ownership, an unreadable `.git` link, no top level, a half-written registration whose `HEAD` is missing); a registration directory `<common>/worktrees/<id>` that `git worktree list` does not list (its `gitdir` file cannot be read or is gone) | counted in `sources.worktrees_unknown`, named on stderr (`CANNOT TELL: worktree ...: reason`) and in `"worktrees_unknown"` |

A worktree that cannot be told may hold a database copy with ids, so it is never treated as free:
`next` and `reserve` exit 2; `check` exits 1 when the id is found anyway and 2 otherwise; `audit`
exits 1 when it finds a collision anyway and 2 otherwise. The current worktree and `--db` files are
members by definition. A relative `gitdir` (`worktree.useRelativePaths`) is resolved against its
registration directory. A plain file in `<common>/worktrees/` is not a registration and is ignored.

N4 decision (revision 5): a `prunable` worktree whose path is present but holds no `.git` link was
"proven not a member" in revision 4; revision 5 answers "cannot tell" instead. This is the
conservative default the operator brief named for round 5: it is REVERSIBLE (one line in
`classify()`, paired with mutant `R5-no-link-is-proof`) and it AWAITS OPERATOR CONFIRMATION. The
cost: such a leftover directory stops `next` and `reserve` until it is removed, repaired
(`git worktree repair`) or pruned (`git worktree prune`).

Id domain: ids are 1 .. 2^63-1, the engine's `nextID` range (int64). Every digit run is bounded
by `parse_digits()` BEFORE it is converted (leading zeros dropped, then more than 19 significant
digits is above the bound), so a run of any length is decided without reaching Python's
4300-digit `int()` limit, and `CON-<4400 zeros>9` is 9 in a message, a given id and a database row
alike (revision 4, review round 3 F2). One bound is applied at every input and output: a database
row or a reservation ref above it is BLIND naming the source; an id
given to `check` or `reserve --id` above it is a usage error; a free-text mention above it (tracked
fixtures such as `CON-99999999999999999999`) cannot collide with an issuable id, so it is dropped
and counted in `sources.mentions_out_of_range`; `next` and `reserve` never print or reserve an id
above it (exit 2 when none is left).

## Content views

Revision 5 (review round 4 N1) reads EVERY blob, whatever its bytes. Revision 4 skipped a blob
with a NUL byte in its first 8000 bytes (the `git grep -I` rule), and a tracked SQLite file at a
path other than `--db-path` was never read: on `main`, `docs/custody.db` names 7 numbers (CON-781,
1045, 2124, 2356, 4112, 4280, 4873) that appear nowhere else, and revision 4 would have issued
CON-781. A mention only ever BLOCKS a number, so reading more can never make an answer wrong.

Revision 6 (review round 5, structural replacement) rebuilt the text extraction. Every view is
built explicitly from the bytes, each container is found by parsing its structure, and every view
and every expansion is charged to ONE byte budget per blob. Views read per blob (`texts()` in the
tool), raw bytes first:

| View | When |
| --- | --- |
| raw bytes | always (binary files, SQLite copies at any path) |
| UTF-16 LE and BE at byte alignments 0 and 1, UTF-32 LE and BE at alignments 0 to 3 (12 views) | the blob holds a NUL byte anywhere |
| text with markup tags removed, and with tags and the whitespace around them removed (an id split across XML or HTML runs, as in a `.docx`, or across pretty-printed XML) | the view holds `<` and `>` |
| PDF `TJ` arrays with the kerning numbers between strings removed | the view holds `(` and a `TJ` array |
| quoted-printable decoded (soft line breaks and `=2D`) | the view holds `=` and a quoted-printable escape |
| base64 decoded, standard and URL-safe alphabets, at all 4 alignments, then read again through every view above | a base64 run that decodes to bytes holding the id prefix or the start of a container |
| every view above, of each container member | the blob is, or holds at any offset, a container (below) |

The wide views are a CODE-UNIT-EXACT projection, not a decode: each code unit becomes its ASCII
byte when it is below 128 and byte 0xFF otherwise. An id is ASCII (`<PREFIX>-<ASCII digits>`), so
the projection finds exactly the ids a decoder would, cannot fail on invalid input (an unpaired
surrogate, a code unit above U+10FFFF), and never joins an id to a following non-ASCII character
(revision 5 kept only code units below 256 in one shifted copy, so `CON-961` followed by U+0131
read as part of a longer token; review round 5 O1). A trailing partial code unit is padded.

Containers, found by parsing (review round 5 O3):

| Format | Recognised by | Read |
| --- | --- | --- |
| gzip (every member) | magic plus a valid header; CRC-32 and size are checked | inflated |
| bzip2, xz, zstd (Python 3.14 or later) | magic plus a valid stream header (xz: header CRC) | decompressed |
| zip (`.docx`, `.xlsx`, `.odt`, `.jar`, zipapp) | a local header at offset 0, or an end-of-central-directory record whose comment length reaches exactly the end of the blob | every member |
| tar (also inside gzip, bzip2, xz) | a header whose checksum is right | every regular member |
| ar (`.deb`, `.a`) | `!<arch>` | every member |
| PDF | `%PDF-` in the first 1024 bytes | every stream, decoded by its declared `/Filter` chain: Flate (Adler-32 checked), ASCIIHex, ASCII85, RunLength; image filters (DCT, JPX, JBIG2, CCITT) are read raw |
| bare zlib | a zlib header with a valid check value, at any offset | inflated (Adler-32 checked) |
| 7z, rar, cab, lz4, lzip, Unix compress, lzop | magic | no reader: CANNOT READ |

A container is looked for at offset 0 and, at every other offset, by magic: gzip, bzip2, xz, zstd,
tar (by its `ustar` field and header checksum), PDF (only inside a blob that holds a NUL byte) and
bare zlib; a zip is found anywhere by its end-of-central-directory record (a zip appended to a
script, a zipapp). ar and the no-reader formats are recognised at offset 0 only. A candidate at an
offset must validate; one that is identified (valid header) but fails to expand is CANNOT READ. A bare
zlib header at an offset is weak evidence (two bytes); when it does not inflate it is counted in
`sources.container_candidates_unverified` and not reported as CANNOT READ.

CANNOT READ (exit 2 for `next` and `reserve`, UNKNOWN for `check` of a number not found, exit 2
for `audit` without a collision; stderr `CANNOT READ: tree:<path>: reason`, `--json`
`"contents_unreadable"`) covers: a damaged stream (bad CRC-32 or Adler-32, a truncated or corrupt
compressed stream, a zlib error); a format with no reader; an encrypted zip member; zstd without a
reader; a PDF stream filter with no decoder (LZW, Crypt); nesting deeper than `MAX_DEPTH` (3); and
the budget exceeded. The part of a damaged stream that did decode is still read before the blob is
reported (an id found there is USED; review round 5 O2). Its raw bytes are always read.

The byte budget (review round 5 O5, RZ8) is derived from the host: `MemAvailable` in
`/proc/meminfo` divided by `MEMORY_DIVISOR` (16), read afresh for each repository scan; a host without that line is
BLIND. `ID_ALLOCATOR_MEMORY_BUDGET=<bytes>` can only LOWER it (a positive decimal integer; any
other value is usage error 64). Every wide view, every transform and every expansion is charged to
the blob's budget, shared by every nesting level. Views are built one at a time and dropped after
use, so peak memory is the blob plus the view being read plus the open expansions. A blob larger
than the budget is not loaded whole: `git cat-file --batch` streams it in chunks whose raw bytes
are scanned (with an overlap, so an id across a chunk boundary is read), and the blob is then
CANNOT READ. Commit objects and tag messages get the same views as tree blobs.

Measurement of revision 6 over this repository's tip tree (the revision-5 figures above it no
longer apply to the new code) is recorded in
[`docs/findings/id_allocator_convergence_round6.md`](../findings/id_allocator_convergence_round6.md);
until it is recorded there, its time, peak memory and CANNOT READ count are UNCONFIRMED.

## Read side effects

Revision 10 (review r5 F3) reads every database copy through a PRIVATE SNAPSHOT: the database
file, its `-wal` file and its `-journal` file are read as bytes (opened for reading only, never
created) into a new private temporary directory, and sqlite opens only that snapshot. The original
copy is never opened by sqlite, so a run does not change it: no `-shm` file is created or
rewritten, no WAL checkpoint runs, no hot journal is rolled back in place, and no file is created
next to it (the only files the tool writes besides the reservation are its scan cache under the git
common directory). Measured before this revision (sqlite 3.46.1): a read-only open of a WAL database
rewrites its `-shm` file, and a read-only open cannot roll back a hot journal. A `-shm` file is not
copied: it is only an index of the `-wal` file and sqlite rebuilds it in the snapshot. The
snapshot is consistent: every part is read twice and the two reads must agree; a copy that changes
between the reads is read again, and after `SNAPSHOT_TRIES` (5) changing reads the run is BLIND.
A copy committed on a tip is read with the same three parts (`<db-path>`, `<db-path>-wal`,
`<db-path>-journal` in that tip's tree).

Revision 11 (review r6 F2, F4 and its super-journal note): a working-tree or `--db` path is first
resolved (`realpath`), because sqlite resolves a symbolic link to the database and keeps the
`-wal` and `-journal` next to the target; a path that cannot be resolved is BLIND. Each part is
opened without waiting (`O_NONBLOCK`: a FIFO never blocks the open), its type is checked on the
opened file, and it is read only when it is a regular file of at most `MemAvailable // 16` bytes
(`copy_limit()`; `ID_ALLOCATOR_MEMORY_BUDGET` does not lower it, because it bounds what a git blob
may expand to and a database copy is never expanded). A FIFO, a device, a directory, a part that
cannot be read (for example mode 0) or a larger part is BLIND, never read and never "absent". A
snapshot holds at most four parts at once (three, plus the second read of one), so about 4 x that
limit. A `-journal` that names a super-journal (sqlite writes one for a commit that spans several
databases) is BLIND before anything is written: when sqlite plays such a journal back it first asks
whether that file exists (no: the commit finished, no roll back), and after a roll back it DELETES
that file when no journal still names it. Measured on revision 10: the tool deleted the file the
journal named. The record is read the way sqlite reads it (from the end of the journal); a journal
whose first byte is 0 is not hot and is read as it is; a record sqlite ignores (a length of 0, a
length past the start of the journal, a checksum that matches neither the signed nor the unsigned
sum of the name's bytes) is not a record.

The database-read contract is `DB_READ_CONTRACT` in the test file. Its file-level rows (DB01 to
DB03): a missing copy is not created; a row that is only in the `-wal` file of a copy is read; the
database file, its `-wal`, its `-journal` and (rule `wal_shm_untouched`) its `-shm` file, the
directory listing and `git status` are byte-identical after `check`, `next` and `audit`. Its read
rules are a GENERATED cross product: every rule of `DB_READ_RULES` on every copy source of
`DB_COPY_SOURCES` (the working-tree copy of this worktree, the working-tree copy of a sibling
member worktree, a `--db` copy, a copy committed on a tip read with `--no-tree-scan`), one
generated test per cell and a meta-test that fails when a cell has no test (review r5 F3: the WAL,
`-shm` and hot-journal rules now run on every source, the sibling copy included). Every cell
checks every id of the rule, a negative control, `next` (exit 2 exactly when a table is CANNOT
READ, and exactly the expected CANNOT READ set: never over-blocked), `audit`, and that no command
wrote the copy.

Which tables are read (revision 10, review r5 F1 and F2): the list of tables comes from sqlite's
catalogue (the statement `PRAGMA main.table_list`, never the function `pragma_table_list`, which a
table or view of the database can shadow), never from CREATE text. Every `table` and `shadow` table is read
whole, `sqlite_schema` included (an id in a CREATE text or a column DEFAULT is read). A `virtual`
table is read only when its text is PROVEN readable; otherwise it is CANNOT READ
(`CANNOT READ: database:<copy>:<table>`; exit 2 for `next` and `reserve`, UNKNOWN for a free
`check`). Proven readable means all of: (1) its columns (`PRAGMA table_xinfo`) are those of a
full-text table, a hidden `rank` column (FTS5) or `docid` column (FTS3 and FTS4); any other module
(rtree, fts5vocab, a module this sqlite does not have) is CANNOT READ; (2) its integrity check
passes (`'integrity-check'`, with rank 1 for FTS5), which compares the full-text index with the
text the table reads back, so an external content table that is missing, empty, stale or holds
other rows than the index fails it (but see [Limits](#limits): a stale text that gives the same
tokens passes it); (3) every declared column is read THROUGH the table itself (so the text of an
FTS4 table with `compress=` arrives uncompressed, although its `<name>_content` holds the
transformed text), and a NULL it returns counts only when it is PROVEN to be a NULL stored in the
shadow table: in the snapshot every NULL cell of the matching column of `<name>_content` (column
`c<k>` for FTS5, `c<k><column name>` for FTS3 and FTS4) is set from NULL to the text `00` and the
column is read again through the table; it must then return no NULL (the change is rolled back). A table's NAME proves nothing: sqlite lists ANY
table named `<name>_content` as `shadow`, also an ORDINARY table created before or after a
contentless table (review r6 F1: revision 10 took a full-text table as readable, and read only
`<name>_content`, whenever a table of that name was listed as `shadow`; so it read an ordinary
table in place of a contentless one and reported the contentless table's ids free). A contentless table returns NULL for every indexed column (its text is only
in the index), an external content table reads its text from another table, and neither reads the
cell that was set, so a NULL there is CANNOT READ. With `contentless_unindexed=1` (sqlite 3.48 or
later) `<name>_content` exists and holds the UNINDEXED columns only: those are read, an indexed
column returns NULL and the table is CANNOT READ. An external content table with a real NULL cell
is CANNOT READ too: fail closed (no id can hide in a NULL cell whose table passes the integrity
check, so this over-blocks; it is the price of not trusting a name). The proof does not match rows
by `rowid`: an FTS5 table NAMED `rowid` returns its hidden table-name column for `rowid`, the same
value for every row (measured, sqlite 3.46.1 and 3.53.1). FTS3 has no `compress=` option (measured,
sqlite 3.46.1: `fts3(a, b, compress=hex, uncompress=unhex)` makes two more columns named
`compress` and `uncompress`). A column name that is not UTF-8 makes that table CANNOT READ; every
other table is still read (revision 11, review r6 F5). The integrity check and the proof of a
stored NULL are an INSERT and an UPDATE statement; both run only on the private snapshot and are
rolled back. The INSERT cannot run code defined in the database (sqlite allows no trigger on a
virtual table); the UPDATE can, so since revision 12 it runs only behind the three guards
described below, and a table it cannot prove is CANNOT READ. Revision 9 instead matched CREATE
text with a regular expression; the reviewer of revision 9 showed spellings it missed (review r5
F1), and every spelling of the content option and of the module name is now a generated rule
(FTS4 and FTS5).

Revision 12 (review r7 of revision 11, NO-GO; finding N1: the UPDATE of the stored-NULL proof fired
a trigger the database defines, the trigger emptied a contentless table, and that table's id read
as free) treats the whole CLASS: any state that the tool runs or trusts from inside the database it
reads can make an id read as free. Every member of the class, and what closes it, is listed in
[`docs/findings/id_allocator_convergence_round12.md`](../findings/id_allocator_convergence_round12.md).
The reader now works as follows.

- **The structure is checked first.** sqlite's b-tree check of the WHOLE file
  (`PRAGMA integrity_check`) must run and must report no page error (a row that starts with
  `*** in database `), or the copy is BLIND. A table whose root page is forged to point at another
  table's b-tree, or at an empty b-tree whose own schema row is deleted, reads other rows or none,
  and its own per-table check passes; only the whole-file check sees the page that is used twice or
  never (measured on sqlite 3.46.1 and 3.53.1). The other rows of that check (per-table and
  full-text messages) are not used here, because each table is judged by its own check below: a
  contentless or broken external FTS4 table adds such a row and stays CANNOT READ, not BLIND.
- **Each ordinary and shadow table must pass its own check** (`PRAGMA integrity_check("<table>")`)
  before it is read, or it is CANNOT READ. That check compares the table with its indexes, so a
  covering index forged to leave out a row (the query planner reads the index, not the table) is
  seen. The name is always quoted: unquoted, a number such as `7` is the error limit of the
  whole-file check, not a table.
- **`items` must be one ordinary table** (a view, a virtual table, or either in another letter case
  such as `Items`: BLIND) and must pass its own check (else BLIND).
- **A catalogue kind the tool does not know** (`PRAGMA main.table_list` gives `table`, `shadow`, `view`
  and `virtual`) is CANNOT READ.
- **The proof's UPDATE runs behind three independent guards.** L1: right after the snapshot is
  opened, triggers (`SQLITE_DBCONFIG_ENABLE_TRIGGER`, which also covers the INSTEAD OF triggers of a
  view) and foreign-key actions (`PRAGMA foreign_keys = OFF`; measured on both builds: an
  `ON UPDATE CASCADE` still runs with triggers off) are turned off, and both are read back at the
  point of the write; if either cannot be turned off or read back, the proof does not run and the
  table is CANNOT READ. L2: a trigger that `sqlite_schema` lists on `<name>_content` makes the table
  CANNOT READ before the write (letter case is ignored in the table name and in the type, as sqlite
  ignores it: a row whose type is written `TRIGGER` is loaded and runs, measured). L3: after the
  write every row of the full-text table is read again, and the rows must be the rows read before
  with only the NULLs of the proven column replaced by one value; any other change makes the table
  CANNOT READ. A write that fails (a CHECK on the shadow table, a view with no trigger, a trigger
  that raises) proves nothing: CANNOT READ.
- **No user function, collation or extension is registered, and none is loaded.** So schema code
  that names one does not run. A VIRTUAL generated column or a CHECK that names a function sqlite
  lacks, and an index whose expression or WHERE names one or whose column names a collation sqlite
  lacks, make the whole-file check raise, and the copy is BLIND (this over-blocks, see
  [Limits](#limits)). A STORED generated column and a column that names an unknown collation are
  read as stored (measured on both builds).
- **Views are not read** (their rows are SQL the database defines), and attached or auxiliary
  databases are never attached: only the snapshot's `main` schema is read.
- **Views are switched off on the read connection** (revision 13, review r8 F2;
  `SQLITE_DBCONFIG_ENABLE_VIEW`, read back by `_views_off`). A full-text table whose external
  content is a VIEW can therefore no longer be read (its view body is SQL stored in the database and
  can answer differently on a later read, `changes()` or `total_changes()`): that table is CANNOT
  READ, an over-block that is stated here and not removed. On a Python without `getconfig` /
  `setconfig` (before 3.12) a database that holds any view has every full-text table CANNOT READ,
  and a database without a view is read as before. The list of tables is the statement
  `PRAGMA main.table_list`, never `pragma_table_list` (a table or view of that name in the database
  answers a query that names it, revision 13, review r8 F1).

TEXT and BLOB values are read as bytes (`text_factory = bytes`) and matched on their bytes: a cell
that is not UTF-8 never makes the run BLIND, and neither does CREATE text that is not UTF-8
(review r5 F6: revision 9 read `sqlite_master.sql` as text, and such a byte made the run BLIND).
`items.atm_id` is matched on its bytes (no decoder). The `title` and `created_at` of `items` are
decoded with `surrogateescape` (revision 9, review r4 S1): a byte that is not UTF-8 is kept as a
lone surrogate, so the decode is lossless and two titles that differ only in such a byte stay two
titles. Every wrong decoder (strict, replace, backslashreplace, ignore) on every decoded column is
a generated case of ADV13 and a generated mutant (review r5 F4). In JSON such a byte is printed as
a `\udcXX` escape. A table whose NAME is not UTF-8 cannot be queried through Python's sqlite3 and
is CANNOT READ.

Every git command runs with `GIT_NO_LAZY_FETCH=1` (git 2.44 or later): in a partial clone an object
that is not present is BLIND, never fetched from the promisor remote. A database row whose
`atm_id` is stored as a BLOB is decoded and counted like a text id; a row whose `atm_id` is NULL
or has another prefix is counted in `sources.database_rows_without_id`.

## Platform floors and reader controls

The tool refuses (exit 2) below these floors: sqlite 3.37.0 (`PRAGMA table_list` exists from that
version; an older sqlite ignores an unknown pragma and returns no row and no error), git 2.45
(`rev-parse --show-ref-format` and the reftable backend; `GIT_NO_LAZY_FETCH` itself is 2.44) and Python 3.11. The git floor
was 2.44 up to review s3 (S3-11): the tool calls `rev-parse --show-ref-format` and `for-each-ref --include-root-refs`,
which the local release notes place in 2.45.0 (the exact introduction of the second option is UNCONFIRMED: no older git
is installed on the host to run).

A version number alone proves nothing, so no empty or partial answer of a reader is trusted without
a control that shows the reader can see:

| Source | Control |
| --- | --- |
| table list of a copy | it lists `sqlite_schema`, and agrees with `main.sqlite_schema` in both directions |
| rows of a table | their number equals `count(*)` |
| columns of `items`, of a virtual table | a second reader (`created_at` probe, width of `SELECT *`) |
| database file, `-wal`, `-journal` | directory listing and file size |
| refs (files format) | `git for-each-ref` equals the ref files; checked-out branches are listed |
| refs (reftable format) | `git for-each-ref` equals `git show-ref`; checked-out branches are listed |
| reservation of the candidate id | looked up by name; `reserve` writes with `--no-deref` and reads back |
| commit, tag, blob objects | hashed to their names; history closed under parents |
| trees | the walk equals `git ls-tree` |
| stash | `git log -g` equals `refs/stash@{N}` by index and `refs/stash@{count}` must not exist (both ref formats); in the FILES format only, the reflog file equals `git log -g`; parents equal `git rev-list --parents` |
| worktrees | this one and every registration directory are in `git worktree list` |
| database copies | at least one was read |

A symbolic ref that names no object is listed by no git command. In the files format the tool finds
such a ref on disk and is BLIND when it is under `refs/workable-items/reserved/`. In the reftable
format there is no file to read: only the two spellings of the candidate id are looked up (`CON-008`
and `CON-8`), so another spelling of it (`CON-0008`) held by a dangling symbolic ref is not seen.

## Departures from the D-27 text

1. D-27 says "1 + max over ... any `CON-N` in commit messages or tracked text, fixture ranges
   excluded". Tracked text holds fixtures up to `CON-99999999999999999999` and examples such as
   `CON-2100`, and no list of fixture ranges exists. The tool instead lets free-text mentions
   BLOCK their exact number without raising the maximum. No mentioned number is ever issued, so
   no fixture list is needed; the cost is that numbering has gaps wherever a number was mentioned
   before it was issued. This departs from gap-free numbering; whether the operator accepts it is
   operator question Q10.
2. Wiring is owed: the engine's `add --prefix` and `scripts/reporting/report_item.sh` still use
   the single-database rule. Until they call this tool (or take `--id` from it), a vehicle must
   call `reserve` itself.
3. Reservations are local to one repository's refs. Sharing them across clones needs the
   `refs/workable-items/reserved/*` refs pushed and fetched; that is owed and was not done.
4. D-27 asks for a gate that "fails any id used for two items". `audit` covers only part of it:
   it compares database copies, with a heuristic identity rule (above); an id reused in commit
   messages or text for another item is not detected; and it is a command, not a registered CM
   gate. The gate is owed.
5. `scripts/workable-items/remint_ids.py` (line 1260 at the time of writing) still picks new ids
   as `max over the target database + 1`. That rule can hand out a number this tool would refuse
   (one reserved, or mentioned in a commit message or another ref's database). Until re-minting
   takes its numbers from `id_allocator.py reserve`, a re-mint can reintroduce the collision this
   tool prevents. The integration is owed.
6. The engine's `subtask-add` (`scripts/workable-items/cmd/workable-items/subtask.go:65`,
   `allocSubtaskID`) mints child ids `<parent>-NNN` from a per-database counter in the `meta`
   table: two vehicles that add a child to the same parent mint the same child id. This tool reads
   a child id only as its parent number, so it can neither reserve nor check a child id. Found by
   the independent review of revision 6 (F2, class enumeration of id-minting paths). The wiring
   (or a child-id mode in this tool) is owed.

## Tests

- `scripts/workable-items/tests/test_id_allocator.py`: hermetic tests over a throwaway repository
  that reproduces the vehicle-and-main collision, including the old rule's collision
  (characterisation), concurrent reservations, a race loser, a second worktree, an unreadable
  database (BLIND) and usage errors. HOME is never changed; git global and system config are off.
  `V2R1Test` holds the findings of the review of structural v2 round 1 (late writers, the scan
  cache, the partial `next`, `--separate-git-dir`, ref locks, a large object with wrong bytes); it
  drives the unchanged tool with a `git` shim placed first in `PATH`. `V2R2Test` holds the findings of
  review round 2 of v2, `V2R3Test` those of round 3 (an identical note at the lost race, what the first
  read saw, a member worktree reached through a link, the lock refusal with a path longer than 200
  characters) and `V2R4Test` those of round 4 plus the class-wide enumeration of every decision point
  that can hand out a held id: [the inventory](../findings/id_allocator_decision_points.md) names the
  test and the registered mutant of each. The labels `V2`, `V2R2`, `V2R3` and `V2R4` of the mutants
  are the same rounds (`V2` round 1).
- `scripts/workable-items/tests/test_id_allocator_mutation.sh`: paired mutations (§1.1) listed in
  `scripts/workable-items/tests/id_allocator_mutants.py`, each must make a named test fail: the
  author's M1-M8 (revision 1), R2-* (revision 2, the answer to review round 1), R3-*
  (revision 3, the answer to review round 2) and R4-* (revision 4, the answer to review round 3);
  the reviewer mutants RM1-RM6 (review round 1), RV1-RV6 (review round 2), RX1-RX4 (review
  round 3; RX2 ported because its site no longer exists, see `id_allocator_mutants.py`) and
  RY1, RY2, RY4, RY5, RY16, RY17, RY18, RY23, RY26 (review round 4, verbatim; RY15 ported, RY7
  inverted by N4); R5-* (revision 5, the answer to review round 4); the reviewer mutants RZ2,
  RZ4, RZ5, RZ6, RZ8, RZ9, RZ13 (review round 5) and R6-* (revision 6, the structural
  replacement). Revision 6 rewrote the extraction code, so every mutant whose site was there is
  PORTED (suffix `-PORTED`: the same input dropped or the same check removed, on the code that now
  does that job). The reviewer mutants RB15, RB22 (ported: its find text also occurs in
  `note_chain`) and RB32 of the review of revision 6 survived the whole revision-6 suite; each now
  has a behaviour test (`Round7Test`), and R7-* are the author's mutants of the F3/F4 follow-ups.
  The reviewer mutants RC1-RC10 of the review of revision 7 are adopted VERBATIM; each is killed
  by a row of the two case tables of `Round8Test` (`DB_READ_CONTRACT`, `ADVISORY_DECISION`; a
  meta-test checks that every row has its test and every test its row). RC6 and RC10 were
  reported as "no behaviour change" but do change it (RC6: BLIND on a virtual table whose module
  is missing, DB09; RC10: a false advisory when whitespace differs on both sides, ADV06). R8-*
  are the author's mutants of revision 8 (bytes read, pairs once, the notes field, full titles,
  distinct and widened views). The reviewer mutants RD1, RD2, RD3, RD4, RD6, RD7, RD8 and RD9 of
  the review of revision 8 are adopted VERBATIM, each killed by a generated cell of
  `Round9DbReadTest` or a test of `Round9Test` (RD5, `nolock=1`, was not part of the request and is
  not adopted); R9-* are the author's mutants of revision 9 (contentless FTS, lossless decode).
  Revision 10 replaced the database read, so 26 mutants whose site was there are PORTED (suffix
  `-PORTED`, listed in `_RETIRED_R10`). The reviewer mutants RV1-RV8 of review r5 are adopted as
  RE1-RE8 (RV1-RV6 already name the round-2 mutants; RE4, RE5, RE6 verbatim, the rest ported);
  R10-* are the author's mutants of revision 10 (snapshot parts and retries, the virtual-table
  proof, the schema table, ASCII-only folding) and R10-decoder-* are GENERATED: every decoded
  column with every wrong decoder. Two mutants of the first named run of revision 10 were
  EQUIVALENT and were removed with their reason recorded in the round-10 record: RE3 at the
  scan-error return (a contentless FTS4 table is stopped by the integrity check first; RE3 now
  ports to that check) and R10-note-chain-not-folded (its only caller already folds; the second
  fold was removed from the tool).
  Revision 11 (the answer to review r6) moved six mutant sites; they are PORTED (suffix
  `-PORTED11`, listed in `_RETIRED_R11`). The reviewer mutants RW1 and RW9 of review r6 (both
  survived revision 10) are adopted VERBATIM and killed; RW2 (the `-journal` left out of the second
  read) is recorded as EQUIVALENT with its reason in `id_allocator_mutants.py`. R11-* are the
  author's mutants of revision 11 (parts opened without waiting, regular files only, the size
  limit, the resolved path, the super-journal record, the stored-NULL proof, the column name that
  is not UTF-8). The rules that need `contentless_unindexed=1` SKIP with the reason on sqlite older
  than 3.48 (the mutation runner uses the system Python, sqlite 3.46.1 on this host).
  Revision 12 (the answer to review r7) adopts the reviewer mutants RR2, RR3, RR4, RR13, RR16, RR30,
  RR46 and RR47 VERBATIM (each find/replace applied to revision 11 gives the reviewer's file byte for
  byte) and kills each with a behaviour test; R12-* are the author's mutants of revision 12 (the
  inert connection and its read-back, the trigger check on the shadow table, the row cross-check
  after the proof, the per-table and whole-file integrity checks, `items` as one ordinary table,
  the unknown catalogue kind). Since revision 12 a mutant counts as KILLED only when its named run
  printed `Ran N` with N > 0 and at least one `FAIL:` or `ERROR:` line; any other non-zero exit is
  NO-RUN, and a NO-RUN fails the whole run (review r7 N7: before, any non-zero exit counted as a
  kill, so a run that found no test or crashed on start counted too). A named test that selects no
  test is BLIND before any mutant runs.
  `--full` runs the WHOLE suite against every mutant instead of its named tests.
- `scripts/workable-items/tests/test_id_allocator_mutation_selftest.sh`: checks the kill rule of the
  mutation runner itself on a throwaway tool and test file, five cases: a killed mutant (KILLED), a
  survivor (SURVIVED), a test name that selects no test (BLIND), a run that prints `Ran N` and
  fails with no `FAIL:` or `ERROR:` line (NO-RUN), and a mutant that stops the test file before any
  test runs (NO-RUN). Each of the runner's own mutants RN1 to RN4 makes it fail.
- `scripts/workable-items/tests/id_allocator_rz_verbatim.py`: applies the review-round-5 reviewer
  mutants VERBATIM to revision 5 (`git show 25a3ad53`) and runs the revision-6 tests against each;
  a mutant counts as killed only when the test passes on unmutated revision 5 and fails on the
  mutant.
- `scripts/workable-items/tests/id_allocator_rv_verbatim.py`: applies the review-r5 reviewer
  mutants RV1-RV8 VERBATIM to revision 9 (`git show 882ae75e`; each mutated file is byte-identical
  to the reviewer's) and runs the revision-10 tests against each, with the same
  killed-on-behaviour rule.
- `test_r6_decoder_branch_census` (in the suite): a corpus that reaches every decoder branch
  (`DECODER_BRANCHES` in the tool, recorded by `_hit()`), a negative control (plain text reaches
  only `raw`), and a static check that the recorder names equal `DECODER_BRANCHES`.
  Remote-tracking refs are covered by a hermetic bare-remote test, not by the real-refs run.
- `scripts/workable-items/tests/test_id_allocator_real.sh`: read-only run over this repository's
  real refs, checked with independent instruments and control needles.

## Limits

Every database copy is read through every ordinary table, not only `items`: an id in any text
or blob value (`item_history`, `obsolete_details`, `test_diary`, `parent_atm_id`, any other table,
`sqlite_schema`) blocks its number, labelled `database-text:<copy>:<table>` (review of revision 6,
F4: an id left only in `item_history` of a working-tree copy was issued again). A virtual table is
read only when its text is proven readable ([Read side effects](#read-side-effects)); every other
virtual table (contentless full-text, an external content table that does not match its index,
rtree, fts5vocab, a module this sqlite does not have) is CANNOT READ (exit 2 for `next` and
`reserve`, UNKNOWN for a free `check`). That fails closed: such a table stops allocation until it
is removed or fixed. This repository's database has no virtual tables (measured 2026-12-15 on the
working-tree copy: `PRAGMA main.table_list` lists none of type `virtual`).

Shapes still NOT read (an id that lives only there can be issued again):

- text or a database in a tree that is in no tip (a file deleted before the current tips; older
  blobs of a file);
- a commit that only a reflog named and that git has since expired AND collected (the object no longer exists, so it
  cannot be read by this or any tool; see [Reflogs](#reflogs-review-s3));
- unreachable (dangling) objects;
- a database copy that is in no tip, in no member worktree and not passed with `--db` (for example
  in a separate clone), and reservations of another clone (not pushed or fetched);
- ids written only in uncommitted text files (untracked, modified or only staged);
- per-worktree refs of OTHER worktrees are now READ (revision 14; review round 4 N6 of an earlier
  version said they were not): the files ref format through the registration directories under
  `<common>/worktrees/<id>/`, the reftable format through `for-each-ref` per worktree. Proof:
  `test_vis_other_worktree_private_ref_is_read`. What stays outside is a worktree that cannot be
  examined at all (BLIND, not read as free); `git gc --prune=now` is unchanged;
- content that the [content views](#content-views) do not decode (revision 6 list, review round 5
  O6; the ones revision 6 now reads are base64, quoted-printable, bare zlib, PDF `TJ` kerning and
  pretty-printed XML):
  - PDF text drawn through a font encoding (glyph codes, not characters), and PDF object streams
    only through the stream filters listed above;
  - an id written through an escape (`CON\u002d7` in JSON, `CON%2D7` in a URL, `CON&#45;7` in
    HTML, `CON\x2d7` in source code);
  - base64 of UTF-16 or UTF-32 text, base64 of a blob that is neither text holding the prefix nor
    a recognised container, base64 split by anything other than line breaks, base64 whose encoded prefix is itself split
    by a line break (the run is joined across line breaks, but the cheap first check that the
    view holds an encoded prefix is made on the unjoined view; measured in-process: a line break at
    3 of the 103 positions of one 104-character run hides the id), and other encodings
    (uuencode, yEnc, base32, Ascii85 outside a PDF);
  - a zip at an offset whose end-of-central-directory record is not at the end of the blob (a zip
    with trailing bytes after it), and ar or a no-reader format at an offset;
  - a bare zlib stream at an offset that is damaged (it is counted as an unverified candidate,
    not reported as CANNOT READ, because two header bytes are not proof of a stream);
  - archive formats with no reader at all are CANNOT READ, not read;
  - in a blob larger than the budget, only the raw bytes are read; an id longer than 4096 digits
    that crosses a chunk boundary is not read whole;
  - Git LFS content (only the pointer is in git) and the content of a submodule (another
    repository; its own allocator answers for it);
- a damaged or unsupported container is not skipped: it is CANNOT READ (exit 2 for `next` and
  `reserve`), which stops allocation until it is fixed or removed from every tip;
- an id inside a database cell in an encoded form (base64, zlib, any compressed or escaped
  value): values read through sqlite (every working-tree copy, every `--db` copy and every
  committed copy) are matched on their raw bytes only, without the content views above (review r2
  G5). For a committed copy the tree scan also reads the database blob with the content views:
  the reviewer of revision 8 measured (review r4 D1, one small fixture) that a base64 id in a TEXT
  cell and a zlib-compressed id in a BLOB were reported USED by the tree scan, and with
  `--no-tree-scan` the answer was UNKNOWN (exit 2: fails closed). An encoded id that sqlite stores
  across overflow pages of a large database (so its bytes are not contiguous in the blob) is
  UNCONFIRMED (not measured). A working-tree or `--db` copy gets no tree scan, so such an id there
  is not read;
- none for virtual tables: since revision 10 a virtual table whose text is not proven readable
  is CANNOT READ, not skipped;
- an id in the text of an EXTERNAL content full-text table that was changed after it was indexed
  to a text that gives the SAME tokens (`see CON-940` indexed, `see con 940` stored): the
  integrity check compares tokens, not text, so it passes, and the id is not in the text the
  table reads back (review r6 F6; pinned by
  `test_r11_f6_token_equivalent_stale_content_is_a_documented_limit`). This is a limit of
  full-text indexes, not of the reader: the index holds tokens, not the text;
- an id that exists only as the OUTPUT of a view's SQL and is stored in no table (a view
  `SELECT 'see CON-' || n FROM t` over a table that holds only the number): views are not read,
  because their rows are SQL the database defines, and the stored number alone is not an id
  (revision 12; measured on sqlite 3.46.1 and 3.53.1: such an id is not reported and the file's raw
  bytes do not hold it). An id stored in the table under the view is read from that table.

Decisions that over-block (they stop allocation where no id can hide): an external content table
with a NULL cell is CANNOT READ (above); a super-journal record that sqlite would ignore because its
name is longer than the VFS allows is still BLIND, and so is a record whose name begins with a 0 byte
(sqlite reads that name as empty and rolls the journal back as if it named no super-journal;
measured on sqlite 3.46.1 and 3.53.1) and a record that matches only one of the two checksum
sums (signed or unsigned `char`), because the tool does not know which sqlite plays the journal
back. Revision 12 adds these:

- schema code that names a function or a collation sqlite lacks (a CHECK or a VIRTUAL generated
  column naming a function, an index whose expression or WHERE names one, an index whose column
  names a collation) makes the whole-file b-tree check raise, so the whole copy is BLIND although
  its rows can be read: a forged root page could sit beside such code, and the check that would see
  it cannot run;
- a trigger on `<name>_content` makes that full-text table CANNOT READ even when the trigger is
  harmless (L2 does not judge what a trigger does);
- a Python whose `sqlite3` cannot turn triggers off and read that back (`setconfig` and
  `getconfig` exist from Python 3.12) runs no proof, so every full-text table that returns a NULL
  is CANNOT READ there;
- sqlite's DEFENSIVE mode is not used: it forbids the proof's write to a shadow table (measured on
  both builds: "table x_content may not be modified", also for an ordinary table that only carries
  a shadow name), so with it every full-text table that returns a NULL would be CANNOT READ.

Not new in revision 12, and now tested on every copy source: a read that raises after both
integrity checks pass makes the whole copy BLIND, although the row that holds an id may be
readable. Schema code that fails only at run time does this: a VIRTUAL generated column whose
expression is `abs()` of the smallest integer (`integer overflow`) or `json_extract()` of text
that is not JSON (`malformed JSON`) passes the whole-file and the per-table check and raises on
`SELECT` (measured on sqlite 3.46.1 and 3.53.1).

What the guards of the proof do not prove (revision 12): L3 compares the rows read before and after
the write as multisets (no rowid matches them, see above), so a change that moves values between
rows and keeps both multisets would pass L3 alone. Such a change needs code that runs during the
write, which L1 (triggers and foreign-key actions off, read back) and L2 (no trigger on the shadow
table) each stop on their own; L3 is the third, independent layer, not the only one.

Not ids (by the id grammar `<PREFIX>-<ASCII digits>`, the engine's): fullwidth or other Unicode
digits, and a lowercase prefix (`con-7`).

Decisions that err on the side of BLIND (they stop allocation until a human looks):

- a registration that `git worktree add` is still creating is a registration git may not list
  yet, so it can read as "cannot tell" for that moment (UNCONFIRMED: not measured);
- any worktree that cannot be told stops `next` and `reserve` for every vehicle of the repository
  until it is mounted, repaired, or pruned with `git worktree prune`.

Branches tested in revision 5 that revision 4 listed as untested: `git` reporting no top level
(fixture: per-worktree `core.bare = true`), the catch-all `BLIND: internal error` (in-process, a
`scan_repo` that raises), a half-written registration (only its `gitdir` file; and a path with a
`.git` link but no `HEAD`), and reservation refs with 401-digit numbers. The revision-4 text said
such a ref "cannot be created (refs are files)": that is FALSE under the reftable ref backend
(review round 4 N5); the test creates them in a reftable clone (`CON-<400 zeros>7` is 7, USED;
`CON-<400 nines>` is above 2^63-1, BLIND).

Branches still with no behavioural test (defensive; no input that reaches them through git is
known): `git worktree list` output that is unterminated, starts a record without `worktree`, or
lists nothing; a worktree `HEAD` that is not an object name; a `for-each-ref` record that does not
parse; a registration entry whose type cannot be examined; a short read from `git cat-file
--batch`.

Measured figures: the round-2 reviewer re-measured revision 2 on this repository on 2026-12-09:
298 refs, 2973 commits, 99 distinct tip trees, 46 worktrees, 50 database copies, about 15.6 s of
wall time (one host, one run, not a guarantee; the revision-1 figures of 669 refs and 25 copies
were from another state of the repository). Revision 3 was NOT re-measured on the real
repository: opening the other worktrees' WAL databases leaves side files in them (above), and the
round-3 work was not allowed to touch other worktrees; the re-measurement is owed.
The independent reviewer of revision 6 measured on 2026-12-15 (one host, load 5 to 7, against an
alternates-shared ref mirror with scratch copies of the worktree databases): `next
--no-tree-scan` 6 s; full `next` (tree scan) 14 min 37 s wall and 534 MiB maximum RSS over 441
refs, 180 tip trees, 23477 distinct blobs and 3061 commits. The revision-6 record's 80 MiB was one
`git archive` tree, not 180 tip trees. This cost matters for the owed wiring of `reserve` into
every `add` (Departure 2). The follow-up re-measurement of this revision is in
[`docs/findings/id_collisions_con_2021_2026.md`](../findings/id_collisions_con_2021_2026.md).

With the scan cache (2026-12-17, a shared clone of this repository, 963 refs, 24810 blobs, load
40 to 70): cold `next` 1299 s wall; warm `next` 24 to 26 s and 890 MB maximum RSS; warm `reserve`
42 s. The table is in
[`docs/findings/id_allocator_convergence_v2_round1.md`](../findings/id_allocator_convergence_v2_round1.md).
`test_id_allocator_real.sh` runs `next` on the real repository and therefore now writes the scan
cache into its git directory.

The review convergence records are
[`docs/findings/id_allocator_convergence_round3.md`](../findings/id_allocator_convergence_round3.md)
(revision 3),
[`docs/findings/id_allocator_convergence_round4.md`](../findings/id_allocator_convergence_round4.md)
(revision 4),
[`docs/findings/id_allocator_convergence_round5.md`](../findings/id_allocator_convergence_round5.md)
(revision 5),
[`docs/findings/id_allocator_convergence_round6.md`](../findings/id_allocator_convergence_round6.md)
(revision 6),
[`docs/findings/id_allocator_convergence_round8.md`](../findings/id_allocator_convergence_round8.md)
(revision 8, the answer to the review of revision 7),
[`docs/findings/id_allocator_convergence_round9.md`](../findings/id_allocator_convergence_round9.md)
(revision 9, the answer to the review of revision 8),
[`docs/findings/id_allocator_convergence_round10.md`](../findings/id_allocator_convergence_round10.md)
(revision 10, the structural replacement after review r5 of revision 9),
[`docs/findings/id_allocator_convergence_round11.md`](../findings/id_allocator_convergence_round11.md)
(revision 11, the answer to review r6 of revision 10) and
[`docs/findings/id_allocator_convergence_round12.md`](../findings/id_allocator_convergence_round12.md)
(revision 12, the structural round after review r7 of revision 11).

## Sources added by review s1 (fail closed)

Besides refs, tips and database copies the tool reads: the git INDEX of this worktree and of every member
(staged-only rows; stages 1 to 3 of a conflicted database), and the pseudo-refs `FETCH_HEAD`, `MERGE_HEAD`,
`ORIG_HEAD`, `CHERRY_PICK_HEAD`, `REVERT_HEAD`, `REBASE_HEAD`, `AUTO_MERGE`, `BISECT_HEAD` of this worktree, of every
registration and of the common directory. A damaged pseudo-ref, one that names an object the repository
does not have, one that is not a regular file, a rebase, `git am` or cherry-pick/revert sequence in progress
(`rebase-merge`, `rebase-apply`, `sequencer`) and (reftable) a per-worktree ref list that cannot be read are BLIND
(exit 2, nothing printed, no reservation): finish or abort the operation, or repair the registration, then retry.
On reftable repositories the per-worktree refs of EVERY registration are asked for as that git directory.

## Sources added by review s2 (the inventory by property, both ref formats)

Root refs are no longer a fixed list of names: in BOTH ref formats every root ref of this worktree and of every
registration is a tip (`ORIG_HEAD`, `MERGE_AUTOSTASH`, `AUTO_MERGE`, `CHERRY_PICK_HEAD`, any capital-letter name
git adds later), together with the non-first parents of each (an autostash keeps the uncommitted rows in its INDEX
commit). The files format is read from the git directory (a capital-name file whose every line starts with an object name is a ref and a tip, a
symbolic `ref: refs/...` is nothing of its own; any other file is classified by what it holds, see [Reflogs](#reflogs-review-s3)) and cross-checked with
`git for-each-ref --include-root-refs`; in a reftable repository those refs live in the ref store and have no file,
so the listing is the only reader and it needs **git 2.45 or newer**: with an older git a reftable repository is
BLIND (upgrade git). `FETCH_HEAD` and `MERGE_HEAD` are files in both formats and every line of them is read.
A `NOTES_MERGE_WORKTREE` directory (a notes merge in progress) is BLIND like a rebase.

The stash is read twice, with readers that work in both formats (`git log -g` against `refs/stash@{N}` by index,
and `refs/stash@{N}` for N = the entry count must not exist); the reflog file is compared only in the files format.

A database that the git index tracks but whose working copy is absent (an unmounted volume under a real mount
point, a directory moved away, a file deleted and not yet staged) is BLIND: restore it, or stage its deletion
(`git rm`); a staged deletion and a skip-worktree entry (sparse checkout) are not BLIND.

Reflogs ARE read since review s3 (decision of 2026-12-19, below). The earlier text, that they are deliberately not
read, is withdrawn.

## Reflogs (review s3)

Operator decision of 2026-12-19, taken under the standing order that an id burns rather than repeats: **every commit that
any reflog names holds its ids.** After `git reset --hard`, `git branch -D`, an amend or a rebase the old commit is named
only by a reflog; the allocator reads it as a tip (its database copy, its tree text, its commit message), so `next` and
`reserve` do not issue its ids again and `check` answers USED.

- Which reflogs: of EVERY git directory (this worktree's, each registration's, the common one): the reflog of `HEAD`,
  of every branch, of the stash, of per-worktree refs. Both entries `old` and `new` count.
- How: two readers, union. `git --git-dir=<dir> rev-list --no-walk=unsorted --reflog --stdin` (empty input: without it
  git prints usage when no entry exists), which works in both ref formats; and in the files format also the reflog
  FILES under `logs/` (git ignores a reflog whose file name is not a valid ref name, for example `logs/refs/heads/a..b`;
  an id such a file holds is still held). A line of a reflog file that does not start with two object names, a link, or a
  file that is not regular is BLIND.
- What cannot be seen: git's default is to expire reflog entries after 90 days (entries whose commit a ref still
  reaches) or 30 days (entries no ref reaches), and only when `git gc` or `git reflog expire` runs; `gc.reflogExpire*`
  may say `never`. The earlier note that the chance is "bounded by git's own expiry of 90 days" was wrong: the unreachable
  figure is 30 days. A commit whose reflog entry expired and whose object was then collected no longer exists, and **a
  commit that was lost and collected cannot be seen by this or any tool**; an id that lived only there can be issued again.
  A reflog entry whose object is gone is not an error: it is ignored and counted (`--json`: `sources.reflog_pruned`). The
  count covers the entries of the union: in the files format both readers feed it; in the reftable format only git's
  reader exists and git itself skips an entry whose object is gone, so the count is 0 there (review s4 S4-4).
- Cost: every id that was ever on an abandoned branch stays USED while its reflog entry lives. That is the price of the
  decision and is the intended direction (gaps in the numbering, never a duplicate).

### Root-ref files are classified by what they hold (S3-2, S3-3)

A capital-letter file directly in a git directory is read by PROPERTY, not by a list of names: a file whose every line
starts with an object name is a ref (a missing object is BLIND with the advice to remove the file, or, for a ref git
lists, `git update-ref -d <NAME>`); a symbolic `ref:` is nothing of its own; any other file is text: every full-length
object name in it that the repository has is a tip, and a file with no object name names nothing (git's own
`EDIT_DESCRIPTION`, `BISECT_FIRST_PARENT`, `BISECT_RUN`, third-party `GIT_COLA_MSG`: not a refusal). Only the names git
itself uses as refs (`FETCH_HEAD` may be empty; `MERGE_HEAD`, `ORIG_HEAD`, `CHERRY_PICK_HEAD`, `REVERT_HEAD`,
`REBASE_HEAD`, `AUTO_MERGE`, `BISECT_HEAD`, `MERGE_AUTOSTASH`, `BISECT_EXPECTED_REV`, `NOTES_MERGE_PARTIAL`,
`NOTES_MERGE_REF`) stay BLIND when damaged or empty. A pruned `ORIG_HEAD` object is BLIND with advice in both formats
(files: remove the file; reftable: `git update-ref -d ORIG_HEAD`).

### Dangling reservation symref (S3-4) and lock advice (S3-12)

`next`, `check` and `reserve` all refuse (BLIND, advice `git symbolic-ref -d <name>`) when the reservation ref of the
candidate id, in either spelling, is a symbolic ref that names no object, in both formats; none makes a reservation then.
The `reserve` lock advice names `<ref>.lock` (files) or `reftable/tables.list.lock` (reftable), whichever exists.

### Test and mutant counts (S3-5, S3-6)

Measured on this vehicle by loading the suite (`unittest.defaultTestLoader.loadTestsFromModule`): 1162 tests; the
mutant registry (`id_allocator_mutants.MUTANTS`) holds 532 registered mutants, of which 75 are `V2S3-*` (this round)
after 12 older ones were retired to their `V2S3-*` ports (`_RETIRED_S3` in the registry names each successor). The
reviewer of round 3 counted 1108 tests and 469 mutants at `dd5f1078`.

## Review s4 (class rules, SHA-256, the tool's own reservation)

Review s4 (NO-GO on `a537c778`) showed that the s3 fixes listed sources by instance. The class rules that replaced them:

- **Every object name anywhere counts (S4-3, S4-9).** `_object_tokens` takes EVERY run of exactly 40 or 64 hex digits (any
  case, any word, any line) of a file, and inside a longer run its first and last 40 and 64 digits. The repository decides
  whether a token is an object (`_have_objects`); an all-zero name is no object. A candidate that is no object holds
  nothing and refuses nothing. Only the names git itself reads as refs (`STRICT_ROOT_REFS`) have ref semantics (BLIND
  when damaged, when empty, or when the object is gone); every other capital-letter file is text, so a file shaped like
  a ref but written by another program (a second column, rerere's `MERGE_RR`) can burn an id, never lose one and never
  produce the advice "remove the file".
- **Every other file of a git directory is read (class A).** `_git_dir_names` walks the git directory and reads every file
  not on a named skip list: skipped are `objects`, `modules`, `worktrees`, `reftable`, `lfs`, `refs`, `packed-refs`,
  `logs`, `index`, `HEAD`, the tool's cache directory, the binary object-store suffixes (`.pack .idx .rev .bitmap
  .mtimes`) and the capital-letter files of the top level (read as root files). A symbolic link contributes its own text
  and is not followed; a socket (fsmonitor) holds nothing; a FIFO, a device, a file that cannot be read or a directory
  that cannot be listed is BLIND. Files are read in 1 MiB pieces with a carried tail, so a name split across two pieces is
  found.
- **Reflog files (class B).** Every file under `logs/` of EVERY git directory (the common one, each registration) is read,
  whatever its name; besides the two leading names, every object name anywhere on the line (the message) is held. Files
  and descriptors are checked on the opened descriptor (`O_NONBLOCK`, `O_NOFOLLOW`, `fstat`), so a FIFO cannot block the
  open (S4-8). The parent walk (`_non_first_parents`) runs after the reflog union (S4-1: a merge reached only through a
  reflog holds the ids of its second parent).
- **The tool's own reservation is not a use (S4-2).** With `core.logAllRefUpdates=always` in the files format, git writes
  a reflog line for the reservation ref that names the note blob `reserve` just wrote. That one object, in that one
  reflog file, is excluded; the same object in any other file, or any other object in that file, still counts.
- **SHA-256 repositories are supported (S4-10).** Names of 64 digits are recognised everywhere a name of 40 digits is, in
  both ref formats; the tests build `--object-format=sha256` repositories for the same cells as SHA-1 ones. Mixed-length
  names in one file are both read.
- **Mutation runs (S4-7).** A kill by a hung run (`TimeoutExpired`) is printed as `KILLED(TIMEOUT)` and counted separately.

<!-- BEGIN GENERATED: id_allocator_places -->

### Coverage table (generated)

Generated from `scripts/workable-items/id_allocator_places.py` and `id_allocator_exclusions.tsv`; do not edit by hand (`python3 scripts/workable-items/id_allocator_places.py --write-guide docs/guides/id_allocator_guide.md`). The scan does NOT use this table yet (a later slice switches it over).

20 places x 12 kinds = 240 cells: 37 S (file reader), 11 G (read through git), 180 O (out of scope, with a closed reason), 12 B (blind). Every O cell that needs proof has census proof (`tests/test_id_allocator_census.py`, measured with git 2.53.0, sha1 and sha256, files and reftable), checked at load.

| Place | Description | Format | Scope | K1 | K2 | K3 | K4 | K5 | K6 | K7 | K8 | K9 | K10 | K11 | K12 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| P1f | HEAD (files) | files | both | S:R_STRICT_REF | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:names-no-object | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | S:R_TEXT | S:R_ORDER |
| P1r | HEAD (reftable stub) | reftable | both | O:names-no-object | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:names-no-object | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | S:R_TEXT | G:R_GIT_REFS |
| P2s | root refs, strict (the twelve exact names) | both | both | S:R_STRICT_REF | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:names-no-object | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | S:R_TEXT | S:R_ORDER |
| P2t | root refs, text (every other [A-Z][A-Z0-9_]* file) | both | both | S:R_TEXT | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | S:R_TEXT | O:git-never-writes-this-kind-here | S:R_TEXT | O:names-no-object | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | S:R_TEXT | S:R_ORDER |
| P3f | refs/** (files) | files | both | S:R_STRICT_REF | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:names-no-object | O:git-never-writes-this-kind-here | S:R_GIT_LISTING | S:R_TEXT | S:R_ORDER |
| P3r | refs/** (reftable stubs) | reftable | both | O:names-no-object | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:names-no-object | O:git-never-writes-this-kind-here | O:names-no-object | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here |
| P4 | packed-refs, packed-refs.new | both | gitdir | O:git-never-writes-this-kind-here | S:R_PACKED | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | S:R_PACKED | S:R_ORDER |
| P5 | logs/** (files only) | files | both | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | S:R_REFLOG | S:R_REFLOG | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | S:R_REFLOG | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | S:R_GIT_LISTING | S:R_TEXT | S:R_ORDER |
| P6 | reftable/* (tables, tables.list) | reftable | both | G:R_GIT_REFS | G:R_GIT_REFS | G:R_GIT_REFLOG | G:R_GIT_REFLOG | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | G:R_GIT_REFLOG | O:git-never-writes-this-kind-here | G:R_GIT_REFS | G:R_GIT_REFS | S:R_TEXT | G:R_GIT_REFS |
| P7a | worktrees/<id>/gitdir, commondir (paths) | both | gitdir | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object |
| P7b | worktrees/<id>/locked, config.worktree (user text) | both | gitdir | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | S:R_TEXT | O:git-never-writes-this-kind-here | S:R_TEXT | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:names-no-object | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here |
| P8 | modules/<name>/** where git sees a git directory | both | gitdir | O:other-repository | O:other-repository | O:other-repository | O:other-repository | O:other-repository | O:other-repository | O:other-repository | O:other-repository | O:other-repository | O:other-repository | O:other-repository | O:other-repository |
| P9 | in-progress state (rebase, am, sequencer, notes merge) | both | both | B:in-progress | B:in-progress | B:in-progress | B:in-progress | B:in-progress | B:in-progress | B:in-progress | B:in-progress | B:in-progress | B:in-progress | B:in-progress | B:in-progress |
| P10 | text state (MERGE_MSG, rr-cache, shallow, info, lost-found, subtree-cache) | both | both | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | S:R_TEXT | O:git-never-writes-this-kind-here | S:R_TEXT | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | S:R_GIT_LISTING | S:R_TEXT | S:R_ORDER |
| P11 | pending-value file (any unclassified name + .lock) | both | both | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | S:R_TEXT | O:git-never-writes-this-kind-here |
| P12 | objects/** | both | gitdir | O:object-store-reached-through-git | O:object-store-reached-through-git | O:object-store-reached-through-git | O:object-store-reached-through-git | O:object-store-reached-through-git | O:object-store-reached-through-git | O:object-store-reached-through-git | O:object-store-reached-through-git | O:object-store-reached-through-git | O:object-store-reached-through-git | O:object-store-reached-through-git | O:object-store-reached-through-git |
| P13 | index, index.stash.<pid>, sharedindex.* | both | both | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | G:R_INDEX | O:git-never-writes-this-kind-here | G:R_INDEX | O:git-never-writes-this-kind-here |
| P14a | hooks/*.sample | both | gitdir | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object | O:names-no-object |
| P14b | config, description (user text) | both | gitdir | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | S:R_TEXT | O:git-never-writes-this-kind-here | S:R_TEXT | O:git-never-writes-this-kind-here | O:git-never-writes-this-kind-here | O:names-no-object | S:R_TEXT | O:git-never-writes-this-kind-here |
| P14c | the tool's own cache directory | both | gitdir | O:own-tool-state | O:own-tool-state | O:own-tool-state | O:own-tool-state | O:own-tool-state | O:own-tool-state | O:own-tool-state | O:own-tool-state | O:own-tool-state | O:own-tool-state | O:own-tool-state | O:own-tool-state |

Closed O reasons: `git-never-writes-this-kind-here`, `names-no-object`, `object-store-reached-through-git`, `other-repository`, `blob-or-tree-names-only`, `own-tool-state`.

Operator-recorded exclusion list:

- `lfs/`: needs-operator-decision: Written by git-lfs, not by git; the design note does not decide whether it is excluded

Paths read only by the generic reader are those no place matches. Not read at all: the O places and the decided exclusions (none decided).

<!-- END GENERATED: id_allocator_places -->
