#!/usr/bin/env python3
"""Census of the finding class "the harness evaluates part of a pi decision (a proxy) instead of pi's decision".

Usage: pi_decision_census.py [<harness file> | <dir containing pi_live_matrix.py>]   (default: this directory)
A harness FILE is scanned together with the helpers/ dir next to it (so a mutated copy of the harness is censused, not
the tracked one); a directory means <dir>/pi_live_matrix.py and <dir>/helpers/*.mjs.
Prints one line per member (marker, file:line, text) and a JSON summary on the last line.
Exit: 0 no undocumented member | 1 members found | 2 the instrument is blind (a control needle failed).

A member is a line that decides a verdict input from something other than pi's own startup decision:
  configured-default  getDefaultProvider()/getDefaultModel() read as "the model pi uses" (pi starts with the scoped
                      model or findInitialModel's choice, which can differ)
  resolved-not-loaded DefaultPackageManager.resolve() enablement used as "active" without the loader
  flag-string-search  a pi source file searched for a string to decide a pi flag
  no-extensions       a pi loader run with noExtensions: true (extension-contributed resources missed)
  in-memory-auth      AuthStorage.inMemory(): pi's real credential presence is not consulted
  stderr-load-text    an extension load decided from stderr text, not pi's load result
  second-trust-source a project-trust decision computed outside pi's startup evaluation (helpers/pi_startup.mjs), or one
                      computed without the extension set (extensionsResult: undefined skips extension project_trust
                      handlers); every verdict must read the ONE trust pi's startup resolved
A line carrying the word MIRROR (a documented mirror of a non-exported pi branch) is reported as documented, not counted.
Control needles (§11.4.273): every marker is run against a built-in positive sample that MUST match, look-alike carriers
(pathlib .resolve(), prose) that MUST NOT match, and a fabricated
marker that MUST NOT match anywhere; a failed control makes the census BLIND (exit 2), never "zero members".
"""
import json, pathlib, re, sys

MARKERS = {
    "configured-default": re.compile(r"getDefault(?:Provider|Model)\s*\("),
    "resolved-not-loaded": re.compile(r"\b(?:pm|packageManager|manager)\s*\)?\s*\.resolve\(\)"),
    "flag-string-search": re.compile(r"readFileSync\([^)]*\)\s*\.includes\("),
    "no-extensions": re.compile(r"noExtensions\s*:\s*true"),
    "in-memory-auth": re.compile(r"AuthStorage\.inMemory\("),
    "stderr-load-text": re.compile(r"re\.search\([^)]*Failed to load"),
    "second-trust-source": re.compile(r"resolveProjectTrusted\s*\(|extensionsResult\s*:\s*undefined"),
}
# a marker that is legal in exactly one file (the one startup evaluation): counted everywhere else
ONLY_IN = {"second-trust-source": "helpers/pi_startup.mjs"}
POSITIVE = {  # one sample per marker that the regex must match (control needle)
    "configured-default": "const p = sm.getDefaultModel();",
    "resolved-not-loaded": "const r = await pm.resolve();",
    "flag-string-search": 'readFileSync(pk + "/x.js", "utf8").includes("registerMcpServer")',
    "no-extensions": "noExtensions: true,",
    "in-memory-auth": "credentials: AuthStorage.inMemory(),",
    "stderr-load-text": 're.search(r"Failed to load|error", r["err"])',
    "second-trust-source": "const t = await resolveProjectTrusted({ cwd, extensionsResult: undefined });",
}
NEGATIVE = {  # carriers that look alike and MUST NOT match (a census that counts them is a carrier-matching instrument)
    "resolved-not-loaded": "out = pathlib.Path(a.out).resolve()",
    "configured-default": "# the configured default (settings defaultModel) is reported only",
    "stderr-load-text": 'print("Failed to load")',
    "second-trust-source": "const { resolveProjectTrusted } = await import(d + \"/core/project-trust.js\");",
}
FABRICATED = re.compile(r"__pi_census_fabricated_marker_9f3c__")


def scan(root):
    root = pathlib.Path(root)
    harness = root if root.is_file() else root / "pi_live_matrix.py"
    root = harness.parent
    files = [harness] + sorted((root / "helpers").glob("*.mjs"))
    files = [f for f in files if f.is_file()]
    members, documented, lines_seen = [], [], 0
    fabricated_hits = 0
    for f in files:
        for i, line in enumerate(f.read_text().splitlines(), 1):
            lines_seen += 1
            if FABRICATED.search(line):
                fabricated_hits += 1
            for name, rx in MARKERS.items():
                if rx.search(line) and str(f.relative_to(root)) != ONLY_IN.get(name):
                    row = {"marker": name, "where": "%s:%d" % (f.relative_to(root), i), "text": line.strip()[:140]}
                    (documented if "MIRROR" in line else members).append(row)
    return files, members, documented, lines_seen, fabricated_hits


def main(argv):
    root = argv[1] if len(argv) > 1 else str(pathlib.Path(__file__).resolve().parent)
    pos_ok = {k: bool(MARKERS[k].search(v)) for k, v in POSITIVE.items()}
    pos_ok.update({"negative:" + k: not MARKERS[k].search(v) for k, v in NEGATIVE.items()})
    files, members, documented, n, fab = scan(root)
    blind = not files or n == 0 or not all(pos_ok.values()) or fab != 0
    for m in members:
        print("MEMBER %-20s %s  %s" % (m["marker"], m["where"], m["text"]))
    for m in documented:
        print("MIRROR %-20s %s  %s" % (m["marker"], m["where"], m["text"]))
    print(json.dumps({"root": str(root), "files": [str(f.name) for f in files], "lines_scanned": n, "members": len(members),
                      "documented_mirrors": len(documented), "positive_controls": pos_ok, "fabricated_marker_hits": fab, "blind": blind}))
    return 2 if blind else (1 if members else 0)


if __name__ == "__main__":
    sys.exit(main(sys.argv))
