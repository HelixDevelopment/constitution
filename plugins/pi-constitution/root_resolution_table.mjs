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

function git(args, opts = {}) {
  execFileSync("git", args, { stdio: "ignore", env: { ...process.env, GIT_CONFIG_NOSYSTEM: "1" }, ...opts })
}

// A real repository with its own .git directory.
export function repo(dir) {
  fs.mkdirSync(dir, { recursive: true })
  git(["init", "-q", dir])
}

// A submodule-style checkout: a .git FILE pointing into <anchor>/.git/modules/<name>.
export function checkout(anchor, rel, name = rel.replace(/[^A-Za-z0-9]+/g, "_")) {
  const dir = path.join(anchor, rel)
  fs.mkdirSync(dir, { recursive: true })
  fs.mkdirSync(path.join(anchor, ".git", "modules"), { recursive: true })
  git(["init", "-q", "--separate-git-dir", path.join(anchor, ".git", "modules", name), dir])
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
    id: "R58", why: "every trailing / of a registered path is dropped, not only one (reviewer mutant Q14)", oracle: "git",
    build: (B) => { repo(B); checkout(B, "submodules/constitution"); writeTriad(`${B}/submodules/constitution`); register(B, [{ raw: '[submodule "c"]\n\tpath = submodules/constitution//\n\turl = x\n' }]); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "submodule", root: "." },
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
    id: "R41", why: "trailing slash in the registered path", oracle: "git",
    build: (B) => { repo(B); checkout(B, "svc/submodules/constitution"); writeTriad(`${B}/svc/submodules/constitution`); register(B, [{ raw: '[submodule "c"]\n\tpath = svc/submodules/constitution/\n\turl = x\n' }]); mk(`${B}/svc/src`); return { cwd: `${B}/svc/src` } },
    expect: { kind: "submodule", root: "svc" },
  },
  {
    id: "R42", why: "partial triad at a binding path is not a binding", oracle: "git",
    build: (B) => { repo(B); mk(`${B}/constitution`); fs.writeFileSync(`${B}/constitution/Constitution.md`, "x\n"); fs.writeFileSync(`${B}/constitution/CLAUDE.md`, "x\n"); mk(`${B}/src`); return { cwd: `${B}/src` } },
    expect: { kind: "missing", root: "." },
  },
]
