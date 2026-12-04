#!/usr/bin/env bash
# doc_class_set.sh -- the ONE enumeration of the §11.4.60 documentation classes.
#
# Purpose
# -------
# §11.4.60 binds EIGHT documentation classes ("the project's living state
# surface"). Before this file existed the class set was re-listed inline by
# every consumer (the exporter, the sync wrapper, the release notes), so any
# new class or any change to a Status-fleet discovery rule had to be applied
# in N places and silently drifted wherever one was missed. This library is the
# single owner of that enumeration: the exporter
# (scripts/testing/export_docs_formats.sh) and the gate
# (scripts/gates/cm_docs_composite_sync.sh) both SOURCE it and never re-list a
# class themselves (§11.4.28 reuse; §11.4.227 extend-don't-duplicate).
#
# The eight classes (verbatim from §11.4.60 / groups/documentation-and-export.md):
#   1. docs/Issues.md              (open tracker, §11.4.12/§11.4.15/§11.4.16)
#   2. docs/Issues_Summary.md      (auto-generated short form, §11.4.12)
#   3. docs/Fixed.md               (closed archive, §11.4.53)
#   4. docs/Fixed_Summary.md       (auto-generated short form, §11.4.53)
#   5. docs/CONTINUATION.md        (resumption handoff, §12.10)
#   6. README.md                   (project overview + doc-link index, §11.4.57/§11.4.59)
#   7. docs/**/Status.md           (every domain-scoped instance, §11.4.45)
#   8. docs/**/Status_Summary.md   (every domain-scoped instance, §11.4.56)
#
# Classes 7 and 8 are DISCOVERED, never statically enumerated (new integrations
# land per phase), which is why a shell function rather than a static list owns
# the set.
#
# Usage (sourced)
# ---------------
#   . scripts/lib/doc_class_set.sh
#   doc_class_instances <root>        # one ABSOLUTE path per line, existing .md only
#   doc_class_missing_fixed <root>    # the six fixed-instance classes that are ABSENT
#   doc_sibling_paths <md-path>       # prints "html<TAB>pdf" absolute sibling paths
#
# Inputs
#   <root>  project root (the repository whose documentation is being bound).
#
# Outputs
#   Stdout only; the functions write nothing to disk.
#
# Side-effects
#   None (read-only). Never mutates the tree it inspects.
#
# Dependencies
#   bash, find. No python, no git, no network.
#
# Cross-references
#   Constitution.md §11.4.60 (this enumeration), §11.4.12, §11.4.53, §11.4.56,
#   §11.4.59, §12.10; scripts/formats_export_lib.sh (the ONE formats switch);
#   scripts/testing/export_docs_formats.sh (the exporter);
#   scripts/gates/cm_docs_composite_sync.sh (the parity gate);
#   docs/scripts/export_docs_formats.md, docs/notes/export-toolchain.md.
#
# Last verified: 2026-12-04

# The six FIXED instances (classes 1-6). Classes 7-8 are discovered.
# Kept as a function so a caller can distinguish "absent" from "not a class".
doc_class_fixed_paths() { # <root>
    local root="${1:?doc_class_fixed_paths needs a root}"
    printf '%s\n' \
        "${root}/docs/Issues.md" \
        "${root}/docs/Issues_Summary.md" \
        "${root}/docs/Fixed.md" \
        "${root}/docs/Fixed_Summary.md" \
        "${root}/docs/CONTINUATION.md" \
        "${root}/README.md"
}

# doc_class_instances <root> -- every EXISTING class instance, absolute, deduped,
# in the stable order fixed-1..6 then discovered Status fleet (sorted).
doc_class_instances() {
    local root="${1:?doc_class_instances needs a root}"
    local p
    while IFS= read -r p; do
        [ -f "$p" ] && printf '%s\n' "$p"
    done < <(doc_class_fixed_paths "$root")
    # Classes 7 and 8: the discovered Status fleet. find (not a static list)
    # because new integrations land per phase (§11.4.60 "walks docs/ recursively").
    if [ -d "${root}/docs" ]; then
        find "${root}/docs" -type f \( -name 'Status.md' -o -name 'Status_Summary.md' \) -print 2>/dev/null | LC_ALL=C sort
    fi
}

# doc_class_missing_fixed <root> -- the FIXED classes that do not exist.
# A missing fixed class is reported, never silently dropped from a count: an
# empty instance list and a clean instance list must not look identical
# (§11.4.201(6) false null).
doc_class_missing_fixed() {
    local root="${1:?doc_class_missing_fixed needs a root}"
    local p
    while IFS= read -r p; do
        [ -f "$p" ] || printf '%s\n' "$p"
    done < <(doc_class_fixed_paths "$root")
}

# doc_sibling_paths <md-path> -- "<html>\t<pdf>" absolute sibling paths.
doc_sibling_paths() {
    local md="${1:?doc_sibling_paths needs a markdown path}"
    local base="${md%.md}"
    printf '%s\t%s\n' "${base}.html" "${base}.pdf"
}

# doc_fleet_summary <root> -- one human line: fixed present/expected + fleet size.
doc_fleet_summary() {
    local root="${1:?doc_fleet_summary needs a root}"
    local present=0 missing=0 fleet=0 p
    while IFS= read -r p; do
        if [ -f "$p" ]; then present=$((present + 1)); else missing=$((missing + 1)); fi
    done < <(doc_class_fixed_paths "$root")
    if [ -d "${root}/docs" ]; then
        fleet="$(find "${root}/docs" -type f \( -name 'Status.md' -o -name 'Status_Summary.md' \) -print 2>/dev/null | wc -l | tr -d ' ')"
    fi
    printf 'fixed-classes %s present / %s absent; discovered Status fleet %s file(s)\n' \
        "$present" "$missing" "$fleet"
}
