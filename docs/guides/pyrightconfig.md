# pyrightconfig.json — why it is configured this way

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T17:20:00Z |
| Status | active |
| Status summary | Plain-JSON config + the five documented false-positive mechanisms |


## Table of contents

- [The rationale, preserved verbatim](#the-rationale-preserved-verbatim)
- [Declared settings](#declared-settings)


**The config itself is deliberately PLAIN JSON with no comments.** Two independent tools read
this file and they disagree about comment syntax: pyright accepts JSONC (`//` line comments),
while a strict JSON parser rejects them outright. Rather than pick a side, the file is plain
JSON, valid to every reader, and the rationale lives here.

Do NOT reintroduce `"//key": "value"` string keys either — pyright reports each one as an
unrecognized setting, which put six noise lines on every single analysis run and is exactly how
a real warning gets scrolled past.

## The rationale, preserved verbatim

- Pyright configuration - DECLARES the static-analysis standard rather than letting a tool
- default define it. Comments are JSONC line comments; do NOT reintroduce "//key": "value"
- string keys, which pyright reports as unrecognized settings on every run.
- Pyright configuration — DECLARES the static-analysis standard rather than letting a tool default define it.
- Downgraded to warning. This rule fires almost entirely as 'No overloads for __setitem__ / join / get match the provided arguments' on dict[str, Any] and list[Any]. Pyright cannot resolve an overload against an Any-typed mapping, so the finding describes its own limitation on dynamic code, not a defect. Genuine arity and return-type errors stay errors via reportGeneralTypeIssues / reportReturnType.
- Adopting full type-safety is tracked separately. The ast-grep 'unchecked throwing call' class (open()/json.load() without try/except) is likewise hardening debt, not a release blocker: an unhandled exception exits non-zero, which is loud, not silent.
- Two independent reasons this file exists.
- Runtime-resolved imports. Several scripts resolve sibling libraries at RUNTIME via sys.path.insert(), which a static analyser cannot follow, so 'fc_common' and friends read as 'Import could not be resolved' while importing fine when executed (verified by running them). extraPaths lets Pyright resolve them statically.
- An honest standard, not an aspirational one. This codebase is dict-heavy dynamic Python: component records are untyped dicts, values are read as c['paths'], c.get(...), doc['x']. Under strict type checking, analysers correctly report that any of those may be None — hundreds of sites. Those are real observations about a dynamic design, NOT defects, and typing the whole scripts/ tree is a separate project. Rather than silently ignoring them or pretending they do not exist, the standard is declared here as 'basic': undefined names, unresolved imports and genuine arity/return errors remain ERRORS, while Optional-flow noise that dynamic dict access inherently produces is a WARNING. A warning is visible; it is not a release gate.

## Declared settings

| Key | Value |
| --- | --- |
| `typeCheckingMode` | "basic" |
| `extraPaths` | ["scripts/fastcycle/lib", "scripts/lib", "scripts/gates/lib", "scri… |
| `exclude` | ["**/node_modules", "**/.git", "**/__pycache__", "docs/qa", "submod… |
| `reportMissingImports` | "error" |
| `reportMissingModuleSource` | "none" |
| `reportUndefinedVariable` | "error" |
| `reportOptionalIterable` | "warning" |
| `reportOptionalSubscript` | "warning" |
| `reportOptionalMemberAccess` | "warning" |
| `reportOptionalCall` | "warning" |
| `reportOptionalOperand` | "warning" |
| `reportArgumentType` | "warning" |
| `reportAttributeAccessIssue` | "warning" |
| `reportIndexIssue` | "warning" |
| `reportOperatorIssue` | "warning" |
| `reportReturnType` | "error" |
| `reportGeneralTypeIssues` | "error" |
| `reportCallIssue` | "warning" |
