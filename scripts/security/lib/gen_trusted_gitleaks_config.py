#!/usr/bin/env python3
"""Generate the trusted gitleaks configuration from the pinned gitleaks binary (design rev 3, section 4.8, T4).

The embedded default configuration of the pinned binary is extracted and transformed so that a committer
cannot hide a secret with a path (D14) or with text on a line (D15):
  - every allowlist entry with regexTarget = "line" is dropped;
  - an entry with `paths` and condition AND is dropped;
  - an entry with `paths` (OR) and another check key loses its `paths` key; one with only `paths` is dropped;
  - the global [allowlist] loses its `paths` key (its regexes and stopwords stay);
  - secret-target and match-target regexes, stopwords, entropy and keywords are kept (coverage limits, listed).
Standard library only: tomllib reads, a text-level transformation writes (no TOML writer exists on the host).
The result is parsed back and compared with an independently computed expected dict before it is written.

Usage: python3 -I gen_trusted_gitleaks_config.py <gitleaks binary> <out.toml>
       writes <out.toml>, <out.toml>.sha256 and <out without .toml>.kept_entries.tsv
Exit: 0 written; 1 the input or the result is not acceptable (message names the cause).
"""
import copy
import hashlib
import os
import sys
import tomllib

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
GENERATOR_VERSION = "1"
HEADER_LINE = b"# This file has been auto-generated. Do not edit manually."
ALLOW_KEYS = {"description", "condition", "commits", "paths", "regexTarget", "regexes", "stopwords"}
CHECK_KEYS = ("commits", "paths", "regexes", "stopwords")
SECTION_HEADERS = ("[allowlist]", "[[rules]]", "[[rules.allowlists]]")
TOP_KEYS = ("title", "minVersion")


def die(msg):
    raise SystemExit("gen_trusted_gitleaks_config: " + msg)


def extract(binary):
    """Return (config text, parsed dict) of the embedded default configuration of the binary."""
    with open(binary, "rb") as fh:
        blob = fh.read()
    if blob.count(HEADER_LINE) != 1:
        die("the auto-generated header occurs %d times in the binary (need exactly 1)" % blob.count(HEADER_LINE))
    start = blob.index(HEADER_LINE)
    end = blob.find(b"\x00", start)
    if end < 0:
        die("no NUL byte after the embedded configuration")
    try:
        text = blob[start:end].decode("utf-8")
        parsed = tomllib.loads(text)
    except (UnicodeDecodeError, tomllib.TOMLDecodeError) as exc:
        die("the embedded configuration does not parse: %s" % exc)
    if parsed.get("title") != "gitleaks config":
        die("unexpected title in the embedded configuration")
    return text, parsed


def disposition(entry):
    """'drop' | 'strip-paths' | 'keep' for one per-rule allowlist entry (a dict). First matching rule wins."""
    unknown = set(entry) - ALLOW_KEYS
    if unknown:
        die("unknown allowlist keys: %s" % sorted(unknown))
    if "commits" in entry:
        die("allowlist entry with a commits key (not expected in the embedded configuration)")
    if entry.get("regexTarget") == "line":
        return "drop"
    if "paths" in entry:
        if str(entry.get("condition", "OR")).upper() == "AND":
            return "drop"
        others = [k for k in CHECK_KEYS if k != "paths" and entry.get(k)]
        return "strip-paths" if others else "drop"
    return "keep"


def expected(parsed):
    """The configuration dict the transformation must produce, computed in dict space."""
    d = copy.deepcopy(parsed)
    d["allowlist"].pop("paths", None)
    for rule in d["rules"]:
        kept = []
        for entry in rule.get("allowlists", []) or []:
            disp = disposition(entry)
            if disp == "keep":
                kept.append(entry)
            elif disp == "strip-paths":
                kept.append({k: v for k, v in entry.items() if k != "paths"})
        if kept:
            rule["allowlists"] = kept
        else:
            rule.pop("allowlists", None)
    return d


def _drop_key_block(section, key):
    """Remove the multi-line `key = [` ... `]` block from a list of section lines."""
    first = next((i for i, ln in enumerate(section) if ln.startswith(key + " = [")), None)
    if first is None:
        die("no `%s = [` block where the dictionary says there is one" % key)
    if section[first].rstrip().endswith("]") and section[first].count("[") == section[first].count("]"):
        return section[:first] + section[first + 1:]
    last = next((i for i in range(first, len(section)) if section[i] == "]"), None)
    if last is None:
        die("the `%s` block is not closed" % key)
    return section[:first] + section[last + 1:]


def transform(text, parsed):
    """Text-level transformation; each entry section is parsed alone and must equal the whole-file entry."""
    lines = text.split("\n")
    starts = [i for i, ln in enumerate(lines) if ln.startswith("[")]
    if not starts:
        die("no section in the configuration")
    for ln in lines[:starts[0]]:
        s = ln.strip()
        if s and not s.startswith("#") and s.split("=")[0].strip() not in TOP_KEYS:
            die("unexpected text before the first section: %r" % ln[:40])
    out = list(lines[:starts[0]])
    rule_idx, entry_idx = -1, 0
    for n, st in enumerate(starts):
        end = starts[n + 1] if n + 1 < len(starts) else len(lines)
        section = lines[st:end]
        header = section[0].strip()
        if header not in SECTION_HEADERS:
            die("unknown section header %r" % header)
        if header == "[allowlist]":
            out += _drop_key_block(section, "paths") if "paths" in parsed["allowlist"] else section
        elif header == "[[rules]]":
            rule_idx += 1
            entry_idx = 0
            out += section
        else:
            entries = parsed["rules"][rule_idx].get("allowlists") or []
            if entry_idx >= len(entries):
                die("more allowlist sections than dictionary entries in rule %d" % rule_idx)
            entry = entries[entry_idx]
            entry_idx += 1
            try:
                alone = tomllib.loads("\n".join(section[1:]))
            except tomllib.TOMLDecodeError as exc:
                die("allowlist section does not parse alone: %s" % exc)
            if alone != entry:
                die("allowlist section differs from the whole-file entry (rule %s)" % parsed["rules"][rule_idx].get("id"))
            disp = disposition(entry)
            if disp == "drop":
                blanks = [ln for ln in section if ln == ""]
                out += blanks[-1:]
            elif disp == "strip-paths":
                out += _drop_key_block(section, "paths")
            else:
                out += section
    return "\n".join(out)


def walk_entries(parsed):
    for rule in parsed["rules"]:
        for entry in rule.get("allowlists", []) or []:
            yield rule["id"], entry


def kept_entries(parsed):
    """[(rule id, regexTarget or 'secret')] for every kept per-rule allowlist entry."""
    return [(rid, e.get("regexTarget", "secret")) for rid, e in walk_entries(parsed)]


def check_invariants(result):
    """No paths key, no line target, no allowlist entry without a check."""
    for rid, e in walk_entries(result):
        if "paths" in e:
            die("result keeps a paths key (rule %s)" % rid)
        if e.get("regexTarget") == "line":
            die("result keeps a line-target entry (rule %s)" % rid)
        if not any(e.get(k) for k in CHECK_KEYS):
            die("result has an allowlist entry without a check (rule %s)" % rid)
    if "paths" in result["allowlist"]:
        die("result keeps a global paths key")


def generate(binary, out):
    """Write the trusted config to `out`; return its sha256 (hex)."""
    text, parsed = extract(binary)
    new = transform(text, parsed)
    try:
        result = tomllib.loads(new)
    except tomllib.TOMLDecodeError as exc:
        die("the transformed configuration does not parse: %s" % exc)
    if result != expected(parsed):
        die("the transformed configuration differs from the expected dictionary")
    check_invariants(result)
    with open(binary, "rb") as fh:
        bin_sha = hashlib.sha256(fh.read()).hexdigest()
    header = ("# trusted gitleaks configuration, generated by gen_trusted_gitleaks_config.py v%s from the gitleaks binary sha256 %s\n"
              "# %d rules; path and line-target allowlists removed (D14, D15); do not edit by hand\n"
              % (GENERATOR_VERSION, bin_sha, len(result["rules"])))
    data = (header + new).encode("utf-8")
    with open(out, "wb") as fh:
        fh.write(data)
    return hashlib.sha256(data).hexdigest()


def main(argv):
    if len(argv) != 2:
        print(__doc__.split("Usage:")[1].split("Exit:")[0].strip(), file=sys.stderr)
        return 1
    binary, out = argv
    try:
        sha = generate(binary, out)
    except SystemExit as exc:
        print(exc, file=sys.stderr)
        return 1
    with open(out + ".sha256", "w") as fh:
        fh.write("%s  %s\n" % (sha, os.path.basename(out)))
    with open(out, "rb") as fh:
        parsed = tomllib.loads(fh.read().decode())
    base = out[:-5] if out.endswith(".toml") else out
    with open(base + ".kept_entries.tsv", "w") as fh:
        fh.write("# kept per-rule allowlist entries of the trusted config: rule id <TAB> regexTarget (secret = default)\n")
        for rid, tgt in sorted(kept_entries(parsed)):
            fh.write("%s\t%s\n" % (rid, tgt))
    print("wrote %s sha256 %s" % (out, sha))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
