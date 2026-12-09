#!/usr/bin/env bash
# Freshness-leg test for CM-LUMEN-SCOPED-FRESH (the existing mutation test runs only --no-freshness).
# Fixture: a real git repo + a fake lumen data dir holding a real sqlite index.db with a `projects` row.
# Case A: the ONLY file newer than the index is gitignored runtime state (.remember/tmp/x) -> freshness must PASS.
# Case B: a tracked source file newer than the index -> freshness must FAIL (the gate is still load-bearing).
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; gate="$here/cm_lumen_scoped_fresh.sh"
D="$(mktemp -d)"; trap 'rm -rf "${D:?}"' EXIT
R="$D/repo"; X="$D/xdg"; mkdir -p "$R/.remember/tmp" "$X/lumen/h1"
git -C "$R" init -q; printf '*\n' > "$R/.remember/.gitignore"; echo a > "$R/a.sh"; git -C "$R" add a.sh; git -C "$R" -c user.email=t@t -c user.name=t commit -qm i
python3 -I - "$X/lumen/h1/index.db" "$R" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1]); c.execute("create table projects(path text)"); c.execute("insert into projects values (?)", (sys.argv[2],)); c.commit()
PY
repo_root="$(cd "$here/../.." && pwd)"; SC="$repo_root/config/lumen/scope.json"; GEN="$repo_root/scripts/lumen/gen_lumenignore.py"
python3 "$GEN" --repo "$R" --scope "$SC" --out "$R/.lumenignore" >/dev/null 2>&1 || { echo "fixture: generator failed"; exit 2; }
touch -d '2 hours ago' "$R/a.sh" "$R/.lumenignore" "$R/.gitignore" "$R/.remember/.gitignore"; touch -d '1 hour ago' "$X/lumen/h1/index.db"
sleep 1; echo x > "$R/.remember/tmp/x"
fr() { XDG_DATA_HOME="$X" bash "$gate" --root "$R" --scope "$SC" --ignore "$R/.lumenignore" --generator "$GEN" 2>&1 | grep 'LUMEN_SCOPE fresh'; }
fail=0
a="$(fr)"; case "$a" in *" PASS "*) echo "A ok: $a" ;; *) echo "A FAIL (gitignored runtime file made the index look stale): $a"; fail=1 ;; esac
echo b >> "$R/a.sh"
b="$(fr)"; case "$b" in *" FAIL "*) echo "B ok: $b" ;; *) echo "B FAIL (tracked newer source not detected): $b"; fail=1 ;; esac
exit $fail
