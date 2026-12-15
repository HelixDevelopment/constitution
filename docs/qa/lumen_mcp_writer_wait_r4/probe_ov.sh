#!/usr/bin/env bash
# overlay probe: does flock via O_RDWR (copy-up) vs O_RDONLY on a lower file keep the inode in /proc/locks?
set -uo pipefail
B="${1:?}"; S="$(mktemp -d "$B/ov.XXXXXX")"; : "${S:?}"; trap 'rm -rf -- "${S:?}"' EXIT
mkdir -p "$S/low"; : > "$S/low/a.lock"; : > "$S/low/b.lock"
cat > "$S/in.sh" <<'IN'
L="$1"
for f in a b; do
  mode=$([ $f = a ] && echo RDWR || echo RDONLY)
  python3 -I -c 'import fcntl,os,sys,time
fl=os.O_RDWR if sys.argv[2]=="RDWR" else os.O_RDONLY
fd=os.open(sys.argv[1],fl); fcntl.flock(fd,fcntl.LOCK_EX); s=os.fstat(fd); s2=os.stat(sys.argv[1])
print(sys.argv[2],"fstat %02x:%02x:%d"%(os.major(s.st_dev),os.minor(s.st_dev),s.st_ino),"stat %02x:%02x:%d"%(os.major(s2.st_dev),os.minor(s2.st_dev),s2.st_ino), flush=True)
time.sleep(2)' "$L/$f.lock" "$mode" &
  p=$!; sleep 0.5; echo "  locks: $(grep -E " $p " /proc/locks)"; wait $p
done
echo "fstype: $(stat -fc %T "$L")"
IN
echo "outside stat a: $(stat -c '%D %i' "$S/low/a.lock")"
bwrap --dev-bind / / --overlay-src "$S/low" --tmp-overlay "$S/low" -- bash "$S/in.sh" "$S/low"; echo "bwrap rc=$?"
