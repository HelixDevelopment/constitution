#!/usr/bin/python3 -I
"""Producer of credential_open_instrument.json (R2-12, §11.4.273(e)): runs the matrix CLI in-process under a
Python audit hook that records every open() of a path containing '/credentials/' under the given roots.

Control needle first: one direct open of a planted needle file under the FIRST root must be recorded, otherwise
the instrument is blind and the result is refused (exit 2). The needle lives in the instrument's own mktemp
directory (never in a kimi home) and is removed afterwards.

Usage: kimi_credential_open_instrument.py --out OUT.json --root DIR [--root DIR ...] -- <cli arguments>
Writes OUT.json and OUT.json.sha256. Paths are reported relative to their root (<ROOTn>/...), never absolute.
Exit: the CLI's own exit code, or 2 when the control needle was not seen."""
import hashlib
import json
import os
import pathlib
import sys
import tempfile

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2]))
from kimi_matrix import cli  # noqa: E402

SEEN = []
ROOTS = []


def _hook(event, args):
    if event != "open" or not args or not isinstance(args[0], (str, bytes, os.PathLike)):
        return
    p = os.fsdecode(args[0])
    rp = os.path.realpath(p if os.path.isabs(p) else os.path.join(os.getcwd(), p))
    for i, r in enumerate(ROOTS):
        if rp.startswith(r + os.sep) and "/credentials/" in rp:
            SEEN.append(f"<ROOT{i}>/" + os.path.relpath(rp, r))


def main(argv):
    if "--" not in argv or "--out" not in argv:
        print(__doc__, file=sys.stderr)
        return 64
    head, cli_args = argv[:argv.index("--")], argv[argv.index("--") + 1:]
    out = pathlib.Path(head[head.index("--out") + 1])
    roots = [os.path.realpath(head[i + 1]) for i, a in enumerate(head) if a == "--root"]
    if not roots or out.exists():
        print("need at least one --root and a new --out path", file=sys.stderr)
        return 64
    needle_dir = tempfile.mkdtemp(prefix="kmcredneedle_")
    ROOTS.extend([os.path.realpath(needle_dir)] + roots)
    sys.addaudithook(_hook)
    nd = pathlib.Path(needle_dir, "credentials")
    nd.mkdir()
    (nd / "needle.json").write_text("{}")  # this write is itself an open the hook records
    SEEN.clear()
    open(nd / "needle.json").close()  # positive control: must be recorded as <ROOT0>/credentials/needle.json
    control = SEEN.count("<ROOT0>/credentials/needle.json") == 1
    SEEN.clear()
    (nd / "needle.json").unlink()
    nd.rmdir()
    os.rmdir(needle_dir)
    if not control:
        print("BLIND: the instrument did not see its control needle", file=sys.stderr)
        return 2
    rc = cli.main(cli_args)
    rec = {"producer": "scripts/testing/tests/fixtures/kimi_credential_open_instrument.py", "cli_rc": rc,
           "control_needle_seen": control, "roots_count": len(roots),
           "credential_opens_under_roots": len(SEEN), "paths": sorted(set(SEEN))}
    out.write_text(json.dumps(rec, indent=2, sort_keys=True) + "\n")
    out.with_name(out.name + ".sha256").write_text(hashlib.sha256(out.read_bytes()).hexdigest() + "\n")
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
