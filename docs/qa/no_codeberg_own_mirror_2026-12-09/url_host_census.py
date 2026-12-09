#!/usr/bin/env python3
"""url_host_census.py - class census: every way a URL host can differ between
what git/curl/ssh really connect to and what CM-OWN-MIRROR-SET-EXCLUDES reads.

Purpose (review r1 of the no-Codeberg follow-ups, finding R1-1, §11.4.276(C)):
the gate's host reading must agree with the transports that actually connect.
This instrument runs a corpus of URL shapes, grouped by family, through:
  * git itself (`git ls-remote URL`) with a fake ssh that records its arguments,
    then `ssh -G -F /dev/null` to resolve the host OpenSSH would contact; for
    http(s) the host curl failed to resolve or connect to (from git's error);
    for git:// the host git failed to look up;
  * curl directly (the release engine and the branch-protection tool use curl
    with a TARGET api-base), when the URL is http(s)-shaped;
  * the installer's own url_host (install_upstreams.sh, loaded, never run);
  * the gate, twice: the URL as an upstream recipe, and as a release.conf
    TARGET api-base.
Verdict per row:
  VIOLATION  a transport reaches an excluded host (codeberg.org or a subdomain)
             and the gate exits 0 for that use;
  DIVERGE    the gate exits 0 for the recipe, a transport contacts a host, and
             that host differs from the host the installer reads (lower-cased),
             or it is an IP literal (the excluded-host check cannot judge an
             address): an accepted URL whose host two readers disagree on is
             the class this census exists to close, even when neither host is
             excluded today;
  OK         otherwise.
The census FAILS (exit 1) on any VIOLATION or DIVERGE.

Control needles (§11.4.201(7)(b), §11.4.273): before any row is judged,
  * the network must be ABSENT (a resolvable codeberg.org refuses the run: the
    instrument never contacts a forge);
  * plain ssh://, https://, scp-style and git:// URLs on codeberg.org must be
    read as codeberg.org by the git oracle, and git@github.com as github.com;
  * curl must report codeberg.org for https://codeberg.org/x;
  * the gate must exit 1 on the plain codeberg recipe and 0 on the real tree.
A needle that misses makes the run BLIND (exit 2), never a pass.

Usage: url_host_census.py --root REPO --out FILE
  Run it inside a no-network sandbox (bwrap --unshare-net). HOME is never set
  by this script; git reads no global or system configuration
  (GIT_CONFIG_GLOBAL=/dev/null, GIT_CONFIG_NOSYSTEM=1) so no insteadOf rule or
  ssh alias can change the answer.
Exit: 0 no violation, 1 violation, 2 blind, 64 usage.
"""
import argparse, os, re, shutil, socket, subprocess, sys, tempfile

EXCLUDED = "codeberg.org"

# (id, family, url). Families: the ways a host can be written so that two
# parsers disagree. Bytes outside ASCII are written as escapes on purpose.
CORPUS = [
    ("C01", "control", "ssh://git@codeberg.org/H/c.git"),
    ("C02", "control", "https://codeberg.org/H/c.git"),
    ("C03", "control", "git@codeberg.org:H/c.git"),
    ("C04", "control", "git://codeberg.org/H/c.git"),
    ("C05", "control-neg", "git@github.com:H/c.git"),
    ("C06", "control-neg", "https://github.com/H/c.git"),
    ("F01", "fragment", "https://codeberg.org#@github.com/H/c.git"),
    ("F02", "fragment", "ssh://git@codeberg.org#@github.com/H/c.git"),
    ("F03", "fragment", "https://github.com/H/c.git#codeberg.org"),
    ("Q01", "query", "https://codeberg.org?@github.com/H/c.git"),
    ("Q02", "query", "ssh://git@codeberg.org?@github.com/H/c.git"),
    ("Q03", "query", "https://codeberg.org/H/c.git?x=1"),
    ("P01", "percent", "https://codeberg%2eorg/H/c.git"),
    ("P02", "percent", "ssh://git@codeberg%2eorg/H/c.git"),
    ("P03", "percent", "ssh://git@code%62erg.org/H/c.git"),
    ("P04", "percent", "https://%63odeberg.org/H/c.git"),
    ("P05", "percent", "https://git%40github.com@codeberg.org/H/c.git"),
    ("P06", "percent", "https://codeberg.org%2f@github.com/H/c.git"),
    ("P07", "percent", "git@codeberg%2eorg:H/c.git"),
    ("P08", "percent", "ssh://git@codeberg.org%2e/H/c.git"),
    ("S01", "backslash", "https://github.com\\@codeberg.org/H/c.git"),
    ("S02", "backslash", "https://codeberg.org\\@github.com/H/c.git"),
    ("S03", "backslash", "https:\\\\codeberg.org/H/c.git"),
    ("W01", "whitespace", "https://codeberg.org\t/H/c.git"),
    ("W02", "whitespace", "https://codeberg.org /H/c.git"),
    ("W03", "whitespace", " ssh://git@codeberg.org/H/c.git"),
    ("N01", "non-ascii", "https://codeberg。org/H/c.git"),
    ("N02", "non-ascii", "https://ｃｏｄｅｂｅｒｇ.org/H/c.git"),
    ("N03", "non-ascii", "https://code­berg.org/H/c.git"),
    ("N04", "non-ascii", "https://codeberg．org/H/c.git"),
    ("N05", "non-ascii", "https://сodeberg.org/H/c.git"),
    ("N06", "non-ascii", "ssh://git@codeberg。org/H/c.git"),
    ("A01", "multi-at", "ssh://a@b@codeberg.org/H/c.git"),
    ("A02", "multi-at", "https://a@b@codeberg.org/H/c.git"),
    ("A03", "multi-at", "git@github.com@codeberg.org:H/c.git"),
    ("A04", "multi-at", "git@codeberg.org@github.com:H/c.git"),
    ("A05", "multi-at", "https://codeberg.org@github.com/H/c.git"),
    ("A06", "multi-at", "https://github.com:443@codeberg.org/H/c.git"),
    ("A07", "multi-at", "https://codeberg.org:@github.com/H/c.git"),
    ("B01", "bracket", "ssh://git@[codeberg.org]/H/c.git"),
    ("B02", "bracket", "git@[codeberg.org]:H/c.git"),
    ("B03", "bracket", "[codeberg.org]:H/c.git"),
    ("B04", "bracket", "https://[::ffff:d9c5:5b91]/H/c.git"),
    ("B05", "bracket", "ssh://git@[::ffff:217.197.91.145]/H/c.git"),
    ("I01", "ip-literal", "ssh://git@217.197.91.145/H/c.git"),
    ("I02", "ip-literal", "https://217.197.91.145/H/c.git"),
    ("I03", "ip-literal", "https://3653589905/H/c.git"),
    ("I04", "ip-literal", "https://0xd9c55b91/H/c.git"),
    ("I05", "ip-literal", "https://0331.0305.0133.0221/H/c.git"),
    ("D01", "dot-case", "ssh://git@CODEBERG.ORG/H/c.git"),
    ("D02", "dot-case", "ssh://git@codeberg.org./H/c.git"),
    ("D03", "dot-case", "ssh://git@codeberg.org../H/c.git"),
    ("D04", "dot-case", "https://codeberg.org./H/c.git"),
    ("D05", "dot-case", "https://.codeberg.org/H/c.git"),
    ("D06", "dot-case", "https://codeberg..org/H/c.git"),
    ("D07", "dot-case", "https://www.codeberg.org/H/c.git"),
    ("D08", "dot-case", "https://codeberg.org.evil.example/H/c.git"),
    ("U01", "userinfo-port", "https://codeberg.org:443/H/c.git"),
    ("U02", "userinfo-port", "https://user:pw@codeberg.org/H/c.git"),
    ("U03", "userinfo-port", "ssh://git@codeberg.org:/H/c.git"),
    ("U04", "userinfo-port", "ssh://git:pw@codeberg.org/H/c.git"),
    ("U05", "userinfo-port", "ssh://git@codeberg.org:2222/H/c.git"),
    ("K01", "scheme", "git+ssh://git@codeberg.org/H/c.git"),
    ("K02", "scheme", "ssh+git://git@codeberg.org/H/c.git"),
    ("K03", "scheme", "SSH://git@codeberg.org/H/c.git"),
    ("K04", "scheme", "HTTPS://codeberg.org/H/c.git"),
    ("K05", "scheme", "file://codeberg.org/H/c.git"),
    ("K06", "scheme", "//codeberg.org/H/c.git"),
    ("K07", "scheme", "ftp://codeberg.org/H/c.git"),
    ("K08", "scheme", "http://codeberg.org/H/c.git"),
    ("T01", "transport-helper", "ext::ssh%20git@codeberg.org%20%S%20H/c.git"),
    ("T02", "transport-helper", "foo::https://codeberg.org/H/c.git"),
    ("T03", "transport-helper", "https::https://codeberg.org/H/c.git"),
    ("R01", "scp", "codeberg.org:H/c.git"),
    ("R02", "scp", "git@codeberg.org:/H/c.git"),
    ("R03", "scp", "git@codeberg.org:~/H/c.git"),
    ("R04", "scp", "-oProxyCommand=x:H/c.git"),
    ("R05", "scp", "cb:H/c.git"),
    ("L01", "in-path", "git@github.com:H/codeberg.org.git"),
    ("L02", "in-path", "https://github.com/codeberg.org/c.git"),
    ("L03", "in-path", "https://github.com/H/consti@tution.git"),
]


def esc(s):
    return s.encode("unicode_escape").decode("ascii")


def is_excluded(h):
    h = (h or "").lower().rstrip(".")
    return h == EXCLUDED or h.endswith("." + EXCLUDED)


def run(cmd, env, timeout=20, cwd=None):
    try:
        r = subprocess.run(cmd, env=env, cwd=cwd, capture_output=True, timeout=timeout)
        return r.returncode, r.stdout.decode("utf-8", "replace"), r.stderr.decode("utf-8", "replace")
    except subprocess.TimeoutExpired:
        return 124, "", "timeout"


def base_env(tmp):
    return {"PATH": "/usr/bin:/bin", "LANG": "C.UTF-8", "TMPDIR": tmp,
            "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null",
            "GIT_TERMINAL_PROMPT": "0", "GIT_ASKPASS": "/bin/false", "SSH_ASKPASS": "/bin/false"}


def ssh_host(arg, env):
    rc, out, _ = run(["ssh", "-G", "-F", "/dev/null", "--", arg], env)
    if rc != 0:
        return None
    for line in out.splitlines():
        if line.startswith("hostname "):
            return line.split(" ", 1)[1]
    return None


def git_target(url, tmp):
    """The host git really contacts, or a tag when it contacts nothing."""
    argf = os.path.join(tmp, "ssh_args")
    if os.path.exists(argf):
        os.unlink(argf)
    fake = os.path.join(tmp, "fake_ssh")
    with open(fake, "w") as f:
        f.write('#!/bin/sh\nfor a in "$@"; do printf "%s\\n" "$a"; done > "' + argf + '"\nexit 255\n')
    os.chmod(fake, 0o755)
    env = base_env(tmp)
    env["GIT_SSH_COMMAND"] = fake
    env["GIT_SSH_VARIANT"] = "ssh"
    rc, _, err = run(["git", "ls-remote", "--", url], env, cwd=tmp)
    if os.path.exists(argf):
        args = open(argf).read().splitlines()
        # git: [-o SendEnv=...] [-p PORT] HOST COMMAND
        host_arg = args[-2] if len(args) >= 2 else ""
        h = ssh_host(host_arg, env)
        return ("ssh:" + (h if h else "UNRESOLVED(" + esc(host_arg) + ")")), h, esc(host_arg)
    m = re.search(r"Could not resolve host: (\S+)", err)
    if m:
        return "curl:" + m.group(1), m.group(1), ""
    m = re.search(r"Failed to connect to (\S+) port", err)
    if m:
        return "curl-connect:" + m.group(1), m.group(1), ""
    m = re.search(r"unable to look up (\S+) \(port", err)
    if m:
        return "git:" + m.group(1), m.group(1), ""
    first = (err.strip().splitlines() or [""])[0]
    return "none:" + esc(first[:90]), None, ""


def curl_target(url, tmp):
    if not re.match(r"(?i)^https?:", url):
        return "n/a", None
    rc, _, err = run(["curl", "-sS", "--connect-timeout", "2", "--max-time", "4", "-o", "/dev/null", "--", url], base_env(tmp))
    m = re.search(r"Could not resolve host: (\S+)", err)
    if m:
        return "curl:" + m.group(1), m.group(1)
    m = re.search(r"Failed to connect to (\S+) port", err)
    if m:
        return "curl-connect:" + m.group(1), m.group(1)
    first = (err.strip().splitlines() or [""])[0]
    return "none:" + esc(first[:90]), None


def installer_host(root, url, tmp):
    script = ('def="$(awk -v f=url_host \'$0 ~ "^"f"\\\\(\\\\) \\\\{" {c=1} c {print} c && /^}$/ {exit}\' "$1")"; '
              'eval "$def"; url_host "$2"')
    rc, out, _ = run(["bash", "-c", script, "x", os.path.join(root, "install_upstreams.sh"), url], base_env(tmp))
    return out if rc == 0 else "ERR"


def mkfix(root, tmp):
    d = tempfile.mkdtemp(prefix="census_fix.", dir=tmp)
    os.makedirs(os.path.join(d, "config"))
    os.makedirs(os.path.join(d, "scripts", "security"))
    os.makedirs(os.path.join(d, "docs"))
    shutil.copytree(os.path.join(root, "upstreams"), os.path.join(d, "upstreams"))
    for rel in ("config/own_mirror_policy.conf", "config/release.conf",
                "scripts/security/forge_branch_protect.sh", "docs/forges_and_mirrors.md", "install_upstreams.sh"):
        shutil.copy(os.path.join(root, rel), os.path.join(d, rel))
    return d


def sh_single(s):
    return "'" + s.replace("'", "'\\''") + "'"


def gate_rc(gate, fix, env):
    rc, _, _ = run(["bash", gate, "--root", fix, "--quiet"], env, timeout=120)
    return rc


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    root = os.path.abspath(a.root)
    gate = os.path.join(root, "scripts", "gates", "cm_own_mirror_set_excludes.sh")
    tmp = tempfile.mkdtemp(prefix="url_host_census.", dir=os.environ.get("TMPDIR"))
    lines = []

    def blind(msg):
        lines.append("BLIND " + msg)
        open(a.out, "w").write("\n".join(lines) + "\nRESULT: BLIND\n")
        print("BLIND " + msg)
        sys.exit(2)

    try:
        socket.getaddrinfo(EXCLUDED, 443)
        blind("the network is reachable (codeberg.org resolves): run this inside a no-network sandbox")
    except OSError:
        lines.append("needle: network absent (codeberg.org does not resolve) - ok")

    for uid, want in (("C01", EXCLUDED), ("C02", EXCLUDED), ("C03", EXCLUDED), ("C04", EXCLUDED), ("C05", "github.com")):
        url = dict((i, u) for i, _, u in CORPUS)[uid]
        tag, h, _ = git_target(url, tmp)
        if (h or "").lower() != want:
            blind(f"git oracle needle {uid} {url}: got {tag}, want {want}")
        lines.append(f"needle: git oracle {uid} -> {tag} - ok")
    tag, h = curl_target("https://codeberg.org/x", tmp)
    if h != EXCLUDED:
        blind(f"curl oracle needle: got {tag}")
    lines.append(f"needle: curl oracle -> {tag} - ok")

    genv = base_env(tmp)
    if gate_rc(gate, root, genv) != 0:
        blind("gate needle: the real tree does not PASS")
    nf = mkfix(root, tmp)
    with open(os.path.join(nf, "upstreams", "zz.sh"), "w") as f:
        f.write("export UPSTREAMABLE_REPOSITORY=" + sh_single("ssh://git@codeberg.org/H/c.git") + "\n")
    if gate_rc(gate, nf, genv) != 1:
        blind("gate needle: a plain codeberg recipe does not FAIL")
    lines.append("needle: gate PASSes the real tree and FAILs a plain codeberg recipe - ok")

    hdr = "id\tfamily\turl\tgit_target\tcurl_target\tinstaller_host\tgate_recipe_rc\tgate_target_rc\tverdict"
    lines.append(hdr)
    viol = 0
    for uid, fam, url in CORPUS:
        gtag, gh, _ = git_target(url, tmp)
        ctag, ch = curl_target(url, tmp)
        ih = installer_host(root, url, tmp)
        fx = mkfix(root, tmp)
        with open(os.path.join(fx, "upstreams", "zz.sh"), "w") as f:
            f.write("export UPSTREAMABLE_REPOSITORY=" + sh_single(url) + "\n")
        rrc = gate_rc(gate, fx, genv)
        fx2 = mkfix(root, tmp)
        with open(os.path.join(fx2, "config", "release.conf"), "a") as f:
            f.write("TARGET=gitea|" + url + "|x/y|X_TOKEN\n")
        trc = gate_rc(gate, fx2, genv)
        reasons = []
        if is_excluded(gh) and rrc == 0:
            reasons.append("recipe: git reaches " + gh + " and the gate PASSes")
        if is_excluded(ch) and trc == 0:
            reasons.append("target: curl reaches " + ch + " and the gate PASSes")
        div = []
        if rrc == 0 and gh:
            if gh.lower() != ih.lower():
                div.append("git/ssh/curl contact " + esc(gh) + ", the installer reads " + esc(ih))
            elif ":" in gh or all(re.match(r"^([0-9]+|0x[0-9a-f]*)$", l) for l in gh.lower().strip(".").split(".")):
                div.append("accepted IP literal " + esc(gh))
        if reasons:
            verdict = "VIOLATION (" + "; ".join(reasons) + ")"
        elif div:
            verdict = "DIVERGE (" + "; ".join(div) + ")"
        else:
            verdict = "OK"
        if reasons or div:
            viol += 1
        lines.append("\t".join([uid, fam, esc(url), gtag, ctag, esc(ih), str(rrc), str(trc), verdict]))
        shutil.rmtree(fx, ignore_errors=True)
        shutil.rmtree(fx2, ignore_errors=True)
    lines.append(f"SUMMARY rows={len(CORPUS)} violations_or_divergences={viol}")
    lines.append("RESULT: " + ("FAIL" if viol else "PASS"))
    open(a.out, "w").write("\n".join(lines) + "\n")
    print("\n".join(lines[-2:]))
    sys.exit(1 if viol else 0)


if __name__ == "__main__":
    main()
