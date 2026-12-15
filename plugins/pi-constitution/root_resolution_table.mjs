for (const _ge_v of "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split(" ")) delete process.env[_ge_v];
// ^ canonical scrub line (list = CL_GIT_SCRUB_VARS; checked by scripts/validation/git_env_class_census.py): this module runs git init and must not be redirected by an inherited GIT_DIR etc.
for (const _ge_k of Object.keys(process.env)) if (/^GIT_CONFIG/.test(_ge_k)) delete process.env[_ge_k]
// Decision table for the root resolution contract (SPEC.md section 5.3).
//
// Each row builds a REAL filesystem layout with REAL git repositories (git init,
// git init --separate-git-dir for submodule-style checkouts) and states, by hand,
// the expected detection result. The rows are judged twice by
// root_resolution.test.mjs: once by an independent oracle (git itself decides the
// anchor and the .gitmodules registration) and once by the shipped predicate.
//
// expect.kind is one of "self" | "submodule" | "legacy" | "missing";
// expect.root is the expected root, relative to the row base directory ("." = base).
// oracle: "git" means git must agree with the hand expectation;
//         "git-refuses" means git itself cannot decide this layout (the row says why)
//         and the expectation follows the Pi 1.8.0 rule stated in SPEC 5.3.3.
// env: extra environment for the row (only GIT_CEILING_DIRECTORIES is read).
import { execFileSync } from "node:child_process"
import fs from "node:fs"
import path from "node:path"

const TRIAD = ["Constitution.md", "CLAUDE.md", "AGENTS.md"]

export function writeTriad(dir, { index = true } = {}) {
  fs.mkdirSync(dir, { recursive: true })
  for (const f of TRIAD) fs.writeFileSync(path.join(dir, f), `# ${f}\n${"anchor §11.4.35 line\n".repeat(5)}`)
  if (index) fs.writeFileSync(path.join(dir, "constitution_index.yaml"), "schema_version: 1\n")
}

// Fixture git: the filesystem decides, never an inherited GIT_DIR (G8 rows set one per row).
const fixtureEnv = () => {
  const env = {}
  for (const [k, v] of Object.entries(process.env)) if (k.indexOf("GIT_") !== 0 || k === "GIT_CEILING_DIRECTORIES") env[k] = v
  return { ...env, GIT_CONFIG_NOSYSTEM: "1" }
}
function git(args, opts = {}) {
  return execFileSync("git", args, { stdio: ["ignore", "pipe", "ignore"], encoding: "utf8", env: fixtureEnv(), ...opts })
}
export const fixtureGit = git

// A real repository with its own .git directory.
export function repo(dir) {
  fs.mkdirSync(dir, { recursive: true })
  git(["init", "-q", dir])
}

// A bare repository (an ordinary directory as far as the host work tree goes).
export function bare(dir) {
  fs.mkdirSync(dir, { recursive: true })
  git(["init", "-q", "--bare", dir])
}

// A submodule-style checkout: a .git FILE pointing into <anchor>/.git/modules/<name>,
// one commit, and (unless gitlink: false) a gitlink (mode 160000) for it in the anchor's
// index, as `git submodule add` leaves it. A registration is git's only when both the
// gitlink and the .gitmodules mapping exist (review r3 F8).
export function checkout(anchor, rel, name = rel.replace(/[^A-Za-z0-9]+/g, "_"), { gitlink = true } = {}) {
  const dir = path.join(anchor, rel)
  fs.mkdirSync(dir, { recursive: true })
  fs.mkdirSync(path.join(anchor, ".git", "modules"), { recursive: true })
  git(["init", "-q", "--separate-git-dir", path.join(anchor, ".git", "modules", name), dir])
  if (!gitlink) return
  git(["-C", dir, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "x"])
  const sha = git(["-C", dir, "rev-parse", "HEAD"]).trim()
  git(["-C", anchor, "update-index", "--add", "--cacheinfo", `160000,${sha},${rel}`])
}

// A gitlink (mode 160000) at `rel` in the anchor's index with no checkout behind it (the
// parser semantics differential needs gitlinks only: git's submodule code maps a path
// when the index holds a gitlink there and .gitmodules maps it).
export function gitlinkOnly(anchor, rel) {
  git(["-C", anchor, "update-index", "--add", "--cacheinfo", `160000,${"1".repeat(40)},${rel}`])
}

// The .git entry forms git does not use as a repository (review r3 F2). `git` says what
// git does on meeting one during discovery: "skips" it and goes on to the parent, or
// "refuses" (stops with an error). make(dir, scratch) creates <dir>/.git; `scratch` is a
// directory the form may create helper directories in.
export const INVALID_GIT = {
  emptyDir: { make: (d) => fs.mkdirSync(`${d}/.git`, { recursive: true }), git: "skips" },
  noHead: { make: (d) => { fs.mkdirSync(`${d}/.git/objects`, { recursive: true }); fs.mkdirSync(`${d}/.git/refs`, { recursive: true }) }, git: "skips" },
  symlinkToNonRepo: { make: (d, s) => { fs.mkdirSync(`${s}/plain`, { recursive: true }); fs.symlinkSync(`${s}/plain`, `${d}/.git`) }, git: "skips" },
  danglingSymlink: { make: (d) => fs.symlinkSync("/nonexistent-r4-git-symlink", `${d}/.git`), git: "skips" },
  danglingGitfile: { make: (d) => fs.writeFileSync(`${d}/.git`, "gitdir: /nonexistent-r4-gitdir\n"), git: "refuses" },
  gitfileToNonRepo: { make: (d, s) => { fs.mkdirSync(`${s}/plain`, { recursive: true }); fs.writeFileSync(`${d}/.git`, `gitdir: ${s}/plain\n`) }, git: "refuses" },
  garbageGitfile: { make: (d) => fs.writeFileSync(`${d}/.git`, "this is no gitfile\n"), git: "refuses" },
  emptyGitfile: { make: (d) => fs.writeFileSync(`${d}/.git`, ""), git: "refuses" },
}

// Register paths in <anchor>/.gitmodules. Each entry: string, or {raw: "<verbatim text>"}.
export function register(anchor, entries, { crlf = false } = {}) {
  const nl = crlf ? "\r\n" : "\n"
  let text = ""
  for (const e of entries) {
    if (typeof e === "string") text += `[submodule "${e}"]${nl}\tpath = ${e}${nl}\turl = https://example.invalid/x.git${nl}`
    else text += e.raw.replace(/\n/g, nl)
  }
  fs.writeFileSync(path.join(anchor, ".gitmodules"), text)
}

const mk = (d) => fs.mkdirSync(d, { recursive: true })

// rows: { id, why, build(B) -> { cwd, env? }, expect: { kind, root }, oracle }
export const ROWS = [
  {
    id: "R01", why: "canon repository root", oracle: "git",
    build: (B) => { repo(B); writeTriad(B); return { cwd: B } },
    expect: { kind: "self", root: "." },
  },
  {
    id: "R02", why: "canon subdirectory (BUG 1, self)", oracle: "git",
    build: (B) => { repo(B); writeTriad(B); mk(`${B}/scripts/lib`); return { cwd: `${B}/scripts/lib` } },
    expect: { kind: "self", root: "." },
  },
  {
    id: "R03", why: "consumer root, registered submodule checkout", oracle: "git",
    build: (B) => { repo(B); checkout(B, "submodules/constitution"); writeTriad(`${B}/submodules/constitution`); register(B, ["submodules/constitution"]); return { cwd: B } },
    expect: { kind: "submodule", root: "." },
  },
  {
    id: "R04", why: "consumer subdirectory (BUG 1, consumer)", oracle: "git",
    build: (B) => { repo(B); checkout(B, "submodules/constitution"); writeTriad(`${B}/submodules/constitution`); register(B, ["submodules/constitution"]); mk(`${B}/src/a`); return { cwd: `${B}/src/a` } },
    expect: { kind: "submodule", root: "." },
  },
  {
    id: "R05", why: "consumer subdirectory, vendored legacy constitution/ (no own .git)", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/constitution`); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "legacy", root: "." },
  },
  {
    id: "R06", why: "both layouts owned: submodule layout preferred", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/constitution`); writeTriad(`${B}/submodules/constitution`); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "submodule", root: "." },
  },
  {
    id: "R07", why: "legacy layout registered as a submodule checkout", oracle: "git",
    build: (B) => { repo(B); checkout(B, "constitution"); writeTriad(`${B}/constitution`); register(B, ["constitution"]); mk(`${B}/docs`); return { cwd: `${B}/docs` } },
    expect: { kind: "legacy", root: "." },
  },
  {
    id: "R08", why: "F1: monorepo package binds via a registered submodule", oracle: "git",
    build: (B) => { repo(B); checkout(B, "svcA/submodules/constitution"); writeTriad(`${B}/svcA/submodules/constitution`); register(B, ["svcA/submodules/constitution"]); mk(`${B}/svcA/src`); return { cwd: `${B}/svcA/src` } },
    expect: { kind: "submodule", root: "svcA" },
  },
  {
    id: "R09", why: "F1: monorepo package with a vendored legacy copy", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/svcB/constitution`); mk(`${B}/svcB/src`); return { cwd: `${B}/svcB/src` } },
    expect: { kind: "legacy", root: "svcB" },
  },
  {
    id: "R10", why: "R2-1a: non-git folder beside a canon clone in a Projects folder (no git anchor)", oracle: "git",
    build: (B) => { repo(`${B}/Projects/constitution`); writeTriad(`${B}/Projects/constitution`); mk(`${B}/Projects/newproj`); return { cwd: `${B}/Projects/newproj` } },
    expect: { kind: "missing", root: "Projects/newproj" },
  },
  {
    id: "R11", why: "R4-1/R5-4: dotfiles repository at the home folder, canon clone in ~/Projects (D3: root = anchor)", oracle: "git",
    build: (B) => { repo(B); repo(`${B}/Projects/constitution`); writeTriad(`${B}/Projects/constitution`); mk(`${B}/Projects/newproj`); return { cwd: `${B}/Projects/newproj` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R12", why: "dotfiles repository with an UNREGISTERED canon clone at ~/constitution (no false legacy)", oracle: "git",
    build: (B) => { repo(B); repo(`${B}/constitution`); writeTriad(`${B}/constitution`); mk(`${B}/Projects/newproj`); return { cwd: `${B}/Projects/newproj` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R13", why: "A1u: git umbrella with an unregistered canon clone beside a new folder", oracle: "git",
    build: (B) => { repo(B); repo(`${B}/projects/constitution`); writeTriad(`${B}/projects/constitution`); mk(`${B}/projects/new`); return { cwd: `${B}/projects/new` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R14", why: "umbrella that REGISTERS projects/constitution: projects/ owns a legacy binding", oracle: "git",
    build: (B) => { repo(B); checkout(B, "projects/constitution"); writeTriad(`${B}/projects/constitution`); register(B, ["projects/constitution"]); mk(`${B}/projects/new`); return { cwd: `${B}/projects/new` } },
    expect: { kind: "legacy", root: "projects" },
  },
  {
    id: "R15", why: "R2-1b: cwd in an uninitialised submodule directory", oracle: "git",
    build: (B) => { repo(B); checkout(B, "submodules/constitution"); writeTriad(`${B}/submodules/constitution`); register(B, ["submodules/constitution", "submodules/engine"]); mk(`${B}/submodules/engine`); return { cwd: `${B}/submodules/engine` } },
    expect: { kind: "submodule", root: "." },
  },
  {
    id: "R16", why: "R2-1b: cwd is consumer/submodules itself", oracle: "git",
    build: (B) => { repo(B); checkout(B, "submodules/constitution"); writeTriad(`${B}/submodules/constitution`); register(B, ["submodules/constitution"]); return { cwd: `${B}/submodules` } },
    expect: { kind: "submodule", root: "." },
  },
  {
    id: "R17", why: "E1/D4: cwd inside an initialised hub-engine submodule resolves to the engine (no superproject hop)", oracle: "git",
    build: (B) => { repo(B); checkout(B, "submodules/constitution"); writeTriad(`${B}/submodules/constitution`); checkout(B, "submodules/llmctl"); register(B, ["submodules/constitution", "submodules/llmctl"]); mk(`${B}/submodules/llmctl/scripts`); return { cwd: `${B}/submodules/llmctl/scripts` } },
    expect: { kind: "missing", root: "submodules/llmctl" },
  },
  {
    id: "R18", why: "E2/D2: a package with its own root triad inside a binding monorepo does not stop the walk", oracle: "git",
    build: (B) => { repo(B); checkout(B, "submodules/constitution"); writeTriad(`${B}/submodules/constitution`); register(B, ["submodules/constitution"]); writeTriad(`${B}/pkg`, { index: false }); mk(`${B}/pkg/src`); return { cwd: `${B}/pkg/src` } },
    expect: { kind: "submodule", root: "." },
  },
  {
    id: "R19", why: "D5: non-git project binds, cwd in a subdirectory", oracle: "git",
    build: (B) => { writeTriad(`${B}/constitution`); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "missing", root: "src" },
  },
  {
    id: "R20", why: "non-git project binds, cwd at the project root", oracle: "git",
    build: (B) => { writeTriad(`${B}/constitution`); return { cwd: B } },
    expect: { kind: "legacy", root: "." },
  },
  {
    id: "R21", why: "cwd inside the consumer's own canon submodule checkout => self of that checkout", oracle: "git",
    build: (B) => { repo(B); checkout(B, "submodules/constitution"); writeTriad(`${B}/submodules/constitution`); register(B, ["submodules/constitution"]); mk(`${B}/submodules/constitution/scripts`); return { cwd: `${B}/submodules/constitution/scripts` } },
    expect: { kind: "self", root: "submodules/constitution" },
  },
  {
    id: "R22", why: "no depth cap: vendored binder found below an anchor 19 levels up", oracle: "git",
    build: (B) => { repo(B); const d = `${B}/${Array.from({ length: 18 }, (_, i) => `d${i}`).join("/")}`; writeTriad(`${d}/constitution`); mk(`${d}/src`); return { cwd: `${d}/src` } },
    expect: { kind: "legacy", root: Array.from({ length: 18 }, (_, i) => `d${i}`).join("/") },
  },
  {
    id: "R23", why: "no depth cap: anchor 40 levels above the cwd, nothing binds", oracle: "git",
    build: (B) => { repo(B); const d = `${B}/${Array.from({ length: 40 }, (_, i) => `e${i}`).join("/")}`; mk(d); return { cwd: d } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R24", why: "anchor one level up, registered binding at the anchor", oracle: "git",
    build: (B) => { repo(B); checkout(B, "submodules/constitution"); writeTriad(`${B}/submodules/constitution`); register(B, ["submodules/constitution"]); mk(`${B}/a`); return { cwd: `${B}/a` } },
    expect: { kind: "submodule", root: "." },
  },
  {
    id: "R25", why: "D8: unregistered clone with its own .git at the anchor's submodules/constitution", oracle: "git",
    build: (B) => { repo(B); repo(`${B}/submodules/constitution`); writeTriad(`${B}/submodules/constitution`); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R26", why: "registered but uninitialised submodule (no triad) => missing", oracle: "git",
    build: (B) => { repo(B); register(B, ["submodules/constitution"]); mk(`${B}/submodules/constitution`); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R27", why: "submodule layout unowned (unregistered clone), legacy layout vendored => legacy", oracle: "git",
    build: (B) => { repo(B); repo(`${B}/submodules/constitution`); writeTriad(`${B}/submodules/constitution`); writeTriad(`${B}/constitution`); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "legacy", root: "." },
  },
  {
    id: "R28", why: "a binder ABOVE the anchor is never considered (unregistered nested repo inside a binding repo)", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/submodules/constitution`); repo(`${B}/inner`); mk(`${B}/inner/src`); return { cwd: `${B}/inner/src` } },
    expect: { kind: "missing", root: "inner" },
  },
  {
    id: "R29", why: "directory named mysubmodules is an ordinary binder", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/mysubmodules/constitution`); mk(`${B}/mysubmodules/x`); return { cwd: `${B}/mysubmodules/x` } },
    expect: { kind: "legacy", root: "mysubmodules" },
  },
  {
    id: "R30", why: "directory named exactly submodules is never a legacy binder", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/submodules/constitution`); mk(`${B}/submodules/x`); return { cwd: `${B}/submodules/x` } },
    expect: { kind: "submodule", root: "." },
  },
  {
    id: "R43", why: "a submodule-layout binding inside a directory named submodules still counts", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/submodules/submodules/constitution`); return { cwd: `${B}/submodules` } },
    expect: { kind: "submodule", root: "submodules" },
  },
  {
    id: "R44", why: "a directory named submodules holding constitution/ is not a legacy binder; walk goes on to the anchor", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/submodules/constitution`); writeTriad(`${B}/x/submodules/constitution`); repo(`${B}/x`); mk(`${B}/x/submodules/q`); return { cwd: `${B}/x/submodules/q` } },
    expect: { kind: "submodule", root: "x" },
  },
  // --- rows adopted from surviving own mutants of round 1 (P1, P2, P7, P8, P9, P10, P12) ---
  {
    id: "R45", why: "a registered path that is only a string PREFIX of the binding path does not own it (mutant P1)", oracle: "git",
    build: (B) => { repo(B); repo(`${B}/constitution`); writeTriad(`${B}/constitution`); register(B, [{ raw: '[submodule "c"]\n\tpath = const\n\turl = x\n' }]); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R46", why: "registration is case-sensitive: path = Constitution does not own constitution/ (mutant P2)", oracle: "git",
    build: (B) => { repo(B); repo(`${B}/constitution`); writeTriad(`${B}/constitution`); register(B, [{ raw: '[submodule "c"]\n\tpath = Constitution\n\turl = x\n' }]); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R47", why: "a quoted path with an escaped quote is decoded before matching (mutant P7)", oracle: "git",
    build: (B) => { repo(B); checkout(B, 'a"b/constitution', "ab"); writeTriad(`${B}/a"b/constitution`); register(B, [{ raw: '[submodule "c"]\n\tpath = "a\\"b/constitution"\n\turl = x\n' }]); mk(`${B}/a"b/src`); return { cwd: `${B}/a"b/src` } },
    expect: { kind: "legacy", root: 'a"b' },
  },
  {
    id: "R48", why: "a GIT_CEILING_DIRECTORIES entry with a trailing / still applies (mutant P8)", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/constitution`); mk(`${B}/a/b`); return { cwd: `${B}/a/b`, env: { GIT_CEILING_DIRECTORIES: `${B}/` } } },
    expect: { kind: "missing", root: "a/b" },
  },
  {
    id: "R49", why: "a section named [submodulefoo] is not a submodule section (mutant P9)", oracle: "git",
    build: (B) => { repo(B); repo(`${B}/constitution`); writeTriad(`${B}/constitution`); register(B, [{ raw: '[submodulefoo]\n\tpath = constitution\n' }]); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R50", why: "no git anchor: a nested clone with its own .git is not owned (mutant P10)", oracle: "git",
    build: (B) => { repo(`${B}/constitution`); writeTriad(`${B}/constitution`); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R51", why: "only the key path counts, not a key that ends in path such as xpath (mutant P12)", oracle: "git",
    build: (B) => { repo(B); repo(`${B}/constitution`); writeTriad(`${B}/constitution`); register(B, [{ raw: '[submodule "c"]\n\txpath = constitution\n\turl = x\n' }]); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "missing", root: "." },
  },
  // --- rows adopted from the surviving reviewer mutants of review r1 (Q13, Q2, Q11, Q19, Q3, Q4, Q14) ---
  {
    id: "R52", why: "an UNREGISTERED submodule-style checkout (its .git is a FILE) is not owned (reviewer mutant Q13)", oracle: "git",
    build: (B) => { repo(B); checkout(B, "submodules/constitution"); writeTriad(`${B}/submodules/constitution`); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R53", why: "a registered path that is only a string SUFFIX of the binding path does not own it (reviewer mutant Q2)", oracle: "git",
    build: (B) => { repo(B); repo(`${B}/submodules/constitution`); writeTriad(`${B}/submodules/constitution`); register(B, [{ raw: '[submodule "c"]\n\tpath = constitution\n\turl = x\n' }]); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R54", why: "a canon-like root holding an UNOWNED constitution/ clone is not self: the self veto reads the raw triad, not ownership (reviewer mutant Q11)", oracle: "git",
    build: (B) => { repo(B); writeTriad(B); repo(`${B}/constitution`); writeTriad(`${B}/constitution`); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R55", why: "a ceiling that is the cwd's immediate parent ends the search even with an anchor above it (reviewer mutant Q19)", oracle: "git",
    build: (B) => { repo(B); checkout(B, "submodules/constitution"); writeTriad(`${B}/submodules/constitution`); register(B, ["submodules/constitution"]); mk(`${B}/src/a`); return { cwd: `${B}/src/a`, env: { GIT_CEILING_DIRECTORIES: `${B}/src` } } },
    expect: { kind: "missing", root: "src/a" },
  },
  {
    id: "R56", why: "a path key in a non-submodule section AFTER a submodule section does not register (reviewer mutant Q3)", oracle: "git",
    build: (B) => { repo(B); repo(`${B}/submodules/constitution`); writeTriad(`${B}/submodules/constitution`); register(B, [{ raw: '[submodule "a"]\n\tpath = a\n\turl = x\n[foo]\n\tpath = submodules/constitution\n' }]); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R57", why: "a ; inline comment ends an unquoted path value (reviewer mutant Q4)", oracle: "git",
    build: (B) => { repo(B); checkout(B, "submodules/constitution"); writeTriad(`${B}/submodules/constitution`); register(B, [{ raw: '[submodule "c"]\n\tpath = submodules/constitution;note\n\turl = x\n' }]); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "submodule", root: "." },
  },
  {
    id: "R58", why: "a registered path with trailing slashes maps to nothing (git keeps them; review r3 supersedes Q14)", oracle: "git",
    build: (B) => { repo(B); checkout(B, "submodules/constitution"); writeTriad(`${B}/submodules/constitution`); register(B, [{ raw: '[submodule "c"]\n\tpath = submodules/constitution//\n\turl = x\n' }]); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "missing", root: "." },
  },
  // --- review r1 F1: a binding reached through a symlink ---
  {
    id: "R59", why: "an unregistered submodules/constitution SYMLINK to an outside directory without .git is not owned (review r1 F1)", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}-ext`); mk(`${B}/submodules`); fs.symlinkSync(`${B}-ext`, `${B}/submodules/constitution`); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R60", why: "a submodules/constitution symlink to a directory INSIDE the work tree is vendored, owned (F1 over-strict guard)", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/vendor/canon`); mk(`${B}/submodules`); fs.symlinkSync("../vendor/canon", `${B}/submodules/constitution`); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "submodule", root: "." },
  },
  {
    id: "R61", why: "a legacy constitution/ symlink to an outside directory without .git is not owned (review r1 F1)", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}-ext2`); fs.symlinkSync(`${B}-ext2`, `${B}/constitution`); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R62", why: "a binding ABOVE the anchor that symlinks INTO the anchor's work tree is never considered (keeps mutant O7 killable after F1)", oracle: "git",
    build: (B) => { repo(B); repo(`${B}/inner`); writeTriad(`${B}/inner/canon`, { index: false }); mk(`${B}/submodules`); fs.symlinkSync(`${B}/inner/canon`, `${B}/submodules/constitution`); mk(`${B}/inner/src`); return { cwd: `${B}/inner/src` } },
    expect: { kind: "missing", root: "inner" },
  },
  {
    id: "R31", why: ".gitmodules with a quoted path value", oracle: "git",
    build: (B) => { repo(B); checkout(B, "svc/submodules/constitution"); writeTriad(`${B}/svc/submodules/constitution`); register(B, [{ raw: '[submodule "c"]\n\tpath = "svc/submodules/constitution"\n\turl = x\n' }]); mk(`${B}/svc/src`); return { cwd: `${B}/svc/src` } },
    expect: { kind: "submodule", root: "svc" },
  },
  {
    id: "R32", why: ".gitmodules with CRLF line ends", oracle: "git",
    build: (B) => { repo(B); checkout(B, "svc/submodules/constitution"); writeTriad(`${B}/svc/submodules/constitution`); register(B, ["svc/submodules/constitution"], { crlf: true }); mk(`${B}/svc/src`); return { cwd: `${B}/svc/src` } },
    expect: { kind: "submodule", root: "svc" },
  },
  {
    id: "R33", why: ".gitmodules with comments, a capitalised key and an inline comment", oracle: "git",
    build: (B) => { repo(B); checkout(B, "svc/submodules/constitution"); writeTriad(`${B}/svc/submodules/constitution`); register(B, [{ raw: '# header comment\n; another\n[Submodule "c"]\n\tPath = svc/submodules/constitution  # inline\n\turl = x\n' }]); mk(`${B}/svc/src`); return { cwd: `${B}/svc/src` } },
    expect: { kind: "submodule", root: "svc" },
  },
  {
    id: "R34", why: "path key outside a [submodule] section does not register", oracle: "git",
    build: (B) => { repo(B); checkout(B, "svc/submodules/constitution"); writeTriad(`${B}/svc/submodules/constitution`); register(B, [{ raw: '[core]\n\tpath = svc/submodules/constitution\n' }]); mk(`${B}/svc/src`); return { cwd: `${B}/svc/src` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R35", why: "commented-out registration line does not register", oracle: "git",
    build: (B) => { repo(B); checkout(B, "svc/submodules/constitution"); writeTriad(`${B}/svc/submodules/constitution`); register(B, [{ raw: '[submodule "c"]\n#\tpath = svc/submodules/constitution\n\turl = x\n' }]); mk(`${B}/svc/src`); return { cwd: `${B}/svc/src` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R36", why: "unreadable .gitmodules => not registered (fail toward missing)", oracle: "git",
    build: (B) => { repo(B); checkout(B, "svc/submodules/constitution"); writeTriad(`${B}/svc/submodules/constitution`); register(B, ["svc/submodules/constitution"]); fs.chmodSync(`${B}/.gitmodules`, 0o000); mk(`${B}/svc/src`); return { cwd: `${B}/svc/src` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R37", why: "GIT_CEILING_DIRECTORIES at the repository root: no anchor, root = cwd", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/constitution`); mk(`${B}/a/b`); return { cwd: `${B}/a/b`, env: { GIT_CEILING_DIRECTORIES: B } } },
    expect: { kind: "missing", root: "a/b" },
  },
  {
    id: "R38", why: "GIT_CEILING_DIRECTORIES equal to the cwd is ignored (not a proper ancestor)", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/constitution`); mk(`${B}/a`); return { cwd: `${B}/a`, env: { GIT_CEILING_DIRECTORIES: `${B}/a` } } },
    expect: { kind: "legacy", root: "." },
  },
  {
    id: "R39", why: "GIT_CEILING_DIRECTORIES list with an empty and a relative entry; the absolute entry below the anchor applies", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/constitution`); mk(`${B}/a/b/c`); return { cwd: `${B}/a/b/c`, env: { GIT_CEILING_DIRECTORIES: `relative/dir::${B}/a` } } },
    expect: { kind: "missing", root: "a/b/c" },
  },
  {
    id: "R40", why: "a .git FILE whose gitdir target is gone still anchors (Pi parity)", oracle: "git-refuses",
    refuses: "git exits 'fatal: not a git repository: <gitdir>' for a dangling .git file; Pi 1.8.0 findGitRepoRoot counts any existing .git entry",
    build: (B) => { repo(B); writeTriad(`${B}/constitution`); mk(`${B}/sub/x`); fs.writeFileSync(`${B}/sub/.git`, "gitdir: /nonexistent-gitdir-for-test\n"); return { cwd: `${B}/sub/x` } },
    expect: { kind: "missing", root: "sub" },
  },
  {
    id: "R41", why: "a trailing slash in the registered path is not git's path: git maps svc/submodules/constitution/ to nothing (review r3, measured)", oracle: "git",
    build: (B) => { repo(B); checkout(B, "svc/submodules/constitution"); writeTriad(`${B}/svc/submodules/constitution`); register(B, [{ raw: '[submodule "c"]\n\tpath = svc/submodules/constitution/\n\turl = x\n' }]); mk(`${B}/svc/src`); return { cwd: `${B}/svc/src` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R42", why: "partial triad at a binding path is not a binding", oracle: "git",
    build: (B) => { repo(B); mk(`${B}/constitution`); fs.writeFileSync(`${B}/constitution/Constitution.md`, "x\n"); fs.writeFileSync(`${B}/constitution/CLAUDE.md`, "x\n"); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "missing", root: "." },
  },
  // ---- review r2 class: "a binding whose ownership differs from what git itself says
  // is wrongly reported bound" (SPEC 5.3.3 item 5). Every row is judged by git. ----
  {
    id: "R63", why: "nested UNREGISTERED repository named submodules/ holding a vendored constitution is not owned (r2 G1/L1)", oracle: "git",
    build: (B) => { repo(B); repo(`${B}/submodules`); writeTriad(`${B}/submodules/constitution`, { index: false }); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R64", why: "D9 transitive ownership: a constitution vendored inside a REGISTERED submodule is not owned by the anchor (default, pending operator decision)", oracle: "git",
    build: (B) => { repo(B); checkout(B, "submodules"); writeTriad(`${B}/submodules/constitution`, { index: false }); register(B, ["submodules"]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R65", why: "constitution/ symlink into a SUBDIRECTORY of a nested unregistered clone is not owned (r2 L2)", oracle: "git",
    build: (B) => { repo(B); repo(`${B}/clone`); writeTriad(`${B}/clone/canon`, { index: false }); fs.symlinkSync("clone/canon", `${B}/constitution`); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R66", why: "a bare [submodule] section (no name) registers nothing (git: key submodule.path) (r2 L3)", oracle: "git",
    build: (B) => { repo(B); checkout(B, "constitution"); writeTriad(`${B}/constitution`, { index: false }); register(B, [{ raw: "[submodule]\n\tpath = constitution\n\turl = x\n" }]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R67", why: "the deprecated dotted section [submodule.constitution] registers (git accepts it) (r2 L3b)", oracle: "git",
    build: (B) => { repo(B); checkout(B, "constitution"); writeTriad(`${B}/constitution`, { index: false }); register(B, [{ raw: "[submodule.constitution]\n\tpath = constitution\n\turl = x\n" }]); return { cwd: B } },
    expect: { kind: "legacy", root: "." },
  },
  {
    id: "R68", why: "a syntax error anywhere in .gitmodules rejects the WHOLE file, valid registrations included (r2 L13)", oracle: "git",
    build: (B) => { repo(B); checkout(B, "constitution"); writeTriad(`${B}/constitution`, { index: false }); register(B, [{ raw: '[submodule "constitution"]\n\tpath = constitution\n\turl = x\n[submodule "other"]\n\tpath = "unterminated\n' }]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R69", why: "a backslash-newline continuation joins the value (r2 L14)", oracle: "git",
    build: (B) => { repo(B); checkout(B, "submodules/constitution"); writeTriad(`${B}/submodules/constitution`, { index: false }); register(B, [{ raw: '[submodule "c"]\n\tpath = submod\\\nules/constitution\n\turl = x\n' }]); return { cwd: B } },
    expect: { kind: "submodule", root: "." },
  },
  {
    id: "R70", why: 'quoted segments concatenate: path = "constitution"x is constitutionx (r2 quote_concat)', oracle: "git",
    build: (B) => { repo(B); checkout(B, "constitution"); writeTriad(`${B}/constitution`, { index: false }); register(B, [{ raw: '[submodule "c"]\n\tpath = "constitution"x\n\turl = x\n' }]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R71", why: 'text after a closing quote is part of the value: path = "constitution" x (r2 quote_space_tail)', oracle: "git",
    build: (B) => { repo(B); checkout(B, "constitution"); writeTriad(`${B}/constitution`, { index: false }); register(B, [{ raw: '[submodule "c"]\n\tpath = "constitution" x\n\turl = x\n' }]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R72", why: 'a comment after a closing quote ends the value: path = "constitution" ; c (r2 V2)', oracle: "git",
    build: (B) => { repo(B); checkout(B, "constitution"); writeTriad(`${B}/constitution`, { index: false }); register(B, [{ raw: '[submodule "c"]\n\tpath = "constitution" ; c\n\turl = x\n' }]); return { cwd: B } },
    expect: { kind: "legacy", root: "." },
  },
  {
    id: "R73", why: "a leading space inside the section bracket is a git syntax error: [ submodule \"c\"] registers nothing", oracle: "git",
    build: (B) => { repo(B); checkout(B, "constitution"); writeTriad(`${B}/constitution`, { index: false }); register(B, [{ raw: '[ submodule "c"]\n\tpath = constitution\n\turl = x\n' }]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R74", why: "a REGISTERED binding without its own .git that is a symlink to an OUTSIDE directory is not owned (r2 L4, V3)", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}-ext3`, { index: false }); fs.symlinkSync(`${B}-ext3`, `${B}/constitution`); register(B, ["constitution"]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R75", why: "a triad member that is a DIRECTORY (CLAUDE.md/) is no triad (r2 L8, V4)", oracle: "git",
    build: (B) => { repo(B); mk(`${B}/constitution/CLAUDE.md`); fs.writeFileSync(`${B}/constitution/Constitution.md`, "x\n"); fs.writeFileSync(`${B}/constitution/AGENTS.md`, "x\n"); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R76", why: "no anchor: submodules/constitution symlink to a directory inside the binder but outside submodules/ is vendored (r2 L11b, V1)", oracle: "git",
    build: (B) => { writeTriad(`${B}/shared/canon`, { index: false }); mk(`${B}/submodules`); fs.symlinkSync("../shared/canon", `${B}/submodules/constitution`); return { cwd: B } },
    expect: { kind: "submodule", root: "." },
  },
  {
    id: "R77", why: "monorepo: app/constitution symlink to a directory inside the anchor's work tree but outside the binder is vendored (r2 V6)", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/shared/canon`, { index: false }); mk(`${B}/app/src`); fs.symlinkSync("../shared/canon", `${B}/app/constitution`); return { cwd: `${B}/app/src` } },
    expect: { kind: "legacy", root: "app" },
  },
  {
    id: "R78", why: "a dangling .git SYMLINK is no .git entry: the anchor is the repository above (Pi 1.8.0 existsSync and git) (r2 V8/G10)", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/constitution`, { index: false }); mk(`${B}/proj`); fs.symlinkSync("/nonexistent-git-for-test", `${B}/proj/.git`); return { cwd: `${B}/proj` } },
    expect: { kind: "legacy", root: "." },
  },
  {
    id: "R79", why: "a ceiling between the binding and the anchor: git sees no work tree from the binding, not owned", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/constitution`, { index: false }); return { cwd: B, env: { GIT_CEILING_DIRECTORIES: B } } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R80", why: "a binding whose real path is inside the anchor's .git directory is no work-tree content", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/.git/canon-copy`, { index: false }); fs.symlinkSync(".git/canon-copy", `${B}/constitution`); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R81", why: "a constitution/ symlink to a REGISTERED checkout is owned: registration is read at the PHYSICAL path", oracle: "git",
    build: (B) => { repo(B); checkout(B, "vendor/canon"); writeTriad(`${B}/vendor/canon`, { index: false }); register(B, ["vendor/canon"]); fs.symlinkSync("vendor/canon", `${B}/constitution`); return { cwd: B } },
    expect: { kind: "legacy", root: "." },
  },
  {
    id: "R82", why: "a REGISTERED constitution/ symlink to an UNREGISTERED nested repository is not owned (lexical registration is not git's)", oracle: "git",
    build: (B) => { repo(B); checkout(B, "vendor/canon"); writeTriad(`${B}/vendor/canon`, { index: false }); register(B, ["constitution"]); fs.symlinkSync("vendor/canon", `${B}/constitution`); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R83", why: "a registered checkout inside an UNREGISTERED nested repository is not owned (its nearest holder above is not the anchor)", oracle: "git",
    build: (B) => { repo(B); repo(`${B}/submodules`); checkout(B, "submodules/constitution", "sc"); writeTriad(`${B}/submodules/constitution`, { index: false }); register(B, ["submodules/constitution"]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R84", why: "an EMPTY .git directory at a vendored binding is no repository for git: the binding is the anchor's work tree, owned (review r3 F2 retires the old divergence)", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/constitution`, { index: false }); mk(`${B}/constitution/.git`); return { cwd: B } },
    expect: { kind: "legacy", root: "." },
  },
  {
    id: "R85", why: "a dangling .git symlink inside an unregistered binding is no .git entry: vendored, owned (r2 L9, git and Pi parity)", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/constitution`, { index: false }); fs.symlinkSync("/nonexistent-git-for-test", `${B}/constitution/.git`); return { cwd: B } },
    expect: { kind: "legacy", root: "." },
  },
  {
    id: "R86", why: "a UTF-8 BOM and a key on the section header line are valid git config", oracle: "git",
    build: (B) => { repo(B); checkout(B, "constitution"); writeTriad(`${B}/constitution`, { index: false }); register(B, [{ raw: '﻿[submodule "c"] path = constitution\n\turl = x\n' }]); return { cwd: B } },
    expect: { kind: "legacy", root: "." },
  },
  {
    id: "R87", why: "an unknown escape (\\q) is a git syntax error: the whole file registers nothing", oracle: "git",
    build: (B) => { repo(B); checkout(B, "constitution"); writeTriad(`${B}/constitution`, { index: false }); register(B, [{ raw: '[submodule "c"]\n\tpath = constitution\n\turl = x\\q\n' }]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R88", why: "a constitution/ symlink to the anchor itself (constitution -> .) is no binding: its physical path is the anchor, not below it", oracle: "git",
    build: (B) => { repo(B); writeTriad(B, { index: false }); fs.symlinkSync(".", `${B}/constitution`); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "R89", why: "self fallback: a dangling .git symlink at a non-git canon copy is no .git entry (Pi existsSync and git parity), so the root is no git root: missing, not self (round 3)", oracle: "git",
    build: (B) => { writeTriad(B); fs.symlinkSync("/nonexistent-git-for-test", `${B}/.git`); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  // ---- review r3 class (round 4, structural): "the code's idea of which repository holds a
  // path, and of what that repository registers, differs from git's facts". Every row is
  // judged by git; the safe direction of a declared divergence is a false missing only. ----
  // F1 / N1: an embedded BARE repository is no work tree for git.
  {
    id: "N1a", why: "a constitution/ symlink into an embedded BARE repository inside the work tree is not owned (review r3 F1/N1a)", oracle: "git",
    build: (B) => { repo(B); bare(`${B}/mirror.git`); writeTriad(`${B}/mirror.git/canon`, { index: false }); fs.symlinkSync("mirror.git/canon", `${B}/constitution`); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "N1b", why: "a binding vendored directly inside an embedded bare repository, cwd below it (review r3 N1b)", oracle: "git-refuses",
    refuses: "git (implicit bare repositories allowed) says 'this operation must be run in a work tree'; the Pi anchor is the work tree above, and nothing inside the bare repository is owned",
    build: (B) => { repo(B); bare(`${B}/vendor/mirror.git`); writeTriad(`${B}/vendor/mirror.git/constitution`, { index: false }); mk(`${B}/vendor/mirror.git/src`); return { cwd: `${B}/vendor/mirror.git/src` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "N1c", why: "submodules/ is itself an embedded bare repository holding a vendored constitution/ (review r3 N1c: it also forged the audit HEAD)", oracle: "git",
    build: (B) => { repo(B); bare(`${B}/submodules`); writeTriad(`${B}/submodules/constitution`, { index: false }); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  // F2 / N2: a .git entry at the Pi anchor that git does not use as a repository.
  // (danglingSymlink is no Pi anchor at all: it is the R84 / dangling-symlink rows above.)
  ...Object.entries(INVALID_GIT).filter(([form]) => form !== "danglingSymlink").map(([form, f]) => ({
    id: `N2-${form}`, why: `a ${form} .git at the Pi anchor sub/: its sub/.gitmodules is no repository's registration (review r3 F2/N2a, N2b)`,
    oracle: f.git === "skips" ? "git" : "git-refuses",
    ...(f.git === "skips"
      ? { divergence: { class: "pi-anchor-not-git-anchor", kind: "missing", root: "." } }
      : { refuses: "git will not use this .git ('not a git repository: <gitdir>' / 'invalid gitfile format'); the Pi anchor sub/ is no git repository root, so nothing it holds is owned" }),
    build: (B) => { repo(B); repo(`${B}/sub/constitution`); writeTriad(`${B}/sub/constitution`, { index: false }); register(`${B}/sub`, ["constitution"]); f.make(`${B}/sub`, B); return { cwd: `${B}/sub` } },
    expect: { kind: "missing", root: "sub" },
  })),
  {
    id: "N2c", why: "no repository anywhere, an empty .git at sub/ that registers a clone: nothing is owned (review r3 N2c)", oracle: "git",
    divergence: { class: "pi-anchor-not-git-anchor", kind: "missing", root: "sub/src" },
    build: (B) => { repo(`${B}/sub/constitution`); writeTriad(`${B}/sub/constitution`, { index: false }); register(`${B}/sub`, ["constitution"]); mk(`${B}/sub/.git`); mk(`${B}/sub/src`); return { cwd: `${B}/sub/src` } },
    expect: { kind: "missing", root: "sub" },
  },
  {
    id: "N2d", why: "an empty .git at sub/ stops the Pi walk below a vendored binding git sees (declared safe divergence, review r3 N2d)", oracle: "git",
    divergence: { class: "pi-anchor-not-git-anchor", kind: "legacy", root: "." },
    build: (B) => { repo(B); writeTriad(`${B}/constitution`, { index: false }); mk(`${B}/sub/.git`); return { cwd: `${B}/sub` } },
    expect: { kind: "missing", root: "sub" },
  },
  {
    id: "N2e", why: "an empty .git at sub/; sub/constitution symlinks to a clone registered by its physical path in sub/.gitmodules (review r3 N2e)", oracle: "git",
    divergence: { class: "pi-anchor-not-git-anchor", kind: "missing", root: "." },
    build: (B) => { repo(B); repo(`${B}/sub/vend/canon`); writeTriad(`${B}/sub/vend/canon`, { index: false }); register(`${B}/sub`, ["vend/canon"]); fs.symlinkSync("vend/canon", `${B}/sub/constitution`); mk(`${B}/sub/.git`); return { cwd: `${B}/sub` } },
    expect: { kind: "missing", root: "sub" },
  },
  // F8: a registration is git's only with a gitlink in the anchor's index.
  {
    id: "F8", why: "a .gitmodules entry for a nested clone with NO gitlink in the index registers nothing (review r3 F8)", oracle: "git",
    build: (B) => { repo(B); checkout(B, "constitution", "c", { gitlink: false }); writeTriad(`${B}/constitution`, { index: false }); register(B, ["constitution"]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  // F3, F9 and the measured registration semantics of git 2.53.0 (submodule-config.c).
  ...[
    ["N3", 'a NUL in the subsection name: git truncates the key to submodule.c, no registration (review r3 F3)', '[submodule "c\0x"]\n\tpath = constitution\n\turl = x\n', "missing"],
    ["N3t", "a NUL after a.path in the subsection: git truncates the key to submodule.a.path, so the url value maps", '[submodule "a.path\0zz"]\n\turl = constitution\n', "legacy"],
    ["N3b", "a NUL in the value: git truncates the value at the NUL (review r3 N3b)", '[submodule "c"]\n\tpath = constitution\0junk\n\turl = x\n', "legacy"],
    ["F9a", "a name with a .. component is ignored by git (review r3 F9)", '[submodule "../evil"]\n\tpath = constitution\n\turl = x\n', "missing"],
    ["F9b", "a name with a .. component between backslashes is ignored by git", '[submodule "a\\\\..\\\\b"]\n\tpath = constitution\n\turl = x\n', "missing"],
    ["F9c", "a name ending in a /.. component is ignored by git", '[submodule "a/.."]\n\tpath = constitution\n\turl = x\n', "missing"],
    ["F9d", "a..b holds no .. component: the name is valid", '[submodule "a..b"]\n\tpath = constitution\n\turl = x\n', "legacy"],
    ["F9e", "an empty name is ignored by git", '[submodule ""]\n\tpath = constitution\n\turl = x\n', "missing"],
    ["DOT", "path = ./constitution maps nothing (reviewer mutant R3-DOT)", '[submodule "c"]\n\tpath = ./constitution\n\turl = x\n', "missing"],
    ["VT", "a \\v before the value is part of the value: maps nothing (reviewer mutant R3-VT)", '[submodule "c"]\n\tpath = \vconstitution\n\turl = x\n', "missing"],
    ["FF", "a \\f before the value is part of the value: maps nothing", '[submodule "c"]\n\tpath = \fconstitution\n\turl = x\n', "missing"],
    ["US", "an underscore in a section name is a git syntax error: the whole file registers nothing (reviewer mutant R3-US)", '[submodule "c"]\n\tpath = constitution\n\turl = x\n[submodule.a_b]\n', "missing"],
    ["LW1", "the last path value of a name wins", '[submodule "c"]\n\tpath = constitution\n\tpath = x\n\turl = x\n', "missing"],
    ["LW2", "the last path value of a name wins (reversed)", '[submodule "c"]\n\tpath = x\n\tpath = constitution\n\turl = x\n', "legacy"],
    ["QK1", "git's path cache: b's second path removes the path b took over from a", '[submodule "a"]\n\tpath = constitution\n\turl = x\n[submodule "b"]\n\tpath = constitution\n\tpath = y\n\turl = x\n', "missing"],
    ["QK2", "git's path cache: b moves to constitution last, so it maps", '[submodule "a"]\n\tpath = constitution\n\turl = x\n[submodule "b"]\n\tpath = y\n\tpath = constitution\n\turl = x\n', "legacy"],
    ["DASH", "a path value starting with - is ignored and does not undo the earlier one", '[submodule "c"]\n\tpath = constitution\n\tpath = -x\n\turl = x\n', "legacy"],
    ["DIE1", "a valueless url anywhere fails git's whole read", '[submodule "c"]\n\tpath = constitution\n\turl = x\n[submodule "d"]\n\turl\n', "missing"],
    ["DIE2", "an invalid update value fails git's whole read", '[submodule "c"]\n\tpath = constitution\n\turl = x\n\tupdate = zz\n', "missing"],
    ["DIE3", "update values are case-sensitive: Checkout fails git's whole read", '[submodule "c"]\n\tpath = constitution\n\turl = x\n\tupdate = Checkout\n', "missing"],
    ["DIE4", "an invalid shallow value fails git's whole read", '[submodule "c"]\n\tpath = constitution\n\turl = x\n\tshallow = zz\n', "missing"],
    ["DIE5", "an invalid fetchRecurseSubmodules value fails git's whole read", '[submodule "c"]\n\tpath = constitution\n\turl = x\n\tfetchRecurseSubmodules = zz\n', "missing"],
    ["IGN", "an unknown ignore value is only a git warning: the path still maps", '[submodule "c"]\n\tpath = constitution\n\turl = x\n\tignore = zz\n', "legacy"],
    ["CASE2", "quoted subsection names are case-sensitive: \"a\" and \"A\" are two submodules, so A's path does not move a's (reviewer mutant RV4, probe p8)", '[submodule "a"]\n\tpath = constitution\n\turl = x\n[submodule "A"]\n\tpath = y\n\turl = x\n', "legacy"],
  ].map(([id, why, raw, kind]) => ({
    id, why, oracle: "git",
    build: (B) => { repo(B); checkout(B, "constitution"); writeTriad(`${B}/constitution`, { index: false }); register(B, [{ raw }]); return { cwd: B } },
    expect: { kind, root: "." },
  })),
  {
    id: "IDX", why: ".gitmodules only in the index (absent from the work tree): git reads it, the contract reads the work-tree file only (declared safe divergence)", oracle: "git",
    divergence: { class: "gitmodules-not-in-work-tree", kind: "legacy", root: "." },
    build: (B) => { repo(B); checkout(B, "constitution"); writeTriad(`${B}/constitution`, { index: false }); register(B, ["constitution"]); git(["-C", B, "add", ".gitmodules"]); fs.unlinkSync(`${B}/.gitmodules`); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  // core.worktree: the same top with another git directory is not the anchor repository.
  {
    id: "CW", why: "a registered checkout whose core.worktree points at the anchor is not owned: same top, another git directory", oracle: "git",
    build: (B) => { repo(B); checkout(B, "constitution", "c"); writeTriad(`${B}/constitution`, { index: false }); register(B, ["constitution"]); git(["-C", `${B}/constitution`, "config", "core.worktree", B]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  // The same with NO gitlink at the binding's path (review r5: since NEW-C the gitlink of CW
  // alone makes a slot, so CW no longer shows that the git-directory compare is needed; these
  // rows keep mutant OW-GITDIR killed): only the git directory tells the two apart.
  ...[
    ["CW2", true, "a checkout with no gitlink, mapped in .gitmodules, whose core.worktree points at the anchor is not owned: same top, another git directory, no submodule slot (mutant OW-GITDIR)"],
    ["CW3", false, "an unregistered repository whose core.worktree points at the anchor is not owned: same top, another git directory, no submodule slot (mutant OW-GITDIR)"],
  ].map(([id, mapped, why]) => ({
    id, why, oracle: "git",
    build: (B) => { repo(B); checkout(B, "constitution", "c", { gitlink: false }); writeTriad(`${B}/constitution`, { index: false }); if (mapped) register(B, ["constitution"]); git(["-C", `${B}/constitution`, "config", "core.worktree", B]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  })),
  // core.worktree in the binding's parent: git names the anchor's work tree from there, but
  // through another git directory, so the anchor repository does not register the binding.
  {
    id: "CWP", why: "the binding's parent is a repository whose core.worktree is the anchor: same top, another git directory (round-4 survivor OW-PARENT-GITDIR)", oracle: "git",
    build: (B) => { repo(B); checkout(B, "submodules/constitution", "c"); writeTriad(`${B}/submodules/constitution`, { index: false }); register(B, ["submodules/constitution"]); repo(`${B}/submodules`); git(["-C", `${B}/submodules`, "config", "core.worktree", B]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  // The index entry at the binding path must be a gitlink (mode 160000): any other mode is
  // not a submodule for git, whatever .gitmodules says.
  ...[
    ["GLM1", "100644", "a regular-file index entry at the registered path is not a gitlink: nothing is registered (round-4 survivor OW-GITLINK-MODE)"],
    ["GLM2", "120000", "a symlink index entry at the registered path is not a gitlink: nothing is registered"],
  ].map(([id, mode, why]) => ({
    id, why, oracle: "git",
    build: (B) => { repo(B); checkout(B, "constitution", "c", { gitlink: false }); writeTriad(`${B}/constitution`, { index: false }); register(B, ["constitution"]); fs.writeFileSync(`${B}/blob`, "x\n"); const sha = git(["-C", B, "hash-object", "-w", "blob"]).trim(); fs.unlinkSync(`${B}/blob`); git(["-C", B, "update-index", "--add", "--cacheinfo", `${mode},${sha},constitution`]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  })),
  // Only the MODE field makes a gitlink: a regular-file entry whose PATH holds the text
  // "160000 " is no gitlink (reviewer mutant RV11, `160000 ` accepted anywhere in the entry).
  {
    id: "GLM3", why: "a regular-file index entry at the registered path '160000 x/constitution' is not a gitlink although the entry holds '160000 ' (reviewer mutant RV11)", oracle: "git",
    build: (B) => { const rel = "160000 x/constitution"; repo(B); checkout(B, rel, "c", { gitlink: false }); writeTriad(`${B}/${rel}`, { index: false }); register(B, [rel]); fs.writeFileSync(`${B}/blob`, "x\n"); const sha = git(["-C", B, "hash-object", "-w", "blob"]).trim(); fs.unlinkSync(`${B}/blob`); git(["-C", B, "update-index", "--add", "--cacheinfo", `100644,${sha},${rel}`]); return { cwd: `${B}/160000 x` } },
    expect: { kind: "missing", root: "." },
  },
  // review r5 NEW-B (probe p1): an index entry's path is everything after its FIRST tab and is
  // compared exactly. A gitlink at "<rel>/x<TAB><rel>" ends in a tab and the binding path but
  // is no gitlink at <rel>; .gitmodules maps both paths. Reviewer mutants RV1 (the tab and
  // path anywhere in the entry) and the original `endsWith` both bind here.
  ...[
    ["TAB1", "constitution"],
    ["TAB2", "submodules/constitution"],
  ].map(([id, rel]) => ({
    id, why: `a nested clone at ${rel} with a gitlink only at '${rel}/x<TAB>${rel}' is not registered (review r5 NEW-B, p1; reviewer mutant RV1)`, oracle: "git",
    build: (B) => { repo(B); checkout(B, rel, "c", { gitlink: false }); writeTriad(`${B}/${rel}`, { index: false }); gitlinkOnly(B, `${rel}/x\t${rel}`); register(B, [{ raw: `[submodule "c"]\n\tpath = ${rel}\n\turl = x\n[submodule "d"]\n\tpath = "${rel}/x\\t${rel}"\n\turl = y\n` }]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  })),
  {
    id: "TAB3", why: "a vendored constitution/ with a gitlink at 'constitution/x<TAB>constitution' below it: that gitlink is no submodule slot at constitution/, the binding is the anchor's content (review r5 NEW-B with NEW-C)", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/constitution`, { index: false }); gitlinkOnly(B, "constitution/x\tconstitution"); register(B, [{ raw: '[submodule "d"]\n\tpath = "constitution/x\\tconstitution"\n\turl = y\n' }]); return { cwd: B } },
    expect: { kind: "legacy", root: "." },
  },
  // review r5 NEW-C (probes p9, p9b): a gitlink in the anchor's index at the binding path or
  // at a directory between the anchor and the binding makes that path a submodule slot for
  // git ("is in submodule '<slot>'"), checked out or not. A plain triad planted there is not
  // the anchor's content. With the slot checked out (R64, D9) the binding was already refused.
  ...[
    ["SLOT1", "constitution", false],
    ["SLOT2", "constitution", true],
    ["SLOT3", "submodules/constitution", false],
    ["SLOT4", "submodules/constitution", true],
  ].map(([id, rel, mapped]) => ({
    id, why: `a plain triad at ${rel} where the anchor's index holds a gitlink (an uninitialised submodule slot${mapped ? ", mapped in .gitmodules" : ", no mapping"}) is not owned (review r5 NEW-C, p9)`, oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/${rel}`, { index: false }); gitlinkOnly(B, rel); if (mapped) register(B, [rel]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  })),
  {
    id: "SLOT5", why: "D9 with the holder NOT checked out: submodules/ is a gitlink + mapping only and a triad is planted at submodules/constitution: not owned (review r5 NEW-C, p9b; checked-out control R64)", oracle: "git",
    build: (B) => { repo(B); gitlinkOnly(B, "submodules"); register(B, ["submodules"]); writeTriad(`${B}/submodules/constitution`, { index: false }); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "SLOT6", why: "the binder app/ is itself an uninitialised submodule slot (gitlink + mapping): app/submodules/constitution is not owned, two levels below the slot (review r5 NEW-C)", oracle: "git",
    build: (B) => { repo(B); gitlinkOnly(B, "app"); register(B, ["app"]); writeTriad(`${B}/app/submodules/constitution`, { index: false }); mk(`${B}/app/src`); return { cwd: `${B}/app/src` } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "SLOT7", why: "a gitlink BELOW a vendored constitution/ (constitution/inner) is no slot at constitution/: the binding is the anchor's content (review r5 NEW-C, exact slot compare)", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/constitution`, { index: false }); gitlinkOnly(B, "constitution/inner"); register(B, ["constitution/inner"]); return { cwd: B } },
    expect: { kind: "legacy", root: "." },
  },
  // review r5 NEW-C, absorbed anchor: the anchor is a submodule-style checkout whose git
  // directory sets core.worktree to it. A binding whose .git (a gitfile, or a symlink) names
  // that same git directory gets git's answer "top = the anchor, same git directory" from
  // inside it, so only the slot check tells it from vendored content.
  ...[
    ["ABS1", "gitfile"],
    ["ABS2", "symlink"],
  ].map(([id, form]) => ({
    id, why: `absorbed anchor; constitution/.git is a ${form} naming the anchor's git directory; gitlink + mapping at constitution: inside a submodule slot, not owned (review r5 NEW-C)`, oracle: "git",
    build: (B) => {
      mk(B)
      git(["init", "-q", "--separate-git-dir", `${B}-gd`, B])
      git(["--git-dir", `${B}-gd`, "config", "core.worktree", B])
      writeTriad(`${B}/constitution`, { index: false })
      if (form === "gitfile") fs.writeFileSync(`${B}/constitution/.git`, `gitdir: ${B}-gd\n`)
      else fs.symlinkSync(`${B}-gd`, `${B}/constitution/.git`)
      gitlinkOnly(B, "constitution")
      register(B, ["constitution"])
      return { cwd: B }
    },
    expect: { kind: "missing", root: "." },
  })),
  // review r5 NEW-E (probe p11): ownership asks git about the binding's PHYSICAL parent. Here
  // constitution/ -> inner/x, inner/ is a nested repository and inner/x a clone the anchor's
  // index holds a crafted gitlink (+ mapping) for. The physical parent inner/ is another
  // repository, so nothing is owned; the spelled parent would be the anchor (reviewer mutant RV3).
  {
    id: "PHY1", why: "a binding symlinked to a clone inside a NESTED repository is not owned even with a crafted gitlink + mapping at its physical path (review r5 NEW-E, p11; reviewer mutant RV3)", oracle: "git",
    build: (B) => { repo(B); repo(`${B}/inner`); repo(`${B}/inner/x`); writeTriad(`${B}/inner/x`, { index: false }); fs.symlinkSync("inner/x", `${B}/constitution`); gitlinkOnly(B, "inner/x"); register(B, ["inner/x"]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  },
  // A mapping counts only for the exact path: a mapped path that is a string prefix of the
  // binding path, its parent directory, or the path in another case registers nothing at the
  // binding (case: git init leaves core.ignorecase unset, so false, on a case-sensitive file
  // system; a case-insensitive one, where git sets it true, is not covered by this row).
  ...[
    ["PFX1", "submodules/c", "a mapped path that is a string prefix of the binding path registers nothing there (round-4 survivor P1')"],
    ["PFX2", "submodules", "a mapped parent directory of the binding path registers nothing there"],
    ["CASE1", "submodules/Constitution", "a mapped path that differs only in case registers nothing (git is case-sensitive here; round-4 survivor P2')"],
  ].map(([id, mapped, why]) => ({
    id, why, oracle: "git",
    build: (B) => { repo(B); checkout(B, "submodules/constitution", "c"); writeTriad(`${B}/submodules/constitution`, { index: false }); register(B, [{ raw: `[submodule "c"]\n\tpath = ${mapped}\n\turl = x\n` }]); return { cwd: B } },
    expect: { kind: "missing", root: "." },
  })),
  // Dubious ownership (stood in for by GIT_TEST_ASSUME_DIFFERENT_OWNER: the suite cannot chown).
  {
    id: "DUB1", why: "a repository git distrusts (dubious ownership) owns nothing", oracle: "git-refuses",
    refuses: "git: 'detected dubious ownership in repository'; the Pi anchor is that repository and nothing it holds is owned",
    build: (B) => { repo(B); writeTriad(`${B}/constitution`, { index: false }); return { cwd: B, env: { GIT_TEST_ASSUME_DIFFERENT_OWNER: "1" } } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "DUB2", why: "a canon copy in a repository git distrusts is not self (git does not say it is a work-tree root)", oracle: "git-refuses",
    refuses: "git: 'detected dubious ownership in repository'; the self test asks git and git gives no root",
    build: (B) => { repo(B); writeTriad(B); return { cwd: B, env: { GIT_TEST_ASSUME_DIFFERENT_OWNER: "1" } } },
    expect: { kind: "missing", root: "." },
  },
  // G8: an inherited GIT_DIR / GIT_WORK_TREE must not redirect the answer.
  {
    id: "G8a", why: "GIT_DIR/GIT_WORK_TREE naming another repository do not make a non-git canon copy self", oracle: "git",
    build: (B) => { writeTriad(B); repo(`${B}-other`); return { cwd: B, env: { GIT_DIR: `${B}-other/.git`, GIT_WORK_TREE: B } } },
    expect: { kind: "missing", root: "." },
  },
  {
    id: "G8b", why: "GIT_DIR/GIT_WORK_TREE naming another repository do not hide a vendored binding", oracle: "git",
    build: (B) => { repo(B); writeTriad(`${B}/constitution`, { index: false }); repo(`${B}-other2`); return { cwd: B, env: { GIT_DIR: `${B}-other2/.git`, GIT_WORK_TREE: `${B}-other2`, GIT_INDEX_FILE: `${B}-other2/.git/index` } } },
    expect: { kind: "legacy", root: "." },
  },
  // F14: the anchor reached through a symlinked parent. Since G3 (operator decision
  // 2026-12-08) the walk starts at the physical cwd, so the root is reported physically.
  {
    id: "SA1", why: "a vendored binding under an anchor reached through a symlinked parent (review r3 F14; physical root, G3)", oracle: "git",
    build: (B) => { repo(`${B}/real/P`); writeTriad(`${B}/real/P/constitution`, { index: false }); mk(`${B}/real/P/src`); fs.symlinkSync("real", `${B}/alias`); return { cwd: `${B}/alias/P/src` } },
    expect: { kind: "legacy", root: "real/P" },
  },
  {
    id: "SA2", why: "a registered submodule under an anchor reached through a symlinked parent (review r3 F14; physical root, G3)", oracle: "git",
    build: (B) => { repo(`${B}/real/P`); checkout(`${B}/real/P`, "submodules/constitution"); writeTriad(`${B}/real/P/submodules/constitution`, { index: false }); register(`${B}/real/P`, ["submodules/constitution"]); mk(`${B}/real/P/src`); fs.symlinkSync("real", `${B}/alias`); return { cwd: `${B}/alias/P/src` } },
    expect: { kind: "submodule", root: "real/P" },
  },
  // G3 (operator decision 2026-12-08, SPEC 5.3.4): the cwd is resolved to its physical
  // path before the walk, symlinks and `..` in order. Each row differs under a lexical walk.
  {
    id: "G3a", why: "a cwd reached through a link in a directory outside any repository binds the project the link points into", oracle: "git",
    build: (B) => { repo(`${B}/P`); writeTriad(`${B}/P/constitution`, { index: false }); mk(`${B}/P/src`); mk(`${B}/out`); fs.symlinkSync(`${B}/P/src`, `${B}/out/in`); return { cwd: `${B}/out/in` } },
    expect: { kind: "legacy", root: "P" },
  },
  {
    id: "G3b", why: "'..' after a symlink in the cwd is taken on the link's target, as chdir takes it", oracle: "git",
    build: (B) => { repo(`${B}/P`); writeTriad(`${B}/P/constitution`, { index: false }); mk(`${B}/P/src/deep`); mk(`${B}/out`); fs.symlinkSync(`${B}/P/src/deep`, `${B}/out/dl`); return { cwd: `${B}/out/dl/..` } },
    expect: { kind: "legacy", root: "P" },
  },
  {
    id: "G3c", why: "a cwd spelled through a bound project into ANOTHER repository is that repository (binds nothing)", oracle: "git",
    build: (B) => { repo(`${B}/A`); writeTriad(`${B}/A/constitution`, { index: false }); repo(`${B}/O`); mk(`${B}/O/sub/x`); fs.symlinkSync(`${B}/O/sub`, `${B}/A/link`); return { cwd: `${B}/A/link/x` } },
    expect: { kind: "missing", root: "O" },
  },
  {
    id: "G3d", why: "a dangling-symlink cwd inside a bound project names no directory: missing, nothing walked", oracle: "git",
    build: (B) => { repo(`${B}/P`); writeTriad(`${B}/P/constitution`, { index: false }); fs.symlinkSync("/nonexistent-g3d-target", `${B}/P/gone`); return { cwd: `${B}/P/gone` } },
    expect: { kind: "missing", root: "P/gone" },
  },
]
