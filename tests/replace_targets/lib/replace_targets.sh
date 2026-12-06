#!/usr/bin/env bash
# tests/replace_targets/lib/replace_targets.sh — the hermetic `go.mod` replace-target precondition helper.
#
# Purpose
#   Answer ONE question for tests/helixqa/test_helixqa.sh's `helixqa.go_build` leg: which sibling Go
#   modules does the pinned HelixQA `go.mod` compose via its `replace` block, and for each one that is
#   NOT on disk, is it "declared but not incorporated into this hub" or "genuinely absent"?
#
#   Why a helper and not two inline loops: the previous leg hardcoded the eight targets as a literal
#   string. That literal is DECOUPLED from `go.mod` — the actual precondition `go build` needs — so the
#   day HelixQA adds a ninth `replace` target the leg would still see its eight literal entries present,
#   run `go build ./...`, and FAIL on the ninth sibling's absence. That is a FALSE FAIL on absent
#   topology (§11.4.1: it sends someone to fix healthy code), and it is exactly the defect this helper
#   removes by DERIVING the target set from the single source of truth. Extracting it also makes the
#   derivation drivable by a paired §1.1 mutation test (tests/replace_targets/test_replace_targets_mutations.sh),
#   which an inline loop inside the full runner could not be.
#
# Usage
#   source tests/replace_targets/lib/replace_targets.sh
#   helixqa_replace_targets <go.mod>                 -> one target per line, verbatim as written
#                                                       (e.g. ../security, ../llms_verifier/llm-verifier)
#   helixqa_replace_arrow_count <go.mod>             -> count of `=> ../<...>` occurrences (control needle)
#   helixqa_classify_target <module-root> <target> <deps-file>
#                                                    -> present | declared-not-incorporated | genuinely-absent
#   helixqa_declared_dep_url <deps-file> <target>    -> ssh_url of the dep the target resolves to, or ""
#
# Inputs
#   <go.mod>        the module's go.mod. Both the multi-line `replace (...)` block and the one-line
#                   `replace a => b` form are parsed.
#   <module-root>   the directory the `replace` targets are RELATIVE TO (HelixQA's module root). A target
#                   is resolved as `<module-root>/<target>`, so `../security` correctly lands one level
#                   ABOVE the module root — the whole point of the directive.
#   <deps-file>     a helix-deps.yaml naming deps as `  - name: <Name>` / `    ssh_url: <url>` (may be absent).
#
# Outputs
#   stdout only; no side effects. `helixqa_replace_targets` prints nothing when the file has no replace
#   directive — the caller MUST treat that as a BLIND instrument (§11.4.201(7)(b)), never as "no deps".
#
# Dependencies
#   awk, grep, tr. No network, no writes — hermetic (§11.4.289).
#
# Cross-references
#   §11.4.3 / §11.4.69 (SKIP with a closed reason, never a PASS, never a FAIL on absent topology) ·
#   §11.4.1 (a false FAIL sends someone to fix healthy code) · §11.4.201(7)(b) (control needle) ·
#   §11.4.28(C) / §11.4.31 (every declared own-org dep is incorporated flat at the hub root) ·
#   §1.1 (paired mutation) · tests/helixqa/test_helixqa.sh · tests/replace_targets/test_replace_targets_mutations.sh

# helixqa_replace_targets <go.mod> — every `=> <target>` destination, in file order, verbatim.
helixqa_replace_targets() {
  awk '
    /^[[:space:]]*replace[[:space:]]*\(/ { inb = 1; next }
    inb && /^[[:space:]]*\)/             { inb = 0; next }
    inb && /=>/ {
      d = $0; sub(/.*=>[[:space:]]*/, "", d); sub(/[[:space:]].*$/, "", d); print d; next
    }
    !inb && /^[[:space:]]*replace[[:space:]]+[^(]/ && /=>/ {
      d = $0; sub(/.*=>[[:space:]]*/, "", d); sub(/[[:space:]].*$/, "", d); print d
    }
  ' "${1:?helixqa_replace_targets: go.mod path required}"
}

# helixqa_replace_arrow_count <go.mod> — the CONTROL NEEDLE for the derivation above.
# The parse and this count are two independent instruments over the same file; when they disagree the
# parse is unreliable and the caller must not read its result as evidence either way (§11.4.201(7)(b)).
helixqa_replace_arrow_count() {
  grep -cE '=>[[:space:]]*\.\./' "${1:?helixqa_replace_arrow_count: go.mod path required}" 2>/dev/null || true
}

# _helixqa_norm <string> — fold a name to its comparison key: lowercase, `_` and `-` removed.
# Makes `DocProcessor` == `doc_processor` and `LLMsVerifier` == `llms_verifier` without a CamelCase
# splitter, which is the only thing needed to recognise a dep declared in helix-deps.yaml.
_helixqa_norm() { printf '%s' "$1" | tr 'A-Z' 'a-z' | tr -d '_-'; }

# _helixqa_deps_pairs <deps-file> — one `name<TAB>ssh_url` line per dep declaring both fields.
_helixqa_deps_pairs() {
  [ -n "${1:-}" ] && [ -r "${1:-}" ] || return 0
  awk '
    function flush() { if (name != "" && url != "") print name "\t" url }
    /^[[:space:]]*-[[:space:]]*name:/ {
      flush()
      n = $0; sub(/^[[:space:]]*-[[:space:]]*name:[[:space:]]*/, "", n); sub(/[[:space:]].*$/, "", n)
      name = n; url = ""; next
    }
    /ssh_url:/ {
      u = $0; sub(/^[[:space:]]*ssh_url:[[:space:]]*/, "", u); sub(/[[:space:]].*$/, "", u)
      gsub(/"/, "", u); url = u; next
    }
    END { flush() }
  ' "$1"
}

# helixqa_classify_target <module-root> <target> <deps-file>
#   present                   — a readable go.mod sits at <module-root>/<target> (the toolchain's own
#                               precondition, so a bare empty directory never counts, §11.4.201(7)).
#   declared-not-incorporated — absent on disk, but <deps-file> declares a dep whose name normalises to
#                               the target's FIRST path segment: the module EXISTS upstream and is
#                               merely not incorporated into this hub.
#   genuinely-absent          — absent on disk and declared nowhere: real absent topology.
helixqa_classify_target() {
  local modroot="${1:?helixqa_classify_target: module root required}"
  local target="${2:?helixqa_classify_target: target required}"
  local depsfile="${3:-}"
  local rel key name url

  rel="${target#../}"
  if [ -f "$modroot/$target/go.mod" ]; then printf 'present\n'; return 0; fi

  # First path segment only: `llms_verifier/llm-verifier` is satisfied by the `LLMsVerifier` dep.
  key="$(_helixqa_norm "${rel%%/*}")"
  while IFS=$'\t' read -r name url; do
    [ -n "$name" ] || continue
    if [ "$(_helixqa_norm "$name")" = "$key" ]; then
      printf 'declared-not-incorporated\n'; return 0
    fi
  done < <(_helixqa_deps_pairs "$depsfile")

  printf 'genuinely-absent\n'
}

# helixqa_declared_dep_url <deps-file> <target> — the ssh_url of the dep a target resolves to (or "").
# Used only to make the SKIP message actionable: it names the exact repository to incorporate.
helixqa_declared_dep_url() {
  local depsfile="${1:-}" target="${2:-}" rel key name url
  rel="${target#../}"
  key="$(_helixqa_norm "${rel%%/*}")"
  while IFS=$'\t' read -r name url; do
    [ -n "$name" ] || continue
    if [ "$(_helixqa_norm "$name")" = "$key" ]; then printf '%s\n' "$url"; return 0; fi
  done < <(_helixqa_deps_pairs "$depsfile")
  return 0
}
