#!/usr/bin/env python3
"""Read-only probe: run every runner patch's plan(view) on a fresh FileView over a
CodeGraph platform package directory, and print one line per patch.

  APPLIES     the patch's anchors (the defective upstream code) are present exactly once:
              the hazard the patch removes is still in this version
  NOT-NEEDED  the patch's own logic proves the hazard absent in this version
  REFUSE      the upstream shape changed; the patch cannot tell (UNCONFIRMED either way)

Nothing is written. Usage: probe_patches.py <repo_root> <package_dir>
"""
import json
import os
import sys


def main():
    repo, src = sys.argv[1], sys.argv[2]
    sys.path.insert(0, os.path.join(repo, "scripts", "codegraph"))
    import runner_patches
    from runner_patches.common import FileView, NotNeeded, Refuse
    ver = json.load(open(os.path.join(src, "package.json")))["version"]
    print("package_version=%s src_files=%s" % (ver, sum(len(f) for _, _, f in os.walk(src))))
    for pid in runner_patches.REGISTRY:
        mod = runner_patches.load([pid])[0]
        view = FileView(src)
        try:
            plan = mod.plan(view)
            anchors = ";".join("%s:%s" % (a["file"], a["anchor"]) for a in plan.anchors)
            print("%-9s APPLIES     anchors=%d %s" % (pid, len(plan.anchors), anchors[:200]))
        except NotNeeded as exc:
            print("%-9s NOT-NEEDED  %s" % (pid, str(exc)[:240]))
        except Refuse as exc:
            print("%-9s REFUSE      %s" % (pid, str(exc)[:240]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
