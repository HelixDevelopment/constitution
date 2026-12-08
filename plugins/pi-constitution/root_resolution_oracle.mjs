for (const _ge_v of "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split(" ")) delete process.env[_ge_v];
// ^ canonical scrub line (list = CL_GIT_SCRUB_VARS; checked by scripts/validation/git_env_class_census.py): this oracle runs git and must not be redirected by an inherited GIT_DIR etc.
for (const _ge_k of Object.keys(process.env)) if (/^GIT_CONFIG/.test(_ge_k)) delete process.env[_ge_k]
// The git oracle for the root resolution contract (SPEC.md section 5.3), shared by
// root_resolution.test.mjs (hand-written rows) and root_resolution_differential.test.mjs
// (generated layouts). Git decides; this module never re-implements the shipped rule:
//   - the anchor:        `git rev-parse --show-toplevel` from the cwd;
//   - a binding's owner: `git rev-parse --show-toplevel` run INSIDE the binding (git
//                        resolves the physical cwd, so a symlink is followed, a dangling
//                        .git symlink and an empty .git directory are skipped, and a
//                        path inside a .git directory is no work tree at all);
//   - registration:      `git config -f <G>/.gitmodules --get-regexp` (git's own parser,
//                        which rejects the whole file on any syntax error).
// Rules git does not decide stay hand-written here and are named as such: the
// `submodules` exemption, the layout order (submodule before legacy), the triad test
// and the self test (corpus marker) in oracleOwnedKind / oracle.
import { spawnSync } from "node:child_process"
import fs from "node:fs"
import path from "node:path"

export const TRIAD = ["Constitution.md", "CLAUDE.md", "AGENTS.md"]
export const hasTriad = (d) => TRIAD.every((f) => { try { return fs.statSync(path.join(d, f)).isFile() } catch { return false } })
const exists = (p) => { try { fs.lstatSync(p); return true } catch { return false } }
export function gitEnv() { return { ...process.env, GIT_CONFIG_NOSYSTEM: "1" } }

export function oracleAnchor(cwd) {
  const r = spawnSync("git", ["rev-parse", "--show-toplevel"], { cwd, encoding: "utf8", env: gitEnv() })
  if (r.status === 0) return { anchor: r.stdout.trim() }
  if (/not a git repository \(or any/.test(r.stderr || "")) return { anchor: null }
  return { refused: (r.stderr || "").trim() }
}

// Every submodule.<name>.path value of a .gitmodules file, as git's parser reads it.
// status 0: values found; 1: none; any other: git rejected the file (no value counts).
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

export function oracleRegistered(G, rel) {
  return gitConfigPaths(path.join(G, ".gitmodules")).values.some((v) => v.replace(/\/+$/, "") === rel)
}

export function gitTop(dir) {
  const r = spawnSync("git", ["rev-parse", "--show-toplevel"], { cwd: dir, encoding: "utf8", env: gitEnv() })
  if (r.status === 0) return { top: r.stdout.trim() }
  const err = r.stderr || ""
  if (/not a git repository \(or any/.test(err)) return { top: null }
  // a cwd inside a .git directory: git finds the repository but there is no work tree
  if (/must be run in a work tree/.test(err)) return { top: null, inGitDir: true }
  return { nested: true }
}

// Ownership, asked of git (review r2, class "a binding whose ownership differs from
// what git itself says"):
//   - git, inside the binding, names the binding itself (or refuses on its own .git):
//     a repository of its own. Owned only when git, from the binding's PHYSICAL parent,
//     names G (G's work tree holds it, no other repository in between) AND git's parser
//     finds the binding's PHYSICAL path relative to G in G/.gitmodules;
//   - git names G: part of G's work tree, owned (vendored);
//   - anything else (another repository, a .git directory, no repository): not owned.
// With no anchor G, owned only when git finds no repository from the binding (git sees
// no work tree, so containment is the contract's rule; see F1b and the declared class
// "no-anchor-containment" of the differential test).
// Honest limit: a .git FILE that git rejects at the binding is read as "a repository of
// its own" (git refuses to say more).
export function oracleOwned(binding, G) {
  let real
  try { real = fs.realpathSync(binding) } catch { return false }
  const t = gitTop(binding)
  if (t.inGitDir) return false
  const own = t.nested === true || t.top === real
  if (G === null) return !own && t.top === null
  if (own) {
    if (gitTop(path.dirname(real)).top !== G) return false
    return oracleRegistered(G, path.relative(G, real))
  }
  return t.top === G
}

export function oracleOwnedKind(P, G) {
  for (const [rel, kind] of [["submodules/constitution", "submodule"], ["constitution", "legacy"]]) {
    if (kind === "legacy" && path.basename(P) === "submodules") continue
    const b = path.join(P, rel)
    if (hasTriad(b) && oracleOwned(b, G)) return kind
  }
  return null
}

export function oracle(cwd) {
  const a = oracleAnchor(cwd)
  if (a.refused) return { refused: a.refused }
  const G = a.anchor
  if (G !== null) {
    for (let p = cwd; ; p = path.dirname(p)) {
      const k = oracleOwnedKind(p, G)
      if (k) return { kind: k, root: p }
      if (p === G) break
    }
  }
  const root = G === null ? cwd : G
  const k = oracleOwnedKind(root, G)
  if (k) return { kind: k, root }
  const rawBinding = hasTriad(path.join(root, "submodules/constitution")) || hasTriad(path.join(root, "constitution"))
  const corpus = exists(path.join(root, "constitution_index.yaml"))
  if (hasTriad(root) && G === root && corpus && !rawBinding) return { kind: "self", root }
  return { kind: "missing", root }
}
