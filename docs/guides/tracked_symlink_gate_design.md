# CM-TRACKED-SYMLINK-NOT-ABSOLUTE: design (round 5, structural)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-18 |
| Last modified | 2026-12-19T14:00:00Z |
| Status | active |
| Gate | `scripts/gates/cm_tracked_symlink_not_absolute.sh` |
| Meta-test | `scripts/gates/cm_tracked_symlink_not_absolute_mutation_test.sh` |
| Roadmap item | CON-PENDING-SYMLINK-GATE-META |

## The property

A symbolic link that a constitution script writes into a platform destination
(`~/.claude/skills`, `.pi/skills`, and the other destinations of
`scripts/agent_extensions/platforms.tsv`), or that is tracked in git, must
store a RELATIVE target. An absolute target bakes the host's path into the link
and breaks the moment the tree moves (SC-01 link-authority ping-pong, SC-10
host-baked tracked links).

## Why lexical scanning cannot prove it

Rounds 1 to 3 tried to recognise, in open-ended shell text, every way a link
can be made. Each round found more ways: a quote opened on one line and closed
on another, quotes inside `$( )`, ANSI-C escapes, a backslash-newline inside a
word, a helper in another file, `cp -a`, `rsync -a`, `tar -x`, a link made in a
scratch directory and moved into place. Shell is Turing-complete; the command
word, the destination and the link target can all be computed at run time. A
lexical rule can only ever be a heuristic, so it must not be the thing that
claims the property holds.

## Chosen design: check the RESULT, keep the text scan as a fail-closed pre-filter

1. **Primary check: the result scan (`TSA-A9-RESULT-SCAN`, `--result-scan DIR`).**
   Walk the directories that executed writers produced (`find -type l`,
   `readlink`) and FAIL on any stored target that starts with `/`. It does not
   care how the link was spelled. It is certified by a control needle in the
   same function: an absolute link it created itself must be reported and a
   relative one must not, otherwise the check is BLIND (never a quiet zero,
   section 11.4.201(7)(b)). The gate runs the installers (A to B to A to B) and
   the post-update hook's skill step (`install_skills`, which triggers every
   `skills/*/register.sh`) in a throwaway HOME and scans every tree they wrote.
2. **Bash's own parser is the tokenizer.** The text scan no longer parses shell
   by hand. Each file is wrapped in a function body and parsed by a restricted
   bash (empty PATH). The file must first pass a STANDALONE `bash -n`; this is
   the single defense against a top-level `}` that would close the wrapper early
   (the earlier census and first-line checks were removed because a function
   definition or `declare` override could still defeat them);
   `declare -f` prints the canonical program: comments removed, continuations
   joined, `$'\x6c'` decoded, one command per line. A file bash cannot parse is
   scanned raw with no comment handling (a superset: fail closed).
3. **The lexical layer is only a pre-filter.** In a file that names a declared
   destination, any line that spells a link construct (`ln`, `eval`, a
   shell/interpreter `-c` with an expansion, `source <( )`, symlink APIs,
   `cp -s`, link-preserving `cp -a`/`-r`/`-R`/`--recursive`/`--archive`/
   `--no-dereference`/`--preserve`, `rsync`, the extractor class `tar gtar
   bsdtar cpio bsdcpio unzip 7z 7za 7zr pax ditto unar rpm2cpio patch
   systemd-tmpfiles`, `git checkout-index|apply|am|read-tree`, a shell given a
   program on stdin or via `<<<`/`<( )`/`"$SHELL" -c`) FAILs unless a reviewed
   allow-list row covers it. A file that names a destination and sources a
   helper (up to four hops) holding an unreviewed construct FAILs (split
   writers). The one approved library is identified by CONTENT (single file in
   the whole tree, sha256 pinned), not by file name. The library's function
   names are DERIVED from the library file; redefining any of them anywhere in
   the tree (for example `hc_relpath` after sourcing the library) is flagged.
4. **Allow-list rows are bound to the whole file.** A `stmt` row (statement
   hash + count) needs a `pin` row (whole-file sha256): changing even the
   unflagged line that sets the destination makes the rows stale. `file` rows
   (whole-file exemption) are accepted only for the gate and its meta-test.

Rejected: PATH shims (`ln`, `cp`) record only what goes through them, are
bypassed by `/bin/ln`, python or `mv`, and the result scan makes them
unnecessary.

## Threat boundary (fixed)

GUARANTEED: any writer whose text bash can parse standalone and that names a
declared destination, in the shapes above; every link actually left by the
executed installers and hook (result scan). NOT GUARANTEED (residuals below):
the writer is not executed by the gate and its text is built outside every
recognised shape.

## What the meta-test proves

Every reviewer mutant of rounds 1 to 3 is a permanent case that failed against
the round-3 gate. Writers are also EXECUTED in a sandbox (R01 to R05, R08/R08b,
R09b, R13, `cp -a`, `cp -R`, `cp -s`, `rsync -a`, `tar -x`, python
`os.symlink` and `copytree(symlinks=True)`, `mv` from scratch, a command word
built from a variable, `/bin/ln`, perl) and the result scan must report the
absolute link. The scan itself is mutation-tested (blinded scan, needle check
removed, non-recursive find).

## Residuals (documented, not claimed)

- Round-4 review shapes that stay open and are stated, not claimed closed:
  N04 reverse split (helper writes, caller names the destination, helper in a
  file the caller does not source by a recognised path), N05 helper outside the
  scan scope, N06 helper sourced from a loop, N07 helper with a `.inc` or
  non-`.sh` name, N08c a helper chain of five hops (limit is four), N20b/N23
  shapes that compute the command word entirely at run time, N24 a `mv` of a
  prepared link. All are caught only if the writer is executed by the gate.
- NC1: `cp -r` of an ordinary directory (for example a docs copy) in a file
  that names a destination is a fail-closed FALSE REFUSAL; it needs a reviewed
  allow-list row (four such rows were added in round 5). Accepted on purpose
  (section 11.4.201(1) trade-off, link-preserving copy cannot be told apart
  from a plain copy lexically).
- Classes enumerated with a control-needled instrument in round 5: the copy
  class (`cp` option spellings), the extractor class, and the dynamic-shell
  class. Writers outside those lists are listed here as residual.

- Only writers the gate EXECUTES are covered by the result scan: the two
  installers and the post-update hook skill step. Another script that writes a
  link at run time is covered only by the text pre-filter. Owed: extend the
  result scan to every installer entry point as each gains a sandbox-safe mode.
- The text pre-filter scans only `*.sh` files under `scripts/` and `mcp/`.
  Non-`.sh` writers (extensionless hooks, `.bash`, python) and a command word
  assembled from a variable (`${L}n`) are not seen lexically; they are caught
  only if executed. Owed item: widen the scan list by shebang.
- A destination assembled from two variables (no declared token) is not
  recognised as a destination; a file that never names one is not scanned.
- Section 11.4.201(1) false refusals are accepted on purpose: text inside a
  heredoc body or a message that spells `ln -s` is flagged, and a legitimate
  fixture needs a reviewed row. The allow-list churn for `zero_findings_sweep.sh`
  (whole-file pin) is the price of closing the stale-row hole.
- `cp -l` (hard links) are not link-preserving symbolic links and are not
  flagged.
- A5 (delegation) is a mention test, not a behavioural one; A6 to A9 cover the
  behaviour.
