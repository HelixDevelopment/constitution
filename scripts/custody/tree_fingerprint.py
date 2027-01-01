#!/usr/bin/env python3
# scripts/custody/tree_fingerprint.py
#
# Purpose : the ONE deterministic content fingerprint of a DIRECTORY, used by the
#           custody recorder and by the live custody target so an item whose
#           fixed subject is a directory (CON-252: docs/optimization/.mermaid_assets,
#           the added image directory) can carry a §11.4.115(F) artifact
#           fingerprint just as a single-file subject does.
# Usage   : tree_fingerprint.py <directory>
#           or, as a library: tree_fingerprint(path) / fingerprint_entries(entries)
# Inputs  : a directory holding regular files (any depth, hidden files included).
# Outputs : one line on stdout, the lower-case hex sha256 of
#               "tree-v1\n<N>\n" + for every regular file, sorted by the UTF-8
#               bytes of its '/'-separated relative path:
#               "<relpath>\0<sha256-of-its-bytes>\n"
#           Only PATHS and CONTENTS count: never mtimes, modes, ownership,
#           inode numbers, traversal order or empty sub-directories, so the
#           same bytes fingerprint identically wherever and whenever they sit.
# Exit    : 0 fingerprint printed | 2 refused (not a directory, no regular file
#           at all, a symlink or special file inside, an unreadable file or
#           sub-directory, a file name that is not valid UTF-8). An
#           empty directory is REFUSED, never a valid (empty) fingerprint, and a
#           symlink is REFUSED, never silently skipped or followed (§11.4.201).
# Side-effects: none (read-only).
# Deps    : python3 (stdlib hashlib, os, sys).
# Cross-refs: scripts/custody/record_custody_pairs.sh (fingerprint()),
#           scripts/custody/probes/live_artifact_target.py (the live target's
#           report), docs/scripts/tree_fingerprint.md (§11.4.18 guide),
#           §11.4.115(F), §11.4.50, §11.4.226(2), §11.4.273.
# Classification: universal (§11.4.17) — no repository path is built in.
import hashlib
import os
import sys

_SCHEME = b"tree-v1\n"


class TreeRefused(ValueError):
    """The directory cannot honestly be fingerprinted (see Exit)."""


def _sha256_file(path):
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def fingerprint_entries(entries):
    """Fingerprint an iterable of (relative_path, content_sha256_hex) pairs."""
    try:
        rows = sorted(
            ((rel.encode("utf-8"), sha) for rel, sha in entries), key=lambda r: r[0]
        )
    except UnicodeEncodeError as exc:
        raise TreeRefused("a file name is not valid UTF-8: %s" % exc)
    if not rows:
        raise TreeRefused("no regular file: an empty tree has no fingerprint")
    digest = hashlib.sha256()
    digest.update(_SCHEME)
    digest.update(b"%d\n" % len(rows))
    for rel, sha in rows:
        digest.update(rel + b"\0" + sha.encode("ascii") + b"\n")
    return digest.hexdigest()


def tree_fingerprint(root):
    if not os.path.isdir(root) or os.path.islink(root):
        raise TreeRefused("not a real directory: %s" % root)
    entries = []

    def _walk_failed(exc):
        # os.walk swallows a listing error by default, which would yield a
        # silently PARTIAL fingerprint of an unreadable sub-directory.
        raise TreeRefused("unreadable directory %s: %s" % (exc.filename, exc))

    for dirpath, dirnames, filenames in os.walk(root, followlinks=False, onerror=_walk_failed):
        for name in list(dirnames) + list(filenames):
            if os.path.islink(os.path.join(dirpath, name)):
                raise TreeRefused("symlink inside the tree: %s" % os.path.join(dirpath, name))
        for name in filenames:
            full = os.path.join(dirpath, name)
            if not os.path.isfile(full):
                raise TreeRefused("not a regular file: %s" % full)
            rel = os.path.relpath(full, root).replace(os.sep, "/")
            try:
                entries.append((rel, _sha256_file(full)))
            except OSError as exc:
                raise TreeRefused("unreadable file %s: %s" % (full, exc))
    return fingerprint_entries(entries)


def main(argv):
    if len(argv) != 2 or argv[1] in ("-h", "--help"):
        sys.stderr.write("usage: tree_fingerprint.py <directory>\n")
        return 2
    try:
        print(tree_fingerprint(argv[1]))
    except TreeRefused as exc:
        sys.stderr.write("tree_fingerprint: refused: %s\n" % exc)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
