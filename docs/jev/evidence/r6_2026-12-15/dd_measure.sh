#!/usr/bin/env bash
# dd_measure.sh — bytes kept by `dd if=FIFO of=OUT bs=65536 iflag=count_bytes count=2097152` (the round-5 reader) when the
# writer sends 1.5 MiB as 1536 writes of 1024 bytes each (python3, unbuffered), per dd flavour. Read-only apart from its own mktemp dir.
set -u
d="$(mktemp -d)"; trap 'rm -rf -- "${d:?}"' EXIT
for ddbin in dd /usr/bin/gnudd; do
  command -v "$ddbin" >/dev/null || { echo "$ddbin: absent"; continue; }
  rm -f -- "$d/p" "$d/o"; mkfifo "$d/p"
  "$ddbin" if="$d/p" of="$d/o" bs=65536 iflag=count_bytes count=2097152 status=none & dp=$!
  python3 -I -c 'import os,sys,time
fd=os.open(sys.argv[1],os.O_WRONLY); n=0
try:
  for i in range(1536):
    n+=os.write(fd,b"a"*1024); time.sleep(0.0005)
except BrokenPipeError: print("writer: EPIPE after",n,"bytes")
else: print("writer: wrote",n,"bytes")' "$d/p"
  wait "$dp"; rc=$?
  echo "$("$ddbin" --version | head -1): dd rc $rc, bytes kept $(stat -c %s "$d/o") of 1572864 sent (cap 2097152)"
done
