#!/usr/bin/env bash
# Purpose:  Regenerate the `.html` + `.pdf` TWINS of the root governance documents
#           (Constitution, CLAUDE, AGENTS, QWEN, GEMINI, CHANGELOG).
#
#           Why this script exists (measured 2026-12-04): the Twins badge read `1/7 current` RED. Only
#           README had siblings, because README is a §11.4.60 class instance and the exporter's class set
#           stops there. The root governance documents are NOT class instances, so nothing produced their
#           twins and nothing reported their absence — the badge was the only thing that noticed. This is
#           the missing producer, and tests/testing/test_sync_governance_twins.sh is its guard.
#
#           It is deliberately a THIN wrapper, not a second exporter: `export_docs_formats.sh` owns the
#           markdown→HTML→PDF pipeline, the sanitizer and the artifact verification, and now accepts
#           `--extra-md` for documents outside its class set. A second pipeline would drift (§11.4.227).
#
# Usage:    sync_governance_twins.sh [--root DIR] [--check] [--quiet]
#             (no flags)  regenerate <DOC>.html + <DOC>.pdf for every governance document present
#             --check     exit 0 iff every present document has both siblings no older than its .md
#             --quiet     only print problems
#
# Inputs:   the governance .md files; scripts/testing/export_docs_formats.sh
# Outputs:  <DOC>.html + <DOC>.pdf for each present governance document
# Side-effects: rewrites the twins; --check writes nothing
# Dependencies: bash; pandoc + weasyprint (via export_docs_formats.sh)
# Cross-references: docs/scripts/sync_governance_twins.md, §11.4.59, §11.4.60, §11.4.38, §11.4.18, §1.1
set -uo pipefail

ROOT="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MODE="write"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) shift; ROOT="${1:?--root needs a value}" ;;
        --check) MODE="check" ;;
        --quiet) QUIET=1 ;;
        -h | --help) sed -n '2,25p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'sync_governance_twins: unknown argument %s\n' "$1" >&2; exit 2 ;;
    esac
    shift
done
say() { [ "$QUIET" -eq 1 ] || printf '  %s\n' "$*"; }
err() { printf 'sync_governance_twins: %s\n' "$*" >&2; }

[ -d "$ROOT" ] || { err "root not found: $ROOT"; exit 2; }

# The governance documents whose twins the badge expects. A document that is not present is REPORTED and
# skipped — an absent source is never an error, but it is never silently dropped either (§11.4.201(6)).
GOV_DOCS="Constitution CLAUDE AGENTS QWEN GEMINI CHANGELOG"

present=""
absent=""
for d in $GOV_DOCS; do
    if [ -f "$ROOT/$d.md" ]; then present="$present $d"; else absent="$absent $d"; fi
done
[ -n "$present" ] || { err "none of the governance documents exist under $ROOT"; exit 2; }
[ -z "$absent" ] || say "absent (not a governance document in this repository):$absent"

if [ "$MODE" = "check" ]; then
    bad=0
    for d in $present; do
        md="$ROOT/$d.md"
        for ext in html pdf; do
            out="$ROOT/$d.$ext"
            if [ ! -f "$out" ]; then err "$d.$ext is missing"; bad=1
            elif [ "$md" -nt "$out" ]; then err "$d.$ext is older than $d.md"; bad=1
            fi
        done
    done
    [ "$bad" -eq 0 ] && { say "governance twins current ($(printf '%s' "$present" | wc -w) document(s))"; exit 0; }
    exit 1
fi

# The exporter is TOOLING, not data: it lives beside THIS script, not under --root. Resolving it from --root
# was wrong -- it made the wrapper unusable against any root other than the repository itself (measured by
# the fixture test: "missing <fixture>/scripts/testing/export_docs_formats.sh").
SELF_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EXPORT="$SELF_DIR/export_docs_formats.sh"
if [ ! -f "$EXPORT" ]; then
    EXPORT="$ROOT/scripts/testing/export_docs_formats.sh"
fi
[ -f "$EXPORT" ] || { err "cannot find export_docs_formats.sh beside this script ($SELF_DIR) or under $ROOT — it owns the export pipeline; this script does not reimplement it"; exit 2; }

args=(--root "$ROOT")
for d in $present; do args+=(--extra-md "$ROOT/$d.md"); done
if ! out="$(bash "$EXPORT" "${args[@]}" 2>&1)"; then
    printf '%s\n' "$out" >&2
    err "export_docs_formats.sh failed — run it directly to see why"
    exit 1
fi

# Verify the wrapper actually achieved its contract instead of trusting the exporter's exit status.
verify_bad=0
for d in $present; do
    md="$ROOT/$d.md"
    for ext in html pdf; do
        out="$ROOT/$d.$ext"
        if [ ! -f "$out" ]; then err "$d.$ext was not produced"; verify_bad=1; continue; fi
        if [ "$(stat -c%s "$out")" -le 1024 ]; then
            err "$d.$ext looks degenerate ($(stat -c%s "$out") bytes)"; verify_bad=1; continue
        fi
        case "$ext" in
            pdf) [ "$(head -c 5 "$out" 2>/dev/null)" = "%PDF-" ] || { err "$d.pdf is not a PDF"; verify_bad=1; } ;;
            html) tail -c 64 "$out" | grep -qi '</html>' || { err "$d.html is not a closed HTML document"; verify_bad=1; } ;;
        esac
    done
    say "twins $(printf '%s' "$d"): $(stat -c%s "$ROOT/$d.html" 2>/dev/null || echo 0) B html + $(stat -c%s "$ROOT/$d.pdf" 2>/dev/null || echo 0) B pdf"
done
[ "$verify_bad" -eq 0 ] || { err "verification failed after export — nothing is claimed"; exit 1; }

say "governance twins regenerated ($(printf '%s' "$present" | wc -w) document(s))"
exit 0
