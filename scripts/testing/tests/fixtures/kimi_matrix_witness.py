"""Test-only instrument: an inotify IN_OPEN witness on one file (R2-01 symlink needle).

A host-side read that follows a symlink the sandbox planted would OPEN the link's target. The witness counts
opens of the target; the tests require 0 for the harness's reads and use a direct open as the positive control
(it must count exactly 1), so a blind witness can never pass as "no open happened"."""
import ctypes
import os
import struct

_libc = ctypes.CDLL(None, use_errno=True)
IN_OPEN = 0x00000020
IN_NONBLOCK = 0o4000
IN_CLOEXEC = 0o2000000


class OpenWitness:
    def __init__(self, path):
        self.fd = _libc.inotify_init1(IN_NONBLOCK | IN_CLOEXEC)
        if self.fd < 0:
            raise OSError(ctypes.get_errno(), "inotify_init1")
        if _libc.inotify_add_watch(self.fd, os.fsencode(str(path)), IN_OPEN) < 0:
            e = ctypes.get_errno()
            os.close(self.fd)
            raise OSError(e, "inotify_add_watch")

    def count(self):
        """IN_OPEN events since the last call."""
        n = 0
        while True:
            try:
                b = os.read(self.fd, 4096)
            except BlockingIOError:
                return n
            off = 0
            while off + 16 <= len(b):
                _, mask, _, ln = struct.unpack_from("iIII", b, off)
                off += 16 + ln
                if mask & IN_OPEN:
                    n += 1

    def close(self):
        os.close(self.fd)
