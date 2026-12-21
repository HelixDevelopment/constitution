#!/usr/bin/env python3
"""Generator matrix driver (design rev 3, 7.2.13, T4). Run by tests/security/test_scan_engine_generator.sh.

Usage: python3 -I generator_matrix.py <repo root> <gitleaks binary> <scratch dir>
Prints one `PASS name` / `FAIL name: why` line per case; exit 0 only when every case passes.
Values are random per run (secrets), never printed. The generator under test is loaded by path.
"""
import hashlib
import importlib.util
import json
import os
import re
import secrets
import string
import subprocess
import sys
import tomllib

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
ROOT, BIN, SCRATCH = sys.argv[1], sys.argv[2], sys.argv[3]
GEN_PATH = os.path.join(ROOT, "scripts", "security", "lib", "gen_trusted_gitleaks_config.py")
VENDORED = os.path.join(ROOT, "config", "security", "gitleaks_history.toml")
results = []


def case(name, ok, why=""):
    results.append(ok)
    print(("PASS %s" % name) if ok else ("FAIL %s: %s" % (name, why)))


def rand(n, prefix=""):
    a = string.ascii_letters + string.digits
    return prefix + "".join(secrets.choice(a) for _ in range(n))


def load_gen():
    spec = importlib.util.spec_from_file_location("gen_trusted", GEN_PATH)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def run_gl(cfg, target_dir):
    """gitleaks dir . under a given config; returns (rc, stderr_bytes, findings)."""
    rep = os.path.join(SCRATCH, "rep-%s.json" % secrets.token_hex(4))
    ign = os.path.join(SCRATCH, "empty.ign")
    open(ign, "w").close()
    argv = [BIN, "dir", ".", "--no-banner", "--no-color", "-l", "warn", "-i", ign, "--ignore-gitleaks-allow",
            "--exit-code", "9", "--report-format", "json", "--report-path", rep]
    if cfg:
        argv += ["-c", cfg]
    env = {"PATH": "/usr/bin:/bin", "HOME": SCRATCH, "LC_ALL": "C"}
    p = subprocess.run(argv, cwd=target_dir, env=env, capture_output=True)
    try:
        findings = json.load(open(rep))
    except Exception:
        findings = None
    return p.returncode, p.stderr, findings


def make_fixture(d):
    """Six needle files; returns {needle name: (relative path, value)}."""
    v = {k: rand(32) for k in ("mount", "import", "bb")}
    v["ghp_oct"], v["ghu_oct"] = rand(36, "ghp_"), rand(36, "ghu_")
    v["ghp_sub"] = rand(36, "ghp_")
    files = {
        "n_mount.txt": 'api_key = "%s" # --mount=type=secret,\n' % v["mount"],
        "n_import.js": 'secret_token = "%s"; import { a } from \'b\'\n' % v["import"],
        "x.bb": 'SRC_APIKEY = "%s"\n' % v["bb"],
        "@octokit/auth-token/README.md": "%s\n%s\n" % (v["ghp_oct"], v["ghu_oct"]),
        "sub/a.txt": 'token = "%s"\n' % v["ghp_sub"],
    }
    for rel, text in files.items():
        p = os.path.join(d, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, "w").write(text)
    return files


def by_file(findings):
    out = {}
    for f in findings or []:
        out.setdefault(f["File"], []).append(f["RuleID"])
    return out


def pairs(findings):
    return sorted({(f["File"], f["RuleID"]) for f in findings or []})


def independent_expected(orig):
    """Expected dict computed WITHOUT the generator's functions (same dispositions, spelled out here)."""
    import copy
    d = copy.deepcopy(orig)
    d["allowlist"].pop("paths", None)
    for r in d["rules"]:
        kept = []
        for e in r.get("allowlists", []) or []:
            if e.get("regexTarget") == "line":
                continue
            if "paths" in e:
                if str(e.get("condition", "OR")).upper() == "AND":
                    continue
                others = [k for k in ("commits", "regexes", "stopwords") if e.get(k)]
                if not others:
                    continue
                e = {k: val for k, val in e.items() if k != "paths"}
            kept.append(e)
        if kept:
            r["allowlists"] = kept
        else:
            r.pop("allowlists", None)
    return d


def walk_entries(d):
    for r in d["rules"]:
        for e in r.get("allowlists", []) or []:
            yield r["id"], e


def main():
    if not os.path.isfile(GEN_PATH):
        case("G0 generator present", False, "missing %s" % os.path.relpath(GEN_PATH, ROOT))
        return
    gen = load_gen()
    work = os.path.join(SCRATCH, "gen")
    os.makedirs(work, exist_ok=True)
    out1, out2 = os.path.join(work, "a.toml"), os.path.join(work, "b.toml")
    try:
        sha1 = gen.generate(BIN, out1)
        sha2 = gen.generate(BIN, out2)
    except SystemExit as exc:
        case("G1 generate", False, "generator stopped: %s" % exc)
        return
    b1, b2 = open(out1, "rb").read(), open(out2, "rb").read()
    case("G1 deterministic (two runs byte-identical, returned sha256 equals file)",
         b1 == b2 and sha1 == hashlib.sha256(b1).hexdigest() == sha2)
    text, orig = gen.extract(BIN)
    got = tomllib.loads(b1.decode())
    want = independent_expected(orig)
    case("G2 output parses and equals the independently computed expected dict", got == want)
    bad = []
    for rid, e in walk_entries(got):
        if "paths" in e:
            bad.append("%s:paths" % rid)
        if e.get("regexTarget") == "line":
            bad.append("%s:line" % rid)
        if not any(e.get(k) for k in ("commits", "regexes", "stopwords")):
            bad.append("%s:empty" % rid)
    if "paths" in got["allowlist"]:
        bad.append("global:paths")
    case("G3 no paths key, no line target, no empty allowlist entry", not bad, ", ".join(bad))
    n_in = sum(1 for _ in walk_entries(orig))
    n_out = sum(1 for _ in walk_entries(got))
    case("G4 dropped entries are the line, AND and path-only ones (13 in, 9 kept for 8.30.1)",
         n_in == 13 and n_out == 9, "in=%d out=%d" % (n_in, n_out))
    kept_expected = sorted((rid, e.get("regexTarget", "secret")) for rid, e in walk_entries(got))
    kept_gen = sorted(gen.kept_entries(got))
    case("G5 kept_entries() reports exactly the kept entries", kept_expected == kept_gen)
    # real-binary load of the generated config on a clean dir
    clean = os.path.join(work, "clean")
    os.makedirs(clean, exist_ok=True)
    open(os.path.join(clean, "a.txt"), "w").write("nothing here\n")
    rc, err, f = run_gl(out1, clean)
    case("G6 real binary loads the generated config (clean dir rc 0, no stderr, report [])",
         rc == 0 and err == b"" and f == [], "rc=%s err=%d bytes f=%r" % (rc, len(err), f))
    # six-needle table
    fx = os.path.join(work, "fx")
    os.makedirs(fx, exist_ok=True)
    files = make_fixture(fx)
    rc, err, f = run_gl(None, fx)
    d0 = by_file(f)
    case("G7 embedded default config finds only sub/a.txt (the five allow-listed needles are missed)",
         rc == 9 and sorted(d0) == ["sub/a.txt"], "files=%r rc=%s" % (sorted(d0), rc))
    rc, err, f = run_gl(out1, fx)
    d1 = by_file(f)
    exp = {"n_mount.txt": ["generic-api-key"], "n_import.js": ["generic-api-key"], "x.bb": ["generic-api-key"],
           "sub/a.txt": ["github-pat"], "@octokit/auth-token/README.md": ["github-app-token", "github-pat"]}
    d1s = {k: sorted(v) for k, v in d1.items()}
    case("G8 generated config finds all six with the expected RuleIDs", rc == 9 and d1s == {k: sorted(v) for k, v in exp.items()},
         "got %r" % d1s)
    # mutants: patch the generator's disposition and re-generate, run the real binary
    orig_disp = gen.disposition
    orig_inv = gen.check_invariants

    def mutant(name, keep_when, expect_missing):
        def patched(e):
            r = orig_disp(e)
            return "keep" if keep_when(e, r) else r
        gen.disposition = patched
        gen.check_invariants = lambda *a: None
        out = os.path.join(work, name + ".toml")
        try:
            gen.generate(BIN, out)
        except SystemExit as exc:
            gen.disposition = orig_disp
            gen.check_invariants = orig_inv
            case(name, False, "generator refused the mutant: %s" % exc)
            return
        gen.disposition = orig_disp
        gen.check_invariants = orig_inv
        rc2, _, f2 = run_gl(out, fx)
        miss = sorted(set(exp) - set(by_file(f2)))
        case("%s mutant is caught by the six-needle table (missing %s)" % (name, expect_missing),
             rc2 == 9 and miss == sorted(expect_missing), "missing=%r rc=%s" % (miss, rc2))
    mutant("SM35", lambda e, r: str(e.get("condition", "")).upper() == "AND" and "paths" in e, ["x.bb"])
    mutant("SM36", lambda e, r: "paths" in e and str(e.get("condition", "OR")).upper() != "AND" and r == "drop"
           and e.get("regexTarget") != "line", ["@octokit/auth-token/README.md"])
    mutant("SM37", lambda e, r: e.get("regexTarget") == "line" and "paths" not in e, ["n_import.js", "n_mount.txt"])
    # SM47: remove only `paths` from path-only entries -> empty entry -> the real binary refuses the config
    bad_cfg = os.path.join(work, "sm47.toml")
    tx = b1.decode()
    # build a config with one empty allowlist entry appended to the first rule
    tx = tx.replace("[[rules]]", "[[rules.allowlists]]\ndescription = \"empty\"\n\n[[rules]]", 1) if False else tx
    first = tx.index("[[rules]]")
    nxt = tx.index("[[rules]]", first + 1)
    tx = tx[:nxt] + "[[rules.allowlists]]\ndescription = \"empty\"\n\n" + tx[nxt:]
    open(bad_cfg, "w").write(tx)
    rc3, err3, _ = run_gl(bad_cfg, clean)
    case("SM47 an empty allowlist entry makes the real binary refuse the config (rc 1)", rc3 == 1, "rc=%s" % rc3)
    # generator refusals on a fake binary
    def fake(name, blob):
        p = os.path.join(work, name)
        open(p, "wb").write(blob)
        return p
    h = b"# This file has been auto-generated. Do not edit manually.\n"
    for name, blob in (("no-header", b"junk\x00"), ("two-headers", h + b"title = \"gitleaks config\"\n" + h + b"\x00")):
        try:
            gen.generate(fake(name, blob), os.path.join(work, name + ".out"))
            case("G9 %s refused" % name, False, "no refusal")
        except SystemExit:
            case("G9 %s refused" % name, True)
    # transform refuses unknown section headers, unknown keys and a commits key
    try:
        t_ok, d_ok = text, orig
        gen.transform(t_ok + "\n[extra]\nx = 1\n", tomllib.loads(t_ok + "\n[extra]\nx = 1\n"))
        case("G10a unknown section header refused", False, "no refusal")
    except SystemExit:
        case("G10a unknown section header refused", True)
    for key_line, name in (('commits = ["abc"]', "G10b commits key refused"), ('bogus = "x"', "G10c unknown allowlist key refused")):
        t2 = text.replace("[[rules.allowlists]]\n", "[[rules.allowlists]]\n" + key_line + "\n", 1)
        try:
            gen.transform(t2, tomllib.loads(t2))
            case(name, False, "no refusal")
        except SystemExit:
            case(name, True)
    # vendored file equals generator output and the .sha256 file matches
    if os.path.isfile(VENDORED):
        case("G11 vendored config is byte-identical to the regenerated one",
             open(VENDORED, "rb").read() == b1)
        side = open(VENDORED + ".sha256").read().split()[0] if os.path.isfile(VENDORED + ".sha256") else ""
        case("G12 vendored .sha256 matches the vendored file", side == hashlib.sha256(open(VENDORED, "rb").read()).hexdigest())
        kept_file = os.path.join(ROOT, "config", "security", "gitleaks_history.kept_entries.tsv")
        want_kept = "".join("%s\t%s\n" % k for k in kept_gen)
        case("G13 recorded kept-entry list equals the generator's list",
             os.path.isfile(kept_file) and "".join(l for l in open(kept_file) if not l.startswith("#")) == want_kept)
    else:
        case("G11 vendored config present", False, "missing config/security/gitleaks_history.toml")


main()
sys.exit(0 if results and all(results) else 1)
