#!/usr/bin/env python3
"""agent_label_frontmatter_check.py - strict, generator-INDEPENDENT validator for
agent-type label definitions (constitution 11.4.182 / 11.4.231(F)).

Purpose : decide whether each given .md file is a well-formed label agent
          definition. BOTH type-name shapes of constitution 11.4.182 extension
          (8) are accepted:
            * T<N>-<sanitised-branch>-<model>-<effort>   (AGENT_LABEL_MODEL_NAMES=false,
              the default: the model segment is present in every name), and
            * T<N>-<sanitised-branch>-<effort>           (AGENT_LABEL_MODEL_NAMES=true:
              the model segment is omitted for the non-opus types).
          The SAME strictness holds in both shapes: name == file name, model in
          {sonnet,opus}, effort in {low,medium,high,xhigh,max}, color in the
          supported set, description starting with the 11.4.182 label text and
          consistent with the name AND the frontmatter (track/effort from the
          name, model from the name when the name carries one, otherwise from
          the frontmatter), closed key set, no duplicate keys. When PyYAML is
          importable the frontmatter is parsed a second time with yaml.safe_load
          and the two parses must agree.
Usage   : python3 -I agent_label_frontmatter_check.py FILE [FILE...]
Inputs  : agent definition files.
Outputs : one "OK file" or "BAD file: reason" line per file; exit 0 iff all OK,
          1 if any BAD, 2 on usage error.
Side-effects: none (read-only).
Deps    : python3 (PyYAML optional - used only as a cross-check).
Cross-refs: gen_agent_label_defs.sh, test_gen_agent_label_defs.sh, 11.4.201.
"""
import os
import re
import sys

MODELS = ("sonnet", "opus")
EFFORTS = ("low", "medium", "high", "xhigh", "max")
COLORS = ("red", "blue", "green", "yellow", "purple", "orange", "pink", "cyan")
KEYS = ("name", "description", "model", "effort", "color")
NAME_RE = re.compile(r"^T([0-9]+)-([a-z0-9][a-z0-9-]*)-(sonnet|opus)-(low|medium|high|xhigh|max)$")
# The model segment is OPTIONAL in the type name (11.4.182 extension (8)): the model-less shape is
# T<N>-<branch>-<effort>. NAME_RE is tried FIRST, so a model-bearing name always parses with its model
# (T1-main-sonnet-low is model sonnet + effort low, never a model-less 'main-sonnet' + effort low).
NAME_RE_NO_MODEL = re.compile(r"^T([0-9]+)-([a-z0-9][a-z0-9-]*)-(low|medium|high|xhigh|max)$")
DESC_RE = re.compile(r'^"\(T([0-9]+)/([^)"\\]+) - <alias> - (sonnet|opus) - (low|medium|high|xhigh|max)\) [^"\\]*"$')


def sanitise(branch):
    s = branch.lower().replace("/", "-")
    s = re.sub(r"[^a-z0-9-]", "-", s)
    s = re.sub(r"-+", "-", s)
    return s.strip("-")


def check(path):
    try:
        with open(path, "r", encoding="utf-8") as fh:
            lines = fh.read().split("\n")
    except (OSError, UnicodeDecodeError) as exc:
        return f"unreadable: {exc}"
    if not lines or lines[0] != "---":
        return "no frontmatter (first line is not ---)"
    try:
        end = lines.index("---", 1)
    except ValueError:
        return "frontmatter not closed"
    fm = lines[1:end]
    kv = {}
    for ln in fm:
        m = re.match(r"^([A-Za-z][A-Za-z0-9_]*): (.*)$", ln)
        if not m:
            return f"malformed frontmatter line: {ln!r}"
        k, v = m.group(1), m.group(2)
        if k not in KEYS:
            return f"unknown key {k!r}"
        if k in kv:
            return f"duplicate key {k!r}"
        kv[k] = v
    for k in KEYS:
        if k not in kv:
            return f"missing key {k!r}"
    try:
        import yaml  # optional cross-check
        parsed = yaml.safe_load("\n".join(fm))
        for k in KEYS:
            if str(parsed.get(k)).strip() != kv[k].strip().strip('"'):
                return f"yaml cross-parse disagrees on {k!r}"
    except ImportError:
        pass
    except Exception as exc:  # noqa: BLE001 — yaml present but frontmatter not valid YAML: reported as a parse error, never a crash
        return f"yaml parse error: {exc}"
    name = kv["name"]
    if len(name) > 256 or ":" in name or "/" in name:
        return "name violates length/charset rules"
    m = NAME_RE.match(name)
    if m:
        n, br, mo, ef = m.groups()
    else:
        m = NAME_RE_NO_MODEL.match(name)
        if not m:
            return f"name {name!r} does not match T<N>-<branch>-[<model>-]<effort>"
        n, br, ef = m.groups()
        mo = None          # the name carries no model segment: the frontmatter says which
    if name + ".md" != os.path.basename(path):
        return f"name {name!r} != file name {os.path.basename(path)!r}"
    if kv["model"] not in MODELS:
        return f"model {kv['model']!r} not in {MODELS}"
    if mo is not None and kv["model"] != mo:
        return f"model {kv['model']!r} != name segment {mo!r}"
    if kv["effort"] not in EFFORTS or kv["effort"] != ef:
        return "effort {!r} not in ladder or != name segment {!r}".format(kv["effort"], ef)
    if kv["color"] not in COLORS:
        return "color {!r} not in supported set".format(kv["color"])
    d = DESC_RE.match(kv["description"])
    if not d:
        return "description does not begin with the 11.4.182 label text"
    dn, dbr, dmo, def_ = d.groups()
    if (dn, def_) != (n, ef):
        return "description label track/effort disagree with name"
    if dmo != kv["model"]:
        return f"description label model {dmo!r} disagrees with frontmatter model {kv['model']!r}"
    if sanitise(dbr) != br:
        return f"description branch {dbr!r} does not sanitise to name branch {br!r}"
    return None


def main(argv):
    if not argv:
        sys.stderr.write("usage: agent_label_frontmatter_check.py FILE...\n")
        return 2
    rc = 0
    for p in argv:
        r = check(p)
        if r is None:
            print(f"OK {p}")
        else:
            print(f"BAD {p}: {r}")
            rc = 1
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
