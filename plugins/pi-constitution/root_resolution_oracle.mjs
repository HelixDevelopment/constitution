for (const _ge_v of "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split(" ")) delete process.env[_ge_v];
// ^ canonical scrub line (list = CL_GIT_SCRUB_VARS; checked by scripts/validation/git_env_class_census.py): this oracle runs git and must not be redirected by an inherited GIT_DIR etc.
for (const _ge_k of Object.keys(process.env)) if (/^GIT_CONFIG/.test(_ge_k)) delete process.env[_ge_k]
// The git oracle for the root resolution contract (SPEC.md section 5.3), shared by
// root_resolution.test.mjs (hand-written rows) and root_resolution_differential.test.mjs
// (generated layouts). Git decides; this module never re-implements the shipped rule,
// and it asks git in a DIFFERENT way than the shipped code does (plain git, implicit bare
// repositories allowed, discovery from the parent directory instead of
// --show-superproject-working-tree, `submodule--helper status` instead of a parser):
//   - the cwd:           the operating system's own answer, `pwd -P` run in the cwd (chdir
//                        and getcwd; G3, operator decision 2026-12-08: the walk starts
//                        at the PHYSICAL cwd). A cwd that does not exist names nothing;
//   - the anchor:        `git rev-parse --show-toplevel` from the cwd;
//   - a binding's owner: `git rev-parse --show-toplevel --absolute-git-dir` run INSIDE the
//                        binding (git resolves the physical cwd, so a symlink is followed,
//                        a dangling .git symlink and an empty .git directory are skipped, a
//                        path inside a .git directory or a bare repository is no work tree);
//   - registration:      git's own submodule definition: a gitlink (mode 160000) at the
//                        path in the anchor's index (`git ls-files --stage`) AND a mapping
//                        for that path in .gitmodules as git's submodule code reads it
//                        (`git submodule--helper status -- :(literal)<path>` exits 0).
// Rules git does not decide stay hand-written here and are named as such: the
// `submodules` exemption, the layout order (submodule before legacy), the triad test
// and the self test (corpus marker) in oracleOwnedKind / oracle.
import { spawnSync } from "node:child_process"
import fs from "node:fs"
import path from "node:path"

export const TRIAD = ["Constitution.md", "CLAUDE.md", "AGENTS.md"]
export const hasTriad = (d) => TRIAD.every((f) => { try { return fs.statSync(path.join(d, f)).isFile() } catch { return false } })
const exists = (p) => { try { fs.lstatSync(p); return true } catch { return false } }
// realpath(3): `..` after a symlink is taken on the target, as chdir takes it
const realOrNull = (p) => { try { return fs.realpathSync.native(p) } catch { return null } }
// The oracle's git sees the filesystem only: a row's GIT_DIR / GIT_WORK_TREE / GIT_INDEX_FILE
// (G8 rows) must not redirect it. Kept: the ceiling and filesystem-boundary variables (git
// discovery inputs of the contract) and GIT_TEST_ASSUME_DIFFERENT_OWNER (the test seam that
// stands in for a repository owned by another user, which the suite cannot chown).
const GIT_ENV_KEEP = ["GIT_CEILING_DIRECTORIES", "GIT_DISCOVERY_ACROSS_FILESYSTEM", "GIT_TEST_ASSUME_DIFFERENT_OWNER"]
export function gitEnv() {
  const env = {}
  for (const [k, v] of Object.entries(process.env)) if (k.indexOf("GIT_") !== 0 || GIT_ENV_KEEP.includes(k)) env[k] = v
  return { ...env, GIT_CONFIG_NOSYSTEM: "1", LC_ALL: "C" }
}
const run = (cwd, args) => spawnSync("git", args, { cwd, encoding: "utf8", env: gitEnv() })

export function oracleAnchor(cwd) {
  const r = run(cwd, ["rev-parse", "--show-toplevel"])
  if (r.status === 0) return { anchor: r.stdout.trim() }
  if (/not a git repository \(or any/.test(r.stderr || "")) return { anchor: null }
  return { refused: (r.stderr || "").trim() }
}

// Every submodule.<name>.path value of a .gitmodules file, as `git config` reads the
// text (exact values, no normalisation). status 0: values found; 1: none; any other: git
// rejected the file (no value counts). Used by the parser differential (corpus A1).
export function gitConfigPaths(file) {
  const r = spawnSync("git", ["config", "-f", file, "--null", "--get-regexp", "^submodule\\..*\\.path$"], { encoding: "utf8", env: gitEnv() })
  const values = []
  if (r.status === 0) {
    for (const rec of (r.stdout || "").split("\0")) {
      const nl = rec.indexOf("\n")
      if (nl >= 0) values.push(rec.slice(nl + 1))
    }
  }
  return { status: r.status, values }
}

// Does G's index hold a gitlink at `rel`, and does git's submodule code map `rel` to a
// submodule? Both are git facts; neither is the text of .gitmodules alone (review r3 F8).
// The entry's path is everything after its FIRST tab and is compared exactly: a gitlink at
// "rel/x<TAB>rel" is not a gitlink at "rel" (review r5 NEW-B).
export function oracleGitlink(G, rel) {
  const ls = run(G, ["ls-files", "--stage", "-z", "--", `:(literal)${rel}`])
  return ls.status === 0 && (ls.stdout || "").split("\0").some((e) => e.startsWith("160000 ") && e.includes("\t") && e.slice(e.indexOf("\t") + 1) === rel)
}
export function oracleMapped(G, rel) {
  return run(G, ["submodule--helper", "status", "--", `:(literal)${rel}`]).status === 0
}
export function oracleRegistered(G, rel) {
  return oracleGitlink(G, rel) && oracleMapped(G, rel)
}
// Does git treat `rel` as lying in a submodule slot of G (a gitlink of G's index at `rel`
// or at a directory above it, checked out or not)? Asked the way `git add` asks it: the
// dry run dies with "is in submodule '<slot>'" (review r5 NEW-C). The shipped code asks
// `ls-files --stage` instead; this is a different question to git about the same fact.
// The answer set is closed (TI-C, review r6/r7; probed with git 2.53.0): git checks the
// submodule slots before anything else, so exit 128 with "Pathspec '<spec>' is in submodule"
// is a slot (true); exit 0 (the path would be added, is already tracked, or is absent: hence
// --ignore-missing) and exit 1 with the ignored-file or outside-the-sparse-checkout message are
// no slot (false). Every other answer (an index git cannot read, a repository git refuses, no
// repository, git not started) is no answer and THROWS: reading it as "no slot" would make the
// oracle report a false owned. git may print advice lines ("hint: ...", for example when it
// expands a sparse index) BEFORE its answer; they are skipped, never read as the answer.
export function oracleInSubmoduleSlot(G, rel) {
  const spec = `:(literal)${rel}/Constitution.md`
  const r = run(G, ["add", "--dry-run", "--ignore-missing", "--", spec])
  const err = (r.stderr || "").replace(/^(?:hint: [^\n]*\n|hint:\n)+/, "")
  if (r.status === 128 && err.startsWith(`fatal: Pathspec '${spec}' is in submodule '`)) return true
  if (r.status === 0) return false
  if (r.status === 1 && (err.startsWith("The following paths are ignored by one of your .gitignore files:\n") || err.startsWith("The following paths and/or pathspecs matched paths that exist\noutside of your sparse-checkout definition"))) return false
  throw new Error(`oracleInSubmoduleSlot: git gave no answer for ${JSON.stringify(rel)} in ${G} (status ${r.status}): ${err.split("\n")[0]}`)
}

// git's answer for `dir`: { top, gitDir } | { top: null } (no repository) |
// { top: null, inGitDir: true } (a .git directory or a bare repository: no work tree) |
// { refused: true } (git found a .git it will not use, e.g. a dangling gitfile).
export function gitRepo(dir) {
  const r = run(dir, ["rev-parse", "--show-toplevel", "--absolute-git-dir"])
  if (r.status === 0) {
    const [top, gitDir] = r.stdout.split("\n")
    return { top, gitDir }
  }
  const err = r.stderr || ""
  if (/not a git repository \(or any/.test(err)) return { top: null }
  if (/must be run in a work tree/.test(err)) return { top: null, inGitDir: true }
  return { refused: true }
}
export function gitTop(dir) { return gitRepo(dir) }

// Ownership, asked of git (review r3 class: "the code's idea of which repository holds a
// path, and of what that repository registers, differs from git's facts"):
//   - git, inside the binding, names G with G's own git directory: part of G's work tree,
//     owned (vendored), unless `git add` says the path is in a submodule slot of G
//     (oracleInSubmoduleSlot: a gitlink at or above it, review r5 NEW-C). The same top with
//     ANOTHER git directory is a repository whose core.worktree points at G: not owned;
//   - git names the binding itself: a repository of its own. Owned only when git, from
//     the binding's PHYSICAL parent, names G with G's own git directory (no other
//     repository in between) AND G registers the binding's physical path (gitlink +
//     mapping, oracleRegistered);
//   - anything else (another repository, a .git directory, a bare repository, a .git git
//     refuses to use, no repository) is not owned: git gives no fact that G owns it.
// With no anchor G, owned only when git finds no repository from the binding (git sees no
// work tree, so containment is the contract's rule; see F1b and the declared class
// "no-anchor-containment" of the differential test).
export function oracleOwned(binding, G) {
  const real = realOrNull(binding)
  if (real === null) return false
  // Hand rules, the same as the shipped ones: a binding is work-tree CONTENT strictly below
  // G (the physical path G itself is no binding, R88), and git never treats a path with a
  // .git component as work-tree content (verify_path).
  if (G !== null) {
    const rel = path.relative(G, real)
    if (rel === "" || rel === ".." || rel.startsWith(`..${path.sep}`) || path.isAbsolute(rel)) return false
    if (rel.split(path.sep).includes(".git")) return false
  }
  const t = gitRepo(binding)
  if (t.inGitDir || t.refused) return false
  if (G === null) return t.top === null
  const gGitDir = gitRepo(G).gitDir
  if (t.top === G) return t.gitDir === gGitDir && !oracleInSubmoduleSlot(G, path.relative(G, real))
  if (t.top !== real) return false
  const par = gitRepo(path.dirname(real))
  if (par.top !== G || par.gitDir !== gGitDir) return false
  return oracleRegistered(G, path.relative(G, real))
}

export function oracleOwnedKind(P, G) {
  for (const [rel, kind] of [["submodules/constitution", "submodule"], ["constitution", "legacy"]]) {
    if (kind === "legacy" && path.basename(P) === "submodules") continue
    const b = path.join(P, rel)
    if (hasTriad(b) && oracleOwned(b, G)) return kind
  }
  return null
}

// The walk goes up from the cwd AS SPELLED (lexically, as Pi does) and stops at the
// first directory whose physical path is git's anchor G; that spelling is the root. A
// cwd whose lexical walk never reaches G (a symlink into another tree, r2 G3, undecided)
// is refused: git gives no root for it.
// The physical cwd as the operating system resolves it: { dir } | { absent: true } (the
// spelling resolves to nothing) | { refused } (it resolves to something that is not a
// directory, where git cannot run).
export function physicalCwd(cwd) {
  let st
  try { st = fs.statSync(cwd) } catch { return { absent: true } }
  if (!st.isDirectory()) return { refused: `the cwd ${cwd} is not a directory` }
  const r = spawnSync("pwd", ["-P"], { cwd, encoding: "utf8" })
  if (r.error || r.status !== 0 || !r.stdout.endsWith("\n")) throw new Error(`pwd -P failed in ${cwd}: ${r.error || r.stderr}`)
  return { dir: r.stdout.slice(0, -1) }
}

export function oracle(cwd) {
  const pc = physicalCwd(cwd)
  if (pc.absent) return { kind: "missing", root: path.resolve(cwd), unresolved: true }
  if (pc.refused) return { refused: pc.refused }
  const P = pc.dir
  const a = oracleAnchor(cwd)
  if (a.refused) return { refused: a.refused }
  const G = a.anchor
  let root = P
  if (G !== null) {
    for (let p = P; ; p = path.dirname(p)) {
      const k = oracleOwnedKind(p, G)
      if (k) return { kind: k, root: p }
      if (p === G) { root = p; break }
      // git names a work tree that does not contain the physical cwd (a core.worktree
      // elsewhere): the contract does not decide this from the cwd's path
      if (path.dirname(p) === p) return { refused: `the physical walk from ${P} never reaches git's anchor ${G}` }
    }
  }
  const k = oracleOwnedKind(root, G)
  if (k) return { kind: k, root }
  const rawBinding = hasTriad(path.join(root, "submodules/constitution")) || hasTriad(path.join(root, "constitution"))
  const corpus = exists(path.join(root, "constitution_index.yaml"))
  if (hasTriad(root) && G !== null && realOrNull(root) === G && corpus && !rawBinding) return { kind: "self", root }
  return { kind: "missing", root }
}
